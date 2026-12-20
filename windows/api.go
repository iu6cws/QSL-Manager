package main

import (
	"archive/zip"
	"bytes"
	"embed"
	"encoding/json"
	"image"
	_ "image/jpeg"
	_ "image/png"
	"io"
	"io/fs"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

//go:embed web
var webFS embed.FS

type Server struct {
	st      *Store
	cfg     *SettingsStore
	quit    chan struct{}
	cacheMu sync.Mutex
	cacheV  int64
	cacheC  map[string]int
}

func (sv *Server) routes() http.Handler {
	mux := http.NewServeMux()
	sub, _ := fs.Sub(webFS, "web")
	mux.Handle("/", http.FileServer(http.FS(sub)))
	mux.HandleFunc("/api/status", sv.status)
	mux.HandleFunc("/api/rows", sv.rows)
	mux.HandleFunc("/api/action", sv.action)
	mux.HandleFunc("/api/card.jpg", sv.card)
	mux.HandleFunc("/api/front.jpg", sv.front)
	mux.HandleFunc("/api/front", sv.frontUpload)
	mux.HandleFunc("/api/settings", sv.settings)
	mux.HandleFunc("/api/pdf", sv.pdf)
	mux.HandleFunc("/api/images.zip", sv.images)
	return sv.guard(mux)
}

// guard only accepts local requests and requires a custom header on writes (no CSRF from web pages).
func (sv *Server) guard(h http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		host := r.Host
		if i := strings.LastIndex(host, ":"); i >= 0 {
			host = host[:i]
		}
		if host != "127.0.0.1" && host != "localhost" {
			http.Error(w, "forbidden", 403)
			return
		}
		if r.Method == "POST" && r.Header.Get("X-QSLM") != "1" {
			http.Error(w, "forbidden", 403)
			return
		}
		w.Header().Set("Cache-Control", "no-store")
		h.ServeHTTP(w, r)
	})
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	json.NewEncoder(w).Encode(v)
}

func (sv *Server) counts() map[string]int {
	st := sv.st
	st.mu.RLock()
	v := st.version
	st.mu.RUnlock()
	sv.cacheMu.Lock()
	defer sv.cacheMu.Unlock()
	if sv.cacheC != nil && sv.cacheV == v {
		return sv.cacheC
	}
	honor := sv.cfg.Get().HonorQRZSent
	c := map[string]int{}
	st.mu.RLock()
	for _, q := range st.qsos {
		for _, f := range filters {
			if st.matchesLocked(q, f, honor) {
				c[f]++
			}
		}
	}
	st.mu.RUnlock()
	sv.cacheC, sv.cacheV = c, v
	return c
}

func (sv *Server) status(w http.ResponseWriter, r *http.Request) {
	st := sv.st
	s := sv.cfg.Get()
	counts := sv.counts()
	st.mu.RLock()
	lg := st.log
	if len(lg) > 150 {
		lg = lg[len(lg)-150:]
	}
	out := map[string]any{
		"ver": st.version, "busy": st.busy, "progress": st.progress, "counts": counts,
		"lastSync": st.lastSync, "nextAuto": st.nextAuto, "log": lg,
		"auto": s.AutoMode, "autoInterval": max(5, s.AutoInterval), "lang": s.Language,
		"myCall": s.MyCall, "accent": s.AccentHex, "useFront": s.UseFront, "smtpOK": s.SMTPConfigured(),
		"hasKey": s.QRZApiKey != "", "appVersion": appVersion,
	}
	if st.update.Version != "" {
		out["update"] = st.update
	}
	st.mu.RUnlock()
	writeJSON(w, out)
}

func (sv *Server) rows(w http.ResponseWriter, r *http.Request) {
	st := sv.st
	f := r.URL.Query().Get("filter")
	if f == "" {
		f = "pending"
	}
	q := strings.ToUpper(strings.TrimSpace(r.URL.Query().Get("q")))
	honor := sv.cfg.Get().HonorQRZSent
	type row struct {
		ID    string `json:"id"`
		Call  string `json:"c"`
		Date  string `json:"d"`
		Time  string `json:"t"`
		Band  string `json:"b"`
		Mode  string `json:"m"`
		RST   string `json:"r"`
		RSTR  string `json:"rr"`
		Name  string `json:"n"`
		Email string `json:"e"`
		ES    int    `json:"es"` // 0 unknown, 1 found, 2 none
		St    string `json:"s"`
		SD    string `json:"sd,omitempty"`
		Conf  bool   `json:"k,omitempty"`
		Src   string `json:"src"`
	}
	st.mu.RLock()
	out := make([]row, 0, 512)
	for _, x := range st.qsos {
		if q != "" && !strings.Contains(x.Call(), q) {
			continue
		}
		if !st.matchesLocked(x, f, honor) {
			continue
		}
		s := st.statusLocked(x, honor)
		rw := row{ID: x.ID, Call: x.Call(), Date: x.DisplayDate(), Time: x.DisplayTime(), Band: x.Band(),
			Mode: x.Mode(), RST: x.RST(), RSTR: x.RSTRcvd(), Name: st.nameLocked(x), Email: st.emailLocked(x), St: s.Code, Conf: x.Confirmed(), Src: x.Sources()}
		if s.Date != nil {
			rw.SD = s.Date.Format("02/01/06")
		}
		if rw.Email != "" {
			rw.ES = 1
		} else if c, ok := st.contacts[x.BaseCall()]; ok && c.LookedUp != nil {
			rw.ES = 2
		}
		out = append(out, rw)
	}
	v := st.version
	st.mu.RUnlock()
	writeJSON(w, map[string]any{"ver": v, "rows": out})
}

type actionReq struct {
	Action string   `json:"action"`
	IDs    []string `json:"ids"`
	Method string   `json:"method"`
	Layout string   `json:"layout"`
	On     bool     `json:"on"`
	Force  bool     `json:"force"`
}

// kofiURL is the "Buy me a Coffee" page (voluntary tips for IU6CWS).
const kofiURL = "https://ko-fi.com/iu6cws"

func (sv *Server) action(w http.ResponseWriter, r *http.Request) {
	if r.Method != "POST" {
		http.Error(w, "POST", 405)
		return
	}
	var a actionReq
	if err := json.NewDecoder(r.Body).Decode(&a); err != nil {
		http.Error(w, err.Error(), 400)
		return
	}
	st := sv.st
	list := st.qsosByIDs(a.IDs)
	res := map[string]any{"ok": true}
	switch a.Action {
	case "sync":
		go st.Sync()
	case "lookup":
		go func() {
			st.setBusy(true, "")
			defer st.setBusy(false, "")
			st.Lookup(list, a.Force)
		}()
	case "send":
		go st.SendEmails(list, false)
	case "mark":
		st.Mark(list, a.Method)
	case "ignore":
		st.Ignore(list)
	case "markOldCount":
		res["count"] = len(st.oldPending())
	case "markOld":
		res["count"] = st.MarkOld()
	case "print":
		data, n, err := st.PDF(list, a.Layout != "card")
		if err != nil {
			st.addLog(st.T("error", err.Error()), true, "print")
			break
		}
		dir := filepath.Join(st.dir, "PDF")
		os.MkdirAll(dir, 0o700)
		path := filepath.Join(dir, "QSL_"+sv.cfg.Get().MyCall+"_"+time.Now().Format("20060102-150405")+".pdf")
		if err := os.WriteFile(path, data, 0o600); err != nil {
			st.addLog(st.T("error", err.Error()), true, "print")
			break
		}
		openFile(path)
		st.Mark(list, "print")
		st.addLog(st.T("pdf", n, path), false, "print")
		if sv.cfg.Get().WriteBackQRZ {
			go st.writeBack(list, "B")
		}
	case "testQRZ":
		go st.TestQRZ()
	case "testMail":
		go st.SendTest()
	case "clearLog":
		st.mu.Lock()
		st.log = nil
		st.version++
		st.mu.Unlock()
		st.save()
	case "auto":
		s := sv.cfg.Get()
		s.AutoMode = a.On
		sv.cfg.Set(s)
		st.KickAuto()
		st.mu.Lock()
		st.version++
		st.mu.Unlock()
	case "runAuto":
		st.KickAuto()
	case "kofi":
		openFile(kofiURL)
	case "checkUpdate":
		go st.checkUpdate(true)
	case "openUpdate":
		st.mu.RLock()
		u := st.update.URL
		st.mu.RUnlock()
		if !strings.HasPrefix(u, releasesPage) {
			u = releasesPage
		}
		openFile(u)
	case "quit":
		go func() { time.Sleep(300 * time.Millisecond); close(sv.quit) }()
	default:
		http.Error(w, "unknown action", 400)
		return
	}
	writeJSON(w, res)
}

func (sv *Server) previewGroup(ids []string) []QSO {
	list := sv.st.qsosByIDs(ids)
	if len(list) == 0 {
		return nil
	}
	call := list[0].Call()
	var same []QSO
	for _, q := range list {
		if q.Call() == call {
			same = append(same, q)
		}
	}
	return cardGroups(same)[0]
}

func (sv *Server) card(w http.ResponseWriter, r *http.Request) {
	ids := strings.Split(r.URL.Query().Get("ids"), ",")
	g := sv.previewGroup(ids)
	var cd CardData
	if g == nil {
		sample := newQSO(map[string]string{"call": "W1AW", "qso_date": "20261204", "time_on": "1742", "band": "20m",
			"freq": "14.025", "mode": "CW", "rst_sent": "599", "app_qrzlog_logid": "1"})
		cd = CardData{S: sv.cfg.Get(), ToCall: "W1AW", ToName: "John Smith", QSOs: []QSO{sample}}
	} else {
		cd = sv.st.cardData(g)
	}
	w.Header().Set("Content-Type", "image/jpeg")
	w.Write(encodeJPEG(renderBack(cd)))
}

func (sv *Server) front(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "image/jpeg")
	w.Write(encodeJPEG(renderFront(frontFor(sv.st.dir, sv.cfg.Get()))))
}

func (sv *Server) frontUpload(w http.ResponseWriter, r *http.Request) {
	path := filepath.Join(sv.st.dir, "front.png")
	if r.URL.Query().Get("reset") == "1" {
		os.Remove(path)
		writeJSON(w, map[string]any{"ok": true})
		return
	}
	data, err := io.ReadAll(io.LimitReader(r.Body, 30<<20))
	if err != nil {
		http.Error(w, err.Error(), 400)
		return
	}
	if _, _, err := image.Decode(bytes.NewReader(data)); err != nil {
		http.Error(w, "image: "+err.Error(), 400)
		return
	}
	os.WriteFile(path, data, 0o600)
	writeJSON(w, map[string]any{"ok": true})
}

type settingsDTO struct {
	Settings
	QRZApiKey    *string `json:"qrzApiKey,omitempty"`
	QRZPassword  *string `json:"qrzPassword,omitempty"`
	SMTPPassword *string `json:"smtpPassword,omitempty"`
	LoTWPassword *string `json:"lotwPassword,omitempty"`
	EQSLPassword *string `json:"eqslPassword,omitempty"`
	HasLoTWPass  bool    `json:"hasLotwPassword"`
	HasEQSLPass  bool    `json:"hasEqslPassword"`
	HasApiKey    bool    `json:"hasApiKey"`
	HasQRZPass   bool    `json:"hasQrzPassword"`
	HasSMTPPass  bool    `json:"hasSmtpPassword"`
	CustomFront  bool    `json:"customFront"`
	FlagAuto     string  `json:"flagAuto"` // country detected from the callsign
	FlagList     any     `json:"flagList"`
}

func (sv *Server) settings(w http.ResponseWriter, r *http.Request) {
	if r.Method == "POST" {
		var in settingsDTO
		cur := sv.cfg.Get()
		in.Settings = cur
		if err := json.NewDecoder(r.Body).Decode(&in); err != nil {
			http.Error(w, err.Error(), 400)
			return
		}
		ns := in.Settings
		ns.QRZApiKey, ns.QRZPassword, ns.SMTPPassword = cur.QRZApiKey, cur.QRZPassword, cur.SMTPPassword
		ns.LoTWPassword, ns.EQSLPassword = cur.LoTWPassword, cur.EQSLPassword
		if in.LoTWPassword != nil {
			ns.LoTWPassword = *in.LoTWPassword
		}
		if in.EQSLPassword != nil {
			ns.EQSLPassword = *in.EQSLPassword
		}
		if in.QRZApiKey != nil {
			ns.QRZApiKey = strings.TrimSpace(*in.QRZApiKey)
		}
		if in.QRZPassword != nil {
			ns.QRZPassword = *in.QRZPassword
		}
		if in.SMTPPassword != nil {
			ns.SMTPPassword = *in.SMTPPassword
		}
		if err := sv.cfg.Set(ns); err != nil {
			http.Error(w, err.Error(), 500)
			return
		}
		sv.st.mu.Lock()
		sv.st.version++
		sv.st.mu.Unlock()
		if ns.AutoMode != cur.AutoMode || ns.AutoInterval != cur.AutoInterval {
			sv.st.KickAuto()
		}
	}
	s := sv.cfg.Get()
	_, err := os.Stat(filepath.Join(sv.st.dir, "front.png"))
	writeJSON(w, settingsDTO{Settings: s, FlagAuto: countryForCall(s.MyCall), FlagList: flagCountries, HasApiKey: s.QRZApiKey != "", HasQRZPass: s.QRZPassword != "",
		HasSMTPPass: s.SMTPPassword != "", CustomFront: err == nil,
		HasLoTWPass: s.LoTWPassword != "", HasEQSLPass: s.EQSLPassword != ""})
}

func (sv *Server) pdf(w http.ResponseWriter, r *http.Request) {
	ids := strings.Split(r.URL.Query().Get("ids"), ",")
	data, _, err := sv.st.PDF(sv.st.qsosByIDs(ids), r.URL.Query().Get("layout") != "card")
	if err != nil {
		http.Error(w, err.Error(), 500)
		return
	}
	w.Header().Set("Content-Type", "application/pdf")
	w.Header().Set("Content-Disposition", `attachment; filename="QSL_`+sv.cfg.Get().MyCall+"_"+time.Now().Format("20060102-1504")+`.pdf"`)
	w.Write(data)
}

func (sv *Server) images(w http.ResponseWriter, r *http.Request) {
	ids := strings.Split(r.URL.Query().Get("ids"), ",")
	list := sv.st.qsosByIDs(ids)
	by := map[string][]QSO{}
	for _, q := range list {
		by[q.Call()] = append(by[q.Call()], q)
	}
	calls := make([]string, 0, len(by))
	for c := range by {
		calls = append(calls, c)
	}
	sort.Strings(calls)
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	names := map[string]bool{}
	for _, c := range calls {
		for _, a := range sv.st.attachments(by[c]) {
			if names[a.Name] {
				continue
			}
			names[a.Name] = true
			f, _ := zw.Create(a.Name)
			f.Write(a.Data)
		}
	}
	zw.Close()
	w.Header().Set("Content-Type", "application/zip")
	w.Header().Set("Content-Disposition", `attachment; filename="QSL_`+sv.cfg.Get().MyCall+"_"+time.Now().Format("20060102-1504")+`.zip"`)
	w.Write(buf.Bytes())
}
