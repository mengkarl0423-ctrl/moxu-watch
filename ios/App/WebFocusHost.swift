import SwiftUI
import UIKit
import WebKit

/// 承载墨序网页工作台：
/// - 优先加载线上 CloudBase 墨序（自动免登录云同步，无需每次重打包即可获取最新网页更新）；
/// - 断网时自动回退到打包在 App 内的离线 `ios/WebApp/index.html`；
/// - 打通灵动岛/锁屏实时活动 (`moxuFocusActivity`) 与 Apple Watch 双向同步 (`moxuWatchSync`)。
struct WebFocusHost: UIViewRepresentable {
    let bridge: FocusWebBridge
    @Binding var deepLinkTick: Int

    static let onlineURL = URL(string: "https://moxu-blind-hamster-d5g3rkpuz072bab33.webapps.tcloudbase.com/")!

    func makeCoordinator() -> FocusWebBridge {
        bridge
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.add(bridge, name: FocusWebBridge.activityHandlerName)
        configuration.userContentController.add(bridge, name: FocusWebBridge.watchSyncHandlerName)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = bridge
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = UIColor.moxuCream
        webView.scrollView.backgroundColor = UIColor.moxuCream
        bridge.webView = webView

        let request = URLRequest(url: Self.onlineURL, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 10)
        webView.load(request)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard bridge.handledDeepLink != deepLinkTick, deepLinkTick > 0 else { return }
        bridge.handledDeepLink = deepLinkTick
        webView.evaluateJavaScript("location.hash = '#focus'")
    }
}

/// 网页计时器 <-> 实时活动 / Apple Watch 双向桥。
@MainActor
final class FocusWebBridge: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    static let activityHandlerName = "moxuFocusActivity"
    static let watchSyncHandlerName = "moxuWatchSync"

    weak var webView: WKWebView?
    var handledDeepLink = 0

    private let liveActivity: FocusLiveActivityManager
    private let watchBridge: PhoneWatchBridge
    private var pageReady = false
    private var pendingWatchJsons: [String] = []
    private var loadedOfflineFallback = false

    init(liveActivity: FocusLiveActivityManager, watchBridge: PhoneWatchBridge) {
        self.liveActivity = liveActivity
        self.watchBridge = watchBridge
        super.init()
        self.watchBridge.onReceiveWatchEventJson = { [weak self] json in
            self?.deliverWatchEventToWeb(json)
        }
    }

    /// 让网页重新上报当前完整快照（App 回到前台时调用）。
    func requestResend() {
        webView?.evaluateJavaScript("window.moxuFocusActivity && window.moxuFocusActivity.resend()")
    }

    func reloadOnline() {
        loadedOfflineFallback = false
        pageReady = false
        let request = URLRequest(url: WebFocusHost.onlineURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        webView?.load(request)
    }

    private func deliverWatchEventToWeb(_ json: String) {
        guard pageReady, let webView else {
            pendingWatchJsons.append(json)
            return
        }
        guard let encoded = try? JSONEncoder().encode(json),
              let jsStringLiteral = String(data: encoded, encoding: .utf8)
        else { return }
        webView.evaluateJavaScript("window.moxuFromWatch && window.moxuFromWatch.onEvent(\(jsStringLiteral))")
    }

    private func flushPendingWatchEvents() {
        guard pageReady, !pendingWatchJsons.isEmpty else { return }
        let items = pendingWatchJsons
        pendingWatchJsons.removeAll()
        for item in items {
            deliverWatchEventToWeb(item)
        }
    }

    private func loadBundledOfflineFallback(into webView: WKWebView) {
        guard !loadedOfflineFallback else { return }
        loadedOfflineFallback = true
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "WebApp") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let text = message.body as? String else { return }

        if message.name == Self.watchSyncHandlerName {
            watchBridge.pushSyncPayloadJson(text)
            return
        }

        guard message.name == Self.activityHandlerName,
              let data = text.data(using: .utf8)
        else { return }
        do {
            let snapshot = try JSONDecoder().decode(FocusActivitySnapshot.self, from: data)
            Task { await liveActivity.apply(snapshot) }
        } catch {
            liveActivity.report("无法解析计时快照：\(error.localizedDescription)")
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageReady = true
        flushPendingWatchEvents()
        watchBridge.flushPendingEvents()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loadBundledOfflineFallback(into: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadBundledOfflineFallback(into: webView)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        pageReady = false
        webView.reload()
    }
}

extension UIColor {
    static let moxuCream = UIColor(red: 250 / 255, green: 249 / 255, blue: 245 / 255, alpha: 1)
}
