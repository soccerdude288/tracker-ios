// SignInScreen.swift — passwordless sign-in (the prototype SignIn). Brand
// mark + app name + tagline, username/email field, "Sign in with passkey" →
// the prompt in sign-in mode, Apple/Google provider buttons, "Can't sign
// in?" → recovery and "Create account" → sign-up. No SecureField.

import SwiftUI
import TrackerDomain
import TrackerFixtures

struct SignInScreen: View {
    let deps: AppDependencies
    /// Always nil payload here — returning sign-in / provider.
    let onAuthed: (AuthProfile?) -> Void
    let goCreate: () -> Void
    let goRecover: () -> Void

    @State private var user = ""
    @State private var promptShown = false
    @State private var errorMessage: String?
    @State private var busy = false

    var body: some View {
        ZStack {
            AuthShell(screenAXID: "screen.signin") {
                VStack(spacing: 0) {
                    BrandMarkView()
                    Text("Tracker")
                        .font(.system(size: 30, weight: .heavy))
                        .tracking(-0.6)
                        .foregroundStyle(DS.ink)
                        .padding(.top, 18)
                    Text("Track anything. Discover what moves it.")
                        .font(.system(size: 15.5))
                        .foregroundStyle(DS.ink2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 240)
                        .padding(.top, 5)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 16) {
                    AuthField(label: "Username or email", text: $user,
                              placeholder: "jordan.avery",
                              axid: AXID.authUsername,
                              keyboard: .emailAddress)
                    AuthPrimaryButton(icon: "key.fill",
                                      title: "Sign in with passkey",
                                      axid: AXID.authPasskey) {
                        errorMessage = nil
                        promptShown = true
                    }
                    HStack(spacing: 6) {
                        FaceIDGlyph(size: 14, color: DS.ink3)
                        Text("Unlocked with Face ID — nothing to remember")
                            .font(.system(size: 12.5))
                            .foregroundStyle(DS.ink3)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, -8)
                    if let errorMessage {
                        AuthErrorLine(message: errorMessage)
                    }
                }
                .padding(.top, 34)

                AuthDivider(label: "or continue with")
                    .padding(.top, 24)
                    .padding(.bottom, 18)

                VStack(spacing: 12) {
                    AuthProviderButton(provider: .apple,
                                       title: "Continue with Apple",
                                       axid: AXID.authApple) {
                        provider { try await deps.auth.signInWithApple() }
                    }
                    AuthProviderButton(provider: .google,
                                       title: "Continue with Google",
                                       axid: AXID.authGoogle) {
                        provider { try await deps.auth.signInWithGoogle() }
                    }
                }

                Button(action: goRecover) {
                    Text("Can’t sign in?")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                }
                .buttonStyle(.press)
                .axid(AXID.authRecover)
                .frame(maxWidth: .infinity)
                .padding(.top, 18)

                Spacer(minLength: 24)

                HStack(spacing: 4) {
                    Text("New here?")
                        .font(.system(size: 15))
                        .foregroundStyle(DS.ink2)
                    Button(action: goCreate) {
                        Text("Create account")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(DS.tealInk)
                    }
                    .buttonStyle(.press)
                    .axid(AXID.authCreate)
                }
                .frame(maxWidth: .infinity)

                // Local-only entry: no backend, no credential. Establishes a
                // blank device-local profile and routes through onboarding
                // (non-nil payload) so the guest picks starter trackers. The
                // only way in until the WebAuthn RP backend lands.
                Button(action: continueAsGuest) {
                    Text("Continue without an account")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                }
                .buttonStyle(.press)
                .axid(AXID.authGuest)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
            }

            if promptShown {
                PasskeyPromptView(
                    mode: .signIn,
                    account: accountDisplay(forUserInput: user),
                    autoAdvance: !deps.animationsDisabled,
                    onDone: completePasskeySignIn,
                    onCancel: { promptShown = false }
                )
            }
        }
    }

    /// Prompt success → exactly one service call; error → form intact +
    /// error line. The service is instant with the fake; the live stub
    /// throws backendUnavailable until the backend.
    private func completePasskeySignIn() {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                _ = try await deps.auth.signInPasskey()
                promptShown = false
                onAuthed(nil)
            } catch {
                promptShown = false
                errorMessage = "Couldn’t sign in. Try again."
            }
        }
    }

    /// Local-only guest entry: instant, synchronous, never throws. Routes
    /// through onboarding via a non-nil payload (the blank profile) so the
    /// guest lands on template selection just like a fresh sign-up.
    private func continueAsGuest() {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        errorMessage = nil
        let profile = deps.auth.continueAsGuest()
        onAuthed(profile)
    }

    /// Apple/Google: no passkey prompt.
    private func provider(_ run: @escaping () async throws -> AuthProfile) {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                _ = try await run()
                onAuthed(nil)
            } catch {
                errorMessage = "Couldn’t sign in. Try again."
            }
        }
    }
}
