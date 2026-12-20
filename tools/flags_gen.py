#!/usr/bin/env python3
"""Generates Flags.swift (macOS) and flags.go (Windows) from one table.
# Run from the tools folder:  python3 flags_gen.py   (then gofmt -w ../windows/flags_data.go)

Flag box is 54x34 (aspect A). Shapes use normalised x,y in 0..1;
circle radii and line widths are in units of the flag height.
"""
import math, json, sys

A = 54 / 34
W = "#F7F5ED"  # slightly warm white, matches the vintage card

def hs(cols, weights=None):
    weights = weights or [1] * len(cols)
    t = sum(weights); y = 0; out = []
    for c, w in zip(cols, weights):
        out.append(["r", 0, y / t, 1, w / t, c]); y += w
    return out

def vs(cols, weights=None):
    weights = weights or [1] * len(cols)
    t = sum(weights); x = 0; out = []
    for c, w in zip(cols, weights):
        out.append(["r", x / t, 0, w / t, 1, c]); x += w
    return out

def bg(c): return [["r", 0, 0, 1, 1, c]]
def rect(x, y, w, h, c): return [["r", x, y, w, h, c]]
def circ(cx, cy, r, c): return [["c", cx, cy, r, c]]
def poly(pts, c): return [["p", [v for p in pts for v in p], c]]
def line(x1, y1, x2, y2, w, c): return [["l", x1, y1, x2, y2, w, c]]

def star(cx, cy, r, c, n=5, inner=0.38, rot=-90):
    pts = []
    for i in range(2 * n):
        rr = r if i % 2 == 0 else r * inner
        a = math.radians(rot + i * 180 / n)
        pts.append((cx + rr * math.cos(a) / A, cy + rr * math.sin(a)))
    return poly(pts, c)

def nordic(base, cross, vx0, vx1, hy0, hy1, inner=None, ivx=None, ihy=None):
    out = bg(base) + rect(vx0, 0, vx1 - vx0, 1, cross) + rect(0, hy0, 1, hy1 - hy0, cross)
    if inner:
        out += rect(ivx[0], 0, ivx[1] - ivx[0], 1, inner) + rect(0, ihy[0], 1, ihy[1] - ihy[0], inner)
    return out

def union_jack(x0=0, y0=0, w=1, h=1):
    """Union Jack inside the box (normalised flag coords)."""
    def X(x): return x0 + x * w
    def Y(y): return y0 + y * h
    sw = h  # line widths scale with box height
    o = rect(x0, y0, w, h, "#012169")
    o += line(X(0), Y(0), X(1), Y(1), 0.2 * sw, W) + line(X(0), Y(1), X(1), Y(0), 0.2 * sw, W)
    o += line(X(0), Y(0), X(1), Y(1), 0.066 * sw, "#C8102E") + line(X(0), Y(1), X(1), Y(0), 0.066 * sw, "#C8102E")
    bw = (h / 3) / A  # white vertical bar width in x
    rw = (h / 5) / A
    o += rect(x0 + w / 2 - bw / 2, y0, bw, h, W) + rect(x0, y0 + h / 3, w, h / 3, W)
    o += rect(x0 + w / 2 - rw / 2, y0, rw, h, "#C8102E") + rect(x0, y0 + h * 0.4, w, h * 0.2, "#C8102E")
    return o

def semicircle(cx, cy, r, c, start, steps=24):
    pts = [(cx + r * math.cos(math.radians(start + i * 180 / steps)) / A,
            cy + r * math.sin(math.radians(start + i * 180 / steps))) for i in range(steps + 1)]
    return poly(pts, c)

def stripes(n, c1, c2):
    return hs([c1 if i % 2 == 0 else c2 for i in range(n)])

# ---------------------------------------------------------------- flags
F = {}
F["IT"] = vs(["#008C45", W, "#BF2126"])
F["SM"] = hs([W, "#5EB6E4"])
F["VA"] = vs(["#FFE000", W]) + circ(0.75, 0.5, 0.14, "#C9A227")
F["DE"] = hs(["#1A1A1A", "#DD0000", "#FFCE00"])
F["ES"] = hs(["#AA151B", "#F1BF00", "#AA151B"], [1, 2, 1]) + rect(0.25, 0.36, 0.09, 0.28, "#AA151B")
F["PT"] = vs(["#006600", "#FF0000"], [2, 3]) + circ(0.4, 0.5, 0.2, "#FFCC00") + circ(0.4, 0.5, 0.12, "#FF0000") + circ(0.4, 0.5, 0.08, W)
F["FR"] = vs(["#002654", W, "#CE1126"])
F["GB"] = union_jack()
F["IE"] = vs(["#169B62", W, "#FF883E"])
F["NL"] = hs(["#AE1C28", W, "#21468B"])
F["BE"] = vs(["#1A1A1A", "#FDDA24", "#EF3340"])
F["LU"] = hs(["#ED2939", W, "#00A1DE"])
F["CH"] = bg("#DA291C") + rect(0.5 - 0.1 / A, 0.2, 0.2 / A, 0.6, W) + rect(0.5 - 0.3 / A, 0.4, 0.6 / A, 0.2, W)
F["LI"] = hs(["#002B7F", "#CE1126"]) + circ(0.2, 0.25, 0.1, "#FFD83D")
F["AT"] = hs(["#C8102E", W, "#C8102E"])
F["PL"] = hs([W, "#DC143C"])
F["CZ"] = hs([W, "#D7141A"]) + poly([(0, 0), (0.5, 0.5), (0, 1)], "#11457E")
F["SK"] = hs([W, "#0B4EA2", "#EE1C25"]) + rect(0.2, 0.22, 0.16, 0.5, W) + rect(0.215, 0.245, 0.13, 0.45, "#EE1C25") + \
    rect(0.272, 0.3, 0.016, 0.33, W) + rect(0.24, 0.38, 0.08, 0.04, W)
F["HU"] = hs(["#CD2A3E", W, "#436F4D"])
F["RO"] = vs(["#002B7F", "#FCD116", "#CE1126"])
F["BG"] = hs([W, "#00966E", "#D62612"])
gr = stripes(9, "#0D5EAF", W)
cw = (5 / 9) / A
gr += rect(0, 0, cw, 5 / 9, "#0D5EAF") + rect(cw / 2 - (1 / 9) / A / 2, 0, (1 / 9) / A, 5 / 9, W) + rect(0, 2 / 9, cw, 1 / 9, W)
F["GR"] = gr
hr = hs(["#FF0000", W, "#171796"])
for i in range(3):
    for j in range(3):
        hr += rect(0.5 - 0.15 / A + i * 0.1 / A, 0.32 + j * 0.1, 0.1 / A, 0.1, "#FF0000" if (i + j) % 2 == 0 else W)
F["HR"] = hr
F["SI"] = hs([W, "#005DA4", "#ED1C24"]) + rect(0.22, 0.18, 0.12, 0.3, "#005DA4")
F["RS"] = hs(["#C6363C", "#0C4076", W]) + rect(0.25, 0.2, 0.12, 0.45, "#C6363C") + rect(0.29, 0.28, 0.04, 0.3, W)
F["BA"] = bg("#002395") + poly([(0.28, 0), (0.78, 0), (0.78, 1)], "#FECB00")
F["ME"] = bg("#D3AE3B") + rect(0.04 / A, 0.04, 1 - 0.08 / A, 0.92, "#C40308") + circ(0.5, 0.5, 0.2, "#D3AE3B")
mk = bg("#D20000")
for k in range(8):
    a = math.radians(k * 45 + 22.5)
    mk += line(0.5, 0.5, 0.5 + 0.9 * math.cos(a) / A, 0.5 + 0.9 * math.sin(a), 0.1, "#FFE600")
mk += circ(0.5, 0.5, 0.17, "#D20000") + circ(0.5, 0.5, 0.13, "#FFE600")
F["MK"] = mk
F["AL"] = bg("#E41E20") + poly([(0.5, 0.18), (0.62, 0.42), (0.56, 0.82), (0.5, 0.7), (0.44, 0.82), (0.38, 0.42)], "#1A1A1A")
F["MT"] = vs([W, "#CF142B"]) + rect(0.06, 0.08, 0.1, 0.16, "#9A9A9A")
F["CY"] = bg(W) + poly([(0.32, 0.45), (0.45, 0.3), (0.62, 0.28), (0.7, 0.38), (0.6, 0.5), (0.42, 0.55)], "#D57800") + \
    line(0.38, 0.72, 0.62, 0.72, 0.04, "#4E5B31")
F["DK"] = nordic("#C8102E", W, 12 / 37, 16 / 37, 12 / 28, 16 / 28)
F["NO"] = nordic("#BA0C2F", W, 6 / 22, 10 / 22, 6 / 16, 10 / 16, "#00205B", (7 / 22, 9 / 22), (7 / 16, 9 / 16))
F["SE"] = nordic("#006AA7", "#FECC00", 5 / 16, 7 / 16, 4 / 10, 6 / 10)
F["FI"] = nordic(W, "#003580", 5 / 18, 8 / 18, 4 / 11, 7 / 11)
F["IS"] = nordic("#02529C", W, 7 / 25, 11 / 25, 7 / 18, 11 / 18, "#DC1E35", (8 / 25, 10 / 25), (8 / 18, 10 / 18))
F["EE"] = hs(["#0072CE", "#1A1A1A", W])
F["LV"] = hs(["#9E3039", W, "#9E3039"], [2, 1, 2])
F["LT"] = hs(["#FDB913", "#006A44", "#C1272D"])
F["UA"] = hs(["#0057B7", "#FFD700"])
F["BY"] = hs(["#C8313E", "#4AA657"], [2, 1]) + rect(0, 0, 0.11, 1, W) + rect(0.03, 0, 0.05, 1, "#C8313E")
F["RU"] = hs([W, "#0039A6", "#D52B1E"])
F["MD"] = vs(["#0046AE", "#FFD200", "#CC092F"]) + rect(0.44, 0.33, 0.12, 0.34, "#8C5A2B")
F["TR"] = bg("#E30A17") + circ(0.36, 0.5, 0.25, W) + circ(0.4, 0.5, 0.2, "#E30A17") + star(0.55, 0.5, 0.12, W, rot=180)
il = bg(W) + rect(0, 0.1, 1, 0.15, "#0038B8") + rect(0, 0.75, 1, 0.15, "#0038B8")
r = 0.2
t1 = [(0.5 + r * math.cos(math.radians(a)) / A, 0.5 + r * math.sin(math.radians(a))) for a in (-90, 30, 150)]
t2 = [(0.5 + r * math.cos(math.radians(a)) / A, 0.5 + r * math.sin(math.radians(a))) for a in (90, 210, 330)]
for t in (t1, t2):
    for i in range(3):
        il += line(*t[i], *t[(i + 1) % 3], 0.04, "#0038B8")
F["IL"] = il
F["MC"] = hs(["#CE1126", W])
F["AD"] = vs(["#10069F", "#FEDD00", "#D50032"]) + rect(0.44, 0.33, 0.12, 0.34, "#C7A24B")
F["GE"] = bg(W) + rect(0.5 - 0.1 / A, 0, 0.2 / A, 1, "#FF0000") + rect(0, 0.4, 1, 0.2, "#FF0000") + \
    sum([rect(cx - 0.04 / A, cy - 0.1, 0.08 / A, 0.2, "#FF0000") + rect(cx - 0.1 / A, cy - 0.04, 0.2 / A, 0.08, "#FF0000")
         for cx, cy in ((0.2, 0.2), (0.8, 0.2), (0.2, 0.8), (0.8, 0.8))], [])
F["AM"] = hs(["#D90012", "#0033A0", "#F2A800"])
F["AZ"] = hs(["#0092BC", "#E4002B", "#00AF66"]) + circ(0.46, 0.5, 0.12, W) + circ(0.49, 0.5, 0.1, "#E4002B") + star(0.57, 0.5, 0.06, W, n=8)
F["KZ"] = bg("#00AFCA") + circ(0.5, 0.42, 0.16, "#FEC50C") + rect(0.04, 0, 0.04, 1, "#FEC50C")
F["MA"] = bg("#C1272D") + star(0.5, 0.52, 0.25, "#006233")
F["EG"] = hs(["#CE1126", W, "#1A1A1A"]) + circ(0.5, 0.5, 0.1, "#C09300")
F["AE"] = hs(["#00732F", W, "#1A1A1A"]) + rect(0, 0, 0.25, 1, "#FF0000")
F["SA"] = bg("#006C35") + rect(0.25, 0.62, 0.5, 0.05, W) + rect(0.28, 0.3, 0.44, 0.08, W)
# Americas
us = stripes(13, "#B22234", W) + rect(0, 0, 0.4, 7 / 13, "#3C3B6E")
for i in range(6):
    for j in range(5):
        us += circ(0.035 + i * 0.066, 0.06 + j * 0.105, 0.022, W)
F["US"] = us
leaf = [(0, -0.42), (0.07, -0.28), (0.16, -0.33), (0.13, -0.12), (0.27, -0.22), (0.24, -0.12), (0.36, -0.1), (0.31, 0.0),
        (0.36, 0.04), (0.18, 0.18), (0.2, 0.25), (0.02, 0.22), (0.02, 0.42), (-0.02, 0.42), (-0.02, 0.22), (-0.2, 0.25),
        (-0.18, 0.18), (-0.36, 0.04), (-0.31, 0), (-0.36, -0.1), (-0.24, -0.12), (-0.27, -0.22), (-0.13, -0.12),
        (-0.16, -0.33), (-0.07, -0.28)]
F["CA"] = vs(["#FF0000", W, "#FF0000"], [1, 2, 1]) + poly([(0.5 + x * 0.95 / A, 0.5 + y * 0.95) for x, y in leaf], "#FF0000")
F["MX"] = vs(["#006847", W, "#CE1126"]) + circ(0.5, 0.5, 0.13, "#8C5A2B")
F["BR"] = bg("#009C3B") + poly([(0.08, 0.5), (0.5, 0.1), (0.92, 0.5), (0.5, 0.9)], "#FFDF00") + circ(0.5, 0.5, 0.24, "#002776") + \
    line(0.5 - 0.23 / A, 0.47, 0.5 + 0.23 / A, 0.53, 0.04, W)
F["AR"] = hs(["#74ACDF", W, "#74ACDF"]) + circ(0.5, 0.5, 0.1, "#F6B40E")
F["CL"] = hs([W, "#D52B1E"]) + rect(0, 0, 1 / 3, 0.5, "#0039A6") + star(1 / 6, 0.25, 0.14, W)
F["UY"] = stripes(9, W, "#0038A8") + rect(0, 0, (5 / 9) / A, 5 / 9, W) + circ((2.5 / 9) / A, 2.5 / 9, 0.16, "#FCD116")
ve = hs(["#FFCC00", "#00247D", "#CF142B"])
for k in range(8):
    a = math.radians(200 + k * 20)
    ve += star(0.5 + 0.22 * math.cos(a) / A, 0.6 + 0.22 * math.sin(a), 0.04, W)
F["VE"] = ve
F["CO"] = hs(["#FCD116", "#003893", "#CE1126"], [2, 1, 1])
F["EC"] = hs(["#FFDD00", "#034EA2", "#ED1C24"], [2, 1, 1]) + circ(0.5, 0.45, 0.1, "#8C5A2B")
F["PE"] = vs(["#D91023", W, "#D91023"])
F["CU"] = stripes(5, "#002A8F", W) + poly([(0, 0), (0.45, 0.5), (0, 1)], "#CF142B") + star(0.15, 0.5, 0.17, W)
# Asia / Oceania / Africa
F["JP"] = bg(W) + circ(0.5, 0.5, 0.3, "#BC002D")
F["CN"] = bg("#DE2910") + star(0.17, 0.28, 0.15, "#FFDE00") + star(0.33, 0.1, 0.05, "#FFDE00") + star(0.4, 0.22, 0.05, "#FFDE00") + \
    star(0.4, 0.38, 0.05, "#FFDE00") + star(0.33, 0.5, 0.05, "#FFDE00")
F["TW"] = bg("#FE0000") + rect(0, 0, 0.5, 0.5, "#000095") + star(0.25, 0.25, 0.17, W, n=12, inner=0.6) + circ(0.25, 0.25, 0.08, "#000095") + \
    circ(0.25, 0.25, 0.065, W)
kr = bg(W) + circ(0.5, 0.5, 0.25, "#CD2E3A") + semicircle(0.5, 0.5, 0.25, "#0047A0", 0)
kr += circ(0.5 - 0.125 / A, 0.5, 0.125, "#CD2E3A") + circ(0.5 + 0.125 / A, 0.5, 0.125, "#0047A0")
for cx, cy, a in ((0.2, 0.22, 33), (0.8, 0.22, -33), (0.2, 0.78, -33), (0.8, 0.78, 33)):
    for k in (-1, 0, 1):
        dx, dy = math.cos(math.radians(a + 90)) * 0.06 * k / A, math.sin(math.radians(a + 90)) * 0.06 * k
        ux, uy = math.cos(math.radians(a)) * 0.09 / A, math.sin(math.radians(a)) * 0.09
        kr += line(cx + dx - ux, cy + dy - uy, cx + dx + ux, cy + dy + uy, 0.035, "#1A1A1A")
F["KR"] = kr
F["IN"] = hs(["#FF9933", W, "#138808"]) + circ(0.5, 0.5, 0.13, "#000080") + circ(0.5, 0.5, 0.105, W) + circ(0.5, 0.5, 0.025, "#000080")
F["AU"] = bg("#012169") + union_jack(0, 0, 0.5, 0.5) + star(0.25, 0.75, 0.13, W, n=7) + star(0.75, 0.2, 0.06, W, n=7) + \
    star(0.62, 0.45, 0.06, W, n=7) + star(0.88, 0.4, 0.06, W, n=7) + star(0.75, 0.82, 0.06, W, n=7) + star(0.82, 0.58, 0.035, W)
F["NZ"] = bg("#012169") + union_jack(0, 0, 0.5, 0.5) + sum([star(x, y, 0.08, W) + star(x, y, 0.055, "#C8102E")
                                                            for x, y in ((0.75, 0.2), (0.65, 0.45), (0.86, 0.42), (0.75, 0.8))], [])
F["ZA"] = hs(["#E03C31", "#001489"]) + poly([(0, 0), (0.12, 0), (0.48, 0.38), (1, 0.38), (1, 0.62), (0.48, 0.62), (0.12, 1), (0, 1)], W) + \
    poly([(0, 0.07), (0.04, 0.0), (0.42, 0.44), (1, 0.44), (1, 0.56), (0.42, 0.56), (0.04, 1), (0, 0.93)], "#007749") + \
    poly([(0, 0.16), (0.3, 0.5), (0, 0.84)], "#FFB81C") + poly([(0, 0.24), (0.24, 0.5), (0, 0.76)], "#1A1A1A")
F["PH"] = hs(["#0038A8", "#CE1126"]) + poly([(0, 0), (0.43, 0.5), (0, 1)], W) + circ(0.13, 0.5, 0.1, "#FCD116")
F["ID"] = hs(["#FF0000", W])
F["TH"] = hs(["#A51931", W, "#2D2A4A", W, "#A51931"], [1, 1, 2, 1, 1])

# ---------------------------------------------------------------- names
NAMES = {  # code: (it, en)
    "IT": ("Italia", "Italy"), "SM": ("San Marino", "San Marino"), "VA": ("Città del Vaticano", "Vatican City"),
    "DE": ("Germania", "Germany"), "ES": ("Spagna", "Spain"), "PT": ("Portogallo", "Portugal"), "FR": ("Francia", "France"),
    "GB": ("Regno Unito", "United Kingdom"), "IE": ("Irlanda", "Ireland"), "NL": ("Paesi Bassi", "Netherlands"),
    "BE": ("Belgio", "Belgium"), "LU": ("Lussemburgo", "Luxembourg"), "CH": ("Svizzera", "Switzerland"),
    "LI": ("Liechtenstein", "Liechtenstein"), "AT": ("Austria", "Austria"), "PL": ("Polonia", "Poland"),
    "CZ": ("Repubblica Ceca", "Czech Republic"), "SK": ("Slovacchia", "Slovakia"), "HU": ("Ungheria", "Hungary"),
    "RO": ("Romania", "Romania"), "BG": ("Bulgaria", "Bulgaria"), "GR": ("Grecia", "Greece"), "HR": ("Croazia", "Croatia"),
    "SI": ("Slovenia", "Slovenia"), "RS": ("Serbia", "Serbia"), "BA": ("Bosnia ed Erzegovina", "Bosnia and Herzegovina"),
    "ME": ("Montenegro", "Montenegro"), "MK": ("Macedonia del Nord", "North Macedonia"), "AL": ("Albania", "Albania"),
    "MT": ("Malta", "Malta"), "CY": ("Cipro", "Cyprus"), "DK": ("Danimarca", "Denmark"), "NO": ("Norvegia", "Norway"),
    "SE": ("Svezia", "Sweden"), "FI": ("Finlandia", "Finland"), "IS": ("Islanda", "Iceland"), "EE": ("Estonia", "Estonia"),
    "LV": ("Lettonia", "Latvia"), "LT": ("Lituania", "Lithuania"), "UA": ("Ucraina", "Ukraine"), "BY": ("Bielorussia", "Belarus"),
    "RU": ("Russia", "Russia"), "MD": ("Moldavia", "Moldova"), "TR": ("Turchia", "Turkey"), "IL": ("Israele", "Israel"),
    "MC": ("Monaco", "Monaco"), "AD": ("Andorra", "Andorra"), "GE": ("Georgia", "Georgia"), "AM": ("Armenia", "Armenia"),
    "AZ": ("Azerbaigian", "Azerbaijan"), "KZ": ("Kazakistan", "Kazakhstan"), "MA": ("Marocco", "Morocco"), "EG": ("Egitto", "Egypt"),
    "AE": ("Emirati Arabi Uniti", "United Arab Emirates"), "SA": ("Arabia Saudita", "Saudi Arabia"),
    "US": ("Stati Uniti", "United States"), "CA": ("Canada", "Canada"), "MX": ("Messico", "Mexico"), "BR": ("Brasile", "Brazil"),
    "AR": ("Argentina", "Argentina"), "CL": ("Cile", "Chile"), "UY": ("Uruguay", "Uruguay"), "VE": ("Venezuela", "Venezuela"),
    "CO": ("Colombia", "Colombia"), "EC": ("Ecuador", "Ecuador"), "PE": ("Perù", "Peru"), "CU": ("Cuba", "Cuba"),
    "JP": ("Giappone", "Japan"), "CN": ("Cina", "China"), "TW": ("Taiwan", "Taiwan"), "KR": ("Corea del Sud", "South Korea"),
    "IN": ("India", "India"), "AU": ("Australia", "Australia"), "NZ": ("Nuova Zelanda", "New Zealand"),
    "ZA": ("Sudafrica", "South Africa"), "PH": ("Filippine", "Philippines"), "ID": ("Indonesia", "Indonesia"),
    "TH": ("Thailandia", "Thailand"),
}

# ---------------------------------------------------------------- prefixes (ITU)
PFX_SRC = {
    "IT": "I", "SM": "T7", "VA": "HV", "DE": "DA-DR", "ES": "EA-EH AM-AO", "PT": "CQ-CU", "FR": "F TM TK TO-TQ HW-HY",
    "GB": "G M 2 VP8 VP9 ZB-ZJ", "IE": "EI EJ", "NL": "PA-PI", "BE": "ON-OT", "LU": "LX", "CH": "HB HE", "LI": "HB0 HB3Y",
    "AT": "OE", "PL": "SN-SR 3Z HF", "CZ": "OK OL", "SK": "OM", "HU": "HA HG", "RO": "YO-YR", "BG": "LZ",
    "GR": "SV-SZ J4", "HR": "9A", "SI": "S5", "RS": "YT YU", "BA": "E7", "ME": "4O", "MK": "Z3", "AL": "ZA",
    "MT": "9H", "CY": "5B C4 H2 P3", "DK": "OU-OZ 5P 5Q", "NO": "LA-LN 3Y JW JX", "SE": "SA-SM 7S 8S", "FI": "OF-OJ",
    "IS": "TF", "EE": "ES", "LV": "YL", "LT": "LY", "UA": "UR-UZ EM-EO", "BY": "EU-EW", "RU": "R UA-UI",
    "MD": "ER", "TR": "TA-TC YM", "IL": "4X 4Z", "MC": "3A", "AD": "C3", "GE": "4L", "AM": "EK", "AZ": "4J 4K",
    "KZ": "UN-UQ", "MA": "CN 5C-5G", "EG": "SU SS 6A 6B", "AE": "A6", "SA": "HZ 7Z 8Z",
    "US": "K W N AA-AL", "CA": "VA-VG VO VY CF-CK CY CZ XJ-XO", "MX": "XA-XI 4A-4C 6D-6J",
    "BR": "PP-PY ZV-ZZ", "AR": "LO-LW AY AZ L2-L9", "CL": "CA-CE XQ XR 3G", "UY": "CV-CX", "VE": "YV-YY 4M",
    "CO": "HJ HK 5J 5K", "EC": "HC HD", "PE": "OA-OC 4T", "CU": "CL CM CO T4",
    "JP": "JA-JS 7J-7N 8J-8N", "CN": "B VR XS 3H-3U", "TW": "BM-BQ BU-BX", "KR": "HL DS DT 6K-6N",
    "IN": "VU AT-AW 8T-8Y", "AU": "VK AX VH-VN", "NZ": "ZL ZM", "ZA": "ZR-ZU", "PH": "DU-DZ 4D-4I",
    "ID": "YB-YH PK-PO 8A-8I", "TH": "HS E2",
}

def expand(tok):
    if "-" not in tok:
        return [tok]
    a, b = tok.split("-")
    assert a[:-1] == b[:-1], tok
    base = a[:-1]
    chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    i0, i1 = chars.index(a[-1]), chars.index(b[-1])
    return [base + chars[i] for i in range(i0, i1 + 1)]

PFX = {}
for code, src in PFX_SRC.items():
    for tok in src.split():
        for p in expand(tok):
            if p in PFX and PFX[p] != code:
                sys.exit(f"prefix clash {p}: {PFX[p]} vs {code}")
            PFX[p] = code
# VH-VN expanded includes VI..VM fine; ensure no clash with VA-VG etc. (checked above)

assert set(F) == set(NAMES) == set(PFX_SRC), (set(F) ^ set(NAMES), set(F) ^ set(PFX_SRC))

ORDER = sorted(NAMES, key=lambda c: NAMES[c][0])

def rgb(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]

def f(x): return f"{x:.4f}".rstrip("0").rstrip(".") if abs(x) > 1e-9 else "0"

# ---------------------------------------------------------------- Go
def go_shape(s):
    k = s[0]
    if k == "r":
        _, x, y, w, h, c = s; return f'{{K: \'r\', V: []float64{{{f(x)}, {f(y)}, {f(w)}, {f(h)}}}, C: "{c}"}}'
    if k == "c":
        _, x, y, r, c = s; return f'{{K: \'c\', V: []float64{{{f(x)}, {f(y)}, {f(r)}}}, C: "{c}"}}'
    if k == "l":
        _, x1, y1, x2, y2, w, c = s; return f'{{K: \'l\', V: []float64{{{f(x1)}, {f(y1)}, {f(x2)}, {f(y2)}, {f(w)}}}, C: "{c}"}}'
    if k == "p":
        _, pts, c = s; return f'{{K: \'p\', V: []float64{{{", ".join(f(v) for v in pts)}}}, C: "{c}"}}'

go = ["// Code generated by flags_gen.py. DO NOT EDIT.", "", "package main", "",
      "// flagShape is one primitive of a flag drawn in a 54x34 box.",
      "// K: 'r' rect (x,y,w,h) · 'c' circle (cx,cy,r) · 'l' line (x1,y1,x2,y2,width) · 'p' polygon (x,y,...).",
      "// x,y are normalised to the box; r and width are in units of the box height.",
      "type flagShape struct {", "\tK byte", "\tV []float64", "\tC string", "}", "",
      "// flagCountries lists the countries with a flag, sorted by Italian name.",
      "var flagCountries = []struct{ Code, IT, EN string }{"]
for c in ORDER:
    go.append(f'\t{{"{c}", {json.dumps(NAMES[c][0], ensure_ascii=False)}, {json.dumps(NAMES[c][1])}}},')
go += ["}", "", "var flagShapes = map[string][]flagShape{"]
for c in ORDER:
    go.append(f'\t"{c}": {{')
    for s in F[c]:
        go.append("\t\t" + go_shape(s) + ",")
    go.append("\t},")
go += ["}", "", "// callPrefixes maps ITU callsign prefixes to country codes (longest match wins).", "var callPrefixes = map[string]string{"]
for p in sorted(PFX):
    go.append(f'\t"{p}": "{PFX[p]}",')
go += ["}", ""]
open("../windows/flags_data.go", "w").write("\n".join(go))

# ---------------------------------------------------------------- Swift
def sw_shape(s):
    k = s[0]
    if k == "r":
        _, x, y, w, h, c = s; return f'.rect({f(x)}, {f(y)}, {f(w)}, {f(h)}, "{c}")'
    if k == "c":
        _, x, y, r, c = s; return f'.circle({f(x)}, {f(y)}, {f(r)}, "{c}")'
    if k == "l":
        _, x1, y1, x2, y2, w, c = s; return f'.line({f(x1)}, {f(y1)}, {f(x2)}, {f(y2)}, {f(w)}, "{c}")'
    if k == "p":
        _, pts, c = s; return f'.poly([{", ".join(f(v) for v in pts)}], "{c}")'

sw = ["// Code generated by flags_gen.py. DO NOT EDIT.", "", "import Foundation", "",
      "extension Flags {",
      "    /// Countries with a flag, sorted by Italian name: (code, Italian, English).",
      "    static let countries: [(code: String, it: String, en: String)] = ["]
for c in ORDER:
    sw.append(f'        ("{c}", {json.dumps(NAMES[c][0], ensure_ascii=False)}, {json.dumps(NAMES[c][1])}),')
sw += ["    ]", "", "    static let shapes: [String: [FlagShape]] = ["]
for c in ORDER:
    sw.append(f'        "{c}": [')
    for s in F[c]:
        sw.append("            " + sw_shape(s) + ",")
    sw.append("        ],")
sw += ["    ]", "", "    /// ITU callsign prefixes → country code (longest match wins).", "    static let prefixes: [String: String] = ["]
for p in sorted(PFX):
    sw.append(f'        "{p}": "{PFX[p]}",')
sw += ["    ]", "}", ""]
open("../macOS/Sources/QSLManager/FlagsData.swift", "w").write("\n".join(sw))
print(len(F), "flags,", len(PFX), "prefixes")
