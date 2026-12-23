// AuthFlowView.swift — the full-screen auth flow router + shared chrome.
// Views: signin → signup → recover, each with a path back to sign-in.
// `onAuthed(profile)` mirrors the prototype: non-nil = newly created account
// payload (trimmed name + email); nil = returning sign-in / Apple / Google.
//
// Passwordless — no SecureField exists anywhere in this flow.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct AuthFlowView: View {
    let deps: AppDependencies
    let onAuthed: (AuthProfile?) -> Void

    enum Route { case signIn, signUp, recover }
    @State private var route: Route = .signIn

    var body: some View {
        ZStack {
            switch route {
            case .signIn:
                SignInScreen(deps: deps, onAuthed: onAuthed,
                             goCreate: { route = .signUp },
                             goRecover: { route = .recover })
            case .signUp:
                CreateAccountScreen(deps: deps, onAuthed: onAuthed,
                                    goBack: { route = .signIn })
            case .recover:
                RecoveryScreen(deps: deps, goBack: { route = .signIn })
            }
        }
    }
}

// ── shared chrome ───────────────────────────────────────────────

/// Prototype AuthShell: bg + a soft teal radial wash at the top, scrollable
/// content with the 26 pt side padding.
struct AuthShell<Content: View>: View {
    /// Screen-container id (`screen.signin` … — app-local convention,
    /// precedent).
    let screenAXID: String
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            DS.bg.ignoresSafeArea()
            RadialGradient(colors: [DS.tealSoft, .clear],
                           center: UnitPoint(x: 0.5, y: -0.08),
                           startRadius: 0, endRadius: 380)
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content
                }
                .padding(.horizontal, 26)
                .padding(.top, 40)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .axid(screenAXID)
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// Prototype BrandMark: teal rounded square, white trend line, coral dot.
struct BrandMarkView: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(DS.teal)
                .shadow(color: DS.teal.opacity(0.5), radius: 14, x: 0, y: 10)
            Canvas { context, canvasSize in
                let s = canvasSize.width / 100
                var line = Path()
                line.move(to: CGPoint(x: 20 * s, y: 64 * s))
                line.addLine(to: CGPoint(x: 42 * s, y: 44 * s))
                line.addLine(to: CGPoint(x: 56 * s, y: 56 * s))
                line.addLine(to: CGPoint(x: 82 * s, y: 26 * s))
                context.stroke(line, with: .color(.white),
                               style: StrokeStyle(lineWidth: 9 * s,
                                                  lineCap: .round, lineJoin: .round))
                let r = 8.5 * s
                let dot = CGRect(x: 82 * s - r, y: 26 * s - r,
                                 width: 2 * r, height: 2 * r)
                context.fill(Path(ellipseIn: dot), with: .color(DS.coral))
                context.stroke(Path(ellipseIn: dot), with: .color(.white),
                               lineWidth: 3 * s)
            }
            .frame(width: size * 0.6, height: size * 0.6)
        }
        .frame(width: size, height: size)
    }
}

/// Prototype SiField: uppercase 13/660 label + 52 pt field (surface bg,
/// radius 14, hairline border → teal when focused). Plain TextField — NEVER
/// SecureField.
struct AuthField: View {
    let label: String
    @Binding var text: String
    let placeholder: String
    var axid: String?
    var keyboard: UIKeyboardType = .default

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(DS.ink3)
            TextField(placeholder, text: $text)
                .font(.system(size: 17))
                .foregroundStyle(DS.ink)
                .keyboardType(keyboard)
                .textInputAutocapitalization(keyboard == .emailAddress ? .never : .words)
                .autocorrectionDisabled()
                .focused($focused)
                .frame(height: 52)
                .padding(.horizontal, 14)
                .background(DS.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(focused ? DS.teal : DS.hairline, lineWidth: 1.5)
                }
                .axid(axid)
        }
    }
}

/// Primary auth button with a leading glyph (PrimaryButton look — H 54,
/// radius 16, teal fill + soft shadow — but with icon + label content).
struct AuthPrimaryButton: View {
    let icon: String
    let title: String
    var disabled = false
    var axid: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .dsStyle(DesignTokens.Typography.body,
                             color: disabled ? DS.ink3 : .white)
            }
            .foregroundStyle(disabled ? DS.ink3 : .white)
            .frame(maxWidth: .infinity)
            .frame(height: DesignTokens.Metrics.primaryButtonHeight)
            .background(disabled ? DS.bg2 : DS.teal)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.button,
                                        style: .continuous))
            .shadow(color: disabled ? .clear : DS.teal.opacity(0.45),
                    radius: 9, x: 0, y: 6)
        }
        .buttonStyle(.press)
        .disabled(disabled)
        .allowsHitTesting(!disabled)
        .axid(axid)
    }
}

/// 52 pt provider button (Apple = black/white; Google = surface + border).
struct AuthProviderButton: View {
    enum Provider { case apple, google }
    let provider: Provider
    let title: String
    var axid: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                glyph
                if !title.isEmpty {                  // compact = glyph-only
                    Text(title)
                        .font(.system(size: 16.5, weight: .semibold))
                }
            }
            .foregroundStyle(provider == .apple ? Color.white : DS.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(provider == .apple ? Color.black : DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                if provider == .google {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(DS.hairline, lineWidth: 1.5)
                }
            }
        }
        .buttonStyle(.press)
        .axid(axid)
    }

    @ViewBuilder
    private var glyph: some View {
        switch provider {
        case .apple:
            Image(systemName: "apple.logo")
                .font(.system(size: 17, weight: .medium))
        case .google:
            // No SF Symbol for the Google mark — a brand-blue G stands in.
            Text("G")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color(lightHex: "4285F4", darkHex: "4285F4"))
        }
    }
}

/// "or continue with" hairline divider.
struct AuthDivider: View {
    let label: String

    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(DS.hairline).frame(height: 1)
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DS.ink3)
                .fixedSize()
            Rectangle().fill(DS.hairline).frame(height: 1)
        }
    }
}

/// Inline error line (fake error outcome / live backendUnavailable — the
/// form stays intact underneath).
struct AuthErrorLine: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(DS.coralInk)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .axid(AXID.authError)
    }
}

/// Face ID glyph (corner brackets + face) — Apple ships an SF Symbol.
struct FaceIDGlyph: View {
    var size: CGFloat
    var color: Color = DS.teal

    var body: some View {
        Image(systemName: "faceid")
            .font(.system(size: size, weight: .light))
            .foregroundStyle(color)
    }
}

#Preview {
    AuthFlowView(deps: AppDependencies()) { _ in }
}
