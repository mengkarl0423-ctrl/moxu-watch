import Foundation
import SwiftUI

/// 专注与休息阶段。原始值与网页端 `TimerMode` 完全一致。
enum FocusPhase: String, Codable, CaseIterable, Sendable, Identifiable {
    case focus
    case taskBlock
    case examBlock
    case shortBreak
    case longBreak

    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: return "番茄专注"
        case .taskBlock: return "任务块"
        case .examBlock: return "考场整卷"
        case .shortBreak: return "短休息"
        case .longBreak: return "长休息"
        }
    }

    var shortTitle: String {
        switch self {
        case .focus: return "番茄 25m"
        case .taskBlock: return "任务块 40m"
        case .examBlock: return "整卷 90m"
        case .shortBreak: return "短休 5m"
        case .longBreak: return "长休 15m"
        }
    }

    var defaultMinutes: Int {
        switch self {
        case .focus: return 25
        case .taskBlock: return 40
        case .examBlock: return 90
        case .shortBreak: return 5
        case .longBreak: return 15
        }
    }

    var isStudyPhase: Bool {
        switch self {
        case .focus, .taskBlock, .examBlock: return true
        case .shortBreak, .longBreak: return false
        }
    }

    var symbolName: String {
        switch self {
        case .focus: return "target"
        case .taskBlock: return "square.stack.3d.up"
        case .examBlock: return "doc.text.magnifyingglass"
        case .shortBreak, .longBreak: return "cup.and.saucer"
        }
    }

    var tintColor: Color {
        isStudyPhase ? Color.moxuCoral : Color.moxuSage
    }

    var skipTarget: FocusPhase {
        isStudyPhase ? .shortBreak : .focus
    }
}

/// 计时来源的运行状态。
enum FocusRunStatus: String, Codable, Sendable {
    case running
    case paused
    case idle
}

/// 实时活动自身的展示状态。
enum FocusActivityStatus: String, Codable, Sendable {
    case running
    case paused
    case finished
}

/// 每 4 轮专注后长休息的轮次规则。
enum FocusCycle {
    static let length = 4

    static func roundNumber(phase: FocusPhase, completedToday: Int) -> Int {
        let finishedInCycle = ((completedToday % length) + length) % length
        if phase.isStudyPhase { return finishedInCycle + 1 }
        return finishedInCycle == 0 ? length : finishedInCycle
    }
}

enum FocusFormat {
    static func clock(_ seconds: Int, showsHours: Bool = false) -> String {
        let value = max(0, seconds)
        let hours = value / 3600
        let minutes = (value % 3600) / 60
        let secs = value % 60
        if showsHours || hours > 0 {
            return "\(hours):\(pad(minutes)):\(pad(secs))"
        }
        return "\(pad(minutes)):\(pad(secs))"
    }

    static func pad(_ value: Int) -> String {
        String(format: "%02d", value)
    }

    static func endClock(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle()
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits(amPM: .omitted))
        )
    }

    static func dateKey(_ date: Date = Date()) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    static func timeHHmm(_ date: Date = Date()) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
    }
}

/// 与网页端 `DistractionCause` 一一对应。
enum DistractionCause: String, Codable, CaseIterable, Identifiable, Sendable {
    case phone
    case mindWander = "mind_wander"
    case stuck
    case noise
    case fatigue

    var id: String { rawValue }

    var label: String {
        switch self {
        case .phone: return "手机冲动"
        case .mindWander: return "脑海杂念"
        case .stuck: return "题目卡壳"
        case .noise: return "环境噪音"
        case .fatigue: return "精力疲惫"
        }
    }

    var symbolName: String {
        switch self {
        case .phone: return "iphone.slash"
        case .mindWander: return "cloud"
        case .stuck: return "questionmark.circle"
        case .noise: return "speaker.wave.2"
        case .fatigue: return "moon.zzz"
        }
    }
}

// MARK: - iPhone <-> Apple Watch 同步模型

struct WatchTaskSummary: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var subject: String
    var startTime: String
    var duration: Int
    var completed: Bool
}

struct WatchWordSummary: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var word: String
    var phonetic: String
    var meaning: String
    var collocation: String
}

struct WatchSyncPayload: Codable, Equatable, Sendable {
    var date: String
    var completedFocusRounds: Int
    var todayFocusMinutes: Int
    var todayDistractions: Int
    var tasks: [WatchTaskSummary]
    var words: [WatchWordSummary]

    static let empty = WatchSyncPayload(
        date: FocusFormat.dateKey(),
        completedFocusRounds: 0,
        todayFocusMinutes: 0,
        todayDistractions: 0,
        tasks: [],
        words: []
    )
}

/// Watch -> iPhone 离线队列事件（与网页端 `WatchInboundEvent` 同构）。
struct WatchOutboundEvent: Codable, Sendable {
    var type: String // "focus_session" | "distraction" | "toggle_task"
    var id: String?
    var date: String?
    var time: String?
    var minutes: Int?
    var mode: String?
    var cause: String?
    var note: String?
    var taskId: String?
    var completedAt: String?
    var createdAt: String?
}

enum WatchMessageKeys {
    static let syncPayloadJson = "moxuSyncPayloadJson"
    static let outboundEventJson = "moxuOutboundEventJson"
}
