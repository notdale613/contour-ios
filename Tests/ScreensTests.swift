import XCTest

/// Taps through the app with the invented log and keeps a picture of every screen.
/// The pictures go to the folder in SHOTS (see scripts/simulator.sh).
final class ScreensTests: XCTestCase {
    private var app: XCUIApplication!
    private let folder = ProcessInfo.processInfo.environment["SHOTS"]

    override func setUp() { continueAfterFailure = true }
    private func start(_ more: String...) { app = XCUIApplication(); app.launchArguments = ["-demo"] + more; app.launch(); XCTAssertTrue(app.buttons[more.contains("-open") ? "More" : "Home"].firstMatch.waitForExistence(timeout: 40)); sleep(3) }
    private func shot(_ name: String, wait: UInt32 = 1) {
        sleep(wait)
        let s = XCUIScreen.main.screenshot()
        if let folder { try? s.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png")) }
        // where the buttons are, for the preview that can be tapped through
        if let folder, let tree = try? app.snapshot() {
            var list: [[String: Any]] = []
            func walk(_ e: any XCUIElementSnapshot) {
                if [.button, .cell, .link, .switch].contains(e.elementType), !e.label.isEmpty { list.append(["name": e.label, "x": e.frame.minX, "y": e.frame.minY, "w": e.frame.width, "h": e.frame.height]) }
                e.children.forEach(walk)
            }
            walk(tree)
            try? JSONSerialization.data(withJSONObject: list).write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".json"))
        }
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @discardableResult private func tap(_ name: String) -> Bool {
        let hit = app.buttons.matching(identifier: name).allElementsBoundByIndex.first { $0.isHittable } ?? app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(hit, "No button: " + name); hit?.tap(); return hit != nil
    }
    /// Moves the page up by about half a screen without a swing, so the pictures of a long page overlap.
    private func down() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.75)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.42)), withVelocity: 500, thenHoldForDuration: 0.3)
    }
    /// Pictures of a long page from where it is now to further down.
    private func long(_ name: String, _ more: Int, wait: UInt32 = 1) { shot(name, wait: max(wait, 2)); for i in 2...(more + 1) { down(); shot(name + "\(i)", wait: wait) } }
    private func back() { let b = app.navigationBars.buttons.element(boundBy: 0); if b.exists { b.tap() }; sleep(1) }
    /// Scrolls until the button can be tapped.
    private func find(_ name: String) { for _ in 0..<8 where !app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).allElementsBoundByIndex.contains(where: \.isHittable) { app.swipeUp(velocity: .slow) } }

    /// Putting a backup back onto workouts that Apple Health brought back first. Needs no screen.
    func testBackup() throws {
        func o(_ t: String?) throws -> [String: Any] {
            let text = try XCTUnwrap(t), any = try JSONSerialization.jsonObject(with: Data(text.utf8))
            return try XCTUnwrap(any as? [String: Any])
        }
        let tricky = "a \"quoted\" \\\\ line\n{x},é 🏃"
        func enc(_ t: String) throws -> String { String(decoding: try JSONEncoder().encode(t), as: UTF8.self) }
        let file = try XCTUnwrap(BackupFile(Data((#"{"contour":2,"phone":"me", "docs": {"runs/a":"# + enc(tricky) + #","photos/p":"# + enc("x") + "}}").utf8)))
        XCTAssertEqual(file.phone, "me"); XCTAssertEqual(file.names, ["photos/p", "runs/a"]); XCTAssertEqual(file["runs/a"], tricky); XCTAssertNil(file["no"])
        XCTAssertNotNil(BackupFile(Data(#"{"docs":{},"contour":2}"#.utf8))); XCTAssertNil(BackupFile(Data(#"{"contour":2}"#.utf8))); XCTAssertNil(BackupFile(Data(#"{"docs":{"a":"b"#.utf8))); XCTAssertNil(BackupFile(Data("hello".utf8)))
        let unit = Units.metric; defer { Units.metric = unit }
        Units.metric = true; XCTAssertEqual(Units.words("3 x half mile at 12:30 to 14:15 a mile, then 2 miles"), "3 x 800 m at 7:45 to 8:50 a km, then 3 km"); XCTAssertEqual(Units.words("Easy 5 km"), "Easy 5 km")
        Units.metric = false; XCTAssertEqual(Units.words("4 x 400 m at 7:45 a km, then 1.5 km"), "4 x quarter mile at 12:30 a mile, then 1 mile")
        let here = #"{"day":"2026-12-01","time":"08:00","kind":"run","sec":3600,"dist":10000,"line":"1,1 2,2","title":"","hr":150}"#
        XCTAssertNil(Merge.fill("runs/a", here, here), "nothing is missing")
        let names = try o(Merge.fill("runs/a", here, #"{"day":"2026-12-01","time":"08:00","kind":"run","sec":3600,"dist":10000,"title":"Long one","notes":"Windy","shoe":"s1","ph":["p1"],"rpe":7}"#))
        XCTAssertEqual(names["title"] as? String, "Long one"); XCTAssertEqual(names["ph"] as? [String], ["p1"]); XCTAssertEqual(names["hr"] as? Int, 150)
        XCTAssertNil(Merge.fill("runs/a", here.replacingOccurrences(of: #""title":"""#, with: #""title":"New""#), #"{"kind":"run","title":"Old"}"#), "a newer title stays")
        let cut = #"{"day":"2026-12-02","time":"09:30","kind":"walk","mv":91800,"sec":3000,"dist":8000,"line":"1,1","cut":{"a":600,"o":{"sec":3600}}}"#
        XCTAssertTrue(Merge.trimmed(here, cut)); XCTAssertFalse(Merge.trimmed("", cut)); XCTAssertFalse(Merge.trimmed(cut, cut))
        let back = try o(Merge.fill("runs/a", here, cut))
        XCTAssertEqual(back["sec"] as? Int, 3000); XCTAssertEqual(back["dist"] as? Int, 8000); XCTAssertEqual(back["line"] as? String, "1,1"); XCTAssertNotNil(back["cut"])
        XCTAssertEqual(back["day"] as? String, "2026-12-02"); XCTAssertEqual(back["time"] as? String, "09:30"); XCTAssertEqual(back["kind"] as? String, "walk")
        XCTAssertNil(Merge.fill("runs/a", here, cut, same: true), "an older backup of the same phone undoes nothing")
        let year = try o(Merge.fill("health/y2026", #"{"days":{"2026-12-30":{"rhr":50}}}"#, #"{"days":{"2026-12-30":{"rhr":55,"sleep":7.5},"2026-03-01":{"hrv":60}}}"#))
        let days = try XCTUnwrap(year["days"] as? [String: [String: Any]])
        XCTAssertEqual(days["2026-12-30"]?["rhr"] as? Int, 50); XCTAssertEqual(days["2026-12-30"]?["sleep"] as? Double, 7.5); XCTAssertEqual(days["2026-03-01"]?["hrv"] as? Int, 60)
        let said = try o(Merge.fill("talk/a", #"{"list":[{"text":"New","at":20}]}"#, #"{"list":[{"text":"Old","at":10}]}"#))
        XCTAssertEqual((said["list"] as? [[String: Any]])?.compactMap { $0["text"] as? String }, ["Old", "New"])
        let gone = #"{"ids":{"x":{"ts":1000},"y":{"ts":90000},"k":{"ts":500000}}}"#
        XCTAssertEqual(Merge.unwanted(gone: gone, runs: ["x": #"{"ts":1000}"#, "other": #"{"ts":90010}"#, "k": #"{"ts":500000}"#, "fine": #"{"ts":700000}"#], keep: ["k"]), ["other", "x"])
        XCTAssertEqual(try (o(Merge.fill("config/gone", #"{"ids":{"z":{"ts":1}}}"#, gone))["ids"] as? [String: Any])?.count, 4)
        let set = try o(Merge.fill("config/main", #"{"unit":"km","shoes":[{"id":"a"}]}"#, #"{"unit":"mi","name":"Me","shoes":[{"id":"a"},{"id":"b"}]}"#))
        XCTAssertEqual(set["unit"] as? String, "km"); XCTAssertEqual(set["name"] as? String, "Me"); XCTAssertEqual((set["shoes"] as? [Any])?.count, 2)
    }

    func testHome() {
        start(); shot("home", wait: 3)
        for n in ["feed", "feed2", "feed3", "feed4"] { down(); shot(n, wait: 2) }; app.terminate(); start()
        tap("Add"); shot("menu"); tap("Post"); shot("post", wait: 2); app.typeText("Good week"); tap("Publish"); sleep(3); shot("posted")
        XCTAssertTrue(app.staticTexts["Good week"].waitForExistence(timeout: 5))
        tap("Add"); tap("Manual Activity"); shot("add", wait: 2); tap("Cancel"); sleep(1)
        tap("Search"); long("search", 1); back()
        tap("Notifications"); long("notices", 2); back()
        tap("Claude"); shot("claude"); back()
    }

    func testGroups() {
        start(); tap("Groups"); XCTAssertTrue(app.buttons["Clubs"].waitForExistence(timeout: 20)); long("events", 1); for _ in 0..<2 { app.swipeDown() }; app.buttons["View all"].firstMatch.tap(); shot("set-events", wait: 2); back(); tap("Clubs"); long("clubs", 1); tap("Challenges"); long("challenges", 1)
    }

    func testYou() {
        start(); tap("You"); shot("you", wait: 2)
        for i in 1...8 { down(); shot("progress\(i)") }
        tap("Activities"); XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 3)); long("activities", 6, wait: 2); tap("Gallery"); XCTAssertTrue(app.buttons["More"].isHittable); shot("gallery", wait: 4); tap("More"); XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Statistics'")).firstMatch.isHittable); long("more", 3)
    }

    func testSettings() {
        start(); tap("You"); tap("Settings"); shot("settings", wait: 2)
        for i in 1...5 { down(); shot("settings\(i)") }
        for _ in 0..<5 { app.swipeDown() }
        find("Connect an app or device"); tap("Connect an app or device"); shot("devices"); back()
        for p in ["Your Race Goal", "Training Plans", "Body Measurements", "Training Zones", "Gear", "Weekly Goals", "Statistics", "Trophies", "Restore a Backup"] { find(p); if tap(p) { shot("set-" + p.lowercased().replacingOccurrences(of: " ", with: "-")); back() } }
    }

    func testMuscles() {
        start(); app.staticTexts["Night Weight Training"].exists ? app.staticTexts["Night Weight Training"].firstMatch.tap() : app.staticTexts["Morning Weight Training"].firstMatch.tap()
        long("weights", 2); for _ in 0..<3 { app.swipeDown() }; sleep(1); tap("Change muscles"); shot("muscles"); tap("Back"); 
        // the leg itself, on the body
        let body = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Muscles worked' OR label BEGINSWITH 'Front and back'")).allElementsBoundByIndex.filter(\.exists).max { $0.frame.width < $1.frame.width }  // the page behind the sheet has a smaller one
        XCTAssertNotNil(body); body?.coordinate(withNormalizedOffset: CGVector(dx: 0.195, dy: 0.578)).tap(); sleep(1); XCTAssertTrue(app.buttons["Legs"].isSelected, "Tapping the leg on the body did not pick it"); shot("muscles2"); tap("Save"); sleep(2); shot("lifted")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'legs'")).firstMatch.exists)
    }

    /// Pulling the page down uncovers the map, once more leaves only its edge.
    func testMap() {
        start("-open", "week3b"); sleep(3); shot("run")
        pull(0.5, 0.9); XCTAssertTrue(app.buttons["3D"].waitForExistence(timeout: 3), "Pulling the page down did not open the map"); shot("map", wait: 3)
        if !app.buttons["3D"].exists { tap("Open the map"); sleep(2); shot("map") }
        XCTAssertGreaterThan(light(), 36, "The map is black")
        pull(0.875, 0.98); shot("map-far", wait: 2)
        pull(0.93, 0.8); sleep(1); XCTAssertTrue(app.buttons["3D"].exists)
        tap("Save Route"); XCTAssertTrue(app.buttons["Remove from saved"].waitForExistence(timeout: 6)); tap("3D"); tap("Play the route"); shot("map-play", wait: 1); tap("3D"); tap("Show the activity"); sleep(2)
        XCTAssertFalse(app.buttons["3D"].exists)
    }
    /// How light the middle of the screen is, from 0 to 255.
    private func light() -> Int {
        let s = XCUIScreen.main.screenshot().image, f = UIGraphicsImageRendererFormat(); f.scale = 1
        let i = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8), format: f).image { _ in s.draw(in: CGRect(x: 0, y: -8, width: 8, height: 24)) }
        guard let c = i.cgImage, let d = c.dataProvider?.data as Data?, c.bitsPerPixel == 32 else { return 255 }
        var sum = 0, n = 0; for y in 0..<8 { for x in 0..<8 { for k in 0..<3 { sum += Int(d[y * c.bytesPerRow + x * 4 + k]); n += 1 } } }
        return sum / n
    }
    private func pull(_ a: CGFloat, _ b: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: a)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: b)), withVelocity: 400, thenHoldForDuration: 0.3); sleep(1)
    }

    /// The graphs scroll smoothly, and the page stays where it is while workouts come in.
    func testActivityPage() {
        start("-busy", "-open", "week3b"); sleep(4)
        for i in 1...6 { down(); shot("run\(i)") }
        app.swipeDown(velocity: 300); sleep(1)
        let mark = app.otherElements["Heart Rate"].firstMatch
        XCTAssertTrue(mark.exists); let y = mark.frame.minY
        sleep(12); XCTAssertTrue(mark.exists, "The activity page closed by itself"); XCTAssertEqual(mark.frame.minY, y, accuracy: 1, "The page jumped while workouts came in")
        // up and down over a graph scrolls the page, sideways reads the graph
        mark.swipeUp(); XCTAssertNotEqual(mark.exists ? mark.frame.minY : -999, y, accuracy: 20)
    }

    /// The map opens only when it is asked to, also from a scrolled page, and shows the route again after 3D.
    func testMapStays() {
        start("-open", "week3b"); sleep(3)
        for _ in 0..<3 { app.swipeUp(velocity: .fast) }
        for _ in 0..<2 { app.swipeDown(velocity: 6000) }
        sleep(2); XCTAssertFalse(app.buttons["3D"].exists, "The map opened by itself")
        for _ in 0..<3 { app.swipeDown() }; if app.buttons["3D"].exists { tap("Show the activity"); sleep(1) }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.7)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.62)), withVelocity: 150, thenHoldForDuration: 0.6)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.15)).tap(); XCTAssertTrue(app.buttons["3D"].waitForExistence(timeout: 3)); shot("map-scrolled", wait: 3)
        tap("3D"); sleep(2); tap("Show the activity"); shot("map-closed", wait: 3)
    }

    private func type(_ hint: String, _ text: String) {
        let f = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue ENDSWITH %@", hint)).allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(f, "No field: " + hint); f?.tap(); f?.typeText(text)
    }
    /// Scrolls in the part above the keyboard.
    private func above() { app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.44)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.16))); sleep(1) }
    private func sees(_ text: String) { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 8), "Not shown: " + text) }

    /// What is on the screen, for a failure that cannot be looked at.
    private func page() -> String {
        let f = app.textViews.allElementsBoundByIndex.map { "text " + String(describing: $0.value) } + app.alerts.allElementsBoundByIndex.map { "alert " + $0.label }
        return (f + app.buttons.allElementsBoundByIndex.prefix(9).map { $0.label + ($0.isEnabled ? "" : " (off)") }).joined(separator: " | ")
    }
    /// The form opens every time, also right after a post.
    func testForms() {
        start()
        for i in 0..<3 {
            tap("Add"); tap("Post"); sleep(1); app.typeText("Note \(i)")
            // on a slow Mac the keys can come before the page listens: then they are typed again. Words that are there without Publish are a fault.
            let box = app.textFields.firstMatch; if !String(describing: box.value).contains("Note \(i)") { print("The keys got lost: " + String(describing: box.value)); box.tap(); app.typeText("Note \(i)") }
            let go = app.buttons["Publish"], can = go.wait(for: \.isEnabled, toEqual: true, timeout: 20); XCTAssertTrue(can, "Publish stays off after typing. " + page())
            go.tap(); if !go.waitForNonExistence(timeout: 45) { XCTFail("The post did not close. " + page()); return }; sleep(2)
            tap("Add"); tap("Manual Activity"); XCTAssertTrue(app.buttons["Save Activity"].waitForExistence(timeout: 20), "The form did not open"); shot("form\(i)"); tap("Cancel"); sleep(1)
        }
        // a comment that was begun on a post is not dropped without a question
        find("Comments on the post"); tap("Comments on the post"); sleep(1); type("Add a comment", "Half a tho"); tap("Back"); XCTAssertTrue(app.alerts.buttons["Keep Writing"].waitForExistence(timeout: 8), "It did not ask"); app.alerts.buttons["Keep Writing"].tap(); sleep(1)
        XCTAssertTrue(app.buttons["Send"].isEnabled); tap("Send"); sees("Half a tho"); back()
    }

    /// What is typed and tapped is really saved, and shown again after that.
    func testSaves() {
        start("-open", "week3b"); sleep(3)
        tap("More"); tap("Edit Activity"); sleep(1); type("Morning Run", "Test loop"); sleep(1); shot("saved-before"); tap("Save"); sleep(2); shot("saved-after"); XCTAssertFalse(app.navigationBars["Edit Activity"].exists, "Save did not close the form"); sees("Test loop")
        find("Like"); tap("Like"); XCTAssertTrue(app.buttons["Unlike"].waitForExistence(timeout: 6))
        tap("Comments"); sleep(1); type("Add a comment", "Felt easy"); tap("Send"); sees("Felt easy"); shot("saved-comment"); tap("Close"); sleep(1)
        tap("More"); tap("Delete"); sleep(1); app.buttons.matching(identifier: "Delete").allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(4)
        XCTAssertFalse(app.staticTexts["Test loop"].exists, "The activity is still there")
        app.terminate(); start(); tap("Add"); tap("Manual Activity"); sleep(1); type(" Run", "Typed in"); above(); above(); shot("saved-typed"); tap("00:00:00"); sleep(1); app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "30 min"); above(); type("Distance (mi)", "3"); shot("saved-form"); tap("Save Activity"); sees("Typed in"); shot("saved-activity")
        tap("Groups"); tap("Clubs"); tap("Create a Club"); sleep(1); type("Name", "Test Club"); tap("Save"); sees("Test Club"); shot("saved-club")
        tap("Events"); find("Add an Event or Race"); tap("Add an Event or Race"); sleep(1); type("Name", "Test Race"); tap("Save"); sleep(2); app.swipeDown(); sees("Test Race"); shot("saved-event")
        // one of the suggested races: saved, opened to edit, and gone after Remove
        let race = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tel Aviv'")).firstMatch
        if race.exists {
            race.tap(); sleep(1); tap("Save to My Events"); sleep(3); race.tap(); sleep(1); tap("Edit"); XCTAssertTrue(app.navigationBars["Edit Event"].waitForExistence(timeout: 10), "Edit did not open"); tap("Cancel"); sleep(2)
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'View all'")).allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(2)
            race.tap(); sleep(1); tap("Edit"); XCTAssertTrue(app.navigationBars["Edit Event"].waitForExistence(timeout: 10), "Edit did not open from View all"); tap("Cancel"); sleep(2); back()
            race.tap(); sleep(1); tap("Remove"); sleep(1); tap("Yes, Remove It"); sleep(3); XCTAssertFalse(race.exists, "The race is still there")
        }
    }

    /// What is set in Settings is still there when its page is opened again, and a real backup file can be read.
    func testKeeps() {
        func box(_ i: Int) -> XCUIElement { app.textFields.element(boundBy: i) }
        func fill(_ i: Int, _ t: String) {
            XCTAssertTrue(box(i).waitForExistence(timeout: 8)); box(i).coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap(); sleep(1)
            box(i).typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + t)
        }
        func stays(_ page: String, _ values: [Int: String]) {
            find(page); tap(page); for (i, v) in values.sorted(by: { $0.key < $1.key }) { fill(i, v) }; tap("Save"); sleep(3)
            find(page); tap(page); XCTAssertTrue(box(0).waitForExistence(timeout: 8))
            for (i, v) in values { XCTAssertEqual(box(i).value as? String, v, page) }
            back()
        }
        start(); tap("You"); tap("Settings"); sleep(2)
        find("Your Race Goal"); tap("Your Race Goal"); sleep(1); XCTAssertEqual(app.switches["I have a race"].value as? String, "1"); XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 8)); shot("keeps-race0")
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "3 h"); app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "42 min"); tap("Save"); sleep(3)
        find("Your Race Goal"); tap("Your Race Goal"); sleep(2); XCTAssertEqual(app.pickerWheels.element(boundBy: 1).value as? String, "42 min"); shot("keeps-race"); back()
        stays("Body Measurements", [0: "191", 2: "151"]); stays("Training Zones", [0: "112"])
        find("Gear"); tap("Gear"); tap("Add"); sleep(1); type("Name of the pair", "Test Pair"); tap("Save"); sees("Test Pair"); shot("keeps-gear"); back()
        stays("Weekly Goals", [0: "6", 1: "31"])
        find("Statistics"); tap("Statistics"); for _ in 0..<3 { app.swipeUp(velocity: .slow) }; sleep(1)
        let best = app.buttons.matching(NSPredicate(format: "label CONTAINS '5K'")).firstMatch; XCTAssertTrue(best.exists, "No record"); best.tap(); sleep(3); XCTAssertTrue(app.buttons["Save Route"].exists || app.buttons["Bookmark"].exists || app.buttons["Remove from saved"].exists, "The record did not open"); back(); XCTAssertTrue(app.navigationBars["Statistics"].waitForExistence(timeout: 8), "Not back in Statistics"); back()
        find("Restore a Backup"); tap("Restore a Backup"); tap("Make a Backup"); XCTAssertTrue(app.buttons["Save the Backup File"].waitForExistence(timeout: 30))
        tap("Restore From a File"); sees("already here"); shot("keeps-backup")
        tap("Restore an Older Text Backup"); XCTAssertTrue(app.navigationBars["Older Backup"].waitForExistence(timeout: 10)); sleep(3); XCTAssertTrue(app.navigationBars["Older Backup"].exists && !app.navigationBars["Race Goal"].exists, "Another page came over it"); shot("keeps-older")
    }

    /// What was changed but not saved is still there after a look at another tab, and is not dropped without a question.
    func testLeaves() {
        start(); tap("You"); tap("Settings"); sleep(2); find("Weekly Goals"); tap("Weekly Goals")
        let f = app.textFields.element(boundBy: 0); XCTAssertTrue(f.waitForExistence(timeout: 8)); sleep(1)
        f.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap(); sleep(1); f.typeText(XCUIKeyboardKey.delete.rawValue + "7"); app.swipeDown(); sleep(1)
        XCTAssertEqual(f.value as? String, "7"); tap("Home"); sleep(2); tap("You"); sleep(2); XCTAssertEqual(f.value as? String, "7", "The change was dropped by another tab"); shot("leaves")
        tap("Back"); XCTAssertTrue(app.alerts.buttons["Leave"].waitForExistence(timeout: 8), "It did not ask"); app.alerts.buttons["Leave"].tap(); sleep(2)
        find("Weekly Goals"); tap("Weekly Goals"); sleep(2); XCTAssertNotEqual(f.value as? String, "7", "It was saved without being asked to"); back()
        // another unit changes the numbers everywhere, and back
        find("Units of Measurement"); tap("Units of Measurement"); tap("Metric"); sleep(3); tap("Home"); sleep(3); find("Like"); XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' km'")).firstMatch.waitForExistence(timeout: 10), "Still miles"); shot("units")
        tap("You"); tap("Units of Measurement"); tap("Imperial"); sleep(2)
        // without a race the plan leads to the race goal
        for _ in 0..<3 { app.swipeDown(velocity: .fast) }; find("Your Race Goal"); tap("Your Race Goal"); sleep(1); app.switches["I have a race"].coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(1); tap("Save"); sleep(3)
        find("Training Plans"); tap("Training Plans"); tap("Change plan"); let set = app.webViews.links["Set race day"].firstMatch; XCTAssertTrue(set.waitForExistence(timeout: 15), "No way to set a race"); set.tap()
        XCTAssertTrue(app.navigationBars["Race Goal"].waitForExistence(timeout: 10), "The race goal did not open"); shot("plan-race")
    }

    /// The same screens on the widest iPhone.
    func testWide() {
        for _ in 0..<2 { start(); tap("Groups"); tap("You"); XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 30), "You did not open"); app.terminate() }
        start(); shot("wide-home"); tap("Groups"); shot("wide-events", wait: 2); tap("You"); shot("wide-you", wait: 2); tap("Settings"); shot("wide-settings", wait: 2)
        app.terminate(); start("-open", "week3b"); shot("wide-run", wait: 3); down(); shot("wide-run2")
    }

    func testScrolling() {
        start("-open", "week3b"); sleep(3)
        let o = XCTMeasureOptions(); o.iterationCount = 3
        measure(metrics: [XCTOSSignpostMetric.scrollDecelerationMetric], options: o) { app.swipeUp(velocity: .fast); app.swipeDown(velocity: .fast) }
    }
}
