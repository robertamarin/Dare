import XCTest
import UIKit
@testable import Dare

/// Ride the Bus: the four guesses, the ladder resetting on a miss, handing out strikes,
/// the bus ride always ending, bots playing a whole game, finishing early and one phone.
final class BusTests: XCTestCase {

    private func card(_ rank: Int, _ suit: PlayingCard.Suit) -> PlayingCard {
        PlayingCard(rank: rank, suit: suit)
    }

    private func rules(_ names: [String] = ["Ann", "Bo", "Cy"], onePhone: Bool = false) throws -> BusRules {
        try XCTUnwrap(BusRules(players: names, content: ContentStore.shared, settings: PartySettings(onePhone: onePhone)))
    }

    private func send(_ rules: BusRules, _ action: BusRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private func guess(_ rules: BusRules, _ guess: BusRules.Guess, from seat: Int) {
        send(rules, .guess(guess, step: rules.step), from: seat)
    }

    private func hostView(_ room: PartyRoom) throws -> BusRules.View {
        try XCTUnwrap(PartyCoder.decode(BusRules.View.self, try XCTUnwrap(room.views[0])))
    }

    private func tableView(_ room: PartyRoom) throws -> BusRules.View {
        try XCTUnwrap(PartyCoder.decode(BusRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
    }

    // MARK: Setup

    func testNeedsTwoToTwelvePlayers() {
        XCTAssertNil(BusRules(players: ["Solo"], content: ContentStore.shared, settings: PartySettings()))
        XCTAssertNotNil(BusRules(players: ["Ann", "Bo"], content: ContentStore.shared, settings: PartySettings()))
        XCTAssertNil(BusRules(players: (0..<13).map { "P\($0)" }, content: ContentStore.shared, settings: PartySettings()))
        XCTAssertEqual(PartyGame.bus.makeRules(players: ["Ann", "Bo"], content: ContentStore.shared)?.game, .bus)
        XCTAssertEqual(BusRules.rounds(for: 2), 3)
        XCTAssertEqual(BusRules.rounds(for: 5), 2)
        XCTAssertEqual(BusRules.rounds(for: 9), 1)
    }

    func testTheBusArtShips() {
        let names = [
            "Icon-game-bus", "Icon-bus-bus", "Icon-bus-stop", "Icon-bus-ticket", "Icon-bus-endline", "Icon-bus-escape",
            "Icon-bus-rung-color", "Icon-bus-rung-highlow", "Icon-bus-rung-inout", "Icon-bus-rung-suit",
        ]
        for name in names {
            XCTAssertNotNil(UIImage(named: name), name)
        }
    }

    // MARK: Judging

    func testRedOrBlack() {
        XCTAssertTrue(BusRules.judge(.red, card: card(5, .hearts), ladder: []))
        XCTAssertTrue(BusRules.judge(.red, card: card(12, .diamonds), ladder: []))
        XCTAssertFalse(BusRules.judge(.black, card: card(5, .hearts), ladder: []))
        XCTAssertTrue(BusRules.judge(.black, card: card(1, .spades), ladder: []))
        XCTAssertTrue(BusRules.judge(.black, card: card(9, .clubs), ladder: []))
    }

    func testHigherOrLowerWithAcesHighAndTiesMissing() {
        let ladder = [card(7, .spades)]
        XCTAssertTrue(BusRules.judge(.higher, card: card(9, .hearts), ladder: ladder))
        XCTAssertFalse(BusRules.judge(.lower, card: card(9, .hearts), ladder: ladder))
        XCTAssertTrue(BusRules.judge(.lower, card: card(2, .clubs), ladder: ladder))
        // The same rank misses whichever way you called it.
        XCTAssertFalse(BusRules.judge(.higher, card: card(7, .diamonds), ladder: ladder))
        XCTAssertFalse(BusRules.judge(.lower, card: card(7, .diamonds), ladder: ladder))
        XCTAssertTrue(BusRules.isTie(.higher, card: card(7, .diamonds), ladder: ladder))
        XCTAssertFalse(BusRules.isTie(.higher, card: card(8, .diamonds), ladder: ladder))
        // Aces are high.
        XCTAssertTrue(BusRules.judge(.higher, card: card(1, .hearts), ladder: [card(13, .clubs)]))
        XCTAssertTrue(BusRules.judge(.lower, card: card(13, .hearts), ladder: [card(1, .clubs)]))
    }

    func testInsideOrOutsideWithTheEdgesMissing() {
        let ladder = [card(10, .spades), card(4, .hearts)]
        XCTAssertTrue(BusRules.judge(.inside, card: card(7, .clubs), ladder: ladder))
        XCTAssertFalse(BusRules.judge(.outside, card: card(7, .clubs), ladder: ladder))
        XCTAssertTrue(BusRules.judge(.outside, card: card(2, .clubs), ladder: ladder))
        XCTAssertTrue(BusRules.judge(.outside, card: card(1, .clubs), ladder: ladder), "an ace is high, so outside")
        XCTAssertTrue(BusRules.judge(.outside, card: card(12, .clubs), ladder: ladder))
        // A card on either end misses both calls.
        for edge in [card(4, .clubs), card(10, .diamonds)] {
            XCTAssertFalse(BusRules.judge(.inside, card: edge, ladder: ladder))
            XCTAssertFalse(BusRules.judge(.outside, card: edge, ladder: ladder))
            XCTAssertTrue(BusRules.isTie(.inside, card: edge, ladder: ladder))
        }
        // Two of the same rank leave no inside at all.
        let pair = [card(8, .spades), card(8, .hearts)]
        XCTAssertFalse(BusRules.judge(.inside, card: card(9, .clubs), ladder: pair))
        XCTAssertTrue(BusRules.judge(.outside, card: card(9, .clubs), ladder: pair))
        XCTAssertEqual(BusRules.smartGuess(pair), .outside)
    }

    func testSuit() {
        let ladder = [card(2, .spades), card(3, .hearts), card(5, .clubs)]
        XCTAssertTrue(BusRules.judge(.hearts, card: card(9, .hearts), ladder: ladder))
        XCTAssertFalse(BusRules.judge(.diamonds, card: card(9, .hearts), ladder: ladder))
        XCTAssertTrue(BusRules.judge(.spades, card: card(1, .spades), ladder: ladder))
        XCTAssertTrue(BusRules.judge(.clubs, card: card(13, .clubs), ladder: ladder))
        XCTAssertEqual(BusRules.Guess.suits.count, 4)
    }

    func testAGuessForTheWrongRungIsIgnored() throws {
        let game = try rules()
        game.deck = [card(5, .hearts)]
        let before = game.step
        guess(game, .higher, from: 0)
        XCTAssertEqual(game.step, before)
        XCTAssertTrue(game.ladder.isEmpty)
        // Someone else can't guess for the climber.
        guess(game, .red, from: 1)
        XCTAssertTrue(game.ladder.isEmpty)
        guess(game, .red, from: 0)
        XCTAssertEqual(game.ladder, [card(5, .hearts)])
    }

    // MARK: The ladder

    func testAMissCostsTheRungAndResetsTheLadder() throws {
        let game = try rules()
        game.deck = [card(5, .hearts), card(3, .clubs)]
        guess(game, .red, from: 0)
        XCTAssertEqual(game.pot, 1)
        XCTAssertEqual(game.ladder.count, 1)
        guess(game, .higher, from: 0)
        XCTAssertEqual(game.phase, .result)
        XCTAssertEqual(game.outcome, .missed)
        XCTAssertEqual(game.strikes[0], BusRules.worth(1))
        XCTAssertEqual(game.pot, 0, "a miss loses the pot")
        XCTAssertEqual(game.view(for: 0).missed, card(3, .clubs))
        XCTAssertFalse(game.view(for: 0).lastTie)
        send(game, .next(step: game.step), from: 0)
        XCTAssertEqual(game.phase, .climb)
        XCTAssertEqual(game.climberSeat, 1)
        XCTAssertTrue(game.ladder.isEmpty)
        XCTAssertNil(game.missed)
        XCTAssertEqual(game.pot, 0)
    }

    func testATieIsAMiss() throws {
        let game = try rules()
        game.deck = [card(7, .spades), card(7, .hearts)]
        guess(game, .black, from: 0)
        guess(game, .lower, from: 0)
        XCTAssertEqual(game.outcome, .missed)
        XCTAssertTrue(game.view(for: 1).lastTie)
    }

    func testGettingOffHandsOutThePot() throws {
        let game = try rules()
        game.deck = [card(13, .hearts), card(4, .clubs)]
        guess(game, .red, from: 0)
        guess(game, .lower, from: 0)
        XCTAssertEqual(game.pot, 3)
        send(game, .cashOut(step: game.step), from: 0)
        XCTAssertEqual(game.phase, .give)
        XCTAssertEqual(game.view(for: 0).targets.map(\.seat), [1, 2])
        // The counts must add up to the pot, and never land on the climber.
        send(game, .give([0, 1, 1], step: game.step), from: 0)
        XCTAssertEqual(game.phase, .give)
        send(game, .give([1, 1, 1], step: game.step), from: 0)
        XCTAssertEqual(game.phase, .give)
        send(game, .give([0, 2, 1], step: game.step), from: 0)
        XCTAssertEqual(game.phase, .result)
        XCTAssertEqual(game.strikes, [0, 2, 1])
        XCTAssertEqual(game.view(for: 2).gifts.map(\.count), [2, 1])
    }

    func testClearingTheLadderWithTwoPlayersHandsTheOtherAllTen() throws {
        let game = try rules(["Ann", "Bo"])
        game.deck = [card(2, .hearts), card(9, .spades), card(5, .clubs), card(6, .diamonds)]
        guess(game, .red, from: 0)
        guess(game, .higher, from: 0)
        guess(game, .inside, from: 0)
        XCTAssertEqual(game.view(for: 0).pot, 6)
        guess(game, .diamonds, from: 0)
        XCTAssertEqual(game.outcome, .cleared)
        XCTAssertEqual(game.phase, .result, "only one other player, so no picking")
        XCTAssertEqual(game.strikes, [0, 10])
        XCTAssertEqual(game.clears[0], 1)
    }

    // MARK: The bus

    private func toTheBus(_ game: BusRules) {
        game.finishNow()
        XCTAssertEqual(game.phase, .busStop)
        send(game, .board(step: game.step), from: 0)
        XCTAssertEqual(game.phase, .bus)
    }

    func testTheRiderHasTheMostStrikes() throws {
        let game = try rules()
        game.deck = [card(3, .clubs)]
        guess(game, .red, from: 0)
        XCTAssertEqual(game.strikes, [1, 0, 0])
        game.finishNow()
        XCTAssertEqual(game.rider, 0)
        XCTAssertFalse(game.tie)
        XCTAssertEqual(game.view(for: 1).rider, "Ann")
        // Only the host sends the bus off.
        send(game, .board(step: game.step), from: 1)
        XCTAssertEqual(game.phase, .busStop)
    }

    func testATieIsBrokenAmongTheWorst() throws {
        let game = try rules()
        game.finishNow()
        XCTAssertTrue(game.tie)
        XCTAssertNotNil(game.rider)
    }

    func testEveryMissIsAStopAndTheRideEnds() throws {
        let game = try rules()
        toTheBus(game)
        let rider = try XCTUnwrap(game.rider)
        XCTAssertTrue(game.isWaiting(for: rider))
        game.deck = Array(repeating: card(9, .spades), count: 20)
        for stop in 1...BusRules.busStops {
            guess(game, .red, from: rider)
            XCTAssertEqual(game.stopsUsed, stop)
            XCTAssertTrue(game.ladder.isEmpty, "a miss starts the ride over")
        }
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.escaped, false)
        XCTAssertTrue(game.view(for: 0).rode)
        let night = NightResult.bus(game.view(for: 0))
        XCTAssertEqual(night.losers, [game.players[rider]])
    }

    func testFourRightInARowGetsYouOff() throws {
        let game = try rules()
        toTheBus(game)
        let rider = try XCTUnwrap(game.rider)
        // One miss first, then a clean run.
        game.deck = [card(9, .spades), card(5, .hearts), card(11, .clubs), card(8, .hearts), card(2, .diamonds)]
        guess(game, .red, from: rider)
        XCTAssertEqual(game.stopsUsed, 1)
        guess(game, .red, from: rider)
        XCTAssertEqual(game.wreck, [], "the wreck goes once a new try is under way")
        guess(game, .higher, from: rider)
        guess(game, .inside, from: rider)
        XCTAssertEqual(game.phase, .bus)
        guess(game, .diamonds, from: rider)
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.escaped, true)
        XCTAssertTrue(NightResult.bus(game.view(for: 0)).losers.isEmpty)
    }

    func testTheRideAlwaysEndsWhateverTheCards() throws {
        for _ in 0..<60 {
            let game = try rules(["Ann", "Bo"])
            toTheBus(game)
            let rider = try XCTUnwrap(game.rider)
            var guesses = 0
            while game.phase == .bus && guesses < 100 {
                let view = game.view(for: rider)
                let action = try XCTUnwrap(BusRules.bot(view))
                send(game, action, from: rider)
                guesses += 1
            }
            XCTAssertEqual(game.phase, .over)
            XCTAssertLessThanOrEqual(guesses, BusRules.busStops * BusRules.rungCount + BusRules.rungCount)
            XCTAssertNotNil(game.escaped)
        }
    }

    func testTheRiderLeavingStopsTheRideOnOnePhone() throws {
        let game = try rules(onePhone: true)
        toTheBus(game)
        let rider = try XCTUnwrap(game.rider)
        game.setAway(rider, true)
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.escaped, false)
        XCTAssertTrue(game.stopped, "the ending says the ride was stopped, not that they ran out of stops")
    }

    func testADroppedRiderKeepsTheRideUntilTheHostMovesOn() throws {
        let game = try rules()
        toTheBus(game)
        let rider = try XCTUnwrap(game.rider)
        game.setAway(rider, true)
        XCTAssertEqual(game.phase, .bus, "a phone that drops for a moment does not lose the ride")
        game.setAway(rider, false)
        XCTAssertTrue(game.isWaiting(for: rider))
        game.setAway(rider, true)
        send(game, .skip(step: game.step), from: 0)
        XCTAssertEqual(game.phase, .over)
        XCTAssertTrue(game.stopped)
    }

    // MARK: Whole games

    func testBotsPlayAFullGame() throws {
        let room = PartyRoom(host: "Host", device: "host", game: .bus, network: false)
        for name in ["Ava", "Ben", "Cleo"] {
            room.addBot(BotLink(name: name, delay: 0))
        }
        room.start()
        XCTAssertEqual(room.stage, .playing)
        var view = try hostView(room)
        XCTAssertEqual(view.turns, 2 * 4)
        var moves = 0
        while view.phase != .over && moves < 500 {
            let action: BusRules.Action
            if let move = BusRules.bot(view) {
                action = move
            } else if view.phase == .busStop {
                action = .board(step: view.step)
            } else if view.phase == .result {
                action = .next(step: view.step)
            } else {
                action = .skip(step: view.step)
            }
            room.send(PartyCoder.encode(action), seat: 0)
            moves += 1
            view = try hostView(room)
        }
        XCTAssertEqual(view.phase, .over)
        XCTAssertNotNil(view.escaped)
        XCTAssertTrue(view.rode)
        XCTAssertFalse(view.rider.isEmpty)
        XCTAssertGreaterThan(view.board.map(\.strikes).reduce(0, +), 0)
        // Play again starts a fresh game.
        room.playAgain(PartyCoder.encode(BusRules.Action.again))
        let again = try hostView(room)
        XCTAssertEqual(again.turn, 1)
        XCTAssertTrue(again.board.allSatisfy { $0.strikes == 0 })
    }

    func testTheHostCanFinishEarly() throws {
        let game = try rules()
        XCTAssertTrue(game.canFinish)
        game.deck = [card(5, .hearts)]
        guess(game, .red, from: 0)
        game.finishNow()
        XCTAssertEqual(game.phase, .busStop, "the climbs stop, the bus still comes")
        XCTAssertTrue(game.view(for: 0).cutShort)
        XCTAssertTrue(game.canFinish)
        game.finishNow()
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.escaped, false)
        XCTAssertFalse(game.view(for: 0).rode)
        XCTAssertTrue(game.view(for: 0).stopped)
        XCTAssertFalse(game.canFinish)
        // Finishing during the ride ends it where it is.
        send(game, .again, from: 0)
        XCTAssertEqual(game.phase, .climb)
        toTheBus(game)
        game.finishNow()
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.escaped, false)
    }

    func testOnePhonePassesToEachClimberThenTheRider() throws {
        let room = try XCTUnwrap(PartyRoom(pass: .bus, names: ["Ann", "Bo"]))
        XCTAssertEqual(room.waiting, [0], "the first climber gets the phone")
        XCTAssertFalse(room.stepTitle(for: 0).isEmpty)
        XCTAssertFalse(try tableView(room).isMe, "the table never guesses")
        var moves = 0
        // Each climber holds the phone through their climb and its result, then it goes on.
        while let seat = room.waiting.first, moves < 200 {
            let view = try XCTUnwrap(PartyCoder.decode(BusRules.View.self, try XCTUnwrap(room.views[seat])))
            XCTAssertTrue(view.isMe)
            XCTAssertTrue(view.onePhone)
            let action = try XCTUnwrap(BusRules.bot(view))
            room.send(PartyCoder.encode(action), seat: seat)
            moves += 1
        }
        let stop = try tableView(room)
        XCTAssertEqual(stop.phase, .busStop)
        XCTAssertEqual(stop.turn, stop.turns)
        room.send(PartyCoder.encode(BusRules.Action.board(step: stop.step)), seat: PartySeat.table)
        XCTAssertEqual(room.waiting, [stop.riderSeat], "the rider gets the phone for the ride")
        while let seat = room.waiting.first, moves < 400 {
            let view = try XCTUnwrap(PartyCoder.decode(BusRules.View.self, try XCTUnwrap(room.views[seat])))
            let action = try XCTUnwrap(BusRules.bot(view))
            room.send(PartyCoder.encode(action), seat: seat)
            moves += 1
        }
        XCTAssertEqual(try tableView(room).phase, .over)
        XCTAssertTrue(room.waiting.isEmpty)
    }

    func testAClimberWhoLeavesIsSkipped() throws {
        let game = try rules()
        game.setAway(0, true)
        XCTAssertEqual(game.climberSeat, 1)
        XCTAssertFalse(game.isWaiting(for: 0))
        XCTAssertTrue(game.isWaiting(for: 1))
        // The host can stop waiting on a slow climber.
        send(game, .skip(step: game.step), from: 0)
        XCTAssertEqual(game.climberSeat, 2)
    }
}
