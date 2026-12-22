import Foundation

let maximumDollars = 999_999_999
func dollars(_ amount: Int) -> String {
    "$" + amount.formatted(.number.locale(Locale(identifier: "en_US")))
}

struct Driver: Codable, Equatable {
    var name: String
    var photo: String?
    var initial: String { String(name.prefix(1)).uppercased() }
}

enum Parking: Int, Codable, CaseIterable {
    case away, near, stored, impounded
    var personal: Bool { self == .away || self == .near }
    func label(_ en: Bool) -> String {
        (en ? ["Parked away", "Nearby", "Garage", "Impounded"] : ["停在别处", "在身边", "车库", "已扣押"])[rawValue]
    }
}

enum Place: Int, Codable, CaseIterable {
    case bay, pier, plaza, garage, pound, hotel
    func title(_ en: Bool) -> String {
        (en
            ? ["Bayfront Drive", "Palm Marina", "Seabreeze Plaza", "Sunset Garage", "Port Impound", "Ocean Hotel"]
            : ["湾岸大道", "棕榈码头", "海风广场", "日落车库", "港口扣押场", "海滨酒店"])[rawValue]
    }
    var meters: Int { [580, 1860, 3490, 1480, 800, 0][rawValue] }
}

struct Vehicle: Codable, Identifiable, Equatable {
    var id = UUID()
    var brand = ""
    var model = ""
    var plate = ""
    var nickname = ""
    var value = 35000
    var art = 0
    var photo: String?
    var driver = 0
    var parking = Parking.stored
    var street = Place.bay
    var damage = 0
    var fuel = 100
    var electric = false

    var title: String { nickname.isEmpty ? model : nickname }
    var place: Place {
        switch parking {
        case .away: return street
        case .near: return .hotel
        case .stored: return .garage
        case .impounded: return .pound
        }
    }
    var primary: Service {
        switch parking {
        case .impounded: return .retrieve
        case .near where damage > 0: return .repair
        case .near where fuel == 0: return .fuel
        default: return .delivery
        }
    }
    var available: Bool { parking != .near || damage > 0 || fuel == 0 }
    func energyName(_ en: Bool) -> String { electric ? (en ? "Battery" : "电量") : (en ? "Fuel" : "油量") }
    func serviceName(_ service: Service, _ en: Bool) -> String {
        service == .fuel && electric ? (en ? "Recharge" : "充电") : service.label(en)
    }
}

enum Service: Int, Codable {
    case delivery, repair, retrieve, fuel, premium
    func label(_ en: Bool) -> String {
        (en
            ? ["Request", "Repair", "Retrieve", "Refuel", "Upgrade to Premium"]
            : ["请求送车", "维修", "取回载具", "加油", "升级至高级会员"])[rawValue]
    }
    var symbol: String {
        ["car.fill", "wrench.and.screwdriver.fill", "shield.fill", "fuelpump.fill", "star.fill"][rawValue]
    }
}

struct Preferences: Codable, Equatable {
    var drivers = [Driver(name: "Jules"), Driver(name: "Luna")]
    var balance = 498608
    var english = false
    var showPhotos = false
    var haptics = true
    var seconds = 12
    var baseRate = 100
    var perKm = 50
    var perDamage = 25
    var retrieval = 450
    var fullTank = 80
    var premium = false
    var credits = 0
    var day = Date()
    static let premiumPrice = 12500
    static let quota = 5

    mutating func refresh(_ now: Date) {
        guard !Calendar.current.isDate(now, inSameDayAs: day) else { return }
        credits = premium ? Self.quota : 0
        day = now
    }
}

struct Bill: Codable, Equatable {
    var service: Service
    var base: Int
    var distance = 0
    var damage = 0
    var retrieval = 0
    var energy = 0
    var credit = false
    var total: Int { base + distance + damage + retrieval + energy }
    var paid: Int { credit ? 0 : total }
    func parts(_ en: Bool) -> [(String, Int)] {
        if service == .premium { return [(en ? "One-time fee" : "一次性会员费", base)] }
        return [
            (en ? "Base rate" : "基础费", base), (en ? "Delivery distance" : "配送里程费", distance),
            (en ? "Repairs" : "维修费", damage), (en ? "Retrieval" : "取回费", retrieval),
            (en ? "Energy" : "补能费", energy),
        ].filter { $0.1 > 0 }
    }
}

struct Ticket: Codable, Equatable, Identifiable {
    enum Status: Int, Codable { case working, completed, cancelled }
    var id = UUID()
    var vehicle: Vehicle?
    var bill: Bill
    var start: Date
    var end: Date
    var status = Status.working
    var number: String { "SB-" + id.uuidString.prefix(8) }
    func progress(_ now: Date) -> Double {
        min(1, max(0, now.timeIntervalSince(start) / max(0.001, end.timeIntervalSince(start))))
    }
    func remaining(_ now: Date) -> Int { max(0, Int(ceil(end.timeIntervalSince(now)))) }
}

enum GarageError: Error {
    case busy, funds, missing, unavailable, invalid, quoted, name, storage
    func message(_ en: Bool) -> String {
        switch self {
        case .busy: return en ? "Finish or cancel the current service first." : "请先完成或取消正在进行的服务。"
        case .funds:
            return en
                ? "Insufficient balance. Tap the portraits on the home screen to change it."
                : "余额不足。点首页右上角双头像可修改模拟余额。"
        case .missing: return en ? "Vehicle not found." : "未找到这辆载具。"
        case .unavailable: return en ? "Service is currently unavailable." : "当前无法使用此项服务。"
        case .invalid: return en ? "Check the amounts and vehicle data." : "请检查输入的金额和载具数据。"
        case .quoted: return en ? "The quote has changed. Please review it again." : "报价已更新，请重新确认。"
        case .name: return en ? "Enter a model name." : "请填写载具型号。"
        case .storage: return en ? "Could not save changes. Check device storage." : "保存失败，请检查设备的可用空间。"
        }
    }
}

struct Garage: Codable, Equatable {
    var cars: [Vehicle]
    var preferences = Preferences()
    var tickets: [Ticket] = []
    var destination: UUID?
    var current: Ticket? { tickets.first.flatMap { $0.status == .working ? $0 : nil } }
    func vehicle(_ id: UUID) -> Vehicle? { cars.first { $0.id == id } }
    func personal(_ slot: Int) -> Vehicle? { cars.first { $0.parking.personal && $0.driver == slot } }

    static func sample() -> Garage {
        Garage(cars: [
            Vehicle(
                brand: "Pfister", model: "Comet S2", plate: "DEMO 01", value: 198000, art: 0, driver: 1,
                parking: .away, fuel: 76),
            Vehicle(
                brand: "Vapid", model: "’67 Dominator Buggy", plate: "DEMO 02", value: 95000, art: 1, parking: .near,
                damage: 16, fuel: 21),
            Vehicle(
                brand: "Annis", model: "Venturas BLVD Elegy", plate: "DEMO 03", value: 76800, art: 2, driver: 1,
                fuel: 88),
            Vehicle(
                brand: "Vapid", model: "’55 Stanier", plate: "DEMO 04", value: 47200, art: 3, damage: 3, fuel: 51),
            Vehicle(
                brand: "Maibatsu", model: "’97 Penumbra FF", plate: "DEMO 05", value: 32600, art: 4, driver: 1,
                fuel: 32),
            Vehicle(
                brand: "Declasse", model: "’72 Tulip", plate: "DEMO 06", value: 60000, art: 5, parking: .impounded,
                fuel: 42),
            Vehicle(brand: "Canis", model: "Kamacho", plate: "DEMO 07", value: 82000, art: 6, damage: 5, fuel: 0),
        ])
    }

    mutating func configure(_ value: Preferences) throws {
        guard current == nil else { throw GarageError.busy }
        guard (0...maximumDollars).contains(value.balance), (0...Preferences.quota).contains(value.credits),
            value.drivers.count == 2, value.drivers.allSatisfy({ !$0.name.isEmpty }),
            (3...90).contains(value.seconds),
            [value.baseRate, value.perKm, value.perDamage, value.retrieval, value.fullTank].allSatisfy({
                (0...99999).contains($0)
            })
        else { throw GarageError.invalid }
        preferences = value
        if !preferences.premium { preferences.credits = 0 }
    }

    mutating func put(_ car: Vehicle) throws {
        guard current == nil else { throw GarageError.busy }
        guard !car.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw GarageError.name }
        guard (0...maximumDollars).contains(car.value), (0...1).contains(car.driver), (0...6).contains(car.art),
            (0...100).contains(car.damage), (0...100).contains(car.fuel), car.street.rawValue < 3
        else { throw GarageError.invalid }
        if destination == car.id && car.parking == .near { destination = nil }
        if car.parking.personal, let prior = personal(car.driver), prior.id != car.id,
            let index = cars.firstIndex(where: { $0.id == prior.id })
        {
            cars[index].parking = .stored
            if destination == prior.id { destination = nil }
        }
        if let index = cars.firstIndex(where: { $0.id == car.id }) { cars[index] = car } else { cars.append(car) }
    }

    mutating func remove(_ id: UUID) throws {
        guard current == nil else { throw GarageError.busy }
        cars.removeAll { $0.id == id }
        if destination == id { destination = nil }
    }

    func quote(_ car: Vehicle, _ service: Service, at now: Date) -> Bill {
        var p = preferences
        p.refresh(now)
        var b = Bill(service: service, base: p.baseRate)
        if service == .delivery || service == .retrieve { b.distance = (car.place.meters * p.perKm + 500) / 1000 }
        if service == .retrieve { b.retrieval = p.retrieval }
        if service != .fuel { b.damage = p.perDamage * car.damage }
        if service == .fuel || car.fuel == 0 { b.energy = (p.fullTank * (100 - car.fuel) + 99) / 100 }
        b.credit = p.premium && p.credits > 0 && b.total > 0
        return b
    }

    mutating func upgrade(at now: Date) throws {
        guard current == nil else { throw GarageError.busy }
        guard !preferences.premium else { throw GarageError.unavailable }
        let b = Bill(service: .premium, base: Preferences.premiumPrice)
        guard preferences.balance >= b.paid else { throw GarageError.funds }
        preferences.balance -= b.paid
        preferences.premium = true
        preferences.day = now
        preferences.credits = Preferences.quota
        tickets.insert(Ticket(bill: b, start: now, end: now, status: .completed), at: 0)
    }

    mutating func request(_ id: UUID, bill: Bill, at now: Date) throws {
        guard current == nil else { throw GarageError.busy }
        guard let car = vehicle(id) else { throw GarageError.missing }
        let service = bill.service
        guard
            service == .fuel
                ? (car.fuel < 100 && car.parking != .impounded) : (car.available && car.primary == service)
        else { throw GarageError.unavailable }
        guard bill == quote(car, service, at: now) else { throw GarageError.quoted }
        guard preferences.balance >= bill.paid else { throw GarageError.funds }
        preferences.refresh(now)
        if bill.credit { preferences.credits -= 1 }
        preferences.balance -= bill.paid
        let finish = now.addingTimeInterval(TimeInterval(preferences.seconds))
        tickets.insert(Ticket(vehicle: car, bill: bill, start: now, end: finish), at: 0)
    }

    mutating func cancel(_ id: UUID, at now: Date) throws {
        guard let ticket = current, ticket.id == id, now < ticket.end else { throw GarageError.unavailable }
        preferences.refresh(now)
        if ticket.bill.credit && Calendar.current.isDate(ticket.start, inSameDayAs: now) {
            preferences.credits = min(Preferences.quota, preferences.credits + 1)
        }
        preferences.balance += ticket.bill.paid
        tickets[0].status = .cancelled
        tickets[0].end = now
    }

    @discardableResult mutating func advance(to now: Date) throws -> Ticket? {
        preferences.refresh(now)
        guard let ticket = current, now >= ticket.end, let original = ticket.vehicle else { return nil }
        guard var car = vehicle(original.id) else { throw GarageError.missing }
        if ticket.bill.service == .fuel || car.fuel == 0 { car.fuel = 100 }
        if ticket.bill.service != .fuel {
            car.parking = .near
            car.damage = 0
        }
        tickets[0].status = .completed
        try put(car)
        return tickets[0]
    }

    mutating func clearHistory() { tickets.removeAll { $0.status != .working } }
}
