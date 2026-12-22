import SwiftUI
import AVFoundation
import CoreImage
import ImageIO

// The unfiltered image is available separately from the seventeen looks.
private enum FruitFilm: Int, CaseIterable {
    case original, chrome, fade, instant, process, transfer, mono, noir, tonal
    case amber, lagoon, blush, vibrant, cinema, sepia, soft, print, vignette

    func name(_ en: Bool) -> String {
        let names = en
            ? ["Original", "Chrome", "Fade", "Instant", "Process", "Transfer", "Mono", "Noir", "Tonal",
               "Amber", "Lagoon", "Blush", "Vibrant", "Cinema", "Sepia", "Soft", "Print", "Vignette"]
            : ["原图", "铬黄", "褪色", "即影", "冲印", "怀旧", "单色", "黑白", "灰调",
               "琥珀", "泻湖", "蔷薇", "鲜艳", "电影", "棕褐", "柔光", "海报", "暗角"]
        return names[rawValue]
    }

    func cycle(_ delta: Int) -> FruitFilm {
        let count = Self.allCases.count - 1
        let next = rawValue == 0 ? (delta > 0 ? 1 : count) : (rawValue - 1 + delta + count) % count + 1
        return Self(rawValue: next) ?? .original
    }

    private func apply(_ input: CIImage) -> CIImage {
        switch self {
        case .original: return input
        case .chrome: return input.applyingFilter("CIPhotoEffectChrome")
        case .fade: return input.applyingFilter("CIPhotoEffectFade")
        case .instant: return input.applyingFilter("CIPhotoEffectInstant")
        case .process: return input.applyingFilter("CIPhotoEffectProcess")
        case .transfer: return input.applyingFilter("CIPhotoEffectTransfer")
        case .mono: return input.applyingFilter("CIPhotoEffectMono")
        case .noir: return input.applyingFilter("CIPhotoEffectNoir")
        case .tonal: return input.applyingFilter("CIPhotoEffectTonal")
        case .amber, .lagoon, .blush:
            let point: CIVector
            switch self {
            case .amber: point = CIVector(x: 8400, y: 4)
            case .lagoon: point = CIVector(x: 4800, y: -28)
            default: point = CIVector(x: 6950, y: 49)
            }
            return input.applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": point])
        case .vibrant:
            return input.applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.6, "inputContrast": 1.07])
        case .cinema:
            return input.applyingFilter("CIColorControls", parameters: ["inputSaturation": 0.68, "inputContrast": 1.22])
                .applyingFilter("CIExposureAdjust", parameters: ["inputEV": -0.25])
        case .sepia: return input.applyingFilter("CISepiaTone", parameters: ["inputIntensity": 0.86])
        case .soft:
            return input.clampedToExtent().applyingFilter("CIBloom", parameters: [
                "inputRadius": input.extent.width * 0.015, "inputIntensity": 0.58
            ]).cropped(to: input.extent)
        case .print: return input.applyingFilter("CIColorPosterize", parameters: ["inputLevels": 6.0])
        case .vignette: return input.applyingFilter("CIVignette", parameters: ["inputIntensity": 2, "inputRadius": 1.2])
        }
    }

    // Core Image permits concurrent use of a CIContext. No mutable CIFilter is shared.
    nonisolated(unsafe) private static let context = CIContext(options: [.cacheIntermediates: false])

    func preview(_ source: CIImage) -> CGImage? {
        let scale = min(1, 960 / max(source.extent.width, source.extent.height))
        let image = source.transformed(by: .init(scaleX: scale, y: scale))
        return Self.context.createCGImage(apply(image), from: image.extent)
    }

    func develop(_ source: CGImage, zoom: CGFloat, aspect: CGFloat, rotation: CGImagePropertyOrientation) -> CGImage? {
        let image = CIImage(cgImage: source)
        let width = min(image.extent.width, image.extent.height * aspect) / zoom
        let height = width / aspect
        let crop = CGRect(x: image.extent.midX - width / 2, y: image.extent.midY - height / 2,
                          width: width, height: height).integral.intersection(image.extent)
        let result = apply(image).cropped(to: crop).oriented(rotation)
        return Self.context.createCGImage(result, from: result.extent, format: .RGBA8,
                                          colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    }
}

private enum FruitCameraIssue: Error {
    case denied, unavailable, processing, storage

    func message(_ en: Bool) -> String {
        switch self {
        case .denied:
            return en ? "Camera access is off. Use a sample, import a photo, or allow access in Settings."
                : "相机权限未开启。可继续使用模拟镜头、导入照片，或在系统设置中允许访问相机。"
        case .unavailable:
            return en ? "Camera unavailable. Try a sample or import a photo." : "当前镜头不可用，可使用模拟镜头或导入照片。"
        case .processing: return en ? "Couldn't capture the photo. Try again." : "拍摄失败，请重试。"
        case .storage: return en ? "Couldn't save. Check free space." : "保存失败，请检查剩余空间。"
        }
    }
}

// AVCaptureSession and all its connections are confined to this serial queue.
private final class FruitCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate,
                                  AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "iFruit.camera", qos: .userInitiated)
    private let frameSlot = DispatchSemaphore(value: 1)
    private var session: AVCaptureSession?
    private var photos: AVCapturePhotoOutput?
    private var video: AVCaptureVideoDataOutput?
    private var lastFrame: CFTimeInterval = 0
    private var film: FruitFilm = .original
    private var preview: (@Sendable (CGImage?) -> Void)?
    private var pending: (id: Int64, reply: (CGImage?) -> Void)?

    func start(front: Bool, orientation: AVCaptureVideoOrientation, effect: FruitFilm,
               preview: @escaping @Sendable (CGImage?) -> Void) {
        queue.async { [self] in
            reset()
            let position: AVCaptureDevice.Position = front ? .front : .back
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
                  let input = try? AVCaptureDeviceInput(device: device) else { preview(nil); return }
            let session = AVCaptureSession()
            let photos = AVCapturePhotoOutput()
            let video = AVCaptureVideoDataOutput()
            video.alwaysDiscardsLateVideoFrames = true
            session.beginConfiguration()
            if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
            guard session.canAddInput(input) else { session.commitConfiguration(); preview(nil); return }
            session.addInput(input)
            guard session.canAddOutput(photos) else { session.commitConfiguration(); preview(nil); return }
            session.addOutput(photos)
            guard session.canAddOutput(video) else { session.commitConfiguration(); preview(nil); return }
            session.addOutput(video)
            for output in [video as AVCaptureOutput, photos] {
                guard let link = output.connection(with: .video) else { continue }
                if link.isVideoOrientationSupported { link.videoOrientation = orientation }
                if link.isVideoMirroringSupported {
                    link.automaticallyAdjustsVideoMirroring = false
                    link.isVideoMirrored = front
                }
            }
            video.setSampleBufferDelegate(self, queue: queue)
            session.commitConfiguration()
            self.session = session
            self.photos = photos
            self.video = video
            self.preview = preview
            self.film = effect
            for name in [Notification.Name.AVCaptureSessionRuntimeError, .AVCaptureSessionWasInterrupted] {
                NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)), name: name, object: session)
            }
            session.startRunning()
            if !session.isRunning { reset(); preview(nil) }
        }
    }

    @objc private func interrupted(_ notification: Notification) {
        guard let old = notification.object as? AVCaptureSession else { return }
        let identifier = ObjectIdentifier(old)
        queue.async { [self] in
            guard session.map(ObjectIdentifier.init) == identifier else { return }
            preview?(nil)
            reset()
        }
    }

    func stop() { queue.async { [self] in reset() } }

    private func reset() {
        NotificationCenter.default.removeObserver(self)
        video?.setSampleBufferDelegate(nil, queue: nil)
        session?.stopRunning()
        session = nil
        video = nil
        photos = nil
        preview = nil
        pending?.reply(nil)
        pending = nil
    }

    func update(_ film: FruitFilm, orientation: AVCaptureVideoOrientation) {
        queue.async { [self] in
            self.film = film
            for output in [video as AVCaptureOutput?, photos] {
                if let link = output?.connection(with: .video), link.isVideoOrientationSupported,
                   link.videoOrientation != orientation { link.videoOrientation = orientation }
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard output === video, now - lastFrame >= 1.0 / 20, let preview,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              frameSlot.wait(timeout: .now()) == .success else { return }
        lastFrame = now
        autoreleasepool {
            let image = film.preview(CIImage(cvPixelBuffer: buffer))
            DispatchQueue.main.async { [frameSlot] in
                preview(image)
                frameSlot.signal()
            }
        }
    }

    func take() async -> CGImage? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard let photos, pending == nil, session?.isRunning == true,
                      photos.connection(with: .video)?.isActive == true else {
                    continuation.resume(returning: nil)
                    return
                }
                let settings = AVCapturePhotoSettings()
                pending = (settings.uniqueID, { continuation.resume(returning: $0) })
                photos.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { [self] in
            guard let shot = pending, shot.id == id else { return }
            pending = nil
            shot.reply(data.flatMap { FruitImageIO.read($0, limit: 2560) })
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        let id = settings.uniqueID
        queue.async { [self] in
            guard pending?.id == id else { return }
            pending?.reply(nil)
            pending = nil
        }
    }
}

@MainActor
private final class FruitPreview: ObservableObject {
    @Published var image: CGImage?
}

@MainActor
private final class FruitLens: ObservableObject {
    let feed = FruitPreview()
    private let capture = FruitCapture()
    private var still: CGImage?
    private var generation = UUID()
    private var savedToken = UUID()
    private var orientation: AVCaptureVideoOrientation = .portrait
    @Published private(set) var sampleIndex = 0
    @Published private(set) var imported = false
    @Published private(set) var live = false
    @Published private(set) var front = false
    @Published private(set) var ready = false
    @Published private(set) var opening = false
    @Published private(set) var saving = false
    @Published private(set) var saved = false
    @Published private(set) var film = FruitFilm.original
    @Published var zoom: CGFloat = 1
    @Published var issue: FruitCameraIssue?

    func appear() {
        orient()
        if !live && !opening && still == nil { sample() }
    }

    func close() {
        guard live || opening else { return }
        generation = UUID()
        capture.stop()
        live = false
        opening = false
        front = false
        ready = false
        feed.image = nil
        still = nil
        imported = false
    }

    func sample(next: Bool = false) {
        close()
        guard !FruitRoll.samples.isEmpty else { issue = .unavailable; return }
        if next { sampleIndex = (sampleIndex + 1) % FruitRoll.samples.count }
        let url = FruitRoll.samples[sampleIndex]
        let request = UUID()
        generation = request
        ready = false
        imported = false
        still = nil
        zoom = 1
        Task {
            let image = await Task.detached(priority: .userInitiated) { FruitImageIO.read(url, limit: 2560) }.value
            guard generation == request else { return }
            guard let image else { issue = .processing; return }
            still = image
            renderStill(image)
        }
    }

    func use(_ image: CGImage) {
        close()
        still = image
        imported = true
        zoom = 1
        renderStill(image)
    }

    func select(_ effect: FruitFilm) {
        film = effect
        if live { capture.update(effect, orientation: orientation) }
        else if let still { renderStill(still) }
    }

    private func renderStill(_ image: CGImage) {
        let request = UUID(), effect = film
        generation = request
        ready = false
        Task {
            let frame = await Task.detached(priority: .userInitiated) { effect.preview(CIImage(cgImage: image)) }.value
            guard generation == request else { return }
            guard let frame else { issue = .processing; return }
            feed.image = frame
            ready = true
        }
    }

    // This is called only by the explicit live-camera and flip buttons.
    func open(front: Bool) {
        guard !opening && !saving else { return }
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil,
              AVCaptureDevice.default(.builtInWideAngleCamera, for: .video,
                                      position: front ? .front : .back) != nil else { issue = .unavailable; return }
        let request = UUID()
        generation = request
        opening = true
        Task {
            var status = AVCaptureDevice.authorizationStatus(for: .video)
            if status == .notDetermined {
                status = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied
            }
            guard generation == request else { return }
            guard status == .authorized else {
                opening = false
                if live || !ready { sample() }
                issue = .denied
                return
            }
            live = true
            imported = false
            self.front = front
            zoom = 1
            still = nil
            feed.image = nil
            ready = false
            capture.start(front: front, orientation: orientation, effect: film) { [weak self] frame in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == request else { return }
                    guard let frame else {
                        self.sample()
                        self.issue = .unavailable
                        return
                    }
                    self.feed.image = frame
                    if self.opening {
                        self.opening = false
                        self.ready = true
                    }
                }
            }
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard let self, self.generation == request, self.opening else { return }
                self.sample()
                self.issue = .unavailable
            }
        }
    }

    func orient() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
        switch scene?.interfaceOrientation {
        case .landscapeRight: orientation = .landscapeRight
        case .landscapeLeft: orientation = .landscapeLeft
        case .portraitUpsideDown: orientation = .portraitUpsideDown
        default: orientation = .portrait
        }
        if live { capture.update(film, orientation: orientation) }
    }

    // A portrait-locked window may still be held sideways. Rotate the cropped
    // result, leaving the preview aligned with the interface while shooting.
    private var photoRotation: CGImagePropertyOrientation {
        guard live && orientation == .portrait else { return .up }
        switch UIDevice.current.orientation {
        case .landscapeLeft: return front ? .right : .left
        case .landscapeRight: return front ? .left : .right
        case .portraitUpsideDown: return .down
        default: return .up
        }
    }

    func shoot(aspect: CGFloat) {
        guard ready, !saving, !opening, aspect > 0 else { return }
        saving = true
        saved = false
        let token = UUID()
        savedToken = token
        let frame = still, device = live, rotation = photoRotation, effect = film, scale = zoom
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            let source = device ? await capture.take() : frame
            guard let source else { saving = false; issue = .processing; return }
            let result = await Task.detached(priority: .userInitiated) {
                effect.develop(source, zoom: scale, aspect: aspect, rotation: rotation)
            }.value
            guard let result else { saving = false; issue = .processing; return }
            do {
                try await FruitRoll.shared.save(result)
                showSaved(token)
            } catch { issue = .storage }
            saving = false
        }
    }

    private func showSaved(_ token: UUID) {
        saved = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            if self?.savedToken == token { self?.saved = false }
        }
    }
}

private struct FruitScreen: View {
    @ObservedObject var feed: FruitPreview
    let zoom: CGFloat

    var body: some View {
        GeometryReader { geo in
            if let image = feed.image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(zoom).clipped()
            }
        }
    }
}

private struct FruitBrackets: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in [rect.minX, rect.maxX] {
            for y in [rect.minY, rect.maxY] {
                path.move(to: CGPoint(x: x + (x == rect.minX ? 11 : -11), y: y))
                path.addLine(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x, y: y + (y == rect.minY ? 11 : -11)))
            }
        }
        return path
    }
}

struct FruitCamera: View {
    let en: Bool
    let gallery: () -> Void
    @StateObject private var lens = FruitLens()
    @ObservedObject private var roll = FruitRoll.shared
    @Environment(\.scenePhase) private var phase
    @AppStorage("iFruit.camera.grid") private var grid = false
    @GestureState private var magnification: CGFloat = 1
    @State private var aspect: CGFloat = 0.75
    private let accent = Color(red: 1, green: 0.83, blue: 0.27)

    private var zoom: CGFloat { min(5, max(1, lens.zoom * magnification)) }
    private var blocked: Bool { lens.saving || lens.opening }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let short = geo.size.height < 570
                VStack(spacing: 0) {
                    topBar.padding(.horizontal, short ? 12 : 18).frame(height: short ? 46 : 56)
                    finder
                    filters.frame(height: short ? 46 : 56)
                    controls(diameter: short ? 65 : 76).padding(.bottom, short ? 6 : 14)
                }
                .buttonStyle(.plain).foregroundColor(.white).tint(.white)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .background(Color.black.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            lens.appear()
        }
        .onDisappear {
            UIDevice.current.endGeneratingDeviceOrientationNotifications()
            lens.close()
        }
        .onChange(of: phase) { value in
            if value == .background { lens.close() }
            if value == .active { lens.appear() }
        }
        .alert(en ? "Camera" : "相机", isPresented: Binding(
            get: { lens.issue != nil }, set: { if !$0 { lens.issue = nil } }
        )) {
            Button(en ? "OK" : "好", role: .cancel) {}
        } message: { Text(lens.issue?.message(en) ?? "") }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                if lens.live { lens.sample() } else { lens.open(front: false) }
            } label: {
                Label(lens.live ? (en ? "Demo lens" : "模拟镜头") : (en ? "Use camera" : "使用相机"),
                      systemImage: lens.live ? "mountain.2.fill" : "camera.fill")
                    .frame(minHeight: 44).contentShape(Rectangle())
            }.accessibilityIdentifier(lens.live ? "demoLens" : "useCamera")
            Spacer(minLength: 0)
            FruitPhotoImport(en: en) { image in lens.use(image) } label: {
                Label(en ? "Import" : "导入", systemImage: "photo.badge.plus")
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            Button { grid.toggle() } label: {
                Image(systemName: "grid").font(.system(size: 19, weight: .medium))
                    .foregroundColor(grid ? accent : .white).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(en ? "Grid" : "取景网格")
            .accessibilityValue(grid ? (en ? "On" : "开") : (en ? "Off" : "关"))
            .accessibilityIdentifier("cameraGrid")
        }
        .font(.system(size: 15, weight: .semibold))
        .disabled(blocked)
    }

    private var sourceLabel: String {
        if lens.live { return lens.front ? (en ? "SELFIE" : "自拍") : (en ? "REAR CAMERA" : "后置镜头") }
        if lens.imported { return en ? "IMPORTED · PRESS SHUTTER TO SAVE" : "导入预览 · 按快门保存" }
        return (en ? "DEMO LENS  " : "模拟镜头  ") + "\(lens.sampleIndex + 1)/\(FruitRoll.samples.count)"
    }

    private var finder: some View {
        GeometryReader { geo in
            ZStack {
                FruitScreen(feed: lens.feed, zoom: zoom)
                if grid {
                    Path { path in
                        for fraction in [CGFloat(1) / 3, CGFloat(2) / 3] {
                            let x = geo.size.width * fraction, y = geo.size.height * fraction
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: geo.size.height))
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: geo.size.width, y: y))
                        }
                    }.stroke(.white.opacity(0.58), lineWidth: 0.75).shadow(radius: 1)
                }
                if lens.opening || !lens.ready {
                    ProgressView().tint(.white)
                } else {
                    FruitBrackets().stroke(.white.opacity(0.86), lineWidth: 1.5)
                        .frame(width: 88, height: 52).shadow(radius: 1)
                }
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Circle().fill(lens.live ? Color.green : accent).frame(width: 6, height: 6)
                        Text(sourceLabel).font(.system(size: 12, weight: .bold)).monospacedDigit()
                    }
                    .padding(.horizontal, 11).padding(.vertical, 7).background(.black.opacity(0.55), in: Capsule())
                    .accessibilityIdentifier("cameraSource")
                    Spacer(minLength: 0)
                    if lens.saved {
                        Label(en ? "Saved to My Photos" : "已存至我的照片", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8)
                            .background(.black.opacity(0.72), in: Capsule()).padding(.bottom, 12)
                            .accessibilityIdentifier("photoSaved")
                    }
                    zoomControls
                }.padding(.vertical, 12)
                if lens.saving { Color.white.opacity(0.28).allowsHitTesting(false) }
            }
            .frame(width: geo.size.width, height: geo.size.height).clipped().contentShape(Rectangle())
            .simultaneousGesture(MagnificationGesture()
                .updating($magnification) { value, state, _ in state = value }
                .onEnded { value in lens.zoom = max(1, min(5, lens.zoom * value)) })
            .onAppear { resize(geo.size) }
            .onChange(of: geo.size) { resize($0) }
        }
    }

    private func resize(_ size: CGSize) {
        if size.width > 0 && size.height > 0 { aspect = size.width / size.height }
        lens.orient()
    }

    private var zoomControls: some View {
        HStack(spacing: 2) {
            ForEach([1, 2, 3, 5], id: \.self) { level in
                let active = (level == 1 && zoom < 2) || (level == 2 && zoom >= 2 && zoom < 3)
                    || (level == 3 && zoom >= 3 && zoom < 5) || (level == 5 && zoom == 5)
                Button { lens.zoom = CGFloat(level) } label: {
                    Text(active ? String(format: "%.1f×", zoom) : "\(level)×")
                        .font(.system(size: 13, weight: .bold)).monospacedDigit()
                        .foregroundColor(active ? accent : .white)
                        .frame(width: 44, height: 44)
                        .background(active ? .white.opacity(0.19) : .clear, in: Circle())
                        .contentShape(Circle())
                }.accessibilityIdentifier("zoom\(level)")
            }
        }
        .padding(2).background(.black.opacity(0.55), in: Capsule())
        .disabled(blocked)
    }

    private var filters: some View {
        HStack(spacing: 2) {
            Button { lens.select(lens.film.cycle(-1)) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(en ? "Previous filter" : "上一个滤镜").accessibilityIdentifier("filterPrevious")
            Menu {
                ForEach(FruitFilm.allCases, id: \.rawValue) { effect in
                    Button { lens.select(effect) } label: {
                        if lens.film == effect { Label(effect.name(en), systemImage: "checkmark") }
                        else { Text(effect.name(en)) }
                    }.accessibilityIdentifier("film\(effect.rawValue)")
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "camera.filters").font(.headline)
                    if lens.film == .original {
                        Text(en ? "17 FILTERS  ·  Original" : "17 种滤镜  ·  原图")
                    } else {
                        Text("\(lens.film.name(en))  (\(lens.film.rawValue)/17)").monospacedDigit()
                    }
                }
                .foregroundColor(lens.film == .original ? .white : accent)
                .frame(minWidth: 145, idealWidth: 186, maxWidth: 206, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("filterMenu")
            Button { lens.select(lens.film.cycle(1)) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(en ? "Next filter" : "下一个滤镜").accessibilityIdentifier("filterNext")
        }.font(.system(size: 14, weight: .semibold)).disabled(blocked)
    }

    private func controls(diameter: CGFloat) -> some View {
        HStack(spacing: 0) {
            Button(action: gallery) {
                VStack(spacing: 4) {
                    ZStack {
                        if let url = roll.mine.first ?? FruitRoll.samples.first {
                            FruitThumbnail(url: url, pixels: 156)
                        } else { Image(systemName: "photo.on.rectangle") }
                    }
                    .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.8), lineWidth: 1) }
                    Text((en ? "Gallery " : "图库 ") + "(\(roll.mine.count))").monospacedDigit()
                }
                .frame(maxWidth: .infinity).contentShape(Rectangle())
            }.accessibilityIdentifier("openGallery").disabled(lens.saving)

            Button { lens.shoot(aspect: aspect) } label: {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 3)
                    Circle().fill(.white).padding(lens.saving ? 12 : 6)
                    if lens.saving { ProgressView().tint(.black) }
                }
                .frame(width: diameter, height: diameter).contentShape(Circle())
            }
            .disabled(!lens.ready || blocked)
            .accessibilityLabel(en ? "Take photo" : "拍照").accessibilityIdentifier("shutter")

            Button {
                if lens.live { lens.open(front: !lens.front) } else { lens.sample(next: !lens.imported) }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: lens.live ? "arrow.triangle.2.circlepath.camera.fill" : "rectangle.stack.fill")
                        .font(.system(size: 23, weight: .semibold)).frame(width: 44, height: 44)
                        .background(.white.opacity(0.14), in: Circle())
                    if lens.live {
                        Text(lens.front ? (en ? "Rear" : "切换后置") : (en ? "Selfie" : "切换前置"))
                    } else {
                        Text(lens.imported ? (en ? "Demo lens" : "模拟镜头") : (en ? "Next scene" : "切换场景"))
                    }
                }
                .frame(maxWidth: .infinity).contentShape(Rectangle())
            }.accessibilityIdentifier(lens.live ? "flipCamera" : "nextScene").disabled(blocked)
        }.font(.system(size: 12, weight: .semibold))
    }
}
