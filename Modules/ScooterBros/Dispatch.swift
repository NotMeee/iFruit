import SwiftUI

struct ChargeLines: View {
    @EnvironmentObject var store: GarageStore
    let bill: Bill
    var cancelled = false
    var body: some View {
        let en = store.en
        let lines = bill.parts(en)
        VStack(spacing: 6) {
            ForEach(lines.indices, id: \.self) { i in ValueLine(lines[i].0, dollars(lines[i].1)) }
            if bill.credit { ValueLine(en ? "Premium credit" : "会员抵扣", "−" + dollars(bill.total), .mintInk) }
            if cancelled && bill.paid > 0 { ValueLine(en ? "Refund" : "已退款", "−" + dollars(bill.paid), .mintInk) }
            Divider().padding(.vertical, 3)
            HStack {
                BuckTag()
                Spacer()
                Text(dollars(cancelled ? 0 : bill.paid)).font(.title2.bold()).monospacedDigit()
            }
        }.panel()
    }
}

struct CheckoutView: View {
    @EnvironmentObject var store: GarageStore
    let id: UUID
    let service: Service
    private var en: Bool { store.en }
    @State private var submitted = false
    var body: some View {
        if let car = store.garage.vehicle(id) {
            let bill = store.garage.quote(car, service, at: Date())
            let balance = store.settings.balance
            VStack(spacing: 0) {
                Bar(en ? "Confirm Service" : "确认服务")
                PageContent {
                    Text(car.serviceName(service, en)).font(.title2.bold())
                    HStack(spacing: 12) {
                        AutoArt(car: car, compact: true).frame(width: 103, height: 54)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(car.title).font(.headline)
                            Caption(
                                service == .fuel || car.parking == .near
                                    ? car.place.title(en) : "\(car.place.title(en)) → \(Place.hotel.title(en))")
                        }
                    }.panel()
                    ChargeLines(bill: bill)
                    if bill.credit {
                        ValueLine(
                            en ? "Free services today" : "今日剩余次数",
                            "\(store.settings.credits) → \(max(0,store.settings.credits-1))", .mintInk)
                    } else {
                        ValueLine(
                            en ? "Available balance" : "可用余额", dollars(balance),
                            bill.paid > balance ? .orange : .white)
                    }
                    if let previous = store.garage.personal(car.driver), previous.id != car.id, service != .fuel {
                        Caption(
                            en
                                ? "\(previous.title) will return to the garage when this vehicle arrives."
                                : "送达后，\(previous.title) 将自动回到车库。")
                    }
                    if bill.paid > balance {
                        Text(en ? "Insufficient funds" : "模拟余额不足").font(.headline).foregroundStyle(.orange)
                        ActionRow(en ? "Edit Balance" : "调整余额", "slider.horizontal.3", focus: true) {
                            store.accessibleEditor(.settings)
                        }.accessibilityIdentifier("fixFunds")
                    } else {
                        Caption(
                            en
                                ? "About \(store.settings.seconds)s. Simulated payment. Cancel before completion for a full refund."
                                : "预计 \(store.settings.seconds) 秒。仅使用模拟余额，完成前取消将全额返还。")
                        ActionRow(
                            bill.credit
                                ? (en ? "Use 1 credit" : "使用 1 次免费服务")
                                : (en ? "Confirm (\(dollars(bill.paid)))" : "确认支付（\(dollars(bill.paid))）"),
                            focus: true
                        ) {
                            guard !submitted else { return }
                            submitted = true
                            if store.change({ try $0.request(id, bill: bill, at: Date()) }),
                                let current = store.active
                            {
                                if store.settings.haptics {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                }
                                store.path = Array(store.path.dropLast()) + [.receipt(current.id)]
                            } else {
                                submitted = false
                            }
                        }.disabled(submitted).accessibilityIdentifier("confirmCharge")
                    }
                    ActionRow(en ? "Cancel" : "取消", action: store.back).accessibilityIdentifier("cancelCharge")
                }
            }.background(Night())
        } else {
            GoneView()
        }
    }
}

struct ReceiptView: View {
    @EnvironmentObject var store: GarageStore
    let id: UUID
    @State private var cancel = false
    private var en: Bool { store.en }

    var body: some View {
        if let ticket = store.garage.tickets.first(where: { $0.id == id }) {
            let service = ticket.bill.service
            VStack(spacing: 0) {
                Bar(ticket.vehicle?.serviceName(service, en) ?? service.label(en))
                PageContent {
                    if ticket.status == .working, let car = ticket.vehicle {
                        working(ticket, car)
                    } else {
                        HStack(spacing: 10) {
                            Image(
                                systemName: ticket.status == .completed
                                    ? "checkmark.circle.fill" : "xmark.circle.fill"
                            )
                            .font(.title).foregroundStyle(
                                ticket.status == .completed ? Color.mintInk : Color.mutedInk)
                            Text(result(ticket)).font(.title2.bold()).accessibilityIdentifier("outcome")
                        }
                        if let car = ticket.vehicle {
                            Text(car.title).font(.headline)
                            AutoArt(car: store.garage.vehicle(car.id) ?? car).aspectRatio(2.3, contentMode: .fit)
                        }
                        if ticket.status == .cancelled {
                            Caption(
                                ticket.bill.credit
                                    ? (en ? "Your credit was returned to the original service day." : "已退回下单当天的会员次数。")
                                    : (en ? "Your simulated payment has been refunded." : "费用已退回模拟账户。"))
                        }
                    }
                    ChargeLines(bill: ticket.bill, cancelled: ticket.status == .cancelled)
                    VStack {
                        ValueLine(en ? "Order" : "订单号", ticket.number)
                        ValueLine(en ? "Placed" : "下单时间", stamp(ticket.start, en: en))
                        if let car = ticket.vehicle {
                            ValueLine(en ? "Plate" : "车牌", car.plate.isEmpty ? "—" : car.plate)
                        }
                    }.panel()
                    ActionRow(en ? "My Vehicles" : "返回我的载具", focus: ticket.status != .working, action: store.home)
                        .accessibilityIdentifier("goHome")
                }
            }.background(Night())
                .alert(en ? "Cancel this service?" : "取消这笔订单？", isPresented: $cancel) {
                    Button(en ? "Cancel Service" : "确认取消", role: .destructive) {
                        store.refresh()
                        if store.active?.id == id { store.change { try $0.cancel(id, at: Date()) } }
                    }
                    Button(en ? "Keep" : "继续服务", role: .cancel) {}
                } message: {
                    Text(
                        en
                            ? "Payments or credits will be returned. The vehicle will stay where it is."
                            : "费用或次数将退回，载具保留原位。")
                }
        } else {
            GoneView()
        }
    }

    func result(_ ticket: Ticket) -> String {
        if ticket.status == .cancelled { return en ? "Cancelled" : "已取消" }
        switch ticket.bill.service {
        case .delivery: return en ? "Delivered" : "载具已送达"
        case .repair: return en ? "Repaired" : "维修完成"
        case .retrieve: return en ? "Retrieved" : "载具已取回"
        case .premium: return en ? "Premium unlocked" : "已开通高级会员"
        case .fuel: return ticket.vehicle?.electric == true ? (en ? "Recharged" : "已充满电") : (en ? "Refueled" : "已加满油")
        }
    }
    @ViewBuilder func working(_ ticket: Ticket, _ car: Vehicle) -> some View {
        Text(car.title).font(.title2.bold())
        let driving = ticket.bill.service == .delivery || ticket.bill.service == .retrieve
        let text = driving ? (en ? "On the way" : "正在送车") : (en ? "In service" : "正在服务")
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let progress = ticket.progress(context.date)
            VStack(spacing: 14) {
                if driving {
                    CoastMap(
                        place: car.place.rawValue, impounded: car.parking == .impounded, delivery: progress,
                        english: en
                    )
                    .aspectRatio(1.38, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 11))
                    .animation(.linear(duration: 0.25), value: progress)
                } else {
                    AutoArt(car: car).aspectRatio(2.05, contentMode: .fit)
                }
                HStack {
                    Text(text).font(.headline)
                    Spacer()
                    Text("\(ticket.remaining(context.date)) s").monospacedDigit().font(.title3.bold())
                        .foregroundStyle(Color.mintInk)
                }
                ProgressView(value: progress).tint(.mintInk)
            }
        }
        ActionRow(en ? "Cancel Service" : "取消订单") { cancel = true }.accessibilityIdentifier("cancelService")
    }
}

private func stamp(_ date: Date, en: Bool) -> String {
    date.formatted(.dateTime.year().month().day().hour().minute().locale(Locale(identifier: en ? "en_US" : "zh_CN")))
}

struct HistoryView: View {
    @EnvironmentObject var store: GarageStore
    var vehicleID: UUID? = nil
    @State private var confirming = false
    private var en: Bool { store.en }
    var body: some View {
        let orders = store.garage.tickets.filter { vehicleID == nil || $0.vehicle?.id == vehicleID }
        VStack(spacing: 0) {
            Bar(vehicleID.flatMap(store.garage.vehicle)?.title ?? (en ? "Orders" : "订单记录"))
            if orders.isEmpty {
                Spacer()
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 44)).foregroundStyle(Color.mintInk)
                    .padding()
                Text(en ? "No orders yet" : "还没有订单").font(.headline)
                Caption(en ? "Request a car to see the first receipt here." : "叫车后，可在这里查看进度和账单。").padding(10)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(orders) { ticket in
                            if ticket.status == .working {
                                CurrentService(ticket: ticket)
                            } else {
                                historyRow(ticket)
                            }
                        }
                        if vehicleID == nil && orders.contains(where: { $0.status != .working }) {
                            Button(en ? "Clear History" : "清空历史记录", role: .destructive) { confirming = true }
                                .padding()
                        }
                    }.padding(16)
                }
            }
        }.background(Night())
            .alert(en ? "Clear past orders?" : "清空已结束的订单？", isPresented: $confirming) {
                Button(en ? "Clear" : "清空", role: .destructive) { store.change { $0.clearHistory() } }
                Button(en ? "Cancel" : "取消", role: .cancel) {}
            } message: {
                Text(en ? "Your balance, credits and ongoing service will stay unchanged." : "余额、会员次数和进行中的订单会保留。")
            }
    }
    func historyRow(_ ticket: Ticket) -> some View {
        let service = ticket.bill.service
        let cancelled = ticket.status == .cancelled
        let title = ticket.vehicle?.serviceName(service, en) ?? service.label(en)
        return Button {
            store.push(.receipt(ticket.id))
        } label: {
            HStack(spacing: 10) {
                Image(systemName: ticket.vehicle?.electric == true && service == .fuel ? "bolt.fill" : service.symbol)
                    .foregroundStyle(Color.mintInk).frame(width: 27)
                VStack(alignment: .leading, spacing: 5) {
                    Text(ticket.vehicle?.title ?? title).font(.headline).lineLimit(2)
                    if ticket.vehicle != nil { Text(title).font(.subheadline) }
                    Text(stamp(ticket.start, en: en)).font(.caption).foregroundStyle(Color.mutedInk)
                }
                Spacer(minLength: 0)
                Text(
                    cancelled
                        ? (en ? "Cancelled" : "已取消")
                        : (ticket.bill.credit ? (en ? "Credit" : "会员抵扣") : dollars(ticket.bill.paid))
                )
                .font(.subheadline.bold()).foregroundStyle(cancelled ? Color.mutedInk : .mintInk)
                Image(systemName: "chevron.right").font(.footnote)
            }.padding(15)
        }.buttonStyle(Tile(color: .darkRow))
    }
}
