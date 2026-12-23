// LiveAuthService.swift — the production AuthServicing implementation.
//
// AUTH STRATEGY: this app stores NO data server-side — entries and
// trackers live on-device (SwiftData) with optional iCloud sync (CloudKit). The
// "account" is therefore identity ONLY, so the live path needs no relying-party
// backend, no hosted AASA, and no recovery-email service. Two ways in:
//   • Sign in with Apple — client-only. The system validates the credential;
//     because there is no server resource to guard, we trust it on-device and
//     key the profile off what Apple returns (name/email on first authorization
//     only). Cross-device continuity + "recovery" come from CloudKit, not a
//     server: reinstall → Sign in with Apple → same Apple identity → iCloud
//     restores data. Requires ONLY the Sign in with Apple capability (paid team)
//     — no domain, no hosting. The
//     capability is not in the project's entitlements yet.
//   • Continue without an account (guest) — a blank device-local profile.
//
// Passkey / Google / email-recovery remain stubs (AuthError.backendUnavailable):
// they are NOT part of the launch strategy and would each need the deferred
// WebAuthn RP backend. The UI surfaces a normal error if ever tapped; revisit
// only if a non-Apple login is needed later (e.g. an Android/web client).
//
// Also live today: Keychain session restore at init (a previously persisted
// session survives relaunch) and signOut clearing it.

import AuthenticationServices
import Foundation
import UIKit

@MainActor
final class LiveAuthService: AuthServicing {
    private let sessionStore: KeychainSessionStore
    private(set) var session: AuthSession
    /// Held for the lifetime of one Sign in with Apple request — the
    /// ASAuthorizationController retains its delegate weakly.
    private var appleCoordinator: AppleSignInCoordinator?

    init(sessionStore: KeychainSessionStore = KeychainSessionStore()) {
        self.sessionStore = sessionStore
        // Keychain-persisted session survives relaunch.
        session = sessionStore.load().map(AuthSession.signedIn) ?? .signedOut
    }

    // MARK: - Sign in with Apple (client-only, the live identity path)

    func signInWithApple() async throws -> AuthProfile {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]

        let credential = try await withCheckedThrowingContinuation { continuation in
            let coordinator = AppleSignInCoordinator(continuation: continuation)
            self.appleCoordinator = coordinator
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = coordinator
            controller.presentationContextProvider = coordinator
            controller.performRequests()
        }
        appleCoordinator = nil

        let profile = profile(from: credential)
        establish(profile)
        return profile
    }

    /// Apple returns fullName/email ONLY on the first authorization for this
    /// app; on later sign-ins they are nil. Prefer the fresh values, fall back
    /// to whatever the Keychain already holds (so a returning user keeps their
    /// name), then to empty (the user can edit it in Settings).
    private func profile(from credential: ASAuthorizationAppleIDCredential) -> AuthProfile {
        let stored = sessionStore.load()
        let name: String = {
            if let full = credential.fullName,
               let formatted = Self.formattedName(full), !formatted.isEmpty {
                return formatted
            }
            return stored?.name ?? ""
        }()
        let email = credential.email ?? stored?.email ?? ""
        return AuthProfile(name: name, email: email)
    }

    private static func formattedName(_ components: PersonNameComponents) -> String? {
        let formatter = PersonNameComponentsFormatter()
        let name = formatter.string(from: components)
        return name.isEmpty ? nil : name
    }

    // MARK: - Local-only guest entry

    /// No backend, no credential. Establishes (and Keychain-persists, so it
    /// survives relaunch) a blank device-local profile; the user fills in a
    /// name later via Settings.
    func continueAsGuest() -> AuthProfile {
        let profile = AuthProfile(name: "", email: "")
        establish(profile)
        return profile
    }

    func signOut() {
        sessionStore.clear()
        session = .signedOut
    }

    // MARK: - Deferred (non-launch) paths — would need a WebAuthn RP backend

    func registerPasskey(name: String, email: String) async throws -> AuthProfile {
        throw AuthError.backendUnavailable
    }

    func signInPasskey() async throws -> AuthProfile {
        throw AuthError.backendUnavailable
    }

    func signInWithGoogle() async throws -> AuthProfile {
        throw AuthError.backendUnavailable
    }

    func recover(email: String) async throws {
        throw AuthError.backendUnavailable
    }

    // MARK: - pieces

    private func establish(_ profile: AuthProfile) {
        sessionStore.save(profile)
        session = .signedIn(profile)
    }
}

/// One-shot delegate bridging ASAuthorizationController's callbacks to async/
/// await. Resumes the continuation exactly once; cancellation maps to the
/// same `failed` the UI already renders (form stays intact).
private final class AppleSignInCoordinator: NSObject,
    ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {

    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?

    init(continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>) {
        self.continuation = continuation
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            continuation?.resume(throwing: AuthError.failed)
            continuation = nil
            return
        }
        continuation?.resume(returning: credential)
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithError error: Error) {
        // User cancel + every other failure → the UI's generic error state.
        continuation?.resume(throwing: AuthError.failed)
        continuation = nil
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes
        let window = scenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        return window ?? ASPresentationAnchor()
    }
}
