package main

import (
	"strings"

	"github.com/fogleman/gg"
)

// callSuffixes are portable/operating suffixes that are never a country prefix
// when they come after the callsign ("IU6CWS/P", "IU6CWS/QRP").
var callSuffixes = map[string]bool{
	"P": true, "M": true, "MM": true, "AM": true, "QRP": true, "A": true, "B": true, "LH": true, "R": true, "J": true,
}

// basePrefixPart returns the part of a callsign that carries the country prefix
// ("EA8/IU6CWS" → "EA8", "M/IU6CWS" → "M", "IU6CWS/P" → "IU6CWS", "IU6CWS/HB0" → "HB0").
func basePrefixPart(call string) string {
	call = strings.ToUpper(strings.TrimSpace(call))
	parts := strings.Split(call, "/")
	best := ""
	for i, p := range parts {
		if p == "" {
			continue
		}
		if i > 0 && (callSuffixes[p] || (len(p) == 1 && p[0] >= '0' && p[0] <= '9')) {
			continue
		}
		if best == "" || len(p) < len(best) {
			best = p
		}
	}
	return best
}

// countryForCall returns the ISO country code for a callsign ("" if unknown).
func countryForCall(call string) string {
	p := basePrefixPart(call)
	for n := min(len(p), 4); n > 0; n-- {
		if c, ok := callPrefixes[p[:n]]; ok {
			return c
		}
	}
	return ""
}

// flagCode resolves the flag to draw on the card: automatic from the callsign,
// a country chosen in the settings, or "" for none.
func flagCode(s Settings) string {
	switch s.FlagCountry {
	case "", "auto":
		return countryForCall(s.MyCall)
	case "none":
		return ""
	default:
		if _, ok := flagShapes[s.FlagCountry]; ok {
			return s.FlagCountry
		}
		return countryForCall(s.MyCall)
	}
}

// flagName returns the country name in the interface language.
func flagName(code, lang string) string {
	for _, c := range flagCountries {
		if c.Code == code {
			if lang == "en" {
				return c.EN
			}
			return c.IT
		}
	}
	return ""
}

// drawFlag paints the flag of code into the box (x,y,w,h) in device pixels.
func drawFlag(dc *gg.Context, code string, x, y, w, h float64) bool {
	shapes, ok := flagShapes[code]
	if !ok {
		return false
	}
	dc.Push()
	dc.DrawRectangle(x, y, w, h)
	dc.Clip()
	for _, s := range shapes {
		dc.SetColor(hexColor(s.C, 1))
		v := s.V
		switch s.K {
		case 'r':
			// a hair of overlap avoids seams between stripes
			dc.DrawRectangle(x+v[0]*w-0.3, y+v[1]*h-0.3, v[2]*w+0.6, v[3]*h+0.6)
			dc.Fill()
		case 'c':
			dc.DrawCircle(x+v[0]*w, y+v[1]*h, v[2]*h)
			dc.Fill()
		case 'l':
			dc.SetLineWidth(v[4] * h)
			dc.SetLineCapButt()
			dc.DrawLine(x+v[0]*w, y+v[1]*h, x+v[2]*w, y+v[3]*h)
			dc.Stroke()
		case 'p':
			for i := 0; i+1 < len(v); i += 2 {
				if i == 0 {
					dc.MoveTo(x+v[i]*w, y+v[i+1]*h)
				} else {
					dc.LineTo(x+v[i]*w, y+v[i+1]*h)
				}
			}
			dc.ClosePath()
			dc.Fill()
		}
	}
	dc.ResetClip()
	dc.Pop()
	return true
}
