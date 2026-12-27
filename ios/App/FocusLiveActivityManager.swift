import ActivityKit
import Foundation

extension ActivityState {
    /// 仍在屏幕上、可以继续更新的状态：正常显示，或已过时但尚未结束。
    var isOngoing: Bool {
        self == .active || self == .stale
    }
}

extension Activity {
    var isOngoing: Bool {
        activityState.isOngoing
    }
}

/// 把计时快照映射为 Live Activity 的生命周期：
/// 开始、更新、结束都只在这里发生，计时来源不接触 ActivityKit。
@MainActor
final class FocusLiveActivityManager: ObservableObject {
    /// 阶段完成后的最终画面保留时间。
    static let finalDismissalDelay: TimeInterval = 10 * 60

    @Published private(set) var isActive = false
    @Published private(set) var lastError: String?

    private var activity: Activity<MoxuFocusAttributes>?
    private var lastState: MoxuFocusAttributes.ContentState?
    private var stateObserver: Task<Void, Never>?

    init() {
        // App 重新启动后，仍然存在的实时活动需要重新接管。
        if let existing = Activity<MoxuFocusAttributes>.activities.first(where: { $0.isOngoing }) {
            adopt(existing, state: existing.content.state)
        }
    }

    var isEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func report(_ message: String) {
        lastError = message
    }

    // MARK: - 同步入口

    /// 应用一份完整快照。重复发送同一份快照不会产生额外更新。
    func apply(_ snapshot: FocusActivitySnapshot) async {
        guard snapshot.isValid else {
            report("无效的计时快照（version \(snapshot.version)）")
            return
        }
        switch snapshot.status {
        case .idle:
            await finish(for: snapshot)
        case .running, .paused:
            await show(snapshot)
        }
    }

    /// 回到前台时调用：如果阶段在 App 被挂起期间走到了终点，而计时来源还没来得及收尾，
    /// 先把最终画面补上。其余情况交给计时来源重新上报。
    func refresh() async {
        guard let activity, activity.isOngoing else {
            isActive = false
            return
        }
        if let lastState, lastState.activityStatus == .running,
           let endAt = lastState.endAt, endAt <= Date() {
            await endPhase(on: activity, from: lastState)
        } else {
            isActive = true
        }
    }

    func endAll() async {
        for item in Activity<MoxuFocusAttributes>.activities where item.isOngoing {
            await item.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
        lastState = nil
        stateObserver?.cancel()
        isActive = false
    }

    // MARK: - 生命周期

    private func show(_ snapshot: FocusActivitySnapshot) async {
        let next = contentState(for: snapshot)
        if let activity, activity.isOngoing {
            if next != lastState {
                await activity.update(content(next))
                lastState = next
            }
            isActive = true
            return
        }
        guard isEnabled else {
            report("实时活动已在系统中关闭")
            return
        }
        do {
            let created = try Activity<MoxuFocusAttributes>.request(
                attributes: MoxuFocusAttributes(),
                content: content(next),
                pushType: nil
            )
            adopt(created, state: next)
        } catch {
            report(error.localizedDescription)
        }
    }

    private func finish(for snapshot: FocusActivitySnapshot) async {
        guard let activity, activity.isOngoing else {
            self.activity = nil
            isActive = false
            return
        }
        // 运行中的阶段切换到了另一阶段 = 该阶段正常完成；其余的空闲状态是重置或跳过。
        let phaseJustEnded = lastState?.activityStatus == .running && lastState?.phase != snapshot.mode
        var finalState: MoxuFocusAttributes.ContentState?
        if phaseJustEnded, let previous = lastState {
            var state = previous
            state.activityStatus = .finished
            state.endAt = nil
            state.pausedAt = nil
            state.remainingSeconds = 0
            if previous.phase.isStudyPhase {
                state.completedToday = max(snapshot.completedToday, previous.completedToday + 1)
            }
            finalState = state
        }
        self.activity = nil
        lastState = nil
        stateObserver?.cancel()
        isActive = false
        if let finalState {
            await activity.end(
                content(finalState),
                dismissalPolicy: .after(Date().addingTimeInterval(Self.finalDismissalDelay))
            )
        } else {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func endPhase(
        on activity: Activity<MoxuFocusAttributes>,
        from state: MoxuFocusAttributes.ContentState
    ) async {
        var finalState = state
        finalState.activityStatus = .finished
        finalState.endAt = nil
        finalState.pausedAt = nil
        finalState.remainingSeconds = 0
        if state.phase.isStudyPhase {
            finalState.completedToday += 1
        }
        lastState = finalState
        await activity.end(
            content(finalState),
            dismissalPolicy: .after(Date().addingTimeInterval(Self.finalDismissalDelay))
        )
        self.activity = nil
        lastState = nil
        stateObserver?.cancel()
        isActive = false
    }

    private func adopt(
        _ target: Activity<MoxuFocusAttributes>,
        state: MoxuFocusAttributes.ContentState?
    ) {
        activity = target
        lastState = state
        isActive = true
        stateObserver?.cancel()
        stateObserver = Task { @MainActor [weak self] in
            for await state in target.activityStateUpdates {
                guard let self else { return }
                self.isActive = state.isOngoing
            }
        }
    }

    // MARK: - 映射

    private func contentState(for snapshot: FocusActivitySnapshot) -> MoxuFocusAttributes.ContentState {
        switch snapshot.status {
        case .running:
            return MoxuFocusAttributes.ContentState(
                phase: snapshot.mode,
                activityStatus: .running,
                totalSeconds: snapshot.totalSeconds,
                endAt: snapshot.endAt,
                pausedAt: nil,
                remainingSeconds: snapshot.remainingSeconds,
                completedToday: snapshot.completedToday,
                taskTitle: snapshot.taskTitle,
                subject: snapshot.subject
            )
        case .paused, .idle:
            // 暂停时网页不再提供 endAt，这里用“当前时刻 + 剩余秒数”重建同一个区间，
            // 让系统在 pauseTime 处冻结倒计时。
            let pausedAt = Date()
            return MoxuFocusAttributes.ContentState(
                phase: snapshot.mode,
                activityStatus: .paused,
                totalSeconds: snapshot.totalSeconds,
                endAt: pausedAt.addingTimeInterval(TimeInterval(max(0, snapshot.remainingSeconds))),
                pausedAt: pausedAt,
                remainingSeconds: snapshot.remainingSeconds,
                completedToday: snapshot.completedToday,
                taskTitle: snapshot.taskTitle,
                subject: snapshot.subject
            )
        }
    }

    private func content(
        _ state: MoxuFocusAttributes.ContentState
    ) -> ActivityContent<MoxuFocusAttributes.ContentState> {
        // 运行中以结束时刻作为过时时间：App 被挂起时，界面也能知道阶段已经到点。
        ActivityContent(state: state, staleDate: state.activityStatus == .running ? state.endAt : nil)
    }
}
