import Foundation

enum Stories {
    static let names = [
        "nina": Words("妮娜", "Nina"), "vince": Words("文森特", "Vince"), "tracy": Words("翠西", "Tracy"),
        "ruby": Words("露比", "Ruby"), "benny": Words("本尼叔", "Uncle Benny"), "mia": Words("米娅", "Mia"),
        "archie": Words("阿奇", "Archie"), "sol": Words("索尔", "Sol"), "lee": Words("小李", "Lee"),
        "jo": Words("乔", "Jo"), "otis": Words("奥蒂斯", "Otis"), "rae": Words("蕾", "Rae"),
        "radio": Words("调频 97.3", "FM 97.3"), "surf": Words("浪人俱乐部", "Surf Club"),
        "flat": Words("404 号公寓", "Apartment 404"), "night": Words("今夜不打烊", "Open All Night")
    ]
    static let portraits = ["jo","otis","rae","tom","ken","nina","sol","archie","mia","lee","tracy","ruby","vince","benny"]
    static func start(now: Date = Date()) -> Book {
        typealias M = Message
        typealias C = Choice
        var chats = [Chat]()
        func add(_ id: String, _ minutes: Int, _ unread: Int, _ log: [M], _ answers: [C], _ avatar: String? = nil, _ people: [String]? = nil) {
            let date = now.addingTimeInterval(-Double(minutes)*60)
            var history = log
            for i in history.indices { history[i].date = date.addingTimeInterval(-45*Double(log.count-1-i)) }
            chats.append(Chat(id:id,title:names[id]!,avatar:avatar ?? id,people:people ?? [id],unread:unread,log:history,choices:answers,edited:date))
        }
        add("nina", 2, 3, [
            M("nina","你今天还加班？","Working late again?"),
            M("me","不加了。今天准点溜。","Nope. Out on the dot."),
            M("nina","那就好，我有个地方想带你去。","Good. There’s a place I want to show you."),
            M("me","这次不用翻墙吧？","No climbing fences this time?"),
            M("nina","就这儿。昨天拍的，没加滤镜。","Right here. Yesterday, no filter.",.photo("dusk")),
            M("nina","从白色小屋旁边的木栈道走。","Take the boardwalk by the white hut.",.place(.beach)),
            M("nina","今天要不要一起看日落？🌅","Catch the sunset with me today? 🌅")
        ],[
            C("改天吧，今晚有约了","Rain check? I’ve got plans.",M("nina","行吧，那我就勉为其难吃掉你那份冰淇淋了。","Fine. Guess I’ll have to eat your ice cream too.")),
            C("去！我带冰啤酒","I’m in! I’ll bring beer.",M("nina","好耶！再带条毯子？上次回家鞋里全是沙。","Yes! Bring a blanket? I’m still finding sand in my shoes."),[
                C("毯子在后备厢","It’s in the trunk.",M("nina","那我负责挑音乐。六点见 💙","I’ll pick the music then. See you at six 💙")),
                C("我借两把躺椅吧","I’ll borrow beach chairs.",M("nina","豪华套餐！那我去买点水果。","Fancy! I’ll get fruit."))])
        ])
        add("surf", 8, 2, [
            M("jo","风停了，今天谁去试水？","Wind’s gone. Who’s coming out?"),
            M("sol","我可以。上回那块板找到了吗？","I’m in. Find that board yet?"),
            M("me","找到了。被隔壁摊主拿去当招牌了。","Yep. The guy next door made a sign out of it."),
            M("jo","怪不得上面写着椰子三块一个 😂","That explains the $3 coconuts 😂"),
            M("sol","救生员说北边的浪已经起来了。","Lifeguard says it’s picking up north of here.",.place(.beach)),
            M("jo","下水前来一张合照吧。谁有防水相机？","Group photo first! Who’s got a waterproof camera?")
        ],[
            C("我有，等我十分钟","I do. Give me ten.",M("jo","记得装卡！上回白摆了半天造型。","Bring a memory card! We posed for nothing last time.")),
            C("索尔的还没修好？","Is Sol’s still broken?",M("sol","修好了！正好给你们看看上次那张。","Fixed it! Look what I got last time.",.photo("wave")))
        ],"wave",["jo","sol","archie"])
        add("vince",19,1,[
            M("vince","还记得高中时车库墙上那张海报吗？","Remember that poster in the garage back in school?"),
            M("me","你贴歪的那张？","The one you hung crooked?"),
            M("vince","人家今天来店里保养了。","Guess what rolled into the shop today.",.photo("car")),
            M("me","你手上都是机油，离远点。","Greasy hands. Step away."),
            M("vince","车主让我开出去转一圈，副驾留给你？","Owner said I could take it for a spin. Shotgun?")
        ],[C("先发个位置","Send me a pin.",M("vince","跟着引擎声走。","Follow the sound of the engine.",.place(.garage))),C("别动，我马上来","Don’t move. On my way.",M("vince","我在门口。穿双干净鞋！","I’m outside. Clean shoes only!"))])
        add("ruby",39,0,[
            M("ruby","你那杯老样子？","Your usual?"),M("me","嗯。杯子上这次别画猪头了。","Please. No more pigs on the lid."),
            M("ruby","那是你的侧脸。","That was your profile."),M("ruby","今天换个图案，怎么样？☕️","Tried something new today. Thoughts? ☕️",.photo("cup"))
        ],[C("可以出师了","You’ve made it.",M("ruby","那请这位老师把上周的账结一下。","Then how about settling last week’s tab, professor?")),C("还是猪头好","I miss the pig.",M("ruby","好嘞，明天给你画全身的。","Okay! A full-length portrait tomorrow."))])
        add("flat",66,4,[
            M("lee","有人动过客厅的路由器吗？","Anyone touch the router?"),M("me","我一早就出门了。","Left early this morning."),
            M("mia","网又断了？","Wi-Fi down again?"),M("lee","是的。我找到嫌疑人了。","Yep. Found the culprit.",.photo("cat")),
            M("mia","不接受抓捕，除非有罐头。","Won’t surrender without tuna."),M("lee","谁回来的时候顺路买点猫粮？","Can somebody pick up cat food on the way back?")
        ],[C("我买，金枪鱼味对吧？","Tuna, right? I’ll get it.",M("mia","对，买小罐的。他不吃隔夜的。","Yes, small cans. His majesty hates leftovers.")),C("看一下冰箱顶上","Check the top of the fridge.",M("lee","你是懂藏东西的！还有整整六罐。","You know how to stash things! Six cans left."))],"cat",["mia","lee"])
        add("benny",93,0,[
            M("benny","上周的钓点封了。","Last week’s fishing spot is closed.",.expired),M("me","那周末不出海了？","No boat trip this weekend?"),
            M("benny","船都修好了。到老地方等我。","Just fixed the boat. Meet me at the usual spot.",.place(.pier)),M("benny","给你留了根新竿，来不来？","Saved you a new rod. Coming?")
        ],[C("这次我买饵","I’ll bring the bait.",M("benny","买虾，别买昨晚你吃剩的那些。","Shrimp, please. No leftovers this time.")),C("周末得上班","Working this weekend.",M("benny","那我给你留两条鱼，晚上过来拿。","I’ll save you a couple of fish. Pick them up after work."))])
        add("night",148,0,[
            M("otis","演出提前一小时！","Show starts an hour earlier!"),M("tracy","你这是第几版时间表了？","Which version is this now?"),
            M("me","票我拿到了。","Got the tickets."),M("otis","后门碰头，报我的名字就行。","Meet backstage. Just tell them my name.",.place(.club))
        ],[C("你真名叫什么？","Your real name?",M("tracy","笑死，我也一直想问。","I’ve been dying to ask too.")),C("收到，留个车位","Save me a parking space.",M("otis","停乐队的面包车旁，别挡卸货口。","Next to the band van. Keep the loading dock clear."))],"night",["otis","tracy","rae"])
        add("mia",215,0,[
            M("mia","把你窗外的天拍给我看看。","Show me the sky outside your window."),M("me","这都看腻了，怎么了？","Same old view. Why?",.photo("palms")),
            M("mia","我在给明信片找封面。","Looking for a postcard cover."),M("mia","这张绝了！能借我印几张吗？","That’s perfect! Can I make a few prints?")
        ],[C("给我寄一张就行","Mail me one.",M("mia","那我得给你写满一整页。","I’ll fill the entire back then.")),C("等我找高清原图","Let me find the original.",M("mia","太好了，印出来可以少点噪点。","Great! That’ll cut down on the grain."))])
        add("archie",335,0,[
            M("archie","我可能干了件蠢事。","I may have done something stupid."),M("me","你又买摩托了？","Another bike?"),
            M("archie","你怎么知道的？！","How did you know?!",.photo("bike")),M("archie","能在你车库停两天吗？就两天。","Can it live in your garage for two days? Just two.")
        ],[C("上次你也这么说","That’s what you said last time.",M("archie","这次真的，我写保证书。","I mean it. I’ll put it in writing.")),C("行，钥匙放老地方","Sure, key’s in the usual spot.",M("archie","救命恩人！我顺便给你洗车。","Lifesaver! I’ll wash your car while I’m there."))])
        add("tracy",583,0,[
            M("tracy","看谁把沙发占了。","Look who took over the couch.",.photo("dog")),M("me","我早说该买个大的。","Told you to get a bigger one."),
            M("tracy","大的也是他一个人睡。","He’d take the whole thing too."),M("tracy","明早一起遛狗吗？","Walk with us tomorrow morning?")
        ],[C("明早八点见","Eight tomorrow.",M("tracy","他六点就会挠你的门了。","He’ll be scratching your door by six.")),C("我需要补觉","I need the sleep.",M("tracy","那就替我多睡两小时 🥲","Get two extra hours for me 🥲"))])
        add("sol",960,0,[
            M("sol","潜水课终于结束了。","Finally finished my dive lessons."),M("me","水下感觉怎么样？","What’s it like down there?"),
            M("sol","安静，手机没信号，还交到一群新朋友。","Quiet, no signal, and I made friends.",.photo("boat")),M("sol","下次换你来试试？","Your turn next time?")
        ],[C("教练联系方式发我","Send the instructor’s details.",M("sol","她每天上午都在这儿。","She’s here every morning.",.place(.pier))),C("我还是在岸上等你","I’ll stay on land.",M("sol","好吧，负责帮我看着拖鞋。","Okay, keep an eye on my sandals."))])
        add("lee",1510,0,[
            M("lee","你要的那家店还开着。","Your pizza place is still open."),M("me","居然还没倒闭？","Still in business?!"),
            M("lee","别这么说，今晚第二张半价。","Hey now. Second pie’s half off.",.photo("pizza")),M("lee","要不我们拼个单？","Want to split an order?")
        ],[C("加双份芝士","Double cheese.",M("lee","你那份单独装，我怕粘一块。","Separate boxes. Don’t want them stuck together.")),C("刚吃过了","Already ate.",M("lee","懂了，两张都归我。","Fine, both for me."))])
        return Book(chats:chats)
    }
}
