import SwiftUI

/// MarkTimeText 写一个北京时间（`2026-12-07 22:30:25`）。
struct MarkTimeText: View {
    let time: String

    var body: some View {
        Text(time)
    }
}
