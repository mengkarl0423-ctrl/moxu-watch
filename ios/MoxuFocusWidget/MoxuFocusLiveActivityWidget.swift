import ActivityKit
import SwiftUI
import WidgetKit

@main
struct MoxuFocusWidgetBundle: WidgetBundle {
    var body: some Widget {
        MoxuFocusLiveActivity()
    }
}

struct MoxuFocusLiveActivity: Widget {
    private static let deepLink = URL(string: "moxu://focus")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MoxuFocusAttributes.self) { context in
            LockScreenFocusView(context: context)
                .widgetURL(Self.deepLink)
                .activityBackgroundTint(Color.moxuInk)
                .activitySystemActionForegroundColor(Color.moxuCream)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandLeadingView(state: context.state)
                }
                DynamicIslandExpandedRegion(.center) {
                    IslandCountdownView(state: context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandTrailingView(state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandBottomView(state: context.state, isStale: context.isStale)
                }
            } compactLeading: {
                IslandCompactIcon(state: context.state)
            } compactTrailing: {
                IslandCompactCountdown(state: context.state)
            } minimal: {
                IslandCompactIcon(state: context.state)
            }
            .widgetURL(Self.deepLink)
            .keylineTint(Color.moxuCoral)
        }
    }
}

// MARK: - 倒计时与进度

/// 运行与暂停时都交给系统按日期区间绘制，App 不需要逐秒推送更新。
struct FocusCountdownText: View {
    let state: MoxuFocusAttributes.ContentState

    var body: some View {
        if let range = state.countdownRange {
            switch state.activityStatus {
            case .running:
                Text(timerInterval: range, countsDown: true, showsHours: state.showsHours)
            case .paused:
                Text(
                    timerInterval: range,
                    pauseTime: state.pausedAt,
                    countsDown: true,
                    showsHours: state.showsHours
                )
            case .finished:
                Text(state.remainingText)
            }
        } else {
            Text(state.remainingText)
        }
    }
}

struct FocusProgressBar: View {
    let state: MoxuFocusAttributes.ContentState

    var body: some View {
        let tint = state.phaseTint
        if state.activityStatus == .running, let range = state.countdownRange {
            ProgressView(timerInterval: range, countsDown: true)
                .tint(tint)
        } else {
            ProgressView(value: state.progressValue, total: 1)
                .tint(tint)
        }
    }
}

// MARK: - 锁屏

private struct LockScreenFocusView: View {
    let context: ActivityViewContext<MoxuFocusAttributes>

    private var state: MoxuFocusAttributes.ContentState { context.state }

    private var isPaused: Bool { state.activityStatus == .paused }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: state.displaySymbolName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(state.activityStatus == .finished ? Color.moxuCream : state.phaseTint)
                    .frame(width: 40, height: 40)
                    .background(Color.moxuCream.opacity(0.1), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.headline)
                        .font(.headline)
                        .foregroundStyle(Color.moxuCream)
                        .lineLimit(1)
                    Text(state.taskLine)
                        .font(.subheadline)
                        .foregroundStyle(Color.moxuCream.opacity(0.72))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    FocusCountdownText(state: state)
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(isPaused ? Color.moxuCream : Color.moxuCoral)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(isPaused ? "已暂停" : "今日 \(state.completedToday) 轮")
                        .font(.caption2)
                        .foregroundStyle(Color.moxuCream.opacity(0.72))
                }
                .accessibilityElement(children: .combine)
            }

            FocusProgressBar(state: state)
                .accessibilityLabel("专注进度")
                .accessibilityValue("\(Int((state.progressValue * 100).rounded()))%")

            HStack {
                Text(context.isStale ? "阶段已结束 · 点按继续" : state.statusLine)
                Spacer(minLength: 8)
                if let endAt = state.endAt {
                    Text("结束 \(FocusFormat.endClock(endAt))")
                }
            }
            .font(.caption2)
            .foregroundStyle(Color.moxuCream.opacity(0.72))
        }
    }
}

// MARK: - 灵动岛：紧凑与最小化

private struct IslandCompactIcon: View {
    let state: MoxuFocusAttributes.ContentState

    private var isPaused: Bool { state.activityStatus == .paused }

    var body: some View {
        Image(systemName: isPaused ? "pause.circle.fill" : state.displaySymbolName)
            .foregroundStyle(isPaused ? Color.moxuCream : state.phaseTint)
            .accessibilityLabel(isPaused ? "\(state.phase.title)已暂停" : state.phase.title)
    }
}

private struct IslandCompactCountdown: View {
    let state: MoxuFocusAttributes.ContentState

    var body: some View {
        FocusCountdownText(state: state)
            .font(.system(.callout, design: .rounded).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Color.moxuCream)
            .frame(maxWidth: 64)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityLabel("剩余 \(state.remainingText)")
    }
}

// MARK: - 灵动岛：展开

private struct IslandLeadingView: View {
    let state: MoxuFocusAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(state.phase.title, systemImage: state.displaySymbolName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(state.phaseTint)
            Text(state.taskLine)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.moxuCream)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: 110, alignment: .leading)
    }
}

private struct IslandCountdownView: View {
    let state: MoxuFocusAttributes.ContentState

    private var isPaused: Bool { state.activityStatus == .paused }

    var body: some View {
        VStack(spacing: 2) {
            FocusCountdownText(state: state)
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isPaused ? Color.moxuCream : Color.moxuCoral)
                .frame(maxWidth: 132)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(isPaused ? "已暂停" : state.headline)
                .font(.caption2)
                .foregroundStyle(Color.moxuCream.opacity(0.72))
                .lineLimit(1)
        }
    }
}

private struct IslandTrailingView: View {
    let state: MoxuFocusAttributes.ContentState

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text("第 \(state.roundInCycle) 轮")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.moxuCream)
            Text("今日 \(state.completedToday) 轮")
                .font(.caption2)
                .foregroundStyle(Color.moxuCream.opacity(0.72))
        }
    }
}

private struct IslandBottomView: View {
    let state: MoxuFocusAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FocusProgressBar(state: state)
            HStack {
                Text(isStale ? "阶段已结束 · 点按继续" : state.statusLine)
                Spacer(minLength: 8)
                if let endAt = state.endAt {
                    Text("结束 \(FocusFormat.endClock(endAt))")
                }
            }
            .font(.caption2)
            .foregroundStyle(Color.moxuCream.opacity(0.72))
        }
        .padding(.horizontal, 4)
    }
}
