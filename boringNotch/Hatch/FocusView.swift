//
//  FocusView.swift
//  Hatch
//
//  A Pomodoro timer in the notch. Pick Focus or Break, scrub the time tape
//  to any length from 1 minute to 8 hours, give the session a title if you
//  like, and start. While it runs the closed notch shows a small ring and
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

struct FocusView: View {
    @ObservedObject private var focus = FocusManager.shared

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ModePicker()
                TextField("What are you focusing on?", text: $focus.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
            }

            HStack(alignment: .center, spacing: 10) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(FocusManager.format(focus.remaining(at: context.date)))
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(focus.isPaused ? 0.5 : 1))
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.smooth(duration: 0.3), value: Int(focus.remaining(at: context.date)))
                }
                Spacer(minLength: 0)
                if focus.isActive {
                    CircleButton(symbol: "xmark", size: 34, fill: Color.white.opacity(0.1), foreground: .white) { focus.stop() }
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .help("End session")
                }
                CircleButton(symbol: focus.isRunning ? "pause.fill" : "play.fill", size: 46,
                             fill: focus.tint, foreground: .black) { focus.startOrPause() }
                    .help(focus.isRunning ? "Pause" : "Start")
            }
            .animation(StatusStyle.spring, value: focus.isActive)

            ZStack {
                if focus.isActive {
                    SessionProgress()
                        .transition(.opacity)
                } else {
                    TimeTape(minutes: $focus.minutes, tint: focus.tint)
                        .transition(.opacity)
                }
            }
            .frame(height: 30)
            .animation(StatusStyle.spring, value: focus.isActive)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 8)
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
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? .black : .white.opacity(0.7))
                        .padding(.horizontal, 12)
                        .frame(height: 26)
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
        .opacity(focus.isActive ? 0.5 : 1)
        .disabled(focus.isActive)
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
                .scaleEffect(hovering ? 1.05 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.smooth(duration: 0.2)) { hovering = h } }
    }
}

/// The running session as a capsule that fills up.
private struct SessionProgress: View {
    @ObservedObject private var focus = FocusManager.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let p = focus.progress(at: context.date)
            HStack(spacing: 10) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(StatusStyle.track)
                        Capsule().fill(focus.tint)
                            .frame(width: max(6, geo.size.width * p))
                            .animation(.linear(duration: 1), value: p)
                    }
                }
                .frame(height: 6)
                Text(focus.isPaused ? "Paused" : "Ends \(Date().addingTimeInterval(focus.remaining(at: context.date)).formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(StatusStyle.secondary)
                    .fixedSize()
            }
        }
    }
}

// MARK: - Time tape

/// A ruler of minutes you drag (or two-finger swipe) under a fixed marker.
/// Ticks every minute, longer every 5, labelled every 15. A light haptic
/// on each 5-minute step, like scrubbing a picker on iPhone.
private struct TimeTape: View {
    @Binding var minutes: Int
    let tint: Color

    private let range = 1...480
    private let spacing: CGFloat = 7   // points per minute

    var body: some View {
        ZStack {
            Canvas { context, size in
                let mid = size.width / 2
                let visible = Int(size.width / spacing / 2) + 2
                for m in max(0, minutes - visible)...min(range.upperBound, minutes + visible) {
                    let x = mid + CGFloat(m - minutes) * spacing
                    let major = m % 5 == 0
                    let h: CGFloat = m % 15 == 0 ? 12 : (major ? 8 : 4)
                    var tick = Path()
                    tick.move(to: CGPoint(x: x, y: 0))
                    tick.addLine(to: CGPoint(x: x, y: h))
                    context.stroke(tick, with: .color(.white.opacity(major ? 0.5 : 0.22)), lineWidth: 1)
                    if m % 15 == 0 && m > 0 {
                        let label = m % 60 == 0 ? "\(m / 60)h" : (m > 60 ? "\(m / 60)h\(m % 60)" : "\(m)")
                        context.draw(Text(label).font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.45)),
                                     at: CGPoint(x: x, y: h + 8))
                    }
                }
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                         .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))

            Capsule().fill(tint).frame(width: 2.5, height: 18)
                .frame(maxHeight: .infinity, alignment: .top)
                .offset(y: -3)

            TapeInput { delta in
                let new = min(range.upperBound, max(range.lowerBound, minutes + delta))
                guard new != minutes else { return }
                if new / 5 != minutes / 5 || new % 5 == 0 {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                minutes = new
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Length")
        .accessibilityValue("\(minutes) minutes")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: minutes = min(range.upperBound, minutes + 1)
            case .decrement: minutes = max(range.lowerBound, minutes - 1)
            @unknown default: break
            }
        }
    }
}

/// Turns drags and horizontal scrolls into whole-minute steps.
private struct TapeInput: NSViewRepresentable {
    let onStep: (Int) -> Void

    func makeNSView(context: Context) -> TapeInputView {
        let v = TapeInputView()
        v.onStep = onStep
        return v
    }

    func updateNSView(_ nsView: TapeInputView, context: Context) { nsView.onStep = onStep }

    final class TapeInputView: NSView {
        var onStep: ((Int) -> Void)?
        private var carry: CGFloat = 0
        private let spacing: CGFloat = 7

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDragged(with event: NSEvent) { feed(-event.deltaX) }

        override func scrollWheel(with event: NSEvent) {
            let d = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
            feed(event.hasPreciseScrollingDeltas ? -d : -d * spacing)
        }

        private func feed(_ points: CGFloat) {
            carry += points
            let steps = Int(carry / spacing)
            guard steps != 0 else { return }
            carry -= CGFloat(steps) * spacing
            onStep?(steps)
        }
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
