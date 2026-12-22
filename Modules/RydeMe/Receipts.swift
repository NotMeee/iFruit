import SwiftUI

struct RideMenu: View {
    @EnvironmentObject private var store: RideStore
    @State private var confirmOnline = false
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "RydeMe" : "坐我行")
            Rows {
                VStack(spacing: 0) {
                    HStack(spacing: 13) {
                        Image("RydeMeBadge").resizable().frame(width: 56, height: 56).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 5) {
                            Text(store.settings.passenger).font(.title2.bold()).lineLimit(1)
                            Text(en ? "RydeMe passenger" : "坐我行乘客").foregroundStyle(Color.frosting).font(
                                .subheadline)
                        }
                    }.cell(90)
                    Rule()
                    Button {
                        store.push(.balance)
                    } label: {
                        HStack(spacing: 10) {
                            BuckCoin()
                            Text(en ? "BuckMe balance" : "元交余额")
                            Spacer(minLength: 0)
                            Text(money(store.settings.balance)).bold().monospacedDigit().foregroundStyle(
                                Color.price
                            )
                            .lineLimit(1).minimumScaleFactor(0.7)
                            Image(systemName: "chevron.right").font(.footnote.bold())
                        }.cell()
                    }.buttonStyle(.plain).accessibilityIdentifier("funds")
                }.tile()
                RideRow(
                    store.active != nil ? (en ? "Current ride" : "当前行程") : (en ? "Trip Details" : "行程详情"),
                    "car.fill",
                    tail: "chevron.right", primary: true, tile: true
                ) { store.home() }.accessibilityIdentifier("current")
                if store.active == nil {
                    RideRow(
                        store.usesStreets
                            ? (en ? "Use offline map" : "切换到游戏地图")
                            : (en ? "Use " : "切换到") + store.onlineMap.title(en),
                        "map.fill", tile: true
                    ) {
                        if store.usesStreets { store.switchMap(.offline) } else { confirmOnline = true }
                    }.accessibilityIdentifier("switchMap")
                    RideRow(en ? "Pickup and destination" : "上车点与目的地", "map", tail: "chevron.right", tile: true) {
                        store.push(.map)
                    }.accessibilityIdentifier("route")
                    if !store.usesStreets || store.planner.offer != nil {
                        RideRow(en ? "Edit this trip" : "编辑本次行程", "pencil", tail: "chevron.right", tile: true) {
                            store.push(.edit)
                        }.accessibilityIdentifier("editTrip")
                    }
                }
                RideRow(en ? "Trip history" : "行程记录", "clock.arrow.circlepath", tail: "chevron.right", tile: true)
                {
                    store.push(.history)
                }.accessibilityIdentifier("history")
                if store.active == nil {
                    RideRow(
                        en ? "Simulation settings" : "数据设置", "slider.horizontal.3", tail: "chevron.right",
                        tile: true
                    ) { store.push(.settings) }.accessibilityIdentifier("prefs")
                }
                Text(
                    en
                        ? "Simulated rides and payments. City Map and Apple Maps go online. Receipts hide online place names by default."
                        : "叫车及支付均为模拟。城市地图和苹果地图需要联网。行程记录默认隐藏在线地点名称。"
                ).note().padding(.horizontal, 4)
                CityInfoButton(compact: false)
            }
        }.background(Night())
        .alert(en ? "Use online maps?" : "使用在线地图？", isPresented: $confirmOnline) {
            Button(en ? "Cancel" : "取消", role: .cancel) {}
            Button(store.onlineMap.title(en)) { store.switchMap(store.onlineMap) }
        } message: {
            let provider = store.onlineMap == .city
                ? (en ? "OpenFreeMap receives the map area, Photon receives searches and nearby coordinates, and OSRM receives route endpoints."
                   : "OpenFreeMap 获取地图范围，Photon 获取搜索词和附近坐标，OSRM 获取路线起终点。")
                : (en ? "Apple Maps receives map, place and route requests." : "苹果地图接收地图范围、地点和路线查询。")
            Text(provider + (store.settings.maps.useLocation
                ? (en ? " Auto-location is enabled." : "已启用自动定位。") : ""))
        }
    }
}

private func stamp(_ date: Date, _ en: Bool) -> String {
    date.formatted(
        .dateTime.year().month().day().hour().minute().locale(Locale(identifier: en ? "en_US" : "zh_CN")))
}

struct HistoryView: View {
    @EnvironmentObject private var store: RideStore
    @State private var clear = false
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Trip history" : "行程记录")
            if store.account.records.isEmpty && store.active == nil {
                Spacer()
                VStack(spacing: 14) {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 43)).foregroundStyle(
                        Color.price)
                    Text(en ? "No trips yet" : "还没有行程记录").font(.title3.bold())
                    Text(en ? "Your receipts will appear here." : "行程结束后，可在这里查看明细。").note()
                }
                Spacer()
                Dock {
                    RideRow(en ? "Trip Details" : "返回行程详情", primary: true) { store.home() }
                        .accessibilityIdentifier(
                            "home")
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        if store.active != nil {
                            RideRow(en ? "Current ride" : "当前行程", "car.fill", primary: true, tile: true) {
                                store.home()
                            }
                        }
                        ForEach(store.account.records) { receipt in
                            Button {
                                store.push(.receipt(receipt.id))
                            } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 10) {
                                        StopPin()
                                        Text(receipt.ride.plan.to.name(en)).lineLimit(2).font(.headline)
                                        Spacer(minLength: 5)
                                        Text(money(receipt.total)).font(.headline).foregroundStyle(
                                            receipt.result.billed ? Color.price : .frosting)
                                        Image(systemName: "chevron.right").font(.caption.bold())
                                    }
                                    Text(receipt.ride.plan.from.name(en) + " → " + receipt.ride.plan.to.name(en))
                                        .font(.subheadline).foregroundStyle(Color.frosting).lineLimit(2)
                                    Rule()
                                    HStack {
                                        Text(stamp(receipt.finished, en)).foregroundStyle(Color.frosting)
                                        Spacer()
                                        Text(receipt.result.label(en)).foregroundStyle(
                                            receipt.result.billed ? Color.lagoon : .frosting)
                                    }.font(.caption)
                                }.card()
                            }.buttonStyle(.plain).accessibilityIdentifier("record")
                        }
                        if !store.account.records.isEmpty {
                            Button(en ? "Clear history" : "清空行程记录", role: .destructive) { clear = true }.padding(
                                16
                            )
                            .accessibilityIdentifier("clearHistory")
                        }
                    }.padding(16)
                }
            }
        }.background(Night())
            .alert(en ? "Clear trip history?" : "清空行程记录？", isPresented: $clear) {
                Button(en ? "Clear" : "清空", role: .destructive) { store.commit { $0.records.removeAll() } }
                Button(en ? "Cancel" : "取消", role: .cancel) {}
            } message: {
                Text(en ? "Your balance and active ride won’t change." : "余额与当前行程会保留。")
            }
    }
}

struct ReceiptView: View {
    @EnvironmentObject private var store: RideStore
    let id: UUID
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Trip receipt" : "行程明细")
            if let record = store.account.records.first(where: { $0.id == id }) {
                let trip = record.ride
                Rows {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 12) {
                            Image(systemName: record.result.billed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.title2).foregroundStyle(
                                    record.result.billed ? Color.lagoon : Color.frosting)
                            Text(record.result.label(en)).font(.title3.bold()).accessibilityIdentifier("result")
                            Spacer()
                        }.cell(60)
                        Rule()
                        VStack(spacing: 11) {
                            LineValue(en ? "From" : "上车点", trip.plan.from.name(en))
                            LineValue(en ? "Destination" : "目的地", trip.plan.to.name(en))
                            LineValue(en ? "Quoted distance" : "预计里程", store.length(trip.plan.meters))
                            LineValue(en ? "Ryde" : "车型", trip.plan.tier.title(en))
                        }.padding(15)
                    }.tile()
                    VStack(spacing: 11) {
                        if record.result.billed {
                            if trip.discount > 0 && record.result != .early {
                                LineValue(en ? "Premium fare" : "高级车原价", money(trip.plan.premium))
                                LineValue(
                                    en ? "Discount" : "优惠金额", "−" + money(trip.plan.premium - trip.quoted), .lagoon
                                )
                            } else {
                                LineValue(
                                    record.result == .early
                                        ? (en ? "Partial fare" : "提前下车车费") : (en ? "Fare" : "车费"),
                                    money(record.base))
                            }
                            if trip.hurried != nil { LineValue(en ? "Hurry up" : "加速费", money(trip.hurryFee)) }
                            if record.result == .skipped {
                                LineValue(en ? "Skip Journey" : "跳过行程费", money(record.skip))
                            }
                        } else {
                            LineValue(en ? "Quoted fare" : "预估费用", money(trip.quoted))
                            Text(en ? "No charge before pickup." : "未上车，本次未扣费。").note().frame(
                                maxWidth: .infinity, alignment: .leading)
                        }
                        Rule()
                        HStack(spacing: 7) {
                            BuckCoin()
                            Text(en ? "BuckMe" : "元交支付").font(.headline)
                            Spacer()
                            Text(money(record.total)).font(.title2.bold()).foregroundStyle(Color.price)
                                .accessibilityIdentifier("paid")
                        }
                        LineValue(en ? "Balance after trip" : "行程结束后余额", money(record.remaining))
                            .accessibilityIdentifier("remaining")
                    }.card()
                    DriverCell(ride: trip)
                    if record.result.billed {
                        VStack(spacing: 10) {
                            Text(en ? "Rate your driver" : "给司机评分").font(.headline)
                            HStack(spacing: 7) {
                                ForEach(1...5, id: \.self) { i in
                                    Button {
                                        store.commit { try $0.rate(id, stars: i) }
                                    } label: {
                                        Image(systemName: i <= record.stars ? "star.fill" : "star").font(.title2)
                                            .foregroundStyle(Color.price).frame(width: 42, height: 42)
                                    }
                                    .accessibilityLabel(en ? "\(i) stars" : "\(i) 星").accessibilityIdentifier(
                                        "stars\(i)"
                                    ).accessibilityAddTraits(i == record.stars ? .isSelected : [])
                                }
                            }
                        }.frame(maxWidth: .infinity).card()
                    }
                    VStack(spacing: 10) {
                        LineValue(en ? "Passenger" : "乘客", trip.passenger)
                        LineValue(en ? "Booked" : "叫车时间", stamp(trip.ordered, en))
                        LineValue(en ? "Ended" : "结束时间", stamp(record.finished, en))
                        LineValue(en ? "Trip ID" : "订单号", "RM-" + String(record.id.uuidString.prefix(8)))
                    }.card()
                }
                Dock {
                    if store.active == nil && trip.plan.placesHidden != true {
                        RideRow(
                            trip.plan.isStreet
                                ? (en ? "Search for this destination" : "再次搜索此目的地")
                                : (en ? "Use this trip again" : "再次使用此路线"), "arrow.counterclockwise", primary: true
                        ) {
                            store.repeatRide(trip.plan)
                        }.accessibilityIdentifier("repeatRide")
                    }
                    RideRow(
                        store.active == nil ? (en ? "Done" : "完成") : (en ? "Current ride" : "当前行程"),
                        primary: store.active != nil
                    ) { store.home() }.accessibilityIdentifier("home")
                }
            } else {
                Spacer()
            }
        }.background(Night())
    }
}
