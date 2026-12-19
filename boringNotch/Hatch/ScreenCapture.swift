//
//  ScreenCapture.swift
//  Hatch
//
//  Two quick buttons in the open notch.
//  Screenshot: Apple's own crosshair (drag an area, Space for a window,
//  Esc to cancel); the picture lands on the clipboard.
//  Record: records the screen the notch is on with ScreenCaptureKit until
//  you tap again, saves to Movies/Hatch and puts the file on the clipboard,
//  so you can paste it straight into Messages, WhatsApp or Finder.
//  Nothing runs unless you're capturing.
//

import AppKit
import ScreenCaptureKit
import SwiftUI

@MainActor
final class ScreenCaptureManager: NSObject, ObservableObject {
    static let shared = ScreenCaptureManager()

    @Published private(set) var recordingSince: Date?
    @Published private(set) var busy = false

    private var stream: SCStream?
    private var output: AnyObject?   // SCRecordingOutput, macOS 15+
    private var outputURL: URL?

    var isRecording: Bool { recordingSince != nil }

    // MARK: Screenshot

    func screenshot() {
        guard !busy, !isRecording else { return }
        busy = true
        Task {
            // Give the notch a moment to close so it isn't in the way.
            try? await Task.sleep(for: .milliseconds(350))
            let taken = await XPCHelperClient.shared.takeScreenshot()
            busy = false
            if taken {
                HatchActivityCenter.shared.show(
                    HatchActivity(symbol: "camera.viewfinder", tint: .white, title: "Screenshot", detail: "Copied"),
                    for: 2.2
                )
            }
        }
    }

    // MARK: Recording

    func toggleRecording() {
        if isRecording { stopRecording() } else { startRecording() }
    }

    private func startRecording() {
        guard !busy else { return }
        guard #available(macOS 15.0, *) else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let screen = NSScreen.main ?? NSScreen.screens.first
                let screenID = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
                guard let display = content.displays.first(where: { $0.displayID == screenID }) ?? content.displays.first else { return }
                // Leave Hatch itself out of the video.
                let own = content.windows.filter { $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier }
                let filter = SCContentFilter(display: display, excludingWindows: own)

                let scale = screen?.backingScaleFactor ?? 2
                let config = SCStreamConfiguration()
                config.width = Int(CGFloat(display.width) * scale)
                config.height = Int(CGFloat(display.height) * scale)
                config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
                config.showsCursor = true
                config.capturesAudio = false

                let url = try Self.newRecordingURL()
                let recordingConfig = SCRecordingOutputConfiguration()
                recordingConfig.outputURL = url
                recordingConfig.outputFileType = .mov
                recordingConfig.videoCodecType = .hevc
                let recording = SCRecordingOutput(configuration: recordingConfig, delegate: self)

                let stream = SCStream(filter: filter, configuration: config, delegate: nil)
                try stream.addRecordingOutput(recording)
                try await stream.startCapture()

                self.stream = stream
                self.output = recording
                self.outputURL = url
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { recordingSince = Date() }
            } catch {
                NSLog("Hatch: recording failed to start: \(error.localizedDescription)")
                HatchActivityCenter.shared.show(
                    HatchActivity(symbol: "record.circle", tint: .red, title: "Can't record, allow Screen Recording", detail: "Denied"),
                    for: 3
                )
            }
        }
    }

    private func stopRecording() {
        guard let stream else { return }
        busy = true
        Task {
            try? await stream.stopCapture()
            // The file is finalised in recordingOutputDidFinishRecording.
            self.stream = nil
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { recordingSince = nil }
            busy = false
        }
    }

    fileprivate func finished(_ url: URL?) {
        output = nil
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.writeObjects([url as NSURL])
        HatchActivityCenter.shared.show(
            HatchActivity(symbol: "record.circle", tint: .red, title: "Recording", detail: "Copied"),
            for: 2.4
        )
    }

    /// ~/Movies/Hatch/Recording 2026-12-20 at 10.41.03.mov
    private static func newRecordingURL() throws -> URL {
        let home = URL(fileURLWithPath: NSHomeDirectoryForUser(NSUserName()) ?? NSHomeDirectory())
        let folder = home.appendingPathComponent("Movies/Hatch", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return folder.appendingPathComponent("Recording \(f.string(from: Date())).mov")
    }
}

@available(macOS 15.0, *)
extension ScreenCaptureManager: SCRecordingOutputDelegate {
    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in self.finished(self.outputURL) }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: any Error) {
        Task { @MainActor in
            NSLog("Hatch: recording failed: \(error.localizedDescription)")
            self.output = nil
            self.stream = nil
            self.recordingSince = nil
        }
    }
}

// MARK: - Buttons

struct ScreenshotButton: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var capture = ScreenCaptureManager.shared
    @State private var hovering = false

    var body: some View {
        Button {
            vm.close()
            capture.screenshot()
        } label: {
            Capsule()
                .fill(hovering ? Color.white.opacity(0.08) : .black)
                .frame(width: 30, height: 30)
                .overlay {
                    Image(systemName: "camera.viewfinder")
                        .foregroundStyle(.white)
                        .imageScale(.medium)
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .disabled(capture.isRecording)
        .help("Screenshot to clipboard")
        .accessibilityLabel("Take a screenshot")
    }
}

struct RecordButton: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var capture = ScreenCaptureManager.shared
    @State private var hovering = false

    var body: some View {
        Button {
            if !capture.isRecording { vm.close() }
            capture.toggleRecording()
        } label: {
            Capsule()
                .fill(capture.isRecording ? Color.red.opacity(0.22) : (hovering ? Color.white.opacity(0.08) : .black))
                .frame(width: 30, height: 30)
                .overlay {
                    Image(systemName: capture.isRecording ? "stop.fill" : "record.circle")
                        .foregroundStyle(capture.isRecording ? Color.red : .white)
                        .imageScale(.medium)
                        .contentTransition(.symbolEffect(.replace))
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(capture.isRecording ? "Stop and copy the recording" : "Record the screen")
        .accessibilityLabel(capture.isRecording ? "Stop recording" : "Record the screen")
    }
}

// MARK: - Closed notch while recording

/// A red dot on the left, the running time on the right. Tap the notch
/// open and press stop to finish.
struct RecordingPill: View {
    let since: Date
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(Color.red)
                .frame(width: 8, height: 8)
                .phaseAnimator([1.0, 0.45]) { dot, phase in dot.opacity(phase) } animation: { _ in .easeInOut(duration: 0.9) }
                .frame(width: HatchActivityPill.wing, alignment: .leading)
                .padding(.leading, 8)

            Rectangle().fill(.black).frame(width: notchWidth + 10)

            TimelineView(.periodic(from: since, by: 1)) { context in
                Text(Self.format(context.date.timeIntervalSince(since)))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.red)
                    .contentTransition(.numericText())
            }
            .frame(width: HatchActivityPill.wing, alignment: .trailing)
            .padding(.trailing, 4)
        }
        .frame(height: height, alignment: .center)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}
