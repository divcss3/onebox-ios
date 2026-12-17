import Foundation

/// PlacesLibrary 是「地点」页的全部模拟数据：几十个地点、两百多张照片与视频，由固定的种子生成，不接任何接口。
/// 深圳常去的地方相对「现在」排开好几年，所以「今天」永远有照片、年份按钮总是有的选；
/// 外地的旅行按日历固定在去年或前年，一次旅行只在一个年份里，每次启动都一样。
struct PlacesLibrary: Sendable {
    let places: [Place]
    /// items 是全部条目，新的在前。
    let items: [MediaItem]
    /// defaultFavoriteIDs 是一开始就点过爱心的条目，让搜「收藏」与网格页的「我的收藏」一打开就有东西。
    let defaultFavoriteIDs: Set<String>

    private let placesByID: [String: Place]
    private let itemsByID: [String: MediaItem]

    init(places: [Place], items: [MediaItem], defaultFavoriteIDs: Set<String> = []) {
        self.places = places
        self.items = items.sorted { ($0.takenAt, $0.id) > ($1.takenAt, $1.id) }
        self.defaultFavoriteIDs = defaultFavoriteIDs
        placesByID = Dictionary(uniqueKeysWithValues: places.map { ($0.id, $0) })
        itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    }

    func place(id: String) -> Place? { placesByID[id] }

    func item(id: String) -> MediaItem? { itemsByID[id] }

    /// currentLocation 是「定位」按钮居中的模拟位置：在光明区，离最近的地点有一小段距离，蓝点不会被气泡盖住。
    static let currentLocation = (latitude: 22.7471, longitude: 113.9208)
}

// MARK: 模拟数据

extension PlacesLibrary {
    /// mock 按固定的种子表生成整套数据。`now` 决定「今天」是哪天，传进来是为了测试里能固定日期。
    static func mock(now: Date = .now, calendar: Calendar = .current) -> PlacesLibrary {
        let today = calendar.startOfDay(for: now)
        var places: [Place] = []
        var items: [MediaItem] = []
        var favorites: Set<String> = []
        for (placeIndex, seed) in seeds.enumerated() {
            places.append(seed.place)
            let generated = seed.makeItems(placeIndex: placeIndex, today: today, calendar: calendar)
            items += generated.items
            favorites.formUnion(generated.favoriteIDs)
        }
        return PlacesLibrary(places: places, items: items, defaultFavoriteIDs: favorites)
    }

    private static let seeds: [PlaceSeed] = [
        // 深圳：默认视野里的主角，照片从今天往前铺开，常去的几处跨了两三年。光明区三处相距不过几公里，缩小地图时会合并成一个气泡。
        PlaceSeed(
            id: "fenghuang-yinghui", name: "凤凰英荟城", district: "光明区", city: "深圳", latitude: 22.7512, longitude: 113.9231,
            scenes: [.skyline, .cafe, .food, .street, .nightLights], photos: 17, videos: 3,
            schedule: .recent(newestDaysAgo: 0, spanDays: 1000)),
        PlaceSeed(
            id: "guangming-farm", name: "光明农场大观园", district: "光明区", city: "深圳", latitude: 22.7315, longitude: 113.9570,
            scenes: [.forest, .flowers, .food], photos: 9, videos: 1, schedule: .recent(newestDaysAgo: 6, spanDays: 900)
        ),
        PlaceSeed(
            id: "hongqiao-park", name: "虹桥公园", district: "光明区", city: "深圳", latitude: 22.7731, longitude: 113.9454,
            scenes: [.forest, .flowers, .sunset], photos: 8, videos: 0,
            schedule: .recent(newestDaysAgo: 3, spanDays: 700)),
        PlaceSeed(
            id: "shenzhen-bay", name: "深圳湾公园", district: "南山区", city: "深圳", latitude: 22.5063, longitude: 113.9565,
            scenes: [.sunset, .sea, .skyline], photos: 14, videos: 2, schedule: .recent(newestDaysAgo: 2, spanDays: 800)
        ),
        PlaceSeed(
            id: "oct-harbour", name: "欢乐海岸", district: "南山区", city: "深圳", latitude: 22.5307, longitude: 113.9847,
            scenes: [.nightLights, .skyline, .food], photos: 8, videos: 1,
            schedule: .recent(newestDaysAgo: 9, spanDays: 600)),
        PlaceSeed(
            id: "lianhua-mountain", name: "莲花山公园", district: "福田区", city: "深圳", latitude: 22.5559, longitude: 114.0536,
            scenes: [.forest, .skyline, .flowers], photos: 7, videos: 0,
            schedule: .recent(newestDaysAgo: 12, spanDays: 500)),
        PlaceSeed(
            id: "futian-cbd", name: "福田中心区", district: "福田区", city: "深圳", latitude: 22.5370, longitude: 114.0580,
            scenes: [.skyline, .nightLights], photos: 6, videos: 0, schedule: .recent(newestDaysAgo: 5, spanDays: 70)),
        PlaceSeed(
            id: "wutong-mountain", name: "梧桐山", district: "罗湖区", city: "深圳", latitude: 22.5867, longitude: 114.1850,
            scenes: [.mountains, .forest, .sunset], photos: 10, videos: 2,
            schedule: .recent(newestDaysAgo: 21, spanDays: 150)),
        PlaceSeed(
            id: "dameisha", name: "大梅沙", district: "盐田区", city: "深圳", latitude: 22.5936, longitude: 114.3120,
            scenes: [.sea, .sunset], photos: 9, videos: 1, schedule: .recent(newestDaysAgo: 30, spanDays: 160)),
        PlaceSeed(
            id: "jiaochangwei", name: "较场尾", district: "大鹏新区", city: "深圳", latitude: 22.5906, longitude: 114.5282,
            scenes: [.sea, .nightLights, .food], photos: 6, videos: 0,
            schedule: .recent(newestDaysAgo: 45, spanDays: 60)),
        PlaceSeed(
            id: "baoan-airport", name: "宝安国际机场", district: "宝安区", city: "深圳", latitude: 22.6393, longitude: 113.8107,
            scenes: [.skyline, .sunset], photos: 5, videos: 0, schedule: .recent(newestDaysAgo: 18, spanDays: 200)),
        PlaceSeed(
            id: "shenzhen-north", name: "深圳北站", district: "龙华区", city: "深圳", latitude: 22.6098, longitude: 114.0299,
            scenes: [.skyline, .street], photos: 4, videos: 0, schedule: .recent(newestDaysAgo: 26, spanDays: 220)),
        // 外地的旅行：缩小地图后各自成团；每次旅行只在一个年份里，香港去了前年与去年两次。
        PlaceSeed(
            id: "canton-tower", name: "广州塔", district: "海珠区", city: "广州", latitude: 23.1058, longitude: 113.3245,
            scenes: [.nightLights, .skyline, .sunset], photos: 8, videos: 1,
            schedule: .trip(yearsAgo: 1, month: 10, day: 3, spanDays: 3)),
        PlaceSeed(
            id: "shamian", name: "沙面岛", district: "荔湾区", city: "广州", latitude: 23.1075, longitude: 113.2427,
            scenes: [.street, .cafe, .flowers], photos: 6, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 10, day: 5, spanDays: 2)),
        PlaceSeed(
            id: "victoria-harbour", name: "维多利亚港", district: "油尖旺区", city: "香港", latitude: 22.2933, longitude: 114.1694,
            scenes: [.nightLights, .skyline, .sea], photos: 11, videos: 2,
            schedule: .trip(yearsAgo: 2, month: 11, day: 8, spanDays: 4)),
        PlaceSeed(
            id: "victoria-peak", name: "太平山顶", district: "中西区", city: "香港", latitude: 22.2759, longitude: 114.1455,
            scenes: [.skyline, .mountains, .sunset], photos: 6, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 5, day: 2, spanDays: 2)),
        PlaceSeed(
            id: "gulangyu", name: "鼓浪屿", district: "思明区", city: "厦门", latitude: 24.4469, longitude: 118.0657,
            scenes: [.sea, .street, .flowers], photos: 7, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 7, day: 14, spanDays: 4)),
        PlaceSeed(
            id: "the-bund", name: "外滩", district: "黄浦区", city: "上海", latitude: 31.2397, longitude: 121.4905,
            scenes: [.skyline, .nightLights, .street], photos: 9, videos: 1,
            schedule: .trip(yearsAgo: 1, month: 9, day: 20, spanDays: 3)),
        PlaceSeed(
            id: "lujiazui", name: "陆家嘴", district: "浦东新区", city: "上海", latitude: 31.2397, longitude: 121.4998,
            scenes: [.skyline, .nightLights], photos: 5, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 9, day: 21, spanDays: 2)),
        PlaceSeed(
            id: "wukang-road", name: "武康路", district: "徐汇区", city: "上海", latitude: 31.2063, longitude: 121.4388,
            scenes: [.street, .cafe, .flowers], photos: 6, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 9, day: 22, spanDays: 3)),
        PlaceSeed(
            id: "west-lake", name: "西湖", district: "西湖区", city: "杭州", latitude: 30.2400, longitude: 120.1480,
            scenes: [.sea, .forest, .sunset], photos: 10, videos: 1,
            schedule: .trip(yearsAgo: 2, month: 4, day: 5, spanDays: 4)),
        PlaceSeed(
            id: "forbidden-city", name: "故宫博物院", district: "东城区", city: "北京", latitude: 39.9163, longitude: 116.3972,
            scenes: [.street, .skyline, .sunset], photos: 7, videos: 0,
            schedule: .trip(yearsAgo: 2, month: 10, day: 1, spanDays: 3)),
        PlaceSeed(
            id: "mutianyu", name: "慕田峪长城", district: "怀柔区", city: "北京", latitude: 40.4319, longitude: 116.5704,
            scenes: [.mountains, .forest], photos: 8, videos: 1,
            schedule: .trip(yearsAgo: 2, month: 10, day: 4, spanDays: 1)),
        PlaceSeed(
            id: "kuanzhai", name: "宽窄巷子", district: "青羊区", city: "成都", latitude: 30.6704, longitude: 104.0522,
            scenes: [.street, .food, .cafe], photos: 6, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 2, day: 12, spanDays: 3)),
        PlaceSeed(
            id: "senso-ji", name: "浅草寺", district: "台东区", city: "东京", latitude: 35.7148, longitude: 139.7967,
            scenes: [.street, .food, .nightLights], photos: 9, videos: 1,
            schedule: .trip(yearsAgo: 1, month: 3, day: 28, spanDays: 3)),
        PlaceSeed(
            id: "shibuya", name: "涩谷十字路口", district: "涩谷区", city: "东京", latitude: 35.6595, longitude: 139.7005,
            scenes: [.nightLights, .street], photos: 7, videos: 2,
            schedule: .trip(yearsAgo: 1, month: 3, day: 30, spanDays: 3)),
        PlaceSeed(
            id: "fushimi-inari", name: "伏见稻荷大社", district: "伏见区", city: "京都", latitude: 34.9671, longitude: 135.7727,
            scenes: [.forest, .street], photos: 8, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 4, day: 3, spanDays: 2)),
        PlaceSeed(
            id: "dotonbori", name: "道顿堀", district: "中央区", city: "大阪", latitude: 34.6687, longitude: 135.5013,
            scenes: [.nightLights, .food, .street], photos: 7, videos: 1,
            schedule: .trip(yearsAgo: 1, month: 4, day: 5, spanDays: 2)),
        PlaceSeed(
            id: "marina-bay", name: "滨海湾花园", district: "滨海湾", city: "新加坡", latitude: 1.2816, longitude: 103.8636,
            scenes: [.skyline, .nightLights, .flowers], photos: 8, videos: 0,
            schedule: .trip(yearsAgo: 1, month: 12, day: 24, spanDays: 4)),
    ]
}

// MARK: 生成

/// videoDurations 是视频时长（秒），按顺序取用：头两个正好是 `0:15` 与 `1:24`，对上设计稿里的示例。
private let videoDurations = [15, 84, 24, 8, 45, 31, 126, 18, 64, 12]

/// PlaceSeed 是种子表里的一行：一个地点，加上它的照片该有多少、大致拍在哪几天、拍些什么。
private struct PlaceSeed {
    /// Schedule 说明一个地点的照片拍在哪几天。两种写法的差别在年份：年份按钮显不显示取决于照片跨了几个日历年，
    /// 常去的地方要一直跨好几年，一次旅行要一直只在一年里，这两件事都不该随「今天」是哪天而变。
    enum Schedule {
        /// recent 相对今天排：最近一张拍在 `newestDaysAgo` 天前，其余的往前铺开 `spanDays` 天。
        /// 跨度够长（至少两年多）就总是跨好几个日历年，「今天」也永远有照片。
        case recent(newestDaysAgo: Int, spanDays: Int)
        /// trip 按日历排：`yearsAgo` 年前（至少 1，所以不会拍在未来）的 `month` 月 `day` 日出发，往后铺开 `spanDays` 天。
        /// 一次旅行不跨年（日期别选在年底、跨度别太长），所以不管今天几月几号，它都落在同一个年份里。
        case trip(yearsAgo: Int, month: Int, day: Int, spanDays: Int)
    }

    let id: String
    let name: String
    let district: String
    let city: String
    let latitude: Double
    let longitude: Double
    let scenes: [SceneKind]
    let photos: Int
    let videos: Int
    let schedule: Schedule

    var place: Place {
        Place(id: id, name: name, district: district, city: city, latitude: latitude, longitude: longitude)
    }

    /// spanDays 是照片从最早到最晚铺开的天数。
    private var spanDays: Int {
        switch schedule {
        case .recent(_, let span), .trip(_, _, _, let span): span
        }
    }

    /// dayAt 是第 `offset` 天（从该地点铺开的起点算起）对应的日子：`recent` 从最近一张往前数，`trip` 从出发那天往后数。
    private func dayAt(offset: Int, today: Date, calendar: Calendar) -> Date {
        switch schedule {
        case .recent(let newestDaysAgo, _):
            return calendar.date(byAdding: .day, value: -(newestDaysAgo + offset), to: today) ?? today
        case .trip(let yearsAgo, let month, let day, _):
            let year = calendar.component(.year, from: today) - yearsAgo
            let start = calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? today
            return calendar.date(byAdding: .day, value: offset, to: start) ?? start
        }
    }

    func makeItems(placeIndex: Int, today: Date, calendar: Calendar) -> (items: [MediaItem], favoriteIDs: Set<String>) {
        let total = photos + videos
        // 视频均匀插在条目之间：第 k 个视频落在 total / (videos + 1) 的整数倍位置上。
        let videoStride = videos > 0 ? max(1, total / (videos + 1)) : total + 1
        var videoNumber = 0
        var items: [MediaItem] = []
        var favorites: Set<String> = []
        for index in 0..<total {
            let itemID = "\(id)-\(index)"
            var rng = MockRandom(id, String(index))
            let isVideo = videos > 0 && videoNumber < videos && index > 0 && index % videoStride == 0
            let kind: MediaKind
            if isVideo {
                kind = .video(duration: videoDurations[(placeIndex + videoNumber) % videoDurations.count])
                videoNumber += 1
            } else {
                kind = .photo
            }
            let scene = scenes[index % scenes.count]
            let offset = (total > 1 ? index * spanDays / (total - 1) : 0) + (index == 0 ? 0 : rng.int(in: 0...1))
            let day = dayAt(offset: offset, today: today, calendar: calendar)
            let daysAgo = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            let (hour, minute) = clock(for: scene, rng: &rng)
            // 第一个地点的第一张是设计稿里的示例：今天 15:58。
            let isShowcase = placeIndex == 0 && index == 0
            let takenAt =
                calendar.date(
                    bySettingHour: isShowcase ? 15 : hour, minute: isShowcase ? 58 : minute, second: 0, of: day)
                ?? day
            let sceneSeed = rng.next()
            let shape = aspect(for: scene, isVideo: isVideo, rng: &rng)
            let spec = SceneSpec(kind: scene, seed: sceneSeed, aspect: isShowcase ? 3.0 / 4.0 : shape)
            let exif =
                isShowcase
                ? ExifInfo.showcase
                : ExifInfo.make(kind: kind, scene: scene, aspect: spec.aspect, daysAgo: daysAgo, rng: &rng)
            items.append(MediaItem(id: itemID, placeID: id, kind: kind, takenAt: takenAt, scene: spec, exif: exif))
            if !isShowcase && (placeIndex + index) % 5 == 0 { favorites.insert(itemID) }
        }
        return (items, favorites)
    }

    private func clock(for scene: SceneKind, rng: inout MockRandom) -> (Int, Int) {
        let hour =
            switch scene {
            case .nightLights: rng.int(in: 19...22)
            case .sunset: rng.int(in: 17...18)
            case .cafe, .food: rng.int(in: 10...20)
            default: rng.int(in: 8...17)
            }
        return (hour, rng.int(in: 0...59))
    }

    private func aspect(for scene: SceneKind, isVideo: Bool, rng: inout MockRandom) -> Double {
        let landscape =
            switch scene {
            case .mountains, .sea, .skyline, .sunset: rng.chance(0.55)
            default: rng.chance(0.25)
            }
        if isVideo { return landscape ? 16.0 / 9.0 : 9.0 / 16.0 }
        return landscape ? 4.0 / 3.0 : 3.0 / 4.0
    }
}

// MARK: EXIF

extension ExifInfo {
    /// showcase 是设计稿里 EXIF 卡片的示例，逐字对应：第一个地点最新的那张照片用它。
    static let showcase = ExifInfo(
        camera: "Apple iPhone 16 Pro Max", format: "HEIF", lensName: "超广角相机", lensFocalLength: 13, aperture: 2.2,
        style: "标准", width: 3024, height: 4032, fileSizeKB: 808, iso: 4000, focalLength: 25, exposureBias: 0.6,
        shutter: 3.5)

    private struct Lens {
        let name: String
        let focalLength: Int
        let aperture: Double
    }

    private struct Camera {
        let model: String
        let lenses: [Lens]
    }

    private static let cameras = [
        Camera(
            model: "Apple iPhone 16 Pro Max",
            lenses: [
                Lens(name: "超广角相机", focalLength: 13, aperture: 2.2), Lens(name: "主相机", focalLength: 24, aperture: 1.8),
                Lens(name: "长焦相机", focalLength: 120, aperture: 2.8),
            ]),
        Camera(
            model: "Apple iPhone 15 Pro",
            lenses: [
                Lens(name: "超广角相机", focalLength: 13, aperture: 2.2), Lens(name: "主相机", focalLength: 24, aperture: 1.8),
                Lens(name: "长焦相机", focalLength: 77, aperture: 2.8),
            ]),
        Camera(
            model: "Apple iPhone 14",
            lenses: [
                Lens(name: "超广角相机", focalLength: 13, aperture: 2.4), Lens(name: "主相机", focalLength: 26, aperture: 1.5),
                Lens(name: "主相机", focalLength: 26, aperture: 1.5),
            ]),
    ]

    /// make 按题材编一组合理的拍摄参数：夜景慢快门高感光，白天快门快、感光低；越久以前的照片越可能是旧机型拍的。
    static func make(kind: MediaKind, scene: SceneKind, aspect: Double, daysAgo: Int, rng: inout MockRandom) -> ExifInfo
    {
        let camera =
            daysAgo > 200 && rng.chance(0.6)
            ? cameras[2] : (daysAgo > 60 && rng.chance(0.5) ? cameras[1] : cameras[0])
        let lens: Lens
        switch scene {
        case .mountains, .sea, .skyline, .sunset: lens = camera.lenses[rng.chance(0.4) ? 0 : 1]
        case .food, .flowers, .cafe: lens = camera.lenses[rng.chance(0.3) ? camera.lenses.count - 1 : 1]
        case .nightLights: lens = camera.lenses[1]
        case .street, .forest: lens = camera.lenses[rng.chance(0.3) ? 0 : 1]
        }
        let isNight = scene == .nightLights
        let isIndoor = scene == .cafe || scene == .food
        let iso =
            isNight
            ? rng.pick([800, 1250, 2000, 3200, 4000])
            : (isIndoor ? rng.pick([160, 250, 320, 500]) : rng.pick([32, 40, 50, 64, 80, 100, 125, 200]))
        let shutter =
            isNight
            ? rng.pick([0.5, 1, 1.5, 2, 3.5])
            : (isIndoor ? 1.0 / Double(rng.pick([30, 60, 100])) : 1.0 / Double(rng.pick([120, 250, 500, 1000, 2000])))
        let portrait = aspect < 1
        let isVideo = kind.isVideo
        let wide: Int
        let tall: Int
        if isVideo {
            (wide, tall) = rng.chance(0.7) ? (3840, 2160) : (1920, 1080)
        } else if rng.chance(0.08) {
            (wide, tall) = (8064, 6048)
        } else {
            (wide, tall) = (4032, 3024)
        }
        let width = portrait ? min(wide, tall) : max(wide, tall)
        let height = portrait ? max(wide, tall) : min(wide, tall)
        let format = isVideo ? "MOV" : (rng.chance(0.15) ? "JPEG" : "HEIF")
        let megapixels = Double(width * height) / 1_000_000
        let sizeKB: Int
        if let duration = kind.duration {
            // 每秒的体积：4K 约 0.6–0.9 MB，1080p 约 0.25–0.4 MB。
            sizeKB = duration * (max(width, height) > 2000 ? rng.int(in: 600...900) : rng.int(in: 250...400))
        } else {
            let perMegapixel = Double(rng.int(in: 45...110)) * (format == "JPEG" ? 1.6 : 1) * (isNight ? 1.5 : 1)
            sizeKB = Int(megapixels * perMegapixel)
        }
        return ExifInfo(
            camera: camera.model, format: format, lensName: lens.name, lensFocalLength: lens.focalLength,
            aperture: lens.aperture, style: rng.chance(0.7) ? "标准" : rng.pick(["鲜明", "暖色调", "冷色调"]), width: width,
            height: height, fileSizeKB: sizeKB, iso: iso, focalLength: lens.focalLength,
            exposureBias: rng.pick([-0.7, -0.3, 0, 0, 0, 0.3, 0.6]), shutter: shutter)
    }
}
