import Foundation

// All coordinates here, including both ends of each road leg, are WGS84.
@MainActor
final class CityServices: StreetService {
    init() {}

    func locate() async throws -> GeoPoint {
        try await AppleServices().locate()
    }

    func describe(_ point: GeoPoint, english: Bool) async -> MapPlace {
        // A nearby feature supplies a label only. Keep the user's actual pin even on failure.
        var pin = MapPlace(name: "", area: "", point: point)
        guard point.valid, !Task.isCancelled,
            let places = try? await photon(near: point, within: 250, limit: 5, english: english),
            let first = places.first, !Task.isCancelled
        else { return pin }
        pin.name = first.name
        pin.area = first.area
        return pin
    }

    func search(_ text: String, near: GeoPoint?, english: Bool) async throws -> [MapPlace] {
        try Task.checkCancellation()
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, query.utf8.count <= 512 else { throw StreetError.noResults }
        let center = near.flatMap { $0.valid ? $0 : nil }
        if let center, query == "停车场" || query.lowercased() == "parking" {
            // A free-text query often ranks identically named car parks hundreds of km away.
            let parks = try await photon(
                near: center, within: 5200, tags: ["amenity:parking", "amenity:parking_entrance", "building:parking"],
                limit: 36, english: english)
            if !parks.isEmpty { return parks }
            let named = try await photon(query, near: center, limit: 24, english: english)
                .filter {
                    center.separation($0.point) <= 5200
                        && ($0.name.contains("停车") || $0.name.localizedCaseInsensitiveContains("parking"))
                }
            guard !named.isEmpty else { throw StreetError.noResults }
            return named
        }
        let places = try await photon(query, near: center, limit: 20, english: english)
        guard !places.isEmpty else { throw StreetError.noResults }
        return places
    }

    func nearby(_ point: GeoPoint, radius: Double, english: Bool) async throws -> [MapPlace] {
        try Task.checkCancellation()
        guard point.valid, radius.isFinite, radius > 0 else { throw StreetError.noResults }
        let span = min(radius, 20_000)
        let tags = ["tourism:museum", "leisure:park", "shop:mall", "railway:station", "tourism:attraction"]
        var places = try await photon(near: point, within: span, tags: tags, limit: 32, english: english)
        // Reverse lookup is nearest-first. In a dense city it can fill a whole page on one block.
        // Try one other neighbourhood inside the circle, including in less populated regions.
        if places.isEmpty || (span > 900 && !places.contains(where: { point.separation($0.point) > 0.45 * span })) {
            let bearing = Double(Int.random(in: 0..<8)) * .pi / 4
            let seed = places.isEmpty ? point : point.offset(meters: span * 0.58, bearing: bearing)
            do {
                let more = try await photon(
                    near: seed, within: span, tags: tags + ["tourism:hotel", "amenity:restaurant"],
                    limit: 14, english: english)
                for place in more where point.separation(place.point) <= span {
                    if !places.contains(where: { $0.point.separation(place.point) < 60 }) { places.append(place) }
                }
            } catch let error as StreetError {
                if places.isEmpty { throw error }
            }
        }
        try Task.checkCancellation()
        guard !places.isEmpty else { throw StreetError.noResults }
        return places.sorted { point.separation($0.point) < point.separation($1.point) }
    }

    private func photon(
        _ query: String? = nil, near center: GeoPoint?, within radius: Double? = nil,
        tags: [String] = [], limit: Int, english: Bool
    ) async throws -> [MapPlace] {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "photon.komoot.io"
        url.path = query == nil ? "/reverse/" : "/api/"
        var params = [URLQueryItem]()
        if let query { params.append(.init(name: "q", value: query)) }
        if let center {
            params.append(.init(name: "lat", value: decimal(center.latitude)))
            params.append(.init(name: "lon", value: decimal(center.longitude)))
        }
        if let radius { params.append(.init(name: "radius", value: String(radius / 1000))) }
        for tag in tags { params.append(.init(name: "osm_tag", value: tag)) }
        params.append(.init(name: "limit", value: String(limit)))
        // Photon accepts default, en, de and fr. The default preserves Chinese local names.
        if english { params.append(.init(name: "lang", value: "en")) }
        url.queryItems = params
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let endpoint = url.url else { throw StreetError.unavailable }
        let data = try await CityHTTP.shared.fetch(endpoint, driving: false)
        try Task.checkCancellation()
        guard let response = try? JSONDecoder().decode(PhotonResult.self, from: data) else {
            throw StreetError.unavailable
        }
        CityHTTP.shared.remember(data, for: endpoint)
        var places = [MapPlace]()
        for feature in response.features.prefix(limit) {
            guard let place = feature.place(english: english) else { continue }
            if let center, let radius, center.separation(place.point) > radius { continue }
            let duplicate = places.contains { previous in
                if previous.point == place.point { return true }
                guard previous.name == place.name else { return false }
                // Keep distinct branches of chains, but collapse multiple OSM features for one site.
                return previous.point.separation(place.point) < (previous.area == place.area ? 400 : 90)
            }
            if !duplicate { places.append(place) }
        }
        return places
    }

    func route(from: GeoPoint, to: GeoPoint) async throws -> RoadPath {
        try Task.checkCancellation()
        guard from.valid, to.valid, from != to else { throw StreetError.noRoute }
        guard from.separation(to) <= 200_000 else { throw StreetError.tooFar }
        let legs = "\(decimal(from.longitude)),\(decimal(from.latitude));\(decimal(to.longitude)),\(decimal(to.latitude))"
        let path = "/route/v1/driving/\(legs)?overview=full&geometries=geojson"
        let primary = "https://routing.openstreetmap.de/routed-car"
        let fallback = "https://router.project-osrm.org"
        func drive(_ server: String) async throws -> RoadPath {
            guard let url = URL(string: server + path) else { throw StreetError.unavailable }
            let data = try await CityHTTP.shared.fetch(url, driving: true)
            let result = try await DrivingResult.path(data, from: from, to: to)
            try Task.checkCancellation()
            CityHTTP.shared.remember(data, for: url)
            return result
        }
        do {
            return try await drive(primary)
        } catch let error as StreetError where error == .unavailable || error == .timeout {
            try Task.checkCancellation()
            return try await drive(fallback)
        }
    }

    private func decimal(_ value: Double) -> String {
        String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

private struct PhotonResult: Decodable {
    let features: [Feature]

    struct Feature: Decodable {
        struct Properties: Decodable {
            let name, street, housenumber, district, locality, city, county, state, country, countrycode, osm_value: String?
        }
        struct Geometry: Decodable {
            let type: String
            let coordinates: [Double]
        }
        let properties: Properties?
        let geometry: Geometry?

        private enum Keys: CodingKey { case properties, geometry }

        init(from decoder: Decoder) throws {
            // One malformed feature must not discard the rest of a page of results.
            let values = try? decoder.container(keyedBy: Keys.self)
            properties = try? values?.decode(Properties.self, forKey: .properties)
            geometry = try? values?.decode(Geometry.self, forKey: .geometry)
        }

        func place(english: Bool) -> MapPlace? {
            guard let p = properties, let g = geometry, g.type == "Point", g.coordinates.count >= 2 else { return nil }
            let point = GeoPoint(latitude: g.coordinates[1], longitude: g.coordinates[0])
            guard point.valid else { return nil }
            let chinese = !english && ["CN", "HK", "TW", "MO"].contains(p.countrycode ?? "")
            func clean(_ text: String?) -> String {
                let words = (text ?? "").split(whereSeparator: \.isWhitespace)
                return String(words.joined(separator: " ").prefix(140))
            }
            let street = clean(p.street), number = clean(p.housenumber)
            let suffix = p.countrycode == "CN" && !number.isEmpty && number.allSatisfy(\.isNumber) ? "号" : ""
            let road = chinese ? street + number + suffix : [number, street].filter { !$0.isEmpty }.joined(separator: " ")
            var title = clean(p.name)
            if title.isEmpty { title = road }
            if title.isEmpty { return nil }
            if p.osm_value == "parking" || p.osm_value == "parking_entrance" {
                if street.contains("停车场") || street.localizedCaseInsensitiveContains("parking") { title = street }
                if !title.contains("停车") && !title.localizedCaseInsensitiveContains("parking") {
                    title += english ? " Parking" : "停车场"
                }
            }
            let labels = [road, clean(p.district ?? p.locality), clean(p.city ?? p.county), clean(p.state), clean(p.country)]
            var seen: Set<String> = [title, ""]
            let parts = labels.filter { seen.insert($0).inserted }
            let area = chinese ? parts.reversed().joined() : parts.joined(separator: ", ")
            return MapPlace(name: title, area: area.isEmpty ? (english ? "Map pin" : "地图选点") : area, point: point)
        }
    }
}

private struct DrivingResult: Decodable {
    struct Route: Decodable {
        struct Geometry: Decodable {
            let type: String
            let coordinates: [[Double]]
        }
        let geometry: Geometry
        let distance, duration: Double
    }
    let code: String
    let routes: [Route]?

    // Decode potentially long GeoJSON lines off the main actor.
    static func path(_ data: Data, from: GeoPoint, to: GeoPoint) async throws -> RoadPath {
        try Task.checkCancellation()
        guard let reply = try? JSONDecoder().decode(Self.self, from: data) else { throw StreetError.unavailable }
        switch reply.code {
        case "Ok": break
        case "NoRoute", "NoSegment": throw StreetError.noRoute
        case "TooBig": throw StreetError.tooFar
        default: throw StreetError.unavailable
        }
        guard let route = reply.routes?.first, route.geometry.type == "LineString",
            let meters = Int(exactly: route.distance.rounded()), meters > 0,
            let seconds = Int(exactly: route.duration.rounded(.up)), seconds > 0, seconds <= 172_800
        else { throw StreetError.noRoute }
        guard meters <= 200_000 else { throw StreetError.tooFar }
        let coordinates = route.geometry.coordinates
        let last = coordinates.count - 1
        guard last > 0 else { throw StreetError.noRoute }
        let intervals = min(4095, last)
        var points = [GeoPoint]()
        points.reserveCapacity(intervals + 1)
        var sample = 0
        for (index, pair) in coordinates.enumerated() {
            guard pair.count >= 2 else { throw StreetError.noRoute }
            let point = GeoPoint(latitude: pair[1], longitude: pair[0])
            guard point.valid else { throw StreetError.noRoute }
            guard index == sample * last / intervals else { continue }
            sample += 1
            if point != points.last { points.append(point) }
        }
        try Task.checkCancellation()
        // OSRM can otherwise match a pin in open water to a road many km away.
        guard points.count >= 2, let first = points.first, let end = points.last,
            first.separation(from) <= 500, end.separation(to) <= 500
        else { throw StreetError.noRoute }
        return RoadPath(points: points, meters: meters, seconds: seconds)
    }
}

@MainActor
private final class CityHTTP {
    static let shared = CityHTTP()
    private let session: URLSession
    private var nextRequest = [Bool: ContinuousClock.Instant]()
    private var retryAfter = [Bool: ContinuousClock.Instant]()
    private var cache = [URL: Data]()
    private var expiry: Task<Void, Never>?
    private struct Pending {
        let task: Task<Void, Never>
        var subscribers: [UUID: CheckedContinuation<Data, Error>]
    }
    private var pending = [URL: Pending]()

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 10
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    // Keep only successfully decoded responses. Expire the entire batch even if the user stops searching.
    func remember(_ data: Data, for url: URL) {
        guard data.count <= 512_000, cache[url] == nil else { return }
        if cache.count >= 20 { cache.removeAll() }
        cache[url] = data
        if expiry == nil {
            expiry = Task {
                try? await Task.sleep(for: .seconds(90))
                cache.removeAll()
                expiry = nil
            }
        }
    }

    func fetch(_ url: URL, driving: Bool) async throws -> Data {
        try Task.checkCancellation()
        if let data = cache[url] { return data }
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiter in
                if pending[url] != nil {
                    pending[url]?.subscribers[id] = waiter
                    return
                }
                let task = Task {
                    let result: Result<Data, Error>
                    do {
                        let data = try await request(url, driving: driving)
                        try Task.checkCancellation()
                        result = .success(data)
                    } catch { result = .failure(error) }
                    guard !Task.isCancelled, let job = pending.removeValue(forKey: url) else { return }
                    for subscriber in job.subscribers.values { subscriber.resume(with: result) }
                }
                pending[url] = Pending(task: task, subscribers: [id: waiter])
            }
        } onCancel: {
            Task { @MainActor in
                guard let waiter = self.pending[url]?.subscribers.removeValue(forKey: id) else { return }
                if self.pending[url]?.subscribers.isEmpty == true { self.pending.removeValue(forKey: url)?.task.cancel() }
                waiter.resume(throwing: CancellationError())
            }
        }
    }

    private func request(_ url: URL, driving: Bool) async throws -> Data {
        // Shared across planners and both OSRM hosts. Recheck when concurrent sleepers wake.
        while let next = nextRequest[driving], next > .now {
            try await Task.sleep(until: next, clock: .continuous)
        }
        try Task.checkCancellation()
        if let retry = retryAfter[driving], retry > .now { throw StreetError.throttled }
        if let data = cache[url] { return data }
        nextRequest[driving] = .now + .milliseconds(driving ? 1050 : 750)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: driving ? 9 : 6)
        request.setValue("RydeMe/3.0 (iOS; app.rydeme.trip)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else { throw StreetError.unavailable }
            switch http.statusCode {
            case 200: break
            case 400 where driving:
                if let reply = try? JSONDecoder().decode(DrivingResult.self, from: data), reply.code == "TooBig" {
                    throw StreetError.tooFar
                }
                throw StreetError.noRoute
            case 408, 504: throw StreetError.timeout
            case 429:
                let seconds = Int(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 15
                retryAfter[driving] = .now + .seconds(max(1, min(3600, seconds)))
                throw StreetError.throttled
            default: throw StreetError.unavailable
            }
            guard !data.isEmpty, data.count <= (driving ? 2_000_000 : 512_000) else { throw StreetError.unavailable }
            return data
        } catch is CancellationError { throw CancellationError() }
        catch URLError.cancelled { throw CancellationError() }
        catch URLError.timedOut { throw StreetError.timeout }
        catch let error as StreetError { throw error }
        catch { throw StreetError.unavailable }
    }
}
