//
//  StatsView.swift
//  Hatch
//
//  The Status tab: batteries, CPU and memory as three equal cards.
//  Follows the HIG for Live Activities: black surface, even margins,
//  corners concentric with the notch, medium-or-heavier type, system
//  colors, numeric transitions, short motion that honours Reduce Motion.
//  Samples only while the tab is open.
//

import SwiftUI

enum StatusStyle {
    static let gap: CGFloat = 8
    static let radius: CGFloat = 18              // concentric with the open notch corners
    static let inset: CGFloat = 12
    static let card = Color.white.opacity(0.07)
    static let dotOff = Color.white.opacity(0.08)
    static let secondary = Color.white.opacity(0.55)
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
        .padding(.horizontal, 12)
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
                .foregroundStyle(tint)
            Spacer(minLength: 4)
            Text(trailing)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(StatusStyle.secondary)
                .lineLimit(1)
                .contentTransition(.opacity)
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

private struct Pair: View {
    let key: String
    let value: String

    var body: some View {
        HStack(spacing: 3) {
            Text(key).foregroundStyle(StatusStyle.secondary)
            Text(value).foregroundStyle(.white.opacity(0.92)).monospacedDigit()
        }
        .font(.system(size: 10.5, weight: .semibold))
    }
}

private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

private func gigabytes(_ bytes: Double) -> String {
    let gb = bytes / 1_073_741_824
    return gb >= 10 ? String(format: "%.0f GB", gb) : String(format: "%.1f GB", gb)
}

// MARK: - Batteries

private struct BatteriesCard: View {
    @ObservedObject private var battery = BatteryStatusViewModel.shared
    @State private var devices: [BluetoothBattery] = []
    @State private var refreshTask: Task<Void, Never>?

    var body: some View {
        StatusCard(index: 0) {
            StatusHeader(symbol: "battery.100percent", title: "Batteries", tint: .green,
                         trailing: battery.isCharging ? "Charging" : "")
            Spacer(minLength: 6)
            HStack(alignment: .top, spacing: 0) {
                StatusRing(symbol: "macbook", label: "Mac",
                            level: Int(battery.levelBattery.rounded()), charging: battery.isCharging)
                    .frame(maxWidth: .infinity)
                ForEach(devices.prefix(2)) { d in
                    StatusRing(symbol: d.symbol, label: shortName(d), level: d.level, charging: false, stale: d.isStale)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                }
            }
            Spacer(minLength: 0)
        }
        .onAppear(perform: startRefresh)
        .onDisappear { refreshTask?.cancel(); refreshTask = nil }
    }

    /// Short labels, the way Apple's Batteries widget names things.
    private func shortName(_ d: BluetoothBattery) -> String {
        switch d.symbol {
        case "airpodsmax", "airpodspro", "airpods": return "AirPods"
        case "earbuds": return "Buds"
        case "headphones": return "Headphones"
        case "magicmouse.fill": return "Mouse"
        case "keyboard.fill": return "Keyboard"
        case "rectangle.and.hand.point.up.left.fill": return "Trackpad"
        case "gamecontroller.fill": return "Controller"
        default: return d.name.count > 9 ? String(d.name.prefix(8)) + "…" : d.name
        }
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
    let label: String
    let level: Int?
    let charging: Bool
    var stale = false

    @State private var fill: Double = 0
    private let size: CGFloat = 44
    private let line: CGFloat = 5

    private var tint: Color {
        guard let level else { return .gray }
        return charging || level > 20 ? .green : .red
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.12), lineWidth: line)
                Circle()
                    .trim(from: 0, to: fill)
                    .stroke(tint.opacity(stale ? 0.45 : 1), style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(stale ? 0.55 : 1))
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.yellow)
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(.black))
                        .offset(x: size * 0.36, y: size * 0.36)
                }
            }
            .frame(width: size, height: size)
            Text(level.map { "\($0)%" } ?? "–")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(stale ? 0.55 : 1))
                .contentTransition(.numericText())
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(StatusStyle.secondary)
                .lineLimit(1)
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.9).delay(0.05)) { fill = Double(level ?? 0) / 100 } }
        .onChange(of: level) { _, new in withAnimation(StatusStyle.spring) { fill = Double(new ?? 0) / 100 } }
    }
}

// MARK: - CPU

private struct CPUCard: View {
    @ObservedObject var stats: StatsManager

    private var status: String {
        switch stats.cpu {
        case ..<0.5: return "Normal"
        case ..<0.8: return "Busy"
        default: return "Heavy"
        }
    }

    var body: some View {
        StatusCard(index: 1) {
            StatusHeader(symbol: "cpu.fill", title: "CPU", tint: StatusStyle.cpu, trailing: status)
            HStack(alignment: .lastTextBaseline) {
                BigNumber(value: stats.cpu)
                Spacer(minLength: 4)
                Pair(key: "Idle", value: percent(1 - stats.cpu))
            }
            Spacer(minLength: 4)
            DotHistory(values: stats.cpuHistory, tint: StatusStyle.cpu)
                .frame(height: 30)
            Spacer(minLength: 6)
            HStack {
                Pair(key: "Peak", value: percent(stats.cpuPeak))
                Spacer()
                Pair(key: "Avg", value: percent(stats.cpuAverage))
            }
        }
    }
}

/// One column per sample, newest on the right in white, filled from the bottom.
private struct DotHistory: View {
    let values: [Double]
    let tint: Color
    private let columns = 18
    private let rows = 5

    var body: some View {
        Canvas { context, size in
            let gap: CGFloat = 2.5
            let w = (size.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
            let h = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            let recent = Array(values.suffix(columns))
            let padded = Array(repeating: -1.0, count: columns - recent.count) + recent
            for (c, value) in padded.enumerated() {
                let lit = value < 0 ? 0 : max(value > 0.005 ? 1 : 0, Int((value * Double(rows)).rounded(.up)))
                let newest = c == columns - 1 && value >= 0
                for r in 0..<rows {
                    let rect = CGRect(x: CGFloat(c) * (w + gap),
                                      y: size.height - CGFloat(r + 1) * h - CGFloat(r) * gap,
                                      width: w, height: h)
                    let color: Color = r < lit ? (newest ? .white : tint) : StatusStyle.dotOff
                    context.fill(Path(roundedRect: rect, cornerRadius: min(w, h) * 0.32), with: .color(color))
                }
            }
        }
    }
}

// MARK: - Memory

private struct MemoryCard: View {
    @ObservedObject var stats: StatsManager

    var body: some View {
        StatusCard(index: 2) {
            StatusHeader(symbol: "memorychip.fill", title: "Memory", tint: StatusStyle.ram,
                         trailing: "\(stats.pressure.rawValue) pressure")
            HStack(alignment: .lastTextBaseline) {
                BigNumber(value: stats.ram)
                Spacer(minLength: 4)
                Pair(key: "of", value: gigabytes(stats.ramTotal))
            }
            Spacer(minLength: 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Used").foregroundStyle(StatusStyle.secondary)
                    Spacer()
                    Text(gigabytes(stats.ramUsed)).foregroundStyle(.white.opacity(0.92)).monospacedDigit()
                }
                DotBar(fraction: stats.ram, tint: StatusStyle.ram)
                HStack {
                    Text("Free").foregroundStyle(StatusStyle.secondary)
                    Spacer()
                    Text(gigabytes(stats.ramTotal - stats.ramUsed)).foregroundStyle(.white.opacity(0.92)).monospacedDigit()
                }
                .padding(.top, 2)
                DotBar(fraction: 1 - stats.ram, tint: StatusStyle.ram.opacity(0.55))
            }
            .font(.system(size: 10.5, weight: .semibold))
            Spacer(minLength: 6)
            HStack {
                Pair(key: "Peak", value: percent(stats.ramPeak))
                Spacer()
                Text("Unified").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(StatusStyle.secondary)
            }
        }
    }
}

/// A row of small rounded segments; the lit ones follow the value smoothly.
private struct DotBar: View {
    let fraction: Double
    let tint: Color
    private let count = 16

    var body: some View {
        let lit = Int((min(max(fraction, 0), 1) * Double(count)).rounded())
        HStack(spacing: 2.5) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(i < lit ? tint : StatusStyle.dotOff)
            }
        }
        .frame(height: 6)
        .animation(StatusStyle.spring, value: lit)
    }
}
