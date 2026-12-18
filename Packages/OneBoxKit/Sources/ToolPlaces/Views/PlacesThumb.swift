import OneBoxDesign
import SwiftUI
import UIKit

/// PlacesThumb 显示一个条目的缩略图：裁满所在的框，取到之前是一块淡底。图经 `PlacesImages` 带凭据取并缓存，
/// 内存里已有的第一帧就画出来，网格滚动时不闪。大小与圆角由调用方用 `.frame`、`.clipShape` 决定。
struct PlacesThumb: View {
    let item: MediaItem

    @Environment(PlacesModel.self) private var model
    /// loaded 是异步取到的图，连同它是哪一张的：视图被复用去画别的条目时（见 `KeyedSlot`），旧图不会被拿来画。
    @State private var loaded: KeyedSlot<UIImage>?

    var body: some View {
        let picture = model.images?.cachedThumb(item) ?? loaded?.value(for: item.thumbKey)
        Token.shade.opacity(0.08)
            .overlay {
                if let picture {
                    Image(uiImage: picture).resizable().scaledToFill()
                }
            }
            .clipped()
            .task(id: item.thumbKey) {
                guard model.images?.cachedThumb(item) == nil else { return }
                guard let image = await model.images?.thumb(item), !Task.isCancelled else { return }
                loaded = KeyedSlot(key: item.thumbKey, value: image)
            }
            .accessibilityHidden(true)
    }
}
