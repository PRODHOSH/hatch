//
//  FocusView.swift
//  Hatch
//
//  A Pomodoro timer in the notch. Pick Focus or Break and tap a length;
//  it starts straight away. While it runs the closed notch shows a small ring and
//  the countdown. When it ends you hear a chime and it flips to the other
//  mode, ready to start. The timer is just an end date and one sleep, so it
//  costs nothing while you work.
//

import AppKit
import Defaults
import SwiftUI

extension Defaults.Keys {
    static let focusMinutes = Key<Int>("hatchFocusMinutes", default: 25)
    static let breakMinutes = Key<Int>("hatchBreakMinutes", default: 5)
}

@MainActor
final class FocusManager: ObservableObject {
    static let shared = FocusManager()

    enum Mode: String, CaseIterable { case focus = "Focus", rest = "Break" }

    @Published var mode: Mode = .focus
    @Published var title = ""
    @Published private(set) var endDate: Date?
    @Published private(set) var pausedRemaining: TimeInterval?
    @Published private(set) var sessionLength: TimeInterval = 0
    @Published var minutes: Int = Defaults[.focusMinutes] {
        didSet { if mode == .focus { Defaults[.focusMinutes] = minutes } else { Defaults[.breakMinutes] = minutes } }
    }

    private var finishTask: Task<Void, Never>?

    var isRunning: Bool { endDate != nil }
    var isPaused: Bool { pausedRemaining != nil }
    var isActive: Bool { isRunning || isPaused }
    var tint: Color { mode == .focus ? .orange : .green }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        if let endDate { return max(0, endDate.timeIntervalSince(date)) }
        return TimeInterval(minutes * 60)
    }

    func progress(at date: Date = Date()) -> Double {
        guard isActive, sessionLength > 0 else { return 0 }
        return 1 - remaining(at: date) / sessionLength
    }

    func setMode(_ new: Mode) {
        guard !isActive, new != mode else { return }
        mode = new
        minutes = new == .focus ? Defaults[.focusMinutes] : Defaults[.breakMinutes]
    }

    func startOrPause() {
        if isRunning { pause() } else if isPaused { resume() } else { start() }
    }

    private func start() {
        sessionLength = TimeInterval(minutes * 60)
        schedule(remaining: sessionLength)
    }

    private func pause() {
        pausedRemaining = remaining()
        endDate = nil
        finishTask?.cancel()
    }

    private func resume() {
        guard let left = pausedRemaining else { return }
        pausedRemaining = nil
        schedule(remaining: left)
    }

    func stop() {
        finishTask?.cancel()
        withAnimation(StatusStyle.spring) {
            endDate = nil
            pausedRemaining = nil
            sessionLength = 0
        }
    }

    private func schedule(remaining: TimeInterval) {
        let end = Date().addingTimeInterval(remaining)
        withAnimation(StatusStyle.spring) { endDate = end }
        finishTask?.cancel()
        finishTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        let finished = mode
        stop()
        NSSound(named: "Glass")?.play()
        HatchActivityCenter.shared.show(
            HatchActivity(symbol: finished == .focus ? "checkmark.circle.fill" : "cup.and.saucer.fill",
                          tint: finished == .focus ? .orange : .green,
                          title: finished == .focus ? "Focus done" : "Break over",
                          detail: finished == .focus ? "Take a break" : "Back to it"),
            for: 4
        )
        setMode(finished == .focus ? .rest : .focus)
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Tab

/// One tap on a length starts it. While it runs: a ring with the countdown
/// in the middle, pause and stop beside it.
struct FocusView: View {
    @ObservedObject private var focus = FocusManager.shared
    private let presets = [5, 15, 25, 45, 60]

    var body: some View {
        ZStack {
            if focus.isActive {
                running
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            } else {
                idle
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(StatusStyle.spring, value: focus.isActive)
    }

    private var idle: some View {
        VStack(spacing: 14) {
            ModePicker()
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { m in
                    PresetChip(minutes: m, tint: focus.tint) {
                        focus.minutes = m
                        focus.startOrPause()
                    }
                }
            }
        }
    }

    private var running: some View {
        HStack(spacing: 22) {
            CircleButton(symbol: "xmark", size: 34, fill: Color.white.opacity(0.1), foreground: .white) { focus.stop() }
                .help("End")
            TimelineView(.periodic(from: .now, by: 1)) { context in
                ZStack {
                    Circle().stroke(focus.tint.opacity(0.2), lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: focus.progress(at: context.date))
                        .stroke(focus.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: focus.progress(at: context.date))
                    VStack(spacing: 1) {
                        Text(FocusManager.format(focus.remaining(at: context.date)))
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(focus.isPaused ? 0.5 : 1))
                            .contentTransition(.numericText(countsDown: true))
                            .animation(.smooth(duration: 0.3), value: Int(focus.remaining(at: context.date)))
                        Text(focus.isPaused ? "Paused" : focus.mode.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(focus.isPaused ? StatusStyle.secondary : focus.tint)
                    }
                }
                .frame(width: 104, height: 104)
            }
            CircleButton(symbol: focus.isRunning ? "pause.fill" : "play.fill", size: 34,
                         fill: focus.tint, foreground: .black) { focus.startOrPause() }
                .help(focus.isRunning ? "Pause" : "Resume")
        }
    }
}

private struct PresetChip: View {
    let minutes: Int
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(minutes == 60 ? "1" : "\(minutes)")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(minutes == 60 ? "hr" : "min")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(hovering ? .black.opacity(0.6) : StatusStyle.secondary)
            }
            .foregroundStyle(hovering ? .black : .white)
            .frame(width: 58, height: 50)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(hovering ? tint : Color.white.opacity(0.07)))
            .scaleEffect(hovering ? 1.04 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.smooth(duration: 0.18)) { hovering = h } }
        .accessibilityLabel("Start \(minutes) minutes")
    }
}

private struct ModePicker: View {
    @ObservedObject private var focus = FocusManager.shared
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(FocusManager.Mode.allCases, id: \.self) { mode in
                let on = focus.mode == mode
                Button {
                    withAnimation(StatusStyle.spring) { focus.setMode(mode) }
                } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(on ? .black : .white.opacity(0.7))
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background {
                            if on {
                                Capsule().fill(focus.tint)
                                    .matchedGeometryEffect(id: "mode", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.white.opacity(0.07)))
    }
}

private struct CircleButton: View {
    let symbol: String
    let size: CGFloat
    let fill: Color
    let foreground: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(foreground)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .background(Circle().fill(fill))
                .scaleEffect(hovering ? 1.06 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.smooth(duration: 0.2)) { hovering = h } }
    }
}

// MARK: - Closed notch

/// A small ring on the left, the countdown on the right.
struct FocusPill: View {
    @ObservedObject private var focus = FocusManager.shared
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 0) {
                ZStack {
                    Circle().stroke(focus.tint.opacity(0.25), lineWidth: 2.5)
                    Circle().trim(from: 0, to: focus.progress(at: context.date))
                        .stroke(focus.tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 14, height: 14)
                .frame(width: HatchActivityPill.wing, alignment: .leading)
                .padding(.leading, 8)

                Rectangle().fill(.black).frame(width: notchWidth + 10)

                Text(FocusManager.format(focus.remaining(at: context.date)))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(focus.isPaused ? StatusStyle.secondary : focus.tint)
                    .contentTransition(.numericText(countsDown: true))
                    .frame(width: HatchActivityPill.wing, alignment: .trailing)
                    .padding(.trailing, 4)
            }
        }
        .frame(height: height, alignment: .center)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
    }
}
