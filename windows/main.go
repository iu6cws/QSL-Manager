package main

import (
	"flag"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"time"
)

const version = "1.1.0"
const port = 8747

func main() {
	noWindow := flag.Bool("no-window", false, "do not open the app window")
	dirFlag := flag.String("data", "", "data folder (default %APPDATA%\\QSLManager)")
	flag.Parse()

	url := fmt.Sprintf("http://127.0.0.1:%d/", port)
	ln, err := net.Listen("tcp", fmt.Sprintf("127.0.0.1:%d", port))
	if err != nil {
		// Already running: just show its window.
		if !*noWindow {
			openWindow(url, appDir())
		}
		return
	}

	dir := *dirFlag
	if dir == "" {
		dir = appDir()
	}
	os.MkdirAll(dir, 0o700)
	cfg := loadSettings(dir)
	st := newStore(dir, cfg)
	sv := &Server{st: st, cfg: cfg, quit: make(chan struct{})}
	go st.autoLoop()
	go st.udpLoop()
	go st.updateLoop()
	srv := &http.Server{Handler: sv.routes(), ReadHeaderTimeout: 10 * time.Second}
	go srv.Serve(ln)

	if !*noWindow {
		go func() {
			openWindow(url, dir) // returns when the window is closed (Edge app mode)
			if !cfg.Get().AutoMode {
				close(sv.quit)
			}
		}()
		if cfg.Get().QRZApiKey != "" && !cfg.Get().AutoMode {
			st.mu.RLock()
			empty := len(st.qsos) == 0
			st.mu.RUnlock()
			if empty {
				go st.Sync()
			}
		}
	}
	<-sv.quit
	st.save()
	srv.Close()
}

// openWindow opens the UI as an app window (Edge/Chrome --app) and waits for it to close.
func openWindow(url, dir string) {
	if runtime.GOOS != "windows" {
		if runtime.GOOS == "darwin" {
			exec.Command("open", url).Run()
		} else {
			exec.Command("xdg-open", url).Run()
		}
		select {} // keep running (testing only)
	}
	profile := filepath.Join(dir, "window")
	candidates := []string{
		filepath.Join(os.Getenv("ProgramFiles(x86)"), `Microsoft\Edge\Application\msedge.exe`),
		filepath.Join(os.Getenv("ProgramFiles"), `Microsoft\Edge\Application\msedge.exe`),
		filepath.Join(os.Getenv("LOCALAPPDATA"), `Microsoft\Edge\Application\msedge.exe`),
		filepath.Join(os.Getenv("ProgramFiles"), `Google\Chrome\Application\chrome.exe`),
		filepath.Join(os.Getenv("ProgramFiles(x86)"), `Google\Chrome\Application\chrome.exe`),
		filepath.Join(os.Getenv("LOCALAPPDATA"), `Google\Chrome\Application\chrome.exe`),
	}
	for _, exe := range candidates {
		if _, err := os.Stat(exe); err == nil {
			cmd := exec.Command(exe, "--app="+url, "--user-data-dir="+profile, "--window-size=1460,920",
				"--no-first-run", "--no-default-browser-check", "--disable-features=Translate")
			if err := cmd.Start(); err == nil {
				cmd.Wait()
				// Edge may hand the window to an already running instance: wait while the profile is in use.
				waitProfileClosed(profile)
				return
			}
		}
	}
	// Fallback: default browser; keep running until "Quit" is pressed in the page.
	openFile(url)
	select {}
}

func waitProfileClosed(profile string) {
	lock := filepath.Join(profile, "lockfile")
	for i := 0; i < 60*60*24*30; i++ {
		f, err := os.OpenFile(lock, os.O_RDWR, 0)
		if err == nil {
			f.Close()
			// On Windows the lockfile cannot be opened while the browser holds it.
			if _, err := os.Stat(lock); err != nil || runtime.GOOS == "windows" {
				return
			}
		} else if os.IsNotExist(err) {
			return
		}
		time.Sleep(2 * time.Second)
	}
}

func openFile(path string) {
	var cmd *exec.Cmd
	switch runtime.GOOS {
	case "windows":
		cmd = exec.Command("rundll32", "url.dll,FileProtocolHandler", path)
		hideConsole(cmd)
	case "darwin":
		cmd = exec.Command("open", path)
	default:
		cmd = exec.Command("xdg-open", path)
	}
	cmd.Start()
}
