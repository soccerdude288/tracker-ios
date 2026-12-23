// CSVFormatTests.swift — unit tests for the pure CSV primitives: RFC 4180
// escaping (commas, quotes, newlines, CR, unicode/emoji), row/document
// assembly, and the filename formatter pinned against fixed dates.

import Testing
import TrackerDomain

@Suite struct CSVFormatTests {

    // ── field escaping (RFC 4180 §2.6/2.7) ─────────────────────

    @Test func plainFieldsPassThroughUnquoted() {
        #expect(CSVFormat.field("Sleep") == "Sleep")
        #expect(CSVFormat.field("") == "")
        #expect(CSVFormat.field("7.5h") == "7.5h")
        // Unicode + emoji are NOT a quoting trigger — bytes pass verbatim.
        #expect(CSVFormat.field("Mood 📝 ノート") == "Mood 📝 ノート")
        #expect(CSVFormat.field("😤 Impatience") == "😤 Impatience")
    }

    @Test func commaForcesQuoting() {
        #expect(CSVFormat.field("rough day, slept badly")
                == "\"rough day, slept badly\"")
    }

    @Test func embeddedQuotesAreDoubledAndQuoted() {
        #expect(CSVFormat.field("said \"fine\"") == "\"said \"\"fine\"\"\"")
        #expect(CSVFormat.field("\"") == "\"\"\"\"")
    }

    @Test func newlinesForceQuoting() {
        #expect(CSVFormat.field("line one\nline two") == "\"line one\nline two\"")
        #expect(CSVFormat.field("a\r\nb") == "\"a\r\nb\"")
        #expect(CSVFormat.field("cr\ronly") == "\"cr\ronly\"")
    }

    @Test func combinedSpecialsEscapeOnce() {
        #expect(CSVFormat.field("a,\"b\"\nc") == "\"a,\"\"b\"\"\nc\"")
        // Emoji alongside a comma: quoted, emoji untouched.
        #expect(CSVFormat.field("tired 😴, impatient") == "\"tired 😴, impatient\"")
    }

    // ── row / document assembly ────────────────────────────────

    @Test func rowJoinsEscapedFields() {
        #expect(CSVFormat.row(["a", "b,c", "d"]) == "a,\"b,c\",d")
        #expect(CSVFormat.row([]) == "")
    }

    @Test func documentUsesLFAndTrailingNewline() {
        #expect(CSVFormat.document(["a,b", "c,d"]) == "a,b\nc,d\n")
        #expect(CSVFormat.document([""]) == "\n")
    }

    // ── filename formatter (fixed dates) ─────────────

    @Test func exportFileName_fixedDates() {
        #expect(CSVFormat.exportFileName(month: 6, year: 2026)
                == "tracker-export-Jun-2026.csv")
        #expect(CSVFormat.exportFileName(month: 1, year: 2026)
                == "tracker-export-Jan-2026.csv")
        #expect(CSVFormat.exportFileName(month: 12, year: 2031)
                == "tracker-export-Dec-2031.csv")
        #expect(CSVFormat.exportFileName(for: DayKey(year: 2026, month: 6, day: 9))
                == "tracker-export-Jun-2026.csv")
    }
}
