// SettingsSubPages.swift — the Settings sheet's sub-routes:
// Edit profile, Apple Health (connect flow over the HealthStoreProviding
// seam; the live store needs the HealthKit entitlement), Appearance,
// Widgets showcase (static), Privacy & security, and the Export page. The
// Doctor-report row is NOT a sub-page: it closes Settings and presents
// the Report sheet (ReportSheetView, sequenced by the Today presenter).

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerStore
import TrackerViewState

// ── Edit profile ──────────────────────────────

struct SettingsProfilePage: View {
    @Bindable var model: SettingsViewModel
    let deps: AppDependencies

    private static let avatarGradientEnd = Color(lightHex: "218CB5", darkHex: "218CB5")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                ZStack(alignment: .bottomTrailing) {
                    Text(TrackerDomain.initials(fromName: model.draftName))
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 88, height: 88)
                        .background {
                            LinearGradient(colors: [DS.teal, Self.avatarGradientEnd],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing)
                        }
                        .clipShape(Circle())
                    Circle()
                        .fill(DS.teal)
                        .frame(width: 30, height: 30)
                        .overlay {
                            Image(systemName: DS.symbol("edit"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .overlay { Circle().strokeBorder(DS.surface, lineWidth: 3) }
                }
                Spacer()
            }
            .padding(.top, 4)
            .padding(.bottom, 22)

            VStack(alignment: .leading, spacing: 16) {
                field(label: "Full name", text: $model.draftName,
                      axid: AXID.settingsProfileName)
                field(label: "Email", text: $model.draftEmail,
                      axid: AXID.settingsProfileEmail)
            }
            .padding(.horizontal, 20)

            PrimaryButton(title: "Save changes",
                          disabled: !SettingsDerivation.canSaveProfile(name: model.draftName),
                          axid: AXID.settingsProfileSave) {
                model.saveProfile(deps: deps)
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
        }
    }

    private func field(label: String, text: Binding<String>,
                       axid: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label)
                .dsStyle(DesignTokens.Typography.sectionLabel, color: DS.ink3)
            TextField("", text: text)
                .font(DS.font(DesignTokens.Typography.body))
                .foregroundStyle(DS.ink)
                .textInputAutocapitalization(label == "Email" ? .never : .words)
                .autocorrectionDisabled()
                .frame(height: DesignTokens.Metrics.inputHeight)
                .padding(.horizontal, 16)
                .background(DS.surface2)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                            style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.input,
                                     style: .continuous)
                        .strokeBorder(DS.hairline, lineWidth: 1)
                }
                .axid(axid)
        }
    }
}

// ── Apple Health (seam-backed connect flow) ─

struct SettingsHealthPage: View {
    @Bindable var model: SettingsViewModel
    let deps: AppDependencies

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 6) {
                Text("❤️").font(.system(size: 34))
                Text(SettingsDerivation.healthHeader(
                    connected: model.connectedCount,
                    total: HealthMetric.catalog.count))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text(SettingsDerivation.healthHeaderCopy)
                    .font(.system(size: 13.5))
                    .foregroundStyle(DS.ink2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 16)
            .background(DS.coralSoft)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 18)

            SettingsGroup(header: "Available data") {
                ForEach(Array(HealthMetric.catalog.enumerated()),
                        id: \.element.id) { i, metric in
                    if i > 0 { SettingsSep() }
                    // Detail = the auto-fill range + unit; the toggle
                    // drives the seam-backed connect flow (read
                    // authorization via HealthStoreProviding — the fake
                    // grants in CI, the live path is entitlement-gated).
                    SettingsRow(icon: metric.emoji, iconBg: DS.surface2,
                                title: metric.name,
                                detail: SettingsDerivation.healthMetricDetail(metric)) {
                        SettingsToggle(isOn: Binding(
                            get: { model.metrics[metric.id] == true },
                            set: { model.setMetric(metric.id, connected: $0,
                                                   deps: deps) }
                        ), axid: AXID.settingsHealthToggle(metric.id))
                    }
                }
            }
        }
    }
}

// ── Appearance ────────────────────────────────

struct SettingsAppearancePage: View {
    @AppStorage(SettingsKey.appearance) private var appearance = "System"

    var body: some View {
        VStack(spacing: 10) {
            ForEach(SettingsDerivation.appearanceOptions) { option in
                let on = appearance == option.value
                Button {
                    appearance = option.value   // applies via RootView's
                                                // preferredColorScheme
                } label: {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(DS.surface2)
                            .frame(width: 40, height: 40)
                            .overlay { Text(option.emoji).font(.system(size: 20)) }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(option.value)
                                .font(.system(size: 16.5, weight: .semibold))
                                .foregroundStyle(DS.ink)
                            Text(option.subtitle)
                                .font(.system(size: 13.5))
                                .foregroundStyle(DS.ink3)
                        }
                        Spacer(minLength: 0)
                        if on {
                            Circle()
                                .fill(DS.teal)                 // teal check badge
                                .frame(width: 24, height: 24)
                                .overlay {
                                    Image(systemName: DS.symbol("check"))
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                        }
                    }
                    .padding(.vertical, 15)
                    .padding(.horizontal, 16)
                    .background(DS.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(on ? DS.teal : DS.hairline2,
                                          lineWidth: on ? 2 : 1)
                    }
                }
                .buttonStyle(.press)
                .axid(AXID.settingsAppearance(option.value.lowercased()))
            }
        }
        .padding(.horizontal, 16)
    }
}

// ── Widgets showcase (static; WidgetKit deferred) ─

struct SettingsWidgetsPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add these from your Home Screen or Lock Screen to log and glance without opening the app.")
                .font(.system(size: 14.5))
                .foregroundStyle(DS.ink2)
                .padding(.horizontal, 16)
                .padding(.bottom, 18)

            Text("Home Screen")
                .dsStyle(DesignTokens.Typography.sectionLabel, color: DS.ink3)
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
            homeWidget
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

            Text("Lock Screen")
                .dsStyle(DesignTokens.Typography.sectionLabel, color: DS.ink3)
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, 10)
            lockWidgets
                .padding(.horizontal, 16)

            SettingsGroup {
                SettingsRow(icon: "🗣️", iconBg: DS.trackerColor(css: "oklch(0.55 0.10 285)"),
                            title: "Siri & Shortcuts", detail: "“Log my mood”")
            }
            .padding(.top, 18)
        }
    }

    /// Medium Home-Screen widget preview — today's check-ins, "1 of 4".
    private var homeWidget: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Today")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(DS.ink)
                Spacer()
                Text("1 of 4")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DS.tealInk)
            }
            HStack(spacing: 8) {
                widgetCell("😤", "Impat.", done: true)
                widgetCell("💧", "Thirst", done: false)
                widgetCell("🤕", "Head.", done: false)
                widgetCell("📝", "Mood", done: false)
            }
        }
        .padding(.vertical, 15)
        .padding(.horizontal, 16)
        .frame(width: 300)
        .background(DS.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(DS.hairline2, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.2), radius: 11, x: 0, y: 8)
    }

    private func widgetCell(_ emoji: String, _ label: String, done: Bool) -> some View {
        VStack(spacing: 5) {
            Text(emoji).font(.system(size: 19))
            Text(done ? "Done" : label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(done ? .white : DS.ink3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(done ? DS.good : DS.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    /// Lock-Screen circular (completion ring) + inline ("3 left to log").
    private var lockWidgets: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.25), lineWidth: 5)
                    .frame(width: 50, height: 50)
                Circle()
                    .trim(from: 0, to: 0.25)
                    .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 50, height: 50)
                VStack(spacing: 0) {
                    Text("1/4")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("today")
                        .font(.system(size: 8))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            HStack(spacing: 7) {
                Image(systemName: DS.symbol("insights"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("3 left to log")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 96)
        .background {
            LinearGradient(colors: [Color(lightHex: "39536B", darkHex: "39536B"),
                                    Color(lightHex: "292A47", darkHex: "292A47")],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// ── Privacy & security ──────────────────

struct SettingsPrivacyPage: View {
    @Bindable var model: SettingsViewModel
    let deps: AppDependencies
    let dismiss: () -> Void

    @AppStorage(SettingsKey.faceIdLock) private var faceIdLock = true
    @AppStorage(SettingsKey.analyticsOptIn) private var analyticsOptIn = false
    @AppStorage(SettingsKey.crashReports) private var crashReports = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroup(header: "Security",
                          footer: SettingsDerivation.privacyFooter) {
                SettingsRow(icon: "🔒", iconBg: DS.trackerColor(css: "oklch(0.55 0.10 285)"),
                            title: "Require Face ID to open", detail: "Not built yet") {
                    // Stored toggle over the BiometricAuthenticating seam
                    // (deps.biometrics); the foreground LAContext gate is
                    // deferred — Face ID isn't automatable in CI.
                    SettingsToggle(isOn: $faceIdLock,
                                   axid: AXID.settingsToggle("faceid"))
                }
            }
            SettingsGroup(header: "Diagnostics") {
                SettingsRow(icon: "insights", iconBg: DS.trackerColor(css: "oklch(0.62 0.11 230)"),
                            title: "Share analytics", detail: "Not built yet") {
                    SettingsToggle(isOn: $analyticsOptIn,
                                   axid: AXID.settingsToggle("analytics"))
                }
                SettingsSep()
                SettingsRow(icon: "bolt", iconBg: DS.warn, title: "Crash reports",
                            detail: "Not built yet") {
                    SettingsToggle(isOn: $crashReports,
                                   axid: AXID.settingsToggle("crash"))
                }
            }
            SettingsGroup {
                SettingsRow(title: "Delete all data", danger: true,
                            axid: AXID.settingsDeleteAll) {
                    model.confirmingDeleteAll = true       // Step 1
                }
            }
        }
        .confirmationDialog(SettingsDerivation.deleteAllTitle,
                            isPresented: $model.confirmingDeleteAll,
                            titleVisibility: .visible) {
            Button(SettingsDerivation.deleteAllConfirmLabel, role: .destructive) {
                model.deleteAllData(deps: deps, dismiss: dismiss)  // step 2
            }
            .axid(AXID.settingsDeleteAllConfirm)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(SettingsDerivation.deleteAllMessage)
        }
    }
}

// ── Export data (CSV generation) ───────

struct SettingsExportPage: View {
    let model: SettingsViewModel
    let deps: AppDependencies

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Download everything as a spreadsheet you can open in Excel, Numbers, or Sheets.")
                .font(.system(size: 15))
                .foregroundStyle(DS.ink2)
                .padding(.horizontal, 16)
                .padding(.bottom, 18)

            SettingsGroup(header: "Included") {
                SettingsRow(icon: "trackers", iconBg: DS.teal,
                            title: "All tracker entries",
                            detail: SettingsDerivation.rowsLabel(model.entryRows))
                SettingsSep()
                SettingsRow(icon: "events", iconBg: DS.coral,
                            title: "All events",
                            detail: SettingsDerivation.rowsLabel(model.eventRows))
                SettingsSep()
                SettingsRow(icon: "insights", iconBg: DS.trackerColor(css: "oklch(0.55 0.10 285)"),
                            title: "Discovered correlations", detail: "CSV")
            }

            VStack(spacing: 10) {
                if let result = model.exportResult {
                    successState(result)
                } else {
                    PrimaryButton(title: "Export .csv",
                                  axid: AXID.settingsExportRun) {
                        Task { await model.exportCSV(deps: deps) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    /// Success state: check badge, "Export ready", filename copy, and the
    /// ShareLink over the written temp file (the share sheet is a thin
    /// shell — the bytes are package-golden-tested).
    private func successState(_ result: SettingsViewModel.ExportResult) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(DS.tealSoft)
                Image(systemName: "checkmark")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(DS.teal)
            }
            .frame(width: 56, height: 56)

            Text("Export ready")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(DS.ink)
                .padding(.top, 12)

            Text("\(result.fileName) is ready to share.")
                .font(.system(size: 14))
                .foregroundStyle(DS.ink2)
                .multilineTextAlignment(.center)
                .padding(.top, 4)

            ShareLink(item: result.url) {
                Text("Share")
                    .dsStyle(DesignTokens.Typography.body, color: .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: DesignTokens.Metrics.primaryButtonHeight)
                    .background(DS.teal)
                    .clipShape(RoundedRectangle(
                        cornerRadius: DesignTokens.Radius.button,
                        style: .continuous))
            }
            .padding(.top, 16)
            .axid(AXID.settingsExportShare)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .axid(AXID.settingsExportReady)
    }
}
