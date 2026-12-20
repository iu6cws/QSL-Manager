package main

import (
	"image"
	"image/color"
	"math"
	"strings"

	"github.com/fogleman/gg"
)

// Card templates: "vintage" (classic: your illustration + parchment back),
// "dx" (night sky, globe and tower) and "xmas" (Christmas).
// Fronts of the dx/xmas templates are drawn with the station data; the classic
// template keeps the front illustration chosen in the settings.

type cardTheme struct {
	Paper, Ink, Band, BandText, Call, ToCall, Accent, Row1, Row2, Border1, Border2 string
	Script                                                                         func(s Settings) string
	Decorate                                                                       func(p painter)
}

var cardThemes = map[string]cardTheme{
	"dx": {
		Paper: "#F3F6FA", Ink: "#18222E", Band: "#0F2747", BandText: "#CFE3F7", Call: "#FFFFFF", ToCall: "#0F2747",
		Accent: "#1F5FA8", Row1: "#FFFFFF", Row2: "#E6EEF7", Border1: "#0F2747", Border2: "#6FA8DC",
		Script:   func(s Settings) string { return s.Slogan },
		Decorate: decorateDXBack,
	},
	"xmas": {
		Paper: "#FBF7EE", Ink: "#2A2320", Band: "", BandText: "#2A2320", Call: "#B3122E", ToCall: "#B3122E",
		Accent: "#1E6B3A", Row1: "#FFFFFF", Row2: "#EEF5EF", Border1: "#B3122E", Border2: "#1E6B3A",
		Script:   func(Settings) string { return "Merry Christmas & 73" },
		Decorate: decorateXmasBack,
	},
}

// frontFor returns the front image for the chosen template.
func frontFor(dir string, s Settings) image.Image {
	switch s.CardStyle {
	case "dx":
		return renderFrontDX(s)
	case "xmas":
		return renderFrontXmas(s)
	}
	return frontImage(dir)
}

// lcg is a tiny deterministic random generator (same sequence on macOS).
type lcg uint32

func (r *lcg) next() float64 {
	*r = lcg((uint64(*r)*1103515245 + 12345) % 2147483648)
	return float64(*r) / 2147483648
}

func hc(h string) color.NRGBA            { return hexColor(h, 1) }
func ha(h string, a float64) color.NRGBA { return hexColor(h, a) }

// ---------------------------------------------------------------- themed back

func renderThemedBack(cd CardData, th cardTheme) image.Image {
	s := cd.S
	dc := gg.NewContext(int(cardW*scale), int(cardH*scale))
	p := painter{dc}
	ink := hc(th.Ink)

	dc.SetColor(hc(th.Paper))
	dc.Clear()
	if th.Band != "" {
		dc.SetColor(hc(th.Band))
		p.roundRect(20, 20, 660, 132, 8)
		dc.Fill()
	}
	th.Decorate(p)

	dc.SetColor(hc(th.Border1))
	dc.SetLineWidth(p.u(3))
	p.roundRect(9, 9, 682, 432, 12)
	dc.Stroke()
	dc.SetColor(hc(th.Border2))
	dc.SetLineWidth(p.u(1))
	p.roundRect(14.5, 14.5, 671, 421, 9)
	dc.Stroke()

	bandText := hc(th.BandText)
	p.tracked(strings.ToUpper(s.HeaderLine), face(fontSansSemi, "sans-semi", 11), bandText, 350, 40, 4)

	p.text(s.MyCall, p.fit(s.MyCall, fontArvo, "arvo", 60, 320), hc(th.Call), 36, 104)
	p.text(s.Footer, p.fit(s.Footer, fontScript, "script", 28, 320), bandText, 44, 138)

	// flag + QTH
	qcx := 421.0
	if drawFlag(dc, flagCode(s), p.u(qcx-27), p.u(46), p.u(54), p.u(34)) {
		dc.SetColor(ha("#000000", 0.35))
		dc.SetLineWidth(p.u(0.6))
		dc.DrawRectangle(p.u(qcx-27), p.u(46), p.u(54), p.u(34))
		dc.Stroke()
	}
	p.centered(s.QTHLine, p.fit(s.QTHLine, fontText, "text", 13, 150), bandText, qcx, 100)
	p.centered(s.LocatorLine, p.fit(s.LocatorLine, fontText, "text", 10.5, 150), bandText, qcx, 116)
	p.centered(s.ZonesLine, p.fit(s.ZonesLine, fontText, "text", 10.5, 150), bandText, qcx, 130)

	// TO RADIO
	bx, by, bw, bh := 510.0, 40.0, 160.0, 96.0
	dc.SetColor(hc(th.Row1))
	p.roundRect(bx, by, bw, bh, 8)
	dc.Fill()
	dc.SetColor(hc(th.Accent))
	dc.SetLineWidth(p.u(1.5))
	p.roundRect(bx, by, bw, bh, 8)
	dc.Stroke()
	p.tracked("TO RADIO", face(fontSansBold, "sans-bold", 10), ink, bx+bw/2, by+20, 3)
	p.centered(cd.ToCall, p.fit(cd.ToCall, fontArvo, "arvo", 28, bw-16), hc(th.ToCall), bx+bw/2, by+56)
	if cd.ToName != "" {
		p.centered(cd.ToName, p.fit(cd.ToName, fontText, "text", 11, bw-14), ink, bx+bw/2, by+78)
	}

	// table
	acc := hc(th.Accent)
	p.trackedLeft("CONFIRMING OUR QSO", face(fontSansBold, "sans-bold", 10.5), acc, 30, 174, 3)
	tx, ty, tw := 30.0, 180.0, 640.0
	colW := tw / 7
	hdrH, rowH := 20.0, 22.0
	dc.SetColor(acc)
	dc.DrawRectangle(p.u(tx), p.u(ty), p.u(tw), p.u(hdrH))
	dc.Fill()
	hf := face(fontSansBold, "sans-bold", 10.5)
	for i, h := range []string{"DATE", "UTC", "MHz", "BAND", "MODE", "RST R", "RST S"} {
		p.tracked(h, hf, hc("#FFFFFF"), tx+colW*float64(i)+colW/2, ty+14.5, 1)
	}
	cf := face(fontMono, "mono", 12.5)
	for r := 0; r < 4; r++ {
		y := ty + hdrH + float64(r)*rowH
		if r%2 == 0 {
			dc.SetColor(hc(th.Row1))
		} else {
			dc.SetColor(hc(th.Row2))
		}
		dc.DrawRectangle(p.u(tx), p.u(y), p.u(tw), p.u(rowH))
		dc.Fill()
		if r < len(cd.QSOs) {
			q := cd.QSOs[r]
			for i, v := range []string{q.CardDate(), q.DisplayTime(), q.FreqMHz(), q.Band(), q.Mode(), q.RSTRcvd(), q.RST()} {
				p.centered(v, cf, ink, tx+colW*float64(i)+colW/2, y+15.5)
			}
		}
	}
	dc.SetColor(acc)
	dc.SetLineWidth(p.u(1.2))
	dc.DrawRectangle(p.u(tx), p.u(ty), p.u(tw), p.u(hdrH+4*rowH))
	dc.Stroke()

	// bottom
	p.text(s.StationLine, p.fit(s.StationLine, fontText, "text", 10.5, 400), ink, 30, 312)
	p.text(s.AntennaLine, p.fit(s.AntennaLine, fontText, "text", 10.5, 400), ink, 30, 327)
	check := func(x float64, label string, on bool) {
		dc.SetColor(ink)
		dc.SetLineWidth(p.u(1.2))
		dc.DrawRectangle(p.u(x), p.u(337), p.u(12), p.u(12))
		dc.Stroke()
		if on {
			dc.SetColor(hc(th.Call))
			if th.Call == "#FFFFFF" {
				dc.SetColor(acc)
			}
			dc.SetLineWidth(p.u(2.2))
			dc.MoveTo(p.u(x+2), p.u(343))
			dc.LineTo(p.u(x+5.5), p.u(347))
			dc.LineTo(p.u(x+13), p.u(334))
			dc.Stroke()
		}
		p.text(label, face(fontSansBold, "sans-bold", 11), ink, x+17, 347.5)
	}
	check(30, "PSE QSL", !cd.Confirm)
	check(118, "TNX QSL", cd.Confirm)

	script := th.Script(s)
	sf := p.fit(script, fontScript, "script", 30, 300)
	p.text(script, sf, hc(th.ToCall), 670-p.width(script, sf), 345)

	p.tracked(strings.ToUpper(s.Tagline), face(fontSansSemi, "sans-semi", 11), ink, 350, 418, 3)
	return dc.Image()
}

func decorateDXBack(p painter) {
	dc := p.dc
	dc.SetLineWidth(p.u(1.2))
	for k := 0; k < 3; k++ {
		dc.SetColor(ha("#4FC3F7", 0.22-float64(k)*0.05))
		for x := 22.0; x <= 678; x += 3 {
			y := 128 + float64(k)*7 + math.Sin(x/34+float64(k))*5
			if x == 22 {
				dc.MoveTo(p.u(x), p.u(y))
			} else {
				dc.LineTo(p.u(x), p.u(y))
			}
		}
		dc.Stroke()
	}
	// faint waves near the bottom of the card
	dc.SetColor(ha("#1F5FA8", 0.10))
	for k := 0; k < 4; k++ {
		for x := 20.0; x <= 680; x += 4 {
			y := 380 + float64(k)*8 + math.Sin(x/40+float64(k))*6
			if x == 20 {
				dc.MoveTo(p.u(x), p.u(y))
			} else {
				dc.LineTo(p.u(x), p.u(y))
			}
		}
		dc.Stroke()
	}
}

func decorateXmasBack(p painter) {
	r := lcg(7)
	for i := 0; i < 40; i++ {
		x, y, sz := 20+r.next()*660, 20+r.next()*410, 4+r.next()*6
		if y > 150 && y < 300 {
			continue // keep the QSO table clean
		}
		snowflake(p, x, y, sz, ha("#7FA7C9", 0.13))
	}
	holly(p, 668, 32, 1)
	holly(p, 32, 418, -1)
}

// snowflake draws a six-armed flake (design units).
func snowflake(p painter, x, y, size float64, c color.Color) {
	dc := p.dc
	dc.SetColor(c)
	dc.SetLineWidth(p.u(size / 6))
	dc.SetLineCapRound()
	for k := 0; k < 6; k++ {
		a := float64(k) * math.Pi / 3
		dx, dy := math.Cos(a)*size, math.Sin(a)*size
		dc.DrawLine(p.u(x-dx), p.u(y-dy), p.u(x+dx), p.u(y+dy))
		dc.Stroke()
		bx, by := x+dx*0.55, y+dy*0.55
		for _, s := range []float64{-1, 1} {
			b := a + s*math.Pi/4
			dc.DrawLine(p.u(bx), p.u(by), p.u(bx+math.Cos(b)*size*0.35), p.u(by+math.Sin(b)*size*0.35))
			dc.Stroke()
		}
	}
	dc.SetLineCapButt()
}

// hollyLeaf returns the outline of a holly leaf along angle a (radians) from (x,y).
func hollyLeaf(x, y, a, l float64) [][2]float64 {
	pts := [][2]float64{}
	n := 6
	for i := 0; i <= n; i++ { // upper edge with spikes
		t := float64(i) / float64(n)
		w := math.Sin(t*math.Pi) * l * 0.28
		if i%2 == 1 {
			w *= 1.35
		}
		pts = append(pts, [2]float64{t * l, -w})
	}
	for i := n - 1; i > 0; i-- {
		t := float64(i) / float64(n)
		w := math.Sin(t*math.Pi) * l * 0.28
		if i%2 == 1 {
			w *= 1.35
		}
		pts = append(pts, [2]float64{t * l, w})
	}
	ca, sa := math.Cos(a), math.Sin(a)
	for i, q := range pts {
		pts[i] = [2]float64{x + q[0]*ca - q[1]*sa, y + q[0]*sa + q[1]*ca}
	}
	return pts
}

// holly draws two leaves and three berries; dir flips it for the opposite corner.
func holly(p painter, x, y, dir float64) {
	dc := p.dc
	for i, a := range []float64{200, 250} {
		ang := (a + 0) * math.Pi / 180
		if dir < 0 {
			ang += math.Pi
		}
		pts := hollyLeaf(x, y, ang, 38)
		for j, q := range pts {
			if j == 0 {
				dc.MoveTo(p.u(q[0]), p.u(q[1]))
			} else {
				dc.LineTo(p.u(q[0]), p.u(q[1]))
			}
		}
		dc.ClosePath()
		if i == 0 {
			dc.SetColor(hc("#1E6B3A"))
		} else {
			dc.SetColor(hc("#2E8B4E"))
		}
		dc.Fill()
	}
	for _, o := range [][2]float64{{0, 0}, {-7 * dir, 4 * dir}, {-2 * dir, 9 * dir}} {
		dc.SetColor(hc("#C8102E"))
		dc.DrawCircle(p.u(x+o[0]), p.u(y+o[1]), p.u(5))
		dc.Fill()
		dc.SetColor(ha("#FFFFFF", 0.6))
		dc.DrawCircle(p.u(x+o[0]-1.5), p.u(y+o[1]-1.5), p.u(1.3))
		dc.Fill()
	}
}

// ---------------------------------------------------------------- DX front

func renderFrontDX(s Settings) image.Image {
	dc := gg.NewContext(int(cardW*scale), int(cardH*scale))
	p := painter{dc}
	g := gg.NewLinearGradient(0, 0, 0, p.u(450))
	g.AddColorStop(0, hc("#071327"))
	g.AddColorStop(1, hc("#1B4677"))
	dc.SetFillStyle(g)
	dc.DrawRectangle(0, 0, p.u(700), p.u(450))
	dc.Fill()

	r := lcg(42)
	for i := 0; i < 110; i++ {
		x, y, rad, a := r.next()*700, r.next()*330, 0.5+r.next()*1.2, 0.3+r.next()*0.6
		dc.SetColor(ha("#FFFFFF", a))
		dc.DrawCircle(p.u(x), p.u(y), p.u(rad))
		dc.Fill()
	}

	// globe
	gx, gy, gr := 548.0, 258.0, 148.0
	gg2 := gg.NewRadialGradient(p.u(gx-50), p.u(gy-60), p.u(10), p.u(gx), p.u(gy), p.u(gr))
	gg2.AddColorStop(0, hc("#1D4E86"))
	gg2.AddColorStop(1, hc("#0B2547"))
	dc.SetFillStyle(gg2)
	dc.DrawCircle(p.u(gx), p.u(gy), p.u(gr))
	dc.Fill()
	dc.Push()
	dc.DrawCircle(p.u(gx), p.u(gy), p.u(gr))
	dc.Clip()
	dc.SetColor(ha("#5FB3F0", 0.35))
	dc.SetLineWidth(p.u(1))
	for k := 1; k <= 5; k++ {
		rx := gr * math.Cos(float64(k)*math.Pi/12)
		dc.DrawEllipse(p.u(gx), p.u(gy), p.u(rx), p.u(gr))
		dc.Stroke()
	}
	dc.DrawLine(p.u(gx), p.u(gy-gr), p.u(gx), p.u(gy+gr))
	dc.Stroke()
	for k := -4; k <= 4; k++ {
		y := gy + float64(k)*gr/5
		dc.DrawLine(p.u(gx-gr), p.u(y), p.u(gx+gr), p.u(y))
		dc.Stroke()
	}
	dc.ResetClip()
	dc.Pop()
	dc.SetColor(ha("#5FB3F0", 0.7))
	dc.SetLineWidth(p.u(2))
	dc.DrawCircle(p.u(gx), p.u(gy), p.u(gr))
	dc.Stroke()

	// ground
	dc.SetColor(hc("#050C18"))
	dc.MoveTo(0, p.u(450))
	for x := 0.0; x <= 700; x += 5 {
		dc.LineTo(p.u(x), p.u(408+math.Sin(x/70)*8+math.Sin(x/23)*3))
	}
	dc.LineTo(p.u(700), p.u(450))
	dc.ClosePath()
	dc.Fill()

	// lattice tower with yagi
	tc := hc("#DDE7F2")
	dc.SetColor(tc)
	dc.SetLineWidth(p.u(1.8))
	topY, baseY := 128.0, 412.0
	lx := func(y float64) float64 { return gx - 7 - (y-topY)/(baseY-topY)*18 }
	rx := func(y float64) float64 { return gx + 7 + (y-topY)/(baseY-topY)*18 }
	dc.DrawLine(p.u(lx(topY)), p.u(topY), p.u(lx(baseY)), p.u(baseY))
	dc.Stroke()
	dc.DrawLine(p.u(rx(topY)), p.u(topY), p.u(rx(baseY)), p.u(baseY))
	dc.Stroke()
	dc.SetLineWidth(p.u(1))
	for y := topY; y < baseY-1; y += 21 {
		dc.DrawLine(p.u(lx(y)), p.u(y), p.u(rx(y+21)), p.u(y+21))
		dc.Stroke()
		dc.DrawLine(p.u(rx(y)), p.u(y), p.u(lx(y+21)), p.u(y+21))
		dc.Stroke()
	}
	dc.SetLineWidth(p.u(2))
	dc.DrawLine(p.u(gx), p.u(topY), p.u(gx), p.u(topY-22))
	dc.Stroke()
	dc.DrawLine(p.u(gx-50), p.u(topY-14), p.u(gx+50), p.u(topY-14))
	dc.Stroke()
	for _, e := range [][2]float64{{-46, 15}, {-26, 13}, {-6, 12}, {14, 11}, {34, 10}, {48, 9}} {
		dc.DrawLine(p.u(gx+e[0]), p.u(topY-14-e[1]), p.u(gx+e[0]), p.u(topY-14+e[1]))
		dc.Stroke()
	}
	// radio waves
	for k, rr := range []float64{30, 52, 74} {
		dc.SetColor(ha("#4FC3F7", 0.9-float64(k)*0.25))
		dc.SetLineWidth(p.u(2.5))
		dc.DrawArc(p.u(gx), p.u(topY-22), p.u(rr), gg.Radians(205), gg.Radians(335))
		dc.Stroke()
	}

	// texts
	cyan := hc("#4FC3F7")
	dc.SetColor(cyan)
	dc.SetLineWidth(p.u(1.5))
	p.roundRect(40, 92, 64, 28, 6)
	dc.Stroke()
	p.centered("QSL", face(fontSansBold, "sans-bold", 16), cyan, 72, 112)
	if code := flagCode(s); code != "" {
		drawFlag(dc, code, p.u(116), p.u(93), p.u(42), p.u(26))
	}
	p.text(s.MyCall, p.fit(s.MyCall, fontArvo, "arvo", 92, 340), hc("#FFFFFF"), 38, 205)
	p.text(s.QTHLine, p.fit(s.QTHLine, fontText, "text", 20, 330), hc("#CFE3F7"), 42, 238)
	p.text(s.LocatorLine, p.fit(s.LocatorLine, fontText, "text", 15, 330), hc("#8FB8E0"), 42, 260)
	p.trackedLeft(strings.ToUpper(s.Tagline), face(fontSansSemi, "sans-semi", 11), hc("#8FB8E0"), 42, 300, 3)

	dc.SetColor(ha("#4FC3F7", 0.5))
	dc.SetLineWidth(p.u(1.5))
	p.roundRect(10, 10, 680, 430, 12)
	dc.Stroke()
	return dc.Image()
}

// ---------------------------------------------------------------- Christmas front

func renderFrontXmas(s Settings) image.Image {
	dc := gg.NewContext(int(cardW*scale), int(cardH*scale))
	p := painter{dc}
	g := gg.NewRadialGradient(p.u(300), p.u(200), p.u(20), p.u(350), p.u(225), p.u(480))
	g.AddColorStop(0, hc("#17603F"))
	g.AddColorStop(1, hc("#08241A"))
	dc.SetFillStyle(g)
	dc.DrawRectangle(0, 0, p.u(700), p.u(450))
	dc.Fill()

	r := lcg(2025)
	for i := 0; i < 140; i++ {
		x, y, rad, a := r.next()*700, r.next()*420, 0.8+r.next()*1.8, 0.35+r.next()*0.55
		dc.SetColor(ha("#FFFFFF", a))
		dc.DrawCircle(p.u(x), p.u(y), p.u(rad))
		dc.Fill()
	}
	for _, f := range [][3]float64{{60, 40, 9}, {300, 60, 7}, {400, 30, 6}, {660, 70, 8}, {380, 250, 6}, {660, 300, 7}, {250, 380, 7}} {
		snowflake(p, f[0], f[1], f[2], ha("#FFFFFF", 0.55))
	}

	// snowy ground
	hill := func(off float64, c color.Color) {
		dc.SetColor(c)
		dc.MoveTo(0, p.u(450))
		for x := 0.0; x <= 700; x += 5 {
			dc.LineTo(p.u(x), p.u(400+off+math.Sin(x/95+off)*12))
		}
		dc.LineTo(p.u(700), p.u(450))
		dc.ClosePath()
		dc.Fill()
	}
	hill(-8, hc("#C9DCE8"))
	hill(4, hc("#F4F8FB"))

	// tree
	tx := 545.0
	tiers := [][4]float64{{95, 210, 70, 0}, {150, 290, 95, 0}, {225, 378, 122, 0}}
	dc.SetColor(hc("#6B3E1F"))
	dc.DrawRectangle(p.u(tx-12), p.u(372), p.u(24), p.u(34))
	dc.Fill()
	for i := len(tiers) - 1; i >= 0; i-- {
		t := tiers[i]
		dc.SetColor(hc("#1F8A4C"))
		dc.MoveTo(p.u(tx), p.u(t[0]))
		dc.LineTo(p.u(tx+t[2]), p.u(t[1]))
		dc.LineTo(p.u(tx-t[2]), p.u(t[1]))
		dc.ClosePath()
		dc.Fill()
		dc.SetColor(hc("#17703D"))
		dc.MoveTo(p.u(tx), p.u(t[0]))
		dc.LineTo(p.u(tx+t[2]), p.u(t[1]))
		dc.LineTo(p.u(tx), p.u(t[1]))
		dc.ClosePath()
		dc.Fill()
		dc.SetColor(ha("#FFFFFF", 0.85)) // snow on the tier edge
		dc.SetLineWidth(p.u(3))
		dc.DrawLine(p.u(tx-t[2]+4), p.u(t[1]-1), p.u(tx+t[2]-4), p.u(t[1]-1))
		dc.Stroke()
	}
	// garlands
	dc.SetColor(ha("#F2C14E", 0.9))
	dc.SetLineWidth(p.u(2))
	for _, gl := range [][4]float64{{tx - 40, 160, tx + 45, 195}, {tx - 70, 235, tx + 70, 275}, {tx - 95, 305, tx + 100, 355}} {
		dc.MoveTo(p.u(gl[0]), p.u(gl[1]))
		dc.QuadraticTo(p.u((gl[0]+gl[2])/2), p.u((gl[1]+gl[3])/2+14), p.u(gl[2]), p.u(gl[3]))
		dc.Stroke()
	}
	for _, o := range [][3]float64{{tx - 25, 185, 0}, {tx + 30, 200, 1}, {tx, 170, 2}, {tx - 55, 262, 1}, {tx + 50, 250, 0},
		{tx + 10, 280, 2}, {tx - 80, 345, 2}, {tx - 30, 330, 0}, {tx + 40, 345, 1}, {tx + 85, 362, 0}, {tx - 5, 360, 1}} {
		dc.SetColor(hc([]string{"#D7263D", "#F2C14E", "#4FA3E0"}[int(o[2])]))
		dc.DrawCircle(p.u(o[0]), p.u(o[1]), p.u(6.5))
		dc.Fill()
		dc.SetColor(ha("#FFFFFF", 0.6))
		dc.DrawCircle(p.u(o[0]-2), p.u(o[1]-2), p.u(1.8))
		dc.Fill()
	}
	drawStar(p, tx, 92, 22, hc("#F2C14E"))

	// gifts
	gift := func(x, y, w, h float64, box, ribbon string) {
		dc.SetColor(hc(box))
		dc.DrawRectangle(p.u(x), p.u(y), p.u(w), p.u(h))
		dc.Fill()
		dc.SetColor(hc(ribbon))
		dc.DrawRectangle(p.u(x+w/2-3), p.u(y), p.u(6), p.u(h))
		dc.Fill()
		dc.DrawRectangle(p.u(x), p.u(y+h/2-3), p.u(w), p.u(6))
		dc.Fill()
		dc.DrawEllipse(p.u(x+w/2-6), p.u(y-4), p.u(7), p.u(4))
		dc.Fill()
		dc.DrawEllipse(p.u(x+w/2+6), p.u(y-4), p.u(7), p.u(4))
		dc.Fill()
	}
	gift(450, 380, 44, 32, "#C8102E", "#F2C14E")
	gift(604, 386, 38, 26, "#2B6CB0", "#F4F8FB")

	// texts
	gold := hc("#F2C14E")
	p.text("Merry Christmas", face(fontScript, "script", 64), gold, 36, 128)
	p.text("& Happy New Year", face(fontScript, "script", 36), hc("#F4F8FB"), 90, 172)
	p.text(s.MyCall, p.fit(s.MyCall, fontArvo, "arvo", 78, 360), hc("#FFFFFF"), 38, 262)
	p.text(s.QTHLine, p.fit(s.QTHLine, fontText, "text", 18, 360), hc("#DCE8F0"), 42, 292)
	p.trackedLeft("73 & SEASON'S GREETINGS", face(fontSansSemi, "sans-semi", 11), gold, 42, 322, 3)
	if code := flagCode(s); code != "" {
		drawFlag(dc, code, p.u(42), p.u(338), p.u(42), p.u(26))
	}

	dc.SetColor(gold)
	dc.SetLineWidth(p.u(2))
	p.roundRect(10, 10, 680, 430, 12)
	dc.Stroke()
	dc.SetColor(hc("#D7263D"))
	dc.SetLineWidth(p.u(1))
	p.roundRect(15.5, 15.5, 669, 419, 9)
	dc.Stroke()
	return dc.Image()
}

func drawStar(p painter, cx, cy, r float64, c color.Color) {
	dc := p.dc
	dc.SetColor(c)
	for i := 0; i < 10; i++ {
		rr := r
		if i%2 == 1 {
			rr = r * 0.42
		}
		a := -math.Pi/2 + float64(i)*math.Pi/5
		x, y := cx+rr*math.Cos(a), cy+rr*math.Sin(a)
		if i == 0 {
			dc.MoveTo(p.u(x), p.u(y))
		} else {
			dc.LineTo(p.u(x), p.u(y))
		}
	}
	dc.ClosePath()
	dc.Fill()
}
