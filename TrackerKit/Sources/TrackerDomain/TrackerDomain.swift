/// TrackerDomain — pure Sendable value types and UI-free domain rules. No
/// SwiftData, no UI, no Date()/Calendar.current: calendars and "today" are always
/// injected as parameters.
public enum TrackerDomainInfo {
    /// Module version; bumped when the real API landed.
    public static let version = "0.1.0"
}
