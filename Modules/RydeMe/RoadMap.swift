import SwiftUI

enum TileState { case loading, visible, unavailable }

// Both providers share the ride overlay and controls. Their searches, coordinates
// and itineraries stay with the provider that produced them.
struct RoadMap: View {
    @EnvironmentObject private var store: RideStore
    @State private var tiles: TileState = .loading
    @State private var revision = 0
    let start: GeoPoint?
    let end: GeoPoint?
    let path: [GeoPoint]
    let progress: Double?
    let nearby: [GeoPoint]
    let follow: Bool
    let refocus: Int
    let onPick: ((GeoPoint) -> Void)?

    var body: some View {
        let city = store.onlineMap == .city
        let en = store.en
        StreetMap(start: start, end: end, path: path, progress: progress,
                  nearby: nearby, follow: follow, refocus: refocus, onPick: onPick,
                  city: city, english: en, tileState: { tiles = $0 })
            .accessibilityIdentifier(progress == nil ? "streetMap" : "vehicleMap")
            .id("\(city)-\(en)-\(revision)")
            .overlay(alignment: .bottomLeading) {
                if city {
                    HStack(alignment: .bottom, spacing: 4) {
                        NorthBadge().allowsHitTesting(false).accessibilityHidden(true).padding(.bottom, 5)
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 0) {
                            if tiles == .unavailable {
                                HStack(spacing: 8) {
                                    Text(en ? "Map unavailable" : "底图未加载")
                                    Button(en ? "Retry" : "重试") { tiles = .loading; revision += 1 }
                                        .accessibilityIdentifier("retryTiles").foregroundStyle(Color.lagoon)
                                    if store.active == nil && store.planner.task != .matching {
                                        Button(MapMode.apple.title(en)) { store.switchMap(.apple) }
                                            .foregroundStyle(Color.price).accessibilityIdentifier("fallbackApple")
                                    }
                                }.font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.75).padding(9)
                                    .background(Color.ink.opacity(0.96), in: Capsule()).buttonStyle(.plain)
                            } else if tiles == .loading {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.mini).tint(.lagoon)
                                    Text(en ? "Loading map" : "正在加载地图").font(.caption2)
                                }.padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color.ink.opacity(0.9), in: Capsule()).allowsHitTesting(false)
                            }
                            CityInfoButton(compact: true)
                        }
                    }.padding(.leading, 12).padding(.trailing, 5).padding(.bottom, 3)
                }
            }
    }
}

private struct NorthBadge: View {
    var body: some View {
        ZStack {
            Circle().fill(Color.ink.opacity(0.94))
            Circle().inset(by: 2).stroke(.white, lineWidth: 1.35)
            Text("N").font(.system(size: 11, weight: .black, design: .rounded)).offset(y: -8)
            Path { path in
                path.move(to: CGPoint(x: 18, y: 15))
                path.addLine(to: CGPoint(x: 24, y: 28))
                path.addLine(to: CGPoint(x: 18, y: 25))
                path.addLine(to: CGPoint(x: 12, y: 28))
                path.closeSubpath()
            }.fill(Color.flamingo)
        }.frame(width: 36, height: 36).shadow(radius: 3)
    }
}

struct CityInfoButton: View {
    @EnvironmentObject private var store: RideStore
    @State private var open = false
    let compact: Bool
    var body: some View {
        Button { open = true } label: {
            if compact {
                HStack(spacing: 4) {
                    Text("OpenFreeMap · © OpenMapTiles · © OpenStreetMap").font(.system(size: 10, weight: .medium))
                    Image(systemName: "info.circle").font(.system(size: 12, weight: .semibold))
                }.lineLimit(1).minimumScaleFactor(0.77).padding(.vertical, 3).padding(.horizontal, 6)
                    .foregroundStyle(Color.white).background(Color.ink.opacity(0.80), in: RoundedRectangle(cornerRadius: 6))
                    .frame(minHeight: 27).contentShape(Rectangle())
            } else {
                Label(store.en ? "Map data and privacy" : "地图来源与隐私", systemImage: "info.circle")
                    .font(.footnote.weight(.medium)).foregroundStyle(Color.price)
            }
        }.buttonStyle(.plain).accessibilityIdentifier(compact ? "cityCredits" : "mapPrivacy")
            .sheet(isPresented: $open) { CityInfo(en: store.en).presentationDragIndicator(.visible) }
    }
}

private struct CityInfo: View {
    @Environment(\.dismiss) private var dismiss
    let en: Bool
    var body: some View {
        NavigationStack {
            List {
                Section(en ? "City Map" : "城市地图") {
                    Link("OpenFreeMap", destination: URL(string: "https://openfreemap.org/")!)
                    Link("© OpenMapTiles", destination: URL(string: "https://openmaptiles.org/")!)
                    Link("© OpenStreetMap contributors · ODbL", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                    Link("MapLibre Native", destination: URL(string: "https://maplibre.org/")!)
                    Text(en ? "OpenFreeMap receives tile numbers covering the visible area. Previously viewed tiles may be cached on your phone."
                            : "OpenFreeMap 按当前地图范围加载图块，图块编号可反映大致位置。已查看的底图可能缓存在手机上。")
                }
                Section(en ? "Places and routes" : "地点与路线") {
                    Link("Photon · komoot", destination: URL(string: "https://photon.komoot.io/")!)
                    Link("OSRM · FOSSGIS", destination: URL(string: "https://routing.openstreetmap.de/")!)
                    Link("Project OSRM", destination: URL(string: "https://project-osrm.org/")!)
                    Text(en ? "Photon receives search terms and coordinates to find addresses and nearby places. OSRM receives the endpoints of simulated journeys and pickups. Network requests include your IP address. Account details stay on this device."
                            : "查地址及附近地点时，Photon 会收到相关坐标和搜索内容。OSRM 根据乘车和接驾的起终点坐标规划路线。网络服务可见请求的 IP 地址。昵称、余额和账单只保存在本机。")
                    Text(en ? "Apple Maps uses Apple services. The offline map uses neither GPS nor online services. Routes are for simulation only."
                            : "苹果地图使用苹果服务。游戏地图无需定位和联网。路线仅供模拟叫车，不用于实际导航。")
                }
                if let url = Bundle.main.url(forResource: "MapLibre-License", withExtension: "txt"),
                   let text = try? String(contentsOf: url, encoding: .utf8) {
                    DisclosureGroup("MapLibre · BSD 2-Clause") { Text(text).font(.caption) }
                }
            }.font(.subheadline).navigationTitle(en ? "Map data and privacy" : "地图来源与隐私")
                .navigationBarTitleDisplayMode(.inline).toolbar {
                    Button(en ? "Done" : "完成") { dismiss() }.accessibilityIdentifier("closeMapInfo")
                }
        }.tint(.price).preferredColorScheme(.dark)
    }
}
