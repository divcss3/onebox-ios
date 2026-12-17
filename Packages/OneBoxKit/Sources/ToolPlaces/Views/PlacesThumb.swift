import OneBoxDesign
import SwiftUI
import UIKit

/// PlacesThumb 显示一个条目的缩略图：裁满所在的框，取到之前是一块淡底。图经 `PlacesImages` 带凭据取并缓存，
/// 内存里已有的第一帧就画出来，网格滚动时不闪。大小与圆角由调用方用 `.frame`、`.clipShape` 决定。
struct PlacesThumb: View {
    let item: MediaItem

    @Environment(PlacesModel.self) private var model
    @State private var loaded: UIImage?

    var body: some View {
        let picture = loaded ?? model.images?.cachedThumb(item)
        Token.shade.opacity(0.08)
            .overlay {
                if let picture {
                    Image(uiImage: picture).resizable().scaledToFill()
                }
            }
            .clipped()
            .task(id: item.id) {
                guard model.images?.cachedThumb(item) == nil else { return }
                loaded = await model.images?.thumb(item)
            }
            .accessibilityHidden(true)
    }
}
