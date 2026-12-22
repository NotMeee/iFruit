import SwiftUI

private struct FrostButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 48, height: 48).background(.ultraThinMaterial, in: Circle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct LockScreen: View {
    @EnvironmentObject private var device: Handset
    @GestureState private var lift: CGFloat = 0
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.black.opacity(0.28), .clear, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom
            ).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "lock.fill").font(.title2).padding(.top, 22)
                TimelineView(.periodic(from: Date(), by: 1)) { context in
                    VStack(spacing: 0) {
                        Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day()).font(
                            .title3.weight(.medium))
                        Text(device.time(context.date).components(separatedBy: " ")[0])
                            .font(.system(size: 98, weight: .medium, design: .rounded)).monospacedDigit()
                            .minimumScaleFactor(0.6).lineLimit(1)
                        HStack(spacing: 7) {
                            Image(systemName: FruitClimate.symbol).symbolRenderingMode(.multicolor)
                            Text("\(device.temperature)° · " + device.t("罪恶都市", "Vice City"))
                        }.font(.headline)
                    }.shadow(color: .black.opacity(0.21), radius: 6, y: 2)
                }
                Spacer()
                if let first = device.notices.first {
                    Button(action: device.notifications) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                FlowerIcon().frame(width: 22, height: 22)
                                Text(device.t("提醒事项", "Reminders")).font(.headline)
                                Spacer()
                                Text(device.noticeCount).font(.callout)
                            }
                            Text(
                                (device.en ? first.englishTitle : first.title) + "  ·  "
                                    + (device.en ? first.englishBody : first.body)
                            ).lineLimit(1).font(.callout)
                        }.padding(18).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 21))
                    }.accessibilityIdentifier("lock.notices")
                }
                HStack {
                    Button {
                        device.open(.phone)
                    } label: {
                        Image(systemName: "phone.fill")
                    }
                    .accessibilityLabel(AppID.phone.name(device.en)).accessibilityIdentifier("lock.phone")
                    Spacer()
                    Button(action: device.home) {
                        VStack(spacing: 6) {
                            Image(systemName: "chevron.up").font(.title2.bold())
                            Text(device.t("上滑解锁", "Swipe up to unlock")).font(.subheadline.weight(.medium))
                        }.frame(minWidth: 120, minHeight: 64).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("unlock")
                    Spacer()
                    Button {
                        device.open(.camera)
                    } label: {
                        Image(systemName: "camera.fill")
                    }
                    .accessibilityLabel(AppID.camera.name(device.en)).accessibilityIdentifier("lock.camera")
                }.buttonStyle(FrostButton()).padding(.horizontal, 8).padding(.vertical, 20)
            }.foregroundStyle(.white).padding(.horizontal, 20).offset(y: lift)
        }.contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 16).updating($lift) { value, state, _ in
                    state = min(0, value.translation.height * 0.38)
                }.onEnded { if $0.translation.height < -58 { device.home() } })
    }
}

struct Reminders: View {
    @EnvironmentObject private var device: Handset
    @State private var clearing = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Button(action: device.dismissOverlay) {
                    Image(systemName: "chevron.left").font(.title3.bold()).frame(width: 44, height: 49)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("reminders.back").accessibilityLabel(device.t("返回", "Back"))
                FlowerIcon().frame(width: 32, height: 32)
                Text(device.t("提醒事项", "Reminders")).font(.title2.bold())
                Spacer()
                Button {
                    clearing = true
                } label: {
                    Image(systemName: "checkmark.circle").font(.title2).frame(width: 46, height: 49).contentShape(
                        Rectangle())
                }
                .disabled(device.notices.isEmpty).accessibilityIdentifier("reminders.clear")
                .accessibilityLabel(device.t("全部标为已读", "Mark all as read"))
            }.buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 12)
            Divider()
            if device.notices.isEmpty {
                Spacer()
                Image(systemName: "checkmark.circle").font(.system(size: 56, weight: .light)).foregroundStyle(
                    .secondary)
                Text(device.noticeCount).font(.headline).padding(.top, 12).accessibilityIdentifier(
                    "reminders.empty")
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(device.notices) { n in
                            HStack(spacing: 4) {
                                Button {
                                    device.open(n.app, target: n.target)
                                } label: {
                                    HStack(spacing: 12) {
                                        AppIcon(app: n.app, side: 44)
                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack {
                                                Text(device.en ? n.englishTitle : n.title).font(.headline)
                                                    .lineLimit(1)
                                                Spacer(minLength: 3)
                                                Text(device.time(n.date)).font(.caption).foregroundStyle(
                                                    .secondary)
                                            }
                                            Text(device.en ? n.englishBody : n.body).font(.callout)
                                                .foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(
                                                    .leading)
                                            if n.app == .news {
                                                Text(device.t("查看文章", "View article")).font(.subheadline.bold())
                                                    .foregroundStyle(.indigo)
                                            }
                                        }
                                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 14)
                                        .padding(.vertical, 15).contentShape(Rectangle())
                                }.accessibilityIdentifier("notice." + n.id)
                                Button {
                                    withAnimation { device.clear(n) }
                                } label: {
                                    Image(systemName: "xmark").font(.footnote.bold()).foregroundStyle(.secondary)
                                        .frame(width: 41, height: 50).contentShape(Rectangle())
                                }.accessibilityIdentifier("clear." + n.id).accessibilityLabel(
                                    device.t("已读", "Mark read"))
                            }.background(.white, in: RoundedRectangle(cornerRadius: 13))
                        }
                    }.buttonStyle(.plain).padding(13)
                }
            }
            Button(action: device.home) {
                Image(systemName: "house.fill").frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("noticeHome").accessibilityLabel(
                device.t("返回桌面", "Home"))
        }.background(Color(white: 0.947).ignoresSafeArea())
            .overlay {
                if clearing {
                    ZStack {
                        Color.black.opacity(0.34).ignoresSafeArea().onTapGesture { clearing = false }
                        VStack(spacing: 17) {
                            FlowerIcon().frame(width: 42, height: 42).padding(.top, 22)
                            Text(device.t("将所有提醒和消息标为已读？", "Mark all reminders and messages as read?"))
                                .font(.headline).multilineTextAlignment(.center).padding(.horizontal, 22)
                            Divider()
                            HStack(spacing: 0) {
                                Button {
                                    clearing = false
                                } label: {
                                    Text(device.t("取消", "Cancel")).frame(maxWidth: .infinity, minHeight: 52)
                                        .contentShape(Rectangle())
                                }.accessibilityIdentifier("reminders.cancel")
                                Divider().frame(height: 52)
                                Button {
                                    device.clear()
                                    clearing = false
                                } label: {
                                    Text(device.t("全部已读", "Mark all")).bold().foregroundStyle(.indigo)
                                        .frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                                }.accessibilityIdentifier("reminders.confirm")
                            }.buttonStyle(.plain).padding(.top, -17)
                        }.frame(maxWidth: 315).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
                            .padding(.horizontal, 26)
                    }.accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
                        .transition(.identity)
                }
            }.environment(\.colorScheme, .light)
    }
}

struct Switcher: View {
    @EnvironmentObject private var device: Handset
    @State private var index = 0
    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            VStack {
                HStack {
                    Button(action: device.dismissOverlay) { Image(systemName: "chevron.left") }
                        .buttonStyle(FrostButton()).accessibilityLabel(device.t("返回", "Back"))
                    Spacer()
                    Text(device.t("最近使用", "Recent Apps")).font(.headline)
                    Spacer()
                    Button(action: device.home) { Image(systemName: "house.fill") }.buttonStyle(FrostButton())
                        .accessibilityLabel(device.t("桌面", "Home")).accessibilityIdentifier("switch.home")
                }.padding(.horizontal, 20).padding(.top, 15)
                if device.recents.isEmpty {
                    Spacer()
                    Image(systemName: "rectangle.on.rectangle.slash").font(.system(size: 48, weight: .light))
                    Text(device.t("暂无最近使用的应用", "No recent apps")).foregroundStyle(.secondary)
                    Spacer()
                } else {
                    TabView(selection: $index) {
                        ForEach(Array(device.recents.enumerated()), id: \.element) { pair in
                            let app = pair.element
                            VStack(spacing: 14) {
                                HStack {
                                    AppIcon(app: app, side: 31)
                                    Text(app.name(device.en)).lineLimit(1).font(.headline)
                                    Spacer()
                                    Button {
                                        index = max(0, min(index, device.recents.count - 2))
                                        device.forget(app)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill").font(.title2).frame(
                                            width: 44, height: 44)
                                    }
                                    .accessibilityLabel(device.t("移除", "Remove")).accessibilityIdentifier(
                                        "forget." + app.rawValue)
                                }.padding(.horizontal, 12)
                                Button {
                                    device.open(app, resume: true)
                                } label: {
                                    GeometryReader { box in
                                        ZStack {
                                            if let shot = device.shots[app] {
                                                Image(uiImage: shot).resizable().scaledToFit()
                                            } else {
                                                Color(white: 0.08)
                                                AppIcon(app: app, side: 90)
                                            }
                                        }.frame(width: box.size.width, height: box.size.height).clipShape(
                                            RoundedRectangle(cornerRadius: 24))
                                    }
                                }.buttonStyle(.plain).accessibilityIdentifier("resume." + app.rawValue)
                                    .accessibilityLabel(app.name(device.en))
                            }.padding(.horizontal, 48).padding(.bottom, 43).tag(pair.offset)
                        }
                    }.tabViewStyle(.page(indexDisplayMode: .automatic))
                    Text(device.t("左右轻扫切换，轻点打开", "Swipe to switch, tap to open")).font(.subheadline).padding(
                        .bottom, 14)
                }
            }.foregroundStyle(.white)
        }
    }
}
