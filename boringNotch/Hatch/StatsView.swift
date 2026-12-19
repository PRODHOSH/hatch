//
//  StatsView.swift
//  Hatch
//
//  The Stats tab: CPU, GPU, RAM, disk, battery and network at a glance.
//

import SwiftUI

struct StatsView: View {
    @ObservedObject private var stats = StatsManager.shared
    @ObservedObject private var battery = BatteryStatusViewModel.shared

    private let columns = [GridItem(.flexible(), spacing: 22), GridItem(.flexible(), spacing: 22)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            StatTile(icon: "cpu", label: "CPU", fraction: stats.cpu, text: percent(stats.cpu), tint: .blue)
            StatTile(icon: "internaldrive", label: "Disk", fraction: stats.disk, text: percent(stats.disk), tint: .teal)
            StatTile(icon: "memorychip", label: "RAM", fraction: stats.ram, text: percent(stats.ram), tint: .orange)
            StatTile(icon: batteryIcon, label: "Battery", fraction: Double(battery.levelBattery) / 100,
                     text: "\(Int(battery.levelBattery))%", tint: battery.isCharging ? .green : .mint)
            StatTile(icon: "cube.transparent", label: "GPU", fraction: stats.gpu ?? 0,
                     text: stats.gpu.map(percent) ?? "--", tint: .purple)
            NetworkTile(down: stats.downBytesPerSec, up: stats.upBytesPerSec)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 6)
        .onAppear { StatsManager.shared.start() }
        .onDisappear { StatsManager.shared.stop() }
    }

    private var batteryIcon: String {
        battery.isCharging ? "battery.100percent.bolt" : "battery.75percent"
    }

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}

private struct StatTile: View {
    let icon: String
    let label: String
    let fraction: Double
    let text: String
    let tint: Color

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold)).frame(width: 16)
                Text(label).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(text).font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(tint)
            }
            .foregroundStyle(.white)
            ProgressBar(fraction: fraction, tint: tint)
        }
    }
}

private struct NetworkTile: View {
    let down: Double
    let up: Double

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "network").font(.system(size: 12, weight: .semibold)).frame(width: 16)
                Text("Network").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .foregroundStyle(.white)
            HStack {
                Label(rate(down), systemImage: "arrow.down").foregroundStyle(.cyan)
                Spacer()
                Label(rate(up), systemImage: "arrow.up").foregroundStyle(.pink)
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .labelStyle(.titleAndIcon)
        }
    }

    private func rate(_ bytesPerSec: Double) -> String {
        let kb = bytesPerSec / 1024
        if kb < 1000 { return String(format: "%.0f KB/s", kb) }
        return String(format: "%.1f MB/s", kb / 1024)
    }
}

private struct ProgressBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill(tint)
                    .frame(width: max(4, geo.size.width * min(max(fraction, 0), 1)))
                    .animation(.smooth(duration: 0.4), value: fraction)
            }
        }
        .frame(height: 4)
    }
}
