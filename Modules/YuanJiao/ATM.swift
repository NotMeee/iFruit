import SwiftUI

private struct Stop {
    let name: String
    let label: String
    let distance: String
    let x: CGFloat
    let y: CGFloat
    static let all: [Stop] = [
        Stop(name: "海湾大道", label: "Bayside Drive", distance: "320 m", x: 0.36, y: 0.58),
        Stop(name: "棕榈码头", label: "Palm Marina", distance: "840 m", x: 0.72, y: 0.32),
        Stop(name: "日落广场", label: "Sunset Plaza", distance: "1.2 km", x: 0.17, y: 0.28),
    ]
}

// The street grid and all three locations are drawn locally. They are fictional.
private struct District: View {
    @Binding var selected: Int
    var body: some View {
        GeometryReader { p in
            let w = p.size.width
            let h = p.size.height
            let spot = Stop.all[selected]
            ZStack {
                Canvas { canvas, size in
                    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w * x, y: h * y) }
                    let lake = Color(hex: 0xACA4E1)
                    canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(lake))
                    var blocks = Path()
                    for (x, x2) in [
                        (0.0, 0.17), (0.17, 0.36), (0.36, 0.52), (0.52, 0.6), (0.66, 0.72), (0.72, 0.86),
                        (0.86, 1.1),
                    ] {
                        for (y, y2) in [
                            (-0.2, 0.12), (0.12, 0.28), (0.28, 0.41), (0.41, 0.58), (0.58, 0.78), (0.78, 0.94),
                            (0.94, 1.1),
                        ] {
                            if (x > 0.65 && y > 0.58) || (x > 0.71 && y > 0.41) || (x < 0.1 && y < 0) { continue }
                            let r = CGRect(x: x * w, y: y * h, width: (x2 - x) * w, height: (y2 - y) * h)
                            canvas.fill(Path(r), with: .color(.white.opacity(0.85)))
                            let block = Path(roundedRect: r.insetBy(dx: 3, dy: 3), cornerRadius: 4)
                            blocks.addPath(block)
                            canvas.fill(
                                block,
                                with: .color(
                                    x == 0.17 && y == 0.41 || x == 0.36 && y == 0.12
                                        ? Color(hex: 0xADDACF) : Color(hex: 0xDBD6EC)))
                        }
                    }
                    var lanes = Path()
                    for i in 0...16 {
                        lanes.move(to: point(-0.25, CGFloat(i) / 9.0))
                        lanes.addLine(to: point(1.1, CGFloat(i) / 9.0 - 0.85))
                    }
                    var clipped = canvas
                    clipped.clip(to: blocks)
                    clipped.stroke(lanes, with: .color(.white.opacity(0.68)), lineWidth: 2.4)
                    var road = Path()
                    road.move(to: point(-0.1, 1.04))
                    road.addQuadCurve(to: point(1.1, 0.03), control: point(0.4, 0.42))
                    canvas.stroke(road, with: .color(.white), lineWidth: 11)
                    canvas.stroke(road, with: .color(Color(hex: 0xF4C993)), lineWidth: 4.5)
                    var route = Path()
                    route.move(to: point(0.52, 0.78))
                    route.addLine(to: point(0.52, 0.58))
                    route.addLine(to: point(spot.x, 0.58))
                    route.addLine(to: point(spot.x, spot.y))
                    canvas.stroke(route, with: .color(.white), style: StrokeStyle(lineWidth: 9, lineJoin: .round))
                    canvas.stroke(route, with: .color(.grape), style: StrokeStyle(lineWidth: 5, lineJoin: .round))
                }
                Circle().fill(Color.grape).frame(width: 15, height: 15).overlay(
                    Circle().stroke(.white, lineWidth: 3)
                )
                .background(Circle().fill(Color.grape.opacity(0.12)).frame(width: 41, height: 41)).position(
                    x: w * 0.52, y: h * 0.78)
                ForEach(Stop.all.indices, id: \.self) { i in
                    let atm = Stop.all[i]
                    let active = selected == i
                    Button {
                        selected = i
                    } label: {
                        Image(systemName: "banknote").font(.system(size: 19, weight: .medium)).frame(
                            width: 39, height: 39
                        )
                        .background(active ? Color.grape : Color.white, in: Circle()).foregroundStyle(
                            active ? Color.white : .grape
                        )
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2)).shadow(
                            color: .black.opacity(0.16), radius: 3, y: 2
                        )
                        .scaleEffect(active ? 1.12 : 1)
                    }.position(x: w * atm.x, y: h * atm.y).accessibilityLabel(atm.label).accessibilityIdentifier(
                        "pin\(i)")
                }
                Text("BAY").tracking(3).font(.system(size: 12, weight: .bold)).foregroundStyle(
                    .white.opacity(0.85)
                )
                .position(x: w * 0.83, y: h * 0.82)
            }
        }.clipShape(RoundedRectangle(cornerRadius: 17))
    }
}

struct Finder: View {
    @EnvironmentObject private var wallet: Wallet
    @State private var selected = 0
    var b: Ledger { wallet.book }
    var body: some View {
        VStack(spacing: 0) {
            Header(title: b.t("查找 ATM", "ATM Finder"))
            ScrollView {
                VStack(spacing: 13) {
                    District(selected: $selected).aspectRatio(1.39, contentMode: .fit)
                    VStack(spacing: 0) {
                        ForEach(Stop.all.indices, id: \.self) { index in
                            let stop = Stop.all[index]
                            if index > 0 { Divider().padding(.leading, 15) }
                            Button {
                                selected = index
                            } label: {
                                HStack(spacing: 11) {
                                    Image(systemName: selected == index ? "checkmark.circle.fill" : "circle").font(
                                        .title2)
                                    Text(b.t(stop.name, stop.label)).font(.headline).foregroundStyle(Color.ink)
                                    Spacer()
                                    Text(stop.distance).foregroundStyle(Color.muted)
                                }.padding(17).background(.white)
                            }.buttonStyle(Press()).accessibilityIdentifier("place\(index)")
                        }
                    }.background(.white).clipShape(RoundedRectangle(cornerRadius: 16))
                    Text(
                        b.t(
                            "虚构街区 · 设置目的地后直接进入模拟 ATM。",
                            "Fictional map · Set a destination to enter its simulated ATM.")
                    )
                    .foregroundStyle(Color.muted).font(.footnote).multilineTextAlignment(.center)
                    if b.holder.frozen {
                        Text(b.t("账户冻结期间无法使用 ATM。", "ATMs are unavailable while your account is frozen."))
                            .foregroundStyle(Color.red).font(.callout)
                    }
                }.padding(16)
            }
            Dock {
                ActionButton(label: b.t("设置目的地", "Set Destination"), id: "visitATM", primary: true) {
                    var updated = b
                    updated.destination = selected
                    do {
                        try wallet.commit(updated)
                        wallet.push(.atm)
                    } catch { wallet.alert = error.localizedDescription }
                }.disabled(b.holder.frozen)
            }
        }.background(Color.lavender.ignoresSafeArea()).onAppear { selected = b.destination }
    }
}

struct Terminal: View {
    @EnvironmentObject private var wallet: Wallet
    var b: Ledger { wallet.book }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Mark().frame(width: 35, height: 35)
                Text(b.t("您的账户", "Your Account")).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.67)
                Spacer(minLength: 2)
                Text(dollars(b.holder.visibleBalance)).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.5)
            }.padding(16).foregroundStyle(Color.grape).background(.white)
            ZStack {
                RadialGradient(
                    colors: [Color(hex: 0xA750DA), Color(hex: 0x6220A6), Color(hex: 0x42107A)], center: .center,
                    startRadius: 0, endRadius: 410)
                Canvas { ctx, size in
                    let stamp = ctx.resolve(Image("YuanJiaoMark").renderingMode(.template))
                    for row in 0..<Int(size.height / 37 + 2) {
                        for col in 0..<Int(size.width / 37 + 2) {
                            let r = CGRect(
                                x: col * 37 + row % 2 * 18 - 12, y: row * 37 - 10, width: 19, height: 19)
                            ctx.draw(stamp, in: r)
                        }
                    }
                }.foregroundStyle(.white).opacity(0.065)
                ViewThatFits(in: .vertical) {
                    actions
                    ScrollView { actions }
                }
            }
            ActionButton(label: b.t("退出", "Exit"), id: "exitATM", primary: true) {
                wallet.path.removeAll()
            }.padding(.horizontal, 25).padding(.vertical, 18)
        }.background(Color.white.ignoresSafeArea())
    }
    private var actions: some View {
        let stop = Stop.all[b.destination]
        return VStack(spacing: 17) {
            Text(b.t(stop.name, stop.label) + "  ·  ATM").font(.title3.bold())
            Text(b.t("随身现金  ", "Pocket cash  ") + dollars(b.holder.cash)).font(.title2.bold())
                .accessibilityIdentifier("pocket")
            Text(b.t("请选择下列选项", "Select one of the following options")).font(.callout)
            ForEach(0..<3) { i in
                Button {
                    if i == 2 {
                        wallet.push(.history(.checking))
                    } else {
                        wallet.push(.amount(i == 0 ? .deposit : .withdraw, b.t(stop.name, stop.label) + " ATM"))
                    }
                } label: {
                    Text((b.english ? ["Deposit", "Withdraw", "Transactions"] : ["存款", "取款", "交易记录"])[i])
                        .font(.system(size: 20, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 54)
                        .foregroundStyle(Color.grape).background(.white, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11).inset(by: -3).stroke(
                                .white.opacity(i == 0 ? 0.83 : 0), lineWidth: 1.6))
                }.buttonStyle(Press()).accessibilityIdentifier(["deposit", "withdraw", "atmHistory"][i])
            }
        }.foregroundStyle(.white).padding(.horizontal, 43).padding(.vertical, 24)
    }
}
