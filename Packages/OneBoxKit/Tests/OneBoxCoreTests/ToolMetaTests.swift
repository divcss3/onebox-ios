import Testing

@testable import OneBoxCore

private func files(
    id: String = "files",
    title: String = "文件管理",
    requiresAuth: Bool = true,
    superOnly: Bool = false,
    landing: Bool = false
) -> ToolMeta {
    ToolMeta(id: id, title: title, requiresAuth: requiresAuth, superOnly: superOnly, landing: landing)
}

@Test("ToolMeta 的每个字段都参与相等比较")
func toolMetaComparesEveryField() {
    #expect(files() == files())
    #expect(files() != files(id: "system"))
    #expect(files() != files(title: "系统管理"))
    #expect(files() != files(requiresAuth: false))
    #expect(files() != files(superOnly: true))
    #expect(files() != files(landing: true))
}

@Test("ToolMeta 以 id 作为标识")
func toolMetaIsIdentifiedByItsID() {
    #expect(files().id == "files")
}
