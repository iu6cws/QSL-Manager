package main

import (
	"fmt"
	"strings"
	"time"
)

type QSO struct {
	ID string            `json:"id"`
	F  map[string]string `json:"f"`
}

func newQSO(f map[string]string) QSO {
	return QSO{ID: qsoKey(f), F: f}
}

func (q QSO) Call() string     { return strings.ToUpper(q.F["call"]) }
func (q QSO) BaseCall() string { return baseCall(q.Call()) }
func (q QSO) Band() string     { return strings.ToLower(q.F["band"]) }
func (q QSO) Mode() string {
	if s := q.F["submode"]; s != "" {
		return strings.ToUpper(s)
	}
	return strings.ToUpper(q.F["mode"])
}
func (q QSO) RST() string     { return q.F["rst_sent"] }
func (q QSO) RSTRcvd() string { return q.F["rst_rcvd"] }
func (q QSO) Name() string    { return q.F["name"] }
func (q QSO) SortKey() string { return q.F["qso_date"] + q.F["time_on"] }
func (q QSO) AdifEmail() string {
	e := strings.TrimSpace(q.F["email"])
	if strings.Contains(e, "@") {
		return e
	}
	return ""
}

func (q QSO) FreqMHz() string {
	var f float64
	if _, err := fmt.Sscanf(q.F["freq"], "%g", &f); err != nil || f == 0 {
		return ""
	}
	return fmt.Sprintf("%.3f", f)
}

func (q QSO) DisplayDate() string {
	d := q.F["qso_date"]
	if len(d) != 8 {
		return d
	}
	return d[6:8] + "/" + d[4:6] + "/" + d[0:4]
}

func (q QSO) CardDate() string {
	d := q.F["qso_date"]
	months := []string{"JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"}
	var m int
	if len(d) != 8 {
		return d
	}
	fmt.Sscanf(d[4:6], "%d", &m)
	if m < 1 || m > 12 {
		return d
	}
	return d[6:8] + " " + months[m-1] + " " + d[0:4]
}

func (q QSO) DisplayTime() string {
	t := q.F["time_on"]
	if len(t) < 4 {
		return t
	}
	return t[0:2] + ":" + t[2:4]
}

func (q QSO) Time() (time.Time, bool) {
	t := (q.F["time_on"] + "0000")[:4]
	v, err := time.Parse("200601021504", q.F["qso_date"]+t)
	return v, err == nil
}

func (q QSO) Confirmed() bool {
	return strings.EqualFold(q.F["app_qrzlog_status"], "C") || strings.EqualFold(q.F["qsl_rcvd"], "Y") ||
		strings.EqualFold(q.F["lotw_qsl_rcvd"], "Y") || strings.EqualFold(q.F["eqsl_qsl_rcvd"], "Y")
}

// Sources returns the log sources the QSO comes from (qrz, lotw, eqsl, file, udp).
func (q QSO) Sources() string {
	if s := q.F["app_qslm_src"]; s != "" {
		return s
	}
	return "qrz"
}

func (q QSO) QRZMarkedSent() bool { return strings.EqualFold(q.F["qsl_sent"], "Y") }

func baseCall(c string) string {
	best := ""
	for _, p := range strings.Split(strings.ToUpper(c), "/") {
		if len(p) > len(best) {
			best = p
		}
	}
	if best == "" {
		return strings.ToUpper(c)
	}
	return best
}

type QSLState struct {
	Sent    *time.Time `json:"sent,omitempty"`
	Method  string     `json:"method,omitempty"` // email | print | manual
	Ignored bool       `json:"ignored,omitempty"`
}

type Contact struct {
	Email    string     `json:"email,omitempty"`
	Name     string     `json:"name,omitempty"`
	LookedUp *time.Time `json:"lookedUp,omitempty"`
}

type LogEntry struct {
	T    time.Time `json:"t"`
	Text string    `json:"text"`
	Err  bool      `json:"err,omitempty"`
	Kind string    `json:"kind,omitempty"` // mail | qrz | print | ok
}

// Status codes: pending, email, print, manual, qrz, ignored
type Status struct {
	Code string
	Date *time.Time
}

func (s Status) Pending() bool { return s.Code == "pending" }

var filters = []string{"pending", "noEmail", "sentEmail", "sentPrint", "sentQRZ", "ignored", "all"}
