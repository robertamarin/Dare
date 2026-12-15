import XCTest
@testable import Dare

/// Tests for the game rules (GameEngine) and for the card files shipped in the app.
final class DareTests: XCTestCase {

    private func card(_ id: String, level: Int? = 1, kind: CardKind = .dare, text: String = "Do the thing.", tags: [String]? = nil) -> Card {
        Card(id: id, text: text, kind: kind, level: level, seconds: nil, tags: tags, family: nil)
    }

    private func deck(_ id: String, mode: GameMode = .strikes, cards: [Card]) -> LoadedDeck {
        LoadedDeck(
            info: DeckInfo(id: id, mode: mode, emoji: "", colors: [], adult: false, premium: false, group: nil),
            file: DeckFile(id: id, title: id, tagline: "", cards: cards)
        )
    }

    private func engine(_ decks: [LoadedDeck], players: [String] = ["Ann", "Bo", "Cy"], settings: GameSettings = GameSettings()) throws -> GameEngine {
        try XCTUnwrap(GameEngine(playerNames: players, decks: decks, groupDeck: nil, settings: settings))
    }

    func testNeedsTwoPlayersAndCards() {
        let cards = deck("d", cards: [card("1")])
        XCTAssertNil(GameEngine(playerNames: ["Solo"], decks: [cards], groupDeck: nil, settings: GameSettings()))
        XCTAssertNil(GameEngine(playerNames: ["Ann", "Bo"], decks: [], groupDeck: nil, settings: GameSettings()))
        XCTAssertNil(GameEngine(playerNames: ["Ann", "Bo"], decks: [deck("empty", cards: [])], groupDeck: nil, settings: GameSettings()))
    }

    func testSkippingEasyCardsCostsThreeStrikes() throws {
        let game = try engine([deck("d", cards: [card("1"), card("2"), card("3")])])
        XCTAssertEqual(game.skipCost, 3)
        XCTAssertEqual(game.skip(), 3)
        XCTAssertEqual(game.players[0].strikes, 3)
        XCTAssertEqual(game.players[0].skipped, 1)
        XCTAssertEqual(game.turn, 1)
    }

    func testSkipCostFollowsTheLevel() throws {
        let medium = try engine([deck("d", cards: [card("1", level: 2)])])
        XCTAssertEqual(medium.skipCost, 2)
        let hard = try engine([deck("d", cards: [card("1", level: 3)])])
        XCTAssertEqual(hard.skipCost, 1)
    }

    func testReachingTheLimitEndsTheGame() throws {
        var settings = GameSettings()
        settings.strikeLimit = 5
        settings.heat = .classic
        let game = try engine([deck("d", cards: [card("1"), card("2")])], players: ["Ann", "Bo"], settings: settings)
        game.skip()       // Ann 3
        game.complete()   // Bo does it
        game.skip()       // Ann 6
        XCTAssertEqual(game.loser, 0)
        XCTAssertTrue(game.isOver)
        let turn = game.turn
        game.skip()       // nothing happens once the game is over
        XCTAssertEqual(game.turn, turn)
    }

    func testDoingAHardCardRemovesAStrike() throws {
        var settings = GameSettings()
        settings.heat = .classic
        let game = try engine([deck("d", cards: [card("1", level: 3), card("2", level: 3)])], players: ["Ann", "Bo"], settings: settings)
        XCTAssertEqual(game.complete(), 0)   // Ann has no strikes to remove
        game.skip()                          // Bo +1
        game.complete()                      // Ann
        XCTAssertTrue(game.completingRemovesStrike)
        XCTAssertEqual(game.complete(), 1)   // Bo back to 0
        XCTAssertEqual(game.players[1].strikes, 0)
    }

    func testNamesAreFilledIn() {
        let parts = GameEngine.segments(in: "{p} swaps seats with {a}, and {b} judges.", p: "Ann", a: "Bo", b: "Cy")
        XCTAssertEqual(parts.map { $0.text }.joined(), "Ann swaps seats with Bo, and Cy judges.")
        XCTAssertEqual(parts.filter { $0.isName }.map { $0.text }, ["Ann", "Bo", "Cy"])
    }

    func testBlockedTagsNeverAppear() throws {
        var settings = GameSettings()
        settings.blockedTags = ["phone"]
        let cards = [card("ok"), card("phone", tags: ["phone"])]
        let game = try engine([deck("d", cards: cards)], settings: settings)
        for _ in 0..<40 {
            XCTAssertNotEqual(game.current.card.id, "phone")
            game.complete()
        }
    }

    func testRulesLastUntilTheOwnersNextTurn() throws {
        let game = try engine([deck("d", cards: [card("r", kind: .rule, text: "No names.")])], players: ["Ann", "Bo"])
        game.complete()                      // Ann's rule starts
        XCTAssertEqual(game.rules.count, 1)
        game.breakRule(by: 1)
        XCTAssertEqual(game.players[1].strikes, 1)
        game.skip()                          // Bo's turn ends, back to Ann
        XCTAssertTrue(game.rules.allSatisfy { $0.owner != 0 })
    }

    func testNeverHaveIEverCountsFingers() throws {
        let cards = (0..<10).map { card("n\($0)", level: nil, kind: .never) }
        let game = try engine([deck("never", mode: .fingers, cards: cards)], players: ["Ann", "Bo"])
        for _ in 0..<4 {
            game.resolveNever(haveDone: [1])
        }
        XCTAssertEqual(game.players[1].fingers, 1)
        XCTAssertNil(game.loser)
        game.resolveNever(haveDone: [1])
        XCTAssertEqual(game.loser, 1)
    }

    func testAGameAlwaysEnds() throws {
        let cards = (0..<30).map { card("c\($0)", level: $0 % 3 + 1) }
        for heat in Heat.allCases {
            var settings = GameSettings()
            settings.heat = heat
            let game = try engine([deck("d", cards: cards)], settings: settings)
            var moves = 0
            while !game.isOver && moves < 2000 {
                if moves % 3 == 0 {
                    game.complete()
                } else {
                    game.skip()
                }
                moves += 1
            }
            XCTAssertTrue(game.isOver, "heat \(heat.rawValue)")
        }
    }

    func testAwardsCountHardCardsVotesAndBrokenRules() throws {
        var settings = GameSettings()
        settings.heat = .classic
        settings.strikeLimit = 15
        let cards = [card("1", level: 3), card("2", level: 3), card("3", level: 3)]
        let game = try engine([deck("d", cards: cards)], settings: settings)
        game.complete()                      // Ann does a hard card
        game.resolveGroup(loser: 1)          // Bo loses a vote
        game.breakRule(by: 2)                // Cy breaks a rule
        XCTAssertEqual(game.players[0].hardDone, 1)
        XCTAssertEqual(game.players[1].votesLost, 1)
        XCTAssertEqual(game.players[2].rulesBroken, 1)
        let awards = game.awards
        XCTAssertEqual(awards.first { $0.kind == .daredevil }?.playerName, "Ann")
        XCTAssertEqual(awards.first { $0.kind == .target }?.playerName, "Bo")
        XCTAssertEqual(awards.first { $0.kind == .outlaw }?.playerName, "Cy")
        XCTAssertEqual(Set(awards.map { $0.id }).count, awards.count)
    }

    func testAVoteOnlyDeckPlaysAndEnds() throws {
        let cards = (0..<12).map { card("v\($0)", level: nil, kind: .vote) }
        var settings = GameSettings()
        settings.strikeLimit = 5
        let game = try engine([deck("likely", cards: cards)], settings: settings)
        var moves = 0
        while !game.isOver && moves < 200 {
            XCTAssertEqual(game.current.card.kind, .vote)
            game.resolveGroup(loser: 0)
            moves += 1
        }
        XCTAssertEqual(game.loser, 0)
        XCTAssertEqual(moves, 5)
    }

    func testCardsWithoutALevelGetTheirTurnInAMixedDeck() throws {
        var cards = (0..<10).map { card("d\($0)", level: 1) }
        cards += (0..<10).map { card("v\($0)", level: nil, kind: .duel) }
        var settings = GameSettings()
        settings.heat = .chill
        settings.strikeLimit = 15
        let game = try engine([deck("chaos", cards: cards)], settings: settings)
        var duels = 0
        for _ in 0..<20 {
            if game.current.card.kind == .duel { duels += 1 }
            game.resolveGroup(loser: nil)
        }
        // Twenty cards, twenty turns: every card comes up once before the reshuffle.
        XCTAssertEqual(duels, 10)
    }

    // MARK: The card files in the app

    func testShippedContentLoads() {
        let content = ContentStore.shared
        XCTAssertFalse(content.manifest.decks.isEmpty)
        XCTAssertNotNil(content.deck(content.manifest.groupDeck))
        XCTAssertNotEqual(content.string("home.play"), "home.play")
        for info in content.manifest.decks {
            let file = content.deck(info.id)
            XCTAssertNotNil(file, info.id)
            XCTAssertFalse(file?.cards.isEmpty ?? true, info.id)
        }
    }

    func testEveryDeckIsFree() {
        for info in ContentStore.shared.manifest.decks {
            XCTAssertFalse(info.premium, info.id)
        }
    }

    func testRoastsAndForfeitsLoad() {
        let content = ContentStore.shared
        for key in ["skip", "did", "hard", "edge", "vote", "rule", "over", "forfeit.adult", "forfeit.family"] {
            XCTAssertGreaterThan(content.lineCount(key), 5, key)
            let line = content.line(key, ["name": "Ann"])
            XCTAssertNotNil(line, key)
            XCTAssertFalse(line?.contains("{") ?? true, key)
        }
        // Never the same line twice in a row.
        let first = content.line("edge", ["name": "Ann"])
        for _ in 0..<30 {
            XCTAssertNotEqual(content.line("edge", ["name": "Ann"], not: first), first)
        }
        XCTAssertNil(content.line("no such list"))
    }

    func testShippedCardsAreWellFormed() {
        let content = ContentStore.shared
        var seen = Set<String>()
        var ids = content.manifest.decks.map { $0.id }
        ids.append(content.manifest.groupDeck)
        for id in ids {
            for card in content.deck(id)?.cards ?? [] {
                XCTAssertTrue(seen.insert(card.id).inserted, "duplicate id \(card.id)")
                XCTAssertFalse(card.text.isEmpty, card.id)
                let plain = GameEngine.segments(in: card.text, p: "", a: "", b: "").map { $0.text }.joined()
                XCTAssertFalse(plain.contains("{") || plain.contains("}"), "unknown token in \(card.id)")
                for tag in card.tags ?? [] {
                    XCTAssertTrue(CardTag.all.contains(tag), "unknown tag \(tag) in \(card.id)")
                }
                if let level = card.level {
                    XCTAssertTrue((1...3).contains(level), card.id)
                }
            }
        }
    }
}
