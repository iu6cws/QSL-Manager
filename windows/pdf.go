package main

import (
	"bytes"
	"fmt"
	"image"

	"github.com/go-pdf/fpdf"
)

// buildPDF lays out cards: A4 landscape with 4 cards per sheet, or one 140x90 mm card per page.
// When front is not nil, each sheet of backs is preceded by a sheet of fronts in the
// same positions (double-sided printing).
func buildPDF(front image.Image, backs []image.Image, a4 bool) ([]byte, error) {
	var pdf *fpdf.Fpdf
	perPage := 1
	if a4 {
		pdf = fpdf.New("L", "mm", "A4", "") // landscape, 4 cards (2x2)
		perPage = 4
	} else {
		pdf = fpdf.NewCustom(&fpdf.InitType{OrientationStr: "L", UnitStr: "mm", Size: fpdf.SizeType{Wd: 140, Ht: 90}})
	}
	pdf.SetMargins(0, 0, 0)
	pdf.SetAutoPageBreak(false, 0)
	pdf.SetTitle("QSL", true)
	pdf.SetCreator("QSL Manager – Made with AI Claude by IU6CWS", true)

	opt := fpdf.ImageOptions{ImageType: "JPG"}
	register := func(name string, img image.Image) {
		pdf.RegisterImageOptionsReader(name, opt, bytes.NewReader(encodeJPEG(img)))
	}
	if front != nil {
		register("front", renderFront(front))
	}
	// pos returns the top-left corner of a slot; mirror swaps the columns on the backs page so that,
	// printed double-sided with a flip on the short edge, every back lands behind its front.
	pos := func(slot int, mirror bool) (float64, float64) {
		if !a4 {
			return 0, 0
		}
		const gapX, gapY = 6.0, 8.0
		marginX := (297.0 - 2*140 - gapX) / 2
		marginY := (210.0 - 2*90 - gapY) / 2
		col, row := slot%2, slot/2
		if mirror {
			col = 1 - col
		}
		return marginX + float64(col)*(140+gapX), marginY + float64(row)*(90+gapY)
	}
	guide := func(x, y float64) {
		if a4 {
			pdf.SetDrawColor(190, 190, 190)
			pdf.SetLineWidth(0.1)
			pdf.SetDashPattern([]float64{1, 1}, 0)
			pdf.Rect(x, y, 140, 90, "D")
			pdf.SetDashPattern([]float64{}, 0)
		}
	}
	for i := 0; i < len(backs); i += perPage {
		end := i + perPage
		if end > len(backs) {
			end = len(backs)
		}
		if front != nil {
			pdf.AddPage()
			for slot := 0; slot < end-i; slot++ {
				x, y := pos(slot, false)
				pdf.ImageOptions("front", x, y, 140, 90, false, opt, 0, "")
				guide(x, y)
			}
		}
		pdf.AddPage()
		for slot := i; slot < end; slot++ {
			name := fmt.Sprintf("back%d", slot)
			register(name, backs[slot])
			x, y := pos(slot-i, front != nil)
			pdf.ImageOptions(name, x, y, 140, 90, false, opt, 0, "")
			guide(x, y)
		}
	}
	var buf bytes.Buffer
	if err := pdf.Output(&buf); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}
