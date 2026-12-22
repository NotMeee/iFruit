import SwiftUI

enum Page: Hashable {
    case menu, settings, edit, map, choose, liveMap, history, balance
    case receipt(UUID)
}

@MainActor final class RideStore: ObservableObject {
    @Published private(set) var account = Account()
    @Published var path = [Page]()
    @Published var issue: String?
    @Published var banner: String?
    @Published var intro = true
    @Published private(set) var now = Date()
    private var dismissAt = Date.distantPast
    private var failed = false
    private let file: URL
    private let applePlanner: StreetPlanner
    private let cityPlanner: StreetPlanner
    var planner: StreetPlanner { onlineMap == .city ? cityPlanner : applePlanner }
    var onlineMap: MapMode {
        if let ride = active, ride.plan.isStreet { return ride.plan.city == true ? .city : .apple }
        return settings.maps.onlineMap
    }
    var settings: Preferences { account.settings }
    var en: Bool { settings.english }
    var usesStreets: Bool { active?.plan.isStreet ?? settings.maps.online }
    var plan: Plan { active?.plan ?? (usesStreets ? planner.offer?.plan(settings.maps) : nil) ?? account.plan }
    var active: Ride? { account.active }
    func length(_ m: Int) -> String { distance(m, metric: settings.metric, en: en) }

    init() {
        let fm = FileManager.default
        var name = "Trips"
        var fixture: StreetService?
        #if DEBUG
            if let value = ProcessInfo.processInfo.environment["RYDE_TEST"], let key = UUID(uuidString: value) {
                name = key.uuidString
                if let mode = ProcessInfo.processInfo.environment["RYDE_FIXTURE"] {
                    fixture = FixtureMap(mode: mode)
                }
            }
        #endif
        applePlanner = StreetPlanner(service: fixture ?? AppleServices())
        cityPlanner = StreetPlanner(service: fixture ?? CityServices())
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(
            name, isDirectory: true)
        file = dir.appendingPathComponent("trips.json")
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            if fm.fileExists(atPath: file.path) {
                let data = try Data(contentsOf: file)
                do { account = try JSONDecoder().decode(Account.self, from: data) } catch {
                    try data.write(
                        to: dir.appendingPathComponent("recovery-\(UUID().uuidString).json"), options: .atomic)
                    issue = "已保留损坏的数据副本，暂时载入示例行程。"
                }
            } else {
                account.settings.metric = true
                #if DEBUG
                    if ProcessInfo.processInfo.environment["RYDE_LEGACY"] == "1" {
                        account.settings.maps.mode = .offline
                        account.settings.metric = false
                    }
                #endif
                try persist(account)
            }
            refresh()
        } catch { issue = RideError.storage.label(en) }
    }

    private func persist(_ value: Account) throws {
        try JSONEncoder().encode(value).write(
            to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func push(_ page: Page) {
        guard path.last != page else { return }
        if planner.task == .matching { planner.cancel() }
        if usesStreets && active == nil
            && (page == .map || ((page == .choose || page == .edit) && planner.offer == nil))
        {
            home()
            if planner.start == nil { planner.editing = .origin } else { planner.editing = .destination }
            planner.searchEnd = planner.editing
            return
        }
        if active != nil && [.edit, .settings, .map, .choose].contains(page) {
            issue = RideError.active.label(en)
            return
        }
        path.append(page)
    }
    func back() { if !path.isEmpty { path.removeLast() } }
    func home() { path.removeAll() }
    func notify(_ note: String, success: Bool = true) {
        if settings.haptics {
            UINotificationFeedbackGenerator().notificationOccurred(success ? .success : .warning)
        }
        dismissAt = Date().addingTimeInterval(2.45)
        withAnimation(.easeOut(duration: 0.18)) { banner = note }
    }

    @discardableResult func commit(_ op: (inout Account) throws -> Void) -> Bool {
        do {
            var update = account
            try op(&update)
            guard update != account else { return true }
            try persist(update)
            account = update
            failed = false
            return true
        } catch let error as RideError { issue = error.label(en) } catch {
            failed = true
            issue = RideError.storage.label(en)
        }
        return false
    }

    func refresh(_ date: Date = Date(), retry: Bool = true) {
        if banner != nil && date >= dismissAt { withAnimation(.easeOut(duration: 0.18)) { banner = nil } }
        guard let ride = active, retry || !failed else { return }
        let before = ride.phase(at: now)
        if date >= ride.end {
            if commit({ try $0.advance(to: date) }) { showReceipt(ride.id) }
        } else if before == .approaching && ride.phase(at: date) == .waiting {
            notify(en ? "Your driver has arrived" : "司机已到达上车点")
        }
        now = date
    }

    func book() {
        if usesStreets {
            planner.dispatch(self)
            return
        }
        now = Date()
        guard commit({ try $0.book(at: now) }) else { return }
        home()
        notify(en ? "Your driver is on the way" : "司机正在赶来")
    }
    func clearPlans() {
        applePlanner.clear()
        cityPlanner.clear()
    }
    func switchMap(_ mode: MapMode) {
        guard active == nil, mode != settings.maps.mode, planner.task != .matching else { return }
        let previous = settings.maps
        guard commit({ $0.settings.maps.mode = mode }) else { return }
        changedMapOptions(previous)
        home()
        if !intro && mode != .offline { planner.begin(settings) }
    }
    func changedMapOptions(_ old: MapOptions) {
        let options = settings.maps
        guard options.online && old.online && old.useLocation == options.useLocation else {
            clearPlans()
            return
        }
        let hidden = onlineMap == .city ? applePlanner : cityPlanner
        hidden.suspend()
        if old.byDistance != options.byDistance || old.flag != options.flag || old.perKM != options.perKM
            || old.standard != options.standard || old.premium != options.premium
            || old.minRadius != options.minRadius || old.maxRadius != options.maxRadius
            || old.nearbyCount != options.nearbyCount { hidden.clear() }
        planner.updateOptions(old, settings)
    }
    func beginRide(_ offer: StreetOffer, approach: RoadPath, departure: String) {
        now = Date()
        guard commit({ try $0.bookStreet(offer, approach: approach, departure: departure, at: now) }) else {
            return
        }
        clearPlans()
        home()
        notify(en ? "Your driver is on the way" : "司机正在赶来")
    }
    func repeatRide(_ plan: Plan) {
        guard active == nil else { return }
        if plan.isStreet {
            guard plan.placesHidden != true else { return }
            let provider: MapMode = plan.city == true ? .city : .apple
            guard settings.maps.mode == provider else {
                issue = en ? "Select \(provider.title(true)) in settings before searching for this place."
                    : "请先在数据设置中选择\(provider.title(false))，再搜索该地点。"
                return
            }
            clearPlans()
            planner.chooseTier(plan.tier)
            planner.suggestedSearch = plan.to.customName
            planner.searchEnd = .destination
            home()
        } else if commit({
            try $0.setPlan(plan)
            $0.settings.maps.mode = .offline
        }) {
            clearPlans()
            home()
        }
    }
    func board(_ id: UUID) {
        let date = Date()
        refresh(date)
        guard active?.id == id, commit({ try $0.board(id, at: date) }) else { return }
        home()
        notify(en ? "On the way to \(plan.to.name(en))" : "已上车，正在前往\(plan.to.name(en))")
    }
    func finish(_ id: UUID, _ reason: Finish, confirmedAt: Date? = nil) {
        let date = Date()
        refresh(date)
        guard active?.id == id, commit({ try $0.finish(id, as: reason, at: date, confirmedAt: confirmedAt) })
        else {
            return
        }
        showReceipt(id)
    }
    private func showReceipt(_ id: UUID) {
        issue = nil
        path = [.receipt(id)]
        if let record = account.records.first { notify(record.result.label(en), success: record.result.billed) }
    }
}

@MainActor public final class RideService {
    fileprivate let store = RideStore()
    public init() {}
    public func reset() { store.home() }
    public func language(_ en: Bool) {
        if store.en != en { store.commit { $0.settings.english = en } }
    }
    public var status: String? {
        guard let trip = store.active else { return nil }
        return trip.phase(at: Date()).rawValue
    }
    public func refresh() { if store.active != nil || store.banner != nil { store.refresh(retry: false) } }
}

@MainActor public struct RideScreen: View {
    @ObservedObject private var store: RideStore
    public init(_ service: RideService) { store = service.store }
    @Environment(\.scenePhase) private var scene
    private let clock = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()
    public var body: some View {
        Group {
            ZStack {
                NavigationStack(path: $store.path) {
                    TripHome().toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: Page.self) { page in
                            screen(page).toolbar(.hidden, for: .navigationBar)
                        }
                }.tint(.flamingo)
                if let msg = store.banner {
                    VStack {
                        HStack(spacing: 11) {
                            Image("RydeMeBadge").resizable().frame(width: 39, height: 39).clipShape(Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(store.en ? "RydeMe" : "坐我行").font(.headline)
                                Text(msg).font(.subheadline).lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }.padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
                            .background(Color.ink.opacity(0.92), in: RoundedRectangle(cornerRadius: 22)).shadow(
                                radius: 15, y: 4)
                        Spacer()
                    }.padding(.horizontal, 12).padding(.top, 4).transition(
                        .scale(scale: 0.96, anchor: .top).combined(with: .opacity)
                    )
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
                if store.intro { CitySplash().transition(.opacity) }
            }.environmentObject(store).preferredColorScheme(.dark)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .task {
                    try? await Task.sleep(nanoseconds: 630_000_000)
                    withAnimation(.easeOut(duration: 0.2)) { store.intro = false }
                }
                .onReceive(clock) {
                    if scene == .active && (store.active != nil || store.banner != nil) {
                        store.refresh($0, retry: false)
                    }
                }
                .onChange(of: scene) { phase in
                    guard phase == .active else { return }
                    store.refresh()
                    if store.path.isEmpty, store.usesStreets, store.active == nil, store.settings.maps.useLocation,
                        store.planner.searchEnd == nil, store.planner.start == nil,
                        store.planner.error == .denied || store.planner.error == .imprecise
                    {
                        store.planner.locate(store.settings)
                    }
                }
                .alert(
                    store.en ? "RydeMe" : "坐我行",
                    isPresented: Binding(get: { store.issue != nil }, set: { if !$0 { store.issue = nil } })
                ) {
                    Button(store.en ? "OK" : "好", role: .cancel) {}
                } message: {
                    Text(store.issue ?? "")
                }
        }
    }
    @ViewBuilder func screen(_ page: Page) -> some View {
        switch page {
        case .choose: TierView()
        case .menu: RideMenu()
        case .map: RoutePicker(plan: store.plan)
        case .liveMap: PickupMap()
        case .edit: PlanEditor(plan: store.plan, promo: store.settings.discount)
        case .settings: SettingsView(prefs: store.settings)
        case .balance: BalanceView(amount: store.settings.balance)
        case .history: HistoryView()
        case .receipt(let id): ReceiptView(id: id)
        }
    }
}
