import SwiftUI
import WatchKit

/// 今日待办 + Lexstep 词阶翻面词卡（由 iPhone 墨序通过 WatchConnectivity 自动推送）。
struct WatchTodayView: View {
    @ObservedObject var manager: WatchFocusManager
    @State private var showWords = false
    @State private var wordIndex = 0
    @State private var flipped = false

    private var tasks: [WatchTaskSummary] { manager.syncPayload.tasks }
    private var words: [WatchWordSummary] { manager.syncPayload.words }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    showWords = false
                    WKInterfaceDevice.current().play(.click)
                } label: {
                    Text("待办 \(tasks.count)")
                        .font(.caption2.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(!showWords ? Color.moxuCoral : Color.moxuCardDark, in: Capsule())
                        .foregroundStyle(!showWords ? Color.moxuInk : Color.moxuCream)
                }
                .buttonStyle(.plain)

                Button {
                    showWords = true
                    WKInterfaceDevice.current().play(.click)
                } label: {
                    Text("词阶 \(words.count)")
                        .font(.caption2.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(showWords ? Color.moxuCoral : Color.moxuCardDark, in: Capsule())
                        .foregroundStyle(showWords ? Color.moxuInk : Color.moxuCream)
                }
                .buttonStyle(.plain)
            }

            if !showWords {
                if tasks.isEmpty {
                    emptyBox(title: "暂无今日待办", hint: "打开 iPhone 版墨序后自动同步今日计划")
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(tasks) { task in
                                Button {
                                    manager.toggleTask(task)
                                } label: {
                                    HStack(alignment: .top, spacing: 7) {
                                        Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                                            .font(.footnote)
                                            .foregroundStyle(task.completed ? Color.moxuSage : Color.moxuCoral)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(task.title)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(task.completed ? Color.moxuCream.opacity(0.45) : Color.moxuCream)
                                                .strikethrough(task.completed)
                                                .lineLimit(2)
                                            Text("\(task.subject) · \(task.startTime) · \(task.duration)m")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.moxuCream.opacity(0.55))
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(8)
                                    .background(Color.moxuCardDark, in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            } else {
                if words.isEmpty {
                    emptyBox(title: "词阶词卡待同步", hint: "在 iPhone 墨序打开一次即可推送今日新词")
                } else {
                    let safeIdx = wordIndex % words.count
                    let current = words[safeIdx]
                    VStack(spacing: 6) {
                        Button {
                            flipped.toggle()
                            WKInterfaceDevice.current().play(.click)
                        } label: {
                            VStack(spacing: 4) {
                                Text("\(safeIdx + 1) / \(words.count)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color.moxuCoral)
                                Text(current.word)
                                    .font(.system(.title3, design: .serif).weight(.bold))
                                    .foregroundStyle(Color.moxuCream)
                                    .minimumScaleFactor(0.65)
                                    .lineLimit(1)
                                if !current.phonetic.isEmpty {
                                    Text(current.phonetic)
                                        .font(.system(size: 10))
                                        .foregroundStyle(Color.moxuCream.opacity(0.65))
                                        .lineLimit(1)
                                }
                                if flipped {
                                    Divider().overlay(Color.moxuCream.opacity(0.15))
                                    Text(current.meaning)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(Color.moxuCream)
                                        .multilineTextAlignment(.center)
                                        .lineLimit(3)
                                    if !current.collocation.isEmpty {
                                        Text(current.collocation)
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color.moxuSage)
                                            .lineLimit(1)
                                    }
                                } else {
                                    Text("点按看释义")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Color.moxuCream.opacity(0.45))
                                        .padding(.top, 4)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 92)
                            .padding(8)
                            .background(Color.moxuCardDark, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 8) {
                            Button {
                                wordIndex = (safeIdx - 1 + words.count) % words.count
                                flipped = false
                                WKInterfaceDevice.current().play(.click)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .frame(maxWidth: .infinity, minHeight: 28)
                            }
                            .buttonStyle(.bordered)

                            Button {
                                wordIndex = (safeIdx + 1) % words.count
                                flipped = false
                                WKInterfaceDevice.current().play(.click)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .frame(maxWidth: .infinity, minHeight: 28)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.moxuCoral)
                            .foregroundStyle(Color.moxuInk)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private func emptyBox(title: String, hint: String) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 10)
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.moxuCream)
            Text(hint)
                .font(.caption2)
                .foregroundStyle(Color.moxuCream.opacity(0.62))
                .multilineTextAlignment(.center)
            Spacer(minLength: 10)
        }
        .padding(.horizontal, 8)
    }
}
