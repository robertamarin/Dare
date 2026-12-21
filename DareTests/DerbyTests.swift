import XCTest
@testable import Dare

/// Tests for Horse Race (DerbyRules).
final class DerbyTests: XCTestCase {

    private func act(_ rules: DerbyRules, _ action: DerbyRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private func card(_ rank: Int, _ suit: PlayingCard.Suit) -> PlayingCard {
        PlayingCard(rank: rank, suit: suit)
    }

    /// The 48 racing cards: `track` for the seven rows, then `pile` in the order it is drawn,
    /// then everything else.
    private func deck(track: [PlayingCard], pile: [PlayingCard]) -> [PlayingCard] {
        let all = PlayingCard.fullDeck.filter { $0.rank != 1 }
        let used = Set(track + pile)
        return track + pile + all.filter { !used.contains($0) }
    }

    private func makeRules(_ names: [String] = ["Ann", "Bo", "Cy"], deck: [PlayingCard]? = nil) throws -> DerbyRules {
        try XCTUnwrap(DerbyRules(players: names, onePhone: false, deck: deck))
    }

    /// Everyone bets, then the host starts the race.
    private func start(_ rules: DerbyRules, bets: [DerbyRules.Bet]) {
        for (seat, bet) in bets.enumerated() {
            act(rules, .bet(suit: bet.suit, strikes: bet.strikes), from: seat)
        }
        act(rules, .go(race: rules.race), from: 0)
    }

    private func runToTheLine(_ rules: DerbyRules) {
        var guardrail = 0
        while rules.winner == nil && guardrail < 100 {
            act(rules, .flip(at: rules.flips), from: 0)
            guardrail += 1
        }
    }

    /// Track rows all Hearts; Spades drawn eight times in a row, so Spades wins on flip 8
    /// with the others still at the start. Last place is then Clubs (no moves, last in suit order).
    private var spadesRunaway: [PlayingCard] {
        deck(
            track: (2...8).map { card($0, .hearts) },
            pile: (2...9).map { card($0, .spades) }
        )
    }

    func testSeatsFromTwoUpToAFullRoom() {
        XCTAssertNil(DerbyRules(players: ["Solo"], content: .shared, settings: PartySettings()))
        XCTAssertNotNil(DerbyRules(players: ["Ann", "Bo"], content: .shared, settings: PartySettings()))
        let full = (1...PartyGame.roomSize).map { "P\($0)" }
        XCTAssertNotNil(DerbyRules(players: full, content: .shared, settings: PartySettings()))
        XCTAssertNil(DerbyRules(players: full + ["One more"], content: .shared, settings: PartySettings()))
        let rules = DerbyRules(players: ["Ann", "Bo"], content: .shared, settings: PartySettings())
        XCTAssertEqual(rules?.game, .derby)
    }

    func testBettingWaitsForEveryoneThenOpensTheGate() throws {
        let rules = try makeRules()
        XCTAssertEqual(rules.phase, .bet)
        XCTAssertEqual((0..<3).filter { rules.isWaiting(for: $0) }, [0, 1, 2])
        XCTAssertFalse(rules.stepTitle(for: 1).isEmpty)

        act(rules, .bet(suit: .hearts, strikes: 9), from: 0)
        XCTAssertEqual(rules.bets[0], DerbyRules.Bet(suit: .hearts, strikes: DerbyRules.maxBet), "a bet is capped")
        act(rules, .bet(suit: .clubs, strikes: 1), from: 0)
        XCTAssertEqual(rules.bets[0]?.suit, .hearts, "a bet is locked once made")
        act(rules, .bet(suit: .clubs, strikes: 0), from: 1)
        XCTAssertEqual(rules.bets[1]?.strikes, 1, "at least one strike")
        act(rules, .bet(suit: .spades, strikes: 2), from: PartySeat.table)
        XCTAssertNil(rules.bets[PartySeat.table])

        // Bets stay secret until everyone is in.
        let table = rules.view(for: PartySeat.table)
        XCTAssertTrue(table.horses.allSatisfy { $0.backers.isEmpty })
        XCTAssertEqual(table.waitingFor, ["Cy"])
        XCTAssertEqual(rules.view(for: 0).myBet?.suit, .hearts)
        XCTAssertNil(rules.view(for: 2).myBet)

        act(rules, .go(race: 1), from: 0)
        XCTAssertEqual(rules.phase, .bet, "the race can't start mid betting")

        act(rules, .bet(suit: .hearts, strikes: 2), from: 2)
        XCTAssertEqual(rules.phase, .gate)
        let gate = rules.view(for: 1)
        XCTAssertEqual(gate.horses.first { $0.suit == .hearts }?.backers.map(\.name), ["Ann", "Cy"])
        XCTAssertTrue(gate.waitingFor.isEmpty)

        act(rules, .go(race: 1), from: 1)
        XCTAssertEqual(rules.phase, .gate, "only the host starts the race")
        act(rules, .go(race: 1), from: 0)
        XCTAssertEqual(rules.phase, .race)
        XCTAssertEqual(rules.call?.kind, .off)
    }

    func testAPlayerWhoLeftIsNotWaitedFor() throws {
        let rules = try makeRules()
        act(rules, .bet(suit: .hearts, strikes: 1), from: 0)
        act(rules, .bet(suit: .spades, strikes: 1), from: 1)
        rules.setAway(2, true)
        XCTAssertEqual(rules.phase, .gate)
        XCTAssertFalse(rules.isWaiting(for: 2))
    }

    func testTheHostCanStopWaitingForBets() throws {
        let rules = try makeRules()
        act(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .bet, "nothing to race for without a bet")
        act(rules, .bet(suit: .hearts, strikes: 1), from: 1)
        act(rules, .skipWaiting(step: rules.step), from: 1)
        XCTAssertEqual(rules.phase, .bet, "only the host skips")
        act(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .gate)
    }

    func testATrackCardSendsAHorseBack() throws {
        let track = [card(2, .hearts), card(2, .spades), card(2, .diamonds), card(2, .clubs), card(4, .hearts), card(4, .spades), card(4, .diamonds)]
        let pile = [card(3, .spades), card(3, .hearts), card(3, .diamonds), card(3, .clubs)]
        let rules = try makeRules(deck: deck(track: track, pile: pile))
        start(rules, bets: [DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .spades, strikes: 1), DerbyRules.Bet(suit: .clubs, strikes: 1)])

        act(rules, .flip(at: 0), from: 1)
        XCTAssertEqual(rules.flips, 0, "only the host flips")
        act(rules, .flip(at: 0), from: 0)
        act(rules, .flip(at: 0), from: 0)
        XCTAssertEqual(rules.flips, 1, "a repeated flip is ignored")
        XCTAssertEqual(rules.position(.spades), 1)
        XCTAssertEqual(rules.call?.kind, .lead)
        XCTAssertEqual(rules.call?.suit, .spades)

        for _ in 0..<3 {
            act(rules, .flip(at: rules.flips), from: 0)
        }
        // Every horse passed row 1, so its card (2 of Hearts) turned and sent Hearts back.
        XCTAssertEqual(rules.turned, 1)
        XCTAssertEqual(rules.position(.hearts), 0)
        XCTAssertEqual(rules.position(.spades), 1)
        XCTAssertEqual(rules.position(.diamonds), 1)
        XCTAssertEqual(rules.position(.clubs), 1)
        XCTAssertEqual(rules.call?.kind, .setback)
        XCTAssertEqual(rules.call?.suit, .hearts)
        let view = rules.view(for: PartySeat.table)
        XCTAssertEqual(view.rows.first?.card, card(2, .hearts))
        XCTAssertNil(view.rows[1].card)
        XCTAssertEqual(view.lastSetback, card(2, .hearts))
        XCTAssertEqual(view.horses.first { $0.suit == .hearts }?.knocks, 1)
    }

    func testEveryRaceEndsWithExactlyOneWinner() throws {
        for _ in 0..<200 {
            let rules = try makeRules(["Ann", "Bo"])
            start(rules, bets: [DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .clubs, strikes: 1)])
            runToTheLine(rules)
            let winner = try XCTUnwrap(rules.winner)
            XCTAssertEqual(rules.position(winner), DerbyRules.finishLine)
            let others = PlayingCard.Suit.allCases.filter { $0 != winner }
            XCTAssertTrue(others.allSatisfy { rules.position($0) < DerbyRules.finishLine })
            XCTAssertEqual(rules.standings.first, winner)
            XCTAssertLessThanOrEqual(rules.flips, 41)
            let kind = try XCTUnwrap(rules.call?.kind)
            XCTAssertTrue(kind == DerbyRules.CallKind.finish || kind == DerbyRules.CallKind.photo)
            // Nothing moves once a horse has crossed the line.
            let flips = rules.flips
            act(rules, .flip(at: flips), from: 0)
            XCTAssertEqual(rules.flips, flips)
        }
    }

    func testBackersOfTheWinnerGiveAndBackersOfTheLastHorseTake() throws {
        let rules = try makeRules(deck: spadesRunaway)
        start(rules, bets: [
            DerbyRules.Bet(suit: .spades, strikes: 2),
            DerbyRules.Bet(suit: .clubs, strikes: 3),
            DerbyRules.Bet(suit: .hearts, strikes: 1),
        ])
        runToTheLine(rules)
        XCTAssertEqual(rules.winner, .spades)
        XCTAssertEqual(rules.flips, 8)
        XCTAssertEqual(rules.standings.last, .clubs)
        XCTAssertEqual(rules.view(for: 0).last, .clubs)

        act(rules, .settle(race: 1), from: 1)
        XCTAssertEqual(rules.phase, .race, "only the host settles")
        act(rules, .settle(race: 1), from: 0)
        XCTAssertEqual(rules.phase, .payout)
        XCTAssertTrue(rules.isWaiting(for: 0))
        XCTAssertFalse(rules.isWaiting(for: 1))
        XCTAssertEqual(rules.view(for: 0).myLeft, 2)
        XCTAssertEqual(rules.view(for: 0).targets.map(\.seat), [1, 2])
        XCTAssertFalse(rules.stepTitle(for: 0).isEmpty)

        act(rules, .give(to: 2), from: 1)
        XCTAssertEqual(rules.left[1], nil, "only backers of the winner hand out strikes")
        act(rules, .give(to: 0), from: 0)
        XCTAssertEqual(rules.left[0], 2, "nobody gives a strike to themselves")
        act(rules, .give(to: 1), from: 0)
        XCTAssertEqual(rules.phase, .payout)
        act(rules, .give(to: 2), from: 0)
        XCTAssertEqual(rules.phase, .over)
        act(rules, .give(to: 2), from: 0)

        let view = rules.view(for: 1)
        let bo = try XCTUnwrap(view.tally.first { $0.seat == 1 })
        XCTAssertEqual(bo.took, 4, "three for backing the last horse and one from Ann")
        XCTAssertEqual(bo.lost, 3)
        XCTAssertEqual(bo.from, ["Ann"])
        let cy = try XCTUnwrap(view.tally.first { $0.seat == 2 })
        XCTAssertEqual(cy.took, 1)
        let ann = try XCTUnwrap(view.tally.first { $0.seat == 0 })
        XCTAssertEqual(ann.took, 0)
        XCTAssertEqual(ann.gave, 2)
        XCTAssertEqual(view.tally.first?.name, "Bo", "most strikes first")

        let night = NightResult.derby(view)
        XCTAssertEqual(night.winners, ["Ann"])
        XCTAssertEqual(night.losers, ["Bo"])
        XCTAssertEqual(night.players, ["Ann", "Bo", "Cy"])
    }

    func testNobodyBackingTheWinnerGoesStraightToTheResults() throws {
        let rules = try makeRules(deck: spadesRunaway)
        start(rules, bets: [DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .diamonds, strikes: 2), DerbyRules.Bet(suit: .clubs, strikes: 2)])
        runToTheLine(rules)
        act(rules, .settle(race: 1), from: 0)
        XCTAssertEqual(rules.phase, .over)
        let view = rules.view(for: 0)
        XCTAssertEqual(view.tally.first?.name, "Cy")
        XCTAssertEqual(view.tally.first?.took, 2)
    }

    func testCheersCountForTheBackersHorse() throws {
        let rules = try makeRules()
        act(rules, .cheer, from: 0)
        start(rules, bets: [DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .clubs, strikes: 1)])
        act(rules, .cheer, from: 0)
        act(rules, .cheer, from: 1)
        act(rules, .cheer, from: 2)
        act(rules, .cheer, from: PartySeat.table)
        let view = rules.view(for: PartySeat.table)
        XCTAssertEqual(view.horses.first { $0.suit == .hearts }?.cheers, 2)
        XCTAssertEqual(view.horses.first { $0.suit == .clubs }?.cheers, 1)
        XCTAssertEqual(view.horses.first { $0.suit == .spades }?.cheers, 0)
    }

    func testFinishingEarlyCrownsTheHorseInFront() throws {
        let rules = try makeRules(deck: spadesRunaway)
        XCTAssertFalse(rules.canFinish, "nothing to finish while betting")
        start(rules, bets: [DerbyRules.Bet(suit: .spades, strikes: 3), DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .clubs, strikes: 2)])
        XCTAssertFalse(rules.canFinish, "not before the first card: no horse is in front yet")
        for _ in 0..<3 {
            act(rules, .flip(at: rules.flips), from: 0)
        }
        XCTAssertTrue(rules.canFinish)
        XCTAssertNil(rules.winner)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .spades)
        XCTAssertFalse(rules.canFinish)
        let view = rules.view(for: 0)
        XCTAssertEqual(view.tally.map(\.gave).reduce(0, +), 3, "Ann's strikes went out at random")
        XCTAssertEqual(view.tally.first { $0.seat == 0 }?.took, 0)
        XCTAssertEqual(view.tally.first { $0.seat == 2 }?.lost, 2, "Clubs came last")
    }

    func testFinishingEarlyDuringThePayoutHandsOutTheRest() throws {
        let rules = try makeRules(deck: spadesRunaway)
        start(rules, bets: [DerbyRules.Bet(suit: .spades, strikes: 3), DerbyRules.Bet(suit: .spades, strikes: 1), DerbyRules.Bet(suit: .clubs, strikes: 2)])
        runToTheLine(rules)
        act(rules, .settle(race: 1), from: 0)
        act(rules, .give(to: 2), from: 0)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.view(for: 0).tally.map(\.gave).reduce(0, +), 4)
    }

    func testABackerWhoLeavesDuringThePayoutHandsOutAtRandom() throws {
        let rules = try makeRules(deck: spadesRunaway)
        start(rules, bets: [DerbyRules.Bet(suit: .spades, strikes: 2), DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .clubs, strikes: 1)])
        runToTheLine(rules)
        act(rules, .settle(race: 1), from: 0)
        XCTAssertEqual(rules.phase, .payout)
        rules.setAway(0, true)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.view(for: 1).tally.first { $0.seat == 0 }?.gave, 2)
    }

    func testPlayAgainStartsANewRace() throws {
        let rules = try makeRules(deck: spadesRunaway)
        start(rules, bets: [DerbyRules.Bet(suit: .hearts, strikes: 1), DerbyRules.Bet(suit: .diamonds, strikes: 1), DerbyRules.Bet(suit: .clubs, strikes: 1)])
        act(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .race, "play again only once it is over")
        act(rules, .flip(at: rules.flips), from: 0)
        rules.finishNow()
        act(rules, .again, from: 1)
        XCTAssertEqual(rules.phase, .over, "only the host plays again")
        act(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .bet)
        XCTAssertEqual(rules.race, 2)
        XCTAssertEqual(rules.flips, 0)
        XCTAssertNil(rules.winner)
        XCTAssertTrue(rules.bets.isEmpty)
        XCTAssertTrue(PlayingCard.Suit.allCases.allSatisfy { rules.position($0) == 0 })
    }

    func testFullGameWithBotsInARoom() throws {
        let room = PartyRoom(host: "Host", device: "host", game: .derby, network: false)
        for name in ["Ava", "Ben", "Cleo", "Dev"] {
            room.addBot(BotLink(name: name, delay: 0))
        }
        room.start()
        XCTAssertEqual(room.stage, .playing)
        var moves = 0
        var view = try XCTUnwrap(PartyCoder.decode(DerbyRules.View.self, try XCTUnwrap(room.views[0])))
        while view.phase != .over && moves < 500 {
            if let action = DerbyRules.bot(view) {
                room.send(PartyCoder.encode(action), seat: 0)
            } else {
                room.send(PartyCoder.encode(DerbyRules.Action.skipWaiting(step: view.step)), seat: 0)
            }
            moves += 1
            view = try XCTUnwrap(PartyCoder.decode(DerbyRules.View.self, try XCTUnwrap(room.views[0])))
        }
        XCTAssertEqual(view.phase, .over)
        XCTAssertNotNil(view.winner)
        XCTAssertEqual(view.tally.count, 5)
        XCTAssertEqual(view.standings.count, 4)
        // Everyone backed a horse, and the backers of the winner handed out every strike they bet.
        let winner = try XCTUnwrap(view.winner)
        let bet = view.horses.first { $0.suit == winner }?.backers.map(\.strikes).reduce(0, +) ?? 0
        XCTAssertEqual(view.tally.map(\.gave).reduce(0, +), bet)
        XCTAssertEqual(view.horses.flatMap(\.backers).count, 5)

        room.playAgain(PartyCoder.encode(DerbyRules.Action.again))
        let again = try XCTUnwrap(PartyCoder.decode(DerbyRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(again.phase, .bet)
        XCTAssertEqual(again.race, 2)
    }

    func testOnePhonePassesTheBettingAroundThenRaces() throws {
        let room = try XCTUnwrap(PartyRoom(pass: .derby, names: ["Ann", "Bo", "Cy"]))
        XCTAssertEqual(room.waiting, [0, 1, 2])
        XCTAssertFalse(room.stepTitle(for: 0).isEmpty)
        var moves = 0
        var table = try XCTUnwrap(PartyCoder.decode(DerbyRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
        while table.phase != .over && moves < 500 {
            if let seat = room.waiting.first {
                let mine = try XCTUnwrap(PartyCoder.decode(DerbyRules.View.self, try XCTUnwrap(room.views[seat])))
                let action = try XCTUnwrap(DerbyRules.bot(mine))
                room.send(PartyCoder.encode(action), seat: seat)
            } else {
                let action = try XCTUnwrap(DerbyRules.bot(table))
                room.send(PartyCoder.encode(action), seat: PartySeat.table)
            }
            moves += 1
            table = try XCTUnwrap(PartyCoder.decode(DerbyRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
            // Nobody holds the phone during the race.
            if table.phase == .race || table.phase == .gate {
                XCTAssertTrue(room.waiting.isEmpty)
            }
        }
        XCTAssertEqual(table.phase, .over)
        XCTAssertNotNil(table.winner)
        XCTAssertFalse(room.canFinish)
    }
}
