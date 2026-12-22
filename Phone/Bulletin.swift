import ImageIO
import SwiftUI

private enum LocalPaper: String {
    case ledger = "BL"
    case current = "C"
    case window = "W"
    case slice = "S"
    case line = "L"

    func name(_ en: Bool) -> String {
        switch self {
        case .ledger: return en ? "The Bay Ledger" : "湾区纪事报"
        case .current: return en ? "The Current" : "海流周刊"
        case .window: return en ? "City Window" : "城市之窗"
        case .slice: return en ? "Slice" : "一城一味"
        case .line: return en ? "Lane Lines" : "公路志"
        }
    }
}

private struct LocalStory: Identifiable {
    let id: String
    let image: String
    let paper: LocalPaper
    let english: String
    let chinese: String
    let copyEN: String
    let copyZH: String

    func title(_ en: Bool) -> String { en ? english : chinese }

    static let lead = LocalStory(
        id: "lead", image: "night", paper: .ledger,
        english: "Two extra ferries for the festival crowd",
        chinese: "音乐节散场，末班渡轮多跑两趟",
        copyEN: """
        The purple lights on Palm Pier went out at eleven. Across the water, hundreds of little white lights stayed on. Fans in the ferry queue were using their phones to check the time of a boat that had already left.

        This weekend the harbor office will add two crossings from the festival gates to Ocean Beach. The boats leave at 11:20 and 11:50 pm. A festival wristband covers the fare, and the east gate opens straight onto the pier.

        The captain has one small request for the crowd. Save the encore for dry land. Last year a singalong drowned out the name of the next stop.
        """,
        copyZH: """
        夜里十一点，棕榈码头的紫色舞台灯熄了。隔着海湾还能望见几百点白光，那是排队的乐迷在掏手机查船期。末班船早就开走了。

        本周末，港务处将在音乐节散场后加开两趟前往大洋滩的渡轮，分别于晚十一点二十分和十一点五十分离岸。凭音乐节手环免费登船，从会场东门出来便是栈桥。

        船长对乐迷只有一个小请求，安可曲留到上岸再唱。去年的大合唱把报站声都盖过去了。
        """
    )

    static let all = [
        lead,
        LocalStory(
            id: "reef", image: "boat", paper: .current,
            english: "Reef census hits a snag. Every fish looks familiar",
            chinese: "礁区鱼群普查遇难题，怎么每条都像刚数过的？",
            copyEN: """
            Beneath the ledge off Catalan Key, a school of yellow-striped fish slipped past a diver, circled behind a rock and joined the back of the line. Three volunteers came up with three very different totals.

            The Vice City Oceanarium is trying a new approach. Divers will set two cameras at opposite ends of the ledge and take their count from a single frame on each side, captured at the same instant.

            The old footage will go on display in the lobby. Visitors can have a go at the count while they wait for a ticket.
            """,
            copyZH: """
            加泰罗尼亚岛外海的礁石下，一群黄条纹小鱼从潜水员面前游过，绕过岩石，又接到了队伍末尾。三位志愿者上岸一对数，结果相差甚远。

            罪城水族馆准备换个办法。潜水员会在岩棚两端各架一台相机，同时拍照，再把两边同一时刻的画面拼起来数。

            之前拍的视频也没白费。水族馆打算在大厅循环播放，让等着买票的游客也来数数看。
            """
        ),
        LocalStory(
            id: "lights", image: "palms", paper: .window,
            english: "A darker skyline for birds on the night shift",
            chinese: "候鸟夜航，市中心写字楼提前熄灯",
            copyEN: """
            From the palm-lined steps above the bay, the tallest towers usually light up before the last pink streak leaves the sky. This month, the top floors of twelve office buildings will stay dark after dusk.

            A neighborhood bird club persuaded building managers to try the change for four weeks during migration. Signs and empty offices will go dark first. Stairwells and occupied floors keep their usual lights.

            Each morning volunteers will walk the same downtown blocks, noting birds that have struck windows. The library will post their counts beside last season’s figures.
            """,
            copyZH: """
            站在海湾上方那排棕榈树下，往常天边的粉红还没褪尽，最高的几栋楼就已灯火通明。这个月，十二栋写字楼的顶层将在黄昏后暗下来。

            社区观鸟社说服物业在候鸟迁徙期间试行四周。屋顶招牌和空办公室率先熄灯，楼梯间和仍有人办公的楼层照常亮灯。

            每天一早，志愿者会沿相同的街区巡查，记录撞上玻璃的鸟。图书馆将在布告栏上并排贴出今年和上个迁徙季的数字。
            """
        ),
        LocalStory(
            id: "slice", image: "pizza", paper: .slice,
            english: "At the pier, the last slice goes to the night crew",
            chinese: "码头披萨店把最后一炉留给夜班工人",
            copyEN: """
            At quarter to midnight, the oven at Pier Nine sends out one last round of blistered crust, tomato and fresh basil. For years that pizza went home with the baker. Now it has a regular table.

            A dockworker finishing a late shift mentioned that the canteen closed an hour before the cranes stopped. The baker put an extra button on the till. Customers can pay for a slice in advance, and a paper ticket goes up above the counter.

            By Friday, the tickets had covered a whole week of pies. The night crew brought in a chipped blue plate to mark their spot.
            """,
            copyZH: """
            午夜前一刻，九号码头的烤炉会送出最后一张披萨，饼边带着焦斑，番茄和芝士上铺着新鲜罗勒。往年这张饼都被师傅带回家，如今它有了固定的餐桌。

            一位刚下夜班的装卸工偶然提起，吊机停工前一小时，食堂就关了。师傅于是给收银机添了个按键，顾客可以预付一角披萨的钱，小票就钉在柜台上方。

            到周五，小票已攒够一周的夜宵。夜班工人带来一只缺了口的蓝边盘子，算是占了座。
            """
        ),
        LocalStory(
            id: "lane", image: "car", paper: .line,
            english: "Express lane wins the morning race by 19 seconds",
            chinese: "早高峰实测，收费快车道领先十九秒",
            copyEN: """
            Two reporters left the airport exit side by side at eight. One paid for the express lane. The other kept to the free lanes, with a clear view of the black sedan’s tail lights for nearly the entire trip.

            At the bay bridge they merged into the same queue. A colleague with a stopwatch at the first downtown light put the final gap at nineteen seconds. The toll was six dollars.

            The bridge office says the lane saves more time on game days. We’ll be back on Saturday, with the same cars and a fresh roll of coins.
            """,
            copyZH: """
            早上八点，两名记者并排驶出机场匝道。一人花钱走快车道，另一人留在免费车道上。一路上，后者几乎一直能看见前面那辆黑色轿车的尾灯。

            到海湾大桥时，两辆车汇入了同一条车龙。守在市区第一个红绿灯旁的同事按下秒表，差距只有十九秒。过路费是六美元。

            桥务处表示，球赛日走快车道更能节省时间。周六我们会开着同样的两辆车，带一卷新硬币再来。
            """
        ),
        LocalStory(
            id: "tulip", image: "dog", paper: .window,
            english: "One yellow tulip wins the market’s first pet parade",
            chinese: "一朵黄郁金香，赢下周末集市首届宠物巡游",
            copyEN: """
            The judges at Seabreeze Square had already seen a sailor suit and a tiny pair of sunglasses when a golden pup sat down by the fence with a single yellow tulip in its mouth.

            The flower was a scrap of silk from the stall next door. Its owner had made a dozen for the parade and had exactly one left when the puppy wandered over.

            The prize, a month’s worth of stall space, will go to the local shelter. The winner left with the flower.
            """,
            copyZH: """
            海风广场的评委刚看过水手服和一副迷你墨镜，一只金色小狗就走到围栏旁坐下，嘴里只衔了一朵黄色郁金香。

            花是隔壁摊主用丝绸边角料做的。她为巡游赶制了十二朵，小狗溜达过来时，正好只剩最后一朵。

            冠军奖品是一个月的免费摊位，主人把它让给了附近的动物收容所。小狗叼着花回家了。
            """
        ),
        LocalStory(
            id: "wave", image: "wave", paper: .current,
            english: "A borrowed board takes the Ocean Beach title",
            chinese: "借来的冲浪板，拿下大洋滩公开赛冠军",
            copyEN: """
            With the final heat about to start, a snapped fin sent the youngest surfer on the beach running back up the sand. The only spare board at the judges’ tent belonged to the defending champion.

            Three minutes later the borrowed blue rail appeared under a curling wall of green water. A clean exit and a low, steady turn gave the challenger the highest ride of the afternoon.

            The two finalists carried the board back together. Next summer the club plans to keep a full loan rack beside the tent.
            """,
            copyZH: """
            决赛就要开始，场上最年轻的选手却因为尾鳍断裂跑回了沙滩。裁判帐篷里唯一的备用板，是卫冕冠军带来的。

            三分钟后，蓝色板边从卷起的碧绿色浪壁下露了出来。干净利落地冲出浪管，再接一个重心压得极低的转弯，挑战者拿下了下午的单轮最高分。

            两名决赛选手一起把板抬回帐篷。俱乐部计划明年夏天在帐篷旁备一整架可供借用的冲浪板。
            """
        ),
        LocalStory(
            id: "ride", image: "bike", paper: .line,
            english: "Riders trade a trophy for a tool chest on the ridge road",
            chinese: "山脊公路骑手把奖杯预算换成了工具箱",
            copyEN: """
            A lone motorcycle crossed the ridge at sunset to finish this year’s charity ride. The last rider had stopped twice along the guardrail to help others tighten a mirror and mend a loose luggage strap.

            Those delays gave the organizers a better use for the trophy fund. The money will buy a weatherproof tool chest for the overlook halfway between the valley and the coast.

            The old filling station has offered a spot under its awning. The first wrench already has a donor.
            """,
            copyZH: """
            夕阳下，最后一辆摩托车越过山脊，为今年的公益骑行收尾。压阵的骑手曾两次停在护栏边，帮同伴紧后视镜、修行李绑带。

            这两次耽搁给了主办方一个新主意。原本用来订做奖杯的钱，将买一只防雨工具箱，放在山谷与海岸之间的观景台。

            老加油站已经腾出雨棚下的一角。第一把扳手也有了捐赠人。
            """
        ),
        LocalStory(
            id: "dawn", image: "dusk", paper: .ledger,
            english: "The beach gets a quiet hour before the tractors arrive",
            chinese: "清滩车晚来一小时，海滩清晨留给潮声",
            copyEN: """
            The first visitors to the south end of Ocean Beach heard waves rolling over the sand this morning. For most of the year the loudest sound at sunrise has been the reversing alarm on a beach tractor.

            Under a new trial, crews will empty the bins by the promenade first, reaching the water an hour later. A short stretch by the hotel steps will still be cleared by hand before the sun comes up.

            At the end of the month, the beach office will compare the amount of litter collected and the cost of each shift.
            """,
            copyZH: """
            今天清晨，最早走到大洋滩南端的人听见了海浪一层层翻上沙地的声音。过去大半年，日出时最响的往往是清滩车的倒车提示音。

            按照新试行的排班，工人会先清空步道旁的垃圾桶，一小时后再到水边。海滨酒店台阶下的一小段沙滩仍由人工在日出前清理。

            月底，海滩管理处会把这段时间收集的垃圾量和每班成本放在一起比较，再决定是否保留新排班。
            """
        )
    ]

    static func find(_ id: String?) -> LocalStory? { all.first { $0.id == id } }
}

private struct StoryFlags: DynamicProperty {
    @AppStorage("ifruit.news.read") private var readIDs = ""
    @AppStorage("ifruit.news.saved") private var savedIDs = ""

    var read: Set<String> {
        get { Set(readIDs.split(separator: ",").map(String.init)) }
        nonmutating set { readIDs = newValue.sorted().joined(separator: ",") }
    }

    var saved: Set<String> {
        get { Set(savedIDs.split(separator: ",").map(String.init)) }
        nonmutating set { savedIDs = newValue.sorted().joined(separator: ",") }
    }
}

private enum BulletinFilter: String, CaseIterable {
    case all, unread, saved

    func title(_ en: Bool) -> String {
        switch self {
        case .all: return en ? "All" : "全部"
        case .unread: return en ? "Unread" : "未读"
        case .saved: return en ? "Saved" : "收藏"
        }
    }
}

private let bulletinRed = Color(red: 0.75, green: 0.055, blue: 0.18)

struct FruitNews: View {
    let en: Bool
    let article: String?
    @State private var path: [String]
    @State private var filter: BulletinFilter = .all
    @State private var focused = LocalStory.lead.id
    private var flags = StoryFlags()

    init(en: Bool, article: String?) {
        self.en = en
        self.article = article
        _path = State(initialValue: LocalStory.find(article).map { [$0.id] } ?? [])
    }

    nonisolated static func headline(_ en: Bool) -> String { LocalStory.lead.title(en) }

    private var stories: [LocalStory] {
        switch filter {
        case .all: return LocalStory.all
        case .unread: return LocalStory.all.filter { !flags.read.contains($0.id) }
        case .saved: return LocalStory.all.filter { flags.saved.contains($0.id) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                if stories.isEmpty {
                    emptyState
                } else {
                    feed
                }
            }
            .background(Color(white: 0.943).ignoresSafeArea())
            .navigationTitle(en ? "News" : "新闻")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                if let story = LocalStory.find(id) {
                    BulletinDetail(story: story, en: en)
                        .onAppear { focused = story.id }
                }
            }
        }
        .tint(bulletinRed)
        .environment(\.colorScheme, .light)
        .onChange(of: article) { newID in
            filter = .all
            path = LocalStory.find(newID).map { [$0.id] } ?? []
        }
    }

    private var header: some View {
        HStack(spacing: 3) {
            Image(systemName: "newspaper.fill")
                .font(.title3).foregroundStyle(bulletinRed)
                .accessibilityHidden(true)
            Text(en ? "News" : "新闻")
                .font(.system(.title2, design: .serif, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, 2)
            Spacer(minLength: 4)
            ForEach(BulletinFilter.allCases, id: \.self) { item in
                let active = item == filter
                Button { filter = item } label: {
                    Text(item.title(en))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(active ? Color.white : Color(white: 0.28))
                        .padding(.horizontal, 9).frame(minWidth: 44, minHeight: 31)
                        .background(active ? bulletinRed : .clear, in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("news.\(item.rawValue)")
            }
        }
        .lineLimit(1).minimumScaleFactor(0.76)
        .padding(.horizontal, 14).padding(.vertical, 4)
        .background(.white)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var feed: some View {
        let visible = stories
        let active = visible.first { $0.id == focused }?.id ?? visible.first?.id
        return ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(visible) { story in
                    Button { path.append(story.id) } label: {
                        storyRow(story, selected: story.id == active)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(story.title(en) + ", " + story.paper.name(en))
                    .accessibilityValue(status(story))
                    .accessibilityIdentifier("news.article.\(story.id)")
                }
            }
            .padding(12).frame(maxWidth: 660)
        }
        .id(filter)
        .accessibilityIdentifier("news.list")
    }

    private func status(_ story: LocalStory) -> String {
        let state = flags.read.contains(story.id) ? (en ? "Read" : "已读") : (en ? "Unread" : "未读")
        return state + (flags.saved.contains(story.id) ? (en ? ", Saved" : "，已收藏") : "")
    }

    private func storyRow(_ story: LocalStory, selected: Bool) -> some View {
        let read = flags.read.contains(story.id)
        let card = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(story.title(en))
                    .font(.body.weight(read ? .regular : .medium))
                    .foregroundStyle(Color(white: read ? 0.35 : 0.095))
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 7) {
                    PaperByline(paper: story.paper, en: en)
                    if read {
                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                    if flags.saved.contains(story.id) {
                        Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(bulletinRed)
                    }
                }
            }
            BulletinPhoto(name: story.image, pixels: 270)
                .frame(width: 82, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .padding(12).background(.white, in: card)
        .overlay(card.strokeBorder(selected ? bulletinRed : .clear, lineWidth: 1.5))
        .contentShape(card)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            let saved = filter == .saved
            Image(systemName: saved ? "bookmark" : "checkmark.circle")
                .font(.system(size: 40)).foregroundStyle(bulletinRed)
            Text(saved ? (en ? "No saved stories" : "还没有收藏") : (en ? "You’re all caught up" : "已读完所有新闻"))
                .font(.headline)
            if saved {
                Text(en ? "Open a story and tap the bookmark to save it here." : "打开一篇新闻，轻点书签即可收藏。")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Button(en ? "All stories" : "查看全部新闻") { filter = .all }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("news.showAll")
        }
        .multilineTextAlignment(.center).padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PaperByline: View {
    let paper: LocalPaper
    let en: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(paper.rawValue)
                .font(.system(size: paper == .ledger ? 11 : 15, weight: .black, design: .serif))
                .foregroundStyle(.white)
                .frame(width: 21, height: 21)
                .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 3))
                .accessibilityHidden(true)
            Text(paper.name(en)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

private struct BulletinPhoto: View {
    let name: String
    let pixels: Int
    @State private var photo: CGImage?

    var body: some View {
        Color(white: 0.9)
            .overlay(alignment: name == "dog" ? .top : .center) {
                if let photo {
                    Image(decorative: photo, scale: 1).resizable().scaledToFill()
                } else {
                    Image(systemName: "newspaper").font(.title).foregroundStyle(.secondary)
                }
            }
            .clipped().accessibilityHidden(true)
            .task(id: name) { photo = await Self.load(name, pixels: pixels) }
    }

    // Decode at display size off the main actor instead of caching all full-size originals.
    nonisolated private static func load(_ name: String, pixels: Int) async -> CGImage? {
        guard !Task.isCancelled, let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true,
                                        kCGImageSourceThumbnailMaxPixelSize: pixels]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private struct BulletinDetail: View {
    let story: LocalStory
    let en: Bool
    var flags = StoryFlags()

    var body: some View {
        let saved = flags.saved.contains(story.id)
        let read = flags.read.contains(story.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PaperByline(paper: story.paper, en: en)
                Text(story.title(en))
                    .font(.system(.title, design: .serif, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("news.title.\(story.id)")
                BulletinPhoto(name: story.image, pixels: 1152)
                    .aspectRatio(1.42, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(en ? story.copyEN : story.copyZH)
                    .font(.system(.body, design: .serif)).lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Divider()
                Button { flags.read.formSymmetricDifference([story.id]) } label: {
                    Label(read ? (en ? "Mark as unread" : "标为未读") : (en ? "Mark as read" : "标为已读"),
                          systemImage: read ? "envelope" : "envelope.open")
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }
                .accessibilityIdentifier("news.toggleRead")
            }
            .padding(20).frame(maxWidth: 660)
        }
        .background(.white)
        .accessibilityIdentifier("news.detail.\(story.id)")
        .navigationTitle(en ? "Local news" : "本地新闻")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { flags.saved.formSymmetricDifference([story.id]) } label: {
                    Image(systemName: saved ? "bookmark.fill" : "bookmark").frame(minWidth: 36, minHeight: 40)
                }
                .accessibilityLabel(saved ? (en ? "Remove bookmark" : "取消收藏") : (en ? "Save story" : "收藏新闻"))
                .accessibilityValue(saved ? (en ? "Saved" : "已收藏") : (en ? "Not saved" : "未收藏"))
                .accessibilityIdentifier("news.bookmark")
            }
        }
        .onAppear {
            if !flags.read.contains(story.id) { flags.read.insert(story.id) }
        }
    }
}
