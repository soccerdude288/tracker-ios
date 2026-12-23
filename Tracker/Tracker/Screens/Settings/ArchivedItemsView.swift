// ArchivedItemsView.swift — the Archived-items page (the prototype
// `archived` route). Two groups (Trackers, Events); each row shows emoji +
// name with Restore (clears archivedAt) and Delete (permanent; trackers
// cascade their entries). Empty state copy verbatim.

import SwiftUI
import TrackerFixtures
import TrackerStore
import TrackerViewState

struct ArchivedItemsView: View {
    @Bindable var model: SettingsViewModel
    let deps: AppDependencies

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.archived.isEmpty {
                Text(SettingsDerivation.archivedEmptyCopy)
                    .dsStyle(DesignTokens.Typography.secondary, color: DS.ink3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .padding(.horizontal, 24)
            }
            if !model.archived.trackers.isEmpty {
                SettingsGroup(header: "Trackers") {
                    rows(model.archived.trackers, makeRef: ItemRef.tracker)
                }
            }
            if !model.archived.events.isEmpty {
                SettingsGroup(header: "Events") {
                    rows(model.archived.events, makeRef: ItemRef.event)
                }
            }
        }
    }

    @ViewBuilder
    private func rows(_ items: [SettingsDerivation.ArchivedItemData],
                      makeRef: @escaping (UUID) -> ItemRef) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
            if i > 0 { SettingsSep() }
            SettingsRow(icon: item.emoji, iconBg: DS.surface2,
                        title: item.name) {
                HStack(spacing: 8) {
                    actionButton("Restore", color: DS.tealInk,
                                 axid: AXID.archivedRestore(item.axKey)) {
                        model.restore(makeRef(item.id), deps: deps)
                    }
                    actionButton("Delete", color: DS.coralInk,
                                 axid: AXID.archivedDelete(item.axKey)) {
                        model.deleteItem(makeRef(item.id), deps: deps)
                    }
                }
            }
        }
    }

    private func actionButton(_ label: String, color: Color, axid: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(color)
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
        }
        .buttonStyle(.press)
        .axid(axid)
    }
}
