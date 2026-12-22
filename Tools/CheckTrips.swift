// Run using Tools/check-trips.sh. No map provider or device is involved.
import Foundation

@main
struct CheckTrips {
    static func main() throws {
        let defaults = Account().settings.maps
        precondition(!defaults.online && !defaults.useLocation && defaults.keepPlaceNames == nil)
        let a = GeoPoint(latitude: 0.0, longitude: 0.0)
        let b = GeoPoint(latitude: 0.0, longitude: 0.01)
        let road = RoadPath(points: [a, b], meters: 1200, seconds: 120)
        let offer = StreetOffer(
            pickup: MapPlace(name: "TEST-START", area: "TEST-AREA", point: a),
            destination: MapPlace(name: "TEST-END", area: "TEST-AREA", point: b),
            journey: road, tier: .standard)
        let date = Date(timeIntervalSince1970: 0)
        let encoder = JSONEncoder()
        var cases = 0
        for mode in [MapMode.apple, .city] {
            for keep in [nil, false, true] as [Bool?] {
                for result in [Finish.arrived, .canceled, .skipped, .missed, .early] {
                    var account = Account()
                    account.settings.maps.mode = mode
                    account.settings.maps.keepPlaceNames = keep
                    try account.bookStreet(offer, approach: road, departure: "TEST-ORIGIN", at: date)
                    let ride = account.active!
                    switch result {
                    case .canceled: try account.finish(ride.id, as: result, at: date)
                    case .missed: try account.advance(to: ride.expires)
                    case .arrived, .early, .skipped:
                        try account.board(ride.id, at: ride.pickup)
                        if result == .arrived { try account.advance(to: account.active!.end) }
                        else { try account.finish(ride.id, as: result, at: ride.pickup.addingTimeInterval(1)) }
                    }
                    let data = try encoder.encode(account)
                    let restored = try JSONDecoder().decode(Account.self, from: data)
                    let text = String(decoding: data, as: UTF8.self)
                    precondition(restored.active == nil && restored.records.count == 1)
                    let receipt = restored.records[0]
                    precondition(receipt.result == result && receipt.ride.streets == nil)
                    let plan = receipt.ride.plan
                    precondition(plan.isStreet && plan.from.point == nil && plan.to.point == nil)
                    precondition(!text.contains("latitude") && !text.contains("longitude") && !text.contains("TEST-ORIGIN"))
                    precondition((plan.placesHidden == true) == (keep != true))
                    for marker in ["TEST-START", "TEST-END", "TEST-AREA"] {
                        precondition(text.contains(marker) == (keep == true))
                    }
                    cases += 1
                }
            }
        }
        print("Passed \(cases) online receipt privacy cases using synthetic coordinates.")
    }
}
