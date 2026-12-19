import XCTest
import UIKit
@testable import Dare

/// Tests for Cheat: the deal, calls, privacy, a whole game of bots, finishing early and one phone.
final class CheatTests: XCTestCase {
    private let names = ["Ann", "Bo", "Cy", "Di"]

    private func makeGame(_ players: [String]? = nil, onePhone: Bool = false) throws -> CheatRules {
        try XCTUnwrap(CheatRules(players: players ?? names, content: ContentStore.shared, settings: PartySettings(onePhone: onePhone)))
    }

    private func act(_ game: CheatRules, _ action: CheatRules.Action, from seat: Int) {
        game.perform(PartyCoder.encode(action), from: seat)
    }

    /// Every card in a hand or on the pile.
    private func total(_ game: CheatRules) -> Int {
        game.hands.reduce(0) { $0 + $1.count } + game.pile.count
    }

    /// The cards in the hand on turn that are (or aren't) the rank to claim.
    private func cardsOnTurn(_ game: CheatRules, truthful: Bool) -> [Int] {
        game.hands[game.current].filter { (game.deck[$0].rank == game.rank) == truthful }
    }

    /// Plays single cards nobody calls until the player on turn holds the rank to claim and a card that isn't it.
    private func moveToMixedHand(_ game: CheatRules) throws {
        var turns = 0
        while (cardsOnTurn(game, truthful: true).isEmpty || cardsOnTurn(game, truthful: false).isEmpty) && turns < 30 {
            let card = try XCTUnwrap(game.hands[game.current].first)
            act(game, .play([card], turn: game.turn), from: game.current)
            act(game, .timeUp(turn: game.turn), from: 0)
            turns += 1
        }
        XCTAssertEqual(game.phase, .turn)
        XCTAssertFalse(cardsOnTurn(game, truthful: true).isEmpty)
        XCTAssertFalse(cardsOnTurn(game, truthful: false).isEmpty)
    }

    /// A seat that is neither the host nor the one given.
    private func guest(besides seat: Int, in game: CheatRules) -> Int {
        (1..<game.players.count).first(where: { $0 != seat }) ?? 1
    }

    /// Lets bots play until the game ends. The host closes any call window nobody acts on.
    @discardableResult
    private func playOut(_ game: CheatRules, every: ((CheatRules) -> Void)? = nil) -> Int {
        var steps = 0
        let seats = Array(0..<game.players.count) + [PartySeat.table]
        while game.phase != .over && steps < 20_000 {
            var acted = false
            for seat in seats {
                if let action = CheatRules.bot(game.view(for: seat)) {
                    act(game, action, from: seat)
                    acted = true
                    break
                }
            }
            if !acted && game.phase == .call {
                act(game, .timeUp(turn: game.turn), from: 0)
            }
            every?(game)
            steps += 1
        }
        return steps
    }

    private func roomView(_ room: PartyRoom, _ seat: Int) throws -> CheatRules.View {
        try XCTUnwrap(PartyCoder.decode(CheatRules.View.self, try XCTUnwrap(room.views[seat])))
    }

    // MARK: Tests

    func testNeedsThreePlayers() {
        XCTAssertNil(CheatRules(players: ["Ann", "Bo"], content: ContentStore.shared, settings: PartySettings()))
        XCTAssertNotNil(PartyGame.cheat.makeRules(players: ["Ann", "Bo", "Cy"], content: ContentStore.shared) as? CheatRules)
    }

    func testTheDealUsesTheWholeDeckOnce() throws {
        for count in 3..<CheatRules.twoDecksFrom {
            let game = try makeGame((0..<count).map { "Player \($0)" })
            let all = game.hands.flatMap { $0 }
            XCTAssertEqual(game.deck.count, 52)
            XCTAssertEqual(all.count, 52, "every card is dealt with \(count) players")
            XCTAssertEqual(Set(all).count, 52, "no card is dealt twice")
            XCTAssertEqual(Set(all.map { game.deck[$0] }).count, 52, "the deck holds 52 different cards")
            let sizes = game.hands.map { $0.count }
            XCTAssertLessThanOrEqual((sizes.max() ?? 0) - (sizes.min() ?? 0), 1, "hands are even")
            XCTAssertTrue(game.pile.isEmpty)
            XCTAssertEqual(game.phase, .turn)
            XCTAssertEqual(game.rank, 1, "the first claim is Aces")
            XCTAssertEqual(game.current, 0, "the host starts the first game")
        }
        let big = try makeGame((0..<9).map { "Player \($0)" })
        let all = big.hands.flatMap { $0 }
        XCTAssertEqual(big.deck.count, 104, "a big table plays with two decks")
        XCTAssertEqual(Set(all).count, 104)
    }

    func testOnlyThePlayerOnTurnCanPlayOneToFourOfTheirOwnCards() throws {
        let game = try makeGame()
        let player = game.current
        let other = guest(besides: player, in: game)
        let turn = game.turn
        act(game, .play([game.hands[other][0]], turn: turn), from: other)
        act(game, .play([game.hands[other][0]], turn: turn), from: player)
        act(game, .play(Array(game.hands[player].prefix(5)), turn: turn), from: player)
        act(game, .play([], turn: turn), from: player)
        act(game, .play([game.hands[player][0], game.hands[player][0]], turn: turn), from: player)
        act(game, .play([game.hands[player][0]], turn: turn - 1), from: player)
        XCTAssertEqual(game.phase, .turn)
        XCTAssertTrue(game.pile.isEmpty)
        act(game, .play(Array(game.hands[player].prefix(4)), turn: turn), from: player)
        XCTAssertEqual(game.phase, .call)
        XCTAssertEqual(game.pile.count, 4)
        XCTAssertEqual(game.lastPlay?.count, 4)
        XCTAssertEqual(total(game), 52)
    }

    func testACaughtLieGivesTheLiarThePileAndADare() throws {
        let game = try makeGame()
        try moveToMixedHand(game)
        let liar = game.current
        let claimed = game.rank
        let lie = try XCTUnwrap(cardsOnTurn(game, truthful: false).first)
        let handBefore = game.hands[liar].count
        let pileBefore = game.pile.count
        act(game, .play([lie], turn: game.turn), from: liar)
        XCTAssertEqual(game.phase, .call)
        XCTAssertTrue(game.lastWasLie)
        act(game, .call(turn: game.turn), from: liar)
        XCTAssertEqual(game.phase, .call, "nobody calls Cheat on their own cards")
        let caller = guest(besides: liar, in: game)
        let callerBefore = game.hands[caller].count
        act(game, .call(turn: game.turn), from: caller)
        XCTAssertEqual(game.phase, .reveal)
        XCTAssertEqual(game.hands[liar].count, handBefore + pileBefore, "the liar takes back their card and the whole pile")
        XCTAssertEqual(game.hands[caller].count, callerBefore)
        XCTAssertTrue(game.pile.isEmpty)
        XCTAssertEqual(total(game), 52)
        let reveal = try XCTUnwrap(game.reveal)
        XCTAssertTrue(reveal.lied)
        XCTAssertEqual(reveal.takerSeat, liar)
        XCTAssertEqual(reveal.callerSeat, caller)
        XCTAssertEqual(reveal.cards.map { $0.id }, [lie])
        XCTAssertFalse(reveal.dare.isEmpty, "a busted liar takes a dare")
        // Everyone sees the turned-over cards.
        XCTAssertEqual(game.view(for: PartySeat.table).reveal, reveal)
        // Only the host moves on.
        act(game, .next(turn: game.turn), from: caller)
        XCTAssertEqual(game.phase, .reveal)
        act(game, .next(turn: game.turn), from: 0)
        XCTAssertEqual(game.phase, .turn)
        XCTAssertEqual(game.rank, claimed % 13 + 1, "the next player claims the next rank")
        XCTAssertEqual(game.current, (liar + 1) % names.count)
    }

    func testAWrongCallGivesTheCallerThePile() throws {
        let game = try makeGame()
        try moveToMixedHand(game)
        let player = game.current
        let truth = try XCTUnwrap(cardsOnTurn(game, truthful: true).first)
        let handBefore = game.hands[player].count
        let pileBefore = game.pile.count
        act(game, .play([truth], turn: game.turn), from: player)
        XCTAssertFalse(game.lastWasLie)
        let caller = guest(besides: player, in: game)
        let callerBefore = game.hands[caller].count
        act(game, .call(turn: game.turn), from: caller)
        XCTAssertEqual(game.phase, .reveal)
        XCTAssertEqual(game.hands[player].count, handBefore - 1)
        XCTAssertEqual(game.hands[caller].count, callerBefore + pileBefore + 1)
        XCTAssertTrue(game.pile.isEmpty)
        XCTAssertEqual(total(game), 52)
        let reveal = try XCTUnwrap(game.reveal)
        XCTAssertFalse(reveal.lied)
        XCTAssertEqual(reveal.takerSeat, caller)
        XCTAssertTrue(reveal.dare.isEmpty)
    }

    func testEveryonePassingLetsThePlayStand() throws {
        let game = try makeGame()
        let player = game.current
        act(game, .play([game.hands[player][0]], turn: game.turn), from: player)
        let turn = game.turn
        for seat in 0..<names.count where seat != player {
            XCTAssertTrue(game.isWaiting(for: seat))
            act(game, .pass(turn: turn), from: seat)
        }
        XCTAssertEqual(game.phase, .turn)
        XCTAssertEqual(game.pile.count, 1, "the cards stay on the pile")
        XCTAssertEqual(game.current, (player + 1) % names.count)
        XCTAssertTrue(game.isWaiting(for: game.current))
    }

    func testNobodySeesAnotherPlayersHand() throws {
        let game = try makeGame()
        for seat in 0..<names.count {
            let mine = Set(game.view(for: seat).hand.map { $0.id })
            XCTAssertEqual(mine, Set(game.hands[seat]))
            for other in 0..<names.count where other != seat {
                XCTAssertTrue(mine.isDisjoint(with: game.hands[other]), "seat \(seat) can't see seat \(other)'s cards")
            }
        }
        XCTAssertTrue(game.view(for: PartySeat.table).hand.isEmpty, "the shared screen shows no hand")
        // Cards on the pile stay face down until someone calls.
        let player = game.current
        let card = game.hands[player][0]
        act(game, .play([card], turn: game.turn), from: player)
        for seat in [PartySeat.table] + Array(0..<names.count) {
            let view = game.view(for: seat)
            XCTAssertNil(view.reveal)
            XCTAssertFalse(view.hand.contains { $0.id == card })
        }
        // The hand a phone sees is sorted Ace to King.
        let ranks = game.view(for: 1).hand.map { $0.card.rank }
        XCTAssertEqual(ranks, ranks.sorted())
    }

    func testAFullGameOfBotsEndsAndKeepsEveryCard() throws {
        for count in [3, 5, 8] {
            let game = try makeGame((0..<count).map { "Bot \($0)" })
            let cards = game.deck.count
            playOut(game) { [unowned self] state in
                XCTAssertEqual(self.total(state), cards, "no card appears or disappears")
            }
            XCTAssertEqual(game.phase, .over, "a game of \(count) bots finishes")
            XCTAssertLessThanOrEqual(game.turn, CheatRules.maxTurns + 2)
            let view = game.view(for: PartySeat.table)
            XCTAssertEqual(view.standings.count, count)
            XCTAssertFalse(view.standings.filter { $0.won }.isEmpty)
            if let winner = view.winner {
                XCTAssertEqual(view.standings.first?.name, winner)
                XCTAssertEqual(view.standings.first?.cards, 0)
            }
            let most = view.standings.map { $0.cards }.max() ?? 0
            XCTAssertTrue(view.standings.filter { $0.lost }.allSatisfy { $0.cards == most })
            XCTAssertEqual(NightResult.cheat(view).game, "party.cheat")
        }
    }

    func testTheHostCanFinishEarly() throws {
        let game = try makeGame()
        XCTAssertTrue(game.canFinish)
        let player = game.current
        act(game, .play([game.hands[player][0]], turn: game.turn), from: player)
        let lateTurn = game.turn
        game.finishNow()
        XCTAssertEqual(game.phase, .over)
        XCTAssertFalse(game.canFinish)
        act(game, .timeUp(turn: lateTurn), from: 0)
        act(game, .call(turn: lateTurn), from: guest(besides: player, in: game))
        XCTAssertEqual(game.phase, .over, "a late clock or call is ignored")
        XCTAssertEqual(total(game), 52)
        let view = game.view(for: 0)
        XCTAssertTrue(view.endedEarly)
        XCTAssertNil(view.winner)
        let counts = game.hands.map { $0.count }
        let fewest = counts.min() ?? 0
        let most = counts.max() ?? 0
        let winners = view.standings.filter { $0.won }
        let losers = view.standings.filter { $0.lost }
        XCTAssertEqual(winners.map { $0.seat }, [player], "fewest cards wins")
        XCTAssertTrue(winners.allSatisfy { $0.cards == fewest })
        XCTAssertFalse(losers.isEmpty)
        XCTAssertTrue(losers.allSatisfy { $0.cards == most }, "most cards takes the stakes")
        let night = NightResult.cheat(view)
        XCTAssertEqual(night.winners, winners.map { $0.name })
        XCTAssertEqual(Set(night.losers), Set(losers.map { $0.name }))
        // Play again deals a fresh game, and only the host can start it.
        act(game, .again, from: 2)
        XCTAssertEqual(game.phase, .over)
        act(game, .again, from: 0)
        XCTAssertEqual(game.phase, .turn)
        XCTAssertTrue(game.pile.isEmpty)
        XCTAssertEqual(total(game), 52)
        XCTAssertEqual(game.current, 1, "the next game starts with the next player")
        XCTAssertEqual(game.rank, 1)
    }

    func testEveryNewGameGetsItsOwnTurnLimit() throws {
        let game = try makeGame(["Bot 0", "Bot 1", "Bot 2"])
        for round in 1...8 {
            let dealt = game.turn
            XCTAssertEqual(game.view(for: 0).number, 1, "game \(round) counts its turns from one")
            _ = playOut(game)
            XCTAssertEqual(game.phase, .over)
            XCTAssertGreaterThan(game.turn - dealt, 4, "game \(round) was not cut short by the games before it")
            XCTAssertLessThanOrEqual(game.turn - dealt, CheatRules.maxTurns + 1)
            act(game, .again, from: 0)
            XCTAssertEqual(game.phase, .turn)
        }
    }

    func testSomeoneWhoLeftIsNotTheLoser() throws {
        let game = try makeGame(["Ann", "Bo", "Cy"])
        let counts = game.hands.map { $0.count }
        let most = try XCTUnwrap(counts.firstIndex(of: counts.max() ?? 0))
        game.setAway(most, true)
        game.finishNow()
        XCTAssertEqual(game.phase, .over)
        let line = try XCTUnwrap(game.view(for: PartySeat.table).standings.first { $0.seat == most })
        XCTAssertFalse(line.lost, "the forfeit never goes to an empty chair")
        XCTAssertFalse(line.won)
    }

    func testAPlayerWhoLeavesIsSkipped() throws {
        let game = try makeGame()
        let player = game.current
        game.setAway(player, true)
        XCTAssertEqual(game.phase, .turn)
        XCTAssertNotEqual(game.current, player)
        XCTAssertFalse(game.isWaiting(for: player))
        XCTAssertEqual(game.rank, 1, "a skipped turn keeps the rank")
    }

    func testOnePhonePassesEachHandAndAsksTheTable() throws {
        let room = try XCTUnwrap(PartyRoom(pass: .cheat, names: ["Ann", "Bo", "Cy"]))
        XCTAssertEqual(room.waiting, [0], "the phone goes to the first player for their private hand")
        XCTAssertFalse(room.stepTitle(for: 0).isEmpty)
        let table = try roomView(room, PartySeat.table)
        XCTAssertTrue(table.onePhone)
        XCTAssertTrue(table.hand.isEmpty)
        let ann = try roomView(room, 0)
        XCTAssertTrue(ann.myTurn)
        XCTAssertEqual(ann.hand.count, 17)
        room.send(PartyCoder.encode(CheatRules.Action.play([ann.hand[0].id], turn: ann.turn)), seat: 0)
        XCTAssertTrue(room.waiting.isEmpty, "the call happens on the phone in the middle")
        let asking = try roomView(room, PartySeat.table)
        XCTAssertEqual(asking.phase, .call)
        XCTAssertEqual(asking.timeLimit, 0, "nothing is timed on one phone")
        XCTAssertEqual(asking.callers.map { $0.seat }, [1, 2])
        XCTAssertFalse(try roomView(room, 1).canCall)
        room.send(PartyCoder.encode(CheatRules.Action.callFor(2, turn: asking.turn)), seat: PartySeat.table)
        let revealed = try roomView(room, PartySeat.table)
        XCTAssertEqual(revealed.phase, .reveal)
        XCTAssertEqual(revealed.reveal?.callerSeat, 2)
        room.send(PartyCoder.encode(CheatRules.Action.next(turn: revealed.turn)), seat: PartySeat.table)
        XCTAssertEqual(room.waiting, [1])
        let bo = try roomView(room, 1)
        XCTAssertEqual(bo.rank, 2)
        room.send(PartyCoder.encode(CheatRules.Action.play([bo.hand[0].id], turn: bo.turn)), seat: 1)
        let second = try roomView(room, PartySeat.table)
        room.send(PartyCoder.encode(CheatRules.Action.noCall(turn: second.turn)), seat: PartySeat.table)
        XCTAssertEqual(room.waiting, [2])
        XCTAssertTrue(room.canFinish)
    }

    func testTheStickersShipAndTheHandFitsAPhone() throws {
        for name in ["Icon-game-cheat", "Icon-cheat-call", "Icon-cheat-lie", "Icon-cheat-true",
                     "Icon-cheat-pile", "Icon-cheat-pokerface", "Icon-cheat-pickup"] {
            XCTAssertNotNil(UIImage(named: name), "\(name) is in the asset catalog")
        }
        // A big hand splits into even rows of at most seven, so every card stays thumb-wide.
        let game = try makeGame()
        let hand = game.view(for: 0).hand
        for size in [1, 7, 8, 13, 26, 40] {
            let cards = Array((0..<size).map { hand[$0 % hand.count] })
            let rows = CheatScreen.rows(cards, most: 7)
            XCTAssertEqual(rows.reduce(0) { $0 + $1.count }, size)
            XCTAssertTrue(rows.allSatisfy { $0.count <= 7 })
            if let longest = rows.map({ $0.count }).max(), let shortest = rows.map({ $0.count }).min() {
                XCTAssertLessThanOrEqual(longest - shortest, 1)
            }
        }
        XCTAssertTrue(CheatScreen.rows([], most: 7).isEmpty)
    }

    func testOnePhoneGameOfBotsEnds() throws {
        let game = try makeGame(onePhone: true)
        let cards = game.deck.count
        playOut(game) { [unowned self] state in
            XCTAssertEqual(self.total(state), cards)
        }
        XCTAssertEqual(game.phase, .over)
        XCTAssertNotNil(PartyGame.cheat.botAction(view: try makeGame().viewData(for: 0)))
    }
}
