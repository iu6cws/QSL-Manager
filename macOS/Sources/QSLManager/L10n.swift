import Foundation

/// Simple two-language (Italian / English) string table.
enum L10n {
    static var lang: String {
        UserDefaults.standard.string(forKey: "language") ?? "it"
    }

    static let table: [String: (it: String, en: String)] = [
        // Sidebar / filters
        "filter.pending": ("Da inviare", "To send"),
        "filter.noEmail": ("Senza email", "No e-mail"),
        "filter.sentEmail": ("Inviate via email", "Sent by e-mail"),
        "filter.sentPrint": ("Stampate / già inviate", "Printed / already sent"),
        "filter.sentQRZ": ("Già inviate (QRZ)", "Already sent (QRZ)"),
        "filter.ignored": ("Ignorate", "Ignored"),
        "filter.all": ("Tutti i QSO", "All QSOs"),
        "sidebar.title": ("QSL", "QSL"),

        // Columns
        "col.status": ("Stato", "Status"),
        "col.call": ("Nominativo", "Callsign"),
        "col.date": ("Data", "Date"),
        "col.utc": ("UTC", "UTC"),
        "col.band": ("Banda", "Band"),
        "col.mode": ("Modo", "Mode"),
        "col.rstR": ("RST R", "RST R"),
        "col.rstS": ("RST S", "RST S"),
        "col.name": ("Nome", "Name"),
        "col.email": ("Email", "E-mail"),

        // Status labels
        "st.pending": ("Da inviare", "To send"),
        "st.email": ("Email", "E-mail"),
        "st.print": ("Stampata", "Printed"),
        "st.manual": ("Inviata", "Sent"),
        "st.qrz": ("QRZ: inviata", "QRZ: sent"),
        "st.ignored": ("Ignorata", "Ignored"),
        "st.confirmed": ("Confermato", "Confirmed"),

        // Toolbar / actions
        "act.sync": ("Sincronizza QRZ", "Sync QRZ"),
        "act.lookup": ("Cerca email", "Find e-mail"),
        "act.sendEmail": ("Invia email", "Send e-mail"),
        "act.print": ("Stampa", "Print"),
        "act.savePDF": ("Salva PDF", "Save PDF"),
        "act.saveJPG": ("Salva immagini", "Save images"),
        "act.markSent": ("Segna come inviata", "Mark as sent"),
        "act.markSentEmail": ("Inviata via email", "Sent by e-mail"),
        "act.markSentPrint": ("Inviata stampata / buro", "Sent printed / bureau"),
        "act.markPending": ("Segna da inviare", "Mark as to send"),
        "act.ignore": ("Ignora", "Ignore"),
        "act.auto": ("Automatico", "Automatic"),
        "act.runAutoNow": ("Esegui ciclo automatico ora", "Run automatic cycle now"),
        "act.selectPending": ("Seleziona tutte da inviare", "Select all to send"),
        "act.settings": ("Impostazioni…", "Settings…"),
        "act.testEmail": ("Invia email di prova a me stesso", "Send test e-mail to myself"),
        "act.testQRZ": ("Prova connessione", "Test connection"),
        "act.choose": ("Scegli…", "Choose…"),
        "act.remove": ("Rimuovi", "Remove"),
        "act.clearLog": ("Pulisci registro", "Clear log"),

        // Menus
        "menu.qsl": ("QSL", "QSL"),
        "menu.language": ("Lingua", "Language"),
        "print.layoutA4": ("Foglio A4 (4 QSL per pagina)", "A4 sheet (4 QSLs per page)"),
        "print.layoutCard": ("Formato cartolina 14x9 cm", "Card size 14x9 cm"),

        // Panels
        "preview": ("Anteprima QSL", "QSL preview"),
        "preview.none": ("Seleziona uno o più QSO per vedere l'anteprima", "Select one or more QSOs to preview"),
        "activity": ("Registro attività", "Activity log"),
        "search": ("Cerca nominativo", "Search callsign"),
        "selected": ("selezionati", "selected"),
        "lastSync": ("Ultima sincronizzazione", "Last sync"),
        "never": ("mai", "never"),
        "autoOn": ("Automatico attivo – ogni %d min", "Automatic on – every %d min"),
        "autoOff": ("Modalità manuale", "Manual mode"),
        "qsoCount": ("%d QSO", "%d QSOs"),

        // Settings tabs
        "set.general": ("Generale", "General"),
        "set.qrz": ("QRZ.com", "QRZ.com"),
        "set.card": ("Cartolina QSL", "QSL card"),
        "set.email": ("Email", "E-mail"),
        "set.auto": ("Automatico", "Automatic"),

        "set.language": ("Lingua interfaccia", "Interface language"),
        "set.honorQRZ": ("Considera inviate le QSL già segnate “inviate” nel logbook QRZ", "Treat QSLs already marked “sent” in the QRZ logbook as sent"),
        "set.apiKey": ("API key del logbook QRZ", "QRZ logbook API key"),
        "set.apiKeyHelp": ("La trovi su logbook.qrz.com → Settings → API Access Key.", "Find it at logbook.qrz.com → Settings → API Access Key."),
        "set.xmlUser": ("Utente QRZ (per cercare le email)", "QRZ username (for e-mail lookup)"),
        "set.xmlPass": ("Password QRZ", "QRZ password"),
        "set.xmlHelp": ("La ricerca dell'email usa il servizio XML di QRZ (serve un abbonamento XML per avere l'email).", "E-mail lookup uses the QRZ XML service (an XML subscription is needed to get e-mail addresses)."),
        "set.writeBack": ("Dopo l'invio aggiorna il logbook QRZ (QSL_SENT = Y)", "After sending, update the QRZ logbook (QSL_SENT = Y)"),
        "set.writeBackHelp": ("Rimanda il QSO a QRZ con l'opzione REPLACE. Lascialo spento se non sei sicuro.", "Re-uploads the QSO to QRZ with the REPLACE option. Leave it off if unsure."),

        "set.myCall": ("Nominativo", "Callsign"),
        "set.opName": ("Nome operatore", "Operator name"),
        "set.qthLine": ("QTH", "QTH"),
        "set.locatorLine": ("Locatore / altitudine", "Locator / altitude"),
        "set.zonesLine": ("Zone", "Zones"),
        "set.stationLine": ("Stazione", "Station"),
        "set.antennaLine": ("Antenne", "Antennas"),
        "set.footer": ("Firma / saluti", "Signature / greetings"),
        "set.accent": ("Colore principale", "Main colour"),
        "set.bgImage": ("Immagine di sfondo", "Background image"),
        "set.bgOpacity": ("Velatura sfondo", "Background veil"),
        "set.photo": ("Foto / logo", "Photo / logo"),
        "set.none": ("nessuna", "none"),
        "set.style": ("Stile", "Style"),
        "set.style.vintage": ("Vintage (come la tua QSL)", "Vintage (like your QSL)"),
        "set.style.modern": ("Moderno", "Modern"),
        "set.front": ("Fronte QSL (illustrazione)", "QSL front (illustration)"),
        "set.frontHelp": ("Il fronte viene allegato alle email e stampato prima del retro (stampa fronte/retro).", "The front is attached to e-mails and printed before the back (double-sided printing)."),
        "set.headerLine": ("Intestazione", "Header"),
        "set.slogan": ("Motto", "Motto"),
        "set.tagline": ("Riga in basso", "Bottom line"),
        "side.back": ("Retro", "Back"),
        "side.front": ("Fronte", "Front"),

        "set.emailMethod": ("Invio manuale con", "Manual sending with"),
        "set.method.mail": ("App Mail (apre il messaggio)", "Mail app (opens the message)"),
        "set.method.smtp": ("SMTP diretto (invia subito)", "Direct SMTP (sends immediately)"),
        "set.fromName": ("Nome mittente", "Sender name"),
        "set.fromEmail": ("Email mittente", "Sender e-mail"),
        "set.smtpHost": ("Server SMTP", "SMTP server"),
        "set.smtpPort": ("Porta", "Port"),
        "set.smtpSecurity": ("Sicurezza", "Security"),
        "set.smtpUser": ("Utente SMTP", "SMTP user"),
        "set.smtpPass": ("Password SMTP", "SMTP password"),
        "set.smtpHelp": ("Gmail: smtp.gmail.com, porta 465 SSL, con una “password per le app”.", "Gmail: smtp.gmail.com, port 465 SSL, with an “app password”."),
        "smtp.loginHint": ("utente o password rifiutati. Con Gmail serve una “password per le app” di 16 lettere (myaccount.google.com/apppasswords, con la verifica in due passaggi attiva), non la password normale.", "user or password refused. Gmail needs a 16-letter “app password” (myaccount.google.com/apppasswords, with 2-Step Verification on), not the normal password."),
        "set.subject": ("Oggetto", "Subject"),
        "set.body": ("Testo del messaggio", "Message text"),
        "set.placeholders": ("Segnaposto: {CALL} {NAME} {MYCALL} {OPNAME} {QSOS}", "Placeholders: {CALL} {NAME} {MYCALL} {OPNAME} {QSOS}"),

        "set.autoMode": ("Invio automatico attivo", "Automatic sending on"),
        "set.autoHelp": ("In automatico l'app sincronizza QRZ, cerca l'email e spedisce la QSL via SMTP ai nuovi QSO. I QSO senza email restano nella lista “Senza email” per la stampa.", "In automatic mode the app syncs QRZ, looks up the e-mail and sends the QSL via SMTP to new QSOs. QSOs without e-mail stay in the “No e-mail” list for printing."),
        "set.autoInterval": ("Intervallo (minuti)", "Interval (minutes)"),
        "set.autoSince": ("Solo QSO a partire dal", "Only QSOs from"),
        "set.autoMax": ("Massimo email per ciclo", "Maximum e-mails per cycle"),

        // Log messages
        "log.countMismatch": ("Attenzione: QRZ dichiara %d QSO ma ne sono stati scaricati %d", "Warning: QRZ reports %d QSOs but %d were downloaded"),
        "log.synced": ("Sincronizzati %d QSO da QRZ.com", "Synced %d QSOs from QRZ.com"),
        "log.noApiKey": ("Inserisci l'API key di QRZ nelle impostazioni", "Enter the QRZ API key in Settings"),
        "log.noXml": ("Per cercare le email servono utente e password QRZ", "QRZ username and password are needed to look up e-mails"),
        "log.noEmail": ("%@: nessuna email trovata", "%@: no e-mail found"),
        "log.emailFound": ("%@: email trovata", "%@: e-mail found"),
        "log.sent": ("QSL inviata via email a %@ (%@)", "QSL sent by e-mail to %@ (%@)"),
        "log.composed": ("Messaggio per %@ aperto in Mail", "Message for %@ opened in Mail"),
        "log.printed": ("Stampate %d QSL", "Printed %d QSLs"),
        "log.error": ("Errore: %@", "Error: %@"),
        "log.autoStart": ("Ciclo automatico avviato", "Automatic cycle started"),
        "log.autoNeedsSMTP": ("L'invio automatico richiede la configurazione SMTP", "Automatic sending needs the SMTP configuration"),
        "log.writeBack": ("Logbook QRZ aggiornato per %@", "QRZ logbook updated for %@"),
        "log.testSent": ("Email di prova inviata a %@", "Test e-mail sent to %@"),
        "log.qrzOK": ("Connessione QRZ OK", "QRZ connection OK"),
        "log.lookupDone": ("Ricerca email completata", "E-mail lookup finished"),

        "confirm.sendTitle": ("Inviare %d QSL via email?", "Send %d QSLs by e-mail?"),
        "confirm.send": ("Invia", "Send"),
        "act.markOld": ("Segna come inviate tutte fino a ieri…", "Mark all up to yesterday as sent…"),
        "confirm.markOld": ("Segnare come inviate %d QSL fino a ieri?", "Mark %d QSLs up to yesterday as sent?"),
        "confirm.markOldInfo": ("Restano “da inviare” solo i QSO di oggi e quelli nuovi. Puoi annullare per singoli QSO con “Segna da inviare”.", "Only today's and new QSOs stay “to send”. You can undo for single QSOs with “Mark as to send”."),
        "log.markedOld": ("%d QSL fino a ieri segnate come inviate", "%d QSLs up to yesterday marked as sent"),
        "cancel": ("Annulla", "Cancel"),
    ]
}

func L(_ key: String) -> String {
    guard let e = L10n.table[key] else { return key }
    return L10n.lang == "it" ? e.it : e.en
}
