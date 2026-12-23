// AuthServiceTests.swift — app-target suite: KeychainSessionStore
// round-trip (real Keychain in the host app,
// throwaway service name, cleaned up) and FakeAuthService session
// transitions (the contract every UI test rides on).

import Foundation
import Testing
@testable import Tracker

// ── KeychainSessionStore ────────────────────────────────────────

@Suite("KeychainSessionStore")
struct KeychainSessionStoreTests {

    /// Unique throwaway service per test — never the production service.
    private func makeStore() -> KeychainSessionStore {
        KeychainSessionStore(service: "com.example.tracker.tests.auth-\(UUID().uuidString)")
    }

    @Test func roundTrip_save_load_clear() {
        let store = makeStore()
        defer { store.clear() }                     // cleanup either way

        #expect(store.load() == nil)                // empty service → nil

        let profile = AuthProfile(name: "Sam Rivera", email: "sam@example.com")
        store.save(profile)
        #expect(store.load() == profile)            // survives re-query

        store.clear()
        #expect(store.load() == nil)                // sign-out clears it
    }

    @Test func save_overwrites_previousSession() {
        let store = makeStore()
        defer { store.clear() }

        store.save(AuthProfile(name: "A", email: "a@b.co"))
        store.save(AuthProfile(name: "B", email: "b@c.co"))
        #expect(store.load() == AuthProfile(name: "B", email: "b@c.co"))
    }

    @Test func clear_isIdempotent_onEmptyService() {
        let store = makeStore()
        store.clear()
        store.clear()
        #expect(store.load() == nil)
    }
}

// ── FakeAuthService transitions ─────────────────────────────────

@Suite("FakeAuthService")
@MainActor
struct FakeAuthServiceTests {

    @Test func initialStates_honorInjection() {
        #expect(FakeAuthService(session: .signedOut).session == .signedOut)
        let profile = AuthProfile(name: "Jordan Avery",
                                  email: "jordan.avery@example.com")
        #expect(FakeAuthService(session: .signedIn(profile)).session
                == .signedIn(profile))
    }

    @Test func registerPasskey_establishesSession_withGivenProfile() async throws {
        let fake = FakeAuthService(session: .signedOut)
        let profile = try await fake.registerPasskey(name: "Sam Rivera",
                                                     email: "sam@example.com")
        #expect(profile == AuthProfile(name: "Sam Rivera",
                                       email: "sam@example.com"))
        #expect(fake.session == .signedIn(profile))
    }

    @Test func signOut_thenPasskeySignIn_returnsRegisteredProfile() async throws {
        // create → sign out → returning sign-in resolves to the account
        // created in this launch (pre-check rides on this).
        let fake = FakeAuthService(session: .signedOut)
        let created = try await fake.registerPasskey(name: "Sam Rivera",
                                                     email: "sam@example.com")
        fake.signOut()
        #expect(fake.session == .signedOut)

        let returned = try await fake.signInPasskey()
        #expect(returned == created)
        #expect(fake.session == .signedIn(created))
    }

    @Test func passkeySignIn_withoutRegistration_usesMockProfile() async throws {
        let fake = FakeAuthService(session: .signedOut)
        let profile = try await fake.signInPasskey()
        #expect(profile == FakeAuthService.mockProfile)
        #expect(fake.session.isSignedIn)
    }

    @Test func appleAndGoogle_signIn_withoutPasskeyPrompt() async throws {
        let apple = FakeAuthService(session: .signedOut)
        #expect(try await apple.signInWithApple() == FakeAuthService.mockProfile)
        #expect(apple.session.isSignedIn)

        let google = FakeAuthService(session: .signedOut)
        #expect(try await google.signInWithGoogle() == FakeAuthService.mockProfile)
        #expect(google.session.isSignedIn)
    }

    @Test func errorOutcome_throws_andSessionStaysSignedOut() async {
        // Error → still signed out.
        let fake = FakeAuthService(session: .signedOut, outcome: .error)
        await #expect(throws: AuthError.failed) {
            _ = try await fake.registerPasskey(name: "X", email: "x@y.z")
        }
        await #expect(throws: AuthError.failed) { _ = try await fake.signInPasskey() }
        await #expect(throws: AuthError.failed) { try await fake.recover(email: "x@y.z") }
        #expect(fake.session == .signedOut)
    }

    @Test func recover_neverChangesSession() async throws {
        let signedOut = FakeAuthService(session: .signedOut)
        try await signedOut.recover(email: "a@b.co")
        #expect(signedOut.session == .signedOut)
    }

    @Test func signedInInitialState_definesKnownAccount() async throws {
        // --uitest-auth=signedIn boots: sign out then back in resolves to
        // the same identity.
        let profile = AuthProfile(name: "Jordan Avery",
                                  email: "jordan.avery@example.com")
        let fake = FakeAuthService(session: .signedIn(profile))
        fake.signOut()
        let returned = try await fake.signInPasskey()
        #expect(returned == profile)
    }
}
