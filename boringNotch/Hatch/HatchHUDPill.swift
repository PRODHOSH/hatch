//
//  HatchHUDPill.swift
//  Hatch
//
//  Volume and brightness beside the notch: icon and name on the left,
//  a slim level bar on the right. Same height as every other pill, a
//  little wider so the name fits.
//

import SwiftUI

struct HatchHUDPill: View {
    let type: SneakContentType
    let value: CGFloat
    let icon: String
    let notchWidth: CGFloat
    let height: CGFloat

    static let wing: CGFloat = 66
    static func width(notch: CGFloat) -> CGFloat { notch + 10 + 2 * (wing + 4) }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .symbolVariant(.fill)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 18)
                Text(name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .frame(width: Self.wing, alignment: .leading)
            .padding(.leading, 8)

            Color.clear.frame(width: notchWidth + 10)

            Group {
                if type == .mic {
                    Text(value.isZero ? "Muted" : "On")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(StatusStyle.secondary)
                } else {
                    LevelBar(value: value, muted: type == .volume && value.isZero)
                        .frame(width: Self.wing - 12)
                }
            }
            .frame(width: Self.wing, alignment: .trailing)
            .padding(.trailing, 4)
        }
        .frame(height: height, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(Int(value * 100)) percent")
    }

    private var name: String {
        switch type {
        case .volume: return "Sound"
        case .brightness: return "Display"
        case .backlight: return "Keyboard"
        case .mic: return "Mic"
        default: return ""
        }
    }

    private var symbol: String {
        switch type {
        case .volume:
            if !icon.isEmpty { return icon }
            if value.isZero { return "speaker.slash" }
            return value < 0.33 ? "speaker.wave.1" : value < 0.66 ? "speaker.wave.2" : "speaker.wave.3"
        case .brightness: return value < 0.5 ? "sun.min" : "sun.max"
        case .backlight: return value < 0.5 ? "light.min" : "light.max"
        case .mic: return value.isZero ? "mic.slash" : "mic"
        default: return "circle"
        }
    }
}

private struct LevelBar: View {
    let value: CGFloat
    let muted: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.2))
                Capsule().fill(Color.white.opacity(muted ? 0.35 : 1))
                    .frame(width: max(4, geo.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 4)
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: value)
    }
}
