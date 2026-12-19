//
//  CallWatcher.swift
//  Hatch
//
//  A live pill while you're on a call. macOS doesn't let apps see a call
//  ringing, but it does say when the microphone starts and stops. When
//  the mic turns on while a calling app is running (FaceTime, which also
//  carries iPhone calls, Zoom, Teams, WhatsApp, Discord, Slack), the notch
//  shows the call with a running timer. Event driven: CoreAudio listeners,
//  no polling. The timer only ticks while a call is on screen.
//

import AppKit
import CoreAudio
import SwiftUI

struct CallState: Equatable {
    let app: String
    let symbol: String
    let startedAt: Date
}

@MainActor
final class CallWatcher {
    static let shared = CallWatcher()

    private static let callApps: [String: (name: String, symbol: String)] = [
        "com.apple.FaceTime": ("Call", "phone.fill"),
        "us.zoom.xos": ("Zoom", "video.fill"),
        "com.microsoft.teams2": ("Teams", "video.fill"),
        "com.microsoft.teams": ("Teams", "video.fill"),
        "net.whatsapp.WhatsApp": ("WhatsApp", "phone.fill"),
        "desktop.WhatsApp": ("WhatsApp", "phone.fill"),
        "com.hnc.Discord": ("Discord", "phone.fill"),
        "com.tinyspeck.slackmacgap": ("Slack", "phone.fill"),
    ]

    private var started = false
    private var inputDevice: AudioDeviceID = 0
    private let queue = DispatchQueue.main

    private lazy var defaultInputListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.watchDefaultInput() }
    }
    private lazy var runningListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.micChanged() }
    }

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        var address = Self.address(kAudioHardwarePropertyDefaultInputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, defaultInputListener)
        watchDefaultInput()
    }

    private func watchDefaultInput() {
        var address = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        if inputDevice != 0 {
            AudioObjectRemovePropertyListenerBlock(inputDevice, &address, queue, runningListener)
        }
        inputDevice = Self.defaultInputDevice()
        guard inputDevice != 0 else { return }
        AudioObjectAddPropertyListenerBlock(inputDevice, &address, queue, runningListener)
        micChanged()
    }

    private func micChanged() {
        let micOn = Self.isRunning(inputDevice)
        let center = HatchActivityCenter.shared
        if micOn, center.call == nil, let app = runningCallApp() {
            center.startCall(CallState(app: app.name, symbol: app.symbol, startedAt: Date()))
        } else if !micOn, center.call != nil {
            center.endCall()
        }
    }

    private func runningCallApp() -> (name: String, symbol: String)? {
        // Prefer the app in front (you just answered there), else any running one.
        if let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, let app = Self.callApps[front] {
            return app
        }
        for running in NSWorkspace.shared.runningApplications {
            if let id = running.bundleIdentifier, let app = Self.callApps[id] { return app }
        }
        return nil
    }

    // MARK: CoreAudio

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func defaultInputDevice() -> AudioDeviceID {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = address(kAudioHardwarePropertyDefaultInputDevice)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr ? id : 0
    }

    private static func isRunning(_ device: AudioDeviceID) -> Bool {
        guard device != 0 else { return false }
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr && running != 0
    }
}

/// Closed-notch call pill: green symbol and app on the left, a live timer on the right.
struct CallPill: View {
    let call: CallState
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: call.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.green)
                    .symbolEffect(.pulse, options: .repeating.speed(0.5))
                Text(call.app)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(width: HatchActivityPill.wing, alignment: .leading)
            .padding(.leading, 4)

            Rectangle().fill(.black).frame(width: notchWidth + 10)

            TimelineView(.periodic(from: call.startedAt, by: 1)) { context in
                Text(CallPill.format(context.date.timeIntervalSince(call.startedAt)))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.green)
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
