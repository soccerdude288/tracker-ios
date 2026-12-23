import Testing
import Foundation

/// Smoke: the five golden fixture files generated from the JS prototype
/// (tools/golden/gen-stats-vectors.mjs) load as test resources and parse.
/// The full replay suites (StatsGoldenTests) arrive.
enum GoldenFixtures {
    static func url(_ name: String) throws -> URL {
        try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "missing fixture \(name).json — run: TZ=UTC node tools/golden/gen-stats-vectors.mjs"
        )
    }

    static func json(_ name: String) throws -> Any {
        try JSONSerialization.jsonObject(with: Data(contentsOf: url(name)))
    }
}

@Test func goldenFixtures_allFivePresentAndParse() throws {
    for name in ["snapshot-mock", "golden-mock", "golden-synthetic", "golden-primitives", "golden-domain"] {
        let obj = try GoldenFixtures.json(name)
        #expect(obj is [String: Any], "fixture \(name).json should decode to a JSON object")
    }
}

@Test func goldenFixtures_snapshotChecksums() throws {
    let snap = try #require(try GoldenFixtures.json("snapshot-mock") as? [String: Any])
    #expect(snap["totalDays"] as? Int == 154)
    #expect((snap["trackers"] as? [Any])?.count == 6)
    #expect((snap["events"] as? [Any])?.count == 4)
    #expect((snap["tags"] as? [Any])?.count == 19)

    let series = try #require(snap["series"] as? [String: [[String: Any]]])
    #expect(series["sleep"]?.count == 155)  // d = 0...154, daily

    // The pearson checksum the harness asserts before writing
    let mock = try #require(try GoldenFixtures.json("golden-mock") as? [String: Any])
    let pairs = try #require(mock["pearsonPair"] as? [[String: Any]])
    let sleepImpat = try #require(pairs.first {
        ($0["a"] as? String == "impat" && $0["b"] as? String == "sleep") ||
        ($0["a"] as? String == "sleep" && $0["b"] as? String == "impat")
    })
    let result = try #require(sleepImpat["result"] as? [String: Any])
    let r = try #require(result["r"] as? Double)
    #expect(abs(r - (-0.560789578494126)) <= 1e-9 * abs(r))
    #expect(result["n"] as? Int == 133)
}
