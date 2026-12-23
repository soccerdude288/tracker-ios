// FakeAuthService.swift — deterministic auth fake. Instant success paths,
// scriptable error (`--uitest-auth-outcome=error`), session held in memory
// with an injectable initial state honoring
// `--uitest-auth=signedIn|signedOut`. UI-test boots ALWAYS get this fake
// (precedent: FakeNotificationScheduler / FakeBiometricAuthenticator);
// DEBUG non-test boots default to it signed-in so every earlier flow keeps
// working without a backend. "Cancel" is not a service outcome — it is a UI
// act on the passkey-prompt sheet that never reaches the service.

import Foundation

@MainActor
final class FakeAuthService: AuthServicing {
    /// Scripted outcome for every credential operation.
    enum Outcome: String, Sendable {
        case success
        case error
    }

    /// The mock-fixture identity (snapshot-mock.json profile) — what a
    /// "returning" sign-in resolves to before any in-process registration.
    static let mockProfile = AuthProfile(name: "Jordan Avery",
                                         email: "jordan.avery@example.com")

    private(set) var session: AuthSession
    var outcome: Outcome
    /// The account the fake "knows": seeded with the mock profile, replaced
    /// by registerPasskey — so create → sign out → sign in returns the
    /// just-created profile within one launch (in-memory by design).
    private var knownProfile: AuthProfile

    init(session: AuthSession = .signedOut,
         outcome: Outcome = .success,
         knownProfile: AuthProfile = FakeAuthService.mockProfile) {
        self.session = session
        self.outcome = outcome
        // A signed-in initial state also defines the known account.
        self.knownProfile = session.profile ?? knownProfile
    }

    func registerPasskey(name: String, email: String) async throws -> AuthProfile {
        try checkOutcome()
        let profile = AuthProfile(name: name, email: email)
        knownProfile = profile
        session = .signedIn(profile)
        return profile
    }

    func signInPasskey() async throws -> AuthProfile {
        try checkOutcome()
        session = .signedIn(knownProfile)
        return knownProfile
    }

    func signInWithApple() async throws -> AuthProfile {
        try checkOutcome()
        session = .signedIn(knownProfile)
        return knownProfile
    }

    func signInWithGoogle() async throws -> AuthProfile {
        try checkOutcome()
        session = .signedIn(knownProfile)
        return knownProfile
    }

    func recover(email: String) async throws {
        try checkOutcome()
        // Sent-state copy is the UI's job; nothing to do here.
    }

    func continueAsGuest() -> AuthProfile {
        let profile = AuthProfile(name: "", email: "")
        knownProfile = profile
        session = .signedIn(profile)
        return profile
    }

    func signOut() {
        session = .signedOut
    }

    /// Error mode: throw and leave the session untouched (error → still
    /// signed out, form intact).
    private func checkOutcome() throws {
        if outcome == .error { throw AuthError.failed }
    }
}
