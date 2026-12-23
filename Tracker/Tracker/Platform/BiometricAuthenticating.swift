// BiometricAuthenticating.swift — the Face-ID app-lock seam. Face ID cannot
// be exercised in CI, so the lock is gated behind this protocol: the live
// LAContext implementation compiles here but the foreground-lock GATE
// itself is deferred (the Settings toggle persists `settings.faceIdLock`;
// wiring the lock screen to app-foreground is a later concern). UI-test
// launches always get the fake (FakeNotificationScheduler precedent).

import Foundation
import LocalAuthentication

protocol BiometricAuthenticating: Sendable {
    /// Whether the device can evaluate biometrics at all.
    func canAuthenticate() -> Bool
    /// Prompt; resolves true on success (never throws — failure = false).
    func authenticate(reason: String) async -> Bool
}

/// Live LAContext path — used on normal launches only; never in CI.
struct BiometricAuthenticator: BiometricAuthenticating {
    func canAuthenticate() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                      error: nil)
    }

    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                        error: nil) else { return false }
        return (try? await context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics, localizedReason: reason
        )) ?? false
    }
}

/// Deterministic fake for tests: scripted availability + outcome.
struct FakeBiometricAuthenticator: BiometricAuthenticating {
    var available = true
    var succeeds = true

    func canAuthenticate() -> Bool { available }
    func authenticate(reason: String) async -> Bool { available && succeeds }
}
