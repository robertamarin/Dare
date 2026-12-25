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
