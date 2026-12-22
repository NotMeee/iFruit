import SwiftUI

extension Color {
    static let lime = Color(red: 0.74, green: 1, blue: 0.25)
    static let night = Color(red: 0.038, green: 0.047, blue: 0.066)
    static let slate = Color(red: 0.101, green: 0.114, blue: 0.145)
    static let soft = Color(red: 0.70, green: 0.73, blue: 0.79)
    static let aqua = Color(red: 0.21, green: 0.95, blue: 0.78)
}

struct Eye: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 23))
        p.addQuadCurve(to: CGPoint(x: 54, y: 23), control: CGPoint(x: 27, y: -8))
        p.addQuadCurve(to: CGPoint(x: 0, y: 23), control: CGPoint(x: 27, y: 54))
        p.closeSubpath()
        for r: CGFloat in [11.5, 7] { p.addEllipse(in: CGRect(x: 27 - r, y: 23 - r, width: r * 2, height: r * 2)) }
        func sparkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            let center = CGPoint(x: x, y: y)
            p.move(to: CGPoint(x: x - r, y: y))
            for end in [
                CGPoint(x: x, y: y - r), CGPoint(x: x + r, y: y), CGPoint(x: x, y: y + r), CGPoint(x: x - r, y: y),
            ] {
                p.addQuadCurve(to: end, control: center)
            }
            p.closeSubpath()
        }
        sparkle(45, 6, 7)
        sparkle(9, 39, 4)
        return p.applying(CGAffineTransform(scaleX: rect.width / 54, y: rect.height / 45))
    }
}

struct Brand: View {
    var body: some View {
        HStack(spacing: 8) {
            Eye().fill(Color.lime, style: FillStyle(eoFill: true)).frame(width: 38, height: 32)
            HStack(spacing: 4) {
                Text("AI").font(.system(size: 24, weight: .black, design: .rounded).italic())
                Text("爽窥").font(.system(size: 22, weight: .black)).tracking(0.4)
            }
        }.foregroundStyle(.white).accessibilityElement(children: .combine)
    }
}

struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.93 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    var color = Color.white
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundColor(color)
                .frame(width: 44, height: 44).background(Color.black.opacity(0.42), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 0.8))
        }.buttonStyle(Pressed()).accessibilityLabel(label)
    }
}

struct Shutter: View {
    let busy: Bool
    let compact: Bool
    @Binding var pressing: Bool
    var fire: () -> Void
    @State private var hold: Task<Void, Never>?
    @State private var touch: Date?
    @State private var progress: CGFloat = 0
    @State private var canceled = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let size: CGFloat = compact ? 79 : 92
        ZStack {
            Circle().stroke(Color.lime.opacity(0.60), lineWidth: 1.6)
            Circle().stroke(.white.opacity(0.32), style: StrokeStyle(lineWidth: 3, dash: [1, 4.3])).padding(4.5)
            Circle().trim(from: 0, to: progress).stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle().fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.84, green: 1, blue: 0.42), .lime, Color(red: 0.50, green: 0.96, blue: 0.20),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .padding(9).shadow(color: Color.lime.opacity(pressing ? 0.6 : 0.24), radius: 17)
            if busy {
                ProgressView().tint(.black).scaleEffect(1.22)
            } else {
                Image(systemName: "viewfinder").font(.system(size: size * 0.356, weight: .bold))
                    .overlay(Capsule().frame(width: size * 0.245, height: 3)).foregroundStyle(Color.night)
            }
        }.frame(width: size, height: size).contentShape(Circle())
            .scaleEffect(pressing && !reduce ? 0.92 : 1)
            .animation(.easeInOut(duration: 0.16), value: pressing)
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    guard !busy else { return }
                    if hypot(value.translation.width, value.translation.height) > 54 {
                        canceled = true
                        reset()
                        return
                    }
                    guard touch == nil, !canceled else { return }
                    touch = Date()
                    pressing = true
                    withAnimation(.linear(duration: 0.72)) { progress = 1 }
                    hold = Task { @MainActor in
                        do { try await Task.sleep(nanoseconds: 720_000_000) } catch { return }
                        canceled = true
                        reset()
                        fire()
                    }
                }.onEnded { _ in
                    // A short tap is an alternative for people who cannot hold the shutter.
                    let tap = !canceled && (touch.map { Date().timeIntervalSince($0) < 0.23 } ?? false)
                    reset()
                    canceled = false
                    if tap && !busy { fire() }
                }
            )
            .onDisappear {
                reset()
                canceled = false
            }
            .onChange(of: busy) { value in if !value { canceled = false } }
            .accessibilityElement().accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("scan").accessibilityLabel("扫描").accessibilityAction { if !busy { fire() } }
    }
    private func reset() {
        hold?.cancel()
        hold = nil
        pressing = false
        touch = nil
        progress = 0
    }
}

struct Crosshair: View {
    let scanning: Bool
    let ready: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            let color = ready || scanning ? Color.lime : Color.white
            ZStack {
                RoundedRectangle(cornerRadius: 18).stroke(
                    .white.opacity(0.18), style: StrokeStyle(lineWidth: 0.7, dash: [3, 6]))
                Canvas { context, size in
                    for x: CGFloat in [-1, 1] {
                        for y: CGFloat in [-1, 1] {
                            let cx: CGFloat = x < 0 ? 0 : w
                            let cy: CGFloat = y < 0 ? 0 : h
                            var path = Path()
                            path.move(to: CGPoint(x: cx - 34 * x, y: cy))
                            path.addLine(to: CGPoint(x: cx - 17 * x, y: cy))
                            path.addQuadCurve(to: CGPoint(x: cx, y: cy - 17 * y), control: CGPoint(x: cx, y: cy))
                            path.addLine(to: CGPoint(x: cx, y: cy - 34 * y))
                            context.stroke(
                                path, with: .color(color), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                        }
                        for k in -3...3 {
                            var mark = Path()
                            let length: CGFloat = k == 0 ? 9 : 4
                            let mx: CGFloat = x < 0 ? -10 : w + 10
                            let my = h / 2 + CGFloat(k) * 7
                            mark.move(to: CGPoint(x: mx, y: my))
                            mark.addLine(to: CGPoint(x: mx + x * length, y: my))
                            context.stroke(mark, with: .color(.white.opacity(k == 0 ? 0.95 : 0.55)), lineWidth: 1)
                        }
                    }
                }.shadow(color: .black.opacity(0.6), radius: 2)
                ZStack {
                    Circle().fill(.white).frame(width: 4, height: 4)
                    ForEach(0..<4) { i in
                        Capsule().fill(.white).frame(width: 1.35, height: 6).offset(y: -9).rotationEffect(
                            .degrees(90 * Double(i)))
                    }
                }.shadow(color: .black, radius: 2)
                if scanning {
                    TimelineView(.animation(minimumInterval: 1.0 / 45, paused: reduce)) { time in
                        let t: CGFloat =
                            reduce
                            ? 0.5
                            : CGFloat(
                                time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.92)
                                    / 0.92)
                        Rectangle().fill(
                            LinearGradient(
                                colors: [.clear, .lime.opacity(0.38)], startPoint: .top, endPoint: .bottom)
                        )
                        .frame(height: 65).overlay(alignment: .bottom) {
                            Rectangle().fill(Color.lime).frame(height: 2).shadow(color: .lime, radius: 5)
                        }
                        .position(x: w / 2, y: (h + 60) * t - 32)
                    }.clipShape(RoundedRectangle(cornerRadius: 17))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension View {
    func panel() -> some View {
        padding(17).background(Color.slate, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    func mainAction() -> some View {
        font(.system(size: 17, weight: .bold)).foregroundColor(.night).frame(maxWidth: .infinity).frame(height: 54)
            .background(Color.lime, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
