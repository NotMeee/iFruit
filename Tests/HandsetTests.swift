import XCTest

final class HandsetTests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["unlock"].exists { app.buttons["unlock"].tap() }
        _ = get("reminderCard")
    }
    private func item(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    @discardableResult private func get(_ id: String, file: StaticString = #filePath, line: UInt = #line)
        -> XCUIElement
    {
        let found = item(id)
        if !found.exists {
            XCTAssertTrue(found.waitForExistence(timeout: 5), "Missing \(id)", file: file, line: line)
        }
        return found
    }
    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        get(id, file: file, line: line).tap()
    }
    private func open(_ id: String) {
        tap("app." + id)
        XCTAssertTrue(item("system.home").waitForExistence(timeout: 4), "Cannot open \(id)")
    }
    private func home() {
        tap("system.home")
        XCTAssertTrue(item("reminderCard").waitForExistence(timeout: 4))
    }
    private func capture(_ name: String) {
        // Transition animations can outlast the first accessibility snapshot.
        let painted = expectation(description: "Frame rendered for \(name)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) { painted.fulfill() }
        wait(for: [painted], timeout: 2)
        let data = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        data.name = name
        data.lifetime = .keepAlways
        add(data)
    }
    private func wait(_ id: String, value: String) {
        let match = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", value), object: get(id))
        XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: 5), .completed, id)
    }
    private func back() { app.navigationBars.buttons.firstMatch.tap() }
    private func restart() {
        app.terminate()
        app.launch()
        _ = get("reminderCard")
    }

    func testAHome() {
        let icons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'app.'"))
        XCTAssertEqual(icons.count, 14)
        for n in 0..<icons.count { XCTAssertTrue(icons.element(boundBy: n).isHittable) }
        capture("desktop")
        get("app.phone").press(forDuration: 0.62)
        XCTAssertEqual(get("selectedApp").label, "联系人")
        tap("desktop.lock")
        _ = get("unlock")
        capture("lock")
        app.swipeUp()
        tap("reminderCard")
        _ = get("notice.missed")
        capture("alerts")
        tap("notice.missed")
        _ = get("calls.detail.call")
        capture("contact")
        tap("calls.detail.message")
        _ = get("title")
        capture("message")
        tap("conversation.contact")
        _ = get("calls.detail.call")
        tap("calls.detail.message")
        tap("system.recent")
        _ = get("resume.messages")
        capture("recents")
        tap("resume.messages")
        _ = get("title")
        tap("back")
        _ = get("chat-vince")
        home()
    }

    func testZVisualTour() {
        capture("desktop")
        tap("desktop.lock")
        _ = get("unlock")
        capture("lock")
        tap("unlock")
        tap("reminderCard")
        _ = get("reminders.back")
        capture("alerts")
        tap("noticeHome")
        for (name, control) in [
            ("messages", "chat-nina"), ("garage", "addCar"), ("rides", "book"), ("phone", "calls.suggested"),
            ("camera", "shutter"), ("wallet", "checking"), ("fitness", "fitness.strength"),
            ("gallery", "albumMine"),
            ("snap", "tab-explore"), ("news", "news.saved"), ("weather", "weather.unit"), ("scanner", "scan"),
            ("estate", "listing.0"), ("settings", "settings.paper"),
        ] {
            open(name)
            XCTAssertTrue(get(control).isHittable, "Not visible in \(name)")
            let title = ["phone": "contacts", "wallet": "bank", "estate": "listings"][name] ?? name
            capture(title)
            if name == "settings" {
                tap("settings.paper")
                _ = get("wall.wall00")
                capture("papers")
            }
            home()
        }
        tap("desktop.recent")
        _ = get("resume.settings")
        capture("recents")
        tap("switch.home")
        _ = get("reminderCard")
    }

    func testBNotices() {
        tap("reminderCard")
        tap("notice.chat-nina")
        _ = get("choice-0")
        tap("choice-0")
        tap("quick")
        home()
        tap("reminderCard")
        tap("notice.news")
        _ = get("news.bookmark")
        capture("article")
        tap("news.bookmark")
        tap("system.alerts")
        tap("notice.snap")
        _ = get("author-p01")
        capture("socialDetail")
        home()
        tap("reminderCard")
        _ = get("notice.chat-nina")
        tap("clear.chat-nina")
        tap("noticeHome")
        restart()
        tap("reminderCard")
        XCTAssertFalse(item("notice.chat-nina").exists)
        XCTAssertFalse(item("notice.news").exists)
        XCTAssertFalse(item("notice.snap").exists)
    }

    func testCamera() {
        open("camera")
        tap("cameraGrid")
        tap("filterNext")
        _ = get("shutter")
        capture("camera")
        tap("shutter")
        _ = get("photoSaved")
        tap("openGallery")
        _ = get("albumMine")
        capture("gallery")
        tap("albumMine")
        tap("photo0")
        tap("favoritePhoto")
        capture("photo")
        tap("postPhoto")
        _ = get("filter-1")
        tap("filter-1")
        capture("composer")
        let field = get("newCaption")
        field.tap()
        field.typeText("Hello iFruit")
        tap("savePost")
        XCTAssertTrue(app.buttons["Hello iFruit"].waitForExistence(timeout: 5))
        capture("posted")
        home()
        restart()
        open("gallery")
        tap("albumMine")
        tap("photo0")
        tap("wallpaperPhoto")
        _ = get("reminderCard")
        open("settings")
        tap("settings.paper")
        tap("wall.wall00")
        home()
    }

    func testCrossApp() {
        open("settings")
        tap("settings.ring")
        tap("system.alerts")
        tap("reminders.back")
        _ = get("tone.2")
        tap("system.recent")
        tap("resume.settings")
        _ = get("tone.2")
        home()
        open("gallery")
        tap("albumPersonal")
        tap("photo0")
        tap("system.alerts")
        tap("reminders.back")
        tap("scanPhoto")
        _ = get("replacePhoto")
        _ = get("scan")
        capture("galleryScanner")
        home()
        open("scanner")
        _ = get("next")
        home()
    }

    func testContacts() {
        open("phone")
        _ = get("calls.suggested")
        capture("contacts")
        tap("calls.search")
        let field = get("calls.query")
        field.tap()
        field.typeText("vince")
        tap("calls.person.vince")
        tap("calls.detail.favorite")
        tap("calls.detail.call")
        _ = get("calls.timer")
        tap("calls.mute")
        tap("calls.speaker")
        capture("call")
        tap("calls.hangup")
        tap("calls.tab.recents")
        capture("callHistory")
        tap("calls.tab.keypad")
        tap("calls.pad.5")
        tap("calls.pad.1")
        tap("calls.pad.call")
        tap("calls.hangup")
        home()
    }

    func testEstates() {
        open("estate")
        _ = get("listing.0")
        capture("listings")
        XCTAssertEqual(get("estate.balance").label, "$86,920")
        tap("listing.0")
        tap("estate.buy")
        app.sheets.buttons["确认购买"].firstMatch.tap()
        _ = get("deed")
        capture("owned")
        tap("estate.bank")
        _ = get("checking")
        capture("bank")
        home()
        restart()
        open("estate")
        XCTAssertEqual(get("estate.balance").label, "$58,170")
        tap("listing.0")
        _ = get("deed")
        XCTAssertFalse(item("estate.buy").exists)
    }

    func testIntegrated() {
        for (name, control) in [
            ("messages", "chat-nina"), ("garage", "addCar"), ("rides", "choose"), ("wallet", "checking"),
            ("snap", "author-p01"), ("scanner", "library"),
        ] {
            open(name)
            _ = get(control)
            capture(name)
            if name == "rides" {
                tap("choose")
                _ = get("standard")
            }
            if name == "wallet" { tap("checking") }
            if name == "snap" { tap("comments-p01") }
            home()
        }
    }

    func testLocalTools() {
        open("news")
        _ = get("news.saved")
        capture("news")
        tap("news.article.lead")
        _ = get("news.bookmark")
        home()
        open("weather")
        _ = get("weather.unit")
        capture("weather")
        tap("weather.unit")
        tap("weather.hour.1")
        _ = get("weather.hourInfo")
        home()
        open("fitness")
        _ = get("fitness.strength")
        capture("fitness")
        tap("fitness.strength")
        tap("fitness.train")
        _ = get("fitness.result")
        home()
        open("gallery")
        tap("albumPersonal")
        tap("photo0")
        _ = get("favoritePhoto")
        capture("sample")
    }

    func testScannerAndDispatch() {
        open("garage")
        tap("vehicle_Comet S2")
        tap("mainService")
        tap("confirmCharge")
        home()
        open("scanner")
        get("scan").press(forDuration: 0.95)
        XCTAssertTrue(get("target").label.contains("AMG"))
        capture("scanResult")
        tap("continue")
        home()
        tap("reminderCard")
        XCTAssertTrue(item("notice.delivery").waitForExistence(timeout: 16))
        capture("delivery")
        tap("notice.delivery")
        _ = get("history")
        home()
        open("rides")
        tap("book")
        _ = get("track")
        home()
        tap("reminderCard")
        XCTAssertTrue(item("notice.ride").waitForExistence(timeout: 13))
        tap("notice.ride")
        tap("board")
        _ = get("talk")
        capture("journey")
        tap("skip")
        app.buttons["确认"].firstMatch.tap()
        _ = get("paid")
        home()
    }

    func testSystemMode() {
        open("settings")
        tap("settings.layout")
        app.segmentedControls.buttons["10"].tap()
        let quick = get("layout.quick")
        quick.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        home()
        XCTAssertFalse(item("app.rides").exists)
        tap("app.gallery")
        XCTAssertEqual(get("selectedApp").label, "相册")
        capture("early")
        tap("selectedApp")
        _ = get("albumPersonal")
        home()
        tap("app.settings")
        tap("selectedApp")
        tap("settings.layout")
        app.segmentedControls.buttons["14"].tap()
        get("layout.quick").coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        get("layout.lock").coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        app.terminate()
        app.launch()
        tap("unlock")
        open("settings")
        tap("settings.layout")
        get("layout.lock").coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        home()
    }

    func testYClear() {
        tap("reminderCard")
        capture("noticeBefore")
        tap("reminders.clear")
        _ = get("reminders.cancel")
        capture("confirm")
        tap("reminders.cancel")
        XCTAssertTrue(get("reminders.clear").isEnabled)
        capture("noticeAfter")
        let clear = get("reminders.clear")
        XCTAssertTrue(clear.isHittable)
        let center = clear.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: center.midX, dy: center.midY)).tap()
        tap("reminders.cancel")
        tap("reminders.clear")
        tap("reminders.confirm")
        _ = get("reminders.empty")
        tap("noticeHome")
        restart()
        tap("reminderCard")
        _ = get("reminders.empty")
    }

    func testSettings() {
        open("settings")
        _ = get("settings.paper")
        capture("settings")
        tap("settings.paper")
        _ = get("wall.wall01")
        capture("papers")
        tap("wall.wall01")
        wait("wall.wall01", value: "1")
        back()
        tap("settings.ring")
        tap("tone.3")
        capture("tones")
        back()
        tap("settings.language")
        home()
        capture("english")
        restart()
        XCTAssertEqual(get("selectedApp").label, "WhatUp")
        open("messages")
        XCTAssertTrue(app.staticTexts["WhatUp"].waitForExistence(timeout: 4))
        home()
        open("settings")
        tap("settings.ring")
        wait("tone.3", value: "1")
        back()
        tap("settings.paper")
        wait("wall.wall01", value: "1")
        tap("wall.wall00")
        back()
        tap("settings.language")
        home()
    }

    func testProfileAndLayout() {
        open("settings")
        tap("settings.me")
        tap("avatar.portrait2")
        let field = get("owner.name")
        field.tap()
        field.typeText(" 17\n")
        tap("owner.save")
        tap("settings.layout")
        app.segmentedControls.buttons["13"].tap()
        home()
        XCTAssertFalse(item("app.estate").exists)
        XCTAssertTrue(item("app.wallet").exists)
        capture("layout13")
        restart()
        open("fitness")
        XCTAssertTrue(app.staticTexts["Jason 17"].waitForExistence(timeout: 4))
        home()
        open("settings")
        tap("settings.layout")
        app.segmentedControls.buttons["14"].tap()
        home()
        XCTAssertTrue(get("app.estate").isHittable)
    }

    func testZWalkthrough() throws {
        // Use a fresh test device for a screen recording, without changing the product's clock or animations.
        func hold(_ duration: Double) {
            let pause = expectation(description: "View on screen")
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { pause.fulfill() }
            wait(for: [pause], timeout: duration + 2)
        }
        try XCTSkipUnless(get("app.phone").value as? String == "有新提醒", "Start on a clean simulator")
        print("iFruitVideoBegin")
        hold(2.45)
        tap("desktop.lock")
        hold(1.55)
        app.swipeUp()
        hold(0.45)
        tap("reminderCard")
        hold(1.25)
        tap("notice.missed")
        hold(1.05)
        tap("calls.detail.message")
        _ = get("conversation.contact")
        hold(1.65)
        home()
        hold(0.35)
        open("camera")
        tap("cameraGrid")
        hold(0.62)
        tap("filterNext")
        hold(0.75)
        tap("shutter")
        _ = get("photoSaved")
        hold(0.64)
        tap("openGallery")
        hold(1.05)
        tap("albumMine")
        hold(0.62)
        tap("photo0")
        hold(0.72)
        tap("favoritePhoto")
        hold(0.48)
        tap("wallpaperPhoto")
        _ = get("reminderCard")
        hold(1.55)
        open("settings")
        hold(0.76)
        tap("settings.paper")
        hold(1.3)
        tap("wall.wall01")
        hold(0.38)
        home()
        hold(0.76)
        open("wallet")
        _ = get("checking")
        hold(1.24)
        home()
        hold(0.3)
        open("snap")
        _ = get("author-p01")
        hold(1.25)
        home()
        hold(0.3)
        open("weather")
        hold(0.62)
        tap("weather.unit")
        hold(0.85)
        tap("system.recent")
        hold(0.6)
        app.swipeLeft()
        hold(1.12)
        tap("switch.home")
        _ = get("reminderCard")
        hold(1.8)
        print("iFruitVideoEnd")
        hold(1.5)
    }
}
