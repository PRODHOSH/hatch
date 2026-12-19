//
//  ClaudeSessionWatcher.swift
//  Hatch
//
//  Claude Code hooks write one tiny JSON file, ~/.hatch/claude.json,
//  whenever a session starts working, needs you, or finishes.
//  Hatch watches that folder with a kernel file event (no polling)
//  and shows a pill in the notch.
//
//  Hook setup lives in scripts/hatch-claude-hook.sh and the README.
//

import Darwin
import Foundation
import SwiftUI

@MainActor
final class ClaudeSessionWatcher {
    static let shared = ClaudeSessionWatcher()

    private struct Event: Decodable {
        let event: String
        let project: String?
        let ts: Double?
    }

    private var source: DispatchSourceFileSystemObject?
    private var retryTimer: Timer?
    private var lastTimestamp: Double = 0

    private let folder: URL = {
        // The real home folder, not the sandbox container.
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir)).appendingPathComponent(".hatch", isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".hatch", isDirectory: true)
    }()

    private var file: URL { folder.appendingPathComponent("claude.json") }

    private init() {}

    func start() {
        guard source == nil else { return }
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else {
            // The folder appears the first time a hook runs. Look again
            // once a minute until then; that's the only timer here.
            scheduleRetry()
            return
        }
        retryTimer?.invalidate()
        retryTimer = nil
        lastTimestamp = readEvent()?.ts ?? 0 // don't replay an old event on launch

        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        src.setEventHandler { [weak self] in
            Task { @MainActor in self?.folderChanged() }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    private func scheduleRetry() {
        guard retryTimer == nil else { return }
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if FileManager.default.fileExists(atPath: self.folder.path) { self.start() }
            }
        }
        t.tolerance = 15
        RunLoop.main.add(t, forMode: .common)
        retryTimer = t
    }

    private func folderChanged() {
        guard FileManager.default.fileExists(atPath: folder.path) else {
            source?.cancel()
            source = nil
            scheduleRetry()
            return
        }
        guard let event = readEvent() else { return }
        let ts = event.ts ?? Date().timeIntervalSince1970
        guard ts > lastTimestamp else { return }
        lastTimestamp = ts
        present(event)
    }

    private func readEvent() -> Event? {
        guard let data = try? Data(contentsOf: file), data.count < 4096 else { return nil }
        return try? JSONDecoder().decode(Event.self, from: data)
    }

    private func present(_ event: Event) {
        let project = (event.project?.isEmpty == false) ? event.project! : "Claude Code"
        let claudeOrange = Color(red: 0.85, green: 0.47, blue: 0.34)
        let activity: HatchActivity
        let duration: TimeInterval
        switch event.event {
        case "working":
            activity = HatchActivity(symbol: "asterisk", tint: claudeOrange, title: "Claude working on \(project)", detail: "Busy")
            duration = 2.5
        case "waiting":
            activity = HatchActivity(symbol: "hand.raised.fill", tint: .yellow, title: "Claude needs you in \(project)", detail: "You")
            duration = 6
        case "done":
            activity = HatchActivity(symbol: "checkmark.circle.fill", tint: .green, title: "Claude finished \(project)", detail: "Done")
            duration = 4
        default:
            return
        }
        HatchActivityCenter.shared.show(activity, for: duration)
    }
}
