// PasskeyPromptView.swift — the passkey / Face-ID prompt sheet (prototype
// PasskeyPrompt). In production this is the SYSTEM passkey sheet; with
// FakeAuthService it is OUR sheet simulating the same flow contract:
// title/subtitle name the mode + account; scanning → success → completion
// callback; cancel during scanning leaves auth state untouched. Timing
// follows the prototype (scan 1.25 s → success, done at 2.05 s); tapping
// the glyph completes early. Under --uitest-disable-animations the
// auto-timers are OFF — the prompt advances only on the explicit
// `auth.prompt.confirm` tap, so UI tests drive all three outcomes
// deterministically (cancel can never race the auto-success).

import SwiftUI
import TrackerFixtures

struct PasskeyPromptView: View {
    enum Mode { case create, signIn }

    let mode: Mode
    let account: String
    /// True under --uitest-disable-animations: no auto-advance timers.
    let autoAdvance: Bool
    let onDone: () -> Void
    let onCancel: () -> Void

    private enum Phase { case scanning, success }
    @State private var phase: Phase = .scanning
    @State private var finished = false

    var body: some View {
        ZStack {
            // Backdrop: tap = cancel (prototype), only while scanning.
            DS.sheetBackdrop
                .ignoresSafeArea()
                .onTapGesture { if phase == .scanning { onCancel() } }

            VStack(spacing: 0) {
                HStack(spacing: 9) {
                    BrandMarkView(size: 26)
                    Text("Tracker")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(DS.ink)
                }
                .padding(.bottom, 14)

                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .tracking(-0.3)
                    .foregroundStyle(DS.ink)

                subtitle
                    .font(.system(size: 13.5))
                    .foregroundStyle(DS.ink2)
                    .multilineTextAlignment(.center)
                    .padding(.top, 7)
                    .frame(minHeight: 54)

                // Face ID / success glyph — tap completes early (prototype).
                Button {
                    advanceToSuccess()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(phase == .success ? DS.tealSoft : .clear)
                        if phase == .success {
                            Image(systemName: "checkmark")
                                .font(.system(size: 44, weight: .medium))
                                .foregroundStyle(DS.teal)
                        } else {
                            FaceIDGlyph(size: 56)
                        }
                    }
                    .frame(width: 92, height: 92)
                }
                .buttonStyle(.press)
                .axid(AXID.authPromptConfirm)
                .padding(.top, 6)
                .padding(.bottom, 14)

                Text(phase == .success ? "Done" : "Scanning…")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(phase == .success ? DS.tealInk : DS.ink3)

                if phase == .scanning {
                    Button(action: onCancel) {
                        Text("Cancel")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(DS.ink2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(DS.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: 12,
                                                        style: .continuous))
                    }
                    .buttonStyle(.press)
                    .axid(AXID.authPromptCancel)
                    .padding(.top, 14)
                }
            }
            .padding(EdgeInsets(top: 24, leading: 22, bottom: 18, trailing: 22))
            .frame(maxWidth: 320)
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 30, x: 0, y: 24)
            .padding(.horizontal, 26)
            .accessibilityElement(children: .contain)
            .axid(AXID.authPrompt)
        }
        .task {
            guard autoAdvance else { return }
            try? await Task.sleep(for: .milliseconds(1250))
            guard !Task.isCancelled, phase == .scanning else { return }
            advanceToSuccess()
        }
    }

    private var title: String {
        mode == .create ? "Create a passkey" : "Sign in"
    }

    /// Subtitles — the account is bolded like the prototype.
    private var subtitle: Text {
        let bold = Text(account).fontWeight(.bold).foregroundColor(DS.ink)
        switch mode {
        case .create:
            return Text("Save a passkey for ") + bold
                + Text(" to Tracker. You’ll use Face ID to sign in next time.")
        case .signIn:
            return Text("Use Face ID to sign in to Tracker with your passkey for ")
                + bold + Text(".")
        }
    }

    /// scanning → success, then the completion callback exactly once after
    /// the prototype's success beat.
    private func advanceToSuccess() {
        guard phase == .scanning else { return }
        phase = .success
        Task { @MainActor in
            if autoAdvance { try? await Task.sleep(for: .milliseconds(800)) }
            guard !finished else { return }
            finished = true
            onDone()
        }
    }
}
