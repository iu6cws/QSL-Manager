package main

import (
	"encoding/json"
	"fmt"
	"image"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

var logText = map[string][2]string{
	"synced":        {"Sincronizzati %d QSO da QRZ.com", "Synced %d QSOs from QRZ.com"},
	"syncedAll":     {"Log aggiornato: %d QSO (%s)", "Log updated: %d QSOs (%s)"},
	"noSource":      {"Attiva almeno una sorgente del log nelle impostazioni", "Turn on at least one log source in Settings"},
	"udpListen":     {"UDP: in ascolto sulla porta %d", "UDP: listening on port %d"},
	"udpQSO":        {"UDP: nuovo QSO con %s (%s %s)", "UDP: new QSO with %s (%s %s)"},
	"fileMissing":   {"File ADIF non trovato: %s", "ADIF file not found: %s"},
	"countMismatch": {"Attenzione: QRZ dichiara %d QSO ma ne sono stati scaricati %d", "Warning: QRZ reports %d QSOs but %d were downloaded"},
	"noApiKey":      {"Inserisci l'API key di QRZ nelle impostazioni", "Enter the QRZ API key in Settings"},
	"noXml":         {"Per cercare le email servono utente e password QRZ", "QRZ username and password are needed to look up e-mails"},
	"noEmail":       {"%s: nessuna email trovata", "%s: no e-mail found"},
	"emailFound":    {"%s: email trovata", "%s: e-mail found"},
	"lookupDone":    {"Ricerca email completata", "E-mail lookup finished"},
	"sent":          {"QSL inviata via email a %s (%s)", "QSL sent by e-mail to %s (%s)"},
	"error":         {"Errore: %s", "Error: %s"},
	"autoStart":     {"Ciclo automatico avviato", "Automatic cycle started"},
	"needSMTP":      {"L'invio email richiede la configurazione SMTP", "Sending e-mail needs the SMTP configuration"},
	"writeBack":     {"Logbook QRZ aggiornato per %s", "QRZ logbook updated for %s"},
	"testSent":      {"Email di prova inviata a %s", "Test e-mail sent to %s"},
	"qrzOK":         {"Connessione QRZ OK", "QRZ connection OK"},
	"updAvail":      {"Nuova versione %s di QSL Manager disponibile su GitHub", "QSL Manager %s is available on GitHub"},
	"updNone":       {"Nessun aggiornamento: la versione %s è la più recente", "No update: version %s is the latest"},
	"updErr":        {"Controllo aggiornamenti non riuscito: %s", "Update check failed: %s"},
	"pdf":           {"PDF con %d QSL pronto: %s", "PDF with %d QSLs ready: %s"},
	"markedOld":     {"%d QSL fino a ieri segnate come inviate", "%d QSLs up to yesterday marked as sent"},
	"loginHint":     {" – utente o password rifiutati. Con Gmail serve una “password per le app” di 16 lettere (myaccount.google.com/apppasswords).", " – user or password refused. Gmail needs a 16-letter “app password” (myaccount.google.com/apppasswords)."},
}

type persisted struct {
	QSOs     []QSO                          `json:"qsos"`
	Src      map[string][]map[string]string `json:"src,omitempty"`
	States   map[string]QSLState            `json:"states"`
	Contacts map[string]Contact             `json:"contacts"`
	Log      []LogEntry                     `json:"log"`
	LastSync *time.Time                     `json:"lastSync,omitempty"`
}

type Store struct {
	mu       sync.RWMutex
	dir      string
	cfg      *SettingsStore
	qrz      *QRZ
	qsos     []QSO
	byID     map[string]int
	states   map[string]QSLState
	contacts map[string]Contact
	log      []LogEntry
	lastSync *time.Time

	// last records downloaded from each source, and the QSOs received by UDP
	srcQRZ, srcLoTW, srcEQSL, srcFile, udp []map[string]string

	busy     bool
	progress string
	version  int64
	nextAuto *time.Time
	autoKick chan struct{}
	opMu     sync.Mutex // one long operation at a time
	update   UpdateInfo // newer release found on GitHub (empty if none)
}

func newStore(dir string, cfg *SettingsStore) *Store {
	st := &Store{dir: dir, cfg: cfg, qrz: newQRZ(), states: map[string]QSLState{}, contacts: map[string]Contact{},
		autoKick: make(chan struct{}, 1), byID: map[string]int{}}
	if data, err := os.ReadFile(filepath.Join(dir, "data.json")); err == nil {
		var p persisted
		if json.Unmarshal(data, &p) == nil {
			st.qsos, st.log, st.lastSync = p.QSOs, p.Log, p.LastSync
			if p.Src != nil {
				st.srcQRZ, st.srcLoTW, st.srcEQSL, st.srcFile, st.udp = p.Src["qrz"], p.Src["lotw"], p.Src["eqsl"], p.Src["file"], p.Src["udp"]
			} else {
				// data of version 1.0.x: every QSO came from QRZ
				for _, q := range p.QSOs {
					st.srcQRZ = append(st.srcQRZ, q.F)
				}
			}
			if p.States != nil {
				st.states = p.States
			}
			if p.Contacts != nil {
				st.contacts = p.Contacts
			}
		}
	}
	st.rebuild()
	return st
}

func (st *Store) reindex() {
	st.byID = make(map[string]int, len(st.qsos))
	for i, q := range st.qsos {
		st.byID[q.ID] = i
	}
}

func (st *Store) lang() int {
	if st.cfg.Get().Language == "en" {
		return 1
	}
	return 0
}

func (st *Store) T(key string, a ...any) string {
	t, ok := logText[key]
	if !ok {
		return key
	}
	return fmt.Sprintf(t[st.lang()], a...)
}

func (st *Store) save() {
	st.mu.RLock()
	lg := st.log
	if len(lg) > 1000 {
		lg = lg[len(lg)-1000:]
	}
	p := persisted{States: st.states, Contacts: st.contacts, Log: lg, LastSync: st.lastSync,
		Src: map[string][]map[string]string{"qrz": st.srcQRZ, "lotw": st.srcLoTW, "eqsl": st.srcEQSL, "file": st.srcFile, "udp": st.udp}}
	data, err := json.Marshal(p)
	st.mu.RUnlock()
	if err != nil {
		return
	}
	tmp := filepath.Join(st.dir, "data.json.tmp")
	if os.WriteFile(tmp, data, 0o600) == nil {
		os.Rename(tmp, filepath.Join(st.dir, "data.json"))
	}
}

func (st *Store) addLog(text string, isErr bool, kind string) {
	st.mu.Lock()
	st.log = append(st.log, LogEntry{T: time.Now(), Text: text, Err: isErr, Kind: kind})
	if len(st.log) > 1000 {
		st.log = st.log[len(st.log)-1000:]
	}
	st.version++
	st.mu.Unlock()
}

func (st *Store) setBusy(b bool, progress string) {
	st.mu.Lock()
	st.busy, st.progress = b, progress
	st.version++
	st.mu.Unlock()
}

func (st *Store) setProgress(p string) {
	st.mu.Lock()
	st.progress = p
	st.mu.Unlock()
}

// ---- status (caller holds at least a read lock) ----

func (st *Store) statusLocked(q QSO, honor bool) Status {
	if s, ok := st.states[q.ID]; ok {
		if s.Ignored {
			return Status{Code: "ignored"}
		}
		if s.Sent != nil {
			m := s.Method
			if m == "" {
				m = "manual"
			}
			return Status{Code: m, Date: s.Sent}
		}
		return Status{Code: "pending"}
	}
	if honor && q.QRZMarkedSent() {
		return Status{Code: "qrz"}
	}
	return Status{Code: "pending"}
}

func (st *Store) emailLocked(q QSO) string {
	if c, ok := st.contacts[q.BaseCall()]; ok && c.Email != "" {
		return c.Email
	}
	return q.AdifEmail()
}

func (st *Store) nameLocked(q QSO) string {
	if q.Name() != "" {
		return q.Name()
	}
	return st.contacts[q.BaseCall()].Name
}

func (st *Store) matchesLocked(q QSO, f string, honor bool) bool {
	s := st.statusLocked(q, honor)
	switch f {
	case "all":
		return true
	case "pending":
		return s.Pending()
	case "noEmail":
		c, ok := st.contacts[q.BaseCall()]
		return s.Pending() && st.emailLocked(q) == "" && ok && c.LookedUp != nil
	case "sentEmail":
		return s.Code == "email"
	case "sentPrint":
		return s.Code == "print" || s.Code == "manual"
	case "sentQRZ":
		return s.Code == "qrz"
	case "ignored":
		return s.Code == "ignored"
	}
	return false
}

func (st *Store) qsosByIDs(ids []string) []QSO {
	st.mu.RLock()
	defer st.mu.RUnlock()
	var out []QSO
	for _, id := range ids {
		if i, ok := st.byID[id]; ok {
			out = append(out, st.qsos[i])
		}
	}
	return out
}

// cardGroups groups QSOs by station, at most 4 per card.
func cardGroups(list []QSO) [][]QSO {
	by := map[string][]QSO{}
	var calls []string
	for _, q := range list {
		if _, ok := by[q.Call()]; !ok {
			calls = append(calls, q.Call())
		}
		by[q.Call()] = append(by[q.Call()], q)
	}
	sort.Strings(calls)
	var out [][]QSO
	for _, c := range calls {
		qs := by[c]
		sort.Slice(qs, func(i, j int) bool { return qs[i].SortKey() < qs[j].SortKey() })
		for i := 0; i < len(qs); i += 4 {
			e := i + 4
			if e > len(qs) {
				e = len(qs)
			}
			out = append(out, qs[i:e])
		}
	}
	return out
}

func (st *Store) cardData(g []QSO) CardData {
	st.mu.RLock()
	name := st.nameLocked(g[0])
	st.mu.RUnlock()
	conf := false
	for _, q := range g {
		conf = conf || q.Confirmed()
	}
	return CardData{S: st.cfg.Get(), ToCall: g[0].Call(), ToName: name, QSOs: g, Confirm: conf}
}

// ---- sync ----

func (st *Store) Sync() {
	s := st.cfg.Get()
	if !s.SrcQRZ && !s.SrcLoTW && !s.SrcEQSL && !s.SrcFile && !s.SrcUDP {
		st.addLog(st.T("noSource"), true, "qrz")
		return
	}
	st.opMu.Lock()
	defer st.opMu.Unlock()
	st.setBusy(true, "…")
	defer st.setBusy(false, "")
	var parts []string
	count := func(name string, n int) { parts = append(parts, fmt.Sprintf("%s %d", name, n)) }

	// QRZ.com
	expected, expOK := 0, false
	if s.SrcQRZ {
		if s.QRZApiKey == "" {
			st.addLog(st.T("noApiKey"), true, "qrz")
		} else {
			st.setProgress("QRZ…")
			recs, err := st.qrz.Fetch(s.QRZApiKey, func(n int) { st.setProgress(fmt.Sprintf("QRZ: %d QSO…", n)) })
			if err != nil {
				st.addLog(st.T("error", err.Error()), true, "qrz")
			} else {
				st.mu.Lock()
				st.srcQRZ = tag(recs, "qrz")
				st.mu.Unlock()
				expected, expOK = st.qrz.BookCount(s.QRZApiKey)
			}
		}
	} else {
		st.srcQRZ = nil
	}
	// LoTW
	if s.SrcLoTW && s.LoTWUser != "" && s.LoTWPassword != "" {
		st.setProgress("LoTW…")
		if recs, err := fetchLoTW(st.qrz.client, s.LoTWUser, s.LoTWPassword); err != nil {
			st.addLog(st.T("error", err.Error()), true, "qrz")
		} else {
			st.mu.Lock()
			st.srcLoTW = recs
			st.mu.Unlock()
		}
	} else if !s.SrcLoTW {
		st.srcLoTW = nil
	}
	// eQSL
	if s.SrcEQSL && s.EQSLUser != "" && s.EQSLPassword != "" {
		st.setProgress("eQSL…")
		if recs, err := fetchEQSL(st.qrz.client, s.EQSLUser, s.EQSLPassword, s.EQSLNick); err != nil {
			st.addLog(st.T("error", err.Error()), true, "qrz")
		} else {
			st.mu.Lock()
			st.srcEQSL = recs
			st.mu.Unlock()
		}
	} else if !s.SrcEQSL {
		st.srcEQSL = nil
	}
	// local ADIF file
	if s.SrcFile && strings.TrimSpace(s.FilePath) != "" {
		if recs, err := readADIFFile(strings.TrimSpace(s.FilePath)); err != nil {
			st.addLog(st.T("fileMissing", s.FilePath), true, "qrz")
		} else {
			st.mu.Lock()
			st.srcFile = recs
			st.mu.Unlock()
		}
	} else if !s.SrcFile {
		st.srcFile = nil
	}
	if s.SrcQRZ {
		count("QRZ", len(st.srcQRZ))
	}
	if s.SrcLoTW {
		count("LoTW", len(st.srcLoTW))
	}
	if s.SrcEQSL {
		count("eQSL", len(st.srcEQSL))
	}
	if s.SrcFile {
		count("ADIF", len(st.srcFile))
	}
	if s.SrcUDP || len(st.udp) > 0 {
		// UDP QSOs stay in the log even when listening is turned off
		count("UDP", len(st.udp))
	}

	st.rebuild()
	now := time.Now()
	st.mu.Lock()
	st.lastSync = &now
	n := len(st.qsos)
	st.mu.Unlock()
	st.addLog(st.T("syncedAll", n, strings.Join(parts, " · ")), false, "qrz")
	if expOK && expected != len(st.srcQRZ) {
		st.addLog(st.T("countMismatch", expected, len(st.srcQRZ)), true, "qrz")
	}
	st.save()
}

func (st *Store) TestQRZ() {
	if err := st.qrz.Status(st.cfg.Get().QRZApiKey); err != nil {
		st.addLog(st.T("error", err.Error()), true, "qrz")
	} else {
		st.addLog(st.T("qrzOK"), false, "qrz")
	}
}

// ---- e-mail lookup ----

func (st *Store) Lookup(list []QSO, force bool) {
	s := st.cfg.Get()
	if s.QRZUser == "" || s.QRZPassword == "" {
		st.addLog(st.T("noXml"), true, "qrz")
		return
	}
	seen := map[string]bool{}
	var calls []string
	st.mu.RLock()
	for _, q := range list {
		b := q.BaseCall()
		if seen[b] || st.emailLocked(q) != "" {
			continue
		}
		seen[b] = true
		if c, ok := st.contacts[b]; ok && !force && c.LookedUp != nil && time.Since(*c.LookedUp) < 7*24*time.Hour {
			continue
		}
		calls = append(calls, b)
	}
	st.mu.RUnlock()
	sort.Strings(calls)
	if len(calls) == 0 {
		return
	}
	for i, call := range calls {
		st.setProgress(fmt.Sprintf("Email %d/%d: %s", i+1, len(calls), call))
		c, err := st.qrz.Lookup(call, s.QRZUser, s.QRZPassword)
		if err != nil {
			st.addLog(st.T("error", call+": "+err.Error()), true, "qrz")
			break
		}
		st.mu.Lock()
		st.contacts[call] = c
		st.version++
		st.mu.Unlock()
		if c.Email != "" {
			st.addLog(st.T("emailFound", call), false, "qrz")
		} else {
			st.addLog(st.T("noEmail", call), false, "qrz")
		}
	}
	st.addLog(st.T("lookupDone"), false, "qrz")
	st.save()
}

// ---- sending ----

// mailSignature is added to every e-mail, after the user's text.
const mailSignature = "\n\n--\nThis QSL was created and sent automatically with QSL Manager by IU6CWS.\nFree download for macOS and Windows: https://github.com/iu6cws/QSL-Manager"

func (st *Store) fill(tpl string, qs []QSO) string {
	s := st.cfg.Get()
	st.mu.RLock()
	name := st.nameLocked(qs[0])
	st.mu.RUnlock()
	if f := strings.Fields(name); len(f) > 0 {
		name = strings.ToUpper(f[0][:1]) + strings.ToLower(f[0][1:])
	} else {
		name = "OM"
	}
	sorted := append([]QSO(nil), qs...)
	sort.Slice(sorted, func(i, j int) bool { return sorted[i].SortKey() < sorted[j].SortKey() })
	var lines []string
	for _, q := range sorted {
		l := "  " + q.CardDate() + "  " + q.DisplayTime() + " UTC  " + q.Band() + "  "
		if f := q.FreqMHz(); f != "" {
			l += f + " MHz  "
		}
		l += q.Mode()
		var rst []string
		if q.RSTRcvd() != "" {
			rst = append(rst, "R "+q.RSTRcvd())
		}
		if q.RST() != "" {
			rst = append(rst, "S "+q.RST())
		}
		if len(rst) > 0 {
			l += "  RST " + strings.Join(rst, "  ")
		}
		lines = append(lines, l)
	}
	return strings.NewReplacer("{CALL}", qs[0].Call(), "{NAME}", name, "{MYCALL}", s.MyCall,
		"{OPNAME}", s.OpName, "{QSOS}", strings.Join(lines, "\n")).Replace(tpl)
}

func (st *Store) attachments(qs []QSO) []Attachment {
	s := st.cfg.Get()
	var out []Attachment
	if s.UseFront {
		out = append(out, Attachment{Name: "QSL_" + s.MyCall + "_front.jpg", Data: encodeJPEG(renderFront(frontFor(st.dir, s))), Mime: "image/jpeg"})
	}
	groups := cardGroups(qs)
	for i, g := range groups {
		safe := strings.ReplaceAll(g[0].Call(), "/", "-")
		suffix := ""
		if len(groups) > 1 {
			suffix = fmt.Sprintf("_%d", i+1)
		}
		out = append(out, Attachment{Name: "QSL_" + s.MyCall + "_" + safe + suffix + ".jpg",
			Data: encodeJPEG(renderBack(st.cardData(g))), Mime: "image/jpeg"})
	}
	return out
}

func (st *Store) SendEmails(list []QSO, automatic bool) {
	s := st.cfg.Get()
	if !s.SMTPConfigured() {
		st.addLog(st.T("needSMTP"), true, "mail")
		return
	}
	var missing []QSO
	st.mu.RLock()
	for _, q := range list {
		if st.emailLocked(q) == "" {
			missing = append(missing, q)
		}
	}
	st.mu.RUnlock()
	if len(missing) > 0 && s.QRZUser != "" && s.QRZPassword != "" {
		st.Lookup(missing, false)
	}

	st.setBusy(true, "")
	defer st.setBusy(false, "")
	by := map[string][]QSO{}
	var calls []string
	for _, q := range list {
		if _, ok := by[q.Call()]; !ok {
			calls = append(calls, q.Call())
		}
		by[q.Call()] = append(by[q.Call()], q)
	}
	sort.Strings(calls)
	cfg := smtpConfig(s)
	sent := 0
	for _, call := range calls {
		if automatic && sent >= s.AutoMax {
			break
		}
		qs := by[call]
		st.mu.RLock()
		to := st.emailLocked(qs[0])
		st.mu.RUnlock()
		if to == "" {
			if !automatic {
				st.addLog(st.T("noEmail", call), true, "mail")
			}
			continue
		}
		st.setProgress("Email: " + call)
		err := sendSMTP(cfg, to, st.fill(s.EmailSubject, qs), st.fill(s.EmailBody, qs)+mailSignature, st.attachments(qs))
		if err != nil {
			msg := call + ": " + err.Error()
			if strings.Contains(err.Error(), "login") || strings.Contains(err.Error(), "535") {
				msg += st.T("loginHint")
			}
			st.addLog(st.T("error", msg), true, "mail")
			continue
		}
		st.addLog(st.T("sent", call, to), false, "mail")
		st.Mark(qs, "email")
		sent++
		if s.WriteBackQRZ {
			st.writeBack(qs, "E")
		}
	}
	st.save()
}

func (st *Store) SendTest() {
	s := st.cfg.Get()
	if !s.SMTPConfigured() {
		st.addLog(st.T("needSMTP"), true, "mail")
		return
	}
	q := newQSO(map[string]string{"call": "IZ0TEST", "qso_date": time.Now().UTC().Format("20060102"), "time_on": "1830",
		"band": "20m", "freq": "14.200", "mode": "SSB", "rst_sent": "59", "name": "Test", "app_qrzlog_logid": "0"})
	qs := []QSO{q}
	if err := sendSMTP(smtpConfig(s), strings.TrimSpace(s.FromEmail), st.fill(s.EmailSubject, qs), st.fill(s.EmailBody, qs)+mailSignature, st.attachments(qs)); err != nil {
		msg := err.Error()
		if strings.Contains(msg, "login") || strings.Contains(msg, "535") {
			msg += st.T("loginHint")
		}
		st.addLog(st.T("error", msg), true, "mail")
		return
	}
	st.addLog(st.T("testSent", s.FromEmail), false, "mail")
}

func (st *Store) writeBack(qs []QSO, via string) {
	key := st.cfg.Get().QRZApiKey
	for _, q := range qs {
		if q.F["app_qrzlog_logid"] == "" {
			continue // not a QRZ logbook record
		}
		if err := st.qrz.MarkSent(key, q.F, via); err != nil {
			st.addLog(st.T("error", "QRZ "+q.Call()+": "+err.Error()), true, "qrz")
		} else {
			st.addLog(st.T("writeBack", q.Call()), false, "qrz")
		}
	}
}

// ---- PDF ----

func (st *Store) PDF(list []QSO, a4 bool) ([]byte, int, error) {
	s := st.cfg.Get()
	groups := cardGroups(list)
	imgs := make([]image.Image, 0, len(groups))
	for _, g := range groups {
		imgs = append(imgs, renderBack(st.cardData(g)))
	}
	var front image.Image
	if s.UseFront {
		front = frontFor(st.dir, s)
	}
	data, err := buildPDF(front, imgs, a4)
	return data, len(groups), err
}

// ---- marking ----

func (st *Store) Mark(list []QSO, method string) {
	now := time.Now()
	st.mu.Lock()
	for _, q := range list {
		if method == "" {
			st.states[q.ID] = QSLState{}
		} else {
			st.states[q.ID] = QSLState{Sent: &now, Method: method}
		}
	}
	st.version++
	st.mu.Unlock()
	st.save()
}

func (st *Store) Ignore(list []QSO) {
	st.mu.Lock()
	for _, q := range list {
		st.states[q.ID] = QSLState{Ignored: true}
	}
	st.version++
	st.mu.Unlock()
	st.save()
}

func (st *Store) oldPending() []QSO {
	y, m, d := time.Now().Date()
	cutoff := time.Date(y, m, d, 0, 0, 0, 0, time.Local)
	honor := st.cfg.Get().HonorQRZSent
	st.mu.RLock()
	defer st.mu.RUnlock()
	var out []QSO
	for _, q := range st.qsos {
		if t, ok := q.Time(); ok && t.Before(cutoff) && st.statusLocked(q, honor).Pending() {
			out = append(out, q)
		}
	}
	return out
}

func (st *Store) MarkOld() int {
	old := st.oldPending()
	st.mu.Lock()
	for _, q := range old {
		t, ok := q.Time()
		if !ok {
			t = time.Now()
		}
		tt := t
		st.states[q.ID] = QSLState{Sent: &tt, Method: "manual"}
	}
	st.version++
	st.mu.Unlock()
	st.addLog(st.T("markedOld", len(old)), false, "ok")
	st.save()
	return len(old)
}

// ---- automatic mode ----

func (st *Store) autoLoop() {
	for {
		s := st.cfg.Get()
		wait := time.Duration(max(5, s.AutoInterval)) * time.Minute
		if s.AutoMode {
			st.runAutoCycle()
			next := time.Now().Add(wait)
			st.mu.Lock()
			st.nextAuto = &next
			st.version++
			st.mu.Unlock()
		} else {
			st.mu.Lock()
			st.nextAuto = nil
			st.mu.Unlock()
			wait = time.Hour
		}
		select {
		case <-time.After(wait):
		case <-st.autoKick:
		}
	}
}

func (st *Store) KickAuto() {
	select {
	case st.autoKick <- struct{}{}:
	default:
	}
}

func (st *Store) runAutoCycle() {
	st.addLog(st.T("autoStart"), false, "ok")
	st.Sync()
	s := st.cfg.Get()
	since := s.AutoSinceTime()
	st.mu.RLock()
	var targets []QSO
	for _, q := range st.qsos {
		if t, ok := q.Time(); ok && !t.Before(since) && st.statusLocked(q, s.HonorQRZSent).Pending() {
			targets = append(targets, q)
		}
	}
	st.mu.RUnlock()
	if len(targets) > 0 {
		st.SendEmails(targets, true)
	}
}
