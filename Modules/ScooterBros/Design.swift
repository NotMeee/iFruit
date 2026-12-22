import SwiftUI

extension Color {
    static let mintInk = Color(red: 0.35, green: 0.975, blue: 0.80)
    static let mintBright = Color(red: 0.64, green: 1, blue: 0.95)
    static let slate = Color(red: 0.153, green: 0.15, blue: 0.218)
    static let darkRow = Color(red: 0.096, green: 0.093, blue: 0.13)
    static let mutedInk = Color(red: 0.73, green: 0.73, blue: 0.80)
}

struct Night: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0), .init(color: .black, location: 0.88),
                .init(color: .slate.opacity(0.7), location: 1),
            ], startPoint: .top, endPoint: .bottom
        )
        .background(Color.black).ignoresSafeArea()
    }
}

struct Tile: ButtonStyle {
    var focus = false
    var color = Color.slate
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: focus || configuration.isPressed ? 10 : 6, style: .continuous)
        configuration.label.foregroundStyle(.white).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            .background(configuration.isPressed ? Color(white: 0.28) : color, in: shape)
            .overlay(shape.strokeBorder(focus || configuration.isPressed ? .white : .clear, lineWidth: 1.8))
            .scaleEffect(configuration.isPressed ? 0.986 : 1)
            .animation(.easeOut(duration: 0.11), value: configuration.isPressed)
    }
}

struct ActionRow: View {
    var label: String
    var symbol: String?
    var focus = false
    var action: () -> Void
    init(_ label: String, _ symbol: String? = nil, focus: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.symbol = symbol
        self.focus = focus
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack {
                Text(label).font(.system(size: 19, weight: .bold)).lineLimit(2).minimumScaleFactor(0.82)
                Spacer(minLength: 4)
                if let symbol {
                    Group {
                        if symbol == "mappin" {
                            Image(systemName: "mappin.circle.fill").font(.system(size: 30))
                                .symbolRenderingMode(.palette).foregroundStyle(Color.slate, Color.mintBright)
                        } else {
                            Image(systemName: symbol).font(.system(size: symbol == "pencil" ? 20 : 16, weight: .bold))
                                .foregroundStyle(Color.slate)
                                .frame(width: 30, height: 30).background(Color.mintBright, in: Circle())
                        }
                    }.shadow(color: .mintInk.opacity(0.23), radius: 4)
                }
            }.padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 56)
        }.buttonStyle(Tile(focus: focus))
    }
}

struct Bar: View {
    @EnvironmentObject var store: GarageStore
    var title: String
    var icon: String?
    var label = ""
    var action: (() -> Void)?
    init(_ title: String, icon: String? = nil, label: String = "", action: (() -> Void)? = nil) {
        self.title = title
        self.icon = icon
        self.label = label
        self.action = action
    }
    var body: some View {
        ZStack {
            Text(title).font(.system(size: 19, weight: .bold)).lineLimit(1).minimumScaleFactor(0.65)
                .padding(.horizontal, 58).accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Button(action: store.back) {
                    Image(systemName: "chevron.left").frame(width: 52, height: 52).contentShape(Rectangle())
                }
                .accessibilityIdentifier("back").accessibilityLabel(store.en ? "Back" : "返回")
                Spacer()
                if let action {
                    Button(action: action) {
                        Group {
                            if let icon {
                                Image(systemName: icon)
                            } else {
                                Text(label).font(.body.bold()).foregroundStyle(Color.mintInk)
                            }
                        }
                        .frame(minWidth: 52, minHeight: 52).contentShape(Rectangle())
                    }.accessibilityLabel(label).accessibilityIdentifier("barAction")
                }
            }.font(.system(size: 20, weight: .medium)).buttonStyle(.plain)
        }.background(Color.slate.ignoresSafeArea(edges: .top))
    }
}

struct PageContent<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { content() }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 18).padding(
                    .bottom, 28)
        }.scrollDismissesKeyboard(.interactively)
    }
}

struct Caption: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.subheadline).foregroundStyle(Color.mutedInk).lineSpacing(3).fixedSize(
            horizontal: false, vertical: true)
    }
}

struct ValueLine: View {
    let label: String
    let value: String
    var color: Color = .white
    init(_ label: String, _ value: String, _ color: Color = .white) {
        self.label = label
        self.value = value
        self.color = color
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).foregroundStyle(Color.mutedInk)
            Spacer(minLength: 0)
            Text(value).fontWeight(.medium).foregroundStyle(color).multilineTextAlignment(.trailing)
        }.font(.body).padding(.vertical, 3)
    }
}

struct BuckTag: View {
    @EnvironmentObject var store: GarageStore
    var body: some View {
        HStack(spacing: 9) {
            Text(store.en ? "BuckMe" : "元交").font(.system(size: 17, weight: .medium))
            Image("ScooterBrosMark").resizable().scaledToFit().frame(width: 22, height: 22).foregroundStyle(
                Color(red: 0.73, green: 0.45, blue: 1)
            )
            .shadow(color: .purple.opacity(0.6), radius: 4)
        }.padding(.horizontal, 13).frame(height: 38).background(.black.opacity(0.86), in: Capsule())
    }
}

struct Portrait: View {
    @EnvironmentObject var store: GarageStore
    var slot: Int
    var size: CGFloat
    var change = PhotoChange()
    var body: some View {
        Group {
            if let photo = change.data.flatMap({ UIImage(data: $0) })
                ?? (change.remove ? nil : store.photo(store.settings.drivers[slot].photo))
            {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Image(slot == 0 ? "ScooterBrosAvatarA" : "ScooterBrosAvatarB").resizable().scaledToFill()
            }
        }.frame(width: size, height: size).clipShape(Circle()).overlay(
            Circle().strokeBorder(.white.opacity(0.48), lineWidth: 1.1))
    }
}

struct AutoArt: View {
    @EnvironmentObject var store: GarageStore
    var car: Vehicle
    var change = PhotoChange()
    var compact = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            if let image = change.data.flatMap({ UIImage(data: $0) })
                ?? (change.remove ? nil : store.photo(car.photo))
            {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFill().frame(width: w, height: h)
                    .clipped()
            } else {
                ZStack {
                    if !compact {
                        LinearGradient(
                            colors: [Color.slate, Color(red: 0.08, green: 0.09, blue: 0.15)], startPoint: .top,
                            endPoint: .bottom)
                        RadialGradient(
                            colors: [Color.mintInk.opacity(0.18), Color.clear], center: .center, startRadius: 0,
                            endRadius: w * 0.61)
                        Rectangle().fill(.white.opacity(0.08)).frame(height: 1).offset(y: h * 0.26)
                        Ellipse().fill(.black.opacity(0.65)).frame(width: w * 0.8, height: h * 0.085).blur(radius: 7)
                            .offset(y: h * 0.31)
                    }
                    Image("Auto\(car.art)").resizable().interpolation(.high).scaledToFit().frame(
                        width: compact ? w : w * 0.90, height: h * 0.9)
                }.frame(width: w, height: h)
            }
        }.clipShape(RoundedRectangle(cornerRadius: compact ? 5 : 10))
    }
}

struct GoneView: View {
    @EnvironmentObject var store: GarageStore
    var body: some View {
        VStack {
            Bar(store.en ? "Garage" : "车库")
            Spacer()
            Button(store.en ? "My Vehicles" : "我的载具", action: store.home)
            Spacer()
        }
    }
}

extension View {
    func panel() -> some View {
        self.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(
            Color.darkRow, in: RoundedRectangle(cornerRadius: 10))
    }
}
