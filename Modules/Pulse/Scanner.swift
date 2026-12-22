import AVFoundation
import CoreML
import ImageIO
import SwiftUI
import Vision

enum ScanIssue: LocalizedError {
    case blank, unreadable, model, noFrame
    case other(Domain)
    var errorDescription: String? {
        switch self {
        case .blank: return "没有找到清晰的载具或地标。让主体尽量占满取景框，再试一次。"
        case .unreadable: return "照片未能读取，请重新选择一张照片。"
        case .model: return "本机识别模型暂时不可用，请重新打开应用。"
        case .noFrame: return "镜头还没准备好。稍等片刻，或从相册选择一张照片。"
        case .other(let domain): return "画面更像是\(domain.rawValue)。请切换到自动模式，或重新对准目标。"
        }
    }
}

struct Frame: Equatable {
    let size: CGSize
    let rect: CGRect
    init(_ size: CGSize, tall: Bool) {
        self.size = size
        let w = size.width * 0.865
        let h = min(w * (tall ? 1.04 : 0.602), size.height * (tall ? 0.355 : 0.268))
        rect = CGRect(x: (size.width - w) / 2, y: size.height * 0.471 - h / 2, width: w, height: h)
    }
    // Match a portrait, aspect-fill camera preview to the actual sensor pixels.
    func cropped(_ cg: CGImage) -> CGImage {
        let width = CGFloat(cg.width)
        let height = CGFloat(cg.height)
        let ratio = max(size.width / width, size.height / height)
        let clip = CGRect(
            x: width / 2 + (rect.minX - size.width / 2) / ratio,
            y: height / 2 + (rect.minY - size.height / 2) / ratio,
            width: rect.width / ratio, height: rect.height / ratio)
        return cg.cropping(to: clip.integral) ?? cg
    }
}

enum Pictures {
    private static let demos = NSCache<NSString, UIImage>()
    static func sample(_ name: String) -> UIImage? {
        if let cached = demos.object(forKey: name as NSString) { return cached }
        guard let path = Bundle.main.path(forResource: name, ofType: "jpg"),
            let image = UIImage(contentsOfFile: path)
        else { return nil }
        demos.setObject(image, forKey: name as NSString)
        return image
    }

    static func load(_ data: Data) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
        else { throw ScanIssue.unreadable }
        return image
    }
    static func thumbnail(_ cg: CGImage) -> UIImage {
        let ratio = min(1, 940 / CGFloat(max(cg.width, cg.height)))
        let size = CGSize(width: max(1, CGFloat(cg.width) * ratio), height: max(1, CGFloat(cg.height) * ratio))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

actor Recognizer {
    static let shared = Recognizer()
    private var model: VNCoreMLModel?

    private func load() throws -> VNCoreMLModel {
        if let model { return model }
        guard let url = Bundle.main.url(forResource: "Street", withExtension: "mlmodelc") else {
            throw ScanIssue.model
        }
        let settings = MLModelConfiguration()
        #if targetEnvironment(simulator)
            settings.computeUnits = .cpuOnly
        #else
            settings.computeUnits = .all
        #endif
        let raw = try MLModel(contentsOf: url, configuration: settings)
        let metadata = raw.modelDescription.metadata[.creatorDefinedKey] as? [String: String]
        guard metadata?["labels"] == Catalog.labels.map(\.id).joined(separator: ",") else { throw ScanIssue.model }
        let compiled = try VNCoreMLModel(for: raw)
        model = compiled
        return compiled
    }

    func scan(_ photo: CGImage, origin: Origin, mode: Domain, sample: String?) throws -> Finding {
        try Task.checkCancellation()
        let selection: [String]
        if origin == .demo, let sample, let target = Catalog.byID[sample] {
            guard mode == .all || mode == target.subject else { throw ScanIssue.other(target.subject) }
            selection = [sample]
        } else {
            let req = VNCoreMLRequest(model: try load())
            req.imageCropAndScaleOption = .scaleFill
            try VNImageRequestHandler(cgImage: photo, options: [:]).perform([req])
            try Task.checkCancellation()
            guard let result = req.results?.first as? VNCoreMLFeatureValueObservation,
                let a = result.featureValue.multiArrayValue, a.count == Catalog.labels.count
            else { throw ScanIssue.model }
            selection = try rank((0..<a.count).map { a[$0].doubleValue }, mode: mode)
        }
        guard let key = selection.first else { throw ScanIssue.blank }
        return Finding(
            record: Record(key: key, origin: origin, candidates: selection), photo: Pictures.thumbnail(photo))
    }

    // Scores are cosine similarities, not calibrated probabilities. Reject negative
    // examples and ambiguous scenes. Prefer a general category to a weak specific hit.
    func rank(_ scores: [Double], mode: Domain) throws -> [String] {
        let ranked = zip(Catalog.labels, scores).filter { $0.1.isFinite }.sorted { $0.1 > $1.1 }
        guard let (top, high) = ranked.first, !top.isNegative, high >= 0.202 else { throw ScanIssue.blank }
        let negative = ranked.first(where: { $0.0.isNegative })?.1 ?? 0
        guard high - negative > 0.012 else { throw ScanIssue.blank }
        if mode != .all && mode != top.subject { throw ScanIssue.other(top.subject) }
        let same = ranked.filter { !$0.0.isNegative && $0.0.subject == top.subject }
        let specific = same.filter { !$0.0.isGeneric }
        let generic = same.first { $0.0.isGeneric }
        var chosen = top
        if let first = specific.first, first.1 >= 0.252, high - first.1 < 0.012,
            first.1 - (specific.dropFirst().first?.1 ?? 0) > 0.009
        {
            chosen = first.0
        } else if !top.isGeneric {
            if let (category, score) = generic, high - score <= 0.044 && score >= 0.19 {
                chosen = category
            } else if high < 0.24 {
                throw ScanIssue.blank
            }
        }
        let others = same.filter { $0.0.id != chosen.id && $0.1 > max(0.193, high - 0.065) }
        return [chosen.id] + others.prefix(3).map { $0.0.id }
    }
}

enum CameraEvent {
    case started, unavailable
    case probable(Domain)
}

// Only the video queue reads or changes the active capture device and cached buffer.
final class Lens: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "app.pulse.street.video", qos: .userInitiated)
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private var device: AVCaptureDevice?
    private var buffer: CVPixelBuffer?
    private var lastObservation: Double = 0
    private var callback: ((CameraEvent) -> Void)?

    func start(_ event: @escaping (CameraEvent) -> Void) {
        queue.async { [self] in
            callback = { state in DispatchQueue.main.async { event(state) } }
            guard device != nil || configure() else {
                callback?(.unavailable)
                return
            }
            if !session.isRunning { session.startRunning() }
            callback?(session.isRunning ? .started : .unavailable)
        }
    }
    private func configure() -> Bool {
        guard let lens = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: lens)
        else { return false }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input)
            return false
        }
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        output.connection(with: .video)?.videoOrientation = .portrait
        device = lens
        return true
    }
    func stop() {
        queue.async { [self] in
            callback = nil
            if session.isRunning { session.stopRunning() }
            buffer = nil
        }
    }
    func zoom(_ factor: CGFloat) {
        queue.async { [self] in
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            defer { device.unlockForConfiguration() }
            device.videoZoomFactor = max(
                device.minAvailableVideoZoomFactor, min(device.maxAvailableVideoZoomFactor, factor))
        }
    }
    func currentImage() async throws -> CGImage {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                guard session.isRunning, let buffer,
                    let image = ci.createCGImage(
                        CIImage(cvPixelBuffer: buffer), from: CIImage(cvPixelBuffer: buffer).extent)
                else {
                    continuation.resume(throwing: ScanIssue.noFrame)
                    return
                }
                continuation.resume(returning: image)
            }
        }
    }
    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        guard let pixel = CMSampleBufferGetImageBuffer(sampleBuffer), callback != nil else { return }
        buffer = pixel
        let time = CACurrentMediaTime()
        guard time - lastObservation > 1.05 else { return }
        lastObservation = time
        let classify = VNClassifyImageRequest()
        classify.regionOfInterest = CGRect(x: 0.07, y: 0.34, width: 0.86, height: 0.38)
        try? VNImageRequestHandler(cvPixelBuffer: pixel, options: [:]).perform([classify])
        let car = Set([
            "car", "vehicle", "automobile", "truck", "sports_car", "bus", "bicycle", "motorcycle", "boat", "train",
            "airplane",
        ])
        let place = Set([
            "building", "bridge", "architecture", "tower", "landmark", "statue", "sculpture", "monument",
            "skyscraper", "city", "beach", "mountain",
        ])
        for result in (classify.results ?? []).prefix(8) where result.confidence > 0.32 {
            if car.contains(result.identifier.lowercased()) {
                callback?(.probable(.vehicle))
                return
            }
            if place.contains(result.identifier.lowercased()) {
                callback?(.probable(.place))
                return
            }
        }
        callback?(.probable(.all))
    }
}

struct CameraLayer: UIViewRepresentable {
    let session: AVCaptureSession
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.preview.videoGravity = .resizeAspectFill
        view.preview.session = session
        view.preview.connection?.videoOrientation = .portrait
        return view
    }
    func updateUIView(_ uiView: Surface, context: Context) {}
}
