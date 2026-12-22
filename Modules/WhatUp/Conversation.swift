import SwiftUI

private struct Bubble: Shape {
    var mine: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to:CGPoint(x:-7,y:h))
        p.addQuadCurve(to:CGPoint(x:0,y:h-15),control:CGPoint(x:0,y:h-7))
        p.addLine(to:CGPoint(x:0,y:10))
        p.addQuadCurve(to:CGPoint(x:10,y:0),control:.zero)
        p.addLine(to:CGPoint(x:w-10,y:0))
        p.addQuadCurve(to:CGPoint(x:w,y:10),control:CGPoint(x:w,y:0))
        p.addLine(to:CGPoint(x:w,y:h-10))
        p.addQuadCurve(to:CGPoint(x:w-10,y:h),control:CGPoint(x:w,y:h))
        p.closeSubpath()
        return mine ? p.applying(CGAffineTransform(a:-1,b:0,c:0,d:1,tx:w,ty:0)) : p
    }
}

private struct SendSymbol: View {
    var body: some View {
        Image(systemName:"location.fill").font(.system(size:15,weight:.medium)).rotationEffect(.degrees(45))
            .foregroundColor(.white).frame(width:29,height:29).background(Color.sky,in:Circle())
            .frame(width:40,height:44).contentShape(Rectangle())
    }
}

private enum Panel: Identifiable {
    case edit, pick, map(Spot)
    var id: String { switch self { case .edit: return "edit"; case .pick: return "pick"; case .map(let p): return p.id } }
}
private struct Photo: Identifiable { let id: String }

struct Conversation: View {
    @EnvironmentObject var store: InboxStore
    @Environment(\.dismiss) var dismiss
    let id: String
    @State var firstUnread: UUID?
    @State private var selected: Int?
    @State private var highlight: UUID?
    @State private var draft = ""
    @State private var writing = false
    @FocusState private var focused: Bool
    @State private var panel: Panel?
    @State private var photo: Photo?
    var chat: Chat { store.chat(id) }
    var offered: Bool { chat.pending.isEmpty && !chat.choices.isEmpty }
    var choosing: Bool { offered && !writing }

    var body: some View {
        VStack(spacing:0) {
            topBar
            Divider()
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing:11) {
                            ForEach(chat.log) { message in
                                if message.id == firstUnread {
                                    Text(store.t("新消息","New messages")).font(.system(size:16,weight:.medium))
                                        .foregroundColor(.ocean).padding(.horizontal,10).padding(.vertical,6)
                                        .background(.white.opacity(0.88),in:RoundedRectangle(cornerRadius:6)).padding(.top,14)
                                }
                                line(message,width:geo.size.width)
                            }
                            if !chat.pending.isEmpty {
                                HStack(spacing:9) {
                                    Dots()
                                    Text(store.t("正在输入…","Typing…")).font(.system(size:17))
                                }.padding(12).background(.white,in:Bubble(mine:false)).frame(maxWidth:.infinity,alignment:.leading)
                            }
                            if choosing { replies(width:geo.size.width) }
                        }.padding(.horizontal,22).padding(.top,14).padding(.bottom,10)
                            .frame(minHeight:geo.size.height,alignment:.bottom).frame(maxWidth:.infinity)
                            .contentShape(Rectangle()).onTapGesture { focused = false; highlight = nil }
                        Color.clear.frame(height:1).id("end")
                    }.scrollDismissesKeyboard(.interactively)
                        .onAppear { goDown(proxy,false) }
                        .onChange(of:chat.log.last?.id) { _ in goDown(proxy,true) }
                        .onChange(of:geo.size.height) { _ in goDown(proxy,false) }
                        .onChange(of:focused) { active in
                            guard active else { return }
                            // Scroll again after UIKit has finished installing the keyboard's safe area.
                            DispatchQueue.main.asyncAfter(deadline:.now()+0.4) {
                                if focused { goDown(proxy,false) }
                            }
                        }
                        .onChange(of:choosing) { _ in goDown(proxy,true) }
                }
            }
            if !choosing { composer }
        }.background {
            Image(decorative:UIImage(named:"Sketch")!.cgImage!,scale:3).resizable(resizingMode:.tile).ignoresSafeArea()
        }.toolbar(.hidden,for:.navigationBar)
            .simultaneousGesture(DragGesture(minimumDistance:25).onEnded { value in
                if value.startLocation.x < 22 && value.translation.width > 70 && abs(value.translation.height) < 55 { dismiss() }
            })
            .onAppear {
                store.current = id
                if chat.unread > 0 { store.change(id) { $0.unread = 0 } }
                if let saved = store.drafts[id] { draft = saved; writing = !draft.isEmpty }
            }
            .onDisappear { store.drafts[id] = draft; if store.current == id { store.current = nil } }
            .sheet(item:$panel) { item in
                switch item {
                case .edit: Editor(chat:chat) { _ in }
                case .pick: PickerPanel { attachment in send(attachment:attachment) }
                case .map(let spot): MapPanel(spot:spot)
                }
            }
            .fullScreenCover(item:$photo) { photo in PhotoView(key:photo.id) }
    }
    func goDown(_ proxy: ScrollViewProxy, _ animated: Bool) {
        DispatchQueue.main.async {
            withAnimation(animated ? .easeOut(duration:0.22) : nil) { proxy.scrollTo("end",anchor:.bottom) }
        }
    }
    var topBar: some View {
        HStack(spacing:0) {
            Button { dismiss() } label: {
                Image(systemName:"chevron.left").font(.system(size:21,weight:.medium)).frame(width:48,height:48)
            }.accessibilityLabel(store.t("返回","Back")).accessibilityIdentifier("back")
            if !chat.group, let open = store.openContact {
                Button { open(id) } label: {
                    Image(systemName:"phone.fill").font(.system(size:17)).frame(width:42,height:48).contentShape(Rectangle())
                }.accessibilityLabel(store.t("打开联系人","Open contact")).accessibilityIdentifier("conversation.contact")
            }
            Spacer(minLength:0)
            Button { panel = .edit } label: {
                VStack(spacing:1) {
                    Text(chat.title(store.en)).font(.system(size:19,weight:.semibold)).foregroundColor(.ink).lineLimit(1)
                    if chat.group {
                        Text(store.t("\(chat.people.count+1) 名成员","\(chat.people.count+1) Members")).font(.system(size:16)).foregroundColor(.secondary)
                    }
                }.frame(minHeight:44)
            }.accessibilityIdentifier("title")
            Spacer(minLength:0)
            if !chat.group && store.openContact != nil { Color.clear.frame(width:42,height:1) }
            Button { panel = .edit } label: {
                Face(key:chat.avatar,side:32).frame(width:48,height:48)
            }.accessibilityLabel(store.t("编辑资料","Edit profile")).accessibilityIdentifier("edit")
        }.padding(.horizontal,6).frame(height:chat.group ? 65 : 54).background(Color.white.ignoresSafeArea(edges:.top))
    }
    @ViewBuilder func line(_ msg: Message, width: CGFloat) -> some View {
        let shape = Bubble(mine:msg.mine)
        let maxWidth = min(350,width * 0.83)
        VStack(alignment:.leading,spacing:8) {
            if chat.group && !msg.mine {
                let index = chat.people.firstIndex(of:msg.from) ?? 0
                HStack(spacing:9) {
                    Face(key:store.book.portrait(msg.from),side:25)
                    Text(store.book.name(msg.from)).font(.system(size:16,weight:.semibold)).foregroundColor([Color.purple,Color(red:0.04,green:0.55,blue:0.36),.orange,.blue][index%4])
                }
            }
            if !msg.text(store.en).isEmpty {
                Text(msg.text(store.en)).font(.system(size:18)).lineSpacing(2).foregroundColor(.ink).fixedSize(horizontal:false,vertical:true)
            }
            if let file = msg.attachment { attachment(file,width:maxWidth-26) }
            if highlight == msg.id {
                Text(msg.date.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundColor(.secondary)
            }
        }.padding(.horizontal,13).padding(.vertical,11)
            .background(msg.mine ? Color(red:0.86,green:0.91,blue:1) : Color.white,in:shape)
            .overlay(shape.stroke(Color.ocean.opacity(highlight == msg.id ? 1 : 0),lineWidth:1.2))
            .shadow(color:.black.opacity(0.045),radius:1,y:1)
            .contentShape(Rectangle()).onTapGesture { focused = false; highlight = highlight == msg.id ? nil : msg.id }
            .contextMenu {
                Button { UIPasteboard.general.string = msg.summary(store.en) } label: { Label(store.t("复制","Copy"),systemImage:"doc.on.doc") }
            }
            .frame(maxWidth:maxWidth,alignment:msg.mine ? .trailing : .leading)
            .frame(maxWidth:.infinity,alignment:msg.mine ? .trailing : .leading)
    }
    @ViewBuilder func attachment(_ file: Attachment,width: CGFloat) -> some View {
        switch file {
        case .photo(let key):
            Button { photo = Photo(id:key) } label: {
                Image.local(key).resizable().scaledToFill().frame(width:width-12,height:width-12).clipped()
                    .padding(5).overlay(RoundedRectangle(cornerRadius:5).stroke(.black.opacity(0.14),lineWidth:1))
            }.buttonStyle(.plain).accessibilityLabel(store.t("查看照片","View photo")).accessibilityIdentifier("photo-"+key)
        case .expired, .place:
            let place: Spot? = { if case .place(let p) = file { return p }; return nil }()
            Button { if let place { panel = .map(place) } } label: {
                HStack(spacing:12) {
                    Image(systemName:place?.symbol ?? "mappin").font(.system(size:15,weight:.bold))
                        .foregroundColor(.white).frame(width:29,height:29).background(place == .beach ? Color.pink : Color.cyan,in:Circle())
                    Text(file.label(store.en)).font(.system(size:17,weight:.semibold)).foregroundColor(.ink).multilineTextAlignment(.leading)
                    Spacer(minLength:0)
                    if let place, store.book.destination == place { Image(systemName:"checkmark.circle.fill").foregroundColor(.ocean) }
                }.padding(.horizontal,12).frame(width:width).frame(minHeight:61)
                    .background(Color.mist,in:RoundedRectangle(cornerRadius:6)).overlay(RoundedRectangle(cornerRadius:6).strokeBorder(.black.opacity(0.12),lineWidth:1))
            }.buttonStyle(.plain).disabled(place == nil).opacity(place == nil ? 0.5 : 1).accessibilityIdentifier("pin-"+(place?.id ?? "expired"))
        }
    }
    func replies(width: CGFloat) -> some View {
        VStack(alignment:.trailing,spacing:8) {
            ForEach(chat.choices.indices,id:\.self) { index in
                let on = (selected ?? (chat.choices.count-1)) == index
                HStack(spacing:1) {
                    if index == chat.choices.count - 1 {
                        Button { writing = true; DispatchQueue.main.async { focused = true } } label: {
                            Image(systemName:"keyboard").font(.system(size:20)).foregroundColor(.ocean).frame(width:46,height:40).background(.white,in:Capsule())
                        }.accessibilityLabel(store.t("输入消息","Write a message")).accessibilityIdentifier("write")
                    }
                    Spacer(minLength:10)
                    Button { withAnimation(.easeInOut(duration:0.13)) { selected = index } } label: {
                        Text(chat.choices[index].answer(store.en)).font(.system(size:17,weight:.medium)).foregroundColor(.white)
                            .multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                            .padding(.horizontal,15).padding(.vertical,10).background(Color.sea,in:RoundedRectangle(cornerRadius:21))
                            .padding(2.5).overlay(RoundedRectangle(cornerRadius:23).stroke(Color.ocean.opacity(on ? 1 : 0),lineWidth:1.3))
                    }.accessibilityIdentifier("choice-\(index)")
                    if on {
                        Button { send(choice:index) } label: { SendSymbol() }.accessibilityIdentifier("quick").accessibilityLabel(store.t("发送回复","Send reply"))
                    }
                }
            }
        }.padding(.trailing,-5).padding(.vertical,3)
    }
    var composer: some View {
        HStack(alignment:.bottom,spacing:4) {
            if offered {
                Button { writing = false; focused = false } label: { Image(systemName:"text.bubble").frame(width:35,height:44) }.accessibilityLabel(store.t("快捷回复","Replies"))
            }
            Button { focused = false; panel = .pick } label: {
                Image(systemName:"plus.circle").font(.system(size:25)).frame(width:40,height:44)
            }.accessibilityLabel(store.t("添加附件","Add attachment")).accessibilityIdentifier("add")
            TextField(store.t("输入消息","Message"),text:$draft,axis:.vertical).lineLimit(1...4).focused($focused)
                .padding(.horizontal,13).padding(.vertical,9).background(Color.mist,in:RoundedRectangle(cornerRadius:20))
                .padding(.vertical,2).accessibilityIdentifier("draft")
                .onChange(of:draft) { if $0.count > 1200 { draft = String($0.prefix(1200)) } }
            let blank = draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
            Button { send() } label: { SendSymbol() }.accessibilityIdentifier("send").accessibilityLabel(store.t("发送","Send")).disabled(blank).opacity(blank ? 0.42 : 1)
        }.padding(.horizontal,7).padding(.vertical,7).background(Color.white.ignoresSafeArea(edges:.bottom))
    }
    func send(choice: Int? = nil,attachment: Attachment? = nil) {
        store.change(id) { $0.send(Message("me",draft,nil,attachment),choice:choice) }
        draft = ""; selected = nil; firstUnread = nil; highlight = nil
    }
}

private struct Dots: View {
    @State private var pulse = false
    var body: some View {
        HStack(spacing:3) {
            ForEach(0..<3,id:\.self) { i in
                Circle().fill(Color.ocean).frame(width:8,height:8).opacity(pulse ? 1 : 0.32)
                    .animation(.easeInOut(duration:0.55).repeatForever().delay(Double(i)*0.16),value:pulse)
            }
        }.onAppear { pulse = true }
    }
}
