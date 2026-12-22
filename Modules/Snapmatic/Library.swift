import Foundation

struct Author: Codable, Identifiable {
    let handle: String
    let avatar: String
    let verified: Bool
    let bio: String
    let bioEN: String
    var id: String { handle }
}

struct Reply: Codable {
    let author: String
    let text: String
    let textEN: String
}

struct Post: Identifiable, Codable {
    let id: String
    let author: String
    let picture: String
    let clip: String?
    let caption: String
    let captionEN: String
    let place: String
    let placeEN: String
    let likes: Int
    let comments: [Reply]
    var challenge: String?
    var mine: Bool { author == Library.local }
    func title(_ english: Bool) -> String { english ? captionEN : caption }
    func address(_ english: Bool) -> String { english ? placeEN : place }
}

enum Stream: String, CaseIterable, Hashable {
    case home, explore, liked
    func title(_ en: Bool) -> String {
        switch self {
        case .home: return en ? "Home" : "主页"
        case .explore: return en ? "Explore" : "探索"
        case .liked: return en ? "Liked" : "赞过"
        }
    }
}

enum Prompt: String, CaseIterable, Codable, Identifiable {
    case murals = "frame1010"
    case dishes = "forkwatch"
    var id: String { rawValue }
    func title(_ en: Bool) -> String {
        switch self {
        case .murals: return en ? "Summer in three colors" : "三色夏天"
        case .dishes: return en ? "Local bites" : "街边美食图鉴"
        }
    }
    func guide(_ en: Bool) -> String {
        switch self {
        case .murals:
            return en
                ? "Find three colors of summer in murals or street scenes. Take one photo for each color."
                : "在街头壁画或街景中找到夏天的三种颜色，每种颜色拍一张。"
        case .dishes:
            return en
                ? "Make a three-photo guide to your favorite neighborhood dishes." : "拍下三道你最爱的街边美食，做一份小小的探店指南。"
        }
    }
}

struct Library: Decodable {
    static let local = "#local"
    let accounts: [Author]
    let posts: [Post]
    static func load(at directory: URL) throws -> Library {
        let data = try Data(contentsOf: directory.appendingPathComponent("sm_feed.json"))
        let result = try JSONDecoder().decode(Self.self, from: data)
        let authors = Set(result.accounts.map(\.handle))
        guard !result.posts.isEmpty, !authors.contains(local), authors.count == result.accounts.count,
            Set(result.posts.map(\.id)).count == result.posts.count,
            result.posts.allSatisfy({ authors.contains($0.author) && $0.likes >= 0 })
        else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let files = result.accounts.map(\.avatar) + result.posts.map(\.picture) + result.posts.compactMap(\.clip)
        for name in files {
            guard name.hasPrefix("sm_"), !name.contains("/"),
                FileManager.default.isReadableFile(atPath: directory.appendingPathComponent(name).path)
            else {
                throw CocoaError(.fileReadNoSuchFile)
            }
        }
        return result
    }
}

// A single atomic index backs the feeds. Only pictures made here get copied into Application Support.
struct LocalState: Codable {
    var english = false
    var handle = "afterhours"
    var bio = ""
    var follows = Set<String>()
    var liked: [String] = []
    var recent: [String] = []
    var destination: String?
    var photos: [Post] = []
    var notes: [String: [String]] = [:]
    var feedOrder: [String] = []
    var writable = false

    mutating func toggleLike(_ id: String) {
        if liked.contains(id) { liked.removeAll { $0 == id } } else { liked.insert(id, at: 0) }
    }
    mutating func visit(_ id: String) {
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
        recent = Array(recent.prefix(100))
    }
    mutating func remove(_ id: String) {
        guard photos.contains(where: { $0.id == id && $0.mine }) else { return }
        photos.removeAll { $0.id == id }
        liked.removeAll { $0 == id }
        recent.removeAll { $0 == id }
        notes[id] = nil
        if destination == id { destination = nil }
    }
    func stream(_ tab: Stream, in library: Library) -> [Post] {
        let all = photos + library.posts
        switch tab {
        case .home: return all.filter { $0.mine || follows.contains($0.author) }
        case .explore:
            let dict = Dictionary(uniqueKeysWithValues: library.posts.map { ($0.id, $0) })
            return photos + feedOrder.compactMap { dict[$0] } + library.posts.filter { !feedOrder.contains($0.id) }
        case .liked: return liked.compactMap { id in all.first { $0.id == id } }
        }
    }
    func validName(_ value: String, in library: Library) -> Bool {
        (2...22).contains(value.count) && value.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
            && !library.accounts.contains { $0.handle.lowercased() == value.lowercased() }
    }
}

struct Archive {
    let directory: URL
    var index: URL { directory.appendingPathComponent("snapmatic-v1.json") }
    func load(in library: Library) throws -> LocalState {
        if !FileManager.default.fileExists(atPath: index.path) {
            var state = LocalState()
            let first = library.posts.first?.author
            for author in library.posts.map(\.author) where author != first && state.follows.count < 4 {
                state.follows.insert(author)
            }
            return state
        }
        let state = try JSONDecoder().decode(LocalState.self, from: Data(contentsOf: index))
        let keys = state.photos.map(\.id) + library.posts.map(\.id)
        guard Set(keys).count == keys.count, Set(state.feedOrder).count == state.feedOrder.count,
            Set(state.liked).count == state.liked.count,
            state.photos.allSatisfy({ $0.mine && UUID(uuidString: $0.id) != nil && $0.picture == $0.id + ".jpg" })
        else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return state
    }
    func save(_ state: LocalState) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: index, options: .atomic)
    }
    func create(_ source: Data, caption: String, place: String, challenge: Prompt?, in current: LocalState) throws
        -> LocalState
    {
        let id = UUID().uuidString
        let file = directory.appendingPathComponent(id + ".jpg")
        let text = String(caption.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        let tag = String(place.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        guard !source.isEmpty, !text.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        var next = current
        let post = Post(
            id: id, author: Library.local, picture: file.lastPathComponent, clip: nil, caption: text,
            captionEN: text, place: tag, placeEN: tag, likes: 0, comments: [], challenge: challenge?.rawValue)
        next.photos.insert(post, at: 0)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try source.write(to: file, options: .atomic)
        do { try save(next) } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
        return next
    }
    func prune(_ state: LocalState) {
        let valid = Set(state.photos.map(\.picture))
        let paths =
            (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for path in paths
        where path.pathExtension == "jpg"
            && UUID(uuidString: path.deletingPathExtension().lastPathComponent) != nil
        {
            if !valid.contains(path.lastPathComponent) { try? FileManager.default.removeItem(at: path) }
        }
    }
}
