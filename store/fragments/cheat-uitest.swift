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
