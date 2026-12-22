import AVFoundation
import Combine
import IFRydeMe
import IFScooterBros
import IFSnapmatic
import IFWhatUp
import IFYuanJiao
import SwiftUI

enum AppID: String, Codable, CaseIterable, Identifiable {
    case messages, garage, rides, phone, camera, wallet, fitness, gallery, snap, news, weather, scanner, settings,
        estate
    var id: String { rawValue }
    var image: String {
        switch self {
        case .messages, .garage, .rides, .wallet, .snap, .scanner: return "icon-" + rawValue + ".png"
        default: return rawValue + ".png"
        }
    }
    func name(_ en: Bool) -> String {
        switch self {
        case .messages: return en ? "WhatUp" : "聊么"
        case .garage: return en ? "Scooter Bros" : "飞车兄弟"
        case .rides: return en ? "RydeMe" : "坐我行"
        case .phone: return en ? "Contacts" : "联系人"
        case .camera: return en ? "Camera" : "相机"
        case .wallet: return en ? "BuckMe" : "元交"
        case .fitness: return en ? "Fitness" : "健身"
        case .gallery: return en ? "Gallery" : "相册"
        case .snap: return "Snapmatic"
        case .news: return en ? "News" : "新闻"
        case .weather: return en ? "Weather" : "天气"
        case .scanner: return en ? "WAiNK" : "AI爽窥"
        case .settings: return en ? "Settings" : "设置"
        case .estate: return en ? "Vice City Real Estate" : "罪城地产"
        }
    }
    var dark: Bool { [.scanner, .rides, .garage, .camera, .weather, .fitness].contains(self) }
}

enum Surface: Equatable {
    case home, lock, alerts, switcher
    case tool(AppID)
    var app: AppID? {
        if case let .tool(id) = self { return id }
        return nil
    }
}

struct Preferences: Codable {
    var english = false
    var owner = "Jason"
    var portrait = "portrait0"
    var paper = "wall00"
    var ringtone = 2
    var haptics = true
    var clock24 = false
    var locks = false
    var petals = true
    var dispatch = false
    var keyDemo = false
    var quickOpen = true
    var layout = 14
    var apps: [AppID] {
        if layout == 10 {
            return [.messages, .phone, .camera, .fitness, .gallery, .snap, .news, .weather, .scanner, .settings]
        }
        return Array(AppID.allCases.prefix(layout == 13 ? 13 : 14))
    }
}

struct Notice: Codable, Identifiable {
    var id: String
    var app: AppID
    var target: String?
    var title, englishTitle, body, englishBody: String
    var date: Date = Date()
    static func first() -> [Notice] {
        [
            Notice(
                id: "missed", app: .phone, target: "vince", title: "文森特", englishTitle: "Vince", body: "未接来电",
                englishBody: "Missed call", date: Date().addingTimeInterval(-245)),
            Notice(
                id: "news", app: .news, target: "lead", title: "突发新闻！", englishTitle: "Breaking News!",
                body: FruitNews.headline(false), englishBody: FruitNews.headline(true),
                date: Date().addingTimeInterval(-623)),
            Notice(
                id: "snap", app: .snap, target: "p01", title: "@mudclub", englishTitle: "@mudclub",
                body: "在红土坡赛道发布了新照片", englishBody: "Posted a new photo at the dirt track",
                date: Date().addingTimeInterval(-954)),
            Notice(
                id: "fitness", app: .fitness, title: "今日训练", englishTitle: "Daily workout", body: "力量和有氧训练已就绪",
                englishBody: "Strength and cardio are ready", date: Date().addingTimeInterval(-3000)),
        ]
    }
}

@MainActor final class Handset: ObservableObject {
    @Published var prefs: Preferences { didSet { save(prefs, "prefs") } }
    @Published private(set) var surface = Surface.home
    @Published var selection = AppID.messages
    @Published private(set) var recents: [AppID] = []
    @Published private(set) var alerts: [Notice] { didSet { save(alerts, "alerts") } }
    @Published private(set) var conversations = [ThreadSummary]()
    @Published var popup: String?
    @Published var customPaper: UIImage?
    private(set) var shots: [AppID: UIImage] = [:]
    private var routes = [AppID: String]()
    private(set) var scanPhoto: URL?
    private(set) var launch = UUID()
    var intent: String? { visibleApp.flatMap { routes[$0] } }
    // Keep transient navigation in place while a reminder panel or the switcher is shown.
    // Camera, video and real-time services must stop when they leave the screen.
    var visibleApp: AppID? {
        if let app = surface.app { return app }
        guard surface == .alerts || surface == .switcher,
            let id = openedFrom.app, recents.contains(id),
            [.settings, .phone, .wallet, .gallery, .fitness, .weather, .news, .estate].contains(id)
        else { return nil }
        return id
    }
    let chats = ChatService()
    let bank = BankService()
    let rides = RideService()
    let garage = GarageService()
    let snap = SocialService()
    private var subscription: AnyCancellable?
    private var sound: AVAudioPlayer?
    private var previousRide: String?
    private var previousVehicle: String?
    private var dismissTask: Task<Void, Never>?
    private var openedFrom: Surface = .home
    private static let paperURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[
        0
    ].appendingPathComponent("ifruit-wall.jpg")
    var en: Bool { prefs.english }
    func t(_ cn: String, _ english: String) -> String { en ? english : cn }

    init() {
        prefs = Self.restore("prefs") ?? Preferences()
        alerts = Self.restore("alerts") ?? Notice.first()
        if let wallpaper = UIImage(contentsOfFile: Self.paperURL.path) { customPaper = wallpaper }
        if prefs.locks { surface = .lock }
        save(alerts, "alerts")
        conversations = chats.threads(en: en)
        subscription = chats.changes.dropFirst().receive(on: RunLoop.main).sink { [weak self] in
            guard let self else { return }
            let before = self.conversations
            self.conversations = self.chats.threads(en: self.en)
            if let latest = self.conversations.first, latest.unread > 0,
                let old = before.first(where: { $0.id == latest.id }), latest.date > old.date
            {
                self.toast(latest.name + " · " + latest.excerpt)
                self.playTone()
            }
        }
        previousRide = rides.status
        previousVehicle = garage.pending
        chats.openContact = { [weak self] id in self?.open(.phone, target: id) }
    }
    private static func restore<T: Decodable>(_ name: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: "ifruit.system." + name) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    private func save<T: Encodable>(_ value: T, _ name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: "ifruit.system." + name)
    }
    func setLanguage(_ en: Bool) {
        prefs.english = en
        chats.language(en)
        snap.language(en)
        bank.language(en)
        garage.language(en)
        rides.language(en)
        conversations = chats.threads(en: en)
    }
    var notices: [Notice] {
        let unread = conversations.filter { $0.unread > 0 }.map { thread in
            Notice(
                id: "chat-" + thread.id, app: .messages, target: thread.id, title: thread.name,
                englishTitle: thread.name,
                body: "\(thread.unread) 条新消息",
                englishBody: "\(thread.unread) new message" + (thread.unread == 1 ? "" : "s"), date: thread.date)
        }
        return (alerts + unread).sorted { $0.date > $1.date }
    }
    func clear(_ notice: Notice? = nil) {
        if let notice {
            if notice.app == .messages {
                chats.markRead(notice.target)
            } else {
                alerts.removeAll { $0.id == notice.id }
            }
        } else {
            chats.markRead()
            alerts.removeAll()
        }
        conversations = chats.threads(en: en)
    }
    func post(_ notice: Notice) {
        alerts.removeAll { $0.id == notice.id }
        alerts.insert(notice, at: 0)
        if surface.app != notice.app {
            toast(en ? notice.englishBody : notice.body)
            playTone()
        }
    }
    func toast(_ message: String) {
        dismissTask?.cancel()
        withAnimation { popup = message }
        dismissTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 2_350_000_000) } catch { return }
            withAnimation { self?.popup = nil }
        }
    }
    func buzz() { if prefs.haptics { UISelectionFeedbackGenerator().selectionChanged() } }
    func playTone() {
        sound?.stop()
        guard prefs.ringtone != 0,
            let url = Bundle.main.url(forResource: "bell\(prefs.ringtone)", withExtension: "wav")
        else { return }
        sound = try? AVAudioPlayer(contentsOf: url)
        sound?.volume = 0.5
        sound?.play()
    }
    func tick() {
        if surface.app != .rides { rides.refresh() }
        if surface.app != .garage { garage.refresh() }
        let current = rides.status
        if current != previousRide, surface.app != .rides, previousRide != nil {
            if current == "waiting" || current == nil {
                post(
                    Notice(
                        id: "ride", app: .rides, title: "坐我行", englishTitle: "RydeMe",
                        body: current == nil ? "本次行程已结束" : "司机已到达上车点",
                        englishBody: current == nil ? "Trip ended" : "Your driver has arrived"))
            }
        }
        if let car = previousVehicle, garage.pending == nil, surface.app != .garage {
            post(
                Notice(
                    id: "delivery", app: .garage, title: "飞车兄弟", englishTitle: "Scooter Bros",
                    body: "\(car) 服务已完成", englishBody: "\(car) service completed"))
        }
        previousRide = current
        previousVehicle = garage.pending
    }
    func setPaper(_ url: URL) {
        guard let photo = UIImage(contentsOfFile: url.path) else {
            toast(t("无法读取照片", "Can't read photo"))
            return
        }
        let scale = min(1, 2200 / max(1, photo.size.width, photo.size.height))
        let size = CGSize(width: max(1, photo.size.width * scale), height: max(1, photo.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let result = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            photo.draw(in: CGRect(origin: .zero, size: size))
        }
        do {
            guard let data = result.jpegData(compressionQuality: 0.93) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: Self.paperURL, options: .atomic)
            customPaper = result
            prefs.paper = "personal"
            home()
            toast(t("已设为壁纸", "Wallpaper applied"))
        } catch { toast(t("壁纸保存失败", "Unable to save wallpaper")) }
    }
    func open(_ id: AppID, target: String? = nil, photo: URL? = nil, resume: Bool = false) {
        if resume && visibleApp == id {
            move(.tool(id))
            return
        }
        if surface.app != nil { snapshot() }
        if !resume {
            routes[id] = target
            if id == .scanner { scanPhoto = photo }
            switch id {
            case .messages: chats.select(target)
            case .snap: snap.reset(post: target, photo: photo)
            case .garage: garage.reset()
            case .wallet: bank.reset()
            case .rides: rides.reset()
            default: break
            }
        }
        launch = UUID()
        if !resume { alerts.removeAll { $0.app == id && (target == nil || $0.target == target) } }
        recents.removeAll { $0 == id }
        recents.insert(id, at: 0)
        if recents.count > 8, let oldest = recents.last { forget(oldest) }
        selection = prefs.apps.contains(id) ? id : .messages
        move(.tool(id))
    }
    func forget(_ app: AppID) {
        recents.removeAll { $0 == app }
        shots[app] = nil
        routes[app] = nil
        if app == .scanner { scanPhoto = nil }
        if recents.isEmpty { home() }
    }
    private func snapshot() {
        guard let current = surface.app else { return }
        if current == .garage { previousVehicle = garage.pending }
        if current == .rides { previousRide = rides.status }
        guard current != .camera, current != .scanner,
            let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: {
                $0.activationState == .foregroundActive
            })?.keyWindow
        else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        shots[current] = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }
    func releaseShots() { shots.removeAll() }
    func home() {
        snapshot()
        if !prefs.apps.contains(selection) { selection = .messages }
        conversations = chats.threads(en: en)
        move(.home)
    }
    func lock() {
        snapshot()
        move(.lock)
    }
    func overview() { overlay(.switcher) }
    func notifications() { overlay(.alerts) }
    private func overlay(_ next: Surface) {
        openedFrom = surface
        snapshot()
        move(next)
    }
    func dismissOverlay() {
        if let app = openedFrom.app, recents.contains(app) {
            open(app, resume: true)
        } else {
            move(openedFrom == .lock ? .lock : .home)
        }
    }
    func background() {
        sound?.stop()
        if prefs.locks && surface != .lock { lock() }
    }
    private func move(_ next: Surface) {
        guard next != surface else { return }
        dismissTask?.cancel()
        popup = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        buzz()
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeInOut(duration: 0.21)) { surface = next }
    }
}
