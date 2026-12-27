#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation
import SwiftUI

/// 计时来源与实时活动之间的同步契约：一份完整、幂等的快照。
///
/// 网页端通过 `window.webkit.messageHandlers.moxuFocusActivity` 发送同构 JSON，
/// 原生引擎直接构造本类型。
struct FocusActivitySnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var status: FocusRunStatus
    var mode: FocusPhase
    var totalSeconds: Int
    var remainingSeconds: Int
    /// 运行中的结束时刻，Unix 毫秒；JSON 键名与网页端保持一致为 `"endAt"`。
    var endAtMs: Double?
    var completedToday: Int
    var taskTitle: String?
    var subject: String?

    enum CodingKeys: String, CodingKey {
        case version
        case status
        case mode
        case totalSeconds
        case remainingSeconds
        case endAtMs = "endAt"
        case completedToday
        case taskTitle
        case subject
    }

    var endAt: Date? {
        endAtMs.map { Date(timeIntervalSince1970: $0 / 1000) }
    }

    var isValid: Bool {
        guard version == Self.currentVersion, totalSeconds > 0 else { return false }
        if status == .running { return endAtMs != nil }
        return true
    }
}

/// Live Activity 的属性与内容状态，由 iOS App 与 Widget 扩展共同编译。
struct MoxuFocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: FocusPhase
        var activityStatus: FocusActivityStatus
        var totalSeconds: Int
        /// 当前阶段的结束时刻；运行与暂停时都有值，用于系统自动绘制的倒计时。
        var endAt: Date?
        /// 暂停时刻；仅暂停时有值。
        var pausedAt: Date?
        var remainingSeconds: Int
        var completedToday: Int
        var taskTitle: String?
        var subject: String?

        var roundInCycle: Int {
            FocusCycle.roundNumber(phase: phase, completedToday: completedToday)
        }

        var headline: String {
            "\(phase.title) · 第 \(roundInCycle)/\(FocusCycle.length) 轮"
        }

        var taskLine: String {
            if let taskTitle, !taskTitle.isEmpty { return taskTitle }
            return phase.isStudyPhase ? "自由专注" : "离开屏幕，放松一下"
        }

        var remainingText: String {
            FocusFormat.clock(remainingSeconds, showsHours: totalSeconds >= 3600)
        }

        var showsHours: Bool {
            totalSeconds >= 3600
        }

        var phaseTint: Color {
            phase.tintColor
        }

        /// 倒数区间：起点固定为 `endAt - total`。
        var countdownRange: ClosedRange<Date>? {
            guard let endAt else { return nil }
            return endAt.addingTimeInterval(-TimeInterval(totalSeconds))...endAt
        }

        var progressValue: Double {
            guard totalSeconds > 0 else { return 0 }
            let value = max(0, min(totalSeconds, remainingSeconds))
            return Double(value) / Double(totalSeconds)
        }

        var displaySymbolName: String {
            activityStatus == .finished ? "checkmark" : phase.symbolName
        }

        var statusLine: String {
            switch activityStatus {
            case .running:
                return phase.isStudyPhase ? "保持专注，把手机放远一点" : "好好休息，起来走一走"
            case .paused:
                return "已暂停 · 点按回到墨序继续"
            case .finished:
                return phase.isStudyPhase ? "本轮专注完成" : "休息结束"
            }
        }
    }
}
#endif
