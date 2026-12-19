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
    @State private var loaded = false
    @State private var refreshTask: Task<Void, Never>?

    var body: some View {
        HStack(alignment: .top, spacing: 26) {
            BatteryTile(
                symbol: "laptopcomputer",
                name: "MacBook",
                level: Int(battery.levelBattery.rounded()),
                charging: battery.isCharging
            )
            ForEach(devices.prefix(5)) { device in
                BatteryTile(symbol: device.symbol, name: device.name, level: device.level ?? 0, charging: false, detail: sides(device))
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
            if loaded && devices.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "earbuds")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(.white.opacity(0.25))
                        .frame(width: 66, height: 66)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 2, dash: [4, 4])))
                    Text("Nothing connected")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.35))
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: startRefresh)
        .onDisappear {
            refreshTask?.cancel()
            refreshTask = nil
        }
    }

    private func sides(_ d: BluetoothBattery) -> String? {
        guard let l = d.left, let r = d.right else { return nil }
        var text = "L \(l)  R \(r)"
        if let c = d.caseLevel { text += "  Case \(c)" }
        return text
    }

    private func startRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            while !Task.isCancelled {
                let found = await BluetoothBatteryReader.connectedDevices().filter { $0.level != nil }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                    devices = found
                    loaded = true
                }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
}

private struct BatteryTile: View {
    let symbol: String
    let name: String
    let level: Int
    let charging: Bool
    var detail: String? = nil

    @State private var progress: Double = 0

    private var tint: Color {
        if charging { return .green }
        return level <= 20 ? .red : (level <= 40 ? .yellow : .green)
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(.white)
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(.green))
                        .offset(x: 24, y: -24)
                }
            }
            .frame(width: 66, height: 66)

            VStack(spacing: 1) {
                Text("\(level)%")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text(name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let detail {
                    Text(detail)
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .frame(width: 92)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.1)) { progress = Double(level) / 100 }
        }
        .onChange(of: level) { _, new in
            withAnimation(.easeOut(duration: 0.6)) { progress = Double(new) / 100 }
        }
    }
}
