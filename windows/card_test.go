package main

import (
	"image"
	"os"
	"testing"
)

func TestRender(t *testing.T) {
	s := defaultSettings()
	qs := []QSO{
		newQSO(map[string]string{"call": "SP1F", "qso_date": "20261204", "time_on": "1929", "band": "40m", "freq": "7.076", "mode": "FT8", "rst_sent": "-06", "rst_rcvd": "-09", "app_qrzlog_logid": "1"}),
		newQSO(map[string]string{"call": "SP1F", "qso_date": "20261205", "time_on": "0812", "band": "20m", "freq": "14.074", "mode": "MFSK", "submode": "FT4", "rst_sent": "-10", "rst_rcvd": "-04", "app_qrzlog_logid": "2"}),
	}
	os.WriteFile("/tmp/back.jpg", encodeJPEG(renderBack(CardData{S: s, ToCall: "SP1F", ToName: "Zibi Kaźmierczak", QSOs: qs})), 0o644)
	os.WriteFile("/tmp/front.jpg", encodeJPEG(renderFront(frontImage("/nonexistent"))), 0o644)
	data, err := buildPDF(frontImage("/nonexistent"), []image.Image{renderBack(CardData{S: s, ToCall: "SP1F", QSOs: qs})}, true)
	if err != nil {
		t.Fatal(err)
	}
	os.WriteFile("/tmp/qsl.pdf", data, 0o644)
}
