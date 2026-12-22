import SwiftUI

struct Home: View {
    @EnvironmentObject private var wallet: Wallet
    var b: Ledger { wallet.book }
    private var top: some View {
        ZStack {
            HStack {
                Button {
                    wallet.panel = .settings
                } label: {
                    Mark().foregroundStyle(Color.grape).frame(width: 37, height: 37).frame(width: 44, height: 46)
                }.accessibilityLabel(b.t("元交设置", "BuckMe Settings")).accessibilityIdentifier("settingsLogo")
                Spacer()
                Button {
                    wallet.panel = .settings
                } label: {
                    HStack(spacing: -9) {
                        Portrait(member: b.holder, index: b.active)
                        Portrait(member: b.members[1 - b.active], index: 1 - b.active)
                    }.frame(height: 48)
                }.accessibilityLabel(b.t("编辑模拟数据与成员", "Edit Data and Members")).accessibilityIdentifier("settings")
            }.padding(.leading, 10).padding(.trailing, 17)
            if b.holder.tier != .standard {
                Button {
                    wallet.push(.benefits)
                } label: {
                    Text(b.holder.tier.label(b.english)).font(.system(size: 18, weight: .medium)).padding(
                        .horizontal, 24
                    )
                    .frame(height: 35).foregroundStyle(.white).background(b.holder.tier.badge, in: Capsule())
                }.accessibilityIdentifier("tier")
            }
        }.frame(height: 57).background(Color.white.ignoresSafeArea(edges: .top))
            .overlay(alignment: .bottom) { Divider().opacity(0.45) }
    }
    private var family: some View {
        VStack(spacing: 0) {
            Buddy(level: b.level).aspectRatio(1.88, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text(dollars(b.savings)).font(.system(size: 31, weight: .semibold)).foregroundStyle(Color.grape)
                .lineLimit(1).minimumScaleFactor(0.72).padding(.vertical, 13)
            GoalBar(amount: b.savings, target: b.nextGoal).padding(.horizontal, 52)
            Text(b.progressLabel).font(.system(size: 19)).foregroundStyle(Color.ink.opacity(0.83))
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 5).padding(.vertical, 12)
            CapsuleLabel(text: b.t("家庭储蓄", "Family Savings")).padding(.horizontal, 8).padding(.bottom, 8)
        }.padding(9).background(.white, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
    }
    private var finder: some View {
        VStack(spacing: 13) {
            HStack(alignment: .bottom) {
                HandAndCard().frame(width: 66, height: 76).padding(.leading, 5)
                Spacer()
                Text(b.t("查找 ATM", "ATM Finder")).font(.system(size: 27, weight: .semibold))
            }
            CapsuleLabel(text: b.t("设置目的地", "Set Destination"), symbol: "banknote")
        }.padding(17).foregroundStyle(Color.ink).background(
            .white, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }
    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                VStack(spacing: 15) {
                    Button {
                        wallet.push(.checking)
                    } label: {
                        CheckingCard(
                            member: b.holder,
                            caption: b.holder.frozen
                                ? b.t("活期账户已冻结", "Checking Account Frozen") : b.t("活期账户", "Checking Account"),
                            focused: true)
                    }.accessibilityIdentifier("checking").accessibilityLabel(b.t("活期账户", "Checking Account"))
                        .accessibilityValue(dollars(b.holder.visibleBalance))
                    Button {
                        wallet.push(.savings)
                    } label: {
                        family
                    }
                    .accessibilityLabel(b.t("家庭储蓄", "Family Savings")).accessibilityValue(dollars(b.savings))
                    .accessibilityIdentifier("savings")
                    if b.holder.tier != .standard {
                        Button {
                            wallet.push(.benefits)
                        } label: {
                            HStack(spacing: 10) {
                                CardFace(tier: b.holder.tier).frame(width: 44, height: 31).clipShape(
                                    RoundedRectangle(cornerRadius: 4))
                                Text(b.t("福利", "Perks")).font(.system(size: 20)).foregroundStyle(Color.ink)
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 19))
                            }.padding(11).background(.white, in: RoundedRectangle(cornerRadius: 9))
                        }.accessibilityIdentifier("perks")
                    }
                    Button {
                        wallet.push(.finder)
                    } label: {
                        finder
                    }.accessibilityIdentifier("finder")
                    Text(b.t("常见问题", "FAQs")).font(.system(size: 21, weight: .bold)).foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 3)
                    VStack(spacing: 0) {
                        ForEach(0..<3) { index in
                            if index > 0 { Divider().padding(.leading, 15) }
                            Button {
                                wallet.push(.faq(index))
                            } label: {
                                MenuRow(text: FAQ.title(index, b))
                            }.accessibilityIdentifier("faq\(index)")
                        }
                    }.background(.white).clipShape(RoundedRectangle(cornerRadius: 15))
                    Button {
                        wallet.panel = .settings
                    } label: {
                        Label(b.t("编辑模拟数据", "Edit Simulation Data"), systemImage: "slider.horizontal.3")
                            .font(.system(size: 16, weight: .medium)).frame(height: 44)
                    }.accessibilityIdentifier("editData")
                    Text(b.t("元交 · 离线模拟，所有金额均为虚构", "BuckMe  ·  Offline simulation. Fictional balances only."))
                        .font(.footnote).foregroundStyle(Color.muted).multilineTextAlignment(.center).padding(
                            .top, -13)
                }.padding(.horizontal, 18).padding(.top, 21).padding(.bottom, 28)
            }
        }.buttonStyle(Press()).background(Color.lavender.ignoresSafeArea())
    }
}

struct HandAndCard: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 3).stroke(Color.grape, lineWidth: 2.3).frame(width: 37, height: 54)
            Capsule().fill(Color.grape).frame(width: 2.3, height: 36).offset(x: 9, y: 9)
            Circle().stroke(Color.grape, lineWidth: 2.3).frame(width: 10, height: 10).offset(x: 20, y: 9)
            Image(systemName: "hand.point.up.left.fill").font(.system(size: 48)).foregroundStyle(.white).offset(
                x: 18, y: 25)
            Image(systemName: "hand.point.up.left").font(.system(size: 48)).foregroundStyle(Color.ink).offset(
                x: 18, y: 25)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).accessibilityHidden(true)
    }
}

struct Checking: View {
    @EnvironmentObject private var wallet: Wallet
    var b: Ledger { wallet.book }
    var body: some View {
        VStack(spacing: 0) {
            Header(title: b.t("活期账户", "Checking Account"))
            ScrollView {
                VStack(spacing: 16) {
                    CheckingCard(member: b.holder, caption: b.t("限额 ", "Limit ") + brief(b.holder.cap))
                    if b.holder.frozen {
                        Label(b.t("活期账户已冻结", "Checking Account Frozen"), systemImage: "lock.fill")
                            .font(.headline).foregroundStyle(Color.muted)
                    }
                    if b.pending > 0 {
                        Button {
                            wallet.push(.history(.checking))
                        } label: {
                            MenuRow(text: b.t("待处理收款  ", "Pending payments  ") + dollars(b.pending)).clipShape(
                                RoundedRectangle(cornerRadius: 13))
                        }.accessibilityIdentifier("pending")
                    }
                }.padding(.horizontal, 19).padding(.vertical, 24)
            }
            Dock {
                ActionButton(label: b.t("向他人付款", "Pay Someone"), id: "pay", primary: true) { wallet.push(.payees) }
                ActionButton(label: b.t("元交自己", "Buck Yourself"), id: "saveMoney") {
                    wallet.push(.amount(.save, ""))
                }
                .disabled(b.holder.frozen)
                ActionButton(label: b.t("查看交易记录", "View Transactions"), id: "history") {
                    wallet.push(.history(.checking))
                }
            }
        }.background(Color.lavender.ignoresSafeArea())
    }
}

struct Savings: View {
    @EnvironmentObject private var wallet: Wallet
    var b: Ledger { wallet.book }
    var body: some View {
        VStack(spacing: 0) {
            Header(title: b.t("家庭储蓄", "Family Savings"))
            GeometryReader { geometry in
                let h = geometry.size.height
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Buddy(level: b.level).frame(height: max(138, min(h - 271, h * 0.46)))
                        Button {
                            wallet.push(.milestones)
                        } label: {
                            VStack(spacing: h < 485 ? 14 : 19) {
                                Text(dollars(b.savings)).font(.system(size: 32, weight: .semibold)).lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                Text(b.stageName).font(.system(size: 20)).padding(.horizontal, 18).frame(
                                    height: 37
                                )
                                .overlay(Capsule().strokeBorder(Color.grape, lineWidth: 1.4))
                                HStack(spacing: 21) {
                                    ForEach(0..<4) { index in
                                        Image(systemName: b.level > index ? "checkmark" : "lock")
                                            .font(.system(size: 15, weight: .medium)).frame(width: 31, height: 31)
                                            .foregroundStyle(b.level > index ? Color.white : Color.grape)
                                            .background(b.level > index ? Color.grape : .clear, in: Circle())
                                            .overlay(Circle().strokeBorder(Color.grape, lineWidth: 1.7))
                                    }
                                }
                                GoalBar(amount: b.savings, target: b.nextGoal).padding(.horizontal, 39)
                                Text(b.progressLabel).foregroundStyle(Color.ink.opacity(0.85)).font(
                                    .system(size: 19)
                                ).lineLimit(1).minimumScaleFactor(0.68)
                            }.foregroundStyle(Color.grape).padding(.vertical, h < 485 ? 14 : 21).padding(
                                .horizontal, 13
                            )
                            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }.buttonStyle(Press()).accessibilityIdentifier("goals").padding(.horizontal, 17).padding(
                            .bottom, 16)
                    }
                }
            }
            Dock {
                ActionButton(label: b.t("元交自己", "Buck Yourself"), id: "saveMoney", primary: true) {
                    wallet.push(.amount(.save, ""))
                }
                .disabled(b.holder.frozen)
                ActionButton(label: b.t("查看交易记录", "View Transactions"), id: "history") {
                    wallet.push(.history(.savings))
                }
            }
        }.background(Buddy.color(b.level).ignoresSafeArea())
    }
}

struct Milestones: View {
    @EnvironmentObject private var wallet: Wallet
    var b: Ledger { wallet.book }
    var body: some View {
        VStack(spacing: 0) {
            Header(title: b.t("储蓄目标", "Savings Goals"))
            ScrollView {
                VStack(spacing: 12) {
                    Text(b.progressLabel).font(.system(size: 21, weight: .semibold)).foregroundStyle(Color.grape)
                        .padding(.vertical, 8)
                    if let custom = b.customGoal {
                        Text(b.t("自定义目标  ", "Custom goal  ") + dollars(custom)).font(.headline)
                    }
                    ForEach(Ledger.goals.indices, id: \.self) { index in
                        HStack(spacing: 14) {
                            Image("Buddy\(index+1)").resizable().scaledToFit().frame(width: 63, height: 63)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(dollars(Ledger.goals[index])).font(.title3.bold())
                                Text(
                                    (index == 4 ? b.t("活期奖励 ", "Checking +") : b.t("储蓄利息 ", "Savings +"))
                                        + dollars(Ledger.awards[index])
                                )
                                .font(.subheadline).foregroundStyle(Color.muted)
                            }
                            Spacer()
                            Image(systemName: b.level > index ? "checkmark.circle.fill" : "lock.circle").font(
                                .title
                            )
                            .foregroundStyle(Color.grape)
                        }.padding(13).background(.white, in: RoundedRectangle(cornerRadius: 15))
                    }
                    Text(
                        b.t(
                            "开启达标奖励后，通过「元交自己」首次跨过每个目标时结算一次。直接编辑余额或流水不会触发奖励。",
                            "Each milestone pays once through Buck Yourself when rewards are on. Manual edits never trigger rewards."
                        )
                    )
                    .font(.footnote).foregroundStyle(Color.muted).lineSpacing(4).padding(.horizontal, 6)
                }.padding(17)
            }
        }.background(Color.lavender.ignoresSafeArea())
    }
}

struct Benefits: View {
    @EnvironmentObject private var wallet: Wallet
    var b: Ledger { wallet.book }
    var body: some View {
        VStack(spacing: 0) {
            Header(title: b.t("福利", "Perks"))
            ScrollView {
                VStack(spacing: 13) {
                    CheckingCard(member: b.holder, caption: b.holder.tier.label(b.english))
                    ForEach(0..<4) { i in
                        let open = b.holder.tier.rawValue >= [1, 2, 2, 3][i]
                        HStack(spacing: 12) {
                            Image(
                                systemName: [
                                    "car.fill", "house.fill", "wrench.and.screwdriver.fill", "paintbrush.fill",
                                ][i]
                            )
                            .frame(width: 46, height: 46).font(.system(size: 22)).foregroundStyle(Color.grape)
                            .background(Color.lavender, in: Circle())
                            Text(
                                b.english
                                    ? ["20% off rides", "20% off garages", "20% off repairs", "10% off liveries"][
                                        i]
                                    : ["坐我行行程享八折", "购买车库享八折", "所有维修享八折", "涂装享九折"][i]
                            ).font(.headline)
                            Spacer()
                            Image(systemName: open ? "checkmark.circle.fill" : "lock").foregroundStyle(
                                open ? Color.grape : Color.muted)
                        }.padding(15).background(.white, in: RoundedRectangle(cornerRadius: 13))
                    }
                    Text(b.t("模拟福利仅供展示，可在双头像中切换账户等级。", "Display only. Tap the home avatars to change tiers."))
                        .font(
                            .footnote
                        ).foregroundStyle(Color.muted)
                }.padding(18)
            }
        }.background(Color.lavender.ignoresSafeArea())
    }
}

struct FAQ: View {
    @EnvironmentObject private var wallet: Wallet
    var b: Ledger { wallet.book }
    let index: Int
    static func title(_ index: Int, _ book: Ledger) -> String {
        (book.english
            ? ["How do limits work?", "When will my account upgrade?", "How does Family Savings work?"]
            : ["账户限额如何运作？", "我的账户何时升级？", "家庭储蓄账户如何运作？"])[index]
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ScrollView {
                VStack(alignment: .leading, spacing: 27) {
                    Text(Self.title(index, b)).font(.system(size: 22, weight: .bold))
                    switch index {
                    case 0:
                        Text(
                            b.t(
                                "当前活期限额为 \(dollars(b.holder.cap))。如果剩余额度不够，收到的钱会先显示为待处理，直到能整笔存入。",
                                "Your checking limit is \(dollars(b.holder.cap)). Incoming payments wait until the full amount fits."
                            ))
                        Text(
                            b.t(
                                "到 ATM 取款，或通过「元交自己」转入家庭储蓄，即可腾出空间。",
                                "Withdraw cash at an ATM or use Buck Yourself to make room."))
                    case 1:
                        Text(
                            b.t(
                                "所有等级都提供活期账户、家庭储蓄和 ATM 服务。白银、黄金与黑卡还会解锁更高限额和更多福利。",
                                "Every tier includes Checking, Family Savings and ATM access. Silver, Gold and Premium unlock extra perks and higher limits."
                            ))
                        Text(
                            b.t(
                                "点首页右上角的双头像，选择成员并切换等级，也可以自己填写限额。",
                                "Tap the home avatars to select a member, switch tiers or set a custom limit."))
                    default:
                        Text(
                            b.t(
                                "两位成员各有活期账户，共用一笔家庭储蓄。转入的钱会锁定，无法通过 ATM 取出或用于付款。",
                                "Two checking accounts share one Family Savings balance. Money moved into savings is locked and cannot be spent or withdrawn."
                            ))
                        Text(
                            b.t(
                                "点击家庭储蓄页的进度卡就能查看目标和奖励。要手动改数值，请点首页双头像。",
                                "Tap the progress card in Family Savings to see all goals and rewards. Use the home avatars for manual adjustments."
                            ))
                    }
                }.font(.system(size: 19)).lineSpacing(6).frame(maxWidth: .infinity, alignment: .leading)
            }
            ActionButton(label: b.t("知道了", "Got It"), id: "gotIt", primary: true) { wallet.back() }
        }.padding(20).foregroundStyle(Color.ink).background(Color.white.ignoresSafeArea())
    }
}
