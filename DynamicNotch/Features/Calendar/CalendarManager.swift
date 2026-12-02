// CalendarManager.swift
// DynamicNotch / Features / Calendar
//
// Apple-grade calendar event coordinator backed by EventKit.
// Automatically tracks upcoming meetings, detects video conference URLs,
// manages granular notification lead times, and integrates seamlessly
// into DynamicNotch Live Activities and transient Alert HUDs.

import Foundation
import EventKit
import SwiftUI
import Combine
import AppKit

@MainActor
final class CalendarManager: ObservableObject, ObserverLifecycleManaging {

    static let shared = CalendarManager()

    // MARK: - Published State

    @Published private(set) var hasAccess: Bool = false
    @Published private(set) var authorizationStatus: EKAuthorizationStatus = .notDetermined
    @Published private(set) var todayEvents: [CalendarEventItem] = []
    @Published private(set) var todayReminders: [CalendarEventItem] = []
    @Published private(set) var activeOrNextEvent: CalendarEventItem? = nil
    @Published private(set) var isMeetingActiveOrImminent: Bool = false

    var todayScheduleCount: Int {
        todayEvents.count + todayReminders.count
    }

    var todayScheduleItems: [CalendarEventItem] {
        (todayEvents + todayReminders).sorted { $0.startDate < $1.startDate }
    }

    func nextItem(after item: CalendarEventItem) -> CalendarEventItem? {
        guard !item.isPlaceholder else { return nil }
        let all = todayScheduleItems
        guard all.count > 1 else { return nil }
        if let idx = all.firstIndex(where: { $0.id == item.id }) {
            return all[(idx + 1) % all.count]
        }
        return all.first(where: { $0.id != item.id && $0.startDate > item.startDate })
            ?? all.first(where: { $0.id != item.id })
    }

    private var hasRemindersAccess: Bool {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        if #available(macOS 14.0, *) {
            return status == .fullAccess
        } else {
            return status == .authorized
        }
    }

    /// Callback invoked when an upcoming event enters the alert lead-time window
    var onEventAlertTriggered: ((CalendarEventItem) -> Void)?

    // MARK: - Private Properties

    nonisolated(unsafe) private let eventStore = EKEventStore()
    private let eventStoreQueue = DispatchQueue(
        label: "com.nutreon.dynamicnotch.calendar.eventstore",
        qos: .userInitiated
    )
    private var cancellables = Set<AnyCancellable>()
    private var nextTransitionWorkItem: DispatchWorkItem?
    private var alertedEventExpirations: [String: Date] = [:]
    private let maxAlertedEventEntries = 200
    private var fetchGeneration: UInt64 = 0
    private var lastObservedEnabled: Bool = true
    private var lastObservedLeadMinutes: Int = 10
    private var isLifecycleStarted: Bool = true
    private var isLifecyclePaused: Bool = false
    private var suppressStoreChangedUntil: Date = .distantPast

    // MARK: - Preferences

    var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "showCalendarEvents") as? Bool ?? true
    }

    /// Alert lead time in minutes (default: 10 minutes)
    var alertLeadTimeMinutes: Int {
        let val = UserDefaults.standard.integer(forKey: "calendarAlertLeadTimeMinutes")
        return val > 0 ? val : 10
    }

    /// Whether to show Live Activity on notch wings when meeting is imminent (<= 15m) or active
    var showLiveActivityForImminentMeetings: Bool {
        UserDefaults.standard.object(forKey: "calendarShowLiveActivity") as? Bool ?? true
    }

    // MARK: - Initialization

    private init() {
        lastObservedEnabled = isEnabled
        lastObservedLeadMinutes = alertLeadTimeMinutes
        checkAuthorizationStatus()
        setupNotificationObservers()
        updateActiveAndUpcomingState()
    }

    func start() {
        guard !isLifecycleStarted else { return }
        isLifecycleStarted = true
        if cancellables.isEmpty {
            setupNotificationObservers()
        }
        if !isLifecyclePaused {
            checkAuthorizationStatus(fetchOnAccess: true)
            updateActiveAndUpcomingState()
        }
    }

    func stop() {
        guard isLifecycleStarted else { return }
        isLifecycleStarted = false
        fetchGeneration &+= 1
        nextTransitionWorkItem?.cancel()
        nextTransitionWorkItem = nil
        cancellables.removeAll()
        if activeOrNextEvent != nil {
            activeOrNextEvent = nil
        }
        if isMeetingActiveOrImminent {
            isMeetingActiveOrImminent = false
        }
    }

    func setPaused(_ paused: Bool) {
        guard isLifecyclePaused != paused else { return }
        isLifecyclePaused = paused
        if paused {
            nextTransitionWorkItem?.cancel()
            nextTransitionWorkItem = nil
        } else if isLifecycleStarted {
            fetchEvents()
            updateActiveAndUpcomingState()
        }
    }

    // MARK: - Permissions & Setup

    func checkAuthorizationStatus(fetchOnAccess: Bool = true) {
        let newStatus = EKEventStore.authorizationStatus(for: .event)
        let newHasAccess: Bool
        if #available(macOS 14.0, *) {
            newHasAccess = (newStatus == .fullAccess)
        } else {
            newHasAccess = (newStatus == .authorized)
        }

        if authorizationStatus != newStatus {
            authorizationStatus = newStatus
        }
        if hasAccess != newHasAccess {
            hasAccess = newHasAccess
        }

        if fetchOnAccess && (hasAccess || hasRemindersAccess) {
            fetchEvents()
        }
    }

    func requestAccess(completion: ((Bool) -> Void)? = nil) {
        if #available(macOS 14.0, *) {
            eventStore.requestFullAccessToEvents { [weak self] granted, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.checkAuthorizationStatus(fetchOnAccess: false)
                    self.fetchEvents {
                        completion?(granted)
                    }
                }
            }
        } else {
            eventStore.requestAccess(to: .event) { [weak self] granted, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.checkAuthorizationStatus(fetchOnAccess: false)
                    self.fetchEvents {
                        completion?(granted)
                    }
                }
            }
        }
    }

    private func setupNotificationObservers() {
        guard cancellables.isEmpty else { return }
        // Observe system calendar & reminder store changes (new, deleted, moved), debounced across iCloud bursts
        NotificationCenter.default.publisher(for: .EKEventStoreChanged, object: nil)
            .debounce(for: .milliseconds(350), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                guard Date() >= self.suppressStoreChangedUntil else { return }
                self.fetchEvents(resetStore: true)
            }
            .store(in: &cancellables)

        // Observe system time changes (significant time change, wake from sleep)
        NotificationCenter.default.publisher(for: NSNotification.Name.NSSystemClockDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.fetchEvents()
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isLifecycleStarted && !self.isLifecyclePaused else { return }
                self.fetchEvents()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isLifecycleStarted else { return }
                let currentEnabled = self.isEnabled
                let currentLead = self.alertLeadTimeMinutes
                if currentEnabled != self.lastObservedEnabled || currentLead != self.lastObservedLeadMinutes {
                    self.lastObservedEnabled = currentEnabled
                    self.lastObservedLeadMinutes = currentLead
                    if !self.isLifecyclePaused {
                        self.updateActiveAndUpcomingState()
                    }
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Event Fetching & Parsing

    func fetchEvents(resetStore: Bool = false, completion: (() -> Void)? = nil) {
        guard isLifecycleStarted else {
            completion?()
            return
        }
        let canFetchEvents = hasAccess
        let canFetchReminders = hasRemindersAccess

        guard canFetchEvents || canFetchReminders else {
            if !todayEvents.isEmpty {
                todayEvents = []
            }
            if !todayReminders.isEmpty {
                todayReminders = []
            }
            updateActiveAndUpcomingState()
            completion?()
            return
        }

        if resetStore {
            suppressStoreChangedUntil = Date().addingTimeInterval(0.8)
        }

        let calendar = Calendar.current
        let now = Date()
        let startOfDay = calendar.startOfDay(for: now)
        guard let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            completion?()
            return
        }
        let endOfToday = endOfDay.addingTimeInterval(-1)

        fetchGeneration &+= 1
        let generation = fetchGeneration

        eventStoreQueue.async { [weak self] in
            guard let self else {
                Task { @MainActor in completion?() }
                return
            }

            if resetStore {
                self.eventStore.reset()
            }

            let parsedEvents: [CalendarEventItem]
            if canFetchEvents {
                // Look back 30 minutes to catch meetings that just started
                let searchStart = now.addingTimeInterval(-1800)
                let predicate = self.eventStore.predicateForEvents(withStart: searchStart, end: endOfDay, calendars: nil)
                let rawEvents = self.eventStore.events(matching: predicate)

                parsedEvents = rawEvents
                    .filter { !$0.isAllDay || $0.startDate >= startOfDay }
                    .filter { $0.endDate > now.addingTimeInterval(-60) } // Has not ended more than 1 min ago
                    .map { ekEvent in
                        let color: Color
                        if let cgColor = ekEvent.calendar.cgColor {
                            color = Color(cgColor: cgColor)
                        } else {
                            color = Color(red: 0.22, green: 0.60, blue: 1.0)
                        }

                        return CalendarEventItem(
                            id: ekEvent.eventIdentifier ?? UUID().uuidString,
                            itemKind: .event,
                            title: ekEvent.title ?? "İsimsiz Etkinlik",
                            startDate: ekEvent.startDate,
                            endDate: ekEvent.endDate,
                            isAllDay: ekEvent.isAllDay,
                            location: ekEvent.location,
                            notes: ekEvent.notes,
                            originalURL: ekEvent.url,
                            calendarTitle: ekEvent.calendar.title,
                            calendarColor: color
                        )
                    }
                    .sorted { $0.startDate < $1.startDate }
            } else {
                parsedEvents = []
            }

            let finalize: ([CalendarEventItem]) -> Void = { [weak self] parsedReminders in
                Task { @MainActor [weak self] in
                    guard let self else {
                        completion?()
                        return
                    }
                    if self.fetchGeneration == generation {
                        if self.todayEvents != parsedEvents {
                            self.todayEvents = parsedEvents
                        }
                        if self.todayReminders != parsedReminders {
                            self.todayReminders = parsedReminders
                        }
                        self.pruneExpiredAlertedKeys(now: Date())
                        self.updateActiveAndUpcomingState()
                    }
                    completion?()
                }
            }

            guard canFetchReminders else {
                finalize([])
                return
            }

            let reminderPredicate = self.eventStore.predicateForIncompleteReminders(
                withDueDateStarting: nil,
                ending: endOfToday,
                calendars: nil
            )
            self.eventStore.fetchReminders(matching: reminderPredicate) { rawReminders in
                let parsedReminders: [CalendarEventItem] = (rawReminders ?? [])
                    .filter { !$0.isCompleted }
                    .compactMap { ekReminder -> CalendarEventItem? in
                        guard let dueComps = ekReminder.dueDateComponents,
                              let dueDate = calendar.date(from: dueComps),
                              dueDate < endOfDay else {
                            return nil
                        }
                        let hasExplicitTime = (dueComps.hour != nil)
                        let effectiveEnd = hasExplicitTime ? dueDate.addingTimeInterval(1800) : endOfDay

                        let color: Color
                        if let cgColor = ekReminder.calendar?.cgColor {
                            color = Color(cgColor: cgColor)
                        } else {
                            color = Color(red: 1.0, green: 0.58, blue: 0.0)
                        }

                        return CalendarEventItem(
                            id: ekReminder.calendarItemIdentifier,
                            itemKind: .reminder,
                            title: ekReminder.title ?? "İsimsiz Anımsatıcı",
                            startDate: dueDate,
                            endDate: effectiveEnd,
                            isAllDay: !hasExplicitTime,
                            location: nil,
                            notes: ekReminder.notes,
                            originalURL: ekReminder.url,
                            calendarTitle: ekReminder.calendar?.title ?? "Anımsatıcılar",
                            calendarColor: color
                        )
                    }
                    .sorted { $0.startDate < $1.startDate }

                finalize(parsedReminders)
            }
        }
    }

    // MARK: - Active & Upcoming State Computation

    private func pruneExpiredAlertedKeys(now: Date) {
        alertedEventExpirations = alertedEventExpirations.filter { $0.value >= now }
        if alertedEventExpirations.count > maxAlertedEventEntries {
            let newestEntries = alertedEventExpirations
                .sorted { $0.value > $1.value }
                .prefix(maxAlertedEventEntries)
            alertedEventExpirations = Dictionary(uniqueKeysWithValues: newestEntries.map { ($0.key, $0.value) })
        }
    }

    private func updateActiveAndUpcomingState() {
        let now = Date()
        pruneExpiredAlertedKeys(now: now)
        defer { scheduleNextStateTransitionTimer(now: now) }

        guard isLifecycleStarted && isEnabled else {
            if self.activeOrNextEvent != nil {
                self.activeOrNextEvent = nil
            }
            if self.isMeetingActiveOrImminent {
                self.isMeetingActiveOrImminent = false
            }
            return
        }

        // 1. Check for currently happening meeting
        if let current = todayEvents.first(where: { $0.isHappeningNow }) {
            if self.activeOrNextEvent != current {
                self.activeOrNextEvent = current
            }
            if !self.isMeetingActiveOrImminent {
                self.isMeetingActiveOrImminent = true
            }
            return
        }

        // 2. Otherwise find the closest upcoming event
        let upcoming = todayEvents.filter { $0.startDate > now }
        if let next = upcoming.first {
            if self.activeOrNextEvent != next {
                self.activeOrNextEvent = next
            }

            // Imminent if within 15 minutes
            let timeUntil = next.timeUntilStart
            let imminent = (timeUntil <= 15 * 60)
            if self.isMeetingActiveOrImminent != imminent {
                self.isMeetingActiveOrImminent = imminent
            }

            // Check if alert should be triggered
            checkAlertTrigger(for: next)
        } else {
            if self.activeOrNextEvent != nil {
                self.activeOrNextEvent = nil
            }
            if self.isMeetingActiveOrImminent {
                self.isMeetingActiveOrImminent = false
            }
        }
    }

    private func scheduleNextStateTransitionTimer(now: Date) {
        nextTransitionWorkItem?.cancel()
        nextTransitionWorkItem = nil

        guard isLifecycleStarted && !isLifecyclePaused && isEnabled && (hasAccess || hasRemindersAccess) else { return }

        var candidates: [Date] = []
        if let current = todayEvents.first(where: { $0.isHappeningNow }) {
            candidates.append(current.endDate)
        }
        if let next = todayEvents.first(where: { $0.startDate > now }) {
            candidates.append(next.startDate.addingTimeInterval(-15 * 60))
            candidates.append(next.startDate.addingTimeInterval(-TimeInterval(alertLeadTimeMinutes * 60)))
            candidates.append(next.startDate)
            candidates.append(next.endDate)
        }

        let startOfTomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))?
            .addingTimeInterval(2.0)

        let nextEventBoundary = candidates.filter { $0 > now }.min()

        if let nextEventBoundary,
           startOfTomorrow == nil || nextEventBoundary < startOfTomorrow! {
            let delay = max(1.0, nextEventBoundary.timeIntervalSince(now))
            let item = DispatchWorkItem { [weak self] in
                self?.updateActiveAndUpcomingState()
            }
            nextTransitionWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        } else if let rollover = startOfTomorrow, rollover > now {
            let delay = max(1.0, rollover.timeIntervalSince(now))
            let item = DispatchWorkItem { [weak self] in
                self?.fetchEvents()
            }
            nextTransitionWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func checkAlertTrigger(for event: CalendarEventItem) {
        let leadSeconds = Double(alertLeadTimeMinutes * 60)
        let timeUntil = event.timeUntilStart
        let eventKey = "\(event.id)_\(alertLeadTimeMinutes)"

        // If event starts within the lead time (and hasn't started yet, and not already alerted)
        if timeUntil > 0 && timeUntil <= leadSeconds && alertedEventExpirations[eventKey] == nil {
            alertedEventExpirations[eventKey] = event.endDate
            if alertedEventExpirations.count > maxAlertedEventEntries {
                pruneExpiredAlertedKeys(now: Date())
            }
            onEventAlertTriggered?(event)
        }
    }

    // MARK: - User Actions

    func openMeeting(for item: CalendarEventItem) {
        if let meetingURL = item.conferenceURL {
            NSWorkspace.shared.open(meetingURL)
        } else if let originalURL = item.originalURL {
            NSWorkspace.shared.open(originalURL)
        } else {
            openInCalendar(for: item)
        }
    }

    func openInCalendar(for item: CalendarEventItem? = nil) {
        // Direct Activation of macOS Calendar (Takvim)
        if let calendarAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: calendarAppURL, configuration: config, completionHandler: nil)
        } else {
            let fallbackURL = URL(fileURLWithPath: "/System/Applications/Calendar.app")
            NSWorkspace.shared.open(fallbackURL)
        }
    }

    func openInReminders() {
        if let remindersAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: remindersAppURL, configuration: config, completionHandler: nil)
        } else {
            let fallbackURL = URL(fileURLWithPath: "/System/Applications/Reminders.app")
            NSWorkspace.shared.open(fallbackURL)
        }
    }

    func completeReminder(id: String) {
        if let idx = todayReminders.firstIndex(where: { $0.id == id }) {
            todayReminders.remove(at: idx)
        }
        eventStoreQueue.async { [weak self] in
            guard let self else { return }
            if let reminder = self.eventStore.calendarItem(withIdentifier: id) as? EKReminder {
                reminder.isCompleted = true
                reminder.completionDate = Date()
                try? self.eventStore.save(reminder, commit: true)
            }
            Task { @MainActor [weak self] in
                self?.fetchEvents()
            }
        }
    }

    func openCalendarPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Simulation Bench

    func simulateUpcomingMeeting(minutesUntilStart: Int = 10) -> CalendarEventItem {
        let start = Date().addingTimeInterval(Double(minutesUntilStart * 60))
        let end = start.addingTimeInterval(45 * 60)
        let item = CalendarEventItem(
            id: "sim-meeting-\(UUID().uuidString)",
            title: "Q4 Tasarım & Mühendislik Senkronu",
            startDate: start,
            endDate: end,
            isAllDay: false,
            location: "Google Meet",
            notes: "https://meet.google.com/xyz-qwer-tyu Toplantı gündemi: DynamicNotch Calendar & Live Activities",
            calendarTitle: "İş & Projeler",
            calendarColor: Color(red: 0.18, green: 0.50, blue: 1.0),
            conferencePlatform: .googleMeet,
            conferenceURL: URL(string: "https://meet.google.com/xyz-qwer-tyu")
        )
        self.activeOrNextEvent = item
        self.isMeetingActiveOrImminent = true
        return item
    }

    func simulateActiveMeeting() -> CalendarEventItem {
        let start = Date().addingTimeInterval(-15 * 60)
        let end = Date().addingTimeInterval(30 * 60)
        let item = CalendarEventItem(
            id: "sim-meeting-active-\(UUID().uuidString)",
            title: "Tasarım Sistemi Değerlendirmesi",
            startDate: start,
            endDate: end,
            isAllDay: false,
            location: "Zoom Video Meeting",
            notes: "https://zoom.us/j/987654321 Toplantı şifresi: 123456",
            calendarTitle: "Tasarım",
            calendarColor: Color(red: 0.60, green: 0.25, blue: 0.95),
            conferencePlatform: .zoom,
            conferenceURL: URL(string: "https://zoom.us/j/987654321")
        )
        self.activeOrNextEvent = item
        self.isMeetingActiveOrImminent = true
        return item
    }
}
