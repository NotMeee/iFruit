import SwiftUI
import Combine

public struct ThreadSummary: Identifiable {
    public let id, name, avatar, excerpt: String
    public let unread: Int
    public let group: Bool
    public let date: Date
}

@MainActor public final class ChatService {
    fileprivate let store = InboxStore()
    public var openContact: ((String) -> Void)? {
        get { store.openContact }
        set { store.openContact = newValue }
    }
    public init() {}
    public var changes: AnyPublisher<Void, Never> { store.$book.map { _ in () }.eraseToAnyPublisher() }
    public func threads(en: Bool) -> [ThreadSummary] {
        store.book.sorted.map { chat in
            ThreadSummary(id: chat.id, name: chat.title(en), avatar: chat.avatar,
                          excerpt: chat.log.last?.summary(en) ?? "", unread: chat.unread,
                          group: chat.group, date: chat.edited)
        }
    }
    public func select(_ id: String?) {
        if let id, store.book.chats.contains(where: { $0.id == id }) { store.route = [id] }
        else { store.route = [] }
    }
    public func language(_ en: Bool) {
        if store.en != en { store.update { $0.english = en } }
    }
    public func markRead(_ id: String? = nil) {
        store.update { book in
            for i in book.chats.indices where id == nil || book.chats[i].id == id { book.chats[i].unread = 0 }
        }
    }
    public func refresh() { store.poll() }
}

@MainActor public struct MessageScreen: View {
    @ObservedObject private var store: InboxStore
    public init(_ session: ChatService) { store = session.store }
    @Environment(\.scenePhase) var phase
    public var body: some View {
        Group {
            Inbox().environmentObject(store)
                .tint(.ocean).preferredColorScheme(.light)
                .environment(\.locale, Locale(identifier:store.en ? "en_US" : "zh_Hans_CN"))
                .onAppear { store.active = phase == .active; store.poll() }
                .onDisappear { store.active = false }
                .onChange(of:phase) { store.active = $0 == .active; store.poll() }
                .alert(store.t("未能保存聊天记录", "Couldn’t save changes"),isPresented:$store.failed) {
                    Button(store.t("好", "OK")) {}
                }
        }
    }
}

final class InboxStore: ObservableObject {
    @Published private(set) var book: Book
    @Published var route = [String]()
    @Published var failed = false
    var current: String?
    var openContact: ((String) -> Void)?
    var active = true
    var drafts: [String:String] = [:]
    private var timer: Timer?
    private let file: URL
    var en: Bool { book.english }
    func t(_ zh: String,_ english: String) -> String { en ? english : zh }

    init() {
        let folder = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        file = folder.appendingPathComponent(args.contains("-ui") ? "tests.json" : "chat.json")
        if args.contains("-ui") && args.contains("-reset") { try? FileManager.default.removeItem(at:file) }
        #else
        file = folder.appendingPathComponent("chat.json")
        #endif
        if let loaded = try? Book.read(file) { book = loaded }
        else {
            if FileManager.default.fileExists(atPath:file.path) {
                try? FileManager.default.copyItem(at:file,to:folder.appendingPathComponent(UUID().uuidString + ".backup"))
            }
            book = Stories.start()
            do { try book.save(file) } catch { failed = true }
        }
        poll()
    }
    func update(_ edit: (inout Book) -> Void) {
        var copy = book; edit(&copy); book = copy
        do { try copy.save(file) } catch { failed = true }
        schedule()
    }
    func chat(_ id: String) -> Chat { book.chats.first { $0.id == id }! }
    func change(_ id: String,_ edit: (inout Chat) -> Void) {
        update { b in if let i = b.chats.firstIndex(where: { $0.id == id }) { edit(&b.chats[i]) } }
    }
    func poll() {
        let now = Date()
        if book.chats.contains(where:{ ($0.pending.first?.date ?? .distantFuture) <= now }) {
            update { b in
                for i in b.chats.indices {
                    let visible = active && b.chats[i].id == current
                    b.chats[i].deliver(now:now,visible:visible)
                    if visible { b.chats[i].unread = 0 }
                }
            }
        } else if active, let current, chat(current).unread > 0 {
            change(current) { $0.unread = 0 }
        } else { schedule() }
    }
    private func schedule() {
        timer?.invalidate()
        guard let date = book.chats.compactMap({ $0.pending.first?.date }).min() else { return }
        timer = Timer.scheduledTimer(withTimeInterval:max(0.01,date.timeIntervalSinceNow),repeats:false) { [weak self] _ in self?.poll() }
    }
}

extension Color {
    static let ocean = Color(red:0.16,green:0.38,blue:0.78)
    static let mist = Color(red:0.95,green:0.955,blue:0.965)
    static let ink = Color(red:0.105,green:0.115,blue:0.16)
    static let sky = LinearGradient(colors:[Color(red:0.11,green:0.78,blue:0.76),Color(red:0.12,green:0.51,blue:0.9)],startPoint:.top,endPoint:.bottom)
    static let sea = LinearGradient(colors:[Color(red:0.17,green:0.29,blue:0.77),Color(red:0.11,green:0.56,blue:0.8)],startPoint:.leading,endPoint:.bottomTrailing)
}

extension Image {
    static func local(_ key: String) -> Image {
        let name = key == "Logo" ? "Logo.png" : key + ".jpg"
        return Image(uiImage:UIImage(named:name) ?? UIImage())
    }
}

struct Face: View {
    let key: String
    var side: CGFloat = 52
    var body: some View {
        Image.local(key).resizable().scaledToFill()
            .frame(width:side,height:side).clipShape(Circle())
            .overlay(Circle().strokeBorder(.black.opacity(0.06),lineWidth:0.7)).accessibilityHidden(true)
    }
}

struct Inbox: View {
    @EnvironmentObject var store: InboxStore
    @State private var compose = false
    @State private var options = false
    @State private var search = false
    @State private var query = ""
    @FocusState private var focus: Bool
    var filtered: [Chat] {
        store.book.sorted.filter { chat in
            query.isEmpty || chat.title(store.en).localizedCaseInsensitiveContains(query) || chat.log.contains { $0.summary(store.en).localizedCaseInsensitiveContains(query) }
        }
    }
    var body: some View {
        NavigationStack(path:$store.route) {
            VStack(spacing:0) {
                HStack(spacing:6) {
                    Button { options = true } label: {
                        HStack(spacing:8) {
                            Face(key:"Logo",side:31)
                            Text(store.t("聊么","WhatUp")).font(.system(size:23,weight:.bold)).foregroundColor(.ink)
                        }.frame(height:48)
                    }.accessibilityIdentifier("options")
                    Spacer()
                    Button { search.toggle(); query = ""; focus = search } label: {
                        Image(systemName:search ? "xmark" : "magnifyingglass").frame(width:44,height:48)
                    }.accessibilityLabel(store.t("搜索","Search")).accessibilityIdentifier("search")
                    Button { compose = true } label: {
                        Image(systemName:"square.and.pencil").frame(width:44,height:48)
                    }.accessibilityLabel(store.t("新对话","New chat")).accessibilityIdentifier("new")
                }.font(.system(size:21,weight:.medium)).padding(.leading,18).padding(.trailing,7).frame(height:58)
                if search {
                    TextField(store.t("搜索联系人或聊天记录","Search chats and messages"),text:$query)
                        .focused($focus).padding(10).background(Color.mist,in:RoundedRectangle(cornerRadius:10)).padding(.horizontal,16).padding(.bottom,10)
                }
                Divider()
                ScrollView {
                    LazyVStack(spacing:9) {
                        if filtered.isEmpty { Text(store.t("没有匹配的对话","No matching chats")).foregroundStyle(.secondary).padding(30) }
                        ForEach(filtered) { chat in
                            Button { focus = false; store.route.append(chat.id) } label: { row(chat) }
                                .buttonStyle(RowFeedback()).accessibilityIdentifier("chat-"+chat.id)
                                .contextMenu {
                                    Button { store.change(chat.id) { $0.unread = chat.unread > 0 ? 0 : 1 } } label: {
                                        Label(chat.unread > 0 ? store.t("标为已读","Mark as read") : store.t("标为未读","Mark unread"),systemImage:"envelope")
                                    }.disabled(chat.log.isEmpty)
                                }
                        }
                    }.padding(.horizontal,14).padding(.vertical,14)
                }.scrollDismissesKeyboard(.interactively).background(Color.mist.ignoresSafeArea())
            }
            .toolbar(.hidden,for:.navigationBar)
            .navigationDestination(for:String.self) { id in Conversation(id:id,firstUnread:store.chat(id).firstUnread) }
            .sheet(isPresented:$compose) { Editor(chat:nil) { id in query = ""; search = false; store.route.append(id) } }
            .sheet(isPresented:$options) { Preferences() }
        }
    }

    func snippet(_ chat: Chat) -> String {
        if !chat.pending.isEmpty { return store.t("正在输入…","Typing…") }
        guard let msg = chat.log.last else { return store.t("轻点发送消息","Tap to send a message") }
        let prefix = msg.mine || chat.group ? store.book.name(msg.from)+store.t("：",": ") : ""
        return prefix + msg.summary(store.en)
    }
    func time(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInYesterday(date) { return store.t("昨天","Yesterday") }
        return cal.isDateInToday(date) ? String(format:"%02d:%02d",cal.component(.hour,from:date),cal.component(.minute,from:date)) : date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
    }
    func row(_ chat: Chat) -> some View {
        HStack(spacing:12) {
            Face(key:chat.avatar,side:55)
            VStack(alignment:.leading,spacing:5) {
                HStack(spacing:5) {
                    Text(chat.title(store.en)).font(.system(size:18,weight:.semibold,design:.rounded)).lineLimit(1)
                    if chat.group { Image(systemName:"person.2.fill").font(.caption).foregroundStyle(.secondary) }
                    Spacer(minLength:2)
                    Text(time(chat.edited)).font(.system(size:13)).foregroundColor(chat.unread > 0 ? .ocean : .secondary).fixedSize()
                }
                HStack(spacing:6) {
                    Text(snippet(chat)).font(.system(size:16)).foregroundColor(!chat.pending.isEmpty ? .ocean : .secondary).lineLimit(1)
                    Spacer(minLength:0)
                    if chat.unread > 0 {
                        Text(String(chat.unread)).font(.system(size:13,weight:.bold)).foregroundColor(.white)
                            .frame(minWidth:21,minHeight:21).background(Color.sky,in:Capsule()).accessibilityIdentifier("badge-"+chat.id)
                    }
                }.frame(minHeight:21)
            }
        }.foregroundColor(.ink).padding(11).padding(.trailing,2)
            .background(.white,in:RoundedRectangle(cornerRadius:10)).overlay(RoundedRectangle(cornerRadius:10).strokeBorder(.black.opacity(0.09),lineWidth:0.8))
    }
}

struct RowFeedback: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay(RoundedRectangle(cornerRadius:10).strokeBorder(Color.ocean.opacity(configuration.isPressed ? 1 : 0),lineWidth:1.5))
    }
}

struct Preferences: View {
    @EnvironmentObject var store: InboxStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach([false,true],id:\.self) { english in
                        Button { store.update { $0.english = english } } label: {
                            HStack { Text(english ? "English" : "简体中文").foregroundColor(.ink); Spacer(); if store.en == english { Image(systemName:"checkmark") } }
                        }.accessibilityIdentifier(english ? "english" : "chinese")
                    }
                } header: { Text("语言 / Language") } footer: {
                    Text(store.t("所有联系人和对话均为虚构。消息仅保存在本机，不会发送给真实联系人。","All chats and contacts are fictional. Messages stay on this phone and never reach real contacts."))
                }
                if let spot = store.book.destination {
                    Section(store.t("当前目的地","Destination")) {
                        Text(spot.name(store.en))
                        Button(store.t("清除目的地","Clear destination")) { store.update { $0.destination = nil } }
                    }
                }
            }.navigationTitle(store.t("聊么","WhatUp")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(store.t("完成","Done")) { dismiss() }.accessibilityIdentifier("finish") }
        }.presentationDetents([.medium,.large])
    }
}

struct Editor: View {
    @EnvironmentObject var store: InboxStore
    @Environment(\.dismiss) var dismiss
    let chat: Chat?
    let completion: (String) -> Void
    @State private var name = ""
    @State private var icon = "jo"
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing:14) {
                        Face(key:icon)
                        TextField(store.t("名称","Name"),text:$name).accessibilityIdentifier("name")
                    }
                } footer: { Text(store.t("仅在本机模拟聊天。","Local simulation only.")) }
                Section(store.t("头像","Photo")) {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:53),spacing:8)],spacing:10) {
                        ForEach(Stories.portraits + Attachment.photos,id:\.self) { key in
                            Button { icon = key } label: { Face(key:key,side:48).padding(2).overlay(Circle().stroke(Color.ocean.opacity(key == icon ? 1 : 0),lineWidth:2)) }
                                .buttonStyle(.plain).accessibilityLabel(key)
                        }
                    }.padding(.vertical,6)
                }
                if let chat, chat.group {
                    Section(store.t("群成员","Members")) {
                        ForEach(chat.people + ["me"],id:\.self) { person in
                            HStack { Face(key:person == "me" ? "Logo" : store.book.portrait(person),side:30); Text(store.book.name(person)) }
                        }
                    }
                }
            }.navigationTitle(chat == nil ? store.t("新对话","New chat") : store.t("编辑资料","Edit profile")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button(store.t("取消","Cancel")) { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button(store.t("完成","Done")) {
                            let label = String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(30))
                            if let chat {
                                store.change(chat.id) { edited in
                                    if label != chat.title(store.en) { edited.title = Words(label) }
                                    edited.avatar = icon
                                }
                                dismiss()
                            } else {
                                var newID: String?
                                store.update { newID = $0.add(name:label,avatar:icon) }
                                dismiss()
                                if let newID { completion(newID) }
                            }
                        }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).accessibilityIdentifier("save")
                    }
                }
                .onAppear { if let chat { name = chat.title(store.en); icon = chat.avatar } }
        }
    }
}
