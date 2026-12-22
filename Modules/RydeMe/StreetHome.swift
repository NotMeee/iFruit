import SwiftUI

struct StreetHome: View {
    @EnvironmentObject private var store: RideStore
    @ObservedObject var planner: StreetPlanner
    @Environment(\.openURL) private var openURL
    let more: () -> Void
    var en: Bool { store.en }
    var matching: Bool { planner.task == .matching }
    var p: Preferences { store.settings }
    var body: some View {
        VStack(spacing: 0) {
            TopBar(en ? "Trip Details" : "行程详情", root: true, wallet: true)
            GeometryReader { proxy in
                let compact = proxy.size.height < 670
                VStack(spacing: 0) {
                    map.frame(maxWidth: .infinity, maxHeight: .infinity).layoutPriority(0)
                    VStack(spacing: compact ? 8 : 12) {
                        HStack(spacing: 10) {
                            Button(action: more) {
                                Image(systemName: "ellipsis").font(.headline).frame(width: 34, height: 32)
                                    .contentShape(Rectangle())
                            }.accessibilityLabel(en ? "More options" : "更多操作").accessibilityIdentifier("handle")
                            Button {
                                store.switchMap(store.onlineMap == .city ? .apple : .city)
                            } label: {
                                HStack(spacing: 5) {
                                    Text(store.onlineMap.title(en)).font(.subheadline.weight(.semibold))
                                    Image(systemName: "arrow.left.arrow.right").font(.caption2.bold()).foregroundStyle(Color.price)
                                }.frame(minHeight: 34).contentShape(Rectangle())
                            }.accessibilityIdentifier("onlineMap")
                                .accessibilityHint((en ? "Switch to " : "切换到") + (store.onlineMap == .city ? MapMode.apple : .city).title(en))
                            Text("·").foregroundStyle(Color.frosting)
                            Text(en ? "Simulated" : "模拟叫车").font(.caption).foregroundStyle(Color.frosting)
                            Spacer(minLength: 0)
                            Button {
                                store.push(.settings)
                            } label: {
                                HStack(spacing: 6) {
                                    Text("\(p.maps.speed)×").font(
                                        .system(size: 15, weight: .bold, design: .rounded))
                                    Image(systemName: "slider.horizontal.3").font(.subheadline)
                                }.frame(height: 34).foregroundStyle(Color.price)
                            }.accessibilityIdentifier("mapSettings")
                        }.lineLimit(1).minimumScaleFactor(0.76).buttonStyle(.plain).disabled(matching)
                        endpoints.disabled(matching)
                        if let task = planner.task {
                            HStack(spacing: 10) {
                                ProgressView().tint(.lagoon)
                                Text(task.title(en)).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                                Button(en ? "Cancel" : "取消") { planner.cancel() }.foregroundStyle(Color.price)
                                    .accessibilityIdentifier("cancelMapTask")
                            }.frame(minHeight: 48)
                        } else if let error = planner.error {
                            errorView(error)
                        } else if let offer = planner.offer {
                            fare(offer, compact: compact)
                        } else {
                            primaryOptions
                        }
                    }.padding(.horizontal, 16).padding(.top, 5).padding(.bottom, compact ? 10 : 14)
                        .background(Color.tray.ignoresSafeArea(edges: .bottom)).fixedSize(
                            horizontal: false, vertical: true
                        ).layoutPriority(1)
                }
            }
        }.background(Night())
            .onAppear { if !store.intro && store.path.isEmpty { planner.begin(p) } }
            .onChange(of: store.intro) { if !$0 && store.path.isEmpty { planner.begin(p) } }
            .onChange(of: store.path) { if $0.isEmpty { planner.begin(p) } }
            .sheet(item: $planner.searchEnd, onDismiss: { planner.suggestedSearch = "" }) { field in
                PlaceSearch(planner: planner, field: field, query: planner.suggestedSearch)
                    .presentationDetents([.large]).presentationDragIndicator(.visible)
            }
    }

    var map: some View {
        RoadMap(
            start: planner.start?.point, end: planner.end?.point, path: planner.offer?.journey.points ?? [],
            progress: nil,
            nearby: planner.cars.filter { !$0.area.isEmpty }.map(\.point), follow: false, refocus: planner.focus,
            onPick: matching ? nil : { planner.pin($0, p) }
        )
        .overlay(alignment: .topLeading) {
            if !matching {
                HStack(spacing: 0) {
                    pinMode(.origin)
                    pinMode(.destination)
                }.padding(4).background(Color.ink.opacity(0.90), in: Capsule()).shadow(
                    color: .black.opacity(0.2), radius: 6
                ).padding(12)
            }
        }
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 10) {
                mapButton("location.fill", en ? "Use current location" : "使用当前位置", "locate") { planner.locate(p) }
                if planner.start != nil || planner.end != nil {
                    mapButton("scope", en ? "Recenter" : "查看全程", "refocus") { planner.focus += 1 }
                }
            }.padding(12).disabled(matching)
        }
        .clipped()
    }
    func pinMode(_ field: MapEnd) -> some View {
        let selected = planner.editing == field
        return Button {
            planner.editing = field
        } label: {
            HStack(spacing: 4) {
                Image(systemName: field == .origin ? "circle.inset.filled" : "mappin.circle.fill")
                    .foregroundStyle(selected ? Color.ink : (field == .origin ? .lagoon : .flamingo))
                Text(field.label(en))
            }.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).frame(height: 34)
                .background(selected ? (field == .origin ? Color.lagoon : .flamingo) : .clear, in: Capsule())
                .foregroundStyle(selected ? Color.ink : .white)
        }.buttonStyle(.plain).accessibilityLabel((en ? "Tap map for " : "在地图选") + field.label(en))
            .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("pick_" + field.rawValue)
    }
    func mapButton(_ icon: String, _ text: String, _ key: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.white).frame(
                width: 44, height: 44
            )
            .background(Color.ink.opacity(0.93), in: Circle()).overlay(Circle().stroke(.white.opacity(0.2))).shadow(color: .black.opacity(0.22), radius: 4)
        }
        .buttonStyle(.plain).accessibilityLabel(text).accessibilityIdentifier(key)
    }
    var endpoints: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                endpoint(.origin, planner.start)
                Rule().padding(.leading, 41)
                endpoint(.destination, planner.end)
            }
            Button {
                planner.flip(p)
            } label: {
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 16, weight: .semibold)).frame(
                    width: 44, height: 50)
            }.disabled(planner.start == nil && planner.end == nil).accessibilityIdentifier("swap")
                .accessibilityLabel(en ? "Swap" : "交换起点终点")
        }.buttonStyle(.plain).tile()
    }
    func endpoint(_ field: MapEnd, _ place: MapPlace?) -> some View {
        let pickup = field == .origin
        return Button {
            planner.editing = field
            planner.searchEnd = field
        } label: {
            HStack(spacing: 9) {
                Image(systemName: pickup ? "circle.inset.filled" : "mappin.circle.fill").foregroundStyle(
                    pickup ? Color.lagoon : .flamingo
                ).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    if let place {
                        Text(field.label(en) + (place.area.isEmpty ? "" : "  ·  " + place.area)).font(.caption)
                            .foregroundStyle(Color.frosting).lineLimit(1)
                        Text(place.name).font(.body.weight(.semibold)).lineLimit(1)
                    } else {
                        Text(pickup ? (en ? "Choose pickup" : "选择上车点") : (en ? "Where to?" : "你要去哪里？"))
                            .foregroundStyle(Color.frosting).font(.body.weight(.medium))
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "magnifyingglass").font(.subheadline).foregroundStyle(Color.frosting)
            }.padding(.leading, 12).padding(.vertical, 5).frame(minHeight: 52).contentShape(Rectangle())
        }.accessibilityIdentifier(field.rawValue)
    }
    var primaryOptions: some View {
        VStack(spacing: 8) {
            if planner.start == nil {
                RideRow(en ? "Choose pickup" : "搜索上车点", "magnifyingglass", primary: true) {
                    planner.searchEnd = .origin
                }.accessibilityIdentifier("choosePickup")
            } else if planner.end == nil {
                HStack(spacing: 8) {
                    RideRow(en ? "Destination" : "搜索目的地", "magnifyingglass", primary: true) {
                        planner.searchEnd = .destination
                    }.accessibilityIdentifier("change")
                    RideRow(en ? "Random" : "随机地点", "shuffle") { planner.surprise(p) }.accessibilityIdentifier(
                        "randomDestination")
                }
            } else {
                RideRow(en ? "Get directions" : "规划驾车路线", "arrow.triangle.turn.up.right.diamond", primary: true) {
                    planner.calculate(p)
                }.accessibilityIdentifier("routeNow")
            }
            HStack {
                Text(en ? "Tap map to set a pin" : "可直接轻点地图选点").font(.caption).foregroundStyle(Color.frosting)
                Spacer()
                offline
            }
        }
    }
    var offline: some View {
        Button(en ? "Offline map" : "切换游戏地图") { store.switchMap(.offline) }.foregroundStyle(Color.price).font(
            .subheadline.weight(.medium)
        ).frame(minHeight: 34).accessibilityIdentifier("offline")
    }
    func errorView(_ error: StreetError) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(error.text(en)).note().accessibilityIdentifier("streetError")
            HStack(spacing: 16) {
                if error == .denied || error == .imprecise {
                    Button(en ? "Settings" : "系统设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                Button(en ? "Retry" : "重试") { planner.retryLast() }.accessibilityIdentifier("retryStreet")
                Button(en ? "Dismiss" : "收起") { planner.cancel() }.accessibilityIdentifier("dismissStreetError")
                Spacer(minLength: 0)
                offline
            }.foregroundStyle(Color.lagoon).font(.subheadline)
        }
    }
    @ViewBuilder func fare(_ offer: StreetOffer, compact: Bool) -> some View {
        let quote = offer.plan(p.maps)
        let cost = quote.cost(quote.tier, promo: p.discount)
        let eta = max(1, (offer.journey.seconds + 59) / 60)
        HStack(spacing: 8) {
            Button {
                store.push(.choose)
            } label: {
                HStack(spacing: 8) {
                    Image(quote.tier.art).resizable().scaledToFit().frame(
                        width: compact ? 59 : 75, height: compact ? 45 : 55)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text(quote.tier.title(en)).font(.headline)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        Text(store.length(quote.meters) + (en ? "  ·  \(eta) min" : "  ·  约 \(eta) 分钟")).font(
                            .caption
                        ).foregroundStyle(Color.frosting)
                        if p.maps.speed > 1 {
                            Text(
                                (en ? "Simulated  " : "模拟用时  ")
                                    + streetTime(p.maps.simulatedSeconds(offer.journey.seconds))
                            ).font(.caption.monospacedDigit()).foregroundStyle(Color.lagoon)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.accessibilityIdentifier("choose")
            Button {
                store.push(.edit)
            } label: {
                HStack(spacing: 5) {
                    Text(money(cost)).font(.title3.bold())
                    Image(systemName: "pencil").font(.footnote)
                }.foregroundStyle(Color.price).frame(minHeight: 44)
            }.accessibilityIdentifier("price").accessibilityValue(money(cost))
        }.buttonStyle(.plain).lineLimit(1).minimumScaleFactor(0.72)
        if p.availability == .outOfRange {
            Text(p.availability.text(en)).note()
        } else if cost > p.balance {
            RideRow(en ? "Edit balance" : "余额不足，修改余额", primary: true) { store.push(.balance) }
                .accessibilityIdentifier("fixFunds")
        } else {
            HStack(spacing: 10) {
                Button {
                    planner.dispatch(store)
                } label: {
                    HStack {
                        Text(en ? "Book Ryde" : "叫车").font(.headline)
                        Spacer()
                        Text(money(cost)).font(.headline.monospacedDigit())
                        Image(systemName: "arrow.right").font(.headline)
                    }.foregroundStyle(Color.darkLabel).padding(.horizontal, 17).frame(minHeight: 50)
                        .background(Color.flamingo, in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain).accessibilityIdentifier("book")
                Button {
                    planner.surprise(p)
                } label: {
                    Image(systemName: "shuffle").font(.title3).frame(width: 52, height: 50).background(
                        Color.pane, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain).accessibilityIdentifier("randomDestination").accessibilityLabel(
                    en ? "Random destination" : "随机目的地")
            }
        }
    }
}

private struct PlaceSearch: View {
    @EnvironmentObject private var store: RideStore
    @ObservedObject var planner: StreetPlanner
    let field: MapEnd
    @State var query: String
    @State private var results = [MapPlace]()
    @State private var issue: StreetError?
    @State private var searching = false
    @State private var revision = 0
    @FocusState private var focused: Bool
    var en: Bool { store.en }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(field.label(en)).font(.title2.bold())
                Spacer()
                Button(en ? "Done" : "完成") { planner.searchEnd = nil }.foregroundStyle(Color.price)
                    .accessibilityIdentifier("closeSearch")
            }.padding(.top, 24)
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.frosting)
                TextField(en ? "Street, landmark or city" : "输入地址、地标或城市", text: $query).focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled().onSubmit { revision += 1 }.accessibilityIdentifier("streetQuery")
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.frosting)
                    }.accessibilityLabel(en ? "Clear" : "清空")
                }
            }.card()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if query.isEmpty {
                        if field == .origin {
                            RideRow(en ? "Use current location" : "使用当前位置", "location.fill", tile: true) {
                                planner.searchEnd = nil
                                planner.locate(store.settings)
                            }.accessibilityIdentifier("useLocation")
                        } else if planner.start != nil {
                            RideRow(en ? "Random destination" : "随机附近目的地", "shuffle", tile: true) {
                                planner.searchEnd = nil
                                planner.surprise(store.settings)
                            }
                        }
                        RideRow(en ? "Choose on map" : "在地图上选点", "mappin.and.ellipse", tile: true) {
                            planner.editing = field
                            planner.searchEnd = nil
                        }.accessibilityIdentifier("pickOnMap")
                        if planner.start != nil || planner.end != nil {
                            Text(en ? "Nearby" : "附近地点").font(.headline).padding(.top, 5)
                        }
                    }
                    if searching { ProgressView().frame(maxWidth: .infinity).padding() }
                    if let issue {
                        Text(issue.text(en)).note()
                        Button(en ? "Retry" : "重试") { revision += 1 }.foregroundStyle(Color.price)
                    }
                    ForEach(Array(results.enumerated()), id: \.offset) { idx, place in
                        Button {
                            planner.searchEnd = nil
                            planner.choose(place, for: field, store.settings)
                        } label: {
                            HStack(spacing: 10) {
                                StopPin(color: field == .origin ? .lagoon : .flamingo)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(place.name).font(.headline).lineLimit(2)
                                    if !place.area.isEmpty {
                                        Text(place.area).font(.subheadline).foregroundStyle(Color.frosting)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer(minLength: 4)
                                if let origin = planner.start {
                                    Text(store.length(Int(origin.point.separation(place.point)))).font(.caption)
                                        .foregroundStyle(Color.frosting)
                                }
                            }.padding(.vertical, 10).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("streetResult_\(idx)")
                        Rule()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.scrollDismissesKeyboard(.interactively)
        }.padding(.horizontal, 17).background(Night()).onAppear { focused = true }
            .task(id: "\(query)|\(revision)|\(planner.start?.point.latitude ?? 0)") { await search() }
    }
    @MainActor func search() async {
        results = []
        issue = nil
        searching = false
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let point = planner.start?.point ?? planner.end?.point
        guard !text.isEmpty || point != nil else { return }
        do {
            searching = true
            try await Task.sleep(nanoseconds: 420_000_000)
            let places: [MapPlace]
            if text.isEmpty, let point {
                places = try await planner.service.nearby(point, radius: 3500, english: en)
            } else {
                places = try await planner.service.search(text, near: point, english: en)
            }
            try Task.checkCancellation()
            results = places
            if places.isEmpty { issue = .noResults }
        } catch {
            guard !Task.isCancelled else { return }
            issue = error as? StreetError ?? .unavailable
        }
        searching = false
    }
}
