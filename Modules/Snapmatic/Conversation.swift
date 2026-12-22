import SwiftUI

struct PostActions: View {
    let post: Post
    @EnvironmentObject private var store: Timeline
    @State private var confirm = false
    private var en: Bool { store.en }
    private var liked: Bool { store.local.liked.contains(post.id) }
    private var marked: Bool { store.local.destination == post.id }
    private func row(_ label: String, _ icon: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: icon).frame(width: 25)
                Text(label).font(.system(size: 18, weight: .medium))
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
            }.padding(.horizontal, 18).frame(minHeight: 51).contentShape(Rectangle())
        }.accessibilityIdentifier(id)
    }
    var body: some View {
        VStack(spacing: 8) {
            Text(en ? "Options" : "选项").font(.system(size: 20, weight: .bold)).padding(.top, 25)
            ScrollView {
                VStack(spacing: 0) {
                    row(en ? "View comments" : "查看评论", "bubble.left", "toReplies") {
                        store.view(.replies(post.id))
                    }
                    row(en ? "View profile" : "个人资料", "person.circle", "toProfile") {
                        store.view(.profile(post.author))
                    }
                    row(
                        liked ? (en ? "Unlike post" : "取消赞") : (en ? "Like post" : "点赞帖子"),
                        liked ? "heart.fill" : "heart", "toggleLike"
                    ) {
                        store.sheet = nil
                        store.like(post)
                    }
                    if !post.place.isEmpty {
                        row(
                            marked ? (en ? "View destination" : "查看目的地") : (en ? "Set destination" : "设置目的地"),
                            "mappin.and.ellipse", "toPlace"
                        ) { store.view(.place(post.id)) }
                    }
                    if post.mine {
                        row(en ? "Delete post" : "删除帖子", "trash", "erase") { confirm = true }.foregroundStyle(
                            Color.punch)
                    }
                    Divider().padding(.horizontal, 15)
                    row(en ? "Photo challenges" : "拍照挑战", "camera", "toChallenges") { store.view(.challenges) }
                    row(en ? "New local post" : "本机发帖", "plus.square", "newPost") { store.beginPhoto() }
                    row(en ? "More & settings" : "更多与设置", "slider.horizontal.3", "preferences") {
                        store.view(.settings)
                    }
                }
            }
        }.buttonStyle(.plain).foregroundStyle(Color.ink)
            .confirmationDialog(
                en ? "Delete this photo and all comments?" : "删除这张照片及其所有本机评论？", isPresented: $confirm,
                titleVisibility: .visible
            ) {
                Button(en ? "Delete" : "删除", role: .destructive) { store.erase(post) }.accessibilityIdentifier(
                    "confirmErase")
                Button(en ? "Cancel" : "取消", role: .cancel) {}
            }
    }
}

struct Replies: View {
    @EnvironmentObject private var store: Timeline
    let post: Post
    @State private var message = ""
    @FocusState private var typing: Bool
    private var en: Bool { store.en }
    private var notes: [String] { store.local.notes[post.id] ?? [] }
    private var thread: [Reply] {
        post.comments + notes.map { Reply(author: store.local.handle, text: $0, textEN: $0) }
    }
    private var trimmed: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    if let author = store.author(post.author) {
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                store.view(.profile(post.author))
                            } label: {
                                HStack(spacing: 8) {
                                    Avatar(author: author)
                                    AuthorLabel(author: author)
                                }
                            }.accessibilityIdentifier("replyProfile")
                            Text(post.title(en)).lineSpacing(3).textSelection(.enabled)
                        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.white)
                    }
                    ForEach(Array(thread.enumerated()), id: \.offset) { index, c in
                        if index < post.comments.count {
                            comment(c.author, en ? c.textEN : c.text)
                        } else {
                            let position = index - post.comments.count
                            comment(c.author, c.text).contextMenu {
                                Button(role: .destructive) {
                                    store.change {
                                        if $0.notes[post.id]?.indices.contains(position) == true {
                                            $0.notes[post.id]?.remove(at: position)
                                        }
                                    }
                                } label: {
                                    Label(en ? "Delete" : "删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                    if post.comments.isEmpty, notes.isEmpty {
                        BlankPage(image: "bubble.left", title: en ? "No comments" : "还没有评论").frame(
                            maxWidth: .infinity)
                    }
                    Color.clear.frame(height: 4).id("last")
                }.font(.system(size: 19))
            }
            .clipped().background(Color.mist).scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if store.local.writable {
                    HStack(spacing: 8) {
                        TextField(en ? "Local comment" : "仅在本机评论", text: $message, axis: .vertical)
                            .focused($typing).accessibilityIdentifier("commentField").lineLimit(1...4)
                            .padding(.horizontal, 14).padding(.vertical, 10).background(
                                Color.mist, in: RoundedRectangle(cornerRadius: 21)
                            )
                            .onChange(of: message) { value in
                                if value.count > 280 { message = String(value.prefix(280)) }
                            }
                        Button {
                            if store.change({ $0.notes[post.id, default: []].append(trimmed) }) {
                                message = ""
                                typing = false
                            }
                        } label: {
                            Image(systemName: "arrow.up").bold().frame(width: 42, height: 42)
                                .background(trimmed.isEmpty ? Color.mist : Color.sun, in: Circle())
                        }.disabled(trimmed.isEmpty).accessibilityIdentifier("sendComment").accessibilityLabel(
                            en ? "Send" : "发送")
                    }.padding(.horizontal, 14).padding(.vertical, 8).background(.white)
                }
            }
            .onChange(of: notes.count) { _ in
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.22)) { proxy.scrollTo("last", anchor: .bottom) }
                }
            }
        }.navigationTitle(en ? "Comments" : "评论").onAppear { store.visit(post) }
    }
    func comment(_ name: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("@" + name).fontWeight(.semibold)
            Text(text).lineSpacing(3).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 15).padding(.vertical, 14)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 16)
    }
}

struct PostGrid: View {
    @EnvironmentObject private var store: Timeline
    var posts: [Post]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
            ForEach(posts) { p in
                Button {
                    store.view(.detail(p.id))
                } label: {
                    Photo(post: p, maxPixels: 460)
                        .overlay(alignment: .topTrailing) {
                            if p.clip != nil { PlayMark(dim: 29).padding(6) }
                        }.overlay(alignment: .bottomLeading) {
                            if store.local.liked.contains(p.id) {
                                Glyph(.heart, solid: true, size: 19).foregroundStyle(.white).shadow(radius: 3)
                                    .padding(8)
                            }
                        }
                }.buttonStyle(.plain).accessibilityLabel(p.title(store.en)).accessibilityIdentifier("grid-" + p.id)
            }
        }
    }
}

struct Profile: View {
    @EnvironmentObject private var store: Timeline
    let author: Author
    let mine: Bool
    private var en: Bool { store.en }
    private var follows: Bool { store.local.follows.contains(author.handle) }
    private var posts: [Post] {
        mine ? store.local.photos : store.library.posts.filter { $0.author == author.handle }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 20) {
                    Avatar(author: author, size: 83)
                    VStack(alignment: .leading, spacing: 10) {
                        AuthorLabel(author: author)
                        let fans = shortCount(store.followers(author))
                        HStack(spacing: 16) {
                            Text(en ? "\(posts.count) posts" : "\(posts.count) 篇帖子")
                            if !mine { Text(en ? "\(fans) followers" : "\(fans) 位粉丝") }
                        }.font(.system(size: 16)).foregroundStyle(.secondary)
                    }
                }
                if !author.bio.isEmpty {
                    Text(en ? author.bioEN : author.bio).font(.system(size: 18)).lineSpacing(3)
                }
                if mine {
                    HStack {
                        Button(en ? "Edit profile" : "编辑资料") { store.view(.edit) }.accessibilityIdentifier(
                            "editProfile")
                        Button(en ? "Local post" : "本机发帖") { store.beginPhoto() }.accessibilityIdentifier("myNew")
                    }.buttonStyle(GoldAction())
                } else {
                    Button {
                        store.toggleFollow(author.handle)
                    } label: {
                        Label(
                            follows ? (en ? "Following" : "已关注") : (en ? "Follow" : "关注"),
                            systemImage: follows ? "checkmark" : "plus"
                        )
                        .font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 46)
                        .background(follows ? Color.mist : Color.sun, in: RoundedRectangle(cornerRadius: 11))
                    }.buttonStyle(.plain).accessibilityIdentifier("toggleFollow")
                    if let prompt = Prompt(rawValue: author.handle) {
                        Button {
                            store.view(.challenges)
                        } label: {
                            Label(prompt.title(en), systemImage: "camera")
                        }
                    }
                }
            }.padding(20)
            if posts.isEmpty {
                BlankPage(image: "photo", title: en ? "No posts yet" : "暂无帖子")
            } else {
                PostGrid(posts: posts)
            }
        }.navigationTitle(en ? "Profile" : "个人资料")
    }
}

struct Following: View {
    @EnvironmentObject var store: Timeline
    var body: some View {
        List(store.library.accounts) { a in
            let followed = store.local.follows.contains(a.handle)
            HStack {
                Button {
                    store.view(.profile(a.handle))
                } label: {
                    HStack {
                        Avatar(author: a, size: 40)
                        AuthorLabel(author: a)
                    }
                }.buttonStyle(.plain)
                Spacer(minLength: 4)
                Button {
                    store.toggleFollow(a.handle)
                } label: {
                    Image(systemName: followed ? "checkmark" : "plus").font(.body.bold()).frame(
                        width: 46, height: 36
                    )
                    .background(followed ? Color.mist : Color.sun, in: Capsule())
                }.buttonStyle(.borderless).accessibilityLabel(
                    followed ? (store.en ? "Unfollow" : "取消关注") : (store.en ? "Follow" : "关注"))
            }
        }.listStyle(.plain).navigationTitle(store.en ? "Accounts" : "账号与关注")
    }
}

struct History: View {
    @EnvironmentObject var store: Timeline
    @State private var confirm = false
    var body: some View {
        let posts = store.local.recent.compactMap(store.post)
        Group {
            if posts.isEmpty {
                BlankPage(image: "clock", title: store.en ? "No recent posts" : "暂无浏览记录")
            } else {
                ScrollView { PostGrid(posts: posts) }
            }
        }.navigationTitle(store.en ? "Recently viewed" : "浏览记录").toolbar {
            Button(store.en ? "Clear" : "清空") { confirm = true }.disabled(posts.isEmpty).accessibilityIdentifier(
                "clearHistory")
        }.confirmationDialog(
            store.en ? "Clear recent posts?" : "清空浏览记录？", isPresented: $confirm, titleVisibility: .visible
        ) {
            Button(store.en ? "Clear" : "清空", role: .destructive) { store.change { $0.recent.removeAll() } }
        }
    }
}
