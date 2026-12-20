# QSL Manager — macOS & Windows

▶️ **Video:** [QSL Manager on YouTube](https://youtu.be/64KP2is0HLg)  
🆕 **What's new in 1.3:** [QSL Manager 1.3 on YouTube](https://youtu.be/okbDIsMrBxA)

**QSL Manager** syncs your **QRZ.com logbook**, builds **two-sided QSL cards** and sends them by **e-mail** or **prints** them, while keeping track of who has already received your QSL and who is still waiting for one — in **manual** or **automatic** mode.

Available as a native **macOS app (Apple Silicon, SwiftUI)** and as a **Windows x64 app** (single `.exe`). Interface in **Italian and English**.

✨ **Made with AI Claude by IU6CWS**

![Windows version](docs/windows-main.png)

![Log sources](docs/windows-sources.png)

| QSL front (classic, or your own illustration) | QSL back (generated with the QSO data) |
|---|---|
| ![front](docs/qsl-front.jpg) | ![back](docs/qsl-back.jpg) |

**Card templates** — Classic, DX night and Christmas (front and back):

![QSL templates](docs/qsl-templates.jpg)

## Features

- **Log sources, also together** — **QRZ.com** logbook (API key, checked against the total QRZ reports), **MacLoggerDX** on macOS (reads its log directly, read-only, new QSOs appear within seconds), **LoTW** (all uploaded QSOs with confirmations), **eQSL.cc** (received eQSLs), a **local ADIF file** (e.g. exported from MacLoggerDX) and **UDP** in real time from **WSJT-X / JTDX** (“Logged ADIF”), **N1MM** (contact XML) and **Log4OM** or any program sending ADIF. Identical QSOs are joined (same call, date and band, time within ±2 minutes); LoTW/eQSL confirmations mark the QSO as confirmed; each QSO shows its sources.
- **QSL status for every QSO** — *to send*, *no e-mail*, *sent by e-mail*, *printed / already sent*, *already sent in QRZ* (`QSL_SENT=Y`), *ignored*.
- **E-mail lookup** through the QRZ XML service (XML subscription needed), or from the `EMAIL` field of the log.
- **Card templates** — *Classic* (your illustration + vintage back), *DX night* (starry sky, globe, tower and yagi) and *Christmas* (tree, gifts and snow); the DX and Christmas fronts are drawn with your callsign and QTH.
- **Country flag from your callsign** — the flag on the card follows the ITU prefix of your callsign (78 countries, portable calls like `EA8/IU6CWS` handled), or choose it / hide it in the settings.
- **Two-sided QSL** — your own illustration on the front, a vintage back (parchment, dark-red callsign, handwritten “73 de…”, country flag, QSO table with RST received and sent, PSE/TNX QSL ticked automatically from the QRZ/LoTW confirmation). Up to 4 QSOs per card.
- **E-mail** — one message per station with front and back attached (JPEG), with a customizable subject and text (`{CALL} {NAME} {MYCALL} {OPNAME} {QSOS}`). SMTP with SSL (465) or STARTTLS (587); on macOS also through the Mail app.
- **Print** — A4 landscape sheets with 4 cards (2×2) and cutting guides, or 14×9 cm card size; fronts and backs on alternate pages, backs mirrored for double-sided printing (flip on the short edge). PDF and image export.
- **Automatic mode** — every N minutes: sync QRZ, find new QSOs from a chosen date, look up the e-mail and send the QSL (with a maximum per cycle). QSOs without e-mail stay in the *No e-mail* list, ready to print.
- **Bulk marking** — “mark all QSOs up to yesterday as sent”, mark as sent / to send / ignored.
- Optional **write-back to QRZ** (`QSL_SENT`, `QSL_SDATE`, `QSL_SENT_VIA`).
- Passwords and API key stored safely (macOS Keychain / Windows DPAPI).
- **Update notice** — at start and once a day the app checks the GitHub Releases and tells you when a new version is available (can be turned off in *Settings → General*).
- **☕ Buy me a Coffee** button (Ko-fi) in the toolbar.

## Download

- **Windows x64**: download `QSLManager-1.2.0-Windows-x64.zip` from the [Releases](../../releases) page, unzip and run `QSLManager.exe`.
  The app opens in its own window (Microsoft Edge app mode). Windows SmartScreen may warn because the program is not signed: choose *More info → Run anyway*.
- **macOS (Apple Silicon, macOS 14+)**: download `QSLManager-1.3.0-macOS-arm64.zip` from the [Releases](../../releases) page, unzip and drag **QSL Manager.app** to Applications.
  The app is not notarized: the first time right-click it → *Open* → *Open* (or run `xattr -dr com.apple.quarantine "/Applications/QSL Manager.app"`).

## Build from source

### macOS (Swift, macOS 14+)
```bash
cd macOS
./make_app.sh
open "build/QSL Manager.app"
```
Or open `macOS/Package.swift` in Xcode and press ▶︎ Run.

### Windows (Go 1.24+)
```bash
cd windows
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -H=windowsgui" -o QSLManager.exe .
```
Data is kept in `%APPDATA%\QSLManager`.

## Setup

1. **Settings → Log sources**: choose QRZ.com, MacLoggerDX (macOS), LoTW, eQSL, ADIF file and/or UDP (default port 2333; in WSJT-X: *Settings → Reporting → Secondary UDP Server* `127.0.0.1:2333` + *Enable logged contact ADIF broadcast*).
2. **Settings → QRZ.com**: logbook API key (logbook.qrz.com → Settings → API), QRZ username/password for the e-mail lookup.
3. **Settings → QSL card**: your station data, colours, front image.
4. **Settings → E-mail**: SMTP. Gmail: `smtp.gmail.com`, port 465 SSL, with a 16-letter **app password** (myaccount.google.com/apppasswords). Use *Send test e-mail*.
5. **Settings → Automatic**: interval, start date, maximum e-mails per cycle.

## Credits

- Developed by **IU6CWS — Damian, Cupello (JN72IB), Italy**, with **AI Claude**.
- Fonts used for the Windows card renderer: Arvo, Great Vibes, Courier Prime, Crimson Text, Fira Sans — SIL Open Font License (see `windows/fonts`).

73 de IU6CWS

## Author

Damian, **IU6CWS** – Cupello (JN72ib), Italy. 73!

- 🌐 QRZ.com: [qrz.com/db/IU6CWS](https://www.qrz.com/db/IU6CWS)
- ▶️ YouTube: [Radio Station IU6CWS](https://www.youtube.com/@RadioStationIU6CWS)
- 💻 GitHub: [github.com/iu6cws](https://github.com/iu6cws)
- ☕ Ko-fi: [ko-fi.com/iu6cws](https://ko-fi.com/iu6cws)

## License
PolyForm Noncommercial 1.0.0 – free for personal, amateur radio and other non-commercial use; commercial use only with the author's written permission. See [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

## Support
If you find this software useful, you can support its development with a voluntary tip (no goods or services are provided in exchange):

[![Buy me a Coffee at ko-fi.com](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/iu6cws)

