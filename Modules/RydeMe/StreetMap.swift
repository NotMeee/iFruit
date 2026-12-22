import MapKit
import MapLibre
import SwiftUI

func streetCoordinate(_ point: GeoPoint) -> CLLocationCoordinate2D? {
    let value = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
    return CLLocationCoordinate2DIsValid(value) && abs(value.latitude) < 85.051129 ? value : nil
}

struct StreetMap: UIViewRepresentable {
    let start: GeoPoint?
    let end: GeoPoint?
    let path: [GeoPoint]
    let progress: Double?
    let nearby: [GeoPoint]
    let follow: Bool
    let refocus: Int
    let onPick: ((GeoPoint) -> Void)?
    let city: Bool
    let english: Bool
    let tileState: (TileState) -> Void

    func makeUIView(context: Context) -> Surface { Surface(config: self) }

    func updateUIView(_ view: Surface, context: Context) { view.apply(self) }

    static func dismantleUIView(_ view: Surface, coordinator: ()) { view.detach() }

    // The noninteractive artwork is kept separate from MapKit's controls and attribution.
    final class Surface: UIView, MKMapViewDelegate, UIGestureRecognizerDelegate {
        private let map: MKMapView?
        private let city: CityCanvas?
        private let baseView: UIView
        private var touchView: UIView { city?.map ?? baseView }
        private let pickup = UIImageView(image: MapArt.pickup)
        private let drop = UIImageView(image: MapArt.drop)
        private let car = UIImageView(image: MapArt.vehicle)
        private let pickupStem = CAShapeLayer()
        private let dropStem = CAShapeLayer()
        private var fleet: [(CLLocationCoordinate2D, UIImageView)] = []
        private var input: StreetMap?
        private var road = StreetRoad([])
        private var traveled: MKPolylineRenderer?
        private var position: CLLocationCoordinate2D?
        private var framedSize = CGSize.zero
        private var needsFit = true
        private var adjustedByUser = false
        private var link: CADisplayLink?
        private var began: CFTimeInterval = 0
        private var from = 0.0
        private var fraction = 0.0
        private var target = 0.0
        private var heading = 0.0
        private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(picked(_:)))

        init(config: StreetMap) {
            if config.city {
                let canvas = CityCanvas(english: config.english)
                city = canvas
                baseView = canvas
                map = nil
            } else {
                let view = MKMapView()
                map = view
                baseView = view
                city = nil
            }
            super.init(frame: .zero)
            clipsToBounds = true
            if let map {
                map.overrideUserInterfaceStyle = .dark
                let style = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
                style.pointOfInterestFilter = .excludingAll
                map.preferredConfiguration = style
                map.isPitchEnabled = false
                map.isRotateEnabled = false
                map.showsCompass = false
                map.delegate = self
            }
            city?.report = config.tileState
            city?.changed = { [weak self] in self?.placeMarkers() }
            city?.gesture = { [weak self] in self?.adjustedByUser = true }
            addSubview(baseView)
            for (stem, color) in [(pickupStem, MapArt.mint), (dropStem, MapArt.pink)] {
                stem.strokeColor = color.cgColor
                stem.lineWidth = 1.5
                stem.lineCap = .round
                stem.actions = ["path": NSNull()]
                layer.addSublayer(stem)
            }
            for view in [pickup, drop, car] {
                view.isHidden = true
                addSubview(view)
            }
            tap.cancelsTouchesInView = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            tap.isEnabled = false
            touchView.addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { nil }

        func detach() {
            stopMotion()
            city?.detach()
            map?.delegate = nil
            touchView.removeGestureRecognizer(tap)
            input = nil
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            baseView.frame = bounds
            city?.layoutIfNeeded()
            pickupStem.frame = bounds
            dropStem.frame = bounds
            guard input != nil, bounds.width > 0, bounds.height > 0 else { return }
            if needsFit || framedSize != bounds.size {
                needsFit = false
                framedSize = bounds.size
                fit()
            }
            placeMarkers()
        }

        func apply(_ next: StreetMap) {
            let old = input
            input = next
            if tap.isEnabled != (next.onPick != nil) { tap.isEnabled = next.onPick != nil }
            let reroute = old?.path != next.path
            if reroute {
                if let map { map.removeOverlays(map.overlays) }
                traveled = nil
                road = StreetRoad(next.path)
                if let map, let base = road.base, let progress = road.progress {
                    map.addOverlay(base, level: .aboveLabels)
                    map.insertOverlay(progress, above: base)
                }
            }
            if reroute || old?.start != next.start || old?.end != next.end {
                city?.route(road, from: next.start, to: next.end)
            }
            let fleetChanged = old?.nearby != next.nearby
            if fleetChanged {
                for (_, view) in fleet { view.removeFromSuperview() }
                fleet = next.nearby.compactMap(streetCoordinate).enumerated().map { index, point in
                    let view = UIImageView(image: MapArt.nearby)
                    view.transform = CGAffineTransform(rotationAngle: CGFloat(index) * 2.4 + 0.6)
                    view.isHidden = true
                    insertSubview(view, belowSubview: pickup)
                    return (point, view)
                }
            }
            let modeChanged = (old?.progress == nil) != (next.progress == nil)
            let newView =
                reroute || old?.start != next.start || old?.end != next.end || old?.follow != next.follow
                || old?.refocus != next.refocus || (modeChanged && next.follow)
            if newView { adjustedByUser = false }
            if newView || (fleetChanged && next.end == nil && !adjustedByUser) {
                needsFit = true
                setNeedsLayout()
            }
            if reroute || old?.progress != next.progress {
                let value = next.progress ?? 0
                target = value.isFinite ? max(0, min(1, value)) : 0
                if reroute || modeChanged || road.base == nil || UIAccessibility.isReduceMotionEnabled
                    || window == nil || target == fraction
                {
                    stopMotion()
                    move(to: target, immediate: true)
                } else {
                    from = fraction
                    began = CACurrentMediaTime()
                    if link == nil {
                        let clock = CADisplayLink(
                            target: FrameTarget(self), selector: #selector(FrameTarget.tick(_:)))
                        clock.preferredFramesPerSecond = 30
                        clock.add(to: .main, forMode: .common)
                        link = clock
                    }
                }
            }
            let canPan = !next.follow || position == nil
            if let map, map.isScrollEnabled != canPan { map.isScrollEnabled = canPan }
            if let city, city.map.isScrollEnabled != canPan { city.map.isScrollEnabled = canPan }
            if fleetChanged { placeMarkers() }
        }

        private func fit() {
            guard let input else { return }
            if input.follow, let position {
                center(position, meters: city == nil ? 1_100 : 940)
                return
            }
            var rect = road.base?.boundingMapRect ?? .null
            let anchors = [
                input.start.flatMap(streetCoordinate), input.end.flatMap(streetCoordinate), road.firstCoordinate,
            ]
            for case let point? in anchors {
                let p = MKMapPoint(point)
                rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 0.1, height: 0.1))
            }
            guard !rect.isNull else {
                center(CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737), meters: 2_700)
                return
            }
            let middle = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
            if max(rect.width, rect.height) * MKMetersPerMapPointAtLatitude(middle.latitude) < 1 {
                let nearest = fleet.map { MKMapPoint($0.0).distance(to: MKMapPoint(middle)) }.sorted()
                let visible = nearest.prefix(3).last ?? 0
                center(middle, meters: max(1_800, min(city == nil ? 9000 : 5100, visible * 2.65)))
            } else {
                let h = min(46, bounds.width * 0.18)
                let pad = UIEdgeInsets(
                    top: min(105, bounds.height * 0.35), left: h,
                    bottom: min(75, bounds.height * 0.35), right: h)
                if let city {
                    let compact = input.progress != nil
                    let y = min(bounds.height * 0.30, compact ? 82 : 94)
                    let margin = min(h, compact ? 38 : 44)
                    let padding = UIEdgeInsets(top: y, left: margin, bottom: min(63, y), right: margin)
                    city.frame(rect, padding: padding)
                } else { map?.setVisibleMapRect(rect, edgePadding: pad, animated: false) }
            }
        }

        private func center(_ point: CLLocationCoordinate2D, meters: Double) {
            city?.center(point, meters: meters)
            map?.setRegion(
                MKCoordinateRegion(center: point, latitudinalMeters: meters, longitudinalMeters: meters),
                animated: false)
        }

        private func stopMotion() {
            link?.invalidate()
            link = nil
        }

        // The run loop owns the display link. Never let its target retain this view or the pick callback.
        private final class FrameTarget: NSObject {
            weak var owner: Surface?
            init(_ owner: Surface) { self.owner = owner }

            @MainActor @objc func tick(_ clock: CADisplayLink) {
                guard let owner else {
                    clock.invalidate()
                    return
                }
                let t = min(1, max(0, (clock.targetTimestamp - owner.began) / 0.30))
                owner.move(
                    to: t >= 1 ? owner.target : owner.from + (owner.target - owner.from) * t, immediate: false)
                if t >= 1 { owner.stopMotion() }
            }
        }

        private func move(to value: Double, immediate: Bool) {
            fraction = value
            city?.progress(value)
            guard input?.progress != nil, let pose = road.pose(at: value) else {
                position = nil
                traveled?.strokeEnd = 0
                placeMarkers()
                return
            }
            position = pose.point
            let turn = pose.angle - heading
            heading = immediate ? pose.angle : heading + atan2(sin(turn), cos(turn)) * 0.50
            car.transform = CGAffineTransform(rotationAngle: heading)
            traveled?.strokeEnd = value
            if input?.follow == true, !needsFit {
                map?.setCenter(pose.point, animated: false)
                city?.follow(pose.point)
            }
            placeMarkers()
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKPolylineRenderer(polyline: line)
            renderer.lineWidth = 6
            renderer.lineCap = .round
            renderer.lineJoin = .round
            renderer.strokeColor = MapArt.pink
            if line === road.progress {
                renderer.strokeColor = MapArt.mint
                renderer.strokeEnd = fraction
                traveled = renderer
            }
            return renderer
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) { placeMarkers() }

        func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
            placeMarkers()
        }

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            if mapView.subviews.contains(where: { view in
                view.gestureRecognizers?.contains(where: { $0.state == .began || $0.state == .changed }) == true
            }) {
                adjustedByUser = true
            }
        }

        private var markerArea: CGRect {
            bounds.inset(by: baseView.safeAreaInsets).inset(by: UIEdgeInsets(top: 0, left: 0, bottom: city == nil ? 36 : 26, right: 0))
        }

        private func placeMarkers() {
            guard let input, !needsFit, !bounds.isEmpty else { return }
            let area = markerArea
            var taken: [CGRect] = []
            if city != nil {
                let booking = input.progress == nil
                taken.append(CGRect(x: 0, y: bounds.height - 51, width: 53, height: 51))
                if booking { taken.append(CGRect(x: 0, y: 0, width: input.english ? 230 : 187, height: 58)) }
                taken.append(CGRect(x: bounds.width - (booking ? 60 : 104), y: 0, width: booking ? 60 : 104,
                                    height: booking ? 115 : 55))
            }
            func place(
                _ view: UIImageView, _ point: CLLocationCoordinate2D?, offset: CGFloat = 0,
                stem: CAShapeLayer? = nil
            ) {
                stem?.path = nil
                guard let point else {
                    view.isHidden = true
                    return
                }
                guard let screen = city?.map.convert(point, toPointTo: self) ?? map?.convert(point, toPointTo: self) else { return }
                guard area.contains(screen) else {
                    view.isHidden = true
                    return
                }
                view.center = CGPoint(x: screen.x, y: screen.y - offset)
                var frame = view.frame.insetBy(dx: 2, dy: 2)
                func available(_ rect: CGRect) -> Bool {
                    area.contains(rect) && !taken.contains(where: { $0.intersects(rect) })
                }
                if !available(frame) {
                    // Lift the pin away from the car on arrival, keeping the actual stop anchored.
                    guard let stem else {
                        view.isHidden = true
                        return
                    }
                    let shifts = [
                        CGPoint(x: 0, y: -50), CGPoint(x: 51, y: 0),
                        CGPoint(x: -51, y: 0), CGPoint(x: 0, y: 52),
                    ]
                    guard let shift = shifts.first(where: { available(frame.offsetBy(dx: $0.x, dy: $0.y)) })
                    else {
                        view.isHidden = true
                        return
                    }
                    frame = frame.offsetBy(dx: shift.x, dy: shift.y)
                    view.center = CGPoint(x: frame.midX, y: frame.midY)
                    let path = CGMutablePath()
                    path.move(to: screen)
                    path.addLine(to: CGPoint(x: screen.x + shift.x, y: screen.y + shift.y))
                    stem.path = path
                }
                view.isHidden = false
                taken.append(frame)
            }
            place(car, position)
            place(drop, input.end.flatMap(streetCoordinate), offset: 17, stem: dropStem)
            place(pickup, input.start.flatMap(streetCoordinate), stem: pickupStem)
            for (point, view) in fleet {
                // Keep parked cars from obscuring the itinerary on the quote screen.
                if let city, let base = road.base {
                    let radius = 18 * MKMapSize.world.width / (512 * exp2(city.map.zoomLevel))
                    let p = MKMapPoint(point)
                    if base.intersects(MKMapRect(x: p.x - radius, y: p.y - radius, width: 2 * radius, height: 2 * radius)) {
                        view.isHidden = true
                        continue
                    }
                }
                place(view, point)
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard input?.onPick != nil, markerArea.contains(touch.location(in: self)) else { return false }
            var view = touch.view
            while let current = view, current !== touchView {
                if current is UIControl { return false }
                view = current.superview
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            guard let other = otherGestureRecognizer as? UITapGestureRecognizer else { return false }
            return other.numberOfTapsRequired > 1
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc private func picked(_ sender: UITapGestureRecognizer) {
            guard sender.state == .ended, let pick = input?.onPick else { return }
            let touch = sender.location(in: touchView)
            guard let point = city?.map.convert(touch, toCoordinateFrom: touchView)
                ?? map?.convert(touch, toCoordinateFrom: touchView) else { return }
            guard CLLocationCoordinate2DIsValid(point) else { return }
            pick(GeoPoint(latitude: point.latitude, longitude: point.longitude))
        }
    }
}

// A cumulative length index keeps sampling logarithmic even on very detailed road geometry.
struct StreetRoad {
    let base: MKPolyline?
    let progress: MKPolyline?
    let points: [MKMapPoint]
    let distances: [Double]
    var firstCoordinate: CLLocationCoordinate2D? { points.first?.coordinate }

    init(_ path: [GeoPoint]) {
        var points: [MKMapPoint] = []
        var distances: [Double] = []
        var total = 0.0
        for value in path {
            guard let coordinate = streetCoordinate(value) else { continue }
            let point = MKMapPoint(coordinate)
            if let last = points.last {
                let distance = last.distance(to: point)
                guard distance.isFinite, distance > 0.001 else { continue }
                total += distance
            }
            distances.append(total)
            points.append(point)
        }
        self.points = points
        self.distances = distances
        base = points.count > 1 ? MKPolyline(points: points, count: points.count) : nil
        progress = points.count > 1 ? MKPolyline(points: points, count: points.count) : nil
    }

    func sample(_ distance: Double) -> MKMapPoint {
        var low = 0
        var high = points.count - 1
        while high > low + 1 {
            let mid = (low + high) / 2
            if distances[mid] <= distance { low = mid } else { high = mid }
        }
        let t = (distance - distances[low]) / (distances[high] - distances[low])
        let a = points[low]
        let b = points[high]
        return MKMapPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    func pose(at fraction: Double) -> (point: CLLocationCoordinate2D, angle: Double)? {
        guard let total = distances.last else { return nil }
        guard total > 0 else { return (points[0].coordinate, 0) }
        let distance = total * fraction
        let radius = min(7, total * 0.03)
        let a = sample(max(0, distance - radius))
        let b = sample(min(total, distance + radius))
        return (sample(distance).coordinate, atan2(b.x - a.x, a.y - b.y))
    }
}

// Rasterized once at display scale. Both cars point north before applying their road heading.
@MainActor
enum MapArt {
    static let mint = UIColor(red: 105 / 255, green: 239 / 255, blue: 206 / 255, alpha: 1)
    static let pink = UIColor(red: 1, green: 89 / 255, blue: 157 / 255, alpha: 1)
    static let ink = UIColor(red: 0.07, green: 0.067, blue: 0.13, alpha: 1)
    static let pickup = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { _ in
        func disc(_ inset: CGFloat, _ color: UIColor) {
            color.setFill()
            UIBezierPath(ovalIn: CGRect(x: inset, y: inset, width: 32 - 2 * inset, height: 32 - 2 * inset)).fill()
        }
        disc(0, mint.withAlphaComponent(0.21))
        disc(4, ink)
        disc(5.5, mint)
        disc(10, ink)
        disc(13.5, .white)
    }

    static let drop = UIGraphicsImageRenderer(size: CGSize(width: 34, height: 40)).image { _ in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 17, y: 37))
        path.addCurve(
            to: CGPoint(x: 2, y: 17), controlPoint1: CGPoint(x: 14, y: 34), controlPoint2: CGPoint(x: 2, y: 27))
        path.addArc(withCenter: CGPoint(x: 17, y: 17), radius: 15, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addCurve(
            to: CGPoint(x: 17, y: 37), controlPoint1: CGPoint(x: 32, y: 27), controlPoint2: CGPoint(x: 20, y: 34))
        path.close()
        path.lineJoinStyle = .round
        path.lineWidth = 3
        ink.setStroke()
        path.stroke()
        pink.setFill()
        path.fill()
        UIColor.white.setFill()
        UIBezierPath(ovalIn: CGRect(x: 10, y: 10, width: 14, height: 14)).fill()
        ink.setFill()
        UIBezierPath(ovalIn: CGRect(x: 13, y: 13, width: 8, height: 8)).fill()
    }

    static let vehicle = makeCar(scale: 1, active: true)
    static let nearby = makeCar(scale: 0.63, active: false)

    private static func makeCar(scale: CGFloat, active: Bool) -> UIImage {
        let size = CGSize(width: 36 * scale, height: 52 * scale)
        let body = active ? mint : UIColor(red: 0.76, green: 0.76, blue: 0.87, alpha: 1)
        let shade =
            active
            ? UIColor(red: 0.1, green: 0.56, blue: 0.55, alpha: 1)
            : UIColor(red: 0.4, green: 0.4, blue: 0.57, alpha: 1)
        let glass = UIColor(red: 0.13, green: 0.19, blue: 0.29, alpha: 1)
        return UIGraphicsImageRenderer(size: size).image { image in
            let context = image.cgContext
            context.scaleBy(x: scale, y: scale)
            func panel(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: UIColor) {
                color.setFill()
                UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r).fill()
            }
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.cgColor)
            panel(4, 2, 28, 48, 10, ink)
            context.restoreGState()
            panel(5.5, 3.5, 25, 45, 8.5, active ? .white : body)
            panel(6.5, 5, 23, 42.5, 7, shade)
            panel(7, 4, 22, 41, 7, body)
            panel(12, 4, 12, 1.8, 0.9, glass)
            panel(7.5, 13, 21, 29, 6.5, ink)
            panel(9, 14, 18, 24, 5, glass)
            let reflection = UIBezierPath()
            reflection.move(to: CGPoint(x: 10, y: 19))
            reflection.addLine(to: CGPoint(x: 14, y: 14))
            reflection.addLine(to: CGPoint(x: 21, y: 14))
            reflection.addLine(to: CGPoint(x: 14, y: 21))
            reflection.close()
            UIColor.white.withAlphaComponent(0.18).setFill()
            reflection.fill()
            panel(10, 20, 16, 16, 4, body)
            panel(11, 20, 14, 1.3, 0.65, .white)
            panel(12, 23, 12, 10, 2.5, shade)
            panel(13, 24, 10, 8, 2, glass)
            panel(12, 44, 12, 2, 1, ink)
            for side in [false, true] {
                context.saveGState()
                if side {
                    context.translateBy(x: 36, y: 0)
                    context.scaleBy(x: -1, y: 1)
                }
                panel(2, 17, 6, 4, 2, ink)
                panel(2.5, 17.5, 4.5, 2.5, 1.25, body)
                panel(7, 26, 4, 1.6, 0.8, body)
                panel(7.5, 42, 5, 2.8, 1.4, ink)
                panel(7.5, 42.2, 4.5, 2, 1, pink)
                context.translateBy(x: 7.5, y: 8.5)
                context.rotate(by: -0.48)
                panel(-0.5, -1, 6.8, 3.5, 1.75, shade)
                panel(0, -1, 6, 2.7, 1.35, .white)
                context.restoreGState()
            }
        }
    }
}
