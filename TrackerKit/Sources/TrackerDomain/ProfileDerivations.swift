// ProfileDerivations.swift — pure derivations: initials, first name, email
// validation, account display, greeting, reminder label.

import Foundation

/// Derived initials: first letter of the first two space-separated
/// name parts, uppercased. Faithful port of
/// `(name||'?').split(' ').map(s=>s[0]).slice(0,2).join('').toUpperCase()`
/// — including the empty-name '?' default and the empty-component behavior
/// on doubled spaces ("Jordan  Avery" → "J").
public func initials(fromName name: String) -> String {
    let effective = name.isEmpty ? "?" : name
    return effective
        .components(separatedBy: " ")
        .prefix(2)
        .compactMap { $0.first.map(String.init) }
        .joined()
        .uppercased()
}

/// First whitespace-delimited word of a name ("Jordan Avery" → "Jordan").
/// Empty/whitespace-only names → nil.
public func firstName(fromName name: String) -> String? {
    name.split(whereSeparator: \.isWhitespace).first.map(String.init)
}

/// Email validation (prototype `/\S+@\S+\.\S+/`). Deliberately UNANCHORED —
/// a faithful port: "a@b.c" passes, "a@b" and "@b.c" fail, "a b@c.d" PASSES
/// (the substring "b@c.d" matches). Do not anchor.
public func isValidEmail(_ text: String) -> Bool {
    text.range(of: DomainConstants.emailRegexPattern, options: .regularExpression) != nil
}

/// Sign-in account-display derivation: `(user.trim() ||
/// 'jordan.avery') + (user.includes('@') ? '' : '@icloud.com')`. Note the
/// faithful quirk: the `@` membership test runs on the RAW input, not the
/// trimmed/defaulted value.
public func accountDisplay(forUserInput user: String) -> String {
    let trimmed = user.trimmingCharacters(in: .whitespacesAndNewlines)
    let base = trimmed.isEmpty ? "jordan.avery" : trimmed
    return base + (user.contains("@") ? "" : "@icloud.com")
}

/// Greeting copy by local hour: hour < 12 → "Good morning",
/// < 18 → "Good afternoon", else "Good evening".
public func greeting(forHour hour: Int) -> String {
    hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
}

/// Greeting for an injected date + calendar (never reads a real clock).
public func greeting(at date: Date, calendar: Calendar) -> String {
    greeting(forHour: calendar.component(.hour, from: date))
}

/// 12-hour reminder-time label (the prototype `remLabel`): "21:00" → "9:00
/// PM", "08:00" → "8:00 AM", "00:30" → "12:30 AM", "12:00" → "12:00 PM".
/// nil/missing time falls back to "21:00".
public func remLabel(_ time: String?) -> String {
    let t = time ?? DomainConstants.reminderFallbackTime
    let parts = t.split(separator: ":").compactMap { Int($0) }
    let h = parts.count > 0 ? parts[0] : 21
    let m = parts.count > 1 ? parts[1] : 0
    let ap = h < 12 ? "AM" : "PM"
    var h12 = h % 12
    if h12 == 0 { h12 = 12 }
    return "\(h12):" + String(format: "%02d", m) + " \(ap)"
}
