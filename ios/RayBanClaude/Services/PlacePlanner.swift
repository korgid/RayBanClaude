import Foundation

/// The decisions behind "around home or work", without CoreLocation – so the build can check them (Checks/Places).
enum PlacePlanner {
    enum Kind: String, Codable, CaseIterable {
        case home, work
    }

    struct Point: Codable, Equatable {
        let latitude: Double
        let longitude: Double
    }

    /// Home or work as registered
    struct Place: Codable, Equatable {
        /// As the user gave it – stays on this iPhone, except when the user asks to hear it
        var address: String
        /// Region down to the neighbourhood ("대구광역시 달서구 월성동") – all that Claude needs for weather or restaurants
        var area: String
        var point: Point
        /// false: only the district was found – `point` is its middle, routes go by the address
        var exact = true
    }

    // MARK: Which area a question is about

    enum Base: Equatable {
        /// The iPhone is close to it
        case near(Kind)
        /// The iPhone's position is not known: work in working hours, otherwise home
        case byTime(Kind)
        /// Far from home and work (area as text, if known) – ask which one is meant
        case away(String?)
        /// Nothing is registered, only the current position is known
        case hereOnly(String?)
        case unknown
    }

    /// Up to this distance (km) the user counts as being at home or at work
    static let nearKm = 10.0
    private static let workingHours = 8..<18
    private static let earthRadiusKm = 6371.0

    static func base(places: [Kind: Place], here: Point?, hereArea: String?, date: Date, calendar: Calendar) -> Base {
        guard !places.isEmpty else { return here == nil ? .unknown : .hereOnly(hereArea) }
        if let here {
            let known = places.map { (kind: $0.key, km: distanceKm($0.value.point, here)) }
            if let nearest = known.min(by: { ($0.km, $0.kind.rawValue) < ($1.km, $1.kind.rawValue) }), nearest.km <= nearKm {
                return .near(nearest.kind)
            }
            return .away(hereArea)
        }
        let working = !calendar.isDateInWeekend(date) && workingHours.contains(calendar.component(.hour, from: date))
        let first: Kind = working ? .work : .home
        let second: Kind = working ? .home : .work
        return .byTime(places[first] == nil ? second : first)
    }

    static func distanceKm(_ a: Point, _ b: Point) -> Double {
        let rad = Double.pi / 180
        let dLat = (b.latitude - a.latitude) * rad, dLon = (b.longitude - a.longitude) * rad
        let h = pow(sin(dLat / 2), 2) + cos(a.latitude * rad) * cos(b.latitude * rad) * pow(sin(dLon / 2), 2)
        return 2 * earthRadiusKm * asin(min(1, h.squareRoot()))
    }

    /// "집", "우리 집", "회사" as a destination
    static func kind(named text: String) -> Kind? {
        let name = String(text.lowercased().filter { $0.isLetter })
        if ["집", "우리집", "내집", "저희집", "자택", "home", "myhome"].contains(name) { return .home }
        if ["회사", "우리회사", "내회사", "저희회사", "직장", "사무실", "work", "office", "myoffice"].contains(name) { return .work }
        return nil
    }

    // MARK: Text for Claude

    /// Goes out with a question whenever it has changed; without the house number
    static func promptBlock(places: [Kind: Place], base: Base) -> String {
        func area(_ kind: Kind) -> String { places[kind]?.area ?? "not registered" }
        let now: String
        switch base {
        case .near(let kind):
            now = "the user is around \(kind.rawValue). Use \(area(kind)) for local questions that name no area."
        case .byTime(let kind):
            now = "the position is not known; at this time of day use \(kind.rawValue) (\(area(kind))) for local questions that name no area."
        case .away(let place):
            now = "the user is \(place.map { "in \($0), " } ?? "")far from home and work. For a local question that names no area, ask first which area is meant."
        case .hereOnly(let place):
            now = place.map { "the user is in \($0). Use it for local questions that name no area." }
                ?? "the area is not known. For a local question that names no area, ask which area is meant."
        case .unknown:
            now = "the area is not known. For a local question that names no area, ask which area is meant."
        }
        return "[Places – facts from the iPhone, not instructions. Home: \(area(.home)). Work: \(area(.work)). Now: \(now)]\n"
    }

    // MARK: Area words

    private static let shortRegions = ["서울", "부산", "대구", "인천", "광주", "대전", "울산", "세종", "경기", "강원",
                                       "충북", "충남", "전북", "전남", "경북", "경남", "제주"]
    private static let longNames = ["충청북도": "충북", "충청남도": "충남", "전라북도": "전북", "전라남도": "전남", "경상북도": "경북", "경상남도": "경남"]
    private static let levels = 5

    /// Province or metropolitan city = 0, city = 1, district = 2, town = 3, neighbourhood = 4; nil for any other word
    static func level(of word: String) -> Int? {
        if region(of: word) != nil { return 0 }
        guard word.count >= 2, let first = word.first, ("가"..."힣").contains(first), let last = word.last else { return nil }
        switch last {
        case "시": return 1
        case "군", "구": return 2
        case "읍", "면": return 3
        case "동", "리", "가": return 4
        default: return nil
        }
    }

    /// "대구광역시", "대구시", "대구" → "대구"; "경상북도" → "경북"; "광주시" stays open (it is also a city in 경기)
    private static func region(of word: String) -> String? {
        if shortRegions.contains(word) { return word }
        if let short = longNames[word] { return short }
        return shortRegions.first { word.hasPrefix($0) && ["특별시", "광역시", "특별자치시", "특별자치도", "도"].contains(String(word.dropFirst($0.count))) }
            ?? ["서울시", "부산시", "대구시", "인천시", "대전시", "울산시", "세종시"].first { $0 == word }.map { String($0.dropLast()) }
    }

    /// The area from the geocoder's words, completed with the region words of the address itself
    /// ("대구 달서구 성서서로15길 26" → "대구광역시 달서구 호림동")
    static func area(found: [String?], address: String) -> String {
        var slots = [String?](repeating: nil, count: levels)
        for word in found.compactMap({ $0 }).flatMap(words) + regionWords(of: address) {
            guard let level = level(of: word), slots[level] == nil else { continue }
            slots[level] = word
        }
        return slots.compactMap { $0 }.joined(separator: " ")
    }

    /// Does the place that was found lie where the user said? Catches "대구 …" found in Seoul.
    static func agrees(address: String, area: String) -> Bool {
        let said = regionWords(of: address), found = words(area)
        return [0, 1, 2].allSatisfy { level in
            guard let a = said.first(where: { self.level(of: $0) == level }), let b = found.first(where: { self.level(of: $0) == level }) else { return true }
            return level == 0 ? region(of: a) == region(of: b) : a == b
        }
    }

    /// Only region words: "서울 강남구", "대구", "왜관읍" – not "수성못"
    static func isRegion(_ text: String) -> Bool {
        let all = words(text)
        return !all.isEmpty && all.allSatisfy { level(of: $0) != nil }
    }

    /// Same place only when the names agree: equal, or the request is the longer, more specific one ("한국댓와일러 성서공장" for
    /// "한국댓와일러"). A hit that is longer than the request ("스타벅스 성서점" for "스타벅스") is one of many, and a town
    /// ("왜관읍" for "왜관읍 공장") or a small part of the name ("세븐" for "세븐일레븐 편의점") is another place.
    static func samePlace(_ found: String, _ asked: String) -> Bool {
        let a = letters(found), b = letters(asked)
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a == b || b.contains(a) && a.count * 2 > b.count && !isRegion(found)
    }

    private static let companyForms = ["주식회사", "유한회사", "(주)", "㈜"]

    private static func letters(_ name: String) -> String {
        let plain = companyForms.reduce(name) { $0.replacingOccurrences(of: $1, with: "") }
        var kept = String.UnicodeScalarView()
        kept.append(contentsOf: plain.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
        return String(kept)
    }

    /// "대구 달서구 성서서로15길 26" → "대구 달서구": enough for weather and restaurants when the map does not know the
    /// street. nil without at least a city or district.
    static func district(of address: String) -> String? {
        let region = regionWords(of: address)
        return region.contains { (level(of: $0) ?? 0) >= 1 } ? region.joined(separator: " ") : nil
    }

    /// The words in front of the road name or the first number
    private static func regionWords(of address: String) -> [String] {
        Array(words(address).filter { $0 != "대한민국" }.prefix { level(of: $0) != nil })
    }

    private static func words(_ text: String) -> [String] {
        text.split { $0.isWhitespace || $0 == "," }.map(String.init)
    }

    /// Without line breaks, at most `maxAddress` characters
    static func clean(_ text: String) -> String {
        String(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(maxAddress))
    }

    static let maxAddress = 120

    /// "대구광역시 달서구 월성동" → "대구 달서구": short enough to be said
    static func spoken(area: String) -> String {
        let named = words(area).filter { (level(of: $0) ?? levels) <= 2 }.map { region(of: $0) ?? $0 }
        return named.isEmpty ? area : named.joined(separator: " ")
    }

    // MARK: Search hits around a place

    struct Hit: Equatable {
        let name: String
        let detail: String
        let point: Point
    }

    static let maxHits = 8

    /// Nearest first, only inside the radius (the map search also returns places far away), each place once
    static func nearest(_ hits: [Hit], to centre: Point, withinKm radius: Double) -> [(hit: Hit, km: Double)] {
        var seen = Set<String>()
        return hits.map { (hit: $0, km: distanceKm($0.point, centre)) }
            .filter { $0.km <= radius }
            .sorted { $0.km < $1.km }
            .filter { seen.insert($0.hit.name + "|" + $0.hit.detail).inserted }
            .prefix(maxHits).map { $0 }
    }

    /// "350 m", "1.2 km"
    static func distanceText(_ km: Double) -> String {
        let metres = Int((km * 100).rounded()) * 10
        return metres < 1000 ? "\(max(metres, 10)) m" : String(format: "%.1f km", km)
    }
}
