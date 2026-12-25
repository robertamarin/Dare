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
                if cheered < 3 {
                    let cheer: XCUIElement = el("derby-cheer")
                    if cheer.exists && cheer.isHittable {
                        cheer.tap()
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
