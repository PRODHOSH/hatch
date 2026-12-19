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
    @Published private(set) var call: CallState?

    func startCall(_ state: CallState) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { call = state }
    }

    /// Hide the live pill and say how long it lasted.
    func endCall() {
        guard let ended = call else { return }
        let length = CallPill.format(Date().timeIntervalSince(ended.startedAt))
        withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { call = nil }
        show(HatchActivity(symbol: "phone.down.fill", tint: .red, title: "Call ended", detail: length), for: 3)
    }
    private var hideTask: Task<Void, Never>?
    private var cardTask: Task<Void, Never>?

    struct DeviceCardState: Equatable {
        var id = UUID()
        let name: String
        let device: BluetoothBattery?
    }

    /// Fill in the battery once it's known, without replaying the entrance.
    func updateDeviceCard(device: BluetoothBattery) {
        guard let card = deviceCard else { return }
        withAnimation(.smooth(duration: 0.3)) {
            deviceCard = DeviceCardState(id: card.id, name: card.name, device: device)
        }
    }

    /// The bigger "connected" card that drops out of the notch.
    func showDeviceCard(name: String, device: BluetoothBattery?, for duration: TimeInterval = 4) {
        cardTask?.cancel()
        let state = DeviceCardState(name: name, device: device)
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

/// Left wing: icon and title. Middle: the real notch. Right wing: detail.
struct HatchActivityPill: View {
    let activity: HatchActivity
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: activity.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(activity.tint)
                    .symbolEffect(.bounce, value: activity.id)
                Text(activity.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(width: HatchActivityPill.wing, alignment: .leading)
            .padding(.leading, 4)

            Rectangle()
                .fill(.black)
                .frame(width: notchWidth + 10)

            Text(activity.detail)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(activity.tint)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: HatchActivityPill.wing, alignment: .trailing)
                .padding(.trailing, 4)
        }
        .frame(height: height, alignment: .center)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
    }

    static let wing: CGFloat = 118
}
