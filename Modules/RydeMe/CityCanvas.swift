import MapKit
import MapLibre

// The vector source reads its versioned tile URLs from OpenFreeMap's TileJSON.
// Styles are bundled and POI images are generated locally at the display scale.
@MainActor private enum CityStyle {
    private static let symbols = [
        "museum": "building.columns.fill", "sight": "camera.fill", "bar": "wineglass.fill",
        "bed": "bed.double.fill", "rail": "tram.fill", "fuel": "fuelpump.fill",
    ]
    static let spacers = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
    static let icons = symbols.mapValues { symbol in
        let size = CGSize(width: 22, height: 22)
        let configuration = UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        return UIGraphicsImageRenderer(size: size).image { _ in
            guard let glyph = UIImage(systemName: symbol, withConfiguration: configuration) else { return }
            let scale = min(16 / glyph.size.width, 14 / glyph.size.height)
            let w = glyph.size.width * scale, h = glyph.size.height * scale
            let rect = CGRect(x: (22 - w) / 2, y: (22 - h) / 2, width: w, height: h)
            let rim = glyph.withTintColor(MapArt.ink, renderingMode: .alwaysOriginal)
            for n in 0..<14 {
                let angle = CGFloat(n) * .pi / 7
                rim.draw(in: rect.offsetBy(dx: 1.7 * cos(angle), dy: 1.7 * sin(angle)))
            }
            glyph.withTintColor(.white, renderingMode: .alwaysOriginal).draw(in: rect)
        }
    }
    static let chinese = make(english: false)
    static let english = make(english: true)

    private static func make(english: Bool) -> String {
        typealias Object = [String: Any]
        let empty = #"{"version":8,"sources":{},"layers":[]}"#
        guard let file = Bundle.main.url(forResource: "CityStyle", withExtension: "json"),
              let data = try? Data(contentsOf: file),
              var style = try? JSONSerialization.jsonObject(with: data) as? Object,
              var layers = style["layers"] as? [Object] else { return empty }
        for index in layers.indices {
            guard let name = layers[index]["id"] as? String, name.hasPrefix("label-"),
                  var layout = layers[index]["layout"] as? Object else { continue }
            if english {
                layout["text-field"] = ["coalesce", ["get", "name:en"], ["get", "name:latin"],
                                        ["get", "name_en"], ["get", "name"], ""] as [Any]
            }
            if (name == "label-attraction" || name == "label-landmark"), let title = layout["text-field"] {
                // At overview scale let the glyph carry the category without competing with district names.
                layout["text-field"] = ["step", ["zoom"], "", name == "label-landmark" ? 13.7 : 14.2, title] as [Any]
            }
            layers[index]["layout"] = layout
        }
        let amenities: [(String, String, Double)] = [
            ("railway", "rail", 12), ("lodging", "bed", 12.6), ("bar", "bar", 12.6), ("fuel", "fuel", 13),
        ]
        for (kind, image, zoom) in amenities {
            layers.insert([
                "id": "poi-" + kind, "type": "symbol", "source": "city", "source-layer": "poi", "minzoom": zoom,
                "filter": ["==", "class", kind],
                "layout": ["icon-image": image, "icon-padding": image == "rail" ? 45 : 28] as Object,
            ], at: layers.firstIndex { $0["id"] as? String == "label-street" } ?? layers.count)
        }
        // Reserve the route in MapLibre's label placement pass. This source changes only
        // when the itinerary changes. Animation is handled separately by RouteRibbon.
        var sources = style["sources"] as? Object ?? [:]
        sources["itinerary"] = ["type": "geojson", "data": ["type": "FeatureCollection", "features": []] as Object] as Object
        style["sources"] = sources
        layers.append([
            "id": "route-spacing", "type": "symbol", "source": "itinerary",
            "layout": ["symbol-placement": "line", "symbol-spacing": 22, "icon-image": "spacing",
                       "icon-padding": 9, "icon-allow-overlap": true, "icon-ignore-placement": false] as Object,
        ])
        style["layers"] = layers
        guard let json = try? JSONSerialization.data(withJSONObject: style) else { return empty }
        return String(decoding: json, as: UTF8.self)
    }
}

final class CityCanvas: UIView, MLNMapViewDelegate {
    let map: MLNMapView
    var changed: (() -> Void)?
    var gesture: (() -> Void)?
    var report: ((TileState) -> Void)?
    private let ribbon = RouteRibbon()
    private var state: TileState = .loading
    private var timeout: Task<Void, Never>?
    private var available = Set<Tile>()
    private var expected: Tile?
    private var itinerary: MLNPolyline?
    private struct Tile: Hashable { let x, y, z: Int }

    init(english: Bool) {
        var json = english ? CityStyle.english : CityStyle.chinese
        #if DEBUG
            if FixtureMap.failNextTileSource {
                FixtureMap.failNextTileSource = false
                json = #"{"version":8,"sources":{},"layers":[]}"#
            }
        #endif
        map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 390, height: 400), styleJSON: json)
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 29/255, green: 29/255, blue: 50/255, alpha: 1)
        clipsToBounds = true
        map.automaticallyAdjustsContentInset = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsCompassView = false
        map.showsScale = false
        // Keep the native attribution entry alongside RoadMap's bilingual credits.
        map.logoView.isHidden = true
        map.minimumZoomLevel = 2
        map.maximumZoomLevel = 18.25
        map.prefetchesTiles = false
        // A phone-sized overview otherwise gets only motorways and stations at z12.
        map.tileLodZoomShift = 1.35
        map.delegate = self
        if let style = map.style { installIcons(on: style) }
        addSubview(map)
        addSubview(ribbon)
    }
    required init?(coder: NSCoder) { nil }
    func detach() {
        map.delegate = nil
        timeout?.cancel()
        changed = nil
        gesture = nil
        report = nil
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard !bounds.isEmpty else { return }
        map.frame = bounds
        ribbon.frame = bounds
        cameraMoved()
    }
    func route(_ road: StreetRoad, from: GeoPoint?, to: GeoPoint?) {
        ribbon.setRoute(road, from: from, to: to)
        let points = road.points.map(\.coordinate)
        itinerary = points.count >= 2 ? MLNPolyline(coordinates: points, count: UInt(points.count)) : nil
        (map.style?.source(withIdentifier: "itinerary") as? MLNShapeSource)?.shape = itinerary
    }
    func progress(_ amount: Double) { ribbon.fraction = amount }
    func frame(_ rect: MKMapRect, padding: UIEdgeInsets) {
        let w = max(1, bounds.width - padding.left - padding.right)
        let h = max(1, bounds.height - padding.top - padding.bottom)
        let scale = min(w / max(1, rect.width), h / max(1, rect.height))
        let zoom = min(16.35, max(2, log2(scale * MKMapSize.world.width / 512)))
        let factor = MKMapSize.world.width / (512 * exp2(zoom))
        let middle = MKMapPoint(x: rect.midX + (padding.right - padding.left) * factor * 0.5,
                                y: rect.midY + (padding.bottom - padding.top) * factor * 0.5)
        map.setCenter(middle.coordinate, zoomLevel: zoom, animated: false)
        cameraMoved()
    }
    func center(_ point: CLLocationCoordinate2D, meters: Double) {
        let mpp = meters / max(1, min(bounds.width, bounds.height))
        let zoom = log2(MKMetersPerMapPointAtLatitude(point.latitude) * MKMapSize.world.width / 512 / mpp)
        map.setCenter(point, zoomLevel: min(17, max(2, zoom)), animated: false)
        cameraMoved()
    }
    func follow(_ point: CLLocationCoordinate2D) {
        map.setCenter(point, animated: false)
        cameraMoved()
    }
    func mapViewRegionIsChanging(_ mapView: MLNMapView) { cameraMoved() }
    func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) { cameraMoved() }
    func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool) {
        if !reason.intersection([.gesturePan, .gesturePinch, .gestureZoomIn, .gestureZoomOut, .gestureOneFingerZoom]).isEmpty {
            gesture?()
        }
    }
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        installIcons(on: style)
        cameraMoved()
    }
    private func installIcons(on style: MLNStyle) {
        style.setImage(CityStyle.spacers, forName: "spacing")
        for (name, image) in CityStyle.icons { style.setImage(image, forName: name) }
        (style.source(withIdentifier: "itinerary") as? MLNShapeSource)?.shape = itinerary
    }
    func mapView(_ mapView: MLNMapView, didFailToLoadImage imageName: String) -> UIImage? {
        imageName == "spacing" ? CityStyle.spacers : CityStyle.icons[imageName]
    }
    func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error) { status(.unavailable) }
    private func status(_ next: TileState) {
        guard next != state else { return }
        state = next
        DispatchQueue.main.async { [weak self] in self?.report?(next) }
    }
    private func cameraMoved() {
        guard !bounds.isEmpty, map.zoomLevel.isFinite else { return }
        let center = MKMapPoint(map.centerCoordinate)
        guard center.x.isFinite, center.y.isFinite else { return }
        ribbon.camera(center, zoom: map.zoomLevel)
        changed?()
        let z = min(14, max(0, Int(floor(map.zoomLevel + map.tileLodZoomShift))))
        let side = MKMapSize.world.width / exp2(Double(z))
        let tile = Tile(x: Int(floor(center.x / side)), y: Int(floor(center.y / side)), z: z)
        guard tile != expected else { return }
        expected = tile
        checkCoverage()
    }
    private func checkCoverage() {
        guard let expected else { return }
        if available.contains(expected) {
            timeout?.cancel()
            timeout = nil
            status(.visible)
        } else if timeout == nil {
            timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(10)) } catch { return }
                self?.status(.unavailable)
                self?.timeout = nil
            }
        }
    }
    // The SDK can report tile parsing on a worker thread. Never touch UIKit there.
    nonisolated func mapView(_ mapView: MLNMapView, tileDidTriggerAction operation: MLNTileOperation,
                            x: Int, y: Int, z: Int, wrap: Int, overscaledZ: Int, sourceID: String) {
        guard sourceID == "city", operation == .endParse || operation == .error else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let tile = Tile(x: x, y: y, z: z)
            if operation == .endParse {
                if self.available.count > 384 { self.available.removeAll(keepingCapacity: true) }
                self.available.insert(tile)
                self.checkCoverage()
            } else if self.expected == tile && !self.available.contains(tile) { self.status(.unavailable) }
        }
    }
}

// North-up, flat Web Mercator. Cache projected geometry when following the car.
// The route and arrows stay drawable even if the next background tile is late.
private final class RouteRibbon: UIView {
    private var road = StreetRoad([])
    private var centerPoint = MKMapPoint()
    private var scale = 0.0
    private var path: CGPath?
    private var arrows: CGPath?
    private var access: CGPath?
    private var startPoint: MKMapPoint?
    private var endPoint: MKMapPoint?
    var fraction = 0.0 { didSet { if oldValue != fraction { setNeedsDisplay() } } }
    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { nil }
    func setRoute(_ next: StreetRoad, from: GeoPoint?, to: GeoPoint?) {
        road = next
        startPoint = from.flatMap(streetCoordinate).map(MKMapPoint.init)
        endPoint = to.flatMap(streetCoordinate).map(MKMapPoint.init)
        path = nil
        setNeedsDisplay()
    }
    func camera(_ center: MKMapPoint, zoom: Double) {
        let factor = 512 * exp2(zoom) / MKMapSize.world.width
        guard scale != factor || centerPoint.x != center.x || centerPoint.y != center.y else { return }
        if factor != scale { path = nil }
        scale = factor
        centerPoint = center
        if !road.points.isEmpty { setNeedsDisplay() }
    }
    private func buildPath(around first: MKMapPoint) {
        let main = CGMutablePath(), marks = CGMutablePath(), links = CGMutablePath()
        var previous = CGPoint.zero
        func project(_ p: MKMapPoint) -> CGPoint {
            CGPoint(x: (p.x - first.x) * scale, y: (p.y - first.y) * scale)
        }
        main.move(to: previous)
        for p in road.points.dropFirst() {
            previous = project(p)
            main.addLine(to: previous)
        }
        // One footprint per chevron, independent of how densely the routing service
        // samples a bend. Skip sharp turns where a straight arrow is ambiguous.
        let meters = MKMetersPerMapPointAtLatitude(first.coordinate.latitude) / scale
        let length = road.distances.last ?? 0
        struct Cell: Hashable { let x, y: Int }
        var reserved = Set<Cell>()
        for d in stride(from: 37 * meters, to: length - 21 * meters, by: max(46 * meters, length / 8192)) {
            // Outbound and return lanes can share pixels at overview scale.
            for distance in [d, d + 16 * meters] {
                let point = project(road.sample(distance))
                let col = Int(floor(point.x / 8)), row = Int(floor(point.y / 8))
                guard !reserved.contains(Cell(x: col, y: row)) else { continue }
                let a = project(road.sample(distance - 3 * meters)), b = project(road.sample(distance + 3 * meters))
                let dx = b.x - a.x, dy = b.y - a.y, span = hypot(dx, dy)
                guard span >= 5.3 else { continue }
                let tx = dx / span, ty = dy / span, x = point.x, y = point.y
                marks.move(to: CGPoint(x: x - 1.6 * tx + 2 * ty, y: y - 1.6 * ty - 2 * tx))
                marks.addLine(to: CGPoint(x: x + 1.4 * tx, y: y + 1.4 * ty))
                marks.addLine(to: CGPoint(x: x - 1.6 * tx - 2 * ty, y: y - 1.6 * ty + 2 * tx))
                for i in col-1...col+1 {
                    for j in row-1...row+1 { reserved.insert(Cell(x: i, y: j)) }
                }
                break
            }
        }
        if let startPoint { links.move(to: .zero); links.addLine(to: project(startPoint)) }
        if let endPoint { links.move(to: previous); links.addLine(to: project(endPoint)) }
        path = main
        arrows = marks
        access = links
    }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let first = road.points.first,
              let total = road.distances.last, total > 0, scale > 0 else { return }
        if path == nil { buildPath(around: first) }
        ctx.translateBy(x: bounds.midX + (first.x - centerPoint.x) * scale,
                        y: bounds.midY + (first.y - centerPoint.y) * scale)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        func stroke(_ line: CGPath?, _ width: CGFloat, _ color: UIColor) {
            guard let line else { return }
            ctx.setLineWidth(width)
            ctx.setStrokeColor(color.cgColor)
            ctx.addPath(line)
            ctx.strokePath()
        }
        ctx.setLineDash(phase: 0, lengths: [1, 5])
        stroke(access, 4.4, MapArt.ink)
        stroke(access, 2.5, .white)
        ctx.setLineDash(phase: 0, lengths: [])
        stroke(path, 10.3, MapArt.ink)
        stroke(path, 6.6, fraction > 0 ? MapArt.mint : MapArt.pink)
        if fraction > 0, fraction < 1 {
            // Paint the remaining route last so a return leg stays visible at a U-turn.
            let remaining = CGMutablePath()
            let distance = fraction * total
            let here = road.sample(distance)
            remaining.move(to: CGPoint(x: (here.x - first.x) * scale, y: (here.y - first.y) * scale))
            for index in 1..<road.points.count where road.distances[index] > distance {
                let p = road.points[index]
                remaining.addLine(to: CGPoint(x: (p.x - first.x) * scale, y: (p.y - first.y) * scale))
            }
            stroke(remaining, 6.6, MapArt.pink)
        }
        stroke(arrows, 1.55, MapArt.ink.withAlphaComponent(0.9))
    }
}
