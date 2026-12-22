import SwiftUI

private struct Listing: Identifiable {
    let id, name, englishName, road: String
    let price, bedrooms, parking: Int
    let story, englishStory: String
    var cost: String { "$" + price.formatted(.number.locale(Locale(identifier: "en_US"))) }
    var image: String { "listing" + id + ".jpg" }
    static let all: [Self] = [
        .init(
            id: "0", name: "棕榈街小筑", englishName: "Palmetto Studio", road: "VC-01 · Palm Lane", price: 28750, bedrooms: 1,
            parking: 1,
            story: "转角就是通宵营业的咖啡店。窗边的书桌朝东，早晨第一班轮渡离岸时，阳光刚好落在桌上。",
            englishStory:
                "A corner café stays open all night. Sunlight reaches the desk just as the first ferry leaves the pier."
        ),
        .init(
            id: "1", name: "运河公寓", englishName: "Canal House", road: "VC-02 · Marina Avenue", price: 46800, bedrooms: 2,
            parking: 1,
            story: "从旧码头步行到家只要五分钟。开放式厨房连着起居室，二楼有一座共用露台。",
            englishStory:
                "Five minutes on foot from the old pier. The kitchen opens to a lounge, with a shared terrace upstairs."
        ),
        .init(
            id: "2", name: "云杉巷独栋", englishName: "Spruce Grove", road: "VC-03 · Spruce Court", price: 81200,
            bedrooms: 3, parking: 2,
            story: "远离海滨酒吧的安静街区。前院有两棵大树，宽敞的车库还能放下一个维修工作台。",
            englishStory:
                "A quiet block away from the beachfront bars. Two trees shade the front yard and the garage has space for a workbench."
        ),
        .init(
            id: "3", name: "珊瑚湾别墅", englishName: "Coral Bay Villa", road: "VC-04 · Reef Drive", price: 132000,
            bedrooms: 4, parking: 3,
            story: "整排落地玻璃面向泳池。后院有独立入口，一条小路穿过棕榈林就到沙滩。",
            englishStory:
                "Full-height windows overlook the pool. A path leads through palm trees from the rear gate to the beach."
        ),
        .init(
            id: "4", name: "日落山庄", englishName: "Sunset Heights", road: "VC-05 · Ridge Terrace", price: 198000,
            bedrooms: 5, parking: 4,
            story: "沿着山脊公路一直开到尽头。夜幕降临后，可以从露台看见海湾对岸的城市灯光。",
            englishStory:
                "At the end of the ridge road. After sundown, the terrace looks out on the city lights across the bay."
        ),
    ]
}

struct EstateMarket: View {
    @EnvironmentObject private var device: Handset
    @State private var mine = false
    @State private var owned: Set<String> = []
    @State private var balance = 0
    @State private var issue: String?
    @State private var pending: Listing?
    private let accent = Color(red: 0.88, green: 0.12, blue: 0.41)
    private let navy = Color(red: 0.075, green: 0.07, blue: 0.22)
    private var listings: [Listing] { Listing.all.filter { !mine || owned.contains($0.id) } }
    private var funds: String { "$" + balance.formatted(.number.locale(Locale(identifier: "en_US"))) }
    private func refresh() {
        owned = device.bank.properties
        balance = device.bank.checking
    }
    private func pay(_ item: Listing) {
        do {
            let name = device.en ? item.englishName : item.name
            try device.bank.purchase(id: item.id, title: name, price: item.price)
            refresh()
            device.post(
                Notice(
                    id: "property-" + item.id, app: .wallet, title: "元交 · 房款已付", englishTitle: "BuckMe · Purchase",
                    body: item.name + " · " + item.cost, englishBody: item.englishName + " · " + item.cost))
        } catch { issue = error.localizedDescription }
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    AppIcon(app: .estate, side: 47)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("VICE CITY").font(.system(size: 22, weight: .black, design: .rounded)).italic()
                        Text("REAL ESTATE").tracking(2.2).font(.system(size: 11, weight: .bold)).foregroundStyle(
                            .pink)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(device.t("元交 · 活期", "BuckMe · Checking")).font(.caption).foregroundStyle(
                            .white.opacity(0.8))
                        Text(funds).font(.headline).accessibilityIdentifier("estate.balance")
                    }
                }.foregroundStyle(.white).padding(17).background(navy)
                Picker(device.t("房产", "Properties"), selection: $mine) {
                    Text(device.t("全部房源", "Listings")).tag(false)
                    Text(device.t("我的房产", "My homes") + " (\(owned.count))").tag(true)
                }.pickerStyle(.segmented).padding(14)
                ScrollView {
                    LazyVStack(spacing: 17) {
                        if listings.isEmpty {
                            Image(systemName: "house").font(.largeTitle).padding(.top, 62)
                            Text(device.t("尚未购买房产", "No properties yet"))
                            Button(device.t("浏览房源", "Browse listings")) { mine = false }
                        }
                        ForEach(listings) { item in
                            NavigationLink {
                                detail(item)
                            } label: {
                                card(item)
                            }
                            .buttonStyle(.plain).accessibilityIdentifier("listing." + item.id)
                        }
                    }.padding(.horizontal, 14).padding(.bottom, 20)
                }
            }.background(Color(white: 0.94)).toolbar(.hidden, for: .navigationBar)
        }.tint(accent).onAppear(perform: refresh)
    }
    private func card(_ item: Listing) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(1.87, contentMode: .fit).overlay {
                Image(uiImage: UIImage(named: item.image) ?? UIImage()).resizable().scaledToFill()
            }.clipped().overlay(alignment: .bottomLeading) {
                Text(owned.contains(item.id) ? device.t("已持有", "Owned") : item.cost).font(.title3.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13).padding(.vertical, 7).background(accent, in: Capsule()).padding(13)
            }
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(device.en ? item.englishName : item.name).font(.title3.bold()).foregroundStyle(navy)
                    Text(item.road).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Label("\(item.bedrooms)", systemImage: "bed.double.fill")
                Label("\(item.parking)", systemImage: "car.fill")
            }.font(.footnote).padding(15)
        }.background(.white).clipShape(RoundedRectangle(cornerRadius: 16)).shadow(
            color: .black.opacity(0.05), radius: 5, y: 3)
    }
    private func detail(_ item: Listing) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                card(item)
                Text(device.en ? item.englishStory : item.story).lineSpacing(4)
                HStack {
                    Text(device.t("元交活期余额", "Checking balance"))
                    Spacer()
                    Text(funds).bold()
                }
                if owned.contains(item.id) {
                    Label(device.t("已登记产权", "Deed registered"), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green).accessibilityIdentifier("deed")
                    Button(device.t("打开飞车兄弟", "Open Scooter Bros")) { device.open(.garage) }
                } else {
                    Button {
                        pending = item
                    } label: {
                        Text(device.t("购买 · ", "Buy · ") + item.cost).font(.headline).frame(
                            maxWidth: .infinity, minHeight: 45)
                    }.buttonStyle(.borderedProminent).accessibilityIdentifier("estate.buy")
                }
                Button(device.t("查看元交账户", "Open BuckMe")) { device.open(.wallet) }.accessibilityIdentifier(
                    "estate.bank")
                Text(
                    device.t(
                        "模拟交易仅使用本机虚拟余额。房源与价格均为虚构。",
                        "Local simulation. All addresses, balances and prices are fictional.")
                ).font(.footnote).foregroundStyle(.secondary)
            }.padding(16)
        }.background(Color(white: 0.96)).navigationTitle(device.t("房源详情", "Property details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .confirmationDialog(
                device.t("从元交活期支付 \(item.cost)？", "Pay \(item.cost) from BuckMe?"),
                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                titleVisibility: .visible
            ) {
                Button(device.t("确认购买", "Confirm purchase")) { pay(item) }.accessibilityIdentifier(
                    "estate.confirm")
                Button(device.t("取消", "Cancel"), role: .cancel) {}
            }.alert(
                device.t("未能完成交易", "Payment failed"),
                isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })
            ) {
                Button(device.t("好", "OK"), role: .cancel) {}
            } message: {
                Text(issue ?? "")
            }
    }
}
