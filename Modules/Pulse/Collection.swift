import SwiftUI

enum Domain: String, CaseIterable, Identifiable {
    case all = "自动"
    case vehicle = "载具"
    case place = "地标"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .all: return "viewfinder"
        case .vehicle: return "car.fill"
        case .place: return "building.columns.fill"
        }
    }
}

struct Target: Identifiable {
    let id: String
    let code: String
    let english: String
    let title: String
    let category: String
    let feature: String
    let type: String
    let price: Int
    let story: String
    var isGeneric: Bool { code == "V" || code == "P" }
    var subject: Domain { code.lowercased() == "v" ? .vehicle : .place }
    var vehicle: Bool { subject == .vehicle }
    var isNegative: Bool { code == "x" }
    var attributes: [(String, String)] {
        if isGeneric { return [("识别类型", title), ("类别", category)] }
        let label = feature.hasSuffix("米") ? "高度" : "年代"
        if vehicle { return [("级别", category), ("动力", feature), ("驱动", type)] }
        return [("所在地", category), (label, feature), ("类型", type)]
    }

    // A game profile belongs to a catalog entry, never to a real car or its owner.
    var profile: [(String, String, String)] {
        let number = id.utf8.reduce(19) { ($0 * 31 + Int($1)) % 10007 }
        let locked = number % 4 != 0
        let alarm = (number / 4) % 3 != 0
        let tracker = ["无", "普通", "高级"][(number / 12) % 3]
        return [
            (locked ? "lock.fill" : "lock.open.fill", "车锁", locked ? "已上锁" : "未上锁"),
            (alarm ? "bell.badge.fill" : "bell.slash.fill", "警报器", alarm ? "已安装" : "无"),
            ("dot.radiowaves.left.and.right", "追踪器", tracker),
        ]
    }
}

enum Catalog {
    static let labels: [Target] = {
        guard let url = Bundle.main.url(forResource: "Targets", withExtension: "txt"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return text.split(whereSeparator: \.isNewline).compactMap { line in
            var p = line.split(separator: "|").map(String.init)
            if p.count == 4, p[1] == "x" { p += ["", "", "", "0", ""] }
            guard p.count == 9, let value = Int(p[7]) else { return nil }
            return Target(
                id: p[0], code: p[1], english: p[2], title: p[3], category: p[4],
                feature: p[5], type: p[6], price: value, story: p[8])
        }
    }()
    static let targets = labels.filter { !$0.isNegative }
    static let byID = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0) })
    static let samples = [("StreetCoast", "amg"), ("Sky", "empire"), ("Classic", "continental")]
    static let fallback = Target(
        id: "unknown", code: "P", english: "", title: "未知目标", category: "—",
        feature: "—", type: "—", price: 0, story: "可以重新扫描此目标。")
}

enum Origin: String, Codable {
    case demo = "示例"
    case camera = "相机"
    case photo = "相册"
}

struct Record: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var key: String
    var origin: Origin
    var candidates: [String] = []
    var favorite = false
    var corrected = false
    var target: Target { Catalog.byID[key] ?? Catalog.fallback }
    var method: String {
        if corrected { return "手动确认" }
        if origin == .demo { return "示例档案" }
        return target.isGeneric ? "类别识别" : "AI 推测"
    }
}

struct Finding: Identifiable {
    var id: UUID { record.id }
    var record: Record
    let photo: UIImage
}

@MainActor
final class Journal: ObservableObject {
    @Published private(set) var records: [Record] = []
    @Published var error: String?
    private let directory: URL
    private var index: URL { directory.appendingPathComponent("index.json") }
    private func imageURL(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString + ".jpg") }

    init() {
        let fm = FileManager.default
        var dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(
            "Scans", isDirectory: true)
        directory = dir
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? dir.setResourceValues(values)
            if fm.fileExists(atPath: index.path) {
                records = try JSONDecoder().decode([Record].self, from: Data(contentsOf: index))
            }
        } catch { self.error = "图鉴读取失败，请检查手机储存空间。" }
    }

    func image(for entry: Record) -> UIImage? { UIImage(contentsOfFile: imageURL(entry.id).path) }
    func contains(_ id: UUID) -> Bool { records.contains { $0.id == id } }
    @discardableResult private func commit(_ list: [Record]) -> Bool {
        do {
            try JSONEncoder().encode(list).write(to: index, options: [.atomic, .completeFileProtection])
            let retained = Set(list.map(\.id))
            for old in records where !retained.contains(old.id) {
                try? FileManager.default.removeItem(at: imageURL(old.id))
            }
            records = list
            return true
        } catch {
            self.error = "未能更新本机图鉴，请检查剩余空间。"
            return false
        }
    }
    func remove(_ id: UUID) { commit(records.filter { $0.id != id }) }
    func clear() { commit([]) }
    @discardableResult func store(_ finding: Finding) -> Bool {
        let entry = finding.record
        var next = records
        if let i = next.firstIndex(where: { $0.id == entry.id }) {
            if entry.date > next[i].date {
                next.remove(at: i)
                next.insert(entry, at: 0)
            } else {
                next[i] = entry
            }
            return commit(next)
        }
        guard let data = finding.photo.jpegData(compressionQuality: 0.8) else {
            error = "无法保存缩略图。"
            return false
        }
        do { try data.write(to: imageURL(entry.id), options: [.atomic, .completeFileProtection]) } catch {
            self.error = "无法保存缩略图，请检查剩余空间。"
            return false
        }
        next.insert(entry, at: 0)
        if next.count > 200, let oldest = next.lastIndex(where: { !$0.favorite && $0.id != entry.id }) {
            next.remove(at: oldest)
        }
        if !commit(next) {
            try? FileManager.default.removeItem(at: imageURL(entry.id))
            return false
        }
        return true
    }
}
