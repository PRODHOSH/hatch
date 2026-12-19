//
//  StatsView.swift
//  Hatch
//
//  The Status tab: batteries, CPU and memory as three equal cards. Each
//  card has the same shape: a small header, one large number, one visual,
//  one quiet caption. Black surface, even margins, corners concentric with
//  the notch, system colors, numeric transitions, short motion that honours
//  Reduce Motion. Samples only while the tab is open.
//

import SwiftUI

enum StatusStyle {
    static let gap: CGFloat = 8
    static let radius: CGFloat = 18              // concentric with the open notch corners
    static let inset: CGFloat = 12
    static let card = Color.white.opacity(0.06)
    static let track = Color.white.opacity(0.1)
    static let dotOff = Color.white.opacity(0.08)
    static let secondary = Color.white.opacity(0.5)
    static let cpu = Color.indigo
    static let ram = Color.mint
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)
}

struct StatsView: View {
    @ObservedObject private var stats = StatsManager.shared

    var body: some View {
        HStack(spacing: StatusStyle.gap) {
            BatteriesCard()
            CPUCard(stats: stats)
            MemoryCard(stats: stats)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 2)
        .padding(.top, 2)
        .padding(.bottom, 4)
        .onAppear { StatsManager.shared.start() }
        .onDisappear { StatsManager.shared.stop() }
    }
}

// MARK: - Shared pieces

struct StatusCard<Content: View>: View {
    var index = 0
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(StatusStyle.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: StatusStyle.radius, style: .continuous).fill(StatusStyle.card))
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 6)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : StatusStyle.spring.delay(Double(index) * 0.04)) { shown = true }
            }
    }
}

struct StatusHeader: View {
    let symbol: String
    let title: String
    let tint: Color
    var trailing: String = ""

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 4)
            if !trailing.isEmpty {
                Text(trailing)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(StatusStyle.secondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct BigNumber: View {
    let value: Double   // 0...1

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: value))
                .animation(StatusStyle.spring, value: value)
            Text("%")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(StatusStyle.secondary)
        }
        .foregroundStyle(.white)
    }
}

private struct Caption: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(StatusStyle.secondary)
            .lineLimit(1)
    }
}

private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

private func gigabytes(_ bytes: Double) -> String {
    let gb = bytes / 1_073_741_824
    return gb >= 10 ? String(format: "%.0f", gb) : String(format: "%.1f", gb)
}

// MARK: - Batteries

private struct BatteriesCard: View {
    @ObservedObject private var battery = BatteryStatusViewModel.shared
    @State private var devices: [BluetoothBattery] = []
    @State private var refreshTask: Task<Void, Never>?

    /// The Mac plus whatever single device is connected that has a battery
    /// (wired EarPods have none, so they never show here).
    private var shown: [BluetoothBattery] { Array(devices.filter { $0.level != nil }.prefix(1)) }

    var body: some View {
        StatusCard(index: 0) {
            StatusHeader(symbol: "battery.100percent", title: "Batteries", tint: .green)
            Spacer(minLength: 6)
            HStack(spacing: 0) {
                StatusRing(symbol: "macbook", level: Int(battery.levelBattery.rounded()), charging: battery.isCharging)
                    .frame(maxWidth: .infinity)
                ForEach(shown) { d in
                    StatusRing(symbol: d.symbol, level: d.level, charging: false, stale: d.isStale)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            Spacer(minLength: 0)
        }
        .onAppear(perform: startRefresh)
        .onDisappear { refreshTask?.cancel(); refreshTask = nil }
    }

    /// Bluetooth levels change slowly: once on open, then once a minute while visible.
    private func startRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            while !Task.isCancelled {
                let found = await BluetoothBatteryReader.connectedDevices()
                if found != devices { withAnimation(StatusStyle.spring) { devices = found } }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
}

private struct StatusRing: View {
    let symbol: String
    let level: Int?
    let charging: Bool
    var stale = false

    @State private var fill: Double = 0
    private let size: CGFloat = 44
    private let line: CGFloat = 4.5

    private var tint: Color {
        guard let level else { return .gray }
        return charging || level > 20 ? .green : .red
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(StatusStyle.track, lineWidth: line)
                Circle()
                    .trim(from: 0, to: fill)
                    .stroke(tint.opacity(stale ? 0.45 : 1), style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(stale ? 0.5 : 1))
            }
            .frame(width: size, height: size)
            HStack(spacing: 2) {
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(level.map { "\($0)%" } ?? "–")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(stale ? 0.5 : 1))
                    .contentTransition(.numericText())
            }
            .animation(StatusStyle.spring, value: charging)
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.9).delay(0.05)) { fill = Double(level ?? 0) / 100 } }
        .onChange(of: level) { _, new in withAnimation(StatusStyle.spring) { fill = Double(new ?? 0) / 100 } }
    }
}

// MARK: - CPU

private struct CPUCard: View {
    @ObservedObject var stats: StatsManager

    var body: some View {
        StatusCard(index: 1) {
            StatusHeader(symbol: "cpu.fill", title: "CPU", tint: StatusStyle.cpu)
            BigNumber(value: stats.cpu)
                .padding(.top, 4)
            Spacer(minLength: 6)
            AreaHistory(values: stats.cpuHistory, tint: StatusStyle.cpu)
                .frame(height: 24)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                Caption(text: "Peak \(percent(stats.cpuPeak))")
                Spacer(minLength: 0)
                Caption(text: "Avg \(percent(stats.cpuAverage))")
            }
        }
    }
}

/// A soft area chart of the last samples, newest on the right, with a dot on the latest point.
private struct AreaHistory: View {
    let values: [Double]
    let tint: Color
    private let length = StatsManager.historyLength

    var body: some View {
        Canvas { context, size in
            let recent = Array(values.suffix(length))
            guard recent.count >= 2 else {
                var base = Path(); base.move(to: CGPoint(x: 0, y: size.height)); base.addLine(to: CGPoint(x: size.width, y: size.height))
                context.stroke(base, with: .color(StatusStyle.track), lineWidth: 1)
                return
            }
            // Faint full-width baseline so a short history still reads as a chart.
            var base = Path()
            base.move(to: CGPoint(x: 0, y: size.height - 0.5)); base.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
            context.stroke(base, with: .color(StatusStyle.track), lineWidth: 1)
            // Scale to at least 25% so a quiet Mac still draws a calm, visible line.
            let top = max(recent.max() ?? 0, 0.25)
            let width = size.width - 3   // room for the dot on the newest point
            let step = width / CGFloat(length - 1)
            let startX = width - step * CGFloat(recent.count - 1)
            let points = recent.enumerated().map { i, v in
                CGPoint(x: startX + CGFloat(i) * step, y: size.height - CGFloat(v / top) * (size.height - 3) - 1.5)
            }
            let line = smoothPath(points)
            var area = line
            area.addLine(to: CGPoint(x: points.last!.x, y: size.height))
            area.addLine(to: CGPoint(x: points.first!.x, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [tint.opacity(0.35), tint.opacity(0)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            let last = points.last!
            context.fill(Path(ellipseIn: CGRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)), with: .color(.white))
        }
        .animation(StatusStyle.spring, value: values)
    }

    /// Catmull-Rom style smoothing so the line flows instead of zig-zagging.
    private func smoothPath(_ p: [CGPoint]) -> Path {
        var path = Path()
        path.move(to: p[0])
        for i in 0..<(p.count - 1) {
            let p0 = i > 0 ? p[i - 1] : p[i]
            let p1 = p[i], p2 = p[i + 1]
            let p3 = i + 2 < p.count ? p[i + 2] : p2
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }
}

// MARK: - Memory

private struct MemoryCard: View {
    @ObservedObject var stats: StatsManager

    private var pressureNote: (String, Color)? {
        switch stats.pressure {
        case .normal: return nil
        case .elevated: return ("Elevated", .yellow)
        case .critical: return ("Critical", .red)
        }
    }

    var body: some View {
        StatusCard(index: 2) {
            StatusHeader(symbol: "memorychip.fill", title: "Memory", tint: StatusStyle.ram)
            BigNumber(value: stats.ram)
                .padding(.top, 4)
            Spacer(minLength: 6)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(StatusStyle.track)
                    Capsule()
                        .fill(pressureNote?.1 ?? StatusStyle.ram)
                        .frame(width: max(6, geo.size.width * min(max(stats.ram, 0), 1)))
                        .animation(StatusStyle.spring, value: stats.ram)
                }
            }
            .frame(height: 6)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Caption(text: "\(gigabytes(stats.ramUsed)) of \(gigabytes(stats.ramTotal)) GB")
                Spacer(minLength: 0)
                if let (note, color) = pressureNote {
                    HStack(spacing: 4) {
                        Circle().fill(color).frame(width: 6, height: 6)
                        Text(note).font(.system(size: 11, weight: .medium)).foregroundStyle(color)
                    }
                    .transition(.opacity)
                }
            }
        }
    }
}
