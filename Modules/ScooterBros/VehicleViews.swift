import SwiftUI

struct ServiceView: View {
    @EnvironmentObject var store: GarageStore
    let id: UUID
    private var en: Bool { store.en }
    private var settings: Preferences { store.settings }

    var body: some View {
        if let car = store.garage.vehicle(id) {
            VStack(spacing: 0) {
                Bar(car.title, icon: "ellipsis.circle", label: en ? "Vehicle details" : "载具档案") {
                    store.push(.profile(id))
                }
                PageContent {
                    if let active = store.active { CurrentService(ticket: active) }
                    quote(car)
                    if !settings.premium {
                        Button {
                            store.push(.membership)
                        } label: {
                            VStack(alignment: .leading, spacing: 20) {
                                Text(Service.premium.label(en)).fontWeight(.bold)
                                Text(
                                    en
                                        ? "One-time fee to unlock\n5 free deliveries a day."
                                        : "一次性付费，即可享受\n每天 5 次免费送车服务。"
                                )
                                .fontWeight(.medium).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            }.font(.system(size: 19)).padding(16)
                        }.buttonStyle(Tile()).accessibilityIdentifier("premium")
                    }
                    ActionRow(
                        store.garage.destination == id
                            ? (en ? "View Destination" : "查看目的地")
                            : (car.parking == .near
                                ? (en ? "Vehicle Location" : "载具位置") : (en ? "Set Destination" : "设置目的地")), "mappin"
                    ) {
                        store.push(.destination(id))
                    }.accessibilityIdentifier("locate")
                    ActionRow(en ? "Rename" : "重命名", "pencil") { store.accessibleEditor(.rename(id)) }
                        .accessibilityIdentifier("rename")
                    Button {
                        store.push(.profile(id))
                    } label: {
                        HStack(spacing: 12) {
                            AutoArt(car: car, compact: true).frame(width: 96, height: 54)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(en ? "Vehicle Details" : "载具档案").font(.headline)
                                Text(
                                    "\(car.energyName(en)) \(car.fuel)%   ·   \(en ? "Damage" : "损伤") \(car.damage)%"
                                ).font(.footnote)
                                    .foregroundStyle(Color.mutedInk).lineLimit(1).minimumScaleFactor(0.75)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Color.mutedInk)
                        }.padding(12)
                    }.buttonStyle(Tile(color: .darkRow)).accessibilityIdentifier("profile")
                    if car.fuel < 100 && car.primary != .fuel && car.parking != .impounded {
                        fuelRow(car)
                    }
                    if car.parking.personal { parkRow(car) }
                }
            }.background(Night())
        } else {
            GoneView()
        }
    }

    func start(_ service: Service) {
        if let active = store.active { store.push(.receipt(active.id)) } else { store.push(.checkout(id, service)) }
    }

    func quote(_ car: Vehicle) -> some View {
        let bill = store.garage.quote(car, car.primary, at: Date())
        let available = car.available && store.active == nil
        return Button {
            if car.available || store.active != nil {
                start(car.primary)
            } else {
                store.notify(
                    en ? "Vehicle is nearby. Return it to the garage to request again." : "载具已在身边，送回车库后可再次叫车。",
                    success: false)
            }
        } label: {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text(car.serviceName(car.primary, en)).fontWeight(.bold)
                    Spacer()
                    BuckTag()
                }
                HStack(spacing: 10) {
                    Text(dollars(available ? bill.paid : bill.total)).font(.system(size: 21, weight: .semibold))
                    if bill.credit && available {
                        Text(dollars(bill.total)).foregroundStyle(Color.mutedInk).strikethrough().font(.body)
                    }
                }
                Text(available ? explanation(bill) : (en ? "Currently unavailable" : "当前不可用"))
                    .fontWeight(.medium).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                if settings.premium {
                    Text(
                        en
                            ? "Premium  ·  \(settings.credits)/5 free services left"
                            : "高级会员  ·  今日剩余 \(settings.credits)/5 次免费服务"
                    )
                    .font(.subheadline.bold()).foregroundStyle(Color.mintInk)
                }
            }.font(.system(size: 18)).padding(16)
        }.buttonStyle(Tile(focus: true)).accessibilityIdentifier("mainService")
    }

    func explanation(_ b: Bill) -> String {
        let extra = b.total - b.base
        let parts = b.parts(en).filter { $0.0 != (en ? "Base rate" : "基础费") }.map { $0.0 }
        if en {
            let fees = parts.joined(separator: " and ").lowercased()
            return "\(dollars(b.base)) base rate" + (extra == 0 ? "." : ", plus \(dollars(extra)) for \(fees).")
        }
        return "基础费 \(dollars(b.base))" + (extra == 0 ? "。" : "，另收\(parts.joined(separator:"、")) \(dollars(extra))。")
    }

    func fuelRow(_ car: Vehicle) -> some View {
        let fee = store.garage.quote(car, .fuel, at: Date()).paid
        return ActionRow(
            car.serviceName(.fuel, en) + "  ·  " + dollars(fee), car.electric ? "bolt.fill" : "fuelpump.fill"
        ) { start(.fuel) }
        .accessibilityIdentifier("fuel")
    }

    func parkRow(_ car: Vehicle) -> some View {
        ActionRow(en ? "Return to Garage" : "送回车库", "parkingsign") {
            var stored = car
            stored.parking = .stored
            if store.change({ try $0.put(stored) }) {
                store.home()
                store.notify(en ? "Returned to the garage" : "载具已送回车库")
            }
        }.accessibilityIdentifier("park")
    }
}

struct DestinationView: View {
    @EnvironmentObject var store: GarageStore
    let id: UUID
    private var en: Bool { store.en }
    var body: some View {
        if let car = store.garage.vehicle(id) {
            let marked = store.garage.destination == id
            VStack(spacing: 0) {
                Bar(car.parking == .near ? (en ? "Vehicle Location" : "载具位置") : (en ? "Set Destination" : "设置目的地"))
                PageContent {
                    Text(car.title).font(.title2.bold())
                    CoastMap(
                        place: car.place.rawValue, impounded: car.parking == .impounded,
                        delivery: car.parking == .near ? 1 : nil, english: en
                    )
                    .aspectRatio(1.28, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityLabel(car.place.title(en))
                    VStack {
                        ValueLine(en ? "Vehicle location" : "载具位置", car.place.title(en), .mintBright)
                        ValueLine(
                            en ? "Distance" : "距离",
                            car.place.meters == 0
                                ? (en ? "Nearby" : "就在身边")
                                : String(format: "%.2f km", Double(car.place.meters) / 1000))
                    }.panel()
                    if car.parking != .near {
                        ActionRow(
                            marked ? (en ? "Clear Destination" : "清除目的地") : (en ? "Set Destination" : "设为目的地"),
                            "mappin", focus: true
                        ) {
                            if store.change({ $0.destination = marked ? nil : id }) {
                                store.back()
                                store.notify(
                                    marked
                                        ? (en ? "Destination cleared" : "已清除目的地")
                                        : (en ? "Saved to My Vehicles" : "已在载具列表中标记"))
                            }
                        }.accessibilityIdentifier("pin")
                    }
                    if car.parking == .near {
                        Caption(en ? "Your vehicle is already nearby." : "载具已经停在你身边。")
                    } else {
                        Caption(
                            en
                                ? "Simulated route to your vehicle. Your location stays at Ocean Hotel."
                                : "地图显示前往载具的模拟路线，你的位置固定在海滨酒店。")
                    }
                }
            }.background(Night())
        } else {
            GoneView()
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject var store: GarageStore
    let id: UUID
    @State private var showPhoto = false
    private var en: Bool { store.en }
    var body: some View {
        if let car = store.garage.vehicle(id) {
            VStack(spacing: 0) {
                Bar(en ? "Vehicle Details" : "载具档案", label: en ? "Edit" : "编辑") { store.accessibleEditor(.edit(id)) }
                PageContent {
                    Button {
                        showPhoto = true
                    } label: {
                        AutoArt(car: car).aspectRatio(1.86, contentMode: .fit)
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right").font(.caption).padding(9)
                                    .background(.black.opacity(0.5), in: Circle()).padding(10)
                            }
                    }.buttonStyle(.plain).accessibilityLabel(en ? "View photo" : "查看大图")
                    Text(car.title).font(.title2.bold())
                    if !car.brand.isEmpty || !car.nickname.isEmpty {
                        Caption(
                            [car.brand, car.nickname.isEmpty ? "" : car.model].filter { !$0.isEmpty }.joined(
                                separator: "  ·  "))
                    }
                    HStack(spacing: 12) {
                        gauge(car.energyName(en), car.fuel, car.fuel <= 20 ? .orange : .mintInk)
                        gauge(en ? "Damage" : "损伤", car.damage, car.damage == 0 ? .mintInk : .orange)
                    }
                    VStack {
                        ValueLine(en ? "Plate" : "车牌", car.plate.isEmpty ? "—" : car.plate)
                        ValueLine(en ? "Value" : "估值", dollars(car.value))
                        ValueLine(en ? "Owner" : "车主", store.settings.drivers[car.driver].name)
                        ValueLine(en ? "Status" : "状态", car.parking.label(en))
                        ValueLine(en ? "Location" : "位置", car.place.title(en))
                    }.panel()
                    ActionRow(en ? "Edit Vehicle" : "编辑载具", "pencil", focus: true) {
                        store.accessibleEditor(.edit(id))
                    }.accessibilityIdentifier("editCar")
                    ActionRow(en ? "Service History" : "服务记录", "clock.arrow.circlepath") { store.push(.records(id)) }
                }
            }.background(Night())
                .fullScreenCover(isPresented: $showPhoto) {
                    ZStack(alignment: .topTrailing) {
                        Color.black.ignoresSafeArea()
                        Group {
                            if let image = store.photo(car.photo) {
                                Image(uiImage: image).resizable()
                            } else {
                                Image("Auto\(car.art)").resizable()
                            }
                        }.scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                        Button {
                            showPhoto = false
                        } label: {
                            Image(systemName: "xmark.circle.fill").font(.title).padding()
                        }
                    }.onTapGesture { showPhoto = false }
                }
        } else {
            GoneView()
        }
    }
    func gauge(_ title: String, _ percentage: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(Color.mutedInk)
            Text("\(percentage)%").font(.title2.bold()).monospacedDigit()
            ProgressView(value: Double(percentage), total: 100).tint(color)
        }.panel()
    }
}
