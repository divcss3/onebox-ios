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
        #expect(SettingLayout.width(for: "agent.deepseek_model") == .medium)
        #expect(SettingLayout.width(for: "agent.deepseek_api_key") == .full)
    }

    @Test("窄、中两档的短值是标签在左的一行，其余标签在上")
    func placementFollowsTheTier() {
        #expect(
            SettingLayout.placement(for: "backup.interval_hours")
                == .inline(boxWidth: SettingLayout.narrowBoxWidth))
        #expect(
            SettingLayout.placement(for: "agent.deepseek_model")
                == .inline(boxWidth: SettingLayout.mediumBoxWidth))
        #expect(SettingLayout.placement(for: "agent.deepseek_api_key") == .stacked)
        #expect(SettingLayout.placement(for: "未登记的键") == .stacked)
    }

    @Test("密钥一律标签在上，值要整串看得见")
    func secretsAreStacked() {
        #expect(SettingLayout.placement(for: "bark.device_key", isSecret: true) == .stacked)
        #expect(SettingLayout.placement(for: "meter.mqtt_password", isSecret: true) == .stacked)
        #expect(
            SettingLayout.placement(for: "meter.mqtt_username", isSecret: false)
                == .inline(boxWidth: SettingLayout.mediumBoxWidth))
    }

    @Test("窄档的框比中档窄")
    func narrowBoxIsNarrowerThanMedium() {
        #expect(SettingLayout.narrowBoxWidth < SettingLayout.mediumBoxWidth)
    }
}
