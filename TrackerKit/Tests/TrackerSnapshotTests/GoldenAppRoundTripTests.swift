// GoldenAppRoundTripTests.swift — the round-trip golden: seed an in-memory
// store with the full mock scenario → read DomainSnapshot → adapt via
// StatsSnapshotBuilder → run the FULL engine (computeEventImpacts /
// computeConnections / computePatterns / computeTagFactors + the pearson
// sleep↔impat checksum) → compare against the committed
// Fixtures/golden-app.json with the tolerance.
//
// RECORD / VERIFY PROTOCOL:
//   - Default mode is ASSERT-ONLY: the test FAILS if golden-app.json is
//     missing or differs — it never writes its own expectations (a test that
//     rewrites its expectation file in the same run trivially passes forever).
//   - Recording: run with env RECORD_GOLDEN_APP=1
//       RECORD_GOLDEN_APP=1 swift test --filter GoldenAppRoundTrip
//     which rewrites Fixtures/golden-app.json in the source tree. Review the
//     diff and commit.
//
// DIVERGENCE LIST vs golden-mock.json (recorded 2026-06-09): NONE. The
// store→adapter path reproduces every block bit-identically — the day-tag
// realization drops ZERO tag-days (sleep and head log all 155 demo days, so
// every generated tag-day has a carrier entry and per-day tag order is
// preserved on its single carrier). `goldenAppMatchesGoldenMockBlocks` pins
// that equivalence explicitly; if a future seeding change introduces a real
// divergence, that test is where it must be documented and re-pinned.

import Foundation
import Testing
import TrackerDomain
import TrackerFixtures
@testable import TrackerSnapshot
import TrackerStats
import TrackerStore

@Suite struct GoldenAppRoundTripTests {
    /// store → adapter → full engine vs committed golden-app.json
    /// (or RECORD_GOLDEN_APP=1 to (re)write it).
    @Test func fullEngine_matchesGoldenApp() async throws {
        let mock = try await SharedMock.get()
        let actualData = try encodeGoldenApp(try runFullEngine(mock.snap))

        if ProcessInfo.processInfo.environment["RECORD_GOLDEN_APP"] == "1" {
            try FileManager.default.createDirectory(
                at: FixturePaths.goldenApp.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try actualData.write(to: FixturePaths.goldenApp)
            Issue.record("RECORDED golden-app.json (\(actualData.count) bytes) — review the diff, commit, and re-run WITHOUT RECORD_GOLDEN_APP")
            return
        }

        guard let fixtureData = try? Data(contentsOf: FixturePaths.goldenApp) else {
            Issue.record("missing Fixtures/golden-app.json — record it once with RECORD_GOLDEN_APP=1 swift test --filter GoldenAppRoundTrip")
            return
        }
        let actual = try JSONDecoder().decode(JSONValue.self, from: actualData)
        let expected = try JSONDecoder().decode(JSONValue.self, from: fixtureData)
        expectJSONEqual(actual, expected)
    }

    /// The checksum pinned, now through the FULL persistence path: seed
    /// store → DomainSnapshot → adapter → pearsonPair(sleep, impat).
    @Test func checksum_pearsonSleepImpat_throughStore() async throws {
        let mock = try await SharedMock.get()
        let result = try #require(pearsonPair(
            mock.snap,
            StoreSeeder.mockTrackerIDs["sleep"]!.uuidString,
            StoreSeeder.mockTrackerIDs["impat"]!.uuidString))
        let expected = -0.560789578494126
        #expect(result.n == 133)
        #expect(abs(result.r - expected) <= 1e-9 * abs(expected),
                "r = \(result.r), expected \(expected)")
    }

    /// Divergence pin vs golden-mock.json: with zero dropped tag-days the
    /// store-driven engine output must equal the prototype goldens on EVERY
    /// block — events/connections/patterns AND the tag-dependent blocks.
    /// (allows tag-block divergence; this dataset has none.)
    @Test func goldenAppMatchesGoldenMockBlocks() async throws {
        let mock = try await SharedMock.get()
        let app = try JSONDecoder().decode(
            JSONValue.self, from: encodeGoldenApp(try runFullEngine(mock.snap)))
        let mockGolden = try JSONDecoder().decode(
            JSONValue.self, from: FixturePaths.statsFixture("golden-mock"))

        for block in ["computeEventImpacts", "computeConnections",
                      "computePatterns", "computeTagFactors"] {
            let actual = try #require(app[block], "missing actual block \(block)")
            let expected = try #require(mockGolden[block], "missing mock block \(block)")
            let diffs = jsonDiff(actual: actual, expected: expected, path: block)
            for d in diffs.prefix(10) {
                Issue.record("UNDOCUMENTED divergence vs golden-mock — \(d)")
            }
        }

        // pearson checksum block: golden-mock stores it in the pearsonPair
        // list as {a: "impat", b: "sleep", result: {…}}.
        let pairs = try #require(mockGolden["pearsonPair"]?.arrayValue)
        let entry = try #require(pairs.first {
            if case .string("impat") = ($0["a"] ?? .null),
               case .string("sleep") = ($0["b"] ?? .null) { return true }
            return false
        })
        let expectedResult = try #require(entry["result"])
        let actualPearson = try #require(app["pearsonImpatSleep"])
        for field in ["r", "n", "p", "conf", "sig"] {
            let a = try #require(actualPearson[field])
            let e = try #require(expectedResult[field])
            for d in jsonDiff(actual: a, expected: e, path: "pearson.\(field)") {
                Issue.record("UNDOCUMENTED divergence vs golden-mock — \(d)")
            }
        }
    }
}
