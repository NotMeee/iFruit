import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

// The roll only indexes files it owns. Bundle URLs are never copied or removed.
private actor FruitRollDisk {
    private func folder() throws -> URL {
        let files = FileManager.default
        let root = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: true)
        let directory = root.appendingPathComponent("FruitRoll", isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func list() throws -> [URL] {
        let files = try FileManager.default.contentsOfDirectory(
            at: folder(), includingPropertiesForKeys: [.creationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles])
        return files.compactMap { url -> (URL, Date)? in
            guard url.pathExtension.lowercased() == "jpg",
                  let info = try? url.resourceValues(forKeys: [.creationDateKey, .isRegularFileKey]),
                  info.isRegularFile == true else { return nil }
            return (url, info.creationDate ?? .distantPast)
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    func write(_ image: CGImage) throws -> URL {
        let file = try folder().appendingPathComponent(UUID().uuidString + ".jpg")
        // A fresh JPEG from upright pixels also strips GPS and unrelated source metadata.
        let bytes = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
        try (bytes as Data).write(to: file, options: .atomic)
        return file
    }

    func delete(_ url: URL) throws {
        let root = try folder()
        guard url.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL,
              url.pathExtension.lowercased() == "jpg" else { throw CocoaError(.fileWriteNoPermission) }
        try FileManager.default.removeItem(at: url)
    }
}

@MainActor
final class FruitRoll: ObservableObject {
    static let shared = FruitRoll()
    static let samples = ["palms", "dusk", "car", "wave", "bike", "cat", "boat", "dog",
                          "night", "pizza", "cup", "coast", "Sky", "StreetCoast", "Classic"].compactMap { name in
        Bundle.main.url(forResource: name, withExtension: "jpg")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "WhatUp")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Resources")
    }
    private let disk = FruitRollDisk()
    private static let favoriteKey = "iFruit.FruitRoll.favorites"
    @Published private(set) var mine: [URL] = []
    @Published private var favorites = Set(UserDefaults.standard.stringArray(forKey: favoriteKey) ?? [])
    @Published private(set) var loadError = false

    private init() {
        Task { await reload() }
    }

    func reload() async {
        do {
            mine = try await disk.list()
            loadError = false
        } catch { loadError = true }
    }

    func save(_ image: CGImage) async throws {
        let url = try await disk.write(image)
        if !mine.contains(url) { mine.insert(url, at: 0) }
    }

    func delete(_ url: URL) async throws {
        guard mine.contains(url) else { return }
        try await disk.delete(url)
        mine.removeAll { $0 == url }
        if isFavorite(url) { toggleFavorite(url) }
    }

    func isFavorite(_ url: URL) -> Bool { favorites.contains(url.lastPathComponent) }

    func toggleFavorite(_ url: URL) {
        let key = url.lastPathComponent
        if !favorites.insert(key).inserted { favorites.remove(key) }
        UserDefaults.standard.set(Array(favorites), forKey: Self.favoriteKey)
    }
}

enum FruitImageIO {
    static func read(_ url: URL, limit: Int) -> CGImage? {
        let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        return thumbnail(source, limit: limit)
    }

    static func read(_ data: Data, limit: Int) -> CGImage? {
        let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        return thumbnail(source, limit: limit)
    }

    private static func thumbnail(_ source: CGImageSource?, limit: Int) -> CGImage? {
        guard let source else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                       kCGImageSourceCreateThumbnailWithTransform: true,
                                       kCGImageSourceShouldCacheImmediately: true,
                                       kCGImageSourceThumbnailMaxPixelSize: limit]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

// Decode while the picker's security-scoped temporary URL is still valid.
private struct FruitPickedPhoto: Transferable {
    let image: CGImage
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            guard let image = FruitImageIO.read(file.file, limit: 2560) else { throw CocoaError(.fileReadCorruptFile) }
            return FruitPickedPhoto(image: image)
        }
    }
}

struct FruitPhotoImport<Label: View>: View {
    let en: Bool
    let receive: (CGImage) async throws -> Void
    @ViewBuilder let label: () -> Label
    @State private var presenting = false
    @State private var picked: PhotosPickerItem?
    @State private var failed = false

    var body: some View {
        Button { presenting = true } label: {
            label().opacity(picked == nil ? 1 : 0).overlay { if picked != nil { ProgressView() } }
        }
        .photosPicker(isPresented: $presenting, selection: $picked, matching: .images, preferredItemEncoding: .current)
        .accessibilityLabel(en ? "Import from Photos" : "从系统照片导入")
        .accessibilityIdentifier("importPhoto")
        .disabled(picked != nil)
        .task(id: picked) {
            guard let item = picked else { return }
            defer { if picked == item { picked = nil } }
            do {
                guard let value = try await item.loadTransferable(type: FruitPickedPhoto.self)
                else { throw CocoaError(.fileReadCorruptFile) }
                try Task.checkCancellation()
                try await receive(value.image)
            } catch { if !Task.isCancelled { failed = true } }
        }
        .alert(en ? "Couldn't import this photo" : "照片导入失败", isPresented: $failed) {
            Button(en ? "OK" : "好", role: .cancel) {}
        } message: {
            Text(en ? "Choose a local image and check free space." : "请选择本地图片，并检查剩余空间。")
        }
    }
}

struct FruitThumbnail: View {
    let url: URL
    let pixels: Int
    @State private var image: CGImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.gray.opacity(0.16)
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundColor(.gray)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height).clipped()
        }
        .task(id: url) {
            image = nil
            let result = await Task.detached(priority: .userInitiated) {
                FruitImageIO.read(url, limit: pixels)
            }.value
            if !Task.isCancelled { image = result }
        }
        .onDisappear { image = nil }
    }
}

private enum FruitAlbum: Hashable {
    case mine, personal

    func name(_ en: Bool) -> String {
        self == .mine ? (en ? "My Photos" : "我的照片") : (en ? "Personal" : "个人")
    }
}

private enum FruitPaper {
    static let tint = Color(red: 0.25, green: 0.32, blue: 0.73)
    static let ink = Color(red: 0.09, green: 0.11, blue: 0.17)
    static let background = Color(red: 0.94, green: 0.95, blue: 0.97)
}

struct FruitGallery: View {
    let en: Bool
    let camera: () -> Void
    let post: (URL) -> Void
    let scan: (URL) -> Void
    let wallpaper: (URL) -> Void
    @ObservedObject private var roll = FruitRoll.shared
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 12) {
                        let height = max(170, min(geo.size.width - 48, (geo.size.height - 172) / 2))
                        album(.mine, photos: roll.mine, height: height)
                        album(.personal, photos: FruitRoll.samples, height: height)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .frame(maxWidth: 630).frame(maxWidth: .infinity)
                }
            }
            .background(FruitPaper.background.ignoresSafeArea())
            .navigationTitle(en ? "Gallery" : "图库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    FruitPhotoImport(en: en) { image in
                        try await roll.save(image)
                        path.append(FruitAlbum.mine)
                    } label: {
                        Image(systemName: "plus").font(.headline).frame(width: 36, height: 40)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: camera) {
                        Image(systemName: "camera.fill").frame(width: 36, height: 40)
                    }
                    .accessibilityLabel(en ? "Camera" : "相机").accessibilityIdentifier("openCamera")
                }
            }
            .navigationDestination(for: FruitAlbum.self) { album in
                FruitAlbumGrid(album: album, en: en, camera: camera, post: post, scan: scan, wallpaper: wallpaper)
            }
        }
        .environment(\.colorScheme, .light)
        .tint(FruitPaper.tint)
    }

    private func album(_ album: FruitAlbum, photos: [URL], height: CGFloat) -> some View {
        let highlighted = (album == .personal) == roll.mine.isEmpty
        let cover = album == .personal ? photos.first(where: { $0.lastPathComponent == "wave.jpg" }) ?? photos.first : photos.first
        return NavigationLink(value: album) {
            VStack(spacing: 0) {
                ZStack {
                    if let cover {
                        FruitThumbnail(url: cover, pixels: 1024)
                    } else {
                        if let sample = FruitRoll.samples.first {
                            FruitThumbnail(url: sample, pixels: 640)
                        }
                        LinearGradient(colors: [Color(red: 0.23, green: 0.26, blue: 0.48),
                                                Color(red: 0.08, green: 0.11, blue: 0.22)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.72)
                        VStack(spacing: 14) {
                            Image(systemName: "camera.viewfinder").font(.system(size: 48, weight: .light))
                            Text(en ? "Take a photo or import one" : "拍摄或导入第一张照片").font(.subheadline)
                        }.foregroundColor(.white.opacity(0.88))
                    }
                }
                .frame(height: height).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                HStack(spacing: 10) {
                    Text(album.name(en)).font(.system(size: 21, weight: .semibold))
                    Spacer()
                    Text("\(photos.count)").monospacedDigit().foregroundColor(.secondary)
                    Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundColor(FruitPaper.tint)
                }
                .frame(minHeight: 49).padding(.horizontal, 4)
            }
            .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 2)
            .foregroundColor(FruitPaper.ink)
            .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(highlighted ? FruitPaper.tint.opacity(0.84) : .black.opacity(0.09),
                                  lineWidth: highlighted ? 1.7 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(album.name(en))
        .accessibilityValue("\(photos.count)")
        .accessibilityIdentifier(album == .mine ? "albumMine" : "albumPersonal")
    }
}

private struct FruitAlbumGrid: View {
    let album: FruitAlbum
    let en: Bool
    let camera: () -> Void
    let post: (URL) -> Void
    let scan: (URL) -> Void
    let wallpaper: (URL) -> Void
    @ObservedObject private var roll = FruitRoll.shared
    @State private var onlyFavorites = false

    private var photos: [URL] {
        let all = album == .mine ? roll.mine : FruitRoll.samples
        return onlyFavorites ? all.filter(roll.isFavorite) : all
    }

    var body: some View {
        let urls = photos
        return Group {
            if urls.isEmpty {
                empty
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 98, maximum: 167), spacing: 3)], spacing: 3) {
                        ForEach(Array(urls.enumerated()), id: \.element) { index, url in
                            NavigationLink(value: url) {
                                FruitThumbnail(url: url, pixels: 392).aspectRatio(1, contentMode: .fit)
                                    .overlay(alignment: .bottomLeading) {
                                        if roll.isFavorite(url) {
                                            Image(systemName: "heart.fill").foregroundColor(.white)
                                                .shadow(radius: 2).padding(7)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel((en ? "Photo " : "照片 ") + String(index + 1))
                            .accessibilityIdentifier("photo\(index)")
                        }
                    }.padding(3)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FruitPaper.background.ignoresSafeArea())
        .navigationTitle(album.name(en)).navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: URL.self) { url in
            FruitViewer(en: en, mine: album == .mine, photos: urls,
                        initial: url, post: post, scan: scan, wallpaper: wallpaper)
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button { onlyFavorites.toggle() } label: {
                    Image(systemName: onlyFavorites ? "heart.fill" : "heart")
                }
                .accessibilityIdentifier("onlyFavorites")
                .accessibilityLabel(onlyFavorites ? (en ? "Show all" : "显示全部") : (en ? "Favorites" : "只看收藏"))
                if album == .mine {
                    FruitPhotoImport(en: en) { image in
                        try await roll.save(image)
                        onlyFavorites = false
                    } label: { Image(systemName: "plus") }
                }
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 18) {
            Image(systemName: onlyFavorites ? "heart" : "photo.on.rectangle.angled")
                .font(.system(size: 48, weight: .light)).foregroundColor(.secondary)
            if onlyFavorites {
                Text(en ? "No favorites in this album" : "这个相册还没有收藏").font(.headline)
                Button(en ? "Show all" : "显示全部") { onlyFavorites = false }
            } else if roll.loadError && album == .mine {
                Text(en ? "Couldn't load photos" : "照片读取失败")
                Button(en ? "Try again" : "再试一次") { Task { await roll.reload() } }
            } else {
                Text(en ? "No photos yet" : "还没有照片").font(.headline)
                Button(action: camera) { Label(en ? "Open camera" : "打开相机", systemImage: "camera.fill") }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("openCamera")
            }
        }
    }
}

private struct FruitViewer: View {
    let en: Bool
    let mine: Bool
    let post: (URL) -> Void
    let scan: (URL) -> Void
    let wallpaper: (URL) -> Void
    @ObservedObject private var roll = FruitRoll.shared
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [URL]
    @State private var selected: URL
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var failed = false

    init(en: Bool, mine: Bool, photos: [URL], initial: URL,
         post: @escaping (URL) -> Void, scan: @escaping (URL) -> Void, wallpaper: @escaping (URL) -> Void) {
        self.en = en
        self.mine = mine
        self.post = post
        self.scan = scan
        self.wallpaper = wallpaper
        _pages = State(initialValue: photos)
        _selected = State(initialValue: initial)
    }

    var body: some View {
        let current = pages.firstIndex(of: selected) ?? 0
        return VStack(spacing: 0) {
            TabView(selection: $selected) {
                ForEach(Array(pages.enumerated()), id: \.element) { index, url in
                    Group {
                        if abs(current - index) <= 1 {
                            FruitPhotoPage(url: url, en: en, selected: url == selected)
                        } else { Color.black }
                    }.tag(url)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .accessibilityIdentifier("photoViewer")
            HStack(spacing: 8) {
                action("paperplane.fill", "Snapmatic", "postPhoto") { post(selected) }
                action("viewfinder", en ? "Scan" : "AI 爽窥", "scanPhoto") { scan(selected) }
                action("iphone", en ? "Wallpaper" : "设为壁纸", "wallpaperPhoto") { wallpaper(selected) }
                if mine {
                    action("trash", en ? "Delete" : "删除", "deletePhoto", color: .red) { confirmDelete = true }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
        }
        .disabled(deleting)
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("\(current + 1) / \(pages.count)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .tint(.white)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                let liked = roll.isFavorite(selected)
                Button { roll.toggleFavorite(selected) } label: {
                    Image(systemName: liked ? "heart.fill" : "heart").foregroundColor(liked ? .pink : .white)
                }
                .accessibilityLabel(liked ? (en ? "Unfavorite" : "取消收藏") : (en ? "Favorite" : "收藏"))
                .accessibilityIdentifier("favoritePhoto")
            }
        }
        .confirmationDialog(en ? "Delete this photo from My Photos?" : "从“我的照片”中永久删除这张照片？",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(en ? "Delete photo" : "删除照片", role: .destructive) { remove() }
                .accessibilityIdentifier("confirmDeletePhoto")
            Button(en ? "Cancel" : "取消", role: .cancel) {}
        }
        .alert(en ? "Couldn't delete this photo" : "照片删除失败", isPresented: $failed) {
            Button(en ? "OK" : "好", role: .cancel) {}
        }
    }

    private func action(_ icon: String, _ text: String, _ id: String, color: Color = .white,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 20, weight: .medium))
                Text(text).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundColor(color).frame(maxWidth: .infinity, minHeight: 54).contentShape(Rectangle())
        }.accessibilityIdentifier(id)
    }

    private func remove() {
        guard mine, !deleting, let index = pages.firstIndex(of: selected) else { return }
        let old = selected
        deleting = true
        Task {
            defer { deleting = false }
            do {
                try await roll.delete(old)
                if pages.count == 1 { dismiss() } else {
                    pages.remove(at: index)
                    selected = pages[min(index, pages.count - 1)]
                }
            } catch { failed = true }
        }
    }
}

private struct FruitPhotoPage: View {
    let url: URL
    let en: Bool
    let selected: Bool
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black
            if let image {
                FruitZoomPhoto(image: image, selected: selected)
                    .accessibilityLabel(en ? "Photo" : "照片")
                    .accessibilityHint(en ? "Pinch or double tap to zoom" : "捏合或双击缩放")
            } else if failed {
                Text(en ? "Couldn't open this photo" : "无法打开这张照片").foregroundColor(.white)
            } else { ProgressView().tint(.white) }
        }
        .task(id: url) {
            let result = await Task.detached(priority: .userInitiated) {
                FruitImageIO.read(url, limit: 2048)
            }.value
            if !Task.isCancelled {
                image = result
                failed = result == nil
            }
        }
        .onDisappear { image = nil }
    }
}

private struct FruitZoomPhoto: UIViewRepresentable {
    let image: CGImage
    let selected: Bool

    func makeUIView(context: Context) -> ZoomScroll {
        ZoomScroll(image: UIImage(cgImage: image))
    }

    func updateUIView(_ view: ZoomScroll, context: Context) {
        if !selected && view.zoomScale != 1 { view.setZoomScale(1, animated: false) }
    }

    final class ZoomScroll: UIScrollView, UIScrollViewDelegate {
        private let picture: UIImageView
        private var lastSize: CGSize = .zero

        init(image: UIImage) {
            picture = UIImageView(image: image)
            super.init(frame: .zero)
            addSubview(picture)
            contentInsetAdjustmentBehavior = .never
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
            maximumZoomScale = 5
            delegate = self
            let tap = UITapGestureRecognizer(target: self, action: #selector(doubleTap(_:)))
            tap.numberOfTapsRequired = 2
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != lastSize, let size = picture.image?.size, !bounds.isEmpty {
                lastSize = bounds.size
                setZoomScale(1, animated: false)
                let ratio = min(bounds.width / size.width, bounds.height / size.height)
                picture.frame = CGRect(x: 0, y: 0, width: size.width * ratio, height: size.height * ratio)
                contentSize = picture.frame.size
            }
            picture.center = CGPoint(x: max(contentSize.width, bounds.width) * 0.5,
                                     y: max(contentSize.height, bounds.height) * 0.5)
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

        @objc private func doubleTap(_ tap: UITapGestureRecognizer) {
            if zoomScale > 1 { setZoomScale(1, animated: true); return }
            let point = tap.location(in: picture)
            let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: true)
        }
    }
}
