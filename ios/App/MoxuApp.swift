import Combine
import SwiftUI

@main
struct MoxuApp: App {
    var body: some Scene {
        WindowGroup {
            MoxuRootView()
        }
    }
}

/// 墨序 iOS 宿主视图：默认全屏承载墨序完整工作台，同时桥接灵动岛/锁屏实时活动与 Apple Watch 独立应用。
struct MoxuRootView: View {
    @StateObject private var liveActivity: FocusLiveActivityManager
    @StateObject private var watchBridge: PhoneWatchBridge
    @StateObject private var timer: FocusTimerEngine
    @State private var webBridge: FocusWebBridge
    @AppStorage("moxu.usesWebWorkspace") private var usesWebWorkspace = true
    @State private var deepLinkTick = 0
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let manager = FocusLiveActivityManager()
        let watch = PhoneWatchBridge()
        _liveActivity = StateObject(wrappedValue: manager)
        _watchBridge = StateObject(wrappedValue: watch)
        _timer = StateObject(wrappedValue: FocusTimerEngine(liveActivity: manager))
        _webBridge = State(initialValue: FocusWebBridge(liveActivity: manager, watchBridge: watch))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(watchBridge.isWatchAppInstalled ? Color.moxuSage : (liveActivity.isActive ? Color.moxuCoral : Color.moxuInk.opacity(0.25)))
                        .frame(width: 7, height: 7)
                    Text(statusBadge)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.moxuInk.opacity(0.72))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if usesWebWorkspace {
                    Button {
                        webBridge.reloadOnline()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                    }
                    .foregroundStyle(Color.moxuInk.opacity(0.65))
                    .accessibilityLabel("刷新墨序工作台")
                }

                Button {
                    usesWebWorkspace.toggle()
                } label: {
                    Text(usesWebWorkspace ? "原生计时" : "墨序工作台")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.moxuCoral.opacity(0.14), in: Capsule())
                        .foregroundStyle(Color.moxuCoral)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color.moxuCream)

            if usesWebWorkspace {
                WebFocusHost(bridge: webBridge, deepLinkTick: $deepLinkTick)
                    .ignoresSafeArea(.container, edges: .bottom)
            } else {
                NativeFocusView(timer: timer)
                    .padding()
                Spacer(minLength: 0)
            }
        }
        .background(Color.moxuCream.ignoresSafeArea())
        .foregroundStyle(Color.moxuInk)
        .onOpenURL { url in
            if url.scheme == "moxu" { deepLinkTick += 1 }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            timer.reconcile()
            webBridge.requestResend()
            watchBridge.flushPendingEvents()
            Task { await liveActivity.refresh() }
        }
    }

    private var statusBadge: String {
        if let error = liveActivity.lastError { return error }
        if watchBridge.isWatchAppInstalled {
            return watchBridge.isReachable ? "Apple Watch 已联机" : "Apple Watch 已配对"
        }
        if liveActivity.isActive { return "灵动岛与手表实时活动运行中" }
        return "墨序 · iOS + Watch"
    }
}

struct NativeFocusView: View {
    @ObservedObject var timer: FocusTimerEngine

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var isRunning: Bool { timer.status == .running }
    private var isPaused: Bool { timer.status == .paused }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 18) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(FocusPhase.allCases) { item in
                            Button {
                                timer.selectPhase(item)
                            } label: {
                                Text(item.shortTitle)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        timer.phase == item ? item.tintColor : Color.moxuInk.opacity(0.06),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(timer.phase == item ? Color.moxuInk : Color.moxuInk.opacity(0.72))
                            }
                            .disabled(timer.status == .running)
                        }
                    }
                }

                VStack(spacing: 6) {
                    Text(FocusFormat.clock(timer.remainingSeconds, showsHours: timer.totalSeconds >= 3600))
                        .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.moxuInk)
                    Text(statusLine)
                        .font(.footnote)
                        .foregroundStyle(Color.moxuInk.opacity(0.72))
                }

                ProgressView(
                    value: Double(timer.remainingSeconds),
                    total: Double(timer.totalSeconds)
                )
                .tint(timer.phase.tintColor)

                HStack(spacing: 12) {
                    Button {
                        timer.reset()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .frame(minWidth: 44, minHeight: 44)
                    }

                    Button {
                        isRunning ? timer.pause() : timer.start()
                    } label: {
                        Label(
                            isRunning ? "暂停一下" : (isPaused ? "继续" : "开始\(timer.phase.title)"),
                            systemImage: isRunning ? "pause.fill" : "play.fill"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(timer.phase.tintColor)
                    .foregroundStyle(Color.moxuInk)

                    Button {
                        timer.skip()
                    } label: {
                        Image(systemName: "forward.end")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .disabled(timer.status == .running)
                }

                TextField("本轮目标（可选）", text: $timer.taskTitle)
                    .textFieldStyle(.roundedBorder)
                    .disabled(timer.status == .running)

                Text("今日已完成 \(timer.completedToday) 轮 · 每 \(FocusCycle.length) 轮后长休息")
                    .font(.footnote)
                    .foregroundStyle(Color.moxuInk.opacity(0.72))
            }
            .frame(maxWidth: .infinity)
        }
        .onReceive(ticker) { _ in
            timer.reconcile()
        }
    }

    private var statusLine: String {
        switch timer.status {
        case .running:
            return timer.phase.isStudyPhase ? "保持呼吸，专注于当下" : "离开座位走一走"
        case .paused:
            return "已暂停，随时继续"
        case .idle:
            return "准备好了就开始"
        }
    }
}
