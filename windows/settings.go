package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

type Settings struct {
	Language     string `json:"language"`
	HonorQRZSent bool   `json:"honorQRZSent"`

	QRZApiKey    string `json:"-"`
	QRZUser      string `json:"qrzUser"`
	QRZPassword  string `json:"-"`
	WriteBackQRZ bool   `json:"writeBackQRZ"`

	MyCall      string `json:"myCall"`
	OpName      string `json:"opName"`
	HeaderLine  string `json:"headerLine"`
	QTHLine     string `json:"qthLine"`
	LocatorLine string `json:"locatorLine"`
	ZonesLine   string `json:"zonesLine"`
	StationLine string `json:"stationLine"`
	AntennaLine string `json:"antennaLine"`
	Footer      string `json:"footer"`
	Slogan      string `json:"slogan"`
	Tagline     string `json:"tagline"`
	AccentHex   string `json:"accentHex"`
	UseFront    bool   `json:"useFront"`

	FromName     string `json:"fromName"`
	FromEmail    string `json:"fromEmail"`
	SMTPHost     string `json:"smtpHost"`
	SMTPPort     int    `json:"smtpPort"`
	SMTPSecurity string `json:"smtpSecurity"` // ssl | starttls
	SMTPUser     string `json:"smtpUser"`
	SMTPPassword string `json:"-"`
	EmailSubject string `json:"emailSubject"`
	EmailBody    string `json:"emailBody"`

	AutoMode     bool   `json:"autoMode"`
	AutoInterval int    `json:"autoInterval"`
	AutoSince    string `json:"autoSince"` // YYYY-MM-DD
	AutoMax      int    `json:"autoMax"`
}

type secrets struct {
	QRZApiKey    string `json:"qrzApiKey"`
	QRZPassword  string `json:"qrzPassword"`
	SMTPPassword string `json:"smtpPassword"`
}

const defaultBody = `Dear {NAME},

thank you very much for our QSO! Attached you will find my QSL card confirming our contact:

{QSOS}

Hope to meet you again on the air.

73 de {OPNAME} {MYCALL}`

func defaultSettings() Settings {
	return Settings{
		Language: "it", HonorQRZSent: true,
		QRZUser: "IU6CWS",
		MyCall:  "IU6CWS", OpName: "Damian",
		HeaderLine:  "ITALIAN AMATEUR RADIO STATION",
		QTHLine:     "Cupello (CH) – Italia",
		LocatorLine: "Locator JN72IB · 330 m a.s.l.",
		ZonesLine:   "CQ Zone 15 · ITU Zone 28",
		StationLine: "Rig: Yaesu FTDX101MP · Icom IC-7300 · Amp: SPE Expert 1.5K-FA",
		AntennaLine: "Ant: LZA10-5 · Windom 40/80 m",
		Footer:      "73 de Damian",
		Slogan:      "From Abruzzo to the World!",
		Tagline:     "HF • DX • FRIENDSHIP • WORLDWIDE",
		AccentHex:   "#8B1E1E",
		UseFront:    true,
		FromName:    "Damian IU6CWS",
		SMTPHost:    "smtp.gmail.com", SMTPPort: 465, SMTPSecurity: "ssl",
		EmailSubject: "QSL {MYCALL} - {CALL}",
		EmailBody:    defaultBody,
		AutoInterval: 15,
		AutoSince:    time.Now().Format("2006-01-02"),
		AutoMax:      20,
	}
}

type SettingsStore struct {
	mu  sync.RWMutex
	s   Settings
	dir string
}

func appDir() string {
	base := os.Getenv("APPDATA")
	if base == "" {
		base, _ = os.UserConfigDir()
	}
	if base == "" {
		base = "."
	}
	d := filepath.Join(base, "QSLManager")
	os.MkdirAll(d, 0o700)
	return d
}

func loadSettings(dir string) *SettingsStore {
	st := &SettingsStore{s: defaultSettings(), dir: dir}
	if data, err := os.ReadFile(filepath.Join(dir, "settings.json")); err == nil {
		json.Unmarshal(data, &st.s)
	}
	if data, err := os.ReadFile(filepath.Join(dir, "secrets.bin")); err == nil {
		if plain, err := unprotect(data); err == nil {
			var sec secrets
			if json.Unmarshal(plain, &sec) == nil {
				st.s.QRZApiKey, st.s.QRZPassword, st.s.SMTPPassword = sec.QRZApiKey, sec.QRZPassword, sec.SMTPPassword
			}
		}
	}
	return st
}

func (st *SettingsStore) Get() Settings {
	st.mu.RLock()
	defer st.mu.RUnlock()
	return st.s
}

func (st *SettingsStore) Set(s Settings) error {
	st.mu.Lock()
	st.s = s
	st.mu.Unlock()
	data, _ := json.MarshalIndent(s, "", "  ")
	if err := os.WriteFile(filepath.Join(st.dir, "settings.json"), data, 0o600); err != nil {
		return err
	}
	sec, _ := json.Marshal(secrets{s.QRZApiKey, s.QRZPassword, s.SMTPPassword})
	enc, err := protect(sec)
	if err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(st.dir, "secrets.bin"), enc, 0o600)
}

func (s Settings) SMTPConfigured() bool {
	return s.SMTPHost != "" && s.SMTPUser != "" && s.SMTPPassword != "" && s.FromEmail != ""
}

func (s Settings) AutoSinceTime() time.Time {
	t, err := time.ParseInLocation("2006-01-02", strings.TrimSpace(s.AutoSince), time.Local)
	if err != nil {
		y, m, d := time.Now().Date()
		return time.Date(y, m, d, 0, 0, 0, 0, time.Local)
	}
	return t
}
