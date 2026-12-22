import SwiftUI

@MainActor protocol StreetService: AnyObject {
    func locate() async throws -> GeoPoint
    func describe(_ point: GeoPoint, english: Bool) async -> MapPlace
    func search(_ text: String, near: GeoPoint?, english: Bool) async throws -> [MapPlace]
    func nearby(_ point: GeoPoint, radius: Double, english: Bool) async throws -> [MapPlace]
    func route(from: GeoPoint, to: GeoPoint) async throws -> RoadPath
}
extension AppleServices: StreetService {}

enum MapEnd: String, Identifiable {
    case origin, destination
    var id: String { rawValue }
    func label(_ en: Bool) -> String { self == .origin ? (en ? "Pickup" : "上车点") : (en ? "Destination" : "目的地") }
}

enum StreetTask: Equatable {
    case locating, resolving, suggestion, routing, matching
    func title(_ en: Bool) -> String {
        switch self {
        case .locating: return en ? "Locating you…" : "正在获取当前位置…"
        case .resolving: return en ? "Finding this address…" : "正在查找地址…"
        case .suggestion: return en ? "Looking for a destination…" : "正在寻找附近的目的地…"
        case .routing: return en ? "Calculating route…" : "正在规划驾车路线…"
        case .matching: return en ? "Finding a driver…" : "正在匹配附近司机…"
        }
    }
}

@MainActor final class StreetPlanner: ObservableObject {
    @Published private(set) var start: MapPlace?
    @Published private(set) var end: MapPlace?
    @Published private(set) var offer: StreetOffer?
    @Published private(set) var cars = [MapPlace]()
    @Published private(set) var task: StreetTask?
    @Published private(set) var error: StreetError?
    @Published var editing: MapEnd = .origin
    @Published var searchEnd: MapEnd?
    var suggestedSearch = ""
    @Published var focus = 0
    private(set) var tier: Tier = .premium
    private var started = false
    private var current: Task<Void, Never>?
    private var fleet: Task<Void, Never>?
    private var fleetID = UUID()
    private var requestID = UUID()
    private var retry: (() -> Void)?
    let service: StreetService

    init(service: StreetService) { self.service = service }

    func begin(_ p: Preferences) {
        guard !started, p.maps.online else { return }
        started = true
        if p.maps.useLocation && start == nil {
            locate(p)
        } else if start != nil {
            if cars.isEmpty { nearby(p) }
            // Switching providers may have canceled an unfinished route request.
            if end != nil && offer == nil && task == nil { calculate(p) }
        }
    }

    private func perform(
        _ state: StreetTask, retry: @escaping () -> Void, _ operation: @escaping @MainActor () async throws -> Void
    ) {
        cancel()
        let token = requestID
        task = state
        self.retry = retry
        current = Task { [weak self] in
            do {
                try Task.checkCancellation()
                try await operation()
            } catch {
                guard !Task.isCancelled, self?.requestID == token else { return }
                self?.error = error as? StreetError ?? .unavailable
            }
            guard let self, self.requestID == token else { return }
            self.task = nil
            self.current = nil
            if self.error == nil { self.retry = nil }
        }
    }

    func cancel() {
        requestID = UUID()
        current?.cancel()
        current = nil
        task = nil
        error = nil
        retry = nil
    }
    func retryLast() { retry?() }
    func suspend() {
        cancel()
        fleetID = UUID()
        fleet?.cancel()
        fleet = nil
        started = false
        searchEnd = nil
    }
    func clear() {
        suspend()
        cars = []
        start = nil
        end = nil
        offer = nil
        editing = .origin
        suggestedSearch = ""
        focus += 1
    }
    func updateOptions(_ old: MapOptions, _ p: Preferences) {
        let new = p.maps
        if !new.online || old.online != new.online || old.useLocation != new.useLocation {
            clear()
            return
        }
        if old.byDistance != new.byDistance || old.flag != new.flag || old.perKM != new.perKM
            || old.standard != new.standard || old.premium != new.premium
        {
            offer?.customFare = nil
        }
        if old.minRadius != new.minRadius || old.maxRadius != new.maxRadius || old.nearbyCount != new.nearbyCount {
            nearby(p)
        }
    }
    func locate(_ p: Preferences) {
        guard p.maps.online, task != .matching else { return }
        started = true
        perform(.locating, retry: { [weak self] in self?.locate(p) }) { [self] in
            let point = try await service.locate()
            try Task.checkCancellation()
            try await resolve(point, for: .origin, p, isCurrent: true)
        }
    }
    func pin(_ point: GeoPoint, _ p: Preferences) {
        guard task != .matching else { return }
        let field = editing
        perform(.resolving, retry: { [weak self] in self?.pin(point, p) }) { [self] in
            try await resolve(point, for: field, p, isCurrent: false)
        }
    }
    private func resolve(_ point: GeoPoint, for field: MapEnd, _ p: Preferences, isCurrent: Bool) async throws {
        task = .resolving
        let label = isCurrent ? (p.english ? "Current location" : "当前位置") : (p.english ? "Dropped pin" : "地图选点")
        insert(MapPlace(name: label, area: "", point: point), for: field, p)
        let address = await service.describe(point, english: p.english)
        try Task.checkCancellation()
        let place = MapPlace(name: address.name.isEmpty ? label : address.name, area: address.area, point: point)
        if field == .origin { start = place } else { end = place }
        calculate(p)
    }
    private func insert(_ place: MapPlace, for field: MapEnd, _ p: Preferences) {
        started = true
        offer = nil
        if field == .origin {
            start = place
            editing = .destination
            nearby(p)
        } else {
            end = place
            editing = start == nil ? .origin : .destination
        }
        focus += 1
    }
    func choose(_ place: MapPlace, for field: MapEnd, _ p: Preferences) {
        guard task != .matching else { return }
        cancel()
        insert(place, for: field, p)
        calculate(p)
    }
    func flip(_ p: Preferences) {
        guard task != .matching else { return }
        cancel()
        let a = start
        start = end
        end = a
        offer = nil
        editing = start == nil ? .origin : .destination
        focus += 1
        nearby(p)
        calculate(p)
    }
    func chooseTier(_ value: Tier) {
        tier = value
        offer?.tier = value
    }
    func setFare(_ value: [Int]?) { offer?.customFare = value }

    func calculate(_ p: Preferences) {
        guard let a = start, let b = end else { return }
        offer = nil
        perform(.routing, retry: { [weak self] in self?.calculate(p) }) { [self] in
            let separation = a.point.separation(b.point)
            guard separation >= 40 else { throw StreetError.tooClose }
            guard separation <= 200_000 else { throw StreetError.tooFar }
            let path = try await journey(a, b)
            offer = StreetOffer(pickup: a, destination: b, journey: path, tier: tier)
            focus += 1
        }
    }

    private func journey(_ a: MapPlace, _ b: MapPlace) async throws -> RoadPath {
        let path = try await service.route(from: a.point, to: b.point)
        try Task.checkCancellation()
        guard path.meters >= 70 else { throw StreetError.tooClose }
        guard path.meters <= 200_000 else { throw StreetError.tooFar }
        guard path.usable else { throw StreetError.noRoute }
        return path
    }

    func surprise(_ p: Preferences) {
        guard let pickup = start, task != .matching else { return }
        let origin=pickup.point
        perform(.suggestion, retry: { [weak self] in self?.surprise(p) }) { [self] in
            var results = [MapPlace]()
            do {
                results = try await service.nearby(origin, radius: 7500, english: p.english)
            } catch StreetError.noResults { results = [] }
            try Task.checkCancellation()
            var good = results.filter {
                (400...8500).contains(origin.separation($0.point)) && $0.point != end?.point
            }
            if good.isEmpty {
                // Dense cities sometimes return only the block around the pickup. Widen the search once.
                let seed = origin.offset(
                    meters: Double.random(in: 1500...4500), bearing: Double.random(in: 0..<(2 * .pi)))
                let words = p.english ? ["Hotel", "Shopping center", "Museum"] : ["酒店", "购物中心", "博物馆"]
                let places = try await service.search(
                    words.randomElement() ?? "Hotel", near: seed, english: p.english)
                try Task.checkCancellation()
                good = places.filter {
                    (250...15000).contains(origin.separation($0.point)) && $0.point != end?.point
                }
            }
            guard !good.isEmpty else { throw StreetError.noResults }
            task = .routing
            for value in good.shuffled().prefix(3) {
                try Task.checkCancellation()
                do {
                    let path = try await journey(pickup, value)
                    insert(value, for: .destination, p)
                    offer = StreetOffer(pickup: pickup, destination: value, journey: path, tier: tier)
                    return
                } catch let error as StreetError where [.noRoute, .tooFar, .tooClose].contains(error) {
                    continue
                }
            }
            throw StreetError.noRoute
        }
    }
    private func nearby(_ p: Preferences) {
        fleet?.cancel()
        fleetID = UUID()
        cars = []
        guard let origin = start?.point else { return }
        let token = fleetID
        let options = p.maps
        fleet = Task { [weak self, service] in
            do { try await Task.sleep(nanoseconds: 400_000_000) } catch { return }
            var candidates = [MapPlace]()
            do {
                // Vary the search center so repeat rides do not always use the same closest garage.
                let center = origin.offset(
                    meters: Double.random(in: Double(options.minRadius)...Double(options.maxRadius)),
                    bearing: Double.random(in: 0..<(2 * .pi)))
                candidates = try await service.search(
                    p.english ? "Parking" : "停车场", near: center, english: p.english)
            } catch {}
            guard !Task.isCancelled, let self, self.fleetID == token else { return }
            self.cars = Self.candidates(origin: origin, places: candidates, options: options, english: p.english)
            self.fleet = nil
        }
    }

    // Favor named, separated POIs. Fill sparse neighbourhoods with tentative search points.
    // No point is used to dispatch a driver until Directions confirms a drivable path.
    nonisolated static func candidates(origin: GeoPoint, places: [MapPlace], options: MapOptions, english: Bool)
        -> [MapPlace]
    {
        guard options.valid else { return [] }
        let minD = Double(options.minRadius)
        let maxD = Double(options.maxRadius)
        var list = [MapPlace]()
        for place in places.shuffled() where (minD...maxD).contains(origin.separation(place.point)) {
            if list.allSatisfy({ $0.point.separation(place.point) > 80 }) { list.append(place) }
            if list.count >= options.nearbyCount { break }
        }
        let offset = Double.random(in: 0..<(2 * .pi))
        while list.count < options.nearbyCount {
            let direction = offset + Double(list.count) * 2.4
            let point = origin.offset(meters: Double.random(in: minD...maxD), bearing: direction)
            list.append(MapPlace(name: english ? "Nearby road" : "附近道路", area: "", point: point))
        }
        return list
    }

    func dispatch(_ store: RideStore) {
        guard let offer, task == nil, store.active == nil, store.usesStreets, store.planner === self else { return }
        let p = store.settings
        let options = p.maps
        guard offer.plan(options).cost(tier, promo: p.discount) <= p.balance else {
            store.push(.balance)
            return
        }
        let origin = offer.pickup.point
        // Share the road access point between both legs, including when the pin is inside a building.
        guard let access = offer.journey.points.first else { return }
        let delay = options.matchDelay ? Double.random(in: 2...5) : 0
        let issued = Date()
        perform(.matching, retry: { [weak self, weak store] in if let store { self?.dispatch(store) } }) {
            [self, weak store] in
            if cars.isEmpty { await fleet?.value }
            try Task.checkCancellation()
            let pool =
                cars.isEmpty
                ? Self.candidates(origin: origin, places: [], options: options, english: p.english) : cars
            let named = pool.filter { !$0.area.isEmpty }.shuffled()
            let tentative = pool.filter { $0.area.isEmpty }.shuffled()
            for candidate in (named + tentative).prefix(3) {
                try Task.checkCancellation()
                let approach: RoadPath
                do {
                    approach = try await service.route(from: candidate.point, to: access)
                } catch let error as StreetError where [.noRoute, .tooFar, .tooClose].contains(error) {
                    continue
                }
                try Task.checkCancellation()
                guard approach.usable, let first = approach.points.first, let last = approach.points.last,
                    (Double(options.minRadius)...Double(options.maxRadius)).contains(first.separation(origin)),
                    first.separation(candidate.point) < 350, last.separation(access) < 150, approach.meters >= 80,
                    Double(approach.meters) < max(3500, first.separation(origin) * 5)
                else { continue }
                let wait = max(0, delay + issued.timeIntervalSinceNow)
                if wait > 0 { try await Task.sleep(nanoseconds: UInt64(min(wait, 5) * 1e9)) }
                try Task.checkCancellation()
                guard let store, store.active == nil, store.usesStreets, store.planner === self,
                    store.settings == p, self.offer == offer
                else { return }
                store.beginRide(offer, approach: approach, departure: candidate.name)
                return
            }
            nearby(p)
            throw StreetError.noCar
        }
    }
}
