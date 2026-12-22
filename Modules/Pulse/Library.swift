import SwiftUI

struct Library: View {
    @EnvironmentObject private var journal: Journal
    @Environment(\.dismiss) private var dismiss
    @State private var filter = 0
    @State private var selection: Finding?
    @State private var query = ""
    private let tabs = ["全部", "载具", "地标", "收藏"]
    private var filtered: [Record] {
        journal.records.filter { entry in
            guard
                query.isEmpty
                    || (entry.target.title + entry.target.english + entry.target.category)
                        .localizedCaseInsensitiveContains(query)
            else { return false }
            switch filter {
            case 1: return entry.target.vehicle
            case 2: return !entry.target.vehicle
            case 3: return entry.favorite
            default: return true
            }
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        count(.vehicle)
                        count(.place)
                    }
                    Picker("筛选", selection: $filter) {
                        ForEach(tabs.indices, id: \.self) { Text(tabs[$0]).tag($0) }
                    }.pickerStyle(.segmented)
                    if filtered.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: filter == 3 ? "star" : "viewfinder").font(.largeTitle)
                                .foregroundStyle(Color.lime)
                            Text(query.isEmpty ? (filter == 3 ? "还没有收藏" : "这里还没有扫描记录") : "没有匹配的记录").font(.headline)
                            if query.isEmpty {
                                Text(filter == 3 ? "点结果页的星标，收藏喜欢的目标。" : "长按扫描键，解锁第一张档案。")
                                    .font(.subheadline).foregroundStyle(Color.soft)
                                Button {
                                    dismiss()
                                } label: {
                                    Text("去扫描").font(.headline).padding()
                                }
                            }
                        }.frame(maxWidth: .infinity).padding(.top, 55)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(filtered) { entry in
                                Button {
                                    if let photo = journal.image(for: entry) {
                                        selection = Finding(record: entry, photo: photo)
                                    } else {
                                        journal.error = "缩略图缺失，可长按记录删除。"
                                    }
                                } label: {
                                    JournalRow(entry: entry)
                                }
                                .buttonStyle(Pressed()).accessibilityIdentifier(
                                    entry.origin == .demo ? "sample-" + entry.key : "record-" + entry.id.uuidString
                                )
                                .contextMenu {
                                    Button(role: .destructive) {
                                        journal.remove(entry.id)
                                    } label: {
                                        Label("从图鉴删除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }.padding(.horizontal, 18).padding(.vertical, 16)
            }.background(Color.night).navigationTitle("扫描图鉴")
                .searchable(
                    text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "搜索已收集的目标"
                )
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }.accessibilityIdentifier("doneLibrary")
                    }
                }
                .fullScreenCover(item: $selection) { finding in Report(finding: finding, archived: true) }
                .alert(
                    "图鉴提示",
                    isPresented: Binding(
                        get: { journal.error != nil && selection == nil }, set: { if !$0 { journal.error = nil } })
                ) {
                    Button("知道了") { journal.error = nil }
                } message: {
                    Text(journal.error ?? "")
                }
        }
    }
    private func count(_ kind: Domain) -> some View {
        let total = Catalog.targets.filter { $0.subject == kind }.count
        let n = Set(journal.records.filter { $0.target.subject == kind }.map(\.key)).count
        let tint: Color = kind == .vehicle ? .lime : .aqua
        return VStack(alignment: .leading, spacing: 11) {
            Label(kind.rawValue, systemImage: kind.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(
                tint)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(n)").font(.system(size: 32, weight: .heavy, design: .rounded))
                Text("/ \(total)").font(.system(size: 14, weight: .medium, design: .rounded)).foregroundStyle(
                    Color.soft)
            }
            ProgressView(value: Double(n), total: Double(max(total, 1))).tint(tint)
        }.panel().accessibilityElement(children: .combine)
    }
}

private struct JournalRow: View {
    let entry: Record
    @EnvironmentObject private var journal: Journal
    @State private var thumbnail: UIImage?
    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().scaledToFill()
                } else {
                    Image(systemName: entry.target.subject.symbol)
                }
            }.frame(width: 86, height: 72).clipShape(RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 7) {
                Text(entry.target.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(entry.origin.rawValue)
                    Text(entry.date, format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
                }.font(.caption).foregroundStyle(Color.soft)
            }
            Spacer(minLength: 0)
            if entry.favorite { Image(systemName: "star.fill").foregroundStyle(Color.lime).font(.footnote) }
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.soft)
        }.padding(10).foregroundStyle(.white).background(Color.slate, in: RoundedRectangle(cornerRadius: 18))
            .task(id: entry.id) {
                thumbnail = await journal.image(for: entry)?.byPreparingThumbnail(
                    ofSize: CGSize(width: 240, height: 210))
            }
    }
}

struct Options: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var journal: Journal
    @EnvironmentObject private var nearby: Nearby
    @AppStorage("autosave") private var autosave = true
    @AppStorage("tactile") private var tactile = true
    @AppStorage("preferCamera") private var preferCamera = false
    @AppStorage("nearby") private var nearbyEnabled = false
    @State private var clearing = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("启动时优先打开相机", isOn: $preferCamera).accessibilityIdentifier("preferCamera")
                    Toggle("扫描振感", isOn: $tactile)
                } footer: {
                    Text("先从首页打开一次相机并授予权限。你可以轻点或长按扫描键，按住时向外滑动即可取消。")
                }
                Section {
                    Toggle("附近地标提示", isOn: $nearbyEnabled)
                    if nearbyEnabled && nearby.denied, let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("在系统设置中允许使用位置", destination: url)
                    }
                } footer: {
                    Text("仅在相机取景时查找 2 公里内的图鉴地标。使用内置的 \(NearbyPoint.places.count) 处参考坐标，长城以八达岭为准。位置不会上传或保存。")
                }
                Section {
                    Toggle("自动存入图鉴", isOn: $autosave).accessibilityIdentifier("autosave")
                    Button("清空图鉴（\(journal.records.count)）", role: .destructive) { clearing = true }.disabled(
                        journal.records.isEmpty)
                } header: {
                    Text("本机记录")
                } footer: {
                    Text("仅在本机保留识别结果与取景缩略图。超过 200 条时优先移除最早的未收藏记录。关闭自动保存后，仍可点星标保存单次结果。")
                }
                Section("使用提示") {
                    tip("viewfinder", "取景", "让一辆车或一处地标完整入框。相册照片可以放大后拖动调整。左右滑动可切换示例。")
                    tip(
                        "cpu", "离线识别",
                        "内置 \(Catalog.targets.filter{$0.code == "v"}.count) 个车系、\(Catalog.targets.filter{$0.code == "p"}.count) 处地标及通用分类。相似外观或库外目标可能误判，点「校正」可以更正记录。示例使用预设档案。"
                    )
                    tip("gamecontroller", "模拟数据", "估值、车锁、警报器、追踪器均为娱乐设定。车系参数为代表版本，可能与实车不同。")
                }
                Section {
                    NavigationLink("模型与素材来源") {
                        ScrollView {
                            Text(
                                (Bundle.main.url(forResource: "Credits", withExtension: "txt").flatMap {
                                    try? String(contentsOf: $0, encoding: .utf8)
                                }) ?? ""
                            )
                            .font(.footnote).lineSpacing(5).textSelection(.enabled).padding()
                        }.navigationTitle("来源与许可").navigationBarTitleDisplayMode(.inline)
                    }
                    LabeledContent("AI爽窥", value: "1.0")
                }
            }.navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
                .tint(Color(red: 0.34, green: 0.76, blue: 0.19))
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }.tint(.lime).accessibilityIdentifier("doneOptions")
                    }
                }
                .confirmationDialog("清空图鉴会同时删除收藏和缩略图。", isPresented: $clearing, titleVisibility: .visible) {
                    Button("确认清空", role: .destructive) { journal.clear() }
                    Button("取消", role: .cancel) {}
                }
        }
    }
    private func tip(_ symbol: String, _ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: symbol).font(.subheadline.bold()).foregroundStyle(Color.lime)
            Text(body).font(.footnote).lineSpacing(3).foregroundStyle(Color.soft)
        }.padding(.vertical, 5)
    }
}
