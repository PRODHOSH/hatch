//
//  DeviceConnectCard.swift
//  Hatch
//
//  The "your earbuds are here" moment: the notch drops open into a card,
//  the earbuds spin in (your own clip from ~/.hatch/earbuds.mp4, or a 3D
//  model of black earbuds when there isn't one), and the battery
//  fills in. Like the AirPods sheet, for any Bluetooth audio device.
//  Earbuds that report each side separately get L / case / R readouts.
//

import SwiftUI

struct DeviceConnectCard: View {
    let device: BluetoothBattery?
    let fallbackName: String
    var wired = false
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    @State private var arrived = false
    @State private var ringProgress: Double = 0

    private var name: String { device?.name ?? fallbackName }
    private var level: Int? { device?.level }
    private var hasSides: Bool { device?.left != nil || device?.right != nil }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchHeight)

            HStack(spacing: 14) {
                model
                    .frame(width: 84, height: 72)

                VStack(alignment: .leading, spacing: 2) {
                    Text(wired ? "Plugged in" : "Connected")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    Text(name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if hasSides, let device {
                        SideLevels(device: device)
                            .padding(.top, 3)
                            .transition(.opacity)
                    }
                }
                .opacity(arrived ? 1 : 0)
                .offset(y: arrived ? 0 : 6)

                Spacer(minLength: 8)

                if let level {
                    BatteryRing(level: level, progress: ringProgress, lineWidth: 4.5, fontSize: 15)
                        .frame(width: 50, height: 50)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 22)
            .padding(.top, 2)
            .padding(.bottom, 14)
        }
        .frame(width: notchWidth + 250)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.35)) { arrived = true }
            withAnimation(.easeOut(duration: 0.9).delay(0.5)) {
                ringProgress = Double(level ?? 0) / 100
            }
        }
        .onChange(of: level) { _, newLevel in
            withAnimation(.easeOut(duration: 0.8)) { ringProgress = Double(newLevel ?? 0) / 100 }
        }
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.92, anchor: .top)),
            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
        ))
    }

    @ViewBuilder private var model: some View {
        if wired {
            Image(systemName: "earpods")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.white)
                .rotation3DEffect(.degrees(arrived ? 0 : -80), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .scaleEffect(arrived ? 1 : 0.6)
                .symbolEffect(.bounce, value: arrived)
        } else if let device, !device.looksLikeEarbuds {
            Image(systemName: device.symbol)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.white)
                .rotation3DEffect(.degrees(arrived ? 0 : -80), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .scaleEffect(arrived ? 1 : 0.6)
        } else if let video = ConnectVideo.url {
            ConnectVideoView(url: video)
                .frame(width: 66, height: 66)
                .scaleEffect(arrived ? 1 : 0.8)
        } else {
            EarbudsSceneView()
        }
    }
}

/// "L 85%  ▭ 91%  R 82%" — only for earbuds that report each side.
private struct SideLevels: View {
    let device: BluetoothBattery

    var body: some View {
        HStack(spacing: 10) {
            if let l = device.left { item(label: "L", value: l) }
            if let c = device.caseLevel { item(symbol: "earbuds.case.fill", value: c) }
            if let r = device.right { item(label: "R", value: r) }
        }
    }

    private func item(label: String? = nil, symbol: String? = nil, value: Int) -> some View {
        HStack(spacing: 3) {
            if let label {
                Text(label).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.5))
            }
            if let symbol {
                Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
            }
            Text("\(value)%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(value <= 20 ? .red : .white.opacity(0.9))
        }
    }
}

struct BatteryRing: View {
    let level: Int
    var progress: Double? = nil
    var lineWidth: CGFloat = 4
    var fontSize: CGFloat = 13

    private var tint: Color {
        level <= 20 ? .red : (level <= 40 ? .yellow : .green)
    }

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress ?? Double(level) / 100)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(level)")
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
    }
}

/// The connect moment, sized like every other closed-notch pill: your
/// earbuds video (or the right symbol) left of the camera, battery right.
struct DeviceConnectPill: View {
    let device: BluetoothBattery?
    var wired = false
    let notchWidth: CGFloat
    let height: CGFloat

    @State private var arrived = false

    private var level: Int? { device?.level }

    var body: some View {
        HStack(spacing: 0) {
            model
                .frame(width: height - 4, height: height - 4)
                .scaleEffect(arrived ? 1 : 0.5)
                .opacity(arrived ? 1 : 0)
                .frame(width: HatchActivityPill.wing, alignment: .leading)
                .padding(.leading, 6)

            Rectangle().fill(.black).frame(width: notchWidth + 10)

            Group {
                if wired {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.green)
                } else if let level {
                    HStack(spacing: 4) {
                        ZStack {
                            Circle().stroke(Color.white.opacity(0.15), lineWidth: 2.5)
                            Circle().trim(from: 0, to: arrived ? Double(level) / 100 : 0)
                                .stroke(level > 20 ? Color.green : Color.red, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 13, height: 13)
                        Text("\(level)%")
                            .font(.system(size: 11.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                    }
                    .transition(.opacity)
                }
            }
            .frame(width: HatchActivityPill.wing, alignment: .trailing)
            .padding(.trailing, 4)
            .opacity(arrived ? 1 : 0)
        }
        .frame(height: height, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wired ? "EarPods plugged in" : "\(device?.name ?? "Headphones") connected\(level.map { ", \($0) percent" } ?? "")")
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.75).delay(0.15)) { arrived = true } }
        .animation(.easeOut(duration: 0.8), value: level)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
    }

    @ViewBuilder private var model: some View {
        if wired {
            Image(systemName: "earpods").font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
        } else if let device, !device.looksLikeEarbuds {
            Image(systemName: device.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
        } else if let video = ConnectVideo.url {
            ConnectVideoView(url: video)
        } else {
            Image(systemName: "earbuds").font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
        }
    }
}
