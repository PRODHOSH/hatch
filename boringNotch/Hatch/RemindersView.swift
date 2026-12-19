//
//  RemindersView.swift
//  Hatch
//
//  The Reminders tab: what's due today and anything overdue, the same set
//  Apple's "Today" list shows. Tick one off and it fills, strikes through
//  and slides away a beat later, like in Reminders. Changes sync through
//  EventKit, so they reach your iPhone too. Only reads while the tab is open.
//

import EventKit
import SwiftUI

struct TodayReminder: Identifiable, Equatable {
    let id: String
    let title: String
    let due: Date?
    let hasTime: Bool
    let color: Color
    let flagged: Bool
}

@MainActor
final class RemindersManager: ObservableObject {
    static let shared = RemindersManager()

    @Published private(set) var items: [TodayReminder] = []
    @Published private(set) var access: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .reminder)
    @Published private(set) var loaded = false

    private let store = EKEventStore()
    private var observer: NSObjectProtocol?
    private var visible = 0

    var hasAccess: Bool { access == .fullAccess }

    func start() {
        visible += 1
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
        reload()
    }

    func stop() {
        visible = max(0, visible - 1)
        guard visible == 0, let observer else { return }
        NotificationCenter.default.removeObserver(observer)
        self.observer = nil
    }

    func requestAccess() async {
        _ = try? await store.requestFullAccessToReminders()
        access = EKEventStore.authorizationStatus(for: .reminder)
        reload()
    }

    func reload() {
        access = EKEventStore.authorizationStatus(for: .reminder)
        guard hasAccess else { loaded = true; return }
        let endOfToday = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: endOfToday, calendars: nil)
        store.fetchReminders(matching: predicate) { [weak self] reminders in
            let mapped: [TodayReminder] = (reminders ?? []).compactMap { r in
                guard let id = r.calendarItemIdentifier as String?, let title = r.title, !title.isEmpty else { return nil }
                let comps = r.dueDateComponents
                return TodayReminder(
                    id: id,
                    title: title,
                    due: comps.flatMap { Calendar.current.date(from: $0) },
                    hasTime: comps?.hour != nil,
                    color: Color(cgColor: r.calendar?.cgColor ?? CGColor(red: 0, green: 0.57, blue: 1, alpha: 1)),
                    flagged: r.priority == 1
                )
            }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
            Task { @MainActor in
                guard let self else { return }
                if mapped != self.items { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { self.items = mapped } }
                self.loaded = true
            }
        }
    }

    func complete(_ item: TodayReminder) {
        guard let reminder = store.calendarItem(withIdentifier: item.id) as? EKReminder else { return }
        reminder.isCompleted = true
        try? store.save(reminder, commit: true)
    }

    func uncomplete(_ item: TodayReminder) {
        guard let reminder = store.calendarItem(withIdentifier: item.id) as? EKReminder else { return }
        reminder.isCompleted = false
        try? store.save(reminder, commit: true)
    }

    func isOverdue(_ item: TodayReminder) -> Bool {
        guard let due = item.due else { return false }
        return item.hasTime ? due < Date() : due < Calendar.current.startOfDay(for: Date())
    }
}

struct RemindersView: View {
    @ObservedObject private var manager = RemindersManager.shared

    var body: some View {
        HStack(spacing: StatusStyle.gap) {
            summary.frame(width: 150)
            content
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 4)
        .onAppear { manager.start() }
        .onDisappear { manager.stop() }
    }

    private var overdueCount: Int { manager.items.filter(manager.isOverdue).count }

    private var summary: some View {
        StatusCard(index: 0) {
            HStack(alignment: .top) {
                Image(systemName: "calendar")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.blue))
                Spacer()
                Text("\(manager.items.count)")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(manager.items.count)))
                    .animation(StatusStyle.spring, value: manager.items.count)
            }
            Spacer(minLength: 6)
            Text("Today")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(overdueCount > 0 ? Color.red : StatusStyle.secondary)
                .contentTransition(.opacity)
                .padding(.top, 1)
        }
    }

    private var subtitle: String {
        if !manager.hasAccess { return "Needs access" }
        if overdueCount > 0 { return "\(overdueCount) overdue" }
        return Date().formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    @ViewBuilder private var content: some View {
        StatusCard(index: 1) {
            if !manager.hasAccess {
                VStack(spacing: 8) {
                    Text("Hatch can show what's due today from Reminders.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(StatusStyle.secondary)
                        .multilineTextAlignment(.center)
                    Button("Allow Access") { Task { await manager.requestAccess() } }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if manager.loaded && manager.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.green)
                        .symbolEffect(.bounce, value: manager.items.isEmpty)
                    Text("All done for today")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                              alignment: .leading, spacing: 9) {
                        ForEach(manager.items) { item in
                            ReminderRow(item: item, overdue: manager.isOverdue(item))
                                .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .move(edge: .leading))))
                        }
                    }
                }
            }
        }
    }
}

private struct ReminderRow: View {
    let item: TodayReminder
    let overdue: Bool
    @ObservedObject private var manager = RemindersManager.shared
    @State private var done = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: toggle) {
                ZStack {
                    Circle()
                        .strokeBorder(done ? item.color : Color.white.opacity(0.35), lineWidth: 1.5)
                    if done {
                        Circle().fill(item.color).padding(3.5)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .frame(width: 17, height: 17)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Mark as not done" : "Mark as done")

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(done ? 0.4 : 1))
                        .strikethrough(done, color: .white.opacity(0.4))
                        .lineLimit(1)
                    if item.flagged {
                        Image(systemName: "flag.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange)
                    }
                }
                if let due = item.due, item.hasTime || overdue {
                    Text(dueText(due))
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(overdue && !done ? Color.red : StatusStyle.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: done)
    }

    private func dueText(_ due: Date) -> String {
        if Calendar.current.isDateInToday(due) { return due.formatted(date: .omitted, time: .shortened) }
        return due.formatted(.relative(presentation: .named))
    }

    /// Fill and strike now, save after a beat so a mis-click can be undone, like Reminders.
    private func toggle() {
        done.toggle()
        pending?.cancel()
        guard done else { return }
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.1))
            guard !Task.isCancelled else { return }
            manager.complete(item)
        }
    }
}
