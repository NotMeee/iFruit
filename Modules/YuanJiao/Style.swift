import SwiftUI

extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
            blue: Double(hex & 255) / 255, opacity: 1)
    }
    static let grape = Color(hex: 0x531EB9)
    static let violetInk = Color(hex: 0x4C209B)
    static let ink = Color(hex: 0x242131)
    static let lavender = Color(hex: 0xF0EAF9)
    static let mist = Color(hex: 0xDFDCE6)
    static let muted = Color(hex: 0x696476)
}

extension Tier {
    var colors: [Color] {
        let values: [Int]
        switch self {
        case .standard: values = [0x4C14A9, 0x6420CF, 0xB32ACC]
        case .silver: values = [0x43475D, 0x717D96, 0xADB5C8]
        case .gold: values = [0x8F551D, 0xC38A2F, 0xE7B454]
        case .premium: values = [0x17151F, 0x25202F, 0x100C17]
        }
        return values.map(Color.init(hex:))
    }
    var wash: LinearGradient { LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom) }
    var badge: LinearGradient {
        LinearGradient(colors: [colors[0], .grape], startPoint: .leading, endPoint: .trailing)
    }
}

struct Mark: View {
    var body: some View {
        Image("YuanJiaoMark").renderingMode(.template).resizable().scaledToFit().accessibilityHidden(true)
    }
}

struct Portrait: View {
    let member: Member
    let index: Int
    var size: CGFloat = 39
    private var image: Image {
        if let data = member.picture, let ui = UIImage(data: data) { return Image(uiImage: ui) }
        return Image(index == 0 ? "YuanJiaoAvatarA" : "YuanJiaoAvatarB")
    }
    var body: some View {
        image.resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2)).accessibilityHidden(true)
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed ? 0.978 : 1)
            .animation(.easeOut(duration: 0.11), value: configuration.isPressed)
    }
}

struct Header: View {
    @EnvironmentObject private var wallet: Wallet
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        ZStack {
            Text(title).font(.system(size: 21, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.72)
                .padding(.horizontal, 58).accessibilityAddTraits(.isHeader)
            HStack {
                Button {
                    wallet.back()
                } label: {
                    Image(systemName: "chevron.left").font(.system(size: 21, weight: .regular)).frame(
                        width: 50, height: 50)
                }.accessibilityLabel(wallet.t("返回", "Back")).accessibilityIdentifier("back")
                Spacer()
                if let trailing, let action {
                    Button(action: action) {
                        Image(systemName: trailing).font(.system(size: 22, weight: .medium)).frame(
                            width: 50, height: 50)
                    }.accessibilityLabel(wallet.t("添加记录", "Add transaction")).accessibilityIdentifier("addEntry")
                }
            }.padding(.horizontal, 5)
        }.foregroundStyle(Color.grape).frame(maxWidth: .infinity).frame(height: 56)
            .background(Color.white.ignoresSafeArea(edges: .top))
            .overlay(alignment: .bottom) { Divider().opacity(0.55) }
    }
}

struct ActionButton: View {
    let label: String
    let id: String
    var primary: Bool = false
    var icon: String? = nil
    let tap: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 11) {
                if let icon { Image(systemName: icon).font(.system(size: 20, weight: .regular)) }
                Text(label).lineLimit(1).minimumScaleFactor(0.7)
                if icon != nil { Spacer() }
            }.font(.system(size: 19, weight: icon == nil ? .semibold : .regular))
                .padding(.horizontal, 15).frame(maxWidth: .infinity).frame(height: 52)
                .foregroundStyle(primary ? Color.white : .ink)
                .background(primary ? Color.grape : .white, in: RoundedRectangle(cornerRadius: 9))
                .overlay(
                    RoundedRectangle(cornerRadius: 9).strokeBorder(
                        primary ? .white.opacity(0.85) : Color.mist, lineWidth: 1.2)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10).stroke(primary ? Color.violetInk : .clear, lineWidth: 1.7)
                )
                .opacity(enabled ? 1 : 0.43)
        }.buttonStyle(Press()).accessibilityIdentifier(id)
    }
}

struct Dock<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 13) {
            Capsule().fill(Color(hex: 0xCBC7D2)).frame(width: 128, height: 3).padding(.bottom, 2)
            content()
        }.padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 14)
            .background(
                RoundedRectangle(cornerRadius: 21, style: .continuous).fill(.white).ignoresSafeArea(edges: .bottom)
            )
            .background(alignment: .bottom) { Color.white.frame(height: 22).ignoresSafeArea(edges: .bottom) }
    }
}

struct Piggy: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x * rect.width / 26, y: y * rect.height / 22)
        }
        p.move(to: point(2, 12))
        p.addCurve(to: point(16, 4), control1: point(2, -1), control2: point(12, 4))
        p.addQuadCurve(to: point(21, 2), control: point(18, 2))
        p.addLine(to: point(20, 6))
        p.addQuadCurve(to: point(23, 10), control: point(22, 7))
        p.addLine(to: point(25, 10))
        p.addLine(to: point(24, 15))
        p.addLine(to: point(21, 16))
        p.addLine(to: point(19, 20))
        p.addLine(to: point(16, 20))
        p.addLine(to: point(15, 18))
        p.addQuadCurve(to: point(9, 18), control: point(12, 18.5))
        p.addLine(to: point(8, 20))
        p.addLine(to: point(5, 20))
        p.closeSubpath()
        p.move(to: point(8, 7))
        p.addQuadCurve(to: point(13, 7), control: point(10, 6.3))
        p.move(to: point(18.5, 10))
        p.addLine(to: point(18.5, 10.4))
        return p
    }
}

struct CapsuleLabel: View {
    let text: String
    var symbol: String? = nil
    var light = false
    var body: some View {
        HStack(spacing: 9) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 19))
            } else {
                Piggy().stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(
                    width: 22, height: 19)
            }
            Text(text).font(.system(size: 20, weight: .regular)).lineLimit(1).minimumScaleFactor(0.68)
            Spacer(minLength: 0)
        }.padding(.horizontal, 14).frame(height: 38)
            .foregroundStyle(light ? Color.white : .ink)
            .overlay(
                Capsule().strokeBorder(light ? .white.opacity(0.5) : Color.ink.opacity(0.55), lineWidth: 1.35))
    }
}

struct CardFace: View {
    let tier: Tier
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let glow: Color = tier == .standard ? Color(hex: 0xFF73DD) : .white
            ZStack(alignment: .topLeading) {
                tier.wash
                RadialGradient(
                    colors: [glow.opacity(0.16), .clear], center: .bottomLeading, startRadius: 0,
                    endRadius: w * 0.8)
                LinearGradient(
                    stops: [
                        .init(color: glow.opacity(0.08), location: 0),
                        .init(color: glow.opacity(tier == .premium ? 0.18 : 0.52), location: 0.34),
                        .init(color: glow.opacity(0.03), location: 0.72),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .frame(width: w * 0.68, height: w * 0.68).mask(Mark()).rotationEffect(.degrees(-3)).offset(
                    x: -w * 0.023, y: -w * 0.052)
            }.frame(width: w, height: geo.size.height, alignment: .topLeading).clipped()
        }.allowsHitTesting(false)
    }
}

struct CheckingCard: View {
    let member: Member
    let caption: String
    var focused = false
    var body: some View {
        Color.clear.aspectRatio(1.88, contentMode: .fit)
            .background(CardFace(tier: member.tier))
            .overlay {
                GeometryReader { geo in
                    let w = geo.size.width
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("buckme").font(.system(size: w * 0.067, weight: .semibold, design: .rounded))
                                .tracking(
                                    -0.8)
                            if member.tier != .standard {
                                Text(member.tier.word.uppercased()).font(.system(size: w * 0.032, weight: .medium))
                                    .tracking(w * 0.007)
                            }
                        }.foregroundStyle(.white.opacity(0.65))
                        Spacer(minLength: 1)
                        Text(dollars(member.visibleBalance)).font(
                            .system(size: w * 0.143, weight: .bold, design: .default)
                        )
                        .tracking(-1.4).monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(
                            0.55
                        )
                        .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, w * 0.014).padding(
                            .bottom, w * 0.017
                        ).accessibilityIdentifier("available")
                        CapsuleLabel(
                            text: caption, symbol: member.frozen ? "lock.fill" : "creditcard", light: true)
                    }.padding(w * 0.043).frame(width: w, height: geo.size.height)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .saturation(member.frozen ? 0.05 : 1)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(
                    .white.opacity(focused ? 0.94 : 0), lineWidth: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous).inset(by: -2).stroke(
                    focused ? Color(hex: 0x302042) : .clear, lineWidth: 2))
    }
}

struct GoalBar: View {
    let amount: Int
    let target: Int
    var body: some View {
        GeometryReader { geo in
            let ratio = max(0, min(1, CGFloat(amount) / CGFloat(max(1, target))))
            ZStack(alignment: .leading) {
                Color(hex: 0xF6F5F9)
                Color.grape.frame(width: amount > 0 ? max(4, geo.size.width * ratio) : 0)
            }.clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Color.ink.opacity(0.14), lineWidth: 1.2))
        }.frame(height: 9).accessibilityHidden(true)
    }
}

struct Buddy: View {
    let level: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var float = false
    static func color(_ index: Int) -> Color {
        Color(hex: [0xADB2BB, 0xC6C1CC, 0xD1C1EB, 0xBDE6E4, 0xF8DBAC, 0xF8C1DD][index])
    }
    var body: some View {
        GeometryReader { p in
            let size = min(p.size.height * 0.63, p.size.width * 0.56)
            ZStack {
                Ellipse().fill(.black.opacity(float ? 0.13 : 0.24)).frame(
                    width: size * (float ? 0.43 : 0.51), height: size * 0.08
                )
                .blur(radius: size * 0.016).offset(y: size * 0.49)
                Image("Buddy\(level)").resizable().scaledToFit().frame(width: size, height: size)
                    .offset(y: float ? -size * 0.061 : -size * 0.011)
            }.frame(width: p.size.width, height: p.size.height)
        }.background(Self.color(level)).accessibilityHidden(true)
            .onAppear {
                if !reduce {
                    withAnimation(.easeInOut(duration: 1.85).repeatForever(autoreverses: true)) { float = true }
                }
            }
    }
}

struct MenuRow: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Text(text).font(.system(size: 18)).multilineTextAlignment(.leading)
            Spacer(minLength: 6)
            Image(systemName: "chevron.right").font(.system(size: 17)).foregroundStyle(Color.grape)
        }.padding(.vertical, 16).padding(.horizontal, 15).foregroundStyle(Color.ink).background(Color.white)
    }
}
