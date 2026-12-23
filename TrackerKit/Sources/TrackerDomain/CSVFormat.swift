// CSVFormat.swift — pure CSV building blocks for the data export. Escaping
// + row/document assembly + the filename formatter. No Foundation
// formatters, no locale — every output is a pure function of its inputs so
// the golden-export fixture is byte-identical across machines.
//
// FORMAT DECISIONS (pinned by CSVExportGoldenTests):
//   - Quoting per RFC 4180 §2.6/2.7: a field is quoted IFF it contains a
//     comma, a double quote, CR, or LF; embedded quotes are doubled.
//     Unquoted fields pass through verbatim (unicode/emoji untouched).
//   - Row terminator is LF ("\n"), not the RFC's CRLF — chosen for clean
//     git diffs of the committed golden file and stable cross-platform
//     bytes. Field-embedded newlines (either kind) survive via quoting,
//     so the file round-trips through RFC 4180 readers.
//   - The document ends with a single trailing LF (clean-diff precedent:
//     golden-app.json).

public enum CSVFormat {

    /// RFC 4180 field escaping: quote iff the raw value contains
    /// `,` `"` CR or LF; double any embedded quotes. Scalar-level scan —
    /// `String.contains("\n")` would MISS a "\r\n" pair (one grapheme
    /// cluster in Swift, not equal to Character "\n").
    public static func field(_ raw: String) -> String {
        let needsQuoting = raw.unicodeScalars.contains {
            $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r"
        }
        guard needsQuoting else { return raw }
        return "\"" + raw.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// One CSV record (no terminator) — fields escaped and comma-joined.
    public static func row(_ fields: [String]) -> String {
        fields.map(field).joined(separator: ",")
    }

    /// Joins records with LF and appends the single trailing LF.
    public static func document(_ rows: [String]) -> String {
        rows.joined(separator: "\n") + "\n"
    }

    // ── filename ────────────────────────────────────

    static let monthShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                             "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// `tracker-export-{MMM}-{yyyy}.csv` — e.g. "tracker-export-Jun-2026.csv".
    /// English month abbreviations (prototype copy), never locale-dependent.
    public static func exportFileName(month: Int, year: Int) -> String {
        precondition((1...12).contains(month), "month out of range")
        return "tracker-export-\(monthShort[month - 1])-\(year).csv"
    }

    /// Filename for the calendar day the export runs on.
    public static func exportFileName(for day: DayKey) -> String {
        exportFileName(month: day.month, year: day.year)
    }
}
