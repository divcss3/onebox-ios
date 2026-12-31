import Foundation
import OneBoxCore
import Testing

@testable import ToolFiles

struct FilesEditingTests {
    @Test("只有 text/plain 且没超过上限的文件可以编辑")
    func editableRules() {
        #expect(FilesEditing.isEditable(sampleTextFile(1)))
        let mixedCase = FileItem(
            id: 2, name: "a2.txt", originalName: "n.txt", size: 5,
            contentType: " TEXT/PLAIN ; charset=UTF-8", createdAt: "2026-12-01T00:00:00Z")
        #expect(FilesEditing.isEditable(mixedCase))
        #expect(!FilesEditing.isEditable(sampleFile(1)))
        #expect(
            !FilesEditing.isEditable(
                FileItem(
                    id: 3, name: "a3.txt", originalName: "n.txt", size: 5,
                    contentType: "text/html; charset=utf-8", createdAt: "2026-12-01T00:00:00Z")))
        #expect(FilesEditing.isEditable(sampleTextFile(4, size: Timeouts.maxEditBytes)))
        #expect(!FilesEditing.isEditable(sampleTextFile(5, size: Timeouts.maxEditBytes + 1)))
    }

    @Test("大小按 UTF-8 字节数判断，不能超过 5 MB")
    func byteLimit() {
        #expect(!FilesEditing.isTooLarge(String(repeating: "a", count: Timeouts.maxEditBytes)))
        #expect(FilesEditing.isTooLarge(String(repeating: "a", count: Timeouts.maxEditBytes + 1)))
        // 一个汉字占三个字节：字符数不到 5 MB，字节数已经超了。
        #expect(FilesEditing.isTooLarge(String(repeating: "汉", count: 1_666_667)))
    }
}
