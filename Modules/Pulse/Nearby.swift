import Combine
import CoreLocation

struct NearbyPoint: Equatable {
    let key: String
    let meters: Int
    var distance: String {
        if meters < 100 { return "100 米内" }
        if meters < 1000 { return "约 \((meters+25)/50*50) 米" }
        return String(format: "约 %.1f 公里", Double(meters) / 1000)
    }
    // Reference points for the built-in POIs. Large sites use a popular viewing area.
    static let places: [(String, Double, Double)] = [
        ("empire", 40.74844, -73.98566), ("liberty", 40.68925, -74.04450),
        ("goldengate", 37.81993, -122.47831), ("eiffel", 48.85837, 2.29448),
        ("louvre", 48.86061, 2.33764), ("bigben", 51.50073, -0.12463),
        ("towerbridge", 51.50546, -0.07536), ("colosseum", 41.89021, 12.49223),
        ("sydney", -33.85678, 151.21530), ("pyramid", 29.97923, 31.13420),
        ("taj", 27.17514, 78.04214), ("fuji", 35.36064, 138.72736),
        ("tokyotower", 35.65858, 139.74543), ("wall", 40.35404, 116.01528),
        ("forbidden", 39.91635, 116.39716), ("heaven", 39.88375, 116.40664),
        ("pearl", 31.23969, 121.49976), ("shanghai", 31.23355, 121.50557),
        ("canton", 23.10848, 113.31917), ("taipei", 25.03397, 121.56447),
        ("burj", 25.19720, 55.27438),
    ]
    static func closest(to location: CLLocation) -> NearbyPoint? {
        places.compactMap { entry -> NearbyPoint? in
            let distance = location.distance(from: CLLocation(latitude: entry.1, longitude: entry.2))
            guard distance <= 2000 else { return nil }
            return NearbyPoint(key: entry.0, meters: Int(distance.rounded()))
        }.min { $0.meters < $1.meters }
    }
}

// Initialized and called on the main thread. No background monitoring or geofences.
final class Nearby: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var point: NearbyPoint?
    @Published private(set) var denied = false
    private lazy var manager: CLLocationManager = {
        let location = CLLocationManager()
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyHundredMeters
        location.distanceFilter = 60
        return location
    }()
    private var watching = false

    func update(_ on: Bool) {
        if on {
            watching = true
            authorize()
        } else if watching {
            watching = false
            point = nil
            manager.stopUpdatingLocation()
        }
    }
    private func authorize() {
        guard watching else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            denied = false
            manager.startUpdatingLocation()
        default:
            denied = true
            point = nil
            manager.stopUpdatingLocation()
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { authorize() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard watching, let fix = locations.last, (0...500).contains(fix.horizontalAccuracy),
            abs(fix.timestamp.timeIntervalSinceNow) < 90
        else { return }
        point = NearbyPoint.closest(to: fix)
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        point = nil
        if (error as? CLError)?.code == .denied { denied = true }
    }
}
