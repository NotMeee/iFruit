import SwiftUI

struct PremiumCard: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let line = LinearGradient(
                colors: [.clear, .white.opacity(0.42), .white, .white.opacity(0.42), .clear], startPoint: .leading,
                endPoint: .trailing)
            ZStack {
                Color.black
                Canvas { context, size in
                    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                        CGPoint(x: x * size.width, y: y * size.height)
                    }
                    var tracks = Path()
                    tracks.move(to: point(0.31, 1))
                    tracks.addCurve(to: point(0.86, -0.23), control1: point(0.31, 0.25), control2: point(0.39, 0.03))
                    tracks.move(to: point(0.63, 1))
                    tracks.addCurve(to: point(1.15, 0.17), control1: point(0.63, 0.41), control2: point(0.73, 0.17))
                    context.stroke(tracks, with: .color(.white.opacity(0.135)), lineWidth: size.width * 0.158)
                }
                VStack(spacing: w * 0.05) {
                    Image("ScooterWord").resizable().interpolation(.high).scaledToFit().frame(width: w * 0.61)
                        .shadow(color: .mintInk.opacity(0.35), radius: w * 0.018)
                    VStack(spacing: w * 0.012) {
                        lane(line, w)
                        Text("PREMIUM").font(.system(size: w * 0.047, weight: .semibold)).tracking(w * 0.043)
                            .padding(.leading, w * 0.043).shadow(color: .white.opacity(0.3), radius: 2)
                        lane(line, w)
                    }
                }
            }.frame(width: w, height: g.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 13)).overlay(
                    RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.85), lineWidth: 1.8))
        }.aspectRatio(1.27, contentMode: .fit).accessibilityElement(children: .ignore).accessibilityLabel(
            "Scooter Bros Premium")
    }
    func lane(_ gradient: LinearGradient, _ width: CGFloat) -> some View {
        VStack(spacing: 2) {
            gradient.frame(height: 1.5)
            gradient.frame(height: 0.75)
        }.frame(width: width * 0.72)
    }
}

struct PremiumView: View {
    @EnvironmentObject var store: GarageStore
    var en: Bool { store.en }
    var body: some View {
        let p = store.settings
        GeometryReader { size in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PremiumCard()
                    if p.premium {
                        Text(en ? "Today’s free services" : "今日免费服务").font(.title3.bold())
                        HStack(spacing: 10) {
                            ForEach(0..<Preferences.quota, id: \.self) { index in
                                Image(systemName: "car.fill").font(.title2).frame(maxWidth: .infinity, minHeight: 50)
                                    .background(
                                        index < p.credits ? Color.mintInk : .slate,
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                                    .foregroundStyle(index < p.credits ? Color.black : .mutedInk)
                            }
                        }
                        Caption(
                            en
                                ? "\(p.credits) of 5 left. Once you use all five, standard rates apply until credits reset at local midnight."
                                : "剩余 \(p.credits) 次，每天零点重置。当日用完后，继续使用服务按原价收费。")
                    } else {
                        Text(
                            en
                                ? "Upgrade once for 5 daily credits. Use them for any of our services at no extra cost."
                                : "升级至高级会员，每天获得 5 次免费额度，可用于送车、维修、补能或取回载具。"
                        )
                        .font(.system(size: 20, weight: .semibold)).lineSpacing(4).fixedSize(
                            horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 10)
                    if p.premium {
                        ActionRow(en ? "Back" : "返回", focus: true, action: store.back)
                    } else {
                        ValueLine(en ? "Simulated BuckMe balance" : "元交模拟余额", dollars(p.balance), .mintBright)
                        VStack(spacing: 12) {
                            ActionRow(en ? "Upgrade ($12,500)" : "升级（$12,500）", focus: true) {
                                if store.change({ try $0.upgrade(at: Date()) }) {
                                    store.back()
                                    store.notify(en ? "Premium unlocked" : "已升级至高级会员")
                                }
                            }.accessibilityIdentifier("buyPremium")
                            ActionRow(en ? "Cancel" : "取消", action: store.back).accessibilityIdentifier("back")
                        }
                    }
                }.frame(minHeight: max(0, size.size.height - 40), alignment: .top).padding(20)
            }
        }.background(Night())
    }
}

struct AccountView: View {
    @EnvironmentObject var store: GarageStore
    var en: Bool { store.en }
    var body: some View {
        let p = store.settings
        VStack(spacing: 0) {
            Bar(en ? "Scooter Bros" : "飞车兄弟")
            PageContent {
                HStack(spacing: 18) {
                    ForEach(0..<2, id: \.self) { index in
                        HStack(spacing: 9) {
                            Portrait(slot: index, size: 46)
                            Text(p.drivers[index].name).font(.headline).lineLimit(2)
                        }.frame(maxWidth: .infinity)
                    }
                }.padding(.vertical, 8)
                HStack {
                    BuckTag()
                    Spacer()
                    Text(dollars(p.balance)).font(.title2.bold()).minimumScaleFactor(0.6).lineLimit(1)
                        .accessibilityIdentifier("balance")
                }.panel()
                if let active = store.active { CurrentService(ticket: active) }
                ActionRow(en ? "Edit Data" : "数据设置", "slider.horizontal.3", focus: true) {
                    store.accessibleEditor(.settings)
                }.accessibilityIdentifier("preferences")
                ActionRow(en ? "Orders" : "订单记录", "clock.arrow.circlepath") { store.push(.history) }
                    .accessibilityIdentifier("orders")
                ActionRow(
                    p.premium
                        ? (en ? "Premium  ·  \(p.credits)/5" : "高级会员  ·  剩余 \(p.credits)/5 次")
                        : Service.premium.label(en), "star.fill"
                ) { store.push(.membership) }.accessibilityIdentifier("join")
                ActionRow(en ? "Add Vehicle" : "添加载具", "plus") { store.accessibleEditor(.add(nil)) }
                Toggle(
                    en ? "Show vehicle photos" : "列表显示车辆照片",
                    isOn: Binding(get: { p.showPhotos }, set: { v in store.change { $0.preferences.showPhotos = v } })
                )
                .font(.headline).panel().accessibilityIdentifier("showPhotos")
                Caption(
                    en
                        ? "Local simulation. Payments and vehicles are fictional. This balance is separate from the BuckMe app. Hold a vehicle to edit it."
                        : "长按首页的载具可编辑资料。车辆服务与消费均为本地模拟，此处余额与独立的「元交」应用分开保存。")
            }
        }.background(Night())
    }
}
