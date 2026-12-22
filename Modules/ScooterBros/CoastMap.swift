import SwiftUI

struct CoastMap: View {
    let place: Int
    let impounded: Bool
    let delivery: Double?
    let english: Bool

    var body: some View {
        let index = (0...4).contains(place) ? place : 0
        let nearby = place == Place.hotel.rawValue
        let route = nearby ? [BayChart.hotel, BayChart.hotel] : BayChart.routes[index]
        let name = nearby ? "" : (english ? BayChart.namesEN : BayChart.namesZH)[index]
        let hotel = english ? "Ocean Hotel" : "海滨酒店"
        let locked = impounded || index == 4
        let progress = delivery.map { $0.isFinite ? min(1, max(0, $0)) : 0 }
        let status =
            english
            ? "You at \(hotel). \(locked ? "Impound" : "Car") at \(name)."
            : "你在\(hotel)，\(locked ? "扣押场" : "车辆")位于\(name)"
        let trip = english ? "Delivery from \(name) to you at \(hotel)" : "车辆从\(name)送往你所在的\(hotel)"
        ZStack {
            CityLayer(place: index, english: english).equatable()
            RouteOverlay(
                points: route, origin: name, hotel: english ? "You · \(hotel)" : "我 · \(hotel)",
                port: index == 4, locked: locked, sending: progress != nil, progress: progress ?? 0)
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: progress == nil ? status : trip))
        .accessibilityValue(
            Text(verbatim: progress.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? ""))
    }
}

// Keep the static cartography out of delivery progress updates.
private struct CityLayer: View, Equatable {
    let place: Int
    let english: Bool

    var body: some View {
        Canvas(opaque: true) { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(BayChart.color(0x0A2033)))
            BayChart.fit(&context, size)
            BayChart.drawCity(&context, english: english, place: place)
        }
    }
}

private typealias Vertex = (CGFloat, CGFloat)

private enum BayChart {
    static let namesEN = ["Bayfront Drive", "Palm Marina", "Seabreeze Plaza", "Sunset Garage", "Port Impound"]
    static let namesZH = ["湾岸大道", "棕榈码头", "海风广场", "日落车库", "港口扣押场"]
    static let hotel: Vertex = (291, 212)
    static let causeway: [Vertex] = [
        (157, 130), (202, 124), (223, 110), (257, 110), (279, 119), (288, 132), (308, 130),
    ]
    static let beachfront: [Vertex] = [(300, 163), (291, 192), hotel]
    static let southBridge: [Vertex] = [(109, 213), (164, 206), (190, 190), (220, 186), (251, 191), (291, 192)]
    static let routes: [[Vertex]] = [
        [(93, 90), (97, 119), (134, 114)] + causeway + beachfront,
        [(150, 76)] + causeway + beachfront,
        [(205, 74)] + causeway.dropFirst(2) + beachfront,
        [(75, 218)] + southBridge + [hotel],
        [(194, 232), (168, 235)] + southBridge.dropFirst() + [hotel],
    ]

    static func color(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    // Keep streets and markers at one scale. Only the margins are cropped.
    static func fit(_ context: inout GraphicsContext, _ size: CGSize) {
        let scale = min(max(size.width / 400, size.height / 300), size.height / 254, size.width / 344)
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -200, y: -150)
    }

    static func point(_ vertex: Vertex) -> CGPoint {
        CGPoint(x: vertex.0, y: vertex.1)
    }

    // Shared street geometry keeps the guidance line on the road through bends.
    static func line(_ vertices: [Vertex], radius: CGFloat = 8) -> Path {
        var path = Path()
        guard let start = vertices.first, let end = vertices.last else { return path }
        path.move(to: point(start))
        for i in vertices.indices.dropFirst().dropLast() {
            let corner = point(vertices[i])
            func toward(_ next: Vertex) -> CGPoint {
                let dx = next.0 - corner.x
                let dy = next.1 - corner.y
                let t = min(0.5, radius / max(0.01, hypot(dx, dy)))
                return CGPoint(x: corner.x + dx * t, y: corner.y + dy * t)
            }
            path.addLine(to: toward(vertices[i - 1]))
            path.addQuadCurve(to: toward(vertices[i + 1]), control: corner)
        }
        path.addLine(to: point(end))
        return path
    }

    static func stroke(_ context: inout GraphicsContext, _ path: Path, _ color: Color, _ width: CGFloat) {
        context.stroke(
            path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    static func label(
        _ context: inout GraphicsContext, _ title: String, at p: Vertex,
        size: CGFloat, tint: Color, angle: Double = 0, spacing: CGFloat = 0
    ) {
        var layer = context
        layer.translateBy(x: p.0, y: p.1)
        layer.rotate(by: .degrees(angle))
        let text = Text(verbatim: title).font(.system(size: size, weight: .semibold)).tracking(spacing)
        for offset in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            layer.draw(text.foregroundColor(color(0x111525).opacity(0.72)), at: CGPoint(x: offset.0, y: offset.1))
        }
        layer.draw(text.foregroundColor(tint), at: .zero)
    }

    private static let west: [Vertex] = [
        (-55, -50), (182, -50), (151, 20), (150, 36), (159, 39), (162, 55), (155, 56),
        (157, 63), (175, 69), (184, 98), (175, 108), (165, 110), (169, 123), (183, 125),
        (181, 136), (170, 141), (173, 161), (182, 167), (181, 177), (171, 187), (178, 206),
        (168, 216), (174, 227), (204, 222), (209, 242), (173, 249), (159, 268), (177, 294),
        (197, 319), (190, 355), (-55, 355),
    ]
    private static let east: [Vertex] = [
        (371, -45), (462, -45), (423, 6), (382, 70), (365, 109), (353, 149), (337, 211),
        (323, 243), (279, 308), (268, 348), (207, 348), (224, 303), (252, 269), (249, 254),
        (258, 240), (273, 237), (277, 213), (267, 204), (263, 186), (274, 182), (281, 163),
        (275, 159), (281, 145), (293, 140), (293, 122), (303, 106), (315, 107), (321, 86),
        (311, 81), (316, 67), (329, 62), (336, 43), (328, 38), (332, 25), (351, 16),
    ]
    private static let islands: [[Vertex]] = [
        [(189, 64), (194, 51), (208, 54), (214, 71), (224, 85), (215, 97), (201, 88)],
        [(202, 120), (224, 99), (242, 101), (258, 97), (275, 108), (274, 121), (245, 117), (220, 126)],
        [(236, 66), (245, 47), (259, 42), (266, 58), (259, 76), (246, 81)],
        [(266, 84), (278, 58), (287, 62), (284, 81), (275, 95)],
        [(188, 191), (195, 170), (221, 163), (245, 181), (240, 200), (215, 194), (203, 198)],
        [(189, 150), (215, 138), (229, 141), (212, 152), (194, 158)],
        [(241, 141), (259, 131), (269, 136), (257, 153), (244, 156)],
        [(202, 286), (218, 252), (232, 245), (235, 258), (218, 286)],
    ]

    private static func district(
        _ context: inout GraphicsContext, vertices: [Vertex],
        rotation: Double, origin: Vertex, small: Bool = false
    ) {
        var land = line(vertices + [vertices[0]], radius: small ? 5 : 3)
        land.closeSubpath()
        stroke(&context, land, color(0x186077).opacity(0.23), 10)
        stroke(&context, land, color(0x317185).opacity(0.45), 3)
        context.fill(land, with: .color(color(0x272739)))
        var blocks = context
        blocks.clip(to: land)
        blocks.translateBy(x: origin.0, y: origin.1)
        blocks.rotate(by: .degrees(rotation))
        let bounds = land.boundingRect.offsetBy(dx: -origin.0, dy: -origin.1)
            .applying(CGAffineTransform(rotationAngle: -rotation * .pi / 180))
        let xs = Int(floor(bounds.minX / 17))...Int(ceil(bounds.maxX / 17))
        let ys = Int(floor(bounds.minY / 12))...Int(ceil(bounds.maxY / 12))
        var parks = Path()
        var roofs = Path()
        var local = Path()
        var broad = Path()
        for x in xs {
            let left = CGFloat(x) * 17
            for y in ys {
                let top = CGFloat(y) * 12
                let seed = abs(x * 17 + y * 31 + x * y * 3)
                if seed % 19 == 3 {
                    parks.addRoundedRect(
                        in: CGRect(x: left + 1, y: top + 1, width: 15, height: 10),
                        cornerSize: CGSize(width: 2, height: 2))
                } else if seed % 7 != 0 {
                    roofs.addRect(
                        CGRect(x: left + 2, y: top + 2, width: CGFloat(5 + seed % 8), height: CGFloat(3 + seed % 6)))
                    if seed % 8 < 4 { roofs.addRect(CGRect(x: left + 11, y: top + 2, width: 4, height: 8)) }
                }
            }
            let street = [CGPoint(x: left, y: bounds.minY), CGPoint(x: left, y: bounds.maxY)]
            if x.isMultiple(of: 3) { broad.addLines(street) } else { local.addLines(street) }
        }
        for y in ys {
            let top = CGFloat(y) * 12
            let street = [CGPoint(x: bounds.minX, y: top), CGPoint(x: bounds.maxX, y: top)]
            if y.isMultiple(of: 4) { broad.addLines(street) } else { local.addLines(street) }
        }
        blocks.fill(roofs, with: .color(color(0x353449)))
        blocks.fill(parks, with: .color(color(0x23514D)))
        stroke(&blocks, local, color(0x525268), 0.86)
        stroke(&blocks, broad, color(0x686780), 1.5)
        stroke(&context, land, color(0x477081), 0.8)
    }

    static func drawCity(_ context: inout GraphicsContext, english: Bool, place: Int) {
        let surface = Path(CGRect(x: -55, y: -50, width: 520, height: 405))
        context.fill(
            surface,
            with: .linearGradient(
                Gradient(colors: [color(0x103C50), color(0x0A2A3B), color(0x0A2033)]),
                startPoint: CGPoint(x: 140, y: 5), endPoint: CGPoint(x: 400, y: 260)))
        district(&context, vertices: west, rotation: -7, origin: (97, 119))
        district(&context, vertices: east, rotation: 19, origin: (308, 130))
        for (i, vertices) in islands.enumerated() {
            district(&context, vertices: vertices, rotation: i % 2 == 0 ? 23 : -14, origin: vertices[0], small: true)
        }

        // Marina fingers, waterfront park and the winding inlet below downtown.
        var docks = Path()
        for n in 0..<6 {
            let y = CGFloat(n) * 5
            docks.addLines([CGPoint(x: 173 + y * 0.3, y: 74 + y), CGPoint(x: 186 + y * 0.3, y: 71 + y)])
            docks.addLines([CGPoint(x: 173 + y, y: 246 - y * 0.17), CGPoint(x: 176 + y, y: 262 - y * 0.17)])
        }
        stroke(&context, docks, color(0x516073), 1.5)
        let inlet = line(
            [(-35, 133), (8, 154), (31, 155), (56, 177), (95, 174), (121, 185), (145, 182), (161, 190), (185, 180)],
            radius: 14)
        stroke(&context, inlet, color(0x346075), 10)
        stroke(&context, inlet, color(0x103447), 8)
        for plot: [Vertex] in [
            [(1, 55), (38, 51), (43, 81), (12, 88)],
            [(108, 131), (132, 129), (144, 145), (136, 161), (112, 164)],
            [(3, 250), (58, 244), (63, 276), (12, 287)],
            [(363, 84), (347, 118), (337, 151), (330, 151), (338, 106), (350, 87)],
            [(251, 280), (264, 255), (277, 253), (270, 273)],
        ] {
            let park = line(plot + [plot[0]], radius: 5)
            context.fill(park, with: .color(color(0x224D48)))
            var garden = context
            garden.clip(to: park)
            let bounds = park.boundingRect
            for i in 0..<24 {
                let x = bounds.minX + CGFloat(i * 43 % 23) / 23 * bounds.width
                let y = bounds.minY + CGFloat(i * i * 5 % 17) / 17 * bounds.height
                garden.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 5)), with: .color(color(0x2B5B50)))
            }
            stroke(&garden, line([plot[0], (bounds.midX, bounds.midY), plot[2]]), color(0x467160), 1)
        }
        let shore = line(
            [(422, 6), (381, 70), (364, 109), (352, 149), (336, 211), (322, 243), (278, 308)], radius: 26)
        stroke(&context, shore, color(0x88837E), 3.1)
        stroke(&context, shore, color(0xC9BDA7), 0.75)
        let roads: [[Vertex]] = [
            [(76, -45), (93, 90), (97, 119), (109, 213), (126, 345)],
            [(-50, 137), (97, 119), (134, 114), (157, 130), (168, 235), (194, 232)],
            [(-42, 107), (93, 90), (151, 83), (172, 80)],
            [(-42, 232), (75, 218), (109, 213)],
            [(205, 74), (223, 110)], [(149, 65), (157, 130)],
            [(363, -45), (348, 12), (344, 48), (327, 84), (308, 130)] + beachfront + [
                (281, 235), (268, 254), (232, 340),
            ],
            [(330, 142), (308, 130)], [(291, 192), (332, 206)],
            [(392, -45), (367, 37), (340, 91), (330, 142), (310, 217), (285, 266), (247, 330)],
        ]
        for street in roads { stroke(&context, line(street), color(0x1A1B2E), 5.5) }
        for street in roads { stroke(&context, line(street), color(0x84829C), 2.7) }
        let freeway: [Vertex] = [
            (22, -50), (31, 29), (47, 67), (52, 110), (44, 134), (43, 177), (65, 212), (70, 254), (63, 331),
        ]
        let ramps: [[Vertex]] = [
            [(52, 109), (49, 122), (31, 127), (28, 117), (40, 112), (46, 137)],
            [(42, 151), (54, 131), (69, 123)], [(48, 118), (62, 115), (65, 127), (48, 133)],
            [(43, 174), (54, 200), (72, 209), (90, 215)], [(63, 206), (64, 217), (51, 229), (44, 221), (59, 212)],
        ]
        for ramp in ramps { stroke(&context, line(ramp), color(0x9993AB), 2.2) }
        for road in [freeway, causeway, southBridge] {
            let path = line(road)
            stroke(&context, path, color(0x141422), 8)
            stroke(&context, path, color(0x9993AE), 5.4)
            stroke(&context, path, color(0x45455C), 1.1)
        }
        let area = color(0xB1AEC6)
        let water = color(0x5994AB)
        if place != 0 && place != 1 {
            label(&context, english ? "MIDTOWN" : "中城区", at: (89, 47), size: 10, tint: area, angle: -7, spacing: 1.6)
        }
        if place != 4 {
            label(
                &context, english ? "SOUTH KEY" : "南礁区", at: (105, 255), size: 10.5, tint: area, angle: -7,
                spacing: 1.5)
            label(
                &context, english ? "BELLE BAY" : "贝尔湾", at: (229, 217), size: 10, tint: water, angle: -9, spacing: 1)
        }
        label(&context, english ? "OCEAN DR" : "海滨大道", at: (336, 136), size: 9, tint: area, angle: -73, spacing: 1)
        let shield = Path(roundedRect: CGRect(x: 33, y: 147, width: 21, height: 15), cornerRadius: 4)
        context.fill(shield, with: .color(color(0x354269)))
        stroke(&context, shield, color(0x979BB8), 0.9)
        label(&context, "95", at: (43.5, 154.5), size: 10, tint: .white)
    }
}

private struct RouteOverlay: View, Animatable {
    let points: [Vertex]
    let origin: String
    let hotel: String
    let port: Bool
    let locked: Bool
    let sending: Bool
    nonisolated var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            BayChart.fit(&context, size)
            let route = BayChart.line(points)
            let start = BayChart.point(points[0])
            let end = BayChart.point(BayChart.hotel)
            let fraction = CGFloat(sending && progress.isFinite ? min(1, max(0, progress)) : 0)
            let mint = BayChart.color(0x53F3CA)
            let ink = BayChart.color(0x141422)
            let blue = BayChart.color(0x409AFF)
            let accent = locked ? BayChart.color(0xFF936D) : mint
            BayChart.stroke(&context, route, ink, 8.5)
            BayChart.stroke(&context, route, BayChart.color(0x41696C), 4.5)
            if fraction < 1 {
                let active = route.trimmedPath(from: fraction, to: 1)
                BayChart.stroke(&context, active, mint.opacity(0.16), 11)
                BayChart.stroke(&context, active, mint, 4.8)
            }
            if !sending {
                for t: CGFloat in [0.34, 0.68] {
                    guard let p = route.trimmedPath(from: 0, to: t).currentPoint,
                        let q = route.trimmedPath(from: 0, to: t + 0.02).currentPoint
                    else { continue }
                    var arrow = context
                    arrow.translateBy(x: p.x, y: p.y)
                    arrow.rotate(by: .radians(atan2(q.y - p.y, q.x - p.x)))
                    BayChart.stroke(
                        &arrow, BayChart.line([(2, -2), (-1, 0), (2, 2)], radius: 0), BayChart.color(0x17605B), 1.6)
                }
            }
            func dot(_ p: CGPoint, _ radius: CGFloat, _ color: Color) {
                let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }
            func tag(_ title: String, _ point: CGPoint, _ offset: CGFloat, _ tint: Color) {
                let text = Text(verbatim: title).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                let width = context.resolve(text).measure(in: CGSize(width: 180, height: 24)).width + 16
                let center = CGPoint(x: max(30 + width / 2, min(370 - width / 2, point.x)), y: point.y + offset)
                let box = Path(
                    roundedRect: CGRect(x: center.x - width / 2, y: center.y - 11, width: width, height: 22),
                    cornerRadius: 6)
                context.fill(box, with: .color(ink.opacity(0.96)))
                BayChart.stroke(&context, box, tint.opacity(0.58), 1)
                context.draw(text, at: center)
            }
            dot(start, 6, ink)
            dot(start, 3.8, accent)
            dot(end, 18, blue.opacity(0.22))
            dot(end, 9.5, ink.opacity(0.6))
            dot(end, 8.5, .white)
            dot(end, 6, blue)
            tag(hotel, end, 27, blue)
            let originLabel = port ? CGPoint(x: start.x - 24, y: start.y) : start
            if !origin.isEmpty { tag(origin, originLabel, port ? 29 : -31, accent) }

            let car = fraction == 0 ? start : (route.trimmedPath(from: 0, to: fraction).currentPoint ?? end)
            let distance = hypot(car.x - end.x, car.y - end.y)
            // Pull the badge aside on arrival. Keep its point of contact on the route.
            let approach = max(0, 1 - distance / 40)
            let pin = CGPoint(x: car.x + 28 * approach, y: car.y - 15 * approach)
            let tint = sending ? mint : accent
            if approach > 0 {
                BayChart.stroke(&context, BayChart.line([(car.x, car.y), (pin.x, pin.y)]), tint, 2.2)
                dot(end, 8.5, .white)
                dot(end, 6, blue)
            }
            dot(pin, 16, ink.opacity(0.78))
            dot(pin, 13.8, tint)
            let symbol = locked && !sending ? "lock.fill" : "car.fill"
            let icon = Image(systemName: symbol).symbolRenderingMode(.monochrome)
            var image = context.resolve(icon)
            image.shading = .color(ink)
            let factor = min(17 / image.size.width, 15 / image.size.height)
            let w = image.size.width * factor
            let h = image.size.height * factor
            context.draw(image, in: CGRect(x: pin.x - w / 2, y: pin.y - h / 2, width: w, height: h))
        }
    }
}
