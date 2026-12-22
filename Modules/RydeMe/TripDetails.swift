import SwiftUI

struct TripHome: View {
    @EnvironmentObject private var store: RideStore
    @State private var more = false
    @State private var cancel = false
    var en: Bool { store.en }
    var plan: Plan { store.plan }
    var service: Availability { store.settings.availability }
    var body: some View {
        Group {
            if let ride = store.active, ride.boarded != nil {
                RidingView(ride: ride)
            } else if service != .normal && service != .outOfRange {
                CitySplash(block: service)
            } else if store.usesStreets, let ride = store.active {
                StreetPickup(ride: ride, cancel: { cancel = true })
            } else if store.usesStreets {
                StreetHome(planner: store.planner, more: { more = true }).id(store.onlineMap)
            } else {
                VStack(spacing: 0) {
                    TopBar(en ? "Trip Details" : "行程详情", root: true, wallet: true)
                    Rows {
                        Button {
                            store.push(store.active == nil ? .map : .liveMap)
                        } label: {
                            VStack(spacing: 0) {
                                HStack(spacing: 10) {
                                    StopPin()
                                    Text(plan.to.name(en)).fontWeight(.semibold).lineLimit(2)
                                }.cell()
                                Rule()
                                HStack(spacing: 6) {
                                    Text(plan.to.area(en)).lineLimit(2)
                                    Spacer(minLength: 6)
                                    Text(store.length(plan.meters)).monospacedDigit().layoutPriority(1)
                                }.foregroundStyle(Color.frosting).cell()
                            }.tile()
                        }.buttonStyle(.plain).accessibilityIdentifier("destinationTile")
                        Button {
                            store.push(store.active == nil ? .choose : .liveMap)
                        } label: {
                            TierLabel(tier: plan.tier, en: en).cell(58).tile()
                        }.buttonStyle(.plain).accessibilityIdentifier("tierTile")
                        if let ride = store.active {
                            driverStatus(ride)
                            price(ride.quoted)
                            DriverCell(ride: ride, showArrow: true) { store.push(.liveMap) }
                        } else if plan.close || service == .outOfRange {
                            status(plan.close ? (en ? "Destination too close" : "目的地太近") : service.text(en))
                        } else {
                            price(store.account.cost)
                            if store.account.cost > store.settings.balance {
                                status(en ? "Insufficient funds" : "余额不足")
                            }
                        }
                    }.font(.system(size: 19)).multilineTextAlignment(.leading)
                    if let ride = store.active { pickupDock(ride) } else { bookDock }
                }
            }
        }.background(Night())
            .sheet(isPresented: $more) {
                MoreActions(close: { more = false }).presentationDetents([
                    .height(store.active == nil ? 398 : 270), .large,
                ]).presentationDragIndicator(.visible)
            }
            .alert(en ? "Cancel Ryde?" : "取消叫车？", isPresented: $cancel) {
                Button(en ? "Cancel Ryde" : "确认取消", role: .destructive) {
                    if let ride = store.active { store.finish(ride.id, .canceled) }
                }
                Button(en ? "Keep Ryde" : "继续等待", role: .cancel) {}
            } message: {
                Text(en ? "There’s no charge before you get in." : "上车前取消不会扣费。")
            }
            .onChange(of: store.active?.id) { _ in
                more = false
                cancel = false
            }
    }
    func status(_ text: String) -> some View {
        VStack(spacing: 0) {
            Text(en ? "Status" : "状态").fontWeight(.semibold).cell()
            Rule()
            Text(text).foregroundStyle(Color.frosting).cell()
        }.tile()
    }
    func price(_ fare: Int) -> some View {
        let title = en ? "Cost" : "费用"
        return Button {
            store.push(store.active == nil ? .edit : .balance)
        } label: {
            VStack(spacing: 0) {
                Text(title).fontWeight(.semibold).cell()
                Rule()
                Text(money(fare)).fontWeight(.bold).foregroundStyle(Color.price).monospacedDigit().cell()
            }.tile().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("price").accessibilityLabel(title)
            .accessibilityValue(money(fare))
            .accessibilityHint(
                store.active == nil ? (en ? "Edit this trip" : "编辑本次行程") : (en ? "Balance" : "模拟余额"))
    }
    var bookDock: some View {
        let blocked = plan.close || service == .outOfRange
        return Dock(more: { more = true }) {
            if !blocked {
                if store.account.cost > store.settings.balance {
                    RideRow(en ? "Edit balance" : "修改余额", primary: true) { store.push(.balance) }
                        .accessibilityIdentifier("fixFunds")
                } else {
                    let fare = money(store.account.cost)
                    RideRow(en ? "Book Ryde (\(fare))" : "叫车（\(fare)）", primary: true) { store.book() }
                        .accessibilityIdentifier("book")
                }
                RideRow(en ? "Choose Ryde" : "选择车型") { store.push(.choose) }.accessibilityIdentifier("choose")
            }
            RideRow(en ? "Change Destination" : "更改目的地", "map", tail: "arrow.up.right.square", primary: blocked) {
                store.push(.map)
            }.accessibilityIdentifier("change")
        }
    }
    func pickupDock(_ ride: Ride) -> some View {
        let here = ride.phase(at: store.now) == .waiting
        return Dock(more: { more = true }) {
            if here {
                RideRow(en ? "Get in" : "上车", "car.fill", primary: true) { store.board(ride.id) }
                    .accessibilityIdentifier("board")
            } else {
                RideRow(en ? "Track your driver" : "查看接驾路线", "map", tail: "arrow.up.right.square") {
                    store.push(.liveMap)
                }.accessibilityIdentifier("track")
            }
            RideRow(en ? "Cancel Ryde" : "取消叫车", primary: !here) { cancel = true }.accessibilityIdentifier(
                "cancelRide")
        }
    }
    func driverStatus(_ ride: Ride) -> some View {
        let here = ride.phase(at: store.now) == .waiting
        return VStack(spacing: 0) {
            HStack {
                Text(en ? "Status" : "状态").fontWeight(.semibold)
                Spacer()
                Text("\(ride.remaining(at:store.now)) s").font(.body.monospacedDigit().bold()).foregroundStyle(
                    here ? Color.lagoon : .price)
            }.cell(49)
            Rule()
            Text(
                here
                    ? (en ? "Your driver has arrived" : "司机已到达上车点") : (en ? "Your driver is on the way" : "司机正在赶来")
            )
            .cell(49)
        }.tile().accessibilityIdentifier("rideStatus")
    }
}

struct TierLabel: View {
    let tier: Tier
    let en: Bool
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "car.fill").font(.system(size: 16, weight: .medium)).accessibilityHidden(true)
            Text(tier.title(en)).fontWeight(.semibold)
        }
    }
}

struct TierView: View {
    @EnvironmentObject private var store: RideStore
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Choose Ryde" : "选择车型")
            GeometryReader { view in
                let height = min(235, max(120, (view.size.height - 50) / 2 - 108))
                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(Tier.allCases, id: \.rawValue) { tier in
                            let selected = store.plan.tier == tier
                            let cost = money(store.plan.cost(tier, promo: store.settings.discount))
                            let savings = tier == .premium ? store.plan.savings(store.settings.discount) : 0
                            Button {
                                var plan = store.plan
                                plan.tier = tier
                                if store.usesStreets {
                                    store.planner.chooseTier(tier)
                                    store.home()
                                } else if store.commit({ try $0.setPlan(plan) }) {
                                    store.home()
                                }
                            } label: {
                                VStack(spacing: 0) {
                                    ZStack {
                                        RadialGradient(
                                            colors: [Color(rgb: 0x35343f), Color(rgb: 0x19191e)],
                                            center: UnitPoint(x: 0.39, y: 0.45), startRadius: 0,
                                            endRadius: height * 1.25)
                                        Image(tier.art).resizable().interpolation(.high).scaledToFit().padding(
                                            .vertical, height * 0.048
                                        ).accessibilityHidden(true)
                                    }.frame(maxWidth: .infinity).frame(height: height)
                                    TierLabel(tier: tier, en: en).cell()
                                    Rule()
                                    Text(
                                        savings > 0
                                            ? (en
                                                ? "\(cost) (\(savings)% discounted)" : "\(cost)（已优惠 \(savings)%）")
                                            : cost
                                    )
                                    .fontWeight(.bold).foregroundStyle(Color.price).cell()
                                }.font(.system(size: 19)).background(Color.pane).clipShape(
                                    RoundedRectangle(cornerRadius: 9)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9).strokeBorder(
                                        selected ? Color.flamingo : .clear, lineWidth: 2.3))
                            }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityIdentifier(tier.rawValue)
                        }
                    }.padding(17)
                }
            }
        }.background(Night())
    }
}

private struct MoreActions: View {
    @EnvironmentObject private var store: RideStore
    var close: () -> Void
    var en: Bool { store.en }
    func open(_ page: Page) {
        close()
        store.push(page)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Text(en ? "More options" : "更多操作").font(.title2.bold()).padding(.bottom, 6)
                if store.active == nil {
                    RideRow(en ? "Edit this trip" : "编辑本次行程", "pencil", tile: true) { open(.edit) }
                        .accessibilityIdentifier("editTrip")
                    RideRow(en ? "Swap pickup and destination" : "交换起点和终点", "arrow.up.arrow.down", tile: true) {
                        if store.usesStreets {
                            store.planner.flip(store.settings)
                            close()
                        } else if store.commit({ $0.plan.flip() }) {
                            close()
                        }
                    }.accessibilityIdentifier("swapNow")
                } else {
                    RideRow(en ? "Driver details" : "接驾详情", "car.fill", tile: true) { open(.liveMap) }
                }
                RideRow(en ? "Trip history" : "行程记录", "clock.arrow.circlepath", tile: true) { open(.history) }
                    .accessibilityIdentifier("history")
                if store.active == nil {
                    RideRow(en ? "Simulation settings" : "数据设置", "slider.horizontal.3", tile: true) {
                        open(.settings)
                    }.accessibilityIdentifier("prefs")
                }
            }.padding(.horizontal, 18).padding(.top, 34)
        }.background(Night())
    }
}
