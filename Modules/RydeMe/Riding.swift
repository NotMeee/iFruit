import SwiftUI

struct DriverCell: View {
    let ride: Ride
    var showArrow: Bool = false
    var action: (() -> Void)? = nil
    var body: some View {
        if let action {
            Button(action: action) { contents }.buttonStyle(.plain).accessibilityIdentifier("driverInfo")
        } else {
            contents
        }
    }
    private var contents: some View {
        HStack(spacing: 11) {
            Image(ride.plan.tier.art).resizable().interpolation(.high).scaledToFit().frame(width: 84, height: 62)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(ride.driver.name).font(.headline).lineLimit(1)
                    Image(systemName: "star.fill").font(.caption).foregroundStyle(Color.price)
                    Text(String(format: "%.1f", Double(ride.driver.rating) / 10)).font(.subheadline.bold())
                }
                Text(ride.driver.model).font(.subheadline).foregroundStyle(Color.frosting).lineLimit(1)
                Text(ride.driver.plate).font(.subheadline.monospaced().weight(.bold)).foregroundStyle(Color.lagoon)
                    .lineLimit(1)
            }.minimumScaleFactor(0.72)
            Spacer(minLength: 0)
            if showArrow {
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Color.frosting)
            }
        }.padding(12).tile()
    }
}

struct StreetPickup: View {
    @EnvironmentObject private var store: RideStore
    let ride: Ride
    let cancel: () -> Void
    var en: Bool { store.en }
    var body: some View {
        let waiting = ride.phase(at: store.now) == .waiting
        VStack(spacing: 0) {
            TopBar(en ? "Pickup" : "接驾详情", root: true, wallet: true)
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    StreetTracking(ride: ride)
                    VStack(spacing: 10) {
                        HStack {
                            Text(
                                waiting
                                    ? (en ? "Your driver is here" : "司机已到达上车点")
                                    : (en ? "Your driver is on the way" : "司机正在赶来")
                            ).font(.headline).accessibilityIdentifier("rideStatus")
                            Spacer(minLength: 6)
                            Text(streetTime(ride.remaining(at: store.now))).font(.title3.bold().monospacedDigit())
                                .foregroundStyle(Color.lagoon).accessibilityIdentifier("countdown")
                        }
                        HStack(spacing: 7) {
                            StopPin(color: .flamingo)
                            Text(ride.plan.from.name(en)).lineLimit(1)
                            Spacer(minLength: 5)
                            if !waiting, let route = ride.streets?.approach {
                                Text(store.length(Int((1 - ride.progress(at: store.now)) * Double(route.meters))))
                                    .monospacedDigit().lineLimit(1)
                            } else {
                                Text(en ? "Free wait" : "免费等候").lineLimit(1)
                            }
                        }.font(.subheadline).foregroundStyle(Color.frosting)
                        if proxy.size.height > 610, let roads = ride.streets {
                            HStack {
                                Text((en ? "From " : "司机从 ") + roads.departure + (en ? "" : " 出发")).lineLimit(1)
                                Spacer()
                                Text(en ? "Simulated · \(roads.speed)×" : "模拟接驾 · \(roads.speed)×")
                            }.font(.caption).foregroundStyle(Color.frosting)
                        }
                        DriverCell(ride: ride)
                        HStack(spacing: 10) {
                            RideRow(en ? "Cancel Ryde" : "取消叫车", primary: !waiting, action: cancel)
                                .accessibilityIdentifier("cancelRide")
                            if waiting {
                                RideRow(en ? "Get in" : "上车", "car.fill", primary: true) { store.board(ride.id) }
                                    .accessibilityIdentifier("board")
                            } else {
                                RideRow(en ? "Trip" : "行程信息", "list.bullet") { store.push(.liveMap) }
                                    .accessibilityIdentifier("track")
                            }
                        }
                    }.padding(16).background(Color.tray.ignoresSafeArea(edges: .bottom)).fixedSize(
                        horizontal: false, vertical: true
                    ).layoutPriority(1)
                }
            }
        }
    }
}

struct StreetTracking: View {
    @EnvironmentObject private var store: RideStore
    let ride: Ride
    @State private var overrideFollow: Bool?
    var body: some View {
        if let roads = ride.streets {
            let route = ride.boarded == nil ? roads.approach : roads.journey
            let follow = overrideFollow ?? store.settings.maps.follow
            RoadMap(
                start: route.points.first, end: route.points.last, path: route.points,
                progress: ride.progress(at: store.now), nearby: [], follow: follow, refocus: 0, onPick: nil
            )
            .overlay(alignment: .topTrailing) {
                Button {
                    overrideFollow = !follow
                } label: {
                    Label(
                        follow ? (store.en ? "Overview" : "全程") : (store.en ? "Follow" : "跟车"),
                        systemImage: follow ? "arrow.up.left.and.arrow.down.right" : "location.fill"
                    )
                    .font(.footnote.bold()).foregroundStyle(Color.white).padding(.horizontal, 12).frame(height: 40)
                    .background(Color.ink.opacity(0.93), in: Capsule()).overlay(Capsule().stroke(.white.opacity(0.2)))
                }.buttonStyle(.plain).padding(10).accessibilityIdentifier("follow")
            }.clipped()
        }
    }
}

struct LiveRoute: View {
    @EnvironmentObject private var store: RideStore
    let ride: Ride
    var driving: Bool { ride.boarded != nil }
    var en: Bool { store.en }
    var body: some View {
        let dest = driving ? ride.plan.to : ride.plan.from
        let t = ride.progress(at: store.now)
        let status =
            driving
            ? dest.name(en)
            : ride.phase(at: store.now) == .waiting
                ? (en ? "Your driver has arrived" : "司机已到达上车点") : (en ? "Your driver is on the way" : "司机正在赶来")
        VStack(spacing: 0) {
            if ride.streets != nil {
                StreetTracking(ride: ride).aspectRatio(1.30, contentMode: .fit)
            } else {
                RydeMap(
                    origin: driving ? ride.plan.from.pin : ride.dispatchPin, destination: dest.pin, progress: t,
                    english: en
                )
                .aspectRatio(1.36, contentMode: .fit).animation(.linear(duration: 0.3), value: t)
                .accessibilityIdentifier(
                    "vehicleMap")
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    StopPin(color: .flamingo)
                    Text(status).font(.headline).lineLimit(2)
                    Spacer(minLength: 0)
                    Text(
                        ride.streets != nil
                            ? streetTime(ride.remaining(at: store.now)) : "\(ride.remaining(at:store.now)) s"
                    ).monospacedDigit().fontWeight(.bold).foregroundStyle(
                        Color.lagoon)
                }
                if driving {
                    ProgressView(value: t).tint(.lagoon).animation(.linear(duration: 0.3), value: t)
                    HStack {
                        let remainder = store.length(Int((1 - t) * Double(ride.plan.meters)))
                        Text(en ? "\(remainder) left" : "剩余 \(remainder)")
                        Spacer()
                        if let roads = ride.streets {
                            Text("\(roads.speed * (ride.hurried == nil ? 1 : 2))×").bold()
                        }
                        Text(money(ride.total)).bold().foregroundStyle(Color.price)
                    }.font(.subheadline).foregroundStyle(Color.frosting)
                } else {
                    Text((en ? "Pickup  ·  " : "上车点  ·  ") + dest.name(en)).note()
                }
            }.card()
        }.background(Color.pane).clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

struct PickupMap: View {
    @EnvironmentObject private var store: RideStore
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Pickup" : "接驾详情", wallet: true)
            if let ride = store.active {
                let arrived = ride.phase(at: store.now) == .waiting
                Rows {
                    LiveRoute(ride: ride)
                    DriverCell(ride: ride)
                    if ride.streets != nil {
                        VStack(spacing: 8) {
                            LineValue(en ? "Destination" : "目的地", ride.plan.to.name(en))
                            LineValue(en ? "Journey" : "乘车里程", store.length(ride.plan.meters))
                            LineValue(en ? "Fare" : "模拟车费", money(ride.quoted), .price)
                        }.card()
                    }
                    Text(
                        en
                            ? "Get in before the wait timer expires. If you miss the pickup, there’s no charge."
                            : "司机到达后，请在等候倒计时结束前上车。错过接驾不扣费。"
                    ).note()
                }
                Dock {
                    if arrived {
                        RideRow(en ? "Get in" : "上车", "car.fill", primary: true) { store.board(ride.id) }
                            .accessibilityIdentifier("board")
                    } else {
                        RideRow(en ? "Trip Details" : "返回行程详情", primary: true) { store.home() }
                            .accessibilityIdentifier("details")
                    }
                }
            } else {
                Spacer()
            }
        }.background(Night())
    }
}

struct RidingView: View {
    @EnvironmentObject private var store: RideStore
    let ride: Ride
    @State private var confirm: Finish?
    @State private var quoteDate = Date()
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "On the way" : "行程中", root: true, wallet: true)
            Rows {
                LiveRoute(ride: ride)
                DriverCell(ride: ride)
                if ride.hurried != nil {
                    LineValue(en ? "Hurry up" : "司机已加速", "+" + money(ride.hurryFee), .price).card()
                }
                LineValue(en ? "Pickup" : "上车点", ride.plan.from.name(en)).padding(.horizontal, 4)
            }
            if ride.chats > 0 {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "quote.opening").foregroundStyle(Color.price).font(.headline)
                    Text(dialogue).font(.system(size: 16, weight: .medium)).lineLimit(3).minimumScaleFactor(0.82)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("reply")
                    Spacer(minLength: 0)
                }.padding(12).tile().padding(.horizontal, 16).padding(.bottom, 10)
            }
            Dock {
                RideRow(
                    en ? "Skip Journey (\(money(ride.skipPrice)))" : "跳过行程（\(money(ride.skipPrice))）",
                    "forward.end.fill", primary: true
                ) {
                    if !ride.allowSkip {
                        store.issue = RideError.blocked.label(en)
                    } else if ride.total + ride.skipPrice > store.settings.balance {
                        store.issue = RideError.funds.label(en)
                    } else {
                        confirm = .skipped
                    }
                }.accessibilityIdentifier("skip")
                HStack(spacing: 11) {
                    RideRow(en ? "Talk" : "交谈", "bubble.left.fill") {
                        if store.commit({ try $0.talk(ride.id, at: Date()) }), store.settings.haptics {
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                    }.accessibilityIdentifier("talk")
                    if ride.hurried == nil {
                        RideRow(en ? "Hurry up (\(money(ride.hurryPrice)))" : "快一点（\(money(ride.hurryPrice))）") {
                            if store.commit({ try $0.hurry(ride.id, at: Date()) }) {
                                store.notify(en ? "Your driver is speeding up" : "司机已加速")
                            }
                        }.accessibilityIdentifier("hurry")
                    }
                }
                RideRow(en ? "Get out early" : "提前下车", "figure.walk") {
                    quoteDate = Date()
                    confirm = .early
                }.accessibilityIdentifier("early")
            }
        }.alert(
            confirm == .early ? (en ? "Get out here?" : "在这里下车？") : (en ? "Skip Journey?" : "跳过行程？"),
            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), presenting: confirm
        ) { reason in
            Button(en ? "Confirm" : "确认") { store.finish(ride.id, reason, confirmedAt: quoteDate) }
            Button(en ? "Keep riding" : "继续乘车", role: .cancel) {}
        } message: { reason in
            if reason == .early {
                let total = money(ride.earlyBase(at: quoteDate) + ride.hurryFee)
                Text(
                    en
                        ? "The estimated fare to this point is \(total), including any extras."
                        : "按已行驶里程和附加费结算，本次共计 \(total)。")
            } else {
                let price = money(ride.skipPrice)
                let total = money(ride.total + ride.skipPrice)
                Text(en ? "Skip for an extra \(price). Total fare \(total)." : "额外支付 \(price) 立即到达，本次共计 \(total)。")
            }
        }
    }

    var dialogue: String {
        let spot = ride.plan.to.name(en)
        let replies =
            en
            ? [
                "\(ride.passenger), right? I’ll pull up by \(spot).",
                "Everyone comes for the beach. I stay for the coffee in Little Cuba.",
                "You can tell it’s Friday when the bridges are full of rented convertibles.",
                "If anyone asks, the air conditioning is supposed to sound like that.",
                "Want me to turn up the radio? I know a good station.",
                "Grab a window seat on the way back. The bay lights up at dusk.",
            ]
            : [
                "\(ride.passenger)，对吧？我把车停在\(spot)旁边。",
                "大家都是冲着沙滩来的，我倒是舍不得小古巴的咖啡。",
                "看桥上那一排租来的敞篷车，就知道又到周末了。",
                "你要是听见怪响，那是空调。它一向这么有节奏。",
                "要不要把收音机开大点？我知道一个不错的电台。",
                "回去记得坐靠窗那边，傍晚整个海湾都亮起来了。",
            ]
        return replies[max(0, ride.chats - 1) % replies.count]
    }
}
