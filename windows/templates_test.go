package main

import (
	"os"
	"testing"
)

func TestTemplates(t *testing.T) {
	s := defaultSettings()
	s.MyCall, s.OpName, s.QTHLine, s.LocatorLine, s.ZonesLine = "IU6CWS", "Damian", "Cupello (CH) – Italy", "JN72IB · 330 m a.s.l.", "CQ 15 · ITU 28"
	s.StationLine, s.AntennaLine, s.Footer, s.Slogan = "Yaesu FTDX101MP · Icom IC-7300 · SPE Expert", "LZA10-5 · Windom 40/80 m", "73 de Damian", "Good DX!"
	qs := []QSO{
		newQSO(map[string]string{"call": "YO2LFN", "qso_date": "20261204", "time_on": "1929", "band": "40m", "freq": "7.076", "mode": "FT8", "rst_sent": "-06", "rst_rcvd": "-09", "app_qrzlog_logid": "1"}),
		newQSO(map[string]string{"call": "YO2LFN", "qso_date": "20261205", "time_on": "0812", "band": "20m", "freq": "14.200", "mode": "SSB", "rst_sent": "59", "rst_rcvd": "57", "app_qrzlog_logid": "2"}),
	}
	for _, st := range []string{"vintage", "dx", "xmas"} {
		s.CardStyle = st
		os.WriteFile("/tmp/t_"+st+"_back.jpg", encodeJPEG(renderBack(CardData{S: s, ToCall: "YO2LFN", ToName: "Ion Popescu", QSOs: qs})), 0o644)
		os.WriteFile("/tmp/t_"+st+"_front.jpg", encodeJPEG(renderFront(frontFor("/nonexistent", s))), 0o644)
	}
}
