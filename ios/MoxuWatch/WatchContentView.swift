import Combine
import SwiftUI

struct WatchContentView: View {
    @ObservedObject var manager: WatchFocusManager
    @State private var selectedPage = 0

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedPage) {
                WatchTimerView(manager: manager)
                    .tag(0)
                WatchBreathView()
                    .tag(1)
                WatchDistractionView(manager: manager)
                    .tag(2)
                WatchTodayView(manager: manager)
                    .tag(3)
            }
            .tabViewStyle(.page)

            if let banner = manager.lastBanner {
                Text(banner)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.moxuInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.moxuCoral, in: Capsule())
                    .padding(.top, 2)
                    .transition(.opacity)
            }
        }
    }
}

/// 第 1 页：腕表专注计时（支持 25m 番茄 / 40m 任务块 / 90m 整卷 / 休息 + 熄屏到点震动）。
private struct WatchTimerView: View {
    @ObservedObject var manager: WatchFocusManager
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 6) {
                Button {
                    manager.cyclePhase()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: manager.phase.symbolName)
                            .font(.caption2)
                        Text(manager.phase.shortTitle)
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(manager.phase.tintColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.moxuCardDark, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(manager.isRunning)

                ZStack {
                    Circle()
                        .stroke(Color.moxuCardDark, lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: manager.progress)
                        .stroke(
                            manager.phase.tintColor,
                            style: StrokeStyle(lineWidth: 7, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.4), value: manager.progress)

                    VStack(spacing: 2) {
                        Text(FocusFormat.clock(manager.remainingSeconds, showsHours: manager.totalSeconds >= 3600))
                            .font(.system(.title3, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(Color.moxuCream)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                        Text("今日 \(manager.completedToday) 轮")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.moxuCream.opacity(0.65))
                    }
                }
                .frame(width: 98, height: 98)

                HStack(spacing: 8) {
                    Button {
                        manager.reset()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.footnote)
                            .frame(width: 36, height: 32)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.moxuCardDark)

                    Button {
                        manager.toggleStartPause()
                    } label: {
                        Label(
                            manager.isRunning ? "暂停" : (manager.isPaused ? "继续" : "开始"),
                            systemImage: manager.isRunning ? "pause.fill" : "play.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(manager.phase.tintColor)
                    .foregroundStyle(Color.moxuInk)
                }
            }
            .padding(.horizontal, 6)
        }
        .onReceive(ticker) { _ in
            manager.reconcile()
        }
    }
}
