package main

import (
	"image/png"
	"os"
	"testing"

	"github.com/fogleman/gg"
)

func TestCountryForCall(t *testing.T) {
	cases := map[string]string{
		"IU6CWS": "IT", "iu6cws/p": "IT", "IS0ABC": "IT", "IT9XYZ": "IT", "YO2LFN": "RO", "DL1ABC": "DE",
		"EA8/IU6CWS": "ES", "M/IU6CWS": "GB", "IU6CWS/M": "IT", "IU6CWS/HB0": "LI", "HB9XYZ": "CH",
		"K1ABC": "US", "W1AW": "US", "VE3ABC": "CA", "JA1XYZ": "JP", "BV2A": "TW", "BY1AA": "CN",
		"2E0ABC": "GB", "GM4XYZ": "GB", "SP1F": "PL", "OK1A": "CZ", "OM3A": "SK", "UA3A": "RU", "UR5A": "UA",
		"9A1A": "HR", "S51A": "SI", "VK2A": "AU", "ZL1A": "NZ", "PY2A": "BR", "LU1A": "AR", "XYZ": "",
		"": "", "T70A": "SM", "OH2A": "FI", "OZ1A": "DK", "LA1A": "NO", "SM5A": "SE", "TF3A": "IS",
	}
	for call, want := range cases {
		if got := countryForCall(call); got != want {
			t.Errorf("%q: got %q want %q", call, got, want)
		}
	}
}

func TestFlagSheet(t *testing.T) {
	cols := 10
	rows := (len(flagCountries) + cols - 1) / cols
	dc := gg.NewContext(cols*130, rows*90)
	dc.SetRGB(0.95, 0.92, 0.86)
	dc.Clear()
	for i, c := range flagCountries {
		x, y := float64(i%cols*130+10), float64(i/cols*90+8)
		drawFlag(dc, c.Code, x, y, 108, 68)
		dc.SetRGB(0, 0, 0)
		dc.DrawString(c.Code+" "+c.EN, x, y+80)
	}
	f, _ := os.Create("/tmp/flags.png")
	png.Encode(f, dc.Image())
	f.Close()
}
