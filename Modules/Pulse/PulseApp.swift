import AVFoundation
import PhotosUI
import SwiftUI

public struct ScannerScreen: View {
    private let photo: URL?
    public init(photo: URL? = nil) { self.photo = photo }
    @StateObject private var journal = Journal()
    public var body: some View {
        Group {
            Finder(photo:photo).environmentObject(journal).preferredColorScheme(.dark).tint(.lime)
                .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
        }
    }
}

enum Sheet: String, Identifiable {
    case library, options
    var id: Self { self }
}

struct AlertInfo: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    var settings = false
}

@MainActor
final class Session: ObservableObject {
    let lens = Lens()
    @Published var origin: Origin = .demo
    @Published var mode = Domain.all
    @Published var sampleNumber = 0
    @Published var input: CGImage?
    @Published var result: Finding?
    @Published var notice: AlertInfo?
    @Published var page: Sheet?
    @Published var scanning = false
    @Published var loading = false
    @Published var live = false
    @Published var hint = Domain.all
    @Published var zoom: CGFloat = 1
    @Published var pan = CGSize.zero
    private var work: Task<Void, Never>?
    private var generation = 0
    private var foreground = true
    var sample: (String, String) { Catalog.samples[sampleNumber] }
    var isTall: Bool {
        if origin == .demo { return Catalog.byID[sample.1]?.subject == .place }
        if origin == .photo, let input { return input.height > input.width }
        return mode == .place
    }
    var focus: Domain {
        if origin == .demo { return Catalog.byID[sample.1]?.subject ?? .all }
        return origin == .camera ? hint : .all
    }
    var available: [Int] {
        Catalog.samples.indices.filter { mode == .all || Catalog.byID[Catalog.samples[$0].1]?.subject == mode }
    }
    func set(_ domain: Domain) {
        mode = domain
        if origin == .demo && !available.contains(sampleNumber) { sampleNumber = available.first ?? 0 }
    }
    func next(_ direction: Int) {
        let items = available
        guard let i = items.firstIndex(of: sampleNumber) else { return }
        sampleNumber = items[(items.count + i + direction) % items.count]
    }
    func showDemo() {
        stop()
        origin = .demo
        input = nil
        zoom = 1
        pan = .zero
        set(mode)
    }
    func selectPhoto(_ item: PhotosPickerItem) {
        loadPhoto {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw ScanIssue.unreadable }
            return data
        }
    }
    func loadPhoto(_ read: @escaping () async throws -> Data) {
        loading = true
        work?.cancel()
        work = Task {
            defer { loading = false }
            do {
                let data = try await read()
                let image = try await Task.detached(priority: .userInitiated) { try Pictures.load(data) }.value
                try Task.checkCancellation()
                stop()
                input = image
                zoom = 1
                pan = .zero
                origin = .photo
            } catch is CancellationError {} catch {
                notice = AlertInfo(title: "导入失败", detail: ScanIssue.unreadable.localizedDescription)
                refreshLens()
            }
        }
    }
    func openCamera() {
        #if targetEnvironment(simulator)
            notice = AlertInfo(title: "相机不可用", detail: "模拟器没有后置镜头。请在 iPhone 上实拍，或选择相册照片。")
        #else
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                input = nil
                origin = .camera
                zoom = 1
                pan = .zero
                refreshLens()
            case .notDetermined:
                Task {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    openCamera()
                }
            default:
                notice = AlertInfo(title: "需要相机权限", detail: "在系统设置里允许相机访问，即可实时取景。也可以继续使用相册和示例。", settings: true)
            }
        #endif
    }
    func stop() {
        generation += 1
        live = false
        hint = .all
        lens.stop()
    }
    func refreshLens() {
        guard origin == .camera, foreground, result == nil, page == nil else {
            stop()
            return
        }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            showDemo()
            return
        }
        generation += 1
        let token = generation
        lens.start { [weak self] value in
            guard let self, token == self.generation, self.origin == .camera else { return }
            switch value {
            case .started:
                self.live = true
                self.lens.zoom(self.zoom)
            case .unavailable:
                self.showDemo()
                self.notice = AlertInfo(title: "镜头暂不可用", detail: "请关闭其他正在使用相机的应用，再点「相机」重试。")
            case .probable(let category): if self.hint != category { self.hint = category }
            }
        }
    }
    func active(_ active: Bool) {
        foreground = active
        if !active && scanning {
            work?.cancel()
            scanning = false
        }
        refreshLens()
    }
    func setZoom(_ value: CGFloat) {
        zoom = value
        pan = .zero
        if origin == .camera { lens.zoom(value) }
    }

    // Keep the photo crop and the visible image on exactly the same transform.
    func photoSize(_ box: CGSize) -> CGSize {
        guard let input else { return .zero }
        let w = CGFloat(input.width)
        let h = CGFloat(input.height)
        let factor = min(box.width / w, box.height / h) * zoom
        return CGSize(width: w * factor, height: h * factor)
    }
    func offset(_ box: CGSize, _ delta: CGSize) -> CGSize {
        let display = photoSize(box)
        let x = max(0, (display.width - box.width) / 2)
        let y = max(0, (display.height - box.height) / 2)
        return CGSize(
            width: max(-x, min(x, pan.width + delta.width)), height: max(-y, min(y, pan.height + delta.height)))
    }
    private func capture(_ frame: Frame) async throws -> CGImage {
        switch origin {
        case .demo:
            guard let cg = Pictures.sample(sample.0)?.cgImage else { throw ScanIssue.unreadable }
            return frame.cropped(cg)
        case .camera: return frame.cropped(try await lens.currentImage())
        case .photo:
            guard let input else { throw ScanIssue.unreadable }
            let box = frame.rect.size
            let visible = photoSize(box)
            let scale = CGFloat(input.width) / visible.width
            let crop = CGRect(
                x: ((visible.width - box.width) / 2 - pan.width) * scale,
                y: ((visible.height - box.height) / 2 - pan.height) * scale,
                width: box.width * scale, height: box.height * scale)
            let bounds = CGRect(x: 0, y: 0, width: input.width, height: input.height)
            return input.cropping(to: crop.integral.intersection(bounds)) ?? input
        }
    }
    func scan(_ frame: Frame, journal: Journal, autoSave: Bool, tactile: Bool) {
        guard !scanning, !loading, foreground, page == nil, result == nil else { return }
        scanning = true
        if tactile { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        work = Task {
            do {
                let began = Date()
                let cg = try await capture(frame)
                let identified = try await Recognizer.shared.scan(
                    cg, origin: origin, mode: mode, sample: origin == .demo ? sample.1 : nil)
                let seconds = max(0, 0.66 - Date().timeIntervalSince(began))
                try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
                try Task.checkCancellation()
                var found = identified
                if autoSave {
                    if origin == .demo,
                        let old = journal.records.first(where: {
                            $0.origin == .demo && $0.key == identified.record.key
                        })
                    {
                        found.record.id = old.id
                        found.record.favorite = old.favorite
                    }
                    journal.store(found)
                }
                if tactile { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                stop()
                result = found
                scanning = false
            } catch is CancellationError {} catch {
                guard !Task.isCancelled else { return }
                scanning = false
                if tactile { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
                let message = (error as? ScanIssue)?.localizedDescription ?? "请保持画面清晰，再试一次。"
                notice = AlertInfo(title: "未完成识别", detail: message)
            }
        }
    }
}

struct Finder: View {
    @StateObject private var scene = Session()
    let photo: URL?
    @StateObject private var nearby = Nearby()
    @EnvironmentObject private var journal: Journal
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @AppStorage("autosave") private var autosave = true
    @AppStorage("tactile") private var tactile = true
    @AppStorage("preferCamera") private var preferCamera = false
    @AppStorage("nearby") private var nearbyEnabled = false
    @State private var picker: PhotosPickerItem?
    @State private var showingPicker = false
    @State private var pressing = false
    @State private var hasAppeared = false
    @GestureState private var drag: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            let bottom = proxy.safeAreaInsets.bottom
            let size = CGSize(width: proxy.size.width, height: proxy.size.height + top + bottom)
            let frame = Frame(size, tall: scene.isTall)
            let compact = size.height < 800
            ZStack {
                subject(frame)
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.72), location: 0),
                        .init(color: .black.opacity(0.06), location: 0.26), .init(color: .clear, location: 0.47),
                        .init(color: .black.opacity(0.08), location: 0.58),
                        .init(color: .night.opacity(0.84), location: 0.82), .init(color: .night, location: 1),
                    ], startPoint: .top, endPoint: .bottom
                )
                .allowsHitTesting(false)
                Crosshair(
                    scanning: scene.scanning || pressing, ready: scene.focus != .all || scene.origin == .photo
                )
                .frame(width: frame.rect.width, height: frame.rect.height).position(
                    x: frame.rect.midX, y: frame.rect.midY)
                targetLabel.position(x: size.width / 2, y: frame.rect.minY - (compact ? 20 : 26))
                controls.position(x: size.width / 2, y: frame.rect.maxY + (compact ? 27 : 38))
                    .disabled(scene.scanning || pressing || scene.loading)
                VStack(spacing: 0) {
                    header.padding(.top, top + 8).padding(.horizontal, 20).disabled(
                        scene.scanning || pressing || scene.loading)
                    if scene.live, let point = nearby.point, let place = Catalog.byID[point.key] {
                        Button {
                            scene.set(.place)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "location.fill").foregroundStyle(Color.aqua)
                                Text("附近有\(place.title) · \(point.distance)").lineLimit(1).minimumScaleFactor(0.74)
                                Image(systemName: "viewfinder")
                            }.font(.subheadline.weight(.semibold)).foregroundColor(.white).padding(.horizontal, 15)
                                .frame(height: 39)
                                .background(.black.opacity(0.64), in: Capsule())
                        }.padding(.top, 12).disabled(pressing || scene.scanning)
                    }
                    Spacer(minLength: 4)
                    tray(frame, compact: compact).padding(.bottom, max(14, bottom + 5))
                }
                if scene.loading {
                    ProgressView("正在读取照片").padding(24).background(
                        .ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }.frame(width: size.width, height: size.height).clipped().offset(y: -top)
        }
        .background(Color.night.ignoresSafeArea())
        .onAppear {
            scene.active(true)
            guard !hasAppeared else { return }
            hasAppeared = true
            if let photo {
                scene.loadPhoto { try await Task.detached(priority:.userInitiated) { try Data(contentsOf:photo) }.value }
            } else if preferCamera && AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
                scene.openCamera()
            }
        }
        .onDisappear { scene.active(false); nearby.update(false) }
        .onChange(of: phase) { state in scene.active(state == .active) }
        .onChange(of: scene.live && nearbyEnabled && phase == .active) { nearby.update($0) }
        .photosPicker(isPresented: $showingPicker, selection: $picker, matching: .images)
        .onChange(of: picker) { item in
            if let item {
                scene.selectPhoto(item)
                picker = nil
            }
        }
        .onChange(of: showingPicker) { shown in
            if shown { scene.stop() } else if !scene.loading { scene.refreshLens() }
        }
        .sheet(item: $scene.page, onDismiss: { scene.refreshLens() }) { sheet in
            switch sheet {
            case .library: Library()
            case .options: Options().environmentObject(nearby)
            }
        }
        .fullScreenCover(item: $scene.result, onDismiss: { scene.refreshLens() }) { found in
            Report(finding: found, archived: false)
        }
        .alert(item: $scene.notice) { notice in
            if notice.settings, let url = URL(string: UIApplication.openSettingsURLString) {
                return Alert(
                    title: Text(notice.title), message: Text(notice.detail),
                    primaryButton: .default(Text("去设置")) { openURL(url) }, secondaryButton: .cancel(Text("取消")))
            }
            return Alert(
                title: Text(notice.title), message: Text(notice.detail), dismissButton: .default(Text("知道了")))
        }
    }

    @ViewBuilder private func subject(_ frame: Frame) -> some View {
        let w = frame.size.width
        let h = frame.size.height
        switch scene.origin {
        case .demo:
            if let image = Pictures.sample(scene.sample.0) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: w, height: h).clipped()
                    .id(scene.sampleNumber).transition(.opacity)
                    .gesture(
                        DragGesture(minimumDistance: 30).onEnded { value in
                            guard !scene.scanning, !pressing, abs(value.translation.width) > 45 else { return }
                            withAnimation(.easeInOut(duration: 0.25)) {
                                scene.next(value.translation.width > 0 ? -1 : 1)
                            }
                        })
            }
        case .camera:
            CameraLayer(session: scene.lens.session).frame(width: w, height: h)
        case .photo:
            if let input = scene.input {
                let photo = Image(decorative: input, scale: 1).resizable()
                let box = frame.rect.size
                let display = scene.photoSize(box)
                let offset = scene.offset(box, drag)
                photo.scaledToFill().frame(width: w, height: h).clipped().blur(radius: 30).opacity(0.5)
                photo.frame(width: display.width, height: display.height).offset(offset)
                    .frame(width: box.width, height: box.height).background(.black.opacity(0.56))
                    .clipShape(RoundedRectangle(cornerRadius: 17)).contentShape(Rectangle())
                    .gesture(
                        DragGesture().updating($drag) { gesture, offset, _ in offset = gesture.translation }
                            .onEnded { scene.pan = scene.offset(box, $0.translation) }
                    )
                    .position(x: frame.rect.midX, y: frame.rect.midY)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Brand().shadow(radius: 3)
            Spacer()
            if scene.origin == .photo {
                RoundButton(symbol: "arrow.triangle.2.circlepath", label: "重新选图") { showingPicker = true }
                    .accessibilityIdentifier("replacePhoto")
            }
            Button {
                scene.stop()
                scene.page = .library
            } label: {
                Label("图鉴", systemImage: "square.stack.3d.up.fill").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white).padding(.horizontal, 15).frame(height: 44)
                    .background(.black.opacity(0.42), in: Capsule()).overlay(
                        Capsule().stroke(.white.opacity(0.16), lineWidth: 0.8))
            }.buttonStyle(Pressed()).accessibilityIdentifier("library")
            RoundButton(symbol: "slider.horizontal.3", label: "设置") {
                scene.stop()
                scene.page = .options
            }.accessibilityIdentifier("settings")
        }
    }

    private var status: String {
        if scene.scanning { return "正在识别" }
        if pressing { return "锁定目标" }
        if scene.origin == .camera && !scene.live { return "正在启动相机" }
        if scene.origin == .photo { return scene.zoom == 1 ? "已载入照片" : "拖动画面调整取景" }
        if scene.focus != .all { return scene.focus.rawValue + (scene.origin == .demo ? "已锁定" : "已发现") }
        switch scene.mode {
        case .all: return "对准载具或地标"
        default: return "对准" + scene.mode.rawValue
        }
    }
    private var targetLabel: some View {
        HStack(spacing: 7) {
            if scene.scanning || scene.loading {
                ProgressView().controlSize(.small).tint(.lime)
            } else {
                Image(systemName: scene.focus.symbol).foregroundStyle(Color.lime)
            }
            Text(status).tracking(0.5)
        }.font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 13).frame(height: 31).background(.black.opacity(0.66), in: Capsule())
    }
    @ViewBuilder private var controls: some View {
        if scene.origin == .demo {
            HStack(spacing: 4) {
                if scene.available.count > 1 { arrow(-1) }
                HStack(spacing: 8) {
                    Text("示例").font(.system(size: 13, weight: .medium))
                    if scene.available.count > 1 {
                        let i = scene.available.firstIndex(of: scene.sampleNumber) ?? 0
                        Text("\(i+1) / \(scene.available.count)").font(
                            .system(size: 13, weight: .bold, design: .rounded)
                        ).monospacedDigit()
                    }
                }.padding(.horizontal, scene.available.count > 1 ? 0 : 18)
                if scene.available.count > 1 { arrow(1) }
            }.foregroundStyle(.white).frame(height: 36).background(.black.opacity(0.56), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.8).allowsHitTesting(false))
        } else {
            HStack(spacing: 2) {
                ForEach([1, 2, 3], id: \.self) { scale in
                    Button {
                        scene.setZoom(CGFloat(scale))
                    } label: {
                        Text("\(scale)×").font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(scene.zoom == CGFloat(scale) ? .lime : .white).frame(
                                width: 44, height: 44)
                    }
                }
            }.frame(height: 39).padding(.horizontal, 3).background(.black.opacity(0.62), in: Capsule())
        }
    }
    private func arrow(_ delta: Int) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.22)) { scene.next(delta) }
        } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right").font(
                .system(size: 13, weight: .semibold)
            ).frame(width: 42, height: 44).contentShape(Rectangle())
        }.buttonStyle(Pressed()).accessibilityLabel(delta < 0 ? "上一张示例" : "下一张示例")
            .accessibilityIdentifier(delta < 0 ? "previous" : "next")
    }
    private func tray(_ frame: Frame, compact: Bool) -> some View {
        VStack(spacing: compact ? 9 : 19) {
            HStack(spacing: 3) {
                ForEach(Domain.allCases) { mode in
                    let selected = scene.mode == mode
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) { scene.set(mode) }
                    } label: {
                        Text(mode.rawValue).font(.system(size: 15, weight: selected ? .bold : .medium))
                            .foregroundStyle(selected ? Color.lime : Color.white.opacity(0.82))
                            .frame(width: 66, height: 35).background(
                                selected ? Color.lime.opacity(0.13) : .clear, in: Capsule()
                            ).contentShape(Capsule())
                    }.buttonStyle(Pressed()).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(4).background(.black.opacity(0.34), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.10), lineWidth: 0.8))
                .disabled(scene.scanning || pressing || scene.loading)
            HStack(alignment: .top) {
                sourceButton(
                    scene.origin == .photo ? "示例" : "相册",
                    scene.origin == .photo ? "rectangle.stack" : "photo.on.rectangle"
                ) {
                    if scene.origin == .photo { scene.showDemo() } else { showingPicker = true }
                }.accessibilityIdentifier("album")
                Spacer()
                VStack(spacing: compact ? 5 : 10) {
                    Shutter(busy: scene.scanning || scene.loading, compact: compact, pressing: $pressing) {
                        scene.scan(frame, journal: journal, autoSave: autosave, tactile: tactile)
                    }
                    Text(scene.scanning ? "分析中…" : pressing ? "保持不动" : "长按扫描")
                        .font(.system(size: 14, weight: .semibold)).tracking(1).foregroundStyle(.white)
                }
                Spacer()
                sourceButton(
                    scene.origin == .camera ? "示例" : "相机", scene.origin == .camera ? "rectangle.stack" : "camera"
                ) {
                    if scene.origin == .camera { scene.showDemo() } else { scene.openCamera() }
                }.accessibilityIdentifier("camera")
            }.padding(.horizontal, frame.size.width * 0.115)
        }
    }
    private func sourceButton(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium)).frame(width: 54, height: 54)
                    .background(.white.opacity(0.11), in: Circle()).overlay(
                        Circle().stroke(.white.opacity(0.14), lineWidth: 0.9))
                Text(name).font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.84))
            }.foregroundStyle(.white).padding(.top, 12)
        }.buttonStyle(Pressed()).disabled(scene.scanning || pressing || scene.loading)
    }
}
