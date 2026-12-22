import CoreLocation
import Foundation
import MapKit

@MainActor
final class AppleServices {
    init() {}

    func locate() async throws -> GeoPoint {
        try Task.checkCancellation()
        return try await ForegroundFix().fetch()
    }

    func describe(_ point: GeoPoint, english: Bool) async -> MapPlace {
        // A pin remains selectable when Apple cannot name it. Never move it to a nearby address.
        let fallback = MapPlace(
            name: english ? "Map location" : "地图位置",
            area: english ? "Dropped pin" : "地图选点", point: point
        )
        guard point.isValidLocation, !Task.isCancelled else { return fallback }
        let geocoder = CLGeocoder()
        let locale = Locale(identifier: english ? "en" : "zh-Hans")
        let result = try? await AppleRequest<MapPlace>().run(seconds: 7, cancel: geocoder.cancelGeocode) {
            request in
            geocoder.reverseGeocodeLocation(point.location, preferredLocale: locale) { marks, error in
                guard let mark = marks?.first, error == nil else {
                    request.finish(.success(fallback))
                    return
                }
                let place = Self.place(mark, name: mark.areasOfInterest?.first, point: point, english: english)
                request.finish(.success(place ?? fallback))
            }
        }
        return result ?? fallback
    }

    func search(_ text: String, near: GeoPoint?, english: Bool) async throws -> [MapPlace] {
        try Task.checkCancellation()
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw StreetError.noResults }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.address, .pointOfInterest]
        if let near, near.isValidLocation {
            let regionMeters: Double = (query == "停车场" || query == "Parking") ? 5200 : 40000
            request.region = MKCoordinateRegion(
                center: near.clCoordinate, latitudinalMeters: regionMeters,
                longitudinalMeters: regionMeters)
        }
        return try await places(MKLocalSearch(request: request), english: english)
    }

    func nearby(_ point: GeoPoint, radius: Double, english: Bool) async throws -> [MapPlace] {
        try Task.checkCancellation()
        guard point.isValidLocation, radius.isFinite, radius > 0 else { throw StreetError.noResults }
        let limit = min(radius, MKLocalPointsOfInterestRequest.maxRadius)
        let request = MKLocalPointsOfInterestRequest(center: point.clCoordinate, radius: limit)
        let candidates: [MapPlace]
        do {
            candidates = try await places(MKLocalSearch(request: request), english: english)
        } catch let error as StreetError where error == .noResults || error == .noRoute {
            // Some regions support natural-language search but not a circular POI request.
            let query = MKLocalSearch.Request()
            query.region = MKCoordinateRegion(center: point.clCoordinate, latitudinalMeters: 2*limit, longitudinalMeters: 2*limit)
            query.naturalLanguageQuery = english ? "Hotels" : "酒店"
            query.resultTypes = .pointOfInterest
            candidates = try await places(MKLocalSearch(request: query), english: english)
        }
        let center = point.location
        let sorted = candidates.map { ($0, $0.point.location.distance(from: center)) }
            .filter { $0.1 <= limit }
            .sorted { $0.1 < $1.1 }
        guard !sorted.isEmpty else { throw StreetError.noResults }
        return sorted.map { $0.0 }
    }

    func route(from: GeoPoint, to: GeoPoint) async throws -> RoadPath {
        try Task.checkCancellation()
        guard from.isValidLocation, to.isValidLocation, from != to else { throw StreetError.noRoute }
        let plan = MKDirections.Request()
        plan.source = MKMapItem(placemark: MKPlacemark(coordinate: from.clCoordinate))
        plan.destination = MKMapItem(placemark: MKPlacemark(coordinate: to.clCoordinate))
        plan.transportType = .automobile
        plan.requestsAlternateRoutes = false
        let directions = MKDirections(request: plan)
        return try await AppleRequest<RoadPath>().run(seconds: 20, cancel: directions.cancel) { request in
            directions.calculate { response, error in
                if let error { return request.fail(error, missing: .noRoute) }
                guard let route = response?.routes.first, let path = Self.path(route) else {
                    return request.fail(StreetError.noRoute)
                }
                request.finish(.success(path))
            }
        }
    }

    private func places(_ search: MKLocalSearch, english: Bool) async throws -> [MapPlace] {
        try await AppleRequest<[MapPlace]>().run(seconds: 12, cancel: search.cancel) { request in
            search.start { response, error in
                if let error { return request.fail(error) }
                var seen = Set<MapPlace>()
                let places = (response?.mapItems ?? []).compactMap { item -> MapPlace? in
                    let point = GeoPoint(item.placemark.coordinate)
                    guard point.isValidLocation,
                        let place = Self.place(item.placemark, name: item.name, point: point, english: english),
                        seen.insert(place).inserted
                    else { return nil }
                    return place
                }
                guard !places.isEmpty else { return request.fail(StreetError.noResults) }
                request.finish(.success(places))
            }
        }
    }

    private static func place(_ mark: CLPlacemark, name: String?, point: GeoPoint, english: Bool) -> MapPlace? {
        let names = [name, mark.name, mark.thoroughfare, mark.subLocality, mark.locality, mark.administrativeArea]
        guard
            let title = names.compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) })
                .first(where: { !$0.isEmpty })
        else { return nil }
        let street = [mark.subThoroughfare, mark.thoroughfare].compactMap { $0 }
        let address = english ? street.joined(separator: " ") : street.reversed().joined()
        let components = [address, mark.subLocality, mark.locality, mark.administrativeArea, mark.country]
        var used: Set<String> = [title, ""]
        let parts = components.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { used.insert($0).inserted }
        let area = english ? parts.joined(separator: ", ") : parts.reversed().joined()
        return MapPlace(name: title, area: area.isEmpty ? (english ? "Map pin" : "地图选点") : area, point: point)
    }

    private static func path(_ route: MKRoute) -> RoadPath? {
        let line = route.polyline
        let last = line.pointCount - 1
        guard last >= 1, let meters = Int(exactly: route.distance.rounded()), meters > 0,
            let seconds = Int(exactly: route.expectedTravelTime.rounded(.up)), seconds > 0
        else { return nil }
        // Preserve both road-snapped endpoints, even when reducing a very long polyline.
        let intervals = min(last, 4095)
        let vertices = line.points()
        var points = [GeoPoint]()
        points.reserveCapacity(intervals + 1)
        for i in 0...intervals {
            let point = GeoPoint(vertices[i * last / intervals].coordinate)
            guard point.isValidLocation else { return nil }
            if points.last != point { points.append(point) }
        }
        guard points.count > 1 else { return nil }
        return RoadPath(points: points, meters: meters, seconds: seconds)
    }
}

extension GeoPoint {
    fileprivate init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    fileprivate var clCoordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    fileprivate var isValidLocation: Bool { CLLocationCoordinate2DIsValid(clCoordinate) }
    fileprivate var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
}

// Each operation owns one continuation. Completion, cancellation and timeout all compete on the main actor.
@MainActor
private final class AppleRequest<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Error>?
    private var deadline: Task<Void, Never>?
    var pending: Bool { continuation != nil }

    func run(seconds: Int, cancel: () -> Void, start: (AppleRequest) -> Void) async throws -> Value {
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            do {
                let value = try await withCheckedThrowingContinuation { continuation in
                    self.continuation = continuation
                    setTimeout(seconds: seconds)
                    start(self)
                }
                try Task.checkCancellation()
                return value
            } catch {
                cancel()
                try Task.checkCancellation()
                throw error
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
    }

    func setTimeout(seconds: Int) {
        deadline?.cancel()
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            self?.fail(StreetError.timeout)
        }
    }

    func finish(_ result: Result<Value, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        deadline?.cancel()
        deadline = nil
        continuation.resume(with: result)
    }

    func fail(_ error: Error, missing: StreetError = .noResults) {
        // MapKit can wrap a transport error inside a generic server failure.
        var cause = error
        for _ in 0..<3 {
            switch cause {
            case is StreetError, is CancellationError: return finish(.failure(cause))
            case MKError.loadingThrottled: return finish(.failure(StreetError.throttled))
            case MKError.placemarkNotFound: return finish(.failure(missing))
            case MKError.directionsNotFound: return finish(.failure(missing))
            case URLError.timedOut: return finish(.failure(StreetError.timeout))
            case URLError.cancelled, CLError.geocodeCanceled: return finish(.failure(CancellationError()))
            case CLError.denied: return finish(.failure(StreetError.denied))
            case CLError.locationUnknown: return finish(.failure(StreetError.location))
            default: break
            }
            guard let underlying = (cause as NSError).userInfo[NSUnderlyingErrorKey] as? Error else { break }
            cause = underlying
        }
        finish(.failure(StreetError.unavailable))
    }
}

// CLLocationManager dispatches delegate events on the run loop where it was created.
@MainActor
private final class ForegroundFix: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let request = AppleRequest<GeoPoint>()
    private var prompted = false
    private var requested = false

    func fetch() async throws -> GeoPoint {
        manager.desiredAccuracy = kCLLocationAccuracyBest
        defer { manager.delegate = nil }
        return try await request.run(seconds: 45, cancel: manager.stopUpdatingLocation) { _ in
            manager.delegate = self
            locationManagerDidChangeAuthorization(manager)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard request.pending else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            guard !prompted else { return }
            prompted = true
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            guard manager.accuracyAuthorization == .fullAccuracy else {
                return request.fail(StreetError.imprecise)
            }
            guard !requested else { return }
            requested = true
            request.setTimeout(seconds: 16)
            manager.requestLocation()
        case .denied, .restricted: request.fail(StreetError.denied)
        @unknown default: request.fail(StreetError.location)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: break
        default: return request.fail(StreetError.denied)
        }
        let fresh = locations.reversed().filter {
            $0.horizontalAccuracy >= 0 && CLLocationCoordinate2DIsValid($0.coordinate)
                && abs($0.timestamp.timeIntervalSinceNow) <= 30
        }
        guard !fresh.isEmpty else { return request.fail(StreetError.location) }
        guard let fix = fresh.first(where: { $0.horizontalAccuracy <= 100 }),
            manager.accuracyAuthorization == .fullAccuracy
        else { return request.fail(StreetError.imprecise) }
        request.finish(.success(GeoPoint(fix.coordinate)))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        request.fail(error)
    }
}
