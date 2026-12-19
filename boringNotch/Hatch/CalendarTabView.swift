//
//  CalendarTabView.swift
//  Hatch
//
//  The Calendar tab: a week strip on top, and below it everything on the
//  picked day, events and reminders together. Today also lists overdue
//  reminders. Ticking a reminder fills it, strikes it through and saves a
//  beat later (so a mis-click can be undone), synced through EventKit.
//  Only reads while the tab is open.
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

struct HatchCalendarView: View {
    @ObservedObject private var calendar = CalendarManager.shared
    @ObservedObject private var reminders = RemindersManager.shared
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var weekOffset = 0

    private var isToday: Bool { Calendar.current.isDateInToday(selected) }

    var body: some View {
        VStack(spacing: 8) {
            WeekStrip(selected: $selected, weekOffset: $weekOffset)
            StatusCard(index: 0) {
                DayList(items: items, overdue: isToday ? overdue : [], isToday: isToday)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 4)
        .onAppear {
            reminders.start()
            Task { await calendar.updateCurrentDate(selected) }
        }
        .onDisappear { reminders.stop() }
        .onChange(of: selected) { _, day in
            Task { await calendar.updateCurrentDate(day) }
        }
    }

    /// The day's events and reminders: all-day first, then by time.
    private var items: [EventModel] {
        EventListView.filteredEvents(events: calendar.events)
            .sorted { a, b in
                if a.isAllDay != b.isAllDay { return a.isAllDay }
                return a.start < b.start
            }
    }

    /// Reminders from earlier days still not done.
    private var overdue: [TodayReminder] {
        let start = Calendar.current.startOfDay(for: Date())
        return reminders.items.filter { ($0.due ?? .distantFuture) < start }
    }
}

// MARK: - Week strip

private struct WeekStrip: View {
    @Binding var selected: Date
    @Binding var weekOffset: Int

    private var days: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekStart = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let start = cal.date(byAdding: .day, value: weekOffset * 7, to: weekStart) ?? weekStart
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        HStack(spacing: 2) {
            arrow("chevron.left") { weekOffset -= 1 }
            ForEach(days, id: \.self) { day in
                DayCell(day: day, isSelected: Calendar.current.isDate(day, inSameDayAs: selected)) {
                    withAnimation(StatusStyle.spring) { selected = day }
                }
                .frame(maxWidth: .infinity)
            }
            arrow("chevron.right") { weekOffset += 1 }
        }
        .animation(StatusStyle.spring, value: weekOffset)
    }

    private func arrow(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(StatusStyle.secondary)
                .frame(width: 18, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct DayCell: View {
    let day: Date
    let isSelected: Bool
    let action: () -> Void

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isToday ? Color.red : StatusStyle.secondary)
                Text(day.formatted(.dateTime.day()))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? (isToday ? .white : .black) : (isToday ? Color.red : .white))
                    .frame(width: 24, height: 24)
                    .background {
                        if isSelected {
                            Circle().fill(isToday ? Color.red : Color.white)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
    }
}

// MARK: - Day list

private struct DayList: View {
    let items: [EventModel]
    let overdue: [TodayReminder]
    let isToday: Bool

    var body: some View {
        if items.isEmpty && overdue.isEmpty {
            VStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.green)
                Text(isToday ? "Nothing left today" : "Nothing planned")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(overdue) { r in
                        OverdueRow(item: r)
                            .transition(.opacity.combined(with: .move(edge: .leading)))
                    }
                    ForEach(items) { e in
                        if e.type.isReminder {
                            ReminderLine(event: e)
                                .transition(.opacity.combined(with: .move(edge: .leading)))
                        } else {
                            EventLine(event: e)
                                .transition(.opacity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .animation(StatusStyle.spring, value: items.map(\.id))
            .animation(StatusStyle.spring, value: overdue.map(\.id))
        }
    }
}

private struct EventLine: View {
    let event: EventModel

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(Color(nsColor: event.calendar.color))
                .frame(width: 3, height: 16)
            Text(event.title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(event.eventStatus == .ended ? 0.45 : 1))
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(timeText)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(StatusStyle.secondary)
        }
        .padding(.leading, 6)
    }

    private var timeText: String {
        if event.isAllDay { return "All day" }
        return event.start.formatted(date: .omitted, time: .shortened)
    }
}

/// A reminder on the picked day, ticked through CalendarManager.
private struct ReminderLine: View {
    let event: EventModel
    @State private var done = false
    @State private var pending: Task<Void, Never>?

    private var completed: Bool { if case .reminder(let c) = event.type { return c } else { return false } }

    var body: some View {
        HStack(spacing: 8) {
            CheckCircle(on: done || completed, color: Color(nsColor: event.calendar.color), action: toggle)
            Text(event.title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(done || completed ? 0.4 : 1))
                .strikethrough(done || completed, color: .white.opacity(0.4))
                .lineLimit(1)
            Spacer(minLength: 6)
            if !Calendar.current.dateComponents([.hour, .minute], from: event.start).isMidnight {
                Text(event.start.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(event.start < Date() && !(done || completed) ? Color.red : StatusStyle.secondary)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: done)
    }

    private func toggle() {
        let target = !(done || completed)
        done = target
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(target ? 1.1 : 0))
            guard !Task.isCancelled else { return }
            await CalendarManager.shared.setReminderCompleted(reminderID: event.id, completed: target)
        }
    }
}

/// An overdue reminder from an earlier day, shown on today only.
private struct OverdueRow: View {
    let item: TodayReminder
    @State private var done = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 8) {
            CheckCircle(on: done, color: item.color) {
                done.toggle()
                pending?.cancel()
                guard done else { return }
                pending = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.1))
                    guard !Task.isCancelled else { return }
                    RemindersManager.shared.complete(item)
                }
            }
            Text(item.title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(done ? 0.4 : 1))
                .strikethrough(done, color: .white.opacity(0.4))
                .lineLimit(1)
            if item.flagged {
                Image(systemName: "flag.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange)
            }
            Spacer(minLength: 6)
            if let due = item.due {
                Text(due.formatted(.relative(presentation: .named)))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(done ? StatusStyle.secondary : Color.red)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: done)
    }
}

private struct CheckCircle: View {
    let on: Bool
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(on ? color : Color.white.opacity(0.35), lineWidth: 1.5)
                if on {
                    Circle().fill(color).padding(3.5)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .frame(width: 16, height: 16)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Mark as not done" : "Mark as done")
    }
}

private extension DateComponents {
    var isMidnight: Bool { (hour ?? 0) == 0 && (minute ?? 0) == 0 }
}
