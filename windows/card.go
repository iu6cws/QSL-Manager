package main

import (
	"bytes"
	_ "embed"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"math"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"

	"github.com/fogleman/gg"
	"github.com/golang/freetype/truetype"
	"golang.org/x/image/draw"
	"golang.org/x/image/font"
)

//go:embed fonts/Arvo-Bold.ttf
var fontArvo []byte

//go:embed fonts/GreatVibes-Regular.ttf
var fontScript []byte

//go:embed fonts/CourierPrime-Bold.ttf
var fontMono []byte

//go:embed fonts/CrimsonText-Regular.ttf
var fontText []byte

//go:embed fonts/FiraSans-SemiBold.ttf
var fontSansSemi []byte

//go:embed fonts/FiraSans-Bold.ttf
var fontSansBold []byte

//go:embed assets/front_classic.png
var defaultFrontPNG []byte

const (
	cardW = 700.0 // design units
	cardH = 450.0
	scale = 2.0 // output 1400x900
)

var (
	fontMu    sync.Mutex
	fontCache = map[string]*truetype.Font{}
	faceCache = map[string]font.Face{}
)

func face(data []byte, name string, size float64) font.Face {
	fontMu.Lock()
	defer fontMu.Unlock()
	key := name + "@" + strconv.FormatFloat(size, 'f', 2, 64)
	if f, ok := faceCache[key]; ok {
		return f
	}
	ft, ok := fontCache[name]
	if !ok {
		var err error
		ft, err = truetype.Parse(data)
		if err != nil {
			panic(err)
		}
		fontCache[name] = ft
	}
	f := truetype.NewFace(ft, &truetype.Options{Size: size * scale, Hinting: font.HintingNone})
	faceCache[key] = f
	return f
}

func hexColor(h string, alpha float64) color.NRGBA {
	h = strings.TrimPrefix(strings.TrimSpace(h), "#")
	v, err := strconv.ParseUint(h, 16, 32)
	if err != nil || len(h) != 6 {
		v = 0x8B1E1E
	}
	return color.NRGBA{uint8(v >> 16), uint8(v >> 8), uint8(v), uint8(alpha * 255)}
}

func rgba(r, g, b, a float64) color.NRGBA {
	return color.NRGBA{uint8(r * 255), uint8(g * 255), uint8(b * 255), uint8(a * 255)}
}

var (
	ink   = rgba(0.17, 0.15, 0.13, 1)
	paper = rgba(0.95, 0.92, 0.86, 1)
)

type painter struct{ dc *gg.Context }

func (p painter) u(v float64) float64 { return v * scale }

// text draws s with its left edge at x and baseline at y (design units).
func (p painter) text(s string, f font.Face, c color.Color, x, y float64) {
	p.dc.SetFontFace(f)
	p.dc.SetColor(c)
	p.dc.DrawString(s, p.u(x), p.u(y))
}

func (p painter) width(s string, f font.Face) float64 {
	p.dc.SetFontFace(f)
	w, _ := p.dc.MeasureString(s)
	return w / scale
}

// fit returns a face no larger than size so that s fits in maxW.
func (p painter) fit(s string, data []byte, name string, size, maxW float64) font.Face {
	f := face(data, name, size)
	for size > 6 && p.width(s, f) > maxW {
		size -= 0.5
		f = face(data, name, size)
	}
	return f
}

func (p painter) centered(s string, f font.Face, c color.Color, cx, y float64) {
	p.text(s, f, c, cx-p.width(s, f)/2, y)
}

func (p painter) tracked(s string, f font.Face, c color.Color, cx, y, spacing float64) {
	runes := []rune(s)
	total := 0.0
	for i, r := range runes {
		total += p.width(string(r), f)
		if i < len(runes)-1 {
			total += spacing
		}
	}
	x := cx - total/2
	for _, r := range runes {
		p.text(string(r), f, c, x, y)
		x += p.width(string(r), f) + spacing
	}
}

func (p painter) trackedLeft(s string, f font.Face, c color.Color, x, y, spacing float64) {
	for _, r := range s {
		p.text(string(r), f, c, x, y)
		x += p.width(string(r), f) + spacing
	}
}

func (p painter) roundRect(x, y, w, h, r float64) {
	p.dc.DrawRoundedRectangle(p.u(x), p.u(y), p.u(w), p.u(h), p.u(r))
}

type CardData struct {
	S       Settings
	ToCall  string
	ToName  string
	QSOs    []QSO
	Confirm bool
}

// renderBack draws the vintage back of the QSL.
var renderMu sync.Mutex

func renderBack(cd CardData) image.Image {
	renderMu.Lock()
	defer renderMu.Unlock()
	s := cd.S
	dc := gg.NewContext(int(cardW*scale), int(cardH*scale))
	p := painter{dc}
	red := hexColor(s.AccentHex, 1)

	// paper
	dc.SetColor(paper)
	dc.Clear()
	dc.SetLineWidth(p.u(0.8))
	dc.SetColor(rgba(0.17, 0.15, 0.13, 0.035))
	for x := -450.0; x < 700; x += 7 {
		dc.DrawLine(p.u(x), p.u(450), p.u(x+450), 0)
		dc.Stroke()
	}
	g := gg.NewRadialGradient(p.u(350), p.u(225), p.u(220), p.u(350), p.u(225), p.u(470))
	g.AddColorStop(0, color.NRGBA{0, 0, 0, 0})
	g.AddColorStop(1, rgba(0.55, 0.45, 0.32, 0.22))
	dc.SetFillStyle(g)
	dc.DrawRectangle(0, 0, p.u(700), p.u(450))
	dc.Fill()

	// borders
	dc.SetColor(rgba(0.17, 0.15, 0.13, 0.85))
	dc.SetLineWidth(p.u(2))
	p.roundRect(9, 9, 682, 432, 12)
	dc.Stroke()
	dc.SetColor(rgba(0.17, 0.15, 0.13, 0.35))
	dc.SetLineWidth(p.u(0.8))
	p.roundRect(13.5, 13.5, 673, 423, 9)
	dc.Stroke()

	// header
	p.tracked(strings.ToUpper(s.HeaderLine), face(fontSansSemi, "sans-semi", 13), ink, 350, 40, 4)

	// callsign + 73
	callFace := p.fit(s.MyCall, fontArvo, "arvo", 64, 320)
	p.text(s.MyCall, callFace, red, 30, 112)
	p.text(s.Footer, face(fontScript, "script", 30), ink, 38, 146)

	// QTH column with flag
	qcx := 421.0
	dc.Push()
	dc.RotateAbout(gg.Radians(-2), p.u(qcx), p.u(68))
	fx, fy := qcx-27, 52.0
	for i, c := range []color.NRGBA{rgba(0, 0.55, 0.27, 1), rgba(0.97, 0.96, 0.93, 1), rgba(0.75, 0.13, 0.15, 1)} {
		dc.SetColor(c)
		dc.DrawRectangle(p.u(fx+float64(i)*18), p.u(fy), p.u(18), p.u(34))
		dc.Fill()
	}
	dc.SetColor(rgba(0.17, 0.15, 0.13, 0.4))
	dc.SetLineWidth(p.u(0.6))
	dc.DrawRectangle(p.u(fx), p.u(fy), p.u(54), p.u(34))
	dc.Stroke()
	dc.Pop()
	p.centered("QTH", face(fontText, "text", 12), ink, qcx, 102)
	p.centered(s.QTHLine, p.fit(s.QTHLine, fontText, "text", 13, 150), ink, qcx, 117)
	p.centered(s.LocatorLine, p.fit(s.LocatorLine, fontText, "text", 10.5, 150), ink, qcx, 131)
	p.centered(s.ZonesLine, p.fit(s.ZonesLine, fontText, "text", 10.5, 150), ink, qcx, 144)

	// TO RADIO box
	bx, by, bw, bh := 510.0, 50.0, 160.0, 92.0
	dc.SetColor(rgba(0.95, 0.92, 0.86, 0.9))
	p.roundRect(bx, by, bw, bh, 6)
	dc.Fill()
	dc.SetColor(ink)
	dc.SetLineWidth(p.u(1.5))
	p.roundRect(bx, by, bw, bh, 6)
	dc.Stroke()
	p.tracked("TO RADIO", face(fontSansBold, "sans-bold", 10), rgba(0.17, 0.15, 0.13, 0.8), bx+bw/2, by+20, 3)
	p.centered(cd.ToCall, p.fit(cd.ToCall, fontArvo, "arvo", 28, bw-16), red, bx+bw/2, by+55)
	if cd.ToName != "" {
		p.centered(cd.ToName, p.fit(cd.ToName, fontText, "text", 11, bw-14), ink, bx+bw/2, by+76)
	}

	// table
	p.trackedLeft("CONFIRMING OUR QSO", face(fontSansBold, "sans-bold", 10.5), red, 30, 166, 3)
	tx, ty, tw := 30.0, 172.0, 640.0
	colW := tw / 7
	hdrH, rowH := 20.0, 22.0
	dc.SetColor(ink)
	dc.DrawRectangle(p.u(tx), p.u(ty), p.u(tw), p.u(hdrH))
	dc.Fill()
	hf := face(fontSansBold, "sans-bold", 10.5)
	for i, h := range []string{"DATE", "UTC", "MHz", "BAND", "MODE", "RST R", "RST S"} {
		p.tracked(h, hf, paper, tx+colW*float64(i)+colW/2, ty+14.5, 1)
	}
	cf := face(fontMono, "mono", 12.5)
	for r := 0; r < 4; r++ {
		y := ty + hdrH + float64(r)*rowH
		dc.SetColor(rgba(0.95, 0.92, 0.86, 0.75))
		dc.DrawRectangle(p.u(tx), p.u(y), p.u(tw), p.u(rowH))
		dc.Fill()
		dc.SetColor(rgba(0.17, 0.15, 0.13, 0.35))
		dc.SetLineWidth(p.u(0.6))
		dc.DrawLine(p.u(tx), p.u(y+rowH), p.u(tx+tw), p.u(y+rowH))
		dc.Stroke()
		if r < len(cd.QSOs) {
			q := cd.QSOs[r]
			for i, v := range []string{q.CardDate(), q.DisplayTime(), q.FreqMHz(), q.Band(), q.Mode(), q.RSTRcvd(), q.RST()} {
				p.centered(v, cf, ink, tx+colW*float64(i)+colW/2, y+15.5)
			}
		}
	}
	dc.SetColor(ink)
	dc.SetLineWidth(p.u(1.2))
	dc.DrawRectangle(p.u(tx), p.u(ty), p.u(tw), p.u(hdrH+4*rowH))
	dc.Stroke()

	// bottom
	p.text(s.StationLine, p.fit(s.StationLine, fontText, "text", 10.5, 400), ink, 30, 330)
	p.text(s.AntennaLine, p.fit(s.AntennaLine, fontText, "text", 10.5, 400), ink, 30, 345)
	check := func(x float64, label string, on bool) {
		dc.SetColor(ink)
		dc.SetLineWidth(p.u(1.2))
		dc.DrawRectangle(p.u(x), p.u(353), p.u(12), p.u(12))
		dc.Stroke()
		if on {
			dc.SetColor(red)
			dc.SetLineWidth(p.u(2.2))
			dc.MoveTo(p.u(x+2), p.u(359))
			dc.LineTo(p.u(x+5.5), p.u(363))
			dc.LineTo(p.u(x+13), p.u(350))
			dc.Stroke()
		}
		p.text(label, face(fontSansBold, "sans-bold", 11), ink, x+17, 363.5)
	}
	check(30, "PSE QSL", !cd.Confirm)
	check(118, "TNX QSL", cd.Confirm)

	sf := p.fit(s.Slogan, fontScript, "script", 28, 250)
	sw := p.width(s.Slogan, sf)
	p.text(s.Slogan, sf, red, 670-sw, 352)
	dc.Push()
	dc.RotateAbout(gg.Radians(-2), p.u(585), p.u(360))
	dc.SetColor(red)
	dc.SetLineWidth(p.u(1.5))
	dc.DrawLine(p.u(500), p.u(360), p.u(670), p.u(360))
	dc.Stroke()
	dc.Pop()

	p.tracked(strings.ToUpper(s.Tagline), face(fontSansSemi, "sans-semi", 11), ink, 350, 420, 3)
	return dc.Image()
}

// frontImage returns the front illustration (user file or the built-in classic QSL front).
func frontImage(dir string) image.Image {
	if data, err := os.ReadFile(filepath.Join(dir, "front.png")); err == nil {
		if img, _, err := image.Decode(bytes.NewReader(data)); err == nil {
			return img
		}
	}
	img, _ := png.Decode(bytes.NewReader(defaultFrontPNG))
	return img
}

// renderFront crops the illustration (aspect fill) to the card size.
func renderFront(src image.Image) image.Image {
	W, H := int(cardW*scale), int(cardH*scale)
	dst := image.NewRGBA(image.Rect(0, 0, W, H))
	sb := src.Bounds()
	sw, sh := float64(sb.Dx()), float64(sb.Dy())
	k := math.Max(float64(W)/sw, float64(H)/sh)
	cw, ch := float64(W)/k, float64(H)/k
	x0 := sb.Min.X + int((sw-cw)/2)
	y0 := sb.Min.Y + int((sh-ch)/2)
	draw.CatmullRom.Scale(dst, dst.Bounds(), src, image.Rect(x0, y0, x0+int(cw), y0+int(ch)), draw.Src, nil)
	return dst
}

func encodeJPEG(img image.Image) []byte {
	var buf bytes.Buffer
	jpeg.Encode(&buf, img, &jpeg.Options{Quality: 90})
	return buf.Bytes()
}
