// RecoveryScreen.swift — account recovery (prototype Recovery). Passkeys
// can't be "forgotten" — recovery is by email: the same unanchored regex
// gates the submit, submitting shows the sent state with the verbatim copy,
// and the new-device info card sits on the form. Actually sending the email
// + the deep link are backend-gated (not set up yet).

import SwiftUI
import TrackerDomain
import TrackerFixtures

struct RecoveryScreen: View {
    let deps: AppDependencies
    let goBack: () -> Void

    @State private var email = ""
    @State private var sent = false
    @State private var errorMessage: String?
    @State private var busy = false

    var body: some View {
        AuthShell(screenAXID: "screen.recovery") {
            Button(action: goBack) {
                HStack(spacing: 4) {
                    Image(systemName: DS.symbol("chevL"))
                        .font(.system(size: 14, weight: .semibold))
                    Text("Back to sign in")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(DS.ink2)
            }
            .buttonStyle(.press)
            .axid(AXID.authBack)
            .padding(.bottom, 6)

            if !sent {
                form
            } else {
                sentState
            }
        }
    }

    // ── form ────────────────────────────────────

    @ViewBuilder
    private var form: some View {
        Text("Can’t sign in?")
            .font(.system(size: 28, weight: .heavy))
            .tracking(-0.5)
            .foregroundStyle(DS.ink)
            .padding(.top, 10)
        Text("Your passkey lives in iCloud Keychain and syncs across your Apple devices. If you’ve lost access to all of them, recover your account by email.")
            .font(.system(size: 15))
            .foregroundStyle(DS.ink2)
            .padding(.top, 6)

        AuthField(label: "Account email", text: $email,
                  placeholder: "you@icloud.com",
                  axid: AXID.authRecoverEmail, keyboard: .emailAddress)
            .padding(.top, 24)

        PrimaryButton(title: "Email recovery link",
                      disabled: !isValidEmail(email),
                      axid: AXID.authRecoverSend, action: send)
            .padding(.top, 18)

        if let errorMessage {
            AuthErrorLine(message: errorMessage)
                .padding(.top, 12)
        }

        // Info card.
        HStack(spacing: 10) {
            FaceIDGlyph(size: 24, color: DS.ink3)
            Text("On a new Apple device? Just sign in — your synced passkey works automatically.")
                .font(.system(size: 13))
                .foregroundStyle(DS.ink3)
        }
        .padding(EdgeInsets(top: 13, leading: 15, bottom: 13, trailing: 15))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
        .padding(.top, 18)
    }

    // ── sent state ─────────────────────────────────

    private var sentState: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(DS.tealSoft)
                Image(systemName: "checkmark")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(DS.teal)
            }
            .frame(width: 72, height: 72)

            Text("Check your email")
                .font(.system(size: 23, weight: .bold))
                .foregroundStyle(DS.ink)
                .padding(.top, 18)

            (Text("We sent a recovery link to ")
                + Text(email).fontWeight(.bold).foregroundColor(DS.ink)
                + Text(". It expires in 30 minutes."))
                .font(.system(size: 15))
                .foregroundStyle(DS.ink2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
                .padding(.top, 8)

            Button(action: goBack) {
                Text("Back to sign in")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(DS.tealInk)
            }
            .buttonStyle(.press)
            .axid(AXID.authRecoverDone)
            .padding(.top, 28)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    /// Request the recovery email; the fake succeeds instantly (error mode
    /// shows the inline line), the live stub is backend-gated.
    private func send() {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                try await deps.auth.recover(
                    email: email.trimmingCharacters(in: .whitespacesAndNewlines))
                sent = true
            } catch {
                errorMessage = "Couldn’t send the link. Try again."
            }
        }
    }
}
