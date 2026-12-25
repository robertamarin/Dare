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
                pause(1.2)
                dragPage(0.3, 0.8)
                dragPage(0.3, 0.8)
                if there("spoons-grab", 5) {
                    pause(0.6)
                    shot("spoons-round-two")
                }
            }
        } else {
            // No result in time: show the table and the letters instead.
            dragPage(0.75, 0.35)
            pause(0.6)
            shot("spoons-table")
        }
    }
