import OneBoxCore
import Testing

@testable import OneBoxDesign

@Test("设计层的应用名转自 Core，不另写一份")
func designTakesAppNameFromCore() {
    #expect(OneBoxDesign.appName == OneBoxCore.appName)
}
