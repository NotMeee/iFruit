import SwiftUI

private struct CarGlyph: View {
    var color: Color
    var letter: String?
    var impound: Bool

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Canvas { c, size in
                c.scaleBy(x: size.width / 42, y: size.height / 36)
                var outline = Path()
                outline.move(to: CGPoint(x: 0, y: 14))
                for (x, y) in [
                    (0, 11), (6, 11), (9, 3), (11, 1), (31, 1), (33, 3), (36, 11), (42, 11), (42, 14), (38, 15),
                    (40, 18), (40, 34), (34, 34), (33, 30), (9, 30), (8, 34), (2, 34), (2, 18), (4, 15),
                ] {
                    outline.addLine(to: CGPoint(x: x, y: y))
                }
                outline.closeSubpath()
                outline.move(to: CGPoint(x: 9, y: 13))
                for (x, y) in [(12, 4), (30, 4), (33, 13)] { outline.addLine(to: CGPoint(x: x, y: y)) }
                outline.closeSubpath()
                for x in [5.0, 27.0] {
                    outline.addRoundedRect(
                        in: CGRect(x: x, y: 19, width: 10, height: 4.5), cornerSize: CGSize(width: 1.5, height: 1.5))
                }
                c.fill(outline, with: .color(color), style: FillStyle(eoFill: true))
            }.frame(width: 40, height: 34).padding(.top, 7).padding(.trailing, 7)
            if impound {
                Image(systemName: "shield.fill").font(.system(size: 20)).foregroundStyle(.white)
                    .overlay(Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Color.darkRow))
                    .background(Circle().fill(Color.darkRow).padding(-2))
            } else if let letter {
                Text(letter).font(.system(size: 22, weight: .black).width(.compressed)).foregroundStyle(.white)
                    .shadow(color: .black, radius: 2).lineLimit(1).frame(maxWidth: 17).minimumScaleFactor(0.6).offset(
                        y: -4)
            }
        }.accessibilityHidden(true)
    }
}

struct GarageHome: View {
    @EnvironmentObject var store: GarageStore
    @State private var selection: UUID?
    private var data: Garage { store.garage }
    private var en: Bool { store.en }

    var body: some View {
        GeometryReader { g in
            let height = min(91, max(72, g.size.width * 0.202))
            let cars = data.cars.filter { $0.parking == .stored }
            let held = data.cars.filter { $0.parking == .impounded }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 0) {
                        Text(en ? "My Vehicles" : "我的载具").font(.system(size: 21, weight: .bold))
                        Spacer()
                        Button {
                            store.accessibleEditor(.add(nil))
                        } label: {
                            Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).frame(
                                width: 44, height: 48
                            ).contentShape(Rectangle())
                        }.accessibilityLabel(en ? "Add Vehicle" : "添加载具").accessibilityIdentifier("addCar")
                        Button {
                            store.push(.account)
                        } label: {
                            HStack(spacing: -6) {
                                Portrait(slot: 0, size: 32)
                                Portrait(slot: 1, size: 32)
                            }
                            .padding(.leading, 4).frame(height: 48).contentShape(Rectangle())
                        }.accessibilityLabel(en ? "Account and settings" : "账户与设置").accessibilityIdentifier(
                            "portraits")
                    }.buttonStyle(.plain).padding(.horizontal, 2).frame(height: 57)
                    if let active = store.active { CurrentService(ticket: active) }
                    ForEach([1, 0], id: \.self) { slot in
                        if let car = data.personal(slot) {
                            row(car, height: height)
                        } else {
                            Button {
                                store.accessibleEditor(.add(slot))
                            } label: {
                                HStack {
                                    Text(en ? "Empty" : "空闲")
                                    Spacer()
                                    Image(systemName: "plus")
                                }
                                .foregroundStyle(Color.mutedInk.opacity(0.65)).padding(.horizontal, 16).frame(
                                    height: height)
                            }.buttonStyle(Tile(focus: slot == 1 && selection == nil, color: .darkRow))
                        }
                    }
                    section(en ? "Garage" : "车库", cars: cars, height: height)
                    section(en ? "Impounded Vehicles" : "被扣押的载具", cars: held, height: height)
                    HStack(spacing: 12) {
                        ActionRow(en ? "Orders" : "订单记录", "clock.arrow.circlepath") { store.push(.history) }
                            .accessibilityIdentifier("history")
                        ActionRow(en ? "Settings" : "数据设置", "slider.horizontal.3") {
                            store.accessibleEditor(.settings)
                        }.accessibilityIdentifier("settings")
                    }.padding(.top, 10)
                }.padding(.horizontal, 15).padding(.top, 5).padding(.bottom, 30)
            }
        }.background(Night())
    }

    @ViewBuilder func section(_ title: String, cars: [Vehicle], height: CGFloat) -> some View {
        if !cars.isEmpty {
            Text(title).font(.system(size: 20, weight: .semibold)).padding(.vertical, 9).padding(.leading, 2)
                .accessibilityAddTraits(.isHeader)
            ForEach(cars) { car in row(car, height: height) }
        }
    }

    func row(_ car: Vehicle, height: CGFloat) -> some View {
        let selected = selection.flatMap(data.vehicle)?.id ?? data.personal(1)?.id
        let owner = store.settings.drivers[car.driver]
        return Button {
            selection = car.id
            if store.settings.haptics { UISelectionFeedbackGenerator().selectionChanged() }
            store.push(.service(car.id))
        } label: {
            HStack(spacing: 12) {
                if store.settings.showPhotos {
                    AutoArt(car: car, compact: true).frame(width: 94, height: height - 26)
                } else {
                    CarGlyph(
                        color: car.parking.personal ? .mintInk : .white,
                        letter: car.parking.personal ? owner.initial : nil, impound: car.parking == .impounded)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: car.title).font(.system(size: 20, weight: .semibold)).minimumScaleFactor(0.76)
                        .lineLimit(2)
                    if store.settings.showPhotos {
                        Text(
                            [car.plate, car.parking.personal ? owner.name : car.parking.label(en)].filter {
                                !$0.isEmpty
                            }.joined(separator: "  ·  ")
                        )
                        .font(.subheadline).foregroundStyle(car.parking.personal ? Color.mintInk : .mutedInk)
                        .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if data.destination == car.id {
                    Image(systemName: "mappin.circle.fill").font(.title2).foregroundStyle(Color.mintBright)
                }
                if store.active?.vehicle?.id == car.id { ProgressView().tint(.mintInk) }
            }.padding(.horizontal, 16).frame(minHeight: height)
        }.buttonStyle(Tile(focus: car.id == selected, color: .darkRow))
            .accessibilityIdentifier("vehicle_\(car.title)")
            .contextMenu {
                Button {
                    store.push(.profile(car.id))
                } label: {
                    Label(en ? "Details" : "载具档案", systemImage: "car.fill")
                }
                Button {
                    store.accessibleEditor(.edit(car.id))
                } label: {
                    Label(en ? "Edit" : "编辑载具", systemImage: "pencil")
                }
                Button {
                    store.push(.destination(car.id))
                } label: {
                    Label(en ? "Locate" : "查看位置", systemImage: "mappin.circle")
                }
            }
    }
}

struct CurrentService: View {
    @EnvironmentObject var store: GarageStore
    let ticket: Ticket
    var body: some View {
        Button {
            store.push(.receipt(ticket.id))
        } label: {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                VStack(spacing: 10) {
                    HStack {
                        Text(ticket.vehicle?.title ?? "").font(.headline).lineLimit(1)
                        Spacer()
                        Text("\(store.en ? "In service" : "服务中") · \(ticket.remaining(context.date))s").font(
                            .subheadline.bold()
                        )
                        .monospacedDigit().foregroundStyle(Color.mintInk)
                        Image(systemName: "chevron.right").font(.footnote.bold())
                    }
                    ProgressView(value: ticket.progress(context.date)).tint(.mintInk)
                }.padding(14)
            }
        }.buttonStyle(Tile()).accessibilityIdentifier("currentService")
    }
}
