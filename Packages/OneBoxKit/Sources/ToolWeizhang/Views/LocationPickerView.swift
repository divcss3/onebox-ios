import OneBoxDesign
import SwiftUI

/// LocationPickerView 是「违法位置」卡片里的内容，对应 Web `LocationPicker.vue`：地图加一行说明（定位中、提示点地图、点中位置的地址）。
/// 没配腾讯地图的 Key 就画不出地图，改成一句说明。
struct LocationPickerView: View {
    let editor: ReportEditorModel
    let map: MapPickerModel
    /// ready 是服务器说的「腾讯地图的 Key 已经配好」。
    let ready: Bool

    var body: some View {
        if ready {
            let caption = WeizhangPresentation.locationCaption(place: editor.place, locating: editor.locating)
            VStack(alignment: .leading, spacing: Spacing.md) {
                MapPickerView(model: map)
                Text(caption.text)
                    .font(Typography.rowTitle)
                    .foregroundStyle(caption.isMuted ? .inkSoft : .ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("weizhang.location.caption")
                    // 对应 Web 说明行的 `aria-live="polite"`：位置查到了，用读屏软件的人不用再去找这一行。
                    .onChange(of: caption.text) { _, text in
                        AccessibilityNotification.Announcement(text).post()
                    }
            }
        } else {
            Text(WeizhangMessages.mapUnavailable)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Token.shade.opacity(0.04), in: .rect(cornerRadius: Radius.control))
                .accessibilityIdentifier("weizhang.location.unavailable")
        }
    }
}
