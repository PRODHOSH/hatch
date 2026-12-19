//
//  BatteriesView.swift
//  Hatch
//
//  The Batteries tab: this Mac and every connected Bluetooth device as a
//  row of rings. Bluetooth levels are read when the tab opens and once a
//  minute while it stays open; nothing runs when it's closed.
//

import SwiftUI

struct BatteriesView: View {
    @ObservedObject private var battery = BatteryStatusViewModel.shared
    @State private var devices: [BluetoothBattery] = []
    @State private var refreshTask: Task<Void, Never>?

    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            BatteryTile(
                symbol: "macbook",
                name: Host.current().localizedName?.contains("Air") == true ? "MacBook Air" : "MacBook Pro",
                level: Int(battery.levelBattery.rounded()),
                charging: battery.isCharging,
                index: 0
            )
            ForEach(Array(devices.prefix(4).enumerated()), id: \.element.id) { i, device in
                BatteryTile(
                    symbol: device.symbol,
                    name: device.name,
                    level: device.level,
                    charging: false,
                    caption: caption(for: device),
                    stale: device.isStale,
                    index: i + 1
                )
            }
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: startRefresh)
        .onDisappear {
            refreshTask?.cancel()
            refreshTask = nil
        }
    }

    private func caption(for d: BluetoothBattery) -> String? {
        if let reported = d.reportedAt {
            return "Last seen " + reported.formatted(.relative(presentation: .named, unitsStyle: .abbreviated))
        }
        if let l = d.left, let r = d.right {
            var text = "L \(l)  R \(r)"
            if let c = d.caseLevel { text += "  ◦ \(c)" }
            return text
        }
        return nil
    }

    private func startRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            while !Task.isCancelled {
                let found = await BluetoothBatteryReader.connectedDevices()
                if found.map(\.id) != devices.map(\.id) || found != devices {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { devices = found }
                }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
}

// MARK: - Tile

private struct BatteryTile: View {
    let symbol: String
    let name: String
    let level: Int?
    let charging: Bool
    var caption: String? = nil
    var stale: Bool = false
    let index: Int

    @State private var shown = false
    @State private var fill: Double = 0

    private let size: CGFloat = 74
    private let line: CGFloat = 8

    private var tint: Color {
        guard let level else { return .gray }
        if charging || level > 20 { return Color(red: 0.19, green: 0.82, blue: 0.35) }   // systemGreen (dark)
        return Color(red: 1.0, green: 0.27, blue: 0.23)                                  // systemRed (dark)
    }

    var body: some View {
        VStack(spacing: 9) {
            ring
            VStack(spacing: 2) {
                CountingPercent(value: shown ? Double(level ?? 0) : 0, known: level != nil)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(stale ? 0.6 : 1))
                Text(name)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let caption {
                    Text(caption)
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.38))
                        .lineLimit(1)
                }
            }
            .frame(width: 104)
        }
        .scaleEffect(shown ? 1 : 0.86)
        .opacity(shown ? 1 : 0)
        .blur(radius: shown ? 0 : 6)
        .onAppear {
            let delay = Double(index) * 0.06
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(delay)) { shown = true }
            withAnimation(.spring(response: 1.0, dampingFraction: 0.9).delay(delay + 0.08)) {
                fill = Double(level ?? 0) / 100
            }
        }
        .onChange(of: level) { _, new in
            withAnimation(.spring(response: 0.8, dampingFraction: 0.9)) { fill = Double(new ?? 0) / 100 }
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.11), lineWidth: line)
            Circle()
                .trim(from: 0, to: fill)
                .stroke(tint.opacity(stale ? 0.45 : 1), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.system(size: 27, weight: .medium))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(.white.opacity(stale ? 0.6 : 1))
            if charging {
                // The bolt sits in a black cut-out on the ring, lower right.
                Image(systemName: "bolt.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.04))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(.black))
                    .offset(x: size * 0.36, y: size * 0.36)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: charging)
    }
}

/// A percentage that counts up as it animates, the way Apple's battery widget does.
private struct CountingPercent: View, Animatable {
    var value: Double
    let known: Bool

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(known ? "\(Int(value.rounded()))%" : "–")
            .monospacedDigit()
    }
}
