import Combine
import Foundation

/// 原生番茄 / 任务块 / 整卷计时引擎（离线可用，与灵动岛/锁屏/Watch 智能叠放共用同一快照模型）。
@MainActor
final class FocusTimerEngine: ObservableObject {
    enum Status {
        case idle
        case running
        case paused
    }

    @Published private(set) var phase: FocusPhase = .taskBlock
    @Published private(set) var status: Status = .idle
    @Published private(set) var totalSeconds = FocusPhase.taskBlock.defaultMinutes * 60
    @Published private(set) var storedRemaining = FocusPhase.taskBlock.defaultMinutes * 60
    @Published private(set) var endAt: Date?
    @Published private(set) var completedToday = 0
    @Published var taskTitle = "" {
        didSet {
            if taskTitle != oldValue { publish() }
        }
    }

    private let liveActivity: FocusLiveActivityManager

    init(liveActivity: FocusLiveActivityManager) {
        self.liveActivity = liveActivity
    }

    var remainingSeconds: Int {
        guard status == .running, let endAt else { return storedRemaining }
        return max(0, Int(ceil(endAt.timeIntervalSinceNow)))
    }

    var canSwitchPhase: Bool { status != .running }

    var nextPhaseAfterCompletion: FocusPhase {
        guard phase.isStudyPhase else { return .taskBlock }
        return completedToday % FocusCycle.length == 0 ? .longBreak : .shortBreak
    }

    func start() {
        guard status != .running else { return }
        if storedRemaining <= 0 { storedRemaining = totalSeconds }
        endAt = Date().addingTimeInterval(TimeInterval(storedRemaining))
        status = .running
        publish()
    }

    func pause() {
        guard status == .running else { return }
        storedRemaining = remainingSeconds
        endAt = nil
        status = .paused
        publish()
    }

    func reset() {
        storedRemaining = totalSeconds
        endAt = nil
        status = .idle
        publish()
    }

    func skip() {
        guard status != .running else { return }
        switchPhase(to: phase.skipTarget)
    }

    func selectPhase(_ next: FocusPhase) {
        guard status != .running, next != phase else { return }
        switchPhase(to: next)
    }

    func reconcile() {
        guard status == .running, let endAt, endAt <= Date() else { return }
        if phase.isStudyPhase { completedToday += 1 }
        switchPhase(to: nextPhaseAfterCompletion)
    }

    private func switchPhase(to next: FocusPhase) {
        phase = next
        totalSeconds = next.defaultMinutes * 60
        storedRemaining = totalSeconds
        endAt = nil
        status = .idle
        publish()
    }

    private func publish() {
        let isRunning = status == .running
        let snapshot = FocusActivitySnapshot(
            version: FocusActivitySnapshot.currentVersion,
            status: isRunning ? .running : (status == .paused ? .paused : .idle),
            mode: phase,
            totalSeconds: totalSeconds,
            remainingSeconds: remainingSeconds,
            endAtMs: isRunning ? endAt?.timeIntervalSince1970.multiplied(by: 1000) : nil,
            completedToday: completedToday,
            taskTitle: taskTitle.isEmpty ? nil : taskTitle,
            subject: nil
        )
        Task { await liveActivity.apply(snapshot) }
    }
}
