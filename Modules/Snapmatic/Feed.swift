import SwiftUI

struct StartPage: View {
    @EnvironmentObject private var store: Timeline
    @Namespace private var marker
    var body: some View {
        VStack(spacing: 0) {
            let posts = store.local.stream(store.tab, in: store.library)
            if posts.isEmpty {
                Spacer()
                BlankPage(
                    image: store.tab == .liked ? "heart" : "person.2",
                    title: store.tab == .liked
                        ? (store.en ? "Like any post to view again later" : "赞过的帖子会保存在这里，方便你回看。")
                        : (store.en ? "Follow an account to see its posts here." : "关注账号后，就能在这里看到对方的动态。"))
                Button(store.en ? "Explore" : "去探索") { store.select(.explore) }
                    .buttonStyle(GoldAction()).frame(maxWidth: 190).accessibilityIdentifier("discover")
                Button(store.en ? "Options" : "选项") { store.view(.settings) }.padding(16)
                Spacer()
            } else {
                Feed(posts: posts, tab: store.tab).id(store.tab)
            }
            Divider()
            HStack(spacing: 0) {
                tabButton(.home, .house)
                tabButton(.explore, .eye)
                tabButton(.liked, .heart)
            }.frame(height: 55).background(.white)
        }.clipped().background(.white)
    }
    func tabButton(_ tab: Stream, _ mark: Glyph.Mark) -> some View {
        let current = tab == store.tab
        return Button {
            store.select(tab)
        } label: {
            Glyph(mark, solid: current, size: current ? 26 : 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if current {
                        GeometryReader { rect in
                            LinearGradient(
                                colors: [.orange, .sun, .yellow, .orange], startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: rect.size.width * 0.77, height: 3).clipShape(Capsule())
                            .matchedGeometryEffect(id: "tab", in: marker)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        }.allowsHitTesting(false)
                    }
                }
        }.buttonStyle(.plain).accessibilityLabel(tab.title(store.en)).accessibilityIdentifier(
            "tab-" + tab.rawValue
        )
        .accessibilityAddTraits(current ? .isSelected : [])
        .contextMenu {
            Button {
                store.view(.settings)
            } label: {
                Label(store.en ? "Options" : "选项", systemImage: "slider.horizontal.3")
            }
            Button {
                store.view(.viewed)
            } label: {
                Label(store.en ? "Recently viewed" : "浏览记录", systemImage: "clock")
            }
            Button {
                store.view(.challenges)
            } label: {
                Label(store.en ? "Photo challenges" : "拍照挑战", systemImage: "camera")
            }
            Button {
                store.beginPhoto()
            } label: {
                Label(store.en ? "Local post" : "本机发帖", systemImage: "plus.square")
            }
        }
    }
}

private struct PostDistances: PreferenceKey {
    static var defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct Feed: View {
    @EnvironmentObject private var store: Timeline
    let posts: [Post]
    let tab: Stream
    @State private var top: String?
    var rows: some View {
        LazyVStack(spacing: 0) {
            ForEach(posts) { post in PostCard(post: post).id(post.id) }
        }
    }
    var body: some View {
        ScrollViewReader { proxy in
            Group {
                if #available(iOS 17.0, *) {
                    ScrollView { rows.scrollTargetLayout() }
                        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                        .scrollPosition(id: $top, anchor: .top)
                } else {
                    // iOS 16 has no scrollPosition binding. Track the nearest visible post,
                    // so preloading the next image never adds it to the user's history.
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(posts) { post in
                                PostCard(post: post).id(post.id).background {
                                    GeometryReader { bounds in
                                        Color.clear.preference(
                                            key: PostDistances.self,
                                            value: [post.id: abs(bounds.frame(in: .named("timeline")).minY)])
                                    }
                                }
                            }
                        }
                    }.coordinateSpace(name: "timeline").onPreferenceChange(PostDistances.self) { positions in
                        if let nearest = positions.min(by: { $0.value < $1.value })?.key, nearest != top {
                            top = nearest
                        }
                    }
                }
            }
            .clipped()
            .scrollIndicators(.hidden)
            .refreshable {
                if tab == .explore {
                    var order = store.library.posts.map(\.id).shuffled()
                    if order.first == posts.first?.id, let entry = order.first {
                        order.removeFirst()
                        order.append(entry)
                    }
                    store.change { $0.feedOrder = order }
                }
                store.jump += 1
            }
            .onAppear {
                let wanted = store.positions[tab].flatMap { id in posts.contains { $0.id == id } ? id : nil }
                if let wanted { proxy.scrollTo(wanted, anchor: .top) }
                top = wanted ?? posts.first?.id
            }
            .onChange(of: store.jump) { _ in
                if let id = posts.first?.id {
                    top = id
                    withAnimation { proxy.scrollTo(id, anchor: .top) }
                }
            }
            .task(id: top) {
                guard let top else { return }
                store.positions[tab] = top
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled, store.tab == tab, store.stack.isEmpty, let p = store.post(top) else {
                    return
                }
                store.visit(p)
            }
        }
    }
}

struct PostCard: View {
    @EnvironmentObject private var store: Timeline
    let post: Post
    var full = false
    @State private var pulse = false
    private var liked: Bool { store.local.liked.contains(post.id) }
    private var en: Bool { store.en }
    private var place: String { post.address(en) }
    private var count: Int { post.comments.count + (store.local.notes[post.id]?.count ?? 0) }
    private func open(_ page: Page) {
        store.visit(post)
        store.view(page)
    }
    private func options() {
        store.visit(post)
        store.sheet = .options(post)
    }
    private func display() {
        store.visit(post)
        store.cover = .viewer(post)
    }
    var body: some View {
        VStack(spacing: 0) {
            media
            VStack(alignment: .leading, spacing: 0) {
                identity
                Button {
                    open(.replies(post.id))
                } label: {
                    Text(post.title(en)).font(.system(size: 19)).lineSpacing(3).lineLimit(full ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(Rectangle())
                }.padding(.top, 7).padding(.bottom, 4).accessibilityIdentifier("caption-" + post.id)
                counters
                location
            }.padding(.horizontal, 16).padding(.top, 9).padding(.bottom, 8)
        }.buttonStyle(.plain).background(.white)
    }
    private var artwork: some View {
        Photo(post: post)
            .overlay { if post.clip != nil { PlayMark() } }
            .overlay {
                if pulse {
                    Glyph(.heart, solid: true, size: 98).foregroundStyle(.white).shadow(radius: 10)
                        .transition(.scale(scale: 0.45).combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
    }
    private var media: some View {
        artwork
            .onTapGesture(count: 2) {
                if !liked { store.like(post) }
                withAnimation(.spring(response: 0.25, dampingFraction: 0.66)) { pulse = true }
            }
            .onTapGesture(perform: display)
            .onLongPressGesture(perform: options)
            .task(id: pulse) {
                guard pulse else { return }
                try? await Task.sleep(nanoseconds: 550_000_000)
                if !Task.isCancelled { withAnimation(.easeOut(duration: 0.22)) { pulse = false } }
            }
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel(post.clip == nil ? (en ? "Open photo" : "查看大图") : (en ? "Play video" : "播放视频"))
            .accessibilityIdentifier("media-" + post.id).accessibilityAction { display() }
    }
    private var identity: some View {
        HStack(spacing: 6) {
            if let author = store.author(post.author) {
                Button {
                    open(.profile(post.author))
                } label: {
                    HStack(spacing: 8) {
                        Avatar(author: author)
                        AuthorLabel(author: author)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityIdentifier("author-" + post.id)
            }
            Spacer(minLength: 0)
            Button(action: options) {
                Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.padding(.trailing, -11).accessibilityLabel(en ? "Options" : "选项").accessibilityIdentifier(
                "options-" + post.id)
        }
    }
    private var counters: some View {
        HStack(spacing: 20) {
            Button {
                store.like(post)
            } label: {
                HStack(spacing: 7) {
                    Glyph(.heart, solid: liked).foregroundStyle(liked ? Color.punch : Color.ink)
                    Text(shortCount(post.likes + (liked ? 1 : 0)))
                }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.accessibilityIdentifier("like-" + post.id)
                .accessibilityLabel(liked ? (en ? "Unlike" : "取消赞") : (en ? "Like" : "点赞"))
                .accessibilityValue(String(post.likes + (liked ? 1 : 0)))
            Button {
                open(.replies(post.id))
            } label: {
                HStack(spacing: 7) {
                    Glyph(.bubble)
                    Text(String(count))
                }
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.accessibilityIdentifier("comments-" + post.id).accessibilityLabel(en ? "Comments" : "评论")
                .accessibilityValue(String(count))
            Spacer()
            if let prompt = Prompt(rawValue: post.author) {
                Button {
                    open(.challenges)
                } label: {
                    Label(en ? "Challenge" : "拍照挑战", systemImage: "camera").font(.subheadline.weight(.medium))
                        .padding(.horizontal, 11).padding(.vertical, 6).background(
                            Color.sun.opacity(0.25), in: Capsule())
                }.accessibilityHint(prompt.title(en))
            }
        }.font(.system(size: 19))
    }
    @ViewBuilder private var location: some View {
        if !place.isEmpty {
            let marked = store.local.destination == post.id
            Button {
                open(.place(post.id))
            } label: {
                HStack(spacing: 7) {
                    Glyph(.pin, solid: marked).foregroundStyle(marked ? Color.punch : Color.ink)
                    Text(place).lineLimit(1).font(.system(size: 18.5)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: 42, alignment: .leading).contentShape(Rectangle())
            }.accessibilityIdentifier("place-" + post.id)
        } else {
            Color.clear.frame(height: 42)
        }
    }
}

struct PostDetail: View {
    @EnvironmentObject private var store: Timeline
    let post: Post
    var body: some View {
        ScrollView { PostCard(post: post, full: true) }.navigationTitle(store.en ? "Post" : "帖子")
            .onAppear { store.visit(post) }
    }
}
