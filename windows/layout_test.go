package main

import (
	"image"
	"os"
	"testing"
)

func TestLayout4(t *testing.T) {
	s := defaultSettings()
	var backs []image.Image
	for _, c := range []string{"SP1F", "DK9BM", "G1TPL"} {
		q := newQSO(map[string]string{"call": c, "qso_date": "20261204", "time_on": "1929", "band": "40m", "freq": "7.076", "mode": "FT8", "rst_sent": "-06"})
		backs = append(backs, renderBack(CardData{S: s, ToCall: c, QSOs: []QSO{q}}))
	}
	data, err := buildPDF(frontImage("/x"), backs, true)
	if err != nil {
		t.Fatal(err)
	}
	os.WriteFile("/tmp/qsl4.pdf", data, 0o644)
}
