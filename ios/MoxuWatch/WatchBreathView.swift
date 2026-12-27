import Combine
import SwiftUI
import WatchKit

private enum WatchBreathProtocol: String, CaseIterable, Identifiable {
    case calm426
    case box4444
    case sigh316

    var id: String { rawValue }

    var name: String {
        switch self {
        case .calm426: return "4-2-6 降噪"
        case .box4444: return "4-4-4-4 箱式"
        case .sigh316: return "双吸叹气法"
        }
    }

    var badge: String {
        switch self {
        case .calm426: return "4·2·6"
        case .box4444: return "4·4·4·4"
        case .sigh316: return "3+1·6"
        }
    }

    var phases: [(label: String, seconds: Int, scale: CGFloat, haptic: WKHapticType, isCalm: Bool)] {
        switch self {
        case .calm426:
            return [
                ("缓缓吸气", 4, 1.0, .directionUp, false),
                ("轻停片刻", 2, 1.0, .click, false),
                ("慢慢呼气", 6, 0.56, .directionDown, true),
            ]
        case .box4444:
            return [
                ("平稳吸气", 4, 1.0, .directionUp, false),
                ("满肺停留", 4, 1.0, .click, false),
                ("平稳呼气", 4, 0.56, .directionDown, true),
                ("空肺留白", 4, 0.56, .click, true),
            ]
        case .sigh316:
            return [
                ("鼻腔深吸", 3, 0.88, .directionUp, false),
                ("快速补吸", 1, 1.04, .start, false),
                ("长长叹出", 6, 0.54, .directionDown, true),
            ]
        }
    }
}

/// 静音触感呼吸页：闭眼或教室晚自习也能纯靠手腕震动跟节奏。
struct WatchBreathView: View {
    @State private var selectedProtocol: WatchBreathProtocol = .calm426
    @State private var isRunning = false
    @State private var elapsed = 0
    @State private var lastPhaseIndex = -1

    private let totalSeconds = 120
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var currentStep: (index: Int, label: String, remain: Int, scale: CGFloat, haptic: WKHapticType, isCalm: Bool) {
        let phases = selectedProtocol.phases
        let cycle = phases.reduce(0) { $0 + $1.seconds }
        let mod = elapsed % max(1, cycle)
        var acc = 0
        for (idx, item) in phases.enumerated() {
            if mod < acc + item.seconds {
                return (idx, item.label, acc + item.seconds - mod, item.scale, item.haptic, item.isCalm)
            }
            acc += item.seconds
        }
        let first = phases[0]
        return (0, first.label, first.seconds, first.scale, first.haptic, first.isCalm)
    }

    var body: some View {
        VStack(spacing: 8) {
            Button {
                guard !isRunning else { return }
                let all = WatchBreathProtocol.allCases
                let idx = all.firstIndex(of: selectedProtocol) ?? 0
                selectedProtocol = all[(idx + 1) % all.count]
                WKInterfaceDevice.current().play(.click)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "wind")
                        .font(.caption2)
                    Text(selectedProtocol.name)
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(Color.moxuCoral)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.moxuCardDark, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isRunning)

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                (currentStep.isCalm ? Color.moxuSage : Color.moxuCoral).opacity(0.45),
                                Color.moxuCoral.opacity(0.08),
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: 52
                        )
                    )
                    .frame(width: 94, height: 94)
                    .scaleEffect(isRunning ? currentStep.scale : 0.72)
                    .animation(.easeInOut(duration: 1.6), value: isRunning ? currentStep.scale : 0.72)

                VStack(spacing: 2) {
                    Text(isRunning ? currentStep.label : selectedProtocol.badge)
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundStyle(Color.moxuCream)
                    Text(isRunning ? "\(currentStep.remain)s" : "2 分钟")
                        .font(.system(.caption2, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.moxuCream.opacity(0.72))
                }
            }
            .frame(height: 98)

            Button {
                if isRunning {
                    isRunning = false
                    elapsed = 0
                    lastPhaseIndex = -1
                    WKInterfaceDevice.current().play(.stop)
                } else {
                    elapsed = 0
                    lastPhaseIndex = 0
                    isRunning = true
                    WKInterfaceDevice.current().play(selectedProtocol.phases[0].haptic)
                }
            } label: {
                Label(
                    isRunning ? "结束 (\(FocusFormat.clock(totalSeconds - elapsed)))" : "静音震动呼吸",
                    systemImage: isRunning ? "stop.fill" : "play.fill"
                )
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(isRunning ? Color.moxuSage : Color.moxuCoral)
            .foregroundStyle(Color.moxuInk)
        }
        .padding(.horizontal, 6)
        .onReceive(ticker) { _ in
            guard isRunning else { return }
            let next = elapsed + 1
            if next >= totalSeconds {
                isRunning = false
                elapsed = 0
                lastPhaseIndex = -1
                WKInterfaceDevice.current().play(.success)
                return
            }
            elapsed = next
            let step = currentStep
            if step.index != lastPhaseIndex {
                lastPhaseIndex = step.index
                WKInterfaceDevice.current().play(step.haptic)
            }
        }
    }
}
