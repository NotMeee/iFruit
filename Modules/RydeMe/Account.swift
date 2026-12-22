import Foundation

struct Account: Codable, Equatable {
    var settings = Preferences()
    var plan = Plan()
    var places = [Stop]()
    var active: Ride?
    var records = [Receipt]()

    var cost: Int { plan.cost(plan.tier, promo: settings.discount) }
    var reserved: Int { active?.total ?? 0 }

    mutating func setBalance(_ amount: Int) throws {
        guard amount >= reserved else { throw RideError.funds }
        guard amount <= moneyLimit else { throw RideError.invalid }
        settings.balance = amount
    }

    mutating func configure(_ p: Preferences) throws {
        guard active == nil else { throw RideError.active }
        guard (0...moneyLimit).contains(p.balance), (2...60).contains(p.pickupSeconds),
            (5...300).contains(p.waitSeconds),
            (10...300).contains(p.rideSeconds), (0...fareLimit).contains(p.skipFee),
            (0...fareLimit).contains(p.rushFee),
            [p.standard, p.premium].allSatisfy({
                !$0.model.isEmpty && !$0.plate.isEmpty && !$0.name.isEmpty && (10...50).contains($0.rating)
            }),
            !p.passenger.isEmpty, p.maps.valid
        else { throw RideError.invalid }
        settings = p
    }

    mutating func setPlan(_ new: Plan) throws {
        guard active == nil else { throw RideError.active }
        guard (0...200_000).contains(new.meters), (0...fareLimit).contains(new.standard),
            (new.standard...fareLimit).contains(new.premium),
            !new.isStreet, [new.from, new.to].allSatisfy({ $0.point == nil && Stop.all.indices.contains($0.pin) })
        else { throw RideError.invalid }
        plan = new
    }

    mutating func changeRoute(_ new: Plan, promo: Bool) throws {
        try setPlan(new)
        settings.discount = promo
        for stop in [new.from, new.to] where stop.personal && !places.contains(stop) { places.insert(stop, at: 0) }
    }

    mutating func book(at date: Date) throws {
        guard active == nil else { throw RideError.active }
        guard settings.availability == .normal, !plan.close else { throw RideError.unavailable }
        guard settings.balance >= cost else { throw RideError.funds }
        active = Ride(plan, settings, at: date)
    }

    mutating func bookStreet(_ offer: StreetOffer, approach: RoadPath, departure: String, at date: Date) throws {
        guard active == nil else { throw RideError.active }
        let options = settings.maps
        let quote = offer.plan(options)
        guard options.online, settings.availability == .normal, !quote.close else { throw RideError.unavailable }
        guard options.valid, approach.usable, offer.journey.usable, quote.isStreet,
            (0...fareLimit).contains(quote.standard), (quote.standard...fareLimit).contains(quote.premium)
        else { throw RideError.invalid }
        guard settings.balance >= quote.cost(quote.tier, promo: settings.discount) else { throw RideError.funds }
        let roads = StreetTrip(
            approach: approach, journey: offer.journey, speed: options.speed, departure: departure)
        active = Ride(quote, settings, at: date, streets: roads)
    }

    private func current(_ id: UUID, at date: Date) throws -> Ride {
        guard let trip = active, trip.id == id, date >= trip.ordered, date < trip.end else {
            throw RideError.stale
        }
        return trip
    }

    mutating func board(_ id: UUID, at date: Date) throws {
        var trip = try current(id, at: date)
        guard trip.phase(at: date) == .waiting else { throw RideError.stale }
        trip.boarded = date
        active = trip
    }

    mutating func hurry(_ id: UUID, at date: Date) throws {
        var trip = try current(id, at: date)
        guard trip.phase(at: date) == .riding else { throw RideError.stale }
        guard trip.hurried == nil else { throw RideError.already }
        guard trip.total + trip.hurryPrice <= settings.balance else { throw RideError.funds }
        trip.hurried = date
        active = trip
    }

    mutating func talk(_ id: UUID, at date: Date) throws {
        var trip = try current(id, at: date)
        guard trip.phase(at: date) == .riding else { throw RideError.stale }
        trip.chats += 1
        active = trip
    }

    // Only this operation and the deadline check below may finalize a receipt.
    mutating func finish(_ id: UUID, as result: Finish, at date: Date, confirmedAt: Date? = nil) throws {
        let trip = try current(id, at: date)
        let base: Int
        switch result {
        case .canceled:
            guard trip.boarded == nil else { throw RideError.stale }
            base = 0
        case .early:
            guard let start = trip.boarded else { throw RideError.stale }
            // Lock in the displayed amount while the rider is reading the confirmation.
            base = trip.earlyBase(at: min(date, max(start, confirmedAt ?? date)))
        case .skipped:
            guard trip.boarded != nil else { throw RideError.stale }
            guard trip.allowSkip else { throw RideError.blocked }
            base = trip.quoted
        default: throw RideError.stale
        }
        try settle(trip, result: result, base: base, at: date)
    }

    mutating func advance(to date: Date) throws {
        guard let trip = active, date >= trip.end else { return }
        if trip.boarded == nil {
            try settle(trip, result: .missed, base: 0, at: trip.end)
        } else {
            try settle(trip, result: .arrived, base: trip.quoted, at: trip.end)
        }
    }

    private mutating func settle(_ trip: Ride, result: Finish, base: Int, at date: Date) throws {
        let debit = base + trip.hurryFee + (result == .skipped ? trip.skipPrice : 0)
        guard debit <= settings.balance else { throw RideError.funds }
        settings.balance -= debit
        var receiptTrip = trip
        receiptTrip.streets = nil
        if trip.plan.isStreet {
            receiptTrip.plan.archivedStreet = true
            receiptTrip.plan.from.point = nil
            receiptTrip.plan.to.point = nil
            if settings.maps.keepPlaceNames != true {
                receiptTrip.plan.from = Stop(pin: 0, customName: settings.english ? "Pickup" : "上车点", customArea: "—")
                receiptTrip.plan.to = Stop(pin: 0, customName: settings.english ? "Destination" : "目的地", customArea: "—")
                receiptTrip.plan.placesHidden = true
            }
        }
        records.insert(
            Receipt(ride: receiptTrip, result: result, finished: date, base: base, remaining: settings.balance),
            at: 0)
        active = nil
        if !trip.plan.isStreet && (result == .arrived || result == .skipped) { plan.flip() }
    }

    mutating func rate(_ id: UUID, stars: Int) throws {
        guard let i = records.firstIndex(where: { $0.id == id }), records[i].result.billed, (1...5).contains(stars)
        else { throw RideError.stale }
        records[i].stars = stars
    }
}
