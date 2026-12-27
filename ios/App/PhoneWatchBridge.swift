import Combine
import Foundation
import WatchConnectivity

/// iPhone 侧 WatchConnectivity 双向同步桥：
/// - 下行：把墨序今日待办、词阶单词和专注统计推送到 Apple Watch；
/// - 上行：接收 Apple Watch 离线排队的专注完成记录、走神拉回和待办勾选，回传给墨序 WebView 自动上云。
@MainActor
final class PhoneWatchBridge: NSObject, ObservableObject {
    @Published private(set) var isSupported = WCSession.isSupported()
    @Published private(set) var isPaired = false
    @Published private(set) var isWatchAppInstalled = false
    @Published private(set) var isReachable = false

    var onReceiveWatchEventJson: ((String) -> Void)? {
        didSet { flushPendingEvents() }
    }

    private var pendingEventJsons: [String] = []
    private var lastSyncedJson: String?

    override init() {
        super.init()
        activate()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func pushSyncPayloadJson(_ json: String) {
        guard json != lastSyncedJson else { return }
        lastSyncedJson = json
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        let dict: [String: Any] = [WatchMessageKeys.syncPayloadJson: json]
        try? session.updateApplicationContext(dict)
        if session.isReachable {
            session.sendMessage(dict, replyHandler: nil, errorHandler: nil)
        }
    }

    func flushPendingEvents() {
        guard let handler = onReceiveWatchEventJson, !pendingEventJsons.isEmpty else { return }
        let queued = pendingEventJsons
        pendingEventJsons.removeAll()
        for json in queued {
            handler(json)
        }
    }

    private func handleIncomingEventJson(_ json: String) {
        if let handler = onReceiveWatchEventJson {
            handler(json)
        } else {
            pendingEventJsons.append(json)
        }
    }

    private func refreshSessionFlags(_ session: WCSession) {
        isPaired = session.isPaired
        isWatchAppInstalled = session.isWatchAppInstalled
        isReachable = session.isReachable
    }
}

extension PhoneWatchBridge: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            self.refreshSessionFlags(session)
            if activationState == .activated, let latest = self.lastSyncedJson {
                let dict: [String: Any] = [WatchMessageKeys.syncPayloadJson: latest]
                try? session.updateApplicationContext(dict)
            }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        // Required on iOS when switching paired watches.
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.refreshSessionFlags(session)
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.refreshSessionFlags(session)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let json = userInfo[WatchMessageKeys.outboundEventJson] as? String else { return }
        Task { @MainActor in
            self.handleIncomingEventJson(json)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let json = message[WatchMessageKeys.outboundEventJson] as? String else { return }
        Task { @MainActor in
            self.handleIncomingEventJson(json)
        }
    }
}
