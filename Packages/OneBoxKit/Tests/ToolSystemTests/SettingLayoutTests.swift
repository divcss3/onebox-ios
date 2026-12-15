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

    @Test("窄、中两档的短值是标签在左的一行，其余标签在上")
    func placementFollowsTheTier() {
        #expect(
            SettingLayout.placement(for: "backup.interval_hours", isListed: false)
                == .inline(boxWidth: SettingLayout.narrowBoxWidth))
        #expect(
            SettingLayout.placement(for: "deepseek.model", isListed: false)
                == .inline(boxWidth: SettingLayout.mediumBoxWidth))
        #expect(SettingLayout.placement(for: "deepseek.api_key", isListed: false) == .stacked)
        #expect(SettingLayout.placement(for: "未登记的键", isListed: false) == .stacked)
    }

    @Test("带候选项的字段一律标签在上，框里要给菜单箭头与长名字留位置")
    func listedFieldsAreStacked() {
        #expect(SettingLayout.placement(for: "openrouter.model", isListed: true) == .stacked)
        #expect(SettingLayout.placement(for: "backup.interval_hours", isListed: true) == .stacked)
    }

    @Test("密钥一律标签在上，值要整串看得见")
    func secretsAreStacked() {
        #expect(SettingLayout.placement(for: "bark.device_key", isListed: false, isSecret: true) == .stacked)
        #expect(SettingLayout.placement(for: "meter.mqtt_password", isListed: false, isSecret: true) == .stacked)
        #expect(
            SettingLayout.placement(for: "meter.mqtt_username", isListed: false, isSecret: false)
                == .inline(boxWidth: SettingLayout.mediumBoxWidth))
    }

    @Test("窄档的框比中档窄")
    func narrowBoxIsNarrowerThanMedium() {
        #expect(SettingLayout.narrowBoxWidth < SettingLayout.mediumBoxWidth)
    }
}
