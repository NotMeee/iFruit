import ImageIO
import SwiftUI

// Compact, softly squared symbols with the same optical weight in both states.
struct Glyph: View {
    enum Mark { case house, eye, heart, bubble, pin }
    let mark: Mark
    var solid: Bool
    let size: CGFloat
    init(_ mark: Mark, solid: Bool = false, size: CGFloat = 24) {
        self.mark = mark
        self.solid = solid
        self.size = size
    }
    var path: Path {
        var p = Path()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: pt(x, y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: pt(x, y)) }
        func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            p.addCurve(to: pt(x, y), control1: pt(x1, y1), control2: pt(x2, y2))
        }
        switch mark {
        case .house:
            move(1.8, 10.7)
            curve(2, 8.1, 8.3, 1.8, 12, 1.8)
            curve(15.7, 1.8, 22, 8.1, 22.2, 10.7)
            line(21, 19.3)
            curve(20.6, 23.3, 15.5, 22.9, 15.2, 20.4)
            curve(15, 16.5, 9, 16.5, 8.8, 20.4)
            curve(8.5, 22.9, 3.4, 23.3, 3, 19.3)
            line(1.8, 10.7)
        case .eye:
            move(1.3, 12)
            curve(1.3, 9.1, 7.5, 3.1, 12, 3.1)
            curve(16.5, 3.1, 22.7, 9.1, 22.7, 12)
            curve(22.7, 14.9, 16.5, 20.9, 12, 20.9)
            curve(7.5, 20.9, 1.3, 14.9, 1.3, 12)
            p.addEllipse(in: CGRect(x: 8.8, y: 8.8, width: 6.4, height: 6.4))
            if solid { p.addEllipse(in: CGRect(x: 10.65, y: 10.65, width: 2.7, height: 2.7)) }
        case .heart:
            move(12, 21.5)
            line(3.1, 12.2)
            curve(-2.8, 5.5, 6.1, -1.7, 11, 4.2)
            line(12, 5.4)
            line(13, 4.2)
            curve(17.9, -1.7, 26.8, 5.5, 20.9, 12.2)
            line(12, 21.5)
        case .bubble:
            move(1.5, 20.6)
            curve(4, 18.1, 4.1, 15.6, 4.1, 11)
            curve(4.1, 5.2, 7.1, 3.2, 11.8, 3.2)
            line(15.8, 3.2)
            curve(20.2, 3.2, 22, 6, 22, 10.5)
            line(22, 14.3)
            curve(22, 18.2, 19.3, 20.6, 15.1, 20.6)
            line(1.5, 20.6)
        case .pin:
            move(12, 22.2)
            curve(10.8, 20.4, 4.1, 13.5, 4.1, 9.5)
            curve(4.1, -1.1, 19.9, -1.1, 19.9, 9.5)
            curve(19.9, 13.5, 13.2, 20.4, 12, 22.2)
            p.addEllipse(in: CGRect(x: 9.25, y: 6.8, width: 5.5, height: 5.5))
        }
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: size / 24, y: size / 24))
    }
    var body: some View {
        Group {
            if solid {
                path.fill(style: FillStyle(eoFill: true))
            } else {
                path.stroke(style: StrokeStyle(lineWidth: size * 0.081, lineCap: .round, lineJoin: .round))
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

enum Images {
    static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 30_000_000
        return c
    }()
    static func read(_ url: URL, pixels: Int) -> UIImage? {
        let key = "\(url.path)#\(pixels)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = thumbnail(source, pixels)
        else { return nil }
        cache.setObject(image, forKey: key, cost: Int(image.size.width * image.size.height) * 4)
        return image
    }
    static func thumbnail(_ source: CGImageSource, _ pixels: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: image)
    }
}

extension Timeline {
    func imageURL(_ post: Post) -> URL {
        (post.mine ? archive.directory : Bundle.main.bundleURL).appendingPathComponent(post.picture)
    }
}

struct Photo: View {
    @EnvironmentObject private var store: Timeline
    var post: Post
    var maxPixels: Int = 1200
    @State private var pixels: UIImage?
    @State private var failed = false
    var body: some View {
        Color.mist.aspectRatio(1, contentMode: .fit).overlay {
            if let pixels {
                Image(uiImage: pixels).resizable().scaledToFill()
            } else if failed {
                Image(systemName: "photo").foregroundStyle(.secondary).font(.title)
            }
        }.clipped().task(id: post.id) {
            let url = store.imageURL(post)
            let limit = maxPixels
            let loaded = await Task.detached(priority: .userInitiated) { Images.read(url, pixels: limit) }.value
            if !Task.isCancelled {
                pixels = loaded
                failed = loaded == nil
            }
        }
    }
}

struct Avatar: View {
    let author: Author
    var size: CGFloat = 30
    var body: some View {
        Group {
            if !author.avatar.isEmpty,
                let image = Images.read(Bundle.main.bundleURL.appendingPathComponent(author.avatar), pixels: 220)
            {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Circle().fill(LinearGradient.sunset).overlay {
                    Text(author.handle.prefix(1).uppercased()).font(.system(size: size * 0.56, weight: .heavy))
                        .foregroundStyle(.white)
                }
            }
        }.frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true)
    }
}

struct AuthorLabel: View {
    let author: Author
    var body: some View {
        HStack(spacing: 7) {
            Text("@" + author.handle).lineLimit(1).minimumScaleFactor(0.68).font(
                .system(size: 19.5, weight: .semibold))
            if author.verified {
                Image(systemName: "checkmark.seal").font(.system(size: 19)).accessibilityHidden(true)
            }
        }
    }
}

struct PlayMark: View {
    var dim: CGFloat = 70
    var body: some View {
        Circle().fill(.black.opacity(0.64)).frame(width: dim, height: dim)
            .overlay(Circle().strokeBorder(Color.sun, lineWidth: dim * 0.045))
            .overlay(
                Image(systemName: "play.fill").font(.system(size: dim * 0.27)).offset(x: dim * 0.02)
                    .foregroundStyle(.white)
            )
            .accessibilityHidden(true)
    }
}

struct GoldAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 48).background(
                Color.sun, in: RoundedRectangle(cornerRadius: 12)
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct BlankPage: View {
    let image: String
    let title: String
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: image).font(.system(size: 50, weight: .light)).foregroundStyle(LinearGradient.sunset)
            Text(title).multilineTextAlignment(.center).font(.system(size: 18, weight: .medium))
        }.padding(30)
    }
}
