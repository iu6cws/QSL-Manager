package main

import (
	"bytes"
	"crypto/tls"
	"encoding/base64"
	"fmt"
	"mime"
	"net"
	"net/smtp"
	"os"
	"strings"
	"time"
)

type Attachment struct {
	Name string
	Data []byte
	Mime string
}

func b64Lines(data []byte) string {
	s := base64.StdEncoding.EncodeToString(data)
	var sb strings.Builder
	for len(s) > 76 {
		sb.WriteString(s[:76] + "\r\n")
		s = s[76:]
	}
	sb.WriteString(s)
	return sb.String()
}

func buildMessage(fromName, from, to, subject, body string, att []Attachment) []byte {
	boundary := fmt.Sprintf("QSL-%d", time.Now().UnixNano())
	domain := "qslmanager.local"
	if i := strings.LastIndex(from, "@"); i >= 0 {
		domain = from[i+1:]
	}
	var b bytes.Buffer
	w := func(l string) { b.WriteString(l + "\r\n") }
	w("From: " + mime.BEncoding.Encode("UTF-8", fromName) + " <" + from + ">")
	w("To: <" + to + ">")
	w("Subject: " + mime.BEncoding.Encode("UTF-8", subject))
	w("Date: " + time.Now().Format(time.RFC1123Z))
	w(fmt.Sprintf("Message-ID: <%d@%s>", time.Now().UnixNano(), domain))
	w("MIME-Version: 1.0")
	w("X-Mailer: QSL Manager (Windows)")
	w("Content-Type: multipart/mixed; boundary=\"" + boundary + "\"")
	w("")
	w("--" + boundary)
	w("Content-Type: text/plain; charset=UTF-8")
	w("Content-Transfer-Encoding: base64")
	w("")
	w(b64Lines([]byte(strings.ReplaceAll(strings.ReplaceAll(body, "\r\n", "\n"), "\n", "\r\n"))))
	for _, a := range att {
		w("--" + boundary)
		w("Content-Type: " + a.Mime + "; name=\"" + a.Name + "\"")
		w("Content-Transfer-Encoding: base64")
		w("Content-Disposition: attachment; filename=\"" + a.Name + "\"")
		w("")
		w(b64Lines(a.Data))
	}
	w("--" + boundary + "--")
	return b.Bytes()
}

type SMTPConfig struct {
	Host, User, Password, From, FromName, Security string
	Port                                           int
}

func smtpConfig(s Settings) SMTPConfig {
	host := strings.TrimSpace(s.SMTPHost)
	pass := strings.TrimSpace(s.SMTPPassword)
	lh := strings.ToLower(host)
	if strings.Contains(lh, "gmail") || strings.Contains(lh, "google") {
		pass = strings.NewReplacer(" ", "", " ", "").Replace(pass)
	}
	return SMTPConfig{Host: host, Port: s.SMTPPort, Security: s.SMTPSecurity, User: strings.TrimSpace(s.SMTPUser),
		Password: pass, From: strings.TrimSpace(s.FromEmail), FromName: s.FromName}
}

func sendSMTP(c SMTPConfig, to, subject, body string, att []Attachment) error {
	addr := net.JoinHostPort(c.Host, fmt.Sprint(c.Port))
	dialer := &net.Dialer{Timeout: 30 * time.Second}
	tlsCfg := &tls.Config{ServerName: c.Host, InsecureSkipVerify: os.Getenv("QSLM_INSECURE_TLS") == "1"}
	var cl *smtp.Client
	if c.Security == "ssl" {
		conn, err := tls.DialWithDialer(dialer, "tcp", addr, tlsCfg)
		if err != nil {
			return err
		}
		conn.SetDeadline(time.Now().Add(90 * time.Second))
		if cl, err = smtp.NewClient(conn, c.Host); err != nil {
			return err
		}
	} else {
		conn, err := dialer.Dial("tcp", addr)
		if err != nil {
			return err
		}
		conn.SetDeadline(time.Now().Add(90 * time.Second))
		if cl, err = smtp.NewClient(conn, c.Host); err != nil {
			return err
		}
		if err = cl.StartTLS(tlsCfg); err != nil {
			return err
		}
	}
	defer cl.Close()
	if err := cl.Auth(smtp.PlainAuth("", c.User, c.Password, c.Host)); err != nil {
		return fmt.Errorf("login: %v", err)
	}
	if err := cl.Mail(c.From); err != nil {
		return err
	}
	if err := cl.Rcpt(to); err != nil {
		return err
	}
	wc, err := cl.Data()
	if err != nil {
		return err
	}
	if _, err = wc.Write(buildMessage(c.FromName, c.From, to, subject, body, att)); err != nil {
		return err
	}
	if err = wc.Close(); err != nil {
		return err
	}
	return cl.Quit()
}
