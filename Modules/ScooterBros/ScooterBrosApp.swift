import ImageIO
import SwiftUI

enum Page: Hashable {
    case service(UUID)
    case profile(UUID)
    case destination(UUID)
    case checkout(UUID, Service)
    case receipt(UUID)
    case edit(UUID)
    case add(Int?)
    case rename(UUID)
    case records(UUID)
    case membership, history, settings, account
}

struct PhotoChange {
    var data: Data?
    var remove = false
}

@MainActor final class GarageStore: ObservableObject {
    @Published private(set) var garage = Garage.sample()
    @Published var path = [Page]()
    @Published var problem: String?
    @Published var message: String?
    private var messageUntil = Date.distantPast
    private let root: URL
    private var document: URL { root.appendingPathComponent("garage.json") }
    private var images: URL { root.appendingPathComponent("Photos", isDirectory: true) }
    private var lastWriteFailed = false
    var settings: Preferences { garage.preferences }
    var en: Bool { settings.english }
    var active: Ticket? { garage.current }

    init() {
        var folder = "Garage"
        #if DEBUG
            if let key = ProcessInfo.processInfo.environment["SB_TEST"], let id = UUID(uuidString: key) {
                folder = id.uuidString
            }
        #endif
        root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(folder, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: document.path) {
                let saved = try Data(contentsOf: document)
                do { garage = try JSONDecoder().decode(Garage.self, from: saved) } catch {
                    try saved.write(
                        to: root.appendingPathComponent("recovery-\(UUID().uuidString).json"), options: .atomic)
                    problem = "原车库数据异常，已保留副本，暂时载入示例车库。"
                }
            } else {
                try persist(garage)
            }
            refresh()
        } catch { problem = GarageError.storage.message(en) }
    }

    func push(_ page: Page) { path.append(page) }
    func back() { if !path.isEmpty { path.removeLast() } }
    func home() { path.removeAll() }
    func accessibleEditor(_ page: Page) {
        if active != nil { problem = GarageError.busy.message(en) } else { push(page) }
    }
    func notify(_ text: String, success: Bool = true) {
        if settings.haptics { UINotificationFeedbackGenerator().notificationOccurred(success ? .success : .warning) }
        messageUntil = Date().addingTimeInterval(2.6)
        withAnimation(.easeInOut(duration: 0.2)) { message = text }
    }

    private func persist(_ value: Garage) throws {
        try JSONEncoder().encode(value).write(
            to: document, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    @discardableResult func change(_ apply: (inout Garage) throws -> Void) -> Bool {
        do {
            var updated = garage
            try apply(&updated)
            guard updated != garage else { return true }
            try persist(updated)
            let old = photoFiles(garage)
            garage = updated
            for name in old.subtracting(photoFiles(updated)) {
                try? FileManager.default.removeItem(at: images.appendingPathComponent(name))
            }
            lastWriteFailed = false
            return true
        } catch let reason as GarageError { problem = reason.message(en) } catch {
            lastWriteFailed = true
            problem = GarageError.storage.message(en)
        }
        return false
    }

    func refresh(_ now: Date = Date(), retry: Bool = true) {
        if message != nil && now >= messageUntil { withAnimation { message = nil } }
        if lastWriteFailed && !retry { return }
        if (active?.end ?? .distantFuture) <= now || !Calendar.current.isDate(now, inSameDayAs: settings.day) {
            var done: Ticket?
            guard change({ done = try $0.advance(to: now) }), let ticket = done, let car = ticket.vehicle else {
                return
            }
            let notice: String
            switch ticket.bill.service {
            case .fuel: notice = car.electric ? (en ? "charged" : "已充满电") : (en ? "refueled" : "已加满油")
            case .repair: notice = en ? "repaired" : "已修复"
            default: notice = en ? "delivered" : "已送达"
            }
            notify("\(car.title) \(notice)")
        }
    }

    private func photoFiles(_ value: Garage) -> Set<String> {
        Set(value.cars.compactMap(\.photo) + value.preferences.drivers.compactMap(\.photo))
    }

    func photo(_ name: String?) -> UIImage? {
        guard let name else { return nil }
        return UIImage(contentsOfFile: images.appendingPathComponent(name).path)
    }

    func saveWithPhotos(_ changes: [PhotoChange], _ edit: (inout Garage, [String?]) throws -> Void) -> Bool {
        var created: [String?] = []
        let result = change { value in
            for item in changes {
                guard let bytes = item.data else {
                    created.append(nil)
                    continue
                }
                let file = UUID().uuidString + ".jpg"
                try bytes.write(to: images.appendingPathComponent(file), options: .atomic)
                created.append(file)
            }
            try edit(&value, created)
        }
        if !result {
            for file in created.compactMap({ $0 }) {
                try? FileManager.default.removeItem(at: images.appendingPathComponent(file))
            }
        }
        return result
    }
}

func photoJPEG(_ source: Data, maxSide: Int) -> Data? {
    guard let input = CGImageSourceCreateWithData(source as CFData, nil) else { return nil }
    let options: [CFString: Any] = [
        kCGImageSourceThumbnailMaxPixelSize: maxSide,
        kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
    ]
    guard let bitmap = CGImageSourceCreateThumbnailAtIndex(input, 0, options as CFDictionary) else { return nil }
    return UIImage(cgImage: bitmap).jpegData(compressionQuality: 0.88)
}

@MainActor public final class GarageService {
    fileprivate let store = GarageStore()
    public init() {}
    public func reset() { store.home() }
    public func language(_ en: Bool) {
        if store.en != en { store.change { $0.preferences.english = en } }
    }
    public var pending: String? { store.active?.vehicle?.title }
    public func refresh() { store.refresh(retry: false) }
}

@MainActor public struct GarageScreen: View {
    @ObservedObject private var store: GarageStore
    public init(_ service: GarageService) { store = service.store }
    @Environment(\.scenePhase) private var scenePhase
    private let clock = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()
    public var body: some View {
        Group {
            NavigationStack(path: $store.path) {
                GarageHome()
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Page.self) { page in
                        screen(page).toolbar(.hidden, for: .navigationBar)
                    }
            }
            .overlay(alignment: .top) {
                if let text = store.message {
                    HStack(spacing: 10) {
                        Image("ScooterBrosBadge").resizable().frame(width: 36, height: 36).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.en ? "Scooter Bros" : "飞车兄弟").font(.subheadline.bold()).foregroundStyle(
                                Color.mintInk)
                            Text(text).font(.subheadline).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }.padding(12).background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 17))
                        .shadow(color: .black.opacity(0.6), radius: 15, y: 5).padding(.horizontal, 16).padding(
                            .top, 3
                        )
                        .transition(.move(edge: .top).combined(with: .opacity)).allowsHitTesting(false)
                }
            }
            .alert(
                store.en ? "Scooter Bros" : "飞车兄弟",
                isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })
            ) {
                Button(store.en ? "OK" : "知道了", role: .cancel) { store.problem = nil }
            } message: {
                Text(store.problem ?? "")
            }
            .onReceive(clock) { now in if scenePhase == .active { store.refresh(now, retry: false) } }
            .onChange(of: scenePhase) { if $0 == .active { store.refresh() } }
            .environmentObject(store).tint(.mintInk).preferredColorScheme(.dark)
        }
    }

    @ViewBuilder func screen(_ page: Page) -> some View {
        switch page {
        case .service(let id): ServiceView(id: id)
        case .profile(let id): ProfileView(id: id)
        case .destination(let id): DestinationView(id: id)
        case .checkout(let id, let service): CheckoutView(id: id, service: service)
        case .receipt(let id): ReceiptView(id: id)
        case .rename(let id): RenameView(id: id, original: store.garage.vehicle(id)?.nickname ?? "")
        case .membership: PremiumView()
        case .history: HistoryView()
        case .records(let id): HistoryView(vehicleID: id)
        case .settings: PreferencesEditor(initial: store.settings)
        case .account: AccountView()
        case .edit(let id):
            if let car = store.garage.vehicle(id) { CarEditor(car: car, adding: false) } else { GoneView() }
        case .add(let slot):
            CarEditor(car: Vehicle(driver: slot ?? 0, parking: slot == nil ? .stored : .away), adding: true)
        }
    }
}
