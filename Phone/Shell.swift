import IFPulse
import IFRydeMe
import IFScooterBros
import IFSnapmatic
import IFWhatUp
import IFYuanJiao
import SwiftUI

@main struct FruitPhone: App {
    @StateObject private var device = Handset()
    var body: some Scene {
        WindowGroup {
            Shell().environmentObject(device)
                .environment(\.locale, Locale(identifier: device.en ? "en_US" : "zh_Hans_CN"))
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }
}

struct Shell: View {
    @EnvironmentObject private var device: Handset
    @Environment(\.scenePhase) private var phase
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some View {
        ZStack {
            Wallpaper().ignoresSafeArea()
            if let id = device.visibleApp {
                VStack(spacing: 0) {
                    content(id).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                    DeviceBar()
                }.background(Color(uiColor: .systemBackground).ignoresSafeArea())
                    .environment(\.colorScheme, id.dark ? .dark : .light)
                    .opacity(device.surface.app == nil ? 0 : 1)
                    .allowsHitTesting(device.surface.app != nil)
                    .accessibilityHidden(device.surface.app == nil)
                    .id(device.launch).transition(.opacity.combined(with: .scale(scale: 0.925)))
            }
            switch device.surface {
            case .home: Desktop().transition(.opacity.combined(with: .scale(scale: 0.96)))
            case .lock: LockScreen().transition(.move(edge: .top).combined(with: .opacity))
            case .alerts: Reminders().transition(.move(edge: .top).combined(with: .opacity))
            case .switcher: Switcher().transition(.opacity.combined(with: .scale(scale: 0.9)))
            case .tool: EmptyView()
            }
        }
        .statusBarHidden(device.surface.app == nil)
        .preferredColorScheme(device.surface.app.map { $0.dark ? .dark : .light } ?? .dark)
        .overlay(alignment: .top) {
            if let note = device.popup {
                Text(note).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(2)
                    .padding(.horizontal, 17).padding(.vertical, 12).background(
                        .black.opacity(0.83), in: Capsule()
                    )
                    .padding(12).transition(.move(edge: .top).combined(with: .opacity)).allowsHitTesting(false)
            }
        }
        .onChange(of: phase) { phase in
            if phase == .active {
                device.chats.refresh()
                device.tick()
            }
            if phase == .background { device.background() }
        }
        .onReceive(clock) { _ in if phase == .active { device.tick() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) {
            _ in device.releaseShots()
        }
    }
    @ViewBuilder private func content(_ app: AppID) -> some View {
        switch app {
        case .messages: MessageScreen(device.chats)
        case .garage: GarageScreen(device.garage)
        case .rides: RideScreen(device.rides)
        case .phone:
            FruitCalls(
                en: device.en, initial: device.intent,
                people: device.conversations.compactMap { thread in
                    thread.group ? nil : FruitPerson(id: thread.id, name: thread.name, avatar: thread.avatar)
                }
            ) { person in device.open(.messages, target: person) }
        case .camera: FruitCamera(en: device.en) { device.open(.gallery) }
        case .wallet: BankScreen(device.bank)
        case .fitness: FruitFitness(en: device.en, owner: device.prefs.owner)
        case .gallery:
            FruitGallery(
                en: device.en, camera: { device.open(.camera) }, post: { device.open(.snap, photo: $0) },
                scan: { device.open(.scanner, photo: $0) }, wallpaper: device.setPaper)
        case .snap: SocialScreen(device.snap)
        case .news: FruitNews(en: device.en, article: device.intent)
        case .weather: FruitWeather(en: device.en)
        case .scanner: ScannerScreen(photo: device.scanPhoto)
        case .settings: SystemSettings()
        case .estate: EstateMarket()
        }
    }
}

private struct DeviceBar: View {
    @EnvironmentObject private var device: Handset
    var body: some View {
        HStack(spacing: 0) {
            Button(action: device.overview) {
                Image(systemName: "rectangle.on.rectangle").frame(width: 74, height: 39).contentShape(Rectangle())
            }.accessibilityIdentifier("system.recent").accessibilityLabel(device.t("最近使用", "Recent apps"))
            Button(action: device.home) {
                Image(systemName: "house.fill").frame(maxWidth: .infinity, minHeight: 39).contentShape(Rectangle())
            }.accessibilityIdentifier("system.home").accessibilityLabel(device.t("返回桌面", "Home"))
            Button(action: device.notifications) {
                Image(systemName: "bell").overlay(alignment: .topTrailing) {
                    if !device.notices.isEmpty { Dot(side: 7).offset(x: 2, y: -2) }
                }.frame(width: 74, height: 39).contentShape(Rectangle())
            }.accessibilityIdentifier("system.alerts").accessibilityLabel(device.t("提醒事项", "Reminders"))
        }
        .font(.system(size: 16, weight: .medium)).buttonStyle(.plain).foregroundStyle(Color.primary.opacity(0.77))
        .background(.regularMaterial).overlay(alignment: .top) { Divider() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20).onEnded { drag in
                if drag.translation.height < -30 {
                    device.home()
                } else if abs(drag.translation.width) > 50 {
                    device.overview()
                }
            })
    }
}

struct Wallpaper: View {
    @EnvironmentObject private var device: Handset
    var body: some View {
        GeometryReader { geo in
            let photo = device.prefs.paper == "personal"
            let asset = photo ? device.customPaper : UIImage(named: device.prefs.paper + ".jpg")
            Image(uiImage: asset ?? UIImage(named: "wall00.jpg") ?? UIImage())
                .resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
                .overlay(.black.opacity(device.prefs.paper.hasPrefix("wall") ? 0.045 : 0.26))
        }.background(Color(red: 0.05, green: 0.25, blue: 0.31))
    }
}

struct FlowerIcon: View {
    var body: some View {
        GeometryReader { p in
            ZStack {
                Circle().fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.02, green: 0.67, blue: 0.74), Color(red: 0.29, green: 0.4, blue: 0.72),
                            Color(red: 0.91, green: 0.16, blue: 0.64),
                        ], startPoint: .topLeading, endPoint: .bottomTrailing))
                ForEach(0..<6, id: \.self) { i in
                    Ellipse().fill(.white.opacity(0.9)).frame(
                        width: p.size.width * 0.104, height: p.size.width * 0.34
                    )
                    .offset(y: -p.size.width * 0.267).rotationEffect(.degrees(Double(i) * 60))
                }
            }
        }.aspectRatio(1, contentMode: .fit)
    }
}

struct Dot: View {
    let side: CGFloat
    var body: some View {
        Circle().fill(Color(red: 0.96, green: 0.08, blue: 0.2)).overlay(
            Circle().stroke(.white.opacity(0.22), lineWidth: 0.65)
        )
        .frame(width: side, height: side).shadow(color: .black.opacity(0.14), radius: 1, y: 1)
    }
}

struct AppIcon: View {
    @EnvironmentObject private var device: Handset
    let app: AppID
    let side: CGFloat
    var body: some View {
        Group {
            if app == .scanner && device.prefs.petals {
                FlowerIcon()
            } else {
                Image(uiImage: UIImage(named: app.image) ?? UIImage()).resizable().scaledToFill()
            }
        }.frame(width: side, height: side).clipShape(Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.8))
            .shadow(color: .black.opacity(0.21), radius: side * 0.055, y: side * 0.036)
    }
}

private struct HomeIcon: View {
    @EnvironmentObject private var device: Handset
    let app: AppID
    let side: CGFloat
    let hasNotice: Bool
    @GestureState private var down = false
    var selected: Bool { device.selection == app }
    func select() {
        if device.prefs.quickOpen || selected {
            device.open(app)
        } else {
            device.selection = app
            device.buzz()
        }
    }
    var body: some View {
        AppIcon(app: app, side: side)
            .overlay {
                if selected || down {
                    Circle().stroke(.white, lineWidth: 1.6).padding(-2).shadow(
                        color: .black.opacity(0.28), radius: 2)
                }
            }.overlay(alignment: .topLeading) {
                if hasNotice { Dot(side: side * 0.23).offset(x: side * 0.01, y: side * 0.01) }
            }
            .scaleEffect(down ? 0.93 : selected ? 1.025 : 1)
            .animation(.easeOut(duration: 0.12), value: down)
            .frame(width: side * 1.27, height: side * 1.27).contentShape(Circle())
            .gesture(
                LongPressGesture(minimumDuration: 0.36).onEnded { _ in
                    device.selection = app
                    device.buzz()
                }
                .exclusively(before: TapGesture().onEnded { select() })
            )
            .simultaneousGesture(DragGesture(minimumDistance: 0).updating($down) { _, value, _ in value = true })
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel(app.name(device.en)).accessibilityValue(
                hasNotice ? device.t("有新提醒", "New alert") : ""
            )
            .accessibilityIdentifier("app." + app.rawValue).accessibilityAction { select() }
    }
}

struct Desktop: View {
    @EnvironmentObject private var device: Handset
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let scale = min(w, h * 0.59)
            let side = scale * 0.15
            let step = w * 0.205
            let vStep = min(h * 0.118, scale * 0.218)
            let notices = device.notices
            ZStack {
                HStack {
                    TimelineView(.periodic(from: Date(), by: 1)) { clock in
                        Text(device.time(clock.date)).monospacedDigit()
                    }
                    Spacer()
                    Button {
                        device.open(.weather)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: FruitClimate.symbol).symbolRenderingMode(.multicolor).font(
                                .system(size: w * 0.049))
                            Text("\(device.temperature)°").monospacedDigit()
                        }.frame(minHeight: 44)
                    }.accessibilityIdentifier("openWeather")
                }.font(.system(size: w * 0.067, weight: .regular)).shadow(
                    color: .black.opacity(0.54), radius: 2, y: 1
                )
                .frame(width: w * 0.916).position(x: w / 2, y: h * 0.049)
                Button(action: device.notifications) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: w * 0.032) {
                            FlowerIcon().frame(width: w * 0.072, height: w * 0.072)
                            Text(device.t("提醒事项", "Reminders")).font(.system(size: w * 0.068, weight: .bold))
                        }
                        Text(device.noticeCount).font(.system(size: w * 0.048, weight: .regular)).foregroundStyle(
                            .white.opacity(0.92))
                    }.padding(.horizontal, w * 0.041).frame(
                        width: w * 0.88, height: min(h * 0.151, w * 0.259), alignment: .leading
                    )
                    .background(
                        Color(red: 0.024, green: 0.048, blue: 0.122).opacity(0.69),
                        in: RoundedRectangle(cornerRadius: w * 0.048, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.048, style: .continuous).strokeBorder(
                            .white.opacity(0.10), lineWidth: 0.6))
                }.accessibilityIdentifier("reminderCard").position(x: w / 2, y: h * 0.181)
                ForEach(Array(device.prefs.apps.enumerated()), id: \.element) { item in
                    let index = item.offset
                    let id = item.element
                    HomeIcon(app: id, side: side, hasNotice: notices.contains { $0.app == id })
                        .position(
                            x: w / 2 + (CGFloat(index % 4) - 1.5) * step, y: h * 0.355 + CGFloat(index / 4) * vStep
                        )
                }
                Button {
                    device.open(device.selection)
                } label: {
                    Text(device.selection.name(device.en)).lineLimit(1).minimumScaleFactor(0.75)
                        .font(.system(size: w * 0.049, weight: .regular)).padding(.horizontal, 18).frame(
                            height: w * 0.113
                        )
                        .background(Color.black.opacity(0.57), in: Capsule())
                }.accessibilityIdentifier("selectedApp").frame(maxWidth: w * 0.7).position(x: w / 2, y: h * 0.868)
                HStack {
                    utility(
                        "rectangle.on.rectangle", name: device.t("最近使用", "Recent apps"), id: "recent",
                        action: device.overview)
                    Spacer()
                    utility("lock.fill", name: device.t("锁屏", "Lock"), id: "lock", action: device.lock)
                }.frame(width: w * 0.9).position(x: w / 2, y: h - 29)
            }.buttonStyle(.plain).foregroundStyle(.white)
                .frame(width: w, height: h).contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 35).onEnded { g in
                        if g.translation.height > 65 { device.notifications() }
                        if g.translation.height < -65 { device.overview() }
                    })
        }
    }
    private func utility(_ symbol: String, name: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).shadow(
                color: .black.opacity(0.42), radius: 2
            )
            .foregroundStyle(.white.opacity(0.86)).frame(width: 46, height: 46).contentShape(Circle())
        }.accessibilityLabel(name).accessibilityIdentifier("desktop." + id)
    }
}

extension Handset {
    var temperature: Int {
        let f = FruitClimate.temperature
        return FruitClimate.celsius ? Int((Double(f - 32) / 1.8).rounded()) : f
    }
    var noticeCount: String {
        let n = notices.count
        return n == 0 ? t("暂无通知", "No Notifications") : t("\(n) 条通知", "\(n) Notification" + (n == 1 ? "" : "s"))
    }
    func time(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        if prefs.clock24 { return String(format: "%02d:%02d", hour, minute) }
        return String(format: "%d:%02d", hour % 12 == 0 ? 12 : hour % 12, minute) + (hour >= 12 ? " pm" : " am")
    }
}
