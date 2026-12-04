package main

import (
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

const userAgent = "QSLManager/1.0 (IU6CWS; Windows)"

type QRZ struct {
	client     *http.Client
	logbookURL string
	xmlURL     string
	mu         sync.Mutex
	session    string
}

func newQRZ() *QRZ {
	q := &QRZ{
		client:     &http.Client{Timeout: 90 * time.Second},
		logbookURL: "https://logbook.qrz.com/api",
		xmlURL:     "https://xmldata.qrz.com/xml/current/",
	}
	if v := os.Getenv("QSLM_QRZ_URL"); v != "" {
		q.logbookURL = v
	}
	if v := os.Getenv("QSLM_XML_URL"); v != "" {
		q.xmlURL = v
	}
	return q
}

var nextKeyRe = regexp.MustCompile(`&[A-Z_]+=`)

func htmlDecode(s string) string {
	r := strings.NewReplacer("&lt;", "<", "&gt;", ">", "&quot;", "\"", "&#39;", "'", "&amp;", "&")
	return r.Replace(s)
}

func urlDecode(s string) string {
	if v, err := url.QueryUnescape(s); err == nil {
		return v
	}
	return strings.ReplaceAll(s, "+", " ")
}

// parseResponse splits "KEY=value&KEY=value&ADIF=<adif>".
func parseResponse(body string) map[string]string {
	res := map[string]string{}
	head := body
	if i := strings.Index(body, "ADIF="); i >= 0 {
		head = body[:i]
		adif := body[i+5:]
		if loc := nextKeyRe.FindStringIndex(adif); loc != nil {
			head += adif[loc[0]:]
			adif = adif[:loc[0]]
		}
		if strings.Contains(adif, "%3C") || strings.Contains(adif, "%3c") {
			adif = urlDecode(adif)
		}
		res["ADIF"] = htmlDecode(adif)
	}
	for _, pair := range strings.Split(head, "&") {
		kv := strings.SplitN(pair, "=", 2)
		if len(kv) == 2 && kv[0] != "" {
			res[strings.ToUpper(kv[0])] = urlDecode(kv[1])
		}
	}
	return res
}

func (q *QRZ) post(params url.Values) (map[string]string, error) {
	req, err := http.NewRequest("POST", q.logbookURL, strings.NewReader(params.Encode()))
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", userAgent)
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := q.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("QRZ HTTP %d", resp.StatusCode)
	}
	return parseResponse(string(data)), nil
}

func (q *QRZ) Status(key string) error {
	r, err := q.post(url.Values{"KEY": {key}, "ACTION": {"STATUS"}})
	if err != nil {
		return err
	}
	if r["RESULT"] != "OK" {
		return errors.New(firstNonEmpty(r["REASON"], "QRZ: "+r["RESULT"]))
	}
	return nil
}

// BookCount returns the number of QSOs QRZ reports for the logbook.
func (q *QRZ) BookCount(key string) (int, bool) {
	r, err := q.post(url.Values{"KEY": {key}, "ACTION": {"STATUS"}})
	if err != nil || r["RESULT"] != "OK" {
		return 0, false
	}
	if d, ok := r["DATA"]; ok {
		for _, p := range strings.FieldsFunc(urlDecode(d), func(c rune) bool { return c == '&' || c == '\n' }) {
			kv := strings.SplitN(p, "=", 2)
			if len(kv) == 2 && strings.EqualFold(kv[0], "COUNT") {
				if n, err := strconv.Atoi(strings.TrimSpace(kv[1])); err == nil {
					return n, true
				}
			}
		}
	}
	if n, err := strconv.Atoi(r["COUNT"]); err == nil {
		return n, true
	}
	return 0, false
}

// Fetch downloads the whole logbook page by page (AFTERLOGID).
func (q *QRZ) Fetch(key string, progress func(int)) ([]map[string]string, error) {
	var all []map[string]string
	seen := map[string]bool{}
	after := 0
	const page = 250
	for loop := 0; loop < 1000; loop++ {
		var r map[string]string
		var lastErr error
		for attempt := 0; attempt < 3; attempt++ {
			r, lastErr = q.post(url.Values{"KEY": {key}, "ACTION": {"FETCH"},
				"OPTION": {fmt.Sprintf("MAX:%d,AFTERLOGID:%d", page, after)}})
			if lastErr == nil {
				break
			}
			time.Sleep(time.Duration(attempt+1) * 2 * time.Second)
		}
		if lastErr != nil {
			return nil, fmt.Errorf("QRZ (%d QSO): %v", len(all), lastErr)
		}
		if r["RESULT"] != "OK" {
			reason := strings.ToLower(r["REASON"])
			if r["COUNT"] == "0" || strings.Contains(reason, "no log") || strings.Contains(reason, "not found") || strings.Contains(reason, "no record") {
				break
			}
			return nil, errors.New(firstNonEmpty(r["REASON"], "QRZ: "+r["RESULT"]))
		}
		recs := parseADIF(r["ADIF"])
		if len(recs) == 0 {
			break
		}
		maxID, added := after, 0
		for _, rec := range recs {
			k := rec["app_qrzlog_logid"]
			if k == "" {
				k = adifRecord(rec)
			}
			if !seen[k] {
				seen[k] = true
				all = append(all, rec)
				added++
			}
			if id, err := strconv.Atoi(rec["app_qrzlog_logid"]); err == nil && id > maxID {
				maxID = id
			}
		}
		if progress != nil {
			progress(len(all))
		}
		if added == 0 || maxID < after {
			break
		}
		after = maxID + 1
	}
	return all, nil
}

// MarkSent re-uploads the QSO with QSL_SENT=Y (REPLACE).
func (q *QRZ) MarkSent(key string, fields map[string]string, via string) error {
	f := map[string]string{}
	for k, v := range fields {
		if !strings.HasPrefix(k, "app_qrzlog") {
			f[k] = v
		}
	}
	f["qsl_sent"] = "Y"
	f["qsl_sdate"] = time.Now().UTC().Format("20060102")
	f["qsl_sent_via"] = via
	r, err := q.post(url.Values{"KEY": {key}, "ACTION": {"INSERT"}, "OPTION": {"REPLACE"}, "ADIF": {adifRecord(f)}})
	if err != nil {
		return err
	}
	if r["RESULT"] != "OK" && r["RESULT"] != "REPLACE" {
		return errors.New(firstNonEmpty(r["REASON"], "QRZ: "+r["RESULT"]))
	}
	return nil
}

// ---- XML lookup ----

func flatXML(data []byte) map[string]string {
	out := map[string]string{}
	d := xml.NewDecoder(strings.NewReader(string(data)))
	var text strings.Builder
	for {
		t, err := d.Token()
		if err != nil {
			break
		}
		switch v := t.(type) {
		case xml.StartElement:
			text.Reset()
		case xml.CharData:
			text.Write(v)
		case xml.EndElement:
			k := strings.ToLower(v.Name.Local)
			s := strings.TrimSpace(text.String())
			if s != "" {
				if _, ok := out[k]; !ok {
					out[k] = s
				}
			}
			text.Reset()
		}
	}
	return out
}

func (q *QRZ) xmlGet(query string) (map[string]string, error) {
	req, _ := http.NewRequest("GET", q.xmlURL+"?"+query, nil)
	req.Header.Set("User-Agent", userAgent)
	resp, err := q.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	data, _ := io.ReadAll(resp.Body)
	return flatXML(data), nil
}

func (q *QRZ) login(user, pass string) (string, error) {
	r, err := q.xmlGet("username=" + url.QueryEscape(user) + ";password=" + url.QueryEscape(pass) + ";agent=QSLManager1.0")
	if err != nil {
		return "", err
	}
	if r["key"] == "" {
		return "", errors.New(firstNonEmpty(r["error"], "QRZ login failed"))
	}
	q.session = r["key"]
	return q.session, nil
}

func (q *QRZ) Lookup(call, user, pass string) (Contact, error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	now := time.Now()
	for attempt := 0; attempt < 2; attempt++ {
		key := q.session
		if key == "" || attempt > 0 {
			var err error
			if key, err = q.login(user, pass); err != nil {
				return Contact{}, err
			}
		}
		r, err := q.xmlGet("s=" + key + ";callsign=" + url.QueryEscape(call))
		if err != nil {
			return Contact{}, err
		}
		if e := r["error"]; e != "" {
			el := strings.ToLower(e)
			if strings.Contains(el, "not found") {
				return Contact{LookedUp: &now}, nil
			}
			if strings.Contains(el, "session") || strings.Contains(el, "invalid") || strings.Contains(el, "timeout") {
				q.session = ""
				continue
			}
			if r["call"] == "" {
				return Contact{}, errors.New(e)
			}
		}
		name := strings.TrimSpace(r["fname"] + " " + r["name"])
		email := r["email"]
		if !strings.Contains(email, "@") {
			email = ""
		}
		return Contact{Email: email, Name: name, LookedUp: &now}, nil
	}
	return Contact{}, errors.New("QRZ session error")
}

func firstNonEmpty(v ...string) string {
	for _, s := range v {
		if strings.TrimSpace(s) != "" {
			return s
		}
	}
	return ""
}
