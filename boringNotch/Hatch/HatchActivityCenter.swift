//
//  HatchActivityCenter.swift
//  Hatch
//
//  Short-lived pills that grow out of the closed notch: earphones plugged in,
//  Claude Code needs you, and so on. One at a time, newest wins.
//

import SwiftUI

struct HatchActivity: Equatable {
    var id = UUID()
    var symbol: String
    var tint: Color
    var title: String
    var detail: String
}

@MainActor
final class HatchActivityCenter: ObservableObject {
    static let shared = HatchActivityCenter()

    @Published private(set) var current: HatchActivity?
    @Published private(set) var deviceCard: DeviceCardState?
    private var hideTask: Task<Void, Never>?
    private var cardTask: Task<Void, Never>?

    struct DeviceCardState: Equatable {
        var id = UUID()
        let name: String
        let device: BluetoothBattery?
        var wired = false
    }

    /// Fill in the battery once it's known, without replaying the entrance.
    func updateDeviceCard(device: BluetoothBattery) {
        guard let card = deviceCard else { return }
        withAnimation(.smooth(duration: 0.3)) {
            deviceCard = DeviceCardState(id: card.id, name: card.name, device: device, wired: card.wired)
        }
    }

    /// The bigger "connected" card that drops out of the notch.
    func showDeviceCard(name: String, device: BluetoothBattery?, wired: Bool = false, for duration: TimeInterval = 4) {
        cardTask?.cancel()
        let state = DeviceCardState(name: name, device: device, wired: wired)
        withAnimation(.spring(response: 0.48, dampingFraction: 0.8)) {
            current = nil
            deviceCard = state
        }
        cardTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.95)) {
                if self?.deviceCard?.id == state.id { self?.deviceCard = nil }
            }
        }
    }

    private init() {}

    func show(_ activity: HatchActivity, for duration: TimeInterval = 3) {
        hideTask?.cancel()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            current = activity
        }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.dismiss(id: activity.id)
        }
    }

    func dismiss(id: UUID? = nil) {
        guard id == nil || current?.id == id else { return }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.9)) {
            current = nil
        }
    }
}

/// Compact, the same length for everything: an icon left of the camera,
/// a short word (or a tick) on the right.
struct HatchActivityPill: View {
    let activity: HatchActivity
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: activity.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(activity.tint)
                .symbolEffect(.bounce, value: activity.id)
                .frame(width: HatchActivityPill.wing, alignment: .leading)
                .padding(.leading, 8)

            Rectangle()
                .fill(.black)
                .frame(width: notchWidth + 10)

            Group {
                if activity.detail.isEmpty {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                } else {
                    Text(activity.detail)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(activity.tint)
            .frame(width: HatchActivityPill.wing, alignment: .trailing)
            .padding(.trailing, 4)
        }
        .frame(height: height, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(activity.title) \(activity.detail)")
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
    }

    /// One wing width for every closed-notch pill, so they all match.
    static let wing: CGFloat = 46
}
