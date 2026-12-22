import Foundation

struct GeoPoint: Hashable, Codable, Sendable {
    let latitude: Double
    let longitude: Double

    var valid: Bool { (-90...90).contains(latitude) && (-180...180).contains(longitude) }

    func separation(_ other: GeoPoint) -> Double {
        let r = Double.pi / 180
        let a =
            pow(sin((other.latitude - latitude) * r / 2), 2) + cos(latitude * r) * cos(other.latitude * r)
            * pow(sin((other.longitude - longitude) * r / 2), 2)
        return 12_742_000 * asin(sqrt(min(1, max(0, a))))
    }

    func offset(meters: Double, bearing: Double) -> GeoPoint {
        let s = meters / 6_371_000
        let phi = latitude * .pi / 180
        let y = asin(sin(phi) * cos(s) + cos(phi) * sin(s) * cos(bearing))
        let dx = atan2(sin(bearing) * sin(s) * cos(phi), cos(s) - sin(phi) * sin(y))
        return GeoPoint(
            latitude: y * 180 / .pi,
            longitude: (longitude + dx * 180 / .pi + 540).truncatingRemainder(dividingBy: 360) - 180)
    }
}

struct MapPlace: Hashable, Codable, Sendable {
    var name: String
    var area: String
    var point: GeoPoint
    var stop: Stop { Stop(pin: 0, customName: name, customArea: area, point: point) }
}

struct RoadPath: Equatable, Codable, Sendable {
    let points: [GeoPoint]
    let meters: Int
    let seconds: Int
    var usable: Bool {
        points.count >= 2 && (1...200_000).contains(meters) && (1...172800).contains(seconds)
            && points.allSatisfy(\.valid)
    }
}

enum StreetError: Error, Equatable {
    case denied, imprecise, location, unavailable, noResults, noRoute, throttled, timeout, tooFar, tooClose, noCar
    func text(_ en: Bool) -> String {
        switch self {
        case .denied:
            return en
                ? "Allow location access in Settings or choose a pickup on the map." : "可在系统设置中允许定位，或手动选择上车点。"
        case .imprecise:
            return en ? "Enable Precise Location or choose your pickup on the map." : "定位范围较大，请开启精确位置或手选上车点。"
        case .location: return en ? "Location unavailable. Try again or select a pickup." : "暂时定位不到，请重试或手选上车点。"
        case .unavailable:
            return en
                ? "Map service unavailable. Check your connection or use the offline map."
                : "地图服务不可用，请检查网络或切换到游戏地图。"
        case .noResults: return en ? "No places found. Try another name or tap the map." : "没找到合适地点，请换个名称或在地图上选点。"
        case .noRoute:
            return en
                ? "No drivable route. Try a nearby entrance or another destination." : "没有可用的驾车路线，试试附近的出入口或其他地点。"
        case .throttled: return en ? "Too many map requests. Try again later." : "地图请求过于频繁，请稍后重试。"
        case .timeout: return en ? "Request timed out. Retry or use the offline map." : "请求超时，请重试或切换到游戏地图。"
        case .tooFar: return en ? "Choose a route within 200 km." : "请选择 200 公里以内的行程。"
        case .tooClose: return en ? "Destination too close. Choose another place." : "目的地太近，请重新选点。"
        case .noCar:
            return en
                ? "No drivable pickup route. Try another pickup or expand the search radius."
                : "没找到可接驾的路线，请换上车点或扩大司机范围。"
        }
    }
}

enum MapMode: String, CaseIterable, Identifiable {
    case city, apple, offline
    var id: Self { self }
    func title(_ en: Bool) -> String {
        switch self {
        case .city: return en ? "City Map" : "城市地图"
        case .apple: return en ? "Apple Maps" : "苹果地图"
        case .offline: return en ? "Offline" : "游戏地图"
        }
    }
}

struct MapOptions: Equatable, Codable {
    // Preserve 2.0's persisted online/offline key. The second key also remembers
    // the last online provider when the fictional map is selected.
    private var apple = false
    private var city: Bool?
    var online: Bool { apple }
    var onlineMap: MapMode { city == false ? .apple : .city }
    var mode: MapMode {
        get { online ? onlineMap : .offline }
        set {
            apple = newValue != .offline
            if apple { city = newValue == .city }
        }
    }
    var useLocation = false
    // Optional so earlier preferences decode with retention off.
    var keepPlaceNames: Bool?
    var minRadius = 500
    var maxRadius = 3000
    var nearbyCount = 5
    var speed = 1
    var matchDelay = true
    var randomName = true
    var randomPlate = true
    var byDistance = true
    var flag = 10
    var perKM = 5
    var standard = 30
    var premium = 39
    var follow = true
    var valid: Bool {
        [1, 2, 5, 10, 30].contains(speed) && (100...9900).contains(minRadius) && maxRadius > minRadius
            && maxRadius <= 10_000 && (1...10).contains(nearbyCount)
            && [flag, perKM, standard, premium].allSatisfy { (0...fareLimit).contains($0) }
            && (byDistance || premium >= standard)
    }
    func priced(_ meters: Int) -> (Int, Int) {
        guard byDistance else { return (standard, premium) }
        let base = min(fareLimit, flag + (min(200_000, max(0, meters)) * perKM + 500) / 1000)
        return (base, min(fareLimit, (base * 13 + 5) / 10))
    }
    func simulatedSeconds(_ actual: Int) -> Int { max(1, Int(ceil(Double(actual) / Double(max(1, speed))))) }
    func driver(from base: Driver, english: Bool) -> Driver {
        var result = base
        if randomName {
            let names =
                english
                ? ["Dani", "Ty", "Carlos", "Rio", "Inez", "Sal", "Nico", "Lena", "Maya", "Ari"]
                : ["方师傅", "孙师傅", "周师傅", "何师傅", "陈师傅", "许师傅", "林师傅", "王师傅", "唐师傅", "陆师傅"]
            result.name = names.randomElement() ?? base.name
            result.rating = Int.random(in: 46...50)
        }
        if randomPlate {
            let letters = "ABCDEFGHJKMNPQRSTUVWXYZ"
            let prefix = String((0..<2).map { _ in letters.randomElement() ?? "R" })
            result.plate = "\(prefix) · \(Int.random(in:1000...9999))"
        }
        return result
    }
}

// Route geometry is needed only while the simulation is in progress.
struct StreetTrip: Equatable, Codable {
    let approach: RoadPath
    let journey: RoadPath
    let speed: Int
    let departure: String
}

struct StreetOffer: Equatable {
    let pickup: MapPlace
    let destination: MapPlace
    let journey: RoadPath
    var tier: Tier
    var customFare: [Int]?

    func plan(_ options: MapOptions) -> Plan {
        let fees = options.priced(journey.meters)
        return Plan(
            from: pickup.stop, to: destination.stop, tier: tier, meters: journey.meters,
            standard: customFare?.first ?? fees.0, premium: customFare?.last ?? fees.1, manual: customFare != nil,
            city: options.mode == .city)
    }
}

func streetTime(_ seconds: Int) -> String {
    let s = max(0, seconds)
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) }
    return String(format: "%d:%02d", s / 60, s % 60)
}
