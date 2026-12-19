//
//  CleanerSettings.swift
//  Hatch
//
//  Settings → Cleaner. Uninstall an app together with its leftover files,
//  or clear big caches and logs. Everything goes to the Bin, never deleted,
//  and nothing moves until you confirm. The file work happens in Hatch's
//  helper, which only touches a fixed set of safe locations.
//

import AppKit
import SwiftUI

struct CleanerItem: Codable, Identifiable, Hashable {
    var id: String { path }
    let path: String
    let name: String
    let size: Int64
    let kind: String
    let bundleID: String?
}

private struct CleanerResult: Codable {
    let trashed: [String]
    let failed: [String: String]
}

private enum Cleaner {
    static func apps() async -> [CleanerItem] {
        guard let d = await XPCHelperClient.shared.cleanerListApps() else { return [] }
        return (try? JSONDecoder().decode([CleanerItem].self, from: d)) ?? []
    }
    static func leftovers(for app: CleanerItem) async -> [CleanerItem] {
        guard let d = await XPCHelperClient.shared.cleanerScanLeftovers(app.path) else { return [] }
        return (try? JSONDecoder().decode([CleanerItem].self, from: d)) ?? []
    }
    static func caches() async -> [CleanerItem] {
        guard let d = await XPCHelperClient.shared.cleanerScanCaches() else { return [] }
        return (try? JSONDecoder().decode([CleanerItem].self, from: d)) ?? []
    }
    static func trash(_ items: [CleanerItem]) async -> CleanerResult? {
        guard let d = await XPCHelperClient.shared.cleanerMoveToTrash(items.map(\.path)) else { return nil }
        return try? JSONDecoder().decode(CleanerResult.self, from: d)
    }
}

private func bytes(_ n: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
}

struct CleanerSettings: View {
    enum Mode: String, CaseIterable { case uninstall = "Uninstall an app", caches = "Caches & logs" }
    @State private var mode: Mode = .uninstall

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 320)
            .padding(.vertical, 12)

            switch mode {
            case .uninstall: UninstallPane()
            case .caches: CachesPane()
            }
        }
        .navigationTitle("Cleaner")
    }
}

// MARK: - Uninstall

private struct UninstallPane: View {
    @State private var apps: [CleanerItem] = []
    @State private var search = ""
    @State private var selected: CleanerItem?
    @State private var items: [CleanerItem] = []
    @State private var picked: Set<String> = []
    @State private var scanning = false
    @State private var confirming = false
    @State private var message: String?

    private var filtered: [CleanerItem] {
        search.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    private var pickedItems: [CleanerItem] { items.filter { picked.contains($0.path) } }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                TextField("Search apps", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .padding(8)
                List(filtered, selection: Binding(get: { selected?.path }, set: { path in
                    selected = apps.first { $0.path == path }
                })) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                            .resizable().frame(width: 20, height: 20)
                        Text(app.name).lineLimit(1)
                    }
                    .tag(app.path)
                }
                .listStyle(.sidebar)
            }
            .frame(minWidth: 190, idealWidth: 210)

            detail
                .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
        }
        .task { apps = await Cleaner.apps() }
        .onChange(of: selected) { _, app in Task { await scan(app) } }
        .alert("Move \(pickedItems.count) item\(pickedItems.count == 1 ? "" : "s") to the Bin?", isPresented: $confirming) {
            Button("Move to Bin", role: .destructive) { Task { await trash() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(bytes(pickedItems.reduce(0) { $0 + $1.size })) in total. Nothing is deleted: you can put it back from the Bin until you empty it.")
        }
    }

    @ViewBuilder private var detail: some View {
        if let app = selected {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable().frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).font(.title3.weight(.semibold))
                        Text(scanning ? "Looking for leftovers…" : "\(items.count) item\(items.count == 1 ? "" : "s"), \(bytes(items.reduce(0) { $0 + $1.size }))")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                List(items) { item in
                    Toggle(isOn: Binding(get: { picked.contains(item.path) }, set: { on in
                        if on { picked.insert(item.path) } else { picked.remove(item.path) }
                    })) {
                        HStack {
                            Image(systemName: item.kind == "app" ? "app.dashed" : "folder")
                                .foregroundStyle(.secondary).frame(width: 16)
                            Text(item.kind == "app" ? "\(item.name).app" : item.name)
                                .lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(bytes(item.size)).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)]) } }
                }
                .listStyle(.inset)
                HStack {
                    if let message { Text(message).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
                    Spacer()
                    Button("Move to Bin") { confirming = true }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(pickedItems.isEmpty || scanning)
                }
            }
            .padding(14)
        } else {
            ContentUnavailableView("Pick an app", systemImage: "trash",
                                   description: Text("Hatch finds the app's leftover files in your Library so they go to the Bin with it."))
        }
    }

    private func scan(_ app: CleanerItem?) async {
        message = nil
        guard let app else { items = []; return }
        scanning = true
        let found = await Cleaner.leftovers(for: app)
        guard selected?.path == app.path else { return }
        items = found
        picked = Set(found.map(\.path))
        scanning = false
    }

    private func trash() async {
        guard let result = await Cleaner.trash(pickedItems) else {
            message = "Couldn't reach Hatch's helper. Try again."
            return
        }
        let freed = items.filter { result.trashed.contains($0.path) }.reduce(0) { $0 + $1.size }
        if result.failed.isEmpty {
            message = "Moved to the Bin, \(bytes(freed))."
        } else {
            message = "Moved \(result.trashed.count), \(result.failed.count) couldn't be moved. Right-click one to show it in Finder."
        }
        items.removeAll { result.trashed.contains($0.path) }
        picked.subtract(result.trashed)
        if let app = selected, result.trashed.contains(app.path) {
            apps.removeAll { $0.path == app.path }
        }
    }
}

// MARK: - Caches & logs

private struct CachesPane: View {
    @State private var items: [CleanerItem] = []
    @State private var picked: Set<String> = []
    @State private var scanning = true
    @State private var confirming = false
    @State private var message: String?

    private var pickedItems: [CleanerItem] { items.filter { picked.contains($0.path) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Apps rebuild these when they need them. Picking one moves that folder to the Bin.")
                .font(.callout).foregroundStyle(.secondary)
            if scanning {
                ProgressView("Measuring caches…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(items) { item in
                    Toggle(isOn: Binding(get: { picked.contains(item.path) }, set: { on in
                        if on { picked.insert(item.path) } else { picked.remove(item.path) }
                    })) {
                        HStack {
                            Image(systemName: item.kind == "log" ? "doc.text" : "shippingbox")
                                .foregroundStyle(.secondary).frame(width: 16)
                            Text(item.name).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(bytes(item.size)).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
                .listStyle(.inset)
            }
            HStack {
                if let message { Text(message).font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Text(bytes(pickedItems.reduce(0) { $0 + $1.size })).foregroundStyle(.secondary).monospacedDigit()
                Button("Move to Bin") { confirming = true }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(pickedItems.isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .task {
            items = await Cleaner.caches()
            scanning = false
        }
        .alert("Move \(pickedItems.count) folder\(pickedItems.count == 1 ? "" : "s") to the Bin?", isPresented: $confirming) {
            Button("Move to Bin", role: .destructive) {
                Task {
                    guard let result = await Cleaner.trash(pickedItems) else { message = "Couldn't reach Hatch's helper."; return }
                    let freed = items.filter { result.trashed.contains($0.path) }.reduce(0) { $0 + $1.size }
                    items.removeAll { result.trashed.contains($0.path) }
                    picked.subtract(result.trashed)
                    message = result.failed.isEmpty ? "Moved to the Bin, \(bytes(freed))." : "\(result.failed.count) couldn't be moved."
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can put them back from the Bin until you empty it.")
        }
    }
}
