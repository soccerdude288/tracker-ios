// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TrackerKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(
            name: "TrackerKit",
            targets: ["TrackerDomain", "TrackerStats", "TrackerStore", "TrackerFixtures", "TrackerSnapshot", "TrackerViewState"]
        ),
    ],
    targets: [
        // Pure Sendable value types: day model, kinds, normalization, due logic,
        // tag lexicon, templates, constants. No SwiftData, no UI. Bundles the
        // versioned TAG_KEYWORDS lexicon as a JSON resource.
        .target(
            name: "TrackerDomain",
            resources: [.copy("Resources/tag-keywords.json")]
        ),

        // Sealed stats.js port. Zero dependencies — no Foundation date math.
        .target(name: "TrackerStats"),

        // The ONLY target that imports SwiftData: @Model types + store
        // actor.
        .target(name: "TrackerStore", dependencies: ["TrackerDomain"]),

        // mulberry32 + buildSeries/buildDayTags port, demo data, UI-test seeds, AXIDs.
        .target(name: "TrackerFixtures", dependencies: ["TrackerDomain"]),

        // Bridge layer: store DomainSnapshot → StatsSnapshot adapter +
        // --uitest-seed scenario seeders. A separate target because no existing
        // one may host it: TrackerStats is the sealed zero-dependency engine,
        // TrackerDomain must not import TrackerStats, TrackerStore stays the
        // lone SwiftData importer with no stats knowledge, and TrackerFixtures
        // is pure fixture data. TrackerSnapshot is the only target allowed to
        // see the whole stack. TodayInputBuilder maps
        // DomainSnapshot onto the pure TodayDerivation input (TrackerViewState
        // stays store-free; this layer is the one allowed to see the whole
        // stack).
        .target(
            name: "TrackerSnapshot",
            dependencies: ["TrackerDomain", "TrackerStats", "TrackerStore", "TrackerFixtures",
                           "TrackerViewState"]
        ),

        // View-state layer: pure, Sendable, UI-free derivation structs and the
        // LOCKED design-token value tables (golden hexes from
        // tools/oklch2srgb.py, radii, type scale, metrics). The app target
        // maps these values to SwiftUI Color/Font; Tier-0 tests pin them here.
        // No SwiftUI/UIKit import — ever.
        .target(name: "TrackerViewState", dependencies: ["TrackerDomain"]),

        .testTarget(name: "TrackerDomainTests", dependencies: ["TrackerDomain"]),
        .testTarget(
            name: "TrackerViewStateTests",
            dependencies: ["TrackerViewState", "TrackerDomain", "TrackerFixtures"]
        ),
        // TrackerFixtures supplies the seeded RNG (Mulberry32) for the
        // property layer; TrackerStats itself stays dependency-free.
        .testTarget(
            name: "TrackerStatsTests",
            dependencies: ["TrackerStats", "TrackerFixtures"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "TrackerStoreTests", dependencies: ["TrackerStore"]),
        .testTarget(name: "TrackerFixturesTests", dependencies: ["TrackerFixtures"]),
        // golden-app.json lives in Tests/TrackerSnapshotTests/Fixtures/ and is
        // read via #filePath — no SPM resource declaration, so
        // RECORD_GOLDEN_APP=1 can rewrite the committed file in place.
        // TrackerViewState: the mock-seeded TodayDerivation path (seed →
        // DomainSnapshot → TodayInputBuilder → derive) is pinned here, next to
        // the seeder it exercises.
        .testTarget(
            name: "TrackerSnapshotTests",
            dependencies: ["TrackerSnapshot", "TrackerStore", "TrackerStats",
                           "TrackerFixtures", "TrackerDomain", "TrackerViewState"],
            exclude: ["Fixtures"]
        ),
    ]
)
