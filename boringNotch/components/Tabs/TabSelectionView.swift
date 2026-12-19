//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    let id = UUID()
    let label: String
    let icon: String
    let view: NotchViews
}

var tabs: [TabModel] {
    var list = [TabModel(label: "Home", icon: "house.fill", view: .home)]
    if Defaults[.hatchClipboard] {
        list.append(TabModel(label: "Clipboard", icon: "doc.on.clipboard.fill", view: .clipboard))
    }
    list.append(TabModel(label: "Calendar", icon: "calendar", view: .reminders))
    list.append(TabModel(label: "Focus", icon: "timer", view: .focus))
    list.append(TabModel(label: "Status", icon: "gauge.with.dots.needle.33percent", view: .stats))
    return list
}

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Default(.hatchClipboard) private var clipboardEnabled
    @Namespace var animation
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                    TabButton(label: tab.label, icon: tab.icon, selected: coordinator.currentView == tab.view) {
                        withAnimation(.smooth) {
                            coordinator.currentView = tab.view
                        }
                    }
                    .frame(height: 26)
                    .foregroundStyle(tab.view == coordinator.currentView ? .white : .gray)
                    .background {
                        if tab.view == coordinator.currentView {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                    }
            }
        }
        .clipShape(Capsule())
        .onAppear { leaveHiddenTab() }
        .onChange(of: clipboardEnabled) { leaveHiddenTab() }
    }

    /// If the open tab was switched off (clipboard) or removed (shelf), go home.
    private func leaveHiddenTab() {
        let hidden = (coordinator.currentView == .clipboard && !clipboardEnabled)
            || (coordinator.currentView == .shelf && !HatchFeatures.shelf)
        if hidden { coordinator.currentView = .home }
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
