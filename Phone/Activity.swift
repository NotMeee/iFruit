import SwiftUI

private enum WorkoutMetric: String, CaseIterable, Codable {
    case strength, cardio, focus, posture, calories

    var color: Color {
        switch self {
        case .strength: return Color(red: 1, green: 0.69, blue: 0.8)
        case .cardio: return Color(red: 0.57, green: 1, blue: 0.86)
        case .focus: return Color(red: 0.77, green: 0.6, blue: 1)
        case .posture: return Color(red: 0.52, green: 0.77, blue: 1)
        case .calories: return Color(red: 1, green: 0.75, blue: 0.43)
        }
    }

    var icon: String {
        switch self {
        case .strength: return "heart.fill"
        case .cardio: return "bolt.fill"
        case .focus: return "eye.fill"
        case .posture: return "figure.stand"
        case .calories: return "flame.fill"
        }
    }

    func title(_ en: Bool) -> String {
        switch self {
        case .strength: return en ? "Strength Workout" : "力量训练"
        case .cardio: return en ? "Cardio Workout" : "有氧训练"
        case .focus: return en ? "Focus" : "专注"
        case .posture: return en ? "Physique" : "体态"
        case .calories: return en ? "Calories" : "卡路里"
        }
    }

    func session(_ en: Bool) -> String {
        switch self {
        case .strength: return en ? "Weights" : "举重"
        case .cardio, .calories: return en ? "Beach run" : "沙滩跑"
        case .focus: return en ? "Target practice" : "专注练习"
        case .posture: return en ? "Balance drill" : "平衡练习"
        }
    }

    var cost: (fuel: Int, window: Int, xp: Int) {
        switch self {
        case .strength: return (180, 26, 34)
        case .cardio, .calories: return (240, 28, 30)
        case .focus: return (60, 16, 20)
        case .posture: return (120, 20, 25)
        }
    }
}

private enum WorkoutAction: String, Codable, CaseIterable {
    case train, meal, recover

    var symbol: String {
        switch self {
        case .train: return "figure.run"
        case .meal: return "fork.knife"
        case .recover: return "moon.zzz.fill"
        }
    }

    func title(_ en: Bool, metric: WorkoutMetric) -> String {
        switch self {
        case .train: return (en ? "Train · " : "训练 · ") + metric.session(en)
        case .meal: return en ? "Meal" : "进餐"
        case .recover: return en ? "Recovery" : "恢复"
        }
    }
}

private struct WorkoutEntry: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    let action: WorkoutAction
    let metric: WorkoutMetric
    let amount: Int
    let newLevel: Int?

    func result(_ en: Bool) -> String {
        switch action {
        case .train:
            if amount == 0 { return (en ? "Level 4/4" : "等级 4/4") + "  ·  −\(metric.cost.fuel) kcal" }
            let level = newLevel.map { en ? "  ·  Level \($0)" : "  ·  升至 \($0) 级" } ?? ""
            return "+\(amount) XP  ·  −\(metric.cost.fuel) kcal" + level
        case .meal: return "+\(amount) kcal"
        case .recover: return en ? "All workout windows restored" : "所有训练窗口均已恢复"
        }
    }
}

private struct TrainingLog: Codable {
    static let maxFuel = 2400
    static let mealFuel = 600
    static let maxXP = 400
    private var scores: [WorkoutMetric: Int] = [.strength: 166, .cardio: 34, .focus: 8, .posture: 120]
    private var readiness: [WorkoutMetric: Int] = [.strength: 44, .cardio: 80, .focus: 52, .posture: 62]
    private(set) var fuel = 840
    private(set) var entries = [WorkoutEntry]()

    static func load(_ data: Data) -> TrainingLog {
        (try? JSONDecoder().decode(TrainingLog.self, from: data)) ?? TrainingLog()
    }

    private var tired: Bool { readiness.values.contains { $0 < 45 } }
    private var hungry: Bool { fuel < 1000 }
    var ready: Bool { !tired && !hungry }

    func status(_ en: Bool) -> String {
        switch (tired, hungry) {
        case (true, true): return en ? "Tired & Hungry" : "疲惫且饥饿"
        case (true, false): return en ? "Tired" : "疲惫"
        case (false, true): return en ? "Hungry" : "饥饿"
        case (false, false): return en ? "Ready to train" : "状态良好"
        }
    }

    func window(_ metric: WorkoutMetric) -> Int {
        if metric == .calories {
            return readiness.values.reduce(0, +) / max(1, readiness.count)
        }
        return readiness[metric, default: 0]
    }

    private func level(_ metric: WorkoutMetric) -> Int {
        min(4, scores[metric, default: 0] / 100 + 1)
    }

    func progress(_ metric: WorkoutMetric) -> Double {
        if metric == .calories { return Double(fuel) / Double(Self.maxFuel) }
        let points = scores[metric, default: 0]
        return points == Self.maxXP ? 1 : Double(points % 100) / 100
    }

    func summary(_ metric: WorkoutMetric, en: Bool) -> String {
        if metric == .calories { return "\(fuel) / \(Self.maxFuel) kcal" }
        return (en ? "Level " : "等级 ") + "\(level(metric))/4"
    }

    func available(_ action: WorkoutAction, metric: WorkoutMetric) -> Bool {
        switch action {
        case .train:
            return metric != .calories && fuel >= metric.cost.fuel && window(metric) >= metric.cost.window
        case .meal: return fuel < Self.maxFuel
        case .recover: return readiness.values.contains { $0 < 100 }
        }
    }

    private func reward(_ metric: WorkoutMetric) -> Int {
        min(Self.maxXP - scores[metric, default: 0], metric.cost.xp)
    }

    func effect(_ action: WorkoutAction, metric: WorkoutMetric, en: Bool) -> String {
        switch action {
        case .train:
            if fuel < metric.cost.fuel { return en ? "Low fuel · Meal available" : "热量不足，可模拟进餐" }
            if window(metric) < metric.cost.window { return en ? "Window closed · Recovery available" : "训练窗口已关闭，可模拟恢复" }
            let cost = metric.cost
            let gain = reward(metric) == 0 ? (en ? "Max level" : "已满级") : "+\(reward(metric)) XP"
            return gain + "  ·  −\(cost.fuel) kcal  ·  −\(cost.window)%" + (en ? " window" : " 窗口")
        case .meal:
            if fuel == Self.maxFuel { return en ? "Fuel full" : "热量已满" }
            return "+\(min(Self.maxFuel - fuel, Self.mealFuel)) kcal"
        case .recover:
            return available(action, metric: metric) ? (en ? "Refill all workout windows" : "补满所有训练窗口")
                                                     : (en ? "Fully rested" : "已充分恢复")
        }
    }

    mutating func simulate(_ action: WorkoutAction, metric: WorkoutMetric) {
        guard available(action, metric: metric) else { return }
        let amount: Int
        var newLevel: Int?
        switch action {
        case .train:
            let oldLevel = level(metric)
            amount = reward(metric)
            scores[metric, default: 0] += amount
            readiness[metric, default: 0] -= metric.cost.window
            fuel -= metric.cost.fuel
            if level(metric) > oldLevel { newLevel = level(metric) }
        case .meal:
            amount = min(Self.mealFuel, Self.maxFuel - fuel)
            fuel += amount
        case .recover:
            amount = 0
            readiness = readiness.mapValues { _ in 100 }
        }
        entries.insert(WorkoutEntry(action: action, metric: metric, amount: amount, newLevel: newLevel), at: 0)
        entries = Array(entries.prefix(12))
    }
}

private let trainingSurface = Color(red: 0.08, green: 0.08, blue: 0.095)

struct FruitFitness: View {
    let en: Bool
    let owner: String
    @AppStorage("ifruit.fitness.log") private var data = Data()
    @State private var selected: WorkoutMetric = .strength

    var body: some View {
        let log = TrainingLog.load(data)
        NavigationStack {
            VStack(spacing: 0) {
                ownerBar(log)
                dashboard(log)
            }
            .background(trainingSurface.ignoresSafeArea())
            .navigationTitle(en ? "Fitness" : "健身")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: WorkoutMetric.self) { metric in
                WorkoutDetail(en: en, metric: metric, data: $data)
                    .onAppear { selected = metric }
            }
        }
        .tint(.white)
        .environment(\.colorScheme, .dark)
    }

    private func dashboard(_ log: TrainingLog) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Text(en ? "Fitness" : "健身").font(.body.weight(.medium))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text(en ? "Simulation" : "本机模拟")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                ForEach(WorkoutMetric.allCases, id: \.self) { metric in
                    tile(for: metric, log: log)
                }
                SimulationNote(en: en)
            }
            .padding(14).frame(maxWidth: 600)
        }
        .accessibilityIdentifier("fitness.list")
    }

    private func tile(for metric: WorkoutMetric, log: TrainingLog) -> some View {
        let summary = log.summary(metric, en: en)
        let window = windowName(metric, en)
        return NavigationLink(value: metric) {
            WorkoutCard(en: en, metric: metric, log: log, selected: selected == metric)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(metric.title(en))
        .accessibilityValue("\(summary), \(window) \(log.window(metric))%")
        .accessibilityIdentifier("fitness.\(metric.rawValue)")
    }

    private func ownerBar(_ log: TrainingLog) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(owner).font(.headline).lineLimit(1)
                Text(log.status(en)).font(.body.weight(.medium))
                    .foregroundStyle(log.ready ? WorkoutMetric.cardio.color : Color(red: 1, green: 0.36, blue: 0.44))
                    .accessibilityIdentifier("fitness.status")
            }
            Spacer()
            WorkoutAvatar(owner: owner)
        }
        .padding(.horizontal, 19).padding(.vertical, 12)
        .background(Color.black)
    }
}

private struct WorkoutAvatar: View {
    private struct Profile: Decodable { let portrait: String }
    @AppStorage("ifruit.system.prefs") private var preferences = Data()
    let owner: String

    var body: some View {
        let portrait = (try? JSONDecoder().decode(Profile.self, from: preferences))?.portrait ?? "portrait0"
        ZStack {
            if let image = UIImage(named: portrait + ".jpg", in: .main, compatibleWith: nil) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [.indigo, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(String(owner.prefix(1)).uppercased()).font(.headline)
            }
        }
        .frame(width: 44, height: 44).clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.34), lineWidth: 1.5))
        .accessibilityHidden(true)
    }
}

private func windowName(_ metric: WorkoutMetric, _ en: Bool) -> String {
    metric == .calories ? (en ? "Average readiness" : "平均训练储备") : (en ? "Workout window" : "训练窗口")
}

private struct WorkoutCard: View {
    let en: Bool
    let metric: WorkoutMetric
    let log: TrainingLog
    let selected: Bool
    var showsProgress = false

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: 13, style: .continuous)
        VStack(spacing: 13) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(metric.title(en))
                        .font(.headline).foregroundStyle(metric.color)
                        .multilineTextAlignment(.leading)
                    Text(log.summary(metric, en: en))
                        .font(.body).foregroundStyle(.white.opacity(0.88))
                    if showsProgress && metric != .calories {
                        Text("\(Int((log.progress(metric) * 100).rounded())) / 100 XP")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                ring
            }
            .padding(.horizontal, 4).padding(.top, 4)
            window
        }
        .padding(14)
        .background(Color.black, in: outline)
        .overlay(outline.strokeBorder(selected ? .white.opacity(0.86) : .clear, lineWidth: 1.5))
        .contentShape(outline)
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(metric.color.opacity(0.23), lineWidth: 8)
            Circle().trim(from: 0, to: log.progress(metric))
                .stroke(metric.color, style: StrokeStyle(lineWidth: 8, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            Rectangle().fill(.white).frame(width: 2, height: 11).offset(y: -36)
            Image(systemName: metric.icon).font(.title2.bold()).foregroundStyle(metric.color)
        }
        .frame(width: 72, height: 72).padding(5)
        .accessibilityHidden(true)
    }

    private var window: some View {
        let value = log.window(metric)
        return VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text(windowName(metric, en)).font(.body.weight(.medium))
                Spacer(minLength: 0)
                Text("\(value)%").font(.caption.weight(.semibold)).monospacedDigit()
                Image(systemName: "hourglass").font(.subheadline)
            }
            .foregroundStyle(metric.color)
            GeometryReader { proxy in
                Capsule().fill(Color.black.opacity(0.82))
                    .overlay(alignment: .leading) {
                        Capsule().fill(metric.color).frame(width: proxy.size.width * CGFloat(value) / 100)
                    }
            }
            .frame(height: 10)
        }
        .padding(13)
        .background(metric.color.opacity(0.135), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct SimulationNote: View {
    let en: Bool

    var body: some View {
        Text(en ? "Fictional stats only. No health data is used. These figures are not health advice."
                : "仅模拟角色状态，不读取真实健康数据，数值不构成健康建议。")
            .font(.footnote).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).padding(.vertical, 6)
    }
}

private struct WorkoutDetail: View {
    let en: Bool
    let metric: WorkoutMetric
    @Binding var data: Data
    @State private var resultID: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // The fuel page offers the same run as Cardio and charges exactly once.
    private var sessionMetric: WorkoutMetric { metric == .calories ? .cardio : metric }

    var body: some View {
        let log = TrainingLog.load(data)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                WorkoutCard(en: en, metric: metric, log: log, selected: false, showsProgress: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("fitness.progress")
                HStack {
                    Text(en ? "Simulation" : "模拟操作").font(.headline)
                    Spacer()
                    Label("\(log.fuel) kcal", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(WorkoutMetric.calories.color)
                        .accessibilityIdentifier("fitness.fuel")
                }
                .padding(.horizontal, 4)
                VStack(spacing: 0) {
                    ForEach(WorkoutAction.allCases, id: \.self) { action in
                        if action != .train { Divider().padding(.leading, 58) }
                        actionRow(action, log: log)
                    }
                }
                .background(.black, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                if let last = log.entries.first, last.id == resultID {
                    HStack(spacing: 9) {
                        Image(systemName: "checkmark.circle.fill")
                        Text(last.action.title(en, metric: last.metric) + "  ·  " + last.result(en))
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.horizontal, 4)
                    .foregroundStyle(WorkoutMetric.cardio.color)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("fitness.result")
                }
                SimulationNote(en: en)
                if !log.entries.isEmpty { recentActivity(log.entries) }
            }
            .padding(14).frame(maxWidth: 600)
        }
        .background(trainingSurface.ignoresSafeArea())
        .navigationTitle(metric.title(en))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .accessibilityIdentifier("fitness.detail.\(metric.rawValue)")
    }

    private func actionRow(_ action: WorkoutAction, log: TrainingLog) -> some View {
        let enabled = log.available(action, metric: sessionMetric)
        let title = action.title(en, metric: sessionMetric)
        let effect = log.effect(action, metric: sessionMetric, en: en)
        return Button { perform(action) } label: {
            HStack(spacing: 12) {
                Image(systemName: action.symbol).font(.headline)
                    .foregroundStyle(metric.color)
                    .frame(width: 34, height: 34)
                    .background(metric.color.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.medium))
                    Text(effect).font(.caption).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: enabled ? "play.fill" : "lock.fill").font(.footnote).foregroundStyle(metric.color)
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.65)
        .accessibilityLabel(title).accessibilityValue(effect)
        .accessibilityIdentifier("fitness.\(action.rawValue)")
    }

    private func perform(_ action: WorkoutAction) {
        var log = TrainingLog.load(data)
        log.simulate(action, metric: sessionMetric)
        guard let updated = try? JSONEncoder().encode(log) else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.32)) {
            resultID = log.entries.first?.id
            data = updated
        }
    }

    private func recentActivity(_ entries: [WorkoutEntry]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(en ? "Recent activity" : "近期记录").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(entries) { entry in
                Divider()
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: entry.action.symbol).foregroundStyle(entry.metric.color)
                        .font(.body.weight(.medium)).frame(width: 24)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.action.title(en, metric: entry.metric)).font(.subheadline.weight(.medium))
                        Text(entry.result(en)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 2)
                    Text(entry.date, format: .dateTime.month(.defaultDigits).day().hour().minute())
                        .font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 4)
        .environment(\.locale, Locale(identifier: en ? "en_US" : "zh_CN"))
    }
}
