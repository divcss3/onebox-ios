import Foundation

/// MediaKindFilter 是搜索里「只看照片」或「只看视频」的筛选；原始值就是服务器 `kind` 参数的写法。
enum MediaKindFilter: String, Sendable {
    case photo
    case video
}

/// PlacesQuery 是地图右下角搜索框里那句话拆开后的样子。搜索词按空白切成几个词，每个词都要满足才算（「深圳 日落」是深圳的日落）；
/// 一个词按下面的顺序认：
/// 1. 时间：`2024`、`2024年`、`2024年5月`、`2024-05`、`5月`，缩小到那一年、那个月；
/// 2. 类型：`照片`、`视频`；
/// 3. `收藏`：只看点过爱心的；
/// 4. 地点：是某个地点的名字、区或城市里的一段，缩小到这些地点；
/// 5. 其余的都当作「画面里有什么」，交给服务器上的语义模型去找（`semanticText`）。
///
/// 前四类在手机上就能判断，不必问服务器；只有第 5 类要联网，所以只搜「深圳 2024」不会发请求。
struct PlacesQuery: Equatable, Sendable {
    var year: Int?
    var month: Int?
    var kind: MediaKindFilter?
    var wantsFavorites = false
    /// placeTerms 是认作地点词的那些词（小写）：条目所在的地点要每一个都含着才算。
    var placeTerms: [String] = []
    /// semanticText 是剩下的、要交给模型的词，保持原来的顺序，用空格连起来。
    var semanticText = ""
    /// termCount 是搜索框里切出来的词数。
    var termCount = 0

    /// favoriteKeywords 是代表「点过爱心」的词。
    static let favoriteKeywords: Set<String> = ["收藏", "我的收藏"]
    static let videoKeywords: Set<String> = ["视频", "影片", "video", "videos"]
    static let photoKeywords: Set<String> = ["照片", "图片", "相片", "photo", "photos"]

    var isBlank: Bool { termCount == 0 }

    /// needsServer 说明这句话里有要问语义模型的部分。
    var needsServer: Bool { !semanticText.isEmpty }

    /// terms 把搜索词切成词，空白与全角空格都算分隔；大小写保持原样（交给模型的词不改写）。
    static func terms(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace || $0 == "\u{3000}" }).map(String.init)
    }

    /// parse 把搜索词拆开；`places` 是现有的全部地点，地点词靠它认。
    static func parse(_ text: String, places: [Place]) -> PlacesQuery {
        var query = PlacesQuery()
        var semantic: [String] = []
        let all = terms(text)
        query.termCount = all.count
        for term in all {
            let lowered = term.lowercased()
            if let time = parseTime(lowered) {
                if let year = time.year { query.year = year }
                if let month = time.month { query.month = month }
            } else if videoKeywords.contains(lowered) {
                query.kind = .video
            } else if photoKeywords.contains(lowered) {
                query.kind = .photo
            } else if favoriteKeywords.contains(lowered) {
                query.wantsFavorites = true
            } else if places.contains(where: { $0.matches(lowered) }) {
                query.placeTerms.append(lowered)
            } else {
                semantic.append(term)
            }
        }
        query.semanticText = semantic.joined(separator: " ")
        return query
    }

    /// accepts 判断一个条目满不满足手机上就能判断的那几项（时间、类型、收藏、地点）；语义命中另算。
    /// `place` 是条目所在的地点，有地点词时要靠它判断。
    func accepts(_ item: MediaItem, place: Place?, favorites: Set<String>) -> Bool {
        if let year, item.year != year { return false }
        if let month, item.month != month { return false }
        switch kind {
        case .photo?: if item.kind.isVideo { return false }
        case .video?: if !item.kind.isVideo { return false }
        case nil: break
        }
        if wantsFavorites, !favorites.contains(item.id) { return false }
        if !placeTerms.isEmpty {
            guard let place, placeTerms.allSatisfy(place.matches) else { return false }
        }
        return true
    }

    // MARK: 词的识别

    /// parseTime 认「2024」「2024年」「2024年5月」「2024-05」「2024/5」「5月」这几种写法；不是时间返回 nil。
    static func parseTime(_ term: String) -> (year: Int?, month: Int?)? {
        if term.hasSuffix("月") {
            let body = String(term.dropLast())
            if let month = validMonth(body) { return (nil, month) }
            if let split = body.range(of: "年"), let year = validYear(String(body[..<split.lowerBound])),
                let month = validMonth(String(body[split.upperBound...]))
            {
                return (year, month)
            }
            return nil
        }
        if term.hasSuffix("年"), let year = validYear(String(term.dropLast())) { return (year, nil) }
        if let year = validYear(term) { return (year, nil) }
        for separator in ["-", "/", "."] {
            let parts = term.components(separatedBy: separator)
            if parts.count == 2, let year = validYear(parts[0]), let month = validMonth(parts[1]) {
                return (year, month)
            }
        }
        return nil
    }

    /// year 只认四位数字、且在 1900…2200 之间的年份：避免把「1080」当成年份之外的东西误认，也与服务器的范围一致。
    private static func validYear(_ text: String) -> Int? {
        guard text.count == 4, let value = Int(text), (1900...2200).contains(value) else { return nil }
        return value
    }

    private static func validMonth(_ text: String) -> Int? {
        guard !text.isEmpty, text.count <= 2, let value = Int(text), (1...12).contains(value) else { return nil }
        return value
    }
}
