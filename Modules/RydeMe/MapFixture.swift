#if DEBUG
    import Foundation

    // Only compiled in debug builds. Release builds use the selected provider.
    @MainActor final class FixtureMap: StreetService {
        let mode: String
        init(mode: String) { self.mode = mode }
        static var failNextTileSource = ProcessInfo.processInfo.environment["RYDE_FIXTURE"] == "missingTiles"
        static let origin = GeoPoint(latitude: 31.2304, longitude: 121.4737)
        func locate() async throws -> GeoPoint {
            if mode == "denied" { throw StreetError.denied }
            if mode == "imprecise" { throw StreetError.imprecise }
            return Self.origin
        }
        func describe(_ point: GeoPoint, english: Bool) async -> MapPlace {
            MapPlace(name: point == Self.origin ? "人民广场" : "自选位置", area: "上海市黄浦区", point: point)
        }
        func search(_ text: String, near: GeoPoint?, english: Bool) async throws -> [MapPlace] {
            if text == "停车场" || text == "Parking" {
                return try await nearby(near ?? Self.origin, radius: 3000, english: english)
            }
            return [
                MapPlace(name: "外滩", area: "上海市黄浦区中山东一路", point: .init(latitude: 31.2374, longitude: 121.4895))
            ]
        }
        func nearby(_ point: GeoPoint, radius: Double, english: Bool) async throws -> [MapPlace] {
            (0..<7).map { i in
                MapPlace(
                    name: "停车场 \(i+1)", area: "上海市",
                    point: point.offset(meters: Double(650 + i * 90), bearing: Double(i) * 0.94))
            }
        }
        func route(from: GeoPoint, to: GeoPoint) async throws -> RoadPath {
            if mode == "noroute" { throw StreetError.noRoute }
            let approach = to == Self.origin
            return RoadPath(
                points: [
                    from, .init(latitude: from.latitude, longitude: (from.longitude + to.longitude) / 2),
                    .init(latitude: to.latitude, longitude: (from.longitude + to.longitude) / 2), to,
                ], meters: approach ? 1600 : 2500, seconds: approach ? 12 : 90)
        }
    }
#endif
