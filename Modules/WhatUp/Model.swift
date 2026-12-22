import Foundation

struct Words: Codable, Equatable {
    let zh, en: String
    init(_ zh: String, _ en: String? = nil) { self.zh = zh; self.en = en ?? zh }
    func callAsFunction(_ english: Bool) -> String { english ? en : zh }
}

struct Spot: Codable, Hashable, Identifiable {
    let id, zh, en, symbol: String
    let x, y: Double
    var name: Words { Words(zh, en) }
    static let pier = Spot(id:"pier", zh:"八号码头", en:"Pier Eight", symbol:"ferry.fill", x:0.68, y:0.58)
    static let roof = Spot(id:"roof", zh:"棕榈酒店 · 天台", en:"Palm Hotel Rooftop", symbol:"building.2.fill", x:0.46, y:0.36)
    static let beach = Spot(id:"beach", zh:"月牙湾沙滩", en:"Crescent Beach", symbol:"sun.max.fill", x:0.71, y:0.25)
    static let club = Spot(id:"club", zh:"回声俱乐部", en:"Echo Club", symbol:"music.note", x:0.32, y:0.62)
    static let cafe = Spot(id:"cafe", zh:"露比咖啡馆", en:"Ruby’s Coffee", symbol:"cup.and.saucer.fill", x:0.5, y:0.77)
    static let garage = Spot(id:"garage", zh:"南街车房", en:"South St Garage", symbol:"car.fill", x:0.23, y:0.41)
    static let all = [pier, roof, beach, club, cafe, garage]
}

enum Attachment: Codable, Equatable {
    case photo(String), place(Spot), expired
    var label: Words {
        switch self {
        case .photo: return Words("照片", "Photo")
        case .place(let spot): return spot.name
        case .expired: return Words("地图标记已过期", "Map Pin Expired")
        }
    }
    static let photos = ["dusk","car","palms","cat","wave","pizza","night","dog","bike","boat","cup","coast"]
}

struct Message: Codable, Identifiable {
    var id = UUID()
    var from: String
    var text: Words
    var attachment: Attachment?
    var date = Date()
    var mine: Bool { from == "me" }
    init(_ from: String, _ zh: String, _ en: String? = nil, _ attachment: Attachment? = nil) {
        self.from = from; text = Words(zh,en); self.attachment = attachment
    }
    func summary(_ english: Bool) -> String {
        text(english).isEmpty ? attachment?.label(english) ?? "" : text(english)
    }
}

struct Choice: Codable {
    let answer: Words
    let response: Message
    let next: [Choice]
    init(_ zh: String, _ en: String, _ reply: Message, _ next: [Choice] = []) {
        answer = Words(zh,en); response = reply; self.next = next
    }
}

struct Chat: Codable, Identifiable {
    let id: String
    var title: Words
    var avatar: String
    var people: [String]
    var unread: Int
    var log: [Message]
    var choices: [Choice]
    var pending: [Message] = []
    var edited = Date()
    var group: Bool { people.count > 1 }
    var firstUnread: UUID? { unread > 0 ? log.suffix(unread).first?.id : nil }

    mutating func send(_ message: Message, choice: Int? = nil, now: Date = Date()) {
        var outgoing = message
        var follow: Message
        if let choice {
            guard choices.indices.contains(choice) else { return }
            let branch = choices[choice]
            outgoing.text = branch.answer
            follow = branch.response
            choices = branch.next
        } else {
            outgoing.text = Words(String(outgoing.text.zh.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1200)))
            guard outgoing.attachment != nil || !outgoing.text.zh.isEmpty else { return }
            follow = response(to: outgoing)
            choices = []
        }
        edited = now; outgoing.date = now; unread = 0
        log.append(outgoing)
        follow.date = max(now,pending.last?.date ?? now).addingTimeInterval(1.35)
        pending.append(follow)
    }

    mutating func deliver(now: Date, visible: Bool) {
        while let first = pending.first, first.date <= now {
            edited = max(edited,first.date)
            log.append(pending.removeFirst())
            unread = visible ? 0 : unread + 1
        }
    }

    private func response(to message: Message) -> Message {
        let count = log.filter(\.mine).count
        let who = people[count % people.count]
        if let file = message.attachment {
            switch file {
            case .photo(let key):
                if key == "cat" || key == "dog" { return Message(who,"啊啊啊！这小家伙叫什么？","That face! What’s this little one called?") }
                if key == "pizza" || key == "cup" { return Message(who,"挑我饿的时候发这个？地址呢 😭","You send me this when I’m hungry? Drop a pin 😭") }
                return Message(who,"等等，这张你拍的？我要存下来。","Wait, you took that? I’m saving it.")
            case .place(let spot): return Message(who,"\(spot.zh)，看到了。到门口我给你发消息。","\(spot.en), got it. I’ll text when I’m there.")
            case .expired: break
            }
        }
        let line = message.text.zh.lowercased()
        func has(_ keys: String...) -> Bool { keys.contains(where: line.contains) }
        if has("在哪","位置","地址","哪里","where","location") {
            let pin: Spot = log.reversed().compactMap { if case .place(let p) = $0.attachment { return p }; return nil }.first ?? .pier
            return Message(who,"这里！沿街走，别跟着导航绕到后门。","Right here! Stay on the street, GPS takes you round the back.",.place(pin))
        }
        if has("晚安","睡了","goodnight","good night") { return Message(who,"晚安。手机调静音，别又被群聊吵醒啦 🌙","Night! Mute the group chat this time 🌙") }
        if has("几点","when","what time") { return Message(who,"七点半？给我十分钟找车位。","Seven thirty? Give me ten minutes to park.") }
        if has("谢谢","thank","thx") { return Message(who,"跟我还客气！下次你请喝的就行。","Anytime! Next round’s yours.") }
        if has("在吗","你好","嗨","hello","hey") || line == "hi" { return Message(who,"在呢。刚想给你发消息，真巧！","Hey! I was just about to text you.") }
        if has("吃","饿","food","lunch","dinner") { return Message(who,"来这儿吧，他们家烤面包还热着。","Meet here? The bread is still warm.",.place(.cafe)) }
        if has("哈哈","😂","🤣","lol","haha") { return Message(who,"你还笑，我到现在都没缓过来 😂","You’re laughing? I still haven’t recovered 😂") }
        if has("喜欢你","想你","miss you","love you") { return Message(who,"这一句我要截图留着。❤️","Saving a screenshot of that one. ❤️") }
        if has("不去","算了","没空","sorry","can’t","can't") { return Message(who,"没事，下次再约。你先忙吧！","No worries, we’ll do it another time!") }
        if has("?","？","吗") { return Message(who,"我还真说不准。等我问问，晚点回你。","I’m not sure. Let me ask around and get back to you.") }
        let replies = [Words("嗯嗯，我记下了。等会儿见！","Got it. See you in a bit!"), Words("刚看到！我这儿信号太差了。","Just got this! My signal’s terrible here."), Words("好，先这么说。我去给手机充个电。","Okay, deal. I’ve gotta find a charger."), Words("我想想怎么安排，回头跟你说。","Let me figure it out and text you back."), Words("收到 👌","Gotcha 👌")]
        let reply = replies[(count + id.utf8.count) % replies.count]
        return Message(who,reply.zh,reply.en)
    }
}

struct Book: Codable {
    var english = false
    var destination: Spot?
    var chats: [Chat]
    var sorted: [Chat] { chats.sorted { $0.edited > $1.edited } }
    func name(_ person: String) -> String {
        if person == "me" { return english ? "You" : "你" }
        return chats.first { $0.id == person }?.title(english) ?? Stories.names[person]?(english) ?? person.capitalized
    }
    func portrait(_ person: String) -> String { chats.first { $0.id == person }?.avatar ?? person }
    mutating func add(name: String, avatar: String) -> String? {
        let label = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        guard !label.isEmpty else { return nil }
        let key = UUID().uuidString
        chats.append(Chat(id:key,title:Words(label),avatar:avatar,people:[key],unread:0,log:[],choices:[]))
        return key
    }
    func save(_ file: URL) throws { try JSONEncoder().encode(self).write(to:file,options:.atomic) }
    static func read(_ file: URL) throws -> Self { try JSONDecoder().decode(Self.self,from:Data(contentsOf:file)) }
}
