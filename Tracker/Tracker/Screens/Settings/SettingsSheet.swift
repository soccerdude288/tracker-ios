// SettingsSheet.swift — the Settings surface. Full-height
// modal sheet presented from the Today avatar, with an internal route stack
// `main → profile | health | appearance | widgets | privacy | export |
// archived | report`. This file owns the container, header, shared
// group/row primitives, and the main page; the sub-pages live in
// SettingsSubPages.swift / ArchivedItemsView.swift.
//
// The view model is @State here, so each presentation starts fresh on
// `main` — the "reopening lands on the root" reset.

import SwiftUI
import TrackerDomain
import TrackerFixtures
import TrackerStore
import TrackerViewState

struct SettingsSheet: View {
    let deps: AppDependencies
    /// Closes the sheet (the presenting screen owns the flag).
    let dismiss: () -> Void
    /// Footer "Sign out" — the presenter closes the sheet and the AppModel
    /// clears the session (data NOT wiped).
    let signOut: () -> Void
    /// Doctor-report row — the presenter closes Settings and THEN presents
    /// the Report sheet (sequenced, not stacked).
    let openReport: () -> Void

    @State private var model = SettingsViewModel()
    /// A sheet is its own presentation — re-apply the appearance preference
    /// here so picking Dark restyles this surface immediately (RootView
    /// applies the same key to the root presentation).
    @AppStorage(SettingsKey.appearance) private var appearance = "System"

    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()
            ScrollView {
                // The `screen.settings` container id lives on the content
                // stack — a ScrollView (or a wrapper around one) reports as
                // scrollView, which XCUITest's otherElements query misses
                // (precedent: TodayScreen).
                VStack(alignment: .leading, spacing: 0) {
                    SettingsHeader(route: model.route,
                                   goBack: { model.route = .main },
                                   onClose: dismiss)
                    page
                }
                .padding(.top, 14)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .axid("screen.settings")
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(colorScheme)
        .presentationDetents([.large])
        .presentationCornerRadius(DesignTokens.Radius.sheet)
        .presentationDragIndicator(.visible)
        .task { await model.start(deps: deps) }
    }

    private var colorScheme: ColorScheme? {
        switch Appearance(rawValue: appearance) {
        case .light: .light
        case .dark: .dark
        case .system, nil: nil
        }
    }

    @ViewBuilder
    private var page: some View {
        switch model.route {
        case .main: SettingsMainPage(model: model, deps: deps, dismiss: dismiss,
                                     signOut: signOut, openReport: openReport)
        case .profile: SettingsProfilePage(model: model, deps: deps)
        case .health: SettingsHealthPage(model: model, deps: deps)
        case .appearance: SettingsAppearancePage()
        case .widgets: SettingsWidgetsPage()
        case .privacy: SettingsPrivacyPage(model: model, deps: deps, dismiss: dismiss)
        case .export: SettingsExportPage(model: model, deps: deps)
        case .archived: ArchivedItemsView(model: model, deps: deps)
        }
    }
}

// ── header (back on sub-routes, close on main) ───────

struct SettingsHeader: View {
    let route: SettingsRoute
    let goBack: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if route.showsBack {
                circleButton(icon: "chevL", axid: AXID.settingsBack, action: goBack)
            }
            Text(route.title)
                .font(.system(size: 21, weight: .heavy))
                .tracking(-0.3)
                .foregroundStyle(DS.ink)
            Spacer(minLength: 0)
            if !route.showsBack {
                circleButton(icon: "close", axid: AXID.settingsClose, action: onClose)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private func circleButton(icon: String, axid: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: DS.symbol(icon))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DS.ink2)
                .frame(width: 32, height: 32)
                .background(DS.surface2)
                .clipShape(Circle())
        }
        .buttonStyle(.press)
        .axid(axid)
    }
}

// ── shared group / row primitives (prototype SGroup/SRow/Sep) ──

struct SettingsGroup<Content: View>: View {
    var header: String?
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let header {
                Text(header)
                    .dsStyle(DesignTokens.Typography.sectionLabel, color: DS.ink3)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 8)
            }
            VStack(spacing: 0) { content }
                .background(DS.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(DS.hairline2, lineWidth: 1)
                }
            if let footer {
                Text(footer)
                    .font(.system(size: 12.5))
                    .foregroundStyle(DS.ink3)
                    .padding(.horizontal, 6)
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
    }
}

/// Inset hairline between grouped rows (prototype Sep, x=58).
struct SettingsSep: View {
    var body: some View {
        Rectangle().fill(DS.hairline2)
            .frame(height: 1)
            .padding(.leading, 58)
    }
}

/// One settings row: optional icon tile, title, optional grey detail,
/// optional trailing control; navigable rows render a chevron.
struct SettingsRow<Right: View>: View {
    var icon: String?           // emoji or DS icon name (emoji detected)
    var iconBg: Color = DS.teal
    let title: String
    var detail: String?
    var danger = false
    var axid: String?
    var action: (() -> Void)?
    @ViewBuilder var right: Right

    var body: some View {
        let content = HStack(spacing: 13) {
            if let icon {
                iconTile(icon)
            }
            Text(title)
                .font(.system(size: 16.5, weight: danger ? .semibold : .medium))
                .foregroundStyle(danger ? DS.coralInk : DS.ink)
            Spacer(minLength: 0)
            if let detail {
                Text(detail)
                    .font(.system(size: 15))
                    .foregroundStyle(DS.ink3)
            }
            right
            if action != nil, Right.self == EmptyView.self, !danger {
                Image(systemName: DS.symbol("chevR"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 15)
        .contentShape(Rectangle())

        if let action {
            Button(action: action) { content }
                .buttonStyle(.press)
                .axid(axid)
        } else {
            content
                .accessibilityElement(children: .contain)
                .axid(axid)
        }
    }

    @ViewBuilder
    private func iconTile(_ icon: String) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(iconBg)
            .frame(width: 30, height: 30)
            .overlay {
                if icon.unicodeScalars.first?.isASCII == true {
                    Image(systemName: DS.symbol(icon))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                } else {
                    Text(icon).font(.system(size: 16))
                }
            }
    }
}

extension SettingsRow where Right == EmptyView {
    init(icon: String? = nil, iconBg: Color = DS.teal, title: String,
         detail: String? = nil, danger: Bool = false, axid: String? = nil,
         action: (() -> Void)? = nil) {
        self.init(icon: icon, iconBg: iconBg, title: title, detail: detail,
                  danger: danger, axid: axid, action: action,
                  right: { EmptyView() })
    }
}

/// iOS-style switch with the prototype's green ON tint.
struct SettingsToggle: View {
    @Binding var isOn: Bool
    var axid: String?

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .tint(DS.good)
            .axid(axid)
    }
}

// ── main page (exact grouping/order) ──────────────────────

struct SettingsMainPage: View {
    @Bindable var model: SettingsViewModel
    let deps: AppDependencies
    let dismiss: () -> Void
    /// Clears the auth session (the sheet's presenter wires it).
    let signOut: () -> Void
    /// Close Settings → present the Report sheet.
    let openReport: () -> Void

    // Default OFF — sync is not set up yet (the registered SettingsStore
    // default is also false; this inline value only covers pre-registration).
    @AppStorage(SettingsKey.icloudSync) private var icloudSync = false
    @AppStorage(SettingsKey.remindersEnabled) private var remindersEnabled = true
    @AppStorage(SettingsKey.appearance) private var appearance = "System"

    /// Avatar gradient end — oklch(0.6 0.11 230) → #218CB5.
    private static let avatarGradientEnd = Color(lightHex: "218CB5", darkHex: "218CB5")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            profileCard

            SettingsGroup(header: "Connections",
                          footer: SettingsDerivation.icloudSyncFooter) {
                SettingsRow(icon: "☁️", iconBg: DS.trackerColor(css: "oklch(0.62 0.11 230)"),
                            title: "iCloud Sync", detail: icloudSync ? "On" : "Off") {
                    SettingsToggle(isOn: $icloudSync,
                                   axid: AXID.settingsToggle("icloud"))
                }
                SettingsSep()
                SettingsRow(icon: "❤️", iconBg: DS.coral, title: "Apple Health",
                            detail: SettingsDerivation.healthDetail(connected: model.connectedCount),
                            axid: AXID.settingsRow("health")) {
                    model.route = .health
                }
                SettingsSep()
                SettingsRow(icon: "trackers", iconBg: DS.trackerColor(css: "oklch(0.55 0.10 285)"),
                            title: "Widgets", detail: "Home & Lock",
                            axid: AXID.settingsRow("widgets")) {
                    model.route = .widgets
                }
            }

            SettingsGroup(header: "Preferences") {
                SettingsRow(icon: "today", iconBg: DS.trackerColor(css: "oklch(0.62 0.11 230)"),
                            title: "Reminders") {
                    SettingsToggle(isOn: $remindersEnabled,
                                   axid: AXID.settingsToggle("reminders"))
                }
                SettingsSep()
                SettingsRow(icon: "spark", iconBg: DS.trackerColor(css: "oklch(0.55 0.10 285)"),
                            title: "Appearance", detail: appearance,
                            axid: AXID.settingsRow("appearance")) {
                    model.route = .appearance
                }
            }

            SettingsGroup(header: "Data & privacy") {
                SettingsRow(icon: "flag", iconBg: DS.teal, title: "Doctor report",
                            detail: "PDF", axid: AXID.settingsRow("report")) {
                    openReport()   // Close → present Report
                }
                SettingsSep()
                SettingsRow(icon: "trackers", iconBg: DS.ink3, title: "Archived items",
                            detail: SettingsDerivation.archivedDetail(count: model.archived.totalCount),
                            axid: AXID.settingsRow("archived")) {
                    model.route = .archived
                }
                SettingsSep()
                SettingsRow(icon: "flag", iconBg: DS.trackerColor(css: "oklch(0.64 0.12 95)"),
                            title: "Export data", detail: "CSV",
                            axid: AXID.settingsRow("export")) {
                    model.route = .export
                }
                SettingsSep()
                SettingsRow(icon: "check", iconBg: DS.good, title: "Privacy & security",
                            axid: AXID.settingsRow("privacy")) {
                    model.route = .privacy
                }
            }

            SettingsGroup(footer: SettingsDerivation.footerText(
                sinceLabel: model.sinceLabel(calendar: deps.clock.calendar))) {
                SettingsRow(title: "Sign out", danger: true,
                            axid: AXID.settingsSignout) {
                    signOut()   // Close sheet → clear session
                }
            }
        }
        .onChange(of: remindersEnabled) {
            model.remindersToggled(deps: deps)
        }
    }

    private var profileCard: some View {
        Button {
            model.openProfileEditor()
        } label: {
            HStack(spacing: 14) {
                Text(model.initials)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background {
                        LinearGradient(colors: [DS.teal, Self.avatarGradientEnd],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                    }
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.profile?.name ?? "")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(DS.ink)
                    Text(model.profile?.email ?? "")
                        .font(.system(size: 14))
                        .foregroundStyle(DS.ink3)
                }
                Spacer(minLength: 0)
                Text("Edit")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(DS.tealInk)
            }
            .padding(16)
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(DS.hairline2, lineWidth: 1)
            }
        }
        .buttonStyle(.press)
        .axid(AXID.settingsRow("profile"))
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
}
