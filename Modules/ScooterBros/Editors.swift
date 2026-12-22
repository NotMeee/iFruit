import PhotosUI
import SwiftUI

private struct PhotoButton: View {
    @EnvironmentObject var store: GarageStore
    @Binding var draft: PhotoChange
    @Binding var loading: Bool
    var label: String
    var limit: Int = 1440
    @State private var selection: PhotosPickerItem?
    var body: some View {
        PhotosPicker(selection: $selection, matching: .images) {
            Label(label, systemImage: "photo.on.rectangle").font(.subheadline.bold())
        }.buttonStyle(.borderless).disabled(loading)
            .onChange(of: selection) { item in
                guard let item else { return }
                loading = true
                Task { @MainActor in
                    defer {
                        loading = false
                        selection = nil
                    }
                    let side = limit
                    if let data = try? await item.loadTransferable(type: Data.self),
                        let jpeg = await Task.detached(
                            priority: .userInitiated, operation: { photoJPEG(data, maxSide: side) }
                        ).value
                    {
                        draft = PhotoChange(data: jpeg)
                    } else {
                        store.problem =
                            store.en ? "Could not open the photo. Try a different image." : "无法读取照片，请换一张再试。"
                    }
                }
            }
    }
}

private struct Field: View {
    let label: String
    @Binding var text: String
    var id: String
    var maxCount: Int = 24
    var tip: String = ""
    var body: some View {
        HStack {
            Text(label)
            Spacer(minLength: 8)
            TextField(tip, text: $text).multilineTextAlignment(.trailing).textInputAutocapitalization(.never)
                .autocorrectionDisabled().accessibilityLabel(label).accessibilityIdentifier(id)
                .onChange(of: text) { if $0.count > maxCount { text = String($0.prefix(maxCount)) } }
        }.frame(minHeight: 34)
    }
}

private struct Price: View {
    @EnvironmentObject var store: GarageStore
    let label: String
    @Binding var amount: Int
    var id: String
    var maximum = maximumDollars
    @State private var blank = false
    @FocusState private var editing: Bool
    var body: some View {
        HStack(spacing: 5) {
            Text(label).lineLimit(2)
            Spacer(minLength: 6)
            Text("$").foregroundStyle(Color.mintInk)
            TextField(
                "0",
                text: Binding(
                    get: { blank ? "" : String(amount) },
                    set: { value in
                        let digits = value.compactMap(\.wholeNumberValue).map(String.init).joined()
                        blank = digits.isEmpty
                        amount = blank ? 0 : min(maximum, Int(digits) ?? maximum)
                    })
            ).keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit()
                .frame(width: maximum == maximumDollars ? 115 : 78)
                .focused($editing)
                .accessibilityLabel(label).accessibilityIdentifier(id)
                .onChange(of: editing) { if !$0 { blank = false } }
            if editing && !blank {
                Button {
                    amount = 0
                    blank = true
                    editing = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.mutedInk).frame(
                        width: 30, height: 34)
                }.buttonStyle(.borderless).accessibilityLabel(store.en ? "Clear amount" : "清空金额")
                    .accessibilityIdentifier(id + "Clear")
            }
        }.frame(minHeight: 34)
    }
}

private struct Meter: View {
    var label: String
    @Binding var value: Int
    var color = Color.mintInk
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(label)
                Spacer()
                Text("\(value)%").monospacedDigit().foregroundStyle(color)
            }
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }), in: 0...100, step: 1)
                .tint(color).accessibilityLabel(label)
        }.padding(.vertical, 6)
    }
}

private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

struct CarEditor: View {
    @EnvironmentObject var store: GarageStore
    @State private var car: Vehicle
    let adding: Bool
    @State private var loading = false
    @State private var change = PhotoChange()
    @State private var pendingDelete = false
    private var en: Bool { store.en }
    init(car: Vehicle, adding: Bool) {
        _car = State(initialValue: car)
        self.adding = adding
    }

    var body: some View {
        VStack(spacing: 0) {
            Bar(
                adding ? (en ? "Add Vehicle" : "添加载具") : (en ? "Edit Vehicle" : "编辑载具"), label: en ? "Save" : "保存",
                action: save)
            Form {
                photos
                Section {
                    Field(
                        label: en ? "Brand" : "品牌", text: $car.brand, id: "brand", maxCount: 28,
                        tip: en ? "Optional" : "选填")
                    Field(
                        label: en ? "Model" : "型号", text: $car.model, id: "model", maxCount: 36,
                        tip: en ? "Required" : "必填")
                    Field(
                        label: en ? "Nickname" : "昵称", text: $car.nickname, id: "nickname",
                        tip: en ? "Use model" : "默认使用型号")
                    Field(
                        label: en ? "Plate" : "车牌", text: $car.plate, id: "plate", maxCount: 16,
                        tip: en ? "Optional" : "选填")
                    Price(label: en ? "Value" : "车辆估值", amount: $car.value, id: "value")
                }
                parking
                Section {
                    Toggle(en ? "Electric vehicle" : "电动载具", isOn: $car.electric).accessibilityIdentifier("electric")
                    Meter(label: car.energyName(en), value: $car.fuel)
                    Meter(label: en ? "Damage" : "损伤程度", value: $car.damage, color: .orange)
                }
                Section {
                    Button(en ? "Save" : "保存", action: save).disabled(loading).fontWeight(.bold)
                    if !adding {
                        Button(en ? "Delete Vehicle" : "删除载具", role: .destructive) { pendingDelete = true }
                            .accessibilityIdentifier("deleteVehicle")
                    }
                }
            }.scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden)
        }.background(Color.black)
            .alert(en ? "Delete \(car.title)?" : "删除「\(car.title)」？", isPresented: $pendingDelete) {
                Button(en ? "Delete" : "删除", role: .destructive) {
                    if store.change({ try $0.remove(car.id) }) {
                        store.home()
                        store.notify(en ? "Vehicle deleted" : "已删除载具")
                    }
                }
                Button(en ? "Cancel" : "取消", role: .cancel) {}
            } message: {
                Text(en ? "Existing receipts will be kept." : "已结束的订单记录会保留。")
            }
    }

    var photos: some View {
        Section {
            VStack(spacing: 10) {
                AutoArt(car: car, change: change).aspectRatio(2.25, contentMode: .fit).overlay {
                    if loading { ProgressView() }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(0..<7, id: \.self) { i in
                            Button {
                                car.art = i
                                change = PhotoChange(remove: true)
                            } label: {
                                Image("Auto\(i)").resizable().scaledToFit().padding(4).frame(width: 78, height: 44)
                                    .background(Color.slate, in: RoundedRectangle(cornerRadius: 6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6).strokeBorder(
                                            car.art == i && change.data == nil && (car.photo == nil || change.remove)
                                                ? Color.mintInk : .clear, lineWidth: 1.5))
                            }.buttonStyle(.borderless).accessibilityLabel(en ? "Style \(i+1)" : "车型 \(i+1)").disabled(
                                loading)
                        }
                    }
                }
                HStack {
                    PhotoButton(draft: $change, loading: $loading, label: en ? "Choose Photo" : "从相册选择")
                    Spacer()
                    if change.data != nil || (car.photo != nil && !change.remove) {
                        Button(en ? "Remove" : "移除照片") { change = PhotoChange(remove: true) }.buttonStyle(.borderless)
                            .font(.footnote).disabled(loading)
                    }
                }.padding(.vertical, 3)
            }.padding(.vertical, 4)
        }
    }
    var parking: some View {
        Section {
            Picker(en ? "Owner" : "车主", selection: $car.driver) {
                ForEach(0..<2, id: \.self) { i in Text(store.settings.drivers[i].name).tag(i) }
            }
            Picker(en ? "Status" : "停放状态", selection: $car.parking) {
                ForEach(Parking.allCases, id: \.self) { state in Text(state.label(en)).tag(state) }
            }.accessibilityIdentifier("parking")
            if car.parking == .away {
                Picker(en ? "Parked at" : "停放地点", selection: $car.street) {
                    ForEach([Place.bay, .pier, .plaza], id: \.self) { place in Text(place.title(en)).tag(place) }
                }
            }
        } footer: {
            if car.parking.personal, let other = store.garage.personal(car.driver), other.id != car.id {
                Text(en ? "Saving moves \(other.title) into the garage." : "保存后，原常用载具「\(other.title)」将停回车库。")
            }
        }
    }
    func save() {
        guard !loading else { return }
        var value = car
        value.brand = trimmed(car.brand)
        value.model = trimmed(car.model)
        value.nickname = trimmed(car.nickname)
        value.plate = trimmed(car.plate)
        guard !value.model.isEmpty else {
            store.problem = GarageError.name.message(en)
            return
        }
        if store.saveWithPhotos(
            [change],
            { garage, photos in
                value.photo = change.remove ? nil : (photos[0] ?? car.photo)
                try garage.put(value)
            })
        {
            if adding { store.path = [.service(car.id)] } else { store.back() }
            store.notify(en ? "Vehicle saved" : "已保存载具")
        }
    }
}

struct RenameView: View {
    @EnvironmentObject var store: GarageStore
    let id: UUID
    @State private var name: String
    @FocusState private var focused: Bool
    private var en: Bool { store.en }
    init(id: UUID, original: String) {
        self.id = id
        _name = State(initialValue: original)
    }
    var body: some View {
        VStack(spacing: 0) {
            Bar(en ? "Rename" : "重命名")
            PageContent {
                TextField(store.garage.vehicle(id)?.model ?? "", text: $name).focused($focused).panel()
                    .autocorrectionDisabled()
                    .submitLabel(.done).onSubmit(save).onChange(of: name) {
                        if $0.count > 24 { name = String($0.prefix(24)) }
                    }
                    .accessibilityIdentifier("newName")
                Caption(en ? "Leave this blank to use the original model name." : "留空保存可恢复原车型名称。")
                ActionRow(en ? "Save" : "保存", focus: true, action: save).accessibilityIdentifier("saveName")
                ActionRow(en ? "Cancel" : "取消", action: store.back)
            }
        }.background(Night()).onAppear { focused = true }
    }
    func save() {
        guard var car = store.garage.vehicle(id) else { return }
        car.nickname = trimmed(name)
        if store.change({ try $0.put(car) }) { store.back() }
    }
}

struct PreferencesEditor: View {
    @EnvironmentObject var store: GarageStore
    @State private var value: Preferences
    @State private var changes = [PhotoChange(), PhotoChange()]
    @State private var loading = false
    @State private var reset = false
    private var en: Bool { store.en }
    init(initial: Preferences) { _value = State(initialValue: initial) }
    var body: some View {
        VStack(spacing: 0) {
            Bar(en ? "Edit Data" : "数据设置", label: en ? "Save" : "保存", action: save)
            Form {
                Section {
                    Price(label: en ? "BuckMe balance" : "元交余额", amount: $value.balance, id: "balanceInput")
                    Toggle(en ? "Premium" : "高级会员", isOn: $value.premium).accessibilityIdentifier("memberToggle")
                        .onChange(of: value.premium) { value.credits = $0 ? Preferences.quota : 0 }
                    if value.premium {
                        Stepper(
                            en ? "Credits left  \(value.credits)" : "剩余次数  \(value.credits)", value: $value.credits,
                            in: 0...Preferences.quota)
                    }
                } footer: {
                    Text(en ? "Editing this local balance or membership creates no order." : "手动调整模拟余额和会员等级不会生成订单。")
                }
                Section {
                    Picker(en ? "Language" : "语言", selection: $value.english) {
                        Text("简体中文").tag(false)
                        Text("English").tag(true)
                    }.pickerStyle(.segmented)
                    Toggle(en ? "Show vehicle photos" : "列表显示车辆照片", isOn: $value.showPhotos)
                    Toggle(en ? "Haptics" : "触感反馈", isOn: $value.haptics)
                    VStack {
                        HStack {
                            Text(en ? "Service duration" : "服务时长")
                            Spacer()
                            Text("\(value.seconds) s").monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { Double(value.seconds) }, set: { value.seconds = Int($0.rounded()) }),
                            in: 3...90, step: 1
                        )
                        .accessibilityIdentifier("duration")
                    }.padding(.vertical, 4)
                }
                Section(en ? "Drivers" : "车主") {
                    ForEach(0..<2, id: \.self) { index in driver(index) }
                }
                Section {
                    Price(label: en ? "Base rate" : "基础费", amount: $value.baseRate, id: "baseRate", maximum: 99999)
                    Price(label: en ? "Per km" : "每公里运费", amount: $value.perKm, id: "perKm", maximum: 99999)
                    Price(
                        label: en ? "Per 1% damage" : "每 1% 损伤维修费", amount: $value.perDamage, id: "repairRate",
                        maximum: 99999)
                    Price(
                        label: en ? "Impound fee" : "扣押场取回费", amount: $value.retrieval, id: "poundFee", maximum: 99999
                    )
                    Price(
                        label: en ? "Full tank / charge" : "满箱油 / 满电", amount: $value.fullTank, id: "energyFee",
                        maximum: 99999)
                } header: {
                    Text(en ? "Service pricing" : "服务定价")
                } footer: {
                    Text(
                        en
                            ? "All prices are in whole dollars. Empty vehicles get a full tank or charge during delivery."
                            : "按整数美元结算。车辆油量或电量为零时，送车费含加满油或充满电的费用。")
                }
                Section {
                    Button(en ? "Save" : "保存", action: save).disabled(loading).fontWeight(.bold)
                    Button(en ? "Restore Demo Garage" : "恢复示例车库", role: .destructive) { reset = true }.disabled(
                        loading)
                }
            }.scrollContentBackground(.hidden).scrollDismissesKeyboard(.interactively)
        }.background(.black)
            .alert(en ? "Restore the demo garage?" : "恢复示例车库？", isPresented: $reset) {
                Button(en ? "Restore" : "恢复", role: .destructive) {
                    if store.change({ data in
                        guard data.current == nil else { throw GarageError.busy }
                        data = Garage.sample()
                        data.preferences.english = en
                    }) {
                        store.home()
                        store.notify(en ? "Garage restored" : "已恢复示例车库")
                    }
                }
                Button(en ? "Cancel" : "取消", role: .cancel) {}
            } message: {
                Text(
                    en
                        ? "This replaces all saved vehicles, imported photos, profiles, orders and account settings."
                        : "车库里的自定义载具、导入的照片、车主资料、订单和账户设置会被示例数据替换。")
            }
    }

    func driver(_ index: Int) -> some View {
        HStack(spacing: 12) {
            Portrait(slot: index, size: 52, change: changes[index])
            VStack(alignment: .leading, spacing: 6) {
                TextField(en ? "Driver name" : "车主姓名", text: $value.drivers[index].name).autocorrectionDisabled()
                    .onChange(of: value.drivers[index].name) {
                        if $0.count > 16 { value.drivers[index].name = String($0.prefix(16)) }
                    }
                    .accessibilityIdentifier("driver\(index)")
                HStack {
                    PhotoButton(draft: $changes[index], loading: $loading, label: en ? "Photo" : "更换头像", limit: 420)
                    if changes[index].data != nil || (value.drivers[index].photo != nil && !changes[index].remove) {
                        Spacer()
                        Button(en ? "Reset" : "恢复默认") { changes[index] = PhotoChange(remove: true) }.font(.footnote)
                            .buttonStyle(.borderless)
                    }
                }
            }
        }.padding(.vertical, 6)
    }

    func save() {
        guard !loading else { return }
        var saved = value
        for i in 0..<2 {
            saved.drivers[i].name = trimmed(value.drivers[i].name)
            if saved.drivers[i].name.isEmpty {
                store.problem = en ? "Enter both driver names." : "请填写两位车主的姓名。"
                return
            }
        }
        saved.refresh(Date())
        if store.saveWithPhotos(
            changes,
            { garage, photos in
                for i in 0..<2 {
                    saved.drivers[i].photo = changes[i].remove ? nil : (photos[i] ?? saved.drivers[i].photo)
                }
                try garage.configure(saved)
            })
        {
            store.back()
            store.notify(store.en ? "Settings saved" : "设置已保存")
        }
    }
}
