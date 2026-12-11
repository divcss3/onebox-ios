import Testing

@testable import OneBoxCore

@Test("应用名是 OneBox")
func appNameIsOneBox() {
    #expect(OneBoxCore.appName == "OneBox")
}
