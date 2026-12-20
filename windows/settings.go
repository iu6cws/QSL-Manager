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
	FlagCountry string `json:"flagCountry"` // "" auto (from callsign) | ISO code | "none"
	UseFront    bool   `json:"useFront"`
	CardStyle   string `json:"cardStyle"` // "vintage" | "dx" | "xmas"

	FromName     string `json:"fromName"`
	FromEmail    string `json:"fromEmail"`
	SMTPHost     string `json:"smtpHost"`
	SMTPPort     int    `json:"smtpPort"`
	SMTPSecurity string `json:"smtpSecurity"` // ssl | starttls
	SMTPUser     string `json:"smtpUser"`
	SMTPPassword string `json:"-"`
	EmailSubject string `json:"emailSubject"`
	EmailBody    string `json:"emailBody"`

	SrcQRZ       bool   `json:"srcQRZ"`
	SrcLoTW      bool   `json:"srcLoTW"`
	LoTWUser     string `json:"lotwUser"`
	LoTWPassword string `json:"-"`
	SrcEQSL      bool   `json:"srcEQSL"`
	EQSLUser     string `json:"eqslUser"`
	EQSLPassword string `json:"-"`
	EQSLNick     string `json:"eqslNick"`
	SrcFile      bool   `json:"srcFile"`
	FilePath     string `json:"filePath"`
	SrcUDP       bool   `json:"srcUDP"`
	UDPPort      int    `json:"udpPort"`

	AutoMode     bool   `json:"autoMode"`
	AutoInterval int    `json:"autoInterval"`
	AutoSince    string `json:"autoSince"` // YYYY-MM-DD
	AutoMax      int    `json:"autoMax"`

	CheckUpdates bool `json:"checkUpdates"`
}

type secrets struct {
	QRZApiKey    string `json:"qrzApiKey"`
	QRZPassword  string `json:"qrzPassword"`
	SMTPPassword string `json:"smtpPassword"`
	LoTWPassword string `json:"lotwPassword"`
	EQSLPassword string `json:"eqslPassword"`
}

const defaultBody = `Dear {NAME},

thank you very much for our QSO! Attached you will find my QSL card confirming our contact:

{QSOS}

Hope to meet you again on the air.

73 de {OPNAME} {MYCALL}`

func defaultSettings() Settings {
	return Settings{
		Language: "it", HonorQRZSent: true,
		QRZUser: "",
		MyCall:  "", OpName: "",
		HeaderLine:  "ITALIAN AMATEUR RADIO STATION",
		QTHLine:     "",
		LocatorLine: "",
		ZonesLine:   "",
		StationLine: "",
		AntennaLine: "",
		Footer:      "",
		Slogan:      "",
		Tagline:     "HF • DX • FRIENDSHIP • WORLDWIDE",
		AccentHex:   "#8B1E1E",
		UseFront:    true,
		CardStyle:   "vintage",
		FromName:    "",
		SMTPHost:    "smtp.gmail.com", SMTPPort: 465, SMTPSecurity: "ssl",
		EmailSubject: "QSL {MYCALL} - {CALL}",
		EmailBody:    defaultBody,
		SrcQRZ:       true, LoTWUser: "", EQSLUser: "", UDPPort: 2333,
		AutoInterval: 15,
		AutoSince:    time.Now().Format("2006-01-02"),
		AutoMax:      20,
		CheckUpdates: true,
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
				st.s.LoTWPassword, st.s.EQSLPassword = sec.LoTWPassword, sec.EQSLPassword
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
	sec, _ := json.Marshal(secrets{s.QRZApiKey, s.QRZPassword, s.SMTPPassword, s.LoTWPassword, s.EQSLPassword})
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
