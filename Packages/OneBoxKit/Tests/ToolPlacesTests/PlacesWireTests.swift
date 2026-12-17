import Foundation
import Testing

@testable import ToolPlaces

/// 接口的线上形状：键名逐个对着后端 `api.go`、`names.go`、`search.go`，缺省值与「设备没写」的读法在这里钉住。
struct PlacesWireTests {
    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    @Test("地点表：版本、时区、地名进度、地点与每个条目的一行数字")
    func points() throws {
        let wire = try decode(
            PointsWire.self,
            """
            {"snapshot":9,"tz_offset":28800,"names_rev":4,"pending":2,"names_error":"没配 Key",
             "spots":[{"id":"a","name":"某处","district":"某区","city":"某市","lat":22.5,"lng":114.0,"count":3}],
             "points":[[1,22.5,114.0,1796000000,0,4032,3024,0,1,0]],"unknown":true}
            """)
        #expect(wire.snapshot == 9)
        #expect(wire.tzOffset == 28800)
        #expect(wire.namesRev == 4)
        #expect(wire.pending == 2)
        #expect(wire.namesError == "没配 Key")
        #expect(
            wire.spots == [SpotWire(id: "a", name: "某处", district: "某区", city: "某市", lat: 22.5, lng: 114.0, count: 3)])
        #expect(wire.points == [[1, 22.5, 114.0, 1_796_000_000, 0, 4032, 3024, 0, 1, 0]])
        #expect(wire.points[0].count == PointRow.count)
    }

    @Test("省略的字段取缺省：没起好名字的地点是空串，地名进度是 0")
    func pointsDefaults() throws {
        let wire = try decode(PointsWire.self, #"{"spots":[{"id":"x","lat":1,"lng":2}],"points":[]}"#)
        #expect(wire.snapshot == 0)
        #expect(wire.pending == 0)
        #expect(wire.namesError.isEmpty)
        let spot = try #require(wire.spots.first)
        #expect(spot.name.isEmpty)
        #expect(spot.district.isEmpty)
        #expect(spot.city.isEmpty)
        #expect(spot.count == 0)
    }

    @Test("搜索结果：编号、相似度与视频里命中的时间段；照片没有时间段")
    func search() throws {
        let wire = try decode(
            SearchWire.self,
            """
            {"total":2,"items":[
              {"id":104,"kind":"photo","taken_at":1,"score":0.41,"matched_ranges":[]},
              {"id":106,"score":0.38,"matched_ranges":[{"start_sec":2,"end_sec":5.5,"score":0.38}]},
              {"id":107}]}
            """)
        #expect(wire.total == 2)
        #expect(wire.items.map(\.id) == [104, 106, 107])
        #expect(wire.items[0].score == 0.41)
        #expect(wire.items[0].ranges.isEmpty)
        #expect(wire.items[1].ranges == [RangeWire(start: 2, end: 5.5, score: 0.38)])
        #expect(wire.items[2].score == 0)
        #expect(wire.items[2].ranges.isEmpty)
    }

    @Test("EXIF：设备没写的项是 null 或省略，读出来是 nil，不是 0")
    func infoWithMissingValues() throws {
        let wire = try decode(
            InfoWire.self,
            #"""
            {"source_ext":"mov","source_size":123,
             "exif":{"make":"Apple","f_number":null,"iso":null,"width":1920,"height":1080}}
            """#)
        #expect(wire.sourceExt == "mov")
        #expect(wire.sourceSize == 123)
        #expect(wire.exif.make == "Apple")
        #expect(wire.exif.fNumber == nil)
        #expect(wire.exif.iso == nil)
        #expect(wire.exif.exposure == nil)
        #expect(wire.exif.focalLength35 == nil)
        #expect(wire.exif.width == 1920)
    }

    @Test("EXIF 整个缺失也能读：当作什么都没写")
    func infoWithoutExif() throws {
        let wire = try decode(InfoWire.self, #"{"source_ext":"jpg","source_size":5}"#)
        #expect(wire.exif == ExifWire())
    }

    @Test(
        "机型是「厂商 型号」；型号里已带着厂商名就不重复",
        arguments: [
            ("Apple", "iPhone 16 Pro Max", "Apple iPhone 16 Pro Max"),
            ("NIKON CORPORATION", "NIKON D750", "NIKON D750"),
            ("Canon", "Canon EOS R6", "Canon EOS R6"),
            ("SONY", "ILCE-7M4", "SONY ILCE-7M4"),
            ("", "Pixel 9", "Pixel 9"),
            ("Apple", "", "Apple"),
            ("", "", ""),
        ])
    func cameraName(make: String, model: String, expected: String) {
        let info = ExifInfo(wire: InfoWire(sourceExt: "jpg", sourceSize: 1, exif: ExifWire(make: make, model: model)))
        #expect(info.camera == expected)
    }

    @Test("整理成卡片用的读数：格式取扩展名的大写，数字原样带过来")
    func exifInfoFromWire() {
        let info = ExifInfo(
            wire: InfoWire(
                sourceExt: "heic", sourceSize: 2_516_582,
                exif: ExifWire(
                    make: "Apple", model: "iPhone 16 Pro Max", lens: " 主相机 ", fNumber: 1.78, exposure: 1.0 / 120,
                    iso: 80,
                    focalLength: 6.765, focalLength35: 24, exposureBias: -0.7, width: 4032, height: 3024)))
        #expect(info.format == "HEIC")
        #expect(info.lens == "主相机")
        #expect(info.aperture == 1.78)
        #expect(info.iso == 80)
        #expect(info.focalLength == 6.765)
        #expect(info.focalLength35 == 24)
        #expect(info.exposureBias == -0.7)
        #expect(info.width == 4032 && info.height == 3024)
        #expect(info.fileSize == 2_516_582)
        #expect(info.displayFocalLength == 24)
    }
}
