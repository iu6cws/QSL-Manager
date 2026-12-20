package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"regexp"
	"strconv"
	"strings"
	"time"
)

// appVersion is the version of this Windows build (keep it equal to the zip name of the release).
const appVersion = "1.2.0"

const (
	releasesAPI  = "https://api.github.com/repos/iu6cws/QSL-Manager/releases/latest"
	releasesPage = "https://github.com/iu6cws/QSL-Manager/releases"
)

// UpdateInfo describes a newer release found on GitHub.
type UpdateInfo struct {
	Version string `json:"version"`
	URL     string `json:"url"`
}

// One GitHub release holds both platforms, so the version is read from the
// Windows zip name (QSLManager-1.2.0-Windows-x64.zip), falling back to the tag.
var winAssetVersion = regexp.MustCompile(`(?i)QSLManager-(\d+(?:\.\d+)*)-Windows`)

// newerVersion reports whether a is a higher version than b ("1.10.0" > "1.9.2").
func newerVersion(a, b string) bool {
	pa := strings.Split(strings.TrimPrefix(strings.TrimSpace(a), "v"), ".")
	pb := strings.Split(strings.TrimPrefix(strings.TrimSpace(b), "v"), ".")
	for i := 0; i < max(len(pa), len(pb)); i++ {
		var x, y int
		if i < len(pa) {
			x, _ = strconv.Atoi(pa[i])
		}
		if i < len(pb) {
			y, _ = strconv.Atoi(pb[i])
		}
		if x != y {
			return x > y
		}
	}
	return false
}

func fetchLatestRelease() (UpdateInfo, error) {
	req, _ := http.NewRequest("GET", releasesAPI, nil)
	req.Header.Set("Accept", "application/vnd.github+json")
	req.Header.Set("User-Agent", "QSLManager/"+appVersion)
	resp, err := (&http.Client{Timeout: 15 * time.Second}).Do(req)
	if err != nil {
		return UpdateInfo{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return UpdateInfo{}, fmt.Errorf("GitHub HTTP %d", resp.StatusCode)
	}
	var rel struct {
		Tag     string `json:"tag_name"`
		HTMLURL string `json:"html_url"`
		Draft   bool   `json:"draft"`
		Pre     bool   `json:"prerelease"`
		Assets  []struct {
			Name string `json:"name"`
		} `json:"assets"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&rel); err != nil {
		return UpdateInfo{}, err
	}
	info := UpdateInfo{Version: strings.TrimPrefix(rel.Tag, "v"), URL: rel.HTMLURL}
	for _, a := range rel.Assets {
		if m := winAssetVersion.FindStringSubmatch(a.Name); m != nil {
			info.Version = m[1]
			break
		}
	}
	if !strings.HasPrefix(info.URL, releasesPage) {
		info.URL = releasesPage
	}
	return info, nil
}

// checkUpdate looks for a newer release; manual checks always report the result in the log.
func (st *Store) checkUpdate(manual bool) {
	if !manual && !st.cfg.Get().CheckUpdates {
		return
	}
	info, err := fetchLatestRelease()
	if err != nil {
		if manual {
			st.addLog(st.T("updErr", err.Error()), true, "upd")
		}
		return
	}
	if newerVersion(info.Version, appVersion) {
		st.mu.Lock()
		already := st.update.Version == info.Version
		st.update = info
		st.version++
		st.mu.Unlock()
		if !already || manual {
			st.addLog(st.T("updAvail", info.Version), false, "upd")
		}
	} else if manual {
		st.addLog(st.T("updNone", appVersion), false, "upd")
	}
}

// updateLoop checks shortly after start and then once a day.
func (st *Store) updateLoop() {
	time.Sleep(8 * time.Second)
	for {
		st.checkUpdate(false)
		time.Sleep(24 * time.Hour)
	}
}
