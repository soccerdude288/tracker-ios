// AuthServicing.swift — the passwordless-auth seam. The entire auth UX runs
// against this protocol: FakeAuthService in CI/DEBUG (deterministic, zero
// entitlements), LiveAuthService in Release (Sign in with Apple and
// guest entry — see LiveAuthService.swift). No credential material ever
// crosses this boundary; the app only sees name + email.

import Foundation

/// The account identity the auth layer hands the app. Codable so the
/// Keychain session store can round-trip it.
struct AuthProfile: Equatable, Sendable, Codable {
    var name: String
    var email: String
}

/// Session state — the `signedIn` gate reads this at boot.
enum AuthSession: Equatable, Sendable {
    case signedOut
    case signedIn(AuthProfile)

    var isSignedIn: Bool {
        if case .signedIn = self { return true }
        return false
    }

    var profile: AuthProfile? {
        if case .signedIn(let profile) = self { return profile }
        return nil
    }
}

enum AuthError: Error, Equatable {
    /// Live path without the WebAuthn relying-party backend (see
    /// LiveAuthService.swift).
    case backendUnavailable
    /// Scripted fake failure (`--uitest-auth-outcome=error`).
    case failed
}

/// Main-actor by design: session feeds SwiftUI gating directly, and every
/// caller is a view/model on the main actor.
@MainActor
protocol AuthServicing: AnyObject {
    var session: AuthSession { get }

    /// Create-account passkey registration. Success establishes the session
    /// with the given (already-trimmed) profile.
    func registerPasskey(name: String, email: String) async throws -> AuthProfile
    /// Returning sign-in assertion. Success establishes the session with
    /// the account's stored profile.
    func signInPasskey() async throws -> AuthProfile
    /// Sign in with Apple — authenticates without the passkey prompt,
    /// profile supplied by the provider.
    func signInWithApple() async throws -> AuthProfile
    /// Optional Google path — same contract as Apple.
    func signInWithGoogle() async throws -> AuthProfile
    /// Request a recovery email. Never changes the session.
    func recover(email: String) async throws
    /// Local-only entry: establish a signed-in session with a blank,
    /// device-local profile (no backend, no credential). Lets a fresh
    /// install reach the app before the WebAuthn relying-party exists; the
    /// account-bearing paths above stay backend-gated. The session persists
    /// like any other (survives relaunch); the user can set their name in
    /// Settings and data lives on-device exactly as for a real account.
    func continueAsGuest() -> AuthProfile
    /// Clears the session. User DATA is never touched — that is Settings →
    /// "Delete all data", a separate explicit action.
    func signOut()
}
