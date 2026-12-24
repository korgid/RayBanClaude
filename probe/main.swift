import CoreLocation
import MapKit

// What Apple's geocoder and map search really return for public Korean places
let ko = Locale(identifier: "ko_KR")
func show(_ m: CLPlacemark, _ said: String) -> String {
    let area = PlacePlanner.area(found: [m.administrativeArea, m.subAdministrativeArea, m.locality, m.subLocality], address: said)
    return "admin=\(m.administrativeArea ?? "-") sub=\(m.subAdministrativeArea ?? "-") loc=\(m.locality ?? "-") subLoc=\(m.subLocality ?? "-") road=\(m.thoroughfare ?? "-") no=\(m.subThoroughfare ?? "-") zip=\(m.postalCode ?? "-") cc=\(m.isoCountryCode ?? "-") at=\(m.location.map { "\($0.coordinate.latitude),\($0.coordinate.longitude)" } ?? "-")\n      area=[\(area)] agrees=\(PlacePlanner.agrees(address: said, area: area))"
}
for text in ["대구 중구 공평로 88", "대구광역시 달서구 학산로 45 101동 1203호", "대구 달서구 월성동 281", "공평로 88", "대구 달서구 학산로 99999", "경북 구미시 송정대로 55", "경기 성남시 분당구 불정로 6", "서울 강남구", "대구 달서구", "중구", "세종시 한누리대로 2130", "대구 달서구 없는길 12", "대구시 중구 공평로 팔십팔"] {
    let query = CalendarPlanner.address(in: text) ?? text
    do {
        let marks = try await CLGeocoder().geocodeAddressString(query, in: nil, preferredLocale: ko)
        print("GEO  \(text) -> query=\(query)\n      " + (marks.first.map { show($0, text) } ?? "empty"))
    } catch { print("GEO  \(text) -> \((error as NSError).domain) \((error as NSError).code)") }
}
if let m = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: 35.8299, longitude: 128.5327), preferredLocale: ko).first { print("REV  dalseo\n      " + show(m, "")) }
if let m = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: 37.4979, longitude: 127.0276), preferredLocale: ko).first { print("REV  gangnam\n      " + show(m, "")) }
let centre = PlacePlanner.Point(latitude: 35.8299, longitude: 128.5327)
for q in ["한식당", "식당", "맛집", "음식점", "카페", "약국", "스타벅스", "주유소", "병원", "돼지국밥"] {
    let r = MKLocalSearch.Request()
    r.naturalLanguageQuery = q
    r.resultTypes = .pointOfInterest
    r.region = MKCoordinateRegion(center: .init(latitude: centre.latitude, longitude: centre.longitude), latitudinalMeters: 6000, longitudinalMeters: 6000)
    do {
        let items = try await MKLocalSearch(request: r).start().mapItems
        let hits = items.compactMap { i in i.name.map { PlacePlanner.Hit(name: $0, detail: i.placemark.title ?? "", point: .init(latitude: i.placemark.coordinate.latitude, longitude: i.placemark.coordinate.longitude)) } }
        let near = PlacePlanner.nearest(hits, to: centre, withinKm: 3)
        print("POI  \(q): \(items.count) hits, \(near.count) near")
        near.prefix(4).forEach { print("      \($0.hit.name) | \($0.hit.detail) | \(PlacePlanner.distanceText($0.km))") }
    } catch { print("POI  \(q) -> \((error as NSError).domain) \((error as NSError).code)") }
}
let korea = MKCoordinateRegion(center: .init(latitude: 36.3, longitude: 127.8), span: .init(latitudeDelta: 7, longitudeDelta: 6))
for q in ["수성못", "동대구역", "대구시청", "이월드", "달서구청", "대구 달서구청", "부산역"] {
    let r = MKLocalSearch.Request(); r.naturalLanguageQuery = q; r.region = korea
    do {
        let items = try await MKLocalSearch(request: r).start().mapItems
        print("NAME \(q): " + items.prefix(3).map { "\($0.name ?? "-") (\($0.placemark.title ?? "-"))" }.joined(separator: " ; "))
    } catch { print("NAME \(q) -> \((error as NSError).domain) \((error as NSError).code)") }
}
