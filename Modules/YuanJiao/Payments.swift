import SwiftUI

// One integer editing path for both simulations and the data editor.
struct Digits: View {
    @Binding var value: Int
    let id: String
    var large = false
    @FocusState private var typing: Bool
    var body: some View {
        let text = Binding<String>(
            get: {
                if typing { return value == 0 ? "" : String(value) }
                return dollars(value)
            },
            set: { input in
                let clean = input.compactMap { $0.wholeNumberValue }.filter { (0...9).contains($0) }.prefix(9).map(
                    String.init
                ).joined()
                value = Int(clean) ?? 0
            })
        TextField("0", text: text).keyboardType(.numberPad).focused($typing)
            .font(large ? .system(size: 43, weight: .bold) : .system(size: 17, weight: .medium))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.48)
            .multilineTextAlignment(large ? .center : .trailing).foregroundStyle(Color.grape)
            .accessibilityIdentifier(id)
    }
}

extension View {
    func doneKey(_ en: Bool) -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(en ? "Done" : "完成") { endEditing() }.accessibilityIdentifier("closeKeyboard")
            }
        }
    }
}
func endEditing() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

struct PersonIcon: View {
    let name: String
    var body: some View {
        let seed = Int(name.unicodeScalars.first?.value ?? 0)
        Text(String(name.prefix(1)).uppercased()).font(.system(size: 21, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44).background(
                Color(hex: [0x9B4EB4, 0x6756BD, 0xCD6F6A, 0x8465CF, 0x228684][seed % 5]), in: Circle())
    }
}

struct Payees: View {
    @EnvironmentObject private var wallet: Wallet
    @State private var receiving = false
    @State private var search = ""
    var b: Ledger { wallet.book }
    var typed: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var names: [String] {
        var seen = Set<String>()
        let history = b.records.filter { $0.kind == .send || $0.kind == .receive }.map(\.title)
        let all = [typed] + history + ["Alex Cruz", "Maya Rios", "Nico Santos", "Ocean Garage", "Coastal Motors"]
        return all.filter {
            !$0.isEmpty && seen.insert($0.lowercased()).inserted
                && (typed.isEmpty || $0.localizedCaseInsensitiveContains(typed))
        }
    }
    func select(_ name: String) {
        endEditing()
        wallet.push(.amount(receiving ? .receive : .send, name))
    }
    var body: some View {
        VStack(spacing: 0) {
            Header(title: receiving ? b.t("模拟收款", "Receive Money") : b.t("向他人付款", "Pay Someone"))
            VStack(spacing: 14) {
                Picker("", selection: $receiving) {
                    Text(b.t("付款", "Pay")).tag(false)
                    Text(b.t("模拟收款", "Receive")).tag(true)
                }.pickerStyle(.segmented).accessibilityIdentifier("direction")
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                    TextField(b.t("搜索或输入任意姓名", "Search or enter any name"), text: $search)
                        .onChange(of: search) { value in if value.count > 36 { search = String(value.prefix(36)) }
                        }
                        .submitLabel(.go).onSubmit { if !typed.isEmpty { select(typed) } }.accessibilityIdentifier(
                            "recipient")
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Color.muted)
                        }
                    }
                }.padding(13).background(.white, in: RoundedRectangle(cornerRadius: 12))
            }.padding(16)
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(names, id: \.self) { name in
                        Button {
                            select(name)
                        } label: {
                            HStack(spacing: 13) {
                                PersonIcon(name: name)
                                Text(name).lineLimit(1).font(.system(size: 19, weight: .medium)).foregroundStyle(
                                    Color.ink)
                                Spacer()
                                Image(systemName: "chevron.right")
                            }.padding(14).background(Color.white)
                        }.buttonStyle(Press()).accessibilityIdentifier("person-" + name)
                    }
                }.clipShape(RoundedRectangle(cornerRadius: 15))
                Text(b.t("本机模拟，不会联系对方或转移真实资金。", "Local simulation only. No contact or real transfer."))
                    .font(.footnote).foregroundStyle(Color.muted).padding(.vertical, 13)
            }.scrollDismissesKeyboard(.interactively).padding(.horizontal, 16)
        }.background(Color.lavender.ignoresSafeArea())
    }
}

struct AmountPage: View {
    @EnvironmentObject private var wallet: Wallet
    let kind: Movement
    let person: String
    @State private var value: Int = 100
    @State private var note = ""
    @State private var confirming = false
    @State private var receipt: Receipt?
    @State private var initial = true
    private var b: Ledger { wallet.book }
    private var isPeer: Bool { kind == .send || kind == .receive }
    private var top: Int { kind == .receive ? max(10_000, b.holder.cap) : b.maximum(kind) }
    private var floor: Int { b.minimum(kind) }
    private var queue: Bool { kind == .receive && (b.holder.frozen || value > b.holder.cap - b.holder.checking) }
    private var forecast: (member: Member, savings: Int, notice: String?) {
        var simulated = b
        guard let result = try? simulated.move(kind, amount: value) else {
            return (b.holder, b.savings, nil)
        }
        var notes: [String] = []
        if result.interest > 0 { notes.append(b.t("达标奖励 +", "Goal reward +") + dollars(result.interest)) }
        if result.released > 0 { notes.append(b.t("待处理入账 +", "Released +") + dollars(result.released)) }
        return (simulated.holder, simulated.savings, notes.isEmpty ? nil : notes.joined(separator: " · "))
    }
    private var presets: [Int] {
        var options = [floor, 100, 500, 1000, 5000, 10000, 50000, 100000, 500000, top]
        if kind == .save { options.append(b.nextGoal - b.savings) }
        return Set(options.filter { $0 >= floor && $0 <= top }).sorted()
    }
    private var previous: Int? { presets.last { $0 < value } }
    private var next: Int? { presets.first { $0 > value } }
    private var action: String {
        switch kind {
        case .save: return b.t("元交自己", "Buck Yourself")
        case .send: return b.t("付款", "Pay")
        case .receive: return b.t("模拟收款", "Receive")
        case .deposit: return b.t("存款", "Deposit")
        default: return b.t("取款", "Withdraw")
        }
    }
    private var sub: String {
        if value == top && kind != .receive { return b.t("全部", "Maximum") }
        if value == floor { return b.t("最低金额", "Minimum") }
        if kind == .save && value == b.nextGoal - b.savings { return b.t("达到目标", "Reach Goal") }
        return b.t("点击金额修改", "Tap amount to edit")
    }
    private var prompt: String {
        switch kind {
        case .save:
            return b.t("转账完成后您将无法将其取出。是否确定？", "Once transferred, these funds can’t be withdrawn. Continue?")
        case .send:
            return b.t("向 \(person) 模拟支付 \(dollars(value))？", "Simulate paying \(person) \(dollars(value))?")
        case .receive:
            return b.t(
                "模拟收到来自 \(person) 的 \(dollars(value))？", "Simulate receiving \(dollars(value)) from \(person)?")
        case .deposit: return b.t("确定向活期账户存入 \(dollars(value))？", "Deposit \(dollars(value)) into Checking?")
        default: return b.t("确定从活期账户取出 \(dollars(value))？", "Withdraw \(dollars(value)) from Checking?")
        }
    }
    private func adjust(_ value: Int?) {
        guard let value else { return }
        endEditing()
        self.value = value
        if b.haptic { UISelectionFeedbackGenerator().selectionChanged() }
    }
    private func execute() {
        guard confirming, receipt == nil else { return }
        var updated = b
        do {
            let result = try updated.move(
                kind, amount: value, title: person, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
            try wallet.commit(updated)
            confirming = false
            withAnimation(.easeOut(duration: 0.23)) { receipt = result }
            if b.haptic { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        } catch {
            confirming = false
            wallet.alert = error.localizedDescription
        }
    }
    private var amountField: some View {
        VStack(spacing: 0) {
            Digits(value: $value, id: "amount", large: true).frame(height: 87)
            Divider()
            HStack {
                Button {
                    adjust(previous)
                } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 48)
                }.disabled(previous == nil).opacity(previous == nil ? 0.13 : 1).accessibilityIdentifier("less")
                Spacer()
                Text(sub).font(.system(size: 18)).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(
                    0.75)
                Spacer()
                Button {
                    adjust(next)
                } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 48)
                }.disabled(next == nil).opacity(next == nil ? 0.13 : 1).accessibilityIdentifier("more")
            }.font(.system(size: 19)).foregroundStyle(Color.ink)
        }.padding(.horizontal, 12).background(.white, in: RoundedRectangle(cornerRadius: 11))
    }
    private func line(_ title: String, _ detail: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                if icon == "card" {
                    CardFace(tier: b.holder.tier)
                } else if icon == "pig" {
                    Piggy().stroke(style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round)).frame(
                        width: 24, height: 19)
                } else {
                    Image(systemName: icon).font(.system(size: 19))
                }
            }.frame(width: 43, height: 30).clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4).strokeBorder(
                        icon == "card" ? .clear : Color.grape, lineWidth: 1.45))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 19)).lineLimit(1).minimumScaleFactor(0.7)
                Text(detail).font(.system(size: 20, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }.foregroundStyle(Color.ink)
            Spacer(minLength: 0)
        }.padding(.vertical, 15)
    }
    private func checkingLine(_ member: Member) -> some View {
        line(b.t("活期账户", "Checking Account"), dollars(member.visibleBalance), icon: "card")
    }
    @ViewBuilder private func otherLine(_ member: Member, _ saved: Int) -> some View {
        if kind == .save {
            line(b.t("家庭储蓄", "Family Savings"), dollars(saved), icon: "pig")
            Text(b.t("目标 ", "Goal ") + brief(b.nextGoal)).font(.system(size: 18)).foregroundStyle(Color.muted)
                .padding(.leading, 53).padding(.top, -6)
            GoalBar(amount: saved, target: b.nextGoal).padding(.vertical, 15)
        } else if isPeer {
            line(person, dollars(value), icon: "person.fill")
        } else {
            line(b.t("随身现金", "Pocket Cash"), dollars(member.cash), icon: "banknote")
        }
    }
    private var preview: some View {
        let projection = forecast
        return VStack(alignment: .leading, spacing: 0) {
            if kind.checkingFactor < 0 {
                checkingLine(projection.member)
            } else {
                otherLine(projection.member, projection.savings)
            }
            Divider().overlay(alignment: .trailing) {
                Image(systemName: "chevron.down").font(.system(size: 13)).foregroundStyle(Color.muted)
                    .frame(width: 28, height: 28).background(.white, in: Circle()).overlay(
                        Circle().stroke(Color.mist))
            }
            if kind.checkingFactor < 0 {
                otherLine(projection.member, projection.savings)
            } else {
                checkingLine(projection.member)
            }
            if let notice = projection.notice {
                Text(notice).foregroundStyle(Color.grape).font(.subheadline).padding(.bottom, 14)
            }
        }.padding(.horizontal, 15).background(.white, in: RoundedRectangle(cornerRadius: 11))
    }
    private var panel: some View {
        Dock {
            Text(prompt).font(.system(size: 19)).foregroundStyle(Color.ink).lineSpacing(4).frame(
                maxWidth: .infinity, alignment: .leading)
            ActionButton(label: b.t("确认", "Confirm"), id: "confirm", icon: "checkmark") { execute() }
                .overlay(
                    RoundedRectangle(cornerRadius: 9).strokeBorder(Color.ink, lineWidth: 1.9).allowsHitTesting(
                        false)
                )
            ActionButton(label: b.t("取消", "Cancel"), id: "decline", icon: "xmark") {
                confirming = false
            }
        }
    }
    var body: some View {
        ZStack(alignment: .bottom) {
            if let receipt {
                Success(receipt: receipt).transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Header(title: b.t("金额", "Amount"))
                        ScrollView {
                            VStack(spacing: 11) {
                                amountField
                                preview
                                if isPeer {
                                    TextField(b.t("备注（选填）", "Note (optional)"), text: $note).padding(15)
                                        .background(.white, in: RoundedRectangle(cornerRadius: 11))
                                        .onChange(of: note) { if $0.count > 80 { note = String($0.prefix(80)) } }
                                        .accessibilityIdentifier("note")
                                }
                                if let problem = b.problem(kind, amount: value) {
                                    Text(problem).foregroundStyle(Color(hex: 0xAB2452)).font(.subheadline).padding(
                                        .vertical, 5)
                                } else if queue {
                                    Text(
                                        b.t(
                                            "当前无法整笔存入，收款将处于待处理状态。",
                                            "This payment will remain pending until it fits.")
                                    )
                                    .font(.subheadline).foregroundStyle(Color.muted)
                                }
                            }.padding(16)
                        }.scrollDismissesKeyboard(.interactively)
                    }.accessibilityHidden(confirming)
                        .overlay {
                            if confirming {
                                Color.black.opacity(0.30).ignoresSafeArea(edges: .top)
                                    .onTapGesture { confirming = false }
                            }
                        }
                    if confirming {
                        panel.background(Color.black.opacity(0.30))
                    } else {
                        Dock {
                            ActionButton(label: action, id: "proceed", primary: true) {
                                endEditing()
                                confirming = true
                            }.disabled(b.problem(kind, amount: value) != nil)
                            ActionButton(label: b.t("取消", "Cancel"), id: "cancelAmount") { wallet.back() }
                        }
                    }
                }
            }
        }.background(Color.lavender.ignoresSafeArea()).doneKey(b.english)
            .onAppear {
                if initial {
                    initial = false
                    value = max(floor, min(100, top))
                }
            }
    }
}

struct Success: View {
    @EnvironmentObject private var wallet: Wallet
    let receipt: Receipt
    var b: Ledger { wallet.book }
    @State private var shown = false
    var body: some View {
        VStack(spacing: 15) {
            ScrollView {
                VStack(spacing: 19) {
                    RoundedRectangle(cornerRadius: 14).fill(
                        Color(hex: receipt.entry.pending ? 0xFDE8AC : 0xBDEED7)
                    )
                    .aspectRatio(1.05, contentMode: .fit)
                    .overlay {
                        Image(systemName: receipt.entry.pending ? "clock" : "checkmark").font(
                            .system(size: 37, weight: .medium)
                        )
                        .foregroundStyle(.white).frame(width: 78, height: 78)
                        .background(
                            LinearGradient(
                                colors: [Color.grape, Color(hex: 0x9A32CE)], startPoint: .top, endPoint: .bottom),
                            in: Circle()
                        )
                        .scaleEffect(shown ? 1 : 0.33)
                    }
                    Text(receipt.entry.pending ? b.t("待处理", "Pending") : b.t("元交完成", "Bucking Complete"))
                        .font(.system(size: 27, weight: .semibold)).accessibilityIdentifier("result")
                    Text(
                        receipt.entry.pending
                            ? b.t("空间充足且账户可用时将自动入账。", "Your payment will settle when space is available.")
                            : b.t("资金已成功转移！", "Money successfully moved!")
                    )
                    .font(.system(size: 19))
                    if receipt.interest > 0 {
                        Text(b.t("达标奖励  +", "Goal reward  +") + dollars(receipt.interest)).foregroundStyle(
                            Color.grape
                        ).font(.headline)
                    }
                    if receipt.released > 0 {
                        Text(b.t("待处理款项已入账  +", "Pending payments released  +") + dollars(receipt.released)).font(
                            .subheadline)
                    }
                    Text(b.t("本地模拟 · 未发生真实交易", "Simulation only · No real payment")).foregroundStyle(Color.muted)
                        .font(.footnote)
                }.multilineTextAlignment(.center)
            }
            ActionButton(label: b.t("完成", "Done"), id: "finish", primary: true) {
                wallet.back()
                if wallet.path.last == .payees { wallet.back() }
            }
        }.padding(18).foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.ignoresSafeArea()).onAppear {
                withAnimation(.spring(response: 0.43, dampingFraction: 0.64)) { shown = true }
            }
    }
}
