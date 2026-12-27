import SwiftUI

/// 一键走神拉回页：不掏手机，抬腕点一下把注意力温柔拉回当下，并自动排队同步到墨序诊断页。
struct WatchDistractionView: View {
    @ObservedObject var manager: WatchFocusManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("走神拉回")
                        .font(.headline)
                        .foregroundStyle(Color.moxuCream)
                    Spacer()
                    Text("今日 \(manager.distractionCountToday) 次")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.moxuCoral)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.moxuCardDark, in: Capsule())
                }

                Text("觉察走神点一下，自动写入墨序诊断")
                    .font(.caption2)
                    .foregroundStyle(Color.moxuCream.opacity(0.65))

                ForEach(DistractionCause.allCases) { cause in
                    Button {
                        manager.recordDistraction(cause: cause)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: cause.symbolName)
                                .font(.footnote)
                                .foregroundStyle(Color.moxuCoral)
                                .frame(width: 20)
                            Text(cause.label)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Color.moxuCream)
                            Spacer()
                            Text("+1")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.moxuSage)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.moxuCardDark, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 12)
        }
    }
}
