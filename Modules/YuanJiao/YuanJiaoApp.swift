import SwiftUI

enum Route: Hashable {
    case checking, savings, milestones, benefits, payees, finder, atm
    case amount(Movement, String)
    case history(Account)
    case faq(Int)
}

enum Panel: Identifiable {
    case settings
    case entry(Account, Entry?)
    var id: String {
        switch self {
        case .settings: return "settings"
        case .entry(let account, let entry): return entry?.id.uuidString ?? account.rawValue
        }
    }
}

@MainActor final class Wallet: ObservableObject {
    @Published private(set) var book: Ledger
    @Published var path: [Route] = []
    @Published var panel: Panel?
    @Published var alert: String?
    private let url: URL
    private var loadFailed = false

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var fileName = "YuanJiao.json"
        #if DEBUG && targetEnvironment(simulator)
            // Separate on-disk ledgers keep UI tests independent, including across relaunches.
            if let value = ProcessInfo.processInfo.environment["TEST_LEDGER"], let id = UUID(uuidString: value) {
                fileName = id.uuidString + ".json"
            }
        #endif
        url = dir.appendingPathComponent(fileName)
        book = .sample(.gold)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: url.path) {
                let saved = try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: url))
                try saved.validate()
                book = saved
            } else {
                try commit(book)
            }
        } catch {
            loadFailed = true
            alert = "本机数据读取失败，请检查存储空间并重新打开。\n\(error.localizedDescription)"
        }
    }
    func commit(_ next: Ledger) throws {
        guard !loadFailed else { throw MoneyError(t("记录未能载入，原始数据仍保留。", "Cannot load ledger. Original data preserved.")) }
        try next.validate()
        try JSONEncoder().encode(next).write(
            to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        book = next
    }
    func push(_ route: Route) {
        if book.haptic { UISelectionFeedbackGenerator().selectionChanged() }
        path.append(route)
    }
    func back() { if !path.isEmpty { path.removeLast() } }
    func t(_ cn: String, _ en: String) -> String { book.t(cn, en) }
}

@MainActor public final class BankService {
    fileprivate let wallet = Wallet()
    public init() {}
    public var checking: Int { wallet.book.holder.checking }
    public var properties: Set<String> { wallet.book.properties }
    public func reset() { wallet.path.removeAll() }
    public func language(_ en: Bool) {
        guard wallet.book.english != en else { return }
        var next = wallet.book
        next.english = en
        do { try wallet.commit(next) } catch { wallet.alert = error.localizedDescription }
    }
    // The deed and payment share a single, validated atomic write.
    public func purchase(id: String, title: String, price: Int) throws {
        var next = wallet.book
        guard next.properties.insert(id).inserted else { throw MoneyError(next.t("已持有该房产", "Already owned")) }
        try next.move(.send, amount: price, title: "Vice City Real Estate", note: title)
        try wallet.commit(next)
    }
}

@MainActor public struct BankScreen: View {
    @ObservedObject private var wallet: Wallet
    public init(_ service: BankService) { wallet = service.wallet }
    public var body: some View {
        Group {
            NavigationStack(path: $wallet.path) {
                Home().toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Route.self) { route in
                        destination(route)
                            .toolbar(.hidden, for: .navigationBar)
                            .navigationBarBackButtonHidden()
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { drag in
                                    if drag.startLocation.x < 21, drag.translation.width > 85,
                                        abs(drag.translation.height) < drag.translation.width / 2
                                    {
                                        wallet.back()
                                    }
                                })
                    }
            }
            .sheet(item: $wallet.panel) { panel in
                switch panel {
                case .settings: SettingsView(draft: wallet.book)
                case .entry(let account, let record):
                    EntryEditor(book: wallet.book, account: account, original: record)
                }
            }
            .alert(
                wallet.t("元交", "BuckMe"),
                isPresented: Binding(get: { wallet.alert != nil }, set: { if !$0 { wallet.alert = nil } })
            ) {
                Button(wallet.t("知道了", "Got It"), role: .cancel) {}
            } message: {
                Text(wallet.alert ?? "")
            }
            .environmentObject(wallet)
            .environment(\.locale, Locale(identifier: wallet.book.english ? "en_US" : "zh_Hans_CN"))
            .tint(.grape).preferredColorScheme(.light)
        }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .checking: Checking()
        case .savings: Savings()
        case .milestones: Milestones()
        case .benefits: Benefits()
        case .payees: Payees()
        case .amount(let kind, let payee): AmountPage(kind: kind, person: payee)
        case .history(let account): History(account: account)
        case .finder: Finder()
        case .atm: Terminal()
        case .faq(let index): FAQ(index: index)
        }
    }
}
