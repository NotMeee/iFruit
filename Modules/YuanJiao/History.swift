import SwiftUI

extension Movement {
    var symbol: String {
        switch self {
        case .send: return "arrow.up.right"
        case .receive: return "arrow.down.left"
        case .deposit: return "banknote"
        case .withdraw: return "wallet.pass"
        case .save: return "arrow.down.to.line"
        case .bonus: return "gift"
        case .interest: return "percent"
        case .savingsOut: return "minus"
        }
    }
}

struct History: View {
    @EnvironmentObject private var wallet: Wallet
    let account: Account
    @State private var filter = 0
    @State private var search = ""
    private var b: Ledger { wallet.book }
    private var filtered: [Entry] {
        b.history(account).filter { e in
            let plus = e.kind.factor(for: account) > 0
            if (filter == 1 && (!plus || e.pending)) || (filter == 2 && plus) || (filter == 3 && !e.pending) {
                return false
            }
            let value = [
                e.displayName(b.english), e.kind.label(b.english), e.note, b.members[e.owner].name,
                String(e.amount),
            ].joined(separator: " ")
            return search.isEmpty || value.localizedCaseInsensitiveContains(search)
        }
    }
    private func row(_ item: Entry) -> some View {
        let positive = item.kind.factor(for: account) > 0
        let accent = item.pending ? Color(hex: 0x895C09) : positive ? .grape : .ink
        let initials = item.displayName(b.english)
        return Button {
            wallet.panel = .entry(account, item)
        } label: {
            HStack(spacing: 11) {
                Image(systemName: item.pending ? "clock" : item.kind.symbol).font(
                    .system(size: 19, weight: .medium)
                )
                .foregroundStyle(accent).frame(width: 41, height: 41).background(
                    item.pending ? Color(hex: 0xFFF3D4) : .lavender, in: Circle())
                VStack(alignment: .leading, spacing: 5) {
                    Text(initials).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    HStack(spacing: 4) {
                        if account == .savings {
                            Text(b.members[item.owner].name).lineLimit(1).frame(maxWidth: 62, alignment: .leading)
                        }
                        Text(item.date, format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }.font(.system(size: 13)).foregroundStyle(Color.muted)
                    if !item.note.isEmpty {
                        Text(item.note).font(.footnote).lineLimit(2).foregroundStyle(Color.muted)
                    }
                }
                Spacer(minLength: 1)
                VStack(alignment: .trailing, spacing: 5) {
                    Text((positive ? "+" : "−") + dollars(item.amount)).monospacedDigit().font(
                        .system(size: 17, weight: .semibold)
                    )
                    .lineLimit(1).minimumScaleFactor(0.64).foregroundStyle(accent)
                    Text(item.pending ? b.t("待处理", "Pending") : item.kind.label(b.english)).lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .font(.caption).foregroundStyle(item.pending ? accent : .muted)
                }.layoutPriority(1)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
            }.padding(.vertical, 15).padding(.horizontal, 12).foregroundStyle(Color.ink).background(.white)
        }.buttonStyle(Press()).accessibilityIdentifier("entry-" + item.id.uuidString)
    }
    var body: some View {
        VStack(spacing: 0) {
            Header(title: b.t("交易记录", "Transactions"), trailing: "plus") { wallet.panel = .entry(account, nil) }
            HStack {
                Text(account == .checking ? b.t("活期账户", "Checking Account") : b.t("家庭储蓄", "Family Savings"))
                Spacer()
                Text(dollars(account == .checking ? b.holder.visibleBalance : b.savings)).bold().monospacedDigit()
                    .accessibilityIdentifier("historyBalance")
            }.font(.system(size: 18)).foregroundStyle(Color.grape).padding(17).background(.white)
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                        TextField(b.t("搜索名称、金额或备注", "Name, amount or note"), text: $search)
                            .accessibilityIdentifier(
                                "search")
                        if !search.isEmpty {
                            Button {
                                search = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(Color.muted)
                            }
                        }
                    }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 12))
                    Picker("", selection: $filter) {
                        Text(b.t("全部", "All")).tag(0)
                        Text(b.t("收入", "In")).tag(1)
                        Text(b.t("支出", "Out")).tag(2)
                        if account == .checking { Text(b.t("待处理", "Pending")).tag(3) }
                    }.pickerStyle(.segmented)
                    if filtered.isEmpty {
                        VStack(spacing: 15) {
                            Image(systemName: "list.bullet.rectangle").font(.system(size: 40)).foregroundStyle(
                                Color.grape)
                            Text(b.t("暂无交易记录", "No transactions")).font(.headline)
                            Button(b.t("新增记录", "Add a transaction")) { wallet.panel = .entry(account, nil) }
                        }.frame(maxWidth: .infinity).padding(.vertical, 58).background(
                            .white, in: RoundedRectangle(cornerRadius: 16))
                    } else {
                        LazyVStack(spacing: 1) { ForEach(filtered) { entry in row(entry) } }.clipShape(
                            RoundedRectangle(cornerRadius: 15))
                        Text(b.t("轻点任一记录即可编辑或删除。", "Tap a transaction to edit or delete it."))
                            .font(.footnote).foregroundStyle(Color.muted)
                    }
                }.padding(15)
            }.scrollDismissesKeyboard(.interactively)
        }.background(Color.lavender.ignoresSafeArea())
    }
}

struct EntryEditor: View {
    @EnvironmentObject private var wallet: Wallet
    @Environment(\.dismiss) private var dismiss
    let account: Account
    let original: Entry?
    @State private var edit: Entry
    @State private var adjust: Bool
    @State private var error = ""
    @State private var failed = false
    @State private var remove = false
    private var b: Ledger { wallet.book }
    private var operations: [Movement] { Movement.allCases.filter { $0.factor(for: account) != 0 } }

    init(book: Ledger, account: Account, original: Entry?) {
        self.account = account
        self.original = original
        _edit = State(
            initialValue: original
                ?? Entry(owner: book.active, kind: account == .checking ? .receive : .interest, amount: 100))
        _adjust = State(initialValue: original == nil)
    }

    private func commit(deleting: Bool) {
        var next = b
        var updated = edit
        updated.title = String(edit.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
        updated.note = String(edit.note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        if !updated.kind.canQueue { updated.pending = false }
        do {
            try next.edit(old: original, new: deleting ? nil : updated, adjust: adjust)
            try wallet.commit(next)
            dismiss()
        } catch let issue {
            error = issue.localizedDescription
            if adjust {
                error += b.t(" 也可以关闭「同步调整余额」仅修改记录。", " Turn off Adjust balances to edit the record only.")
            }
            failed = true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(b.t("类型", "Type"), selection: $edit.kind) {
                        ForEach(operations, id: \.self) { item in Text(item.label(b.english)).tag(item) }
                    }.accessibilityIdentifier("operation")
                    NumberRow(title: b.t("金额", "Amount"), value: $edit.amount, id: "entryAmount")
                    TextField(b.t("交易名称或对方姓名", "Title or name"), text: $edit.title).accessibilityIdentifier(
                        "entryName"
                    )
                    .onChange(of: edit.title) { if $0.count > 50 { edit.title = String($0.prefix(50)) } }
                    TextField(b.t("备注（选填）", "Note (optional)"), text: $edit.note, axis: .vertical).lineLimit(1...4)
                        .onChange(of: edit.note) { if $0.count > 160 { edit.note = String($0.prefix(160)) } }
                    DatePicker(
                        b.t("交易时间", "Date"), selection: $edit.date, displayedComponents: [.date, .hourAndMinute])
                    if account == .savings {
                        Picker(b.t("成员", "Member"), selection: $edit.owner) {
                            ForEach(b.members.indices, id: \.self) { i in Text(b.members[i].name).tag(i) }
                        }
                    }
                } header: {
                    Text(account == .checking ? b.t("活期账户", "Checking Account") : b.t("家庭储蓄", "Family Savings"))
                }
                Section {
                    Toggle(b.t("同步调整余额", "Adjust balances"), isOn: $adjust).accessibilityIdentifier(
                        "adjustBalance")
                } footer: {
                    Text(
                        adjust
                            ? b.t(
                                "保存或删除时会按差额调整相关账户。超出限额的收款将进入待处理。",
                                "Saving or deleting applies the difference to affected balances. Excess incoming amounts stay pending."
                            )
                            : b.t(
                                "只修改流水，保持现有余额。元交自己在两个账户中共用同一条记录。",
                                "Only edit the record, keeping balances intact. Buck Yourself is shared across both accounts."
                            ))
                }
                if original != nil {
                    Section {
                        Button(b.t("删除记录", "Delete transaction"), role: .destructive) { remove = true }
                            .accessibilityIdentifier("deleteEntry")
                    }
                }
            }.scrollContentBackground(.hidden).background(Color.lavender).scrollDismissesKeyboard(.interactively)
                .navigationTitle(
                    original == nil ? b.t("新增记录", "Add Transaction") : b.t("编辑记录", "Edit Transaction")
                )
                .navigationBarTitleDisplayMode(.inline).toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(b.t("取消", "Cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(b.t("保存", "Save")) { commit(deleting: false) }.disabled(edit.amount == 0)
                            .accessibilityIdentifier("saveEntry")
                    }
                }.doneKey(b.english)
        }.alert(b.t("无法保存", "Couldn’t Save"), isPresented: $failed) {
            Button(b.t("知道了", "OK")) {}
        } message: {
            Text(error)
        }
        .confirmationDialog(
            b.t("确认删除这条记录？", "Delete this transaction?"), isPresented: $remove, titleVisibility: .visible
        ) {
            Button(b.t("确认删除", "Delete"), role: .destructive) { commit(deleting: true) }
            Button(b.t("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(
                adjust
                    ? b.t("相关余额将同步调整。", "Balances will be adjusted.") : b.t("现有余额将保持不变。", "Balances won’t change.")
            )
        }
    }
}
