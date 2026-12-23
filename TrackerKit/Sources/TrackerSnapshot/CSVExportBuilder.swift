// CSVExportBuilder.swift — DomainSnapshot → the export CSV ("CSV of all
// entries, events, and discovered correlations"). Lives here because the
// export needs the whole stack — store value types AND the stats engine —
// and TrackerSnapshot is the only target allowed to see both
// (Package.swift). The pure escaping/filename primitives live in
// TrackerDomain.CSVFormat.
//
// FILE SHAPE (pinned byte-identically by CSVExportGoldenTests): the export is
// a single CSV with three titled sections separated by blank lines:
//
//   Entries
//   tracker,day,value,value_label,note,tags,source
//   …one row per entry…
//   (blank)
//   Events
//   title,day,note
//   …one row per event…
//   (blank)
//   Correlations
//   pair,r,n,p,conf
//   …one row per discovered correlation…
//
// ROW CONTENT + ORDER (deterministic, documented choices):
//   - Entries: snapshot tracker order (createdAt then UUID — creation order
//     in the app) × ascending day (the store contract). Archived trackers'
//     entries ARE included — the pre-export page says "All tracker entries"
//     and its count (SettingsInputBuilder. exportCounts) counts them, so
//     the row count matches the page. Value = the raw stored value (numbers
//     via jsNumberString — "3", "7.5" — text verbatim); value_label =
//     valLabel ("Yes", option label, "7.5h"); tags joined with ";" (comma
//     is the field separator); source = manual|health|widget|siri.
//   - Events: snapshot order (ascending day, UUID tie-break), archived
//     included (same "All events" count rationale). Columns: title, day,
//     note.
//   - Correlations: "DISCOVERED correlations" = the auto-surfaced Insights
//     default — computeConnections with its gates (|r| ≥ 0.28, p < 0.1, cap
//     4), ACTIVE trackers only, ordered |r| descending (the engine's own
//     pinned order). Pair = "A ↔ B" using tracker display names; r/p via
//     jsNumberString (shortest round-trip — full precision, deterministic).

import Foundation
import TrackerDomain
import TrackerStats
import TrackerStore
import TrackerViewState

public enum CSVExportBuilder {

    public static let entriesHeader = ["tracker", "day", "value", "value_label",
                                       "note", "tags", "source"]
    public static let eventsHeader = ["title", "day", "note"]
    public static let correlationsHeader = ["pair", "r", "n", "p", "conf"]

    /// The full export document. `today`/`calendar` anchor the stats
    /// adapter for the correlations section (same inputs as Insights).
    public static func export(from domain: DomainSnapshot,
                              today: DayKey,
                              calendar: Calendar) -> String {
        var rows: [String] = []

        // ── Entries ────────────────────────────────────────────
        rows.append("Entries")
        rows.append(CSVFormat.row(entriesHeader))
        for tracker in domain.trackers {
            for entry in domain.entries[tracker.id] ?? [] {
                rows.append(CSVFormat.row([
                    tracker.spec.name,
                    DetailDerivation.iso(entry.day),
                    rawValue(entry.value),
                    valLabel(tracker.spec, entry.value),
                    entry.note ?? "",
                    entry.tags.joined(separator: ";"),
                    entry.source.rawValue,
                ]))
            }
        }

        // ── Events ─────────────────────────────────────────────
        rows.append("")
        rows.append("Events")
        rows.append(CSVFormat.row(eventsHeader))
        for event in domain.events {
            rows.append(CSVFormat.row([
                event.title,
                DetailDerivation.iso(event.day),
                event.note ?? "",
            ]))
        }

        // ── Correlations (discovered = Insights defaults) ──
        rows.append("")
        rows.append("Correlations")
        rows.append(CSVFormat.row(correlationsHeader))
        let built = StatsSnapshotBuilder.build(from: domain, today: today,
                                               calendar: calendar)
        let nameByID = Dictionary(
            uniqueKeysWithValues: domain.activeTrackers.map {
                ($0.id.uuidString, $0.spec.name)
            })
        for conn in computeConnections(built.snapshot,
                                       trackers: built.snapshot.trackers) {
            rows.append(CSVFormat.row([
                "\(nameByID[conn.aId] ?? conn.aId) ↔ \(nameByID[conn.bId] ?? conn.bId)",
                jsNumberString(conn.r),
                String(conn.n),
                jsNumberString(conn.p),
                String(conn.conf),
            ]))
        }

        return CSVFormat.document(rows)
    }

    /// UTF-8 bytes of `export` — what the golden test pins and the app
    /// writes through the FileExporting seam.
    public static func exportData(from domain: DomainSnapshot,
                                  today: DayKey,
                                  calendar: Calendar) -> Data {
        Data(export(from: domain, today: today, calendar: calendar).utf8)
    }

    /// Raw stored value column: numbers via the JS-faithful shortest
    /// round-trip ("3", "7.5"), note text verbatim.
    static func rawValue(_ value: EntryValue) -> String {
        switch value {
        case .number(let d): jsNumberString(d)
        case .text(let s): s
        }
    }
}
