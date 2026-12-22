import SwiftUI

enum FruitClimate {
    fileprivate static let preference = "ifruit.weather.celsius"
    static var celsius: Bool { UserDefaults.standard.bool(forKey: preference) }
    static var temperature: Int { CoastalHour(.now).temperature } // Fahrenheit, regardless of display unit.
    static var symbol: String { CoastalHour(.now).symbol }
}

private enum CoastalSky {
    case clear, scattered, overcast, showers, storm

    func icon(day: Bool) -> String {
        switch self {
        case .clear: return day ? "sun.max.fill" : "moon.stars.fill"
        case .scattered: return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case .overcast: return "cloud.fill"
        case .showers: return "cloud.rain.fill"
        case .storm: return "cloud.bolt.rain.fill"
        }
    }

    func label(_ en: Bool, day: Bool = true) -> String {
        switch self {
        case .clear: return en ? (day ? "Sunny" : "Clear") : "晴朗"
        case .scattered: return en ? "Partly cloudy" : "晴间多云"
        case .overcast: return en ? "Overcast" : "阴天"
        case .showers: return en ? "Showers" : "阵雨"
        case .storm: return en ? "Thunderstorms" : "雷阵雨"
        }
    }
}

// The forecast is keyed to the local civil date, so tomorrow's forecast becomes
// today's weather at midnight, and the home screen needs no separate cache.
private struct CoastalDay: Identifiable {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    let id: Int
    let date: Date
    let low: Int
    let high: Int
    let sky: CoastalSky
    let rain: Int
    let wind: Int
    let sunrise: Int
    let sunset: Int

    init(_ date: Date) {
        let calendar = Self.calendar
        self.date = calendar.startOfDay(for: date)
        // Foundation can advance an era-based ordinal at UTC midnight. Project
        // the local year/month/day onto UTC first, including across DST changes.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let civil = utc.date(from: calendar.dateComponents([.year, .month, .day], from: date)) ?? date
        let serial = utc.ordinality(of: .day, in: .era, for: civil) ?? 1
        id = serial
        let dayOfYear = utc.ordinality(of: .day, in: .year, for: civil) ?? 1
        let summer = cos(2 * .pi * (Double(dayOfYear) - 205) / 365.25)
        let pattern = (serial * 7 + serial / 5) % 13
        let probabilities = [5, 10, 15, 20, 20, 25, 30, 40, 45, 60, 65, 75, 85]
        rain = probabilities[pattern]
        switch pattern {
        case 0...2: sky = .clear
        case 3...6: sky = .scattered
        case 7...8: sky = .overcast
        case 9...11: sky = .showers
        default: sky = .storm
        }
        low = 71 + Int((6 * summer + 2 * sin(Double(serial))).rounded())
        high = low + 16 - pattern / 2
        wind = 6 + serial % 7 + pattern / 2
        sunrise = summer > 0 ? 6 : 7
        sunset = summer > 0.45 ? 20 : (summer > -0.45 ? 19 : 18)
    }
}

private struct CoastalHour {
    let day: CoastalDay
    let hour: Int
    let sky: CoastalSky
    let temperature: Int
    let wind: Int
    let rain: Int
    let humidity: Int

    var daylight: Bool { (day.sunrise..<day.sunset).contains(hour) }
    var symbol: String { sky.icon(day: daylight) }

    init(_ date: Date) {
        self.init(day: CoastalDay(date), hour: CoastalDay.calendar.component(.hour, from: date))
    }

    init(day: CoastalDay, hour: Int) {
        self.day = day
        self.hour = hour
        // Peak near 3 pm. The sea breeze brings passing afternoon showers.
        let curve = [26, 20, 13, 8, 4, 0, 1, 8, 20, 36, 50, 66,
                     77, 89, 97, 100, 95, 86, 74, 61, 50, 43, 34, 29]
        temperature = day.low + Int((Double((day.high - day.low) * curve[hour]) / 100).rounded())
        let afternoon = (13...17).contains(hour)
        if afternoon || day.sky == .clear {
            sky = day.sky
        } else if day.rain >= 60 {
            sky = (11...19).contains(hour) ? .overcast : .scattered
        } else {
            sky = day.rain >= 40 ? .scattered : .clear
        }
        wind = max(2, day.wind - (afternoon ? 0 : 4))
        rain = afternoon ? day.rain : (day.rain / 15) * 5
        humidity = min(98, 81 - curve[hour] / 3 + rain / 2)
    }
}

struct FruitWeather: View {
    let en: Bool
    @AppStorage(FruitClimate.preference) private var celsius = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            CoastalForecast(en: en, date: context.date, celsius: $celsius)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

private struct CoastalForecast: View {
    let en: Bool
    let date: Date
    @Binding var celsius: Bool
    @State private var selected = 0
    @State private var expandedDay: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func degrees(_ fahrenheit: Int) -> String {
        let value = celsius ? Int((Double(fahrenheit - 32) * 5 / 9).rounded()) : fahrenheit
        return "\(value)°"
    }

    private func clock(_ hour: Int) -> String {
        if !en { return String(format: "%02d 时", hour) }
        return "\((hour + 11) % 12 + 1) \(hour < 12 ? "AM" : "PM")"
    }

    private func weekday(_ date: Date) -> String {
        let names = en ? ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
                       : ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[CoastalDay.calendar.component(.weekday, from: date) - 1]
    }

    var body: some View {
        let calendar = CoastalDay.calendar
        let now = CoastalHour(date)
        let hours = (0..<24).map { CoastalHour(date.addingTimeInterval(Double($0) * 3600)) }
        let days = (0..<7).map { CoastalDay(calendar.date(byAdding: .day, value: $0, to: date) ?? date) }
        let colors = palette(now)
        ScrollView {
            VStack(spacing: 12) {
                current(now, colors: colors)
                hourly(hours)
                week(days)
            }
            .frame(maxWidth: 640)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [colors[0], colors[2]], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .accessibilityIdentifier("weather.screen")
    }

    private func palette(_ now: CoastalHour) -> [Color] {
        if !now.daylight {
            return [Color(red: 0.055, green: 0.08, blue: 0.22), .indigo, Color(red: 0.055, green: 0.11, blue: 0.22)]
        }
        if now.rain >= 40 {
            return [Color(red: 0.13, green: 0.22, blue: 0.36), .gray, Color(red: 0.09, green: 0.2, blue: 0.32)]
        }
        let twilight = now.hour == now.day.sunrise || now.hour == now.day.sunset - 1
        let horizon = twilight ? Color(red: 1, green: 0.6, blue: 0.45) : Color(red: 0.36, green: 0.8, blue: 0.93)
        return [Color(red: 0.04, green: 0.3, blue: 0.57), horizon, Color(red: 0.02, green: 0.22, blue: 0.39)]
    }

    private func current(_ now: CoastalHour, colors: [Color]) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(en ? "Vice City" : "罪城")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    Label(en ? "Simulated forecast" : "本机模拟预报", systemImage: "water.waves")
                        .font(.subheadline.weight(.medium))
                }
                Spacer(minLength: 0)
                Button { celsius.toggle() } label: {
                    HStack(spacing: 0) {
                        unit("°F", on: !celsius)
                        unit("°C", on: celsius)
                    }
                    .padding(4)
                    .background(Color.black.opacity(0.2), in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(en ? "Temperature unit" : "温度单位")
                .accessibilityValue(celsius ? "°C" : "°F")
                .accessibilityIdentifier("weather.unit")
            }
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(systemName: now.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 51))
                    Text(degrees(now.temperature))
                        .font(.system(size: 84, weight: .light, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                Text(now.sky.label(en, day: now.daylight))
                    .font(.title3.weight(.semibold))
                Text((en ? "H " : "最高 ") + degrees(now.day.high) + (en ? "   L " : "   最低 ") + degrees(now.day.low))
                    .font(.callout.weight(.medium))
                    .padding(.top, 4)
            }
            .shadow(color: .black.opacity(0.27), radius: 6, y: 2)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("weather.now")
            .padding(.bottom, 58)
        }
        .padding(.horizontal, 20).padding(.top, 12)
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(stops: [.init(color: colors[0], location: 0),
                                   .init(color: colors[0].opacity(0.72), location: 0.58),
                                   .init(color: colors[1], location: 0.91),
                                   .init(color: colors[2], location: 1)], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .bottom) {
                    CoastalSkyline(ink: colors[2]).frame(height: 58).accessibilityHidden(true)
                }
        }
    }

    private func unit(_ text: String, on: Bool) -> some View {
        Text(text).font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundStyle(on ? Color(red: 0.05, green: 0.2, blue: 0.36) : .white)
            .frame(width: 42, height: 34)
            .background(on ? Color.white : .clear, in: Capsule())
    }

    private func hourly(_ hours: [CoastalHour]) -> some View {
        let chosen = hours[selected]
        let wind = celsius ? "\(Int((Double(chosen.wind) * 1.609).rounded())) km/h" : "\(chosen.wind) mph"
        return VStack(spacing: 12) {
            section(en ? "24-hour forecast" : "24 小时预报", symbol: "clock")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(hours.indices, id: \.self) { index in
                        let forecast = hours[index]
                        Button { selected = index } label: {
                            VStack(spacing: 9) {
                                Text(index == 0 ? (en ? "Now" : "此刻") : clock(forecast.hour))
                                    .font(.caption.weight(.semibold))
                                Image(systemName: forecast.symbol).symbolRenderingMode(.multicolor)
                                    .font(.title3).frame(height: 26)
                                Text(degrees(forecast.temperature)).font(.headline)
                            }
                            .frame(minWidth: 56).padding(.vertical, 9)
                            .background(.white.opacity(index == selected ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(forecast.sky.label(en, day: forecast.daylight))
                        .accessibilityAddTraits(index == selected ? .isSelected : [])
                        .accessibilityIdentifier("weather.hour.\(index)")
                    }
                }
                .padding(.horizontal, 10)
            }
            .accessibilityIdentifier("weather.hours")
            Divider().overlay(.white.opacity(0.18)).padding(.horizontal, 14)
            VStack(spacing: 12) {
                let dayName = chosen.day.id == hours[0].day.id ? (en ? "Today" : "今天") : (en ? "Tomorrow" : "明天")
                Text(dayName + " " + clock(chosen.hour) + "  ·  " + chosen.sky.label(en, day: chosen.daylight))
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 4) {
                    measure(en ? "Rain" : "降水概率", value: "\(chosen.rain)%", symbol: "cloud.rain")
                    measure(en ? "Humidity" : "湿度", value: "\(chosen.humidity)%", symbol: "humidity")
                    measure(en ? "Wind" : "风速", value: wind, symbol: "wind")
                }
            }
            .padding(.horizontal, 10)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("weather.hourInfo")
        }
        .modifier(CoastalPanel())
    }

    private func section(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.87))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .accessibilityAddTraits(.isHeader)
    }

    private func measure(_ name: String, value: String, symbol: String) -> some View {
        VStack(spacing: 5) {
            Label(name, systemImage: symbol)
                .font(.caption).foregroundStyle(.white.opacity(0.83))
            Text(value).font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
    }

    private func week(_ days: [CoastalDay]) -> some View {
        let low = days.map(\.low).min() ?? 50
        let high = days.map(\.high).max() ?? 100
        return VStack(spacing: 0) {
            section(en ? "7-day forecast" : "七日预报", symbol: "calendar").padding(.bottom, 6)
            ForEach(days.indices, id: \.self) { index in
                let day = days[index]
                let expanded = expandedDay == day.id
                if index > 0 { Divider().overlay(.white.opacity(0.14)).padding(.horizontal, 16) }
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        expandedDay = expanded ? nil : day.id
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(index == 0 ? (en ? "Today" : "今天") : weekday(day.date))
                            .frame(minWidth: 53, alignment: .leading)
                        Image(systemName: day.sky.icon(day: true))
                            .symbolRenderingMode(.multicolor)
                            .frame(width: 30)
                            .accessibilityLabel(day.sky.label(en))
                        Text(degrees(day.low)).foregroundStyle(.white.opacity(0.78))
                        temperatureBar(day, low: low, high: high)
                        Text(degrees(day.high))
                        Image(systemName: "chevron.down").font(.caption2.bold())
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .font(.body.weight(.medium)).monospacedDigit()
                    .padding(.horizontal, 16).frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? (en ? "Expanded" : "已展开") : (en ? "Collapsed" : "已折叠"))
                .accessibilityIdentifier("weather.day.\(index)")
                if expanded {
                    VStack(spacing: 11) {
                        Text(day.sky.label(en) + (en ? "  ·  Rain " : "  ·  降水概率 ") + "\(day.rain)%")
                            .font(.subheadline.weight(.medium))
                        HStack {
                            measure(en ? "Sunrise" : "日出", value: clock(day.sunrise), symbol: "sunrise")
                            measure(en ? "Sunset" : "日落", value: clock(day.sunset), symbol: "sunset")
                            measure(en ? "Sea" : "水温", value: degrees((day.high + day.low) / 2), symbol: "water.waves")
                        }
                    }
                    .padding(12)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 10).padding(.bottom, 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("weather.dayInfo.\(index)")
                }
            }
        }
        .modifier(CoastalPanel())
    }

    private func temperatureBar(_ day: CoastalDay, low: Int, high: Int) -> some View {
        GeometryReader { proxy in
            let step = proxy.size.width / CGFloat(max(1, high - low))
            Capsule().fill(.white.opacity(0.17))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: [.mint, .yellow, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: step * CGFloat(day.high - day.low))
                        .offset(x: step * CGFloat(day.low - low))
                }
        }
        .frame(height: 5).accessibilityHidden(true)
    }
}

private struct CoastalPanel: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.vertical, 14)
            .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.15)))
            .padding(.horizontal, 14)
    }
}

private struct CoastalSkyline: View {
    let ink: Color

    private func palm(_ context: inout GraphicsContext, at point: CGPoint, scale: CGFloat, leaningLeft: Bool) {
        var tree = context
        tree.translateBy(x: point.x, y: point.y)
        tree.scaleBy(x: leaningLeft ? -scale : scale, y: scale)
        var trunk = Path()
        trunk.move(to: CGPoint(x: -2, y: 0))
        trunk.addQuadCurve(to: CGPoint(x: 5, y: -38), control: CGPoint(x: -1, y: -20))
        trunk.addQuadCurve(to: CGPoint(x: 2, y: 0), control: CGPoint(x: 3, y: -21))
        trunk.closeSubpath()
        tree.fill(trunk, with: .color(ink))
        tree.translateBy(x: 5, y: -37)
        for angle in [-149, -113, -66, -27, 9, 45, 135, 171] {
            var leaf = tree
            leaf.rotate(by: .degrees(Double(angle)))
            let length: CGFloat = angle < -45 && angle > -120 ? 11 : 15
            let curl: CGFloat = abs(angle) > 90 ? -1 : 1
            var frond = Path()
            frond.move(to: .zero)
            frond.addQuadCurve(to: CGPoint(x: length, y: 5 * curl), control: CGPoint(x: 10, y: -8 * curl))
            frond.addQuadCurve(to: .zero, control: CGPoint(x: 9, y: -1 * curl))
            leaf.fill(frond, with: .color(ink))
        }
    }

    var body: some View {
        Canvas { context, size in
            let shore = size.height * 0.78
            let heights: [CGFloat] = [12, 16, 23, 9, 12, 17, 10, 20, 27, 19, 36, 25, 12, 16, 8, 6]
            for (index, height) in heights.enumerated() {
                let width = size.width / CGFloat(heights.count)
                let x = width * CGFloat(index)
                let block = CGRect(x: x, y: shore - height, width: width - 1, height: height)
                context.fill(Path(block), with: .color(ink.opacity(0.72)))
                for floor in stride(from: 3, to: Int(height) - 1, by: 5) where (floor + index) % 3 != 0 {
                    let window = CGRect(x: x + width * 0.24, y: shore - CGFloat(floor), width: width * 0.48, height: 1)
                    context.fill(Path(window), with: .color(.yellow.opacity(0.47)))
                }
            }
            for fraction in [0.08, 0.16, 0.86, 0.92] {
                let scale: CGFloat = fraction == 0.16 || fraction == 0.86 ? 0.78 : 1.1
                palm(&context, at: CGPoint(x: size.width * fraction, y: shore), scale: scale, leaningLeft: fraction > 0.5)
            }
            context.fill(Path(CGRect(x: 0, y: shore, width: size.width, height: size.height - shore)), with: .color(ink))
            for index in 0..<26 {
                let x = size.width * CGFloat((index * 17) % 53) / 53
                let streak = CGRect(x: x, y: shore + CGFloat((index * 7) % 10), width: CGFloat(5 + index % 13), height: 1)
                context.fill(Path(streak), with: .color(.white.opacity(0.22)))
            }
        }
        .foregroundStyle(ink)
    }
}
