import Testing

@testable import ToolWeizhang

/// 带插值的文案不在 `scripts/ios-app-strings.test.mjs` 的检查范围里，这里把它们的最终读法钉住（与 Web 的写法逐字一致）。
@Suite("违章举报的文案")
struct WeizhangMessagesTests {
    @Test("三类记录各有自己的「没有」，不认识的状态码什么也不说")
    func recordsEmpty() {
        #expect(WeizhangMessages.recordsEmpty(status: "0") == "没有受理中的举报。")
        #expect(WeizhangMessages.recordsEmpty(status: "3") == "没有审核通过的举报。")
        #expect(WeizhangMessages.recordsEmpty(status: "4") == "没有审核未通过的举报。")
        #expect(WeizhangMessages.recordsEmpty(status: "9") == nil)
        #expect(WeizhangMessages.recordsEmpty(status: "") == nil)
    }

    @Test("记录列表上的几句话")
    func recordLines() {
        #expect(WeizhangMessages.recordsTotal(13) == "共 13 条")
        #expect(WeizhangMessages.recordsTotal(0) == "共 0 条")
        #expect(WeizhangMessages.recordsMoreFailure("上游暂时连不上，请稍后重试") == "加载更多失败：上游暂时连不上，请稍后重试")
        #expect(WeizhangMessages.reportedAt("2026-12-06 09:30:12") == "举报时间 2026-12-06 09:30:12")
        #expect(WeizhangMessages.reportNumber("FX1") == "举报编号 FX1")
        #expect(WeizhangMessages.queryCode("Q1") == "查询码 Q1")
        #expect(WeizhangMessages.failureReason("示例原因") == "未通过原因：示例原因")
    }

    @Test("卡片上的按钮名与读屏时的完整说法（带上车牌，免得几张卡片的按钮分不清）")
    func rowActionLines() {
        #expect(WeizhangMessages.viewDetailLabel(plate: "粤B11111") == "查看详情 粤B11111")
        #expect(WeizhangMessages.cancelSubmitLabel(plate: "粤B11111") == "取消举报 粤B11111")
        #expect(WeizhangMessages.cancelDeleteLabel(plate: "粤B11111") == "取消删除 粤B11111")
        #expect(WeizhangMessages.actionLabel(WeizhangMessages.submitNow, plate: "粤B11111") == "立即举报 粤B11111")
        #expect(WeizhangMessages.actionLabel(WeizhangMessages.confirmDelete, plate: "粤B11111") == "确认删除 粤B11111")
    }

    @Test("详情里几项值的写法")
    func detailLines() {
        #expect(WeizhangMessages.detailTitle(plate: "粤B11111", type: "变道不打灯") == "粤B11111 · 变道不打灯")
        #expect(WeizhangMessages.detailPlateValue(plate: "粤B11111", type: "小型汽车号牌") == "粤B11111（小型汽车号牌）")
        #expect(
            WeizhangMessages.detailClipValue(start: "0:03.0", end: "0:14.5", span: "11.5 秒")
                == "0:03.0 至 0:14.5（11.5 秒）")
        #expect(WeizhangMessages.detailSourceValue(name: "DRIVE0001.MP4", size: "5 MB") == "DRIVE0001.MP4（5 MB）")
    }

    @Test("打点记录弹层上的几句话")
    func marksLines() {
        #expect(WeizhangMessages.marksCount(3) == "共 3 条")
        #expect(WeizhangMessages.marksCleared(3) == "已清空 3 条")
        #expect(WeizhangMessages.marksConfirmClear(3) == "确认清空 3 条")
        #expect(WeizhangMessages.marksDeleteLabel("2026-12-08 10:00:00") == "删除 2026-12-08 10:00:00")
    }

    @Test("设备蓝牙上的几句话：设备描述、清空确认与每种上报结果")
    func deviceLines() {
        #expect(WeizhangMessages.deviceConnected("Weizhang-C5") == "已连接 Weizhang-C5")
        #expect(
            WeizhangMessages.deviceInfo(id: "AA:BB:CC:DD:EE:FF", count: 3, capacity: 100, unknown: 0)
                == "设备 AA:BB:CC:DD:EE:FF · 共 3 / 100 条")
        #expect(
            WeizhangMessages.deviceInfo(id: "AA:BB:CC:DD:EE:FF", count: 3, capacity: 100, unknown: 1)
                == "设备 AA:BB:CC:DD:EE:FF · 共 3 / 100 条，1 条时间未知")
        #expect(WeizhangMessages.deviceConfirmClear(3) == "设备上的 3 条记录会被删除，没上报的将丢失，不能恢复。")
        #expect(WeizhangMessages.deviceConfirmClearButton(3) == "确认清空 3 条")
        #expect(WeizhangMessages.deviceDeleteLabel(2) == "从设备上删除 #2")
        #expect(WeizhangMessages.deviceCleared(3) == "已清空设备上的 3 条记录")
        #expect(
            WeizhangMessages.deviceReported(uploaded: 3, duplicated: 0, removed: 3) == "已上报 3 条，已从设备删除 3 条")
        #expect(
            WeizhangMessages.deviceReported(uploaded: 3, duplicated: 2, removed: 3)
                == "已上报 3 条（其中 2 条云端已有），已从设备删除 3 条")
        #expect(WeizhangMessages.deviceReportFailure("口令对不上") == "后面的没报成：口令对不上，仍留在设备上")
        #expect(WeizhangMessages.deviceReportLeftover(20) == "还有 20 条留在设备上，再点一次继续上报")
        #expect(
            WeizhangMessages.deviceReportSkipped(1) == "另有 1 条时间未知没有上报，仍留在设备上（设备对过时之后再按的才有时间）")
        #expect(
            WeizhangMessages.deviceAllUnknown(2) == "设备上 2 条记录的时间都未知，没有可上报的（设备对过时之后再按的才有时间）")
        #expect(
            WeizhangMessages.deviceUploadedNotDeleted(uploaded: 3, reason: "蓝牙已断开")
                == "已上报 3 条，但从设备上删除时失败（蓝牙已断开）。再上报一次即可，云端会自动去重")
    }

    @Test("选视频、上传与识别的几句话")
    func intakeLines() {
        #expect(WeizhangMessages.videoTooLarge(gigabytes: 2) == "视频太大了，最大 2 GB")
        #expect(
            WeizhangMessages.uploadProgress(percent: 45, sent: "3.6 MB", total: "8 MB") == "45%（3.6 MB / 8 MB）")
        #expect(WeizhangMessages.ocrRead("E113.5000 N22.5000") == "OCR 读到：E113.5000 N22.5000")
        #expect(WeizhangMessages.readoutPlaceValue(lng: "113.5", lat: "22.5") == "经度 113.5，纬度 22.5")
        #expect(WeizhangMessages.videoErrorCode("-11828") == "（系统错误码 -11828）")
    }
}
