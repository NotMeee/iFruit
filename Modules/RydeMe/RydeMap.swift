import SwiftUI

struct RydeMap: View {
    let origin: Int
    let destination: Int
    let progress: Double?
    let english: Bool
    var onPick: ((Int) -> Void)? = nil

    var body: some View {
        let start = RideAtlas.station(origin)
        let end = RideAtlas.station(destination)
        let names = english ? RideAtlas.english : RideAtlas.chinese
        let fraction = progress.map { $0.isFinite ? min(1, max(0, $0)) : 0 }
        GeometryReader { proxy in
            ZStack {
                BayLayer(start: start, end: end, english: english, picking: onPick != nil, driving: fraction != nil).equatable()
                DriveLayer(start: start, end: end, driving: fraction != nil, fraction: fraction ?? 0)
                if let onPick {
                    Color.clear.contentShape(Rectangle()).onTapGesture { point in
                        onPick(RideAtlas.nearest(to: point, in: proxy.size))
                    }
                }
            }
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: english ? "\(names[start]) to \(names[end])" : "从\(names[start])到\(names[end])"))
        .accessibilityValue(Text(verbatim: fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? ""))
        .accessibilityActions {
            if let onPick {
                ForEach(names.indices, id: \.self) { index in
                    Button(names[index]) { onPick(index) }
                }
            }
        }
    }
}

private typealias XY = (CGFloat, CGFloat)

private func point(_ xy: XY) -> CGPoint { CGPoint(x: xy.0, y: xy.1) }

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }

    func toward(_ other: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: x + (other.x - x) * t, y: y + (other.y - y) * t)
    }
}

// Each bend is sampled once, so routing, mileage, vehicle headings and paint share the same geometry.
private struct Road {
    enum Kind { case avenue, expressway, bridge }
    let a: Int
    let b: Int
    let kind: Kind
    let points: [CGPoint]
    let length: CGFloat

    init(_ a: Int, _ b: Int, _ bends: [XY] = [], _ kind: Kind = .avenue) {
        self.a = a
        self.b = b
        self.kind = kind
        let nodes = [RideAtlas.nodes[a]] + bends.map(point) + [RideAtlas.nodes[b]]
        var samples = [nodes[0]]
        for i in nodes.indices.dropFirst().dropLast() {
            let corner = nodes[i]
            func tangent(_ next: CGPoint) -> CGPoint {
                corner.toward(next, min(0.5, 10 / max(0.01, corner.distance(to: next))))
            }
            let entry = tangent(nodes[i - 1])
            let exit = tangent(nodes[i + 1])
            samples.append(entry)
            for step in 1...8 {
                let t = CGFloat(step) / 8
                samples.append(entry.toward(corner, t).toward(corner.toward(exit, t), t))
            }
        }
        samples.append(nodes[bends.count + 1])
        points = samples
        length = zip(samples, samples.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }
}

enum RideAtlas {
    fileprivate static let english = [
        "Ocean Beach", "Key Lento", "Downtown", "Starfish Island", "Little Cuba", "VCIA", "Washington Beach",
        "Port Gellhorn", "Grassrivers", "Mount Kalaga", "Catalan Key", "Rockridge", "Bayside", "Stockyard",
    ]
    fileprivate static let chinese = [
        "大洋滩", "伦托岛", "市中心", "海星岛", "小古巴", "国际机场", "华盛顿海滩", "盖尔霍恩港", "格拉斯河",
        "卡拉加山", "水族馆", "罗克里奇", "港湾区", "赛马场",
    ]

    // Stops 0...13, followed by intersections. Coordinates use the same scale on both axes.
    fileprivate static let nodes: [CGPoint] = [
        (315, 178), (105, 254), (178, 131), (243, 136), (122, 164), (69, 185), (331, 101),
        (81, 54), (48, 126), (212, 44), (228, 215), (266, 65), (187, 87), (130, 88),
        (306, 150), (163, 170), (157, 199), (100, 172), (108, 127), (152, 52), (335, 76), (89, 87),
    ].map(point)

    fileprivate static let roads: [Road] = [
        Road(0, 14, [(319, 151)]), Road(14, 3, [(286, 149), (258, 136)], .bridge),
        Road(3, 2, [(225, 136), (204, 129), (181, 128)], .bridge), Road(2, 15, [(175, 134), (175, 148), (163, 161)], .expressway),
        Road(15, 16, [(163, 185)], .expressway),
        Road(16, 1, [(151, 211), (136, 222), (131, 237), (123, 245)], .bridge),
        Road(16, 10, [(185, 190), (201, 191), (218, 214)], .bridge),
        Road(14, 6, [(312, 121), (327, 116)]), Road(6, 20),
        Road(20, 11, [(312, 73), (292, 64)], .bridge), Road(11, 12, [(244, 68), (213, 86)], .bridge),
        Road(12, 2, [(189, 111), (177, 116)], .expressway), Road(12, 9, [(181, 65), (182, 51)]),
        Road(9, 19, [(216, 31), (201, 20), (167, 29)]), Road(19, 12, [(173, 46), (181, 65)]),
        Road(19, 13, [(144, 77)]), Road(19, 7, [(136, 35), (104, 34), (94, 51)], .expressway),
        Road(7, 21, [(84, 75)]), Road(21, 13, [(107, 91)]), Road(21, 8, [(65, 81), (46, 102)]),
        Road(8, 18, [(62, 134), (83, 128)]), Road(21, 18, [(104, 111)]),
        Road(18, 13, [(122, 114)]), Road(18, 2, [(132, 124), (146, 127)]),
        Road(13, 12, [(156, 83), (174, 89)]), Road(18, 17, [(110, 145)], .expressway),
        Road(17, 5, [(92, 179), (83, 182)]), Road(17, 4), Road(4, 15, [(142, 172)]),
        Road(17, 16, [(117, 190), (142, 201)], .expressway), Road(4, 18, [(128, 147), (124, 134)]),
    ]

    fileprivate static func station(_ id: Int) -> Int { english.indices.contains(id) ? id : 0 }

    fileprivate static func transform(_ size: CGSize) -> CGAffineTransform {
        let s = min(size.width / 370, size.height / 278)
        return CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: size.width / 2 - 200 * s, ty: size.height / 2 - 150 * s)
    }

    fileprivate static func nearest(to tap: CGPoint, in size: CGSize) -> Int {
        let projection = transform(size)
        return english.indices.min {
            nodes[$0].applying(projection).distance(to: tap) < nodes[$1].applying(projection).distance(to: tap)
        } ?? 0
    }

    fileprivate struct Trip {
        let points: [CGPoint]
        let length: CGFloat

        func traveled(_ fraction: Double) -> (path: Path, position: CGPoint, heading: Double) {
            var remaining = length * CGFloat(fraction)
            var path = Path()
            path.move(to: points[0])
            for i in points.indices.dropFirst() {
                let a = points[i - 1], b = points[i]
                let step = a.distance(to: b)
                guard step > 0 else { continue }
                if remaining <= step || i == points.count - 1 {
                    let position = a.toward(b, min(1, remaining / step))
                    path.addLine(to: position)
                    return (path, position, atan2(b.y - a.y, b.x - a.x))
                }
                path.addLine(to: b)
                remaining -= step
            }
            return (path, points[0], -.pi / 2)
        }
    }

    // Precompute shortest paths through the small undirected road network once.
    fileprivate static let trips: [[Trip]] = {
        let count = nodes.count
        var costs = Array(repeating: Array(repeating: CGFloat.infinity, count: count), count: count)
        var next = Array(repeating: Array(repeating: 0, count: count), count: count)
        for i in nodes.indices { costs[i][i] = 0 }
        for road in roads {
            costs[road.a][road.b] = road.length
            costs[road.b][road.a] = road.length
            next[road.a][road.b] = road.b
            next[road.b][road.a] = road.a
        }
        for k in nodes.indices {
            for i in nodes.indices {
                for j in nodes.indices where costs[i][k] + costs[k][j] < costs[i][j] {
                    costs[i][j] = costs[i][k] + costs[k][j]
                    next[i][j] = next[i][k]
                }
            }
        }
        return english.indices.map { start in
            english.indices.map { end in
                var current = start
                var points = [nodes[start]]
                while current != end {
                    let target = next[current][end]
                    guard let road = roads.first(where: {
                        ($0.a == current && $0.b == target) || ($0.b == current && $0.a == target)
                    }) else { preconditionFailure("Disconnected stops") }
                    let samples = current == road.a ? road.points : Array(road.points.reversed())
                    points.append(contentsOf: samples.dropFirst())
                    current = target
                }
                return Trip(points: points, length: costs[start][end])
            }
        }
    }()

    static func meters(_ from: Int, _ to: Int) -> Int {
        Int((trips[station(from)][station(to)].length * 25).rounded())
    }
}

private func ink(_ hex: Int) -> Color {
    Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}

private let rose = ink(0xFF589A)
private let mint = ink(0x69ECCD)
private let night = ink(0x0D0D24)

private func curve(_ vertices: [XY], _ radius: CGFloat = 4) -> Path {
    let points = vertices.map(point)
    var path = Path()
    path.move(to: points[0])
    for i in points.indices.dropFirst().dropLast() {
        let c = points[i]
        func toward(_ p: CGPoint) -> CGPoint { c.toward(p, min(0.5, radius / max(0.01, c.distance(to: p)))) }
        path.addLine(to: toward(points[i - 1]))
        path.addQuadCurve(to: toward(points[i + 1]), control: c)
    }
    path.addLine(to: points[points.count - 1])
    return path
}

private func parcel(_ vertices: [XY], _ radius: CGFloat = 4) -> Path {
    var path = curve(vertices + [vertices[0]], radius)
    path.closeSubpath()
    return path
}

private extension GraphicsContext {
    func paint(_ path: Path, _ tint: Color) { fill(path, with: .color(tint)) }

    func trace(_ path: Path, _ tint: Color, _ width: CGFloat, dash: [CGFloat] = []) {
        stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }

    func disc(_ p: CGPoint, _ radius: CGFloat, _ tint: Color) {
        paint(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: 2 * radius, height: 2 * radius)), tint)
    }

    func title(_ text: String, at position: CGPoint, size: CGFloat, color: Color, spacing: CGFloat = 0, angle: Double = 0) {
        var layer = self
        layer.translateBy(x: position.x, y: position.y)
        layer.rotate(by: .degrees(angle))
        let type = Text(verbatim: text).font(.system(size: size, weight: size > 11 ? .bold : .semibold, design: .rounded)).tracking(spacing)
        let outline = resolve(type.foregroundColor(night.opacity(0.8)))
        for offset: XY in [(-1, 0), (1, 0), (0, -1), (0, 1)] { layer.draw(outline, at: point(offset)) }
        layer.draw(type.foregroundColor(color), at: .zero)
    }
}

private struct BayLayer: View, Equatable {
    let start: Int
    let end: Int
    let english: Bool
    let picking: Bool
    let driving: Bool

    var body: some View {
        Canvas(opaque: true) { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [ink(0x153B57), ink(0x102A4A), ink(0x0C1939)]),
                startPoint: .zero, endPoint: point((size.width, size.height))))
            context.concatenate(RideAtlas.transform(size))
            geography(context)
            streets(context)
            guidance(context, size)
        }
    }

    private static let mainland: [XY] = [
        (-65, -45), (305, -45), (275, -2), (250, 9), (245, 23), (228, 36), (230, 46), (222, 51),
        (208, 50), (200, 62), (204, 78), (214, 82), (211, 94), (197, 97), (203, 111), (194, 115),
        (198, 138), (184, 140), (181, 152), (186, 158), (181, 168), (171, 170), (174, 185),
        (177, 197), (166, 211), (149, 215), (132, 211), (121, 218), (109, 206), (102, 203),
        (78, 214), (68, 211), (50, 220), (34, 213), (25, 229), (2, 227), (-12, 242), (-65, 256),
    ]
    private static let beach: [XY] = [
        (404, -45), (384, 11), (363, 67), (354, 126), (341, 175), (329, 198), (316, 210),
        (294, 206), (288, 197), (296, 184), (290, 174), (296, 160), (291, 152), (296, 142),
        (293, 133), (299, 117), (312, 113), (311, 94), (316, 84), (312, 65), (328, 50),
        (320, 43), (332, 25), (347, 25), (353, 8), (343, 5), (363, -45),
    ]
    private static let keys: [[XY]] = [
        [(216, 130), (225, 119), (241, 121), (254, 115), (269, 121), (271, 130), (266, 135), (273, 148), (254, 154), (244, 148), (224, 148)],
        [(241, 61), (247, 42), (272, 29), (282, 34), (277, 48), (290, 54), (287, 77), (268, 86), (252, 78)],
        [(211, 207), (218, 197), (228, 198), (248, 218), (264, 219), (272, 233), (259, 243), (247, 234), (220, 228)],
        [(86, 267), (93, 249), (102, 246), (108, 238), (119, 239), (130, 231), (138, 239), (134, 253), (113, 263), (97, 268)],
        [(10, 309), (34, 274), (59, 272), (69, 266), (79, 272), (64, 288), (39, 292), (21, 311)],
        [(202, 158), (211, 155), (240, 165), (241, 176), (223, 173), (205, 170)],
        [(218, 98), (244, 85), (249, 93), (237, 106), (224, 108)],
        [(273, 110), (290, 85), (301, 89), (286, 113)],
        [(258, 192), (267, 173), (280, 164), (279, 182), (264, 198)],
        [(192, 245), (204, 234), (209, 242), (207, 258), (196, 266), (189, 263)],
        [(145, 274), (151, 258), (169, 246), (173, 253), (162, 268)],
        [(69, 232), (83, 222), (100, 222), (90, 230)],
    ]

    // Draw a local street grid and varied lots, clipped independently for each district.
    private func blocks(_ context: GraphicsContext, _ area: Path, angle: Double, width: CGFloat, height: CGFloat) {
        var g = context
        g.clip(to: area)
        let bounds = area.boundingRect
        g.translateBy(x: bounds.midX, y: bounds.midY)
        g.rotate(by: .degrees(angle))
        let b = bounds.offsetBy(dx: -bounds.midX, dy: -bounds.midY).applying(CGAffineTransform(rotationAngle: -angle * .pi / 180))
        var streets = Path(), avenues = Path(), roofs = Path(), parks = Path(), lights = Path()
        let cols = Int(floor(b.minX / width))...Int(ceil(b.maxX / width))
        let rows = Int(floor(b.minY / height))...Int(ceil(b.maxY / height))
        for col in cols {
            let x = CGFloat(col) * width
            let street = [point((x, b.minY)), point((x, b.maxY))]
            if col.isMultiple(of: 4) { avenues.addLines(street) } else { streets.addLines(street) }
            for row in rows {
                let y = CGFloat(row) * height
                let hash = abs(col * 31 + row * 11 + col * row * 7)
                if hash % 17 == 2 {
                    parks.addRect(CGRect(x: x + 1, y: y + 1, width: width - 2, height: height - 2))
                } else {
                    let split = width * CGFloat(hash % 4 + 3) / 10
                    roofs.addRect(CGRect(x: x + 1.5, y: y + 1.5, width: split - 1.5, height: height - 3))
                    roofs.addRect(CGRect(x: x + split + 1, y: y + 1.5, width: width - split - 2.5, height: height - CGFloat(3 + hash % 4)))
                    if hash % 6 == 1 { lights.addRect(CGRect(x: x + 2, y: y + 2, width: 1.6, height: 0.9)) }
                }
            }
        }
        for row in rows {
            let y = CGFloat(row) * height
            let street = [point((b.minX, y)), point((b.maxX, y))]
            if row.isMultiple(of: 4) { avenues.addLines(street) } else { streets.addLines(street) }
        }
        g.paint(roofs, ink(0x403C62))
        g.paint(parks, ink(0x21505B))
        g.paint(lights, ink(0xB08496))
        g.trace(streets, ink(0x544F76), 0.86)
        g.trace(avenues, ink(0x696587), 1.35)
    }

    private func geography(_ g: GraphicsContext) {
        let coast = parcel(Self.mainland, 5)
        let barrier = parcel(Self.beach, 7)
        let keys = Self.keys.map { parcel($0, 5) }
        let land = [coast, barrier] + keys
        for (width, alpha) in [(23.0, 0.09), (10.0, 0.14), (3.8, 0.28)] {
            for shore in land { g.trace(shore, ink(0x3187A3).opacity(alpha), width) }
        }
        for shore in land { g.paint(shore, ink(0x2C2A4A)) }
        var city = g
        city.clip(to: coast)
        blocks(city, parcel([(-40, 67), (72, 45), (199, 52), (225, 140), (-40, 158)]), angle: -7, width: 15, height: 10)
        blocks(city, parcel([(1, 142), (137, 125), (201, 131), (213, 222), (1, 242)]), angle: 15, width: 14, height: 9)
        blocks(city, parcel([(126, 104), (213, 98), (205, 156), (151, 159)]), angle: 3, width: 11, height: 8)
        blocks(g, barrier, angle: 14, width: 11, height: 9)
        for i in keys.indices where i < 8 {
            blocks(g, keys[i], angle: [7, -25, 32, -28, -18, 15, -30, 31][i], width: 11, height: 8)
        }
        // Foothills and tidal wetlands interrupt the city grid along its western edge.
        let hills = parcel([(-65, -48), (300, -48), (244, 38), (187, 58), (146, 44), (115, 53), (74, 61), (43, 96), (36, 153), (-65, 171)], 13)
        city.paint(hills, ink(0x1B3A48))
        var park = city
        park.clip(to: hills)
        for n in 0..<10 {
            let y = CGFloat(n) * 5
            park.trace(curve([(-46, y + 44), (28, 87 + y), (34 + y, 28 + y), (104, y - 12), (150, 14 + y), (198, y - 24), (273, y + 5)], 31), ink(0x315161), 0.7)
        }
        let river = curve([(-35, 62), (23, 83), (8, 109), (17, 130), (60, 147), (100, 141), (135, 156), (164, 151), (187, 161)], 16)
        city.trace(river, ink(0x3E667E), 7)
        city.trace(river, ink(0x102B49), 5)
        for i in 8..<keys.count { g.paint(keys[i], ink(0x214351)) }
        for shore in land { g.trace(shore, ink(0x51829A).opacity(0.72), 0.85) }
        let sands = curve([(397, -24), (384, 11), (363, 67), (354, 126), (341, 175), (329, 198), (316, 210)], 10)
        g.trace(sands, ink(0x8D8299), 3.3)
        g.trace(sands, ink(0xD5B8AB), 0.9)
        landmarks(g)
    }

    private func landmarks(_ g: GraphicsContext) {
        var airport = g
        airport.translateBy(x: 55, y: 184)
        airport.rotate(by: .degrees(-13))
        airport.paint(Path(roundedRect: CGRect(x: -42, y: -23, width: 79, height: 47), cornerRadius: 8), ink(0x262944))
        let concrete = ink(0x89819E)
        let taxiway = curve([(-30, -14), (-30, -5), (24, -5), (24, 18), (-30, 18)], 3)
        airport.trace(taxiway, ink(0x514F6C), 2)
        for y: CGFloat in [-14, 12] {
            let runway = curve([(-36, y), (31, y)])
            airport.trace(runway, ink(0x777597), 4.6)
            airport.trace(runway, ink(0x353553), 3.6)
            airport.trace(runway, concrete, 0.8, dash: [3, 2])
            for x: CGFloat in [-35, -33, 28, 30] {
                airport.trace(curve([(x, y - 1.3), (x, y + 1.3)]), ink(0xC4BCBA), 0.8)
            }
        }
        airport.trace(curve([(-22, 5), (-22, -1), (8, -1), (8, 7)]), concrete, 3.2)
        for x: CGFloat in [-17, -11, -5, 1] { airport.trace(curve([(x, -2), (x, 3)]), concrete, 1.5) }

        var track = g
        track.translateBy(x: 119, y: 68)
        track.rotate(by: .degrees(-8))
        let oval = Path(roundedRect: CGRect(x: -21, y: -10, width: 42, height: 20), cornerRadius: 10)
        track.paint(oval, ink(0x24545A))
        track.trace(oval, ink(0x26233C), 7)
        track.trace(oval, ink(0xAB8391), 3.5)
        track.trace(oval, ink(0x835C7A), 1.6)

        // The north port, east marina and the aquarium's outer piers.
        var docks = Path()
        for i in 0..<6 {
            let d = CGFloat(i) * 5
            docks.addLines([point((197 + d * 0.23, 68 + d)), point((213 + d * 0.23, 65 + d))])
            docks.addLines([point((301 - d * 0.26, 122 + d)), point((291 - d * 0.26, 120 + d))])
            docks.addLines([point((220 + d, 224 + d * 0.33)), point((217 + d, 235 + d * 0.33))])
        }
        g.trace(docks, ink(0x555776), 1.7)
        let port = parcel([(-6, -26), (106, -25), (81, 14), (68, 28), (70, 45), (55, 55), (26, 53), (25, 36), (-6, 30)])
        g.trace(port, ink(0x41627A), 2)
        g.paint(port, ink(0x122F4A))
        for i in 0..<5 {
            let x = CGFloat(i) * 8
            g.trace(curve([(29 + x, 38), (29 + x, 67)]), ink(0x565370), 5)
            g.trace(curve([(29 + x, 43), (29 + x, 59)]), ink(0xA77685), 2.6, dash: [4, 2])
        }
        let channel = curve([(299, 340), (296, 258), (284, 225), (248, 188), (251, 166), (286, 139), (254, 98), (217, 85)], 21)
        g.trace(channel, ink(0x609ABB).opacity(0.39), 0.75, dash: [3, 5])
        for (x, y, angle): (CGFloat, CGFloat, Double) in [(277, 218, -33), (291, 253, 34), (229, 69, 22), (357, 186, 7), (214, 115, -51), (172, 224, 25)] {
            var boat = g
            boat.translateBy(x: x, y: y)
            boat.rotate(by: .degrees(angle))
            boat.trace(curve([(-2.6, 9), (0, 1), (2.6, 9)]), ink(0x5391AE).opacity(0.5), 0.65)
            boat.paint(parcel([(0, -3), (1, 0), (1, 3), (-1, 3), (-1, 0)], 0.4), ink(0xA3B7CA))
        }
    }

    private func streets(_ g: GraphicsContext) {
        let avenues: [[XY]] = [
            [(315, 178), (311, 194), (298, 201)], [(335, 76), (345, 36), (367, -20)],
            [(317, 201), (330, 176), (343, 126), (352, 64), (376, -18)],
            [(315, 178), (337, 183)], [(331, 101), (352, 104)], [(306, 150), (344, 159)],
            [(266, 65), (261, 51), (274, 36)], [(228, 215), (257, 227), (264, 237)],
            [(187, 87), (190, 127), (181, 147)], [(130, 88), (123, 106), (151, 108), (153, 160), (143, 172)],
            [(217, -35), (210, 10), (216, 31)], [(152, 52), (160, 84), (173, 103), (178, 131)],
            [(-40, 63), (31, 76), (72, 70), (81, 54), (89, 22), (114, 4), (125, -38)],
            [(48, 126), (65, 106), (116, 101), (134, 88)], [(108, 127), (78, 111), (65, 81)],
            [(122, 164), (116, 186), (107, 203)], [(-40, 132), (13, 147), (52, 153), (100, 172)],
            [(4, 200), (22, 213), (72, 202), (93, 191)], [(163, 170), (173, 170)],
        ]
        let ramps: [[XY]] = [
            [(89, 166), (106, 177), (111, 169), (107, 160), (101, 175), (104, 188)],
            [(110, 140), (107, 127), (91, 117), (90, 130), (109, 126), (119, 111)],
            [(174, 112), (171, 124), (155, 124), (157, 114), (173, 118), (176, 143)],
            [(181, 131), (189, 117), (201, 123), (198, 137), (184, 137), (173, 147)],
            [(172, 190), (160, 195), (150, 187), (141, 190), (139, 199), (157, 199), (162, 187)],
        ]
        var local = Path(), freeway = Path(), bridges = Path()
        for line in avenues { local.addPath(curve(line, 8)) }
        for road in RideAtlas.roads {
            switch road.kind {
            case .avenue: local.addLines(road.points)
            case .bridge: bridges.addLines(road.points)
            case .expressway: freeway.addLines(road.points)
            }
        }
        freeway.addPath(curve([(108, 127), (104, 111), (89, 87), (84, 75), (81, 54)], 8))
        bridges.addPath(curve([(105, 254), (91, 261), (71, 275), (40, 282), (-26, 329)], 8))
        g.trace(local, ink(0x202039), 4.5)
        g.trace(local, ink(0x817CA1), 2.3)
        for ramp in ramps { g.trace(curve(ramp, 8), ink(0x9B8FAE), 1.8) }
        for road in [freeway, bridges] {
            g.trace(road, ink(0x13152E), 7)
            g.trace(road, ink(0xA499B9), 4.8)
            g.trace(road, ink(0x484260), 1.2)
        }
        let sign = Path(roundedRect: CGRect(x: 92, y: 97, width: 17, height: 12), cornerRadius: 3.5)
        g.paint(sign, ink(0x354780))
        g.trace(sign, ink(0xBAAFCC), 0.9)
        g.title("95", at: point((100.5, 103)), size: 8.6, color: .white)
    }

    private func guidance(_ g: GraphicsContext, _ size: CGSize) {
        let trip = RideAtlas.trips[start][end]
        if start != end {
            var line = Path()
            line.addLines(trip.points)
            g.trace(line, rose.opacity(0.18), 13)
            g.trace(line, night, 8)
            g.trace(line, rose, 5)
            let count = Int(trip.length / 75)
            for i in 0..<count {
                let sample = trip.traveled(Double(i + 1) / Double(count + 1))
                var arrow = g
                arrow.translateBy(x: sample.position.x, y: sample.position.y)
                arrow.rotate(by: .radians(sample.heading))
                arrow.trace(curve([(-1.5, -1.8), (1, 0), (-1.5, 1.8)], 0.1), ink(0x83284F), 1.6)
            }
        }
        if picking {
            for i in RideAtlas.english.indices where i != start && i != end {
                let p = RideAtlas.nodes[i]
                g.disc(p, 4.6, night)
                g.disc(p, 3.2, ink(0xDAD7F4))
                g.disc(p, 1.6, ink(0x676089))
            }
        }
        placeNames(g, size, trip)
    }

    private func placeNames(_ g: GraphicsContext, _ size: CGSize, _ trip: RideAtlas.Trip) {
        let names = english ? RideAtlas.english : RideAtlas.chinese
        let frame = CGRect(origin: .zero, size: size).applying(RideAtlas.transform(size).inverted()).insetBy(dx: 5, dy: 6)
        var reserved = names.indices.compactMap { i -> CGRect? in
            guard picking || i == start || i == end else { return nil }
            let p = RideAtlas.nodes[i], r: CGFloat = i == start ? 13 : 6
            return CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        }
        let pin = RideAtlas.nodes[end]
        reserved.append(CGRect(x: pin.x - 15, y: pin.y - 35, width: 30, height: 36))
        reserved.append(CGRect(x: 90, y: 95, width: 21, height: 16))
        // Leave room for the car over the entire trip, without having labels jump as it passes.
        var samples = [trip.points[0]]
        for (a, b) in zip(trip.points, trip.points.dropFirst()) {
            let steps = max(1, Int(ceil(a.distance(to: b) / 5)))
            for step in 1...steps { samples.append(a.toward(b, CGFloat(step) / CGFloat(steps))) }
        }
        let priority = [start, end, 2, 0, 1, 7, 11, 5, 3, 10, 6, 9, 4, 8, 12, 13]
        var shown = Set<Int>()
        for i in priority where !shown.contains(i) {
            let important = i == start || i == end
            if !important && !picking && shown.count >= 9 { break }
            let p = RideAtlas.nodes[i]
            let font: CGFloat = important ? 12.8 : (english ? 9.5 : 10.5)
            let text = Text(verbatim: names[i]).font(.system(size: font, weight: .bold, design: .rounded))
            let w = g.resolve(text).measure(in: CGSize(width: 200, height: 30)).width + 5
            let h = font + 5
            let side = w / 2 + (important ? 17 : 8)
            let gap: CGFloat = important ? (driving ? 26 : 23) : (picking ? 15 : 0)
            let choices: [XY] = [
                (0, gap), (0, -gap), (0, 18), (0, -18), (0, 25), (0, -25), (0, 32), (0, -32),
                (side, 0), (-side, 0), (0, -45), (side, 20), (-side, 20), (side, -20), (-side, -20),
            ]
            for offset in choices {
                let x = max(frame.minX + w / 2, min(frame.maxX - w / 2, p.x + offset.0))
                let y = p.y + offset.1
                let rect = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
                let clearance: CGFloat = driving ? 16 : 4
                let margin = rect.insetBy(dx: -clearance, dy: -clearance)
                guard frame.contains(rect), !reserved.contains(where: { rect.intersects($0) }),
                    !samples.contains(where: margin.contains) else { continue }
                if picking && !important && RideAtlas.nearest(to: point((x, y)).applying(RideAtlas.transform(size)), in: size) != i { continue }
                g.title(names[i], at: point((x, y)), size: font, color: important ? .white : ink(0xBFBAD9))
                reserved.append(rect.insetBy(dx: -3, dy: -2))
                shown.insert(i)
                break
            }
        }
        let bay = CGRect(x: 206, y: 262, width: 94, height: 16)
        if !reserved.contains(where: { $0.intersects(bay) }) {
            g.title(english ? "LENTO BAY" : "伦 托 湾", at: point((253, 270)), size: 10, color: ink(0x6192B4), spacing: 2.1, angle: -11)
        }
    }
}

// Only the short path overlay, pins and vehicle update between progress ticks.
private struct DriveLayer: View, Animatable {
    let start: Int
    let end: Int
    let driving: Bool
    nonisolated var fraction: Double

    nonisolated var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    private func markers(_ g: GraphicsContext, vehicle: CGPoint?) {
        let departure = RideAtlas.nodes[start], arrival = RideAtlas.nodes[end]
        if start != end {
            g.disc(departure, 17, mint.opacity(0.18))
            g.disc(departure, 10, night)
            g.disc(departure, 8, .white)
            g.disc(departure, 6, mint)
            g.disc(departure, 2.6, ink(0x113A40))
        }
        var pin = g
        pin.translateBy(x: arrival.x, y: arrival.y)
        if let vehicle {
            let center = CGPoint(x: arrival.x, y: arrival.y - 16)
            let space = min(vehicle.distance(to: arrival), vehicle.distance(to: center))
            pin.opacity = min(1, max(0, (space - 12) / 16))
        }
        var drop = Path()
        drop.move(to: .zero)
        drop.addCurve(to: point((-11, -16)), control1: point((-2, -3)), control2: point((-11, -9)))
        drop.addArc(center: point((0, -16)), radius: 11, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        drop.addCurve(to: .zero, control1: point((11, -9)), control2: point((2, -3)))
        pin.trace(drop, night, 4)
        pin.paint(drop, rose)
        pin.disc(point((0, -16)), 4.6, .white)
        if start == end { pin.disc(point((0, -16)), 3.2, mint) }
    }

    var body: some View {
        Canvas { g, size in
            g.concatenate(RideAtlas.transform(size))
            guard driving else {
                markers(g, vehicle: nil)
                return
            }
            let sample = RideAtlas.trips[start][end].traveled(min(1, max(0, fraction)))
            g.trace(sample.path, mint, 5)
            markers(g, vehicle: sample.position)
            g.translateBy(x: sample.position.x, y: sample.position.y)
            g.rotate(by: .radians(sample.heading))
            g.disc(.zero, 16, night.opacity(0.82))
            g.disc(.zero, 14, sample.position.distance(to: RideAtlas.nodes[end]) <= 12 ? rose : mint)
            g.disc(.zero, 12.5, night)
            let car = Path(roundedRect: CGRect(x: -10, y: -5.8, width: 20, height: 11.6), cornerRadius: 3)
            g.paint(car, .white)
            g.paint(parcel([(2, -3.5), (5.5, -4.6), (5.5, 4.6), (2, 3.5)], 1), ink(0x253655))
            g.paint(parcel([(-4.5, -3.5), (-7, -4.5), (-7, 4.5), (-4.5, 3.5)], 1), ink(0x253655))
            for side: CGFloat in [-1, 1] {
                g.trace(curve([(-3, side * 4.4), (1, side * 4.4)]), ink(0x253655), 1.1)
                g.disc(point((-9, side * 3.5)), 1.1, rose)
                g.disc(point((9, side * 3.5)), 1.3, mint)
            }
        }
    }
}
