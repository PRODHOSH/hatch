//
//  StatsView.swift
//  Hatch
//
//  The Stats tab: six compact cards for CPU, GPU, memory, disk and
//  network. Everything here samples only while the tab is on screen.
//

import SwiftUI

struct StatsView: View {
    @ObservedObject private var stats = StatsManager.shared

    private let grid = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: grid, spacing: 8) {
                StatCard(icon: "cpu", label: "CPU", value: percent(stats.cpu), fraction: stats.cpu, tint: Color(red: 0.36, green: 0.62, blue: 1.0))
                StatCard(icon: "cube.transparent", label: "GPU", value: stats.gpu.map(percent) ?? "–", fraction: stats.gpu ?? 0, tint: Color(red: 0.70, green: 0.52, blue: 1.0))
                StatCard(icon: "memorychip", label: "Memory", value: percent(stats.ram), fraction: stats.ram, tint: Color(red: 1.0, green: 0.62, blue: 0.30))
                StatCard(icon: "internaldrive", label: "Disk", value: percent(stats.disk), fraction: stats.disk, tint: Color(red: 0.35, green: 0.82, blue: 0.80))
                NetworkCard(label: "Download", icon: "arrow.down", bytesPerSec: stats.downBytesPerSec, tint: Color(red: 0.40, green: 0.80, blue: 1.0))
                NetworkCard(label: "Upload", icon: "arrow.up", bytesPerSec: stats.upBytesPerSec, tint: Color(red: 1.0, green: 0.45, blue: 0.62))
            }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .onAppear { StatsManager.shared.start() }
        .onDisappear { StatsManager.shared.stop() }
    }

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}

// MARK: - Cards

private struct CardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white.opacity(0.055))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5))
    }
}

private struct CardHeader: View {
    let icon: String
    let label: String
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            Spacer(minLength: 0)
        }
    }
}

private struct StatCard: View {
    let icon: String
    let label: String
    let value: String
    let fraction: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardHeader(icon: icon, label: label, tint: tint)
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .animation(.smooth(duration: 0.3), value: value)
            Bar(fraction: fraction, tint: tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(CardBackground())
    }
}

private struct NetworkCard: View {
    let label: String
    let icon: String
    let bytesPerSec: Double
    let tint: Color

    var body: some View {
        let (number, unit) = Self.format(bytesPerSec)
        VStack(alignment: .leading, spacing: 6) {
            CardHeader(icon: icon, label: label, tint: tint)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(number)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.smooth(duration: 0.3), value: number)
                Text(unit)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
            }
            // Measured against 10 MB/s so everyday traffic still moves the bar.
            Bar(fraction: min(bytesPerSec / (10 * 1024 * 1024), 1), tint: tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(CardBackground())
    }

    static func format(_ bps: Double) -> (String, String) {
        let kb = bps / 1024
        if kb < 1 { return ("0", "KB/s") }
        if kb < 1000 { return (String(format: "%.0f", kb), "KB/s") }
        return (String(format: "%.1f", kb / 1024), "MB/s")
    }
}

private struct Bar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10))
                Capsule().fill(tint)
                    .frame(width: max(3, geo.size.width * min(max(fraction, 0), 1)))
                    .animation(.smooth(duration: 0.45), value: fraction)
            }
        }
        .frame(height: 3)
    }
}
