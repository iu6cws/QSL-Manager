package main

import (
	"encoding/binary"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

// ---------- stable QSO identity ----------

// qsoKey identifies a QSO independently of the source: callsign, date, HHMM, band.
func qsoKey(f map[string]string) string {
	t := (f["time_on"] + "0000")[:4]
	return "q:" + strings.ToUpper(f["call"]) + "|" + f["qso_date"] + "|" + t + "|" + strings.ToLower(f["band"])
}

// parsedKey splits any state key (new "q:CALL|DATE|HHMM|BAND" or old "CALL|DATE|TIME|BAND|MODE").
func parsedKey(k string) (call, date string, minutes int, band string, ok bool) {
	k = strings.TrimPrefix(k, "q:")
	p := strings.Split(k, "|")
	if len(p) < 4 || len(p[1]) != 8 || len(p[2]) < 4 {
		return
	}
	h, e1 := strconv.Atoi(p[2][:2])
	m, e2 := strconv.Atoi(p[2][2:4])
	if e1 != nil || e2 != nil {
		return
	}
	return strings.ToUpper(p[0]), p[1], h*60 + m, strings.ToLower(p[3]), true
}

func minutesOf(f map[string]string) (int, bool) {
	t := f["time_on"]
	if len(t) < 4 {
		return 0, false
	}
	h, e1 := strconv.Atoi(t[:2])
	m, e2 := strconv.Atoi(t[2:4])
	return h*60 + m, e1 == nil && e2 == nil
}

func abs(x int) int {
	if x < 0 {
		return -x
	}
	return x
}

// mergeQSOs joins records of several sources. Same QSO = same call, date and band,
// time within ±2 minutes. Missing fields are filled in, confirmations are OR-ed and
// the list of sources is kept in app_qslm_src.
func mergeQSOs(groups ...[]map[string]string) []map[string]string {
	var out []map[string]string
	idx := map[string][]int{}
	for _, g := range groups {
		for _, r := range g {
			call := strings.ToUpper(r["call"])
			if call == "" || r["qso_date"] == "" {
				continue
			}
			r["band"] = strings.ToLower(r["band"])
			k := call + "|" + r["qso_date"] + "|" + r["band"]
			m1, ok1 := minutesOf(r)
			found := -1
			for _, i := range idx[k] {
				m2, ok2 := minutesOf(out[i])
				if ok1 && ok2 && abs(m1-m2) <= 2 {
					found = i
					break
				}
			}
			if found < 0 {
				c := map[string]string{}
				for kk, v := range r {
					c[kk] = v
				}
				idx[k] = append(idx[k], len(out))
				out = append(out, c)
				continue
			}
			dst := out[found]
			for kk, v := range r {
				switch kk {
				case "app_qslm_src":
					if !strings.Contains(dst[kk], v) {
						dst[kk] = strings.Trim(dst[kk]+"+"+v, "+")
					}
				case "lotw_qsl_rcvd", "eqsl_qsl_rcvd":
					if strings.EqualFold(v, "Y") {
						dst[kk] = "Y"
					}
				default:
					if dst[kk] == "" && v != "" {
						dst[kk] = v
					}
				}
			}
		}
	}
	return out
}

func tag(recs []map[string]string, src string) []map[string]string {
	for _, r := range recs {
		r["app_qslm_src"] = src
	}
	return recs
}

// ---------- LoTW ----------

func fetchLoTW(client *http.Client, user, pass string) ([]map[string]string, error) {
	base := "https://lotw.arrl.org/lotwuser/lotwreport.adi"
	if v := os.Getenv("QSLM_LOTW_URL"); v != "" {
		base = v
	}
	q := url.Values{"login": {user}, "password": {pass}, "qso_query": {"1"}, "qso_qsl": {"no"},
		"qso_qsorxsince": {"1900-01-01"}, "qso_withown": {"yes"}}
	body, err := httpGet(client, base+"?"+q.Encode(), 5*time.Minute)
	if err != nil {
		return nil, fmt.Errorf("LoTW: %v", err)
	}
	if !strings.Contains(strings.ToLower(body), "<eoh>") {
		return nil, errors.New("LoTW: " + htmlText(body))
	}
	recs := parseADIF(body)
	for _, r := range recs {
		// In the LoTW report QSL_RCVD means "confirmed on LoTW".
		if strings.EqualFold(r["qsl_rcvd"], "Y") {
			r["lotw_qsl_rcvd"] = "Y"
		}
		delete(r, "qsl_rcvd")
		delete(r, "qslrdate")
		delete(r, "qsl_sent")
	}
	return tag(recs, "lotw"), nil
}

// ---------- eQSL ----------

var eqslFileRe = regexp.MustCompile(`(?i)downloadedfiles/[^"'<>\s]+\.adi`)

func fetchEQSL(client *http.Client, user, pass, nick string) ([]map[string]string, error) {
	base := "https://www.eqsl.cc"
	if v := os.Getenv("QSLM_EQSL_URL"); v != "" {
		base = v
	}
	q := url.Values{"UserName": {user}, "Password": {pass}, "RcvdSince": {"190001010000"}}
	if nick != "" {
		q.Set("QTHNickname", nick)
	}
	page, err := httpGet(client, base+"/qslcard/DownloadInBox.cfm?"+q.Encode(), 3*time.Minute)
	if err != nil {
		return nil, fmt.Errorf("eQSL: %v", err)
	}
	m := eqslFileRe.FindString(page)
	if m == "" {
		lp := strings.ToLower(page)
		if strings.Contains(lp, "no log entries") || strings.Contains(lp, "no qsos") {
			return nil, nil
		}
		return nil, errors.New("eQSL: " + htmlText(page))
	}
	body, err := httpGet(client, base+"/"+m, 3*time.Minute)
	if err != nil {
		return nil, fmt.Errorf("eQSL: %v", err)
	}
	recs := parseADIF(body)
	for _, r := range recs {
		// Inbox records come from the other station: their RST_SENT is the report we received.
		if r["rst_sent"] != "" {
			r["rst_rcvd"] = r["rst_sent"]
		}
		for _, k := range []string{"rst_sent", "qsl_sent", "qsl_sent_via", "qsl_rcvd", "qslmsg"} {
			delete(r, k)
		}
		r["eqsl_qsl_rcvd"] = "Y"
	}
	return tag(recs, "eqsl"), nil
}

// ---------- local ADIF file ----------

func readADIFFile(path string) ([]map[string]string, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return tag(parseADIF(string(data)), "file"), nil
}

func httpGet(client *http.Client, u string, timeout time.Duration) (string, error) {
	c := *client
	c.Timeout = timeout
	req, _ := http.NewRequest("GET", u, nil)
	req.Header.Set("User-Agent", userAgent)
	resp, err := c.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}
	if resp.StatusCode != 200 {
		return "", fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	return string(data), nil
}

var tagRe = regexp.MustCompile(`(?s)<[^>]*>`)

// htmlText returns a short readable message from an HTML error page.
func htmlText(s string) string {
	s = tagRe.ReplaceAllString(s, " ")
	s = strings.Join(strings.Fields(s), " ")
	if len(s) > 160 {
		s = s[:160] + "…"
	}
	if s == "" {
		s = "login?"
	}
	return s
}

// ---------- UDP (WSJT-X / JTDX "Logged ADIF", N1MM XML, plain ADIF) ----------

const wsjtxMagic = 0xADBCCBDA

func qString(b []byte, off int) (string, int, bool) {
	if off+4 > len(b) {
		return "", off, false
	}
	n := binary.BigEndian.Uint32(b[off:])
	off += 4
	if n == 0xFFFFFFFF {
		return "", off, true
	}
	if off+int(n) > len(b) {
		return "", off, false
	}
	return string(b[off : off+int(n)]), off + int(n), true
}

// parseUDPPacket returns the QSO records contained in one datagram.
func parseUDPPacket(b []byte) []map[string]string {
	if len(b) >= 12 && binary.BigEndian.Uint32(b) == wsjtxMagic {
		typ := binary.BigEndian.Uint32(b[8:])
		if typ != 12 { // Logged ADIF
			return nil
		}
		_, off, ok := qString(b, 12) // client id
		if !ok {
			return nil
		}
		adif, _, ok := qString(b, off)
		if !ok {
			return nil
		}
		return parseADIF(adif)
	}
	s := string(b)
	ls := strings.ToLower(s)
	if strings.Contains(ls, "<contactinfo") {
		if r := parseN1MM(b); r != nil {
			return []map[string]string{r}
		}
		return nil
	}
	if strings.Contains(ls, "<eor>") || strings.Contains(ls, "<call:") {
		return parseADIF(s)
	}
	return nil
}

func parseN1MM(b []byte) map[string]string {
	var c struct {
		Call      string `xml:"call"`
		Mode      string `xml:"mode"`
		Timestamp string `xml:"timestamp"`
		Snt       string `xml:"snt"`
		Rcv       string `xml:"rcv"`
		RxFreq    string `xml:"rxfreq"`
		TxFreq    string `xml:"txfreq"`
		Band      string `xml:"band"`
		Name      string `xml:"name"`
	}
	if xml.Unmarshal(b, &c) != nil || c.Call == "" {
		return nil
	}
	t, err := time.Parse("2006-01-02 15:04:05", strings.TrimSpace(c.Timestamp))
	if err != nil {
		return nil
	}
	r := map[string]string{"call": strings.ToUpper(c.Call), "qso_date": t.Format("20060102"), "time_on": t.Format("150405"),
		"mode": strings.ToUpper(c.Mode), "rst_sent": c.Snt, "rst_rcvd": c.Rcv, "name": c.Name}
	f := c.TxFreq
	if f == "" {
		f = c.RxFreq
	}
	if v, err := strconv.ParseFloat(f, 64); err == nil && v > 0 {
		mhz := v / 100000 // N1MM frequencies are in 10 Hz units
		r["freq"] = strconv.FormatFloat(mhz, 'f', 5, 64)
		r["band"] = bandFor(mhz)
	} else if v, err := strconv.ParseFloat(c.Band, 64); err == nil {
		r["band"] = bandFor(v)
	}
	return r
}

func bandFor(mhz float64) string {
	bands := []struct {
		lo, hi float64
		b      string
	}{{1.8, 2.0, "160m"}, {3.5, 4.0, "80m"}, {5.0, 5.5, "60m"}, {7.0, 7.3, "40m"}, {10.1, 10.15, "30m"},
		{14.0, 14.35, "20m"}, {18.068, 18.168, "17m"}, {21.0, 21.45, "15m"}, {24.89, 24.99, "12m"},
		{28.0, 29.7, "10m"}, {50, 54, "6m"}, {70, 71, "4m"}, {144, 148, "2m"}, {430, 440, "70cm"}}
	for _, x := range bands {
		if mhz >= x.lo && mhz <= x.hi {
			return x.b
		}
	}
	return ""
}

// udpLoop listens for logged QSOs until the port changes or the source is turned off.
func (st *Store) udpLoop() {
	var conn *net.UDPConn
	curPort := 0
	for {
		s := st.cfg.Get()
		want := 0
		if s.SrcUDP {
			want = s.UDPPort
		}
		if want != curPort {
			if conn != nil {
				conn.Close()
				conn = nil
			}
			curPort = want
			if want > 0 {
				c, err := net.ListenUDP("udp", &net.UDPAddr{IP: net.IPv4zero, Port: want})
				if err != nil {
					st.addLog(st.T("error", fmt.Sprintf("UDP %d: %v", want, err)), true, "qrz")
				} else {
					conn = c
					st.addLog(st.T("udpListen", want), false, "qrz")
					go st.readUDP(c)
				}
			}
		}
		time.Sleep(2 * time.Second)
	}
}

func (st *Store) readUDP(c *net.UDPConn) {
	buf := make([]byte, 65536)
	for {
		n, _, err := c.ReadFromUDP(buf)
		if err != nil {
			return // closed
		}
		recs := parseUDPPacket(append([]byte(nil), buf[:n]...))
		if len(recs) > 0 {
			st.addUDP(recs)
		}
	}
}

func (st *Store) addUDP(recs []map[string]string) {
	added := 0
	st.mu.Lock()
	have := map[string]bool{}
	for _, r := range st.udp {
		have[qsoKey(r)] = true
	}
	for _, r := range recs {
		r["app_qslm_src"] = "udp"
		r["band"] = strings.ToLower(r["band"])
		if r["band"] == "" {
			if v, err := strconv.ParseFloat(r["freq"], 64); err == nil {
				r["band"] = bandFor(v)
			}
		}
		if r["call"] == "" || r["qso_date"] == "" || have[qsoKey(r)] {
			continue
		}
		have[qsoKey(r)] = true
		st.udp = append(st.udp, r)
		added++
	}
	st.mu.Unlock()
	if added == 0 {
		return
	}
	for _, r := range recs {
		st.addLog(st.T("udpQSO", strings.ToUpper(r["call"]), strings.ToLower(r["band"]), strings.ToUpper(r["mode"])), false, "qrz")
	}
	st.rebuild()
	st.save()
	if st.cfg.Get().AutoMode {
		st.KickAuto()
	}
}

// adoptStates keeps the QSL state of a QSO when its identity changes (other source,
// time rounded differently, old "qrz-<logid>" keys).
func (st *Store) adoptStatesLocked() {
	type ent struct {
		key     string
		minutes int
	}
	idx := map[string][]ent{}
	for k := range st.states {
		if call, date, mins, band, ok := parsedKey(k); ok {
			kk := call + "|" + date + "|" + band
			idx[kk] = append(idx[kk], ent{k, mins})
		}
	}
	for _, q := range st.qsos {
		if _, ok := st.states[q.ID]; ok {
			continue
		}
		if l := q.F["app_qrzlog_logid"]; l != "" {
			if s, ok := st.states["qrz-"+l]; ok {
				st.states[q.ID] = s
				continue
			}
		}
		m, ok := minutesOf(q.F)
		if !ok {
			continue
		}
		for _, e := range idx[q.Call()+"|"+q.F["qso_date"]+"|"+q.Band()] {
			if abs(e.minutes-m) <= 2 {
				st.states[q.ID] = st.states[e.key]
				break
			}
		}
	}
}

// rebuild recomputes the QSO list from the last downloaded sources plus the UDP QSOs.
func (st *Store) rebuild() {
	st.mu.Lock()
	defer st.mu.Unlock()
	merged := mergeQSOs(st.srcQRZ, st.srcFile, st.udp, st.srcLoTW, st.srcEQSL)
	list := make([]QSO, 0, len(merged))
	for _, r := range merged {
		list = append(list, newQSO(r))
	}
	sort.Slice(list, func(i, j int) bool { return list[i].SortKey() > list[j].SortKey() })
	st.qsos = list
	st.reindex()
	st.adoptStatesLocked()
	st.version++
}
