package main

import (
	"sort"
	"strconv"
	"strings"
)

// parseADIF parses ADIF text into records with lowercase field names.
// Lengths are UTF-8 bytes (as QRZ.com uses); when a length does not land on the
// next tag the value is extended up to the next "<".
func parseADIF(text string) []map[string]string {
	b := []byte(text)
	n := len(b)
	var recs []map[string]string
	cur := map[string]string{}
	isSpace := func(c byte) bool { return c == ' ' || c == '\t' || c == '\n' || c == '\r' }
	i := 0
	for i < n {
		if b[i] != '<' {
			i++
			continue
		}
		j := i + 1
		for j < n && b[j] != '>' {
			j++
		}
		if j >= n {
			break
		}
		parts := strings.Split(string(b[i+1:j]), ":")
		name := strings.ToLower(strings.TrimSpace(parts[0]))
		i = j + 1
		switch name {
		case "eor":
			if len(cur) > 0 {
				recs = append(recs, cur)
			}
			cur = map[string]string{}
			continue
		case "eoh":
			cur = map[string]string{}
			continue
		}
		if len(parts) < 2 {
			continue
		}
		l, err := strconv.Atoi(strings.TrimSpace(parts[1]))
		if err != nil || l < 0 {
			continue
		}
		end := i + l
		if end > n {
			end = n
		}
		k := end
		for k < n && isSpace(b[k]) {
			k++
		}
		if k < n && b[k] != '<' {
			m := i
			for m < n && b[m] != '<' {
				m++
			}
			end = m
			for end > i && isSpace(b[end-1]) {
				end--
			}
		} else {
			for end < n && b[end]&0xC0 == 0x80 {
				end++
			}
		}
		cur[name] = string(b[i:end])
		i = end
	}
	if len(cur) > 0 && cur["call"] != "" {
		recs = append(recs, cur)
	}
	return recs
}

func adifRecord(f map[string]string) string {
	keys := make([]string, 0, len(f))
	for k, v := range f {
		if v != "" {
			keys = append(keys, k)
		}
	}
	sort.Strings(keys)
	var sb strings.Builder
	for _, k := range keys {
		v := f[k]
		sb.WriteString("<" + k + ":" + strconv.Itoa(len(v)) + ">" + v + " ")
	}
	sb.WriteString("<eor>")
	return sb.String()
}
