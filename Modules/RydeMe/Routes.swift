import SwiftUI

struct RoutePicker: View {
    @EnvironmentObject private var store: RideStore
    @State var plan: Plan
    @State private var start = false
    @State private var presenting = false
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Change Destination" : "更改目的地")
            Rows {
                HStack(spacing: 6) {
                    VStack(spacing: 0) {
                        place(plan.from, pickup: true)
                        Rule().padding(.leading, 40)
                        place(plan.to, pickup: false)
                    }
                    Button {
                        plan.flip()
                    } label: {
                        Image(systemName: "arrow.up.arrow.down").font(.headline).frame(width: 44, height: 52)
                    }
                    .foregroundStyle(Color.white).accessibilityLabel(en ? "Swap stops" : "交换起终点")
                    .accessibilityIdentifier("swap")
                }.padding(.trailing, 3).tile()
                VStack(spacing: 0) {
                    RydeMap(
                        origin: plan.from.pin, destination: plan.to.pin, progress: nil, english: en,
                        onPick: { pin in select(Stop(pin: pin)) }
                    )
                    .aspectRatio(1.3, contentMode: .fit).accessibilityIdentifier("routeMap")
                    HStack {
                        Text(plan.close ? (en ? "Destination too close" : "目的地太近") : store.length(plan.meters)).font(
                            .headline
                        ).foregroundStyle(plan.close ? Color.price : .lagoon)
                        Spacer()
                        if !plan.close {
                            Text(money(plan.cost(plan.tier, promo: store.settings.discount))).font(
                                .headline.monospacedDigit()
                            ).foregroundStyle(Color.price)
                        }
                    }.cell(49)
                }.background(Color.pane).clipShape(RoundedRectangle(cornerRadius: 9))
                Picker(en ? "Choose a map pin" : "在地图上选择", selection: $start) {
                    Text(en ? "Set pickup" : "在地图选起点").tag(true)
                    Text(en ? "Set destination" : "在地图选终点").tag(false)
                }.pickerStyle(.segmented)
            }
            Dock {
                HStack(spacing: 11) {
                    RideRow(en ? "Search" : "搜索地点", "magnifyingglass") { presenting = true }.accessibilityIdentifier(
                        "searchPlaces")
                    RideRow(en ? "Use route" : "确认路线", primary: true) {
                        if store.commit({ account in
                            let changed = plan.to != account.plan.to
                            try account.setPlan(plan)
                            if changed && account.settings.availability == .outOfRange {
                                account.settings.availability = .normal
                            }
                        }) {
                            store.home()
                        }
                    }.accessibilityIdentifier("useRoute")
                }
            }
        }.background(Night())
            .sheet(isPresented: $presenting) {
                PlaceList(
                    title: start ? (en ? "Pick-up spot" : "上车点") : (en ? "Destination" : "目的地"),
                    selected: start ? plan.from : plan.to
                ) {
                    select($0)
                    presenting = false
                }.presentationDragIndicator(.visible)
            }
    }
    func place(_ stop: Stop, pickup: Bool) -> some View {
        let current = pickup == start
        let caption = pickup ? (en ? "Pickup" : "上车点") : (en ? "Destination" : "目的地")
        return Button {
            start = pickup
            presenting = true
        } label: {
            HStack(spacing: 10) {
                if pickup {
                    Circle().strokeBorder(Color.lagoon, lineWidth: 4).frame(width: 15, height: 15).frame(width: 20)
                } else {
                    StopPin(color: .flamingo)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(caption).font(.caption).foregroundStyle(current ? Color.price : .frosting)
                    Text(stop.name(en)).lineLimit(1).font(.headline)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.frosting)
            }.padding(.vertical, 9).padding(.leading, 13).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(caption + " " + stop.name(en)).accessibilityIdentifier(
            pickup ? "origin" : "destination")
    }
    func select(_ stop: Stop) {
        if start { plan.from = stop } else { plan.to = stop }
        if plan.from == store.plan.from && plan.to == store.plan.to {
            plan = store.plan
        } else if plan.from == store.plan.to && plan.to == store.plan.from {
            plan = store.plan
            plan.flip()
        } else {
            plan.reprice(roadMeters: RideAtlas.meters)
        }
        if store.settings.haptics { UISelectionFeedbackGenerator().selectionChanged() }
    }
}

struct PlaceList: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: RideStore
    @State private var query = ""
    var title: String
    var selected: Stop
    let pick: (Stop) -> Void
    var en: Bool { store.en }
    var body: some View {
        let named = store.account.places.filter { $0.matches(query) }
        let preset = Stop.all.filter { $0.matches(query) }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Button(en ? "Cancel" : "取消") { dismiss() }.foregroundStyle(Color.price)
            }.padding(.top, 24).padding(.horizontal, 18)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.frosting)
                TextField(en ? "Place or district" : "输入地点或区域", text: $query).autocorrectionDisabled()
                    .textInputAutocapitalization(.never).accessibilityIdentifier("query")
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.frosting)
                    }.accessibilityLabel(en ? "Clear" : "清除")
                }
            }.padding(12).tile().padding(.horizontal, 18)
            if named.isEmpty && preset.isEmpty {
                Text(en ? "No matches. You can name a new stop in Edit this trip." : "未找到地点。可在“编辑本次行程”里自定义地点。 ")
                    .note().padding(18)
                Spacer()
            } else {
                List {
                    if !named.isEmpty {
                        Section(en ? "Saved places" : "自定义地点") {
                            ForEach(named) { stop in
                                place(stop).swipeActions {
                                    Button(en ? "Remove" : "移除", role: .destructive) {
                                        store.commit { $0.places.removeAll { $0 == stop } }
                                    }
                                }
                            }.listRowBackground(Color.pane)
                        }
                    }
                    if !preset.isEmpty {
                        Section(en ? "Places" : "地图地点") {
                            ForEach(preset) { place($0) }.listRowBackground(Color.pane)
                        }
                    }
                }.scrollContentBackground(.hidden).scrollDismissesKeyboard(.immediately)
            }
        }.background(Night())
    }
    func place(_ stop: Stop) -> some View {
        Button {
            pick(stop)
        } label: {
            HStack(spacing: 13) {
                Image(systemName: stop.symbol).foregroundStyle(Color.lagoon).frame(width: 22)
                VStack(alignment: .leading, spacing: 4) {
                    Text(stop.name(en)).fontWeight(.semibold).foregroundStyle(.white)
                    Text(stop.area(en)).font(.subheadline).foregroundStyle(Color.frosting)
                }
                Spacer(minLength: 4)
                if stop == selected { Image(systemName: "checkmark").foregroundStyle(Color.price) }
            }.padding(.vertical, 5).contentShape(Rectangle())
        }.accessibilityIdentifier(stop.personal ? "personal_\(stop.customName)" : "place_\(stop.pin)")
    }
}
