// OnboardingView.swift — first-run onboarding shell. Two
// steps: welcome/value framing → starter-template picker (2-column grid
// grouped Mental health/Health/Habits/Work, check overlays, default picks,
// counting CTA + always-enabled Skip). Shown ONLY after fresh account
// creation (RootView gate); `onDone(picks)` materializes the selection
// (AppModel.completeOnboarding) — an empty array for "Skip for now".

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerViewState

struct OnboardingView: View {
    let deps: AppDependencies
    /// Sign-up profile name (welcome title); nil falls back to the store
    /// profile (mid-onboarding relaunch).
    let profileName: String?
    let onDone: ([TrackerTemplate]) -> Void

    @State private var model = OnboardingModel()
    @State private var storeProfileName: String?
    @State private var finished = false

    var body: some View {
        ZStack(alignment: .top) {
            DS.bg.ignoresSafeArea()
            RadialGradient(colors: [DS.tealSoft, .clear],
                           center: UnitPoint(x: 0.5, y: -0.08),
                           startRadius: 0, endRadius: 380)
                .ignoresSafeArea()

            switch model.step {
            case .welcome: welcome
            case .picker: picker
            }
        }
        .accessibilityElement(children: .contain)
        .axid("screen.onboarding")
        .task {
            if profileName == nil {
                storeProfileName = try? await deps.store.profile()?.name
            }
        }
    }

    /// Complete exactly once — guards a double-tap on Add/Skip.
    private func finish(_ picks: [TrackerTemplate]) {
        guard !finished else { return }
        finished = true
        onDone(picks)
    }

    // ── step 0: welcome ──────────────────────────

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            BrandMarkView(size: 76)
            Text(OnboardingModel.welcomeTitle(profileName: profileName ?? storeProfileName))
                .font(.system(size: 30, weight: .heavy))
                .tracking(-0.6)
                .foregroundStyle(DS.ink)
                .padding(.top, 22)
            Text(OnboardingModel.welcomeBody)
                .font(.system(size: 16))
                .foregroundStyle(DS.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 300)
                .padding(.top, 10)

            VStack(spacing: 14) {
                ForEach(OnboardingModel.valueRows, id: \.title) { row in
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(DS.surface)
                            .frame(width: 46, height: 46)
                            .overlay {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(DS.hairline2, lineWidth: 1)
                            }
                            .overlay { Text(row.emoji).font(.system(size: 22)) }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(DS.ink)
                            Text(row.detail)
                                .font(.system(size: 13.5))
                                .foregroundStyle(DS.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.top, 34)

            Spacer(minLength: 0)

            // Advances to the picker; NO skip on step 0.
            PrimaryButton(title: "Get started", axid: AXID.onbGetstarted) {
                model.step = .picker
            }
        }
        .padding(.horizontal, 30)
        .padding(.bottom, 36)
    }

    // ── step 1: template picker ──────────────────

    private var picker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(OnboardingModel.pickerTitle)
                    .font(.system(size: 27, weight: .heavy))
                    .tracking(-0.5)
                    .foregroundStyle(DS.ink)
                    .padding(.top, 24)
                Text(OnboardingModel.pickerSubtitle)
                    .font(.system(size: 14.5))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 4)

                ForEach(OnboardingModel.groups, id: \.name) { group in
                    Text(group.name)
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(0.5)
                        .textCase(.uppercase)
                        .foregroundStyle(DS.ink3)
                        .padding(.top, 18)
                        .padding(.bottom, 10)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                        GridItem(.flexible(), spacing: 10)],
                              spacing: 10) {
                        ForEach(group.templates, id: \.name) { template in
                            templateCard(template)
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 150)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { pickerFooter }
    }

    /// 2-col grid card: emoji tile + check badge row, name, cadence·type
    /// caption; tap toggles (tinted fill + colored border when on).
    private func templateCard(_ template: TrackerTemplate) -> some View {
        let on = model.isPicked(template)
        let accent = DS.trackerColor(css: template.color)
        return Button {
            model.toggle(template.name)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(DS.tileFill(css: template.color))
                        .frame(width: 38, height: 38)
                        .overlay { Text(template.emoji).font(.system(size: 20)) }
                    Spacer(minLength: 0)
                    ZStack {
                        Circle()
                            .fill(on ? accent : .clear)
                        if on {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                        } else {
                            Circle().strokeBorder(DS.hairline, lineWidth: 1.6)
                        }
                    }
                    .frame(width: 22, height: 22)
                }
                Text(template.name)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(DS.ink)
                    .lineLimit(1)
                    .padding(.top, 10)
                Text(OnboardingModel.caption(for: template))
                    .font(.system(size: 12))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
                    .padding(.top, 1)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? AnyShapeStyle(DS.tileFill(css: template.color))
                           : AnyShapeStyle(DS.surface))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(on ? accent : DS.hairline2, lineWidth: on ? 1.5 : 1)
            }
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
        .axid(AXID.onbTemplate(OnboardingModel.slug(template.name)))
    }

    /// Sticky footer: counting CTA (disabled at 0) + always-enabled Skip.
    private var pickerFooter: some View {
        VStack(spacing: 10) {
            PrimaryButton(title: model.ctaLabel,
                          disabled: !model.ctaEnabled,
                          axid: AXID.onbConfirm) {
                finish(model.pickedTemplates)
            }
            Button {
                finish([])
            } label: {
                Text(OnboardingModel.skipLabel)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
            .buttonStyle(.press)
            .axid(AXID.onbSkip)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background {
            LinearGradient(stops: [.init(color: DS.bg.opacity(0), location: 0),
                                   .init(color: DS.bg, location: 0.35)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }
}

#Preview {
    OnboardingView(deps: AppDependencies(), profileName: "Jordan Avery") { _ in }
}
