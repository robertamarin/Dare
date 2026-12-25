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
