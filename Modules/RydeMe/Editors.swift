import SwiftUI

private struct NumberEntry: View {
    @EnvironmentObject private var store: RideStore
    let title: String
    let key: String
    @Binding var value: Int
    var limit: Int = fareLimit
    var currency: Bool = true
    @State private var blank = false
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 6) {
            Text(title).lineLimit(2).minimumScaleFactor(0.78)
            Spacer(minLength: 0)
            if currency { Text("$").foregroundStyle(Color.price) }
            TextField(
                "0",
                text: Binding(
                    get: { blank ? "" : String(value) },
                    set: { text in
                        let digits = text.compactMap(\.wholeNumberValue).map(String.init).joined()
                        blank = digits.isEmpty
                        value = blank ? 0 : min(limit, Int(digits) ?? limit)
                    })
            ).keyboardType(.numberPad).monospacedDigit().multilineTextAlignment(.trailing).focused($focused)
                .frame(width: limit > fareLimit ? 111 : 80).accessibilityLabel(title).accessibilityIdentifier(key)
                .onChange(of: focused) { if !$0 { blank = false } }
            if focused && !blank {
                Button {
                    blank = true
                    value = 0
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.frosting).frame(
                        width: 26, height: 36)
                }
                .buttonStyle(.borderless).accessibilityLabel(store.en ? "Clear" : "清空").accessibilityIdentifier(
                    key + "Clear")
            }
        }.frame(minHeight: 36)
    }
}

private struct ShortText: View {
    var label: String
    var key: String
    @Binding var value: String
    var placeholder: String = ""
    var limit: Int = 32
    var body: some View {
        HStack {
            Text(label).layoutPriority(1)
            Spacer(minLength: 6)
            TextField(placeholder, text: $value).autocorrectionDisabled().textInputAutocapitalization(.never)
                .multilineTextAlignment(.trailing).accessibilityLabel(label).accessibilityIdentifier(key)
                .onChange(of: value) { if $0.count > limit { value = String($0.prefix(limit)) } }
        }.frame(minHeight: 36)
    }
}

private func clean(_ input: String) -> String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

struct BalanceView: View {
    @EnvironmentObject private var store: RideStore
    @State var amount: Int
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Balance" : "模拟余额", right: en ? "Save" : "保存") {
                if store.commit({ try $0.setBalance(amount) }) { store.back() }
            }
            Rows {
                VStack(alignment: .leading, spacing: 15) {
                    HStack {
                        BuckCoin(side: 32)
                        Text(en ? "BuckMe" : "元交").font(.title3.bold())
                    }
                    Text(money(amount)).font(.system(size: 36, weight: .bold)).monospacedDigit()
                        .minimumScaleFactor(
                            0.68
                        ).foregroundStyle(Color.price).lineLimit(1)
                    if store.active != nil { LineValue(en ? "Reserved" : "行程预留", money(store.account.reserved)) }
                }.card()
                NumberEntry(title: en ? "Balance" : "账户余额", key: "balanceInput", value: $amount, limit: moneyLimit)
                    .card()
                Text(
                    en
                        ? "This balance is local to RydeMe. No bank or other app is connected."
                        : "仅修改坐我行里的模拟余额，不会同步至银行或其他应用。"
                ).note()
                if store.active == nil && amount == store.settings.balance {
                    RideRow(
                        en ? "Simulation settings" : "数据设置", "slider.horizontal.3", tail: "chevron.right",
                        tile: true
                    ) {
                        store.path = Array(store.path.dropLast()) + [.settings]
                    }.accessibilityIdentifier("prefs")
                }
            }
        }.background(Night())
    }
}

struct PlanEditor: View {
    @EnvironmentObject private var store: RideStore
    @State var plan: Plan
    @State var promo: Bool
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Edit trip" : "编辑本次行程", right: en ? "Save" : "保存", action: save)
            Form {
                if plan.isStreet {
                    Section(store.onlineMap.title(en)) {
                        LineValue(en ? "From" : "上车点", plan.from.name(en))
                        LineValue(en ? "To" : "目的地", plan.to.name(en))
                        LineValue(en ? "Driving distance" : "驾车里程", store.length(plan.meters))
                    }.listRowBackground(Color.pane)
                } else {
                    location($plan.from, true)
                    location($plan.to, false)
                }
                Section {
                    if !plan.isStreet {
                        NumberEntry(
                            title: en ? "Distance (m)" : "里程（米）", key: "meters", value: $plan.meters,
                            limit: 200000,
                            currency: false)
                    }
                    NumberEntry(title: en ? "Standard" : "普通车费用", key: "standardFare", value: $plan.standard)
                    NumberEntry(title: en ? "Premium" : "高级车原价", key: "premiumFare", value: $plan.premium)
                    Toggle(en ? "Premium at standard price" : "高级车享普通车价", isOn: $promo).accessibilityIdentifier(
                        "promotion")
                    LineValue(
                        plan.tier.title(en),
                        plan.close ? (en ? "Too close" : "距离太近") : money(plan.cost(plan.tier, promo: promo)),
                        .price)
                    Button(en ? "Reset quote" : "按设置重新计算报价") {
                        if plan.isStreet {
                            (plan.standard, plan.premium) = store.settings.maps.priced(plan.meters)
                        } else {
                            plan.reprice(roadMeters: RideAtlas.meters)
                        }
                    }
                    .foregroundStyle(Color.price)
                } header: {
                    Text(en ? "Quote" : "本次报价")
                } footer: {
                    if plan.isStreet {
                        Text(
                            en
                                ? "Change stops on the map. These prices apply to this route only."
                                : "在首页地图修改起终点。这里的自定义报价仅对本次路线有效。")
                    } else {
                        Text(
                            en
                                ? "Changing a map pin updates the estimate. You can then edit the distance and both fares independently."
                                : "更换地图位置后会重新估价，你可以再手动调整里程和两档车费。")
                    }
                }.listRowBackground(Color.pane)
            }.tint(.flamingo).scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden)
        }.background(Night())
    }
    func location(_ stop: Binding<Stop>, _ start: Bool) -> some View {
        let pin = stop.wrappedValue.pin
        let source = Stop(pin: pin)
        let prefix = start ? "from" : "to"
        return Section {
            Picker(
                en ? "Map pin" : "地图位置",
                selection: Binding<Int>(
                    get: { stop.wrappedValue.pin },
                    set: { index in
                        stop.wrappedValue = Stop(
                            pin: index, customName: stop.wrappedValue.customName,
                            customArea: stop.wrappedValue.customArea)
                        plan.reprice(roadMeters: RideAtlas.meters)
                    })
            ) {
                ForEach(Stop.all) { item in Text(item.area(en)).tag(item.pin) }
            }
            ShortText(
                label: en ? "Name" : "地点名称", key: prefix + "Name", value: stop.customName,
                placeholder: source.name(en))
            ShortText(
                label: en ? "District" : "区域", key: prefix + "Area", value: stop.customArea,
                placeholder: source.area(en))
        } header: {
            Text(start ? (en ? "Pickup" : "上车点") : (en ? "Destination" : "目的地"))
        } footer: {
            if !start {
                Text(
                    en
                        ? "Leave the name blank for the map default. Named stops are saved in Search places."
                        : "留空时使用地图默认名称。填写新名称后，地点会保存在搜索列表中。")
            }
        }.listRowBackground(Color.pane)
    }
    func save() {
        plan.from.customName = clean(plan.from.customName)
        plan.from.customArea = clean(plan.from.customArea)
        plan.to.customName = clean(plan.to.customName)
        plan.to.customArea = clean(plan.to.customArea)
        guard plan.standard <= plan.premium else {
            store.issue = en ? "Set the Premium fare at or above the Standard fare." : "高级车原价应大于或等于普通车费用。"
            return
        }
        plan.manual = true
        if plan.isStreet {
            guard store.planner.offer?.pickup.point == plan.from.point,
                store.planner.offer?.destination.point == plan.to.point
            else {
                store.issue = RideError.stale.label(en)
                return
            }
            if store.commit({ $0.settings.discount = promo }) {
                let fees = store.settings.maps.priced(plan.meters)
                store.planner.setFare(fees == (plan.standard, plan.premium) ? nil : [plan.standard, plan.premium])
                store.home()
            }
        } else if store.commit({ try $0.changeRoute(plan, promo: promo) }) {
            store.home()
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: RideStore
    @State var prefs: Preferences
    @State private var reset = false
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Settings" : "数据设置", right: en ? "Save" : "保存", action: save)
            Form {
                Section {
                    Picker(en ? "Map" : "地图模式", selection: $prefs.maps.mode) {
                        ForEach(MapMode.allCases) { Text($0.title(en)).tag($0) }
                    }.pickerStyle(.segmented).accessibilityIdentifier("mapMode")
                    if prefs.maps.online {
                        Toggle(en ? "Locate me on open" : "打开时自动定位", isOn: $prefs.maps.useLocation)
                            .accessibilityIdentifier("autoLocate")
                        Toggle(en ? "Keep online place names in history" : "在行程记录中保留在线地点名称", isOn: Binding(
                            get: { prefs.maps.keepPlaceNames == true }, set: { prefs.maps.keepPlaceNames = $0 }
                        )).accessibilityIdentifier("keepPlaceNames")
                        Picker(en ? "Simulation speed" : "模拟时间倍率", selection: $prefs.maps.speed) {
                            ForEach([1, 2, 5, 10, 30], id: \.self) { Text("\($0)×").tag($0) }
                        }.accessibilityIdentifier("speed")
                        Toggle(en ? "Follow car" : "自动跟随车辆", isOn: $prefs.maps.follow)
                    }
                } header: {
                    Text(en ? "Map and location" : "地图与定位")
                } footer: {
                    VStack(alignment: .leading, spacing: 5) {
                        if prefs.maps.mode == .city {
                            Text(en ? "OpenFreeMap receives the map area. Photon receives searches and nearby coordinates. OSRM receives route endpoints."
                                : "OpenFreeMap 获取地图范围，Photon 获取搜索词和附近坐标，OSRM 获取路线起终点。")
                            CityInfoButton(compact: false)
                        } else if prefs.maps.mode == .apple {
                            Text(en ? "Apple Maps receives map, place and route requests." : "苹果地图接收地图范围、地点和路线查询。")
                        }
                        if prefs.maps.online {
                            Text(en ? "Place names can include street addresses. This affects new receipts only. Clear history to remove older records."
                                : "地点名称可能含门牌。此设置仅影响新结算的记录，旧记录可在行程记录页清空。")
                        }
                        Text(prefs.maps.online
                            ? (en ? "Speed changes pickup and driving times only." : "倍率用于接驾和乘车，不影响上车等候。")
                            : (en ? "Fictional city. No network or GPS needed." : "虚拟城市地图，无需网络和定位。"))
                    }
                }.listRowBackground(Color.pane)
                Section(en ? "Local account" : "本机账户") {
                    ShortText(
                        label: en ? "Passenger" : "乘客昵称", key: "passenger", value: $prefs.passenger, limit: 18)
                    NumberEntry(
                        title: en ? "Balance" : "元交余额", key: "balanceInput", value: $prefs.balance,
                        limit: moneyLimit)
                    Picker(en ? "Language" : "界面语言", selection: $prefs.english) {
                        Text("简体中文").tag(false)
                        Text("English").tag(true)
                    }.pickerStyle(.segmented)
                    Toggle(en ? "Metric distances" : "使用公里和米", isOn: $prefs.metric).accessibilityIdentifier(
                        "units")
                    Toggle(en ? "Haptics" : "触感反馈", isOn: $prefs.haptics)
                }.listRowBackground(Color.pane)
                Section {
                    Picker(en ? "Service status" : "叫车状态", selection: $prefs.availability) {
                        ForEach(Availability.allCases, id: \.rawValue) { item in Text(item.text(en)).tag(item) }
                    }.accessibilityIdentifier("availability")
                    Toggle(en ? "Premium at standard price" : "高级车享普通车价", isOn: $prefs.discount)
                        .accessibilityIdentifier("promotion")
                    Toggle(en ? "Allow skipping" : "允许跳过行程", isOn: $prefs.allowSkip)
                    NumberEntry(title: en ? "Skip Journey" : "跳过行程费", key: "skipFee", value: $prefs.skipFee)
                    NumberEntry(title: en ? "Hurry up" : "加速费", key: "hurryFee", value: $prefs.rushFee)
                } header: {
                    Text(en ? "Service and extras" : "服务与附加费")
                } footer: {
                    Text(
                        en
                            ? "To customize either fare, open Edit this trip in the menu."
                            : "在菜单的“编辑本次行程”中可设置自定义地点、里程与报价。")
                }.listRowBackground(Color.pane)
                if prefs.maps.online {
                    dispatchSettings
                    fareSettings
                }
                Section(en ? "Simulation time" : "模拟时长") {
                    if !prefs.maps.online {
                        duration(
                            en ? "Pickup" : "接驾", key: "pickupTime", value: $prefs.pickupSeconds, range: 2...60,
                            step: 1)
                    }
                    duration(
                        en ? "Wait" : "到达后等候", key: "waitTime", value: $prefs.waitSeconds, range: 5...300, step: 5)
                    if !prefs.maps.online {
                        duration(
                            en ? "Driving" : "乘车", key: "driveTime", value: $prefs.rideSeconds, range: 10...300,
                            step: 5)
                    }
                }.listRowBackground(Color.pane)
                driver($prefs.standard, .standard)
                driver($prefs.premium, .premium)
                Section {
                    Button(en ? "Restore sample data" : "恢复示例数据", role: .destructive) { reset = true }
                        .accessibilityIdentifier("resetData")
                } footer: {
                    Text(
                        en
                            ? "All drivers and charges are simulated. Active routes stay on this device until the ride ends."
                            : "司机和车费均为模拟。进行中的路线保存在本机，结单后移除坐标和路线。")
                }.listRowBackground(Color.pane)
            }.scrollContentBackground(.hidden).tint(.flamingo).scrollDismissesKeyboard(.interactively)
        }.background(Night())
            .alert(en ? "Restore sample data?" : "恢复示例数据？", isPresented: $reset) {
                Button(en ? "Restore" : "恢复", role: .destructive) {
                    if store.commit({
                        $0 = Account()
                        $0.settings.maps.mode = .offline
                    }) {
                        store.clearPlans()
                        store.home()
                    }
                }
                Button(en ? "Cancel" : "取消", role: .cancel) {}
            } message: {
                Text(en ? "Your settings, places and trip history will be replaced." : "将重置账户、地点和行程设置，并清空行程记录。")
            }
    }
    var dispatchSettings: some View {
        Section {
            Stepper(value: $prefs.maps.minRadius, in: 100...(prefs.maps.maxRadius - 100), step: 100) {
                LineValue(en ? "Minimum distance" : "司机最近距离", "\(prefs.maps.minRadius) m", .price)
            }
            Stepper(value: $prefs.maps.maxRadius, in: (prefs.maps.minRadius + 100)...10000, step: 100) {
                LineValue(en ? "Search radius" : "司机最远距离", "\(prefs.maps.maxRadius) m", .price)
            }
            Stepper(value: $prefs.maps.nearbyCount, in: 1...10) {
                LineValue(en ? "Nearby cars" : "附近车辆数", "\(prefs.maps.nearbyCount)", .price)
            }
            Toggle(en ? "Match delay (2–5 s)" : "模拟接单等待（2～5 秒）", isOn: $prefs.maps.matchDelay)
            Toggle(en ? "Random name and rating" : "随机司机姓名和评分", isOn: $prefs.maps.randomName)
            Toggle(en ? "Random license plate" : "随机车牌", isOn: $prefs.maps.randomPlate)
        } header: {
            Text(en ? "Simulated drivers" : "模拟司机")
        } footer: {
            Text(
                en
                    ? "Radius uses straight-line distance. Driving distance can be longer. Disable randomization to use your custom drivers."
                    : "距离范围按直线计算，实际驾车可能更远。关闭随机选项后会使用下方自定义的司机数据。")
        }.listRowBackground(Color.pane)
    }
    var fareSettings: some View {
        Section {
            Toggle(en ? "Price by driving distance" : "按驾车里程计费", isOn: $prefs.maps.byDistance)
                .accessibilityIdentifier("byDistance")
            if prefs.maps.byDistance {
                NumberEntry(title: en ? "Base fare" : "起步价", key: "flagFare", value: $prefs.maps.flag)
                NumberEntry(title: en ? "Per kilometer" : "每公里单价", key: "perKM", value: $prefs.maps.perKM)
            } else {
                NumberEntry(title: en ? "Standard" : "普通车费用", key: "flatStandard", value: $prefs.maps.standard)
                NumberEntry(title: en ? "Premium" : "高级车原价", key: "flatPremium", value: $prefs.maps.premium)
            }
        } header: {
            Text(en ? "Map fares" : "真实地图报价")
        } footer: {
            Text(
                en
                    ? "Pickup distance is free. Premium metered rides cost 30% more before discounts."
                    : "接驾不计费。按里程计价时，高级车原价比普通车高 30%。")
        }.listRowBackground(Color.pane)
    }
    func driver(_ driver: Binding<Driver>, _ tier: Tier) -> some View {
        let key = tier.rawValue
        return Section(tier.title(en)) {
            ShortText(label: en ? "Driver" : "司机姓名", key: key + "Driver", value: driver.name, limit: 18)
            ShortText(label: en ? "Model" : "车辆型号", key: key + "Model", value: driver.model, limit: 24)
            ShortText(label: en ? "Plate" : "车牌", key: key + "Plate", value: driver.plate, limit: 14)
            Stepper(value: driver.rating, in: 10...50) {
                LineValue(
                    en ? "Rating" : "司机评分", String(format: "%.1f", Double(driver.wrappedValue.rating) / 10), .price
                )
            }
        }.listRowBackground(Color.pane)
    }
    func duration(_ name: String, key: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int)
        -> some View
    {
        Stepper(value: value, in: range, step: step) { LineValue(name, "\(value.wrappedValue) s", .price) }
            .accessibilityIdentifier(key)
    }
    func save() {
        prefs.passenger = clean(prefs.passenger)
        func normalize(_ driver: inout Driver) {
            driver.name = clean(driver.name)
            driver.model = clean(driver.model)
            driver.plate = clean(driver.plate)
        }
        normalize(&prefs.standard)
        normalize(&prefs.premium)
        if !prefs.maps.byDistance && prefs.maps.premium < prefs.maps.standard {
            store.issue = en ? "Premium fare must be at least the standard fare." : "高级车原价不能低于普通车费用。"
            return
        }
        let old = store.settings.maps
        if store.commit({ try $0.configure(prefs) }) {
            store.changedMapOptions(old)
            store.home()
        }
    }
}
