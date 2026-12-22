import AVKit
import CoreImage
import PhotosUI
import SwiftUI

struct Viewer: View {
    @EnvironmentObject private var store: Timeline
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let post: Post
    @State private var player: AVPlayer?
    @State private var loadFailure = false
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero
    @State private var translation: CGSize = .zero
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark").font(.title3.bold()).frame(width: 48, height: 48)
                    }.accessibilityIdentifier("closeViewer").accessibilityLabel(store.en ? "Close" : "关闭")
                    Spacer()
                    Text("@" + (store.author(post.author)?.handle ?? post.author)).font(.headline).lineLimit(1)
                    Spacer()
                    Button {
                        store.like(post)
                    } label: {
                        let selected = store.local.liked.contains(post.id)
                        Glyph(.heart, solid: selected).foregroundStyle(selected ? Color.punch : Color.white).frame(
                            width: 48, height: 48)
                    }.accessibilityIdentifier("viewerLike").accessibilityLabel(store.en ? "Toggle like" : "切换点赞")
                }.padding(.horizontal, 6)
                if loadFailure {
                    Spacer()
                    Text(store.en ? "Video unavailable" : "视频无法播放")
                    Spacer()
                } else if let player {
                    VideoPlayer(player: player).accessibilityIdentifier("videoPlayer")
                        .onReceive(player.publisher(for: \.status)) { if $0 == .failed { loadFailure = true } }
                        .onChange(of: phase) { if $0 != .active { player.pause() } }
                } else if post.clip != nil {
                    Spacer()
                    ProgressView().tint(.white)
                    Spacer()
                } else {
                    still
                }
                Text(post.title(store.en)).font(.body).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
            }
        }.foregroundStyle(.white).preferredColorScheme(.dark).statusBarHidden()
            .onAppear {
                if let file = post.clip {
                    let local = AVPlayer(url: Bundle.main.bundleURL.appendingPathComponent(file))
                    local.allowsExternalPlayback = false
                    player = local
                    local.play()
                }
            }.onDisappear {
                player?.pause()
                player = nil
            }
    }
    private var still: some View {
        GeometryReader { rect in
            let size = rect.size
            let span = min(size.width, size.height)
            let factor = min(4, max(1, zoom * pinch))
            let delta = CGSize(width: translation.width + drag.width, height: translation.height + drag.height)
            Photo(post: post, maxPixels: 1800).frame(width: span, height: span)
                .scaleEffect(factor).offset(bounded(delta, zoom: factor, size: size))
                .frame(width: size.width, height: size.height).clipped().contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    withAnimation {
                        zoom = zoom > 1 ? 1 : 2.5
                        translation = .zero
                    }
                }
                .gesture(
                    MagnificationGesture().updating($pinch) { v, s, _ in s = v }.onEnded { value in
                        zoom = min(4, max(1, zoom * value))
                        translation = bounded(translation, zoom: zoom, size: size)
                    }
                )
                .simultaneousGesture(
                    DragGesture().updating($drag) { v, s, _ in s = v.translation }.onEnded { v in
                        if zoom == 1, v.translation.height > 100 {
                            dismiss()
                            return
                        }
                        let d = CGSize(
                            width: translation.width + v.translation.width,
                            height: translation.height + v.translation.height)
                        translation = bounded(d, zoom: zoom, size: size)
                    })
        }
    }
    private func bounded(_ value: CGSize, zoom: CGFloat, size: CGSize) -> CGSize {
        let span = min(size.width, size.height) * zoom
        let x = max(0, (span - size.width) * 0.5)
        let y = max(0, (span - size.height) * 0.5)
        return CGSize(width: min(x, max(-x, value.width)), height: min(y, max(-y, value.height)))
    }
}

private struct Capture: UIViewControllerRepresentable {
    var result: (UIImage?) -> Void
    final class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let result: (UIImage?) -> Void
        init(_ result: @escaping (UIImage?) -> Void) { self.result = result }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { result(nil) }
        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            result(info[.originalImage] as? UIImage)
        }
    }
    func makeCoordinator() -> Delegate { Delegate(result) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.cameraCaptureMode = .photo
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
}

enum PhotoEffect: Int, CaseIterable, Identifiable {
    case original, chrome, vintage, tonal, transfer, noir
    var id: Int { rawValue }
    var filter: String? {
        switch self {
        case .original: return nil
        case .chrome: return "CIPhotoEffectChrome"
        case .vintage: return "CIPhotoEffectInstant"
        case .tonal: return "CIPhotoEffectTonal"
        case .transfer: return "CIPhotoEffectTransfer"
        case .noir: return "CIPhotoEffectNoir"
        }
    }
    func title(_ en: Bool) -> String {
        let names =
            en
            ? ["Original", "Chrome", "Instant", "Tonal", "Transfer", "Noir"]
            : ["原图", "鲜艳", "即拍", "灰调", "暖色", "黑白"]
        return names[rawValue]
    }
    private static let context = CIContext(options: [.cacheIntermediates: false])
    func render(_ source: UIImage) -> UIImage {
        guard let filter, let input = CIImage(image: source),
            let output = Self.context.createCGImage(input.applyingFilter(filter), from: input.extent)
        else { return source }
        return UIImage(cgImage: output)
    }
}

struct Composer: View {
    let prompt: Prompt?
    @EnvironmentObject private var store: Timeline
    @State private var picker: PhotosPickerItem?
    @State private var camera = false
    @State private var input: UIImage?
    @State private var square: UIImage?
    @State private var effect = PhotoEffect.original
    @State private var caption = ""
    @State private var place = ""
    @State private var working = false
    @State private var failure: String?
    @State private var slide: CGFloat = 0
    @State private var start: CGFloat = 0
    @State private var request = UUID()
    var en: Bool { store.en }
    private var cropHint: String { en ? "Drag the photo to frame it" : "拖动照片调整取景" }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let square {
                        crop(square)
                        if square.size.width != square.size.height {
                            Text(cropHint).font(.footnote).foregroundStyle(.secondary)
                        }
                        effects
                    } else {
                        Color.mist.frame(height: 200).overlay {
                            if working {
                                ProgressView()
                            } else {
                                Image(systemName: "photo.on.rectangle.angled").font(
                                    .system(size: 60, weight: .light)
                                ).foregroundStyle(LinearGradient.sunset)
                            }
                        }
                    }
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $picker, matching: .images) {
                            Label(en ? "Photos" : "相册", systemImage: "photo").frame(
                                maxWidth: .infinity, minHeight: 42
                            )
                            .background(Color.mist, in: RoundedRectangle(cornerRadius: 12))
                        }.accessibilityIdentifier("pickPhoto")
                        Button {
                            openCamera()
                        } label: {
                            Label(en ? "Camera" : "拍照", systemImage: "camera").frame(
                                maxWidth: .infinity, minHeight: 42
                            )
                            .background(Color.mist, in: RoundedRectangle(cornerRadius: 12))
                        }.accessibilityIdentifier("takePhoto")
                    }.disabled(working).padding(.horizontal, 16)
                    VStack(spacing: 12) {
                        TextField(en ? "Write a caption…" : "写下照片背后的故事…", text: $caption, axis: .vertical)
                            .lineLimit(2...6).accessibilityIdentifier("newCaption").onChange(of: caption) {
                                if $0.count > 500 { caption = String($0.prefix(500)) }
                            }
                        Divider()
                        HStack {
                            Glyph(.pin, size: 20)
                            TextField(en ? "Place label (optional)" : "地点标签（选填）", text: $place)
                                .accessibilityIdentifier("newPlace")
                                .onChange(of: place) { if $0.count > 48 { place = String($0.prefix(48)) } }
                        }
                        Divider()
                        Text(
                            en
                                ? "Only on this device. No photos or location data will be uploaded."
                                : "仅保存在本机，照片和地点不会上传。"
                        )
                        .font(.footnote).foregroundStyle(.secondary).frame(
                            maxWidth: .infinity, alignment: .leading)
                    }.padding(.horizontal, 18).padding(.bottom, 24)
                }
            }.scrollDismissesKeyboard(.interactively)
                .navigationTitle(prompt?.title(en) ?? (en ? "Local post" : "本机发帖")).navigationBarTitleDisplayMode(
                    .inline
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(en ? "Cancel" : "取消") { store.cover = nil }.accessibilityIdentifier("discard")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(en ? "Save" : "保存", action: publish).accessibilityIdentifier("savePost")
                            .disabled(
                                working || square == nil
                                    || caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }
        .onAppear {
            guard let photo = store.galleryPhoto else { return }
            store.galleryPhoto = nil
            receive(UIImage(contentsOfFile: photo.path))
        }
        .onChange(of: picker) { item in
            guard let item else { return }
            working = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                let image = await Task.detached { () -> UIImage? in
                    guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else {
                        return nil
                    }
                    return Images.thumbnail(source, 2048)
                }.value
                receive(image)
                picker = nil
            }
        }
        .fullScreenCover(isPresented: $camera) {
            Capture { shot in
                camera = false
                if let shot {
                    let ratio = min(1, 2048 / max(shot.size.width, shot.size.height))
                    let size = CGSize(width: shot.size.width * ratio, height: shot.size.height * ratio)
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    format.opaque = true
                    receive(
                        UIGraphicsImageRenderer(size: size, format: format).image { _ in
                            shot.draw(in: CGRect(origin: .zero, size: size))
                        })
                }
            }.ignoresSafeArea()
        }
        .alert(
            en ? "Photo" : "照片", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button(en ? "OK" : "好") { failure = nil }
        } message: {
            Text(failure ?? "")
        }
    }
    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            failure = en ? "No camera available. Choose a photo from your library." : "当前设备没有可用相机，请从相册选择照片。"
            return
        }
        Task {
            if await AVCaptureDevice.requestAccess(for: .video) {
                camera = true
            } else {
                failure = en ? "Allow camera access in Settings or choose Photos." : "可在系统设置中允许相机访问，或直接从相册选图。"
            }
        }
    }
    private func receive(_ image: UIImage?) {
        defer { working = false }
        guard let image else {
            failure = en ? "Could not open this photo." : "无法读取这张照片。"
            return
        }
        effect = .original
        square = image
        input = image
        slide = 0
        start = 0
    }
    private func crop(_ image: UIImage) -> some View {
        Color.mist.aspectRatio(1, contentMode: .fit).overlay {
            GeometryReader { geo in
                let w = geo.size.width
                let aspect = image.size.width / image.size.height
                let wide = aspect > 1
                let edge = (max(aspect, 1 / aspect) - 1) / 2
                Image(uiImage: image).resizable().scaledToFill().frame(width: w, height: w)
                    .offset(x: wide ? slide * w : 0, y: wide ? 0 : slide * w).clipped().contentShape(Rectangle())
                    .gesture(
                        DragGesture().onChanged { g in
                            let delta = wide ? g.translation.width : g.translation.height
                            slide = max(-edge, min(edge, start + delta / max(w, 1)))
                        }.onEnded { _ in start = slide })
            }
        }.clipped().accessibilityIdentifier("photoPreview")
    }
    private var effects: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(PhotoEffect.allCases) { style in
                    Button {
                        guard let input else { return }
                        let token = UUID()
                        request = token
                        working = true
                        effect = style
                        Task {
                            let result = await Task.detached { style.render(input) }.value
                            if request == token {
                                square = result
                                working = false
                            }
                        }
                    } label: {
                        Text(style.title(en)).font(.subheadline.weight(.medium)).padding(.horizontal, 15).frame(
                            minHeight: 37
                        )
                        .background(style == effect ? Color.sun : Color.mist, in: Capsule())
                    }.accessibilityIdentifier("filter-\(style.rawValue)")
                }
            }.padding(.horizontal, 16)
        }
    }
    private func publish() {
        guard !working, let image = square else { return }
        let width = image.size.width
        let height = image.size.height
        let side = min(width, height)
        let maxSide = min(side, 1440)
        let scale = maxSide / side
        let rect = CGRect(
            x: (maxSide - width * scale) * 0.5 + (width > height ? slide * maxSide : 0),
            y: (maxSide - height * scale) * 0.5 + (height > width ? slide * maxSide : 0),
            width: width * scale, height: height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: maxSide, height: maxSide), format: format)
        let data = renderer.jpegData(withCompressionQuality: 0.9) { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: maxSide, height: maxSide))
            image.draw(in: rect)
        }
        do { try store.add(data, text: caption, place: place, prompt: prompt) } catch {
            failure = en ? "Could not save the photo. Check available storage." : "照片未能保存，请检查可用空间。"
        }
    }
}
