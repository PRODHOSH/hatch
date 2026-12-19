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
        let copied = justCopied == item.id
        return HStack(spacing: 10) {
            Text(item.text.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Text(item.copiedAt, style: .relative)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.gray)
                .lineLimit(1)
            CopyButton(copied: copied) { copy(item) }
        }
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
        .contentShape(Rectangle())
        .onTapGesture { copy(item) }
        .contextMenu {
            Button("Copy") { copy(item) }
            Button("Remove") { clipboard.remove(item) }
            Button("Clear all") { clipboard.clear() }
        }
    }

    private func copy(_ item: ClipboardManager.Item) {
        clipboard.copy(item)
        // The copied item moves to the top with a new id; mark that one.
        let newID = clipboard.items.first?.id
        withAnimation(.smooth(duration: 0.2)) { justCopied = newID }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.smooth(duration: 0.2)) { if justCopied == newID { justCopied = nil } }
        }
    }
}

private struct CopyButton: View {
    let copied: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(copied ? Color.green : (hovering ? .white : .gray))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 26, height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.12 : 0)))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Copy")
        .accessibilityLabel(copied ? "Copied" : "Copy")
    }
}
