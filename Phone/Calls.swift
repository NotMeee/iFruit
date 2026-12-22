import SwiftUI
import UIKit

struct FruitPerson: Identifiable {
    let id: String
    let name: String
    let avatar: String
}

// Numbers belong only to this directory. Keep them stable across language and sort changes.
private struct FruitCallEntry: Identifiable {
    let person: FruitPerson
    let digits: String
    let sortName: String
    var id: String { person.id }
    var letter: String {
        guard let first = sortName.first, first.isASCII, first.isLetter else { return "#" }
        return first.uppercased()
    }

    static func directory(_ people: [FruitPerson]) -> [FruitCallEntry] {
        // Keep the seeded contacts in the fictional 555-0100 through 555-0199 block.
        let ids = Array(Set(people.map(\.id))).sorted()
        let numbers = Dictionary(uniqueKeysWithValues: ids.enumerated().map { index, id in
            (id, index < 100 ? String(format: "20255501%02d", index) : "DEMO-\(index)")
        })
        return people.map { person in
            let latin = person.name.applyingTransform(.toLatin, reverse: false) ?? person.name
            let sortName = latin.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .filter { !$0.isWhitespace }
            return FruitCallEntry(person: person, digits: numbers[person.id] ?? "DEMO", sortName: sortName)
        }
    }

    func matches(_ text: String) -> Bool {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let numbers = query.filter(\.isNumber)
        let isNumber = !numbers.isEmpty && query.allSatisfy { $0.isNumber || $0.isWhitespace || "()+-".contains($0) }
        return query.isEmpty || person.name.localizedCaseInsensitiveContains(query)
            || sortName.localizedCaseInsensitiveContains(query.filter { !$0.isWhitespace })
            || id.localizedCaseInsensitiveContains(query) || (isNumber && digits.contains(numbers))
    }
}

private func fruitCallNumber(_ value: String) -> String {
    guard value.count == 10, value.allSatisfy(\.isNumber) else { return value }
    return "(\(value.prefix(3))) \(value.dropFirst(3).prefix(3))-\(value.suffix(4))"
}

private func fruitCallDuration(_ seconds: Int) -> String {
    if seconds < 3600 { return String(format: "%02d:%02d", seconds / 60, seconds % 60) }
    return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
}

private struct FruitCallSession {
    let entry: FruitCallEntry?
    let digits: String
    let start = Date()
    var connectedAt: Date { start.addingTimeInterval(3) }
    func duration(at date: Date) -> Int? {
        date >= connectedAt ? Int(date.timeIntervalSince(connectedAt)) : nil
    }
}

private struct FruitCallRecord: Codable, Identifiable {
    var id = UUID()
    let contact: String?
    let digits: String
    let date: Date
    let missed: Bool
    let duration: Int? // A connected call shorter than a second is distinct from a cancelled call.
}

private struct FruitCallHistory: Codable {
    private static let defaultsName = "iFruit.calls.recentAndFavoriteContacts"
    var favorites = Set<String>()
    var recents = [FruitCallRecord]()
    var receivedVince = false

    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: defaultsName),
              let stored = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return stored
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.defaultsName) }
    }

    mutating func insert(_ record: FruitCallRecord) {
        recents.insert(record, at: 0)
        recents = Array(recents.prefix(100))
        save()
    }
}

private enum FruitCallColor {
    static let background = Color(red: 0.947, green: 0.951, blue: 0.964)
    static let text = Color(red: 0.11, green: 0.13, blue: 0.16)
    static let secondary = Color(red: 0.37, green: 0.40, blue: 0.45)
    static let line = Color(red: 0.84, green: 0.86, blue: 0.89)
    static let green = Color(red: 0.07, green: 0.55, blue: 0.29)
    static let darkGreen = Color(red: 0.025, green: 0.45, blue: 0.23)
    static let gold = Color(red: 0.94, green: 0.60, blue: 0.07)
}

private struct FruitCallCard: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        let active = selected || configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        configuration.label
            .contentShape(shape)
            .background(.white, in: shape)
            .overlay(shape.fill(FruitCallColor.green.opacity(configuration.isPressed ? 0.09 : 0)))
            .overlay(shape.strokeBorder(active ? FruitCallColor.green : FruitCallColor.line, lineWidth: active ? 1.4 : 0.8))
            .shadow(color: .black.opacity(0.035), radius: 2, y: 1)
    }
}

private struct FruitCallPortrait: View {
    let entry: FruitCallEntry?
    let size: CGFloat
    var body: some View {
        Group {
            if let entry, let photo = UIImage(named: entry.person.avatar + ".jpg") {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                ZStack {
                    Circle().fill(FruitCallColor.green.gradient)
                    if let entry {
                        Text(String(entry.person.name.prefix(1))).font(.system(size: size * 0.48, weight: .medium))
                    } else {
                        Image(systemName: "person.fill").font(.system(size: size * 0.52))
                    }
                }.foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
        .overlay(Circle().strokeBorder(.black.opacity(0.065)))
        .accessibilityHidden(true)
    }
}

struct FruitCalls: View {
    private enum Tab: String, CaseIterable {
        case favorites, recents, contacts, keypad
        var symbol: String {
            switch self {
            case .favorites: return "star.fill"
            case .recents: return "clock.fill"
            case .contacts: return "person.2.fill"
            case .keypad: return "circle.grid.3x3.fill"
            }
        }
    }

    private let en: Bool
    private let initial: String?
    private let entries: [FruitCallEntry]
    private let chat: (String) -> Void
    @State private var tab = Tab.contacts
    @State private var suggested = false
    @State private var searching = false
    @State private var query = ""
    @FocusState private var typing: Bool
    @State private var selected: String?
    @State private var editingRecents = false
    @State private var history = FruitCallHistory.load()
    @State private var dialed = ""
    @State private var session: FruitCallSession?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(en: Bool, initial: String?, people: [FruitPerson], chat: @escaping (String) -> Void) {
        self.en = en
        self.initial = initial
        self.entries = FruitCallEntry.directory(people)
        self.chat = chat
        _selected = State(initialValue: initial)
    }

    private func t(_ zh: String, _ english: String) -> String { en ? english : zh }
    private func entry(_ id: String?) -> FruitCallEntry? { entries.first { $0.id == id } }
    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.23) }
    private var sorted: [FruitCallEntry] {
        entries.sorted { $0.sortName.localizedStandardCompare($1.sortName) == .orderedAscending }
    }
    private var suggestions: [FruitCallEntry] {
        let recent = history.recents.compactMap { entry($0.contact) }
        let starred = entries.filter { history.favorites.contains($0.id) }
        var seen = Set<String>()
        return Array((recent + starred + entries).filter { seen.insert($0.id).inserted }.prefix(5))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            FruitCallColor.background.ignoresSafeArea(.container)
            VStack(spacing: 0) {
                header
                content.frame(maxWidth: 600, maxHeight: .infinity)
                if !searching { tabBar }
            }
            .accessibilityHidden(selectedEntry != nil || session != nil)
            .allowsHitTesting(selectedEntry == nil && session == nil)

            if let person = selectedEntry {
                Color.black.opacity(0.37).ignoresSafeArea(.container)
                    .onTapGesture { closeDetails() }.accessibilityHidden(true).transition(.opacity)
                detail(person).transition(.move(edge: .bottom)).zIndex(1)
            }
            if let session {
                FruitActiveCall(en: en, session: session, end: finishCall)
                    .transition(.opacity).zIndex(2)
            }
        }
        .foregroundStyle(FruitCallColor.text).tint(FruitCallColor.green)
        .environment(\.colorScheme, .light)
        .onAppear { receiveMissedCall() }
        .onChange(of: initial) { id in
            if session != nil { finishCall() }
            show(.contacts)
            selected = id
            receiveMissedCall()
        }
        .onDisappear { if session != nil { finishCall() } }
    }

    private var selectedEntry: FruitCallEntry? { entry(selected) }

    private func receiveMissedCall() {
        guard !history.receivedVince, let vince = entry("vince") else { return }
        history.receivedVince = true
        history.insert(FruitCallRecord(contact: vince.id, digits: vince.digits, date: Date().addingTimeInterval(-245), missed: true, duration: nil))
    }

    private func show(_ next: Tab) {
        typing = false
        query = ""
        searching = false
        editingRecents = false
        suggested = false
        tab = next
    }

    private func openDetails(_ person: FruitCallEntry) {
        typing = false
        withAnimation(motion) { selected = person.id }
    }

    private func closeDetails() { withAnimation(motion) { selected = nil } }

    private func dial(_ digits: String, contact: FruitCallEntry?) {
        guard session == nil, !digits.isEmpty else { return }
        typing = false
        withAnimation(motion) {
            selected = nil
            session = FruitCallSession(entry: contact, digits: digits)
        }
    }

    private func finishCall() {
        guard let call = session else { return }
        history.insert(FruitCallRecord(contact: call.entry?.id, digits: call.digits, date: call.start,
                                       missed: false, duration: call.duration(at: Date())))
        dialed = ""
        show(.contacts)
        withAnimation(motion) { session = nil }
    }

    private func title(_ item: Tab) -> String {
        switch item {
        case .favorites: return t("常用", "Favorites")
        case .recents: return t("最近通话", "Recents")
        case .contacts: return t("通讯录", "Contacts")
        case .keypad: return t("拨号键盘", "Keypad")
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { item in
                Button { show(item) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol).font(.system(size: 21)).frame(height: 24)
                        Text(title(item)).font(.system(size: 11, weight: .medium)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(item == tab ? FruitCallColor.darkGreen : FruitCallColor.secondary)
                .accessibilityIdentifier("calls.tab." + item.rawValue)
                .accessibilityAddTraits(item == tab ? .isSelected : [])
            }
        }
        .frame(maxWidth: 600).frame(maxWidth: .infinity)
        .background(.white).overlay(alignment: .top) { Divider() }
    }

    private var header: some View {
        ZStack {
            if searching {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(FruitCallColor.secondary)
                        TextField(t("姓名或号码", "Name or number"), text: $query)
                            .focused($typing).autocorrectionDisabled().textInputAutocapitalization(.never)
                            .submitLabel(.search).onSubmit { typing = false }
                            .onAppear { typing = true }.accessibilityIdentifier("calls.query")
                        if !query.isEmpty {
                            Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                                .accessibilityLabel(t("清除", "Clear")).accessibilityIdentifier("calls.clear")
                        }
                    }
                    .padding(.horizontal, 11).frame(height: 38)
                    .background(FruitCallColor.background, in: RoundedRectangle(cornerRadius: 10))
                    Button(t("取消", "Cancel")) { show(.contacts) }
                        .foregroundStyle(FruitCallColor.darkGreen).accessibilityIdentifier("calls.cancel")
                }.padding(.horizontal, 8)
            } else {
                let all = tab == .contacts && !suggested
                Text(all ? t("全部联系人", "All Contacts") : title(tab))
                    .font(.system(size: 18, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.horizontal, all ? 94 : 64).accessibilityAddTraits(.isHeader)
                HStack(spacing: 0) {
                    if all {
                        Button { withAnimation(motion) { suggested = true } } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                                Text(t("建议", "Suggested")).font(.system(size: 14, weight: .medium))
                            }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }.accessibilityIdentifier("calls.suggested")
                    }
                    Spacer()
                    if tab == .contacts {
                        Button { suggested = false; searching = true } label: {
                            Image(systemName: "magnifyingglass").font(.system(size: 19, weight: .medium))
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(t("搜索", "Search")).accessibilityIdentifier("calls.search")
                    } else if tab == .recents && !history.recents.isEmpty {
                        Button(editingRecents ? t("完成", "Done") : t("编辑", "Edit")) { editingRecents.toggle() }
                            .frame(minWidth: 48, minHeight: 44).foregroundStyle(FruitCallColor.darkGreen)
                            .accessibilityIdentifier("calls.recents.edit")
                    }
                }
            }
        }
        .buttonStyle(.plain).padding(.horizontal, 10).frame(maxWidth: 600, minHeight: 54)
        .frame(maxWidth: .infinity).background(.white).overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .contacts:
            if suggested {
                suggestedContacts
            } else if searching {
                let results = sorted.filter { $0.matches(query) }
                if results.isEmpty {
                    empty("magnifyingglass", t("没有匹配的联系人", "No matching contacts"))
                } else {
                    contactList(results).scrollDismissesKeyboard(.interactively)
                }
            } else if entries.isEmpty {
                empty("person.2", t("暂无联系人", "No contacts yet"))
            } else {
                FruitCallIndex(entries: sorted) { person, highlighted in
                    contactRow(person, highlighted: highlighted)
                }
            }
        case .favorites:
            let favorites = sorted.filter { history.favorites.contains($0.id) }
            if favorites.isEmpty {
                empty("star", t("在联系人详情中添加常用联系人", "Add favorites from contact details"))
            } else {
                contactList(favorites)
            }
        case .recents: recents
        case .keypad: keypad
        }
    }

    private func empty(_ symbol: String, _ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: symbol).font(.system(size: 43, weight: .light))
            Text(message).multilineTextAlignment(.center)
            if tab != .contacts {
                Button(title(.contacts)) { show(.contacts) }.buttonStyle(.bordered)
                    .accessibilityIdentifier("calls.empty.contacts")
            }
        }.foregroundStyle(FruitCallColor.secondary).padding(20)
    }

    private func contactRow(_ person: FruitCallEntry, highlighted: Bool = false) -> some View {
        let favorite = history.favorites.contains(person.id)
        return Button { openDetails(person) } label: {
            HStack(spacing: 14) {
                FruitCallPortrait(entry: person, size: 50)
                Text(person.person.name).font(.system(size: 18)).lineLimit(1)
                Spacer(minLength: 0)
                if favorite {
                    Image(systemName: "star.fill").foregroundStyle(FruitCallColor.gold)
                        .accessibilityLabel(t("常用", "Favorite"))
                }
            }.padding(10).padding(.trailing, 6)
        }
        .buttonStyle(FruitCallCard(selected: selected == nil ? highlighted : selected == person.id))
        .accessibilityIdentifier("calls.person." + person.id)
    }

    private func contactList(_ people: [FruitCallEntry]) -> some View {
        ScrollView {
            LazyVStack(spacing: 11) {
                ForEach(people) { person in contactRow(person) }
            }.padding(16)
        }
    }

    private var suggestedContacts: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                Button { withAnimation(motion) { suggested = false } } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "person.2.fill").font(.system(size: 24)).foregroundStyle(.white)
                            .frame(width: 50, height: 50).background(FruitCallColor.green.gradient, in: Circle())
                        Text(t("全部联系人", "All Contacts")).font(.system(size: 18))
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(FruitCallColor.secondary)
                    }.padding(10).padding(.trailing, 6)
                }.buttonStyle(FruitCallCard(selected: selected == nil)).accessibilityIdentifier("calls.all")
                Label {
                    Text(t("建议", "Suggested")).font(.system(size: 18, weight: .medium))
                } icon: {
                    Image(systemName: "sparkles").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 23, height: 23)
                        .background(AngularGradient(colors: [.teal, .blue, .purple, .pink, .teal], center: .center), in: Circle())
                }.padding(.vertical, 14).accessibilityAddTraits(.isHeader)
                ForEach(suggestions) { person in contactRow(person) }
            }.padding(16)
        }
    }
}

// The horizontal index follows manual scrolling. A tapped letter stays selected even if
// the last section is too short to scroll all the way to the top.
private struct FruitCallIndex<Row: View>: View {
    private struct Positions: PreferenceKey {
        static var defaultValue: [String: CGFloat] { [:] }
        static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
            value.merge(nextValue(), uniquingKeysWith: { _, next in next })
        }
    }
    let entries: [FruitCallEntry]
    let row: (FruitCallEntry, Bool) -> Row
    @State private var tapped: String?
    @State private var visible: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let groups = Dictionary(grouping: entries, by: \.letter)
        let letters = groups.keys.sorted()
        let active = tapped ?? visible ?? letters.first
        let animation: Animation? = reduceMotion ? nil : .easeOut(duration: 0.2)
        ScrollViewReader { list in
            VStack(spacing: 0) {
                ScrollViewReader { strip in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(letters, id: \.self) { letter in
                                let current = letter == active
                                Button {
                                    tapped = letter
                                    withAnimation(animation) { list.scrollTo(letter, anchor: .top) }
                                } label: {
                                    Text(letter).font(.system(size: 17, weight: .semibold))
                                        .frame(width: 48, height: 43)
                                        .foregroundStyle(current ? .white : FruitCallColor.darkGreen)
                                        .background(current ? FruitCallColor.green : .clear, in: Capsule())
                                        .overlay(Capsule().strokeBorder(FruitCallColor.green, lineWidth: 1.1))
                                        .frame(height: 46).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).id("chip-" + letter)
                                .accessibilityIdentifier("calls.letter." + letter)
                                .accessibilityAddTraits(current ? .isSelected : [])
                            }
                        }.padding(.horizontal, 16).padding(.vertical, 13)
                    }.onChange(of: active) { letter in
                        if let letter { withAnimation(animation) { strip.scrollTo("chip-" + letter, anchor: .center) } }
                    }
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(letters, id: \.self) { letter in
                            let people = groups[letter] ?? []
                            VStack(alignment: .leading, spacing: 11) {
                                Text(letter).font(.system(size: 17, weight: .medium))
                                    .padding(.leading, 4).padding(.vertical, 8).accessibilityAddTraits(.isHeader)
                                ForEach(people) { person in
                                    row(person, letter == active && person.id == people.first?.id)
                                }
                            }
                            .padding(.top, 6).padding(.bottom, 13).id(letter)
                            .background(GeometryReader { geo in
                                Color.clear.preference(key: Positions.self,
                                    value: [letter: geo.frame(in: .named("calls.list")).minY])
                            })
                        }
                    }.padding(.horizontal, 16)
                }
                .coordinateSpace(name: "calls.list")
                .onPreferenceChange(Positions.self) { positions in
                    let first = positions.filter { $0.value < 20 }.max { $0.value < $1.value }?.key ?? letters.first
                    if visible != first { visible = first }
                }
                .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in tapped = nil })
            }
        }
    }
}

private extension FruitCalls {
    var pullToClose: some Gesture {
        DragGesture(minimumDistance: 18).onEnded { drag in
            if drag.translation.height > 36 { closeDetails() }
        }
    }

    func detail(_ person: FruitCallEntry) -> some View {
        let favorite = history.favorites.contains(person.id)
        let last = history.recents.first { $0.contact == person.id }
        let body = VStack(spacing: 10) {
            Capsule().fill(FruitCallColor.line).frame(width: 85, height: 4)
                .frame(maxWidth: .infinity, minHeight: 24).contentShape(Rectangle())
                .gesture(pullToClose).accessibilityHidden(true)
            HStack(spacing: 12) {
                FruitCallPortrait(entry: person, size: 62)
                VStack(alignment: .leading, spacing: 4) {
                    Text(person.person.name).font(.system(size: 21, weight: .semibold)).lineLimit(1)
                        .minimumScaleFactor(0.75).accessibilityAddTraits(.isHeader)
                    Text(fruitCallNumber(person.digits)).font(.system(size: 15)).foregroundStyle(FruitCallColor.secondary)
                        .accessibilityIdentifier("calls.detail.number")
                    if let last, last.missed {
                        Label(t("未接来电", "Missed call"), systemImage: "phone.down.fill")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(.red)
                            .accessibilityIdentifier("calls.detail.missed")
                    }
                }
                Spacer(minLength: 0)
                Button { closeDetails() } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 24))
                        .foregroundStyle(FruitCallColor.secondary, FruitCallColor.background)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(t("关闭", "Close")).accessibilityIdentifier("calls.detail.close")
            }
            .contentShape(Rectangle()).padding(.bottom, 5).simultaneousGesture(pullToClose)
            detailAction(t("拨打电话", "Call"), icon: "phone.fill", color: FruitCallColor.green, id: "call") {
                dial(person.digits, contact: person)
            }
            detailAction(t("用聊么发消息", "Message in WhatUp"), icon: "message.fill", color: .blue, id: "message") {
                selected = nil
                chat(person.id)
            }
            detailAction(favorite ? t("移出常用", "Remove from Favorites") : t("添加到常用", "Add to Favorites"),
                         icon: favorite ? "star.fill" : "star", color: FruitCallColor.gold, id: "favorite") {
                if favorite { history.favorites.remove(person.id) } else { history.favorites.insert(person.id) }
                history.save()
            }
        }.padding(.horizontal, 16).padding(.bottom, 22)
        return ViewThatFits(in: .vertical) {
            body.fixedSize(horizontal: false, vertical: true)
            ScrollView { body }
        }
        .frame(maxWidth: 600)
        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .background(alignment: .bottom) { Color.white.frame(height: 22).ignoresSafeArea(.container, edges: .bottom) }
        .accessibilityAction(.escape, closeDetails)
    }

    func detailAction(_ label: String, icon: String, color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 29, height: 29).background(color.gradient, in: Circle())
                Text(label).font(.system(size: 17, weight: .medium)).lineLimit(1).minimumScaleFactor(0.78)
                Spacer(minLength: 0)
                if id != "favorite" {
                    Image(systemName: "arrow.up.forward.square").font(.system(size: 18))
                        .foregroundStyle(FruitCallColor.secondary)
                }
            }.padding(.horizontal, 13).frame(height: 52)
        }
        .buttonStyle(FruitCallCard(selected: id == "call")).accessibilityIdentifier("calls.detail." + id)
    }

    @ViewBuilder var recents: some View {
        if history.recents.isEmpty {
            empty("clock", t("暂无通话记录", "No recent calls"))
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(history.recents) { call in
                        recentRow(call)
                    }
                }.padding(16)
            }
        }
    }

    func recentRow(_ call: FruitCallRecord) -> some View {
        let contact = entry(call.contact)
        let name = contact?.person.name ?? fruitCallNumber(call.digits)
        let result = call.missed ? t("未接来电", "Missed") : (call.duration.map { t("已拨出", "Outgoing") + " · " + fruitCallDuration($0) } ?? t("已取消", "Cancelled"))
        let time = Calendar.current.isDateInToday(call.date)
            ? call.date.formatted(.dateTime.hour().minute().locale(Locale(identifier: en ? "en_US" : "zh_CN")))
            : call.date.formatted(.dateTime.month(.defaultDigits).day().locale(Locale(identifier: en ? "en_US" : "zh_CN")))
        return HStack(spacing: 1) {
            Button { dial(call.digits, contact: contact) } label: {
                HStack(spacing: 10) {
                    FruitCallPortrait(entry: contact, size: 44)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(name).font(.system(size: 17, weight: .medium)).lineLimit(1).minimumScaleFactor(0.76)
                            .foregroundStyle(call.missed ? .red : FruitCallColor.text)
                        Label(result, systemImage: call.missed ? "phone.down.fill" : "phone.arrow.up.right")
                            .font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.75)
                            .foregroundStyle(call.missed ? .red : FruitCallColor.secondary)
                    }
                    Spacer(minLength: 0)
                    Text(time).font(.system(size: 12)).foregroundStyle(FruitCallColor.secondary)
                }.contentShape(Rectangle())
            }
            .disabled(editingRecents).accessibilityHint(t("回拨", "Call back"))
            .accessibilityIdentifier("calls.recent." + call.id.uuidString)
            if editingRecents {
                Button {
                    history.recents.removeAll { $0.id == call.id }
                    history.save()
                    if history.recents.isEmpty { editingRecents = false }
                } label: {
                    Image(systemName: "minus.circle.fill").foregroundStyle(.red).frame(width: 44, height: 44)
                }.accessibilityLabel(t("删除", "Delete") + " " + name).accessibilityIdentifier("calls.delete." + call.id.uuidString)
            } else if let contact {
                Button { openDetails(contact) } label: {
                    Image(systemName: "info.circle").foregroundStyle(FruitCallColor.green).frame(width: 44, height: 44)
                }.accessibilityLabel(t("详情", "Details") + " " + name).accessibilityIdentifier("calls.info." + call.id.uuidString)
            }
        }
        .font(.system(size: 20)).buttonStyle(.plain).padding(.leading, 10).padding(.trailing, 4)
        .frame(minHeight: 70).background(.white, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(FruitCallColor.line, lineWidth: 0.8))
    }

    var keypad: some View {
        GeometryReader { bounds in
            let side = max(51, min(82, bounds.size.width * 0.21, (bounds.size.height - 104) / 5.8))
            let matching = entries.first { $0.digits == dialed || "1" + $0.digits == dialed }
            let symbols = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
            let letters = ["", "ABC", "DEF", "GHI", "JKL", "MNO", "PQRS", "TUV", "WXYZ", "", "", ""]
            ScrollView(showsIndicators: false) {
                VStack(spacing: side * 0.18) {
                    VStack(spacing: 0) {
                        Text(dialed.isEmpty ? t("输入号码", "Enter number") : fruitCallNumber(dialed))
                            .font(.system(size: dialed.isEmpty ? 23 : 33, weight: .medium, design: .rounded))
                            .foregroundStyle(dialed.isEmpty ? FruitCallColor.secondary : FruitCallColor.text)
                            .lineLimit(1).minimumScaleFactor(0.45).frame(height: 40)
                            .accessibilityIdentifier("calls.pad.number")
                        if let matching {
                            Button { openDetails(matching) } label: {
                                HStack(spacing: 7) {
                                    FruitCallPortrait(entry: matching, size: 28)
                                    Text(matching.person.name).lineLimit(1)
                                    Image(systemName: "info.circle")
                                }.foregroundStyle(FruitCallColor.darkGreen).frame(height: 44)
                            }.accessibilityIdentifier("calls.pad.match")
                        } else {
                            Text(t("本地模拟通话", "Simulated call")).font(.system(size: 14))
                                .foregroundStyle(FruitCallColor.secondary).frame(height: 44)
                        }
                    }.padding(.horizontal, 8)
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<3, id: \.self) { column in
                                let index = row * 3 + column
                                dialKey(symbols[index], letters: letters[index], size: side)
                            }
                        }
                    }
                    HStack(spacing: 0) {
                        Button(t("清空", "Clear")) { dialed = "" }
                            .frame(maxWidth: .infinity, minHeight: 44).opacity(dialed.isEmpty ? 0 : 1)
                            .disabled(dialed.isEmpty).accessibilityIdentifier("calls.pad.clear")
                        Button {
                            if dialed.isEmpty { dialed = history.recents.first?.digits ?? "" }
                            else { dial(dialed, contact: matching) }
                        } label: {
                            Image(systemName: "phone.fill").font(.system(size: side * 0.4))
                                .frame(width: side, height: side).foregroundStyle(.white)
                                .background(FruitCallColor.green.gradient, in: Circle())
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(dialed.isEmpty && history.recents.isEmpty)
                        .opacity(dialed.isEmpty && history.recents.isEmpty ? 0.5 : 1)
                        .accessibilityLabel(dialed.isEmpty ? t("填入上次号码", "Recall last number") : t("拨打电话", "Call"))
                        .accessibilityIdentifier("calls.pad.call")
                        Button { if !dialed.isEmpty { dialed.removeLast() } } label: {
                            Image(systemName: "delete.left").font(.system(size: 23)).frame(width: 48, height: 48)
                        }
                        .frame(maxWidth: .infinity).opacity(dialed.isEmpty ? 0 : 1).disabled(dialed.isEmpty)
                        .accessibilityLabel(t("退格", "Delete digit")).accessibilityIdentifier("calls.pad.delete")
                    }
                }
                .buttonStyle(.plain).frame(maxWidth: max(0, min(360, bounds.size.width - 20)), minHeight: bounds.size.height)
                .frame(maxWidth: .infinity)
            }
        }
    }

    func dialKey(_ digit: String, letters: String, size: CGFloat) -> some View {
        Button {
            guard dialed.count < 18 else { return }
            dialed.append(contentsOf: digit)
        } label: {
            VStack(spacing: 0) {
                Text(digit).font(.system(size: size * 0.45, weight: .regular, design: .rounded))
                if !letters.isEmpty {
                    Text(letters).font(.system(size: max(9, size * 0.14), weight: .bold)).tracking(1.1)
                }
            }
            .frame(width: size, height: size).background(.white, in: Circle())
            .overlay(Circle().strokeBorder(FruitCallColor.line, lineWidth: 0.8))
        }
        .frame(maxWidth: .infinity).disabled(dialed.count >= 18)
        .accessibilityLabel(digit).accessibilityIdentifier("calls.pad." + digit)
    }
}

// Dialogue is a local simulation. No audio session, microphone or system dialer is used.
private struct FruitActiveCall: View {
    let en: Bool
    let session: FruitCallSession
    let end: () -> Void
    @State private var muted = false
    @State private var speaker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var name: String { session.entry?.person.name ?? fruitCallNumber(session.digits) }
    private func t(_ zh: String, _ english: String) -> String { en ? english : zh }

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            let size = max(77, min(146, height * 0.19))
            VStack(spacing: 0) {
                TimelineView(.periodic(from: session.start, by: 1)) { context in
                    let elapsed = session.duration(at: context.date)
                    let tick = Int(context.date.timeIntervalSince(session.start))
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 8) {
                            Label(t("模拟通话", "Simulated call"), systemImage: "phone.fill")
                                .font(.system(size: 13, weight: .medium))
                                .padding(.vertical, 7).padding(.horizontal, 14)
                                .background(.white.opacity(0.12), in: Capsule())
                            Spacer(minLength: 12)
                            FruitCallPortrait(entry: session.entry, size: size)
                                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1.5))
                                .background {
                                    let pulse = tick.isMultiple(of: 2) && !reduceMotion
                                    Circle().fill(.mint.opacity(0.14)).scaleEffect(pulse ? 1.15 : 1.05)
                                    Circle().stroke(.mint.opacity(0.32)).scaleEffect(pulse ? 1.26 : 1.12)
                                }
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.92), value: tick)
                                .padding(.bottom, 12)
                            Text(name).font(.system(size: 31, weight: .medium)).lineLimit(1)
                                .minimumScaleFactor(0.5).padding(.horizontal, 12).accessibilityAddTraits(.isHeader)
                            if let elapsed {
                                HStack(spacing: 8) {
                                    Circle().fill(.mint).frame(width: 7, height: 7)
                                    Text(t("通话中", "Connected")).accessibilityIdentifier("calls.state")
                                    Text(fruitCallDuration(elapsed)).monospacedDigit().accessibilityIdentifier("calls.timer")
                                }.foregroundStyle(.mint)
                            } else {
                                Text(tick < 1 ? t("正在拨号…", "Dialing…") : t("正在响铃…", "Ringing…"))
                                    .foregroundStyle(.mint).accessibilityIdentifier("calls.state")
                            }
                            Spacer(minLength: 10)
                            captions(elapsed: elapsed, tick: tick)
                            Spacer(minLength: 6)
                        }.frame(minHeight: max(0, height - 150))
                    }
                }
                HStack(spacing: 0) {
                    control(t("静音", "Mute"), icon: muted ? "mic.slash.fill" : "mic.fill", id: "mute", on: muted) {
                        muted.toggle()
                    }
                    control(t("挂断", "End"), icon: "phone.down.fill", id: "hangup", on: false, action: end)
                    control(t("免提", "Speaker"), icon: speaker ? "speaker.wave.3.fill" : "speaker.wave.1.fill",
                            id: "speaker", on: speaker) { speaker.toggle() }
                }.frame(height: 104).padding(.bottom, 14)
            }
            .padding(.top, 12).padding(.horizontal, 18).frame(maxWidth: 480, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .background {
            ZStack {
                LinearGradient(colors: [Color(red: 0.14, green: 0.40, blue: 0.39), Color(red: 0.05, green: 0.10, blue: 0.15)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let entry = session.entry, let image = UIImage(named: entry.person.avatar + ".jpg") {
                    GeometryReader { geo in
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height).clipped().blur(radius: 45)
                    }.opacity(0.38)
                }
                LinearGradient(colors: [.black.opacity(0.14), .black.opacity(0.56)], startPoint: .top, endPoint: .bottom)
            }.ignoresSafeArea(.container)
        }
    }

    private func control(_ text: String, icon: String, id: String, on: Bool, action: @escaping () -> Void) -> some View {
        let hangup = id == "hangup"
        let fill = hangup ? Color.red : (on ? .white : .white.opacity(0.17))
        return Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: hangup ? 29 : 23, weight: .medium))
                    .foregroundStyle(on ? FruitCallColor.text : .white)
                    .frame(width: hangup ? 68 : 60, height: hangup ? 68 : 60)
                    .background(fill, in: Circle()).frame(height: 68)
                Text(text).font(.system(size: 14, weight: .medium))
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("calls." + id)
        .accessibilityValue(hangup ? "" : (on ? t("开", "On") : t("关", "Off")))
    }

    private func captions(elapsed: Int?, tick: Int) -> some View {
        let turn = (elapsed ?? 0) / 4
        let mine = turn % 2 == 1
        let quiet = mine && muted
        let route = speaker ? t("免提", "Speaker") : t("听筒", "Earpiece")
        let label = elapsed == nil ? t("等待接听", "Waiting for answer") : (mine ? t("你", "You") : name)
        return VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: speaker ? "speaker.wave.3.fill" : "ear.fill")
                Text(route)
                if muted { Image(systemName: "mic.slash.fill").foregroundStyle(.orange) }
                Spacer()
                Text(label).lineLimit(1)
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { i in
                        let amplitude = quiet ? 0 : ((reduceMotion ? 0 : tick) + 3 * i) % 7
                        Capsule().fill(quiet ? Color.orange : .mint)
                            .frame(width: 3, height: 3 + CGFloat(amplitude) * (speaker ? 3 : 1.6))
                    }
                }.frame(height: 22).animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: tick)
            }
            .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.83))
            Text(elapsed == nil ? fruitCallNumber(session.digits) : dialogue(turn))
                .font(.system(size: speaker ? 21 : 17, weight: speaker ? .semibold : .regular))
                .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 50)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("calls.caption")
        }
        .padding(.vertical, 12).padding(.horizontal, 16)
        .background(.white.opacity(speaker ? 0.18 : 0.095), in: RoundedRectangle(cornerRadius: 18))
    }

    private func dialogue(_ turn: Int) -> String {
        if muted {
            return turn % 2 == 1 ? t("麦克风已静音", "Your microphone is muted") : t("喂？我听不到你说话。", "Hello? I can’t hear you.")
        }
        if turn == 0 {
            switch session.entry?.id {
            case "nina": return t("我已经到木栈道了。你看见白色小屋了吗？", "I’m on the boardwalk. See the white hut?")
            case "vince": return t("嘿，听见引擎声了吗？副驾还给你留着呢！", "Hear that engine? I saved you the front seat!")
            case "ruby": return t("咖啡好了，这次你绝对猜不到我画了什么。", "Coffee’s ready. Guess what I drew on your cup!")
            case "benny": return t("鱼竿都装船了。码头见？", "The rods are on the boat. Meet at the pier?")
            case "mia": return t("你那张照片印出来特别好看！", "Your photo looks great in print!")
            case "archie": return t("我在车库门口，钥匙还在老地方吗？", "I’m at the garage. Key in the usual spot?")
            case "tracy": return t("刚出门遛狗。听见它叫了吗？", "Just took the dog out. Hear him barking?")
            case "sol": return t("今天海水特别清，要不要来潜水？", "The water is crystal clear. Up for a dive?")
            case "lee": return t("披萨到了，你还有多久？", "The pizza’s here. How far out are you?")
            default: return t("喂，听得清吗？我这边有点吵。", "Hey, can you hear me? It’s loud here.")
            }
        }
        switch turn % 6 {
        case 1: return t("听到了。你现在在哪儿？", "I hear you. Where are you now?")
        case 2: return t("我把位置发到聊么上吧。", "I’ll send you a pin on WhatUp.")
        case 3: return t("行，我刚好有空。", "Sure, I’ve got some time.")
        case 4: return t("等一下，我换个信号好点的地方。", "Hang on. Let me find a better signal.")
        case 5: return t("别急，我还在。", "Take your time. I’m still here.")
        default: return t("现在呢？听得见吗？", "How about now? Can you hear me?")
        }
    }
}
