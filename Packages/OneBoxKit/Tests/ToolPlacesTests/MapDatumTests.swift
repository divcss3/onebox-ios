import Foundation
import Testing

@testable import ToolPlaces

struct MapDatumTests {
    private struct City: Sendable {
        let name: String
        let latitude: Double
        let longitude: Double
    }

    private static func city(_ name: String, _ latitude: Double, _ longitude: Double) -> City {
        City(name: name, latitude: latitude, longitude: longitude)
    }

    /// mainland 是大陆各处的城市与景点，地图上都要用火星坐标。
    private static let mainland = [
        city("北京", 39.9042, 116.4074),
        city("上海", 31.2304, 121.4737),
        city("深圳福田", 22.5431, 114.0579),
        city("深圳光明", 22.7333, 113.9278),
        city("深圳大鹏", 22.59, 114.5),
        city("深圳蛇口", 22.4817, 113.9186),
        city("深圳罗湖", 22.5483, 114.1236),
        city("深圳盐田", 22.5934, 114.2866),
        city("深圳皇岗口岸", 22.5159, 114.0645),
        city("深圳湾公园", 22.5106, 113.9506),
        city("深圳南澳", 22.5333, 114.5167),
        city("广州", 23.1291, 113.2644),
        city("珠海拱北", 22.221, 113.553),
        city("珠海横琴", 22.13, 113.54),
        city("珠海香洲", 22.2711, 113.5767),
        city("东莞", 23.0207, 113.7518),
        city("惠州", 23.1115, 114.4158),
        city("成都", 30.5728, 104.0668),
        city("拉萨", 29.652, 91.1721),
        city("乌鲁木齐", 43.8256, 87.6168),
        city("喀什", 39.4677, 75.9938),
        city("哈尔滨", 45.8038, 126.535),
        city("漠河", 53.4719, 122.3382),
        city("昆明", 25.0389, 102.7183),
        city("格尔木", 36.4, 94.9),
        city("丹东", 40.1243, 124.3947),
        city("瑞丽", 24.0125, 97.8517),
        city("凭祥", 22.0942, 106.7551),
        city("满洲里", 49.5978, 117.3786),
        city("南京", 32.0603, 118.7969),
        city("青岛", 36.0671, 120.3826),
        city("大连", 38.914, 121.6147),
        city("厦门", 24.4798, 118.0894),
        city("鼓浪屿", 24.4467, 118.0661),
        city("汕头", 23.3541, 116.6819),
        city("舟山", 29.9853, 122.2072),
        city("北海", 21.4733, 109.1192),
        city("三亚", 18.2528, 109.5119),
        city("海口", 20.0444, 110.1999),
    ]

    /// elsewhere 是香港、澳门、台湾与境外：Apple 地图在这些地方用 WGS-84，不能偏移。
    private static let elsewhere = [
        city("香港中环", 22.2819, 114.1583),
        city("香港尖沙咀", 22.2988, 114.1722),
        city("香港迪士尼", 22.3129, 114.0413),
        city("香港元朗", 22.4445, 114.0222),
        city("香港上水", 22.5017, 114.1281),
        city("香港西贡", 22.3814, 114.2703),
        city("香港赤鱲角机场", 22.308, 113.9185),
        city("澳门半岛", 22.1987, 113.5439),
        city("澳门氹仔", 22.1566, 113.5596),
        city("澳门路环", 22.1155, 113.5593),
        city("台北", 25.033, 121.5654),
        city("高雄", 22.6273, 120.3014),
        city("花莲", 23.9772, 121.6044),
        city("东京", 35.6762, 139.6503),
        city("福冈", 33.5902, 130.4017),
        city("首尔", 37.5665, 126.978),
        city("釜山", 35.1796, 129.0756),
        city("平壤", 39.0392, 125.7625),
        city("海参崴", 43.1155, 131.8855),
        city("河内", 21.0278, 105.8342),
        city("清迈", 18.7883, 98.9853),
        city("曼谷", 13.7563, 100.5018),
        city("万象", 17.9757, 102.6331),
        city("密支那", 25.3833, 97.4),
        city("加德满都", 27.7172, 85.324),
        city("乌兰巴托", 47.8864, 106.9057),
        city("阿拉木图", 43.222, 76.8512),
        city("比什凯克", 42.8746, 74.5698),
        city("马尼拉", 14.5995, 120.9842),
        city("那霸", 26.2124, 127.6809),
        city("新加坡", 1.3521, 103.8198),
        city("巴黎", 48.8566, 2.3522),
        city("纽约", 40.7128, -74.006),
    ]

    @Test("火星坐标的算法与后端 places/gcj.go 一致")
    func gcj02MatchesTheBackend() {
        let cases: [(latitude: Double, longitude: Double, mapLatitude: Double, mapLongitude: Double)] = [
            (39.9075, 116.3913, 39.908901276, 116.397541182),
            (22.54, 113.93, 22.536964143, 113.934864066),
            (22.76, 114.18, 22.757256482, 114.184966601),
            (36.4, 94.9, 36.399516311, 94.900886984),
            // 这个函数只认外框、不认国界：日本九州落在框里，照样被偏移；该不该换由 `mapCoordinate` 判断。
            (33.5902, 130.4017, 33.589129989, 130.407591418),
        ]
        for item in cases {
            let result = MapDatum.gcj02(latitude: item.latitude, longitude: item.longitude)
            #expect(abs(result.latitude - item.mapLatitude) < 1e-8, "\(item.latitude), \(item.longitude)")
            #expect(abs(result.longitude - item.mapLongitude) < 1e-8, "\(item.latitude), \(item.longitude)")
        }
        let tokyo = MapDatum.gcj02(latitude: 35.6762, longitude: 139.6503)
        #expect(tokyo.latitude == 35.6762 && tokyo.longitude == 139.6503)
    }

    @Test("深圳一带照片的坐标与地图上该摆的位置相差约 600 米，这就是气泡「偏移」的来由")
    func shenzhenOffsetIsAboutSixHundredMeters() {
        let wgs = (latitude: 22.73, longitude: 113.93)
        let onMap = MapDatum.mapCoordinate(latitude: wgs.latitude, longitude: wgs.longitude)
        let north = (onMap.latitude - wgs.latitude) * 111_320
        let east = (onMap.longitude - wgs.longitude) * 111_320 * cos(wgs.latitude * .pi / 180)
        let meters = (north * north + east * east).squareRoot()
        #expect(meters > 550 && meters < 650, "偏出 \(meters) 米")
    }

    @Test("中国大陆的城市与景点都按火星坐标摆")
    func mainlandCitiesAreShifted() {
        let wrong = Self.mainland.filter {
            !MapDatum.isMainlandChina(latitude: $0.latitude, longitude: $0.longitude)
        }
        #expect(wrong.isEmpty, "被当成了大陆之外：\(wrong.map(\.name))")
        for spot in Self.mainland {
            let onMap = MapDatum.mapCoordinate(latitude: spot.latitude, longitude: spot.longitude)
            #expect(onMap.latitude != spot.latitude && onMap.longitude != spot.longitude, "\(spot.name) 没有偏移")
        }
    }

    @Test("香港、澳门、台湾与境外原样返回，不偏移")
    func elsewhereIsUntouched() {
        let wrong = Self.elsewhere.filter {
            MapDatum.isMainlandChina(latitude: $0.latitude, longitude: $0.longitude)
        }
        #expect(wrong.isEmpty, "被当成了大陆：\(wrong.map(\.name))")
        for spot in Self.elsewhere {
            let onMap = MapDatum.mapCoordinate(latitude: spot.latitude, longitude: spot.longitude)
            #expect(onMap.latitude == spot.latitude && onMap.longitude == spot.longitude, "\(spot.name) 被偏移了")
        }
    }

    @Test("定位的坐标同样换算")
    func coordinateOverload() {
        let here = PlacesCoordinate(latitude: 22.62, longitude: 114.1)
        let onMap = MapDatum.mapCoordinate(of: here)
        #expect(abs(onMap.latitude - 22.617327789) < 1e-8)
        #expect(abs(onMap.longitude - 114.105127256) < 1e-8)
        let hongKong = PlacesCoordinate(latitude: 22.2819, longitude: 114.1583)
        #expect(MapDatum.mapCoordinate(of: hongKong) == hongKong)
    }
}
