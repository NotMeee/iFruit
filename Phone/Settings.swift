import ImageIO
import SwiftUI

struct SystemSettings: View {
    @EnvironmentObject private var device: Handset
    private var en: Bool { device.en }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    NavigationLink {
                        OwnerProfile()
                    } label: {
                        HStack(spacing: 16) {
                            Image(uiImage: UIImage(named: device.prefs.portrait + ".jpg") ?? UIImage()).resizable()
                                .scaledToFill()
                                .frame(width: 67, height: 67).clipShape(Circle())
                            VStack(alignment: .leading, spacing: 6) {
                                Text(device.prefs.owner).font(.system(size: 25, weight: .bold)).lineLimit(1)
                                Text("iFruit").font(.system(size: 18)).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }.padding(21).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("settings.me")
                    Divider()
                    VStack(alignment: .leading, spacing: 11) {
                        option(en ? "Wallpaper" : "壁纸", id: "paper", outline: true) { WallBrowser() }
                        option(en ? "Ringtone" : "铃声", id: "ring") { Ringtones() }
                        section(en ? "Third-Party Plugins" : "第三方插件")
                        option("cop_scanner_v3.1.9", id: "radio") { Extras(radio: true) }
                        option("key_cloner_v1.6.9", id: "keys") { Extras(radio: false) }
                        section(en ? "System" : "系统")
                        option(en ? "Home Screen & Lock" : "桌面与锁屏", id: "layout") { HomePreferences() }
                        Button {
                            device.setLanguage(!device.en)
                        } label: {
                            HStack {
                                Text(en ? "Language" : "语言")
                                Spacer()
                                Text(en ? "English" : "简体中文").foregroundStyle(.secondary)
                                Image(systemName: "arrow.left.arrow.right").font(.subheadline)
                            }.padding(.horizontal, 15).frame(minHeight: 49).background(
                                .white, in: RoundedRectangle(cornerRadius: 9))
                        }.accessibilityIdentifier("settings.language")
                        option(en ? "About iFruit" : "关于 iFruit", id: "about") { AboutDevice() }
                    }.font(.system(size: 18)).buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 19)
                }
            }.background(Color(white: 0.948).ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
        }.tint(.indigo)
    }
    private func section(_ label: String) -> some View {
        Text(label).font(.system(size: 17, weight: .medium)).foregroundStyle(.secondary).padding(.top, 6)
    }
    private func option<Destination: View>(
        _ name: String, id: String, outline: Bool = false,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(
            destination: destination().navigationBarTitleDisplayMode(.inline).toolbar(
                .visible, for: .navigationBar)
        ) {
            HStack {
                Text(name).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                if id != "paper" && id != "ring" {
                    Image(systemName: "chevron.right").foregroundStyle(.indigo).font(.body)
                }
            }.padding(.horizontal, 15).frame(minHeight: 49).background(
                .white, in: RoundedRectangle(cornerRadius: 9)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9).strokeBorder(
                    outline ? Color.indigo.opacity(0.8) : .black.opacity(0.04), lineWidth: outline ? 1.65 : 0.8))
        }.accessibilityIdentifier("settings." + id)
    }
}

private struct OwnerProfile: View {
    @EnvironmentObject private var device: Handset
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var avatar = ""
    private let pictures = [
        "portrait0", "portrait1", "portrait2", "portrait3", "ken", "jo", "tracy", "nina", "sol", "archie", "vince",
        "benny", "rae", "ruby", "mia", "lee",
    ]
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                TextField(device.t("机主姓名", "Name"), text: $name).textFieldStyle(.roundedBorder).font(.title3)
                    .onChange(of: name) { if $0.count > 24 { name = String($0.prefix(24)) } }
                    .accessibilityIdentifier("owner.name")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 20) {
                    ForEach(pictures, id: \.self) { key in
                        Button {
                            avatar = key
                        } label: {
                            Image(uiImage: UIImage(named: key + ".jpg") ?? UIImage()).resizable().scaledToFill()
                                .frame(width: 62, height: 62).clipShape(Circle()).overlay(
                                    Circle().stroke(avatar == key ? Color.indigo : .clear, lineWidth: 3).padding(
                                        -3))
                        }.accessibilityLabel(key).accessibilityIdentifier("avatar." + key)
                    }
                }
                Button(device.t("保存", "Save")) {
                    device.prefs.owner = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    device.prefs.portrait = avatar
                    dismiss()
                }.buttonStyle(.borderedProminent).disabled(
                    name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .accessibilityIdentifier("owner.save")
            }.padding(22)
        }.navigationTitle(device.t("个人资料", "Profile")).onAppear {
            name = device.prefs.owner
            avatar = device.prefs.portrait
        }
    }
}

private struct HomePreferences: View {
    @EnvironmentObject private var device: Handset
    var body: some View {
        Form {
            Section {
                Picker(device.t("应用数量", "Apps"), selection: $device.prefs.layout) {
                    ForEach([10, 13, 14], id: \.self) { n in Text(String(n)).tag(n) }
                }.pickerStyle(.segmented).accessibilityIdentifier("layout.count")
                Toggle(device.t("轻点直接打开", "Open with one tap"), isOn: $device.prefs.quickOpen)
                    .accessibilityIdentifier("layout.quick")
                Toggle(device.t("花瓣扫描图标", "Petal scanner icon"), isOn: $device.prefs.petals)
                Toggle(device.t("24 小时制", "24-Hour Time"), isOn: $device.prefs.clock24)
            } header: {
                Text(device.t("桌面", "Home Screen"))
            } footer: {
                Text(
                    device.t(
                        "长按图标查看名称，轻点底部名称打开。关闭直接打开后，先点选图标，再点一次打开。",
                        "Hold an icon to see its name. Tap the name to open it. With one-tap off, tap an icon to select and again to open."
                    ))
            }
            Section {
                Toggle(device.t("启动与返回时显示锁屏", "Show lock screen on launch & resume"), isOn: $device.prefs.locks)
                    .accessibilityIdentifier("layout.lock")
                Toggle(device.t("系统触感", "System haptics"), isOn: $device.prefs.haptics)
                Button(device.t("现在锁屏", "Lock now"), action: device.lock)
            } footer: {
                Text(
                    device.t(
                        "锁屏只在 iFruit 内显示，不提供设备安全保护。",
                        "This simulated lock screen only changes the iFruit interface."))
            }
        }.navigationTitle(device.t("桌面与锁屏", "Home Screen & Lock"))
    }
}

private struct WallBrowser: View {
    @EnvironmentObject private var device: Handset
    private var groups: [(String, [String])] {
        let names =
            device.en
            ? ["Livid Circles", "Rainbow Rings", "Green Bokeh", "Wet Green Gradient"]
            : ["青碧圆弧", "彩虹环", "光斑", "水珠渐变"]
        var list = names.enumerated().map { item in
            (item.element, (0..<3).map { String(format: "wall%02d", item.offset * 3 + $0) })
        }
        list.append((device.t("海滨步道", "Boardwalk"), ["palms", "dusk", "wave"]))
        list.append((device.t("生活相簿", "Family"), ["dog", "cat", "bike"]))
        if device.customPaper != nil { list.append((device.t("我的照片", "My Photos"), ["personal"])) }
        return list
    }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 22) {
                ForEach(groups, id: \.0) { group in
                    VStack(spacing: 8) {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10
                        ) {
                            ForEach(group.1, id: \.self) { key in
                                Button {
                                    device.buzz()
                                    device.prefs.paper = key
                                } label: {
                                    Color.clear.aspectRatio(0.61, contentMode: .fit).overlay {
                                        if key == "personal", let image = device.customPaper {
                                            Image(uiImage: image).resizable().scaledToFill()
                                        } else if let path = Bundle.main.url(
                                            forResource: key, withExtension: "jpg")
                                        {
                                            FruitThumbnail(url: path, pixels: 520)
                                        }
                                    }.clipShape(RoundedRectangle(cornerRadius: 9))
                                        .overlay(alignment: .topTrailing) {
                                            if device.prefs.paper == key {
                                                Image(systemName: "checkmark.circle.fill").font(.title)
                                                    .symbolRenderingMode(.palette)
                                                    .foregroundStyle(.white, .indigo).shadow(radius: 2).padding(6)
                                            }
                                        }.overlay(
                                            RoundedRectangle(cornerRadius: 9).strokeBorder(
                                                device.prefs.paper == key ? .indigo : .clear, lineWidth: 2))
                                }.accessibilityLabel(group.0 + " " + key).accessibilityIdentifier("wall." + key)
                                    .accessibilityValue(device.prefs.paper == key ? "1" : "0")
                            }
                        }
                        Text(group.0).font(.body.weight(.medium))
                    }
                }
                Button(device.t("在相册中选择照片", "Choose from Gallery")) { device.open(.gallery) }.buttonStyle(
                    .bordered)
            }.padding(16)
        }.navigationTitle(device.t("壁纸", "Wallpaper")).background(Color(white: 0.95))
    }
}

private struct Ringtones: View {
    @EnvironmentObject private var device: Handset
    private var names: [String] {
        device.en
            ? [
                "Silent", "Wind Chimes", "Dreamy", "Beeps", "Retro", "Beam Me Up", "Bugging", "Echo",
                "Samba Nights", "Digital Raindrops", "Eerie",
            ]
            : ["静音", "风铃", "梦幻", "哔哔声", "复古", "升空", "虫鸣", "回声", "桑巴之夜", "数码雨滴", "幽影"]
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(names.indices, id: \.self) { index in
                    Button {
                        device.prefs.ringtone = index
                        device.playTone()
                        device.buzz()
                    } label: {
                        HStack {
                            Text(names[index])
                            Spacer()
                            if index == device.prefs.ringtone {
                                Image(systemName: "checkmark").foregroundStyle(.indigo).font(.headline)
                            }
                        }.padding(.horizontal, 16).frame(minHeight: 49).background(
                            .white, in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain).accessibilityIdentifier("tone.\(index)").accessibilityValue(
                        index == device.prefs.ringtone ? "1" : "0")
                }
            }.padding(15)
        }.background(Color(white: 0.95)).navigationTitle(device.t("铃声", "Ringtone"))
    }
}

private struct Extras: View {
    let radio: Bool
    @EnvironmentObject private var device: Handset
    @State private var index = 0
    private var logs: [String] {
        device.en
            ? [
                "Bayfront · Drawbridge raised for marine traffic", "Sunset Pier · Lost dog reunited with owner",
                "Ocean Avenue · Parade detour in effect",
            ] : ["滨湾大道 · 吊桥开启，船只通行中", "落日码头 · 走失小狗已交还主人", "海洋大道 · 游行期间车辆请绕行"]
    }
    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: radio ? "antenna.radiowaves.left.and.right" : "key.fill").font(.title)
                        .foregroundStyle(.white)
                        .frame(width: 62, height: 62).background(
                            radio ? Color.orange : .blue, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(radio ? "cop_scanner" : "key_cloner").font(.title3.bold())
                        Text(device.t("版本 ", "Version ") + (radio ? "3.1.9" : "1.6.9")).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 6)
                Text(device.t("仅演示虚构城市的预设内容，不访问外部设备。", "Local fictional demo. No external devices are accessed."))
            }
            if radio {
                Section {
                    Toggle(device.t("模拟调度播报", "Dispatch simulation"), isOn: $device.prefs.dispatch)
                    Text(logs[index]).foregroundStyle(.secondary)
                    Button(device.t("接收下一条", "Next dispatch")) {
                        index = (index + 1) % logs.count
                        let text = logs[index]
                        device.post(
                            Notice(
                                id: "dispatch", app: .settings, title: "调度台", englishTitle: "Dispatch", body: text,
                                englishBody: text))
                        device.playTone()
                    }.disabled(!device.prefs.dispatch)
                }
            } else {
                Section {
                    Label(
                        device.prefs.keyDemo
                            ? device.t("示例车库已解锁", "Demo garage unlocked")
                            : device.t("示例车库已上锁", "Demo garage locked"),
                        systemImage: device.prefs.keyDemo ? "lock.open.fill" : "lock.fill")
                    Button(
                        device.prefs.keyDemo
                            ? device.t("锁上示例车库", "Lock demo garage") : device.t("解锁示例车库", "Unlock demo garage")
                    ) {
                        device.prefs.keyDemo.toggle()
                        device.buzz()
                    }
                    Button(device.t("查看车辆", "My vehicles")) { device.open(.garage) }.disabled(
                        !device.prefs.keyDemo)
                }
            }
        }.navigationTitle(device.t("插件", "Plugin"))
    }
}

private struct AboutDevice: View {
    @EnvironmentObject private var device: Handset
    var body: some View {
        List {
            Section {
                HStack {
                    Image(uiImage: UIImage(named: "FruitIcon.png") ?? UIImage()).resizable().frame(
                        width: 66, height: 66
                    ).clipShape(RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("iFruit").font(.title2.bold())
                        Text("1.0 (1)").foregroundStyle(.secondary)
                    }
                }
                Text(
                    device.t(
                        "非官方手机界面模拟。聊天、通话、天气、新闻、交易与训练数据仅用于本机体验。",
                        "Unofficial phone simulation with local messages, calls, weather, news, transactions and workouts."
                    ))
                Text(
                    device.t(
                        "坐我行默认离线。选用在线地图会向地图服务发送查询，定位可选。相机与实时扫描须另行授权。",
                        "RydeMe is offline by default. Online maps send queries to map providers. Location and camera access are optional."
                    ))
            }
            ForEach(["DemoCredits.txt", "sm_credits.txt", "Credits.txt", "HomeCredits.txt", "MapLibre-License.txt"], id: \.self) {
                file in
                NavigationLink(file) {
                    ScrollView {
                        if let url = Bundle.main.url(forResource: file, withExtension: nil),
                            let text = try? String(contentsOf: url, encoding: .utf8)
                        {
                            Text(verbatim: text).font(.footnote).textSelection(.enabled).padding()
                        }
                    }.navigationTitle(file)
                }
            }
        }.navigationTitle(device.t("关于", "About"))
    }
}
