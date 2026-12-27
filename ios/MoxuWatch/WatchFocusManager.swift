import Combine
import Foundation
import UserNotifications
import WatchConnectivity
import WatchKit

/// Apple Watch 独立专注引擎 + WatchConnectivity 双向离线队列同步。
@MainActor
final class WatchFocusManager: NSObject, ObservableObject {
    @Published private(set) var phase: FocusPhase = .taskBlock
    @Published private(set) var status: FocusRunStatus = .idle
    @Published private(set) var totalSeconds: Int = FocusPhase.taskBlock.defaultMinutes * 60
    @Published private(set) var storedRemaining: Int = FocusPhase.taskBlock.defaultMinutes * 60
    @Published private(set) var endAt: Date?
    @Published private(set) var completedToday: Int = 0
    @Published private(set) var distractionCountToday: Int = 0
    @Published private(set) var syncPayload: WatchSyncPayload = .empty
    @Published private(set) var lastBanner: String?

    private static let timerNotificationId = "com.moxu.watch.focus.finished"
    private static let payloadStorageKey = "moxu.watch.syncPayload.v1"
    private static let localDateKey = "moxu.watch.localDate.v1"
    private static let localRoundsKey = "moxu.watch.localRounds.v1"
    private static let localDistractionsKey = "moxu.watch.localDistractions.v1"
    private static let activeEndAtKey = "moxu.watch.activeEndAt.v1"
    private static let activePhaseKey = "moxu.watch.activePhase.v1"

    override init() {
        super.init()
        restoreLocalState()
        activateWatchConnectivity()
    }

    var remainingSeconds: Int {
        guard status == .running, let endAt else { return storedRemaining }
        return max(0, Int(ceil(endAt.timeIntervalSinceNow)))
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return max(0, min(1, Double(remainingSeconds) / Double(totalSeconds)))
    }

    var isRunning: Bool { status == .running }
    var isPaused: Bool { status == .paused }

    // MARK: - 计时控制

    func cyclePhase() {
        guard status != .running else { return }
        let order: [FocusPhase] = [.taskBlock, .focus, .examBlock, .shortBreak, .longBreak]
        let idx = order.firstIndex(of: phase) ?? 0
        let next = order[(idx + 1) % order.count]
        selectPhase(next)
        WKInterfaceDevice.current().play(.click)
    }

    func selectPhase(_ next: FocusPhase) {
        guard status != .running else { return }
        phase = next
        totalSeconds = next.defaultMinutes * 60
        storedRemaining = totalSeconds
        endAt = nil
        status = .idle
        clearPersistedRunningTimer()
    }

    func toggleStartPause() {
        if status == .running {
            pause()
        } else {
            start()
        }
    }

    func start() {
        guard status != .running else { return }
        if storedRemaining <= 0 { storedRemaining = totalSeconds }
        let targetEnd = Date().addingTimeInterval(TimeInterval(storedRemaining))
        endAt = targetEnd
        status = .running
        persistRunningTimer(phase: phase, endAt: targetEnd)
        scheduleCompletionNotification(in: storedRemaining, phase: phase)
        WKInterfaceDevice.current().play(.start)
        showBanner("开始\(phase.title)")
    }

    func pause() {
        guard status == .running else { return }
        storedRemaining = remainingSeconds
        endAt = nil
        status = .paused
        clearPersistedRunningTimer()
        cancelCompletionNotification()
        WKInterfaceDevice.current().play(.stop)
    }

    func reset() {
        storedRemaining = totalSeconds
        endAt = nil
        status = .idle
        clearPersistedRunningTimer()
        cancelCompletionNotification()
        WKInterfaceDevice.current().play(.click)
    }

    func reconcile() {
        resetDailyCountersIfNeeded()
        guard status == .running, let endAt, endAt <= Date() else { return }
        let finishedPhase = phase
        let finishedMinutes = max(1, totalSeconds / 60)
        clearPersistedRunningTimer()
        cancelCompletionNotification()

        if finishedPhase.isStudyPhase {
            completedToday += 1
            saveDailyCounters()
            enqueueEventToPhone(
                WatchOutboundEvent(
                    type: "focus_session",
                    id: UUID().uuidString,
                    date: FocusFormat.dateKey(endAt),
                    time: nil,
                    minutes: finishedMinutes,
                    mode: finishedPhase.rawValue,
                    cause: nil,
                    note: nil,
                    taskId: nil,
                    completedAt: ISO8601DateFormatter().string(from: endAt),
                    createdAt: nil
                )
            )
            WKInterfaceDevice.current().play(.success)
            showBanner("完成 \(finishedMinutes)m · 已排队同步")
            let nextBreak: FocusPhase = completedToday % FocusCycle.length == 0 ? .longBreak : .shortBreak
            phase = nextBreak
            totalSeconds = nextBreak.defaultMinutes * 60
            storedRemaining = totalSeconds
            self.endAt = nil
            status = .idle
        } else {
            WKInterfaceDevice.current().play(.notification)
            showBanner("休息结束，准备下一轮")
            phase = .taskBlock
            totalSeconds = FocusPhase.taskBlock.defaultMinutes * 60
            storedRemaining = totalSeconds
            self.endAt = nil
            status = .idle
        }
    }

    // MARK: - 走神拉回与待办同步

    func recordDistraction(cause: DistractionCause) {
        resetDailyCountersIfNeeded()
        distractionCountToday += 1
        saveDailyCounters()
        WKInterfaceDevice.current().play(.directionUp)
        let now = Date()
        enqueueEventToPhone(
            WatchOutboundEvent(
                type: "distraction",
                id: UUID().uuidString,
                date: FocusFormat.dateKey(now),
                time: FocusFormat.timeHHmm(now),
                minutes: nil,
                mode: nil,
                cause: cause.rawValue,
                note: "来自 Apple Watch 腕表拉回",
                taskId: nil,
                completedAt: nil,
                createdAt: ISO8601DateFormatter().string(from: now)
            )
        )
        showBanner("已拉回 · \(cause.label)")
    }

    func toggleTask(_ task: WatchTaskSummary) {
        if let idx = syncPayload.tasks.firstIndex(where: { $0.id == task.id }) {
            syncPayload.tasks[idx].completed.toggle()
            saveSyncPayload(syncPayload)
        }
        WKInterfaceDevice.current().play(.click)
        enqueueEventToPhone(
            WatchOutboundEvent(
                type: "toggle_task",
                id: nil,
                date: nil,
                time: nil,
                minutes: nil,
                mode: nil,
                cause: nil,
                note: nil,
                taskId: task.id,
                completedAt: nil,
                createdAt: nil
            )
        )
    }

    // MARK: - 私有：本地通知、持久化与 WatchConnectivity

    private func showBanner(_ text: String) {
        lastBanner = text
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self?.lastBanner == text {
                self?.lastBanner = nil
            }
        }
    }

    private func scheduleCompletionNotification(in seconds: Int, phase: FocusPhase) {
        guard seconds > 1 else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = phase.isStudyPhase ? "墨序 · \(phase.title)完成" : "墨序 · 休息结束"
            content.body = phase.isStudyPhase
                ? "你完成了 \(phase.defaultMinutes) 分钟专注，起来活动一下吧。"
                : "休息结束，准备好开始下一轮专注了吗？"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
            let req = UNNotificationRequest(identifier: Self.timerNotificationId, content: content, trigger: trigger)
            center.removePendingNotificationRequests(withIdentifiers: [Self.timerNotificationId])
            center.add(req)
        }
    }

    private func cancelCompletionNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.timerNotificationId])
    }

    private func activateWatchConnectivity() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    private func enqueueEventToPhone(_ event: WatchOutboundEvent) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard let data = try? JSONEncoder().encode(event),
              let json = String(data: data, encoding: .utf8)
        else { return }
        if session.activationState == .activated {
            session.transferUserInfo([WatchMessageKeys.outboundEventJson: json])
        }
    }

    private func applyIncomingPayloadJson(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(WatchSyncPayload.self, from: data)
        else { return }
        syncPayload = decoded
        if decoded.date == FocusFormat.dateKey() {
            completedToday = max(completedToday, decoded.completedFocusRounds)
            distractionCountToday = max(distractionCountToday, decoded.todayDistractions)
            saveDailyCounters()
        }
        saveSyncPayload(decoded)
    }

    private func saveSyncPayload(_ payload: WatchSyncPayload) {
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: Self.payloadStorageKey)
        }
    }

    private func resetDailyCountersIfNeeded() {
        let today = FocusFormat.dateKey()
        let savedDate = UserDefaults.standard.string(forKey: Self.localDateKey)
        if savedDate != today {
            completedToday = 0
            distractionCountToday = 0
            UserDefaults.standard.set(today, forKey: Self.localDateKey)
            saveDailyCounters()
        }
    }

    private func saveDailyCounters() {
        let today = FocusFormat.dateKey()
        UserDefaults.standard.set(today, forKey: Self.localDateKey)
        UserDefaults.standard.set(completedToday, forKey: Self.localRoundsKey)
        UserDefaults.standard.set(distractionCountToday, forKey: Self.localDistractionsKey)
    }

    private func persistRunningTimer(phase: FocusPhase, endAt: Date) {
        UserDefaults.standard.set(phase.rawValue, forKey: Self.activePhaseKey)
        UserDefaults.standard.set(endAt.timeIntervalSince1970, forKey: Self.activeEndAtKey)
    }

    private func clearPersistedRunningTimer() {
        UserDefaults.standard.removeObject(forKey: Self.activeEndAtKey)
        UserDefaults.standard.removeObject(forKey: Self.activePhaseKey)
    }

    private func restoreLocalState() {
        resetDailyCountersIfNeeded()
        completedToday = UserDefaults.standard.integer(forKey: Self.localRoundsKey)
        distractionCountToday = UserDefaults.standard.integer(forKey: Self.localDistractionsKey)

        if let data = UserDefaults.standard.data(forKey: Self.payloadStorageKey),
           let decoded = try? JSONDecoder().decode(WatchSyncPayload.self, from: data) {
            syncPayload = decoded
        }

        let savedEndTs = UserDefaults.standard.double(forKey: Self.activeEndAtKey)
        if savedEndTs > 0,
           let rawPhase = UserDefaults.standard.string(forKey: Self.activePhaseKey),
           let restoredPhase = FocusPhase(rawValue: rawPhase) {
            let restoredEnd = Date(timeIntervalSince1970: savedEndTs)
            phase = restoredPhase
            totalSeconds = restoredPhase.defaultMinutes * 60
            if restoredEnd > Date() {
                endAt = restoredEnd
                storedRemaining = max(1, Int(ceil(restoredEnd.timeIntervalSinceNow)))
                status = .running
            } else {
                endAt = restoredEnd
                status = .running
                reconcile()
            }
        }
    }
}

extension WatchFocusManager: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let context = session.receivedApplicationContext
        if let json = context[WatchMessageKeys.syncPayloadJson] as? String {
            Task { @MainActor in
                self.applyIncomingPayloadJson(json)
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let json = applicationContext[WatchMessageKeys.syncPayloadJson] as? String else { return }
        Task { @MainActor in
            self.applyIncomingPayloadJson(json)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let json = message[WatchMessageKeys.syncPayloadJson] as? String else { return }
        Task { @MainActor in
            self.applyIncomingPayloadJson(json)
        }
    }
}
