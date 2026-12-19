//
//  CaffeinateButton.swift
//  Hatch
//
//  One tap keeps the Mac awake, the same tap lets it sleep again.
//

import SwiftUI

struct CaffeinateButton: View {
    @ObservedObject private var caffeinate = CaffeinateManager.shared
    @State private var hovering = false

    var body: some View {
        Button {
            withAnimation(.smooth(duration: 0.25)) { caffeinate.toggle() }
        } label: {
            Capsule()
                .fill(caffeinate.isActive ? Color.orange.opacity(0.22) : (hovering ? Color.white.opacity(0.08) : .black))
                .frame(width: 30, height: 30)
                .overlay {
                    Image(systemName: caffeinate.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .foregroundStyle(caffeinate.isActive ? Color.orange : .white)
                        .imageScale(.medium)
                        .contentTransition(.symbolEffect(.replace))
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(caffeinate.isActive ? "Keeping your Mac awake. Click to let it sleep." : "Keep your Mac awake")
        .accessibilityLabel(caffeinate.isActive ? "Stop keeping the Mac awake" : "Keep the Mac awake")
    }
}
