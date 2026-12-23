# Tracker

Tracker is an iPhone app for logging everyday things and seeing which ones move together. It does the work on the device, with plain statistics and no server.

The app is a working prototype. It is not on the App Store.

## What it does

- **Trackers.** Make your own: a number scale, a list of options, yes/no, a number, or a note. Each one has a schedule and an optional reminder. There are 12 starter templates.
- **Today.** Shows what is left to log, what is done and what is overdue. Notes suggest tags from keywords.
- **Events.** Record one-off changes, such as a new routine or a new project.
- **Insights.** Compares trackers before and after each event, looks for pairs that rise and fall together, and points out weekday patterns and trends. You can also pick a pair yourself and pin it.
- **Export.** A CSV of everything, and a one-page PDF summary for a date range.
- **Siri and Shortcuts.** Log a value without opening the app.

Insights are associations, not causes, and none of this is medical advice.

## How it is built

The app is SwiftUI and Swift 6, for iOS 17 and later. It has no third-party dependencies and makes no network requests of its own.

Most of the logic is in a local Swift package, `TrackerKit`:

| Target | Job |
| --- | --- |
| `TrackerDomain` | Value types and rules: schedules, due dates, tags, reminders, CSV |
| `TrackerStats` | The statistics. No dependencies |
| `TrackerStore` | Storage. The only target that imports SwiftData |
| `TrackerSnapshot` | Turns stored data into the input for the statistics and screens |
| `TrackerViewState` | Screen logic without any UI |
| `TrackerFixtures` | Demo data and accessibility identifiers |

`Tracker/` holds the app, the widget extension and their tests.

The statistics began as a JavaScript prototype. The Swift version is a port. To check that both give the same answers, `tools/golden` runs the original JavaScript and saves its results as fixtures. The Swift tests compare against those.

## Build and run

You need a recent Xcode. It was last built with Xcode 27.1.

1. Open `Tracker/Tracker.xcodeproj`.
2. Pick the `Tracker` scheme and an iPhone simulator, then run.

Debug builds start signed in to a made-up account. To see the app with demo data, add these launch arguments to the scheme:

```
--uitest-seed=mock --uitest-today=2026-06-09
```

To run on a device, copy `Tracker/Config/Local.example.xcconfig` to `Tracker/Config/Local.xcconfig` and set your own bundle ID and team ID. Git ignores that file. The app asks for the HealthKit capability, so your team must allow it.

## Tests

```
scripts/test.sh          # package tests, no simulator
scripts/test.sh golden   # check the fixtures against the JavaScript (needs Node)
scripts/test.sh app      # app tests in the simulator
scripts/test.sh ui       # UI tests in the simulator
```

Set `SIMULATOR` to use a simulator other than iPhone 17. Comments in the code call the package, app and UI tests Tier 0, Tier 1 and Tier 2.

## Privacy

Entries stay on the device, in a file protected by iOS encryption. There is no account server, no analytics and no crash reporting. The Keychain holds only the name and email of the local profile. Apple Health access is read-only.

"Delete all data" removes trackers, entries and events. It does not remove the name and email in the Keychain, or the app's settings.

## Limits

- **iCloud sync is off.** The code is there behind a build constant, but it needs an iCloud container and has not been tested. The switch in Settings does nothing yet.
- **Widgets show sample content.** They need an App Group, which is not set up.
- **Sign-in is mostly a mock-up.** Passkeys, Google and account recovery have screens but no backend. Sign in with Apple needs an entitlement that is not set. In a Release build, use the guest option.
- **Apple Health is not tested with real data.** The tests use a fake health store.
- **Face ID lock is not built.**
- **The statistics are simple.** Confidence is 1 minus the p-value, using a normal approximation. There is no correction for testing many pairs, or for one day resembling the next. Treat a strong result as something to look into.

## License

MIT. See [LICENSE](LICENSE).
