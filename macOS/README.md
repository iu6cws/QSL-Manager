# QSL Manager (macOS, Apple Silicon)

Native SwiftUI app by **IU6CWS** that syncs with the **QRZ.com logbook** and automatically builds QSL cards to send by **e-mail** or to **print**.
It keeps track of who has already received your QSL and who is still waiting for one, in **manual** or **automatic** mode.
Interface in Italian and English.

## Features
- Downloads the whole QRZ.com logbook through the Logbook API (API key).
- QSL status for every QSO: *to send*, *sent by e-mail*, *printed / bureau*, *already sent (QSL_SENT=Y in QRZ)*, *ignored*.
- E-mail lookup with the QRZ XML service (an XML subscription is needed for e-mail addresses), or from the `EMAIL` field of the log.
- Two-sided QSL: a classic QSL **front** (`Resources/QSL_Front_Classic.png`), or your own illustration chosen in Settings and a **vintage-style back** (parchment, dark-red callsign, handwritten 73) with the QSO data. Both are attached to e-mails; printing puts fronts and backs on alternate sheets for double-sided printing.
- Card generated from your station data: callsign, QTH, locator, zones, rig, antennas, signature, colour, optional background image and photo. Up to 4 QSOs per card; PSE/TNX QSL ticked automatically from the QRZ/LoTW confirmation.
- E-mail sending:
  - **Mail app** – opens a ready message with the JPEG card attached;
  - **direct SMTP** – sends immediately (uses the system `curl`, SSL 465 or STARTTLS 587).
- Printing: A4 landscape sheet with 4 cards (with cutting guides) or 14×9 cm card size; PDF and JPEG export.
- **Automatic mode**: every N minutes syncs QRZ, finds new QSOs (from a chosen date), looks up the e-mail and sends the QSL via SMTP. QSOs without e-mail stay in the *No e-mail* list, ready to print.
- Optional write-back to QRZ (`QSL_SENT=Y`, `QSL_SDATE`, `QSL_SENT_VIA`).
- Passwords and API key are stored in the macOS Keychain. Data in `~/Library/Application Support/QSLManager/`.

## Build
Requirements: macOS 14+, Xcode command line tools.

```bash
./make_app.sh
open "build/QSL Manager.app"
```

## Setup
1. **Settings → QRZ.com**: logbook API key (logbook.qrz.com → Settings → API), QRZ username/password for the e-mail lookup.
2. **Settings → QSL card**: your data, colours and images.
3. **Settings → E-mail**: Mail app or SMTP. Gmail: `smtp.gmail.com`, port 465 SSL, with an *app password*. Use *Send test e-mail* to check.
4. **Settings → Automatic**: interval, start date, maximum e-mails per cycle.

---

✨ **Made with AI Claude by IU6CWS**

73 de IU6CWS
