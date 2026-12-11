import CoreGraphics
import Foundation
import ImageIO
import OneBoxDesign
import OneBoxTestSupport
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers

@testable import ToolWeizhang

/// 车牌图交给服务器之前统一成 JPEG：服务器读不了 HEIC，也不该收一张几千万像素的原图。
struct PlateImageTests {
    /// size 读出一份图片数据的像素宽高。
    private func size(of data: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return (
            try #require(properties[kCGImagePropertyPixelWidth] as? Int),
            try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        )
    }

    /// blank 造一张纯色的图；`orientation` 非空时写进 EXIF 方向（存的像素不转，由读图的人按方向摆正）。
    private func blank(width: Int, height: Int, orientation: Int? = nil) throws -> Data {
        // 一点一像素：默认按屏幕的倍率画，4000 点宽的图会有 12000 像素。
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image {
            context in
            // 画什么颜色无所谓，只要整张图是同一块色；取个 Token，免得出现不属于设计系统的颜色。
            UIColor(Token.accent).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let cgImage = try #require(image.cgImage)
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    @Test("PNG 转成 JPEG，小图保持原来的大小")
    func convertsAPNGWithoutEnlargingIt() throws {
        let png = try Data(contentsOf: Fixture.url("weizhang/sample-plate.png"))

        let prepared = try PlateImage.prepare(png)

        #expect(prepared.contentType == "image/jpeg")
        #expect(prepared.data.prefix(2) == Data([0xFF, 0xD8]))
        let measured = try size(of: prepared.data)
        #expect(measured.width == 240)
        #expect(measured.height == 80)
    }

    @Test("太大的图按最长边缩到 2048，长宽比不变")
    func shrinksAHugeImage() throws {
        let prepared = try PlateImage.prepare(blank(width: 4000, height: 1000))

        let measured = try size(of: prepared.data)
        #expect(measured.width == PlateImage.maxSide)
        #expect(measured.height == 512)
    }

    @Test("照片自带的方向要摆正：手机竖着拍的图存的是横的，带着方向的标记")
    func appliesTheCameraOrientation() throws {
        // 方向 6：顺时针转 90° 才是正的，摆正之后宽高对调。
        let prepared = try PlateImage.prepare(blank(width: 200, height: 100, orientation: 6))

        let measured = try size(of: prepared.data)
        #expect(measured.width == 100)
        #expect(measured.height == 200)
    }

    @Test("不是图片的数据读不出来")
    func refusesWhatIsNotAnImage() {
        #expect(throws: PlateImage.Unreadable.self) { _ = try PlateImage.prepare(Data("不是图片".utf8)) }
        #expect(throws: PlateImage.Unreadable.self) { _ = try PlateImage.prepare(Data()) }
    }
}
