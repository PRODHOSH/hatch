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
    private var hideTask: Task<Void, Never>?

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
