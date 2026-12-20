import XCTest
@testable import Dare

/// Tests for Spoons: the deal, cards moving around the circle, the grab, the letters and the finale.
final class SpoonsTests: XCTestCase {
    private let names = ["Ann", "Bo", "Cy", "Di"]

    private func makeRules(_ players: [String], onePhone: Bool = false) throws -> SpoonsRules {
        try XCTUnwrap(SpoonsRules(players: players, content: ContentStore.shared, settings: PartySettings(onePhone: onePhone)))
    }

    private func act(_ rules: SpoonsRules, _ action: SpoonsRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private func decoded(_ room: PartyRoom, seat: Int) throws -> SpoonsRules.View {
        try XCTUnwrap(PartyCoder.decode(SpoonsRules.View.self, try XCTUnwrap(room.views[seat])))
    }

    /// Bots move one at a time, in seat order, until `stop` is true. Checked before every move,
    /// so it stops on the exact move that made it true. False if nobody could move.
    @discardableResult
    private func play(_ rules: SpoonsRules, limit: Int = 200_000, until stop: () -> Bool) -> Bool {
        var laps = 0
        while !stop() && laps < limit {
            var moved = false
            for seat in 0..<rules.players.count {
                if stop() { return true }
                if let action = SpoonsRules.bot(rules.view(for: seat)) {
                    act(rules, action, from: seat)
                    moved = true
                }
            }
            if !moved { return false }
            laps += 1
        }
        return stop()
    }

    func testSpoonsNeedsThreeToTwelvePlayers() throws {
        let content = ContentStore.shared
        XCTAssertNil(SpoonsRules(players: ["Ann", "Bo"], content: content, settings: PartySettings()))
        XCTAssertNil(SpoonsRules(players: (0...PartyGame.spoons.maxPlayers).map { "P\($0)" }, content: content, settings: PartySettings()))
        let big = try makeRules((0..<PartyGame.spoons.maxPlayers).map { "P\($0)" })
        XCTAssertEqual(big.spoons, PartyGame.spoons.maxPlayers - 1)
        XCTAssertEqual(big.totalCards, 52)
        XCTAssertEqual(big.pile.count, 52 - 4 * PartyGame.spoons.maxPlayers)
        XCTAssertEqual(big.game, .spoons)
    }

    func testDealAndPassingKeepAll52Cards() throws {
        let players = ["Ann", "Bo", "Cy", "Di", "Eve"]
        let rules = try makeRules(players)
        XCTAssertEqual(rules.phase, .play)
        XCTAssertEqual(rules.totalCards, 52)
        XCTAssertEqual(rules.spoons, 4, "one spoon fewer than players")
        XCTAssertTrue((0..<5).allSatisfy { rules.hands[$0].count == SpoonsRules.handSize })
        XCTAssertEqual(rules.pile.count, 52 - 20)
        XCTAssertEqual(Set(rules.hands.flatMap { $0 } + rules.pile).count, 52, "every card dealt once")

        // The dealer draws from the deck; nobody else has a card to pick up yet.
        let dealer = rules.dealer
        let next = (dealer + 1) % 5
        let first = rules.view(for: dealer)
        XCTAssertTrue(first.dealing)
        let top = try XCTUnwrap(first.incoming)
        XCTAssertNil(rules.view(for: next).incoming)
        XCTAssertEqual(rules.view(for: next).from, players[dealer])

        // A card the dealer doesn't hold goes nowhere.
        act(rules, .pass(rules.hands[next][0]), from: dealer)
        XCTAssertEqual(rules.pile.count, 32)
        // Nor can someone pass with nothing to pick up.
        act(rules, .pass(rules.hands[next][0]), from: next)
        XCTAssertEqual(rules.hands[next].count, 4)

        // Passing the new card straight on hands it to the next player.
        act(rules, .pass(top), from: dealer)
        XCTAssertEqual(rules.pile.count, 31)
        XCTAssertEqual(rules.queues[next], [top])
        XCTAssertEqual(rules.view(for: next).incoming, top)
        XCTAssertEqual(rules.totalCards, 52)

        // Keeping the new card and passing one from the hand swaps them.
        let kept = try XCTUnwrap(rules.view(for: dealer).incoming)
        let given = rules.hands[dealer][0]
        act(rules, .pass(given), from: dealer)
        XCTAssertTrue(rules.hands[dealer].contains(kept))
        XCTAssertFalse(rules.hands[dealer].contains(given))
        XCTAssertEqual(rules.queues[next].last, given)

        // Hundreds of passes later, through an emptied deck and a reshuffled discard pile, every card is still here.
        var passes = 0
        var reshuffled = false
        while rules.phase == .play && passes < 600 {
            for seat in 0..<5 where rules.phase == .play {
                guard let action = SpoonsRules.bot(rules.view(for: seat)) else { continue }
                if case .pass = action {
                    let before = rules.pile.count
                    act(rules, action, from: seat)
                    passes += 1
                    if rules.pile.count > before {
                        reshuffled = true
                    }
                } else {
                    act(rules, action, from: seat)
                }
                XCTAssertEqual(rules.totalCards, 52)
                XCTAssertTrue((0..<5).allSatisfy { rules.hands[$0].count == SpoonsRules.handSize })
            }
        }
        // A lucky deal can end the round after a few dozen passes, so only ask that cards moved at all.
        XCTAssertGreaterThan(passes, 0)
        if rules.phase == .play {
            XCTAssertTrue(reshuffled, "the discard pile becomes the deck again")
        }
        XCTAssertEqual(Set(rules.hands.flatMap { $0 } + rules.queues.flatMap { $0 } + rules.pile + rules.discard).count, 52)
    }

    func testFourOfAKindStartsTheGrabQuietly() throws {
        let rules = try makeRules(names)
        // Tapping a spoon without four of a kind, before any spoon is gone, does nothing.
        if let seat = (0..<4).first(where: { !SpoonsRules.isSet(rules.hands[$0]) }) {
            act(rules, .grab(round: rules.round, ms: 0), from: seat)
            XCTAssertEqual(rules.phase, .play)
            XCTAssertNil(rules.claimer)
        }
        XCTAssertTrue(play(rules) { rules.phase != .play })
        XCTAssertEqual(rules.phase, .grab)
        let claimer = try XCTUnwrap(rules.claimer)
        XCTAssertTrue(SpoonsRules.isSet(rules.hands[claimer]))
        XCTAssertEqual(rules.grabs[claimer], 0)
        XCTAssertTrue(rules.view(for: claimer).grabbed)

        // Every other screen just shows a spoon fewer. Nobody is told who took it.
        for seat in 0..<4 where seat != claimer {
            let view = rules.view(for: seat)
            XCTAssertEqual(view.spoonsLeft, 2)
            XCTAssertFalse(view.grabbed)
            XCTAssertNil(view.recap)
            XCTAssertTrue(rules.isWaiting(for: seat))
        }
        XCTAssertFalse(rules.isWaiting(for: claimer))
        let table = rules.view(for: PartySeat.table)
        XCTAssertEqual(table.spoonsLeft, 2)
        XCTAssertTrue(table.hand.isEmpty)
        XCTAssertNil(table.incoming)

        // Cards can still move during the grab, for whoever hasn't noticed.
        if let seat = (0..<4).first(where: { $0 != claimer && rules.view(for: $0).incoming != nil }),
           let card = rules.view(for: seat).incoming {
            act(rules, .pass(card), from: seat)
            XCTAssertEqual(rules.phase, .grab)
        }
        XCTAssertEqual(rules.totalCards, 52)
    }

    func testSlowestReactionGetsTheLetterWhateverOrderTheyArrive() throws {
        let rules = try makeRules(names)
        let firstDealer = rules.dealer
        XCTAssertTrue(play(rules) { rules.phase != .play })
        let claimer = try XCTUnwrap(rules.claimer)
        let others = (0..<4).filter { $0 != claimer }
        let slow = try XCTUnwrap(others.first { !SpoonsRules.isSet(rules.hands[$0]) })
        let rest = others.filter { $0 != slow }
        let round = rules.round

        // The slowest reaction arrives first, as if the fast phones had bad Wi-Fi.
        act(rules, .grab(round: round, ms: 2400), from: slow)
        XCTAssertEqual(rules.phase, .grab)
        XCTAssertEqual(rules.view(for: rest[0]).spoonsLeft, 1)
        // A second tap counts once, and a grab for an old round is ignored.
        act(rules, .grab(round: round, ms: 10), from: slow)
        XCTAssertEqual(rules.grabs[slow], 2400)
        act(rules, .grab(round: round - 1, ms: 100), from: rest[0])
        XCTAssertNil(rules.grabs[rest[0]])

        act(rules, .grab(round: round, ms: 450), from: rest[0])
        XCTAssertEqual(rules.phase, .grab)
        XCTAssertEqual(rules.view(for: rest[1]).spoonsLeft, 0)
        act(rules, .grab(round: round, ms: 380), from: rest[1])
        XCTAssertEqual(rules.phase, .result, "everyone grabbed")

        let recap = try XCTUnwrap(rules.recap)
        XCTAssertEqual(recap.losers, [slow])
        XCTAssertEqual(recap.letters, ["S"])
        XCTAssertEqual(rules.letters[slow], 1)
        XCTAssertTrue(others.filter { $0 != slow }.allSatisfy { rules.letters[$0] == 0 })
        XCTAssertEqual(rules.letters[claimer], 0)
        XCTAssertEqual(recap.grabs.first?.seat, claimer)
        XCTAssertEqual(recap.grabs.first?.claimed, true)
        XCTAssertEqual(recap.grabs.last?.seat, slow)
        XCTAssertEqual(recap.grabs.last?.ms, 2400)
        XCTAssertEqual(recap.grabs.last?.spoon, false)
        XCTAssertEqual(recap.grabs.count, 4)
        XCTAssertFalse(recap.photo)
        XCTAssertTrue(SpoonsRules.isSet(recap.set))
        XCTAssertEqual(rules.view(for: PartySeat.table).recap, recap, "the TV shows the Spoon Cam")
        XCTAssertTrue(rules.canFinish)

        // Only the host deals again.
        act(rules, .next(round), from: 2)
        XCTAssertEqual(rules.phase, .result)
        act(rules, .next(round), from: 0)
        XCTAssertEqual(rules.phase, .play)
        XCTAssertEqual(rules.round, 2)
        XCTAssertNotEqual(rules.dealer, firstDealer, "the deal moves round the table")
        XCTAssertEqual(rules.totalCards, 52)
        XCTAssertEqual(rules.spoons, 3)

        // Round two: nobody else grabs, so the host's clock (or Don't wait) ends it and they all get a letter.
        XCTAssertTrue(play(rules) { rules.phase != .play })
        let second = try XCTUnwrap(rules.claimer)
        act(rules, .skipWaiting, from: 1)
        XCTAssertEqual(rules.phase, .grab, "only the host can stop waiting")
        act(rules, .timeUp(rules.round), from: 0)
        XCTAssertEqual(rules.phase, .grab, "the clock hasn't run out yet")
        let before = rules.letters
        act(rules, .skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .result)
        let sleepy = try XCTUnwrap(rules.recap)
        XCTAssertEqual(Set(sleepy.losers), Set((0..<4).filter { $0 != second }))
        XCTAssertTrue(sleepy.grabs.filter { !$0.spoon }.allSatisfy { $0.ms == nil })
        for seat in sleepy.losers {
            XCTAssertEqual(rules.letters[seat], before[seat] + 1)
        }
    }

    func testPhotoFinishWhenTheLoserMissesByAHair() throws {
        let rules = try makeRules(["Ann", "Bo", "Cy"])
        XCTAssertTrue(play(rules) { rules.phase != .play })
        let claimer = try XCTUnwrap(rules.claimer)
        let others = (0..<3).filter { $0 != claimer }
        guard others.allSatisfy({ !SpoonsRules.isSet(rules.hands[$0]) }) else {
            throw XCTSkip("two sets dealt at once")
        }
        act(rules, .grab(round: rules.round, ms: 530), from: others[0])
        act(rules, .grab(round: rules.round, ms: 500), from: others[1])
        let recap = try XCTUnwrap(rules.recap)
        XCTAssertEqual(recap.losers, [others[0]])
        XCTAssertTrue(recap.photo)
    }

    func testBotsPlayAWholeGameToTheFinale() throws {
        let rules = try makeRules(["Ann", "Bo", "Cy"])
        XCTAssertTrue(play(rules) { rules.phase == .over }, "the bots never got stuck")
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.early)
        XCTAssertFalse(rules.losers.isEmpty)
        for loser in rules.losers {
            XCTAssertEqual(rules.letters[loser], SpoonsRules.word.count, "the loser spelled SPOONS")
        }
        XCTAssertFalse(rules.canFinish)

        let view = rules.view(for: 1)
        XCTAssertEqual(view.losers, rules.losers.map { rules.players[$0] })
        XCTAssertEqual(view.word.joined(), "SPOONS")
        let night = NightResult.spoons(view)
        XCTAssertEqual(night.game, "party.spoons")
        XCTAssertEqual(night.losers, view.losers)
        XCTAssertFalse(night.winners.isEmpty)
        XCTAssertTrue(Set(night.winners).isDisjoint(with: Set(night.losers)))

        // Play again: only the host, and everything starts fresh.
        act(rules, .again, from: 2)
        XCTAssertEqual(rules.phase, .over)
        act(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .play)
        XCTAssertEqual(rules.round, 1)
        XCTAssertTrue(rules.letters.allSatisfy { $0 == 0 })
        XCTAssertTrue(rules.losers.isEmpty)
        XCTAssertEqual(rules.totalCards, 52)
        XCTAssertEqual(rules.view(for: 0).games, 1)
    }

    func testBotsFinishAGameInARoom() throws {
        let room = PartyRoom(host: "Host", device: "host", game: .spoons, network: false)
        for name in ["Ava", "Ben", "Cleo"] {
            room.addBot(BotLink(name: name, delay: 0))
        }
        room.start()
        XCTAssertEqual(room.stage, .playing)
        var view = try decoded(room, seat: 0)
        XCTAssertEqual(view.spoons, 3)
        var moves = 0
        while view.phase != .over && moves < 100_000 {
            if let action = SpoonsRules.bot(view) {
                room.send(PartyCoder.encode(action), seat: 0)
            } else if view.phase == .grab {
                room.send(PartyCoder.encode(SpoonsRules.Action.skipWaiting), seat: 0)
            } else {
                XCTFail("the host had nothing to do in \(view.phase)")
                break
            }
            moves += 1
            view = try decoded(room, seat: 0)
        }
        XCTAssertEqual(view.phase, .over)
        XCTAssertFalse(view.losers.isEmpty)
        XCTAssertTrue(view.people.contains { $0.letters == SpoonsRules.word.count })
    }

    func testHostCanFinishEarly() throws {
        // Nothing played yet: nobody has a letter, so nobody loses.
        let clean = try makeRules(names)
        XCTAssertTrue(clean.canFinish)
        clean.finishNow()
        XCTAssertEqual(clean.phase, .over)
        XCTAssertTrue(clean.early)
        XCTAssertTrue(clean.losers.isEmpty)

        // One letter given, then the host stops the game in the middle of the next grab.
        let rules = try makeRules(names)
        XCTAssertTrue(play(rules) { rules.phase == .result })
        let loser = try XCTUnwrap(rules.recap?.losers.first)
        act(rules, .next(rules.round), from: 0)
        XCTAssertTrue(play(rules) { rules.phase == .grab })
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertTrue(rules.early)
        XCTAssertEqual(rules.losers, [loser], "the grab in progress is called off, so the most letters loses")
        XCTAssertEqual(rules.letters[loser], 1)
        XCTAssertFalse(rules.canFinish)
        let view = rules.view(for: PartySeat.table)
        XCTAssertTrue(view.early)
        XCTAssertEqual(view.losers, [names[loser]])

        // A late clock or grab changes nothing.
        act(rules, .timeUp(rules.round), from: 0)
        act(rules, .grab(round: rules.round, ms: 5), from: 1)
        XCTAssertEqual(rules.phase, .over)
    }

    func testSomeoneLeavingNeverStallsTheTable() throws {
        let rules = try makeRules(names)
        XCTAssertTrue(play(rules) { rules.phase == .grab })
        let claimer = try XCTUnwrap(rules.claimer)
        let others = (0..<4).filter { $0 != claimer }
        act(rules, .grab(round: rules.round, ms: 300), from: others[0])
        act(rules, .grab(round: rules.round, ms: 400), from: others[1])
        XCTAssertEqual(rules.phase, .grab)
        // The last one waited on drops out: the grab ends, and with a spoon each nobody gets a letter.
        rules.setAway(others[2], true)
        XCTAssertEqual(rules.phase, .result)
        XCTAssertEqual(rules.recap?.losers, [])
        XCTAssertTrue(rules.letters.allSatisfy { $0 == 0 })
        XCTAssertEqual(rules.totalCards, 52)

        // The next deal goes round the three still here.
        act(rules, .next(rules.round), from: 0)
        XCTAssertEqual(rules.spoons, 2)
        XCTAssertFalse(rules.inRound.contains(others[2]))
        XCTAssertTrue(rules.hands[others[2]].isEmpty)
        XCTAssertFalse(rules.view(for: others[2]).inPlay)
        XCTAssertTrue(play(rules) { rules.phase == .result })
        XCTAssertEqual(rules.totalCards, 52)
    }

    func testOnePhoneTracksLettersForARealDeck() throws {
        let room = try XCTUnwrap(PartyRoom(pass: .spoons, names: ["Ann", "Bo", "Cy"]))
        XCTAssertTrue(room.waiting.isEmpty, "nothing is secret, so the phone stays in the middle")
        var table = try decoded(room, seat: PartySeat.table)
        XCTAssertTrue(table.companion)
        XCTAssertEqual(table.phase, .play)
        XCTAssertEqual(table.spoons, 2)
        XCTAssertEqual(table.spoonsLeft, 2)
        XCTAssertTrue(table.hand.isEmpty)
        XCTAssertFalse(table.inPlay)
        let firstDealer = table.dealer
        XCTAssertNil(SpoonsRules.bot(try decoded(room, seat: 1)))

        // Digital moves and moves from a player's seat do nothing on one phone.
        room.send(PartyCoder.encode(SpoonsRules.Action.grab(round: 1, ms: 0)), seat: 1)
        room.send(PartyCoder.encode(SpoonsRules.Action.lost(2)), seat: 1)
        table = try decoded(room, seat: PartySeat.table)
        XCTAssertEqual(table.phase, .play)

        for number in 1...SpoonsRules.word.count {
            room.send(PartyCoder.encode(SpoonsRules.Action.lost(1)), seat: PartySeat.table)
            table = try decoded(room, seat: PartySeat.table)
            XCTAssertEqual(table.phase, .result)
            XCTAssertEqual(table.recap?.loserNames, ["Bo"])
            XCTAssertEqual(table.recap?.companion, true)
            XCTAssertEqual(table.recap?.letters, [SpoonsRules.word[number - 1]])
            XCTAssertEqual(table.people.first(where: { $0.seat == 1 })?.letters, number)
            XCTAssertTrue(room.waiting.isEmpty)
            room.send(PartyCoder.encode(SpoonsRules.Action.next(table.round)), seat: PartySeat.table)
            if number == 1 {
                let next = try decoded(room, seat: PartySeat.table)
                XCTAssertEqual(next.phase, .play)
                XCTAssertNotEqual(next.dealer, firstDealer, "the deal moves round the table")
            }
        }
        table = try decoded(room, seat: PartySeat.table)
        XCTAssertEqual(table.phase, .over)
        XCTAssertEqual(table.losers, ["Bo"])
        XCTAssertFalse(table.early)

        room.playAgain(PartyCoder.encode(SpoonsRules.Action.again))
        table = try decoded(room, seat: PartySeat.table)
        XCTAssertEqual(table.phase, .play)
        XCTAssertEqual(table.round, 1)
        XCTAssertTrue(table.people.allSatisfy { $0.letters == 0 })

        // Someone leaves the table: they can't be picked, and the game carries on.
        room.sitOut(2)
        table = try decoded(room, seat: PartySeat.table)
        room.send(PartyCoder.encode(SpoonsRules.Action.lost(2)), seat: PartySeat.table)
        XCTAssertEqual(try decoded(room, seat: PartySeat.table).phase, .play)
        XCTAssertTrue(room.canFinish)
        room.finishNow()
        table = try decoded(room, seat: PartySeat.table)
        XCTAssertEqual(table.phase, .over)
        XCTAssertTrue(table.losers.isEmpty)
    }
}
