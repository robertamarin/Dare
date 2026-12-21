import XCTest

/// Opens each card game in a room with pretend friends and photographs it.
/// These pictures are for the App Store. The rules have unit tests, so nothing in here fails the
/// run on its own: a control that is not there is skipped.
final class CardGameShots: XCTestCase {
    var app: XCUIApplication!
    /// Each game numbers its pictures in its own hundred, so they sort by game.
    private var shotCount = 0

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uitest", "1"]
        app.launch()
    }

    // MARK: Helpers

    func shot(_ name: String) {
        shotCount += 1
        let file = String(format: "c%03d-%@", shotCount, name)
        let image = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = file
        attachment.lifetime = .keepAlways
        add(attachment)
        if let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] {
            let folder = URL(fileURLWithPath: home).appendingPathComponent("dare-shots")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? image.pngRepresentation.write(to: folder.appendingPathComponent(file + ".png"))
        }
    }

    func pause(_ seconds: TimeInterval = 0.8) {
        Thread.sleep(forTimeInterval: seconds)
    }

    func el(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    func there(_ id: String, _ timeout: TimeInterval = 3) -> Bool {
        el(id).waitForExistence(timeout: timeout)
    }

    func firstStarting(_ prefix: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    /// Waits for a control, scrolls it into view and taps it. False when it is not there.
    @discardableResult
    func tapIf(_ id: String, _ timeout: TimeInterval = 3) -> Bool {
        let element = el(id)
        guard element.waitForExistence(timeout: timeout) else { return false }
        reveal(element)
        guard element.exists, element.isHittable else { return false }
        element.tap()
        return true
    }

    /// Scrolls until the element sits inside the screen: up and down for the page, sideways for a shelf.
    private func reveal(_ element: XCUIElement) {
        let size = app.frame.size
        for _ in 0..<14 {
            guard element.exists else {
                drag(from: CGVector(dx: 0.5, dy: 0.7), to: CGVector(dx: 0.5, dy: 0.35))
                continue
            }
            let frame = element.frame
            if frame.midY > size.height - 150 {
                drag(from: CGVector(dx: 0.5, dy: 0.7), to: CGVector(dx: 0.5, dy: 0.42))
            } else if frame.midY < 110 {
                drag(from: CGVector(dx: 0.5, dy: 0.35), to: CGVector(dx: 0.5, dy: 0.62))
            } else if frame.maxX > size.width - 4 {
                dragRow(y: frame.midY, from: 0.85, to: 0.35)
            } else if frame.minX < 4 {
                dragRow(y: frame.midY, from: 0.15, to: 0.65)
            } else {
                return
            }
        }
    }

    private func drag(from: CGVector, to: CGVector) {
        let start = app.coordinate(withNormalizedOffset: from)
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
        pause(0.4)
    }

    private func dragRow(y: CGFloat, from: CGFloat, to: CGFloat) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let width = app.frame.width
        origin.withOffset(CGVector(dx: width * from, dy: y))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: width * to, dy: y)))
        pause(0.4)
    }

    private func addPlayers(_ names: [String]) {
        for name in names {
            let field = app.textFields.firstMatch
            guard field.waitForExistence(timeout: 5) else { return }
            field.tap()
            field.typeText(name + "\n")
        }
        // Return on an empty field puts the keyboard away.
        let field = app.textFields.firstMatch
        if field.waitForExistence(timeout: 2) {
            field.tap()
            field.typeText("\n")
        }
    }

    /// Opens a card game's page, opens a room and starts it once the pretend friends are in.
    private func start(_ id: String) -> Bool {
        let poster = app.buttons["poster-" + id]
        if !poster.exists {
            // A shelf only builds the posters near the screen. Bring the shelf up, then slide along it.
            let first = app.buttons["poster-kings"]
            reveal(first)
            for _ in 0..<6 where !poster.exists && first.exists {
                dragRow(y: first.frame.midY, from: 0.8, to: 0.3)
            }
        }
        reveal(poster)
        guard poster.waitForExistence(timeout: 4), poster.isHittable else { return false }
        poster.tap()
        guard app.buttons["play-phones"].waitForExistence(timeout: 5) else { return false }
        pause()
        shot(id + "-page")
        guard tapIf("play-phones") else { return false }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return false }
        for _ in 0..<20 where !go.isEnabled {
            pause(0.5)
        }
        pause()
        shot(id + "-room")
        guard go.isEnabled else { return false }
        go.tap()
        pause(1.2)
        return true
    }

    // MARK: The photo round

    /// Adds the four regulars if the home screen has no players yet.
    private func ensurePlayers() {
        guard app.staticTexts["Who's playing?"].waitForExistence(timeout: 15) else { return }
        let sam = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Sam'")).firstMatch
        if !sam.exists {
            addPlayers(["Sam", "Alex", "Jo", "Riley"])
            pause()
        }
    }

    /// One game per test, each from a fresh launch, so a game that gets stuck cannot cost the others
    /// their pictures.
    private func photograph(_ id: String, from first: Int, _ play: () -> Void) {
        shotCount = first
        ensurePlayers()
        if start(id) {
            play()
        }
    }

    func testHome() {
        guard app.staticTexts["Who's playing?"].waitForExistence(timeout: 15) else { return }
        ensurePlayers()
        shot("home-players")
        let poster = app.buttons["poster-kings"]
        reveal(poster)
        pause()
        shot("home-card-games")
    }

    func testKings() { photograph("kings", from: 100, playKings) }
    func testSpoons() { photograph("spoons", from: 200, playSpoons) }
    func testDerby() { photograph("derby", from: 300, playDerby) }
    func testBus() { photograph("bus", from: 400, playBus) }
    func testCheat() { photograph("cheat", from: 500, playCheat) }

    /// Face Off is played on this one phone, so there is no room to open: straight from its page into a match.
    func testFaceOff() {
        shotCount = 600
        ensurePlayers()
        let poster = app.buttons["duo-faceoff"]
        reveal(poster)
        guard poster.waitForExistence(timeout: 4), poster.isHittable else { return }
        pause()
        shot("faceoff-home-row")
        poster.tap()
        guard app.buttons["faceoff-start"].waitForExistence(timeout: 5) else { return }
        pause()
        shot("faceoff-page")
        guard tapIf("faceoff-start") else { return }
        playFaceOff()
    }

    /// 4Head: a turn can be paused part way through, and stopped from there.
    func testForeheadPause() {
        shotCount = 950
        ensurePlayers()
        let deck = app.buttons["deck-peek-zoo"]
        reveal(deck)
        guard deck.waitForExistence(timeout: 4), deck.isHittable else { return }
        deck.tap()
        pause()
        let play = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Play")).firstMatch
        guard play.waitForExistence(timeout: 5) else { return }
        play.tap()
        let ready = app.buttons["I'm ready"]
        guard ready.waitForExistence(timeout: 8) else { return }
        pause(1.5)
        ready.tap()
        let start = app.buttons["guess-start"]
        guard start.waitForExistence(timeout: 5) else { return }
        start.tap()
        let stop = app.buttons["guess-pause"]
        guard stop.waitForExistence(timeout: 8) else { return }
        pause(0.5)
        stop.tap()
        let endTurn = app.buttons["guess-pause-turn"]
        guard endTurn.waitForExistence(timeout: 4) else { return }
        pause(0.5)
        shot("peek-paused")
        endTurn.tap()
        if there("guess-turn-score", 5) {
            pause()
            shot("peek-stopped")
        }
    }

    /// Opens one of the one-phone games for two from its row on Home and starts it.
    private func startDuo(_ id: String) -> Bool {
        ensurePlayers()
        let poster = app.buttons["duo-" + id]
        reveal(poster)
        guard poster.waitForExistence(timeout: 4), poster.isHittable else { return false }
        poster.tap()
        guard app.buttons["faceoff-start"].waitForExistence(timeout: 5) else { return false }
        pause()
        shot(id + "-page")
        return tapIf("faceoff-start")
    }

    /// Snap Race in the walkthrough is one short race that the bottom player is given after a look.
    func testSnapRace() {
        shotCount = 800
        guard startDuo("snap") else { return }
        let ready = app.buttons["snap-ready"]
        guard ready.waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("snap-intro")
        ready.tap()
        pause(1.8)
        shot("snap-race")
        guard there("duo-over", 15) else { return }
        pause(1.2)
        shot("snap-over")
    }

    /// Showdown in the walkthrough plays itself: the bottom player always puts down their best card.
    func testShowdown() {
        shotCount = 1000
        guard startDuo("showdown") else { return }
        let ready = app.buttons["showdown-ready"]
        guard ready.waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("showdown-intro")
        ready.tap()
        pause(0.5)
        shot("showdown-bid")
        pause(1.3)
        shot("showdown-flip")
        guard there("duo-over", 40) else { return }
        pause(1.2)
        shot("showdown-over")
    }

    /// Yes or No, both turns: a secret each, a few answers, and a guess that lands.
    func testYesNo() {
        shotCount = 1100
        guard startDuo("yesno") else { return }
        for turn in 0..<2 {
            let kind = app.buttons[turn == 0 ? "yesno-kind-animals" : "yesno-kind-food"]
            guard kind.waitForExistence(timeout: 8) else { return }
            pause(0.5)
            if turn == 0 { shot("yesno-handoff") }
            kind.tap()
            guard there("yesno-hide", 5) else { return }
            pause(0.5)
            if turn == 0 { shot("yesno-secret") }
            app.buttons["yesno-hide"].tap()
            guard there("yesno-yes", 5) else { return }
            for answer in turn == 0 ? ["yes", "no", "yes"] : ["no", "no", "sortOf", "yes", "no"] {
                app.buttons["yesno-" + answer].tap()
                pause(0.3)
            }
            pause(0.4)
            if turn == 0 { shot("yesno-asking") }
            app.buttons["yesno-got"].tap()
            guard there("yesno-next", 5) else { return }
            pause(0.5)
            if turn == 0 { shot("yesno-result") }
            app.buttons["yesno-next"].tap()
        }
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("yesno-over")
    }

    /// Pair Up: pink misses once, then blue turns over every pair. The walkthrough deals the pairs side by side.
    func testPairUp() {
        shotCount = 1200
        guard startDuo("pairs") else { return }
        guard app.buttons["pairs-card-0"].waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("pairs-start")
        app.buttons["pairs-card-0"].tap()
        pause(0.4)
        app.buttons["pairs-card-2"].tap()
        pause(0.4)
        shot("pairs-miss")
        pause(1.2)
        for index in 0..<8 {
            app.buttons["pairs-card-\(index)"].tap()
            pause(0.35)
        }
        app.buttons["pairs-card-8"].tap()
        pause(0.5)
        shot("pairs-play")
        for index in 9..<18 {
            app.buttons["pairs-card-\(index)"].tap()
            pause(0.3)
        }
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("pairs-over")
    }

    /// Box Out: every line across, then every line down, which closes the boxes row by row.
    func testBoxOut() {
        shotCount = 1300
        guard startDuo("boxes") else { return }
        guard app.buttons["boxes-h-0-0"].waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("boxes-start")
        for row in 0...5 {
            for column in 0..<5 {
                app.buttons["boxes-h-\(column)-\(row)"].tap()
            }
        }
        for row in 0..<5 {
            for column in 0...5 {
                app.buttons["boxes-v-\(column)-\(row)"].tap()
            }
            if row == 2 {
                pause(0.5)
                shot("boxes-play")
            }
        }
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("boxes-over")
    }

    /// Vanish, first to two in the walkthrough: a quick row for pink, then a round where marks disappear.
    func testVanish() {
        shotCount = 1400
        guard startDuo("vanish") else { return }
        guard app.buttons["vanish-cell-0"].waitForExistence(timeout: 8) else { return }
        pause(0.5)
        for cell in [0, 3, 1, 4, 2] {
            app.buttons["vanish-cell-\(cell)"].tap()
            pause(0.3)
        }
        shot("vanish-row")
        pause(2.0)
        for cell in [3, 0, 4, 1, 8, 6] {
            app.buttons["vanish-cell-\(cell)"].tap()
            pause(0.3)
        }
        pause(0.4)
        shot("vanish-fading")
        for cell in [7, 2, 3, 4] {
            app.buttons["vanish-cell-\(cell)"].tap()
            pause(0.3)
        }
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("vanish-over")
    }

    /// Flip Side: keeps taking the first square with a dot on it until nobody can move.
    func testFlipSide() {
        shotCount = 1500
        guard startDuo("flip") else { return }
        guard firstStarting("flip-move-").waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("flip-start")
        for move in 0..<40 {
            let spot = firstStarting("flip-move-")
            guard spot.waitForExistence(timeout: 2) else { break }
            spot.tap()
            pause(0.35)
            if move == 9 { shot("flip-play") }
        }
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("flip-over")
    }

    /// Short Fuse, two words in the walkthrough: Zebra spelled straight out, then Taco with some misses.
    func testShortFuse() {
        shotCount = 1600
        guard startDuo("fuse") else { return }
        guard app.buttons["fuse-key-A"].waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("fuse-start")
        for letter in ["Z", "E", "B", "R", "A"] {
            app.buttons["fuse-key-" + letter].tap()
            pause(0.25)
        }
        guard there("fuse-next", 5) else { return }
        pause(0.5)
        shot("fuse-solved")
        app.buttons["fuse-next"].tap()
        guard app.buttons["fuse-key-A"].waitForExistence(timeout: 5) else { return }
        for letter in ["X", "Q", "T", "A", "K"] {
            app.buttons["fuse-key-" + letter].tap()
            pause(0.25)
        }
        pause(0.4)
        shot("fuse-play")
        for letter in ["C", "O"] {
            app.buttons["fuse-key-" + letter].tap()
            pause(0.25)
        }
        guard tapIf("fuse-next", 5) else { return }
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("fuse-over")
    }

    /// Pebble Pits: keeps scooping the first pit that can be played until one side runs dry.
    func testPebblePits() {
        shotCount = 1700
        guard startDuo("pits") else { return }
        guard firstStarting("pits-open-").waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("pits-start")
        for move in 0..<60 {
            let pit = firstStarting("pits-open-")
            guard pit.waitForExistence(timeout: 2) else { break }
            pit.tap()
            pause(0.4)
            if move == 4 { shot("pits-play") }
        }
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("pits-over")
    }

    /// The app around the games: the Play again shelf, the welcome pages opened from Options,
    /// then the All games page, its search, and a game started from it.
    func testWelcomeAndBrowse() {
        shotCount = 1800
        ensurePlayers()
        let pick = app.buttons["home-pick"]
        if pick.waitForExistence(timeout: 3) {
            reveal(pick)
            pause()
            shot("home-pick")
        }
        if tapIf("home-scores", 3), there("scores-done", 5) {
            pause(1.0)
            shot("scoreboard")
            tapIf("scores-done")
            pause(1.0)
        }
        let recent = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recent-'")).firstMatch
        if recent.waitForExistence(timeout: 2) {
            reveal(recent)
            pause()
            shot("home-play-again")
        }
        let top = app.buttons["home-shame"]
        for _ in 0..<8 {
            if top.exists && top.isHittable { break }
            app.swipeDown()
        }
        let options = app.buttons["Options"]
        if options.waitForExistence(timeout: 3), options.isHittable {
            options.tap()
            pause()
            app.swipeUp()
            app.swipeUp()
            app.swipeUp()
            pause()
            shot("options-about")
            if tapIf("options-news", 3), there("news-done", 5) {
                pause(1.0)
                shot("whats-new")
                tapIf("news-done")
                pause(1.0)
            }
            if tapIf("options-welcome", 3), there("welcome-next", 5) {
                pause(1.0)
                shot("welcome-games")
                app.buttons["welcome-next"].tap()
                pause(1.0)
                shot("welcome-phones")
                app.buttons["welcome-next"].tap()
                pause(1.0)
                shot("welcome-stakes")
                app.buttons["welcome-next"].tap()
                pause(1.0)
            }
            let done = app.buttons["Done"]
            if done.waitForExistence(timeout: 3) {
                done.tap()
                pause()
            }
        }
        guard tapIf("see-all-party", 4), there("browse-search", 5) else { return }
        pause()
        shot("browse-party")
        tapIf("browse-shelf-all")
        pause()
        shot("browse-all")
        let field = app.textFields["browse-search"]
        if field.waitForExistence(timeout: 3) {
            field.tap()
            field.typeText("word")
            pause()
            shot("browse-search")
            field.typeText("zzz")
            pause()
            shot("browse-none")
            tapIf("browse-clear")
            pause()
        }
        tapIf("browse-shelf-two")
        pause()
        guard tapIf("browse-fuse", 4), there("faceoff-start", 5) else { return }
        pause()
        if tapIf("favorite-fuse", 3) {
            pause()
        }
        shot("browse-game-page")
        guard tapIf("faceoff-start"), app.buttons["fuse-key-A"].waitForExistence(timeout: 8) else { return }
        pause(0.5)
        shot("browse-game-started")
    }

    /// Four in a Row: pink stacks one column while blue plays either side of it.
    func testFourRow() {
        shotCount = 900
        guard startDuo("four") else { return }
        guard app.buttons["four-col-3"].waitForExistence(timeout: 8) else { return }
        for column in [3, 2, 3, 2, 3, 4] {
            app.buttons["four-col-\(column)"].tap()
            pause(0.4)
        }
        shot("four-play")
        app.buttons["four-col-3"].tap()
        pause(0.5)
        shot("four-win")
        guard there("duo-over", 8) else { return }
        pause(1.2)
        shot("four-over")
    }

    /// Most Likely To is second on the big carousel at the top of Home. Played with the pretend friends.
    func testMostLikely() {
        shotCount = 2000
        ensurePlayers()
        let first = app.buttons["hero-blend"]
        let poster = app.buttons["hero-mostly"]
        reveal(first)
        if first.waitForExistence(timeout: 4), first.isHittable {
            dragRow(y: first.frame.midY, from: 0.8, to: 0.2)
            pause(0.6)
        }
        guard poster.waitForExistence(timeout: 4), poster.isHittable else { return }
        shot("mostly-home")
        poster.tap()
        guard app.buttons["play-phones"].waitForExistence(timeout: 5) else { return }
        pause()
        shot("mostly-page")
        guard tapIf("play-phones") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        for _ in 0..<20 where !go.isEnabled {
            pause(0.5)
        }
        guard go.isEnabled else { return }
        go.tap()
        pause(1.2)
        playMostLikely()
    }

    // Sam hosts and votes for a different friend each round. The pretend friends vote too.
    func playMostLikely() {
        tapIf("party-intro-go", 4)
        for round in 1...10 {
            guard there("choice-1", 12) else { break }
            pause(0.6)
            if round == 1 { shot("mostly-vote") }
            tapIf("choice-\(round % 3)")
            pause(0.4)
            if round == 1 { shot("mostly-picked") }
            tapIf("choice-confirm")
            guard there("mostly-next", 15) else { break }
            pause(1.6)
            if round <= 2 { shot("mostly-reveal-\(round)") }
            tapIf("mostly-next")
            if there("party-winner", 1) { break }
        }
        if there("party-winner", 10) {
            pause(2.5)
            shot("mostly-over")
        }
    }

    /// Most Likely To with a full room: eighteen names to vote between, and a long count.
    /// The timer choice in the room, then Pause and Keep playing in the middle of a game.
    func testPauseAndTimer() {
        app.terminate()
        app.launchArguments += ["-crowd", "5"]
        app.launch()
        shotCount = 2200
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        pause(3)
        guard tapIf("pick-punch") else { return }
        let longer = app.buttons["timer-15"]
        reveal(longer)
        guard longer.waitForExistence(timeout: 4) else {
            shot("timer-missing")
            return
        }
        longer.tap()
        pause()
        shot("timer-longer")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        pause(3)
        shot("timer-game")
        guard tapIf("party-pause", 6) else {
            shot("pause-missing")
            return
        }
        pause()
        shot("paused")
        guard tapIf("party-resume", 4) else { return }
        pause()
        shot("resumed")
    }

    func testCrowdMostLikely() {
        app.terminate()
        app.launchArguments += ["-crowd", "17"]
        app.launch()
        shotCount = 2100
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(5)
        guard tapIf("pick-mostly") else { return }
        pause()
        shot("crowd-mostly-pick")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        let names = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'choice-' AND identifier != 'choice-confirm'")
        )
        for round in 1...2 {
            let choice = names.element(boundBy: round + 2)
            guard choice.waitForExistence(timeout: 12) else { return }
            pause()
            if round == 1 { shot("crowd-mostly-vote") }
            choice.tap()
            pause(0.5)
            if round == 1 { shot("crowd-mostly-picked") }
            if !tapIf("choice-confirm") {
                // The button sits under a long grid of names.
                app.swipeUp()
                pause(0.6)
                tapIf("choice-confirm")
            }
            // The count waits behind a drumroll. Photograph whatever is there if it never comes.
            guard there("mostly-next", 30) else {
                shot("crowd-mostly-stuck")
                return
            }
            pause(2)
            shot("crowd-mostly-reveal-\(round)")
            app.swipeUp()
            pause(0.6)
            shot("crowd-mostly-reveal-\(round)-more")
            tapIf("mostly-next")
        }
        // Finish it early, then end the night: the board in the lobby and the whole ending.
        pause()
        guard tapIf("party-exit") else { return }
        let finish = app.buttons["Finish now and see the scores"]
        guard finish.waitForExistence(timeout: 4) else {
            shot("crowd-finish-missing")
            return
        }
        finish.tap()
        pause(3)
        shot("crowd-mostly-final")
        guard tapIf("party-pick-another", 8) else { return }
        pause(1.5)
        shot("night-lobby")
        guard tapIf("end-night", 6) else {
            shot("night-end-missing")
            return
        }
        pause()
        shot("night-confirm")
        let sure = app.buttons.matching(NSPredicate(format: "label == 'End the night' AND identifier != 'end-night'")).firstMatch
        guard sure.waitForExistence(timeout: 4) else { return }
        sure.tap()
        shot("night-intro")
        if there("finale-bonus", 6) {
            shot("night-bonus")
        }
        guard there("finale-done", 25) else {
            shot("night-stuck")
            return
        }
        pause(1.5)
        shot("night-winner")
        app.swipeUp()
        pause()
        shot("night-everyone")
        app.swipeUp()
        app.swipeUp()
        pause()
        shot("night-picture")
        tapIf("finale-done")
        pause()
        shot("night-back")
    }

    /// What a guest sees in somebody else's room: tonight's points, the votes, and a buzz.
    func testGuestLobby() {
        app.terminate()
        app.launchArguments += ["-guest"]
        app.launch()
        shotCount = 2300
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("vote-fishbowl", 8) else {
            shot("guest-missing")
            return
        }
        pause()
        shot("guest-lobby")
        tapIf("vote-fishbowl")
        pause()
        shot("guest-voted")
        if there("party-nudged", 16) {
            shot("guest-buzzed")
        }
        guard tapIf("party-react") else { return }
        pause()
        shot("guest-tray")
        for _ in 0..<4 {
            tapIf("hype", 1)
        }
        tapIf("react-applause", 1)
        shot("guest-sounds")
    }

    /// In Sync sits on the Just the two of us row. Opened in a room with the pretend friends.
    func testInSync() {
        shotCount = 700
        ensurePlayers()
        let poster = app.buttons["duo-sync"]
        reveal(poster)
        guard poster.waitForExistence(timeout: 4), poster.isHittable else { return }
        poster.tap()
        guard app.buttons["play-phones"].waitForExistence(timeout: 5) else { return }
        pause()
        shot("sync-page")
        guard tapIf("play-phones") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        for _ in 0..<20 where !go.isEnabled {
            pause(0.5)
        }
        guard go.isEnabled else { return }
        go.tap()
        pause(1.2)
        playSync()
    }

    /// A full house: eighteen people get together in a room before a game is picked, then play
    /// a round of Imposter. The pictures show whether the screens hold a crowd.
    func testCrowd() {
        app.terminate()
        app.launchArguments += ["-crowd", "17", "-nearby"]
        app.launch()
        shotCount = 1900
        ensurePlayers()
        // A pretend room is open nearby: Home offers it in one tap.
        if there("home-nearby", 4) {
            pause()
            shot("crowd-home-nearby")
        }
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6) else { return }
        pause()
        shot("crowd-join")
        guard tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(5)
        shot("crowd-lobby")
        // The code for a friend without the app, then a reaction thrown into the room.
        if tapIf("party-get-app") {
            pause()
            shot("crowd-get-app")
            tapIf("party-get-app")
        }
        if tapIf("party-react") {
            pause(0.5)
            shot("crowd-react-tray")
            tapIf("react-haha")
            pause(0.7)
            shot("crowd-react")
            tapIf("party-react")
            pause(0.4)
        }
        // A card game cannot seat eighteen: the room says so.
        if tapIf("pick-kings") {
            pause()
            shot("crowd-too-many")
        }
        guard tapIf("pick-blend") else { return }
        pause()
        shot("crowd-pick")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        pause(1.5)
        shot("crowd-card")
        // Flip the card over, then hide it again.
        tapIf("flip-card", 4)
        pause(0.9)
        if there("blend-seen", 4) {
            pause(0.6)
            shot("crowd-card-open")
            tapIf("blend-seen")
        }
        // A room this big types its words all at once, then the wall turns over.
        if there("blend-clue-field", 15) {
            shot("crowd-write")
            tapIf("blend-clue-field")
            app.typeText("Round\n")
        }
        guard there("blend-wall", 15) || there("blend-ring", 2) else { return }
        pause()
        shot("crowd-clues")
        // The host moves the turns along, then calls the vote.
        for _ in 0..<24 {
            if there("blend-spoke", 0.4) {
                tapIf("blend-spoke", 1)
            } else if there("blend-next-speaker", 0.4) {
                tapIf("blend-next-speaker", 1)
            } else {
                break
            }
            pause(0.3)
        }
        pause()
        shot("crowd-talk")
        let vote = app.buttons["Time to vote"]
        if vote.waitForExistence(timeout: 3) {
            reveal(vote)
            vote.tap()
        }
        // A name, not the button under the names, which also starts with "choice-".
        let choice = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'choice-' AND identifier != 'choice-confirm'")
        ).firstMatch
        guard choice.waitForExistence(timeout: 8) else { return }
        pause()
        shot("crowd-vote")
        choice.tap()
        pause(0.6)
        shot("crowd-vote-picked")
        if !tapIf("choice-confirm") {
            // The button sits at the very bottom of a long list of names.
            app.swipeUp()
            pause(0.6)
            if !tapIf("choice-confirm") {
                shot("crowd-vote-stuck")
            }
        }
        if there("blend-option", 6) {
            pause()
            shot("crowd-guess")
            tapIf("blend-option")
        }
        // The result waits behind a drumroll. Photograph whatever is there, so a stuck
        // round shows up in the pictures instead of leaving none.
        _ = there("blend-next", 40)
        pause(4)
        shot("crowd-result")
        for part in 1...4 {
            app.swipeUp()
            pause(0.8)
            shot("crowd-result-\(part)")
        }
    }

    // Sam hosts, so Sam is in the hot seat first and guesses about a friend in round two.
    func playSync() {
        tapIf("party-intro-go", 4)
        for round in 1...2 {
            guard there("sync-pick-0", 12) else { break }
            pause(0.6)
            shot(round == 1 ? "sync-hot-seat" : "sync-guess")
            tapIf("sync-pick-\(round % 2)")
            guard there("sync-next", 15) else { break }
            pause(1.5)
            shot(round == 1 ? "sync-reveal" : "sync-reveal-guess")
            tapIf("sync-next")
        }
        // Two rounds are enough for the pictures: the host ends the game early to reach the final scores.
        guard there("sync-pick-0", 12), tapIf("party-exit") else { return }
        let finish = app.buttons["Finish now and see the scores"]
        guard finish.waitForExistence(timeout: 4) else { return }
        finish.tap()
        if there("party-winner", 15) {
            pause(2.5)
            shot("sync-over")
        }
    }

    // Face Off in the walkthrough plays its five duels in a fixed order with short goals:
    // Quick Draw, Tap Race, Memory Flip, Puck Shot, Tug of War. Sam sits at the bottom.
    func playFaceOff() {
        let bottom: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
        let top: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        let ready: XCUIElement = app.buttons["faceoff-ready"]

        func open(_ name: String) -> Bool {
            guard ready.waitForExistence(timeout: 10) else { return false }
            pause(0.5)
            shot("faceoff-" + name + "-intro")
            guard ready.exists, ready.isHittable else { return false }
            ready.tap()
            return true
        }

        // Quick Draw: Sam waits for the flash and taps first.
        guard open("draw") else { return }
        pause(1.2)
        shot("faceoff-draw-wait")
        _ = firstStarting("faceoff-go").waitForExistence(timeout: 6)
        shot("faceoff-draw-go")
        bottom.tap()
        pause(0.4)
        shot("faceoff-draw-result")

        // Tap Race: the far end gets there first.
        guard open("race") else { return }
        pause(1.2)
        bottom.tap()
        bottom.tap()
        top.tap()
        top.tap()
        top.tap()
        shot("faceoff-race")
        top.tap()
        top.tap()
        top.tap()

        // Memory Flip: the cards are laid out in pairs here, so Sam clears the board.
        guard open("flip") else { return }
        pause(1.2)
        for index in 0..<12 {
            _ = tapIf("flip-" + String(index), 2)
            if index == 4 {
                pause(0.3)
                shot("faceoff-flip")
            }
        }

        // Puck Shot: nobody can aim a paddle from here, so the far end is given the goal.
        guard open("puck") else { return }
        pause(1.6)
        shot("faceoff-puck")

        // Tug of War: Sam pulls it over the line and takes the match.
        guard open("tug") else { return }
        pause(1.2)
        bottom.tap()
        bottom.tap()
        shot("faceoff-tug")
        for _ in 0..<5 {
            bottom.tap()
        }
        guard there("faceoff-over", 10) else { return }
        pause(1.0)
        shot("faceoff-over")
        _ = tapIf("faceoff-done")
        pause()
    }

    // MARK: One function per game

    // Four Kings: Sam (seat 0, the host) plays against four bots. Shoots the deck, a drawn card,
    // a pick or a write, a King, the table, then the finale. Ends early from the menu if time runs out.
    func playKings() {
        let started: Date = Date()
        let kingPredicate: NSPredicate = NSPredicate(
            format: "label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@",
            "King 1 of 4", "King 2 of 4", "King 3 of 4"
        )
        let kingQuery: XCUIElementQuery = app.descendants(matching: .any).matching(kingPredicate)
        var taken: Set<String> = []
        var samTurns: Int = 0
        var steps: Int = 0

        // One shot per moment, at most six before the finale.
        func once(_ name: String) {
            if !taken.contains(name) && taken.count < 6 {
                taken.insert(name)
                shot(name)
            }
        }

        // Back to the top of the page, a few swipes at most.
        func toTop() {
            for _ in 0..<2 {
                app.swipeDown()
            }
            pause(0.4)
        }

        _ = there("kings-counter", 5)
        pause(0.8)
        once("kings-deck")

        while steps < 220 && Date().timeIntervalSince(started) < 80 {
            steps += 1
            if el("kings-crowned").exists {
                break
            }

            // A King drawn by a bot: the card is only up for a moment, so shoot right away.
            if !taken.contains("kings-king") && kingQuery.firstMatch.exists {
                once("kings-king")
            }

            // Sam's turn: the Draw button only shows on the drawer's own phone.
            if el("kings-draw").exists {
                if !tapIf("kings-draw", 1) {
                    pause(0.3)
                    continue
                }
                samTurns += 1
                pause(1.0)
                if el("kings-crowned").exists {
                    break
                }
                toTop()
                if !taken.contains("kings-card") {
                    once("kings-card")
                } else if !taken.contains("kings-king") && kingQuery.firstMatch.exists {
                    once("kings-king")
                }

                // Pick someone for a dare or as a mate.
                if el("choice-confirm").exists {
                    for seat in 1...4 {
                        if tapIf("choice-\(seat)", 0.5) {
                            break
                        }
                    }
                    pause(0.4)
                    once("kings-pick")
                    _ = tapIf("choice-confirm", 2)
                    pause(0.6)
                }

                // Write a house rule, or a punishment for the pot, from the first idea.
                if el("kings-write").exists {
                    if !tapIf("kings-idea-0", 1) {
                        if tapIf("kings-field", 1) {
                            app.typeText("Talk like a pirate")
                        }
                    }
                    pause(0.4)
                    once("kings-write")
                    _ = tapIf("kings-write", 2)
                    pause(0.6)
                }

                // Second turn: give a bot a strike and show the pot, powers and strike board.
                if samTurns >= 2 && !taken.contains("kings-table") {
                    _ = tapIf("kings-strike-1", 1)
                    pause(0.4)
                    app.swipeUp()
                    app.swipeUp()
                    pause(0.6)
                    once("kings-table")
                    toTop()
                }

                _ = tapIf("kings-next", 2)
                pause(0.5)
                continue
            }

            // Still on Sam's card (a step above did not finish): move on.
            if el("kings-next").exists {
                _ = tapIf("choice-1", 0.5)
                _ = tapIf("choice-confirm", 0.5)
                _ = tapIf("kings-idea-0", 0.5)
                _ = tapIf("kings-write", 0.5)
                _ = tapIf("kings-next", 1)
                pause(0.4)
                continue
            }

            // A bot is playing.
            pause(0.3)
        }

        // Out of time: end early from the close menu so the finale still shows.
        if !el("kings-crowned").exists {
            if tapIf("party-exit", 2) {
                let finish: XCUIElement = app.buttons["Finish now and see the scores"]
                if finish.waitForExistence(timeout: 3) {
                    finish.tap()
                }
            }
        }

        if there("kings-crowned", 10) {
            pause(1.5)
            toTop()
            shot("kings-finale")
            app.swipeUp()
            app.swipeUp()
            pause(0.8)
            shot("kings-result")
        }
    }

    /// Spoons: Sam plays the hand like the bots do (keeps his most common rank), grabs when the
    /// spoons go, then photographs the Spoon Cam and the start of round two.
    func playSpoons() {
        let began: Date = Date()
        let screen: CGRect = app.frame

        // Every identifier on screen with its frame and label, from one snapshot, so nothing races.
        func walk(_ node: any XCUIElementSnapshot, _ depth: Int, _ frames: inout [String: CGRect], _ labels: inout [String: String]) {
            let id: String = node.identifier
            if !id.isEmpty && frames[id] == nil {
                frames[id] = node.frame
                labels[id] = node.label
            }
            if depth > 60 {
                return
            }
            for child in node.children {
                walk(child, depth + 1, &frames, &labels)
            }
        }

        // Rank from an id like "spoons-card-7-hearts".
        func rank(_ id: String, _ prefix: String) -> Int? {
            guard id.hasPrefix(prefix) else { return nil }
            let rest: String = String(id.dropFirst(prefix.count))
            let parts: [Substring] = rest.split(separator: "-")
            guard let first = parts.first else { return nil }
            return Int(String(first))
        }

        // Taps a spot on screen. Never fails, even if the control just went away.
        func poke(_ frame: CGRect) -> Bool {
            guard !frame.isEmpty, frame.midY > 30, frame.midY < screen.height - 20 else { return false }
            let origin: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            origin.withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
            return true
        }

        func dragPage(_ from: CGFloat, _ to: CGFloat) {
            let start: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
            let end: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to))
            start.press(forDuration: 0.05, thenDragTo: end)
            pause(0.5)
        }

        guard there("spoons-grab", 8) else { return }
        pause(1.0)
        shot("spoons-hand")

        var full: Int = 0
        var passes: Int = 0
        var grabbed: Bool = false
        var setShot: Bool = false
        var goneShot: Bool = false

        for _ in 0..<200 {
            if Date().timeIntervalSince(began) > 85 {
                break
            }
            guard let root = try? app.snapshot() else {
                pause(0.3)
                continue
            }
            var frames: [String: CGRect] = [:]
            var labels: [String: String] = [:]
            walk(root, 0, &frames, &labels)

            if frames["spoons-next"] != nil || frames["spoons-cam"] != nil || frames["spoons-loser"] != nil {
                break
            }
            guard let grabFrame = frames["spoons-grab"] else {
                pause(0.3)
                continue
            }
            // "Grab a spoon. 4 left." The first number seen is the full table.
            let digits: String = (labels["spoons-grab"] ?? "").filter { $0.isNumber }
            let left: Int = Int(digits) ?? 0
            if full == 0 {
                full = left
            }

            if grabbed {
                // Waiting for the others to finish grabbing.
                pause(0.4)
                continue
            }

            // Four of a kind in Sam's own hand.
            if frames["spoons-set"] != nil {
                if !setShot {
                    setShot = true
                    pause(0.3)
                    shot("spoons-four-of-a-kind")
                }
                if poke(grabFrame) || tapIf("spoons-grab", 1) {
                    grabbed = true
                }
                pause(0.5)
                continue
            }

            // Someone else made a set: spoons are vanishing. Grab one.
            if full > 0 && left < full {
                if !goneShot {
                    goneShot = true
                    pause(0.3)
                    shot("spoons-grab")
                }
                if poke(grabFrame) || tapIf("spoons-grab", 1) {
                    grabbed = true
                }
                pause(0.5)
                continue
            }

            // Pass a card. The new card and the hand, by rank.
            var ids: [String] = []
            var ranks: [Int] = []
            for (id, _) in frames {
                if let r = rank(id, "spoons-incoming-") {
                    ids.insert(id, at: 0)
                    ranks.insert(r, at: 0)
                } else if let r = rank(id, "spoons-card-") {
                    ids.append(id)
                    ranks.append(r)
                }
            }
            guard let newRank = rank(ids.first ?? "", "spoons-incoming-") else {
                pause(0.3)
                continue
            }
            var counts: [Int: Int] = [:]
            for r in ranks {
                counts[r] = (counts[r] ?? 0) + 1
            }
            let top: Int = counts.values.max() ?? 0
            let tied: [Int] = counts.keys.filter { (counts[$0] ?? 0) == top }.sorted()
            let keep: Int = tied.isEmpty ? newRank : tied[(passes / 6) % tied.count]
            // The card we hold fewest of goes, the new card first on a tie.
            var pick: String = ""
            var pickCount: Int = 99
            for index in 0..<ids.count where ranks[index] != keep {
                let c: Int = counts[ranks[index]] ?? 0
                if c < pickCount {
                    pickCount = c
                    pick = ids[index]
                }
            }
            if pick.isEmpty {
                pick = ids[0]
            }
            if let frame = frames[pick], poke(frame) {
                passes += 1
                if passes == 6 {
                    pause(0.6)
                    shot("spoons-passing")
                }
            }
            pause(0.15)
        }

        // The round's result and the Spoon Cam replay.
        if there("spoons-next", 6) || there("spoons-cam", 2) {
            pause(1.5)
            shot("spoons-result")
            if el("spoons-cam").exists {
                dragPage(0.75, 0.4)
                pause(1.0)
                shot("spoons-cam")
            }
            if tapIf("spoons-next", 3) {
                // Pictures come straight off the screen, so they still work if the app is too busy
                // to answer the test. Two of them a few seconds apart show whether it is moving.
                pause(1.5)
                shot("spoons-round-two")
                pause(4.0)
                shot("spoons-round-two-later")
            }
        } else {
            // No result in time: show the table and the letters instead.
            dragPage(0.75, 0.35)
            pause(0.6)
            shot("spoons-table")
        }
    }

    // Horse Race: Sam (seat 0, host) bets on Hearts, starts the race, holds it mid race for
    // shots, steps it on by hand, then settles and reaches the results. Never fails, always capped.
    func playDerby() {
        // Scrolls back up until the track is fully in view (only when it is on screen and scrolled off).
        let toTop: () -> Void = {
            var tries: Int = 0
            while tries < 3 {
                tries += 1
                let track: XCUIElement = self.el("derby-track")
                if !track.exists || track.isHittable { return }
                let from: XCUICoordinate = self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
                let to: XCUICoordinate = self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
                from.press(forDuration: 0.05, thenDragTo: to)
                self.pause(0.4)
            }
        }

        var shotBet: Bool = false
        var shotGate: Bool = false
        var shotRace: Bool = false
        var shotFinish: Bool = false
        var shotPayout: Bool = false
        var cheered: Int = 0
        var raceSeen: Date? = nil
        let start: Date = Date()
        var rounds: Int = 0

        while rounds < 160 && Date().timeIntervalSince(start) < 90 {
            rounds += 1

            // The results: the host gets Play again.
            if el("party-again").exists { break }

            // Betting: pick Hearts for 2 strikes, photograph the horse picker, lock it in.
            if el("derby-bet").exists {
                if !shotBet {
                    _ = tapIf("derby-suit-hearts", 2)
                    _ = tapIf("derby-strikes-2", 2)
                    pause(0.6)
                    shot("derby-bet")
                    shotBet = true
                } else {
                    _ = tapIf("derby-suit-spades", 1)
                }
                _ = tapIf("derby-bet", 2)
                pause(0.8)
                continue
            }

            // At the gate: the track at the start and the odds board, then Go.
            if el("derby-go").exists {
                if !shotGate {
                    pause(0.6)
                    toTop()
                    shot("derby-gate")
                    shotGate = true
                }
                _ = tapIf("derby-go", 2)
                pause(0.3)
                continue
            }

            // The race is running (the host's phone flips a card every 0.3 s under test).
            if el("derby-hold").exists && !el("derby-winner").exists {
                if raceSeen == nil { raceSeen = Date() }
                let since: TimeInterval = Date().timeIntervalSince(raceSeen ?? Date())
                // Only at the start of the race, and by its place on screen: the button goes the
                // moment a horse wins, and tapping an element that has just gone fails the test.
                if cheered < 3 {
                    let cheer: XCUIElement = el("derby-cheer")
                    if since < 1.5, cheer.exists {
                        let frame: CGRect = cheer.frame
                        if !frame.isEmpty {
                            let origin: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
                            origin.withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
                        }
                        cheered += 1
                    } else {
                        cheered = 3
                    }
                }
                if !shotRace && since > 2.0 {
                    // Hold the race, photograph the horses spread out.
                    _ = tapIf("derby-hold", 1)
                    pause(0.8)
                    toTop()
                    shot("derby-race")
                    shotRace = true
                    // Step it on by hand while held, toward the home stretch.
                    var flips: Int = 0
                    while flips < 9 && el("derby-flip").exists && !el("derby-winner").exists {
                        _ = tapIf("derby-flip", 1)
                        flips += 1
                        pause(0.35)
                    }
                    if !el("derby-winner").exists {
                        pause(0.8)
                        toTop()
                        shot("derby-race-late")
                        // Let it run again.
                        _ = tapIf("derby-hold", 1)
                    }
                    continue
                }
                // Still held (the resume tap missed): step it on by hand.
                if shotRace && el("derby-flip").exists {
                    _ = tapIf("derby-flip", 1)
                }
                pause(0.4)
                continue
            }

            // A horse is home: the winner, the flag and the rosette.
            if el("derby-winner").exists {
                if !shotFinish {
                    pause(1.4)
                    toTop()
                    shot("derby-finish")
                    shotFinish = true
                }
                if el("derby-settle").exists {
                    _ = tapIf("derby-settle", 2)
                    pause(0.8)
                    continue
                }
                pause(0.5)
                continue
            }

            // Payout: Sam backed the winner and hands strikes out.
            let give: XCUIElement = firstStarting("derby-give-")
            if give.exists {
                if !shotPayout {
                    pause(0.6)
                    shot("derby-payout")
                    shotPayout = true
                }
                if give.isHittable {
                    give.tap()
                } else {
                    _ = tapIf(give.identifier, 1)
                }
                pause(0.6)
                continue
            }

            pause(0.4)
        }

        // The results: winner, standings and who takes the strikes.
        if there("party-again", 10) {
            pause(1.5)
            shot("derby-over")
            app.swipeUp()
            pause(0.8)
            shot("derby-standings")
        }
    }

    // Ride the Bus screenshot walkthrough. Sam (seat 0, the host) climbs first,
    // cashes out to hand out strikes, then the bots climb, the bus leaves, someone rides it,
    // and the final screen shows. Every wait has a timeout and every loop a hard cap.
    func playBus() {
        var taken: Set<String> = []
        func once(_ name: String) {
            if taken.contains(name) { return }
            taken.insert(name)
            shot(name)
        }
        func exists(_ id: String) -> Bool {
            return el(id).exists
        }
        func enabled(_ id: String) -> Bool {
            let element: XCUIElement = el(id)
            return element.exists && element.isEnabled
        }
        func tapOne(_ first: String, _ second: String) {
            let pick: String = Bool.random() ? first : second
            if !tapIf(pick, 1) {
                _ = tapIf(first == pick ? second : first, 1)
            }
        }

        let deadline: Date = Date().addingTimeInterval(95)
        var boarded: Bool = false
        var rideGuesses: Int = 0
        var loops: Int = 0

        // The first screen: Sam's climb, red or black.
        if there("bus-guess-red", 6) {
            pause(1.0)
            once("bus-start")
        }

        while loops < 400 && Date() < deadline {
            loops += 1

            // The end: off the bus or the end of the line.
            if exists("party-again") {
                pause(1.5)
                once("bus-final")
                return
            }

            // Who rides the bus.
            if enabled("bus-board") {
                pause(1.0)
                once("bus-boarding")
                _ = tapIf("bus-board", 1)
                boarded = true
                pause(1.4)
                if !exists("bus-guess-red") {
                    // A friend is riding: catch the ride on Sam's phone.
                    once("bus-ride")
                }
                continue
            }

            // Handing out the pot as strikes.
            if exists("bus-give-send") {
                pause(0.6)
                let pluses: XCUIElementQuery = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "bus-give-plus-"))
                var taps: Int = 0
                while taps < 12 && !enabled("bus-give-send") {
                    let count: Int = pluses.count
                    if count == 0 { break }
                    let plus: XCUIElement = pluses.element(boundBy: taps % count)
                    if plus.exists && plus.isEnabled {
                        plus.tap()
                    }
                    taps += 1
                    pause(0.25)
                    if taps == 2 {
                        once("bus-give")
                    }
                }
                once("bus-give")
                _ = tapIf("bus-give-send", 1)
                pause(0.8)
                continue
            }

            // After a climb: the result, then on to the next climber.
            if enabled("bus-next") {
                pause(0.8)
                once("bus-result")
                _ = tapIf("bus-next", 1)
                pause(0.6)
                continue
            }

            // Sam's calls, on the ladder or on the bus.
            if enabled("bus-guess-red") {
                if boarded && rideGuesses > 0 {
                    once("bus-ride")
                }
                tapOne("bus-guess-red", "bus-guess-black")
                if boarded { rideGuesses += 1 }
                pause(0.7)
                continue
            }
            if enabled("bus-guess-higher") {
                if boarded { once("bus-ride") }
                tapOne("bus-guess-higher", "bus-guess-lower")
                if boarded { rideGuesses += 1 }
                pause(0.7)
                continue
            }
            if enabled("bus-guess-inside") {
                if boarded {
                    once("bus-ride")
                    tapOne("bus-guess-inside", "bus-guess-outside")
                    rideGuesses += 1
                } else {
                    // Two cards up and a pot to hand out: the ladder shot, then get off.
                    pause(0.6)
                    once("bus-ladder")
                    if !taken.contains("bus-give") && enabled("bus-cash-out") {
                        _ = tapIf("bus-cash-out", 1)
                    } else {
                        tapOne("bus-guess-inside", "bus-guess-outside")
                    }
                }
                pause(0.7)
                continue
            }
            if enabled("bus-guess-spades") {
                pause(0.5)
                once("bus-last-card")
                if !boarded && enabled("bus-cash-out") {
                    _ = tapIf("bus-cash-out", 1)
                } else {
                    let suits: [String] = ["bus-guess-spades", "bus-guess-hearts", "bus-guess-diamonds", "bus-guess-clubs"]
                    let pick: String = suits[Int.random(in: 0..<suits.count)]
                    _ = tapIf(pick, 1)
                    if boarded { rideGuesses += 1 }
                }
                pause(0.7)
                continue
            }

            // A friend is climbing or riding: wait for them.
            pause(0.4)
        }
    }

    // Cheat: Sam (seat 0, the host) plays against four bots. Shoots the hand, a claim,
    // a call and its verdict, the table, then ends the game early for the final screen.
    func playCheat() {
        let started: Date = Date()
        let cardQuery: XCUIElementQuery = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "cheat-card-"))
        var taken: Set<String> = []
        var calls: Int = 0
        var steps: Int = 0

        // One shot per moment, at most seven before the final screen.
        func once(_ name: String) {
            if !taken.contains(name) && taken.count < 7 {
                taken.insert(name)
                shot(name)
            }
        }

        _ = there("cheat-play", 4)
        pause(0.8)
        once("cheat-start")

        while steps < 150 && Date().timeIntervalSince(started) < 70 {
            steps += 1
            if el("party-winner").exists {
                break
            }
            // Enough moments: stop playing and end the game from the menu.
            if taken.count >= 6 && steps > 20 {
                break
            }
            if el("cheat-play").exists {
                // My turn: pick up to two cards from the left of the fan (Aces sort first).
                let first: XCUIElement = cardQuery.element(boundBy: 0)
                if first.exists && !first.isHittable {
                    app.swipeUp()
                    pause(0.4)
                }
                let pick: Int = min(2, cardQuery.count)
                var index: Int = 0
                while index < pick {
                    let card: XCUIElement = cardQuery.element(boundBy: index)
                    if card.exists && card.isHittable {
                        card.tap()
                        pause(0.3)
                    }
                    index += 1
                }
                pause(0.4)
                once("cheat-hand")
                if !tapIf("cheat-play", 2) {
                    pause(0.5)
                }
                pause(0.8)
                continue
            }
            if el("cheat-call").exists {
                // A bot just played: the claim card and the big Cheat button.
                pause(0.5)
                once("cheat-claim")
                calls += 1
                if calls % 2 == 1 {
                    _ = tapIf("cheat-call", 2)
                } else {
                    _ = tapIf("cheat-pass", 2)
                }
                pause(0.8)
                continue
            }
            if el("cheat-next").exists {
                // A reveal: the cards turned over and the verdict stamp on them.
                pause(1.0)
                let verdict: XCUIElement = el("cheat-verdict")
                let label: String = verdict.exists ? verdict.label : ""
                if label.contains("LIE") {
                    once("cheat-busted")
                    if !taken.contains("cheat-dare") && taken.count < 6 {
                        app.swipeUp()
                        pause(0.6)
                        once("cheat-dare")
                    }
                } else if label.contains("TRUE") {
                    once("cheat-truth")
                } else {
                    once("cheat-reveal")
                }
                _ = tapIf("cheat-next", 3)
                pause(0.8)
                continue
            }
            if steps > 10 && el("cheat-board").exists {
                // A bot's turn, with the pile grown in the middle.
                pause(0.3)
                once("cheat-table")
            }
            pause(0.5)
        }

        if !el("party-winner").exists {
            // End early from the close menu so the final scores show.
            if tapIf("party-exit", 2) {
                let finish: XCUIElement = app.buttons["Finish now and see the scores"]
                if finish.waitForExistence(timeout: 3) {
                    finish.tap()
                } else {
                    let keep: XCUIElement = app.buttons["Keep playing"]
                    if keep.exists {
                        keep.tap()
                    }
                }
            }
        }
        if there("party-winner", 5) {
            pause(1.2)
            if !taken.contains("cheat-final") {
                taken.insert("cheat-final")
                shot("cheat-final")
            }
        }
    }

    /// Great Minds with a room of twelve: everyone writes an answer at once, then the crowds come in,
    /// the host merges a lone answer into a crowd, and the scores.
    func testCrowdGreatMinds() {
        app.terminate()
        app.launchArguments += ["-crowd", "11"]
        app.launch()
        shotCount = 2400
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(5)
        guard tapIf("pick-greatminds") else {
            shot("greatminds-missing")
            return
        }
        pause()
        shot("greatminds-pick")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        for round in 1...2 {
            let field = el("greatminds-field")
            guard field.waitForExistence(timeout: 12) else {
                shot("greatminds-stuck")
                return
            }
            pause(0.6)
            if round == 1 { shot("greatminds-answer") }
            field.tap()
            pause(0.4)
            field.typeText(round == 1 ? "Pizza" : "Blue")
            pause(0.4)
            if round == 1 { shot("greatminds-typed") }
            if !tapIf("greatminds-send", 2) {
                // The keyboard may cover the button: Return sends it too.
                field.typeText("\n")
            }
            pause(0.3)
            if round == 1 && there("greatminds-mine", 1) {
                shot("greatminds-waiting")
            }
            // The crowds wait behind a drumroll. Photograph whatever is there if they never come.
            guard there("greatminds-next", 30) else {
                shot("greatminds-reveal-stuck")
                return
            }
            pause(2)
            shot("greatminds-reveal-\(round)")
            if round == 1 && tapIf("greatminds-merge", 2) {
                // A lone answer joins the biggest crowd, and the round is scored again.
                pause(0.5)
                shot("greatminds-merging")
                if tapIf("greatminds-single-0", 2) {
                    pause(0.3)
                    tapIf("greatminds-group-0", 2)
                    pause(1)
                    shot("greatminds-merged")
                } else {
                    tapIf("greatminds-merge", 1)
                }
            }
            app.swipeUp()
            pause(0.6)
            shot("greatminds-reveal-\(round)-more")
            app.swipeDown()
            pause(0.4)
            guard tapIf("greatminds-next", 4) else { return }
            pause(0.8)
        }
        // Finish it early: the final scores.
        guard tapIf("party-exit") else { return }
        let finish = app.buttons["Finish now and see the scores"]
        guard finish.waitForExistence(timeout: 4) else {
            shot("greatminds-finish-missing")
            return
        }
        finish.tap()
        pause(3)
        shot("greatminds-final")
    }

    /// Line Up with a room of twelve: Sam reads his secret number, taps the spot it most likely
    /// sits at, and locks the line once the pretend friends have picked theirs. Two rounds, then
    /// the host finishes early for the final scores.
    func testCrowdLineUp() {
        app.terminate()
        app.launchArguments += ["-crowd", "11"]
        app.launch()
        shotCount = 2500
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(4)
        guard tapIf("pick-lineup") else {
            shot("lineup-pick-missing")
            return
        }
        pause()
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        for round in 1...2 {
            guard there("lineup-number", 12) else {
                shot("lineup-stuck-\(round)")
                return
            }
            pause()
            if round == 1 { shot("lineup-number") }
            // The card reads "Your secret number is 37". Pick the spot that number most likely sits at.
            let number = Int(el("lineup-number").label.filter(\.isNumber)) ?? 50
            let size = 12
            let spot = min(size, max(1, number * size / 101 + 1))
            tapIf("lineup-spot-\(spot)", 4)
            // The pretend friends pick their spots a moment later.
            pause(2)
            shot("lineup-claimed-\(round)")
            app.swipeUp()
            pause(0.6)
            if round == 1 { shot("lineup-line") }
            guard tapIf("lineup-lock", 6) else {
                shot("lineup-lock-missing")
                return
            }
            // The real line waits behind a drumroll. Photograph whatever is there if it never comes.
            guard there("lineup-next", 20) else {
                shot("lineup-reveal-stuck")
                return
            }
            pause(2)
            shot("lineup-reveal-\(round)")
            app.swipeUp()
            pause(0.6)
            shot("lineup-reveal-\(round)-more")
            app.swipeUp()
            pause(0.6)
            shot("lineup-reveal-\(round)-scores")
            guard tapIf("lineup-next", 6) else { return }
        }
        // Finish it early: the team card and the final scores.
        guard there("lineup-number", 12) else { return }
        pause()
        guard tapIf("party-exit") else { return }
        let finish = app.buttons["Finish now and see the scores"]
        guard finish.waitForExistence(timeout: 4) else {
            shot("lineup-finish-missing")
            return
        }
        finish.tap()
        guard there("lineup-team", 8) else {
            shot("lineup-final-missing")
            return
        }
        pause(3)
        shot("lineup-final")
        app.swipeUp()
        pause()
        shot("lineup-final-scores")
    }

    func testCrowdBallpark() {
        app.terminate()
        app.launchArguments += ["-crowd", "11"]
        app.launch()
        shotCount = 2600
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(5)
        guard tapIf("pick-ballpark") else { return }
        pause()
        shot("crowd-ballpark-pick")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        for round in 1...2 {
            guard there("ballpark-key-1", 12) else {
                shot("crowd-ballpark-stuck")
                return
            }
            pause()
            if round == 1 { shot("crowd-ballpark-question") }
            for key in (round == 1 ? ["2", "5", "0"] : ["1", "2"]) {
                tapIf("ballpark-key-" + key, 2)
            }
            pause(0.4)
            if round == 1 { shot("crowd-ballpark-typed") }
            guard tapIf("ballpark-send") else { return }
            pause(0.6)
            if round == 1 { shot("crowd-ballpark-waiting") }
            // The pretend players guess in a moment, then the board opens for backing.
            let spot = firstStarting("ballpark-spot-")
            guard spot.waitForExistence(timeout: 15) else {
                shot("crowd-ballpark-stuck")
                return
            }
            pause()
            shot("crowd-ballpark-board-\(round)")
            reveal(spot)
            guard spot.exists, spot.isHittable else { return }
            spot.tap()
            pause(0.4)
            if round == 1 { shot("crowd-ballpark-picked") }
            guard tapIf("ballpark-back") else { return }
            pause(0.4)
            // The answer waits behind a drumroll. Photograph whatever is there if it never comes.
            guard there("ballpark-next", 30) else {
                shot("crowd-ballpark-stuck")
                return
            }
            pause(2)
            shot("crowd-ballpark-reveal-\(round)")
            app.swipeUp()
            pause(0.6)
            shot("crowd-ballpark-reveal-\(round)-more")
            tapIf("ballpark-next")
        }
        // Finish it early for the final scores.
        pause()
        guard tapIf("party-exit") else { return }
        let finish = app.buttons["Finish now and see the scores"]
        guard finish.waitForExistence(timeout: 4) else {
            shot("crowd-ballpark-finish-missing")
            return
        }
        finish.tap()
        pause(3)
        shot("crowd-ballpark-final")
    }

    func testCrowdLetterBlitz() {
        app.terminate()
        app.launchArguments += ["-crowd", "11"]
        app.launch()
        shotCount = 2700
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(5)
        guard tapIf("pick-blitz") else { return }
        pause()
        shot("crowd-blitz-pick")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        // A few real words per letter, so the pictures read like a real round.
        let words: [String: [String]] = [
            "A": ["Apricot", "Anvil", "Alarm clock", "Avalanche", "Accordion", "Alpaca"],
            "B": ["Blueberry", "Blender", "Bus was late", "Badger", "Banjo", "Bagel"],
            "C": ["Cherry", "Colander", "Cat sat on me", "Camel", "Cello", "Croissant"],
            "D": ["Date", "Dishwasher", "Dog ate my keys", "Dingo", "Drum", "Donut"],
            "E": ["Elderberry", "Eggbeater", "Elevator broke", "Emu", "Euphonium", "Eclair"],
            "F": ["Fig", "Frying pan", "Fell asleep", "Ferret", "Flute", "Fudge"],
            "G": ["Grapefruit", "Grater", "Got lost", "Gecko", "Guitar", "Granola"],
            "H": ["Honeydew", "Hot plate", "Hiccups", "Hedgehog", "Harp", "Hash browns"],
            "I": ["Imbe", "Ice tray", "Ironing", "Ibis", "Instrument", "Ice cream"],
            "J": ["Jackfruit", "Juicer", "Jammed zipper", "Jaguar", "Jazz drum", "Jelly"],
            "K": ["Kiwi", "Kettle", "Kids", "Koala", "Kazoo", "Kebab"],
            "L": ["Lime", "Ladle", "Lost my shoe", "Lemur", "Lute", "Lasagna"],
            "M": ["Mango", "Microwave", "Missed the bus", "Moose", "Maracas", "Muffin"],
            "N": ["Nectarine", "Nutcracker", "Nap ran long", "Newt", "Nose flute", "Nachos"],
            "O": ["Orange", "Oven mitt", "Overslept", "Otter", "Oboe", "Omelette"],
            "P": ["Peach", "Peeler", "Parade", "Panda", "Piano", "Pancakes"],
            "R": ["Raspberry", "Rolling pin", "Rain", "Raccoon", "Recorder", "Ravioli"],
            "S": ["Strawberry", "Spatula", "Sleepwalking", "Sloth", "Saxophone", "Scone"],
            "T": ["Tangerine", "Toaster", "Traffic", "Toucan", "Trumpet", "Tart"],
            "W": ["Watermelon", "Whisk", "Wrong train", "Walrus", "Whistle", "Waffle"]
        ]
        for round in 1...2 {
            let first = app.textFields["blitz-field-0"]
            guard first.waitForExistence(timeout: 15) else {
                shot("crowd-blitz-stuck-write")
                return
            }
            pause()
            if round == 1 { shot("crowd-blitz-letter") }
            let tile = el("blitz-letter")
            let letter = tile.exists ? String(tile.label.last ?? "A") : "A"
            let list = words[letter] ?? (0..<6).map { letter + "ingo" + String($0) }
            first.tap()
            pause(0.4)
            // Return on each box is Next, which moves on to the box below.
            for index in 0..<6 {
                guard el("blitz-field-\(index)").exists else { break }
                // Leave one blank in the first round, like a real player out of ideas.
                let answer = round == 1 && index == 4 ? "" : list[index % list.count]
                app.typeText(answer + "\n")
                if round == 1 && index == 2 {
                    pause(0.3)
                    shot("crowd-blitz-typing")
                }
            }
            pause(0.5)
            guard tapIf("blitz-send", 4) else {
                shot("crowd-blitz-no-send")
                return
            }
            pause(0.6)
            if round == 1 { shot("crowd-blitz-sent") }
            // The pretend players answer by themselves, then the answers come up a category at a time.
            guard there("blitz-next-page", 20) else {
                shot("crowd-blitz-stuck-challenge")
                return
            }
            pause(1.2)
            shot("crowd-blitz-challenge-\(round)")
            if round == 1 {
                // A thumbs down on the first answer that isn't this phone's own.
                if tapIf("blitz-answer-1", 2) {
                    pause(0.6)
                    shot("crowd-blitz-thumbs-down")
                }
            }
            var pages = 0
            while pages < 8 && tapIf("blitz-next-page", 4) {
                pages += 1
                pause(0.8)
                if round == 1 && pages == 2 {
                    shot("crowd-blitz-challenge-clash")
                }
            }
            // The scores wait behind a drumroll. Photograph whatever is there if they never come.
            guard there("blitz-next", 30) else {
                shot("crowd-blitz-stuck-scores")
                return
            }
            pause(2)
            shot("crowd-blitz-scores-\(round)")
            app.swipeUp()
            pause(0.6)
            shot("crowd-blitz-scores-\(round)-more")
            tapIf("blitz-next")
        }
        // Finish it early to see the final screen.
        pause()
        guard tapIf("party-exit") else { return }
        let finish = app.buttons["Finish now and see the scores"]
        guard finish.waitForExistence(timeout: 4) else {
            shot("crowd-blitz-finish-missing")
            return
        }
        finish.tap()
        pause(3)
        shot("crowd-blitz-final")
    }

    func testCrowdSecretMissions() {
        app.terminate()
        app.launchArguments += ["-crowd", "11"]
        app.launch()
        shotCount = 2800
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(5)
        guard tapIf("pick-missions") else { return }
        pause()
        shot("crowd-missions-pick")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        // The host picks how long the game runs.
        guard there("missions-length-10", 10) else {
            shot("crowd-missions-stuck-setup")
            return
        }
        pause()
        shot("crowd-missions-length")
        guard tapIf("missions-length-10") else { return }
        guard there("missions-card", 8) else {
            shot("crowd-missions-stuck")
            return
        }
        pause()
        shot("crowd-missions-card")
        // In the walkthrough a tap leaves the card open, since nothing can hold it and take a picture.
        if tapIf("missions-card") {
            pause(0.6)
            shot("crowd-missions-card-open")
            tapIf("missions-card")
            pause(0.4)
        }
        for round in 1...2 {
            // A bot may have just said it got us: answer first, the claim button sits under the question.
            if tapIf("missions-yes", 1) {
                pause(0.8)
            }
            guard tapIf("missions-claim", 6) else {
                shot("crowd-missions-claim-missing")
                break
            }
            pause(0.3)
            if round == 1 {
                shot("crowd-missions-claiming")
            }
            // The target answers by itself in a moment, and the report lands in every feed.
            _ = there("missions-report", 8)
            pause(2)
            shot("crowd-missions-feed-\(round)")
        }
        // A hunch: call Busted! on somebody.
        if tapIf("missions-bust", 4) {
            pause(0.5)
            shot("crowd-missions-bust-pick")
            let names = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH 'choice-' AND identifier != 'choice-confirm'")
            )
            let pick = names.element(boundBy: 2)
            if pick.waitForExistence(timeout: 4) {
                pick.tap()
                pause(0.4)
                tapIf("choice-confirm")
                pause(1)
                shot("crowd-missions-bust-result")
            }
        }
        // Sooner or later a bot says it got us: the moment we find out what it was up to.
        if there("missions-question", 20) {
            pause(0.6)
            shot("crowd-missions-question")
            tapIf("missions-yes")
            pause(1)
            shot("crowd-missions-answered")
        }
        // The host ends it, with a check first.
        guard tapIf("missions-end", 6) else {
            shot("crowd-missions-end-missing")
            return
        }
        let sure = app.buttons["End it now"]
        guard sure.waitForExistence(timeout: 4) else {
            shot("crowd-missions-confirm-missing")
            return
        }
        sure.tap()
        guard there("party-winner", 20) else {
            shot("crowd-missions-final-stuck")
            return
        }
        pause(2)
        shot("crowd-missions-final")
        app.swipeUp()
        pause(0.6)
        shot("crowd-missions-final-more")
        app.swipeUp()
        pause(0.6)
        shot("crowd-missions-secrets")
    }

    /// One Clue with a room of twelve: Sam writes a clue or takes a turn as the Guesser, the
    /// pretend friends write theirs, the twins get wiped, and the word comes out.
    func testCrowdOneClue() {
        app.terminate()
        app.launchArguments += ["-crowd", "11"]
        app.launch()
        shotCount = 2900
        ensurePlayers()
        let join = app.buttons["home-join"]
        reveal(join)
        guard join.waitForExistence(timeout: 5), join.isHittable else { return }
        join.tap()
        guard there("join-host", 6), tapIf("join-host") else { return }
        let go = app.buttons["party-start"]
        guard go.waitForExistence(timeout: 6) else { return }
        // The friends walk in one by one.
        pause(5)
        guard tapIf("pick-oneclue") else { return }
        pause()
        shot("oneclue-pick")
        guard go.isEnabled else { return }
        go.tap()
        pause(1.5)
        tapIf("party-intro-go", 4)
        for round in 1...2 {
            let clueField = el("oneclue-clue-field")
            let guesser = el("oneclue-guesser")
            let guessField = el("oneclue-guess-field")
            // Sam either writes a clue, or is the Guesser this round and waits for the others.
            var waited = 0
            while waited < 24 && !clueField.exists && !guesser.exists && !guessField.exists {
                pause(0.5)
                waited += 1
            }
            if clueField.exists {
                pause(0.6)
                shot("oneclue-word-\(round)")
                clueField.tap()
                clueField.typeText("zigzag")
                pause(0.4)
                shot("oneclue-typed-\(round)")
                if !tapIf("oneclue-clue-send", 2) {
                    clueField.typeText("\n")
                }
                pause(0.3)
                shot("oneclue-locked-\(round)")
                // The wipes flash up on the writers' phones while the Guesser thinks.
                if there("oneclue-wiped", 4) || there("oneclue-survivors", 2) {
                    pause(0.4)
                    shot("oneclue-wipes-\(round)")
                }
            } else {
                if guesser.exists {
                    shot("oneclue-guesser-wait-\(round)")
                }
                guard guessField.waitForExistence(timeout: 20) else {
                    shot("oneclue-stuck-\(round)")
                    return
                }
                pause(0.8)
                shot("oneclue-guess-\(round)")
                guessField.tap()
                guessField.typeText("pizza")
                pause(0.4)
                shot("oneclue-guess-typed-\(round)")
                if !tapIf("oneclue-guess-send", 2) {
                    guessField.typeText("\n")
                }
            }
            // The answer waits behind a drumroll. Photograph whatever is there if it never comes.
            guard there("oneclue-next", 30) else {
                shot("oneclue-stuck-result-\(round)")
                return
            }
            pause(1.5)
            shot("oneclue-result-\(round)")
            if round == 1 && el("oneclue-countit").exists {
                shot("oneclue-countit")
            }
            app.swipeUp()
            pause(0.6)
            shot("oneclue-result-\(round)-more")
            app.swipeUp()
            pause(0.6)
            shot("oneclue-scores-\(round)")
            tapIf("oneclue-next")
            pause(0.8)
        }
        // Finish it early for the final screen.
        guard tapIf("party-exit") else { return }
        let finish = app.buttons["Finish now and see the scores"]
        guard finish.waitForExistence(timeout: 4) else {
            shot("oneclue-finish-missing")
            return
        }
        finish.tap()
        if there("oneclue-room", 8) {
            pause(2.5)
            shot("oneclue-final")
            app.swipeUp()
            pause(1)
            shot("oneclue-final-more")
        }
    }
}
