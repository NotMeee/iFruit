import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    static let ink = Color(rgb: 0x121121)
    static let pane = Color(rgb: 0x282738)
    static let tray = Color(rgb: 0x343346)
    static let frosting = Color(rgb: 0xd0cddd)
    static let flamingo = Color(rgb: 0xff599d)
    static let price = Color(rgb: 0xff70aa)
    static let lagoon = Color(rgb: 0x69efce)
    static let darkLabel = Color(rgb: 0x211127)
}

struct CitySplash: View {
    @EnvironmentObject private var store: RideStore
    var block: Availability? = nil
    var body: some View {
        ZStack {
            Color.ink.ignoresSafeArea()
            GeometryReader { geo in
                Image("Avenues").resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }.clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.flamingo, lineWidth: 2))
            Image("Bend").resizable().scaledToFit().frame(width: 126, height: 126).shadow(
                color: .white.opacity(0.1), radius: 10
            ).accessibilityHidden(true)
            if let block {
                VStack(spacing: 9) {
                    HStack {
                        Button(action: { store.push(.menu) }) {
                            Image(systemName: "chevron.left").frame(width: 44, height: 44)
                        }.accessibilityIdentifier("menu").accessibilityLabel(store.en ? "Menu" : "菜单")
                        Spacer()
                        Button(action: { store.push(.settings) }) {
                            Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                        }.accessibilityLabel(store.en ? "Settings" : "数据设置").accessibilityIdentifier("prefs")
                    }.font(.headline).foregroundStyle(.white)
                    Spacer()
                    Text(block.text(store.en)).foregroundStyle(Color.price).font(.title3.bold())
                    Text(
                        block == .banned
                            ? (store.en ? "Service unavailable." : "叫车服务已停用。")
                            : (store.en ? "Try again later." : "请稍后再试。")
                    ).font(.headline)
                    Button(store.en ? "Restore service" : "恢复叫车服务") {
                        store.commit { $0.settings.availability = .normal }
                    }
                    .buttonStyle(RideButton(primary: true)).padding(.top, 18).accessibilityIdentifier(
                        "restoreService")
                }.padding(18)
            }
        }.padding(.horizontal, 9).padding(.vertical, 8).background(Color.ink.ignoresSafeArea())
    }
}

struct TopBar: View {
    @EnvironmentObject private var store: RideStore
    var title: String
    var root: Bool = false
    var wallet: Bool = false
    var right: String? = nil
    var action: (() -> Void)? = nil
    init(_ title: String, root: Bool = false, wallet: Bool = false, right: String? = nil, action: (() -> Void)? = nil)
    {
        self.title = title
        self.root = root
        self.wallet = wallet
        self.right = right
        self.action = action
    }
    var body: some View {
        ZStack {
            Text(title).font(.system(size: 19, weight: .bold)).lineLimit(1).minimumScaleFactor(0.70)
                .padding(.horizontal, wallet ? 97 : 80).allowsHitTesting(false)
            HStack(spacing: 0) {
                Button {
                    if root { store.push(.menu) } else { store.back() }
                } label: {
                    Image(systemName: "chevron.left").font(.system(size: 19, weight: .bold)).frame(
                        width: 52, height: 50
                    ).contentShape(Rectangle())
                }.accessibilityLabel(root ? (store.en ? "Menu" : "菜单") : (store.en ? "Back" : "返回"))
                    .accessibilityIdentifier(root ? "menu" : "back")
                Spacer(minLength: 1)
                if let right, let action {
                    Button(action: action) {
                        Text(right).font(.system(size: 16, weight: .bold)).padding(.horizontal, 14).frame(
                            minWidth: 58, minHeight: 46)
                    }.accessibilityIdentifier("save")
                } else if wallet {
                    Button {
                        store.push(.balance)
                    } label: {
                        HStack(spacing: 5) {
                            Text(money(store.settings.balance)).font(.system(size: 14, weight: .bold))
                                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.68)
                            BuckCoin(side: 19)
                        }.frame(maxWidth: 85, minHeight: 44, alignment: .trailing).padding(.trailing, 13)
                            .contentShape(Rectangle())
                    }.accessibilityLabel(money(store.settings.balance)).accessibilityIdentifier("wallet")
                }
            }
        }.frame(maxWidth: .infinity, minHeight: 53).foregroundStyle(Color.darkLabel).buttonStyle(.plain)
            .background(
                LinearGradient(colors: [Color(rgb: 0xff74a9), .flamingo], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .top))
    }
}

struct BuckCoin: View {
    var side: CGFloat = 24
    var body: some View {
        Image("RydeMeMark").resizable().renderingMode(.template).scaledToFit().foregroundStyle(Color(rgb: 0xdeabff))
            .shadow(color: .purple, radius: 2).padding(side * 0.13).frame(width: side, height: side).background(
                Color(rgb: 0x32194b), in: Circle()
            ).accessibilityHidden(true)
    }
}

struct Night: View {
    var body: some View {
        LinearGradient(colors: [Color(rgb: 0x0f0d1b), Color(rgb: 0x18172b)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

struct RideButton: ButtonStyle {
    var primary = false
    var tile = false
    var color = Color.white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 18, weight: primary ? .semibold : .medium))
            .foregroundStyle(color).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8)
            .padding(.horizontal, 15).padding(.vertical, 8).frame(
                maxWidth: .infinity, minHeight: tile ? 54 : 49, alignment: .leading
            )
            .contentShape(Rectangle()).background(
                tile ? Color.pane : Color.ink, in: RoundedRectangle(cornerRadius: primary ? 9 : 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9).strokeBorder(
                    primary || configuration.isPressed ? Color.flamingo : .clear, lineWidth: 2)
            )
            .scaleEffect(configuration.isPressed ? 0.983 : 1).brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct RideRow: View {
    var title: String
    var icon: String?
    var tail: String?
    var primary: Bool
    var tile: Bool
    var action: () -> Void
    init(
        _ title: String, _ icon: String? = nil, tail: String? = nil, primary: Bool = false, tile: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.tail = tail
        self.primary = primary
        self.tile = tile
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(width: 21)
                        .accessibilityHidden(true)
                }
                Text(title)
                Spacer(minLength: 0)
                if let tail {
                    Image(systemName: tail).font(.system(size: 16, weight: .medium)).accessibilityHidden(true)
                }
            }
        }.buttonStyle(RideButton(primary: primary, tile: tile)).accessibilityLabel(title)
    }
}

struct Dock<Content: View>: View {
    @EnvironmentObject private var store: RideStore
    var more: (() -> Void)?
    let content: Content
    init(more: (() -> Void)? = nil, @ViewBuilder _ content: () -> Content) {
        self.more = more
        self.content = content()
    }
    var body: some View {
        VStack(spacing: 0) {
            if let more {
                Button(action: more) {
                    Capsule().fill(Color.frosting).frame(width: 128, height: 4).frame(
                        maxWidth: .infinity, minHeight: 40
                    ).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(store.en ? "More options" : "更多操作").accessibilityIdentifier(
                    "handle"
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 18).onEnded { if $0.translation.height < -16 { more() } })
            } else {
                Color.clear.frame(height: 16)
            }
            VStack(spacing: 11) { content }.padding(.horizontal, 16).padding(.bottom, 16)
        }.background { TopCorners().fill(Color.tray).ignoresSafeArea(edges: .bottom) }
    }
}

private struct TopCorners: Shape {
    func path(in rect: CGRect) -> Path {
        Path(
            UIBezierPath(
                roundedRect: rect, byRoundingCorners: [.topLeft, .topRight],
                cornerRadii: CGSize(width: 15, height: 15)
            ).cgPath)
    }
}

struct Rows<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }.frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
        }.scrollDismissesKeyboard(.interactively)
    }
}

extension View {
    func tile() -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading).background(
            Color.pane, in: RoundedRectangle(cornerRadius: 7))
    }
    func card() -> some View { self.padding(15).tile() }
    func cell(_ h: CGFloat = 54) -> some View {
        self.padding(.horizontal, 15).padding(.vertical, 7).frame(
            maxWidth: .infinity, minHeight: h, alignment: .leading)
    }
    func note() -> some View {
        self.font(.subheadline).foregroundStyle(Color.frosting).lineSpacing(3).fixedSize(
            horizontal: false, vertical: true)
    }
}

struct Rule: View { var body: some View { Color.white.opacity(0.13).frame(height: 1) } }

struct LineValue: View {
    let key: String
    let value: String
    var tint: Color
    init(_ key: String, _ value: String, _ tint: Color = .white) {
        self.key = key
        self.value = value
        self.tint = tint
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key).foregroundStyle(Color.frosting)
            Spacer(minLength: 8)
            Text(value).foregroundStyle(tint).fontWeight(.medium).multilineTextAlignment(.trailing)
        }
        .font(.body).fixedSize(horizontal: false, vertical: true)
    }
}

struct StopPin: View {
    var color: Color = .lagoon
    var body: some View {
        Canvas { context, _ in
            var pin = Path()
            pin.move(to: CGPoint(x: 10, y: 22))
            pin.addCurve(to: CGPoint(x: 1, y: 9), control1: CGPoint(x: 7, y: 19), control2: CGPoint(x: 1, y: 15))
            pin.addArc(
                center: CGPoint(x: 10, y: 9), radius: 9, startAngle: .degrees(180), endAngle: .degrees(360),
                clockwise: false)
            pin.addCurve(to: CGPoint(x: 10, y: 22), control1: CGPoint(x: 19, y: 15), control2: CGPoint(x: 13, y: 19))
            pin.closeSubpath()
            pin.addEllipse(in: CGRect(x: 6.3, y: 5.3, width: 7.4, height: 7.4))
            context.fill(pin, with: .color(color), style: FillStyle(eoFill: true))
        }.frame(width: 20, height: 22).accessibilityHidden(true)
    }
}
