import ImageIO
import PhotosUI
import SwiftUI

struct NumberRow: View {
    let title: String
    @Binding var value: Int
    let id: String
    var body: some View {
        HStack {
            Text(title).lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
            Spacer(minLength: 7)
            Digits(value: $value, id: id).frame(minWidth: 85, maxWidth: 161)
        }.frame(minHeight: 30)
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var wallet: Wallet
    @State var draft: Ledger
    @State private var preset: Tier = .standard
    @State private var applyPreset = false
    @State private var failure = ""
    @State private var showFailure = false
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    private var en: Bool { draft.english }
    private func t(_ cn: String, _ en: String) -> String { draft.t(cn, en) }
    private var tier: Binding<Tier> {
        Binding(
            get: { draft.holder.tier },
            set: { value in
                draft.holder.tier = value
                draft.holder.cap = max(draft.holder.checking, value.cap)
            })
    }
    private var member: some View {
        Section {
            HStack(spacing: 13) {
                ForEach(0..<2) { i in
                    let selected = draft.active == i
                    Button {
                        endEditing()
                        draft.active = i
                    } label: {
                        VStack(spacing: 7) {
                            Portrait(member: draft.members[i], index: i, size: 56)
                                .overlay(alignment: .bottomTrailing) {
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.grape)
                                            .background(.white, in: Circle())
                                    }
                                }
                            Text(draft.members[i].name).font(.headline).lineLimit(1).frame(height: 22)
                        }.frame(maxWidth: .infinity).padding(9)
                            .foregroundStyle(selected ? Color.grape : Color.muted)
                            .background(
                                selected ? Color.lavender : Color.clear, in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(.plain).accessibilityIdentifier("member\(i)")
                }
            }
            HStack {
                Text(t("姓名", "Name"))
                TextField(t("填写姓名", "Name"), text: $draft.holder.name).multilineTextAlignment(.trailing)
                    .foregroundStyle(Color.grape)
                    .onChange(of: draft.holder.name) {
                        if $0.count > 18 { draft.holder.name = String($0.prefix(18)) }
                    }.accessibilityIdentifier("memberName")
            }
            HStack {
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(t("更换头像", "Change Photo"), systemImage: "photo.on.rectangle")
                }.buttonStyle(.borderless)
                Spacer()
                if loading { ProgressView() }
                if draft.holder.picture != nil {
                    Button(t("恢复默认", "Restore")) { draft.holder.picture = nil }.buttonStyle(.borderless)
                }
            }
        } header: {
            Text(t("选择当前成员", "Active member"))
        } footer: {
            Text(
                t(
                    "点头像切换不同成员的活期账户和随身现金，两人共用家庭储蓄。",
                    "Tap to switch between individual accounts. Both members share Family Savings."))
        }
    }
    private var amountSection: some View {
        Section {
            NumberRow(title: t("活期余额", "Checking"), value: $draft.holder.checking, id: "editChecking")
            NumberRow(title: t("随身现金", "Cash"), value: $draft.holder.cash, id: "editCash")
            NumberRow(title: t("家庭储蓄", "Family Savings"), value: $draft.savings, id: "editSavings")
        } header: {
            Text(t("模拟金额 · 美元", "Simulated dollars"))
        } footer: {
            Text(
                t(
                    "直接改金额不会新增流水。输入整数，最多 9 位。超过当前限额时会同步提高限额。",
                    "Use up to nine digits. Editing balances doesn’t add transactions. Limits rise to fit larger amounts."
                ))
        }
    }
    @ViewBuilder private var options: some View {
        Section {
            Picker(t("账户等级", "Tier"), selection: tier) {
                ForEach(Tier.allCases, id: \.self) { level in Text(level.label(en)).tag(level) }
            }.pickerStyle(.segmented).accessibilityIdentifier("tierSelector")
            NumberRow(title: t("活期限额", "Checking limit"), value: $draft.holder.cap, id: "editLimit")
            Toggle(t("冻结活期账户", "Freeze Checking"), isOn: $draft.holder.frozen).accessibilityIdentifier("frozen")
        } header: {
            Text(t("卡片与账户", "Card and account"))
        } footer: {
            Text(
                t(
                    "冻结后活期显示 $0，实际模拟余额仍保留。解冻或腾出空间后，符合条件的待处理款项会自动入账。",
                    "Freezing shows $0 without changing your balance. Pending payments clear when the account is open and has room."
                ))
        }
        Section {
            Toggle(
                t("自定义储蓄目标", "Custom goal"),
                isOn: Binding(
                    get: { draft.customGoal != nil },
                    set: { value in
                        draft.customGoal = value ? draft.nextGoal : nil
                    })
            ).accessibilityIdentifier("customGoal")
            if draft.customGoal != nil {
                NumberRow(
                    title: t("目标金额", "Goal"),
                    value: Binding(get: { draft.customGoal ?? 0 }, set: { draft.customGoal = $0 }), id: "editGoal")
            }
            Toggle(t("达标自动发放奖励", "Goal rewards"), isOn: $draft.autoInterest).accessibilityIdentifier("awards")
        } header: {
            Text(t("储蓄计划", "Savings"))
        } footer: {
            Text(
                t(
                    "自定义目标控制进度条。达标后继续使用默认阶段。奖励按照原有五个阶段结算。",
                    "A custom goal overrides the progress bar until reached. Rewards use the five built-in milestones."
                ))
        }
        Section {
            Picker(t("语言", "Language"), selection: $draft.english) {
                Text("简体中文").tag(false)
                Text("English").tag(true)
            }.accessibilityIdentifier("language")
            Toggle(t("触感反馈", "Haptics"), isOn: $draft.haptic)
        }
        Section {
            Picker(t("场景", "Scenario"), selection: $preset) {
                ForEach(Tier.allCases, id: \.self) { option in
                    Text(option == .standard ? t("初始账户", "Welcome") : option.label(en)).tag(option)
                }
            }.accessibilityIdentifier("preset")
            Button(t("载入此场景并重置账本…", "Load scenario and reset…"), role: .destructive) { applyPreset = true }
                .accessibilityIdentifier("reset")
        } header: {
            Text(t("预设数据", "Sample data"))
        } footer: {
            Text(
                t(
                    "预设会替换两位成员、头像、金额和流水。\n\n元交 1.0 · 离线模拟\n所有数据仅保存在本机，所有交易均为虚构。",
                    "Loading a scenario replaces both members, photos, balances and records.\n\nBuckMe 1.0 · Offline simulation\nAll data stays on this device. All transactions are fictional."
                ))
        }
    }
    private func save() {
        var book = draft
        for i in book.members.indices {
            book.members[i].name = book.members[i].name.trimmingCharacters(in: .whitespacesAndNewlines)
            book.members[i].cap = max(book.members[i].cap, book.members[i].checking)
        }
        if book.savings > book.ceiling { book.customGoal = book.savings }
        book.markReached()
        book.settle()
        do {
            try wallet.commit(book)
            dismiss()
        } catch {
            failure = error.localizedDescription
            showFailure = true
        }
    }
    private static func scale(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 540,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let side = min(cg.width, cg.height)
        let rect = CGRect(x: (cg.width - side) / 2, y: (cg.height - side) / 2, width: side, height: side)
        return cg.cropping(to: rect).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.84) }
    }
    private func importPicture(_ item: PhotosPickerItem) {
        let index = draft.active
        loading = true
        Task {
            defer {
                loading = false
                photo = nil
            }
            if let data = try? await item.loadTransferable(type: Data.self), let image = Self.scale(data) {
                draft.members[index].picture = image
            } else {
                failure = t("未能读取头像，请换张图片。", "Choose a different photo.")
                showFailure = true
            }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                member
                amountSection
                options
            }.disabled(loading).scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden)
                .background(
                    Color.lavender
                )
                .navigationTitle(t("编辑模拟数据", "Edit Data")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(t("取消", "Cancel")) { dismiss() }.accessibilityIdentifier("cancelEdit")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(t("保存", "Save")) { save() }.disabled(loading).accessibilityIdentifier(
                            "saveSettings")
                    }
                }.doneKey(en)
        }.interactiveDismissDisabled(draft != wallet.book || loading)
            .onChange(of: photo) { if let value = $0 { importPicture(value) } }
            .alert(t("无法保存", "Couldn’t Save"), isPresented: $showFailure) {
                Button(t("知道了", "OK")) {}
            } message: {
                Text(failure)
            }
            .confirmationDialog(
                t("替换所有模拟数据？", "Replace all simulation data?"), isPresented: $applyPreset,
                titleVisibility: .visible
            ) {
                Button(t("确认重置", "Reset"), role: .destructive) {
                    var updated = Ledger.sample(preset, english: en)
                    updated.haptic = draft.haptic
                    do {
                        try wallet.commit(updated)
                        dismiss()
                    } catch {
                        failure = error.localizedDescription
                        showFailure = true
                    }
                }
                Button(t("取消", "Cancel"), role: .cancel) {}
            } message: {
                Text(
                    t("此操作会立即覆盖两个账户的资料和流水。", "Both accounts and their transactions will be replaced immediately."))
            }
    }
}
