import Testing

@testable import ToolSystem

struct SettingLayoutTests {
    @Test("目录里每个键都有档位")
    func everyCatalogKeyHasWidth() {
        for key in SettingLayout.catalogSettingKeys {
            let width = SettingLayout.width(for: key)
            #expect(width == .narrow || width == .medium || width == .full)
        }
    }

    @Test("已知的窄档与中档")
    func knownTiers() {
        #expect(SettingLayout.width(for: "backup.interval_hours") == .narrow)
        #expect(SettingLayout.width(for: "deepseek.model") == .medium)
        #expect(SettingLayout.width(for: "deepseek.api_key") == .full)
    }
}
