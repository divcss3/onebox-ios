import Testing

@testable import OneBoxTestSupport

@Test("夹具目录名与工程里的资源文件夹同名")
func fixturesFolderNameMatchesProject() {
    #expect(OneBoxTestSupport.fixturesFolderName == "Fixtures")
}
