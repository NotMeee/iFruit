import SwiftUI

enum Page: Hashable {
    case replies(String)
    case profile(String)
    case detail(String)
    case place(String)
    case following, viewed, settings, challenges, credits, edit
}

enum Panel: Identifiable {
    case options(Post)
    case viewer(Post)
    case compose(Prompt?)
    var id: String {
        switch self {
        case .options(let p): return "actions/" + p.id
        case .viewer(let p): return "viewer/" + p.id
        case .compose(let c): return "create/" + (c?.rawValue ?? "free")
        }
    }
}

@MainActor final class Timeline: ObservableObject {
    let library: Library
    let archive: Archive
    @Published private(set) var local: LocalState
    @Published var stack: [Page] = []
    @Published var tab = Stream.explore
    @Published var sheet: Panel?
    @Published var cover: Panel?
    var galleryPhoto: URL?
    private var afterOptions: Panel?
    @Published var error = false
    @Published var jump = 0
    // Session-only scroll bookmarks. A new home feed reads this before it first appears.
    var positions: [Stream: String] = [:]
    var en: Bool { local.english }
    var all: [Post] { local.photos + library.posts }
    func post(_ id: String) -> Post? { all.first { $0.id == id } }
    func author(_ handle: String) -> Author? {
        if handle == Library.local {
            return Author(handle: local.handle, avatar: "", verified: false, bio: local.bio, bioEN: local.bio)
        }
        return library.accounts.first { $0.handle == handle }
    }
    func followers(_ author: Author) -> Int {
        let interest = library.posts.filter { $0.author == author.handle }.map(\.likes).reduce(0, +)
        return interest * (author.verified ? 17 : 4) + 162 + (local.follows.contains(author.handle) ? 1 : 0)
    }
    init(library: Library, archive: Archive) throws {
        self.library = library
        self.archive = archive
        local = try archive.load(in: library)
        archive.prune(local)
    }
    @discardableResult func change(_ body: (inout LocalState) -> Void) -> Bool {
        var next = local
        body(&next)
        do {
            try archive.save(next)
            local = next
            return true
        } catch {
            self.error = true
            return false
        }
    }
    func visit(_ post: Post) {
        if local.recent.first != post.id { change { $0.visit(post.id) } }
    }
    func like(_ post: Post) {
        if change({
            $0.toggleLike(post.id)
            $0.visit(post.id)
        }) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
    func toggleFollow(_ handle: String) {
        guard handle != Library.local else { return }
        change { if !$0.follows.insert(handle).inserted { $0.follows.remove(handle) } }
    }
    func view(_ page: Page) {
        sheet = nil
        stack.append(page)
    }
    func select(_ stream: Stream) {
        stack.removeAll()
        if stream == tab { jump += 1 } else { tab = stream }
    }
    func setDestination(_ p: Post) {
        change { $0.destination = $0.destination == p.id ? nil : p.id }
    }
    func beginPhoto(_ prompt: Prompt? = nil) {
        if sheet != nil {
            afterOptions = .compose(prompt)
            sheet = nil
        } else {
            cover = .compose(prompt)
        }
    }
    func optionsDismissed() {
        if let afterOptions {
            self.afterOptions = nil
            cover = afterOptions
        }
    }
    func add(_ image: Data, text: String, place: String, prompt: Prompt?) throws {
        local = try archive.create(image, caption: text, place: place, challenge: prompt, in: local)
        positions[.home] = local.photos.first?.id
        cover = nil
        select(.home)
    }
    func erase(_ p: Post) {
        guard p.mine, change({ $0.remove(p.id) }) else { return }
        sheet = nil
        stack.removeAll()
        archive.prune(local)
    }
}

@MainActor public final class SocialService: ObservableObject {
    @Published fileprivate var session: Timeline?
    public init() { load() }
    public func language(_ en: Bool) {
        if session?.en != en { session?.change { $0.english = en } }
    }
    public func reset(post: String? = nil, photo: URL? = nil) {
        guard let session else { return }
        session.stack = []
        session.cover = nil
        session.sheet = nil
        session.galleryPhoto = photo
        session.select(.explore)
        if let post, session.post(post) != nil { session.stack = [.detail(post)] }
    }
    fileprivate func load() {
        do {
            var folder = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true
            ).appendingPathComponent("Snapmatic")
            #if DEBUG
                if let id = ProcessInfo.processInfo.environment["SNAP_TEST"], UUID(uuidString: id) != nil {
                    folder = folder.appendingPathComponent(id)
                }
            #endif
            let library = try Library.load(at: Bundle.main.bundleURL)
            session = try Timeline(library: library, archive: Archive(directory: folder))
        } catch { session = nil }
    }
}

@MainActor public struct SocialScreen: View {
    @ObservedObject private var service: SocialService
    public init(_ service: SocialService) { self.service = service }
    public var body: some View {
        Group {
            if let session = service.session {
                AppRoot().environmentObject(session)
                    .onAppear { if session.galleryPhoto != nil { session.beginPhoto() } }
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "externaldrive.badge.exclamationmark").font(.largeTitle)
                    Text("无法读取本机动态，原有记录已保留。")
                    Button("重新载入", action: service.load).buttonStyle(.bordered)
                }
            }
        }.preferredColorScheme(.light).tint(.ink)
    }
}

struct AppRoot: View {
    @EnvironmentObject private var store: Timeline
    var body: some View {
        NavigationStack(path: $store.stack) {
            StartPage()
                .navigationTitle("")
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Page.self) { page in
                    screen(page).navigationBarTitleDisplayMode(.inline)
                        .toolbar(.visible, for: .navigationBar).toolbarBackground(.white, for: .navigationBar)
                        .toolbarBackground(.visible, for: .navigationBar)
                }
        }
        .foregroundStyle(Color.ink)
        .sheet(item: $store.sheet, onDismiss: store.optionsDismissed) { panel in
            if case .options(let post) = panel {
                PostActions(post: post).presentationDetents([.height(450), .large]).presentationDragIndicator(
                    .visible)
            }
        }
        .fullScreenCover(item: $store.cover) { panel in
            switch panel {
            case .viewer(let p): Viewer(post: p)
            case .compose(let prompt): Composer(prompt: prompt)
            default: EmptyView()
            }
        }
        .alert(
            store.en ? "Could not save. Check available storage." : "保存失败，请检查可用存储空间。", isPresented: $store.error
        ) {
            Button(store.en ? "OK" : "好") {}
        }
    }
    @ViewBuilder func screen(_ page: Page) -> some View {
        switch page {
        case .replies(let id): if let post = store.post(id) { Replies(post: post) }
        case .profile(let id):
            if let author = store.author(id) { Profile(author: author, mine: id == Library.local) }
        case .detail(let id): if let post = store.post(id) { PostDetail(post: post) }
        case .place(let id): if let post = store.post(id) { Place(post: post) }
        case .following: Following()
        case .viewed: History()
        case .settings: Preferences()
        case .edit: EditAccount()
        case .challenges: Challenges()
        case .credits: Credits()
        }
    }
}

extension Color {
    static let ink = Color(red: 0.105, green: 0.102, blue: 0.111)
    static let mist = Color(red: 0.944, green: 0.941, blue: 0.945)
    static let punch = Color(red: 0.94, green: 0.205, blue: 0.14)
    static let sun = Color(red: 1, green: 0.78, blue: 0.12)
}

extension LinearGradient {
    static let sunset = LinearGradient(
        colors: [.punch, .orange, .sun], startPoint: .bottomLeading, endPoint: .topTrailing)
}

func shortCount(_ value: Int) -> String {
    if value >= 1_000_000 { return "\(value / 1_000_000)M" }
    if value >= 1000 { return "\(value / 1000)K" }
    return String(value)
}
