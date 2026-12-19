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

    /// Scrolls until the element sits well inside the screen: up and down for the page,
    /// sideways for a shelf on the home screen.
    @discardableResult
    private func reveal(_ element: XCUIElement) -> Bool {
        let size = app.frame.size
        for _ in 0..<16 {
            guard element.exists else {
                drag(from: CGVector(dx: 0.5, dy: 0.7), to: CGVector(dx: 0.5, dy: 0.35))
                continue
            }
            let frame = element.frame
            if frame.midY > size.height - 190 {
                drag(from: CGVector(dx: 0.5, dy: 0.7), to: CGVector(dx: 0.5, dy: 0.42))
            } else if frame.midY < 130 {
                drag(from: CGVector(dx: 0.5, dy: 0.35), to: CGVector(dx: 0.5, dy: 0.62))
            } else if frame.maxX > size.width - 4 {
                dragRow(y: frame.midY, from: 0.85, to: 0.35)
            } else if frame.minX < 4 {
                dragRow(y: frame.midY, from: 0.15, to: 0.65)
            } else {
                return true
            }
        }
        return element.exists && element.isHittable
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

    /// Scrolls a deck tile (or any button) into view and taps it.
    private func tapDeck(_ title: String, element: XCUIElement? = nil) {
        let tile = element ?? button(title)
        reveal(tile)
        tap(tile, title)
    }

    private func deck(_ id: String) -> XCUIElement {
        app.buttons["deck-" + id]
    }

    /// Scrolls to the House Deck row under the dare decks and taps it.
    private func tapHouseRow(_ title: String) {
        tapDeck(title, element: app.buttons["house-row"])
    }

    private func scrollHomeToTop() {
        // Stop as soon as the top bar is on screen: a swipe on a page that is already at the top
        // can land on the carousel card and open its game.
        let top = app.buttons["home-shame"]
        for _ in 0..<8 {
            if top.exists && top.isHittable { break }
            app.swipeDown()
        }
        pause(0.5)
    }

    // MARK: Party helpers

    private func firstChoice() -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'choice-' AND identifier != 'choice-confirm'")).firstMatch
    }

    /// Picks the first name in a picker and locks it in.
    private func pickSomeone() {
        let choice = firstChoice()
        guard choice.waitForExistence(timeout: 4) else { return }
        reveal(choice)
        choice.tap()
        let confirm = app.buttons["choice-confirm"]
        reveal(confirm)
        confirm.tap()
        pause(0.6)
    }

    /// One phone passed around: hands it to each waiting player in turn, lets `turn` play for them,
    /// then puts it back in the middle. Returns how many players had a turn.
    @discardableResult
    private func passAround(_ turn: () -> Void) -> Int {
        var turns = 0
        while app.buttons["curtain-ready"].waitForExistence(timeout: 3) && turns < 12 {
            app.buttons["curtain-ready"].tap()
            pause(0.5)
            turn()
            turns += 1
        }
        let show = app.buttons["show-table"]
        if show.waitForExistence(timeout: 2) {
            show.tap()
            pause(0.6)
        }
        return turns
    }

    /// Turns over a face-down secret card, if one is showing.
    private func flipCard() {
        let card = app.buttons["flip-card"]
        if card.waitForExistence(timeout: 4) {
            card.tap()
            pause(0.9)
        }
    }

    /// Draws a little house on the Doodle Chain pad, one line at a time.
    private func doodle(on pad: XCUIElement) {
        let lines: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.25, 0.5, 0.75, 0.5), (0.75, 0.5, 0.75, 0.85), (0.75, 0.85, 0.25, 0.85), (0.25, 0.85, 0.25, 0.5),
            (0.18, 0.54, 0.5, 0.2), (0.5, 0.2, 0.82, 0.54), (0.44, 0.85, 0.44, 0.66), (0.44, 0.66, 0.56, 0.66),
            (0.56, 0.66, 0.56, 0.85),
        ]
        for (x1, y1, x2, y2) in lines {
            pad.coordinate(withNormalizedOffset: CGVector(dx: x1, dy: y1))
                .press(forDuration: 0.05, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: x2, dy: y2)))
        }
        pause(0.4)
    }

    /// Opens a party game's page from the home screen.
    private func openPartyGame(_ id: String) {
        tapDeck(id, element: app.buttons["poster-" + id])
        XCTAssertTrue(app.buttons["play-phones"].waitForExistence(timeout: 5), "the \(id) page did not open")
        pause()
    }

    /// Opens a room for a party game and waits for the pretend friends to join.
    private func openRoom(_ id: String) {
        openPartyGame(id)
        tap(app.buttons["play-phones"], "Play on everyone's phone")
        let start = app.buttons["party-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "the room for \(id) did not open")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: start)
        waitForExpectations(timeout: 10)
        pause()
    }

    private func startRoom() {
        tap(app.buttons["party-start"], "Start")
        pause()
    }

    private func leaveParty(_ label: String) {
        tap(app.buttons["party-exit"], "the party close button")
        pause(0.6)
        tap(app.buttons[label], label)
        XCTAssertTrue(app.staticTexts["Who's playing?"].waitForExistence(timeout: 8), "did not get back home")
        pause()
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

        // The card game photos run first on the same simulator and leave their four players behind.
        // Typing the same names again would glue them into new ones, so only add them to an empty list.
        let alreadyIn = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Sam'")).firstMatch
        if !alreadyIn.exists {
            addPlayers(["Sam", "Alex", "Jo", "Riley"])
        }
        pause()
        shot("home-players")

        // Adult deck: the 18+ question comes first.
        tapDeck("Adults Only", element: deck("party"))
        pause()
        shot("age-check")
        tap(button("18 or older"), "the age confirmation")
        pause()
        shot("home-deck-picked")

        // Every deck is free: a second deck joins the game with one tap and nothing asks for money.
        tapDeck("Chaos Mode", element: deck("chaos"))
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
        // Tonight's awards about everyone at the table, made to share.
        reveal(app.buttons["night-awards"])
        tap(app.buttons["night-awards"], "the Night Awards button")
        XCTAssertTrue(app.buttons["night-awards-done"].waitForExistence(timeout: 5), "the Night Awards did not open")
        pause()
        shot("night-awards")
        tap(app.buttons["night-awards-done"], "the Night Awards Done button")
        pause()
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
        tapDeck("Never Have I Ever", element: deck("never"))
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
        tapDeck("Most Likely To", element: deck("likely"))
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
        tapDeck("Curious Questions", element: deck("questions"))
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
        reveal(deck("peek-zoo"))
        pause()
        shot("home-no-peeking")
        tapDeck("Zoo Break", element: deck("peek-zoo"))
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
        let back = button("Back to decks")
        if back.exists && back.frame.midY > app.frame.height - 120 {
            app.swipeUp()
        }
        tap(back, "Back to decks")
        XCTAssertTrue(app.staticTexts["Who's playing?"].waitForExistence(timeout: 8), "did not get back home")

        // The home screen: a carousel of games, then shelves.
        scrollHomeToTop()
        shot("home-top")
        // The Hall of Shame, empty before anyone has filmed a punishment.
        tap(app.buttons["home-shame"], "the Hall of Shame button")
        XCTAssertTrue(app.otherElements["shame-empty"].waitForExistence(timeout: 5) || app.staticTexts["Hall of Shame"].exists, "the Hall of Shame did not open")
        pause()
        shot("hall-of-shame")
        tap(app.buttons["shame-close"], "close the Hall of Shame")
        pause()
        reveal(app.buttons["poster-night"])
        shot("home-lineup")
        reveal(app.buttons["poster-blend"])
        shot("home-phone-games")

        // Blend In, one phone passed around.
        openPartyGame("blend")
        shot("blend-page")
        // Set the stakes before playing.
        if reveal(app.buttons["stakes-suggest"]) {
            tap(app.buttons["stakes-suggest"], "Surprise me")
            pause()
            shot("blend-stakes")
        }
        reveal(app.buttons["play-pass"])
        tap(app.buttons["play-pass"], "Pass one phone around")
        XCTAssertTrue(app.buttons["curtain-ready"].waitForExistence(timeout: 5), "Blend In did not start")
        shot("blend-curtain")
        var firstCard = true
        let read = passAround {
            if firstCard {
                shot("blend-card-cover")
            }
            flipCard()
            if firstCard {
                shot("blend-card")
                firstCard = false
            }
            tap(app.buttons["blend-seen"], "Got it, hide it")
        }
        XCTAssertEqual(read, 4, "every player should see their card")
        XCTAssertTrue(button("Time to vote").waitForExistence(timeout: 5), "no clue round")
        shot("blend-clues")
        tap(button("Time to vote"), "Time to vote")
        var firstVote = true
        let voted = passAround {
            if app.buttons["blend-option"].firstMatch.exists {
                shot("blend-faker-guess")
                app.buttons["blend-option"].firstMatch.tap()
                return
            }
            if firstVote {
                shot("blend-vote")
                firstVote = false
            }
            pickSomeone()
        }
        XCTAssertGreaterThanOrEqual(voted, 4, "everyone should vote")
        // A caught Imposter is shown to the table first, then the phone goes to them for one guess.
        if app.buttons["blend-pass"].waitForExistence(timeout: 3) {
            shot("blend-caught")
            reveal(app.buttons["blend-pass"])
            app.buttons["blend-pass"].tap()
            passAround {
                if app.buttons["blend-option"].firstMatch.waitForExistence(timeout: 3) {
                    shot("blend-faker-guess")
                    app.buttons["blend-option"].firstMatch.tap()
                }
            }
        }
        XCTAssertTrue(app.buttons["blend-next"].waitForExistence(timeout: 5), "no Blend In result")
        pause()
        shot("blend-result")
        tapDeck("End the game", element: button("End the game"))
        XCTAssertTrue(app.staticTexts["party-winner"].waitForExistence(timeout: 5), "no Blend In final scores")
        shot("blend-final")
        if reveal(app.staticTexts["punishment-text"]) {
            pause()
            shot("blend-punishment")
        }
        // The Night Awards now cover three games: the dare game, No Peeking and Blend In.
        if reveal(app.buttons["night-awards"]) {
            tap(app.buttons["night-awards"], "the Night Awards button")
            if app.buttons["night-awards-done"].waitForExistence(timeout: 5) {
                pause()
                shot("blend-night-awards")
                tap(app.buttons["night-awards-done"], "the Night Awards Done button")
                pause()
            }
        }
        leaveParty("End the game")

        // After Dark on everyone's phone. On the simulator, pretend friends join the room.
        openRoom("night")
        shot("room-lobby")
        startRoom()
        XCTAssertTrue(app.buttons["flip-card"].waitForExistence(timeout: 6), "no After Dark role card")
        pause()
        shot("night-role-cover")
        flipCard()
        XCTAssertTrue(app.buttons["night-seen"].waitForExistence(timeout: 4), "the After Dark role card did not turn over")
        shot("night-role")
        app.buttons["night-seen"].tap()
        XCTAssertTrue(firstChoice().waitForExistence(timeout: 10), "no night move")
        pause()
        shot("night-move")
        pickSomeone()
        if button("Got it").waitForExistence(timeout: 2) {
            shot("night-snoop")
            button("Got it").tap()
        }
        XCTAssertTrue(app.buttons["night-start-vote"].waitForExistence(timeout: 15), "the night never ended")
        pause()
        shot("night-morning")
        tapDeck("Start the vote", element: app.buttons["night-start-vote"])
        if firstChoice().waitForExistence(timeout: 4) {
            shot("night-vote")
            pickSomeone()
        }
        let verdict = app.buttons["night-next"]
        if !verdict.waitForExistence(timeout: 15) {
            XCTAssertTrue(button("Play again").exists, "the vote never ended")
        }
        pause()
        shot("night-verdict")
        leaveParty("Close the room")

        // Link Up on everyone's phone. The host is the Sun captain.
        openRoom("links")
        startRoom()
        XCTAssertTrue(app.buttons["links-start"].waitForExistence(timeout: 6), "no Link Up teams")
        shot("links-teams")
        app.buttons["links-start"].tap()
        let clueField = app.textFields["links-clue-field"]
        XCTAssertTrue(clueField.waitForExistence(timeout: 6), "the captain cannot give a clue")
        pause()
        shot("links-captain")
        reveal(clueField)
        clueField.tap()
        // Return on the keyboard sends the clue. The button is the fallback.
        clueField.typeText("Zigzag\n")
        pause(1)
        if app.buttons["links-send-clue"].exists {
            tapDeck("Send it", element: app.buttons["links-send-clue"])
        }
        pause(3)
        shot("links-board")
        leaveParty("Close the room")

        // Punchline on everyone's phone.
        openRoom("punch")
        startRoom()
        let punchField = app.descendants(matching: .any)["punch-field"]
        XCTAssertTrue(punchField.waitForExistence(timeout: 6), "no Punchline answer box")
        shot("punch-write")
        punchField.tap()
        punchField.typeText("A llama in sunglasses")
        tapDeck("Send it", element: app.buttons["punch-send"])
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'entry-' AND identifier != 'entry-0'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 8), "no Punchline answers to vote on")
        pause()
        shot("punch-vote")
        tapDeck("an answer", element: entry)
        tapDeck("Vote for this one", element: app.buttons["punch-vote"])
        XCTAssertTrue(app.buttons["punch-next"].waitForExistence(timeout: 8), "no Punchline results")
        pause()
        shot("punch-results")
        leaveParty("Close the room")

        // Who Said That on everyone's phone.
        openRoom("whosaid")
        startRoom()
        let whoField = app.descendants(matching: .any)["whosaid-field"]
        XCTAssertTrue(whoField.waitForExistence(timeout: 6), "no Who Said That answer box")
        shot("whosaid-write")
        whoField.tap()
        whoField.typeText("I can juggle oranges")
        tapDeck("Send it", element: app.buttons["whosaid-send"])
        if firstChoice().waitForExistence(timeout: 6) {
            shot("whosaid-guess")
            pickSomeone()
        }
        XCTAssertTrue(app.buttons["whosaid-next"].waitForExistence(timeout: 10), "no Who Said That reveal")
        pause()
        shot("whosaid-reveal")
        leaveParty("Close the room")

        // Sketchy on everyone's phone: five players, so write, draw, guess, draw, guess.
        openRoom("doodle")
        startRoom()
        XCTAssertTrue(app.buttons["doodle-send"].waitForExistence(timeout: 6), "no Sketchy secret word")
        pause()
        shot("doodle-write")
        tapDeck("Start my book", element: app.buttons["doodle-send"])
        // How many turns depends on how many pretend friends made it in before the start.
        let pad = app.descendants(matching: .any)["doodle-pad"]
        let guessField = app.descendants(matching: .any)["doodle-field"]
        var drawings = 0
        while drawings < 3 && pad.waitForExistence(timeout: 10) {
            pause()
            doodle(on: pad)
            if drawings == 0 {
                shot("doodle-draw")
            }
            tapDeck("Done drawing", element: app.buttons["doodle-send-drawing"])
            drawings += 1
            guard guessField.waitForExistence(timeout: 10) else { break }
            pause()
            if drawings == 1 {
                shot("doodle-guess")
            }
            guessField.tap()
            guessField.typeText("A house with a door")
            tapDeck("Send my guess", element: app.buttons["doodle-send"])
        }
        XCTAssertGreaterThanOrEqual(drawings, 1, "no Sketchy drawing pad")
        // The host's own book comes back first, and the host flips through it.
        let doodleNext = app.buttons["doodle-next"]
        XCTAssertTrue(doodleNext.waitForExistence(timeout: 10), "no Sketchy replay")
        pause()
        tapDeck("Next page", element: doodleNext)
        pause()
        tapDeck("Next page", element: doodleNext)
        pause()
        shot("doodle-reveal")
        // The last page opens the owner's picks: the best drawing, then the best guess.
        let pickTile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'doodle-pick-' AND isEnabled == true")).firstMatch
        var pages = 0
        while !pickTile.waitForExistence(timeout: 1) && doodleNext.exists && pages < 6 {
            tapDeck("Next page", element: doodleNext)
            pause()
            pages += 1
        }
        if pickTile.waitForExistence(timeout: 5) {
            pause()
            shot("doodle-pick")
            tapDeck("the best drawing", element: pickTile)
            pause()
            if pickTile.waitForExistence(timeout: 3) {
                tapDeck("the best guess", element: pickTile)
                pause()
            }
        }
        XCTAssertTrue(doodleNext.waitForExistence(timeout: 10), "no Sketchy picks and points")
        pause()
        shot("doodle-results")
        leaveParty("Close the room")

        // Vibe Check on everyone's phone.
        openRoom("vibe")
        startRoom()
        XCTAssertTrue(app.buttons["vibe-send"].waitForExistence(timeout: 6), "no Vibe Check question")
        pause()
        shot("vibe-answer")
        tapDeck("Lock it in", element: app.buttons["vibe-send"])
        XCTAssertTrue(app.buttons["vibe-next"].waitForExistence(timeout: 10), "no Vibe Check reveal")
        pause(1.2)
        shot("vibe-reveal")
        leaveParty("Close the room")

        // Buzz In on everyone's phone.
        openRoom("buzz")
        startRoom()
        let firstAnswer = app.buttons["buzz-answer-0"]
        XCTAssertTrue(firstAnswer.waitForExistence(timeout: 6), "no Buzz In question")
        pause()
        shot("buzz-question")
        tapDeck("an answer", element: firstAnswer)
        XCTAssertTrue(app.buttons["buzz-next"].waitForExistence(timeout: 20), "no Buzz In answer")
        pause(1.2)
        shot("buzz-reveal")
        leaveParty("Close the room")

        // Spot the Fib on everyone's phone.
        openRoom("fib")
        startRoom()
        let fibLines = ["I once met a famous chef", "I can't whistle", "I have been to Iceland"]
        XCTAssertTrue(app.descendants(matching: .any)["fib-field-0"].waitForExistence(timeout: 6), "no Spot the Fib writing")
        pause()
        shot("fib-write")
        for (index, line) in fibLines.enumerated() {
            let field = app.descendants(matching: .any)["fib-field-\(index)"]
            tap(field, "statement \(index + 1)")
            field.typeText(line)
        }
        tapDeck("Mark as the fib", element: app.buttons["fib-lie-1"])
        tapDeck("Send my three", element: app.buttons["fib-send"])
        let fibNext = app.buttons["fib-next"]
        let fibVote = app.buttons["fib-vote"]
        let fibFirst = app.buttons["fib-statement-0"]
        XCTAssertTrue(fibFirst.waitForExistence(timeout: 10), "no Spot the Fib vote")
        pause()
        if fibVote.exists {
            shot("fib-vote")
            tapDeck("a statement", element: fibFirst)
            tapDeck("That's the fib", element: fibVote)
        }
        XCTAssertTrue(fibNext.waitForExistence(timeout: 10), "no Spot the Fib reveal")
        pause(1.2)
        shot("fib-reveal")
        leaveParty("Close the room")

        // Fishbowl on everyone's phone. The host gives the first clues; the pretend friends play the rest.
        openRoom("fishbowl")
        startRoom()
        let bowlTeams = app.buttons["fishbowl-teams-go"]
        XCTAssertTrue(bowlTeams.waitForExistence(timeout: 6), "no Fishbowl teams")
        tapDeck("Fill the bowl", element: bowlTeams)
        let bowlAuto = app.buttons["fishbowl-autofill"]
        XCTAssertTrue(bowlAuto.waitForExistence(timeout: 6), "no Fishbowl slips to fill")
        tapDeck("Fill it for me", element: bowlAuto)
        pause()
        shot("fishbowl-fill")
        tapDeck("Into the bowl", element: app.buttons["fishbowl-send"])
        let bowlClock = app.buttons["fishbowl-go"]
        let bowlGot = app.buttons["fishbowl-got"]
        let bowlWinner = app.staticTexts["party-winner"]
        XCTAssertTrue(bowlClock.waitForExistence(timeout: 10), "the host is not the first clue giver")
        pause()
        shot("fishbowl-round")
        tapDeck("Start the clock", element: bowlClock)
        XCTAssertTrue(bowlGot.waitForExistence(timeout: 5), "no Fishbowl word")
        pause()
        shot("fishbowl-word")
        // Guess every word the host is handed, and start the clock whenever the host is up again.
        // The button is tapped by where it sits, not by name: the clock can take it away between
        // looking for it and tapping it, and a tap on a button that just left would fail the run.
        if !bowlGot.isHittable {
            reveal(bowlGot)
        }
        let gotSpot = bowlGot.exists ? bowlGot.frame : .zero
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let bowlDeadline = Date().addingTimeInterval(180)
        while !bowlWinner.exists && Date() < bowlDeadline {
            if bowlGot.exists {
                if gotSpot.width > 0 {
                    origin.withOffset(CGVector(dx: gotSpot.midX, dy: gotSpot.midY)).tap()
                }
                pause(0.3)
            } else if bowlClock.exists {
                tapDeck("Start the clock", element: bowlClock)
            } else {
                pause(0.5)
            }
        }
        XCTAssertTrue(bowlWinner.waitForExistence(timeout: 5), "Fishbowl never finished")
        pause(1.2)
        shot("fishbowl-final")
        leaveParty("Close the room")

        // Joining a friend's room.
        scrollHomeToTop()
        tap(app.buttons["home-join"], "Join a game")
        XCTAssertTrue(app.textFields["join-name"].waitForExistence(timeout: 5), "the join screen did not open")
        pause()
        shot("join")
        leaveParty("Leave the room")

        // The Time Bomb turns up at random in the strikes game. Say so if this run never met one.
        if !sawBomb {
            print("NOTE: no Time Bomb card came up in this walkthrough")
        }
    }
}
