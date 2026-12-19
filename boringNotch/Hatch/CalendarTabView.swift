//
//  CalendarTabView.swift
//  Hatch
//
//  The Calendar tab: the picked day's reminders and events on the left,
//  a month on the right. Click any date to see it. Today also lists
//  overdue reminders. Ticking a reminder fills it, strikes it through and saves a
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

    /// Show a reminder in the Reminders app; falls back to just opening the app.
    func open(_ id: String) {
        if let item = store.calendarItem(withIdentifier: id), let ext = item.calendarItemExternalIdentifier,
           let url = URL(string: "x-apple-reminderkit://REMCDReminder/\(ext)"), NSWorkspace.shared.open(url) {
            return
        }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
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
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()

    private var isToday: Bool { Calendar.current.isDateInToday(selected) }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                DayHeader(day: selected)
                DayList(items: items, overdue: isToday ? overdue : [], isToday: isToday)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 6) {
                MonthHeader(month: $month)
                MonthGrid(month: month, selected: $selected)
            }
            .frame(width: 178)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .onAppear {
            reminders.start()
            Task { await calendar.updateCurrentDate(selected) }
        }
        .onDisappear { reminders.stop() }
        .onChange(of: selected) { _, day in
            Task { await calendar.updateCurrentDate(day) }
            if let m = Calendar.current.dateInterval(of: .month, for: day)?.start, m != month {
                withAnimation(StatusStyle.spring) { month = m }
            }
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

// MARK: - Headers

/// "SUN 20  W51", weekday and week in red like Apple's calendar.
private struct DayHeader: View {
    let day: Date

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                .foregroundStyle(.red)
            Text(day.formatted(.dateTime.day()))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            Text("W\(Calendar.current.component(.weekOfYear, from: day))")
                .foregroundStyle(.red.opacity(0.7))
                .font(.system(size: 12, weight: .semibold))
        }
        .font(.system(size: 14, weight: .bold))
        .animation(StatusStyle.spring, value: day)
        .frame(height: 18)
    }
}

private struct MonthHeader: View {
    @Binding var month: Date

    var body: some View {
        HStack(spacing: 2) {
            Button {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                    NSWorkspace.shared.openApplication(at: url, configuration: .init())
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 20, height: 18)
                    .background(Circle().fill(Color.white.opacity(0.1)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New event in Calendar")

            Spacer(minLength: 0)
            arrow("chevron.left", by: -1)
            arrow("chevron.right", by: 1)
            Text(month.formatted(.dateTime.month(.abbreviated)).uppercased())
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.red)
                .frame(minWidth: 32, alignment: .trailing)
                .contentTransition(.opacity)
        }
        .frame(height: 18)
    }

    private func arrow(_ symbol: String, by step: Int) -> some View {
        Button {
            withAnimation(StatusStyle.spring) {
                month = Calendar.current.date(byAdding: .month, value: step, to: month) ?? month
            }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(StatusStyle.secondary)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Month grid

private struct MonthGrid: View {
    let month: Date
    @Binding var selected: Date

    private let cal = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    /// Leading blanks then the month's days, starting on the user's first weekday.
    private var cells: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let firstWeekday = cal.component(.weekday, from: month)
        let blanks = (firstWeekday - cal.firstWeekday + 7) % 7
        let days = range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: blanks) + days
    }

    private var weekdaySymbols: [String] {
        let s = cal.veryShortStandaloneWeekdaySymbols
        let start = cal.firstWeekday - 1
        return Array(s[start...] + s[..<start])
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 1) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(StatusStyle.secondary)
                    .frame(height: 14)
            }
            ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                if let day {
                    DayDot(day: day, isSelected: cal.isDate(day, inSameDayAs: selected)) {
                        withAnimation(StatusStyle.spring) { selected = cal.startOfDay(for: day) }
                    }
                } else {
                    Color.clear.frame(height: 18)
                }
            }
        }
        .id(month)
        .transition(.opacity)
    }
}

private struct DayDot: View {
    let day: Date
    let isSelected: Bool
    let action: () -> Void

    private var isToday: Bool { Calendar.current.isDateInToday(day) }
    private var isWeekend: Bool { Calendar.current.isDateInWeekend(day) }

    var body: some View {
        Button(action: action) {
            Text(day.formatted(.dateTime.day()))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isToday ? .white : (isWeekend ? .white.opacity(0.45) : .white))
                .frame(width: 19, height: 19)
                .background {
                    if isToday {
                        Circle().fill(Color.red)
                    } else if isSelected {
                        Circle().fill(Color.white.opacity(0.16))
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .overlay {
                    if isToday && isSelected { Circle().strokeBorder(.white.opacity(0.9), lineWidth: 1.2) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 18)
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
                VStack(alignment: .leading, spacing: 4) {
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
                .padding(.bottom, 10)
            }
            // Fade the last row out instead of cutting it off.
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.86),
                                         .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .animation(StatusStyle.spring, value: items.map(\.id))
            .animation(StatusStyle.spring, value: overdue.map(\.id))
        }
    }
}

private let rowRadius: CGFloat = 8

/// A tinted block with a colour bar: title over "15:00 – 15:45".
private struct EventLine: View {
    let event: EventModel

    private var tint: Color { Color(nsColor: event.calendar.color) }
    private var ended: Bool { event.eventStatus == .ended }

    var body: some View {
        HStack(spacing: 7) {
            Capsule().fill(tint).frame(width: 3)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text(timeText)
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .opacity(0.85)
            }
            .foregroundStyle(Color(nsColor: event.calendar.color.blended(withFraction: 0.25, of: .white) ?? event.calendar.color))
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .padding(.leading, 5)
        .padding(.trailing, 8)
        .background(RoundedRectangle(cornerRadius: rowRadius, style: .continuous).fill(tint.opacity(0.16)))
        .opacity(ended ? 0.5 : 1)
        .contentShape(RoundedRectangle(cornerRadius: rowRadius, style: .continuous))
        .onTapGesture { openInCalendar() }
        .help("Open in Calendar")
    }

    private func openInCalendar() {
        if let url = URL(string: "ical://ekevent/\(event.id)?method=show&options=more"), NSWorkspace.shared.open(url) { return }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
    }

    private var timeText: String {
        if event.isAllDay { return "All day" }
        let start = event.start.formatted(date: .omitted, time: .shortened)
        let end = event.end.formatted(date: .omitted, time: .shortened)
        return "\(start) – \(end)"
    }
}

/// A reminder on the picked day, ticked through CalendarManager.
private struct ReminderLine: View {
    let event: EventModel
    @State private var done = false
    @State private var pending: Task<Void, Never>?

    private var completed: Bool { if case .reminder(let c) = event.type { return c } else { return false } }
    private var hasTime: Bool { !Calendar.current.dateComponents([.hour, .minute], from: event.start).isMidnight }

    var body: some View {
        ReminderRowShell(
            title: event.title,
            color: Color(nsColor: event.calendar.color),
            on: done || completed,
            trailing: hasTime ? event.start.formatted(date: .omitted, time: .shortened) : nil,
            trailingRed: hasTime && event.start < Date() && !(done || completed),
            open: { RemindersManager.shared.open(event.id) },
            action: toggle
        )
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
        ReminderRowShell(
            title: item.title,
            color: item.color,
            on: done,
            trailing: item.due?.formatted(.relative(presentation: .named)),
            trailingRed: !done,
            flagged: item.flagged,
            open: { RemindersManager.shared.open(item.id) }
        ) {
            done.toggle()
            pending?.cancel()
            guard done else { return }
            pending = Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.1))
                guard !Task.isCancelled else { return }
                RemindersManager.shared.complete(item)
            }
        }
    }
}

/// A reminder row. Click it to unfold the full title and an
/// "Open in Reminders" link; click again to fold it.
private struct ReminderRowShell: View {
    let title: String
    let color: Color
    let on: Bool
    let trailing: String?
    var trailingRed = false
    var flagged = false
    let open: () -> Void
    let action: () -> Void

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: expanded ? .top : .center, spacing: 7) {
                CheckCircle(on: on, color: color, action: action)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(on ? 0.4 : 1))
                    .strikethrough(on, color: .white.opacity(0.4))
                    .lineLimit(expanded ? 4 : 1)
                    .fixedSize(horizontal: false, vertical: expanded)
                if flagged {
                    Image(systemName: "flag.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange)
                }
                Spacer(minLength: 6)
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(trailingRed ? Color.red : StatusStyle.secondary)
                        .lineLimit(1)
                }
            }
            if expanded {
                Button(action: open) {
                    HStack(spacing: 3) {
                        Text("Open in Reminders")
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(color)
                    .padding(.leading, 22)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 7)
        .background(RoundedRectangle(cornerRadius: rowRadius, style: .continuous).fill(Color.white.opacity(expanded ? 0.1 : 0.07)))
        .contentShape(RoundedRectangle(cornerRadius: rowRadius, style: .continuous))
        .onTapGesture { withAnimation(StatusStyle.spring) { expanded.toggle() } }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: on)
    }
}

private struct CheckCircle: View {
    let on: Bool
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(on ? color : color.opacity(0.9), lineWidth: 1.5)
                if on {
                    Circle().fill(color).padding(3)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .frame(width: 15, height: 15)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Mark as not done" : "Mark as done")
    }
}

private extension DateComponents {
    var isMidnight: Bool { (hour ?? 0) == 0 && (minute ?? 0) == 0 }
}
