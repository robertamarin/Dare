import XCTest

/// Walks through the whole app and saves a screenshot of every screen.
/// Run on a simulator. The pictures are attached to the test result and, on a simulator,
/// also written to a "dare-shots" folder in the Mac's home folder.
final class DareUITests: XCTestCase {
    private var app: XCUIApplication!
    private var shotCount = 0
    private var sawBomb = false

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        // "-uitest" gives Time Bombs a short fuse and keeps the rating prompt away.
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uitest", "1"]
        app.launch()
    }

    // MARK: Helpers

    private func shot(_ name: String) {
        shotCount += 1
        let file = String(format: "%02d-%@", shotCount, name)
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

    private func button(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func buttonStarting(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", text)).firstMatch
    }

    @discardableResult
    private func tap(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 5) -> Bool {
        guard element.waitForExistence(timeout: timeout) else {
            XCTFail("Could not find " + what)
            return false
        }
        element.tap()
        return true
    }

    /// Scrolls the home screen until a deck tile is on screen, then taps it.
    private func tapDeck(_ title: String, element: XCUIElement? = nil) {
        let tile = element ?? button(title)
        var swipes = 0
        while !(tile.exists && tile.isHittable) && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        // The tile may be above what is on screen (the home screen keeps its scroll position).
        swipes = 0
        while !(tile.exists && tile.isHittable) && swipes < 10 {
            app.swipeDown()
            swipes += 1
        }
        // A tile at the very bottom sits under the Play bar. Nudge it up before tapping.
        if tile.exists && tile.frame.midY > app.frame.height - 170 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            from.press(forDuration: 0.1, thenDragTo: to)
            pause(0.5)
        }
        tap(tile, title + " deck")
    }

    /// Scrolls to the House Deck row under the deck tiles and taps it.
    private func tapHouseRow(_ title: String) {
        let row = app.buttons["house-row"]
        var swipes = 0
        while !(row.exists && row.isHittable) && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        if row.exists && row.frame.midY > app.frame.height - 170 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            from.press(forDuration: 0.1, thenDragTo: to)
            pause(0.5)
        }
        tap(row, title)
    }

    private func addPlayers(_ names: [String]) {
        for name in names {
            let field = app.textFields.firstMatch
            guard tap(field, "the name field") else { return }
            field.typeText(name + "\n")
        }
        // Return on an empty field puts the keyboard away.
        let field = app.textFields.firstMatch
        if field.waitForExistence(timeout: 2) {
            field.tap()
            field.typeText("\n")
        }
    }

    private func pause(_ seconds: TimeInterval = 0.8) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// Makes one move on a strikes card, whatever kind of card is showing.
    private func playCard(skip: Bool) {
        if button("Light the fuse").exists {
            playBomb()
            return
        }
        let skipButton = buttonStarting("Skip")
        let doneButton = buttonStarting("Did it")
        let ruleButton = button("Rule is on")
        if skip && skipButton.exists {
            skipButton.tap()
        } else if doneButton.exists {
            doneButton.tap()
        } else if ruleButton.exists {
            ruleButton.tap()
        } else if button("It was a tie").exists {
            button("It was a tie").tap()
        } else if app.buttons["Draw"].exists {
            app.buttons["Draw"].tap()
        } else if skipButton.exists {
            skipButton.tap()
        }
        pause(0.6)
    }

    /// A Time Bomb card: light it, wait for the bang, then say who was holding the phone.
    private func playBomb() {
        let first = !sawBomb
        sawBomb = true
        if first { shot("bomb-card") }
        button("Light the fuse").tap()
        if first {
            pause(0.7)
            shot("bomb-ticking")
        }
        let dud = button("It was a dud")
        XCTAssertTrue(dud.waitForExistence(timeout: 10), "the Time Bomb never went off")
        if first {
            pause(0.5)
            shot("bomb-boom")
        }
        let holder = app.buttons["Sam"]
        if holder.exists {
            holder.tap()
        } else if dud.exists {
            dud.tap()
        }
        pause(0.6)
    }

    /// One turn of No Peeking. The simulator cannot be tilted, so the game shows buttons.
    private func playGuessTurn(hits: Int, first: Bool) {
        if first { shot("peek-ready") }
        tap(app.buttons["I'm ready"], "the I'm ready button")
        pause(0.6)
        if first { shot("peek-place") }
        tap(app.buttons["guess-start"], "the tap to start button")
        let gotIt = app.buttons["Got it"]
        guard gotIt.waitForExistence(timeout: 8) else {
            XCTFail("No Peeking never showed a word")
            return
        }
        if first { shot("peek-word") }
        for _ in 0..<hits {
            if gotIt.exists {
                gotIt.tap()
            }
            pause(0.9)
        }
        if app.buttons["Pass"].exists {
            app.buttons["Pass"].tap()
        }
        XCTAssertTrue(app.staticTexts["Time's up"].waitForExistence(timeout: 15), "the No Peeking turn did not end")
        pause()
        if first { shot("peek-summary") }
    }

    // MARK: The walkthrough

    func testWalkthrough() throws {
        XCTAssertTrue(app.staticTexts["Who's playing?"].waitForExistence(timeout: 15), "home screen did not appear")
        shot("home-empty")

        addPlayers(["Sam", "Alex", "Jo", "Riley"])
        pause()
        shot("home-players")

        // Adult deck: the 18+ question comes first.
        tapDeck("Adults Only")
        pause()
        shot("age-check")
        tap(button("18 or older"), "the age confirmation")
        pause()
        shot("home-deck-picked")

        // Every deck is free: a second deck joins the game with one tap and nothing asks for money.
        tapDeck("Chaos Mode")
        pause()
        shot("home-two-decks")
        XCTAssertFalse(button("Not now").exists, "a paywall opened for a free deck")
        app.swipeUp()
        pause()
        shot("home-more-decks")
        app.swipeDown()
        pause()

        tap(app.buttons["Options"], "the options button")
        pause()
        shot("options-top")
        app.swipeUp()
        pause()
        shot("options-bottom")
        tap(app.buttons["Done"], "the options Done button")
        pause()

        // Strikes game.
        tap(buttonStarting("Play"), "the Play button")
        XCTAssertTrue(app.staticTexts["Round 1"].waitForExistence(timeout: 8), "the game did not start")
        pause()
        shot("game-first-card")
        playCard(skip: false)
        shot("game-second-card")
        playCard(skip: true)
        shot("game-after-skip")
        tap(app.buttons["Scoreboard"], "the scoreboard button")
        pause()
        shot("scoreboard")
        tap(button("Keep playing"), "Keep playing")
        pause()

        // Skip until somebody loses. Stop for a picture of a vote, duel or rule card on the way.
        var sawGroupCard = false
        var moves = 0
        while !app.staticTexts["Game over"].exists && moves < 80 {
            if !sawGroupCard && (button("It was a tie").exists || app.buttons["Draw"].exists) {
                sawGroupCard = true
                shot("game-group-card")
            }
            playCard(skip: true)
            moves += 1
        }
        XCTAssertTrue(app.staticTexts["Game over"].waitForExistence(timeout: 5), "the game never ended")
        pause(1.5)
        shot("game-over")
        // The loser draws a forfeit.
        tap(button("Draw the forfeit"), "the forfeit button")
        pause(1.2)
        shot("game-over-forfeit")
        XCTAssertTrue(button("Draw a different one").waitForExistence(timeout: 3), "no forfeit was drawn")
        app.swipeUp()
        pause()
        shot("game-over-awards")
        // The results as a picture.
        tap(button("Share the results"), "Share the results")
        XCTAssertTrue(button("Share the picture").waitForExistence(timeout: 5), "the results picture did not open")
        pause()
        shot("results-poster")
        tap(app.buttons["Close"], "the poster Close button")
        pause()
        tap(button("Back to decks"), "Back to decks")
        pause()

        // Never Have I Ever.
        tapDeck("Never Have I Ever")
        pause()
        shot("home-never-picked")
        tap(buttonStarting("Play"), "the Play button")
        pause(1.5)
        shot("never-card")
        tap(button("Alex"), "a player on the Never screen")
        tap(button("Jo"), "a player on the Never screen")
        shot("never-picked")
        tap(button("Next card"), "Next card")
        pause()
        shot("never-second-card")
        tap(app.buttons["End game"], "the close button")
        pause()
        // The sheet's End game button is the last one with that label (the first is the close button behind it).
        let endButtons = app.buttons.matching(NSPredicate(format: "label == %@", "End game"))
        tap(endButtons.element(boundBy: max(endButtons.count - 1, 0)), "End game in the scoreboard")
        pause()

        // An all-vote game.
        tapDeck("Most Likely To")
        pause()
        tap(buttonStarting("Play"), "the Play button")
        pause(1.5)
        shot("likely-card")
        tap(button("Alex"), "a player on the vote card")
        pause(1.2)
        shot("likely-after-vote")
        tap(app.buttons["Scoreboard"], "the scoreboard button")
        pause()
        let endVote = app.buttons.matching(NSPredicate(format: "label == %@", "End game"))
        tap(endVote.element(boundBy: max(endVote.count - 1, 0)), "End game in the scoreboard")
        pause()

        // Curious Questions.
        tapDeck("Curious Questions")
        tap(buttonStarting("Play"), "the Play button")
        pause(1.5)
        shot("questions-card")
        tap(app.buttons["End game"], "the close button")
        pause()
        let endChat = app.buttons.matching(NSPredicate(format: "label == %@", "End game"))
        tap(endChat.element(boundBy: max(endChat.count - 1, 0)), "End game in the scoreboard")
        pause()

        // The House Deck: write a card, then play it.
        tapHouseRow("Write your own cards")
        pause()
        shot("house-empty")
        let cardField = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields["Your card"]
        if tap(cardField, "the House Deck text field") {
            cardField.typeText("Do your best impression of @")
        }
        tap(app.buttons["Add card"], "Add card")
        pause()
        shot("house-one-card")
        XCTAssertTrue(app.staticTexts["1 of 60 cards"].waitForExistence(timeout: 3), "the card was not added")
        tap(app.buttons["house-done"], "the House Deck Done button")
        pause(1.2)
        XCTAssertFalse(app.buttons["Add card"].exists, "the House Deck editor did not close")
        // The new deck has its own tile. The row under it opens the editor again.
        let houseTile = app.buttons["deck-house"]
        tapDeck("House Deck", element: houseTile)
        pause()
        shot("home-house-deck")
        // If the deck was already picked, the tap above unpicked it. Pick it again.
        if !buttonStarting("Play").exists {
            tapDeck("House Deck", element: houseTile)
            pause()
        }
        tap(buttonStarting("Play"), "the Play button")
        XCTAssertTrue(app.staticTexts["Round 1"].waitForExistence(timeout: 8), "the House Deck game did not start")
        pause()
        shot("house-card")
        XCTAssertTrue(buttonStarting("Did it").exists, "the House Deck card has no Did it button")

        // No Peeking: the forehead game has its own side of the home screen.
        tap(app.buttons["End game"], "the close button")
        pause()
        let endHouse = app.buttons.matching(NSPredicate(format: "label == %@", "End game"))
        tap(endHouse.element(boundBy: max(endHouse.count - 1, 0)), "End game in the scoreboard")
        pause()
        tapDeck("No Peeking", element: app.buttons["tab-guess"])
        pause()
        shot("home-no-peeking")
        tapDeck("Zoo Break")
        pause()
        shot("home-no-peeking-picked")
        tap(buttonStarting("Play"), "the Play button")
        XCTAssertTrue(
            app.staticTexts["Sam, you're up"].waitForExistence(timeout: 8),
            "the No Peeking game did not start"
        )
        var turn = 0
        while turn < 6 {
            playGuessTurn(hits: turn == 0 ? 2 : 1, first: turn == 0)
            turn += 1
            if app.buttons["See the scores"].exists { break }
            tap(buttonStarting("Hand the phone"), "the hand over button")
            pause()
        }
        XCTAssertEqual(turn, 4, "everyone should get one turn")
        tap(app.buttons["See the scores"], "See the scores")
        XCTAssertTrue(app.staticTexts["Final scores"].waitForExistence(timeout: 5), "no final scores")
        XCTAssertTrue(app.staticTexts["Sam wins"].exists, "Sam guessed the most and should win")
        pause()
        shot("peek-scores")
        if button("Draw the forfeit").exists {
            app.swipeUp()
            tap(button("Draw the forfeit"), "Draw the forfeit")
            pause()
            shot("peek-forfeit")
        }
        tapDeck("Back to decks")
        XCTAssertTrue(app.staticTexts["Who's playing?"].waitForExistence(timeout: 8), "did not get back home")

        // The Time Bomb turns up at random in the strikes game. Say so if this run never met one.
        if !sawBomb {
            print("NOTE: no Time Bomb card came up in this walkthrough")
        }
    }
}
