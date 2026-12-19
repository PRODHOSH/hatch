//
//  ClipboardView.swift
//  Hatch
//
//  The Clipboard tab: click anything to copy it again.
//

import SwiftUI

struct ClipboardView: View {
    @ObservedObject private var clipboard = ClipboardManager.shared
    @State private var justCopied: UUID?

    var body: some View {
        Group {
            if clipboard.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 20, weight: .medium))
                    Text("Copy some text and it shows up here")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.gray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 4) {
                        ForEach(clipboard.items) { item in
                            row(item)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ item: ClipboardManager.Item) -> some View {
        Button {
            clipboard.copy(item)
            withAnimation(.smooth(duration: 0.2)) { justCopied = item.id }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                withAnimation(.smooth(duration: 0.2)) { if justCopied == item.id { justCopied = nil } }
            }
        } label: {
            HStack(spacing: 10) {
                Text(item.text.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                if justCopied == item.id {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.green)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                } else {
                    Text(item.copiedAt, style: .relative)
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.gray)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Remove") { clipboard.remove(item) }
            Button("Clear all") { clipboard.clear() }
        }
    }
}
