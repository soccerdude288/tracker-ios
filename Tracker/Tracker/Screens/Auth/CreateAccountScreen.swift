// CreateAccountScreen.swift — passwordless sign-up (prototype SignUp). Name
// + email (the UNANCHORED TrackerDomain regex gates the button), the
// verbatim passkey explainer, "Create passkey" → prompt in create mode;
// success hands the trimmed profile up — AppModel saves it as the store
// profile. Social sign-up authenticates with provider-supplied data (nil
// payload). Terms footer.

import SwiftUI
import TrackerDomain
import TrackerFixtures

struct CreateAccountScreen: View {
    let deps: AppDependencies
    let onAuthed: (AuthProfile?) -> Void
    let goBack: () -> Void

    @State private var name = ""
    @State private var email = ""
    @State private var promptShown = false
    @State private var errorMessage: String?
    @State private var busy = false

    /// Non-blank name AND the unanchored `\S+@\S+\.\S+` match.
    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && isValidEmail(email)
    }

    var body: some View {
        ZStack {
            AuthShell(screenAXID: "screen.signup") {
                Button(action: goBack) {
                    HStack(spacing: 4) {
                        Image(systemName: DS.symbol("chevL"))
                            .font(.system(size: 14, weight: .semibold))
                        Text("Back")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(DS.ink2)
                }
                .buttonStyle(.press)
                .axid(AXID.authBack)
                .padding(.bottom, 6)

                Text("Create account")
                    .font(.system(size: 28, weight: .heavy))
                    .tracking(-0.5)
                    .foregroundStyle(DS.ink)
                    .padding(.top, 6)
                Text("No password — you’ll set up a passkey.")
                    .font(.system(size: 15))
                    .foregroundStyle(DS.ink2)
                    .padding(.top, 4)

                VStack(spacing: 16) {
                    AuthField(label: "Full name", text: $name,
                              placeholder: "Jordan Avery", axid: AXID.authName)
                    AuthField(label: "Email", text: $email,
                              placeholder: "you@icloud.com",
                              axid: AXID.authEmail, keyboard: .emailAddress)
                }
                .padding(.top, 26)

                // Explainer, verbatim.
                HStack(spacing: 12) {
                    FaceIDGlyph(size: 28)
                    Text("Your passkey is stored in iCloud Keychain and unlocked with Face ID. It can’t be phished or reused.")
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink2)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.tealSoft)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 18)

                AuthPrimaryButton(icon: "key.fill", title: "Create passkey",
                                  disabled: !ready,
                                  axid: AXID.authCreatePasskey) {
                    errorMessage = nil
                    promptShown = true
                }
                .padding(.top, 18)

                if let errorMessage {
                    AuthErrorLine(message: errorMessage)
                        .padding(.top, 12)
                }

                AuthDivider(label: "or sign up with")
                    .padding(.top, 24)
                    .padding(.bottom, 16)

                HStack(spacing: 12) {
                    AuthProviderButton(provider: .apple, title: "",
                                       axid: AXID.authApple) {
                        provider { try await deps.auth.signInWithApple() }
                    }
                    AuthProviderButton(provider: .google, title: "",
                                       axid: AXID.authGoogle) {
                        provider { try await deps.auth.signInWithGoogle() }
                    }
                }

                Spacer(minLength: 24)

                // Footer (link destinations TBD — flagged for product in
                // the spec; styled emphasis only, like the prototype).
                (Text("By continuing you agree to the ")
                    + Text("Terms").fontWeight(.semibold).foregroundColor(DS.ink2)
                    + Text(" & ")
                    + Text("Privacy Policy").fontWeight(.semibold).foregroundColor(DS.ink2)
                    + Text("."))
                    .font(.system(size: 12.5))
                    .foregroundStyle(DS.ink3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 18)
            }

            if promptShown {
                let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                PasskeyPromptView(
                    mode: .create,
                    account: trimmedEmail.isEmpty ? "you@icloud.com" : trimmedEmail,
                    autoAdvance: !deps.animationsDisabled,
                    onDone: completeRegistration,
                    onCancel: { promptShown = false }
                )
            }
        }
    }

    /// Prompt success → register (trimmed name + email become the account);
    /// error → form intact + error line.
    private func completeRegistration() {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let profile = try await deps.auth.registerPasskey(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    email: email.trimmingCharacters(in: .whitespacesAndNewlines))
                promptShown = false
                onAuthed(profile)
            } catch {
                promptShown = false
                errorMessage = "Couldn’t create your account. Try again."
            }
        }
    }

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
                errorMessage = "Couldn’t sign up. Try again."
            }
        }
    }
}
