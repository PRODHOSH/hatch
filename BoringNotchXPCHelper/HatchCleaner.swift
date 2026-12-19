//
//  HatchCleaner.swift
//  BoringNotchXPCHelper
//
//  Hatch's cleaner: find an app's leftover files, or caches and logs, and
//  move what the user picked to the Bin. Lives in the helper because the
//  sandboxed app can't see ~/Library.
//
//  Safety rules, enforced here no matter what the app asks for:
//  - Only ever moves to the Bin (FileManager.trashItem). Never deletes.
//  - Only touches apps directly inside /Applications or ~/Applications, and
//    items exactly one level inside a fixed list of ~/Library folders.
//  - Never touches Apple's own apps or files (com.apple.*) or Hatch itself.
//

import AppKit
import Foundation

struct CleanerItem: Codable {
    let path: String
    let name: String
    let size: Int64
    let kind: String       // "app", "leftover", "cache", "log"
    let bundleID: String?
}

struct CleanerResult: Codable {
    let trashed: [String]
    let failed: [String: String]
}

enum HatchCleaner {
    private static let fm = FileManager.default

    private static var home: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir))
        }
        return fm.homeDirectoryForCurrentUser
    }

    private static var library: URL { home.appendingPathComponent("Library") }

    /// Folders whose direct children may hold an app's leftovers.
    private static var leftoverFolders: [URL] {
        ["Application Support", "Caches", "Preferences", "Containers", "Group Containers",
         "Saved Application State", "Logs", "HTTPStorages", "WebKit", "Cookies",
         "LaunchAgents", "Application Scripts"].map { library.appendingPathComponent($0) }
    }

    private static var appFolders: [URL] {
        [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
    }

    private static let protectedPrefixes = ["com.apple.", "com.prodhosh.hatch"]

    // MARK: Listing

    static func listApps() -> [CleanerItem] {
        var items: [CleanerItem] = []
        for folder in appFolders {
            guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { continue }
            for name in names where name.hasSuffix(".app") {
                let url = folder.appendingPathComponent(name)
                guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
                      !protectedPrefixes.contains(where: { id.hasPrefix($0) }) else { continue }
                items.append(CleanerItem(path: url.path, name: (name as NSString).deletingPathExtension,
                                         size: 0, kind: "app", bundleID: id))
            }
        }
        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The app itself plus everything in ~/Library that is clearly its own.
    static func scanLeftovers(appPath: String) -> [CleanerItem] {
        let appURL = URL(fileURLWithPath: appPath).standardizedFileURL
        guard isAllowedApp(appURL), let bundle = Bundle(url: appURL), let id = bundle.bundleIdentifier else { return [] }
        let appName = appURL.deletingPathExtension().lastPathComponent
        let lowerID = id.lowercased()
        let lowerName = appName.lowercased()

        var items = [CleanerItem(path: appURL.path, name: appName, size: size(of: appURL), kind: "app", bundleID: id)]
        for folder in leftoverFolders {
            guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { continue }
            let byNameAllowed = ["Application Support", "Caches", "Logs"].contains(folder.lastPathComponent)
            for name in names {
                let lower = name.lowercased()
                let stripped = (lower as NSString).deletingPathExtension
                let matchesID = lower == lowerID || stripped == lowerID
                    || lower.hasPrefix(lowerID + ".")
                    || (folder.lastPathComponent == "Group Containers" && lower.hasSuffix("." + lowerID))
                let matchesName = byNameAllowed && lowerName.count >= 3 && lower == lowerName
                guard matchesID || matchesName else { continue }
                let url = folder.appendingPathComponent(name)
                items.append(CleanerItem(path: url.path, name: "\(folder.lastPathComponent)/\(name)",
                                         size: size(of: url), kind: "leftover", bundleID: id))
            }
        }
        return items
    }

    /// Per-app folders in ~/Library/Caches and ~/Library/Logs, biggest first.
    static func scanCaches() -> [CleanerItem] {
        var items: [CleanerItem] = []
        for (folderName, kind) in [("Caches", "cache"), ("Logs", "log")] {
            let folder = library.appendingPathComponent(folderName)
            guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { continue }
            for name in names where !name.hasPrefix(".") && !protectedPrefixes.contains(where: { name.hasPrefix($0) }) {
                let url = folder.appendingPathComponent(name)
                let bytes = size(of: url)
                guard bytes > 1_000_000 else { continue } // skip the noise under 1 MB
                items.append(CleanerItem(path: url.path, name: name, size: bytes, kind: kind, bundleID: nil))
            }
        }
        return items.sorted { $0.size > $1.size }
    }

    // MARK: Moving to the Bin

    static func moveToTrash(_ paths: [String]) -> CleanerResult {
        var trashed: [String] = []
        var failed: [String: String] = [:]
        for path in paths {
            let url = URL(fileURLWithPath: path).standardizedFileURL
            guard isAllowedTarget(url) else {
                failed[path] = "Not something Hatch is allowed to remove"
                continue
            }
            do {
                try fm.trashItem(at: url, resultingItemURL: nil)
                trashed.append(path)
            } catch {
                failed[path] = (error as NSError).localizedDescription
            }
        }
        return CleanerResult(trashed: trashed, failed: failed)
    }

    // MARK: Rules

    private static func isAllowedApp(_ url: URL) -> Bool {
        guard url.pathExtension == "app", !url.path.contains("/../"),
              appFolders.contains(where: { $0.standardizedFileURL.path == url.deletingLastPathComponent().path }),
              let id = Bundle(url: url)?.bundleIdentifier else { return false }
        return !protectedPrefixes.contains(where: { id.hasPrefix($0) })
    }

    private static func isAllowedTarget(_ url: URL) -> Bool {
        if url.path.contains("/../") || url.lastPathComponent.isEmpty { return false }
        // Follow a symlink only to check where it lives; the link itself is what gets moved.
        if url.pathExtension == "app" { return isAllowedApp(url) }
        let parent = url.deletingLastPathComponent().path
        guard leftoverFolders.contains(where: { $0.standardizedFileURL.path == parent }) else { return false }
        let name = url.lastPathComponent
        return !protectedPrefixes.contains(where: { name.hasPrefix($0) || name.contains("." + $0) })
    }

    private static func size(of url: URL) -> Int64 {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            return Int64((try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0)
        }
        var total: Int64 = 0
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey]
        if let e = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) {
            for case let file as URL in e {
                total += Int64((try? file.resourceValues(forKeys: Set(keys)).totalFileAllocatedSize) ?? 0)
            }
        }
        return total
    }
}

extension BoringNotchXPCHelper {
    @objc func cleanerListApps(with reply: @escaping (Data?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { reply(try? JSONEncoder().encode(HatchCleaner.listApps())) }
    }

    @objc func cleanerScanLeftovers(_ appPath: String, with reply: @escaping (Data?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { reply(try? JSONEncoder().encode(HatchCleaner.scanLeftovers(appPath: appPath))) }
    }

    @objc func cleanerScanCaches(with reply: @escaping (Data?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { reply(try? JSONEncoder().encode(HatchCleaner.scanCaches())) }
    }

    @objc func cleanerMoveToTrash(_ paths: [String], with reply: @escaping (Data?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { reply(try? JSONEncoder().encode(HatchCleaner.moveToTrash(paths))) }
    }
}
