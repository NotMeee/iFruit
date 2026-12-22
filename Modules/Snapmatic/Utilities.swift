import SwiftUI

struct Preferences: View {
    @EnvironmentObject var store: Timeline
    var en: Bool { store.en }
    var body: some View {
        Form {
            Section {
                NavigationLink(value: Page.profile(Library.local)) {
                    if let user = store.author(Library.local) {
                        HStack(spacing: 12) {
                            Avatar(author: user, size: 50)
                            VStack(alignment: .leading, spacing: 3) {
                                AuthorLabel(author: user)
                                Text(en ? "Local profile" : "本机资料").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.accessibilityIdentifier("myProfile")
                NavigationLink(value: Page.following) {
                    Label(en ? "Accounts & follows" : "账号与关注", systemImage: "person.2")
                }
                .accessibilityIdentifier("accounts")
                NavigationLink(value: Page.viewed) { Label(en ? "Recently viewed" : "浏览记录", systemImage: "clock") }
                    .accessibilityIdentifier("recent")
                if let id = store.local.destination, let post = store.post(id) {
                    NavigationLink(value: Page.place(id)) {
                        Label(post.address(en), systemImage: "mappin.and.ellipse")
                    }
                    .accessibilityIdentifier("currentPin")
                }
                NavigationLink(value: Page.challenges) {
                    Label(en ? "Photo challenges" : "拍照挑战", systemImage: "camera")
                }
                .accessibilityIdentifier("challenges")
            }
            Section {
                Picker(
                    "语言 / Language",
                    selection: Binding(get: { en }, set: { value in store.change { $0.english = value } })
                ) {
                    Text("简体中文").tag(false)
                    Text("English").tag(true)
                }.pickerStyle(.segmented).accessibilityIdentifier("language")
                Toggle(
                    en ? "Write local comments" : "允许写本机评论",
                    isOn: Binding(
                        get: { store.local.writable }, set: { value in store.change { $0.writable = value } })
                )
                .tint(.orange).accessibilityIdentifier("allowReplies")
            } footer: {
                Text(
                    en
                        ? "Posts, comments, likes and follows stay on this device. Your photos are never uploaded."
                        : "发帖、评论、点赞和关注只在本机可见。照片不会上传。")
            }
            Section {
                NavigationLink(value: Page.credits) {
                    Label(en ? "Sources & licenses" : "素材来源与许可", systemImage: "info.circle")
                }
            } footer: {
                Text(
                    en
                        ? "Swipe up to browse. Double-tap a photo to like it. Hold a photo or a tab for more options. Pull down in Explore to shuffle."
                        : "上滑浏览，双击照片点赞。长按照片或底部图标可查看更多选项。在探索页面下拉可换一批动态。")
            }
        }.navigationTitle(en ? "More & settings" : "更多与设置")
    }
}

struct EditAccount: View {
    @EnvironmentObject private var store: Timeline
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var bio = ""
    var body: some View {
        let en = store.en
        let valid = store.local.validName(name, in: store.library)
        Form {
            Section {
                HStack {
                    Text("@").foregroundStyle(.secondary)
                    TextField(en ? "Handle" : "用户名", text: $name).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().accessibilityIdentifier("screenName")
                }
            } footer: {
                if !valid {
                    Text(
                        en
                            ? "Use a unique handle with 2–22 letters, digits or underscores."
                            : "请取一个未使用的名字，限 2～22 个文字、数字或下划线。")
                }
            }
            Section {
                TextField(en ? "Bio" : "个人简介", text: $bio, axis: .vertical).lineLimit(2...5)
                    .accessibilityIdentifier("myBio")
                    .onChange(of: bio) { if $0.count > 150 { bio = String($0.prefix(150)) } }
            } footer: {
                Text("\(bio.count) / 150")
            }
        }.navigationTitle(en ? "Edit profile" : "编辑资料")
            .toolbar {
                Button(en ? "Save" : "保存") {
                    if store.change({
                        $0.handle = name
                        $0.bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
                    }) {
                        dismiss()
                    }
                }.disabled(!valid).accessibilityIdentifier("saveProfile")
            }
            .onAppear {
                name = store.local.handle
                bio = store.local.bio
            }
    }
}

struct Credits: View {
    @EnvironmentObject private var store: Timeline
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Snapmatic").font(.largeTitle.bold())
                Text(
                    store.en
                        ? "An unofficial, offline simulation. Accounts, places and comments are fictional."
                        : "非官方本地模拟版。账号、地点与评论均为虚构。")
                if let url = Bundle.main.url(forResource: "sm_credits", withExtension: "txt"),
                    let s = try? String(contentsOf: url, encoding: .utf8)
                {
                    Text(verbatim: s).font(.footnote).lineSpacing(4).textSelection(.enabled)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
        }.navigationTitle(store.en ? "Credits" : "素材来源与许可")
    }
}

struct Challenges: View {
    @EnvironmentObject private var store: Timeline
    private var en: Bool { store.en }
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(Prompt.allCases) { p in
                    let shots = store.local.photos.filter { $0.challenge == p.rawValue }
                    VStack(alignment: .leading, spacing: 13) {
                        if let user = store.author(p.rawValue) {
                            Button {
                                store.view(.profile(p.rawValue))
                            } label: {
                                HStack {
                                    Avatar(author: user)
                                    AuthorLabel(author: user)
                                }
                            }
                        }
                        HStack {
                            Text(p.title(en)).font(.title3.bold())
                            Spacer()
                            if shots.count >= 3 {
                                Image(systemName: "checkmark.seal.fill").foregroundStyle(.orange)
                            }
                            Text("\(min(shots.count,3)) / 3").font(.body.monospacedDigit())
                        }
                        Text(p.guide(en)).font(.body).foregroundStyle(.secondary)
                        HStack(spacing: 5) {
                            ForEach(0..<3, id: \.self) { i in
                                if shots.indices.contains(i) {
                                    let shot = shots[i]
                                    Button {
                                        store.view(.detail(shot.id))
                                    } label: {
                                        Photo(post: shot, maxPixels: 360)
                                    }
                                } else {
                                    Button {
                                        store.beginPhoto(p)
                                    } label: {
                                        Color.mist.aspectRatio(1, contentMode: .fit).overlay {
                                            Image(systemName: "plus").font(.title2)
                                        }
                                    }.accessibilityLabel(en ? "Add photo" : "添加照片")
                                }
                            }
                        }.clipShape(RoundedRectangle(cornerRadius: 8))
                        if shots.count < 3 {
                            Button(en ? "Add a photo" : "添加挑战照片") { store.beginPhoto(p) }
                                .buttonStyle(GoldAction()).accessibilityIdentifier("challenge-" + p.rawValue)
                        } else {
                            Text(en ? "Challenge complete!" : "挑战已完成！").font(.headline).padding(.vertical, 5)
                        }
                    }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 16))
                }
                Text(
                    en
                        ? "Choose photos that fit the theme. Only you can see the results on this device."
                        : "请自行挑选符合主题的照片。参与记录和照片只保存在本机。"
                )
                .font(.footnote).foregroundStyle(.secondary)
            }.padding(16)
        }.background(Color.mist).navigationTitle(en ? "Photo challenges" : "拍照挑战")
    }
}

// Placenames belong to the fictional feed. Never request the device's location for these pins.
private struct Neighborhood: View {
    let name: String
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let bias = name.utf8.reduce(0) { ($0 * 31 + Int($1)) % 71 }
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.93, green: 0.91, blue: 0.85)))
            var streets = ctx
            streets.translateBy(x: w * 0.5, y: h * 0.5)
            streets.rotate(by: .degrees(Double(bias) - 35))
            for i in -7...7 {
                for j in -9...9 {
                    let rect = CGRect(x: CGFloat(i) * 67 + 2, y: CGFloat(j) * 42 + 2, width: 63, height: 38)
                    let tile = Path(roundedRect: rect, cornerRadius: 3)
                    if (i * 17 + j * 23 + bias).isMultiple(of: 9) {
                        streets.fill(tile, with: .color(Color(red: 0.67, green: 0.83, blue: 0.61)))
                    }
                    streets.stroke(tile, with: .color(.white), lineWidth: 4)
                }
            }
            for i in -2...2 {
                var road = Path()
                let y = CGFloat(i) * 168
                road.move(to: CGPoint(x: -w, y: y))
                road.addLine(to: CGPoint(x: w, y: y))
                streets.stroke(road, with: .color(.white), lineWidth: 10)
                streets.stroke(road, with: .color(Color.sun.opacity(0.6)), lineWidth: 6)
            }
            var river = Path()
            river.move(to: CGPoint(x: w * 0.48, y: h))
            river.addCurve(
                to: CGPoint(x: w * 0.77, y: 0), control1: CGPoint(x: w * 1.1, y: h * 0.52),
                control2: CGPoint(x: w * 0.5, y: h * 0.65))
            river.addLine(to: CGPoint(x: w, y: 0))
            river.addLine(to: CGPoint(x: w, y: h))
            river.closeSubpath()
            ctx.fill(river, with: .color(Color(red: 0.45, green: 0.79, blue: 0.87)))
            var bridge = Path()
            bridge.move(to: CGPoint(x: w * 0.5, y: h * 0.5))
            bridge.addLine(to: CGPoint(x: w, y: h * 0.34))
            ctx.stroke(bridge, with: .color(.white), lineWidth: 9)
            ctx.stroke(bridge, with: .color(.yellow), lineWidth: 5)
        }.overlay {
            Image(systemName: "mappin.circle.fill").font(.system(size: 47)).foregroundStyle(.white, Color.punch)
                .shadow(radius: 3).offset(y: -21)
        }
    }
}

struct Place: View {
    @EnvironmentObject private var store: Timeline
    let post: Post
    var body: some View {
        let en = store.en
        let active = store.local.destination == post.id
        ScrollView {
            Neighborhood(name: post.place).frame(height: 270).clipped()
            VStack(alignment: .leading, spacing: 14) {
                Text(post.address(en)).font(.title2.bold())
                Text(en ? "This pin marks a fictional place in Snapmatic." : "此标记对应 Snapmatic 中的虚构地点。")
                    .foregroundStyle(.secondary)
                Button(active ? (en ? "Clear destination" : "清除目的地") : (en ? "Set destination" : "设置目的地")) {
                    store.setDestination(post)
                }.buttonStyle(GoldAction()).accessibilityIdentifier("setPin")
            }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
            PostGrid(posts: store.all.filter { $0.place == post.place })
        }.navigationTitle(en ? "Location" : "地点")
    }
}
