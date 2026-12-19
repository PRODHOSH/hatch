//
//  StatsView.swift
//  Hatch
//
//  The Stats tab: a CPU card with a rolling dot-matrix history and a
//  memory card with used / available dot bars. Samples only while open.
//

import SwiftUI

private enum StatsPalette {
    static let cpu = Color(red: 0.48, green: 0.47, blue: 0.98)
    static let ram = Color(red: 0.38, green: 0.88, blue: 0.70)
    static let dotOff = Color.white.opacity(0.075)
    static let card = Color.white.opacity(0.06)
    static let label = Color.white.opacity(0.55)
}

struct StatsView: View {
    @ObservedObject private var stats = StatsManager.shared

    var body: some View {
        HStack(spacing: 10) {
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

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(StatsPalette.card))
            .scaleEffect(shown ? 1 : 0.96)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { shown = true } }
    }
}

private struct CardHeader: View {
    let symbol: String
    let title: String
    let tint: Color
    let status: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Spacer(minLength: 4)
            Text(status)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(StatsPalette.label)
                .contentTransition(.opacity)
                .animation(.smooth, value: status)
        }
    }
}

private struct BigPercent: View {
    let value: Double

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: value))
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: value)
            Text("%")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(StatsPalette.label)
        }
        .foregroundStyle(.white)
    }
}

private struct KeyValue: View {
    let key: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text(key).foregroundStyle(StatsPalette.label)
            Text(value)
                .foregroundStyle(.white.opacity(0.9))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .font(.system(size: 11, weight: .semibold))
    }
}

private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

private func gigabytes(_ bytes: Double) -> String {
    let gb = bytes / 1_073_741_824
    return gb >= 10 ? String(format: "%.0f GB", gb) : String(format: "%.1f GB", gb)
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
        Card {
            CardHeader(symbol: "cpu.fill", title: "CPU", tint: StatsPalette.cpu, status: status)
            HStack(alignment: .center) {
                BigPercent(value: stats.cpu)
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    KeyValue(key: "Idle", value: percent(1 - stats.cpu))
                    KeyValue(key: "Low", value: percent(stats.cpuLow))
                }
            }
            .padding(.top, 2)
            Spacer(minLength: 4)
            DotHistory(values: stats.cpuHistory, tint: StatsPalette.cpu)
                .frame(height: 40)
            Spacer(minLength: 6)
            HStack {
                KeyValue(key: "Peak", value: percent(stats.cpuPeak))
                Spacer()
                KeyValue(key: "Avg", value: percent(stats.cpuAverage))
            }
        }
    }
}

/// One column per sample, newest on the right in white, filled from the bottom.
private struct DotHistory: View {
    let values: [Double]
    let tint: Color
    private let columns = StatsManager.historyLength
    private let rows = 6

    var body: some View {
        Canvas { context, size in
            let gap: CGFloat = 2.5
            let w = (size.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
            let h = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            // Right-align the history so it scrolls in from the right.
            let padded = Array(repeating: -1.0, count: max(0, columns - values.count)) + values.suffix(columns)
            for (c, value) in padded.enumerated() {
                let lit = value < 0 ? 0 : max(value > 0.005 ? 1 : 0, Int((value * Double(rows)).rounded(.up)))
                let isNewest = c == columns - 1 && value >= 0
                for r in 0..<rows {
                    let rect = CGRect(x: CGFloat(c) * (w + gap),
                                      y: size.height - CGFloat(r + 1) * h - CGFloat(r) * gap,
                                      width: w, height: h)
                    let on = r < lit
                    let color: Color = on ? (isNewest ? .white : tint) : StatsPalette.dotOff
                    context.fill(Path(roundedRect: rect, cornerRadius: min(w, h) * 0.35), with: .color(color))
                }
            }
        }
    }
}

// MARK: - Memory

private struct MemoryCard: View {
    @ObservedObject var stats: StatsManager

    var body: some View {
        Card {
            CardHeader(symbol: "memorychip.fill", title: "RAM", tint: StatsPalette.ram,
                       status: "\(stats.pressure.rawValue) pressure")
            HStack(alignment: .lastTextBaseline) {
                BigPercent(value: stats.ram)
                Spacer(minLength: 6)
                KeyValue(key: "Total", value: gigabytes(stats.ramTotal))
            }
            Spacer(minLength: 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Used").foregroundStyle(StatsPalette.label)
                    Spacer()
                    Text(gigabytes(stats.ramUsed)).foregroundStyle(.white.opacity(0.9)).monospacedDigit()
                }
                .font(.system(size: 11, weight: .semibold))
                DotBar(fraction: stats.ram, tint: StatsPalette.ram)
                HStack {
                    Text("Available").foregroundStyle(StatsPalette.label)
                    Spacer()
                    Text(gigabytes(stats.ramTotal - stats.ramUsed)).foregroundStyle(.white.opacity(0.9)).monospacedDigit()
                }
                .font(.system(size: 11, weight: .semibold))
                .padding(.top, 1)
                DotBar(fraction: 1 - stats.ram, tint: StatsPalette.ram)
            }
            Spacer(minLength: 6)
            HStack {
                KeyValue(key: "Peak", value: percent(stats.ramPeak))
                Spacer()
                Text("Unified")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(StatsPalette.label)
            }
        }
    }
}

/// A row of pill segments; lit ones animate in one after another.
private struct DotBar: View {
    let fraction: Double
    let tint: Color
    private let count = 24

    var body: some View {
        let lit = Int((min(max(fraction, 0), 1) * Double(count)).rounded())
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(i < lit ? tint : StatsPalette.dotOff)
                    .animation(.smooth(duration: 0.3).delay(Double(i) * 0.012), value: lit)
            }
        }
        .frame(height: 7)
    }
}
