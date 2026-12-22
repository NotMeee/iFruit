import Foundation

// All amounts use whole, fictional dollars. No network or financial APIs.
let largestAmount = 999_999_999

func dollars(_ number: Int) -> String {
    let formatted = number.magnitude.formatted(.number.locale(Locale(identifier: "en_US")))
    return (number < 0 ? "−$" : "$") + formatted
}

func brief(_ number: Int) -> String {
    if number >= 1_000_000 && number % 1_000_000 == 0 { return "$\(number / 1_000_000)M" }
    if number >= 1000 && number % 1000 == 0 { return "$\(number / 1000)K" }
    return dollars(number)
}

enum Tier: Int, Codable, CaseIterable {
    case standard, silver, gold, premium
    var cap: Int { [15_000, 100_000, 500_000, 2_000_000][rawValue] }
    var word: String { ["Standard", "Silver", "Gold", "Premium"][rawValue] }
    func label(_ en: Bool) -> String { en ? word : ["标准", "白银", "黄金", "黑卡"][rawValue] }
}

enum Account: String, Hashable { case checking, savings }

struct Member: Codable, Equatable {
    var name: String
    var picture: Data?
    var checking = 100
    var cash = 600
    var tier: Tier = .standard
    var cap = 15_000
    var frozen = false
    var visibleBalance: Int { frozen ? 0 : checking }
}

enum Movement: String, Codable, CaseIterable, Hashable {
    case send, receive, save, deposit, withdraw, interest, bonus, savingsOut

    func label(_ en: Bool) -> String {
        switch self {
        case .send: return en ? "Payment" : "付款"
        case .receive: return en ? "Received" : "收款"
        case .save: return en ? "Buck Yourself" : "元交自己"
        case .deposit: return en ? "ATM Deposit" : "ATM 存款"
        case .withdraw: return en ? "ATM Withdrawal" : "ATM 取款"
        case .interest: return en ? "Savings Interest" : "储蓄利息"
        case .bonus: return en ? "Reward" : "奖励金"
        case .savingsOut: return en ? "Adjustment" : "储蓄调减"
        }
    }
    var checkingFactor: Int {
        switch self {
        case .receive, .deposit, .bonus: return 1
        case .save, .withdraw, .send: return -1
        default: return 0
        }
    }
    var cashFactor: Int { self == .withdraw ? 1 : self == .deposit ? -1 : 0 }
    var savingsFactor: Int { self == .save || self == .interest ? 1 : self == .savingsOut ? -1 : 0 }
    var canQueue: Bool { self == .receive || self == .bonus }
    func factor(for account: Account) -> Int { account == .savings ? savingsFactor : checkingFactor }
}

struct Entry: Codable, Equatable, Identifiable, Hashable {
    var id = UUID()
    var owner: Int
    var date = Date()
    var kind: Movement
    var amount: Int
    var title = ""
    var note = ""
    var pending = false
    func displayName(_ en: Bool) -> String { title.isEmpty ? kind.label(en) : title }
}

struct MoneyError: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}

struct Receipt: Equatable {
    let entry: Entry
    let interest: Int
    let released: Int
}

struct Ledger: Codable, Equatable {
    var properties = Set<String>()
    static let goals = [5_000, 100_000, 500_000, 1_000_000, 2_000_000]
    static let awards = [2_000, 20_000, 100_000, 200_000, 200_000]
    var members = [Member(name: "Leo"), Member(name: "Mia")]
    var active = 0
    var savings = 0
    var customGoal: Int?
    var rewarded = Set<Int>()
    var autoInterest = true
    var english = false
    var haptic = true
    var destination = 0
    var records: [Entry] = []

    var holder: Member {
        get { members[active] }
        set { members[active] = newValue }
    }
    var ceiling: Int { max(Self.goals.last!, customGoal ?? 0) }
    var nextGoal: Int {
        if let customGoal, customGoal > savings { return customGoal }
        return Self.goals.first { $0 > savings } ?? ceiling
    }
    var level: Int { Self.goals.filter { savings >= $0 }.count }
    var stageName: String {
        (english
            ? ["Buckin’ Broke", "Bucked Dry", "Buckin’ Better", "Big Bucks", "Buckin’ Loaded", "Rich as Buck"]
            : ["一元不值", "元气不足", "略有元余", "元气满满", "财元广进", "腰缠万元"])[level]
    }
    var progressLabel: String {
        if savings >= ceiling { return t("已达最高储蓄目标", "All goals reached") }
        let left = dollars(nextGoal - savings)
        return t("距离下个目标还差 \(left)", "\(left) to next goal")
    }
    var pending: Int { records.lazy.filter { $0.pending && $0.owner == active }.reduce(0) { $0 + $1.amount } }
    func t(_ cn: String, _ en: String) -> String { english ? en : cn }

    static func sample(_ tier: Tier = .standard, english: Bool = false) -> Ledger {
        var book = Ledger()
        book.english = english
        let i = tier.rawValue
        book.savings = [0, 7_000, 125_000, 9_000][i]
        for n in book.members.indices {
            book.members[n].tier = tier
            book.members[n].cap = tier.cap
            book.members[n].cash = [600, 1_470, 4_800, 7_350][i]
            let balance = n == 0 ? [100, 12_450, 86_920, 205_325][i] : [100, 3_450, 35_200, 116_870][i]
            book.members[n].checking = balance
            let saved = n == 0 ? book.savings : 0
            let welcome = Entry(
                owner: n, date: Date().addingTimeInterval(-86_400), kind: .bonus, amount: 100,
                title: book.t("元交欢迎金", "BuckMe Welcome Bonus"))
            book.records.append(welcome)
            if i > 0 {
                book.records.append(
                    Entry(
                        owner: n, date: Date().addingTimeInterval(-25_600), kind: .receive,
                        amount: balance + saved + 150, title: "Ocean Garage", note: book.t("工作报酬", "Job payout")))
                book.records.append(
                    Entry(
                        owner: n, date: Date().addingTimeInterval(-8_200), kind: .send,
                        amount: 250, title: "Coastal Motors", note: book.t("维修", "Repairs")))
                if saved > 0 {
                    book.records.append(
                        Entry(owner: n, date: Date().addingTimeInterval(-1_200), kind: .save, amount: saved))
                }
            }
        }
        book.markReached()
        book.sortHistory()
        return book
    }

    func history(_ account: Account) -> [Entry] {
        records.filter { $0.kind.factor(for: account) != 0 && (account == .savings || $0.owner == active) }
    }

    mutating func markReached() {
        rewarded.formUnion(Self.goals.indices.filter { savings >= Self.goals[$0] })
    }
    mutating func sortHistory() { records.sort { $0.date > $1.date } }

    func maximum(_ kind: Movement) -> Int {
        switch kind {
        case .deposit: return min(holder.cash, holder.cap - holder.checking)
        case .withdraw: return min(holder.checking, largestAmount - holder.cash)
        case .save: return min(holder.checking, ceiling - savings)
        case .send: return holder.checking
        case .receive, .bonus: return largestAmount
        case .interest: return ceiling - savings
        case .savingsOut: return savings
        }
    }
    func minimum(_ kind: Movement) -> Int { kind == .save ? max(1, min(100, ceiling - savings)) : 1 }
    func problem(_ kind: Movement, amount: Int) -> String? {
        if holder.frozen && !kind.canQueue {
            return t("活期账户已冻结，请在模拟数据中解冻。", "Unfreeze your account in Edit Data first.")
        }
        if kind == .save && savings >= ceiling { return t("家庭储蓄已达上限。", "Family Savings is full.") }
        if amount < minimum(kind) { return t("最低金额为 ", "Minimum amount is ") + dollars(minimum(kind)) }
        guard amount > maximum(kind) else { return nil }
        if kind == .deposit && holder.cash < amount { return t("随身现金不足。", "Not enough cash.") }
        if kind == .save && savings + amount > ceiling { return t("超过家庭储蓄上限。", "Over your savings limit.") }
        if kind.checkingFactor < 0 && amount > holder.checking {
            return t("活期账户余额不足。", "Not enough money in Checking.")
        }
        return t("超过可用额度。", "Over the available limit.")
    }

    // An incoming payment is kept whole until there is room for all of it.
    @discardableResult mutating func settle() -> Int {
        var released = 0
        for i in records.indices.reversed() where records[i].pending {
            let entry = records[i]
            let m = members[entry.owner]
            guard !m.frozen, entry.kind.canQueue, entry.amount <= m.cap - m.checking else { continue }
            records[i].pending = false
            members[entry.owner].checking += entry.amount
            if entry.owner == active { released += entry.amount }
        }
        return released
    }
    private mutating func apply(_ entry: Entry, times: Int = 1) {
        guard !entry.pending else { return }
        let delta = entry.amount * times
        members[entry.owner].checking += entry.kind.checkingFactor * delta
        members[entry.owner].cash += entry.kind.cashFactor * delta
        savings += entry.kind.savingsFactor * delta
    }
    private mutating func post(_ entry: Entry) -> Entry {
        var e = entry
        let m = members[entry.owner]
        e.pending = e.kind.canQueue && (m.frozen || e.amount > m.cap - m.checking)
        apply(e)
        records.insert(e, at: 0)
        return e
    }

    @discardableResult mutating func move(_ kind: Movement, amount: Int, title: String = "", note: String = "")
        throws -> Receipt
    {
        guard [.deposit, .withdraw, .send, .receive, .save].contains(kind), (1...largestAmount).contains(amount)
        else { throw MoneyError(t("请输入有效金额。", "Enter a valid amount.")) }
        if let problem = problem(kind, amount: amount) { throw MoneyError(problem) }
        var next = self
        let e = next.post(Entry(owner: active, kind: kind, amount: amount, title: title, note: note))
        var interest = 0
        if kind == .save {
            for i in Self.goals.indices where next.savings >= Self.goals[i] && !next.rewarded.contains(i) {
                next.rewarded.insert(i)
                guard autoInterest else { continue }
                let last = i == Self.goals.count - 1
                let award = last ? Self.awards[i] : min(Self.awards[i], ceiling - next.savings)
                guard award > 0 else { continue }
                _ = next.post(
                    Entry(
                        owner: active, kind: last ? .bonus : .interest, amount: award,
                        title: t("储蓄达标奖励", "Savings Reward"), note: dollars(Self.goals[i])))
                interest += award
            }
        }
        let released = next.settle()
        next.sortHistory()
        try next.validate()
        self = next
        return Receipt(entry: e, interest: interest, released: released)
    }

    // Edit or remove one event. A savings transfer is a single event in both histories.
    mutating func edit(old: Entry?, new: Entry?, adjust: Bool) throws {
        var next = self
        if let old {
            guard let index = next.records.firstIndex(where: { $0.id == old.id }) else {
                throw MoneyError(t("记录已删除。", "Record already removed."))
            }
            let stored = next.records.remove(at: index)
            if adjust { next.apply(stored, times: -1) }
        }
        if let new {
            guard (1...largestAmount).contains(new.amount), members.indices.contains(new.owner) else {
                throw MoneyError(t("请输入有效金额。", "Enter a valid amount."))
            }
            if adjust { _ = next.post(new) } else { next.records.insert(new, at: 0) }
        }
        next.sortHistory()
        if adjust {
            next.markReached()
            next.settle()
        }
        try next.validate()
        self = next
    }

    func validate() throws {
        guard members.count == 2, members.indices.contains(active), (0...2).contains(destination),
            records.allSatisfy({
                members.indices.contains($0.owner) && (1...largestAmount).contains($0.amount)
                    && (!$0.pending || $0.kind.canQueue)
            })
        else { throw MoneyError(t("账户或流水数据有误。", "Invalid account or record.")) }
        for m in members {
            guard !m.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MoneyError(t("请填写成员姓名。", "Enter a member name."))
            }
            guard (1...largestAmount).contains(m.cap), (0...m.cap).contains(m.checking),
                (0...largestAmount).contains(m.cash)
            else {
                throw MoneyError(
                    t(
                        "请检查余额和上限。余额不能为负数，活期余额不可超过限额。",
                        "Check balances and limits. Balances must be nonnegative and within limits."))
            }
        }
        guard (1...largestAmount).contains(customGoal ?? 1), (0...ceiling).contains(savings) else {
            throw MoneyError(
                t(
                    "请检查储蓄金额和目标。超过 $2M 时请同时调高自定义目标。",
                    "Check your savings and goal. Raise the custom goal for savings above $2M."))
        }
    }
}
