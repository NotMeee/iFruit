import SwiftUI

struct Report: View {
    @EnvironmentObject private var journal: Journal
    @Environment(\.dismiss) private var dismiss
    @State private var finding: Finding
    @State private var edit = false
    @State private var share: Poster?
    @State private var removing = false
    let archived: Bool
    init(finding: Finding, archived: Bool) {
        _finding = State(initialValue: finding)
        self.archived = archived
    }
    private var entry: Record { finding.record }
    private var item: Target { entry.target }
    private var saved: Bool { journal.contains(entry.id) }
    var body: some View {
        ZStack(alignment: .top) {
            Color.night.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    photo
                    VStack(alignment: .leading, spacing: 18) {
                        title
                        Attributes(item: item)
                        if item.vehicle { GameStats(item: item) }
                        VStack(alignment: .leading, spacing: 8) {
                            Label(item.vehicle ? "街头笔记" : "地标故事", systemImage: "sparkles")
                                .font(.headline).foregroundStyle(Color.lime)
                            Text(item.story).font(.system(size: 16)).lineSpacing(5).foregroundStyle(
                                .white.opacity(0.9))
                        }.padding(.horizontal, 2)
                        if entry.origin != .demo {
                            alternatives
                        }
                        HStack(spacing: 6) {
                            Image(systemName: saved ? "checkmark.circle.fill" : "eye.slash")
                                .foregroundStyle(saved ? Color.lime : Color.soft)
                            Text(saved ? "已存入本机图鉴" : "本次未保存，点星标可加入图鉴")
                            Spacer()
                            if saved {
                                Button(role: .destructive) {
                                    removing = true
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                                .tint(.red).accessibilityIdentifier("delete")
                            }
                        }.font(.footnote).foregroundStyle(Color.soft).padding(.vertical, 8)
                    }.padding(.horizontal, 20)
                }.padding(.bottom, 18)
            }.ignoresSafeArea(edges: .top)
            HStack {
                RoundButton(symbol: "xmark", label: "关闭") { dismiss() }.accessibilityIdentifier("closeReport")
                Spacer()
                RoundButton(
                    symbol: entry.favorite ? "star.fill" : "star", label: entry.favorite ? "取消收藏" : "收藏",
                    color: entry.favorite ? .lime : .white
                ) {
                    var copy = finding
                    copy.record.favorite.toggle()
                    if journal.store(copy) { finding = copy }
                }.accessibilityIdentifier("favorite")
                RoundButton(symbol: "square.and.arrow.up", label: "分享卡片") { makePoster() }.accessibilityIdentifier(
                    "share")
            }.padding(.horizontal, 18).padding(.top, 6)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                dismiss()
            } label: {
                Label(archived ? "返回图鉴" : "继续扫描", systemImage: archived ? "square.stack.3d.up.fill" : "viewfinder")
                    .mainAction()
            }.buttonStyle(Pressed()).padding(.horizontal, 20).padding(.vertical, 10).background(.ultraThinMaterial)
                .accessibilityIdentifier("continue")
        }
        .sheet(isPresented: $edit) { TargetPicker(current: item) { correct(to: $0) } }
        .sheet(item: $share) { Activity(image: $0.image) }
        .confirmationDialog("删除这条扫描记录和缩略图？", isPresented: $removing, titleVisibility: .visible) {
            Button("确认删除", role: .destructive) {
                journal.remove(entry.id)
                if !saved { dismiss() }
            }
            Button("取消", role: .cancel) {}
        }
        .alert(
            "图鉴提示", isPresented: Binding(get: { journal.error != nil }, set: { if !$0 { journal.error = nil } })
        ) {
            Button("知道了") { journal.error = nil }
        } message: {
            Text(journal.error ?? "")
        }
    }

    private var photo: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            ZStack(alignment: .bottomLeading) {
                Image(uiImage: finding.photo).resizable().scaledToFill().frame(width: width, height: height)
                    .clipped().blur(radius: 15).opacity(0.48)
                Image(uiImage: finding.photo).resizable().scaledToFit().frame(width: width, height: height)
                LinearGradient(
                    colors: [.black.opacity(0.66), .clear, .clear, .night], startPoint: .top, endPoint: .bottom)
                HStack {
                    Image(systemName: item.subject.symbol).font(.system(size: 15))
                    Text(item.subject.rawValue).font(.system(size: 14, weight: .bold))
                    Image(systemName: "circle.fill").font(.system(size: 3))
                    Text(entry.method).font(.system(size: 14, weight: .medium))
                    Spacer()
                    Text(entry.origin.rawValue).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                    Text(entry.date, format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute()).font(
                        .system(size: 12, weight: .medium, design: .rounded)
                    ).foregroundStyle(.white.opacity(0.8))
                }.foregroundStyle(Color.lime).padding(.horizontal, 21).padding(.bottom, 3).shadow(radius: 4)
            }.frame(width: width, height: height).clipped()
        }.frame(height: item.vehicle ? 282 : 332)
    }
    private var title: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title).font(.system(size: 30, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.74)
                    .accessibilityIdentifier("target")
                Spacer(minLength: 5)
                if entry.origin != .demo {
                    Button {
                        edit = true
                    } label: {
                        Label("校正", systemImage: "pencil").font(.subheadline.bold()).padding(.vertical, 6)
                    }
                    .accessibilityIdentifier("correct")
                }
            }
            if entry.origin != .demo {
                Text(
                    item.isGeneric
                        ? "只识别到类别，可手动确认具体名称。" : (item.vehicle ? "参数来自代表车型，具体版本可能不同。" : "根据画面匹配地标，未使用拍摄位置。")
                )
                .font(.footnote).foregroundStyle(Color.soft)
            }
        }
    }
    @ViewBuilder private var alternatives: some View {
        let rest = entry.candidates.filter { $0 != entry.key }.compactMap { Catalog.byID[$0] }
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("其他可能").font(.subheadline.bold()).foregroundStyle(Color.soft)
                ForEach(rest) { target in
                    Button {
                        correct(to: target)
                    } label: {
                        HStack {
                            Image(systemName: target.subject.symbol).foregroundStyle(Color.soft)
                            Text(target.title).font(.subheadline.weight(.medium))
                            Spacer()
                            Image(systemName: "arrow.up.left").font(.footnote).foregroundStyle(Color.lime)
                        }.padding(.horizontal, 14).frame(height: 45).background(
                            Color.slate, in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(Pressed()).foregroundStyle(.white)
                }
            }
        }
    }
    private func correct(to target: Target) {
        var copy = finding
        copy.record.key = target.id
        copy.record.corrected = target.id != entry.candidates.first
        if !saved || journal.store(copy) { finding = copy }
    }
    @MainActor private func makePoster() {
        let poster = VStack(alignment: .leading, spacing: 16) {
            HStack {
                Brand()
                Spacer()
                Text(entry.method).font(.headline).foregroundStyle(Color.lime)
            }
            Image(uiImage: finding.photo).resizable().scaledToFit().frame(width: 352, height: 240).background(
                .black
            ).clipShape(RoundedRectangle(cornerRadius: 18))
            Text(item.title).font(.system(size: 27, weight: .heavy))
            Attributes(item: item)
            if item.vehicle { GameStats(item: item) }
            Text(item.story).font(.subheadline).foregroundStyle(Color.soft).lineSpacing(4).fixedSize(
                horizontal: false, vertical: true)
            Text("图鉴记录  /  \(entry.origin.rawValue)  ·  \(entry.date.formatted(date:.numeric,time:.omitted))")
                .font(.caption).foregroundStyle(.secondary)
        }.frame(width: 352).padding(22).background(Color.night).foregroundStyle(.white).environment(
            \.colorScheme, .dark)
        let render = ImageRenderer(content: poster)
        render.scale = 3
        if let image = render.uiImage { share = Poster(image: image) }
    }
}

private struct Poster: Identifiable {
    let id = UUID()
    let image: UIImage
}
private struct Activity: UIViewControllerRepresentable {
    let image: UIImage
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [image], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct Attributes: View {
    let item: Target
    var body: some View {
        HStack(spacing: 0) {
            ForEach(item.attributes.indices, id: \.self) { i in
                let pair = item.attributes[i]
                if i > 0 { Divider().frame(height: 34) }
                VStack(spacing: 8) {
                    Text(pair.0).font(.caption).foregroundStyle(Color.soft)
                    Text(pair.1).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.68)
                }.padding(.horizontal, 4).frame(maxWidth: .infinity)
            }
        }.padding(.vertical, 16).padding(.horizontal, 6).background(
            Color.slate, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct GameStats: View {
    let item: Target
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label("游戏模拟", systemImage: "gamecontroller.fill").font(.system(size: 16, weight: .bold))
                Spacer()
                Text("虚拟估值").font(.caption).foregroundStyle(Color.soft)
                Text("$" + item.price.formatted(.number.locale(Locale(identifier: "en_US"))))
                    .font(.system(size: 19, weight: .heavy, design: .rounded)).foregroundStyle(Color.lime)
            }
            Divider()
            HStack {
                ForEach(item.profile.indices, id: \.self) { i in
                    let data = item.profile[i]
                    VStack(spacing: 7) {
                        Label(data.1, systemImage: data.0).font(.system(size: 12)).foregroundStyle(Color.soft)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(data.2).font(.system(size: 16, weight: .semibold))
                    }.frame(maxWidth: .infinity)
                }
            }
            Text("以上为虚构游戏数据，照片无法检测车辆安防状态。")
                .font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.panel()
    }
}

struct TargetPicker: View {
    let current: Target
    var choose: (Target) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List(
                Catalog.targets.filter {
                    query.isEmpty || ($0.title + $0.english + $0.category).localizedCaseInsensitiveContains(query)
                }
            ) { target in
                Button {
                    choose(target)
                    dismiss()
                } label: {
                    HStack {
                        Image(systemName: target.subject.symbol).frame(width: 30).foregroundStyle(Color.lime)
                        Text(target.title).foregroundStyle(.white)
                        Spacer()
                        if target.id == current.id { Image(systemName: "checkmark") }
                    }
                }
            }.searchable(text: $query, prompt: "搜索车型或地标")
                .navigationTitle("校正识别").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}
