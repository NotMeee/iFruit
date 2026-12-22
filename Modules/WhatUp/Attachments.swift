import SwiftUI

struct PhotoView: View {
    @EnvironmentObject var store: InboxStore
    @Environment(\.dismiss) var dismiss
    let key: String
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width * min(4,max(1,zoom*pinch))
            ScrollView([.horizontal,.vertical],showsIndicators:false) {
                Image.local(key).resizable().scaledToFit().frame(width:w,height:w)
                    .frame(minHeight:geo.size.height)
                    .onTapGesture(count:2) { withAnimation { zoom = zoom == 1 ? 2 : 1 } }
            }.simultaneousGesture(MagnificationGesture().updating($pinch) { a,b,_ in b = a }.onEnded { zoom = min(4,max(1,zoom*$0)) })
        }.background(Color.black.ignoresSafeArea()).overlay(alignment:.topTrailing) {
            Button { dismiss() } label: { Image(systemName:"xmark").foregroundColor(.white).frame(width:44,height:44).background(.black.opacity(0.65),in:Circle()) }
                .padding(12).accessibilityLabel(store.t("关闭","Close")).accessibilityIdentifier("close")
        }.statusBarHidden()
    }
}

struct PickerPanel: View {
    @EnvironmentObject var store: InboxStore
    @Environment(\.dismiss) var dismiss
    var choose: (Attachment) -> Void
    @State private var places = false
    var body: some View {
        NavigationStack {
            VStack {
                Picker("",selection:$places) {
                    Text(store.t("照片","Photos")).tag(false)
                    Text(store.t("位置","Locations")).tag(true)
                }.pickerStyle(.segmented).padding(.horizontal)
                if places {
                    List(Spot.all) { spot in
                        Button { dismiss(); choose(.place(spot)) } label: {
                            Label(spot.name(store.en),systemImage:spot.symbol)
                        }.accessibilityIdentifier("pick-"+spot.id)
                    }.listStyle(.plain)
                } else {
                    ScrollView {
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:3),spacing:5) {
                            ForEach(Attachment.photos,id:\.self) { key in
                                Button { dismiss(); choose(.photo(key)) } label: {
                                    Image.local(key).resizable().aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:6))
                                }.accessibilityIdentifier("pick-"+key).accessibilityLabel(key)
                            }
                        }.padding(.horizontal,12)
                    }
                }
            }.navigationTitle(store.t("发送至对话","Send to chat")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(store.t("取消","Cancel")) { dismiss() } }
        }.presentationDetents([.medium,.large])
    }
}

struct MapPanel: View {
    @EnvironmentObject var store: InboxStore
    @Environment(\.dismiss) var dismiss
    let spot: Spot
    var body: some View {
        let placed = store.book.destination == spot
        NavigationStack {
            VStack(spacing:0) {
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    ZStack {
                        StreetPlan()
                        ForEach(Spot.all) { p in
                            if p != spot {
                                Image(systemName:p.symbol).font(.system(size:13)).foregroundColor(Color.ocean.opacity(0.68))
                                    .padding(6).background(.white,in:Circle()).position(x:p.x*w,y:p.y*h)
                            }
                        }
                        Text(store.t("月牙湾","Crescent Bay")).foregroundColor(.ocean.opacity(0.6)).font(.system(size:14,weight:.medium)).rotationEffect(.degrees(-68)).position(x:w*0.88,y:h*0.48)
                        VStack(spacing:4) {
                            Text(spot.name(store.en)).font(.system(size:16,weight:.semibold)).padding(.horizontal,12).padding(.vertical,7).background(.white,in:Capsule())
                            Image(systemName:"mappin.circle.fill").font(.system(size:40)).symbolRenderingMode(.palette).foregroundStyle(.white,.pink)
                        }.shadow(color:.black.opacity(0.14),radius:4,y:2).position(x:spot.x*w,y:max(43,spot.y*h-20))
                    }.clipped()
                }
                VStack(spacing:13) {
                    Text(store.t("月牙湾 · 虚构地图","Crescent Bay · Fictional map")).font(.footnote).foregroundColor(.secondary)
                    Button { store.update { $0.destination = placed ? nil : spot }; dismiss() } label: {
                        Label(placed ? store.t("清除目的地","Clear destination") : store.t("设为目的地","Set destination"),systemImage:placed ? "xmark" : "location.fill")
                            .font(.headline).foregroundColor(.white).frame(maxWidth:.infinity).padding(14).background(Color.sea,in:Capsule())
                    }.accessibilityIdentifier("destination")
                }.padding(18)
            }.navigationTitle(spot.name(store.en)).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(store.t("关闭","Close")) { dismiss() } }
        }.presentationDetents([.medium,.large])
    }
}

private struct StreetPlan: View {
    var body: some View {
        Canvas { ctx,s in
            let w = s.width,h = s.height
            let water = Color(red:0.56,green:0.81,blue:0.92)
            ctx.fill(Path(CGRect(origin:.zero,size:s)),with:.color(water))
            var land = Path()
            land.move(to:.zero); land.addLine(to:CGPoint(x:0.9*w,y:0))
            land.addCurve(to:CGPoint(x:0.71*w,y:0.45*h),control1:CGPoint(x:0.78*w,y:0.14*h),control2:CGPoint(x:0.74*w,y:0.29*h))
            land.addLine(to:CGPoint(x:0.75*w,y:0.56*h)); land.addLine(to:CGPoint(x:0.62*w,y:0.7*h))
            land.addLine(to:CGPoint(x:0.59*w,y:h)); land.addLine(to:CGPoint(x:0,y:h)); land.closeSubpath()
            ctx.stroke(land,with:.color(Color(red:0.99,green:0.92,blue:0.7)),lineWidth:20)
            ctx.fill(land,with:.color(.white)); ctx.clip(to:land)
            ctx.rotate(by:.degrees(14))
            for x in -1...15 { for y in -7...27 {
                let rect = CGRect(x:x*39,y:y*30,width:35,height:26)
                let park = (x*13+y*7)%17 == 0
                ctx.fill(Path(roundedRect:rect,cornerRadius:2),with:.color(park ? Color(red:0.65,green:0.85,blue:0.7) : Color(red:0.87,green:0.89,blue:0.9)))
                if !park { ctx.fill(Path(roundedRect:rect.insetBy(dx:5,dy:5),cornerRadius:2),with:.color(.gray.opacity(0.14))) }
            }}
            for x in [115,271,388] { ctx.fill(Path(CGRect(x:x,y:-200,width:8,height:1100)),with:.color(Color(red:1,green:0.92,blue:0.68))) }
            for y in [58,178,328] { ctx.fill(Path(CGRect(x:-30,y:y,width:710,height:7)),with:.color(Color(red:1,green:0.92,blue:0.68))) }
        }
    }
}
