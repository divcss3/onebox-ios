import SwiftUI

/// MarkTimeText 写一个北京时间（`2026-12-07 22:30:25`）。字放得很大时一行放不下，日期与时刻分成两行写：
/// 否则系统会在日期的连字符处把它拦腰折断（`2026-12-` / `07`）。读屏仍然读完整的一句。
struct MarkTimeText: View {
    let time: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize, let space = time.firstIndex(of: " ") {
            VStack(alignment: .leading, spacing: 0) {
                Text(time[..<space])
                Text(time[time.index(after: space)...])
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(time)
        } else {
            Text(time)
        }
    }
}
