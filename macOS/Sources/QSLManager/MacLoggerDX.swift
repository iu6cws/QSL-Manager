import Foundation
import SQLite3

/// Reads the MacLoggerDX log (SQLite) in READ-ONLY mode: the log is never modified.
enum MacLoggerDX {
    static let defaultPath = "~/Documents/MLDX_Logs/MacLoggerDX.sql"

    static func expanded(_ path: String) -> String {
        NSString(string: path.isEmpty ? defaultPath : path).expandingTildeInPath
    }

    /// Changes whenever MacLoggerDX writes a QSO (also in the -wal file).
    static func fingerprint(_ path: String) -> String {
        let p = expanded(path)
        return [p, p + "-wal"].compactMap { f -> String? in
            guard let a = try? FileManager.default.attributesOfItem(atPath: f) else { return nil }
            let t = (a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let s = (a[.size] as? NSNumber)?.int64Value ?? 0
            return "\(t)-\(s)"
        }.joined(separator: ";")
    }

    private static func text(_ s: OpaquePointer, _ i: Int32) -> String {
        guard let c = sqlite3_column_text(s, i) else { return "" }
        return String(cString: c).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func qslYes(_ v: String) -> Bool {
        let s = v.uppercased()
        return !s.isEmpty && !["N", "R", "I", "Q", "0"].contains(s)
    }

    static func read(_ path: String) throws -> [Record] {
        let file = expanded(path)
        guard FileManager.default.fileExists(atPath: file) else {
            throw AppError(String(format: L("log.mldxMissing"), file))
        }
        let uri = "file:" + file.replacingOccurrences(of: "%", with: "%25").replacingOccurrences(of: "?", with: "%3f")
            .replacingOccurrences(of: "#", with: "%23") + "?mode=ro"
        var db: OpaquePointer?
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let h = db else {
            let e = db.map { String(cString: sqlite3_errmsg($0)) } ?? "sqlite"
            sqlite3_close(db)
            throw AppError("MacLoggerDX: \(e) – " + L("log.mldxAccess"))
        }
        defer { sqlite3_close(h) }
        sqlite3_busy_timeout(h, 5000)

        func rows(_ sql: String, _ each: (OpaquePointer) -> Void) throws {
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(h, sql, -1, &st, nil) == SQLITE_OK, let s = st else {
                throw AppError("MacLoggerDX: " + String(cString: sqlite3_errmsg(h)))
            }
            defer { sqlite3_finalize(s) }
            while sqlite3_step(s) == SQLITE_ROW { each(s) }
        }

        var tables: [String] = []
        try rows("SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'qso_table%'") { tables.append(text($0, 0)) }
        guard let table = tables.sorted().last else { throw AppError(L("log.mldxTable")) }
        var present = Set<String>()
        try rows("PRAGMA table_info(\"\(table)\")") { present.insert(text($0, 1)) }

        let cols = ["qso_start", "qso_done", "call", "tx_frequency", "band_tx", "band_rx", "mode",
                    "rst_sent", "rst_received", "qsl_sent", "qsl_received", "first_name", "last_name",
                    "city", "dxcc_country", "grid", "email", "my_call"]
        let sel = cols.map { present.contains($0) ? "\"\($0)\"" : "NULL" }.joined(separator: ", ")

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(identifier: "UTC")
        var out: [Record] = []
        try rows("SELECT \(sel) FROM \"\(table)\"") { s in
            let call = text(s, 2).uppercased()
            let start = sqlite3_column_double(s, 0)
            guard !call.isEmpty, start > 0 else { return }
            let d = Date(timeIntervalSince1970: start)
            fmt.dateFormat = "yyyyMMdd"; let date = fmt.string(from: d)
            fmt.dateFormat = "HHmmss"; let time = fmt.string(from: d)
            var mode = text(s, 6).uppercased()
            if mode == "UCW" || mode == "LCW" { mode = "CW" }
            if mode == "USB" || mode == "LSB" { mode = "SSB" }
            var band = text(s, 4).lowercased()
            if band.isEmpty { band = text(s, 5).lowercased() }
            let freq = sqlite3_column_double(s, 3)
            if band.isEmpty, freq > 0 { band = UDPParser.band(for: freq) }
            var r: Record = ["call": call, "qso_date": date, "time_on": time, "band": band, "mode": mode,
                             "rst_sent": text(s, 7), "rst_rcvd": text(s, 8), "app_qslm_src": "mldx"]
            if freq > 0 { r["freq"] = String(format: "%.5f", freq) }
            let name = [text(s, 11), text(s, 12)].filter { !$0.isEmpty }.joined(separator: " ")
            if !name.isEmpty { r["name"] = name }
            if !text(s, 13).isEmpty { r["qth"] = text(s, 13).capitalized }
            if !text(s, 14).isEmpty { r["country"] = text(s, 14) }
            if !text(s, 15).isEmpty { r["gridsquare"] = text(s, 15) }
            if text(s, 16).contains("@") { r["email"] = text(s, 16) }
            if qslYes(text(s, 9)) { r["qsl_sent"] = "Y" }
            if qslYes(text(s, 10)) { r["qsl_rcvd"] = "Y" }
            out.append(r)
        }
        return out
    }
}
