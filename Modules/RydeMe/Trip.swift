import Foundation

let moneyLimit = 999_999_999
let fareLimit = 999_999

func money(_ value: Int) -> String {
    "$" + value.formatted(.number.locale(Locale(identifier: "en_US")))
}

func distance(_ meters: Int, metric: Bool, en: Bool) -> String {
    if metric {
        if meters < 1000 { return "\(meters) " + (en ? "m" : "米") }
        return String(format: "%.2f", Double(meters) / 1000) + (en ? " km" : " 公里")
    }
    if meters < 1609 {
        let feet = Int((Double(meters) / 0.3048).rounded())
        return "\(feet) " + (en ? "ft" : "英尺")
    }
    return String(format: "%.2f", Double(meters) / 1609.344) + (en ? " mi" : " 英里")
}

struct Stop: Codable, Equatable, Hashable, Identifiable {
    let pin: Int
    var customName: String = ""
    var customArea: String = ""
    var point: GeoPoint?
    var id: Stop { self }
    var personal: Bool { !customName.isEmpty || !customArea.isEmpty }
    private static let catalog = [
        ("海滨酒店", "Ocean Hotel", "大洋滩", "Ocean Beach", "bed.double.fill"),
        ("锈锚酒吧", "The Rusty Anchor", "伦托岛", "Key Lento", "wineglass.fill"),
        ("理查森珠宝店", "Richardson Jewelry", "市中心", "Downtown", "building.2.fill"),
        ("游艇会", "Yacht Club", "海星岛", "Starfish Island", "sailboat.fill"),
        ("哈瓦那咖啡馆", "Havana Café", "小古巴", "Little Cuba", "cup.and.saucer.fill"),
        ("航站楼", "Departures", "罪城国际机场", "VCIA", "airplane"),
        ("Y 酒店健身俱乐部", "Y Hotel Fitness Club", "华盛顿海滩", "Washington Beach", "dumbbell.fill"),
        ("艾弗里当铺", "Avery Pawn", "盖尔霍恩港", "Port Gellhorn", "bag.fill"),
        ("湿地游客中心", "Wetlands Visitor Center", "格拉斯河", "Grassrivers", "leaf.fill"),
        ("国家公园", "National Park", "卡拉加山", "Mount Kalaga", "mountain.2.fill"),
        ("罪城水族馆", "Vice City Oceanarium", "加泰罗尼亚岛", "Catalan Key", "fish.fill"),
        ("贝尔沙龙", "Salon Belle", "罗克里奇", "Rockridge", "scissors"),
        ("海湾加油站", "RON Bayside", "港湾区", "Bayside", "fuelpump.fill"),
        ("赛马场", "Racecourse", "牲畜场", "Stockyard", "flag.checkered"),
    ]
    static let all = catalog.indices.map { Stop(pin: $0) }
    private var entry: (String, String, String, String, String) {
        Self.catalog[Self.catalog.indices.contains(pin) ? pin : 0]
    }
    func name(_ en: Bool) -> String { customName.isEmpty ? (en ? entry.1 : entry.0) : customName }
    func area(_ en: Bool) -> String {
        customArea.isEmpty ? (point == nil ? (en ? entry.3 : entry.2) : (en ? "Map pin" : "地图选点")) : customArea
    }
    var symbol: String { personal ? "mappin" : entry.4 }
    func matches(_ search: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty
            || [name(true), name(false), area(true), area(false)].contains {
                $0.localizedCaseInsensitiveContains(query)
            }
    }
}

enum Tier: String, Codable, CaseIterable {
    case standard, premium
    var art: String { self == .standard ? "StandardCar" : "PremiumCar" }
    func title(_ en: Bool) -> String {
        self == .standard ? (en ? "Standard Ryde" : "普通车") : (en ? "Premium Ryde" : "高级车")
    }
}

enum Availability: String, Codable, CaseIterable {
    case normal, invalid, offline, suspended, banned, noDrivers, outOfRange
    func text(_ en: Bool) -> String {
        switch self {
        case .normal: return en ? "Available" : "正常叫车"
        case .invalid: return en ? "Invalid pick-up spot" : "上车地点无效"
        case .offline: return en ? "Temporarily unavailable" : "暂时无法使用"
        case .suspended: return en ? "Temporarily suspended" : "账号已被暂时停用"
        case .banned: return en ? "Account banned" : "账号已封禁"
        case .noDrivers: return en ? "No drivers nearby" : "附近没有司机"
        case .outOfRange: return en ? "Destination out of range" : "目的地超出服务范围"
        }
    }
}

struct Driver: Codable, Equatable {
    var name: String
    var model: String
    var plate: String
    var rating: Int
}

struct Preferences: Codable, Equatable {
    private var mapPreferences: MapOptions?
    var maps: MapOptions {
        get { mapPreferences ?? MapOptions() }
        set { mapPreferences = newValue }
    }
    var english = false
    var metric = false
    var haptics = true
    var balance = 975
    var passenger = "Alex"
    var availability: Availability = .normal
    var discount = true
    var pickupSeconds = 8
    var waitSeconds = 90
    var rideSeconds = 45
    var skipFee = 100
    var rushFee = 5
    var allowSkip = true
    var standard = Driver(name: "Nico", model: "Albany Primo", plate: "DEMO 08", rating: 48)
    var premium = Driver(name: "Maya", model: "Enus Deity", plate: "DEMO 09", rating: 49)
    func driver(_ tier: Tier) -> Driver { tier == .standard ? standard : premium }
}

struct Plan: Codable, Equatable {
    var from = Stop(pin: 0)
    var to = Stop(pin: 1)
    var tier: Tier = .premium
    var meters = 4796
    var standard = 190
    var premium = 247
    var manual = false
    var archivedStreet: Bool?
    var placesHidden: Bool?
    // Missing on 2.0 routes, which belong to Apple Maps.
    var city: Bool?
    var isStreet: Bool { archivedStreet == true || (from.point != nil && to.point != nil) }
    var close: Bool { meters < 70 || from == to }
    func cost(_ tier: Tier, promo: Bool) -> Int { tier == .standard || promo ? standard : premium }
    func savings(_ promo: Bool) -> Int {
        guard promo, premium > standard else { return 0 }
        return Int((Double(premium - standard) * 100 / Double(premium)).rounded())
    }
    // Use observed sample fares where available. Other pairs use the local road network.
    mutating func reprice(roadMeters: (Int, Int) -> Int) {
        manual = false
        let a = min(from.pin, to.pin)
        let b = max(from.pin, to.pin)
        let quote: (Int, Int)
        switch (a, b) {
        case _ where from == to: quote = (0, 0)
        case _ where a == b: quote = (210, 18)
        case (0, 1): quote = (4796, 190)
        case (0, 2): quote = (4039, 132)
        case (0, 3): quote = (3110, 73)
        case (0, 5): quote = (6952, 219)
        case (0, 6): quote = (632, 20)
        case (0, 7): quote = (10123, 310)
        case (0, 10): quote = (2816, 65)
        case (0, 13): quote = (2865, 65)
        case (3, 8): quote = (7194, 224)
        default:
            let m = max(100, roadMeters(a, b))
            let rate = m < 3050 ? 0.0195 : 0.0297
            quote = (m, max(14, 10 + Int(Double(m) * rate)))
        }
        meters = quote.0
        standard = quote.1
        premium = standard * 13 / 10
    }
    mutating func flip() { swap(&from, &to) }
}

enum Phase: String, Codable { case approaching, waiting, riding }
enum Finish: String, Codable {
    case canceled, missed, arrived, skipped, early
    var billed: Bool { self != .canceled && self != .missed }
    func label(_ en: Bool) -> String {
        switch self {
        case .arrived, .skipped: return en ? "Trip complete" : "行程已完成"
        case .canceled: return en ? "Trip canceled" : "行程已取消"
        case .missed: return en ? "Missed pickup" : "超时未上车"
        case .early: return en ? "Left early" : "已提前下车"
        }
    }
}

struct Ride: Codable, Equatable, Identifiable {
    let id: UUID
    var plan: Plan
    let passenger: String
    let driver: Driver
    let quoted: Int
    let discount: Int
    let ordered: Date
    let pickup: Date
    let expires: Date
    let duration: Int
    let hurryPrice: Int
    let skipPrice: Int
    let allowSkip: Bool
    var boarded: Date?
    var hurried: Date?
    var chats = 0
    var streets: StreetTrip?

    init(_ plan: Plan, _ p: Preferences, at now: Date, streets: StreetTrip? = nil) {
        id = UUID()
        self.plan = plan
        passenger = p.passenger
        self.streets = streets
        let base = p.driver(plan.tier)
        driver = streets == nil ? base : p.maps.driver(from: base, english: p.english)
        quoted = plan.cost(plan.tier, promo: p.discount)
        discount = plan.tier == .premium ? plan.savings(p.discount) : 0
        ordered = now
        pickup = now.addingTimeInterval(
            Double(streets.map { p.maps.simulatedSeconds($0.approach.seconds) } ?? p.pickupSeconds))
        expires = pickup.addingTimeInterval(Double(p.waitSeconds))
        duration = streets.map { p.maps.simulatedSeconds($0.journey.seconds) } ?? p.rideSeconds
        hurryPrice = p.rushFee
        skipPrice = p.skipFee
        allowSkip = p.allowSkip
    }
    var hurryFee: Int { hurried == nil ? 0 : hurryPrice }
    var total: Int { quoted + hurryFee }
    var end: Date {
        guard let start = boarded else { return expires }
        let target = start.addingTimeInterval(Double(duration))
        guard let hurry = hurried else { return target }
        return hurry.addingTimeInterval(target.timeIntervalSince(hurry) / 2)
    }
    var dispatchPin: Int { [6, 10, 11, 2, 12, 4, 0, 8, 7, 13, 1, 12, 11, 9][plan.from.pin] }
    func phase(at date: Date) -> Phase { boarded != nil ? .riding : date >= pickup ? .waiting : .approaching }
    func progress(at date: Date) -> Double {
        let t: Double
        if let start = boarded {
            let boost = hurried.map { max(0, date.timeIntervalSince($0)) } ?? 0
            t = (date.timeIntervalSince(start) + boost) / Double(duration)
        } else {
            t = date.timeIntervalSince(ordered) / pickup.timeIntervalSince(ordered)
        }
        return min(1, max(0, t))
    }
    func remaining(at date: Date) -> Int {
        let next = phase(at: date) == .approaching ? pickup : end
        return max(0, Int(ceil(next.timeIntervalSince(date))))
    }
    func earlyBase(at date: Date) -> Int {
        // Simulated minimum fare plus a distance component, always capped at the quote.
        min(quoted, Int((Double(quoted) * (0.46 + 0.54 * progress(at: date))).rounded()))
    }
}

struct Receipt: Codable, Equatable, Identifiable {
    let ride: Ride
    let result: Finish
    let finished: Date
    let base: Int
    let remaining: Int
    var stars = 0
    var id: UUID { ride.id }
    var skip: Int { result == .skipped ? ride.skipPrice : 0 }
    var total: Int { base + ride.hurryFee + skip }
}

enum RideError: Error {
    case stale, active, unavailable, funds, already, blocked, invalid, storage
    func label(_ en: Bool) -> String {
        switch self {
        case .stale: return en ? "This ride has already changed." : "行程状态已更新，请查看最新进度。"
        case .active: return en ? "Finish or cancel your current ride first." : "请先完成或取消当前行程。"
        case .unavailable: return en ? "Choose another destination." : "请选择其他目的地。"
        case .funds: return en ? "Insufficient funds. Tap the balance to change it." : "模拟余额不足，请点右上角的余额修改。"
        case .already: return en ? "Your driver is already in a hurry." : "司机已在加速途中。"
        case .blocked: return en ? "This journey can’t be skipped." : "本次行程无法跳过。"
        case .invalid: return en ? "Check your names, locations and prices." : "请检查名称、地点和价格。"
        case .storage: return en ? "Unable to save changes on this phone." : "无法保存更改，请检查本机存储空间。"
        }
    }
}
