import Network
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

    func testFiltersThatRemoveEveryCardStartNothing() throws {
        var settings = GameSettings()
        settings.blockedTags = ["phone"]
        let decks = [deck("d", cards: [card("a", tags: ["phone"]), card("b", tags: ["send", "phone"])])]
        // No quietly playing every card with the filters off.
        XCTAssertNil(GameEngine(playerNames: ["Ann", "Bo", "Cy"], decks: decks, groupDeck: nil, settings: settings))
        XCTAssertEqual(GameEngine.playableCount(decks: decks, settings: settings, playerCount: 3), 0)
        XCTAssertEqual(GameEngine.playableCount(decks: decks, settings: GameSettings(), playerCount: 3), 2)
    }

    func testVotesNeedThreePlayers() throws {
        let votes = deck("likely", cards: (0..<5).map { card("v\($0)", level: nil, kind: .vote) })
        XCTAssertNil(GameEngine(playerNames: ["Ann", "Bo"], decks: [votes], groupDeck: nil, settings: GameSettings()))
        XCTAssertEqual(GameEngine.playableCount(decks: [votes], settings: GameSettings(), playerCount: 2), 0)
        XCTAssertEqual(GameEngine.playableCount(decks: [votes], settings: GameSettings(), playerCount: 3), 5)
        // Mixed with dares, two players only ever get the dares.
        let mixed = deck("mix", cards: [card("d1"), card("d2"), card("v1", level: nil, kind: .vote)])
        let game = try engine([mixed], players: ["Ann", "Bo"], settings: classic())
        for _ in 0..<20 {
            XCTAssertNotEqual(game.current.card.kind, .vote)
            game.complete()
        }
    }

    func testTheHomeScreenSaysWhyAGameCannotStart() throws {
        let model = try freshModel()
        _ = model.addPlayer("Ann")
        _ = model.addPlayer("Bo")
        model.confirmAdult()
        let likely = try XCTUnwrap(model.content.info("likely"))
        XCTAssertEqual(model.toggle(likely), .changed)
        // Most Likely To is all votes: two players cannot start it.
        XCTAssertFalse(model.canPlay)
        let title = try XCTUnwrap(model.content.deck("likely")?.title)
        XCTAssertEqual(model.startProblem, L("home.problem.players", ["deck": title]))
        model.startGame()
        XCTAssertNil(model.game)
        _ = model.addPlayer("Cy")
        XCTAssertNil(model.startProblem)
        XCTAssertTrue(model.canPlay)
        for key in ["home.problem.filters", "home.problem.players", "home.problem.decks"] {
            XCTAssertNotEqual(L(key), key)
        }
    }

    func testTwoPlayersCanRunOutOfFingersTogether() throws {
        let cards = (0..<10).map { card("n\($0)", level: nil, kind: .never) }
        let game = try engine([deck("never", mode: .fingers, cards: cards)])
        for _ in 0..<4 {
            game.resolveNever(haveDone: [0, 2])
        }
        XCTAssertFalse(game.isOver)
        game.resolveNever(haveDone: [0, 2])
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.losers, [0, 2])
        XCTAssertEqual(game.loser, 0)
        XCTAssertEqual(game.loserNames, "Ann & Cy")
        let result = NightResult.dare(game)
        XCTAssertEqual(result.losers, ["Ann", "Cy"])
        XCTAssertEqual(result.winners, ["Bo"])
    }

    func testUndoTakesBackTheLastMove() throws {
        let cards = (0..<10).map { card("c\($0)") }
        let game = try engine([deck("d", cards: cards)], settings: classic())
        XCTAssertFalse(game.canUndo)
        let shown = game.current
        let others = [game.otherA, game.otherB]
        game.skip()                          // Ann +3
        XCTAssertEqual(game.players[0].strikes, 3)
        XCTAssertTrue(game.canUndo)
        game.undo()
        XCTAssertEqual(game.players[0].strikes, 0)
        XCTAssertEqual(game.players[0].skipped, 0)
        XCTAssertEqual(game.turn, 0)
        XCTAssertEqual(game.turnCount, 0)
        XCTAssertEqual(game.current, shown)
        XCTAssertEqual([game.otherA, game.otherB], others)
        XCTAssertFalse(game.canUndo)

        // A broken rule comes back off the scoreboard.
        game.breakRule(by: 1)
        XCTAssertEqual(game.players[1].strikes, 1)
        game.undo()
        XCTAssertEqual(game.players[1].strikes, 0)
        XCTAssertEqual(game.players[1].rulesBroken, 0)

        // The move that ended the game can be taken back too.
        var settings = classic()
        settings.strikeLimit = 3
        let short = try engine([deck("d", cards: cards)], settings: settings)
        short.skip()
        XCTAssertTrue(short.isOver)
        short.undo()
        XCTAssertFalse(short.isOver)
        XCTAssertEqual(short.players[0].strikes, 0)

        // Only the last few moves are kept.
        for _ in 0..<(GameEngine.undoLimit + 3) {
            game.complete()
        }
        for _ in 0..<(GameEngine.undoLimit + 2) {
            game.undo()
        }
        XCTAssertFalse(game.canUndo)
        XCTAssertEqual(game.turnCount, 3)
    }

    func testTheSameCardNeverComesTwiceInARow() throws {
        // A tiny House Deck reshuffles every few turns, which is when a repeat could sneak in.
        let cards = (0..<3).map { card("h\($0)", level: nil) }
        let game = try engine([deck("house", cards: cards)], settings: classic())
        var previous = game.current.card.id
        for _ in 0..<200 {
            game.complete()
            XCTAssertNotEqual(game.current.card.id, previous)
            previous = game.current.card.id
        }
    }

    func testARematchStartsWithTheLoser() throws {
        let cards = (0..<10).map { card("c\($0)") }
        let game = try XCTUnwrap(GameEngine(
            playerNames: ["Ann", "Bo", "Cy"], decks: [deck("d", cards: cards)],
            groupDeck: nil, settings: classic(), startingTurn: 2
        ))
        XCTAssertEqual(game.currentPlayer.name, "Cy")
        game.complete()
        XCTAssertEqual(game.turn, 0)
    }

    func testPhoneForfeitsFollowTheComfortFilters() throws {
        let model = try freshModel()
        XCTAssertEqual(model.forfeitKeys(adult: false), ["forfeit.family"])
        XCTAssertEqual(model.forfeitKeys(adult: true), ["forfeit.adult", "forfeit.adult.phone"])
        model.setBlocked("send", true)
        XCTAssertEqual(model.forfeitKeys(adult: true), ["forfeit.adult"])
        let content = model.content
        XCTAssertGreaterThan(content.lineCount("forfeit.adult.phone"), 5)
        let both = ["forfeit.adult", "forfeit.adult.phone"]
        XCTAssertEqual(content.lineCount(keys: both), content.lineCount("forfeit.adult") + content.lineCount("forfeit.adult.phone"))
        let first = try XCTUnwrap(content.line(keys: both, ["name": "Ann"]))
        for _ in 0..<20 {
            XCTAssertNotEqual(content.line(keys: both, ["name": "Ann"], not: first), first)
        }
        XCTAssertNil(content.line(keys: ["no such list"]))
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

    func testAHostsChallengeIsDoubleOrNothing() throws {
        // Which cards can be one.
        let medium = card("m", level: 2)
        XCTAssertTrue(GameEngine.canChallenge(medium, mode: .strikes, strikes: 2, turnCount: 6, playerCount: 3, since: 5))
        XCTAssertTrue(GameEngine.canChallenge(card("t", level: 3, kind: .truth), mode: .strikes, strikes: 1, turnCount: 6, playerCount: 3, since: 9))
        XCTAssertFalse(GameEngine.canChallenge(card("e", level: 1), mode: .strikes, strikes: 2, turnCount: 6, playerCount: 3, since: 9))
        XCTAssertFalse(GameEngine.canChallenge(card("r", level: 2, kind: .rule), mode: .strikes, strikes: 2, turnCount: 6, playerCount: 3, since: 9))
        XCTAssertFalse(GameEngine.canChallenge(card("v", level: nil, kind: .vote), mode: .strikes, strikes: 2, turnCount: 6, playerCount: 3, since: 9))
        XCTAssertFalse(GameEngine.canChallenge(medium, mode: .strikes, strikes: 0, turnCount: 6, playerCount: 3, since: 9))
        XCTAssertFalse(GameEngine.canChallenge(medium, mode: .strikes, strikes: 2, turnCount: 2, playerCount: 3, since: 9))
        XCTAssertFalse(GameEngine.canChallenge(medium, mode: .strikes, strikes: 2, turnCount: 6, playerCount: 3, since: GameEngine.challengeGap - 1))
        XCTAssertFalse(GameEngine.canChallenge(medium, mode: .fingers, strikes: 2, turnCount: 6, playerCount: 3, since: 9))

        let cards = (0..<20).map { card("m\($0)", level: 2) }
        let game = try engine([deck("d", cards: cards)], players: ["Ann", "Bo"], settings: classic())
        game.challengeOdds = 1
        game.skip()        // Ann +2
        XCTAssertFalse(game.isChallenge)   // Bo has no strikes to win back
        game.skip()        // Bo +2
        XCTAssertFalse(game.isChallenge)   // too soon
        game.complete()    // Ann
        game.complete()    // Bo
        // Ann's turn: double or nothing.
        XCTAssertTrue(game.isChallenge)
        XCTAssertEqual(game.skipCost, 4)
        XCTAssertEqual(game.strikesRemovedByDoing, 2)
        XCTAssertTrue(game.completingRemovesStrike)
        XCTAssertEqual(game.complete(), 2)
        XCTAssertEqual(game.players[0].strikes, 0)
        XCTAssertFalse(game.isChallenge)
        // Undo brings the challenge back, and skipping it costs double.
        game.undo()
        XCTAssertTrue(game.isChallenge)
        XCTAssertEqual(game.players[0].strikes, 2)
        XCTAssertEqual(game.skip(), 4)
        XCTAssertEqual(game.players[0].strikes, 6)

        // With the odds at zero there is never one.
        let quiet = try engine([deck("d", cards: cards)], players: ["Ann", "Bo"], settings: classic())
        quiet.challengeOdds = 0
        for _ in 0..<30 {
            quiet.skip()
            XCTAssertFalse(quiet.isChallenge)
            if quiet.isOver { break }
        }
    }

    func testTheDareGameCanFinishEarlyWithWhoeverIsBehind() throws {
        var settings = classic()
        settings.strikeLimit = 10
        let cards = (0..<10).map { card("f\($0)") }
        let game = try engine([deck("d", cards: cards)], players: ["Ann", "Bo", "Cy"], settings: settings)
        // Nobody behind yet: no early finish.
        XCTAssertEqual(game.leadingLosers, [])
        game.finishNow()
        XCTAssertFalse(game.isOver)
        game.skip()               // Ann 3
        XCTAssertEqual(game.leadingLosers, [0])
        game.skip()               // Bo 3
        XCTAssertEqual(game.leadingLosers, [0, 1])
        game.finishNow()
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.losers, [0, 1])
        XCTAssertEqual(game.loserNames, "Ann & Bo")
    }

    func testTheTableSeesWhoIsCloseToLosing() throws {
        var settings = classic()
        settings.strikeLimit = 10
        let cards = (0..<10).map { card("c\($0)") }
        let game = try engine([deck("d", cards: cards)], players: ["Ann", "Bo"], settings: settings)
        XCTAssertEqual(game.danger(0), .safe)
        game.skip()               // Ann 3
        game.skip()               // Bo 3
        game.skip()               // Ann 6
        game.skip()               // Bo 6
        XCTAssertEqual(game.danger(0), .safe)
        XCTAssertFalse(game.isSuddenDeath)
        game.breakRule(by: 0)     // Ann 7: three left
        XCTAssertEqual(game.danger(0), .close)
        XCTAssertFalse(game.isSuddenDeath)
        game.breakRule(by: 1)     // Bo 7: everyone is close
        XCTAssertTrue(game.isSuddenDeath)
        game.breakRule(by: 0)
        game.breakRule(by: 0)     // Ann 9: one left
        XCTAssertEqual(game.danger(0), .edge)
        XCTAssertEqual(game.danger(9), .safe)
        game.breakRule(by: 0)     // Ann 10: out
        XCTAssertTrue(game.isOver)
        XCTAssertFalse(game.isSuddenDeath)

        // Never Have I Ever counts fingers instead.
        let nevers = (0..<10).map { card("n\($0)", level: nil, kind: .never) }
        let fingers = try engine([deck("never", mode: .fingers, cards: nevers)], players: ["Ann", "Bo"])
        for _ in 0..<3 {
            fingers.resolveNever(haveDone: [1])
        }
        XCTAssertEqual(fingers.danger(1), .close)
        fingers.resolveNever(haveDone: [1])
        XCTAssertEqual(fingers.danger(1), .edge)
        XCTAssertEqual(fingers.danger(0), .safe)
    }

    func testHeatUpClimbsAndNeverDrops() throws {
        var settings = GameSettings()
        settings.heat = .rising
        settings.strikeLimit = 50
        let cards = (0..<60).map { card("c\($0)", level: $0 % 3 + 1) }
        let game = try engine([deck("d", cards: cards)], settings: settings)
        var tiers = [game.heatTier]
        for _ in 0..<30 {
            game.complete()
            tiers.append(game.heatTier)
        }
        XCTAssertEqual(tiers.first, 0)
        XCTAssertEqual(tiers.last, 3)
        XCTAssertEqual(tiers, tiers.sorted())
        XCTAssertEqual(Set(tiers), [0, 1, 2, 3])
        // The other heats do not climb.
        let steady = try engine([deck("d", cards: cards)], settings: classic())
        for _ in 0..<30 {
            steady.complete()
        }
        XCTAssertEqual(steady.heatTier, 0)
    }

    func testTheHostHasLinesForTheDareGameAnd4Head() {
        let content = ContentStore.shared
        let keys = [
            "start", "challenge", "challenge.won", "challenge.lost", "turn.edge", "sudden",
            "heat.1", "heat.2", "heat.3",
            "peek.blank", "peek.low", "peek.good", "peek.hot", "peek.record",
        ]
        for key in keys {
            XCTAssertGreaterThanOrEqual(content.lineCount(key), 4, key)
            for _ in 0..<10 {
                let line = content.line(key, ["name": "Ann", "n": "3"]) ?? "{"
                XCTAssertFalse(line.contains("{"), key)
                XCTAssertFalse(line.contains("--") || line.contains("\u{2013}") || line.contains("\u{2014}"), key)
            }
        }
        // The how to play sheet explains the challenge.
        XCTAssertEqual(HowToSheet.steps(.strikes).count, 5)
        for key in HowToSheet.steps(.strikes) + ["game.challenge", "game.didChallenge", "game.sudden", "toast.removedMany", "over.standings"] {
            XCTAssertNotEqual(L(key), key)
        }
        XCTAssertTrue(L("game.didChallenge", ["n": "2"]).hasPrefix(L("game.did")))
    }

    // MARK: Card memory

    private func classic() -> GameSettings {
        var settings = GameSettings()
        settings.heat = .classic
        settings.strikeLimit = 15
        return settings
    }

    func testUnseenCardsAreDealtFirst() throws {
        let cards = (0..<30).map { card("c\($0)") }
        let memory = CardMemory(seen: Set((0..<15).map { "c\($0)" }))
        let game = try XCTUnwrap(GameEngine(
            playerNames: ["Ann", "Bo", "Cy"], decks: [deck("d", cards: cards)],
            groupDeck: nil, settings: classic(), memory: memory
        ))
        var dealt = Set<String>()
        for _ in 0..<15 {
            dealt.insert(game.current.card.id)
            game.complete()
        }
        XCTAssertEqual(dealt, Set((15..<30).map { "c\($0)" }))
    }

    func testTheSecondGameDoesNotRepeatTheFirst() throws {
        let cards = (0..<40).map { card("c\($0)") }
        let memory = CardMemory()
        var saves = 0
        memory.onChange = { _ in saves += 1 }
        func play() throws -> Set<String> {
            let game = try XCTUnwrap(GameEngine(
                playerNames: ["Ann", "Bo"], decks: [deck("d", cards: cards)],
                groupDeck: nil, settings: classic(), memory: memory
            ))
            var dealt: Set<String> = [game.current.card.id]
            for _ in 0..<9 {
                game.complete()
                dealt.insert(game.current.card.id)
            }
            return dealt
        }
        let first = try play()
        let second = try play()
        XCTAssertEqual(first.count, 10)
        XCTAssertEqual(second.count, 10)
        XCTAssertTrue(first.isDisjoint(with: second))
        XCTAssertEqual(memory.seen, first.union(second))
        XCTAssertEqual(saves, 20)
    }

    func testANearlyFinishedDeckStartsOver() throws {
        let cards = (0..<20).map { card("c\($0)") }
        let memory = CardMemory(seen: Set((0..<15).map { "c\($0)" }).union(["other-1"]))
        let game = try XCTUnwrap(GameEngine(
            playerNames: ["Ann", "Bo"], decks: [deck("d", cards: cards)],
            groupDeck: nil, settings: classic(), memory: memory
        ))
        // Five unseen cards are too few: the deck's cards are forgotten, other decks' are not.
        XCTAssertEqual(memory.seen, ["other-1", game.current.card.id])
        XCTAssertEqual(game.cardCount, 20)
    }

    func testPlayingADeckThroughForgetsItAndKeepsGoing() throws {
        let cards = (0..<14).map { card("c\($0)") }
        let memory = CardMemory()
        let game = try XCTUnwrap(GameEngine(
            playerNames: ["Ann", "Bo"], decks: [deck("d", cards: cards)],
            groupDeck: nil, settings: classic(), memory: memory
        ))
        for _ in 0..<13 { game.complete() }
        XCTAssertEqual(memory.seen.count, 14)
        game.complete()
        XCTAssertEqual(memory.seen, [game.current.card.id])
    }

    // MARK: Time Bombs

    func testATimeBombCostsTheHolderTwoStrikes() throws {
        let cards = (0..<6).map { card("b\($0)", level: nil, kind: .bomb) }
        let game = try engine([deck("d", cards: cards)], settings: classic())
        game.explode(on: 2)
        XCTAssertEqual(game.players[2].strikes, GameEngine.bombStrikes)
        XCTAssertEqual(game.players[2].blownUp, 1)
        XCTAssertEqual(game.turn, 1)
        game.explode(on: nil)   // a dud
        XCTAssertEqual(game.players.map { $0.strikes }, [0, 0, 2])
        XCTAssertEqual(game.turn, 2)
        game.explode(on: 9)     // not a player
        XCTAssertEqual(game.players.map { $0.strikes }, [0, 0, 2])
        let award = game.awards.first { $0.kind == .bomb }
        XCTAssertEqual(award?.playerName, "Cy")
        XCTAssertEqual(award?.count, 1)
    }

    func testTimeBombsCanEndTheGame() throws {
        let cards = (0..<6).map { card("b\($0)", level: nil, kind: .bomb) }
        var settings = classic()
        settings.strikeLimit = 5
        let game = try engine([deck("d", cards: cards)], settings: settings)
        game.explode(on: 0)
        game.explode(on: 0)
        XCTAssertFalse(game.isOver)
        game.explode(on: 0)
        XCTAssertEqual(game.loser, 0)
    }

    // MARK: The House Deck

    private func freshModel() throws -> AppModel {
        let name = "dare.tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return AppModel(defaults: defaults)
    }

    func testHouseCardsMakeADeckYouCanPlay() throws {
        let model = try freshModel()
        let house = ContentStore.houseInfo
        XCTAssertFalse(model.isSelected(house))
        XCTAssertFalse(model.addHouseCard("   "))
        XCTAssertTrue(model.addHouseCard("  Swap seats\nwith @  "))
        XCTAssertEqual(model.prefs.house.map { $0.text }, ["Swap seats with @"])
        XCTAssertEqual(model.content.deck(ContentStore.houseID)?.cards.map { $0.text }, ["Swap seats with {a}"])
        // The first card puts the deck into the game.
        XCTAssertTrue(model.isSelected(house))

        _ = model.addPlayer("Ann")
        _ = model.addPlayer("Bo")
        XCTAssertTrue(model.canPlay)
        model.startGame()
        let game = try XCTUnwrap(model.game)
        XCTAssertEqual(game.deckIDs, [ContentStore.houseID])
        XCTAssertEqual(game.currentText, "Swap seats with Bo")
        model.endGame()

        let id = try XCTUnwrap(model.prefs.house.first?.id)
        model.removeHouseCard(id)
        XCTAssertTrue(model.prefs.house.isEmpty)
        XCTAssertFalse(model.canPlay)
        model.content.setHouse([])
    }

    func testTheHouseDeckHasALimit() throws {
        let model = try freshModel()
        for index in 0..<(AppModel.maxHouseCards + 5) {
            model.addHouseCard("Card \(index)")
        }
        XCTAssertEqual(model.prefs.house.count, AppModel.maxHouseCards)
        let long = String(repeating: "x", count: 500)
        model.removeHouseCard(model.prefs.house[0].id)
        XCTAssertTrue(model.addHouseCard(long))
        XCTAssertEqual(model.prefs.house.last?.text.count, AppModel.maxHouseCardLength)
        model.content.setHouse([])
    }

    func testPlayedCardsAreSavedAndCanBeForgotten() throws {
        let model = try freshModel()
        _ = model.addPlayer("Ann")
        _ = model.addPlayer("Bo")
        let deck = try XCTUnwrap(model.content.manifest.decks.first { $0.mode == .strikes && !$0.adult })
        XCTAssertEqual(model.rememberedCount, 0)
        _ = model.toggle(deck)
        model.startGame()
        let game = try XCTUnwrap(model.game)
        game.complete()
        XCTAssertEqual(model.rememberedCount, 2)
        model.endGame()
        model.forgetPlayedCards()
        XCTAssertEqual(model.rememberedCount, 0)
    }

    func testTheRatingQuestionComesOnceAfterTwoGames() throws {
        let model = try freshModel()
        XCTAssertFalse(model.shouldAskForRating())
        model.gameFinished()
        XCTAssertFalse(model.shouldAskForRating())
        model.gameFinished()
        XCTAssertTrue(model.shouldAskForRating())
        XCTAssertFalse(model.shouldAskForRating())
    }

    // MARK: No Peeking

    private func words(_ count: Int, id: String = "w") -> LoadedDeck {
        deck(id, mode: .guess, cards: (1...count).map {
            card("\(id)-\($0)", level: nil, kind: .word, text: "Word \($0)")
        })
    }

    func testNoPeekingNeedsTwoPlayersAndWords() {
        XCTAssertNil(GuessGame(playerNames: ["Ann"], deck: words(5)))
        XCTAssertNil(GuessGame(playerNames: ["Ann", "Bo"], deck: deck("empty", mode: .guess, cards: [])))
        XCTAssertNotNil(GuessGame(playerNames: ["Ann", "Bo"], deck: words(5)))
    }

    func testNoPeekingScoresATurn() throws {
        let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo"], deck: words(30)))
        XCTAssertEqual(game.phase, .ready)
        // Nothing counts before the turn starts.
        game.mark(correct: true)
        XCTAssertEqual(game.players[0].score, 0)

        game.startTurn()
        XCTAssertEqual(game.phase, .playing)
        XCTAssertFalse(game.word.isEmpty)
        let first = game.word
        game.mark(correct: true)
        XCTAssertNotEqual(game.word, first)
        game.mark(correct: false)
        game.mark(correct: true)
        let onScreen = game.word
        game.endTurn()

        XCTAssertEqual(game.phase, .summary)
        XCTAssertEqual(game.turnScore, 2)
        XCTAssertEqual(game.players[0].score, 2)
        XCTAssertEqual(game.players[0].best, 2)
        // The word that was up when time ran out is listed as missed.
        XCTAssertEqual(game.answers.count, 4)
        XCTAssertEqual(game.answers.last?.word, onScreen)
        XCTAssertEqual(game.answers.last?.correct, false)
        // Nothing counts after time is up either.
        game.mark(correct: true)
        XCTAssertEqual(game.players[0].score, 2)

        // A word nobody saw (time ran out while the last answer was still flashing) is not missed.
        game.next()
        game.startTurn()
        game.mark(correct: true)
        game.endTurn(countShown: false)
        XCTAssertEqual(game.answers.count, 1)
        XCTAssertEqual(game.answers.first?.correct, true)
    }

    func testNoPeekingGivesEveryoneATurnThenRanksThem() throws {
        let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo", "Cy"], deck: words(60)))
        for (index, hits) in [1, 3, 0].enumerated() {
            XCTAssertEqual(game.current, index)
            game.startTurn()
            for _ in 0..<hits {
                game.mark(correct: true)
            }
            game.endTurn()
            XCTAssertEqual(game.isLastTurnOfLap, index == 2)
            XCTAssertFalse(game.isOver)
            game.next()
        }
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.ranking.map { $0.name }, ["Bo", "Ann", "Cy"])
        XCTAssertEqual(game.winners.map { $0.name }, ["Bo"])
        XCTAssertEqual(game.losers.map { $0.name }, ["Cy"])

        // One more round keeps the scores.
        game.anotherLap()
        XCTAssertEqual(game.phase, .ready)
        XCTAssertEqual(game.lap, 2)
        XCTAssertEqual(game.current, 0)
        XCTAssertEqual(game.players[1].score, 3)
        XCTAssertTrue(game.answers.isEmpty)
    }

    func testNoPeekingHasNoLoserWhenEveryoneIsLevel() throws {
        let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo"], deck: words(30)))
        for _ in 0..<2 {
            game.startTurn()
            game.mark(correct: true)
            game.endTurn()
            game.next()
        }
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.winners.count, 2)
        XCTAssertTrue(game.losers.isEmpty)
    }

    func testNoPeekingShowsEveryWordBeforeAnyRepeats() throws {
        let memory = CardMemory()
        let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo"], deck: words(25), memory: memory))
        game.startTurn()
        var shown = [game.word]
        for _ in 0..<24 {
            game.mark(correct: true)
            shown.append(game.word)
        }
        XCTAssertEqual(Set(shown).count, 25)
        XCTAssertEqual(memory.seen.count, 25)
        // The deck is used up: it starts over without stopping the turn.
        game.mark(correct: true)
        XCTAssertFalse(game.word.isEmpty)
        XCTAssertNotEqual(game.word, shown.last)
        XCTAssertEqual(memory.seen.count, 1)
    }

    func testASecondGameOfNoPeekingStartsWithNewWords() throws {
        let memory = CardMemory()
        var rounds: [[String]] = []
        for _ in 0..<2 {
            let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo"], deck: words(40), memory: memory))
            game.startTurn()
            var shown = [game.word]
            for _ in 0..<9 {
                game.mark(correct: false)
                shown.append(game.word)
            }
            rounds.append(shown)
        }
        XCTAssertEqual(rounds[0].count, 10)
        XCTAssertTrue(Set(rounds[0]).isDisjoint(with: rounds[1]))
    }

    func testTheTiltReadingTurnsGravityIntoAnswers() {
        var tilt = TiltReading()
        // Sideways and upright: on a forehead, left edge down.
        tilt.update(x: -1, z: 0)
        XCTAssertEqual(tilt.lean, .level)
        XCTAssertTrue(tilt.onForehead)
        XCTAssertEqual(tilt.side, 1)
        // Tipped toward the floor: a hit.
        tilt.update(x: -0.55, z: 0.8)
        XCTAssertEqual(tilt.lean, .down)
        XCTAssertFalse(tilt.upright)
        // Half way back is not level yet, so it cannot count twice.
        tilt.update(x: -0.85, z: 0.5)
        XCTAssertEqual(tilt.lean, .down)
        tilt.update(x: -1, z: 0.1)
        XCTAssertEqual(tilt.lean, .level)
        // Tipped toward the ceiling: a pass.
        tilt.update(x: -0.55, z: -0.8)
        XCTAssertEqual(tilt.lean, .up)
        // Held the other way round, the words turn the other way.
        tilt.update(x: 1, z: 0)
        XCTAssertEqual(tilt.lean, .level)
        XCTAssertEqual(tilt.side, -1)
        // Held upright the normal way is not on a forehead.
        tilt.update(x: 0, z: -0.2)
        XCTAssertTrue(tilt.upright)
        XCTAssertFalse(tilt.onForehead)
    }

    func testTheTiltReadingMeasuresFromTheWayTheHeadRests() {
        var tilt = TiltReading()
        // A head tipped back: the screen faces up a little. That becomes level for the turn.
        tilt.update(x: -1, z: -0.3)
        XCTAssertEqual(tilt.lean, .level)
        tilt.calibrate(z: -0.3)
        XCTAssertEqual(tilt.rest, -0.3, accuracy: 0.0001)
        // A pass, then back near the resting angle reads level again.
        tilt.update(x: -0.5, z: -0.97)
        XCTAssertEqual(tilt.lean, .up)
        tilt.update(x: -1, z: -0.45)
        XCTAssertEqual(tilt.lean, .level)
        // A nod forward from the same rest is a hit.
        tilt.update(x: -1, z: 0.5)
        XCTAssertEqual(tilt.lean, .down)
        // Measured from straight up, the same head could never get back to level after a pass.
        var stuck = TiltReading()
        stuck.update(x: -1, z: -0.97)
        XCTAssertEqual(stuck.lean, .up)
        stuck.update(x: -1, z: -0.45)
        XCTAssertEqual(stuck.lean, .up)
        // A rest held far back is capped, so a tip can still reach the threshold.
        tilt.calibrate(z: -0.9)
        XCTAssertEqual(tilt.rest, -TiltReading.restLimit, accuracy: 0.0001)
    }

    /// A game of No Peeking where each player guesses `hits` words in their one turn.
    private func peekGame(_ hits: [Int]) throws -> GuessGame {
        let names = ["Ann", "Bo", "Cy", "Di"].prefix(hits.count).map { $0 }
        let game = try XCTUnwrap(GuessGame(playerNames: names, deck: words(80)))
        for count in hits {
            game.startTurn()
            for _ in 0..<count {
                game.mark(correct: true)
            }
            game.endTurn()
            game.next()
        }
        return game
    }

    func testNoPeekingReactsToEachTurn() throws {
        let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo", "Cy"], deck: words(60)))
        XCTAssertEqual(game.turnNumber, 1)
        game.startTurn()
        XCTAssertNotNil(game.turnStarted)
        game.endTurn()
        XCTAssertNil(game.turnStarted)
        XCTAssertEqual(game.turnVerdict, .blank)
        XCTAssertEqual(game.turnPassed, 1)
        game.next()
        // Bo: four, the best turn so far.
        game.startTurn()
        for _ in 0..<4 {
            game.mark(correct: true)
        }
        game.mark(correct: false)
        game.endTurn()
        XCTAssertEqual(game.turnVerdict, .record)
        XCTAssertEqual(game.turnPassed, 2)
        game.next()
        // Cy: two.
        XCTAssertEqual(game.turnNumber, 3)
        game.startTurn()
        game.mark(correct: true)
        game.mark(correct: true)
        game.endTurn()
        XCTAssertEqual(game.turnVerdict, .low)
        XCTAssertEqual(game.turnScores, [0, 4, 2])
        // A big first turn is hot, not a record: there is nothing to beat yet.
        let hot = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo"], deck: words(60)))
        hot.startTurn()
        for _ in 0..<GuessGame.hotTurn {
            hot.mark(correct: true)
        }
        hot.endTurn()
        XCTAssertEqual(hot.turnVerdict, .hot)
        // Every verdict has lines to say.
        for verdict in [GuessGame.TurnVerdict.blank, .low, .good, .hot, .record] {
            XCTAssertGreaterThanOrEqual(ContentStore.shared.lineCount("peek." + verdict.rawValue), 4)
        }
    }

    func testNoPeekingHostCallsTheFinish() throws {
        let last = try peekGame([0, 4, 2])
        XCTAssertTrue(last.isOver)
        XCTAssertEqual(last.finalCue, GuessGame.HostCue(moment: "final.last", values: ["name": "Ann"]))
        XCTAssertEqual(try peekGame([3, 2]).finalCue, GuessGame.HostCue(moment: "final.close", values: ["name": "Ann", "second": "Bo"]))
        XCTAssertEqual(try peekGame([10, 1]).finalCue.moment, "final.blowout")
        XCTAssertEqual(try peekGame([2, 2, 0]).finalCue, GuessGame.HostCue(moment: "final.tie", values: ["name": "Ann & Bo"]))
        XCTAssertEqual(try peekGame([1, 1]).finalCue.moment, "final.everyone")
        for hits in [[0, 4, 2], [3, 2], [10, 1], [2, 2, 0], [1, 1]] {
            let cue = try peekGame(hits).finalCue
            let line = try XCTUnwrap(HostSays(cue.moment, cue.values, salt: "test"), cue.moment)
            XCTAssertFalse(line.contains("{"), line)
        }
    }

    func testNoPeekingCanFinishBetweenTurns() throws {
        let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo", "Cy"], deck: words(60)))
        // Before anyone has played there is nothing to show.
        XCTAssertFalse(game.canFinish)
        game.startTurn()
        game.mark(correct: true)
        // Never in the middle of a turn: the phone is on someone's forehead.
        XCTAssertFalse(game.canFinish)
        game.endTurn()
        XCTAssertTrue(game.canFinish)
        game.finishNow()
        XCTAssertEqual(game.phase, .over)
        XCTAssertFalse(game.canFinish)
        XCTAssertEqual(game.players[0].score, 1)
    }

    func testALightningLapCountsDouble() throws {
        let game = try peekGame([1, 4, 2])
        XCTAssertFalse(game.lightning)
        XCTAssertEqual(game.secondsPerTurn, GuessGame.turnSeconds)
        game.anotherLap(lightning: true)
        XCTAssertTrue(game.lightning)
        XCTAssertEqual(game.secondsPerTurn, GuessGame.lightningSeconds)
        game.startTurn()
        for _ in 0..<3 {
            game.mark(correct: true)
        }
        XCTAssertEqual(game.turnScore, 3)
        XCTAssertEqual(game.turnPoints, 6)
        game.endTurn()
        XCTAssertEqual(game.players[0].score, 7)
        XCTAssertEqual(game.players[0].best, 3)
        XCTAssertEqual(game.turnVerdict, .good)
        for _ in 0..<2 {
            game.next()
            game.startTurn()
            game.endTurn()
        }
        game.next()
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.ranking.first?.name, "Ann")
        // A plain lap goes back to a point a word.
        game.anotherLap()
        XCTAssertFalse(game.lightning)
        XCTAssertEqual(game.pointsPerWord, 1)
    }

    func testNoPeekingDecksShipAndStartTheirOwnGame() throws {
        let content = ContentStore.shared
        let decks = content.manifest.decks.filter { $0.mode == .guess }
        XCTAssertGreaterThanOrEqual(decks.count, 8)
        for info in decks {
            let cards = content.deck(info.id)?.cards ?? []
            XCTAssertGreaterThanOrEqual(cards.count, 80, info.id)
            XCTAssertTrue(cards.allSatisfy { $0.kind == .word && $0.level == nil }, info.id)
            XCTAssertTrue(cards.allSatisfy { $0.text.count <= 36 }, info.id)
            XCTAssertEqual(Set(cards.map { $0.text.lowercased() }).count, cards.count, info.id)
        }
        // The grown-up decks are guessed word for word with a phone on your forehead, so every
        // card is a short thing everyone knows: four words at most, never a whole scene.
        for id in ["peek-adult", "peek-dirty"] {
            let cards = content.deck(id)?.cards ?? []
            XCTAssertGreaterThanOrEqual(cards.count, 120, id)
            for card in cards {
                XCTAssertLessThanOrEqual(card.text.split(separator: " ").count, 4, card.text)
                XCTAssertLessThanOrEqual(card.text.count, 24, card.text)
            }
            let short = cards.filter { $0.text.split(separator: " ").count <= 2 }.count
            XCTAssertGreaterThanOrEqual(short * 10, cards.count * 8, id + ": most cards are one or two words")
        }
        // No word cards in the dare decks, and the other way round.
        for info in content.manifest.decks where info.mode != .guess {
            XCTAssertFalse(content.deck(info.id)?.cards.contains { $0.kind == .word } ?? false, info.id)
        }
        for key in ["guess.title", "guess.ready.go", "guess.step.down", "guess.over.again", "home.words", "kind.word"] {
            XCTAssertNotEqual(content.string(key), key)
        }

        let model = try freshModel()
        _ = model.addPlayer("Ann")
        _ = model.addPlayer("Bo")
        let strikes = try XCTUnwrap(content.manifest.decks.first { $0.mode == .strikes && !$0.adult })
        let peek = try XCTUnwrap(decks.first { !$0.adult })
        _ = model.toggle(strikes)
        XCTAssertFalse(model.isGuessSelection)
        // A No Peeking deck plays on its own: picking it drops the dare deck.
        _ = model.toggle(peek)
        XCTAssertEqual(model.activeSelection, [peek.id])
        XCTAssertTrue(model.isGuessSelection)
        XCTAssertTrue(model.canPlay)
        model.startGame()
        XCTAssertNil(model.game)
        let game = try XCTUnwrap(model.guess)
        XCTAssertEqual(game.deck.id, peek.id)
        game.startTurn()
        XCTAssertEqual(model.rememberedCount, 1)
        model.endGame()
        XCTAssertNil(model.guess)
        // Back to a dare deck, back to the dare game.
        _ = model.toggle(strikes)
        model.startGame()
        XCTAssertNotNil(model.game)
        XCTAssertNil(model.guess)
    }

    // MARK: Party games

    private func act<A: Encodable>(_ rules: PartyRules, _ action: A, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private let topics = [
        BlendTopic(name: "Fruit", words: ["Apple", "Pear", "Plum", "Kiwi", "Lime", "Fig", "Date", "Peach", "Mango"]),
        BlendTopic(name: "Tools", words: ["Hammer", "Saw", "Drill", "Wrench", "Level", "Chisel", "Clamp", "File", "Rake"]),
    ]

    func testThePartyFilesShip() throws {
        let content = ContentStore.shared
        let blend = try XCTUnwrap(content.partyFile("blend", as: BlendFile.self))
        XCTAssertGreaterThanOrEqual(blend.topics.count, 20)
        XCTAssertTrue(blend.topics.allSatisfy { $0.words.count >= 10 })
        let links = try XCTUnwrap(content.partyFile("links", as: WordList.self))
        XCTAssertGreaterThanOrEqual(Set(links.words).count, 200)
        let punch = try XCTUnwrap(content.partyFile("punch", as: PromptList.self))
        XCTAssertGreaterThanOrEqual(punch.prompts.count, 100)
        XCTAssertTrue(punch.prompts.allSatisfy { $0.contains("____") })
        let questions = try XCTUnwrap(content.partyFile("whosaid", as: PromptList.self))
        XCTAssertGreaterThanOrEqual(questions.prompts.count, 80)
        let trivia = try XCTUnwrap(content.partyFile("buzz", as: TriviaFile.self))
        XCTAssertGreaterThanOrEqual(trivia.questions.count, 120)
        XCTAssertTrue(trivia.questions.allSatisfy { Set($0.a).count == 4 && (0..<4).contains($0.c) })
        let scales = try XCTUnwrap(content.partyFile("vibe", as: VibeFile.self))
        XCTAssertGreaterThanOrEqual(scales.scales.count, 50)
        let doodles = try XCTUnwrap(content.partyFile("doodle", as: PromptList.self))
        XCTAssertGreaterThanOrEqual(doodles.prompts.count, 100)
        XCTAssertTrue(doodles.prompts.allSatisfy { $0.count <= DoodleRules.maxText })
        let ideas = try XCTUnwrap(content.partyFile("fib", as: PromptList.self))
        XCTAssertGreaterThanOrEqual(ideas.prompts.count, 30)

        // The grown-up content for Wild heat.
        XCTAssertGreaterThanOrEqual(blend.wild?.count ?? 0, 8)
        XCTAssertTrue((blend.wild ?? []).allSatisfy { $0.words.count >= 10 && Set($0.words).count == $0.words.count })
        XCTAssertGreaterThanOrEqual(links.wild?.count ?? 0, 60)
        XCTAssertTrue((links.wild ?? []).allSatisfy { !$0.contains(" ") && !links.words.contains($0) })
        XCTAssertGreaterThanOrEqual(punch.wild?.count ?? 0, 60)
        XCTAssertTrue((punch.wild ?? []).allSatisfy { $0.contains("____") })
        XCTAssertGreaterThanOrEqual(questions.wild?.count ?? 0, 40)
        XCTAssertGreaterThanOrEqual(trivia.wild?.count ?? 0, 30)
        XCTAssertTrue((trivia.wild ?? []).allSatisfy { Set($0.a).count == 4 && (0..<4).contains($0.c) })
        XCTAssertGreaterThanOrEqual(scales.wild?.count ?? 0, 30)
        XCTAssertGreaterThanOrEqual(doodles.wild?.count ?? 0, 40)
        XCTAssertTrue((doodles.wild ?? []).allSatisfy { $0.count <= DoodleRules.maxText })
        XCTAssertGreaterThanOrEqual(ideas.wild?.count ?? 0, 25)
        let wild = PartySettings(wild: 0.8)
        for game in PartyGame.allCases {
            let names = (0..<game.minPlayers).map { "P\($0)" }
            XCTAssertNotNil(game.makeRules(players: names, content: content, settings: wild), game.rawValue)
        }
        for game in PartyGame.allCases {
            let names = (0..<game.minPlayers).map { "P\($0)" }
            XCTAssertNotNil(game.makeRules(players: names, content: content), game.rawValue)
            XCTAssertNil(game.makeRules(players: Array(names.dropLast()), content: content), game.rawValue)
            for key in ["title", "tagline", "how1", "how2", "how3"] {
                XCTAssertNotEqual(L("party.\(game.rawValue).\(key)"), "party.\(game.rawValue).\(key)")
            }
        }
    }

    func testHeatSetsHowWildThePartyGamesGet() throws {
        let normal = (0..<100).map { "n\($0)" }
        let wild = (0..<40).map { "w\($0)" }
        XCTAssertEqual(WildMix.mix(normal, wild, share: 0), normal)
        XCTAssertEqual(WildMix.mix(normal, nil, share: 0.8), normal)
        let some = WildMix.mix(normal, wild, share: 0.3)
        let share = Double(some.filter { $0.hasPrefix("w") }.count) / Double(some.count)
        XCTAssertEqual(share, 0.3, accuracy: 0.03)
        let most = WildMix.mix(normal, wild, share: 0.8)
        XCTAssertEqual(most.filter { $0.hasPrefix("w") }.count, 40)
        XCTAssertEqual(Double(most.filter { $0.hasPrefix("w") }.count) / Double(most.count), 0.8, accuracy: 0.03)

        // No wild content until someone confirms they're 18, and Wild heat asks first.
        let model = try freshModel()
        model.prefs.heat = .wild
        XCTAssertEqual(model.wildShare, 0)
        model.prefs.heat = .classic
        XCTAssertEqual(model.setHeat(.wild), .needsAgeCheck)
        XCTAssertEqual(model.prefs.heat, .classic)
        model.confirmAdult()
        XCTAssertEqual(model.setHeat(.wild), .changed)
        XCTAssertGreaterThan(model.partySettings.wild, 0.5)
        XCTAssertEqual(model.setHeat(.chill), .changed)
        XCTAssertEqual(model.partySettings.wild, 0)
        // Classic keeps the party games clean too: adult rounds only at Heat Up and Wild.
        XCTAssertEqual(model.setHeat(.classic), .changed)
        XCTAssertEqual(model.partySettings.wild, 0)

        // A room from an older phone, with no heat in it, still reads.
        let old = try JSONDecoder().decode(PartySettings.self, from: Data(#"{"undercover":true}"#.utf8))
        XCTAssertTrue(old.undercover)
        XCTAssertEqual(old.wild, 0)
    }

    func testBlendInCatchesTheFaker() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        let faker = rules.faker
        XCTAssertEqual(rules.phase, .reveal)
        // Everyone but the Faker sees the word; the Faker sees only the topic.
        for seat in 0..<4 {
            let view = rules.view(for: seat)
            XCTAssertEqual(view.isFaker, seat == faker)
            XCTAssertEqual(view.word == nil, seat == faker)
        }
        XCTAssertNil(rules.view(for: PartySeat.table).word)
        for seat in 0..<4 {
            XCTAssertTrue(rules.isWaiting(for: seat))
            act(rules, BlendRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .clues)
        // Only the host moves the game on.
        act(rules, BlendRules.Action.startVote, from: 2)
        XCTAssertEqual(rules.phase, .clues)
        act(rules, BlendRules.Action.startVote, from: 0)
        XCTAssertEqual(rules.phase, .vote)
        for seat in 0..<4 where seat != faker {
            act(rules, BlendRules.Action.vote(seat), from: seat)
            XCTAssertEqual(rules.votes[seat], nil, "nobody votes for themselves")
            act(rules, BlendRules.Action.vote(faker), from: seat)
        }
        act(rules, BlendRules.Action.vote((faker + 1) % 4), from: faker)
        // Caught: the Faker gets one guess.
        XCTAssertEqual(rules.phase, .guess)
        let options = rules.view(for: faker).options
        XCTAssertEqual(options.count, 8)
        XCTAssertTrue(options.contains(rules.secret))
        XCTAssertTrue(rules.view(for: (faker + 1) % 4).options.isEmpty)
        let wrong = try XCTUnwrap(options.first { $0 != rules.secret })
        act(rules, BlendRules.Action.guess(wrong), from: faker)
        XCTAssertEqual(rules.phase, .result)
        for seat in 0..<4 {
            XCTAssertEqual(rules.scores[seat], seat == faker ? 0 : 1)
        }
        XCTAssertEqual(rules.view(for: 0).secret, rules.secret)
        act(rules, BlendRules.Action.next, from: 0)
        XCTAssertEqual(rules.round, 2)
        XCTAssertEqual(rules.phase, .reveal)
    }

    func testBlendInFakerScoresByEscapingOrGuessing() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: topics))
        let faker = rules.faker
        for seat in 0..<3 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        // The group picks the wrong person.
        let innocent = (faker + 1) % 3
        let third = (faker + 2) % 3
        act(rules, BlendRules.Action.vote(innocent), from: faker)
        act(rules, BlendRules.Action.vote(innocent), from: third)
        act(rules, BlendRules.Action.vote(third), from: innocent)
        XCTAssertEqual(rules.phase, .result)
        XCTAssertEqual(rules.scores[faker], BlendRules.escapePoints)
        XCTAssertEqual(rules.view(for: 0).verdict, .imposters)

        // A caught Faker who guesses the word wins the round too, and catching them scores nothing.
        act(rules, BlendRules.Action.next, from: 0)
        let second = rules.faker
        for seat in 0..<3 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        for seat in 0..<3 where seat != second {
            act(rules, BlendRules.Action.vote(second), from: seat)
        }
        act(rules, BlendRules.Action.vote((second + 1) % 3), from: second)
        act(rules, BlendRules.Action.guess(rules.secret), from: second)
        XCTAssertEqual(rules.view(for: 0).caught, true)
        let before = second == faker ? BlendRules.escapePoints : 0
        XCTAssertEqual(rules.scores[second], before + BlendRules.stealPoints)
        let stolen = rules.view(for: 0)
        XCTAssertEqual(stolen.verdict, .imposters)
        XCTAssertTrue(stolen.stole)
        XCTAssertEqual(stolen.gains.map(\.seat), [second], "only the Imposter scores when they guess the word")
        XCTAssertGreaterThan(BlendRules.escapePoints, BlendRules.stealPoints)
        XCTAssertGreaterThan(BlendRules.stealPoints, BlendRules.findPoints)
    }

    func testADroppedPhoneDoesNotCostTheImposterTheRound() throws {
        // On everyone's phone, a phone that drops out is still a person in the room.
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        let faker = rules.faker
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        rules.setAway(faker, true)
        XCTAssertTrue(rules.view(for: (faker + 1) % 4).ballot.contains(faker), "still on the ballot")
        for seat in 0..<4 where seat != faker {
            act(rules, BlendRules.Action.vote(faker), from: seat)
        }
        // Caught while their phone is away: the guess stays open instead of being thrown away.
        XCTAssertEqual(rules.phase, .guess)
        rules.setAway(faker, false)
        XCTAssertFalse(rules.view(for: faker).options.isEmpty)
        act(rules, BlendRules.Action.guess(rules.secret), from: faker)
        XCTAssertEqual(rules.phase, .result)
        XCTAssertEqual(rules.scores[faker], BlendRules.stealPoints)
        XCTAssertEqual(rules.view(for: 0).verdict, .imposters)

        // A dropped Imposter nobody votes out still wins the round.
        act(rules, BlendRules.Action.next, from: 0)
        let second = rules.faker
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        let before = rules.scores[second]
        rules.setAway(second, true)
        act(rules, BlendRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .result)
        XCTAssertEqual(rules.scores[second], before + BlendRules.escapePoints)

        // On one phone, sitting out still takes a player off the ballot.
        let pass = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics, onePhone: true))
        let stays = (pass.faker + 1) % 4
        pass.setAway(stays, true)
        XCTAssertFalse(pass.view(for: PartySeat.table).ballot.contains(stays))

        // The room wins when the Imposter is caught and misses the word.
        let lost = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        let caught = lost.faker
        for seat in 0..<4 {
            act(lost, BlendRules.Action.seen, from: seat)
        }
        act(lost, BlendRules.Action.startVote, from: 0)
        for seat in 0..<4 {
            act(lost, BlendRules.Action.vote(seat == caught ? (caught + 1) % 4 : caught), from: seat)
        }
        act(lost, BlendRules.Action.guess("not it"), from: caught)
        XCTAssertEqual(lost.view(for: 0).verdict, .room)
        for key in ["blend.win.imposter", "blend.win.imposters", "blend.win.room", "blend.win.split",
                    "blend.won.escaped", "blend.won.stole", "blend.won.room"] {
            XCTAssertFalse(L(key).hasPrefix("blend."), key)
        }
    }

    func testBlendInDoesNotWaitForAPhoneThatLeft() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: topics))
        act(rules, BlendRules.Action.seen, from: 0)
        act(rules, BlendRules.Action.seen, from: 1)
        XCTAssertEqual(rules.phase, .reveal)
        rules.setAway(2, true)
        XCTAssertEqual(rules.phase, .clues)
        XCTAssertFalse(rules.isWaiting(for: 2))
        // Someone who left is off the ballot and out of the speaking order.
        let view = rules.view(for: 0)
        XCTAssertEqual(view.voters.first { $0.seat == 2 }?.away, true)
        XCTAssertFalse(view.order.contains("Cy"))
        XCTAssertEqual(view.order.first, view.starter)
    }

    func testBlendInClockMovesEveryStepOnOnce() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        let faker = rules.faker
        let innocent = (faker + 1) % 4
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .clues)
        // The turn ring: the starter speaks first, on a short clock.
        let clues = rules.view(for: PartySeat.table)
        XCTAssertEqual(clues.order.count, 4)
        XCTAssertEqual(clues.order.first, clues.starter)
        XCTAssertEqual(clues.speaker, clues.starter)
        XCTAssertEqual(clues.timeLimit, BlendRules.speakSeconds)
        let first = try XCTUnwrap(rules.speaking)
        XCTAssertTrue(rules.view(for: first).myTurn)
        XCTAssertFalse(rules.isWaiting(for: first), "a turn to speak never takes the phone on its own")
        // Only the host calls time, and only for the clock that is running.
        act(rules, BlendRules.Action.timeUp(step: clues.step, clock: clues.clock), from: 2)
        XCTAssertEqual(rules.speaking, first)
        act(rules, BlendRules.Action.timeUp(step: clues.step, clock: clues.clock - 1), from: 0)
        XCTAssertEqual(rules.speaking, first)
        // The speaker says their word. A second tap for the same turn skips nobody.
        let spoke = BlendRules.Action.spoke(clock: clues.clock)
        act(rules, spoke, from: first)
        let second = rules.speaking
        XCTAssertNotNil(second)
        XCTAssertNotEqual(second, first)
        act(rules, spoke, from: first)
        XCTAssertEqual(rules.speaking, second)
        // Someone else can't end a turn, but the clock can, and so can the host.
        let bystander: Int = try XCTUnwrap(([1, 2, 3] as [Int]).first(where: { $0 != rules.speaking }))
        act(rules, BlendRules.Action.spoke(clock: rules.clock), from: bystander)
        XCTAssertEqual(rules.speaking, second)
        let turn = rules.view(for: PartySeat.table)
        act(rules, BlendRules.Action.timeUp(step: turn.step, clock: turn.clock), from: 0)
        XCTAssertNotEqual(rules.speaking, second)
        act(rules, BlendRules.Action.spoke(clock: rules.clock), from: 0)
        XCTAssertNotNil(rules.speaking)
        act(rules, BlendRules.Action.spoke(clock: rules.clock), from: 0)
        XCTAssertNil(rules.speaking, "everyone has spoken")
        // Then the room talks it over, on a longer clock.
        let debate = rules.view(for: PartySeat.table)
        XCTAssertEqual(debate.phase, .clues)
        XCTAssertNil(debate.speaker)
        XCTAssertEqual(debate.timeLimit, BlendRules.debateSeconds(players: 4))
        // Another lap starts the ring again, and the talk's clock no longer counts.
        act(rules, BlendRules.Action.anotherLap, from: 0)
        let lap = rules.view(for: PartySeat.table)
        XCTAssertEqual(lap.lap, 2)
        XCTAssertEqual(lap.speaker, lap.order.first)
        act(rules, BlendRules.Action.timeUp(step: debate.step, clock: debate.clock), from: 0)
        XCTAssertEqual(rules.speaking.map { rules.players[$0] }, lap.speaker)
        for _ in 0..<4 {
            act(rules, BlendRules.Action.spoke(clock: rules.clock), from: 0)
        }
        XCTAssertNil(rules.speaking)
        // When the talk runs out, the vote opens by itself.
        let talk = rules.view(for: PartySeat.table)
        act(rules, BlendRules.Action.timeUp(step: talk.step, clock: talk.clock), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        // Time runs out on the vote with one vote in: it still counts.
        let voting = rules.view(for: PartySeat.table)
        XCTAssertEqual(voting.timeLimit, BlendRules.voteSeconds)
        act(rules, BlendRules.Action.vote(faker), from: innocent)
        act(rules, BlendRules.Action.timeUp(step: voting.step, clock: voting.clock), from: 0)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.caughtSeat, faker)
        // The caught Imposter runs out of time to guess: the round ends, once.
        let guessing = rules.view(for: PartySeat.table)
        XCTAssertEqual(guessing.timeLimit, BlendRules.guessSeconds)
        let late = BlendRules.Action.timeUp(step: guessing.step, clock: guessing.clock)
        act(rules, late, from: 0)
        XCTAssertEqual(rules.phase, .result)
        act(rules, late, from: 0)
        XCTAssertEqual(rules.phase, .result)
        XCTAssertEqual(rules.scores[innocent], BlendRules.findPoints)
        XCTAssertEqual(rules.scores[faker], 0)
        let result = rules.view(for: innocent)
        XCTAssertEqual(result.gains.map(\.seat), [innocent])
        XCTAssertEqual(result.gains.first?.reason, .found)
        XCTAssertEqual(result.fakerGuess, "")
        XCTAssertFalse(result.stole)
        XCTAssertEqual(result.timeLimit, 0)
    }

    func testBlendInOnOnePhoneIsNeverTimed() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: topics, onePhone: true))
        XCTAssertEqual(rules.stepTitle(for: 0), L("blend.step.card"))
        for seat in 0..<3 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
        act(rules, BlendRules.Action.startVote, from: PartySeat.table)
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
        XCTAssertEqual(rules.stepTitle(for: 0), L("blend.step.vote"))
        XCTAssertNotEqual(L("blend.step.vote"), "blend.step.vote")
    }

    func testBlendInExplainsHowTheVoteWent() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        func startVoting() {
            for seat in 0..<4 {
                act(rules, BlendRules.Action.seen, from: seat)
            }
            act(rules, BlendRules.Action.startVote, from: 0)
        }

        // The room throws out someone who knew the word.
        startVoting()
        let first = rules.faker
        let out = (first + 1) % 4
        act(rules, BlendRules.Action.vote(out), from: first)
        act(rules, BlendRules.Action.vote(out), from: (first + 2) % 4)
        act(rules, BlendRules.Action.vote(out), from: (first + 3) % 4)
        act(rules, BlendRules.Action.vote((first + 2) % 4), from: out)
        XCTAssertEqual(rules.phase, .result)
        let wrong = rules.view(for: PartySeat.table)
        XCTAssertEqual(wrong.outName, rules.players[out])
        XCTAssertFalse(wrong.tie)
        XCTAssertFalse(wrong.noVotes)
        XCTAssertEqual(wrong.gains.map(\.seat), [first])
        XCTAssertEqual(wrong.gains.first?.points, BlendRules.escapePoints)
        XCTAssertEqual(wrong.gains.first?.reason, .escaped)

        // A split vote: nobody is out, the Imposter escapes, and votes for them still score.
        act(rules, BlendRules.Action.next, from: 0)
        XCTAssertNotEqual(rules.faker, first, "everyone gets a turn as the Imposter before anyone goes twice")
        startVoting()
        let second = rules.faker
        let other = (second + 1) % 4
        let r = (second + 2) % 4
        let s = (second + 3) % 4
        act(rules, BlendRules.Action.vote(second), from: r)
        act(rules, BlendRules.Action.vote(second), from: s)
        act(rules, BlendRules.Action.vote(r), from: second)
        act(rules, BlendRules.Action.vote(r), from: other)
        XCTAssertEqual(rules.phase, .result)
        let tied = rules.view(for: PartySeat.table)
        XCTAssertTrue(tied.tie)
        XCTAssertFalse(tied.caught)
        XCTAssertNil(tied.outName)
        XCTAssertEqual(Set(tied.gains.map(\.seat)), Set([second, r, s]))

        // Nobody votes and the host moves on: the Imposter walks.
        act(rules, BlendRules.Action.next, from: 0)
        startVoting()
        let step = rules.step
        act(rules, BlendRules.Action.skipWaiting(step: step - 1), from: 0)
        XCTAssertEqual(rules.phase, .vote, "a skip sent for an earlier step is ignored")
        act(rules, BlendRules.Action.skipWaiting(step: step), from: 0)
        XCTAssertEqual(rules.phase, .result)
        let silent = rules.view(for: PartySeat.table)
        XCTAssertTrue(silent.noVotes)
        XCTAssertEqual(silent.gains.map(\.reason), [.escaped])
    }

    func testBlendInPlaysAFixedGameWithCaseFiles() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: topics))
        XCTAssertEqual(rules.rounds, 5)
        XCTAssertEqual(BlendRules.rounds(players: 8), 8)
        XCTAssertEqual(BlendRules.rounds(players: 10), 6)
        XCTAssertEqual(BlendRules.rounds(players: 18), 5)
        var imposters: [Int] = []
        var expected = 0
        for number in 1...rules.rounds {
            XCTAssertEqual(rules.round, number)
            XCTAssertEqual(rules.view(for: 0).rounds, rules.rounds)
            XCTAssertEqual(rules.isFinal, number == rules.rounds)
            imposters.append(rules.faker)
            // Nobody votes, so every Imposter gets away. The final round counts double.
            expected += rules.fakers.count * BlendRules.escapePoints * (rules.isFinal ? BlendRules.finalTimes : 1)
            for seat in 0..<3 {
                act(rules, BlendRules.Action.seen, from: seat)
            }
            act(rules, BlendRules.Action.startVote, from: 0)
            act(rules, BlendRules.Action.skipWaiting(step: rules.step), from: 0)
            XCTAssertEqual(rules.phase, .result)
            act(rules, BlendRules.Action.next, from: 0)
        }
        XCTAssertEqual(Set(imposters.prefix(3)), Set([0, 1, 2]), "everyone is the Imposter once before anyone goes twice")
        XCTAssertEqual(rules.phase, .over)
        let over = rules.view(for: 0)
        XCTAssertEqual(over.awards.first?.kind, "escapes")
        XCTAssertEqual(over.scores.map(\.score).reduce(0, +), expected)
        act(rules, BlendRules.Action.again, from: 0)
        XCTAssertEqual(rules.round, 1)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertTrue(rules.scores.allSatisfy { $0 == 0 })
        XCTAssertTrue(rules.view(for: 0).awards.isEmpty)
    }

    func testBlendInFinalRoundIsDoubleAgent() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        XCTAssertFalse(rules.view(for: 0).double)
        // Nobody is not on the ballot before the final round.
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        act(rules, BlendRules.Action.vote(BlendRules.nobody), from: 1)
        XCTAssertNil(rules.votes[1])
        act(rules, BlendRules.Action.skipWaiting(step: rules.step), from: 0)
        for _ in 1..<rules.rounds {
            act(rules, BlendRules.Action.next, from: 0)
            if rules.isFinal {
                break
            }
            for seat in 0..<4 {
                act(rules, BlendRules.Action.seen, from: seat)
            }
            act(rules, BlendRules.Action.startVote, from: 0)
            act(rules, BlendRules.Action.skipWaiting(step: rules.step), from: 0)
        }
        XCTAssertEqual(rules.round, rules.rounds)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertLessThanOrEqual(rules.fakers.count, 2)
        // Nobody is told how many Imposters there are, not even the Imposters.
        for seat in [PartySeat.table, 0, 1, 2, 3] {
            let view = rules.view(for: seat)
            XCTAssertTrue(view.double)
            XCTAssertEqual(view.imposters, 0)
        }
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        let fakers = rules.fakers
        let innocents = (0..<4).filter { !fakers.contains($0) }
        for seat in innocents {
            act(rules, BlendRules.Action.vote(BlendRules.nobody), from: seat)
        }
        for seat in fakers {
            act(rules, BlendRules.Action.vote(innocents[0]), from: seat)
        }
        XCTAssertEqual(rules.phase, .result)
        let result = rules.view(for: PartySeat.table)
        XCTAssertEqual(result.imposters, fakers.count)
        XCTAssertEqual(result.voters.first { $0.seat == innocents[0] }?.target, BlendRules.nobody)
        if fakers.isEmpty {
            // No Imposter, and the room said so: everyone scores, doubled.
            XCTAssertTrue(result.calledNobody)
            XCTAssertEqual(Set(result.gains.map(\.seat)), Set(0..<4))
            XCTAssertTrue(result.gains.allSatisfy { $0.reason == .cleared && $0.points == BlendRules.findPoints * BlendRules.finalTimes })
        } else {
            // There was one after all: every Imposter got away, for double points.
            XCTAssertEqual(result.gains.map(\.seat), fakers)
            XCTAssertTrue(result.gains.allSatisfy { $0.reason == .escaped && $0.points == BlendRules.escapePoints * BlendRules.finalTimes })
        }
        act(rules, BlendRules.Action.next, from: 0)
        XCTAssertEqual(rules.phase, .over)
    }

    func testBlendInHelpsOnlyTheImposterAndSkipsASpeakerWhoLeft() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        let faker = rules.faker
        let hints = rules.view(for: faker).hints
        XCTAssertFalse(hints.isEmpty)
        XCTAssertFalse(hints.contains(rules.secret), "a hint is never the secret")
        for seat in 0..<4 where seat != faker {
            XCTAssertTrue(rules.view(for: seat).hints.isEmpty)
        }
        XCTAssertTrue(rules.view(for: PartySeat.table).hints.isEmpty)
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        // The speaker drops out: the next one is up, and the ring no longer shows them.
        let first = try XCTUnwrap(rules.speaking)
        rules.setAway(first, true)
        XCTAssertNotNil(rules.speaking)
        XCTAssertNotEqual(rules.speaking, first)
        XCTAssertFalse(rules.view(for: PartySeat.table).order.contains(rules.players[first]))
        // After the vote the hints are gone.
        act(rules, BlendRules.Action.startVote, from: 0)
        XCTAssertTrue(rules.view(for: faker).hints.isEmpty)
    }

    func testBlendInHostCanFinishWheneverTheyWant() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        XCTAssertTrue(rules.canFinish, "even before anyone has seen a card")
        // Round one: nobody votes, so the Imposter gets away and scores.
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        act(rules, BlendRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .result)
        let banked = rules.scores
        XCTAssertEqual(banked.reduce(0, +), BlendRules.escapePoints)
        // Round two is cut off mid vote: its votes never score.
        act(rules, BlendRules.Action.next, from: 0)
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        let faker = rules.faker
        let innocent = (faker + 1) % 4
        act(rules, BlendRules.Action.vote(faker), from: innocent)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.canFinish)
        XCTAssertEqual(rules.scores, banked, "the unfinished round scores nothing")
        let over = rules.view(for: PartySeat.table)
        XCTAssertEqual(over.timeLimit, 0)
        XCTAssertEqual(over.scores.first?.score, BlendRules.escapePoints)
        XCTAssertEqual(over.awards.first?.kind, "escapes")
        // Finishing twice changes nothing, and Play again starts fresh.
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        act(rules, BlendRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.round, 1)
        // Finishing from a finished round keeps that round's points.
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        act(rules, BlendRules.Action.skipWaiting(step: rules.step), from: 0)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores.reduce(0, +), BlendRules.escapePoints)
    }

    func testTheHostHasBlendInLinesForEveryStep() throws {
        let content = ContentStore.shared
        let host = try XCTUnwrap(content.partyFile("host", as: [String: [String]].self))
        let moments = [
            "blend.cards", "blend.clues", "blend.debate", "blend.voting", "blend.guessing",
            "blend.escaped.silent", "blend.escaped.wrong", "blend.double", "blend.none.called", "blend.none.fooled",
        ]
        let values = ["name": "Ann", "out": "Bo", "word": "Pear"]
        for moment in moments {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
            for salt in ["1", "2", "3", "4", "5", "6"] {
                let line = try XCTUnwrap(HostSays(moment, values, salt: salt), moment)
                XCTAssertFalse(line.contains("{"), line)
            }
        }
        for key in ["blend.gain.found", "blend.gain.cleared", "blend.gain.escaped", "blend.gain.stole",
                    "blend.award.escapes", "blend.award.steals", "blend.award.finds", "blend.award.suspect"] {
            XCTAssertNotEqual(L(key), key)
        }
    }

    func testAfterDarkDealsTheRightRoles() throws {
        for (count, devils) in [(5, 1), (6, 1), (7, 2), (9, 2), (10, 3), (12, 3)] {
            let rules = try XCTUnwrap(NightRules(players: (0..<count).map { "P\($0)" }))
            XCTAssertEqual(rules.roles.filter { $0 == .devil }.count, devils)
            XCTAssertEqual(rules.roles.filter { $0 == .snoop }.count, 1)
            XCTAssertEqual(rules.roles.filter { $0 == .angel }.count, 1)
            XCTAssertEqual(rules.roles.filter { $0 == .crasher }.count, count >= 7 ? 1 : 0)
        }
        XCTAssertNil(NightRules(players: ["A", "B", "C", "D"]))
    }

    /// Plays one night: the Devils pick `victim`, the Angel protects `protect`. Every role confirms its pick.
    private func playNight(_ rules: NightRules, victim: Int, protect: Int) {
        for seat in rules.players.indices where rules.alive[seat] {
            switch rules.roles[seat] {
            case .devil:
                act(rules, NightRules.Action.pick(victim), from: seat)
            case .angel:
                act(rules, NightRules.Action.pick(protect), from: seat)
            case .snoop:
                let devil = rules.roles.firstIndex(of: .devil) ?? 0
                act(rules, NightRules.Action.pick(devil == seat ? victim : devil), from: seat)
                XCTAssertEqual(rules.view(for: seat).snoopedDevil, devil != seat)
            default:
                let other = rules.players.indices.first { $0 != seat && rules.alive[$0] } ?? 0
                act(rules, NightRules.Action.pick(other), from: seat)
            }
            act(rules, NightRules.Action.ack, from: seat)
        }
    }

    func testMafiaEveryRoleConfirmsSoTheDetectiveDoesNotStandOut() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let snoop = try XCTUnwrap(rules.roles.firstIndex(of: .snoop))
        let guest = try XCTUnwrap(rules.roles.firstIndex(of: .guest))
        // At night nobody's name is on the waiting list, only a head count.
        XCTAssertTrue(rules.view(for: guest).waitingFor.isEmpty)
        XCTAssertEqual(rules.view(for: guest).nightLeft, 5)
        // A Civilian who picked still has to confirm, just like the Detective.
        act(rules, NightRules.Action.pick(devil), from: guest)
        XCTAssertTrue(rules.isWaiting(for: guest))
        XCTAssertFalse(rules.view(for: guest).acted)
        XCTAssertEqual(rules.view(for: guest).votedFor, rules.players[devil])
        act(rules, NightRules.Action.ack, from: guest)
        XCTAssertFalse(rules.isWaiting(for: guest))
        XCTAssertEqual(rules.view(for: guest).nightLeft, 4)
        // The bots confirm for every role too.
        let picked = rules.view(for: devil)
        XCTAssertNotNil(NightRules.bot(picked))
        act(rules, NightRules.Action.pick(guest), from: devil)
        XCTAssertEqual(NightRules.bot(rules.view(for: devil)), .ack)
        // The Detective's answer stays in their notes after the night.
        act(rules, NightRules.Action.pick(devil), from: snoop)
        XCTAssertTrue(rules.view(for: snoop).findings.isEmpty)
        act(rules, NightRules.Action.ack, from: snoop)
        XCTAssertEqual(rules.view(for: snoop).findings.count, 1)
        act(rules, NightRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertEqual(rules.view(for: snoop).findings.count, 1)
        XCTAssertTrue(rules.view(for: guest).findings.isEmpty)
        // Everyone knows the lineup.
        XCTAssertEqual(rules.view(for: guest).mafia, 1)
        XCTAssertFalse(rules.view(for: guest).jester)
    }

    func testMafiaSaysWhyNobodyIsOut() throws {
        func dayOne() throws -> NightRules {
            let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
            for seat in 0..<5 {
                act(rules, NightRules.Action.seen, from: seat)
            }
            let angel = try XCTUnwrap(rules.roles.firstIndex(of: .angel))
            playNight(rules, victim: angel, protect: angel)
            XCTAssertEqual(rules.phase, .morning)
            XCTAssertEqual(rules.view(for: 0).news?.byVote, false)
            act(rules, NightRules.Action.startVote, from: 0)
            return rules
        }

        // More votes for nobody than for anyone.
        let nobody = try dayOne()
        act(nobody, NightRules.Action.pick(1), from: 0)
        for seat in 1..<5 {
            act(nobody, NightRules.Action.skip, from: seat)
        }
        XCTAssertEqual(nobody.phase, .verdict)
        XCTAssertEqual(nobody.view(for: 0).news?.noneReason, .nobody)
        XCTAssertEqual(nobody.view(for: 0).news?.byVote, true)
        XCTAssertEqual(nobody.view(for: 0).nobodyVotes, 4)

        // Two names share the top of the vote.
        let tie = try dayOne()
        act(tie, NightRules.Action.pick(1), from: 0)
        act(tie, NightRules.Action.pick(1), from: 2)
        act(tie, NightRules.Action.pick(0), from: 1)
        act(tie, NightRules.Action.pick(0), from: 3)
        act(tie, NightRules.Action.skip, from: 4)
        XCTAssertEqual(tie.phase, .verdict)
        XCTAssertEqual(tie.view(for: 0).news?.noneReason, .tie)
        XCTAssertTrue(tie.alive.allSatisfy { $0 })

        // The host moves on before anyone votes.
        let silent = try dayOne()
        act(silent, NightRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(silent.phase, .verdict)
        XCTAssertEqual(silent.view(for: 0).news?.noneReason, .noVotes)
    }

    func testAfterDarkNightAndVote() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .night)
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let angel = try XCTUnwrap(rules.roles.firstIndex(of: .angel))
        let guest = try XCTUnwrap(rules.roles.firstIndex(of: .guest))
        // Devils see each other only; nobody else sees a role.
        XCTAssertNil(rules.view(for: guest).seats[devil].role)
        XCTAssertEqual(rules.view(for: devil).seats[devil].role, .devil)
        // A Devil cannot pick a Devil.
        XCTAssertFalse(rules.view(for: devil).choices.contains(devil))

        // The Angel saves the Devils' pick.
        playNight(rules, victim: guest, protect: guest)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertTrue(rules.alive.allSatisfy { $0 })
        XCTAssertEqual(rules.view(for: 0).news?.saved, true)
        // The Angel cannot protect the same person two nights running.
        act(rules, NightRules.Action.startVote, from: 0)
        for seat in 0..<5 {
            act(rules, NightRules.Action.skip, from: seat)
        }
        XCTAssertEqual(rules.phase, .verdict)
        XCTAssertTrue(rules.alive.allSatisfy { $0 })
        act(rules, NightRules.Action.nextNight, from: 0)
        XCTAssertEqual(rules.day, 2)
        XCTAssertFalse(rules.view(for: angel).choices.contains(guest))

        // Night two: the guest goes home.
        playNight(rules, victim: guest, protect: angel)
        XCTAssertFalse(rules.alive[guest])
        XCTAssertEqual(rules.view(for: 0).news?.out, rules.players[guest])
        XCTAssertEqual(rules.view(for: 0).seats[guest].role, .guest)
        XCTAssertFalse(rules.isWaiting(for: guest))

        // Everyone votes the Devil out and the guests win.
        act(rules, NightRules.Action.startVote, from: 0)
        for seat in 0..<5 where rules.alive[seat] {
            act(rules, NightRules.Action.pick(seat == devil ? (devil + 1) % 5 == guest ? (devil + 2) % 5 : (devil + 1) % 5 : devil), from: seat)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .guests)
        XCTAssertNotNil(rules.view(for: guest).seats[devil].role)
        act(rules, NightRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertTrue(rules.alive.allSatisfy { $0 })
    }

    func testAfterDarkDevilsWinWhenTheyMatchEveryoneElse() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let angel = try XCTUnwrap(rules.roles.firstIndex(of: .angel))
        var others = (0..<5).filter { $0 != devil }
        // Three nights of losses with nobody voted out leaves one Devil and one other.
        for night in 0..<3 {
            let victim = others.first { $0 != angel } ?? others[0]
            // The Angel cannot protect the same person two nights running.
            playNight(rules, victim: victim, protect: night % 2 == 0 ? devil : angel)
            others.removeAll { $0 == victim }
            if rules.phase == .over { break }
            act(rules, NightRules.Action.startVote, from: 0)
            for seat in 0..<5 where rules.alive[seat] {
                act(rules, NightRules.Action.skip, from: seat)
            }
            act(rules, NightRules.Action.nextNight, from: 0)
            XCTAssertEqual(rules.day, night + 2)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .devils)
    }

    func testMafiaNightClockRunsOutWithWhateverMovesAreIn() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .night)
        let night = rules.view(for: 0)
        XCTAssertEqual(night.timeLimit, NightRules.nightSeconds)
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let guest = try XCTUnwrap(rules.roles.firstIndex(of: .guest))
        // Only the Mafia picks. Nobody else ever taps, and the Mafia never confirms.
        act(rules, NightRules.Action.pick(guest), from: devil)
        // A player can't call time, and neither can an old clock.
        act(rules, NightRules.Action.timeUp(step: night.day, clock: night.clock), from: 1)
        XCTAssertEqual(rules.phase, .night)
        act(rules, NightRules.Action.timeUp(step: night.day, clock: night.clock - 1), from: 0)
        XCTAssertEqual(rules.phase, .night)
        act(rules, NightRules.Action.timeUp(step: night.day, clock: night.clock), from: 0)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertFalse(rules.alive[guest])
        let morning = rules.view(for: PartySeat.table)
        XCTAssertEqual(morning.news?.out, rules.players[guest])
        XCTAssertEqual(morning.seats[guest].outDay, 1)
        XCTAssertEqual(morning.seats[guest].outByVote, false)
        // The talk gets its own clock, and calling time on the night again does nothing.
        XCTAssertNotEqual(morning.clock, night.clock)
        XCTAssertEqual(morning.timeLimit, NightRules.talkSeconds(living: 4))
        act(rules, NightRules.Action.timeUp(step: night.day, clock: night.clock), from: 0)
        XCTAssertEqual(rules.phase, .morning)
        // Four left with one Mafia: one wrong vote and the Mafia can win tonight.
        XCTAssertEqual(morning.mafiaLeft, 1)
        XCTAssertTrue(morning.decisive)
    }

    func testMafiaTalkAndVoteClocksKeepTheDayMoving() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        // Nobody moves before the night's clock runs out: the Mafia overslept.
        var now = rules.view(for: 0)
        act(rules, NightRules.Action.timeUp(step: now.day, clock: now.clock), from: 0)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertTrue(rules.alive.allSatisfy { $0 })
        XCTAssertEqual(rules.view(for: 0).news?.slept, true)
        XCTAssertFalse(rules.view(for: 0).decisive)
        // Only the host adds time: thirty seconds more on the same clock.
        let talk = rules.view(for: 0)
        XCTAssertEqual(talk.timeLimit, NightRules.talkSeconds(living: 5))
        act(rules, NightRules.Action.moreTime, from: 2)
        XCTAssertEqual(rules.view(for: 0).timeLimit, talk.timeLimit)
        act(rules, NightRules.Action.moreTime, from: 0)
        now = rules.view(for: 0)
        XCTAssertEqual(now.timeLimit, talk.timeLimit + NightRules.moreSeconds)
        XCTAssertEqual(now.clock, talk.clock)
        XCTAssertFalse(now.lastCall)
        // Time runs out on the talk: the vote opens by itself, and the old clock no longer counts.
        act(rules, NightRules.Action.timeUp(step: now.day, clock: now.clock), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertTrue(rules.view(for: 0).ballots.isEmpty)
        act(rules, NightRules.Action.timeUp(step: now.day, clock: now.clock), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertEqual(rules.view(for: 0).timeLimit, NightRules.voteSeconds)
        // Two votes come in before the buzzer. Everyone else simply doesn't count.
        let guest = try XCTUnwrap(rules.roles.firstIndex(of: .guest))
        let voters = Array((0..<5).filter { $0 != guest }.prefix(2))
        for seat in voters {
            act(rules, NightRules.Action.pick(guest), from: seat)
        }
        XCTAssertEqual(rules.phase, .vote)
        now = rules.view(for: 0)
        act(rules, NightRules.Action.timeUp(step: now.day, clock: now.clock), from: 0)
        XCTAssertEqual(rules.phase, .verdict)
        XCTAssertFalse(rules.alive[guest])
        let verdict = rules.view(for: PartySeat.table)
        XCTAssertEqual(verdict.news?.out, rules.players[guest])
        XCTAssertEqual(verdict.seats[guest].votes, 2)
        XCTAssertEqual(verdict.seats[guest].outByVote, true)
        XCTAssertEqual(verdict.timeLimit, 0)
    }

    func testMafiaLastCallHalvesTheTalkAndVotesOutLoud() throws {
        XCTAssertEqual(NightRules.talkSeconds(living: 3) * 2, NightRules.talkSeconds(living: 4))
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed", "Flo"]))
        for seat in 0..<6 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let angel = try XCTUnwrap(rules.roles.firstIndex(of: .angel))
        let others = (0..<6).filter { $0 != devil && $0 != angel }
        // Night one: a whacking. Day one: an innocent voted out. Night two: another whacking.
        playNight(rules, victim: others[0], protect: angel)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertFalse(rules.view(for: 0).lastCall)
        act(rules, NightRules.Action.startVote, from: 0)
        for seat in 0..<6 where rules.alive[seat] {
            act(rules, NightRules.Action.pick(seat == others[1] ? others[2] : others[1]), from: seat)
        }
        XCTAssertEqual(rules.phase, .verdict)
        XCTAssertTrue(rules.view(for: 0).ballots.isEmpty)
        act(rules, NightRules.Action.nextNight, from: 0)
        playNight(rules, victim: others[2], protect: devil)
        XCTAssertEqual(rules.phase, .morning)
        // Three left: the last call.
        let morning = rules.view(for: PartySeat.table)
        XCTAssertTrue(morning.lastCall)
        XCTAssertEqual(morning.timeLimit, NightRules.talkSeconds(living: 3))
        act(rules, NightRules.Action.startVote, from: 0)
        let voter = try XCTUnwrap((0..<6).first { rules.alive[$0] && $0 != devil })
        act(rules, NightRules.Action.pick(devil), from: voter)
        // Everyone sees the vote as it comes in.
        let live = rules.view(for: devil)
        XCTAssertTrue(live.lastCall)
        XCTAssertEqual(live.ballots, [L("night.ballot", ["name": rules.players[voter], "target": rules.players[devil]])])
    }

    func testMafiaOnOnePhoneHasNoClock() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"], onePhone: true))
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .night)
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
        act(rules, NightRules.Action.skipWaiting, from: PartySeat.table)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
        act(rules, NightRules.Action.moreTime, from: PartySeat.table)
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
    }

    func testMafiaEndingShowsEveryoneWhoWasWhoAndTheDetectivesNotes() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let angel = try XCTUnwrap(rules.roles.firstIndex(of: .angel))
        let snoop = try XCTUnwrap(rules.roles.firstIndex(of: .snoop))
        // The Doctor saves themselves from the Mafia; the Detective checks the Mafia.
        playNight(rules, victim: angel, protect: angel)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertTrue(rules.view(for: devil).notes.isEmpty)
        XCTAssertEqual(rules.view(for: devil).saves, 0)
        act(rules, NightRules.Action.startVote, from: 0)
        for seat in 0..<5 {
            act(rules, NightRules.Action.pick(seat == devil ? snoop : devil), from: seat)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .guests)
        let end = rules.view(for: devil)
        XCTAssertEqual(end.notes.count, 1)
        XCTAssertEqual(end.saves, 1)
        XCTAssertEqual(end.seats[devil].outByVote, true)
        XCTAssertEqual(end.seats[devil].outDay, 1)
        XCTAssertTrue(end.seats.allSatisfy { $0.role != nil })
        XCTAssertEqual(end.timeLimit, 0)
        // Play again: new roles, and the clock keeps counting up so every screen restarts it.
        act(rules, NightRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertGreaterThan(rules.view(for: 0).clock, end.clock)
        XCTAssertEqual(rules.saves, 0)
    }

    func testMafiaCanEndEarlyWithEveryRoleOutAndNoWinner() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        XCTAssertTrue(rules.canFinish)
        for seat in 0..<5 {
            act(rules, NightRules.Action.seen, from: seat)
        }
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let guest = try XCTUnwrap(rules.roles.firstIndex(of: .guest))
        act(rules, NightRules.Action.pick(guest), from: devil)
        let night = rules.view(for: 0)
        act(rules, NightRules.Action.timeUp(step: night.day, clock: night.clock), from: 0)
        XCTAssertEqual(rules.phase, .morning)
        act(rules, NightRules.Action.startVote, from: 0)
        // One vote is in when the host ends the game. It does not count.
        let voter = try XCTUnwrap((0..<5).first { rules.alive[$0] && $0 != devil })
        act(rules, NightRules.Action.pick(devil), from: voter)
        XCTAssertEqual(rules.phase, .vote)
        let vote = rules.view(for: 0)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertNil(rules.winner)
        XCTAssertTrue(rules.alive[devil], "the vote in progress is dropped")
        let end = rules.view(for: PartySeat.table)
        XCTAssertNil(end.winner)
        XCTAssertNil(end.news)
        XCTAssertTrue(end.seats.allSatisfy { $0.role != nil })
        XCTAssertTrue(end.seats.allSatisfy { $0.votes == nil })
        XCTAssertEqual(end.timeLimit, 0)
        XCTAssertNotEqual(end.clock, vote.clock)
        XCTAssertEqual(end.seats[guest].outDay, 1)
        XCTAssertFalse(rules.canFinish)
        // A late time up from the vote does nothing.
        act(rules, NightRules.Action.timeUp(step: vote.day, clock: vote.clock), from: 0)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertNotEqual(L("night.win.none"), "night.win.none")
        act(rules, NightRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .reveal)
    }

    func testTheHostNarratesEveryStepOfMafia() throws {
        let host = try XCTUnwrap(ContentStore.shared.partyFile("host", as: [String: [String]].self))
        for moment in ["night.reveal", "night.fall", "night.vote", "night.decisive", "night.morning.slept"] {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
        }
        let line = try XCTUnwrap(HostSays("night.fall", ["n": "2"], salt: "Ann"))
        XCTAssertFalse(line.contains("{"))
    }

    func testLinkUpBoardAndTurns() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        XCTAssertEqual(rules.board.count, 20)
        XCTAssertEqual(rules.key.filter { $0 == .sun }.count, 7)
        XCTAssertEqual(rules.key.filter { $0 == .moon }.count, 6)
        XCTAssertEqual(rules.key.filter { $0 == .plain }.count, 5)
        XCTAssertEqual(rules.key.filter { $0 == .gold }.count, 1)
        XCTAssertEqual(rules.key.filter { $0 == .devil }.count, 1)
        // Captains see the key, everyone else does not.
        let sunCaptain = rules.captain(of: .sun)
        XCTAssertEqual(sunCaptain, 0)
        XCTAssertTrue(rules.view(for: sunCaptain).cards.allSatisfy { $0.tile != nil })
        XCTAssertTrue(rules.view(for: 2).cards.allSatisfy { $0.tile == nil })
        act(rules, LinksRules.Action.start, from: 0)
        XCTAssertEqual(rules.phase, .clue)
        XCTAssertTrue(rules.isWaiting(for: sunCaptain))
        // A word on the board is not a fair clue.
        act(rules, LinksRules.Action.clue(rules.board[0], 2), from: sunCaptain)
        XCTAssertEqual(rules.phase, .clue)
        act(rules, LinksRules.Action.clue("Zigzag", 2), from: sunCaptain)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.guessesLeft, 3)
        // The captain and the other team cannot flip.
        let sunWord = try XCTUnwrap(rules.key.firstIndex(of: .sun))
        act(rules, LinksRules.Action.pick(sunWord), from: sunCaptain)
        act(rules, LinksRules.Action.pick(sunWord), from: 1)
        XCTAssertFalse(rules.flipped[sunWord])
        act(rules, LinksRules.Action.pick(sunWord), from: 2)
        XCTAssertTrue(rules.flipped[sunWord])
        XCTAssertEqual(rules.guessesLeft, 2)
        XCTAssertEqual(rules.left(.sun), 6)
        // The Gold word flips one more Sun word for free.
        let gold = try XCTUnwrap(rules.key.firstIndex(of: .gold))
        act(rules, LinksRules.Action.pick(gold), from: 2)
        XCTAssertEqual(rules.left(.sun), 5)
        XCTAssertEqual(rules.turn, .sun)
        // A plain word ends the turn.
        let plain = try XCTUnwrap(rules.key.firstIndex(of: .plain))
        act(rules, LinksRules.Action.pick(plain), from: 2)
        XCTAssertEqual(rules.turn, .moon)
        XCTAssertEqual(rules.phase, .clue)
        // The Devil word loses on the spot.
        act(rules, LinksRules.Action.clue("Orbit", 1), from: rules.captain(of: .moon))
        let devil = try XCTUnwrap(rules.key.firstIndex(of: .devil))
        act(rules, LinksRules.Action.pick(devil), from: 3)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .sun)
        XCTAssertTrue(rules.view(for: 3).devilHit)
        // Play again goes back to the teams, so the group can shuffle first.
        act(rules, LinksRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .teams)
        act(rules, LinksRules.Action.start, from: 0)
        XCTAssertEqual(rules.phase, .clue)
        XCTAssertEqual(rules.turn, .moon)
        XCTAssertNotEqual(rules.captain(of: .sun), sunCaptain)
    }

    func testCodeWordsCluesAreFairButNotTooClose() throws {
        let board = ["Pan", "Sunflower", "Ice cream", "Box", "Go", "Snow-man"]
        XCTAssertTrue(LinksRules.isFair("Japan", board: board), "Japan only contains Pan")
        XCTAssertTrue(LinksRules.isFair("Party", board: board))
        XCTAssertTrue(LinksRules.isFair("Gold", board: board), "Go is too short to count as a start")
        XCTAssertEqual(LinksRules.problem(with: "Sun", board: board), .close("Sunflower"))
        XCTAssertEqual(LinksRules.problem(with: "sunflowers", board: board), .close("Sunflower"))
        XCTAssertEqual(LinksRules.problem(with: "Cream", board: board), .close("Ice cream"))
        XCTAssertEqual(LinksRules.problem(with: "Boxes", board: board), .close("Box"))
        XCTAssertEqual(LinksRules.problem(with: "pans", board: board), .close("Pan"))
        XCTAssertEqual(LinksRules.problem(with: "Snow", board: board), .close("Snow-man"))
        XCTAssertEqual(LinksRules.problem(with: "   ", board: board), .empty)
        XCTAssertEqual(LinksRules.problem(with: String(repeating: "z", count: LinksRules.maxClue + 1), board: board), .long)
        XCTAssertNil(LinksRules.problem(with: "Garden", board: board))
    }

    func testCodeWordsNeverWaitsOnACaptainWhoLeft() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        act(rules, LinksRules.Action.start, from: 0)
        // Sun is Ann and Cy, Ann is captain. Ann's phone drops: Cy takes over.
        XCTAssertEqual(rules.captain(of: .sun), 0)
        rules.setAway(0, true)
        XCTAssertEqual(rules.captain(of: .sun), 2)
        XCTAssertTrue(rules.isWaiting(for: 2))
        XCTAssertTrue(rules.view(for: 2).canClue)
        // The host can also hand the clue to someone else.
        rules.setAway(0, false)
        act(rules, LinksRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.captain(of: .sun), 0)
        act(rules, LinksRules.Action.skipWaiting, from: 1)
        XCTAssertEqual(rules.captain(of: .sun), 0, "only the host moves the clue on")
    }

    func testCodeWordsHostSkipsATeamWithNobodyToFlip() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        act(rules, LinksRules.Action.start, from: 0)
        act(rules, LinksRules.Action.clue("Zigzag", 2), from: 0)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.view(for: 0).guessersHere, 1)
        // Cy, the only Sun player who may flip, leaves. The captain still cannot flip.
        rules.setAway(2, true)
        XCTAssertEqual(rules.view(for: 0).guessersHere, 0)
        let sunWord = try XCTUnwrap(rules.key.firstIndex(of: .sun))
        act(rules, LinksRules.Action.pick(sunWord), from: 0)
        XCTAssertFalse(rules.flipped[sunWord])
        // Nobody else may end a turn with no flips, but the host can skip it.
        act(rules, LinksRules.Action.endTurn, from: 1)
        XCTAssertEqual(rules.turn, .sun)
        act(rules, LinksRules.Action.endTurn, from: 0)
        XCTAssertEqual(rules.turn, .moon)
        XCTAssertEqual(rules.phase, .clue)
    }

    func testCodeWordsOnOnePhoneShowsTheTableHowTheTurnEnded() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words, onePhone: true))
        act(rules, LinksRules.Action.start, from: PartySeat.table)
        XCTAssertTrue(rules.isWaiting(for: 0))
        act(rules, LinksRules.Action.clue("Zigzag", 2), from: 0)
        let plain = try XCTUnwrap(rules.key.firstIndex(of: .plain))
        act(rules, LinksRules.Action.pick(plain), from: PartySeat.table)
        // The turn is over, but the phone stays on the table until someone passes it on.
        XCTAssertEqual(rules.turn, .moon)
        XCTAssertTrue(rules.handoff)
        XCTAssertFalse(rules.isWaiting(for: rules.captain(of: .moon)))
        let table = rules.view(for: PartySeat.table)
        XCTAssertEqual(table.lastFlip, rules.board[plain])
        XCTAssertEqual(table.cards[plain].tile, .plain)
        act(rules, LinksRules.Action.clue("Orbit", 1), from: rules.captain(of: .moon))
        XCTAssertEqual(rules.phase, .clue, "no clue while the phone is on the table")
        act(rules, LinksRules.Action.ready, from: PartySeat.table)
        XCTAssertFalse(rules.handoff)
        XCTAssertTrue(rules.isWaiting(for: rules.captain(of: .moon)))
    }

    func testCodeWordsClocksPassTheTurnAndTheHostCanAddTime() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        XCTAssertEqual(rules.timeLimit, 0, "no clock while picking teams")
        act(rules, LinksRules.Action.start, from: 0)
        XCTAssertEqual(rules.timeLimit, LinksRules.clueSeconds)
        var view = rules.view(for: 1)
        XCTAssertEqual(view.timeLimit, LinksRules.clueSeconds)
        // Only the host calls time, and only for the clock that is running.
        act(rules, LinksRules.Action.timeUp(step: view.step, clock: view.clock), from: 1)
        XCTAssertEqual(rules.turn, .sun)
        act(rules, LinksRules.Action.timeUp(step: view.step, clock: view.clock - 1), from: 0)
        XCTAssertEqual(rules.turn, .sun)
        // More time starts a new clock, and the old one no longer counts.
        act(rules, LinksRules.Action.moreTime(step: view.step, clock: view.clock, seconds: 45), from: 1)
        XCTAssertEqual(rules.clock, view.clock, "only the host adds time")
        act(rules, LinksRules.Action.moreTime(step: view.step, clock: view.clock, seconds: 45), from: 0)
        XCTAssertEqual(rules.timeLimit, 45)
        act(rules, LinksRules.Action.timeUp(step: view.step, clock: view.clock), from: 0)
        XCTAssertEqual(rules.turn, .sun, "a clock that was replaced cannot end the turn")
        // The captain runs out of time: no clue, and the turn passes.
        view = rules.view(for: 0)
        act(rules, LinksRules.Action.timeUp(step: view.step, clock: view.clock), from: 0)
        XCTAssertEqual(rules.turn, .moon)
        XCTAssertEqual(rules.phase, .clue)
        XCTAssertEqual(rules.recap?.end, LinksRules.TurnEnd.time)
        XCTAssertNil(rules.recap?.clue)
        XCTAssertEqual(rules.timeLimit, LinksRules.clueSeconds, "the next captain gets a fresh clock")
        // A late second call for the same clock is ignored.
        act(rules, LinksRules.Action.timeUp(step: view.step, clock: view.clock), from: 0)
        XCTAssertEqual(rules.turn, .moon)
        // The guessing clock.
        act(rules, LinksRules.Action.clue("Zigzag", 2), from: rules.captain(of: .moon))
        XCTAssertEqual(rules.timeLimit, LinksRules.guessSeconds)
        let moonWord = try XCTUnwrap(rules.key.indices.first { rules.key[$0] == .moon })
        act(rules, LinksRules.Action.pick(moonWord), from: 3)
        view = rules.view(for: 0)
        act(rules, LinksRules.Action.timeUp(step: view.step, clock: view.clock), from: 0)
        XCTAssertEqual(rules.turn, .sun)
        XCTAssertEqual(rules.recap?.found, 1)
        XCTAssertEqual(rules.recap?.clue, "Zigzag")

        // The host can switch the clocks off before the board starts.
        let calm = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        act(calm, LinksRules.Action.timers(false), from: 1)
        XCTAssertTrue(calm.timers, "only the host switches the clocks")
        act(calm, LinksRules.Action.timers(false), from: 0)
        act(calm, LinksRules.Action.start, from: 0)
        XCTAssertEqual(calm.timeLimit, 0)
        let calmView = calm.view(for: 0)
        XCTAssertFalse(calmView.timers)
        act(calm, LinksRules.Action.timeUp(step: calmView.step, clock: calmView.clock), from: 0)
        XCTAssertEqual(calm.turn, .sun)
        act(calm, LinksRules.Action.timers(true), from: 0)
        XCTAssertFalse(calm.timers, "not in the middle of a board")

        // One phone passed around is never timed, and the curtain says what the phone is for.
        let passed = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words, onePhone: true))
        act(passed, LinksRules.Action.start, from: PartySeat.table)
        XCTAssertEqual(passed.timeLimit, 0)
        XCTAssertEqual(passed.stepTitle(for: 0), L("links.step.clue", ["team": LinksRules.Team.sun.title]))
        XCTAssertEqual(passed.stepTitle(for: 1), "")
    }

    func testCodeWordsSuddenDeathAndTheTurnRecap() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        let sunWords = rules.key.indices.filter { rules.key[$0] == .sun }
        let moonWords = rules.key.indices.filter { rules.key[$0] == .moon }
        let plain = try XCTUnwrap(rules.key.firstIndex(of: .plain))
        act(rules, LinksRules.Action.start, from: 0)
        act(rules, LinksRules.Action.clue("Zigzag", 9), from: 0)
        for index in sunWords.prefix(5) {
            act(rules, LinksRules.Action.pick(index), from: 2)
        }
        XCTAssertEqual(rules.left(.sun), 2)
        XCTAssertFalse(rules.suddenDeath, "Moon still has all its words")
        XCTAssertEqual(rules.view(for: 0).foundThisTurn, 5)
        act(rules, LinksRules.Action.endTurn, from: 2)
        // The recap says who found what, and why the turn ended.
        let recap = try XCTUnwrap(rules.recap)
        XCTAssertEqual(recap.team, .sun)
        XCTAssertEqual(recap.captain, "Ann")
        XCTAssertEqual(recap.clue, "Zigzag")
        XCTAssertEqual(recap.found, 5)
        XCTAssertEqual(recap.end, .stopped)
        act(rules, LinksRules.Action.clue("Orbit", 9), from: 1)
        for index in moonWords.prefix(3) {
            act(rules, LinksRules.Action.pick(index), from: 3)
        }
        XCTAssertFalse(rules.suddenDeath)
        act(rules, LinksRules.Action.pick(moonWords[3]), from: 3)
        // Both teams down to two: a wrong word now loses on the spot.
        XCTAssertTrue(rules.suddenDeath)
        XCTAssertTrue(rules.view(for: 0).suddenDeath)
        act(rules, LinksRules.Action.pick(plain), from: 3)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .sun)
        let over = rules.view(for: 1)
        XCTAssertTrue(over.lostSudden)
        XCTAssertFalse(over.devilHit)
        XCTAssertFalse(over.suddenDeath)
        // Captains swap next board, and the end screen says who.
        XCTAssertEqual(over.nextCaptains, ["Cy", "Di"])
        act(rules, LinksRules.Action.again, from: 0)
        XCTAssertEqual(rules.captain(of: .sun), 2)
        XCTAssertEqual(rules.captain(of: .moon), 3)
        XCTAssertFalse(rules.lostSudden)
        XCTAssertNil(rules.recap)
    }

    func testCodeWordsCallsAComeback() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        let sunWords = rules.key.indices.filter { rules.key[$0] == .sun }
        let moonWords = rules.key.indices.filter { rules.key[$0] == .moon }
        act(rules, LinksRules.Action.start, from: 0)
        act(rules, LinksRules.Action.clue("Zigzag", 1), from: 0)
        // The host skips Sun's turn; nobody flipped.
        act(rules, LinksRules.Action.endTurn, from: 0)
        XCTAssertEqual(rules.recap?.end, LinksRules.TurnEnd.skipped)
        act(rules, LinksRules.Action.clue("Orbit", 9), from: 1)
        for index in moonWords.prefix(4) {
            act(rules, LinksRules.Action.pick(index), from: 3)
        }
        act(rules, LinksRules.Action.endTurn, from: 3)
        // Sun is five behind, then finds all seven in one go.
        act(rules, LinksRules.Action.clue("Zigzag", 9), from: 0)
        for index in sunWords {
            act(rules, LinksRules.Action.pick(index), from: 2)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .sun)
        let view = rules.view(for: 2)
        XCTAssertTrue(view.comeback)
        XCTAssertFalse(view.lostSudden)
        XCTAssertEqual(view.games, [1, 0])
    }

    func testCodeWordsAnOldCaptainLetsTheTeamFlip() throws {
        let words = (0..<40).map { "Word\($0)" }
        // Sun is Ann, Cy and Ed. Ann captains until her phone drops.
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di", "Ed", "Flo"], words: words))
        act(rules, LinksRules.Action.start, from: 0)
        let firstClock = rules.clock
        rules.setAway(0, true)
        XCTAssertEqual(rules.captain(of: .sun), 2)
        XCTAssertGreaterThan(rules.clock, firstClock, "the new captain gets a fresh clock")
        rules.setAway(0, false)
        act(rules, LinksRules.Action.clue("Zigzag", 2), from: 2)
        XCTAssertEqual(rules.phase, .guess)
        // Ann has seen the key, so Ed flips.
        let ann = rules.view(for: 0)
        XCTAssertTrue(ann.sawKey)
        XCTAssertFalse(ann.canGuess)
        XCTAssertEqual(ann.guessersHere, 1)
        let sunWords = rules.key.indices.filter { rules.key[$0] == .sun }
        act(rules, LinksRules.Action.pick(sunWords[0]), from: 0)
        XCTAssertFalse(rules.flipped[sunWords[0]])
        act(rules, LinksRules.Action.pick(sunWords[0]), from: 4)
        XCTAssertTrue(rules.flipped[sunWords[0]])
        // With Ed gone too, Ann may flip rather than leave the team stuck.
        rules.setAway(4, true)
        XCTAssertTrue(rules.view(for: 0).canGuess)
    }

    func testCodeWordsCanFinishAndFewerWordsLeftWins() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        XCTAssertFalse(rules.canFinish, "nothing to end while picking teams")
        let sunWords = rules.key.indices.filter { rules.key[$0] == .sun }
        let moonWords = rules.key.indices.filter { rules.key[$0] == .moon }
        act(rules, LinksRules.Action.start, from: 0)
        act(rules, LinksRules.Action.clue("Zigzag", 9), from: 0)
        act(rules, LinksRules.Action.pick(sunWords[0]), from: 2)
        act(rules, LinksRules.Action.endTurn, from: 2)
        act(rules, LinksRules.Action.clue("Orbit", 9), from: rules.captain(of: .moon))
        for index in moonWords.prefix(3) {
            act(rules, LinksRules.Action.pick(index), from: 3)
        }
        // Moon is mid-turn with three left, Sun has six: the host ends it and Moon wins.
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertTrue(rules.canFinish)
        let clock = rules.clock
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .moon)
        XCTAssertNotEqual(rules.clock, clock)
        let over = rules.view(for: PartySeat.table)
        XCTAssertEqual(over.early, true)
        XCTAssertEqual(over.games, [0, 1])
        XCTAssertEqual(over.left, [6, 3])
        XCTAssertEqual(over.timeLimit, 0)
        XCTAssertFalse(rules.canFinish)
        XCTAssertNotEqual(L("links.win.early"), "links.win.early")

        // The same number left: the team that started had one more to find, so it found more and wins.
        let level = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        let levelSun = level.key.indices.filter { level.key[$0] == .sun }
        act(level, LinksRules.Action.start, from: 0)
        act(level, LinksRules.Action.clue("Zigzag", 9), from: 0)
        act(level, LinksRules.Action.pick(levelSun[0]), from: 2)
        XCTAssertEqual(level.left(.sun), level.left(.moon))
        level.finishNow()
        XCTAssertEqual(level.winner, .sun)
        // Play again starts a normal board.
        act(level, LinksRules.Action.again, from: 0)
        XCTAssertEqual(level.view(for: 0).early, false)
    }

    func testCodeWordsHostHasSomethingToSay() throws {
        let host = try XCTUnwrap(ContentStore.shared.partyFile("host", as: [String: [String]].self))
        let moments = [
            "links.great", "links.gift", "links.whiff", "links.timeUp", "links.slowClue", "links.gold",
            "links.sudden", "links.devil", "links.suddenLoss", "links.comeback", "links.blowout",
            "links.close", "links.won",
        ]
        let values = ["name": "Ann", "team": "Sun", "other": "Moon", "clue": "Zigzag", "n": "3", "word": "Pizza"]
        for moment in moments {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
            for salt in ["1", "2", "3", "4", "5", "6"] {
                let line = try XCTUnwrap(HostSays(moment, values, salt: salt), moment)
                XCTAssertFalse(line.contains("{"), line)
                XCTAssertFalse(line.contains("--") || line.contains("\u{2013}") || line.contains("\u{2014}"), line)
            }
        }
    }

    func testPunchlineScoresVotesAndDoublesTheLastRound() throws {
        let prompts = ["One ____", "Two ____", "Three ____", "Four ____"]
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy"], prompts: prompts))
        for round in 1...3 {
            XCTAssertEqual(rules.round, round)
            act(rules, PunchRules.Action.answer("  "), from: 0)
            XCTAssertNil(rules.answers[0], "an empty answer does not count")
            for seat in 0..<3 {
                act(rules, PunchRules.Action.answer("Answer \(seat)"), from: seat)
            }
            XCTAssertEqual(rules.phase, .vote)
            // Nobody votes for their own answer, and a vote sent for an earlier step is ignored.
            act(rules, PunchRules.Action.vote(0, step: rules.step), from: 0)
            XCTAssertNil(rules.votes[0])
            act(rules, PunchRules.Action.vote(1, step: rules.step - 1), from: 0)
            XCTAssertNil(rules.votes[0])
            act(rules, PunchRules.Action.vote(1, step: rules.step), from: 0)
            act(rules, PunchRules.Action.vote(1, step: rules.step), from: 2)
            act(rules, PunchRules.Action.vote(0, step: rules.step), from: 1)
            XCTAssertEqual(rules.phase, .results)
            // Two voters is not a clean sweep.
            let bo = try XCTUnwrap(rules.view(for: 0).entries.first { $0.id == 1 })
            XCTAssertFalse(bo.sweep)
            XCTAssertEqual(bo.gained, 2 * PunchRules.pointsPerVote * (round == 3 ? 2 : 1))
            act(rules, PunchRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.view(for: 0).scores.first?.name, "Bo")
        // Bo: 2 votes each round, doubled in the last.
        XCTAssertEqual(rules.scores[1], PunchRules.pointsPerVote * 8)
        XCTAssertEqual(rules.scores[0], PunchRules.pointsPerVote * 4)
        XCTAssertEqual(rules.scores[2], 0)
    }

    func testPunchlineSweepNeedsThreeVoters() throws {
        let prompts = ["One ____", "Two ____", "Three ____"]
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy", "Di"], prompts: prompts))
        for seat in 0..<4 {
            act(rules, PunchRules.Action.answer("Answer \(seat)"), from: seat)
        }
        for seat in 1..<4 {
            act(rules, PunchRules.Action.vote(0, step: rules.step), from: seat)
        }
        act(rules, PunchRules.Action.vote(1, step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .results)
        XCTAssertEqual(rules.scores[0], 3 * PunchRules.pointsPerVote + PunchRules.sweepBonus)
        XCTAssertTrue(rules.view(for: 0).entries.first { $0.id == 0 }?.sweep == true)
    }

    func testPunchlineClockMovesTheGameOn() throws {
        let prompts = ["One ____", "Two ____", "Three ____"]
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy", "Di"], prompts: prompts))
        XCTAssertEqual(rules.view(for: 0).timeLimit, PunchRules.writeSeconds)

        // Time runs out with one answer: the game adds time instead of voting on nothing.
        act(rules, PunchRules.Action.answer("Only me"), from: 1)
        let firstClock = rules.clock
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: firstClock), from: 0)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.view(for: 0).timeLimit, PunchRules.extraSeconds)
        XCTAssertNotEqual(rules.clock, firstClock)

        // A stale clock and a guest calling time are both ignored.
        act(rules, PunchRules.Action.answer("Me too"), from: 2)
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: firstClock), from: 0)
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 2)
        XCTAssertEqual(rules.phase, .write)

        // The host calls time with two answers in: on to the vote, on a fresh clock.
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertEqual(rules.view(for: 0).timeLimit, PunchRules.voteSeconds)

        // Time runs out on the vote: score whatever votes are in.
        act(rules, PunchRules.Action.vote(1, step: rules.step), from: 0)
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .results)
        XCTAssertEqual(rules.scores[1], PunchRules.pointsPerVote)
    }

    func testPunchlineWaitsForTwoAnswersBeforeSkipping() throws {
        let prompts = ["One ____", "Two ____", "Three ____"]
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy"], prompts: prompts))
        act(rules, PunchRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .write)
        act(rules, PunchRules.Action.answer("Mine"), from: 0)
        XCTAssertFalse(rules.view(for: 0).canSkip)
        act(rules, PunchRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .write, "one answer is nothing to vote on")
        act(rules, PunchRules.Action.answer("Yours"), from: 1)
        XCTAssertTrue(rules.view(for: 0).canSkip)
        let writing = rules.step
        // Only the host moves on.
        act(rules, PunchRules.Action.skipWaiting(step: writing), from: 1)
        XCTAssertEqual(rules.phase, .write)
        act(rules, PunchRules.Action.skipWaiting(step: writing), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        // A second tap on the same button does not skip the voting too.
        act(rules, PunchRules.Action.skipWaiting(step: writing), from: 0)
        XCTAssertEqual(rules.phase, .vote)
    }

    func testPunchlinePutsEveryoneOnTheHookOnce() throws {
        let prompts = Array(repeating: "{name}'s secret talent: ____", count: 4)
        let players = ["Ann", "Bo", "Cy"]
        let rules = try XCTUnwrap(PunchRules(players: players, prompts: prompts))
        var named: [String] = []
        for _ in 0..<3 {
            let prompt = rules.view(for: 0).prompt
            named += players.filter { prompt.hasPrefix($0 + "'s") }
            for seat in 0..<3 {
                act(rules, PunchRules.Action.answer("Answer \(seat)"), from: seat)
            }
            act(rules, PunchRules.Action.skipWaiting(step: rules.step), from: 0)
            act(rules, PunchRules.Action.next, from: 0)
        }
        XCTAssertEqual(named.sorted(), players)
    }

    func testPunchlinePutsAPlayerInThePrompt() throws {
        let prompts = Array(repeating: "{name}'s secret talent: ____", count: 4)
        let players = ["Ann", "Bo", "Cy"]
        let rules = try XCTUnwrap(PunchRules(players: players, prompts: prompts))
        let prompt = rules.view(for: 0).prompt
        XCTAssertFalse(prompt.contains("{name}"))
        XCTAssertTrue(players.contains { prompt == "\($0)'s secret talent: ____" }, prompt)
    }

    func testPunchlineSafetyAnswersScoreHalfAndJinxesScoreNothing() throws {
        XCTAssertTrue(PunchRules.botLines.allSatisfy { !$0.isEmpty && $0.count <= PunchRules.maxAnswer })
        XCTAssertEqual(PunchRules.normalized("A haunted air fryer!"), PunchRules.normalized("a haunted AIR fryer"))
        let prompts = ["One ____", "Two ____", "Three ____"]
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy", "Di"], prompts: prompts))
        act(rules, PunchRules.Action.answer(PunchRules.botLines[0]), from: 0)
        act(rules, PunchRules.Action.answer("Same old thing"), from: 1)
        act(rules, PunchRules.Action.answer("same OLD thing!"), from: 2)
        act(rules, PunchRules.Action.answer("Something of my own"), from: 3)
        XCTAssertEqual(rules.phase, .vote)
        act(rules, PunchRules.Action.vote(0, step: rules.step), from: 1)
        act(rules, PunchRules.Action.vote(0, step: rules.step), from: 2)
        act(rules, PunchRules.Action.vote(1, step: rules.step), from: 3)
        act(rules, PunchRules.Action.vote(2, step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .results)
        // Ann sent a safety line unchanged: two votes, half the points. Bo and Cy wrote the same thing: a jinx.
        XCTAssertEqual(rules.scores, [PunchRules.pointsPerVote, 0, 0, 0])
        let entries = rules.view(for: PartySeat.table).entries
        XCTAssertEqual(entries.first?.id, 0)
        XCTAssertEqual(entries.first?.safe, true)
        XCTAssertEqual(entries.first { $0.id == 1 }?.jinx, true)
        XCTAssertEqual(entries.first { $0.id == 2 }?.jinx, true)
        XCTAssertEqual(entries.first { $0.id == 3 }?.jinx, false)
        XCTAssertEqual(entries.first { $0.id == 3 }?.safe, false)
    }

    func testPunchlineFinalRoundGetsItsIntroOnTheClock() throws {
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy"], prompts: ["One ____", "Two ____", "Three ____"]))
        XCTAssertEqual(rules.stepTitle(for: 1), L("punch.step.write"))
        for _ in 1...2 {
            for seat in 0..<3 {
                act(rules, PunchRules.Action.answer("Answer \(seat)"), from: seat)
            }
            act(rules, PunchRules.Action.skipWaiting(step: rules.step), from: 0)
            XCTAssertEqual(rules.phase, .results)
            act(rules, PunchRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.round, PunchRules.rounds)
        XCTAssertTrue(rules.view(for: 0).double)
        XCTAssertEqual(rules.view(for: 0).timeLimit, PunchRules.writeSeconds + PunchRules.introSeconds)
        XCTAssertEqual(rules.stepTitle(for: 1), L("punch.step.final"))
        XCTAssertNotEqual(L("punch.step.final"), "punch.step.final")
    }

    func testPunchlineMovesOnWhenTheExtraTimeRunsOutToo() throws {
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy"], prompts: ["One ____", "Two ____", "Three ____"]))
        act(rules, PunchRules.Action.answer("Only me"), from: 1)
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .write, "the first time up adds time")
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        // Still one answer: no vote on nothing, and no waiting forever either.
        XCTAssertEqual(rules.phase, .results)
        let entries = rules.view(for: PartySeat.table).entries
        XCTAssertEqual(entries.map(\.author), ["Bo"])
        XCTAssertEqual(entries.first?.gained, 0)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        act(rules, PunchRules.Action.next, from: 0)
        XCTAssertEqual(rules.round, 2)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.view(for: 0).timeLimit, PunchRules.writeSeconds)
    }

    func testPunchlineResultsNameTheVotersAndShowTheTableEveryAnswer() throws {
        let prompts = ["One ____", "Two ____", "Three ____"]
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy", "Di"], prompts: prompts))
        for seat in 0..<4 {
            act(rules, PunchRules.Action.answer("Answer \(seat)"), from: seat)
        }
        // The big screen shows every answer to vote on, with nobody's name, and can't vote.
        let table = rules.view(for: PartySeat.table)
        XCTAssertEqual(table.entries.count, 4)
        XCTAssertFalse(table.canVote)
        XCTAssertTrue(table.entries.allSatisfy { $0.author == nil && !$0.mine })
        XCTAssertEqual(table.timeLimit, PunchRules.voteSeconds)
        act(rules, PunchRules.Action.vote(1, step: rules.step), from: 0)
        act(rules, PunchRules.Action.vote(2, step: rules.step), from: 1)
        act(rules, PunchRules.Action.vote(1, step: rules.step), from: 2)
        act(rules, PunchRules.Action.vote(2, step: rules.step), from: 3)
        XCTAssertEqual(rules.phase, .results)
        let entries = rules.view(for: 0).entries
        XCTAssertEqual(Set(entries.prefix(2).map(\.id)), [1, 2])
        XCTAssertEqual(entries.first { $0.id == 1 }?.voters, ["Ann", "Cy"])
        XCTAssertEqual(entries.first { $0.id == 2 }?.voters, ["Bo", "Di"])
        // A tie comes out in the same order on every screen.
        XCTAssertEqual(entries.map(\.id), rules.view(for: PartySeat.table).entries.map(\.id))
        XCTAssertEqual(entries.map(\.id), rules.view(for: 3).entries.map(\.id))
    }

    func testPunchlineOnOnePhoneHasNoClock() throws {
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy"], prompts: ["One ____", "Two ____", "Three ____"], onePhone: true))
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
        act(rules, PunchRules.Action.answer("Mine"), from: 0)
        act(rules, PunchRules.Action.timeUp(step: rules.step, clock: rules.clock), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
    }

    func testPunchlineCanFinishMidRoundWithTheScoresSoFar() throws {
        let rules = try XCTUnwrap(PunchRules(players: ["Ann", "Bo", "Cy"], prompts: ["One ____", "Two ____", "Three ____"]))
        for seat in 0..<3 {
            act(rules, PunchRules.Action.answer("Answer \(seat)"), from: seat)
        }
        act(rules, PunchRules.Action.vote(1, step: rules.step), from: 0)
        act(rules, PunchRules.Action.vote(1, step: rules.step), from: 2)
        act(rules, PunchRules.Action.vote(0, step: rules.step), from: 1)
        XCTAssertEqual(rules.phase, .results)
        act(rules, PunchRules.Action.next, from: 0)
        // Halfway through round two: the votes in so far are dropped with the round.
        for seat in 0..<3 {
            act(rules, PunchRules.Action.answer("More \(seat)"), from: seat)
        }
        act(rules, PunchRules.Action.vote(0, step: rules.step), from: 1)
        XCTAssertTrue(rules.canFinish)
        let clock = rules.clock
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertNotEqual(rules.clock, clock)
        XCTAssertEqual(rules.scores, [PunchRules.pointsPerVote, 2 * PunchRules.pointsPerVote, 0])
        XCTAssertEqual(rules.view(for: PartySeat.table).scores.first?.name, "Bo")
        XCTAssertFalse(rules.canFinish)
    }

    func testTheHostHasLinesForThePunchlineAndWhoSaidShows() throws {
        let content = ContentStore.shared
        let host = try XCTUnwrap(content.partyFile("host", as: [String: [String]].self))
        let moments = [
            "punch.final", "punch.final.leader", "punch.write", "punch.empty", "punch.safe", "punch.jinx",
            "whosaid.write", "whosaid.guess",
        ]
        for moment in moments {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
        }
        let jinx = try XCTUnwrap(content.hostLine("punch.jinx", ["name": "Ann", "other": "Bo"], salt: "1"))
        XCTAssertFalse(jinx.contains("{"))
    }

    func testTheHostHasALineForEveryMoment() throws {
        let content = ContentStore.shared
        let host = try XCTUnwrap(content.partyFile("host", as: [String: [String]].self))
        let moments = [
            "fib.nobody", "fib.everyone", "fib.some",
            "whosaid.fooledAll", "whosaid.obvious", "whosaid.some",
            "punch.silence", "punch.sweep", "punch.tie", "punch.flop", "punch.win",
            "vibe.outlier", "vibe.closest", "vibe.room",
            "buzz.nobody", "buzz.everyone", "buzz.only", "buzz.fastest", "buzz.some",
            "blend.escaped", "blend.caught", "blend.stole",
            "blend.escaped.two", "blend.escaped.tie", "blend.escaped.undercover",
            "night.verdict.none.tie", "night.verdict.none.nobody", "night.verdict.none.noVotes",
            "night.morning.out", "night.morning.saved", "night.morning.quiet",
            "night.verdict.none", "night.verdict.devil", "night.verdict.wrong",
            "night.over.devils", "night.over.guests", "night.over.crasher",
            "final.tie", "final.blowout", "final.close", "final.last", "final.nobody",
            "doodle.match", "doodle.miss", "doodle.survived", "doodle.drifted",
            "doodle.picks", "doodle.picks.same", "doodle.picks.one", "doodle.picks.none",
        ]
        for moment in moments {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
        }
        // Every phone at the party shows the same line for the same moment.
        let line = try XCTUnwrap(content.hostLine("fib.nobody", ["name": "Ann"], salt: "Ann1"))
        XCTAssertEqual(content.hostLine("fib.nobody", ["name": "Ann"], salt: "Ann1"), line)
        XCTAssertTrue(line.contains("Ann"))
        XCTAssertFalse(line.contains("{"))
        XCTAssertNil(content.hostLine("no.such.moment"))
    }

    func testWhoSaidThatScoresGuessesAndFoolsThem() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy"], questions: ["Q1?", "Q2?", "Q3?"]))
        for seat in 0..<3 {
            act(rules, WhoSaidRules.Action.answer("A\(seat)"), from: seat)
        }
        XCTAssertEqual(rules.phase, .guess)
        var answered = 0
        while rules.phase != .over && answered < 10 {
            if rules.phase == .write {
                for seat in 0..<3 {
                    act(rules, WhoSaidRules.Action.answer("B\(seat)"), from: seat)
                }
                continue
            }
            let author = rules.order[rules.current]
            // The author takes a pretend turn too, so the waiting list gives nothing away.
            XCTAssertTrue(rules.isWaiting(for: author))
            XCTAssertEqual(rules.view(for: PartySeat.table).waitingFor.count, 3)
            XCTAssertTrue(rules.view(for: author).isMine)
            XCTAssertNil(rules.view(for: author).author)
            let before = rules.scores
            let guessers = (0..<3).filter { $0 != author }
            act(rules, WhoSaidRules.Action.guess(guessers[0], step: rules.step), from: author)
            XCTAssertFalse(rules.isWaiting(for: author))
            XCTAssertTrue(rules.view(for: author).decoyDone)
            XCTAssertNil(rules.guesses[author], "the pretend pick never counts")
            // A second pretend pick is ignored.
            act(rules, WhoSaidRules.Action.guess(guessers[1], step: rules.step), from: author)
            XCTAssertNil(rules.guesses[author])
            // One right guess and one wrong one.
            act(rules, WhoSaidRules.Action.guess(author, step: rules.step), from: guessers[0])
            XCTAssertEqual(rules.phase, .guess)
            act(rules, WhoSaidRules.Action.guess(guessers[0], step: rules.step), from: guessers[1])
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.view(for: author).guesses.count, 2)
            XCTAssertEqual(rules.scores[guessers[0]], before[guessers[0]] + 1)
            XCTAssertEqual(rules.scores[author], before[author] + 1)
            XCTAssertEqual(rules.scores[guessers[1]], before[guessers[1]])
            XCTAssertEqual(rules.view(for: guessers[1]).author, rules.players[author])
            act(rules, WhoSaidRules.Action.next, from: 0)
            answered += 1
        }
        XCTAssertEqual(answered, 9, "three rounds of three answers")
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores.reduce(0, +), 18)
    }

    func testWhoSaidThatGivesNoFreePointsAndWaitsForTwoAnswers() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy"], questions: ["Q1?", "Q2?", "Q3?"]))
        // One answer is nothing to guess between, so the host can't skip yet.
        act(rules, WhoSaidRules.Action.answer("Mine"), from: 0)
        XCTAssertFalse(rules.view(for: 0).canSkip)
        act(rules, WhoSaidRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .write)
        act(rules, WhoSaidRules.Action.answer("Yours"), from: 1)
        let writing = rules.step
        act(rules, WhoSaidRules.Action.skipWaiting(step: writing), from: 0)
        XCTAssertEqual(rules.phase, .guess)
        // A second tap on the same button does not skip the guessing too.
        act(rules, WhoSaidRules.Action.skipWaiting(step: writing), from: 0)
        XCTAssertEqual(rules.phase, .guess)
        // With two answers, each writer has only the other name to pick: that would be a free point.
        XCTAssertFalse(rules.isWaiting(for: 0))
        XCTAssertFalse(rules.isWaiting(for: 1))
        XCTAssertTrue(rules.isWaiting(for: 2))
        let author = rules.order[rules.current]
        let other = 1 - author
        act(rules, WhoSaidRules.Action.guess(author, step: rules.step), from: other)
        XCTAssertNil(rules.guesses[other])
        act(rules, WhoSaidRules.Action.guess(author, step: rules.step), from: 2)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores[2], 1)
        XCTAssertEqual(rules.scores[other], 0)
    }

    func testWhoSaidThatOnOnePhoneGuessesEverythingInOneTurn() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy"], questions: ["Q1?", "Q2?", "Q3?"], onePhone: true))
        for seat in 0..<3 {
            act(rules, WhoSaidRules.Action.answer("A\(seat)"), from: seat)
        }
        XCTAssertEqual(rules.phase, .guessAll)
        XCTAssertEqual(rules.view(for: PartySeat.table).waitingFor.count, 3)
        let view = rules.view(for: 0)
        XCTAssertEqual(view.cards.count, 2, "everyone's answer but your own")
        XCTAssertFalse(view.cards.contains { rules.order[$0.id] == 0 })
        // Everyone guesses right.
        for seat in 0..<3 {
            act(rules, WhoSaidRules.Action.guessAll(rules.order, step: rules.step), from: seat)
            XCTAssertFalse(rules.isWaiting(for: seat))
        }
        // Then the table walks through the reveals without passing the phone again.
        for number in 0..<3 {
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.current, number)
            XCTAssertEqual(rules.guesses.count, 2)
            XCTAssertTrue(rules.view(for: PartySeat.table).guesses.allSatisfy(\.right))
            XCTAssertTrue((0..<3).allSatisfy { !rules.isWaiting(for: $0) })
            act(rules, WhoSaidRules.Action.next, from: PartySeat.table)
        }
        XCTAssertEqual(rules.scores, [2, 2, 2])
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.round, 2)
        // Big groups play one round.
        let big = try XCTUnwrap(WhoSaidRules(players: (0..<WhoSaidRules.bigGroup).map { "P\($0)" }, questions: ["Q1?", "Q2?"]))
        XCTAssertEqual(big.rounds, 1)
    }

    func testWhoSaidThatClockMovesTheGameOn() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy", "Di"], questions: ["Q1?", "Q2?", "Q3?"]))
        XCTAssertEqual(rules.view(for: 0).timeLimit, WhoSaidRules.writeSeconds)
        // The big screen gets the same clock to show.
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, WhoSaidRules.writeSeconds)

        // Time runs out with one answer: more time instead of guessing between nothing.
        act(rules, WhoSaidRules.Action.answer("Only me"), from: 1)
        let firstClock = rules.clock
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: firstClock), from: 0)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.view(for: 0).timeLimit, WhoSaidRules.extraSeconds)
        XCTAssertNotEqual(rules.clock, firstClock)

        // A stale clock and a guest calling time are both ignored.
        act(rules, WhoSaidRules.Action.answer("Me too"), from: 2)
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: firstClock), from: 0)
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 2)
        XCTAssertEqual(rules.phase, .write)

        // The host calls time with two answers in: on to guessing, on a fresh clock.
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.view(for: 0).timeLimit, WhoSaidRules.guessSeconds)

        // Only Ann and Di have two names to pick from. Ann guesses right, Di stalls, time runs out.
        let author = rules.order[rules.current]
        act(rules, WhoSaidRules.Action.guess(author, step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .guess)
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores[0], 1)
        XCTAssertEqual(rules.view(for: 0).guesses.count, 1)
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
    }

    func testWhoSaidThatMovesOnWhenNobodyAnswers() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy"], questions: ["Q1?", "Q2?", "Q3?"]))
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.round, 1, "the first time up adds time")
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.round, 2)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.view(for: 0).timeLimit, WhoSaidRules.writeSeconds)
    }

    func testWhoSaidThatOnOnePhoneHasNoClock() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy"], questions: ["Q1?", "Q2?", "Q3?"], onePhone: true))
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
        act(rules, WhoSaidRules.Action.answer("Mine"), from: 0)
        act(rules, WhoSaidRules.Action.timeUp(step: rules.step, clock: rules.clock), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.round, 1)
    }

    func testWhoSaidThatCanFinishMidRoundWithTheScoresSoFar() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy"], questions: ["Q1?", "Q2?", "Q3?"]))
        XCTAssertTrue(rules.canFinish)
        for seat in 0..<3 {
            act(rules, WhoSaidRules.Action.answer("A\(seat)"), from: seat)
        }
        // The first answer: one right guess, one wrong one.
        let author = rules.order[rules.current]
        let guessers = (0..<3).filter { $0 != author }
        act(rules, WhoSaidRules.Action.guess(guessers[0], step: rules.step), from: author)
        act(rules, WhoSaidRules.Action.guess(author, step: rules.step), from: guessers[0])
        act(rules, WhoSaidRules.Action.guess(guessers[0], step: rules.step), from: guessers[1])
        XCTAssertEqual(rules.phase, .reveal)
        act(rules, WhoSaidRules.Action.next, from: 0)
        // The second answer: a right guess is in when the host ends it, and it does not count.
        let next = rules.order[rules.current]
        act(rules, WhoSaidRules.Action.guess(next, step: rules.step), from: (0..<3).first { $0 != next } ?? 0)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertTrue(rules.canFinish)
        let clock = rules.clock
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertNotEqual(rules.clock, clock)
        XCTAssertEqual(rules.scores[guessers[0]], 1)
        XCTAssertEqual(rules.scores[author], 1)
        XCTAssertEqual(rules.scores.reduce(0, +), 2)
        XCTAssertEqual(rules.view(for: PartySeat.table).phase, .over)
        XCTAssertFalse(rules.canFinish)
    }

    func testBigGroupsGetTwoImposters() throws {
        let six = try XCTUnwrap(BlendRules(players: (0..<6).map { "P\($0)" }, topics: topics))
        XCTAssertEqual(six.fakers.count, 1)
        let seven = try XCTUnwrap(BlendRules(players: (0..<7).map { "P\($0)" }, topics: topics))
        XCTAssertEqual(seven.fakers.count, 2)
        XCTAssertEqual(seven.view(for: 0).imposters, 2)
        for seat in 0..<7 {
            XCTAssertEqual(seven.view(for: seat).isFaker, seven.fakers.contains(seat))
            act(seven, BlendRules.Action.seen, from: seat)
        }
        act(seven, BlendRules.Action.startVote, from: 0)
        // Everyone votes for the first Imposter; the first Imposter votes for the second.
        let first = seven.fakers[0]
        let second = seven.fakers[1]
        for seat in 0..<7 {
            act(seven, BlendRules.Action.vote(seat == first ? second : first), from: seat)
        }
        XCTAssertEqual(seven.phase, .guess)
        XCTAssertEqual(seven.caughtSeat, first)
        XCTAssertTrue(seven.isWaiting(for: first))
        XCTAssertFalse(seven.isWaiting(for: second))
        act(seven, BlendRules.Action.guess("nothing like it"), from: first)
        XCTAssertEqual(seven.phase, .result)
        // Imposters win or lose together: one was voted out and missed the word, so the room
        // wins and neither Imposter scores. Second's vote for a fellow Imposter is no find.
        XCTAssertEqual(seven.scores[first], 0)
        XCTAssertEqual(seven.scores[second], 0)
        XCTAssertEqual(seven.view(for: 0).verdict, .room)
        for seat in 0..<7 where !seven.fakers.contains(seat) {
            XCTAssertEqual(seven.scores[seat], BlendRules.findPoints)
        }

        // The same vote, but this time the caught Imposter guesses the word: the Imposters win,
        // both of them score, and catching the one who guessed it scores nothing.
        let again = try XCTUnwrap(BlendRules(players: (0..<7).map { "P\($0)" }, topics: topics))
        for seat in 0..<7 {
            act(again, BlendRules.Action.seen, from: seat)
        }
        act(again, BlendRules.Action.startVote, from: 0)
        let caught = again.fakers[0]
        let partner = again.fakers[1]
        for seat in 0..<7 {
            act(again, BlendRules.Action.vote(seat == caught ? partner : caught), from: seat)
        }
        act(again, BlendRules.Action.guess(again.secret), from: caught)
        XCTAssertEqual(again.view(for: 0).verdict, .imposters)
        XCTAssertEqual(again.scores[caught], BlendRules.stealPoints)
        XCTAssertEqual(again.scores[partner], BlendRules.escapePoints)
        XCTAssertEqual(again.scores.reduce(0, +), BlendRules.stealPoints + BlendRules.escapePoints)
        let result = seven.view(for: 0)
        XCTAssertEqual(result.caughtName, "P\(first)")
        XCTAssertEqual(result.escapedName, "P\(second)")
        XCTAssertEqual(Set(result.fakerSeats), Set(seven.fakers))
    }

    func testUndercoverImpostersGetANearMissWord() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics, undercover: true))
        let faker = rules.faker
        let fakerView = rules.view(for: faker)
        // The Imposter sees a real word from the topic, just not the secret, and doesn't know.
        XCTAssertFalse(fakerView.isFaker)
        XCTAssertEqual(fakerView.word, rules.decoy)
        XCTAssertNotEqual(rules.decoy, rules.secret)
        XCTAssertEqual(rules.view(for: (faker + 1) % 4).word, rules.secret)
        for seat in 0..<4 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        act(rules, BlendRules.Action.startVote, from: 0)
        for seat in 0..<4 {
            act(rules, BlendRules.Action.vote(seat == faker ? (faker + 1) % 4 : faker), from: seat)
        }
        // Caught: now they find out, and their own word is never one of the choices.
        let caught = rules.view(for: faker)
        XCTAssertTrue(caught.isFaker)
        XCTAssertTrue(caught.options.contains(rules.secret))
        XCTAssertFalse(caught.options.contains(rules.decoy))
        act(rules, BlendRules.Action.guess(rules.secret), from: faker)
        XCTAssertEqual(rules.view(for: 0).decoy, rules.decoy)
    }

    func testUndercoverUsesTheNearMissPairs() throws {
        let paired = [BlendTopic(name: "Fruit", words: topics[0].words, pairs: [["Apple", "Pear"]])]
        for _ in 0..<20 {
            let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: paired, undercover: true))
            XCTAssertEqual(Set([rules.secret, rules.decoy]), Set(["Apple", "Pear"]))
        }
        // A file without pairs still reads.
        let old = try JSONDecoder().decode(BlendTopic.self, from: Data(#"{"name":"Fruit","words":["Apple","Pear"]}"#.utf8))
        XCTAssertNil(old.pairs)
        XCTAssertTrue(old.nearMisses.isEmpty)
        // Every shipped pair is two different words from its own topic, and no word is in two pairs.
        let file = try XCTUnwrap(ContentStore.shared.partyFile("blend", as: BlendFile.self))
        for topic in file.topics + (file.wild ?? []) {
            let used = (topic.pairs ?? []).flatMap { $0 }
            XCTAssertEqual(Set(used).count, used.count, topic.name)
            XCTAssertTrue((topic.pairs ?? []).allSatisfy { $0.count == 2 }, topic.name)
            XCTAssertTrue(used.allSatisfy { topic.words.contains($0) }, topic.name)
            XCTAssertGreaterThanOrEqual(topic.nearMisses.count, 3, topic.name)
            // Every secret is one word: easy to hint at with one word, and fair to guess.
            for word in topic.words + used {
                XCTAssertTrue(word.allSatisfy { $0.isLetter }, topic.name + ": " + word)
            }
            XCTAssertEqual(Set(topic.words.map { $0.lowercased() }).count, topic.words.count, topic.name)
        }
    }

    func testTheImposterCanGoFirst() throws {
        var imposterFirst = false
        for _ in 0..<200 where !imposterFirst {
            let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: topics))
            imposterFirst = rules.view(for: 0).starter == rules.players[rules.faker]
        }
        XCTAssertTrue(imposterFirst, "going first should not prove you know the word")
    }

    func testMafiaOnOnePhoneTakesSomeoneWhoSatOutOutOfTheGame() throws {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"], onePhone: true))
        // Before anyone has played, the role moves to someone who has not looked at their card yet.
        let first = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        rules.setAway(first, true)
        XCTAssertFalse(rules.alive[first])
        XCTAssertEqual(rules.roles[first], .guest)
        XCTAssertEqual(rules.roles.filter { $0 == .devil }.count, 1)
        XCTAssertEqual(rules.phase, .reveal, "the game goes on with a Mafia who is at the table")
        XCTAssertFalse(rules.isWaiting(for: first))
        // Once the game is under way, the only Mafia leaving hands it to the town.
        for seat in 0..<5 where seat != first {
            act(rules, NightRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .night)
        let mafia = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        rules.setAway(mafia, true)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.winner, .guests)
    }

    func testImposterOnOnePhoneDealsAgainWhenTheImposterSitsOut() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics, onePhone: true))
        let faker = rules.faker
        rules.setAway(faker, true)
        XCTAssertEqual(rules.round, 1, "the same round, dealt again")
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertFalse(rules.fakers.isEmpty)
        XCTAssertFalse(rules.fakers.contains(faker), "the Imposter is someone still at the table")
    }

    func testCodeWordsCanSkipATeamThatLeftTheTable() throws {
        let words = (0..<40).map { "Word\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: ["Ann", "Bo", "Cy", "Di"], words: words, onePhone: true))
        act(rules, LinksRules.Action.start, from: PartySeat.table)
        let team = rules.turn
        // Not while the team is here to give a clue.
        act(rules, LinksRules.Action.endTurn, from: PartySeat.table)
        XCTAssertEqual(rules.turn, team)
        XCTAssertNotEqual(rules.view(for: PartySeat.table).teamGone, true)
        for seat in rules.members(of: team) {
            rules.setAway(seat, true)
        }
        XCTAssertEqual(rules.view(for: PartySeat.table).teamGone, true)
        XCTAssertFalse((0..<4).contains { rules.isWaiting(for: $0) })
        act(rules, LinksRules.Action.endTurn, from: PartySeat.table)
        XCTAssertEqual(rules.turn, team.other)
        XCTAssertEqual(rules.phase, .clue)
    }

    func testSittingOutOnOnePhoneLastsOneGame() throws {
        let room = try XCTUnwrap(PartyRoom(pass: .sync, names: ["Ann", "Bo", "Cy"]))
        XCTAssertTrue(room.waiting.contains(2))
        room.sitOut(2)
        XCTAssertFalse(room.waiting.contains(2))
        room.finishNow()
        XCTAssertTrue(room.waiting.isEmpty)
        room.playAgain(PartyCoder.encode(SyncRules.Action.again))
        XCTAssertTrue(room.waiting.contains(2), "everyone on the list is asked again in the next game")
    }

    func testImposterOnOnePhoneShowsTheCatchBeforePassingThePhone() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: topics, onePhone: true))
        let faker = rules.faker
        for seat in 0..<3 {
            act(rules, BlendRules.Action.seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .clues)
        // Someone forgot their word: the phone goes back to them for another look.
        let other = (faker + 1) % 3
        act(rules, BlendRules.Action.forgot(other), from: PartySeat.table)
        XCTAssertTrue(rules.isWaiting(for: other))
        XCTAssertTrue(rules.view(for: other).rechecking)
        XCTAssertEqual(rules.view(for: other).word, rules.secret)
        act(rules, BlendRules.Action.seen, from: other)
        XCTAssertFalse(rules.isWaiting(for: other))
        XCTAssertEqual(rules.phase, .clues)

        // The Imposter gets caught. The table sees it before the phone goes to them.
        act(rules, BlendRules.Action.startVote, from: PartySeat.table)
        for seat in 0..<3 {
            act(rules, BlendRules.Action.vote(seat == faker ? other : faker), from: seat)
        }
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertFalse(rules.isWaiting(for: faker))
        XCTAssertTrue(rules.view(for: PartySeat.table).guessHandoff)
        act(rules, BlendRules.Action.ready, from: PartySeat.table)
        XCTAssertTrue(rules.isWaiting(for: faker))
        XCTAssertFalse(rules.view(for: PartySeat.table).guessHandoff)
    }

    func testDoodleChainsMoveAroundTheGroup() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy"], prompts: ["Cat", "Dog", "Fish", "Bird"]))
        XCTAssertEqual(rules.steps, 3)
        XCTAssertEqual(rules.view(for: 0).task, .write)
        XCTAssertNotNil(rules.view(for: 0).prompt)
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.write("W\(seat)"), from: seat)
        }
        XCTAssertEqual(rules.step, 1)
        // Seat 0 now draws the chain that seat 2 started.
        let drawView = rules.view(for: 0)
        XCTAssertEqual(drawView.task, .draw)
        XCTAssertEqual(drawView.prompt, "W2")
        act(rules, DoodleRules.Action.write("not a drawing"), from: 0)
        XCTAssertTrue(rules.isWaiting(for: 0))
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: seat)
        }
        XCTAssertEqual(rules.view(for: 0).task, .guess)
        XCTAssertNotNil(rules.view(for: 0).drawing)
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.write("G\(seat)"), from: seat)
        }
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertTrue(rules.chains.allSatisfy { $0.count == 3 })
        XCTAssertEqual(rules.view(for: 1).shown.count, 1)
        XCTAssertEqual(rules.view(for: 1).shown.first?.text, "W0")
        // Nothing scores before it is shown. The host can turn every page and skip every owner's picks.
        XCTAssertEqual(rules.scores, [0, 0, 0])
        var moves = 0
        while rules.phase != .over && moves < 30 {
            if rules.phase == .pick {
                act(rules, DoodleRules.Action.skipWaiting, from: 0)
            } else {
                act(rules, DoodleRules.Action.next(rules.position), from: 0)
            }
            moves += 1
        }
        XCTAssertEqual(rules.phase, .over)
        // The end shows the owners' picks, not a whole book. Nobody picked, so there are none.
        let end = rules.view(for: 1)
        XCTAssertTrue(end.shown.isEmpty)
        XCTAssertTrue(end.best.isEmpty)
    }

    func testSketchyMatchesAGuessLikeAPersonWould() {
        XCTAssertTrue(DoodleMatch.matches("A Cat", "cat"))
        XCTAssertTrue(DoodleMatch.matches("cats!", "The cat"))
        XCTAssertTrue(DoodleMatch.matches("puppy", "Puppies"))
        XCTAssertTrue(DoodleMatch.matches("boxes", "a box"))
        XCTAssertTrue(DoodleMatch.matches("icecream", "Ice cream"))
        XCTAssertTrue(DoodleMatch.matches("rocket pizza", "Pizza on a rocket"))
        XCTAssertTrue(DoodleMatch.matches("Raccoon doing taxes", "A raccoon filing its taxes"))
        XCTAssertTrue(DoodleMatch.matches("It's a caf\u{E9}", "cafe"))
        XCTAssertTrue(DoodleMatch.matches("elephent", "Elephant"), "one slip in a long word")
        XCTAssertFalse(DoodleMatch.matches("horse", "house"), "short words a letter apart are different things")
        XCTAssertFalse(DoodleMatch.matches("dog", "cat"))
        XCTAssertFalse(DoodleMatch.matches("", "cat"))
        XCTAssertFalse(DoodleMatch.matches("   ", "cat"))
        XCTAssertFalse(DoodleMatch.matches("cat dog house tree sun", "cat"), "listing every idea doesn't count")
        XCTAssertFalse(DoodleMatch.matches("moon", "The moon eating cheese"), "one word of three is not enough")
        XCTAssertTrue(DoodleMatch.matches("moon cheese", "The moon eating cheese"))
    }

    func testSketchyScoresNailedItPicksAndBooksThatMakeItAround() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy"], prompts: ["Cat", "Dog", "Fish"]))
        let words = ["Cat", "Dog", "Fish"]
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.write(words[seat]), from: seat)
        }
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: seat)
        }
        // Book c is guessed by seat c + 2 and was drawn by seat c + 1.
        let guesses = ["Horse", "Fishes", "a cat!"]
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.write(guesses[seat]), from: seat)
        }
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, 0, 0], "nothing scores before it is shown")

        // Ann's book. A Next from an older screen is ignored, so two taps never skip a page.
        let at = rules.position
        act(rules, DoodleRules.Action.next(at), from: 0)
        act(rules, DoodleRules.Action.next(at), from: 0)
        XCTAssertEqual(rules.revealCount, 2)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        act(rules, DoodleRules.Action.next(rules.position), from: 0)
        XCTAssertEqual(rules.phase, .pick)
        // Cy nailed Bo's drawing: 2 each. "A cat!" came back to "Cat": 1 for everyone in the book.
        XCTAssertEqual(rules.scores, [1, 3, 3])
        let ending = rules.view(for: 1)
        XCTAssertTrue(ending.survived)
        XCTAssertEqual(ending.finale?.match, true)
        XCTAssertEqual(ending.finale?.drawer, "Bo")
        XCTAssertEqual(ending.opener?.text, "Cat")

        // Only the owner picks: one best drawing, one best guess, never the first page.
        XCTAssertTrue(rules.view(for: 0).canPick)
        XCTAssertFalse(rules.view(for: 1).canPick)
        XCTAssertTrue(rules.isWaiting(for: 0))
        XCTAssertFalse(rules.isWaiting(for: 1))
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 1), from: 1)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 0), from: 0)
        XCTAssertTrue(rules.picks[0, default: []].isEmpty)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 1), from: 0)
        XCTAssertEqual(rules.phase, .pick, "the best guess is still to pick")
        XCTAssertFalse(rules.view(for: 0).pickDrawing)
        XCTAssertTrue(rules.view(for: 0).pickGuess)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 1), from: 0)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 2), from: 0)
        XCTAssertEqual(rules.phase, .results)
        XCTAssertEqual(rules.picks[0], [1, 2])
        XCTAssertEqual(rules.scores, [1, 4, 4])
        let gains = rules.view(for: 0).gains
        XCTAssertEqual(gains.first { $0.name == "Bo" }?.points, 4)
        XCTAssertEqual(gains.first { $0.name == "Bo" }?.bestDrawing, true)
        XCTAssertEqual(gains.first { $0.name == "Cy" }?.bestGuess, true)
        XCTAssertEqual(gains.first { $0.name == "Ann" }?.survived, true)

        // Cy owns neither this book nor the next, so Cy can't move on. Bo opens Bo's own book.
        act(rules, DoodleRules.Action.next(rules.position), from: 2)
        XCTAssertEqual(rules.phase, .results)
        act(rules, DoodleRules.Action.next(rules.position), from: 1)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.revealChain, 1)
        XCTAssertTrue(rules.view(for: 1).canAdvance)
        XCTAssertFalse(rules.view(for: 2).canAdvance)

        // Bo flips through. "Horse" is not "Dog": no points. The host skips Bo's picks.
        act(rules, DoodleRules.Action.next(rules.position), from: 1)
        act(rules, DoodleRules.Action.next(rules.position), from: 1)
        XCTAssertEqual(rules.phase, .pick)
        XCTAssertEqual(rules.scores, [1, 4, 4])
        act(rules, DoodleRules.Action.skipWaiting, from: 1)
        XCTAssertEqual(rules.phase, .pick, "only the host can skip")
        act(rules, DoodleRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .results)

        // Cy's book: Bo nailed Ann's drawing, and it came back as fish. Cy runs out of time to pick.
        act(rules, DoodleRules.Action.next(rules.position), from: 2)
        act(rules, DoodleRules.Action.next(rules.position), from: 2)
        act(rules, DoodleRules.Action.next(rules.position), from: 2)
        XCTAssertEqual(rules.phase, .pick)
        act(rules, DoodleRules.Action.timeUp, from: 0)
        XCTAssertEqual(rules.phase, .pick, "too early to call time")
        rules.now = { Date().addingTimeInterval(DoodleRules.pickSeconds + 5) }
        act(rules, DoodleRules.Action.timeUp, from: 1)
        XCTAssertEqual(rules.phase, .pick, "only the host calls time")
        act(rules, DoodleRules.Action.timeUp, from: 0)
        XCTAssertEqual(rules.phase, .results)
        act(rules, DoodleRules.Action.next(rules.position), from: 2)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [4, 7, 5])
        let end = rules.view(for: 0)
        XCTAssertEqual(end.scores.first?.name, "Bo")
        XCTAssertEqual(end.best.map(\.index), [1, 2])
        XCTAssertTrue(end.best.allSatisfy(\.picked))
    }

    func testSketchyOwnersNeverPickTheirOwnDrawing() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy", "Di"], prompts: ["A", "B", "C", "D"]))
        XCTAssertTrue(rules.ownerDraws)
        for step in 0..<rules.steps {
            for seat in 0..<4 {
                if rules.task(at: step) == .draw {
                    act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: seat)
                } else {
                    act(rules, DoodleRules.Action.write("S\(step)P\(seat)"), from: seat)
                }
            }
        }
        XCTAssertEqual(rules.phase, .reveal)
        for _ in 0..<4 {
            act(rules, DoodleRules.Action.next(rules.position), from: 0)
        }
        XCTAssertEqual(rules.phase, .pick)
        // Ann wrote page one and drew page two of her own book.
        XCTAssertEqual(rules.chains[0][1].author, 0)
        let view = rules.view(for: 0)
        XCTAssertEqual(view.moments.first { $0.index == 1 }?.pickable, false)
        XCTAssertEqual(view.moments.first { $0.index == 3 }?.pickable, true)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 1), from: 0)
        XCTAssertTrue(rules.picks[0, default: []].isEmpty)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 3), from: 0)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 4), from: 0)
        XCTAssertEqual(rules.phase, .results)
        XCTAssertEqual(rules.picks[0], [3, 4])
    }

    func testSketchyCanFinishWithTheBooksShownSoFar() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy"], prompts: ["Cat", "Dog", "Fish"]))
        XCTAssertTrue(rules.canFinish, "it can end even while the books go around")
        let words = ["Cat", "Dog", "Fish"]
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.write(words[seat]), from: seat)
        }
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: seat)
        }
        let guesses = ["Horse", "Fishes", "a cat!"]
        for seat in 0..<3 {
            act(rules, DoodleRules.Action.write(guesses[seat]), from: seat)
        }
        // Ann's book plays out and she picks her favorites.
        act(rules, DoodleRules.Action.next(rules.position), from: 0)
        act(rules, DoodleRules.Action.next(rules.position), from: 0)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 1), from: 0)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 2), from: 0)
        XCTAssertEqual(rules.phase, .results)
        XCTAssertEqual(rules.scores, [1, 4, 4])
        // Bo's book opens, then the host ends it. Cy's book, where Bo nailed it, is never shown and scores nothing.
        act(rules, DoodleRules.Action.next(rules.position), from: 1)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [1, 4, 4])
        let end = rules.view(for: PartySeat.table)
        XCTAssertNil(end.timeLeft)
        XCTAssertEqual(end.best.map(\.index), [1, 2])
        XCTAssertTrue(end.best.allSatisfy(\.picked))
        XCTAssertEqual(end.scores.first?.score, 4)
        XCTAssertFalse(rules.canFinish)
    }

    func testSketchyClockRunsOutAndSendsWhatIsThere() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy"], prompts: ["Cat", "Dog", "Fish"]))
        let start = rules.view(for: 0)
        XCTAssertEqual(start.timeLimit, DoodleRules.writeSeconds)
        XCTAssertEqual(start.timeLeft ?? 0, DoodleRules.writeSeconds, accuracy: 1)
        XCTAssertEqual(start.passTo, "Bo")
        act(rules, DoodleRules.Action.write("Hat"), from: 0)
        act(rules, DoodleRules.Action.timeUp, from: 0)
        XCTAssertEqual(rules.step, 0, "too early to call time")
        rules.now = { Date().addingTimeInterval(DoodleRules.writeSeconds + 1) }
        act(rules, DoodleRules.Action.timeUp, from: 0)
        XCTAssertEqual(rules.step, 1)
        // The ones who ran out of time keep the word they were dealt.
        XCTAssertEqual(rules.chains[0][0].text, "Hat")
        XCTAssertFalse(rules.chains[1][0].skipped)
        let drawing = rules.view(for: 1)
        XCTAssertEqual(drawing.task, .draw)
        XCTAssertEqual(drawing.from, "Ann")
        XCTAssertEqual(drawing.prompt, "Hat")
        XCTAssertEqual(drawing.timeLimit, DoodleRules.drawSeconds)
        XCTAssertEqual(drawing.timeLeft ?? 0, DoodleRules.drawSeconds, accuracy: 1)
    }

    func testSketchyOnOnePhoneIsUntimedAndOwnersPickOnTheSharedScreen() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy"], prompts: ["Cat", "Dog", "Fish"], onePhone: true))
        XCTAssertNil(rules.view(for: 0).timeLeft)
        XCTAssertEqual(rules.stepTitle(for: 0), L("doodle.step.write"))
        for step in 0..<rules.steps {
            for seat in 0..<3 {
                if rules.task(at: step) == .draw {
                    act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: seat)
                } else {
                    act(rules, DoodleRules.Action.write("W\(step)\(seat)"), from: seat)
                }
            }
        }
        XCTAssertEqual(rules.phase, .reveal)
        act(rules, DoodleRules.Action.next(rules.position), from: PartySeat.table)
        act(rules, DoodleRules.Action.next(rules.position), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .pick)
        XCTAssertNil(rules.view(for: PartySeat.table).timeLeft)
        // Nobody is handed the phone: Ann picks on the shared screen in front of everyone.
        XCTAssertTrue((0..<3).allSatisfy { !rules.isWaiting(for: $0) })
        XCTAssertTrue(rules.view(for: PartySeat.table).canPick)
        XCTAssertEqual(rules.view(for: PartySeat.table).picker, "Ann")
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 1), from: 0)
        XCTAssertTrue(rules.picks[0, default: []].isEmpty)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 1), from: PartySeat.table)
        act(rules, DoodleRules.Action.pick(chain: 0, entry: 2), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .results)
        XCTAssertGreaterThan(rules.scores.reduce(0, +), 0)
    }

    func testSketchyFullGameWithBotsEndsWithRealScores() throws {
        let room = PartyRoom(host: "Host", device: "host", game: .doodle, network: false)
        for name in ["Ava", "Ben", "Cleo", "Dev"] {
            room.addBot(BotLink(name: name, delay: 0))
        }
        room.start()
        XCTAssertEqual(room.stage, .playing)
        var moves = 0
        var view = try XCTUnwrap(PartyCoder.decode(DoodleRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(view.steps, 5)
        while view.phase != .over && moves < 300 {
            if let action = DoodleRules.bot(view) {
                room.send(PartyCoder.encode(action), seat: 0)
            } else if view.canAdvance {
                room.send(PartyCoder.encode(DoodleRules.Action.next(view.position)), seat: 0)
            } else {
                room.send(PartyCoder.encode(DoodleRules.Action.skipWaiting), seat: 0)
            }
            moves += 1
            view = try XCTUnwrap(PartyCoder.decode(DoodleRules.View.self, try XCTUnwrap(room.views[0])))
        }
        XCTAssertEqual(view.phase, .over)
        // Every owner picked a best drawing and a best guess, so nobody can end on a four-way zero.
        XCTAssertEqual(view.best.count, 10)
        XCTAssertGreaterThan(view.scores.first?.score ?? 0, 0)
        XCTAssertGreaterThanOrEqual(view.scores.map(\.score).reduce(0, +), 10)
    }

    func testSketchyChainsAlwaysEndOnAGuess() throws {
        let prompts = (0..<12).map { "Prompt \($0)" }
        for (count, steps) in [(3, 3), (4, 5), (5, 5), (6, 7), (8, 9), (9, 9), (10, 9), (12, 9)] {
            let rules = try XCTUnwrap(DoodleRules(players: (0..<count).map { "P\($0)" }, prompts: prompts))
            XCTAssertEqual(rules.steps, steps, "\(count) players")
            XCTAssertEqual(rules.task(at: rules.steps - 1), .guess, "\(count) players")
        }
    }

    func testSketchyEveryPlayerIsInEveryChainWithFour() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy", "Di"], prompts: ["A", "B", "C", "D"]))
        XCTAssertEqual(rules.steps, 5)
        for step in 0..<rules.steps {
            // Every step, each chain is worked on by exactly one player.
            let chains = Set((0..<4).map { rules.chain(for: $0, step: step) })
            XCTAssertEqual(chains.count, 4, "step \(step)")
        }
        for chain in 0..<4 {
            let authors = (0..<rules.steps).map { step in (0..<4).first { rules.chain(for: $0, step: step) == chain }! }
            XCTAssertEqual(Set(authors).count, 4, "chain \(chain) visits everyone")
            XCTAssertEqual(authors[0], authors[1], "the writer draws their own prompt")
            XCTAssertNotEqual(authors.last, authors[0], "nobody guesses their own chain")
        }
    }

    func testSketchySkippedTurnsNeverLeaveABlank() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"], prompts: ["A", "B", "C", "D", "E"]))
        XCTAssertEqual(rules.steps, 5)
        for seat in 0..<5 {
            act(rules, DoodleRules.Action.write("W\(seat)"), from: seat)
        }
        // Ed leaves before drawing anything.
        rules.setAway(4, true)
        for seat in 0..<4 {
            act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: seat)
        }
        XCTAssertEqual(rules.step, 2)
        // Nobody drew the chain Ed had, so whoever guesses it gets the words instead of a blank page.
        let wordsOnly = rules.view(for: 0)
        XCTAssertEqual(wordsOnly.task, .guess)
        XCTAssertNil(wordsOnly.drawing)
        XCTAssertEqual(wordsOnly.prompt, "W3")
        for seat in 0..<4 {
            act(rules, DoodleRules.Action.write("G\(seat)"), from: seat)
        }
        for seat in 0..<4 {
            act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: seat)
        }
        // Ed's second drawing is the last real drawing in that chain, passed along.
        XCTAssertTrue(rules.chains[1][3].skipped)
        XCTAssertEqual(rules.chains[1][3].drawing, rules.chains[1][1].drawing)
        for seat in 0..<4 {
            act(rules, DoodleRules.Action.write("H\(seat)"), from: seat)
        }
        XCTAssertEqual(rules.phase, .reveal)
        for chain in rules.chains {
            XCTAssertEqual(chain.count, 5)
            for (step, entry) in chain.enumerated() {
                XCTAssertNotEqual(entry.text, "?")
                let words = !(entry.text ?? "").isEmpty
                let drawing = !(entry.drawing?.isEmpty ?? true)
                XCTAssertTrue(words || drawing, "a blank step")
                XCTAssertEqual(entry.skipped, entry.author == 4 && step > 0)
            }
        }
        XCTAssertTrue(rules.view(for: 0).shown.allSatisfy { $0.skipped == ($0.author == "Ed" && $0.index > 0) })
    }

    func testSketchyDontWaitGivesPencilsDownFirst() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy"], prompts: ["A", "B", "C"]))
        // Nothing half done on the first step, so it moves on at once.
        act(rules, DoodleRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.step, 1)
        act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: 0)
        act(rules, DoodleRules.Action.skipWaiting, from: 1)
        XCTAssertFalse(rules.view(for: 0).hurry, "only the host can hurry the room")
        act(rules, DoodleRules.Action.skipWaiting, from: 0)
        XCTAssertTrue(rules.view(for: 1).hurry)
        XCTAssertEqual(rules.step, 1, "the drawings in progress get a few seconds")
        act(rules, DoodleRules.Action.timeUp, from: 0)
        XCTAssertEqual(rules.step, 1, "too early to call time")
        act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: 1)
        act(rules, DoodleRules.Action.draw(DoodleRules.botDrawing()), from: 2)
        XCTAssertEqual(rules.step, 2)
        XCTAssertFalse(rules.view(for: 0).hurry)
    }

    func testDoodleDoesNotWaitForSomeoneWhoLeft() throws {
        let rules = try XCTUnwrap(DoodleRules(players: ["Ann", "Bo", "Cy"], prompts: ["Cat", "Dog", "Fish"]))
        act(rules, DoodleRules.Action.write("Hat"), from: 0)
        act(rules, DoodleRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.step, 1)
        XCTAssertTrue(rules.chains.allSatisfy { $0.count == 1 })
        rules.setAway(2, true)
        act(rules, DoodleRules.Action.draw(DoodleDrawing()), from: 0)
        act(rules, DoodleRules.Action.draw(DoodleDrawing()), from: 1)
        XCTAssertEqual(rules.step, 2)
    }

    func testADrawingIsKeptSmall() {
        var drawing = DoodleDrawing()
        drawing.strokes = [DoodleStroke(color: 99, width: -3, points: Array(repeating: 2000, count: 20000))]
        let cleaned = drawing.cleaned()
        XCTAssertLessThanOrEqual(cleaned.pointCount, DoodleDrawing.maxPoints)
        XCTAssertEqual(cleaned.strokes[0].color, DoodleDrawing.palette.count - 1)
        XCTAssertEqual(cleaned.strokes[0].width, 0)
        XCTAssertTrue(cleaned.strokes[0].points.allSatisfy { $0 == 1000 })
    }

    func testVibeCheckScoresTheCloseGuesses() throws {
        let scales = (0..<6).map { VibeScale(q: "Q\($0)", low: "Low", high: "High") }
        let rules = try XCTUnwrap(VibeRules(players: ["Ann", "Bo", "Cy"], scales: scales))
        act(rules, VibeRules.Action.answer(me: 20, guess: 50), from: 0)
        act(rules, VibeRules.Action.answer(me: 50, guess: 40), from: 1)
        XCTAssertEqual(rules.phase, .answer)
        act(rules, VibeRules.Action.answer(me: 80, guess: 100), from: 2)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.average, 50)
        // Ann's guess is right on the room: a Bullseye on top of the perfect 100.
        XCTAssertEqual(rules.scores, [150, 60, 0])
        let view = rules.view(for: 0)
        XCTAssertEqual(view.closest, "Ann")
        XCTAssertEqual(view.bullseye, "Ann")
        XCTAssertEqual(view.best, [0])
        XCTAssertEqual(view.dots.count, 3)
        XCTAssertEqual(view.dots.first { $0.seat == 1 }?.off, 10)
        XCTAssertEqual(view.multiplier, 1)
        XCTAssertNil(view.spotlight)
        // 20 and 80 sit the same distance out, so neither is on their own.
        XCTAssertNil(view.outlier)
        var asked = [view.scale.q]
        for round in 2...4 {
            act(rules, VibeRules.Action.next, from: 0)
            asked.append(rules.view(for: 0).scale.q)
            XCTAssertNil(rules.spotlightSeat)
            for seat in 0..<3 {
                act(rules, VibeRules.Action.answer(me: 50, guess: 50), from: seat)
            }
            // Everyone in the same spot: nobody is an outlier, and the best guess is shared.
            let same = rules.view(for: 0)
            XCTAssertNil(same.outlier)
            XCTAssertEqual(same.closest, "Ann & Bo & Cy")
            XCTAssertEqual(same.best, [0, 1, 2])
            XCTAssertEqual(same.multiplier, round == 4 ? 2 : 1, "round 4 counts double")
        }
        // Rounds 2 and 3 add 150 each, round 4 adds 300.
        XCTAssertEqual(rules.scores, [750, 660, 600])
        // The final: Ann and Cy were furthest from the room all game, so one of them takes the Spotlight.
        act(rules, VibeRules.Action.next, from: 0)
        asked.append(rules.view(for: 0).scale.q)
        let spot = try XCTUnwrap(rules.spotlightSeat)
        XCTAssertTrue([0, 2].contains(spot))
        let finale = rules.view(for: spot)
        XCTAssertTrue(finale.inSpotlight)
        XCTAssertEqual(finale.spotlight, rules.players[spot])
        XCTAssertEqual(finale.multiplier, 3)
        let guessers = (0..<3).filter { $0 != spot }
        act(rules, VibeRules.Action.answer(me: 50, guess: 70), from: guessers[0])
        act(rules, VibeRules.Action.answer(me: 50, guess: 40), from: guessers[1])
        XCTAssertFalse(rules.view(for: 0).canSkip, "the final waits for the Spotlight")
        let before = rules.scores
        act(rules, VibeRules.Action.answer(me: 70, guess: 10), from: spot)
        XCTAssertEqual(rules.phase, .reveal)
        let reveal = rules.view(for: 0)
        XCTAssertEqual(reveal.average, 70, "everyone aimed at the Spotlight's own answer")
        XCTAssertEqual(reveal.dots.map(\.seat), guessers)
        XCTAssertEqual(reveal.bullseye, rules.players[guessers[0]])
        XCTAssertNil(reveal.outlier)
        // A Bullseye at triple, nothing for 30 off, and the Spotlight scores 5 a step for the room's 15 average miss, tripled.
        XCTAssertEqual(rules.scores[guessers[0]], before[guessers[0]] + 450)
        XCTAssertEqual(rules.scores[guessers[1]], before[guessers[1]])
        XCTAssertEqual(reveal.spotlightMiss, 15)
        XCTAssertEqual(reveal.spotlightPoints, 225)
        XCTAssertEqual(rules.scores[spot], before[spot] + 225)
        act(rules, VibeRules.Action.next, from: 0)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.view(for: 0).multiplier, 1)
        // A second game starts on a question the first one didn't ask.
        XCTAssertEqual(Set(asked).count, 5)
        act(rules, VibeRules.Action.again, from: 0)
        XCTAssertEqual(rules.round, 1)
        XCTAssertNil(rules.spotlightSeat)
        XCTAssertFalse(asked.contains(rules.view(for: 0).scale.q))
    }

    func testBeHonestPointsEscalate() {
        XCTAssertEqual((1...5).map { VibeRules.multiplier(round: $0) }, [1, 1, 1, 2, 3])
        XCTAssertEqual(VibeRules.points(off: 0, multiplier: 1), 150)
        XCTAssertEqual(VibeRules.points(off: 2, multiplier: 1), 142, "within 2 is still a Bullseye")
        XCTAssertEqual(VibeRules.points(off: 3, multiplier: 1), 88)
        XCTAssertEqual(VibeRules.points(off: 30, multiplier: 1), 0)
        XCTAssertEqual(VibeRules.points(off: 10, multiplier: 2), 120)
    }

    func testBeHonestClockGivesMoreTimeThenMovesOn() throws {
        let scales = (0..<6).map { VibeScale(q: "Q\($0)", low: "Low", high: "High") }
        let rules = try XCTUnwrap(VibeRules(players: ["Ann", "Bo", "Cy"], scales: scales))
        let start = rules.view(for: 0)
        XCTAssertEqual(start.timeLimit, VibeRules.answerSeconds)
        act(rules, VibeRules.Action.answer(me: 30, guess: 40), from: 1)
        // Only the host calls time.
        act(rules, VibeRules.Action.timeUp(step: start.step, clock: start.clock), from: 1)
        XCTAssertEqual(rules.view(for: 0).clock, start.clock)
        // One answer is no room to read: a little more time instead of a dead end.
        act(rules, VibeRules.Action.timeUp(step: start.step, clock: start.clock), from: 0)
        XCTAssertEqual(rules.phase, .answer)
        let extra = rules.view(for: 0)
        XCTAssertEqual(extra.clock, start.clock + 1)
        XCTAssertEqual(extra.timeLimit, VibeRules.extraSeconds)
        // The first clock running out a second time changes nothing.
        act(rules, VibeRules.Action.timeUp(step: start.step, clock: start.clock), from: 0)
        XCTAssertEqual(rules.view(for: 0).clock, extra.clock)
        // Once the extra time is up too, whoever answered is the room.
        act(rules, VibeRules.Action.timeUp(step: extra.step, clock: extra.clock), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.average, 30)
        XCTAssertEqual(rules.scores, [0, 60, 0])
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
    }

    func testBeHonestSpotlightPassesOnWhenTheyLeave() throws {
        let scales = (0..<6).map { VibeScale(q: "Q\($0)", low: "Low", high: "High") }
        let rules = try XCTUnwrap(VibeRules(players: ["Ann", "Bo", "Cy", "Di"], scales: scales))
        for _ in 1..<VibeRules.rounds {
            for seat in 0..<4 {
                act(rules, VibeRules.Action.answer(me: seat == 3 ? 100 : 40, guess: 50), from: seat)
            }
            XCTAssertEqual(rules.phase, .reveal)
            act(rules, VibeRules.Action.next, from: 0)
        }
        // Di put herself furthest from the room every round: she is the hardest to read.
        XCTAssertEqual(rules.spotlightSeat, 3)
        let finale = rules.view(for: 3)
        XCTAssertTrue(finale.inSpotlight)
        XCTAssertEqual(finale.spotlight, "Di")
        XCTAssertFalse(rules.view(for: 0).inSpotlight)
        act(rules, VibeRules.Action.answer(me: 50, guess: 50), from: 0)
        // Di leaves before answering: someone else takes the Spotlight, and the final starts over.
        rules.setAway(3, true)
        let next = try XCTUnwrap(rules.spotlightSeat)
        XCTAssertNotEqual(next, 3)
        XCTAssertTrue(rules.answers.isEmpty)
        XCTAssertGreaterThan(rules.view(for: 0).clock, finale.clock)
        for seat in 0..<3 {
            act(rules, VibeRules.Action.answer(me: 80, guess: 80), from: seat)
        }
        XCTAssertEqual(rules.phase, .reveal)
        let reveal = rules.view(for: 0)
        XCTAssertEqual(reveal.average, 80)
        XCTAssertEqual(reveal.dots.count, 2)
        XCTAssertEqual(reveal.dots.map(\.points), [450, 450])
        XCTAssertEqual(reveal.spotlightMiss, 0)
        XCTAssertEqual(reveal.spotlightPoints, 0)
    }

    func testBeHonestCanFinishMidRound() throws {
        let scales = (0..<6).map { VibeScale(q: "Q\($0)", low: "Low", high: "High") }
        let rules = try XCTUnwrap(VibeRules(players: ["Ann", "Bo", "Cy"], scales: scales))
        XCTAssertTrue(rules.canFinish)
        act(rules, VibeRules.Action.answer(me: 20, guess: 50), from: 0)
        act(rules, VibeRules.Action.answer(me: 50, guess: 40), from: 1)
        act(rules, VibeRules.Action.answer(me: 80, guess: 100), from: 2)
        XCTAssertEqual(rules.scores, [150, 60, 0])
        act(rules, VibeRules.Action.next, from: 0)
        // Halfway through round 2: the unfinished round is dropped, the revealed one counts.
        act(rules, VibeRules.Action.answer(me: 50, guess: 50), from: 0)
        XCTAssertTrue(rules.canFinish)
        let clock = rules.view(for: 0).clock
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.canFinish)
        XCTAssertEqual(rules.scores, [150, 60, 0])
        let over = rules.view(for: 0)
        XCTAssertEqual(over.scores.first?.name, "Ann")
        XCTAssertEqual(over.timeLimit, 0)
        XCTAssertNil(over.spotlight)
        // The old clock and late answers change nothing now.
        act(rules, VibeRules.Action.timeUp(step: rules.step, clock: clock), from: 0)
        act(rules, VibeRules.Action.answer(me: 50, guess: 50), from: 1)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [150, 60, 0])
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        // Play again starts a fresh game.
        act(rules, VibeRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .answer)
        XCTAssertEqual(rules.round, 1)
        XCTAssertTrue(rules.canFinish)
    }

    func testVibeCheckOnlyCallsOutARealOutlier() throws {
        let scales = (0..<6).map { VibeScale(q: "Q\($0)", low: "Low", high: "High") }
        let rules = try XCTUnwrap(VibeRules(players: ["Ann", "Bo", "Cy", "Di"], scales: scales))
        // Nobody scores when the guesses are way off: no best guess at all.
        act(rules, VibeRules.Action.answer(me: 50, guess: 0), from: 0)
        XCTAssertFalse(rules.view(for: 0).canSkip, "one answer is no room to read")
        act(rules, VibeRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .answer)
        act(rules, VibeRules.Action.answer(me: 50, guess: 0), from: 1)
        act(rules, VibeRules.Action.answer(me: 55, guess: 100), from: 2)
        act(rules, VibeRules.Action.answer(me: 95, guess: 100), from: 3)
        XCTAssertEqual(rules.average, 63)
        let view = rules.view(for: 0)
        XCTAssertEqual(view.outlier, "Di")
        XCTAssertNil(view.closest)
        XCTAssertEqual(view.best, [])
    }

    func testBuzzInPoints() {
        XCTAssertEqual(BuzzRules.points(right: true, time: 0, timed: true, double: false, streak: 1), 1000)
        XCTAssertEqual(BuzzRules.points(right: true, time: 15, timed: true, double: false, streak: 1), 500)
        XCTAssertEqual(BuzzRules.points(right: true, time: 7.5, timed: true, double: false, streak: 1), 750)
        XCTAssertEqual(BuzzRules.points(right: true, time: 3, timed: false, double: false, streak: 1), 1000)
        XCTAssertEqual(BuzzRules.points(right: true, time: 0, timed: false, double: false, streak: 3), 1100)
        XCTAssertEqual(BuzzRules.points(right: true, time: 0, timed: false, double: true, streak: 1), 2000)
        XCTAssertEqual(BuzzRules.points(right: false, time: 0, timed: false, double: true, streak: 0), -250)
        XCTAssertEqual(BuzzRules.points(right: false, time: 0, timed: false, double: false, streak: 0), 0)
    }

    func testBuzzInPlaysTenQuestions() throws {
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo"], questions: questions, timed: false))
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
        let right = rules.correct
        XCTAssertEqual(rules.view(for: 0).answers[right], "Right")
        act(rules, BuzzRules.Action.answer(right, double: false), from: 0)
        act(rules, BuzzRules.Action.answer((right + 1) % 4, double: true), from: 1)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [1000, 0])
        XCTAssertEqual(rules.view(for: 1).correct, right)
        XCTAssertFalse(rules.view(for: 1).doubleLeft, "the Double is used up")
        // Passed around one phone nothing is timed, so nobody was "fastest".
        XCTAssertNil(rules.view(for: 0).fastest)
        XCTAssertEqual(rules.view(for: 0).rightCount, 1)
        // Time is only called by the host, and only on a timed game.
        for _ in 0..<9 {
            act(rules, BuzzRules.Action.next, from: 0)
            act(rules, BuzzRules.Action.timeUp, from: 0)
            XCTAssertEqual(rules.phase, .question)
            act(rules, BuzzRules.Action.skipWaiting, from: 1)
            XCTAssertEqual(rules.phase, .question)
            act(rules, BuzzRules.Action.skipWaiting, from: 0)
            XCTAssertEqual(rules.phase, .reveal)
        }
        act(rules, BuzzRules.Action.next, from: 0)
        XCTAssertEqual(rules.phase, .over)
    }

    func testTriviaCanFinishMidQuestionWithTheScoresSoFar() throws {
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo"], questions: questions, timed: false))
        XCTAssertTrue(rules.canFinish)
        act(rules, BuzzRules.Action.answer(rules.correct, double: false), from: 1)
        act(rules, BuzzRules.Action.answer((rules.correct + 1) % 4, double: false), from: 0)
        XCTAssertEqual(rules.scores, [0, 1000])
        act(rules, BuzzRules.Action.next, from: 0)
        // Ann gets the second one right, but the host ends the game before Bo answers: it does not count.
        act(rules, BuzzRules.Action.answer(rules.correct, double: false), from: 0)
        XCTAssertEqual(rules.phase, .question)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [0, 1000])
        let end = rules.view(for: PartySeat.table)
        XCTAssertEqual(end.scores.first?.name, "Bo")
        XCTAssertTrue(end.results.isEmpty)
        XCTAssertTrue(end.waitingFor.isEmpty)
        XCTAssertFalse(rules.canFinish)
        act(rules, BuzzRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .over)
    }

    func testTimedTriviaKnowsWhoWasFastest() throws {
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo", "Cy"], questions: questions, timed: true))
        let right = rules.correct
        act(rules, BuzzRules.Action.answer(right, double: false), from: 1)
        act(rules, BuzzRules.Action.answer(right, double: false), from: 0)
        act(rules, BuzzRules.Action.answer((right + 1) % 4, double: false), from: 2)
        let view = rules.view(for: 2)
        XCTAssertTrue(["Ann", "Bo"].contains(view.fastest ?? ""), "one of the right answers was first")
        XCTAssertEqual(view.rightCount, 2)
    }

    func testDoubleItShowsWhatTheScoreReallyLost() throws {
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo"], questions: questions, timed: false))
        var right = rules.correct
        act(rules, BuzzRules.Action.answer(right, double: false), from: 0)
        act(rules, BuzzRules.Action.answer((right + 1) % 4, double: true), from: 1)
        XCTAssertEqual(rules.scores, [1000, 0])
        // Bo had nothing to lose, so the reveal doesn't pretend he lost 250.
        XCTAssertEqual(rules.view(for: 0).results.first { $0.seat == 1 }?.points, 0)
        act(rules, BuzzRules.Action.next, from: 0)
        right = rules.correct
        act(rules, BuzzRules.Action.answer((right + 1) % 4, double: true), from: 0)
        act(rules, BuzzRules.Action.answer(right, double: false), from: 1)
        XCTAssertEqual(rules.scores, [750, 1000])
        let ann = try XCTUnwrap(rules.view(for: 0).results.first { $0.seat == 0 })
        XCTAssertEqual(ann.points, -250)
        XCTAssertTrue(ann.doubled)
    }

    func testTriviaOnOnePhoneWithABigGroupIsShorter() throws {
        XCTAssertEqual(BuzzRules.questionCount(players: 8, onePhone: true), 5)
        XCTAssertEqual(BuzzRules.questionCount(players: 6, onePhone: true), 10)
        XCTAssertEqual(BuzzRules.questionCount(players: 8, onePhone: false), 10)
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo"], questions: questions, timed: false, questionsPerGame: 5))
        XCTAssertEqual(rules.view(for: 0).total, 5)
        for _ in 0..<5 {
            act(rules, BuzzRules.Action.skipWaiting, from: 0)
            act(rules, BuzzRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
    }

    func testTriviaEndsWithAFinalWorthTriple() throws {
        XCTAssertEqual(BuzzRules.multiplier(number: 1, total: 10), 1)
        XCTAssertEqual(BuzzRules.multiplier(number: 7, total: 10), 1)
        XCTAssertEqual(BuzzRules.multiplier(number: 8, total: 10), 2)
        XCTAssertEqual(BuzzRules.multiplier(number: 9, total: 10), 2)
        XCTAssertEqual(BuzzRules.multiplier(number: 10, total: 10), 3)
        XCTAssertEqual(BuzzRules.multiplier(number: 4, total: 5), 2)
        XCTAssertEqual(BuzzRules.multiplier(number: 2, total: 3), 1)
        XCTAssertEqual(BuzzRules.multiplier(number: 1, total: 1), 1)
        XCTAssertEqual(BuzzRules.points(right: true, time: 0, timed: false, double: false, streak: 1, times: 3), 3000)
        XCTAssertEqual(BuzzRules.points(right: false, time: 0, timed: false, double: true, streak: 0, times: 3), -750)
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo"], questions: questions, timed: false, questionsPerGame: 5))
        for number in 1...4 {
            let view = rules.view(for: 0)
            XCTAssertEqual(view.number, number)
            XCTAssertFalse(view.finale)
            XCTAssertEqual(view.times, number >= 3 ? 2 : 1, "the two before the final count double")
            act(rules, BuzzRules.Action.skipWaiting, from: 0)
            act(rules, BuzzRules.Action.next, from: 0)
        }
        let last = rules.view(for: PartySeat.table)
        XCTAssertTrue(last.finale)
        XCTAssertEqual(last.times, 3)
        act(rules, BuzzRules.Action.answer(rules.correct, double: false), from: 0)
        act(rules, BuzzRules.Action.answer((rules.correct + 1) % 4, double: false), from: 1)
        XCTAssertEqual(rules.scores, [3000, 0])
    }

    func testTriviaNeverAsksTheSameQuestionTwiceInAGame() throws {
        var questions = (0..<10).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        questions.append(TriviaQuestion(q: " q3 ", a: ["Right", "B", "C", "D"], c: 0, cat: "Test"))
        // A question the list has twice only counts once toward a game.
        XCTAssertNil(BuzzRules(players: ["Ann", "Bo"], questions: Array(questions.prefix(9)) + [questions[10]], timed: false))
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo"], questions: questions, timed: false))
        for game in 0..<3 {
            for _ in 0..<rules.total {
                act(rules, BuzzRules.Action.skipWaiting, from: 0)
                act(rules, BuzzRules.Action.next, from: 0)
            }
            XCTAssertEqual(rules.phase, .over)
            XCTAssertEqual(rules.asked.count, 10, "game \(game)")
            XCTAssertEqual(Set(rules.asked.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }).count, 10, "game \(game)")
            act(rules, BuzzRules.Action.again, from: 0)
        }
    }

    func testTriviaShowsWhoLockedInButNotWhatTheyPicked() throws {
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo", "Cy"], questions: questions, timed: true))
        XCTAssertEqual(rules.view(for: PartySeat.table).playing, ["Ann", "Bo", "Cy"])
        XCTAssertEqual(rules.stepTitle(for: 0).isEmpty, false)
        act(rules, BuzzRules.Action.answer((rules.correct + 1) % 4, double: false), from: 1)
        let table = rules.view(for: PartySeat.table)
        XCTAssertEqual(table.lockedIn, ["Bo"])
        XCTAssertNil(table.myAnswer)
        XCTAssertNil(table.correct)
        XCTAssertTrue(table.results.isEmpty)
        XCTAssertNil(rules.view(for: 0).myAnswer, "nobody else sees Bo's pick")
        // Someone leaves: the game stops waiting for them and they drop off the row.
        rules.setAway(2, true)
        XCTAssertEqual(rules.view(for: PartySeat.table).playing, ["Ann", "Bo"])
        act(rules, BuzzRules.Action.answer(rules.correct, double: false), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertTrue(rules.view(for: PartySeat.table).lockedIn.isEmpty)
        XCTAssertEqual(rules.view(for: PartySeat.table).fastest, "Ann")
    }

    func testTriviaRemembersAStreakThatEnded() throws {
        let questions = (0..<12).map { TriviaQuestion(q: "Q\($0)", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let rules = try XCTUnwrap(BuzzRules(players: ["Ann", "Bo"], questions: questions, timed: false))
        for _ in 0..<3 {
            act(rules, BuzzRules.Action.answer(rules.correct, double: false), from: 0)
            act(rules, BuzzRules.Action.answer(rules.correct, double: false), from: 1)
            act(rules, BuzzRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.streaks, [3, 3])
        act(rules, BuzzRules.Action.answer((rules.correct + 1) % 4, double: false), from: 0)
        act(rules, BuzzRules.Action.answer(rules.correct, double: false), from: 1)
        let results = rules.view(for: 0).results
        XCTAssertEqual(results.first { $0.seat == 0 }?.broke, 3, "the host gets to roast it")
        XCTAssertEqual(results.first { $0.seat == 1 }?.broke, 0)
        XCTAssertEqual(results.first { $0.seat == 1 }?.streak, 4)
    }

    func testTriviaQuestionsAreFreshAndClean() throws {
        let trivia = try XCTUnwrap(ContentStore.shared.partyFile("buzz", as: TriviaFile.self))
        XCTAssertGreaterThanOrEqual(trivia.questions.count, 250)
        let all = trivia.questions + (trivia.wild ?? [])
        let texts = all.map { $0.q.trimmingCharacters(in: .whitespaces).lowercased() }
        XCTAssertEqual(Set(texts).count, texts.count, "no question twice")
        for question in all {
            for text in [question.q, question.cat] + question.a {
                XCTAssertFalse(text.contains("--") || text.contains("\u{2013}") || text.contains("\u{2014}"), text)
            }
        }
        let host = try XCTUnwrap(ContentStore.shared.partyFile("host", as: [String: [String]].self))
        let moments = [
            "buzz.silent", "buzz.doubleFlop", "buzz.streakOver", "buzz.lonely", "buzz.trap", "buzz.onFire",
            "buzz.doubleWin", "buzz.finalNext", "fishbowl.round1", "fishbowl.round2", "fishbowl.round3",
        ]
        for moment in moments {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
        }
    }

    func testSpotTheFibFindsTheFib() throws {
        let rules = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C", "D"]))
        XCTAssertEqual(rules.view(for: 0).ideas.count, 3)
        act(rules, FibRules.Action.write(["One", "", "Three"], lie: 0), from: 0)
        XCTAssertTrue(rules.isWaiting(for: 0), "all three are needed")
        for seat in 0..<3 {
            act(rules, FibRules.Action.write(["\(seat) one", "\(seat) two", "\(seat) three"], lie: seat), from: seat)
        }
        XCTAssertEqual(rules.phase, .vote)
        for round in 0..<3 {
            let writer = rules.order[round]
            let lie = try XCTUnwrap(rules.lieShown)
            // The last set of the game counts double.
            let double = round == 2 ? 2 : 1
            XCTAssertEqual(rules.view(for: 0).double, round == 2)
            XCTAssertEqual(rules.view(for: 0).statements[lie], "\(writer) " + ["one", "two", "three"][writer])
            XCTAssertTrue(rules.view(for: writer).isMine)
            XCTAssertFalse(rules.isWaiting(for: writer))
            let voters = (0..<3).filter { $0 != writer }
            let before = rules.scores
            act(rules, FibRules.Action.vote(lie, step: rules.step), from: voters[0])
            act(rules, FibRules.Action.vote((lie + 1) % 3, step: rules.step), from: voters[1])
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.scores[voters[0]], before[voters[0]] + FibRules.findPoints * double)
            XCTAssertEqual(rules.scores[writer], before[writer] + FibRules.foolPoints * double)
            let reveal = rules.view(for: 0)
            XCTAssertEqual(reveal.finders, [rules.players[voters[0]]])
            // Who picked what, for the voter chips that land on each statement.
            XCTAssertEqual(reveal.voters[lie], [rules.players[voters[0]]])
            XCTAssertEqual(reveal.voters[(lie + 1) % 3], [rules.players[voters[1]]])
            XCTAssertEqual(reveal.fooled, 1)
            XCTAssertEqual(reveal.writerPoints, FibRules.foolPoints * double)
            XCTAssertEqual(reveal.findPoints, FibRules.findPoints * double)
            act(rules, FibRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.view(for: 0).double)
    }

    func testTwoTruthsClockGivesMoreTimeThenMovesOn() throws {
        let rules = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C"]))
        let start = rules.view(for: 0)
        XCTAssertEqual(start.timeLimit, FibRules.writeSeconds)
        act(rules, FibRules.Action.write(["a", "b", "c"], lie: 0), from: 0)
        // Time runs out with one set written: more time, not a dead end.
        act(rules, FibRules.Action.timeUp(step: start.step, clock: start.clock), from: 0)
        XCTAssertEqual(rules.phase, .write)
        let extra = rules.view(for: 0)
        XCTAssertEqual(extra.clock, start.clock + 1)
        XCTAssertEqual(extra.timeLimit, FibRules.extraSeconds)
        act(rules, FibRules.Action.write(["d", "e", "f"], lie: 1), from: 1)
        // Only the host calls time, and only for the clock that is running.
        act(rules, FibRules.Action.timeUp(step: extra.step, clock: extra.clock), from: 1)
        XCTAssertEqual(rules.phase, .write)
        act(rules, FibRules.Action.timeUp(step: extra.step, clock: start.clock), from: 0)
        XCTAssertEqual(rules.phase, .write)
        act(rules, FibRules.Action.timeUp(step: extra.step, clock: extra.clock), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertEqual(rules.order.count, 2, "Cy never wrote, so two sets are played")
        let first = rules.view(for: 0)
        XCTAssertEqual(first.timeLimit, FibRules.voteSeconds)
        XCTAssertFalse(first.double)
        // Nobody votes in time: the reveal comes anyway, with no points.
        act(rules, FibRules.Action.timeUp(step: first.step, clock: first.clock), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
        act(rules, FibRules.Action.next, from: 0)
        let last = rules.view(for: 0)
        XCTAssertTrue(last.double, "the last set counts double")
        XCTAssertGreaterThan(last.clock, first.clock, "a new vote starts a new clock")
        let writer = rules.order[1]
        let lie = try XCTUnwrap(rules.lieShown)
        for seat in 0..<3 where seat != writer {
            act(rules, FibRules.Action.vote(lie, step: rules.step), from: seat)
        }
        XCTAssertEqual(rules.phase, .reveal)
        let reveal = rules.view(for: 0)
        XCTAssertEqual(reveal.findPoints, 2 * FibRules.findPoints)
        XCTAssertEqual(reveal.voters[lie].count, 2)
        for seat in 0..<3 where seat != writer {
            XCTAssertEqual(rules.scores[seat], 2 * FibRules.findPoints)
        }
    }

    func testTwoTruthsCanFinishMidVote() throws {
        let rules = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C"]))
        XCTAssertTrue(rules.canFinish, "even while everyone is still writing")
        for seat in 0..<3 {
            act(rules, FibRules.Action.write(["a", "b", "c"], lie: seat), from: seat)
        }
        // The first set is played out: one voter finds the lie, one is fooled.
        let writer = rules.order[0]
        let lie = try XCTUnwrap(rules.lieShown)
        let voters = (0..<3).filter { $0 != writer }
        act(rules, FibRules.Action.vote(lie, step: rules.step), from: voters[0])
        act(rules, FibRules.Action.vote((lie + 1) % 3, step: rules.step), from: voters[1])
        let scored = rules.scores
        XCTAssertEqual(scored[voters[0]], FibRules.findPoints)
        XCTAssertEqual(scored[writer], FibRules.foolPoints)
        act(rules, FibRules.Action.next, from: 0)
        // Halfway through voting on the second set: that set is dropped, the first one counts.
        let second = rules.order[1]
        let voter = (0..<3).first { $0 != second } ?? 0
        act(rules, FibRules.Action.vote(try XCTUnwrap(rules.lieShown), step: rules.step), from: voter)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.canFinish)
        XCTAssertEqual(rules.scores, scored)
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
        XCTAssertFalse(rules.view(for: 0).double)
        // Play again starts over with writing.
        act(rules, FibRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.scores, [0, 0, 0])

        // Finishing before anyone has written goes straight to an all-zero final.
        let early = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C"], onePhone: true))
        early.finishNow()
        XCTAssertEqual(early.phase, .over)
        XCTAssertEqual(early.scores, [0, 0, 0])
    }

    func testSpotTheFibWaitsForTwoWritersBeforeSkipping() throws {
        let rules = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C"]))
        act(rules, FibRules.Action.write(["a", "b", "c"], lie: 0), from: 0)
        XCTAssertFalse(rules.view(for: 0).canSkip)
        act(rules, FibRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .write, "one writer is no game")
        act(rules, FibRules.Action.write(["d", "e", "f"], lie: 1), from: 1)
        let writing = rules.step
        act(rules, FibRules.Action.skipWaiting(step: writing), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        // A second tap on the same button does not skip the vote too.
        act(rules, FibRules.Action.skipWaiting(step: writing), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        // Nobody votes: no points, and the host keeps quiet.
        act(rules, FibRules.Action.skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.view(for: 0).counts.reduce(0, +), 0)
        XCTAssertEqual(rules.scores, [0, 0, 0])
    }

    func testSpotTheFibOnOnePhoneVotesOnEverythingInOneTurn() throws {
        let rules = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C"], onePhone: true))
        for seat in 0..<3 {
            act(rules, FibRules.Action.write(["\(seat) one", "\(seat) two", "\(seat) three"], lie: seat), from: seat)
        }
        XCTAssertEqual(rules.phase, .voteAll)
        let view = rules.view(for: 0)
        XCTAssertEqual(view.sets.count, 2, "everyone's three but your own")
        XCTAssertFalse(view.sets.contains { rules.order[$0.id] == 0 })
        // Everyone finds every lie: the lie in each set is the statement that ends in that writer's own number word.
        for seat in 0..<3 {
            let picks = rules.order.indices.map { index -> Int in
                let writer = rules.order[index]
                guard writer != seat else { return -1 }
                let lines = rules.view(for: seat).sets.first { $0.id == index }?.statements ?? []
                return lines.firstIndex(of: "\(writer) " + ["one", "two", "three"][writer]) ?? -1
            }
            act(rules, FibRules.Action.voteAll(picks, step: rules.step), from: seat)
            XCTAssertFalse(rules.isWaiting(for: seat))
        }
        for number in 0..<3 {
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.current, number)
            XCTAssertEqual(rules.view(for: PartySeat.table).finders.count, 2)
            XCTAssertEqual(rules.view(for: PartySeat.table).double, number == 2)
            XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0, "one phone is never timed")
            act(rules, FibRules.Action.next, from: PartySeat.table)
        }
        XCTAssertEqual(rules.phase, .over)
        // Everyone found both lies they saw. The last set counts double, so its writer, who couldn't vote on it, is behind.
        let last = rules.order[2]
        for seat in 0..<3 {
            XCTAssertEqual(rules.scores[seat], seat == last ? 2 * FibRules.findPoints : 3 * FibRules.findPoints)
        }
    }

    func testFoolingEveryoneEarnsAPokerFace() throws {
        let rules = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C"]))
        for seat in 0..<3 {
            act(rules, FibRules.Action.write(["a", "b", "c"], lie: 2), from: seat)
        }
        let writer = rules.order[0]
        let lie = try XCTUnwrap(rules.lieShown)
        for seat in 0..<3 where seat != writer {
            act(rules, FibRules.Action.vote((lie + 1) % 3, step: rules.step), from: seat)
        }
        XCTAssertEqual(rules.scores[writer], 2 * FibRules.foolPoints + FibRules.pokerFaceBonus)
        XCTAssertTrue(rules.view(for: 0).pokerFace)
        XCTAssertEqual(rules.view(for: 0).writerPoints, 2 * FibRules.foolPoints + FibRules.pokerFaceBonus)
    }

    func testFishbowlPlaysThreeRoundsWithTheSameBowl() throws {
        let names = ["Ann", "Bo", "Cy", "Di", "Ed"]
        let ideas = (0..<40).map { "Idea \($0)" }
        XCTAssertNil(FishbowlRules(players: Array(names.prefix(3)), words: ideas), "Fishbowl needs four")
        // A zero-second clock lets the test call time without waiting.
        let rules = try XCTUnwrap(FishbowlRules(players: names, words: ideas, seconds: 0))
        for _ in 0..<3 {
            let sizes = FishbowlRules.Team.allCases.map { team in rules.teams.filter { $0 == team }.count }
            XCTAssertLessThanOrEqual(abs(sizes[0] - sizes[1]), 1, "the teams are even")
            XCTAssertEqual(rules.lineup[rules.teams[0].rawValue].first, 0, "the host gives the first clues")
            act(rules, FishbowlRules.Action.shuffle, from: 0)
        }
        XCTAssertEqual(rules.phase, .teams)
        act(rules, FishbowlRules.Action.start, from: 1)
        XCTAssertEqual(rules.phase, .teams, "only the host starts")
        act(rules, FishbowlRules.Action.start, from: 0)
        XCTAssertEqual(rules.phase, .fill)
        // "Fill it for me" ideas come from the built-in list.
        XCTAssertEqual(rules.view(for: 2).ideas.count, FishbowlRules.ideasEach)
        XCTAssertTrue(rules.view(for: 2).ideas.allSatisfy { ideas.contains($0) })
        act(rules, FishbowlRules.Action.fill(["One", " ", "Three"]), from: 0)
        XCTAssertTrue(rules.isWaiting(for: 0), "three slips each")
        for seat in 0..<names.count {
            act(rules, FishbowlRules.Action.fill(["\(names[seat]) 1", "\(names[seat]) 2", "\(names[seat]) 3"]), from: seat)
        }
        XCTAssertEqual(rules.phase, .ready)
        XCTAssertEqual(rules.bowl.count, 15)
        XCTAssertEqual(rules.giver, 0)
        XCTAssertEqual(rules.turnTeam, rules.teams[0])
        let everyWord = rules.bowl.sorted()
        var lastGiver: [FishbowlRules.Team: Int] = [:]
        for round in 1...FishbowlRules.rounds {
            XCTAssertEqual(rules.round, round)
            XCTAssertEqual(rules.remaining.count, 15, "the whole bowl comes back every round")
            XCTAssertTrue(rules.view(for: 0).fresh)
            var guessed: [String] = []
            var turns = 0
            while rules.round == round && rules.phase == .ready && turns < 30 {
                turns += 1
                let giver = rules.giver
                let team = rules.turnTeam
                XCTAssertEqual(rules.teams[giver], team, "the clue giver plays for the team whose turn it is")
                if let previous = lastGiver[team], rules.lineup[team.rawValue].count > 1 {
                    XCTAssertNotEqual(previous, giver, "clue givers take turns within a team")
                }
                lastGiver[team] = giver
                XCTAssertTrue(rules.isWaiting(for: giver))
                let other = (giver + 1) % names.count
                act(rules, FishbowlRules.Action.go, from: other)
                XCTAssertEqual(rules.phase, .ready, "only the clue giver starts the clock")
                act(rules, FishbowlRules.Action.go, from: giver)
                XCTAssertEqual(rules.phase, .turn)
                let first = try XCTUnwrap(rules.view(for: giver).word)
                XCTAssertNil(rules.view(for: other).word, "nobody else sees the word")
                XCTAssertNil(rules.view(for: PartySeat.table).word)
                // Skip costs nothing and puts the word back in the bowl.
                let before = rules.scores
                act(rules, FishbowlRules.Action.skip(rules.draw), from: giver)
                XCTAssertEqual(rules.scores, before)
                let inBowl = (rules.remaining + (rules.current.map { [$0] } ?? [])).map { rules.bowl[$0] }
                XCTAssertTrue(inBowl.contains(first))
                XCTAssertEqual(inBowl.count, 15 - guessed.count)
                // Got it scores for the clue giver's team. Two words a turn, then time runs out.
                for _ in 0..<2 where rules.phase == .turn {
                    let word = try XCTUnwrap(rules.view(for: giver).word)
                    let points = rules.scores[team.rawValue]
                    act(rules, FishbowlRules.Action.got(rules.draw - 1), from: giver)
                    XCTAssertEqual(rules.scores[team.rawValue], points, "a late tap does not score")
                    act(rules, FishbowlRules.Action.got(rules.draw), from: other)
                    XCTAssertEqual(rules.scores[team.rawValue], points, "only the clue giver scores")
                    act(rules, FishbowlRules.Action.got(rules.draw), from: giver)
                    XCTAssertEqual(rules.scores[team.rawValue], points + FishbowlRules.worth(round: round))
                    guessed.append(word)
                }
                if rules.phase == .turn {
                    act(rules, FishbowlRules.Action.timeUp(rules.turnNumber - 1), from: giver)
                    XCTAssertEqual(rules.phase, .turn, "time is only called on the turn it belongs to")
                    act(rules, FishbowlRules.Action.timeUp(rules.turnNumber), from: giver)
                    XCTAssertEqual(rules.phase, .ready)
                    XCTAssertEqual(rules.round, round)
                    XCTAssertNotEqual(rules.turnTeam, team, "turns alternate between the teams")
                } else if rules.phase == .ready {
                    XCTAssertNotEqual(rules.turnTeam, team, "the next round starts with the other team")
                }
            }
            XCTAssertEqual(guessed.sorted(), everyWord, "every word is guessed in round \(round)")
        }
        XCTAssertEqual(rules.phase, .over)
        // The last round counts double.
        XCTAssertEqual(rules.scores.reduce(0, +), 60)
        XCTAssertEqual(rules.roundScores.map { $0.reduce(0, +) }, [15, 15, 30])
        let ending = rules.view(for: 0)
        if rules.scores[0] == rules.scores[1] {
            XCTAssertNil(ending.winner)
        } else {
            XCTAssertEqual(ending.winner?.rawValue, rules.scores[0] > rules.scores[1] ? 0 : 1)
        }
        XCTAssertNotNil(ending.star)
        // Play again goes back to the teams with an empty bowl.
        act(rules, FishbowlRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .teams)
        XCTAssertTrue(rules.bowl.isEmpty)
    }

    func testFishbowlShipsWordsAndPassesThePhoneToTheClueGiver() throws {
        let content = ContentStore.shared
        let file = try XCTUnwrap(content.partyFile("fishbowl", as: WordList.self))
        XCTAssertGreaterThanOrEqual(Set(file.words).count, 150)
        XCTAssertGreaterThanOrEqual(Set(file.wild ?? []).count, 50)
        let everything = file.words + (file.wild ?? [])
        XCTAssertTrue(everything.allSatisfy { $0.count <= FishbowlRules.maxWord })
        XCTAssertTrue(everything.allSatisfy { !$0.contains("--") && !$0.contains("\u{2013}") && !$0.contains("\u{2014}") })
        let host = try XCTUnwrap(content.partyFile("host", as: [String: [String]].self))
        for moment in ["fishbowl.blank", "fishbowl.hot", "fishbowl.cleared"] {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
        }

        // One phone: the teams show on the table, the phone goes round for the slips,
        // then the clue giver holds it for the whole turn.
        let room = try XCTUnwrap(PartyRoom(pass: .fishbowl, names: ["Ann", "Bo", "Cy", "Di"]))
        XCTAssertTrue(room.waiting.isEmpty)
        room.send(PartyCoder.encode(FishbowlRules.Action.start), seat: PartySeat.table)
        XCTAssertEqual(room.waiting, [0, 1, 2, 3])
        for seat in 0..<4 {
            let view = try XCTUnwrap(PartyCoder.decode(FishbowlRules.View.self, try XCTUnwrap(room.views[seat])))
            room.send(PartyCoder.encode(FishbowlRules.Action.fill(Array(view.ideas.prefix(3)))), seat: seat)
        }
        XCTAssertEqual(room.waiting, [0], "the phone goes to the first clue giver")
        room.send(PartyCoder.encode(FishbowlRules.Action.go), seat: 0)
        let turn = try XCTUnwrap(PartyCoder.decode(FishbowlRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(turn.phase, .turn)
        XCTAssertNotNil(turn.word)
        XCTAssertEqual(room.waiting, [0], "the clue giver keeps the phone for the whole turn")
        let table = try XCTUnwrap(PartyCoder.decode(FishbowlRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
        XCTAssertNil(table.word)
    }

    func testFishbowlCarriesLeftoverTimeAndDoublesTheLastRound() throws {
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(FishbowlRules(players: names, words: (0..<40).map { "Idea \($0)" }))
        act(rules, FishbowlRules.Action.start, from: 0)
        for seat in 0..<names.count {
            act(rules, FishbowlRules.Action.fill(["\(names[seat]) 1", "\(names[seat]) 2", "\(names[seat]) 3"]), from: seat)
        }
        XCTAssertEqual(rules.phase, .ready)
        let opening = rules.view(for: PartySeat.table)
        XCTAssertEqual(opening.timeLimit, FishbowlRules.turnSeconds)
        XCTAssertEqual(opening.worth, 1)
        XCTAssertEqual(opening.nextUp.count, FishbowlRules.nextUpCount, "the screens show who's on deck")
        let giver = rules.giver
        let team = rules.turnTeam
        XCTAssertNotEqual(opening.nextUp.first?.team, team, "the other team goes next")
        act(rules, FishbowlRules.Action.go, from: giver)
        // The clue giver races through the whole bowl with most of the clock left.
        while rules.round == 1 && rules.phase == .turn {
            act(rules, FishbowlRules.Action.got(rules.draw), from: giver)
        }
        XCTAssertEqual(rules.round, 2)
        XCTAssertEqual(rules.phase, .ready)
        XCTAssertEqual(rules.giver, giver, "the same clue giver carries on into the next round")
        XCTAssertEqual(rules.turnTeam, team)
        let carried = rules.view(for: giver)
        XCTAssertTrue(carried.isGiver)
        XCTAssertTrue(carried.fresh)
        XCTAssertEqual(carried.recap?.emptied, true)
        XCTAssertGreaterThanOrEqual(carried.bonus, FishbowlRules.turnSeconds - 5)
        XCTAssertEqual(carried.timeLimit, carried.bonus, "the next turn is only the time left over")
        act(rules, FishbowlRules.Action.go, from: giver)
        XCTAssertEqual(rules.turnLimit, carried.bonus)
        XCTAssertEqual(rules.view(for: PartySeat.table).bonus, 0)
        while rules.round == 2 && rules.phase == .turn {
            act(rules, FishbowlRules.Action.got(rules.draw), from: giver)
        }
        // The last round: every word counts double.
        XCTAssertEqual(rules.round, 3)
        XCTAssertEqual(rules.view(for: PartySeat.table).worth, 2)
        act(rules, FishbowlRules.Action.go, from: rules.giver)
        let before = rules.scores[rules.turnTeam.rawValue]
        act(rules, FishbowlRules.Action.got(rules.draw), from: rules.giver)
        XCTAssertEqual(rules.scores[rules.turnTeam.rawValue], before + 2)
        XCTAssertEqual(FishbowlRules.worth(round: 1), 1)
        XCTAssertEqual(FishbowlRules.worth(round: FishbowlRules.rounds), 2)
    }

    func testFishbowlWaitsForADroppedPhoneOnEveryonesPhone() throws {
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(FishbowlRules(players: names, words: (0..<40).map { "Idea \($0)" }, waitsForPhones: true))
        act(rules, FishbowlRules.Action.start, from: 0)
        // A phone drops while the bowl is filling: the bowl waits for that player's own words.
        for seat in 0..<3 {
            act(rules, FishbowlRules.Action.fill(["\(names[seat]) 1", "\(names[seat]) 2", "\(names[seat]) 3"]), from: seat)
        }
        rules.setAway(3, true)
        XCTAssertEqual(rules.phase, .fill)
        XCTAssertEqual(rules.view(for: 0).waitingFor, ["Di"], "the host sees who is missing and can move on")
        rules.setAway(3, false)
        act(rules, FishbowlRules.Action.fill(["Di 1", "Di 2", "Di 3"]), from: 3)
        XCTAssertEqual(rules.phase, .ready)
        XCTAssertTrue(rules.bowl.contains("Di 2"), "their own words made it into the bowl")

        // The clue giver's phone drops before the clock starts: the turn stays theirs.
        let giver = rules.giver
        rules.setAway(giver, true)
        XCTAssertEqual(rules.giver, giver)
        XCTAssertTrue(rules.isWaiting(for: giver))
        rules.setAway(giver, false)
        act(rules, FishbowlRules.Action.go, from: giver)
        XCTAssertEqual(rules.phase, .turn)
        let before = rules.view(for: giver)
        let word = try XCTUnwrap(before.word)

        // It drops mid-turn: the clock stops, and the same turn carries on when it is back.
        rules.setAway(giver, true)
        let watcher = (giver + 1) % names.count
        let paused = rules.view(for: watcher)
        XCTAssertTrue(paused.paused)
        XCTAssertEqual(paused.phase, .turn)
        XCTAssertGreaterThan(paused.clock, before.clock)
        XCTAssertGreaterThanOrEqual(paused.timeLimit, FishbowlRules.minResume)
        XCTAssertEqual(paused.waitingFor, [names[giver]])
        act(rules, FishbowlRules.Action.timeUp(before.turnNumber), from: 0)
        XCTAssertEqual(rules.phase, .turn, "time cannot run out on a stopped clock")
        rules.setAway(giver, false)
        let back = rules.view(for: giver)
        XCTAssertFalse(back.paused)
        XCTAssertEqual(back.word, word)
        XCTAssertEqual(back.turnNumber, before.turnNumber)
        XCTAssertGreaterThan(back.clock, paused.clock, "every screen starts its countdown again")
        act(rules, FishbowlRules.Action.got(back.draw), from: giver)
        XCTAssertEqual(rules.scores.reduce(0, +), 1)

        // The host can end a paused turn, and the points already scored stay.
        rules.setAway(giver, true)
        XCTAssertTrue(rules.view(for: watcher).paused)
        act(rules, FishbowlRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .ready)
        XCTAssertFalse(rules.view(for: watcher).paused)
        XCTAssertEqual(rules.scores.reduce(0, +), 1)
        XCTAssertNotEqual(rules.giver, giver)
        for key in ["fishbowl.paused", "fishbowl.paused.detail", "join.host", "join.host.title", "join.host.detail"] {
            XCTAssertFalse(L(key).hasPrefix(key), key)
        }
    }

    /// A connection that only writes down what the host sends it.
    private final class WireLink: PartyLink {
        var onMessage: ((PartyMessage) -> Void)?
        var onClose: (() -> Void)?
        var sent: [PartyMessage] = []

        func send(_ message: PartyMessage) {
            sent.append(message)
        }

        func close() {}

        func lastView() -> BlendRules.View? {
            for message in sent.reversed() {
                if case let .play(_, view) = message {
                    return PartyCoder.decode(BlendRules.View.self, view)
                }
            }
            return nil
        }
    }

    func testNumberedActionsAreAnsweredAndNeverDoneTwice() throws {
        let room = PartyRoom(host: "Ann", device: "host", game: .blend, network: false)
        let guests = ["Bo", "Cy", "Di"]
        let links = guests.map { _ in WireLink() }
        for (index, link) in links.enumerated() {
            room.addLink(link)
            link.onMessage?(.hello(name: guests[index], device: "phone-\(index)", version: PartyMessage.version))
        }
        XCTAssertEqual(room.players.map(\.name), ["Ann"] + guests)
        room.start()
        XCTAssertTrue(room.isPlaying)
        let seen = PartyCoder.encode(BlendRules.Action.seen)
        room.send(seen, seat: 0)
        for (index, link) in links.enumerated() {
            link.onMessage?(.act(id: 100 + index, data: seen))
            XCTAssertTrue(link.sent.contains(.ack(100 + index)), "every numbered action is answered")
        }
        XCTAssertEqual(links[0].lastView()?.phase, .clues)
        room.send(PartyCoder.encode(BlendRules.Action.startVote), seat: 0)
        XCTAssertEqual(links[0].lastView()?.phase, .vote)

        // Bo votes. The same number sent again after a drop is answered but not done again,
        // and so is anything older.
        links[0].onMessage?(.act(id: 200, data: PartyCoder.encode(BlendRules.Action.vote(2))))
        XCTAssertEqual(links[0].lastView()?.myVote, 2)
        links[0].onMessage?(.act(id: 200, data: PartyCoder.encode(BlendRules.Action.vote(3))))
        links[0].onMessage?(.act(id: 150, data: PartyCoder.encode(BlendRules.Action.vote(3))))
        XCTAssertEqual(links[0].lastView()?.myVote, 2)
        XCTAssertEqual(links[0].sent.filter { $0 == .ack(200) }.count, 2)
        XCTAssertTrue(links[0].sent.contains(.ack(150)))
        links[0].onMessage?(.act(id: 201, data: PartyCoder.encode(BlendRules.Action.vote(3))))
        XCTAssertEqual(links[0].lastView()?.myVote, 3)

        // Bo's phone drops out, and the app comes back with a new device id: the same name
        // gets the same seat back instead of sitting the game out.
        links[0].onClose?()
        XCTAssertEqual(room.players[1].connected, false)
        let again = WireLink()
        room.addLink(again)
        again.onMessage?(.hello(name: "bo", device: "another-phone", version: PartyMessage.version))
        XCTAssertEqual(room.players.count, 4)
        XCTAssertTrue(room.players[1].connected)
        XCTAssertTrue(again.sent.contains(.welcome(seat: 1, room: room.roomName)))
        XCTAssertEqual(again.lastView()?.myVote, 3, "and the game on their phone is where they left it")

        // A stranger who joins mid-game is dealt in: a seat, and the game on their phone.
        let late = WireLink()
        room.addLink(late)
        late.onMessage?(.hello(name: "Eve", device: "phone-eve", version: PartyMessage.version))
        XCTAssertFalse(late.sent.contains(.watching(game: "blend")))
        XCTAssertEqual(room.players.count, 5)
        XCTAssertEqual(late.lastView()?.phase, .vote)

        // The new messages travel.
        for message in [PartyMessage.act(id: 7, data: seen), PartyMessage.ack(7)] {
            let decoded = try JSONDecoder().decode(PartyMessage.self, from: JSONEncoder().encode(message))
            XCTAssertEqual(decoded, message)
        }
        XCTAssertLessThan(NetLink.silence, 12, "a dead line is noticed quickly")
        XCTAssertGreaterThan(PartyRoom.awayGrace, 0)
        // A tap the host has not answered is noticed in about a second, and says so on screen.
        XCTAssertLessThan(PartyRoom.ackWait + NetLink.probeTimeout, 4)
        for key in ["party.sending", "fishbowl.got.sent"] {
            XCTAssertFalse(L(key).hasPrefix(key), key)
        }
    }

    func testAGroupCanFormBeforeAGameIsPicked() throws {
        let model = try freshModel()
        XCTAssertEqual(model.openingGame, .blend, "a first room opens on Imposter")
        // After that it opens on the last party game played here, whatever else was played since.
        model.notePlayed(.four)
        model.notePlayed(.fishbowl)
        model.notePlayed(.vanish)
        XCTAssertEqual(model.openingGame, .fishbowl)
        // In the room the host picks any game before starting.
        let room = PartyRoom(host: "Ann", device: "host", game: model.openingGame, network: false)
        XCTAssertEqual(room.stage, .lobby)
        room.pick(.blend)
        XCTAssertEqual(room.game, .blend)
        XCTAssertFalse(room.canStart, "not until enough friends are in")
        for name in ["Bo", "Cy"] {
            room.addBot(BotLink(name: name, delay: 0))
        }
        XCTAssertTrue(room.canStart)
    }

    func testARoomHoldsTwentyFourPhones() throws {
        XCTAssertEqual(PartyGame.roomSize, 24)
        let room = PartyRoom(host: "Host", device: "host", game: .kings, network: false)
        let links = (1..<PartyGame.roomSize).map { _ in WireLink() }
        for (index, link) in links.enumerated() {
            room.addLink(link)
            link.onMessage?(.hello(name: "Guest \(index + 1)", device: "phone-\(index)", version: PartyMessage.version))
        }
        XCTAssertEqual(room.players.count, 24)
        XCTAssertTrue(links.allSatisfy { link in link.sent.contains { if case .welcome = $0 { return true } else { return false } } })
        // The twenty-fifth phone is told the room is full.
        let extra = WireLink()
        room.addLink(extra)
        extra.onMessage?(.hello(name: "One more", device: "phone-extra", version: PartyMessage.version))
        XCTAssertEqual(room.players.count, 24)
        XCTAssertTrue(extra.sent.contains(.refused(reason: "full")))

        // Four Kings deals everyone in. Spoons runs out of cards, so twelve play and twelve watch.
        XCTAssertFalse(room.tooManyForGame)
        room.pick(.spoons)
        XCTAssertTrue(room.tooManyForGame)
        XCTAssertEqual(room.sittingOut, 12)
        XCTAssertTrue(room.canStart)
        room.start()
        XCTAssertTrue(room.isPlaying)
        let watching = links.map { link in
            link.sent.contains { if case .watching = $0 { return true } else { return false } }
        }
        XCTAssertEqual(watching.filter { $0 }.count, 12)
        XCTAssertFalse(watching[0], "a dealt phone plays")
        XCTAssertTrue(watching[22], "the last phone in watches")
        room.backToLobby()
        XCTAssertEqual(room.players.count, 24)
        // Imposter has room for all of them.
        room.pick(.blend)
        XCTAssertFalse(room.tooManyForGame)
        XCTAssertTrue(room.canStart)
        room.start()
        XCTAssertTrue(room.isPlaying)
        XCTAssertEqual(links[0].lastView()?.imposters, 3)
        XCTAssertEqual(links[22].lastView()?.voters.count, 24)
        for key in ["party.crowdWatch", "blend.many", "blend.many.detail"] {
            XCTAssertFalse(L(key).hasPrefix(key), key)
        }
    }

    func testEveryGameSeatsAsManyAsItSays() throws {
        for game in PartyGame.allCases {
            XCTAssertGreaterThanOrEqual(game.maxPlayers, 12, game.rawValue)
            XCTAssertLessThanOrEqual(game.maxPlayers, PartyGame.roomSize, game.rawValue)
            let full = (0..<game.maxPlayers).map { "Player \($0)" }
            // Secret Missions is everyone on their own phone, never one phone passed around.
            for onePhone in game.canPass ? [false, true] : [false] {
                let settings = PartySettings(onePhone: onePhone)
                let rules = try XCTUnwrap(game.makeRules(players: full, content: .shared, settings: settings), game.rawValue + " with a full house")
                for seat in [0, game.maxPlayers - 1] {
                    XCTAssertFalse(rules.viewData(for: seat).isEmpty, game.rawValue)
                }
            }
        }
        // The games a crowd can play.
        let crowd = PartyGame.allCases.filter { $0.maxPlayers == PartyGame.roomSize }
        for game in [PartyGame.blend, .fishbowl, .night, .links, .punch, .whosaid, .vibe, .buzz, .sync, .mostly, .kings, .derby] {
            XCTAssertTrue(crowd.contains(game), game.rawValue)
        }
        // And the ones that run out of cards, or of patience, past twelve.
        for game in [PartyGame.spoons, .bus, .cheat, .doodle, .fib] {
            XCTAssertEqual(game.maxPlayers, 12, game.rawValue)
        }
    }

    func testACrowdGetsThreeImpostersAndASmallerBowl() throws {
        XCTAssertEqual(BlendRules.imposterCount(players: 6), 1)
        XCTAssertEqual(BlendRules.imposterCount(players: 12), 2)
        XCTAssertEqual(BlendRules.imposterCount(players: 13), 3)
        XCTAssertEqual(BlendRules.imposterCount(players: 24), 3)
        let names = (0..<24).map { "P\($0)" }
        let blend = try XCTUnwrap(BlendRules(players: names, topics: topics))
        XCTAssertEqual(blend.fakers.count, 3)
        XCTAssertEqual(blend.view(for: 0).imposters, 3)
        for seat in 0..<24 {
            act(blend, BlendRules.Action.seen, from: seat)
        }
        act(blend, BlendRules.Action.startVote, from: 0)
        // The room piles onto one Imposter, who misses the word. They win or lose together.
        let target = blend.fakers[0]
        for seat in 0..<24 {
            act(blend, BlendRules.Action.vote(seat == target ? blend.fakers[1] : target), from: seat)
        }
        XCTAssertEqual(blend.caughtSeat, target)
        act(blend, BlendRules.Action.guess("nothing like it"), from: target)
        XCTAssertEqual(blend.phase, .result)
        XCTAssertEqual(blend.view(for: 0).verdict, .room, "voting out one of the three wins it for the room")
        for faker in blend.fakers {
            XCTAssertEqual(blend.scores[faker], 0)
        }
        XCTAssertEqual(blend.scores.reduce(0, +), 21 * BlendRules.findPoints)
        XCTAssertGreaterThan(BlendRules.debateSeconds(players: 20), BlendRules.debateSeconds(players: 8))

        // The Mafia grows with the town.
        XCTAssertEqual(NightRules.devilCount(for: 12), 3)
        XCTAssertEqual(NightRules.devilCount(for: 14), 4)
        XCTAssertEqual(NightRules.devilCount(for: 24), 5)

        // Fishbowl: three slips each up to ten players, two each past that.
        let words = (0..<300).map { "Idea \($0)" }
        let ten = try XCTUnwrap(FishbowlRules(players: Array(names.prefix(10)), words: words))
        XCTAssertEqual(ten.slipsEach, 3)
        let sixteen = try XCTUnwrap(FishbowlRules(players: Array(names.prefix(16)), words: words))
        XCTAssertEqual(sixteen.slipsEach, 2)
        let bowl = try XCTUnwrap(FishbowlRules(players: names, words: words, waitsForPhones: true))
        XCTAssertEqual(bowl.slipsEach, 2)
        XCTAssertEqual(bowl.view(for: 5).slipsEach, 2)
        act(bowl, FishbowlRules.Action.start, from: 0)
        act(bowl, FishbowlRules.Action.fill(["One", "Two", "Three"]), from: 1)
        XCTAssertFalse(bowl.view(for: 1).filled, "three slips is one too many in a crowd")
        for seat in 0..<24 {
            act(bowl, FishbowlRules.Action.fill(["\(names[seat]) a", "\(names[seat]) b"]), from: seat)
        }
        XCTAssertEqual(bowl.phase, .ready)
        // Forty-eight were written. The bowl holds thirty-six, with one from every player in it.
        XCTAssertEqual(bowl.bowl.count, FishbowlRules.bowlCap)
        for name in names {
            XCTAssertTrue(bowl.bowl.contains { $0.hasPrefix(name + " ") }, name + " has a slip in the bowl")
        }
        // The pretend players in the walkthrough fill a crowd's bowl too.
        let fresh = try XCTUnwrap(FishbowlRules(players: names, words: words))
        act(fresh, FishbowlRules.Action.start, from: 0)
        if case let .fill(slips)? = FishbowlRules.bot(fresh.view(for: 3)) {
            XCTAssertEqual(slips.count, 2)
        } else {
            XCTFail("the bot should fill its slips")
        }

        // More answers to read means more time to vote.
        XCTAssertEqual(PunchRules.voteSeconds(players: 6), PunchRules.voteSeconds)
        XCTAssertGreaterThan(PunchRules.voteSeconds(players: 24), 60)
    }

    func testAWordGotAtTheBuzzerStillCounts() throws {
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(FishbowlRules(players: names, words: (0..<40).map { "Idea \($0)" }))
        act(rules, FishbowlRules.Action.start, from: 0)
        for seat in 0..<4 {
            act(rules, FishbowlRules.Action.fill(["\(names[seat]) 1", "\(names[seat]) 2", "\(names[seat]) 3"]), from: seat)
        }
        let giver = rules.giver
        act(rules, FishbowlRules.Action.go, from: giver)
        let turn = rules.view(for: giver)
        let word = try XCTUnwrap(turn.word)
        // Time runs out on the host just as the team shouts the word: the tap gets there late.
        act(rules, FishbowlRules.Action.skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .ready)
        XCTAssertEqual(rules.scores.reduce(0, +), 0)
        XCTAssertEqual(rules.remaining.count, 12)
        act(rules, FishbowlRules.Action.got(turn.draw), from: giver)
        XCTAssertEqual(rules.scores[turn.turnTeam.rawValue], 1, "it counts for the team that guessed it")
        XCTAssertEqual(rules.remaining.count, 11, "and the slip is out of the bowl")
        XCTAssertEqual(rules.view(for: 0).recap?.words, [word])
        // Only once, and only from the clue giver who held it.
        act(rules, FishbowlRules.Action.got(turn.draw), from: giver)
        XCTAssertEqual(rules.scores.reduce(0, +), 1)

        // The next turn ends the same way, but this tap comes far too late: after the next
        // clue giver has started. It does not count.
        let second = rules.giver
        XCTAssertNotEqual(second, giver)
        act(rules, FishbowlRules.Action.go, from: second)
        let late = rules.view(for: second)
        act(rules, FishbowlRules.Action.skipWaiting, from: 0)
        let third = rules.giver
        act(rules, FishbowlRules.Action.go, from: third)
        act(rules, FishbowlRules.Action.got(late.draw), from: second)
        XCTAssertEqual(rules.scores.reduce(0, +), 1)
        // Nor does one from somebody who was not giving the clues.
        act(rules, FishbowlRules.Action.skipWaiting, from: 0)
        let last = rules.view(for: third)
        act(rules, FishbowlRules.Action.got(last.draw), from: (third + 1) % 4)
        XCTAssertEqual(rules.scores.reduce(0, +), 1)
        XCTAssertGreaterThan(FishbowlRules.buzzerGrace, 1)
    }

    func testAPlayerTheHostTookOutDoesNotWalkBackIn() throws {
        let room = PartyRoom(host: "Ann", device: "host", game: .blend, network: false)
        let guests = ["Bo", "Cy", "Di"]
        let links = guests.map { _ in WireLink() }
        for (index, link) in links.enumerated() {
            room.addLink(link)
            link.onMessage?(.hello(name: guests[index], device: "phone-\(index)", version: PartyMessage.version))
        }
        // Every phone hears which game is on before it is welcomed, and again when one starts.
        let told = try XCTUnwrap(links[0].sent.firstIndex(of: .game(0)))
        let welcomed = try XCTUnwrap(links[0].sent.firstIndex(of: .welcome(seat: 1, room: room.roomName)))
        XCTAssertLessThan(told, welcomed)
        room.start()
        XCTAssertTrue(links.allSatisfy { $0.sent.contains(.game(1)) })

        // The host takes Bo out mid-game. Bo taps the room again under the same name, from the
        // same phone: no seat, Bo watches until the next game.
        room.remove(seat: 1)
        XCTAssertFalse(room.players[1].connected)
        let back = WireLink()
        room.addLink(back)
        back.onMessage?(.hello(name: "Bo", device: "phone-0", version: PartyMessage.version))
        XCTAssertFalse(room.players[1].connected, "the seat the host emptied stays empty")
        XCTAssertTrue(back.sent.contains(.watching(game: "blend")))
        XCTAssertNil(back.lastView(), "a latecomer is dealt in, somebody the host sent out is not")

        // An answer goes out before anything else, so a slow screen never makes a tap look lost.
        links[1].sent = []
        links[1].onMessage?(.act(id: 50, data: PartyCoder.encode(BlendRules.Action.seen)))
        XCTAssertEqual(links[1].sent.first, .ack(50))

        // The next game has the next number.
        room.backToLobby()
        room.start()
        XCTAssertTrue(links[1].sent.contains(.game(2)))
        let decoded = try JSONDecoder().decode(PartyMessage.self, from: JSONEncoder().encode(PartyMessage.game(7)))
        XCTAssertEqual(decoded, .game(7))
    }

    func testTheHostCanPauseEveryClockAndPickTheTimer() throws {
        defer { PartyTimer.pace = 1 }
        // The timer the host picks sets every clock in the game.
        PartyTimer.pace = 1.5
        XCTAssertEqual(PartyTimer.seconds(30), 45)
        XCTAssertEqual(PartyTimer.always(10), 15)
        PartyTimer.pace = 0
        XCTAssertEqual(PartyTimer.seconds(30), 0, "no timer means no clock")
        XCTAssertEqual(PartyTimer.always(10), 10, "a game that needs its clock keeps the normal one")
        XCTAssertTrue(PartyTimer.needsClock(.fishbowl))
        XCTAssertFalse(PartyTimer.hasClock(.kings))

        let room = PartyRoom(host: "Ann", device: "host", game: .mostly, network: false)
        let guests = ["Bo", "Cy", "Di"]
        let links = guests.map { _ in WireLink() }
        for (index, link) in links.enumerated() {
            room.addLink(link)
            link.onMessage?(.hello(name: guests[index], device: "phone-\(index)", version: PartyMessage.version))
        }
        room.settings.timer = 0
        room.start()
        let untimed = try XCTUnwrap(room.views[0].flatMap { PartyCoder.decode(MostlyRules.View.self, $0) })
        XCTAssertEqual(untimed.timeLimit, 0, "no timer: the vote waits for the room")
        room.backToLobby()
        room.settings.timer = 2
        room.start()
        let long = try XCTUnwrap(room.views[0].flatMap { PartyCoder.decode(MostlyRules.View.self, $0) })
        XCTAssertEqual(long.timeLimit, MostlyRules.voteSeconds * 2)

        // Pause: every phone hears it, and the room's clock stands still.
        room.hold(true)
        XCTAssertTrue(room.held)
        XCTAssertTrue(PartyClock.shared.held)
        XCTAssertTrue(links.allSatisfy { $0.sent.last == .hold(true) })
        let clock = PartyClock.shared
        let soon = clock.time(Date().addingTimeInterval(30))
        let later = clock.time(Date().addingTimeInterval(90))
        XCTAssertEqual(later.timeIntervalSince(soon), 0, accuracy: 0.01)
        // A phone that walks in while it is paused sees it paused too.
        let late = WireLink()
        room.addLink(late)
        late.onMessage?(.hello(name: "Ed", device: "phone-9", version: PartyMessage.version))
        XCTAssertTrue(late.sent.contains(.hold(true)))
        // Picked back up: the clock runs again.
        room.hold(false)
        XCTAssertFalse(clock.held)
        XCTAssertTrue(links.allSatisfy { $0.sent.contains(.hold(false)) })
        let running = clock.time(Date().addingTimeInterval(30))
        XCTAssertEqual(running.timeIntervalSince(clock.time()), 30, accuracy: 0.5)

        // Back in the room, nothing stays paused.
        room.hold(true)
        room.backToLobby()
        XCTAssertFalse(room.held)
        XCTAssertFalse(clock.held)
        let decoded = try JSONDecoder().decode(PartyMessage.self, from: JSONEncoder().encode(PartyMessage.hold(true)))
        XCTAssertEqual(decoded, .hold(true))
    }

    func testACountdownPickedUpAfterAPauseKeepsTheTimeItHadLeft() async throws {
        let clock = PartyClock()
        let end = clock.end("vote-1", seconds: 0.4)
        XCTAssertEqual(clock.end("vote-1", seconds: 99), end, "a countdown keeps the end it started with")
        clock.hold(true)
        let whilePaused = await clock.wait(until: end)
        XCTAssertFalse(whilePaused, "nothing runs out while the game is paused")
        clock.hold(false)
        let after = await clock.wait(until: end)
        XCTAssertTrue(after)
    }

    func testAReactionReachesEveryoneOnceAndCannotFloodTheRoom() throws {
        let room = PartyRoom(host: "Ann", device: "host", game: .blend, network: false)
        let links = ["Bo", "Cy"].enumerated().map { item -> WireLink in
            let link = WireLink()
            room.addLink(link)
            link.onMessage?(.hello(name: item.element, device: "phone-\(item.offset)", version: PartyMessage.version))
            return link
        }
        links.forEach { $0.sent = [] }

        // Bo throws one: the host shows it under Bo's name, Cy is told, and Bo is not told twice.
        links[0].onMessage?(.react("haha"))
        XCTAssertEqual(room.reactions.map(\.name), ["Bo"])
        XCTAssertEqual(room.reactions.map(\.kind), ["haha"])
        XCTAssertTrue(links[1].sent.contains(.reaction(seat: 1, kind: "haha")))
        XCTAssertFalse(links[0].sent.contains(.reaction(seat: 1, kind: "haha")))

        // Straight away again, and a word that is not on the list: neither counts.
        links[0].onMessage?(.react("boo"))
        links[1].onMessage?(.react("not a reaction"))
        XCTAssertEqual(room.reactions.count, 1)

        // The host's own goes to every phone.
        room.react("yes")
        XCTAssertEqual(room.reactions.map(\.name), ["Bo", "Ann"])
        XCTAssertTrue(links.allSatisfy { $0.sent.contains(.reaction(seat: 0, kind: "yes")) })

        // They clear themselves off the screen.
        XCTAssertTrue(waitUntil(PartyReaction.life + 2) { room.reactions.isEmpty })

        // Every word has its line, and the messages survive the trip between phones.
        for kind in PartyReaction.kinds {
            XCTAssertNotEqual(L("react." + kind), "react." + kind)
        }
        for message in [PartyMessage.react("wow"), .reaction(seat: 3, kind: "sus")] {
            XCTAssertEqual(try JSONDecoder().decode(PartyMessage.self, from: JSONEncoder().encode(message)), message)
        }
    }

    func testABigRoomDoesNotDragOn() throws {
        let names = (0..<18).map { "P\($0)" }
        // Imposter: eighteen people type their clue at once. Twelve take turns, eight a lap, and
        // the turns go round the room.
        let blend = try XCTUnwrap(BlendRules(players: names, topics: topics))
        XCTAssertEqual(blend.rounds, 5)
        for seat in 0..<18 {
            act(blend, BlendRules.Action.seen, from: seat)
        }
        XCTAssertEqual(blend.phase, .clues)
        XCTAssertEqual(blend.view(for: 0).writing, true, "eighteen people type at the same time")
        XCTAssertEqual(blend.view(for: 0).voters.count, 18, "everyone still votes")
        // Twelve still take turns, eight of them each lap.
        let twelve = try XCTUnwrap(BlendRules(players: Array(names.prefix(12)), topics: topics))
        for seat in 0..<12 {
            act(twelve, BlendRules.Action.seen, from: seat)
        }
        let first = twelve.view(for: 0)
        XCTAssertEqual(first.order.count, BlendRules.speakerCap)
        XCTAssertEqual(first.order.first, first.starter)
        act(twelve, BlendRules.Action.anotherLap, from: 0)
        let second = twelve.view(for: 0)
        XCTAssertEqual(second.order.count, BlendRules.speakerCap)
        XCTAssertEqual(Set(first.order + second.order).count, 12, "a second lap brings in everyone else")
        // A room of ten still goes all the way round.
        let ten = try XCTUnwrap(BlendRules(players: Array(names.prefix(10)), topics: topics))
        for seat in 0..<10 {
            act(ten, BlendRules.Action.seen, from: seat)
        }
        XCTAssertEqual(ten.view(for: 0).order.count, 10)

        // Who Said That: all eighteen answers get guessed, in one round.
        let said = try XCTUnwrap(WhoSaidRules(players: names, questions: ["Q1?", "Q2?", "Q3?"]))
        for seat in 0..<18 {
            act(said, WhoSaidRules.Action.answer("Answer \(seat)"), from: seat)
        }
        XCTAssertEqual(said.view(for: 0).total, 18)
        XCTAssertEqual(said.rounds, 1)

        // In Sync: never more than a dozen rounds.
        let question = SyncQuestion(q: "Would {name} rather?", a: "This", b: "That")
        let sync = try XCTUnwrap(SyncRules(players: names, questions: [question]))
        XCTAssertEqual(sync.rounds, SyncRules.mostRounds)
        let few = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy", "Di"], questions: [question]))
        XCTAssertEqual(few.rounds, 8)

        // The winner is never more than a few seconds away, however long the podium.
        XCTAssertEqual(PartyScores.podiumStep(6), 0.45, accuracy: 0.001)
        XCTAssertLessThanOrEqual(PartyScores.podiumStep(24) * 24, 5.01)
    }

    func testALatecomerIsDealtIntoTheQuickGamesToo() throws {
        let three = ["Ann", "Bo", "Cy"]
        let content = ContentStore.shared
        for game in [PartyGame.vibe, .buzz, .punch, .whosaid, .sync, .mostly] {
            let rules = try XCTUnwrap(game.makeRules(players: three, content: content), game.rawValue)
            XCTAssertTrue(rules.admit("Di"), game.rawValue)
            XCTAssertEqual(rules.players, three + ["Di"], game.rawValue)
            XCTAssertFalse(rules.viewData(for: 3).isEmpty, game.rawValue)
            XCTAssertFalse(rules.viewData(for: 0).isEmpty, game.rawValue)
            XCTAssertFalse(rules.viewData(for: PartySeat.table).isEmpty, game.rawValue)
            // The pretend players, the newcomer among them, carry the game on from there.
            for _ in 0..<12 {
                for seat in 0..<4 {
                    if let action = game.botAction(view: rules.viewData(for: seat)) {
                        rules.perform(action, from: seat)
                    }
                }
            }
            XCTAssertFalse(rules.viewData(for: 3).isEmpty, game.rawValue)
            // A full room takes nobody else.
            let full = try XCTUnwrap(game.makeRules(players: (0..<game.maxPlayers).map { "P\($0)" }, content: content), game.rawValue)
            XCTAssertFalse(full.admit("Late"), game.rawValue)
            // Nor does a game that is over.
            if rules.canFinish {
                rules.finishNow()
                XCTAssertFalse(rules.admit("Eve"), game.rawValue)
            }
        }
        // The games with teams, roles or hands still seat a latecomer at the next game.
        for game in [PartyGame.night, .links, .doodle, .fib, .kings] {
            let names = (0..<game.minPlayers).map { "P\($0)" }
            let rules = try XCTUnwrap(game.makeRules(players: names, content: content), game.rawValue)
            XCTAssertFalse(rules.admit("Late"), game.rawValue)
        }
        // Buzz In keeps a streak for the newcomer, and In Sync puts them in the guessing.
        let trivia = (0..<40).map { TriviaQuestion(q: "Q\($0)?", a: ["Right", "B", "C", "D"], c: 0, cat: "Test") }
        let buzz = try XCTUnwrap(BuzzRules(players: three, questions: trivia))
        XCTAssertTrue(buzz.admit("Di"))
        XCTAssertEqual(buzz.streaks.count, 4)
        XCTAssertEqual(buzz.scores.count, 4)
        let question = SyncQuestion(q: "Would {name} rather?", a: "This", b: "That")
        let sync = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: [question]))
        XCTAssertTrue(sync.admit("Cy"))
        XCTAssertTrue(sync.isWaiting(for: 2))
        XCTAssertTrue(sync.view(for: 0).waitingFor.contains("Cy"))
    }

    func testALatecomerIsDealtIntoImposterAndFishbowl() throws {
        // Imposter: a fifth player walks in mid-round, takes the next seat and can vote.
        let blend = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics))
        XCTAssertTrue(blend.admit("Eve"))
        XCTAssertEqual(blend.players, ["Ann", "Bo", "Cy", "Di", "Eve"])
        XCTAssertEqual(blend.scores.count, 5)
        let seen = blend.view(for: 4)
        XCTAssertEqual(seen.seat, 4)
        XCTAssertEqual(seen.voters.count, 5)
        XCTAssertTrue(seen.ballot.contains(4))
        // One phone passed around has no latecomers.
        let table = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy", "Di"], topics: topics, onePhone: true))
        XCTAssertFalse(table.admit("Eve"))

        // Fishbowl: the smaller team gets them, last in its line of clue givers.
        let words = (1...40).map { "word \($0)" }
        let bowl = try XCTUnwrap(FishbowlRules(players: ["Ann", "Bo", "Cy", "Di"], words: words))
        XCTAssertTrue(bowl.admit("Eve"))
        XCTAssertTrue(bowl.admit("Flo"))
        XCTAssertEqual(bowl.players.count, 6)
        XCTAssertEqual(bowl.teams.count, 6)
        XCTAssertEqual(bowl.lineup.map(\.count), [3, 3])
        XCTAssertEqual(bowl.lineup[bowl.teams[4].rawValue].last, 4)
        XCTAssertEqual(bowl.lineup[bowl.teams[5].rawValue].last, 5)
        XCTAssertNotEqual(bowl.teams[4], bowl.teams[5])
        XCTAssertEqual(bowl.view(for: 5).seat, 5)

        // In a room: the late phone is sent the game, not told to watch.
        let room = PartyRoom(host: "Ann", device: "host", game: .blend, network: false)
        for (index, name) in ["Bo", "Cy", "Di"].enumerated() {
            let link = WireLink()
            room.addLink(link)
            link.onMessage?(.hello(name: name, device: "phone-\(index)", version: PartyMessage.version))
        }
        room.start()
        let late = WireLink()
        room.addLink(late)
        late.onMessage?(.hello(name: "Eve", device: "late", version: PartyMessage.version))
        XCTAssertEqual(room.players.count, 5)
        XCTAssertFalse(late.sent.contains(.watching(game: "blend")))
        XCTAssertTrue(late.sent.contains { message in
            if case .play = message { return true }
            return false
        })

        // A game that takes nobody mid-game still has them watch.
        let other = PartyRoom(host: "Ann", device: "host", game: .doodle, network: false)
        for (index, name) in ["Bo", "Cy", "Di"].enumerated() {
            let link = WireLink()
            other.addLink(link)
            link.onMessage?(.hello(name: name, device: "phone-\(index)", version: PartyMessage.version))
        }
        other.start()
        let watcher = WireLink()
        other.addLink(watcher)
        watcher.onMessage?(.hello(name: "Eve", device: "late", version: PartyMessage.version))
        XCTAssertTrue(watcher.sent.contains(.watching(game: "doodle")))
    }

    func testHomeOnlyLooksForRoomsOnceAPhoneHasUsedOne() throws {
        // Settings saved before this existed read as "never used a room".
        let old = try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8))
        XCTAssertFalse(old.usedRooms)
        var prefs = Preferences()
        prefs.usedRooms = true
        let back = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
        XCTAssertTrue(back.usedRooms)

        // A room's name on the network splits into the host and the number.
        let found = FoundRoom(name: "Sam #4821", endpoint: .service(name: "Sam #4821", type: PartyNet.service, domain: "local.", interface: nil))
        XCTAssertEqual(found.host, "Sam")
        XCTAssertEqual(found.code, "4821")

        // The code that takes a friend to the app can be drawn.
        XCTAssertNotNil(AppLink.storeCode)
        XCTAssertTrue(AppLink.store.hasPrefix("https://apps.apple.com/"))
    }

    // MARK: Real rooms on the network

    /// Lets the network run until `done` is true, or time runs out.
    private func waitUntil(_ seconds: TimeInterval, _ done: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !done() && Date() < end {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        return done()
    }

    private func bowl(_ room: PartyRoom) -> FishbowlRules.View? {
        room.views[room.mySeat].flatMap { PartyCoder.decode(FishbowlRules.View.self, $0) }
    }

    /// A host and three guests, each a real room with its own connection, find each other and
    /// play Fishbowl over the network of the machine running the tests. Then the lines break
    /// the way they do at a party.
    func testRealRoomsOnTheNetworkSurviveDeadLines() throws {
        let host = PartyRoom(host: "Hosty", device: "net-host-" + UUID().uuidString, game: .fishbowl, network: true)
        let names = ["Bo", "Cy", "Di"]
        let guests = names.map { PartyRoom(guest: $0, device: "net-guest-" + UUID().uuidString, network: true) }
        defer {
            guests.forEach { $0.close() }
            host.close()
            _ = waitUntil(0.6) { false }
        }
        let rooms = [host] + guests
        guard waitUntil(25, { guests.allSatisfy { guest in guest.found.contains { $0.name == host.roomName } } }) else {
            throw XCTSkip("NETWORK TEST SKIPPED: the rooms could not see each other on this machine")
        }
        for (index, guest) in guests.enumerated() {
            if let room = guest.found.first(where: { $0.name == host.roomName }) {
                guest.join(room, as: names[index])
            }
        }
        guard waitUntil(20, { host.players.count == 4 && guests.allSatisfy { $0.stage == .lobby } }) else {
            throw XCTSkip("NETWORK TEST SKIPPED: the rooms saw each other but could not connect on this machine")
        }
        print("NETWORK TEST RUNNING: four real rooms are connected")
        XCTAssertEqual(Set(guests.map(\.mySeat)), [1, 2, 3])

        // A guest's line breaks in the room before the game: the seat is held, and they get it back.
        // It is the first guest's, so a seat given up and handed out again would move to the end.
        let wobbly = try XCTUnwrap(guests.first { $0.mySeat == 1 })
        let wobblyName = wobbly.myName
        wobbly.cutLineForTests()
        XCTAssertEqual(wobbly.stage, .lost)
        XCTAssertTrue(waitUntil(10) { wobbly.stage == .lobby && host.players.allSatisfy(\.connected) }, "the phone gets back in by itself")
        XCTAssertEqual(host.players.count, 4)
        XCTAssertEqual(wobbly.mySeat, 1, "into the seat it had")
        XCTAssertEqual(host.players[1].name, wobblyName)

        // Everyone fills the bowl.
        host.start()
        XCTAssertTrue(waitUntil(10) { guests.allSatisfy { $0.stage == .playing } }, "the game reaches every phone")
        host.send(PartyCoder.encode(FishbowlRules.Action.start), seat: 0)
        XCTAssertTrue(waitUntil(10) { rooms.allSatisfy { self.bowl($0)?.phase == .fill } })
        for room in rooms {
            let me = room.myName
            room.send(PartyCoder.encode(FishbowlRules.Action.fill([me + " one", me + " two", me + " three"])), seat: room.mySeat)
        }
        XCTAssertTrue(waitUntil(10) { rooms.allSatisfy { self.bowl($0)?.phase == .ready } }, "twelve slips in the bowl")
        XCTAssertTrue(guests.allSatisfy { !$0.lagging }, "every tap was answered")

        // If the host is up first, that turn is ended so a guest gives the clues.
        if bowl(host)?.isGiver == true {
            host.send(PartyCoder.encode(FishbowlRules.Action.go), seat: 0)
            XCTAssertTrue(waitUntil(5) { self.bowl(host)?.phase == .turn })
            host.send(PartyCoder.encode(FishbowlRules.Action.skipWaiting), seat: 0)
        }
        XCTAssertTrue(waitUntil(10) { guests.contains { self.bowl($0)?.isGiver == true && self.bowl($0)?.phase == .ready } })
        let giver = try XCTUnwrap(guests.first { self.bowl($0)?.isGiver == true })
        let giverSeat = giver.mySeat
        giver.send(PartyCoder.encode(FishbowlRules.Action.go), seat: giverSeat)
        XCTAssertTrue(waitUntil(10) { self.bowl(giver)?.phase == .turn && self.bowl(giver)?.word != nil })

        // A healthy line: one tap, one word.
        let first = try XCTUnwrap(bowl(giver))
        giver.send(PartyCoder.encode(FishbowlRules.Action.got(first.draw)), seat: giverSeat)
        XCTAssertTrue(waitUntil(5) { self.bowl(giver)?.gotThisTurn == 1 }, "Got it registers")
        XCTAssertNotEqual(bowl(giver)?.draw, first.draw)

        // The line dies and nobody is told. The clue giver presses Got it over and over.
        let second = try XCTUnwrap(bowl(giver))
        giver.muteLineForTests()
        for _ in 0..<6 {
            giver.send(PartyCoder.encode(FishbowlRules.Action.got(second.draw)), seat: giverSeat)
            _ = waitUntil(0.15) { false }
        }
        XCTAssertEqual(bowl(host)?.scores.reduce(0, +), 1, "nothing got through the dead line")
        // The phone notices by itself, gets back in, and the word counts. Once.
        XCTAssertTrue(waitUntil(15) { self.bowl(giver)?.gotThisTurn == 2 }, "the tap arrives after the phone is back in")
        XCTAssertTrue(waitUntil(5) { !giver.lagging })
        XCTAssertEqual(bowl(host)?.scores.reduce(0, +), 2, "six presses, one word")
        XCTAssertEqual(giver.mySeat, giverSeat)
        XCTAssertEqual(giver.stage, .playing)
        XCTAssertEqual(bowl(giver)?.paused, false, "the turn never stopped")
        XCTAssertTrue(waitUntil(5) { host.players.allSatisfy(\.connected) })

        // Somebody watching loses the connection outright, and is back in the game in seconds.
        let watcher = try XCTUnwrap(guests.first { $0 !== giver })
        let watcherSeat = watcher.mySeat
        watcher.cutLineForTests()
        XCTAssertTrue(waitUntil(10) { watcher.stage == .playing && host.players.allSatisfy(\.connected) }, "back in the game")
        XCTAssertEqual(watcher.mySeat, watcherSeat)
        XCTAssertEqual(host.players.count, 4)
        XCTAssertEqual(bowl(watcher)?.phase, .turn, "and looking at the turn in progress")

        // The clue giver's connection breaks outright mid-turn. The turn waits a moment and carries on.
        let third = try XCTUnwrap(bowl(giver))
        giver.cutLineForTests()
        XCTAssertTrue(waitUntil(10) { giver.stage == .playing && host.players.allSatisfy(\.connected) })
        XCTAssertEqual(bowl(host)?.phase, .turn, "still the same turn")
        XCTAssertTrue(waitUntil(5) { self.bowl(giver)?.word == third.word }, "with the same word")
        giver.send(PartyCoder.encode(FishbowlRules.Action.got(third.draw)), seat: giverSeat)
        XCTAssertTrue(waitUntil(5) { self.bowl(host)?.scores.reduce(0, +) == 3 })
        print("NETWORK TEST PASSED: dead lines, mashed taps and rejoining all held")
    }

    func testFishbowlKeepsGoingWhenPeopleLeave() throws {
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(FishbowlRules(players: names, words: (0..<40).map { "Idea \($0)" }, seconds: 0))
        act(rules, FishbowlRules.Action.start, from: 0)
        for seat in 0..<names.count {
            act(rules, FishbowlRules.Action.fill(["\(names[seat]) 1", "\(names[seat]) 2", "\(names[seat]) 3"]), from: seat)
        }
        XCTAssertFalse(rules.stepTitle(for: rules.giver).isEmpty, "one phone says who it's being handed to and why")
        let first = rules.giver
        let team = rules.turnTeam
        // A clue giver who leaves mid-turn ends it, and the slip in hand goes back in the bowl.
        act(rules, FishbowlRules.Action.go, from: first)
        XCTAssertEqual(rules.phase, .turn)
        rules.setAway(first, true)
        XCTAssertEqual(rules.phase, .ready)
        XCTAssertNotEqual(rules.turnTeam, team)
        XCTAssertEqual(rules.remaining.count, 12)
        XCTAssertTrue(rules.view(for: PartySeat.table).away.contains(first))
        // The whole other team leaves: their turns go to the team that's still here.
        let others = (0..<names.count).filter { rules.teams[$0] != team }
        for seat in others {
            rules.setAway(seat, true)
        }
        XCTAssertEqual(rules.turnTeam, team, "a team with nobody here doesn't hold up the game")
        XCTAssertFalse(others.contains(rules.giver))
        XCTAssertNotEqual(rules.giver, first, "someone who left never gives clues")
        XCTAssertTrue(rules.isWaiting(for: rules.giver))
        act(rules, FishbowlRules.Action.go, from: rules.giver)
        XCTAssertEqual(rules.phase, .turn)
    }

    func testFishbowlCanFinishMidTurnWithTheWordsGotSoFar() throws {
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(FishbowlRules(players: names, words: (0..<40).map { "Idea \($0)" }))
        XCTAssertFalse(rules.canFinish, "nothing to end while picking teams")
        act(rules, FishbowlRules.Action.start, from: 0)
        for seat in 0..<names.count {
            act(rules, FishbowlRules.Action.fill(["\(names[seat]) 1", "\(names[seat]) 2", "\(names[seat]) 3"]), from: seat)
        }
        XCTAssertEqual(rules.phase, .ready)
        XCTAssertTrue(rules.canFinish)
        let giver = rules.giver
        let team = rules.turnTeam
        act(rules, FishbowlRules.Action.go, from: giver)
        act(rules, FishbowlRules.Action.got(rules.draw), from: giver)
        act(rules, FishbowlRules.Action.got(rules.draw), from: giver)
        XCTAssertEqual(rules.phase, .turn)
        let turn = rules.turnNumber
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores[team.rawValue], 2)
        XCTAssertEqual(rules.scores[team.other.rawValue], 0)
        XCTAssertNil(rules.current, "the slip in hand goes back unscored")
        XCTAssertEqual(rules.remaining.count, 10)
        let end = rules.view(for: PartySeat.table)
        XCTAssertEqual(end.winner, team)
        XCTAssertNil(end.word)
        XCTAssertEqual(end.star, names[giver])
        XCTAssertFalse(rules.canFinish)
        // A late time up for the turn that was running does nothing.
        act(rules, FishbowlRules.Action.timeUp(turn), from: 0)
        XCTAssertEqual(rules.phase, .over)
    }

    func testAPassedPhoneWaitsForEachPlayerInTurn() throws {
        XCTAssertNil(PartyRoom(pass: .blend, names: ["Ann", "Bo"]))
        let room = try XCTUnwrap(PartyRoom(pass: .blend, names: ["Ann", "Bo", "Cy"]))
        XCTAssertEqual(room.waiting, [0, 1, 2])
        XCTAssertNotNil(room.views[PartySeat.table])
        let table = try XCTUnwrap(PartyCoder.decode(BlendRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
        XCTAssertNil(table.word)
        room.send(PartyCoder.encode(BlendRules.Action.seen), seat: 0)
        XCTAssertEqual(room.waiting, [1, 2])
        room.send(PartyCoder.encode(BlendRules.Action.seen), seat: 1)
        room.send(PartyCoder.encode(BlendRules.Action.seen), seat: 2)
        XCTAssertTrue(room.waiting.isEmpty)
        let clues = try XCTUnwrap(PartyCoder.decode(BlendRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
        XCTAssertEqual(clues.phase, .clues)
    }

    func testARoomFillsWithPhonesAndPlays() throws {
        let room = PartyRoom(host: "Host", device: "host", game: .blend, network: false)
        XCTAssertEqual(room.players.map(\.name), ["Host"])
        XCTAssertFalse(room.canStart)
        let bots = ["Ava", "Ben", "Host"].map { BotLink(name: $0, delay: 0) }
        for bot in bots {
            room.addBot(bot)
        }
        // Names are kept unique.
        XCTAssertEqual(room.players.map(\.name), ["Host", "Ava", "Ben", "Host 2"])
        XCTAssertTrue(room.canStart)
        room.pick(.night)
        XCTAssertFalse(room.canStart, "After Dark needs five")
        room.pick(.blend)
        room.start()
        XCTAssertEqual(room.stage, .playing)
        // The bots have read their cards; only the host is left.
        XCTAssertEqual(room.waiting, [0])
        room.send(PartyCoder.encode(BlendRules.Action.seen), seat: 0)
        room.send(PartyCoder.encode(BlendRules.Action.startVote), seat: 0)
        let voting = try XCTUnwrap(PartyCoder.decode(BlendRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(voting.phase, .vote)
        XCTAssertEqual(room.waiting, [0], "the bots have voted")
        room.send(PartyCoder.encode(BlendRules.Action.vote(1)), seat: 0)
        let after = try XCTUnwrap(PartyCoder.decode(BlendRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertTrue(after.phase == .result || after.phase == .guess)

        // A phone drops out: the game goes on without it, and it gets its seat back.
        bots[0].onClose?()
        XCTAssertFalse(room.players[1].connected)
        bots[0].connect()
        XCTAssertTrue(room.players[1].connected)
        XCTAssertEqual(room.players.count, 4)

        // Back in the room, a phone that leaves gives up its seat.
        room.backToLobby()
        XCTAssertEqual(room.stage, .lobby)
        bots[1].onClose?()
        XCTAssertEqual(room.players.map(\.name), ["Host", "Ava", "Host 2"])
        XCTAssertEqual(room.players.map(\.id), [0, 1, 2])
    }

    func testEveryPartyGameRunsWithBots() throws {
        for game in PartyGame.allCases {
            let room = PartyRoom(host: "Host", device: "host", game: game, network: false)
            for name in ["Ava", "Ben", "Cleo", "Dev"] {
                room.addBot(BotLink(name: name, delay: 0))
            }
            room.start()
            XCTAssertEqual(room.stage, .playing, game.rawValue)
            let view = try XCTUnwrap(room.views[0], game.rawValue)
            XCTAssertNotNil(game.botAction(view: view) ?? Data(), game.rawValue)
        }
    }

    func testPlayAgainDealsInWhoeverIsInTheRoomNow() throws {
        let room = PartyRoom(host: "Host", device: "host", game: .buzz, network: false)
        for name in ["Ava", "Ben"] {
            room.addBot(BotLink(name: name, delay: 0))
        }
        room.start()
        XCTAssertEqual(room.stage, .playing)
        // Cleo turns up mid-game and is dealt straight in.
        room.addBot(BotLink(name: "Cleo", delay: 0))
        XCTAssertEqual(room.players.count, 4)
        let first = try XCTUnwrap(PartyCoder.decode(BuzzRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(first.scores.count, 4)
        room.setForfeit("  Sing the anthem  ")
        XCTAssertEqual(room.forfeit, "Sing the anthem")
        // A game that takes nobody mid-game: the room changed, so Play again deals a fresh
        // game with the latecomer in it.
        let draw = PartyRoom(host: "Host", device: "host", game: .doodle, network: false)
        for (index, name) in ["Ava", "Ben"].enumerated() {
            let link = WireLink()
            draw.addLink(link)
            link.onMessage?(.hello(name: name, device: "phone-\(index)", version: PartyMessage.version))
        }
        draw.start()
        let cleo = WireLink()
        draw.addLink(cleo)
        cleo.onMessage?(.hello(name: "Cleo", device: "phone-cleo", version: PartyMessage.version))
        XCTAssertTrue(cleo.sent.contains(.watching(game: "doodle")))
        XCTAssertFalse(cleo.sent.contains(.game(2)))
        draw.playAgain(Data())
        XCTAssertEqual(draw.stage, .playing)
        XCTAssertTrue(cleo.sent.contains(.game(2)), "a fresh game was dealt")
        XCTAssertTrue(cleo.sent.contains { message in
            if case .play = message { return true }
            return false
        }, "and Cleo is in it")
        // Same faces in the trivia room: Play again goes to the game, and clears the forfeit.
        room.playAgain(PartyCoder.encode(BuzzRules.Action.again))
        XCTAssertEqual(room.stage, .playing)
        XCTAssertEqual(room.forfeit, "")
        let second = try XCTUnwrap(PartyCoder.decode(BuzzRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(second.scores.count, 4)
        XCTAssertEqual(second.number, 1)
        // Same faces: it goes to the game, which only plays again once it is over.
        room.send(PartyCoder.encode(BuzzRules.Action.skipWaiting), seat: 0)
        room.playAgain(PartyCoder.encode(BuzzRules.Action.again))
        let same = try XCTUnwrap(PartyCoder.decode(BuzzRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(same.phase, .reveal)
        XCTAssertEqual(same.scores.count, 4)

        // The host can take someone out: during a game they stop counting, back in the room they're gone.
        room.remove(seat: 2)
        XCTAssertFalse(room.players[2].connected)
        room.backToLobby()
        XCTAssertEqual(room.players.map(\.name), ["Host", "Ava", "Cleo"])
        room.remove(seat: 1)
        XCTAssertEqual(room.players.map(\.name), ["Host", "Cleo"])
        room.remove(seat: 0)
        XCTAssertEqual(room.players.count, 2, "the host stays")

        // Guests hear the punishment the host drew.
        let message = PartyMessage.forfeit("Do ten push-ups")
        let decoded = try JSONDecoder().decode(PartyMessage.self, from: JSONEncoder().encode(message))
        XCTAssertEqual(decoded, message)
        XCTAssertEqual(PartyMessage.version, 8)
    }

    func testPassingAPhoneNeedsEnoughNames() throws {
        let model = try freshModel()
        _ = model.addPlayer("Ann")
        _ = model.addPlayer("Bo")
        model.startParty(.blend, phones: false)
        XCTAssertNil(model.party)
        _ = model.addPlayer("Cy")
        model.startParty(.blend, phones: false)
        let room = try XCTUnwrap(model.party)
        XCTAssertEqual(room.mode, .pass)
        XCTAssertNil(model.game)
        model.endParty()
        XCTAssertNil(model.party)
    }

    func testTheStakesGoWithThePartyAndCanChange() throws {
        let model = try freshModel()
        for name in ["Ann", "Bo", "Cy"] {
            _ = model.addPlayer(name)
        }
        model.stakes = "Do the robot for 20 seconds"
        model.startParty(.blend, phones: false)
        let room = try XCTUnwrap(model.party)
        XCTAssertEqual(room.stakes, "Do the robot for 20 seconds")
        model.stakes = "  Sing your last text  "
        XCTAssertEqual(room.stakes, "Sing your last text")
        model.stakes = String(repeating: "a", count: 300)
        XCTAssertEqual(room.stakes.count, Stakes.maxLength)
        model.endParty()

        // Only the host sets the stakes; a guest hears them from the host.
        let guest = PartyRoom(guest: "Gus", device: "gus", network: false)
        guest.setStakes("Nope")
        XCTAssertEqual(guest.stakes, "")
        let message = PartyMessage.stakes("Sing it")
        let decoded = try JSONDecoder().decode(PartyMessage.self, from: JSONEncoder().encode(message))
        XCTAssertEqual(decoded, message)
    }

    func testThereArePunishmentsToSuggest() throws {
        let content = ContentStore.shared
        XCTAssertGreaterThanOrEqual(content.lineCount("stakes"), 20)
        let first = Stakes.suggestion(not: nil)
        XCTAssertFalse(first.isEmpty)
        XCTAssertNotEqual(Stakes.suggestion(not: first), first)
        XCTAssertLessThanOrEqual(first.count, Stakes.maxLength)
    }

    func testTheHallOfShameKeepsVideos() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        try Data([1, 2, 3]).write(to: video)
        defer { try? FileManager.default.removeItem(at: video) }

        let store = ShameStore(folder: folder)
        XCTAssertTrue(store.clips.isEmpty)
        let clip = try XCTUnwrap(store.add(video: video, loser: "Bo", punishment: "Do the robot", game: "Punchline"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.url(for: clip).path))
        XCTAssertNil(store.add(video: folder.appendingPathComponent("missing.mov"), loser: "Bo", punishment: "x", game: "y"))

        // The list survives the app closing.
        let reopened = ShameStore(folder: folder)
        XCTAssertEqual(reopened.clips.map(\.id), [clip.id])
        XCTAssertEqual(reopened.clips.first?.punishment, "Do the robot")
        reopened.delete(clip)
        XCTAssertTrue(reopened.clips.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: reopened.url(for: clip).path))
        XCTAssertTrue(ShameStore(folder: folder).clips.isEmpty)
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

    func testTimeBombsShipInTheGroupDeck() {
        let content = ContentStore.shared
        let bombs = (content.deck(content.manifest.groupDeck)?.cards ?? []).filter { $0.kind == .bomb }
        XCTAssertGreaterThan(bombs.count, 30)
        XCTAssertGreaterThan(bombs.filter { $0.family == true }.count, 15)
        for key in ["kind.bomb", "game.bomb.light", "game.bomb.who", "house.title", "over.poster.share", "options.memory"] {
            XCTAssertNotEqual(content.string(key), key)
        }
    }

    func testEveryDeckIsFree() {
        for info in ContentStore.shared.manifest.decks {
            XCTAssertFalse(info.premium, info.id)
        }
    }

    func testRoastsAndForfeitsLoad() {
        let content = ContentStore.shared
        for key in ["skip", "did", "hard", "edge", "vote", "rule", "bomb", "over", "forfeit.adult", "forfeit.family"] {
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

    // MARK: Night Awards

    func testNightAwardsGiveEveryoneAnAwardAndTheMVPToTheMostWins() throws {
        let model = try freshModel()
        XCTAssertTrue(model.night.isEmpty)
        XCTAssertTrue(model.nightAwards().isEmpty)
        let names = ["Ann", "Bo", "Cy", "Di"]

        // One dare game: Ann does two hard cards, Bo skips twice and loses.
        var settings = GameSettings()
        settings.strikeLimit = 2
        settings.heat = .classic
        settings.groupCards = false
        let hard = deck("d", cards: [card("1", level: 3), card("2", level: 3), card("3", level: 3)])
        let game = try engine([hard], players: names, settings: settings)
        game.complete()   // Ann
        game.skip()       // Bo 1
        game.complete()   // Cy
        game.complete()   // Di
        game.complete()   // Ann
        game.skip()       // Bo 2, out
        XCTAssertEqual(game.loser, 1)
        model.gameFinished(NightResult.dare(game))

        // After just one game, everyone already has an award.
        let first = model.nightAwards()
        XCTAssertGreaterThanOrEqual(first.count, names.count)
        for name in names {
            XCTAssertTrue(first.contains(where: { $0.name == name }), name + " got no award after one game")
        }
        XCTAssertEqual(first.first(where: { $0.kind == .shame })?.name, "Bo")

        // Ann wins a round of Trivia Night too. The same final screen showing twice counts once.
        let trivia = NightResult.party(.buzz, scores: PartyScore.ranked(names, [900, 100, 300, 0]))
        model.recordNight(trivia)
        model.recordNight(trivia)
        XCTAssertEqual(model.night.games, 2)
        let ann = try XCTUnwrap(model.night.player("Ann"))
        XCTAssertEqual(ann.played, 2)
        XCTAssertEqual(ann.won, 2)
        XCTAssertEqual(ann.value(.hard), 2)
        XCTAssertEqual(ann.value(.brains), 900)
        XCTAssertEqual(model.night.player("Bo")?.lost, 1)
        XCTAssertEqual(model.night.player("Bo")?.value(.skips), 2)
        XCTAssertEqual(model.night.player("Di")?.lost, 1)

        for _ in 0..<20 {
            let awards = model.nightAwards()
            XCTAssertLessThanOrEqual(awards.count, NightAwards.maxRows)
            XCTAssertEqual(awards.first?.kind, .mvp)
            XCTAssertEqual(awards.first?.name, "Ann")
            XCTAssertEqual(awards.first?.unit, "2 wins")
            XCTAssertEqual(awards.filter { $0.kind == .mvp }.count, 1)
            for name in names {
                XCTAssertTrue(awards.contains(where: { $0.name == name }), name + " got no award")
            }
            for award in awards {
                XCTAssertNotEqual(award.title, award.kind.rawValue)
                XCTAssertFalse(award.line.isEmpty, award.kind.rawValue)
                XCTAssertFalse(award.line.contains("{") || award.unit.contains("{"), award.line)
            }
        }

        // No Peeking keeps its scores from lap to lap: each lap counts only its own words.
        let peek = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo"], deck: words(10)))
        peek.startTurn(); peek.mark(correct: true); peek.mark(correct: true); peek.endTurn(); peek.next()
        peek.startTurn(); peek.endTurn(); peek.next()
        XCTAssertTrue(peek.isOver)
        XCTAssertEqual(model.nightResult(for: peek).stats["Ann"]?[.words], 2)
        peek.anotherLap()
        peek.startTurn(); peek.mark(correct: true); peek.endTurn(); peek.next()
        peek.startTurn(); peek.endTurn(); peek.next()
        XCTAssertEqual(model.nightResult(for: peek).stats["Ann"]?[.words], 1)

        // Every award has a name and jokes, and the card's own text exists.
        for kind in NightAward.Kind.allCases {
            let text = try XCTUnwrap(NightAwards.text[kind.rawValue], kind.rawValue)
            XCTAssertFalse(text.title.isEmpty, kind.rawValue)
            XCTAssertGreaterThanOrEqual(text.lines.count, 4, kind.rawValue)
        }
        for key in ["button", "title", "footer", "shareText", "share", "save", "saved", "saveFailed", "reroll", "done", "empty"] {
            XCTAssertNotEqual(L("awards." + key), "awards." + key)
        }
        XCTAssertTrue(L("awards.shareText").contains("https://apps.apple.com/app/id6742521615"))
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
                if card.kind == .bomb {
                    XCTAssertNil(card.level, card.id)
                    XCTAssertFalse(card.text.contains("{b}"), card.id)
                }
            }
        }
    }

    // MARK: Be the screen

    /// Sends a frame the way the leader does and reads it back the way a screen does.
    private func roundTrip(_ frame: ScreenFrame) throws -> ScreenFrame {
        let data = try JSONEncoder().encode(frame)
        return try JSONDecoder().decode(ScreenFrame.self, from: data)
    }

    func testTheBigScreenIsIdleWithoutAGame() throws {
        let model = try freshModel()
        let frame = ScreenFrame.current(model: model)
        XCTAssertEqual(frame, .idle)
        XCTAssertEqual(try roundTrip(frame), .idle)
    }

    func testADareGameGoesToTheScreen() throws {
        let model = try freshModel()
        for name in ["Ann", "Bo", "Cy"] {
            _ = model.addPlayer(name)
        }
        let deck = try XCTUnwrap(model.content.manifest.decks.first { $0.mode == .strikes && !$0.adult && !$0.premium })
        _ = model.toggle(deck)
        model.startGame()
        let game = try XCTUnwrap(model.game)
        let frame = ScreenFrame.current(model: model)
        guard case .dare(let screen) = frame else {
            return XCTFail("expected a dare frame")
        }
        XCTAssertEqual(screen.seats.map(\.name), ["Ann", "Bo", "Cy"])
        XCTAssertEqual(screen.card, game.current.card)
        XCTAssertEqual(screen.segments.map(\.text).joined(), game.currentText)
        XCTAssertEqual(screen.player, game.currentPlayer.name)
        XCTAssertEqual(screen.strikeLimit, game.settings.strikeLimit)
        XCTAssertFalse(screen.isOver)
        XCTAssertEqual(try roundTrip(frame), frame)

        // A move changes the picture, and the new one travels just as well.
        game.skip()
        let next = ScreenFrame.current(model: model)
        XCTAssertNotEqual(next, frame)
        XCTAssertEqual(try roundTrip(next), next)
        guard case .dare(let after) = next else {
            return XCTFail("expected a dare frame")
        }
        XCTAssertEqual(after.seats.map(\.strikes), game.players.map(\.strikes))
        model.endGame()
    }

    func testFourHeadGoesToTheScreen() throws {
        let model = try freshModel()
        _ = model.addPlayer("Ann")
        _ = model.addPlayer("Bo")
        let deck = try XCTUnwrap(model.content.manifest.decks.first { $0.mode == .guess && !$0.adult && !$0.premium })
        _ = model.toggle(deck)
        model.startGame()
        let game = try XCTUnwrap(model.guess)
        game.startTurn()
        game.mark(correct: true)
        let frame = ScreenFrame.current(model: model)
        guard case .guess(let screen) = frame else {
            return XCTFail("expected a 4Head frame")
        }
        XCTAssertEqual(screen.phase, .playing)
        XCTAssertEqual(screen.player, "Ann")
        XCTAssertEqual(screen.turnScore, 1)
        XCTAssertEqual(screen.ranking.map(\.name), ["Ann", "Bo"])
        XCTAssertEqual(try roundTrip(frame), frame)
        model.endGame()
    }

    func testTheScreenNeverGetsTheSecretWord() throws {
        let secret = deck("s", mode: .guess, cards: (1...12).map {
            card("s-\($0)", level: nil, kind: .word, text: "Moonquake\($0)")
        })
        let game = try XCTUnwrap(GuessGame(playerNames: ["Ann", "Bo"], deck: secret))
        var shown: [String] = []

        func check() throws {
            let frame = ScreenFrame.guess(GuessScreen(game: game))
            let json = try XCTUnwrap(String(data: try JSONEncoder().encode(frame), encoding: .utf8))
            XCTAssertFalse(json.contains("Moonquake"), "a word reached the screen in phase \(game.phase)")
            for word in shown {
                XCTAssertFalse(json.contains(word), word)
            }
            XCTAssertEqual(try roundTrip(frame), frame)
        }

        try check()
        game.startTurn()
        for index in 0..<6 {
            XCTAssertFalse(game.word.isEmpty)
            shown.append(game.word)
            try check()
            game.mark(correct: index % 2 == 0)
        }
        shown.append(game.word)
        game.endTurn()
        XCTAssertEqual(game.phase, .summary)
        try check()
        game.next()
        try check()
    }

    func testAPartyRoomGoesToTheScreen() throws {
        // The lobby of a room on this phone: who is in and the room number.
        let room = PartyRoom(host: "Host", device: "host", game: .blend, network: false)
        room.addBot(BotLink(name: "Ava", delay: 0))
        let lobby = RoomScreen(room: room)
        XCTAssertTrue(lobby.lobby)
        XCTAssertNil(lobby.table)
        XCTAssertEqual(lobby.players, ["Host", "Ava"])
        XCTAssertEqual(lobby.joinName, "Host")
        XCTAssertEqual(lobby.code.count, 4)
        XCTAssertEqual(try roundTrip(.room(lobby)), .room(lobby))

        // One phone passed around: the shared table view goes to the screen, and no secret with it.
        let model = try freshModel()
        for name in ["Ann", "Bo", "Cy"] {
            _ = model.addPlayer(name)
        }
        model.startParty(.blend, phones: false)
        let party = try XCTUnwrap(model.party)
        let frame = ScreenFrame.current(model: model)
        guard case .room(let screen) = frame else {
            return XCTFail("expected a room frame")
        }
        XCTAssertFalse(screen.lobby)
        XCTAssertEqual(screen.game, .blend)
        XCTAssertEqual(screen.table, party.views[PartySeat.table])
        let table = try XCTUnwrap(PartyCoder.decode(BlendRules.View.self, try XCTUnwrap(screen.table)))
        XCTAssertNil(table.word)
        XCTAssertEqual(try roundTrip(frame), frame)
        model.endParty()
    }
}

/// The big room changes: everyone busy, every answer shown, and no line twice in a night.
final class BigRoomTests: XCTestCase {

    func testNextGameTonightBringsOutLinesNobodyHasSeen() throws {
        PartyMemory.forget(.mostly)
        defer { PartyMemory.forget(.mostly) }
        let pool = (0..<10).map { "Line \($0)" }
        XCTAssertEqual(PartyMemory.fresh(pool, .mostly, enough: 4) { $0 }, pool, "nothing seen yet")
        PartyMemory.remember(.mostly, ["Line 2", "Line 3"])
        PartyMemory.remember(.mostly, "Line 0")
        let next = PartyMemory.fresh(pool, .mostly, enough: 4) { $0 }
        XCTAssertEqual(next.count, 7)
        XCTAssertTrue(Set(next).isDisjoint(with: ["Line 0", "Line 2", "Line 3"]))
        // Down to the last few: the ones shown longest ago come back first.
        PartyMemory.remember(.mostly, (4..<10).map { "Line \($0)" })
        XCTAssertEqual(PartyMemory.fresh(pool, .mostly, enough: 3) { $0 }, ["Line 1", "Line 2", "Line 3"])
        // Shown again moves it to the back of the line.
        PartyMemory.remember(.mostly, "Line 2")
        XCTAssertEqual(PartyMemory.fresh(pool, .mostly, enough: 3) { $0 }, ["Line 1", "Line 3", "Line 0"])
    }

    func testPlayingAGameIsRemembered() throws {
        PartyMemory.forget(.mostly)
        defer { PartyMemory.forget(.mostly) }
        let rules = try XCTUnwrap(PartyGame.mostly.makeRules(players: ["Ann", "Bo", "Cy", "Di"], content: .shared) as? MostlyRules)
        XCTAssertEqual(PartyMemory.recent(.mostly).count, 1)
        XCTAssertEqual(rules.round, 1)
        _ = PartyGame.mostly.makeRules(players: ["Ann", "Bo", "Cy", "Di"], content: .shared)
        XCTAssertEqual(PartyMemory.recent(.mostly).count, 2, "the second game opened on a different line")
    }

    func testABigRoomIsNotOfferedTheOneAtATimeGames() {
        XCTAssertTrue(PartyGame.bus.suits(6))
        XCTAssertFalse(PartyGame.bus.suits(7))
        XCTAssertTrue(PartyGame.sync.suits(2))
        XCTAssertFalse(PartyGame.sync.suits(5))
        XCTAssertFalse(HomeGame.picks(players: 12).contains(.bus))
        XCTAssertFalse(HomeGame.picks(players: 12).contains(.sync))
        XCTAssertTrue(HomeGame.forTwo.contains(.sync))
        XCTAssertFalse(GameShelf.party.games.contains(.sync))
        for game in PartyGame.allCases where game != .bus && game != .sync && !game.isShelved {
            XCTAssertTrue(game.suits(PartyGame.roomSize), game.rawValue)
        }
    }

    func testWhoSaidShowsEveryAnswerOnceInARoomOfTwenty() throws {
        let names = (0..<20).map { "P\($0)" }
        let rules = try XCTUnwrap(WhoSaidRules(players: names, questions: ["Q1?", "Q2?", "Q3?"]))
        XCTAssertEqual(rules.rounds, 1)
        for seat in 0..<20 {
            rules.perform(PartyCoder.encode(WhoSaidRules.Action.answer("Answer \(seat)")), from: seat)
        }
        XCTAssertEqual(rules.view(for: 0).total, 20)
        XCTAssertEqual(rules.view(for: 0).timeLimit, WhoSaidRules.guessSeconds)
        var shown: [String] = []
        for _ in 0..<20 {
            XCTAssertEqual(rules.phase, .guess)
            let author = rules.order[rules.current]
            shown.append(try XCTUnwrap(rules.view(for: PartySeat.table).answer))
            let step = rules.step
            // The writer's pretend pick, then everyone else gets it right. The last pick ends the clock early.
            for seat in 0..<20 {
                XCTAssertEqual(rules.phase, .guess)
                let target = seat == author ? (author + 1) % 20 : author
                rules.perform(PartyCoder.encode(WhoSaidRules.Action.guess(target, step: step)), from: seat)
                XCTAssertFalse(rules.isWaiting(for: seat))
            }
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.guesses.count, 19)
            rules.perform(PartyCoder.encode(WhoSaidRules.Action.next), from: 0)
        }
        XCTAssertEqual(shown.count, 20)
        XCTAssertEqual(Set(shown), Set((0..<20).map { "Answer \($0)" }), "every answer gets its moment")
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, Array(repeating: 19, count: 20))
    }

    func testWhoSaidWritersCannotGuessTheirOwn() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: ["Ann", "Bo", "Cy", "Di"], questions: ["Q1?", "Q2?"]))
        for seat in 0..<4 {
            rules.perform(PartyCoder.encode(WhoSaidRules.Action.answer("Answer \(seat)")), from: seat)
        }
        let author = rules.order[rules.current]
        XCTAssertFalse(rules.view(for: author).choices.contains { $0.seat == author })
        rules.perform(PartyCoder.encode(WhoSaidRules.Action.guess(author, step: rules.step)), from: author)
        XCTAssertNil(rules.guesses[author])
        XCTAssertFalse(rules.view(for: author).decoyDone)
        // The pretend pick keeps the secret and scores nothing.
        rules.perform(PartyCoder.encode(WhoSaidRules.Action.guess((author + 1) % 4, step: rules.step)), from: author)
        XCTAssertNil(rules.guesses[author])
        XCTAssertFalse(rules.isWaiting(for: author))
        // One guesses and the other two leave: nobody still here can guess, so the answer is revealed.
        let others = (0..<4).filter { $0 != author }
        rules.perform(PartyCoder.encode(WhoSaidRules.Action.guess(author, step: rules.step)), from: others[0])
        rules.setAway(others[1], true)
        XCTAssertFalse(rules.isWaiting(for: others[1]))
        XCTAssertEqual(rules.phase, .guess)
        rules.setAway(others[2], true)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores[author], 0)
        XCTAssertEqual(rules.scores[others[0]], 1)
    }

    func testWhoSaidRoundsGoByRoomSize() throws {
        for (count, rounds) in [(3, 3), (7, 3), (8, 2), (13, 2), (14, 1), (24, 1)] {
            let names = (0..<count).map { "P\($0)" }
            let rules = try XCTUnwrap(WhoSaidRules(players: names, questions: ["Q1?", "Q2?"]))
            XCTAssertEqual(rules.rounds, rounds, "\(count) players")
            // One passed phone takes longer, so it plays fewer.
            let passed = try XCTUnwrap(WhoSaidRules(players: names, questions: ["Q1?", "Q2?"], onePhone: true))
            XCTAssertEqual(passed.rounds, count < 8 ? 2 : 1, "\(count) on one phone")
        }
        // A room that grows as it plays drops the rounds it has no time for.
        let growing = try XCTUnwrap(WhoSaidRules(players: (0..<7).map { "P\($0)" }, questions: ["Q1?", "Q2?"]))
        XCTAssertTrue(growing.admit("Late"))
        XCTAssertEqual(growing.rounds, 2)
    }

    func testWhoSaidOnOnePhoneStillShowsEveryAnswer() throws {
        let rules = try XCTUnwrap(WhoSaidRules(players: (0..<12).map { "P\($0)" }, questions: ["Q1?", "Q2?"], onePhone: true))
        for seat in 0..<12 {
            rules.perform(PartyCoder.encode(WhoSaidRules.Action.answer("Answer \(seat)")), from: seat)
        }
        XCTAssertEqual(rules.phase, .guessAll)
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
        XCTAssertEqual(rules.view(for: 0).cards.count, 11, "every answer but your own")
        for seat in 0..<12 {
            rules.perform(PartyCoder.encode(WhoSaidRules.Action.guessAll(rules.order, step: rules.step)), from: seat)
        }
        var shown: Set<String> = []
        for _ in 0..<12 {
            XCTAssertEqual(rules.phase, .reveal)
            shown.insert(try XCTUnwrap(rules.view(for: PartySeat.table).answer))
            rules.perform(PartyCoder.encode(WhoSaidRules.Action.next), from: PartySeat.table)
        }
        XCTAssertEqual(shown.count, 12)
        XCTAssertEqual(rules.phase, .over)
    }

    // MARK: Mafia ghosts

    private func ghostAct(_ rules: NightRules, _ action: NightRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    /// A game on the morning after night one, with a Civilian whacked: the first ghost.
    private func gameWithAGhost() throws -> (rules: NightRules, devil: Int, ghost: Int) {
        let rules = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"]))
        for seat in 0..<5 {
            ghostAct(rules, .seen, from: seat)
        }
        let devil = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let ghost = try XCTUnwrap(rules.roles.firstIndex(of: .guest))
        ghostAct(rules, .pick(ghost), from: devil)
        ghostAct(rules, .skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertFalse(rules.alive[ghost])
        return (rules, devil, ghost)
    }

    func testMafiaGhostScoresARightGuessOnceTheRoleIsOut() throws {
        let (rules, devil, ghost) = try gameWithAGhost()
        XCTAssertEqual(rules.view(for: ghost).ghostPoints, 0)
        // Between rounds there is nothing to guess.
        ghostAct(rules, .ghost(devil), from: ghost)
        XCTAssertEqual(rules.view(for: ghost).ghostLog, [])

        // Day one: a right guess. Only one a round, and it stays unmarked while the role is secret.
        ghostAct(rules, .startVote, from: 0)
        XCTAssertEqual(rules.view(for: ghost).ghostChoices, (0..<5).filter { $0 != ghost })
        ghostAct(rules, .ghost(devil), from: ghost)
        ghostAct(rules, .ghost(devil), from: ghost)
        let guessed = rules.view(for: ghost)
        XCTAssertEqual(guessed.ghostChoices, [])
        XCTAssertEqual(guessed.ghostPoints, 0)
        XCTAssertNil(guessed.seats[devil].role)
        let day = L("night.kicker.day", ["n": "1"])
        XCTAssertEqual(guessed.ghostLog, [L("night.ghost.line.open", ["when": day, "name": rules.players[devil]])])
        ghostAct(rules, .skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .verdict)

        // Night two: a wrong guess. Day two: another right one.
        ghostAct(rules, .nextNight, from: 0)
        let innocent = try XCTUnwrap((0..<5).first { rules.alive[$0] && $0 != devil })
        ghostAct(rules, .ghost(innocent), from: ghost)
        ghostAct(rules, .skipWaiting, from: 0)
        ghostAct(rules, .startVote, from: 0)
        ghostAct(rules, .ghost(devil), from: ghost)
        XCTAssertEqual(rules.view(for: ghost).ghostPoints, 0)
        XCTAssertNil(rules.view(for: ghost).bestGhost)
        ghostAct(rules, .pick(devil), from: innocent)
        ghostAct(rules, .skipWaiting, from: 0)

        XCTAssertEqual(rules.phase, .over)
        let end = rules.view(for: ghost)
        XCTAssertEqual(end.ghostPoints, 2)
        XCTAssertEqual(end.ghostLog?.count, 3)
        XCTAssertEqual(end.ghostLog?.first, L("night.ghost.line.right", ["when": day, "name": rules.players[devil]]))
        // The whole room hears who the best ghost was.
        let best = L("night.ghost.best", ["name": rules.players[ghost], "n": "2"])
        XCTAssertEqual(end.bestGhost, best)
        XCTAssertEqual(rules.view(for: PartySeat.table).bestGhost, best)
        // A new game starts with no ghosts.
        ghostAct(rules, .again, from: 0)
        XCTAssertNil(rules.view(for: ghost).ghostPoints)
    }

    func testMafiaNeverWaitsForAGhost() throws {
        let (rules, _, ghost) = try gameWithAGhost()
        ghostAct(rules, .startVote, from: 0)
        XCTAssertFalse(rules.isWaiting(for: ghost))
        XCTAssertFalse(rules.view(for: 0).waitingFor.contains(rules.players[ghost]))
        // Everyone still in votes, the ghost never guesses, and the vote ends.
        for seat in 0..<5 where seat != ghost {
            XCTAssertEqual(rules.phase, .vote)
            ghostAct(rules, .skip, from: seat)
        }
        XCTAssertEqual(rules.phase, .verdict)
        // The same at night.
        ghostAct(rules, .nextNight, from: 0)
        XCTAssertFalse(rules.isWaiting(for: ghost))
        XCTAssertEqual(rules.view(for: ghost).nightLeft, 4)
        for seat in 0..<5 where seat != ghost {
            XCTAssertEqual(rules.phase, .night)
            let target = try XCTUnwrap(rules.view(for: seat).choices.first)
            ghostAct(rules, .pick(target), from: seat)
            ghostAct(rules, .ack, from: seat)
        }
        XCTAssertNotEqual(rules.phase, .night)
    }

    func testMafiaGhostGuessesDoNotTouchTheVoteOrTheNight() throws {
        let (rules, devil, ghost) = try gameWithAGhost()
        let innocent = try XCTUnwrap((0..<5).first { rules.alive[$0] && $0 != devil })
        ghostAct(rules, .startVote, from: 0)
        ghostAct(rules, .ghost(innocent), from: ghost)
        // A ghost has no vote either.
        ghostAct(rules, .pick(innocent), from: ghost)
        XCTAssertTrue(rules.votes.isEmpty)
        XCTAssertEqual(rules.phase, .vote)
        ghostAct(rules, .skipWaiting, from: 0)
        XCTAssertEqual(rules.view(for: 0).news?.noneReason, .noVotes)
        XCTAssertTrue(rules.alive[innocent])
        // At night the guess whacks nobody, suspects nobody and leaves the head count alone.
        ghostAct(rules, .nextNight, from: 0)
        ghostAct(rules, .ghost(innocent), from: ghost)
        XCTAssertEqual(rules.view(for: 0).nightLeft, 4)
        ghostAct(rules, .skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .morning)
        XCTAssertTrue(rules.alive[innocent])
        XCTAssertNil(rules.view(for: 0).news?.suspect)
    }

    func testOnlyPlayersWhoAreOutAndNotMafiaAreGhosts() throws {
        let (first, devil, ghost) = try gameWithAGhost()
        ghostAct(first, .startVote, from: 0)
        XCTAssertNil(first.view(for: devil).ghostPoints)
        XCTAssertNil(first.view(for: PartySeat.table).ghostPoints)
        XCTAssertNotNil(NightRules.bot(first.view(for: ghost)))

        // Two Mafia: the one voted out still knows the other, so they don't get to guess.
        let rules = try XCTUnwrap(NightRules(players: (0..<7).map { "P\($0)" }))
        for seat in 0..<7 {
            ghostAct(rules, .seen, from: seat)
        }
        ghostAct(rules, .skipWaiting, from: 0)
        ghostAct(rules, .startVote, from: 0)
        let out = try XCTUnwrap(rules.roles.firstIndex(of: .devil))
        let partner = try XCTUnwrap(rules.roles.lastIndex(of: .devil))
        ghostAct(rules, .pick(out), from: partner)
        ghostAct(rules, .skipWaiting, from: 0)
        XCTAssertEqual(rules.phase, .verdict)
        XCTAssertFalse(rules.alive[out])
        ghostAct(rules, .nextNight, from: 0)
        ghostAct(rules, .ghost(partner), from: out)
        XCTAssertNil(rules.view(for: out).ghostPoints)
        XCTAssertNil(rules.view(for: out).ghostLog)

        // One phone passed around has no ghosts.
        let pass = try XCTUnwrap(NightRules(players: ["Ann", "Bo", "Cy", "Di", "Ed"], onePhone: true))
        for seat in 0..<5 {
            ghostAct(pass, .seen, from: seat)
        }
        let mafia = try XCTUnwrap(pass.roles.firstIndex(of: .devil))
        let gone = try XCTUnwrap(pass.roles.firstIndex(of: .guest))
        ghostAct(pass, .pick(gone), from: mafia)
        ghostAct(pass, .skipWaiting, from: PartySeat.table)
        XCTAssertFalse(pass.alive[gone])
        XCTAssertNil(pass.view(for: gone).ghostPoints)
    }

    /// A Code Words board with Sun's clue in. Even seats are Sun and seat 0 is their captain,
    /// so ten players make four Sun guessers: seats 2, 4, 6 and 8.
    private func linksGuessing(_ count: Int, onePhone: Bool = false) throws -> LinksRules {
        let names = (0..<count).map { "P\($0)" }
        let rules = try XCTUnwrap(LinksRules(players: names, words: (0..<40).map { "Word\($0)" }, onePhone: onePhone))
        links(rules, .start, from: onePhone ? PartySeat.table : 0)
        links(rules, .clue("Zigzag", 3), from: 0)
        XCTAssertEqual(rules.phase, .guess)
        return rules
    }

    private func links(_ rules: LinksRules, _ action: LinksRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    func testCodeWordsABigTeamHasToAgreeOnAWord() throws {
        let rules = try linksGuessing(10)
        let sun = rules.key.indices.filter { rules.key[$0] == .sun }
        XCTAssertEqual(rules.view(for: 2).picksNeeded, 3)
        // The captain and the other team have no say.
        links(rules, .pick(sun[0]), from: 0)
        links(rules, .pick(sun[0]), from: 1)
        XCTAssertEqual(rules.view(for: 2).picks, [])
        links(rules, .pick(sun[0]), from: 2)
        links(rules, .pick(sun[0]), from: 4)
        // Picking the same word twice is still one pick.
        links(rules, .pick(sun[0]), from: 4)
        links(rules, .pick(sun[1]), from: 6)
        XCTAssertFalse(rules.flipped[sun[0]], "two of four is not more than half")
        // The whole team and the table see who picked what. The other team does not.
        let team = rules.view(for: 8)
        XCTAssertEqual(team.picks?.map(\.seat), [2, 4, 6])
        XCTAssertEqual(team.picks?.map(\.index), [sun[0], sun[0], sun[1]])
        XCTAssertEqual(team.picks?.first?.name, "P2")
        XCTAssertEqual(rules.view(for: PartySeat.table).picks?.count, 3)
        XCTAssertNil(rules.view(for: 1).picks)
        // The third pick flips it, and the picks on other words start over.
        links(rules, .pick(sun[0]), from: 8)
        XCTAssertTrue(rules.flipped[sun[0]])
        XCTAssertFalse(rules.flipped[sun[1]])
        XCTAssertEqual(rules.guessesLeft, 3)
        XCTAssertEqual(rules.view(for: 2).picks, [])
        // Ending the turn works as before, and leaves no picks behind.
        links(rules, .pick(sun[1]), from: 6)
        links(rules, .endTurn, from: 2)
        XCTAssertEqual(rules.turn, .moon)
        links(rules, .clue("Orbit", 2), from: rules.captain(of: .moon))
        XCTAssertEqual(rules.view(for: 3).picks, [])
        XCTAssertNil(rules.view(for: 2).picks)
    }

    func testCodeWordsOneOrTwoGuessersFlipAtOnce() throws {
        for count in [4, 6] {
            let rules = try linksGuessing(count)
            let sun = try XCTUnwrap(rules.key.firstIndex(of: .sun))
            XCTAssertEqual(rules.view(for: 2).picksNeeded, 1)
            links(rules, .pick(sun), from: 2)
            XCTAssertTrue(rules.flipped[sun], "\(count) players")
        }
        // Three guessers is where the team starts to agree: two of them flip a word.
        let three = try linksGuessing(8)
        let sun = try XCTUnwrap(three.key.firstIndex(of: .sun))
        links(three, .pick(sun), from: 2)
        XCTAssertFalse(three.flipped[sun])
        links(three, .pick(sun), from: 4)
        XCTAssertTrue(three.flipped[sun])
    }

    func testCodeWordsAPickCanMoveOrBeTakenBack() throws {
        let rules = try linksGuessing(10)
        let sun = rules.key.indices.filter { rules.key[$0] == .sun }
        links(rules, .pick(sun[0]), from: 2)
        links(rules, .pick(sun[0]), from: 4)
        // Seat 4 changes their mind, so seat 6 only makes two.
        links(rules, .pick(sun[1]), from: 4)
        links(rules, .pick(sun[0]), from: 6)
        XCTAssertFalse(rules.flipped[sun[0]])
        XCTAssertEqual(rules.view(for: 4).picks?.first { $0.seat == 4 }?.index, sun[1])
        // Seat 2 takes theirs back, so seat 8 only makes two again.
        links(rules, .takeBack, from: 2)
        XCTAssertEqual(rules.view(for: 4).picks?.map(\.seat), [4, 6])
        links(rules, .pick(sun[0]), from: 8)
        XCTAssertFalse(rules.flipped[sun[0]])
        links(rules, .pick(sun[0]), from: 4)
        XCTAssertTrue(rules.flipped[sun[0]])
    }

    func testCodeWordsAwayGuessersDoNotCount() throws {
        // Four guessers, two agree, and a third phone leaves: two of three is enough now.
        let rules = try linksGuessing(10)
        let sun = rules.key.indices.filter { rules.key[$0] == .sun }
        links(rules, .pick(sun[0]), from: 2)
        links(rules, .pick(sun[0]), from: 4)
        XCTAssertFalse(rules.flipped[sun[0]])
        rules.setAway(8, true)
        XCTAssertTrue(rules.flipped[sun[0]])
        XCTAssertEqual(rules.view(for: 2).picksNeeded, 2)
        // A pick leaves with its phone.
        links(rules, .pick(sun[1]), from: 6)
        rules.setAway(8, false)
        rules.setAway(6, true)
        XCTAssertEqual(rules.view(for: 2).picks, [])
        links(rules, .pick(sun[1]), from: 2)
        XCTAssertFalse(rules.flipped[sun[1]])
        // Down to two guessers, one old pick never flips a word by itself. The next tap does.
        rules.setAway(8, true)
        XCTAssertFalse(rules.flipped[sun[1]])
        XCTAssertEqual(rules.view(for: 2).picksNeeded, 1)
        XCTAssertEqual(rules.view(for: 2).picks, [])
        links(rules, .pick(sun[1]), from: 4)
        XCTAssertTrue(rules.flipped[sun[1]])
    }

    func testCodeWordsOnOnePhoneStillFlipsWithOnePick() throws {
        let rules = try linksGuessing(10, onePhone: true)
        let sun = try XCTUnwrap(rules.key.firstIndex(of: .sun))
        XCTAssertEqual(rules.view(for: PartySeat.table).picksNeeded, 1)
        links(rules, .pick(sun), from: PartySeat.table)
        XCTAssertTrue(rules.flipped[sun])
    }

    func testCodeWordsBotsAgreeOnAWord() throws {
        let rules = try linksGuessing(10)
        for _ in 0..<2 {
            for seat in [2, 4, 6, 8] where !rules.flipped.contains(true) {
                if let action = LinksRules.bot(rules.view(for: seat)) {
                    links(rules, action, from: seat)
                }
            }
        }
        XCTAssertTrue(rules.flipped.contains(true))
    }

    /// A Sketchy game with every page filled in, at the start of its replay. Nobody nails a guess.
    private func sketchyReplay(players count: Int, onePhone: Bool = false) throws -> DoodleRules {
        let names = (0..<count).map { "P\($0)" }
        let rules = try XCTUnwrap(DoodleRules(players: names, prompts: (0..<count).map { "Prompt \($0)" }, onePhone: onePhone))
        for step in 0..<rules.steps {
            for seat in 0..<count {
                let action: DoodleRules.Action = rules.task(at: step) == .draw
                    ? .draw(DoodleRules.botDrawing())
                    : .write("Step\(step)seat\(seat)")
                rules.perform(PartyCoder.encode(action), from: seat)
            }
        }
        XCTAssertEqual(rules.phase, .reveal)
        return rules
    }

    func testSketchyReplayTurnsItsOwnPages() throws {
        let rules = try sketchyReplay(players: 5)
        var clock = Date()
        rules.now = { clock }
        // Start the first page's time over on the test's clock: end the first book, open the second.
        rules.perform(PartyCoder.encode(DoodleRules.Action.skipBook(rules.position)), from: 0)
        XCTAssertEqual(rules.revealChain, 1)
        XCTAssertEqual(rules.view(for: 2).timeLimit, DoodleRules.wordsPageSeconds)
        let timeUp = PartyCoder.encode(DoodleRules.Action.timeUp)

        rules.perform(timeUp, from: 0)
        XCTAssertEqual(rules.revealCount, 1, "too early to turn the page")
        clock = clock.addingTimeInterval(DoodleRules.wordsPageSeconds)
        rules.perform(timeUp, from: 2)
        XCTAssertEqual(rules.revealCount, 1, "only the host's phone keeps time")
        rules.perform(timeUp, from: 0)
        XCTAssertEqual(rules.revealCount, 2)
        XCTAssertEqual(rules.view(for: 2).timeLimit, DoodleRules.drawingPageSeconds, "a drawing stays up longer")

        // Nobody is waited for, and nobody taps: the pages run on to the ending.
        var turns = 0
        while rules.phase == .reveal && turns < 10 {
            XCTAssertTrue((0..<5).allSatisfy { !rules.isWaiting(for: $0) })
            XCTAssertNil(rules.view(for: 0).shown.last?.jumped, "a small room sees every page")
            clock = clock.addingTimeInterval(DoodleRules.drawingPageSeconds)
            rules.perform(timeUp, from: 0)
            turns += 1
        }
        XCTAssertEqual(turns, 3)
        XCTAssertEqual(rules.phase, .pick)
        rules.perform(PartyCoder.encode(DoodleRules.Action.skipWaiting), from: 0)
        XCTAssertEqual(rules.phase, .results)
        XCTAssertEqual(rules.view(for: 3).timeLimit, DoodleRules.resultsSeconds)
        clock = clock.addingTimeInterval(DoodleRules.resultsSeconds)
        rules.perform(timeUp, from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.revealChain, 2)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertNil(rules.view(for: 0).timeLeft)
    }

    func testSketchyShowsAShortCutOfEachBookInABigRoom() throws {
        XCTAssertEqual(try sketchyReplay(players: 8).pages(in: 0), Array(0..<9), "eight books play in full")
        let rules = try sketchyReplay(players: 12)
        XCTAssertEqual(rules.chains[0].count, 9)
        XCTAssertEqual(rules.pages(in: 0), [0, 3, 8])
        XCTAssertEqual(rules.view(for: 5).chainLength, 3)
        XCTAssertEqual(rules.view(for: 5).shown.map(\.index), [0])
        rules.perform(PartyCoder.encode(DoodleRules.Action.next(rules.position)), from: 0)
        let middle = rules.view(for: 5).shown
        XCTAssertEqual(middle.map(\.index), [0, 3])
        XCTAssertNotNil(middle.last?.drawing, "the middle page is a drawing")
        XCTAssertEqual(middle.last?.jumped, 2)
        rules.perform(PartyCoder.encode(DoodleRules.Action.next(rules.position)), from: 0)
        XCTAssertEqual(rules.phase, .pick)
        let ending = rules.view(for: 5)
        XCTAssertEqual(ending.finale?.index, 8)
        XCTAssertEqual(ending.finale?.jumped, 4)
        XCTAssertEqual(ending.moments.count, 8, "the owner still picks from the whole book")
    }

    func testSketchyHostAndOwnerCanSkipABook() throws {
        let rules = try sketchyReplay(players: 3)
        let at = rules.position
        rules.perform(PartyCoder.encode(DoodleRules.Action.skipBook(at)), from: 1)
        XCTAssertEqual(rules.revealChain, 0, "it isn't their book")
        rules.perform(PartyCoder.encode(DoodleRules.Action.skipBook(at)), from: 0)
        rules.perform(PartyCoder.encode(DoodleRules.Action.skipBook(at)), from: 0)
        XCTAssertEqual(rules.revealChain, 1, "a second tap from an older screen is ignored")
        rules.perform(PartyCoder.encode(DoodleRules.Action.skipBook(rules.position)), from: 1)
        XCTAssertEqual(rules.revealChain, 2)
        rules.perform(PartyCoder.encode(DoodleRules.Action.skipBook(rules.position)), from: 0)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertNil(rules.view(for: 0).timeLeft)
    }

    func testSketchyReplayWaitsForATapOnOnePhone() throws {
        let rules = try sketchyReplay(players: 3, onePhone: true)
        XCTAssertNil(rules.view(for: PartySeat.table).timeLeft)
        rules.now = { Date().addingTimeInterval(600) }
        rules.perform(PartyCoder.encode(DoodleRules.Action.timeUp), from: PartySeat.table)
        XCTAssertEqual(rules.revealCount, 1)
        rules.perform(PartyCoder.encode(DoodleRules.Action.next(rules.position)), from: PartySeat.table)
        XCTAssertEqual(rules.revealCount, 2)
    }

    func testKingsRightCallScoresAndNeverBlocksTheDraw() throws {
        let first = PlayingCard(rank: 4, suit: .hearts)
        let second = PlayingCard(rank: 7, suit: .clubs)
        let deck = [first, second] + PlayingCard.fullDeck.filter { $0 != first && $0 != second }
        let rules = try XCTUnwrap(KingsRules(players: ["Ann", "Bo", "Cy", "Di"], content: .shared, settings: PartySettings(), deck: deck))
        func act(_ action: KingsRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        XCTAssertEqual(rules.current, 0)
        XCTAssertEqual(rules.view(for: 0).canBet, false, "the drawer can't call their own card")
        XCTAssertEqual(rules.view(for: 1).canBet, true)
        XCTAssertEqual(rules.view(for: PartySeat.table).canBet, false)
        act(.callIt(red: true, turn: rules.turn), 0)
        act(.callIt(red: true, turn: rules.turn + 1), 1)
        act(.callIt(red: true, turn: rules.turn), PartySeat.table)
        XCTAssertTrue(rules.bets.isEmpty, "no calls from the drawer, the shared screen or for another turn")

        act(.callIt(red: false, turn: rules.turn), 1)
        act(.callIt(red: true, turn: rules.turn), 1)
        act(.callIt(red: false, turn: rules.turn), 2)
        XCTAssertEqual(rules.view(for: 1).myBet, true, "a call can change until the card is out")
        XCTAssertNil(rules.view(for: 3).myBet)
        XCTAssertEqual(rules.view(for: 3).betCount, 2)
        for seat in 1...3 {
            XCTAssertFalse(rules.isWaiting(for: seat), "nobody waits on a call")
        }
        XCTAssertTrue(rules.isWaiting(for: 0))

        // Di never called, and the card comes out anyway.
        act(.draw(turn: rules.turn), 0)
        XCTAssertEqual(rules.phase, .card)
        XCTAssertEqual(rules.calls, [0, 1, 0, 0])
        XCTAssertEqual(rules.view(for: 1).calledIt, true)
        XCTAssertEqual(rules.view(for: 2).calledIt, false)
        XCTAssertNil(rules.view(for: 3).calledIt)
        XCTAssertEqual(rules.view(for: 3).calledRight, ["Bo"])
        XCTAssertEqual(rules.view(for: 3).bestCallers, ["Bo"])
        XCTAssertEqual(rules.view(for: 3).bestCalls, 1)
        act(.callIt(red: true, turn: rules.turn), 3)
        XCTAssertTrue(rules.bets.isEmpty, "calls close when the card is out")
        let decoded = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, rules.viewData(for: 1)))
        XCTAssertEqual(decoded, rules.view(for: 1))

        // The next turn starts clean, and it is Bo who can't call now.
        act(.next(turn: rules.turn), 0)
        XCTAssertNil(rules.view(for: 1).calledIt)
        XCTAssertEqual(rules.view(for: 1).canBet, false)
        XCTAssertEqual(rules.view(for: 0).canBet, true)
        act(.callIt(red: false, turn: rules.turn), 0)
        act(.draw(turn: rules.turn), 1)
        XCTAssertEqual(rules.calls, [1, 1, 0, 0])
        XCTAssertEqual(rules.strikes, [0, 0, 0, 0], "a call never costs anything")

        // The leaders are on the last screen, and Play again wipes them.
        rules.finishNow()
        XCTAssertEqual(rules.view(for: 2).bestCallers, ["Ann", "Bo"])
        act(.again, 0)
        XCTAssertEqual(rules.calls, [0, 0, 0, 0])
        XCTAssertEqual(rules.view(for: 2).bestCallers, [])
    }

    func testKingsCallsExpireOnASkippedTurnAndHideOnOnePhone() throws {
        let rules = try XCTUnwrap(KingsRules(players: ["Ann", "Bo", "Cy"], content: .shared, settings: PartySettings()))
        rules.perform(PartyCoder.encode(KingsRules.Action.callIt(red: true, turn: rules.turn)), from: 1)
        XCTAssertEqual(rules.bets.count, 1)
        rules.perform(PartyCoder.encode(KingsRules.Action.skip(turn: rules.turn)), from: 0)
        XCTAssertEqual(rules.phase, .draw)
        XCTAssertTrue(rules.bets.isEmpty)
        XCTAssertEqual(rules.calls, [0, 0, 0])

        let passed = try XCTUnwrap(KingsRules(players: ["Ann", "Bo", "Cy"], content: .shared, settings: PartySettings(onePhone: true)))
        passed.perform(PartyCoder.encode(KingsRules.Action.callIt(red: true, turn: passed.turn)), from: 1)
        XCTAssertTrue(passed.bets.isEmpty)
        XCTAssertEqual(passed.view(for: 1).canBet, false)
        passed.perform(PartyCoder.encode(KingsRules.Action.draw(turn: passed.turn)), from: PartySeat.table)
        XCTAssertNotNil(passed.drawn, "one phone still draws as before")
    }

    func testCheatRightBetScoresWhenSomeoneCalls() throws {
        let rules = try XCTUnwrap(CheatRules(players: ["Ann", "Bo", "Cy", "Di"], content: .shared, settings: PartySettings()))
        func act(_ action: CheatRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        let player = rules.current
        XCTAssertEqual(player, 0)
        XCTAssertEqual(rules.view(for: player).canBet, false, "nobody bets on their own play")
        XCTAssertEqual(rules.view(for: PartySeat.table).canBet, false)
        act(.bet(lie: true, turn: rules.turn), player)
        act(.bet(lie: true, turn: rules.turn - 1), 1)
        XCTAssertTrue(rules.bets.isEmpty)

        // One bet before the cards go down, one after.
        act(.bet(lie: true, turn: rules.turn), 1)
        XCTAssertFalse(rules.isWaiting(for: 1))
        XCTAssertFalse(rules.isWaiting(for: 2), "nobody waits on a bet")
        act(.play([try XCTUnwrap(rules.hands[player].first)], turn: rules.turn), player)
        XCTAssertEqual(rules.phase, .call)
        XCTAssertEqual(rules.view(for: 1).myBet, true, "the bet stays on this play")
        act(.bet(lie: false, turn: rules.turn), 2)
        act(.bet(lie: true, turn: rules.turn), player)
        XCTAssertEqual(rules.bets.count, 2)
        XCTAssertNil(rules.view(for: 3).myBet)
        XCTAssertEqual(rules.view(for: 3).betCount, 2)
        XCTAssertNil(rules.view(for: 1).betRight)

        let lied = rules.lastWasLie
        act(.call(turn: rules.turn), 3)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.reads, lied ? [0, 1, 0, 0] : [0, 0, 1, 0])
        XCTAssertEqual(rules.view(for: 1).betRight, lied)
        XCTAssertEqual(rules.view(for: 2).betRight, !lied)
        XCTAssertNil(rules.view(for: 3).betRight)
        XCTAssertEqual(rules.view(for: 3).readRight, [lied ? "Bo" : "Cy"])
        XCTAssertEqual(rules.view(for: 1).canBet, false, "bets close when the cards turn over")
        let decoded = try XCTUnwrap(PartyCoder.decode(CheatRules.View.self, rules.viewData(for: 1)))
        XCTAssertEqual(decoded, rules.view(for: 1))

        rules.finishNow()
        let end = rules.view(for: 0)
        XCTAssertEqual(end.bestReaders, [lied ? "Bo" : "Cy"])
        XCTAssertEqual(end.bestReads, 1)
        act(.again, 0)
        XCTAssertEqual(rules.reads, [0, 0, 0, 0])
    }

    func testCheatBetsExpireWhenNobodyCallsAndNeverHoldUpThePlay() throws {
        let rules = try XCTUnwrap(CheatRules(players: ["Ann", "Bo", "Cy"], content: .shared, settings: PartySettings()))
        func act(_ action: CheatRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        act(.bet(lie: true, turn: rules.turn), 1)
        act(.bet(lie: false, turn: rules.turn), 2)
        act(.play([try XCTUnwrap(rules.hands[0].first)], turn: rules.turn), 0)
        let turn = rules.turn
        act(.pass(turn: turn), 1)
        XCTAssertEqual(rules.phase, .call)
        act(.pass(turn: turn), 2)
        XCTAssertEqual(rules.phase, .turn, "the play stands as soon as everyone lets it go")
        XCTAssertTrue(rules.bets.isEmpty)
        XCTAssertEqual(rules.reads, [0, 0, 0])
        for seat in 0...2 {
            XCTAssertNil(rules.view(for: seat).betRight, "nobody learns if an unchecked play was a lie")
        }
        // No bets at all: the next play still goes through.
        act(.play([try XCTUnwrap(rules.hands[1].first)], turn: rules.turn), 1)
        act(.timeUp(turn: rules.turn), 0)
        XCTAssertEqual(rules.phase, .turn)
        XCTAssertEqual(rules.current, 2)

        let passed = try XCTUnwrap(CheatRules(players: ["Ann", "Bo", "Cy"], content: .shared, settings: PartySettings(onePhone: true)))
        passed.perform(PartyCoder.encode(CheatRules.Action.bet(lie: true, turn: passed.turn)), from: 1)
        XCTAssertTrue(passed.bets.isEmpty)
        XCTAssertEqual(passed.view(for: 1).canBet, false)
    }

    private func punchAct(_ rules: PunchRules, _ action: PunchRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    /// A game with everyone's answer in, at the first matchup of round one.
    private func punchAtTheVote(_ count: Int, onePhone: Bool = false) throws -> PunchRules {
        let names = (0..<count).map { "P\($0)" }
        let rules = try XCTUnwrap(PunchRules(players: names, prompts: ["One ____", "Two ____", "Three ____"], onePhone: onePhone))
        for seat in 0..<count {
            punchAct(rules, .answer("Answer \(seat)"), from: seat)
        }
        XCTAssertEqual(rules.phase, .vote)
        return rules
    }

    func testPunchBigRoomsVoteInMatchups() throws {
        // Six players still get the one ballot, and so does a phone passed around.
        for small in [try punchAtTheVote(6), try punchAtTheVote(8, onePhone: true)] {
            XCTAssertTrue(small.matches.isEmpty)
            XCTAssertNil(small.view(for: 0).matchup)
            XCTAssertEqual(small.view(for: 0).entries.count, small.players.count)
        }
        // Seven: two pairs and a three way matchup, with every answer in exactly one of them.
        let seven = try punchAtTheVote(7)
        XCTAssertEqual(seven.matches.map(\.count), [2, 2, 3])
        XCTAssertEqual(seven.matches.flatMap { $0 }.sorted(), Array(0..<7))
        let table = seven.view(for: PartySeat.table)
        XCTAssertEqual(table.matchup, PunchRules.Matchup(number: 1, of: 3, showing: false))
        XCTAssertEqual(table.entries.map(\.id), seven.matches[0])
        XCTAssertTrue(table.entries.allSatisfy { $0.author == nil && $0.votes == nil })
        XCTAssertFalse(table.canVote)
        // A crowd: a dozen pairs, and two rounds instead of three.
        let crowd = try punchAtTheVote(24)
        XCTAssertEqual(crowd.matches.count, 12)
        XCTAssertTrue(crowd.matches.allSatisfy { $0.count == 2 })
        XCTAssertEqual(crowd.rounds, 2)
        XCTAssertEqual(seven.rounds, 3)
    }

    func testPunchWritersSitOutTheirOwnMatchup() throws {
        let rules = try punchAtTheVote(8)
        let pair = rules.matches[0]
        for seat in 0..<8 {
            let writer = pair.contains(seat)
            XCTAssertEqual(rules.isWaiting(for: seat), !writer)
            XCTAssertEqual(rules.view(for: seat).canVote, !writer)
        }
        XCTAssertEqual(rules.view(for: 0).waitingFor.count, 6)
        // Not for themselves, and not for the other side either.
        punchAct(rules, .vote(pair[0], step: rules.step), from: pair[0])
        punchAct(rules, .vote(pair[1], step: rules.step), from: pair[0])
        XCTAssertTrue(rules.votes.isEmpty)
        // An answer from a later matchup can't be voted for yet.
        let voter = try XCTUnwrap((0..<8).first { !pair.contains($0) })
        punchAct(rules, .vote(rules.matches[1][0], step: rules.step), from: voter)
        XCTAssertTrue(rules.votes.isEmpty)
        punchAct(rules, .vote(pair[1], step: rules.step), from: voter)
        XCTAssertEqual(rules.votes, [voter: pair[1]])
        XCTAssertFalse(rules.isWaiting(for: voter))
        // Someone who left is not waited for.
        let gone = try XCTUnwrap((0..<8).first { !pair.contains($0) && $0 != voter })
        rules.setAway(gone, true)
        XCTAssertFalse(rules.isWaiting(for: gone))
        XCTAssertEqual(rules.view(for: 0).waitingFor.count, 4)
    }

    func testPunchMatchupEndsWhenEveryoneVotedAndShowsTheSplit() throws {
        let rules = try punchAtTheVote(8)
        let pair = rules.matches[0]
        let voters = (0..<8).filter { !pair.contains($0) }
        let voting = rules.step
        let clock = rules.clock
        for (index, seat) in voters.enumerated() {
            XCTAssertFalse(rules.showing)
            punchAct(rules, .vote(index == 0 ? pair[1] : pair[0], step: rules.step), from: seat)
        }
        // The last vote closes it, on a new clock, with the split and the writers up.
        XCTAssertTrue(rules.showing)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertNotEqual(rules.clock, clock)
        let split = rules.view(for: PartySeat.table)
        XCTAssertEqual(split.entries.map(\.id), pair)
        XCTAssertEqual(split.entries.map(\.votes), [5, 1])
        XCTAssertEqual(split.entries.map(\.author), ["P\(pair[0])", "P\(pair[1])"])
        XCTAssertTrue(split.waitingFor.isEmpty)
        // A late skip or time up meant for the vote does not skip the split. A guest can't move it on.
        punchAct(rules, .skipWaiting(step: voting), from: 0)
        punchAct(rules, .timeUp(step: voting, clock: clock), from: 0)
        punchAct(rules, .skipWaiting(step: rules.step), from: 3)
        XCTAssertTrue(rules.showing)
        XCTAssertEqual(rules.match, 0)
        // The split moves on by itself, to a matchup nobody has voted in.
        punchAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.match, 1)
        XCTAssertFalse(rules.showing)
        XCTAssertTrue(rules.votes.isEmpty)
        XCTAssertEqual(rules.view(for: 0).entries.map(\.id), rules.matches[1])
    }

    func testPunchMatchupClocks() throws {
        let pace = PartyTimer.pace
        defer { PartyTimer.pace = pace }
        PartyTimer.pace = 1
        let rules = try punchAtTheVote(9)
        XCTAssertEqual(rules.timeLimit, PunchRules.matchSeconds)
        // Time runs out with one vote in: that vote decides it.
        let voter = try XCTUnwrap((0..<9).first { !rules.matches[0].contains($0) })
        punchAct(rules, .vote(rules.matches[0][0], step: rules.step), from: voter)
        punchAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertTrue(rules.showing)
        XCTAssertEqual(rules.timeLimit, PunchRules.showSeconds)
        // With no timer the host moves it on.
        PartyTimer.pace = 0
        XCTAssertEqual(rules.timeLimit, 0)
        punchAct(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.match, 1)
        XCTAssertEqual(rules.timeLimit, 0)
    }

    func testPunchMatchupVotesAddUpToTheScore() throws {
        let rules = try punchAtTheVote(8)
        var expected = Array(repeating: 0, count: 8)
        for index in 0..<4 {
            XCTAssertEqual(rules.match, index)
            let pair = rules.matches[index]
            let voters = (0..<8).filter { !pair.contains($0) }
            for (place, seat) in voters.enumerated() {
                // The first matchup is a sweep. The others go four to two.
                let target = index == 0 || place < 4 ? pair[0] : pair[1]
                punchAct(rules, .vote(target, step: rules.step), from: seat)
            }
            XCTAssertEqual(rules.view(for: 0).entries.map(\.sweep), [index == 0, false])
            expected[pair[0]] = (index == 0 ? 6 : 4) * PunchRules.pointsPerVote + (index == 0 ? PunchRules.sweepBonus : 0)
            expected[pair[1]] = index == 0 ? 0 : 2 * PunchRules.pointsPerVote
            punchAct(rules, .skipWaiting(step: rules.step), from: 0)
        }
        XCTAssertEqual(rules.phase, .results)
        XCTAssertEqual(rules.scores, expected)
        // The results still hold every answer, the most votes first.
        let view = rules.view(for: 0)
        XCTAssertEqual(view.entries.count, 8)
        XCTAssertEqual(view.entries.first?.id, rules.matches[0][0])
        XCTAssertEqual(view.entries.first?.votes, 6)
        XCTAssertNotNil(view.matchup)
        punchAct(rules, .next, from: 0)
        XCTAssertEqual(rules.round, 2)
        XCTAssertTrue(rules.matches.isEmpty)
    }

    func testPunchCrowdPlaysThroughWithBots() throws {
        for count in [7, 13, 24] {
            let rules = try punchAtTheVote(count)
            var turns = 0
            while rules.phase != .over && turns < 300 {
                turns += 1
                for seat in 0..<count {
                    if let action = PunchRules.bot(rules.view(for: seat)) {
                        punchAct(rules, action, from: seat)
                    }
                }
                if rules.phase == .vote && rules.showing {
                    punchAct(rules, .skipWaiting(step: rules.step), from: 0)
                } else if rules.phase == .results {
                    punchAct(rules, .next, from: 0)
                }
            }
            XCTAssertEqual(rules.phase, .over, "\(count) players")
            XCTAssertEqual(rules.round, count >= PunchRules.bigGroup ? 2 : 3)
        }
    }

    func testPunchLatecomersNeverMakeThisRoundTheLast() throws {
        let names = (0..<12).map { "P\($0)" }
        let rules = try XCTUnwrap(PunchRules(players: names, prompts: ["One ____", "Two ____", "Three ____"]))
        XCTAssertEqual(rules.rounds, 3)
        XCTAssertTrue(rules.admit("Late"))
        XCTAssertEqual(rules.rounds, 2)
        XCTAssertFalse(rules.view(for: 0).double)
        // In round two of three it stays three, so the round being played doesn't turn into the final.
        let later = try XCTUnwrap(PunchRules(players: names, prompts: ["One ____", "Two ____", "Three ____"]))
        punchAct(later, .answer("Only me"), from: 1)
        punchAct(later, .answer("Me too"), from: 2)
        punchAct(later, .skipWaiting(step: later.step), from: 0)
        punchAct(later, .skipWaiting(step: later.step), from: 0)
        punchAct(later, .skipWaiting(step: later.step), from: 0)
        punchAct(later, .next, from: 0)
        XCTAssertEqual(later.round, 2)
        XCTAssertTrue(later.admit("Late"))
        XCTAssertEqual(later.rounds, 3)
        XCTAssertFalse(later.view(for: 0).double)
    }

    func testPunchKeepsTwinsApart() throws {
        let names = (0..<8).map { "P\($0)" }
        let rules = try XCTUnwrap(PunchRules(players: names, prompts: ["One ____", "Two ____", "Three ____"]))
        for seat in 0..<8 {
            punchAct(rules, .answer(seat < 2 ? "Same old thing" : "Answer \(seat)"), from: seat)
        }
        XCTAssertEqual(rules.matches.count, 4)
        XCTAssertFalse(rules.matches.contains { $0.contains(0) && $0.contains(1) })
    }

    func testPunchMatchupStringsAreThere() {
        for key in ["of", "tap", "points", "vs", "yours", "yours.detail", "to", "won", "sweep", "tie", "none", "jinx", "next", "results", "best"] {
            XCTAssertNotEqual(L("punch.match." + key), "punch.match." + key)
        }
    }

    // MARK: Imposter in a big room

    /// A round of Imposter with every card looked at, so the clues are up.
    private func blendRoom(_ count: Int, onePhone: Bool = false) throws -> BlendRules {
        let topics = [
            BlendTopic(name: "Fruit", words: ["Apple", "Pear", "Plum", "Kiwi", "Lime", "Fig", "Date", "Peach", "Mango"]),
            BlendTopic(name: "Tools", words: ["Hammer", "Saw", "Drill", "Wrench", "Level", "Chisel", "Clamp", "File", "Rake"]),
        ]
        let names = (0..<count).map { "P\($0)" }
        let rules = try XCTUnwrap(BlendRules(players: names, topics: topics, onePhone: onePhone))
        for seat in 0..<count {
            blendAct(rules, .seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .clues)
        return rules
    }

    private func blendAct(_ rules: BlendRules, _ action: BlendRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    func testABigRoomTypesItsCluesAtTheSameTime() throws {
        let rules = try blendRoom(BlendRules.togetherFrom)
        let start = rules.view(for: 1)
        XCTAssertEqual(start.writing, true)
        XCTAssertNil(start.speaker, "nobody takes turns")
        XCTAssertNil(start.wall)
        XCTAssertEqual(start.timeLimit, PartyTimer.seconds(BlendRules.writeSeconds))
        XCTAssertEqual(start.waitingFor.count, 13)

        // Everyone but the last player sends a word. Nobody sees any of them yet.
        for seat in 0..<12 {
            XCTAssertTrue(rules.isWaiting(for: seat))
            blendAct(rules, .clue("word\(seat)"), from: seat)
            XCTAssertFalse(rules.isWaiting(for: seat))
        }
        XCTAssertTrue(rules.writing)
        XCTAssertTrue(rules.isWaiting(for: 12))
        for seat in 0..<13 {
            XCTAssertNil(rules.view(for: seat).wall, "no word shows before the last one is in")
        }
        XCTAssertNil(rules.view(for: PartySeat.table).wall)
        XCTAssertEqual(rules.view(for: 3).myClue, "word3")
        XCTAssertNil(rules.view(for: 12).myClue)

        // The last word turns the whole wall over, on every screen, and the talk starts.
        blendAct(rules, .clue("word12"), from: 12)
        XCTAssertFalse(rules.writing)
        XCTAssertEqual(rules.phase, .clues)
        for seat in [PartySeat.table, 0, 7, 12] {
            let wall = try XCTUnwrap(rules.view(for: seat).wall)
            XCTAssertEqual(wall.count, 13)
            for clue in wall {
                XCTAssertEqual(clue.word, "word\(clue.seat)")
                XCTAssertEqual(clue.name, "P\(clue.seat)")
            }
        }
        let talk = rules.view(for: 0)
        XCTAssertEqual(talk.wall?.first?.name, talk.starter)
        XCTAssertEqual(talk.writing, false)
        XCTAssertGreaterThan(talk.clock, start.clock, "the talk gets its own clock")
        XCTAssertEqual(talk.timeLimit, PartyTimer.seconds(BlendRules.debateSeconds(players: 13)))
        XCTAssertTrue(talk.waitingFor.isEmpty)

        // The words stay up for the vote, and the view survives the trip between phones.
        blendAct(rules, .timeUp(step: talk.step, clock: talk.clock), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        let vote = rules.view(for: 5)
        XCTAssertEqual(vote.wall?.count, 13)
        XCTAssertNil(vote.writing)
        XCTAssertEqual(PartyCoder.decode(BlendRules.View.self, rules.viewData(for: 5)), vote)
    }

    func testASmallerRoomAndOnePhoneStillTakeTurns() throws {
        let twelve = try blendRoom(12)
        let onePhone = try blendRoom(16, onePhone: true)
        for rules in [twelve, onePhone] {
            let view = rules.view(for: 0)
            XCTAssertNil(view.writing)
            XCTAssertNil(view.wall)
            XCTAssertNotNil(view.speaker)
            blendAct(rules, .clue("early"), from: 0)
            XCTAssertTrue(rules.written.isEmpty, "words are said out loud here")
            XCTAssertFalse(rules.isWaiting(for: 0))
        }
    }

    func testTypedCluesAreOneWordAndNeverTheSecret() throws {
        XCTAssertEqual(BlendRules.tidy("  crunchy  red\n"), "crunchy")
        XCTAssertNil(BlendRules.tidy(" \n "))
        XCTAssertEqual(BlendRules.tidy(String(repeating: "a", count: 60))?.count, BlendRules.maxClue)
        XCTAssertTrue(BlendRules.givesAway("apples!", word: "Apple"))
        XCTAssertTrue(BlendRules.givesAway("ice cream", word: "Ice Cream"))
        XCTAssertFalse(BlendRules.givesAway("crunchy", word: "Apple"))
        XCTAssertFalse(BlendRules.givesAway("apple", word: nil))

        let rules = try blendRoom(14)
        let innocent = try XCTUnwrap((0..<14).first { !rules.fakers.contains($0) })
        blendAct(rules, .clue(rules.secret), from: innocent)
        XCTAssertNil(rules.written[innocent])
        XCTAssertTrue(rules.isWaiting(for: innocent))
        // Once sent, a word stays sent.
        blendAct(rules, .clue("crunchy red"), from: innocent)
        blendAct(rules, .clue("changed"), from: innocent)
        XCTAssertEqual(rules.written[innocent], "crunchy")
        // An Imposter who types the secret by luck is not told so.
        let faker = rules.fakers[0]
        blendAct(rules, .clue(rules.secret), from: faker)
        XCTAssertEqual(rules.written[faker], rules.secret)
    }

    func testTheWordsGoUpWhenTimeRunsOutOrSomeoneLeaves() throws {
        // The clock: whoever sent nothing has an empty card on the wall. Only the host calls time.
        let timed = try blendRoom(13)
        blendAct(timed, .clue("quick"), from: 4)
        let view = timed.view(for: 0)
        blendAct(timed, .timeUp(step: view.step, clock: view.clock), from: 3)
        XCTAssertTrue(timed.writing)
        blendAct(timed, .timeUp(step: view.step, clock: view.clock), from: 0)
        blendAct(timed, .timeUp(step: view.step, clock: view.clock), from: 0)
        XCTAssertFalse(timed.writing)
        XCTAssertEqual(timed.phase, .clues, "the same time-up does not also end the talk")
        let wall = try XCTUnwrap(timed.view(for: 0).wall)
        XCTAssertEqual(wall.count, 13)
        XCTAssertEqual(wall.compactMap(\.word), ["quick"])

        // The host does not have to wait, but can't skip the talk that way by tapping twice.
        let skipped = try blendRoom(13)
        blendAct(skipped, .clue("quick"), from: 4)
        blendAct(skipped, .skipWaiting(step: skipped.step), from: 0)
        blendAct(skipped, .skipWaiting(step: skipped.step), from: 0)
        XCTAssertFalse(skipped.writing)
        XCTAssertEqual(skipped.phase, .clues)

        // The last one everybody is waiting for drops out: the words go up without them.
        let left = try blendRoom(13)
        for seat in 0..<12 {
            blendAct(left, .clue("word\(seat)"), from: seat)
        }
        left.setAway(12, true)
        XCTAssertFalse(left.writing)
        XCTAssertEqual(left.view(for: 0).wall?.count, 12)
    }

    func testAnotherLapTypesAgainAndKeepsTheFirstWords() throws {
        let rules = try blendRoom(13)
        // Not while the room is still typing.
        blendAct(rules, .anotherLap, from: 0)
        XCTAssertEqual(rules.view(for: 0).lap, 1)
        for seat in 0..<13 {
            blendAct(rules, .clue("one\(seat)"), from: seat)
        }
        blendAct(rules, .anotherLap, from: 0)
        XCTAssertTrue(rules.writing)
        XCTAssertNil(rules.view(for: 0).wall)
        for seat in 0..<13 {
            blendAct(rules, .clue("two\(seat)"), from: seat)
        }
        let wall = try XCTUnwrap(rules.view(for: 0).wall)
        for clue in wall {
            XCTAssertEqual(clue.word, "two\(clue.seat)")
            XCTAssertEqual(clue.before, ["one\(clue.seat)"])
        }
    }

    func testTheNumberOfImpostersGrowsWithTheRoom() throws {
        for (players, count) in [(3, 1), (6, 1), (7, 2), (12, 2), (13, 3), (24, 3)] {
            XCTAssertEqual(BlendRules.imposterCount(players: players), count, "\(players) players")
            let rules = try blendRoom(players)
            XCTAssertEqual(rules.fakers.count, count, "\(players) players")
            // Each Imposter knows how many there are, and never who the others are.
            for faker in rules.fakers {
                let view = rules.view(for: faker)
                XCTAssertTrue(view.isFaker)
                XCTAssertNil(view.word)
                XCTAssertEqual(view.imposters, count)
                XCTAssertTrue(view.fakerSeats.isEmpty)
                XCTAssertNil(view.fakerName)
            }
        }
    }

    func testEitherSideCanWinABigRoomWithThreeImposters() throws {
        /// Plays a round up to the count, with everyone voting for `target`.
        func voted(for pick: (BlendRules) -> Int) throws -> BlendRules {
            let rules = try blendRoom(15)
            for seat in 0..<15 {
                blendAct(rules, .clue("word\(seat)"), from: seat)
            }
            blendAct(rules, .startVote, from: 0)
            let target = pick(rules)
            let other = (0..<15).first { $0 != target } ?? 0
            for seat in 0..<15 {
                blendAct(rules, .vote(seat == target ? other : target), from: seat)
            }
            return rules
        }

        // The room catches one, who misses the word: the room wins, and no Imposter scores.
        let room = try voted { $0.fakers[1] }
        XCTAssertEqual(room.phase, .guess)
        XCTAssertEqual(room.caughtSeat, room.fakers[1])
        XCTAssertEqual((0..<15).filter { room.isWaiting(for: $0) }, [room.fakers[1]], "only the caught one guesses")
        XCTAssertEqual(room.view(for: room.fakers[1]).wall?.count, 15, "the words are there to guess from")
        blendAct(room, .guess("not it"), from: room.fakers[1])
        XCTAssertEqual(room.view(for: 0).verdict, .room)
        for faker in room.fakers {
            XCTAssertEqual(room.scores[faker], 0)
        }
        XCTAssertEqual(room.scores.reduce(0, +), 12 * BlendRules.findPoints)

        // The caught one guesses the word: all three win.
        let stolen = try voted { $0.fakers[0] }
        blendAct(stolen, .guess(stolen.secret), from: stolen.fakers[0])
        XCTAssertEqual(stolen.view(for: 0).verdict, .imposters)
        XCTAssertEqual(stolen.scores[stolen.fakers[0]], BlendRules.stealPoints)
        XCTAssertEqual(stolen.scores[stolen.fakers[1]], BlendRules.escapePoints)
        XCTAssertEqual(stolen.scores[stolen.fakers[2]], BlendRules.escapePoints)

        // The room throws out someone who knew the word: all three win.
        let escaped = try voted { rules in (0..<15).first { !rules.fakers.contains($0) } ?? 0 }
        XCTAssertEqual(escaped.phase, .result)
        XCTAssertEqual(escaped.view(for: 0).verdict, .imposters)
        for faker in escaped.fakers {
            XCTAssertEqual(escaped.scores[faker], BlendRules.escapePoints)
        }

        // The next round starts with a clean wall.
        blendAct(escaped, .next, from: 0)
        XCTAssertEqual(escaped.phase, .reveal)
        XCTAssertTrue(escaped.written.isEmpty)
        XCTAssertNil(escaped.view(for: 0).wall)
    }

    func testThePretendPlayersTypeTheirClues() throws {
        let rules = try blendRoom(18)
        for _ in 0..<5 {
            for seat in 0..<18 where rules.writing {
                if let action = BlendRules.bot(rules.view(for: seat)) {
                    blendAct(rules, action, from: seat)
                }
            }
        }
        XCTAssertFalse(rules.writing)
        XCTAssertEqual(rules.view(for: 0).wall?.count, 18)
    }
}

/// The livelier room: votes for the next game, buzzed phones, the Hype meter and the end of the night.
final class LiveRoomTests: XCTestCase {
    private final class Wire: PartyLink {
        var onMessage: ((PartyMessage) -> Void)?
        var onClose: (() -> Void)?
        var sent: [PartyMessage] = []

        func send(_ message: PartyMessage) {
            sent.append(message)
        }

        func close() {}
    }

    private func openRoom(_ guests: [String]) -> (PartyRoom, [Wire]) {
        let room = PartyRoom(host: "Ann", device: "host", game: .mostly, network: false)
        let wires = guests.map { _ in Wire() }
        for (index, wire) in wires.enumerated() {
            room.addLink(wire)
            wire.onMessage?(.hello(name: guests[index], device: "phone-\(index)", version: PartyMessage.version))
        }
        return (room, wires)
    }

    private func evening(_ results: [NightResult]) -> NightStats {
        var night = NightStats()
        for result in results {
            night.record(result)
        }
        return night
    }

    func testGuestsVoteForTheNextGame() throws {
        let (room, wires) = openRoom(["Bo", "Cy", "Di"])
        wires[0].onMessage?(.vote("fishbowl"))
        wires[1].onMessage?(.vote("punch"))
        wires[2].onMessage?(.vote("fishbowl"))
        XCTAssertEqual(room.gameVotes, ["fishbowl": 2, "punch": 1])
        XCTAssertEqual(room.mostWanted, [.fishbowl, .punch])
        XCTAssertTrue(wires.allSatisfy { $0.sent.last == .votes(["fishbowl": 2, "punch": 1]) }, "every phone sees the count")
        // One vote a phone: a change of mind moves it, an empty one takes it back.
        wires[2].onMessage?(.vote("punch"))
        XCTAssertEqual(room.gameVotes, ["fishbowl": 1, "punch": 2])
        wires[1].onMessage?(.vote(""))
        XCTAssertEqual(room.gameVotes, ["fishbowl": 1, "punch": 1])
        // A phone that leaves takes its vote along, and the others keep theirs as seats move up.
        room.remove(seat: 1)
        XCTAssertEqual(room.gameVotes, ["punch": 1])
        // Somebody new hears the count, and a new game starts the vote over.
        let late = Wire()
        room.addLink(late)
        late.onMessage?(.hello(name: "Ed", device: "late", version: PartyMessage.version))
        XCTAssertTrue(late.sent.contains(.votes(["punch": 1])))
        room.start()
        XCTAssertTrue(room.isPlaying)
        XCTAssertTrue(room.gameVotes.isEmpty)
    }

    func testTheHostHandsTheRoomToAnotherPhone() {
        let (room, wires) = openRoom(["Bo", "Cy", "Di"])
        room.handOff(to: 2)
        XCTAssertEqual(room.handedTo, "Cy")
        guard case let .promote(game, _)? = wires[1].sent.last else { return XCTFail("Cy gets the room") }
        XCTAssertEqual(game, PartyGame.mostly.rawValue)
        XCTAssertEqual(wires[0].sent.last, .moving(host: "Cy"))
        XCTAssertEqual(wires[2].sent.last, .moving(host: "Cy"))
        // The new host opens the room, and the others go looking for it.
        let cy = PartyRoom(guest: "Cy", device: "cy", network: false)
        cy.hearForTests(.welcome(seat: 2, room: "Ann #1234"))
        let lines = [NightLine(name: "Ann", points: 7, won: 2, played: 3)]
        cy.hearForTests(.promote(game: "fishbowl", tonight: lines))
        XCTAssertEqual(cy.promoted, .fishbowl)
        XCTAssertEqual(cy.handedTonight, lines)
        let bo = PartyRoom(guest: "Bo", device: "bo", network: false)
        bo.hearForTests(.welcome(seat: 1, room: "Ann #1234"))
        bo.hearForTests(.moving(host: "Cy"))
        XCTAssertEqual(bo.following, "Cy")
        XCTAssertEqual(bo.stage, .finding)
        bo.findAgain()
        XCTAssertNil(bo.following, "giving up looks for any room again")
        // Tonight's points come along: two wins and one game finished is seven points.
        let night = NightStats(carrying: lines)
        XCTAssertEqual(night.standings, lines)
    }

    func testAGuestTakesAVoteBack() {
        let guest = PartyRoom(guest: "Bo", device: "bo", network: false)
        guest.hearForTests(.welcome(seat: 1, room: "Ann #1234"))
        guest.hearForTests(.lobby(game: "blend"))
        guest.vote(for: .punch)
        XCTAssertEqual(guest.myVote, .punch)
        guest.vote(for: .vibe)
        XCTAssertEqual(guest.myVote, .vibe)
        guest.vote(for: .vibe)
        XCTAssertNil(guest.myVote)
        guest.vote(for: .vibe)
        guest.hearForTests(.game(7))
        XCTAssertNil(guest.myVote, "a new game starts the vote over")
    }

    func testTheHostBuzzesASlowPhone() {
        let (room, wires) = openRoom(["Bo", "Cy"])
        XCTAssertTrue(room.nudge("Cy"))
        XCTAssertEqual(wires[1].sent.last, .nudge)
        XCTAssertFalse(wires[0].sent.contains(.nudge), "only the slow one buzzes")
        XCTAssertFalse(room.nudge("Cy"), "not again straight away")
        XCTAssertFalse(room.nudge("Ann"), "the host has no other phone to buzz")
        XCTAssertFalse(room.nudge("Nobody"))
        let guest = PartyRoom(guest: "Cy", device: "cy", network: false)
        guest.hearForTests(.nudge)
        guest.hearForTests(.nudge)
        XCTAssertEqual(guest.nudges, 2)
    }

    func testTheRoomFillsTheHypeMeterTogether() {
        let (room, wires) = openRoom(["Bo", "Cy", "Di"])
        XCTAssertEqual(room.hypeNeeded, 20)
        // One phone's message only counts for so much.
        wires[0].onMessage?(.cheer(500))
        XCTAssertEqual(room.hype, 40)
        XCTAssertEqual(room.hypeBursts, 0)
        wires[1].onMessage?(.cheer(8))
        wires[2].onMessage?(.cheer(8))
        XCTAssertEqual(room.hype, 100)
        XCTAssertEqual(room.hypeBursts, 1)
        XCTAssertTrue(wires.allSatisfy { $0.sent.contains(.hype(100)) }, "every phone goes off")
        // Right after, it rests.
        wires[0].onMessage?(.cheer(8))
        XCTAssertEqual(room.hypeBursts, 1)
        wires[0].onMessage?(.cheer(-5))
        XCTAssertEqual(room.hypeBursts, 1)
        // A guest's phone does the same when it hears.
        let guest = PartyRoom(guest: "Bo", device: "bo", network: false)
        guest.hearForTests(.hype(55))
        XCTAssertEqual(guest.hype, 55)
        guest.hearForTests(.hype(100))
        XCTAssertEqual(guest.hypeBursts, 1)
    }

    func testEverySoundInTheTrayIsInTheApp() {
        for kind in PartyReaction.sounds {
            let found = Bundle.main.url(forResource: kind, withExtension: "wav", subdirectory: "Content/sounds")
            XCTAssertNotNil(found, kind)
            XCTAssertNotEqual(L("react." + kind), "react." + kind)
            XCTAssertTrue(PartyReaction.known(kind))
            XCTAssertGreaterThan(PartyReaction.gap(for: kind), PartyReaction.gap(for: "haha"))
        }
    }

    func testTonightsPoints() {
        let night = evening([
            NightResult(game: "party.mostly", players: ["Ann", "Bo", "Cy"], winners: ["Bo"], losers: ["Cy"]),
            NightResult(game: "party.vibe", players: ["Ann", "Bo", "Cy"], winners: ["Ann"], losers: ["Cy"]),
            NightResult(game: "party.punch", players: ["Ann", "Bo", "Cy"], winners: ["Ann"], losers: ["Bo"])
        ])
        // A win is 3, the middle is 1, last is nothing.
        XCTAssertEqual(night.standings.map(\.name), ["Ann", "Bo", "Cy"])
        XCTAssertEqual(night.standings.map(\.points), [7, 4, 1])
        XCTAssertEqual(night.standings.map(\.won), [2, 1, 0])
        XCTAssertTrue(NightStats().standings.isEmpty)
    }

    func testTheEndOfTheNightAddsUp() throws {
        XCTAssertNil(NightFinale.make(NightStats()))
        let night = evening([
            NightResult(game: "party.mostly", players: ["Ann", "Bo", "Cy", "Di"], winners: ["Ann"], losers: ["Di"]),
            NightResult(game: "party.vibe", players: ["Ann", "Bo", "Cy", "Di"], winners: ["Bo"], losers: ["Di"])
        ])
        // The awards are drawn at random, so look at plenty of endings.
        for _ in 0..<60 {
            let finale = try XCTUnwrap(NightFinale.make(night))
            XCTAssertEqual(finale.games, 2)
            XCTAssertTrue((2...NightFinale.most).contains(finale.bonuses.count))
            XCTAssertEqual(Set(finale.bonuses.map(\.name)).count, finale.bonuses.count, "a different person each time")
            XCTAssertFalse(finale.bonuses.contains { $0.kind == "mvp" })
            XCTAssertTrue(finale.bonuses.allSatisfy { !$0.title.isEmpty && !$0.line.isEmpty })
            XCTAssertEqual(Set(finale.places.map(\.name)), ["Ann", "Bo", "Cy", "Di"])
            for place in finale.places {
                let won = finale.bonuses.filter { $0.name == place.name }.count
                XCTAssertEqual(place.bonus, won * NightFinale.bonusPoints)
                XCTAssertEqual(place.points, night.standings.first { $0.name == place.name }?.points)
                XCTAssertEqual(place.place, 1 + finale.places.filter { $0.total > place.total }.count)
            }
            XCTAssertEqual(finale.places.map(\.total), finale.places.map(\.total).sorted(by: >))
            XCTAssertFalse(finale.winners.isEmpty)
        }
    }

    func testTheBonusesCanFlipTheNight() {
        func finale(_ places: [NightFinale.Place]) -> NightFinale {
            NightFinale(bonuses: [], places: places, games: 3, date: Date())
        }
        let flipped = finale([
            .init(place: 1, name: "Bo", points: 5, bonus: 3),
            .init(place: 2, name: "Ann", points: 7, bonus: 0)
        ])
        XCTAssertTrue(flipped.flipped)
        XCTAssertEqual(flipped.winners, ["Bo"])
        let caught = finale([
            .init(place: 1, name: "Ann", points: 6, bonus: 0),
            .init(place: 1, name: "Bo", points: 3, bonus: 3)
        ])
        XCTAssertFalse(caught.flipped, "the leader is still on top, just not alone")
        XCTAssertEqual(caught.winners, ["Ann", "Bo"])
    }

    func testEveryPhonePlaysTheSameEnding() throws {
        let (room, wires) = openRoom(["Bo", "Cy"])
        let night = evening([NightResult(game: "party.mostly", players: ["Ann", "Bo", "Cy"], winners: ["Ann"], losers: ["Cy"])])
        room.share(tonight: night.standings)
        XCTAssertTrue(wires.allSatisfy { $0.sent.last == .tonight(night.standings) })
        let finale = try XCTUnwrap(NightFinale.make(night))
        room.endNight(finale)
        XCTAssertEqual(room.finale, finale)
        XCTAssertTrue(wires.allSatisfy { $0.sent.last == .finale(finale) })
        // A phone that comes in halfway goes straight to the podium.
        let late = Wire()
        room.addLink(late)
        late.onMessage?(.hello(name: "Di", device: "late", version: PartyMessage.version))
        XCTAssertTrue(late.sent.contains(.tonight(night.standings)))
        guard case let .finale(shown)? = late.sent.last else {
            return XCTFail("the late phone sees the ending too")
        }
        XCTAssertTrue(shown.ready)
        XCTAssertEqual(shown.places, finale.places)
        // The big screen shows it as well.
        XCTAssertEqual(RoomScreen(room: room).finale, finale)
        // The host brings everyone back, and the points stay.
        room.closeFinale()
        XCTAssertNil(room.finale)
        XCTAssertTrue(wires.allSatisfy { $0.sent.last == .lobby(game: "mostly") })
        XCTAssertEqual(room.tonight, night.standings)
        // A guest can leave it early without waiting for the host.
        let guest = PartyRoom(guest: "Bo", device: "bo", network: false)
        guest.hearForTests(.lobby(game: "mostly"))
        guest.hearForTests(.finale(finale))
        XCTAssertEqual(guest.finale, finale)
        guest.closeFinale()
        XCTAssertNil(guest.finale)
        guest.hearForTests(.finale(finale))
        guest.hearForTests(.lobby(game: "mostly"))
        XCTAssertNil(guest.finale)
    }

    func testTheNewMessagesSurviveTheTrip() throws {
        let line = NightLine(name: "Ann", points: 7, won: 2, played: 3)
        let night = evening([NightResult(game: "party.mostly", players: ["Ann", "Bo"], winners: ["Ann"], losers: ["Bo"])])
        let finale = try XCTUnwrap(NightFinale.make(night))
        let messages: [PartyMessage] = [
            .vote("punch"), .votes(["punch": 2]), .nudge, .cheer(4), .hype(60), .tonight([line]), .finale(finale)
        ]
        for message in messages {
            XCTAssertEqual(try JSONDecoder().decode(PartyMessage.self, from: JSONEncoder().encode(message)), message)
        }
    }

    func testTheRoomOffersTheRightGamesFirst() {
        XCTAssertTrue(PartyGame.sync.shines(2))
        XCTAssertFalse(PartyGame.sync.shines(12))
        XCTAssertTrue(PartyGame.fishbowl.shines(18))
        XCTAssertTrue(PartyGame.mostly.shines(18))
        XCTAssertFalse(PartyGame.cheat.shines(18))
        for people in 2...PartyGame.roomSize {
            XCTAssertTrue(PartyGame.allCases.contains { $0.shines(people) && $0.minPlayers <= people }, "\(people) people")
        }
    }
}

/// GreatMinds: one of the new games for big rooms.
final class GreatMindsGameTests: XCTestCase {
    // MARK: Great Minds

    private func greatMindsFile() -> GreatMindsFile {
        let prompts = (0..<30).map { GreatMindsFile.Prompt(prompt: "Name thing \($0)", likely: ["apple", "pear", "plum"]) }
        return GreatMindsFile(prompts: prompts, wild: nil)
    }

    private func greatMindsAct(_ rules: GreatMindsRules, _ action: GreatMindsRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private func greatMindsView(_ rules: GreatMindsRules, _ seat: Int) throws -> GreatMindsRules.View {
        try XCTUnwrap(PartyCoder.decode(GreatMindsRules.View.self, rules.viewData(for: seat)))
    }

    /// Plays one round: each seat writes the answer given for it.
    private func greatMindsRound(_ rules: GreatMindsRules, _ answers: [String]) {
        for (seat, answer) in answers.enumerated() {
            greatMindsAct(rules, .answer(answer), from: seat)
        }
    }

    func testGreatMindsMatchesTheSameAnswerWrittenTwoWays() throws {
        let key = GreatMindsRules.key
        XCTAssertEqual(key("Pepperoni"), key("pepperonis"))
        XCTAssertEqual(key("  The Moon! "), key("moon"))
        XCTAssertEqual(key("Hot dogs"), key("hotdog"))
        XCTAssertEqual(key("Cookies"), key("cookie"))
        XCTAssertEqual(key("Tomatoes"), key("tomato"))
        XCTAssertEqual(key("cherries"), key("Cherry"))
        XCTAssertEqual(key("boxes"), key("box"))
        XCTAssertEqual(key("Jalapeño"), key("jalapeno"))
        XCTAssertEqual(key("an apple"), key("Apple"))
        XCTAssertEqual(key("glass"), "glass", "a word ending in ss is not a plural")
        XCTAssertEqual(key("bus"), "bus")
        XCTAssertEqual(key("The"), "the", "a lone article is still an answer")
        XCTAssertNotEqual(key("cat"), key("hat"))
        XCTAssertTrue(key("!!! ...").isEmpty)
        XCTAssertEqual(GreatMindsRules.rounds(players: 3), 8)
        XCTAssertEqual(GreatMindsRules.rounds(players: 8), 8)
        XCTAssertEqual(GreatMindsRules.rounds(players: 9), 6)
        XCTAssertEqual(GreatMindsRules.rounds(players: 15), 6)
        XCTAssertEqual(GreatMindsRules.rounds(players: 16), 5)
        XCTAssertEqual(GreatMindsRules.rounds(players: 24), 5)
    }

    func testGreatMindsScoresTheCrowdAndTheOnlyLoneWolf() throws {
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy", "Di"], file: greatMindsFile(), settings: PartySettings()))
        XCTAssertEqual(rules.rounds, 8)
        XCTAssertEqual(rules.phase, .answer)
        // Two pairs: one point each.
        greatMindsRound(rules, ["Hat", "hats", "bat", "The Bat"])
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [1, 1, 1, 1])
        XCTAssertNil(rules.wolf)
        let first = try greatMindsView(rules, 0)
        XCTAssertEqual(first.crowds.count, 2)
        XCTAssertEqual(first.crowds.first?.names, ["Ann", "Bo"])
        XCTAssertEqual(first.crowds.first?.text, "Hat")
        XCTAssertEqual(first.gain, 1)
        greatMindsAct(rules, .next, from: 0)
        XCTAssertEqual(rules.round, 2)
        // Three on "mat", Di on her own: the only lone wolf loses a point.
        greatMindsRound(rules, ["mat", "Mat!", "MATS", "rat"])
        XCTAssertEqual(rules.scores, [3, 3, 3, 0])
        XCTAssertEqual(rules.wolf, 3)
        let di = try greatMindsView(rules, 3)
        XCTAssertEqual(di.wolf, "Di")
        XCTAssertEqual(di.wolfSeat, 3)
        XCTAssertTrue(di.wolfLost)
        XCTAssertEqual(di.gain, -1)
        XCTAssertEqual(di.crowds.map(\.size), [3, 1])
        XCTAssertEqual(try greatMindsView(rules, 1).gain, 2)
        greatMindsAct(rules, .next, from: 0)
        // The lone wolf with nothing to lose keeps her zero.
        greatMindsRound(rules, ["sun", "sun", "sun", "moon"])
        XCTAssertEqual(rules.scores, [5, 5, 5, 0])
        XCTAssertEqual(rules.wolf, 3)
        XCTAssertFalse(try greatMindsView(rules, 0).wolfLost)
        greatMindsAct(rules, .next, from: 0)
        // Two people on their own: nobody is singled out.
        greatMindsRound(rules, ["x", "x", "y", "z"])
        XCTAssertNil(rules.wolf)
        XCTAssertEqual(rules.scores, [6, 6, 5, 0])
        // Only the host moves the game on.
        greatMindsAct(rules, .next, from: 2)
        XCTAssertEqual(rules.phase, .reveal)
    }

    func testGreatMindsHostMergesTwoAnswersAndTheRoundIsScoredAgain() throws {
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy", "Di"], file: greatMindsFile(), settings: PartySettings()))
        greatMindsRound(rules, ["donut", "doughnut", "Donuts", "bagel"])
        XCTAssertEqual(rules.scores, [1, 0, 1, 0])
        XCTAssertNil(rules.wolf, "two answers stand alone")
        let donut = GreatMindsRules.key("donut")
        let doughnut = GreatMindsRules.key("doughnut")
        let step = try greatMindsView(rules, 0).step
        // A guest can't merge, and neither can an old step or an answer nobody wrote.
        greatMindsAct(rules, .merge(from: doughnut, into: donut, step: step), from: 2)
        greatMindsAct(rules, .merge(from: doughnut, into: donut, step: step - 1), from: 0)
        greatMindsAct(rules, .merge(from: "nothing", into: donut, step: step), from: 0)
        XCTAssertEqual(rules.scores, [1, 0, 1, 0])
        greatMindsAct(rules, .merge(from: doughnut, into: donut, step: step), from: 0)
        XCTAssertEqual(rules.scores, [2, 2, 2, 0])
        XCTAssertEqual(rules.wolf, 3, "the bagel is now the only lone wolf, with nothing to lose")
        let view = try greatMindsView(rules, 1)
        XCTAssertEqual(view.merges, 1)
        XCTAssertEqual(view.crowds.first?.names, ["Ann", "Bo", "Cy"])
        XCTAssertEqual(view.crowds.first?.text, "Donut", "the answer merged in does not change the wording")
        XCTAssertEqual(view.gain, 2)
        // Merged into a merged answer: everything follows.
        let bagel = GreatMindsRules.key("bagel")
        greatMindsAct(rules, .merge(from: donut, into: bagel, step: step), from: 0)
        XCTAssertEqual(rules.scores, [3, 3, 3, 3])
        XCTAssertEqual(try greatMindsView(rules, 0).crowds.count, 1)
        // Undo puts the round back the way it was counted.
        greatMindsAct(rules, .unmerge(step: step), from: 0)
        XCTAssertEqual(rules.scores, [1, 0, 1, 0])
        XCTAssertEqual(try greatMindsView(rules, 0).merges, 0)
        // A merge never takes points from an earlier round.
        greatMindsAct(rules, .next, from: 0)
        greatMindsRound(rules, ["kat", "cat", "dog", "dog"])
        let next = try greatMindsView(rules, 0).step
        greatMindsAct(rules, .merge(from: GreatMindsRules.key("kat"), into: GreatMindsRules.key("cat"), step: next), from: 0)
        XCTAssertEqual(rules.scores, [2, 1, 2, 1])
    }

    func testGreatMindsKeepsAnswersSecretUntilTheReveal() throws {
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy"], file: greatMindsFile(), settings: PartySettings()))
        greatMindsAct(rules, .answer("Quokkaplanet"), from: 0)
        XCTAssertEqual(try greatMindsView(rules, 0).myAnswer, "Quokkaplanet")
        XCTAssertTrue(try greatMindsView(rules, 0).answered)
        for seat in [1, 2, PartySeat.table] {
            let text = String(decoding: rules.viewData(for: seat), as: UTF8.self)
            XCTAssertFalse(text.lowercased().contains("quokka"), "seat \(seat) can see another answer")
            let view = try greatMindsView(rules, seat)
            XCTAssertNil(view.myAnswer)
            XCTAssertTrue(view.crowds.isEmpty)
        }
        XCTAssertEqual(try greatMindsView(rules, 1).waitingFor, ["Bo", "Cy"])
        // A second answer from the same seat changes nothing.
        greatMindsAct(rules, .answer("Something else"), from: 0)
        XCTAssertEqual(rules.answers[0], "Quokkaplanet")
        // Empty or punctuation only answers are turned away.
        greatMindsAct(rules, .answer("   "), from: 1)
        greatMindsAct(rules, .answer("?!"), from: 1)
        XCTAssertNil(rules.answers[1])
        greatMindsAct(rules, .answer("Quokka planet"), from: 1)
        greatMindsAct(rules, .answer("koala"), from: 2)
        XCTAssertEqual(rules.phase, .reveal)
        let table = try greatMindsView(rules, PartySeat.table)
        XCTAssertEqual(table.crowds.map(\.size), [2, 1])
        XCTAssertNil(table.myAnswer)
        XCTAssertEqual(table.gain, 0)
    }

    func testGreatMindsThreePlayerGameByBots() throws {
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy"], file: greatMindsFile(), settings: PartySettings()))
        XCTAssertEqual(rules.rounds, 8)
        var asked: [String] = []
        for _ in 0..<40 where rules.phase != .over {
            XCTAssertEqual(rules.phase, .answer)
            asked.append(try greatMindsView(rules, 0).prompt)
            for seat in 0..<3 {
                if let action = GreatMindsRules.bot(try greatMindsView(rules, seat)) {
                    greatMindsAct(rules, action, from: seat)
                }
            }
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(try greatMindsView(rules, 0).crowds.map(\.size).reduce(0, +), 3)
            XCTAssertNil(GreatMindsRules.bot(try greatMindsView(rules, 0)))
            greatMindsAct(rules, .next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(Set(asked).count, rules.rounds, "no prompt comes up twice in a game")
        XCTAssertTrue(rules.scores.allSatisfy { $0 >= 0 })
        let end = try greatMindsView(rules, 1)
        XCTAssertEqual(end.scores.count, 3)
        XCTAssertFalse(rules.canFinish)
        // Play again starts over with new prompts.
        greatMindsAct(rules, .again, from: 1)
        XCTAssertEqual(rules.phase, .over, "only the host starts another game")
        greatMindsAct(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .answer)
        XCTAssertEqual(rules.round, 1)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        XCTAssertFalse(asked.contains(try greatMindsView(rules, 0).prompt))
    }

    func testGreatMindsTwentyPlayerGameByBots() throws {
        let names = (0..<20).map { "P\($0)" }
        let rules = try XCTUnwrap(GreatMindsRules(players: names, file: greatMindsFile(), settings: PartySettings()))
        XCTAssertEqual(rules.rounds, 5)
        for _ in 0..<40 where rules.phase != .over {
            for seat in 0..<20 {
                if let action = GreatMindsRules.bot(try greatMindsView(rules, seat)) {
                    greatMindsAct(rules, action, from: seat)
                }
            }
            XCTAssertEqual(rules.phase, .reveal)
            let view = try greatMindsView(rules, 5)
            XCTAssertEqual(view.crowds.map(\.size).reduce(0, +), 20)
            XCTAssertLessThanOrEqual(view.crowds.count, 3, "the bots only know three answers")
            greatMindsAct(rules, .next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
        let end = try greatMindsView(rules, 0)
        XCTAssertEqual(end.scores.count, 20)
        XCTAssertGreaterThan(end.scores.first?.score ?? 0, 0)
        // Three answers between twenty players always puts somebody together more than once.
        XCTAssertNotNil(end.meld)
        XCTAssertGreaterThanOrEqual(end.meld?.times ?? 0, 2)
    }

    func testGreatMindsOnOnePhone() throws {
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy"], file: greatMindsFile(), settings: PartySettings(onePhone: true)))
        XCTAssertEqual(try greatMindsView(rules, PartySeat.table).timeLimit, 0, "no clock when the phone is passed around")
        XCTAssertEqual(rules.stepTitle(for: 0), L("greatminds.step"))
        XCTAssertTrue(rules.isWaiting(for: 0))
        XCTAssertFalse(rules.isWaiting(for: PartySeat.table))
        greatMindsAct(rules, .answer("pear"), from: 0)
        XCTAssertFalse(rules.isWaiting(for: 0))
        XCTAssertTrue(rules.isWaiting(for: 1))
        // A clock can't run out on one phone.
        greatMindsAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .answer)
        greatMindsAct(rules, .answer("pear"), from: 1)
        greatMindsAct(rules, .answer("plum"), from: 2)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.stepTitle(for: 0), "")
        XCTAssertFalse((0..<3).contains { rules.isWaiting(for: $0) })
        // The shared screen runs the game: it merges and moves on.
        let step = rules.step
        greatMindsAct(rules, .merge(from: GreatMindsRules.key("plum"), into: GreatMindsRules.key("pear"), step: step), from: PartySeat.table)
        XCTAssertEqual(rules.scores, [2, 2, 2])
        greatMindsAct(rules, .next, from: PartySeat.table)
        XCTAssertEqual(rules.round, 2)
        XCTAssertEqual(rules.phase, .answer)
    }

    func testGreatMindsDroppedPlayerDoesNotHoldUpTheRoom() throws {
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy", "Di"], file: greatMindsFile(), settings: PartySettings()))
        greatMindsAct(rules, .answer("pear"), from: 0)
        greatMindsAct(rules, .answer("pear"), from: 1)
        greatMindsAct(rules, .answer("plum"), from: 2)
        XCTAssertEqual(rules.phase, .answer)
        XCTAssertEqual(try greatMindsView(rules, 0).waitingFor, ["Di"])
        rules.setAway(3, true)
        XCTAssertEqual(rules.phase, .reveal, "everyone still here has answered")
        XCTAssertEqual(rules.scores, [1, 1, 0, 0])
        greatMindsAct(rules, .next, from: 0)
        XCTAssertFalse(rules.isWaiting(for: 3))
        // Back again, Di is waited on from the next answer.
        rules.setAway(3, false)
        XCTAssertTrue(rules.isWaiting(for: 3))
        // A latecomer is dealt in.
        XCTAssertTrue(rules.admit("Eve"))
        XCTAssertTrue(rules.isWaiting(for: 4))
        greatMindsRound(rules, ["fig", "fig", "fig", "fig", "fig"])
        XCTAssertEqual(rules.scores, [5, 5, 4, 4, 4])
        // The host ends it early.
        greatMindsAct(rules, .next, from: 0)
        greatMindsAct(rules, .answer("fig"), from: 0)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [5, 5, 4, 4, 4], "an open round is dropped")
        XCTAssertFalse(rules.admit("Late"))
    }

    func testGreatMindsClockAndDontWait() throws {
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy", "Di"], file: greatMindsFile(), settings: PartySettings()))
        XCTAssertEqual(try greatMindsView(rules, 0).timeLimit, PartyTimer.seconds(GreatMindsRules.answerSeconds))
        XCTAssertFalse(rules.canSkip)
        // Time runs out with nothing to compare: a little more time, on a new clock.
        let first = rules.clock
        greatMindsAct(rules, .timeUp(step: rules.step, clock: first), from: 0)
        XCTAssertEqual(rules.phase, .answer)
        XCTAssertEqual(rules.clock, first + 1)
        XCTAssertEqual(try greatMindsView(rules, 0).timeLimit, GreatMindsRules.extraSeconds)
        // An old clock, or a guest calling time, is ignored.
        greatMindsAct(rules, .timeUp(step: rules.step, clock: first), from: 0)
        greatMindsAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: 1)
        XCTAssertEqual(rules.phase, .answer)
        // The extra time is up too: whatever is in is the round, even nothing.
        greatMindsAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertTrue(try greatMindsView(rules, 0).crowds.isEmpty)
        XCTAssertEqual(rules.scores, [0, 0, 0, 0])
        // The host's "Don't wait" needs two answers, and belongs to one step only.
        greatMindsAct(rules, .next, from: 0)
        greatMindsAct(rules, .answer("pear"), from: 1)
        greatMindsAct(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .answer)
        greatMindsAct(rules, .answer("Pears"), from: 2)
        XCTAssertTrue(try greatMindsView(rules, 0).canSkip)
        greatMindsAct(rules, .skipWaiting(step: rules.step - 10), from: 0)
        XCTAssertEqual(rules.phase, .answer)
        greatMindsAct(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, 1, 1, 0])
        XCTAssertEqual(try greatMindsView(rules, 0).waitingFor, [])
    }

    func testGreatMindsNeedsEnoughPlayersAndPrompts() throws {
        XCTAssertNil(GreatMindsRules(players: ["Ann", "Bo"], file: greatMindsFile(), settings: PartySettings()))
        XCTAssertNil(GreatMindsRules(players: ["Ann", "Bo", "Cy"], file: nil, settings: PartySettings()))
        let thin = GreatMindsFile(prompts: [GreatMindsFile.Prompt(prompt: "Only one", likely: ["a"])], wild: nil)
        XCTAssertNil(GreatMindsRules(players: ["Ann", "Bo", "Cy"], file: thin, settings: PartySettings()))
        // A prompt with no likely answers still lets the pretend players answer.
        let bare = GreatMindsFile(prompts: (0..<10).map { GreatMindsFile.Prompt(prompt: "Bare \($0)", likely: nil) }, wild: nil)
        let rules = try XCTUnwrap(GreatMindsRules(players: ["Ann", "Bo", "Cy"], file: bare, settings: PartySettings()))
        XCTAssertNotNil(GreatMindsRules.bot(try greatMindsView(rules, 1)))
        XCTAssertNil(GreatMindsRules.bot(try greatMindsView(rules, PartySeat.table)))
    }

    func testGreatMindsContentShips() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("greatminds", as: GreatMindsFile.self))
        XCTAssertGreaterThanOrEqual(file.prompts.count, 150)
        XCTAssertGreaterThanOrEqual(file.wild?.count ?? 0, 35)
        var seen = Set<String>()
        for prompt in file.prompts + (file.wild ?? []) {
            XCTAssertTrue(seen.insert(prompt.prompt).inserted, "twice: " + prompt.prompt)
            XCTAssertLessThanOrEqual(prompt.prompt.count, 64, prompt.prompt)
            let likely = prompt.likely ?? []
            XCTAssertTrue((3...5).contains(likely.count), prompt.prompt)
            for answer in likely {
                XCTAssertFalse(GreatMindsRules.key(answer).isEmpty, prompt.prompt)
                XCTAssertLessThanOrEqual(answer.count, GreatMindsRules.maxAnswer, answer)
            }
            XCTAssertEqual(Set(likely.map { GreatMindsRules.key($0) }).count, likely.count, "two likely answers match: " + prompt.prompt)
        }
        let rules = GreatMindsRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings(wild: 0.5))
        XCTAssertNotNil(rules)
        for key in ["party.greatminds.title", "party.greatminds.how1", "greatminds.step", "greatminds.host.crowd.3"] {
            XCTAssertNotEqual(L(key), key, key)
        }
    }
}

/// LineUp: one of the new games for big rooms.
final class LineUpGameTests: XCTestCase {
    // MARK: Line Up

    private func lineUpFile(_ count: Int = 10) -> LineUpFile {
        LineUpFile(scales: (0..<count).map { LineUpScale(low: "Low \($0)", high: "High \($0)", prompt: "Name thing \($0)") })
    }

    private func lineUpAct(_ rules: LineUpRules, _ action: LineUpRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private func lineUpView(_ rules: LineUpRules, _ seat: Int) -> LineUpRules.View? {
        PartyCoder.decode(LineUpRules.View.self, rules.viewData(for: seat))
    }

    /// Everyone claims the spot they really belong in, except the seats in `moved`, which claim the spot given.
    private func lineUpClaimTrueSpots(_ rules: LineUpRules, except moved: [Int: Int] = [:]) {
        for (index, seat) in rules.trueOrder.enumerated() {
            let spot = moved[seat] ?? (index + 1)
            lineUpAct(rules, .claim(spot: spot, round: rules.round), from: seat)
        }
    }

    func testLineUpScoringAndThePerfectLine() throws {
        PartyTimer.pace = 1
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings()))
        XCTAssertEqual(rules.rounds, 5)
        XCTAssertEqual(LineUpRules.rounds(players: 16), 4)
        XCTAssertEqual(rules.phase, .line)
        XCTAssertEqual(rules.lineup, [0, 1, 2, 3])
        // Four different numbers from 1 to 100.
        let numbers = (0..<4).compactMap { rules.numbers[$0] }
        XCTAssertEqual(Set(numbers).count, 4)
        XCTAssertTrue(numbers.allSatisfy { (1...100).contains($0) })
        XCTAssertEqual(rules.trueOrder.map { rules.numbers[$0] ?? 0 }, numbers.sorted())
        XCTAssertTrue(rules.isWaiting(for: 2))
        XCTAssertFalse(rules.canLock, "nothing to lock before anyone picks a spot")
        // A spot outside the line, or a tap from an old round, is ignored.
        lineUpAct(rules, .claim(spot: 5, round: rules.round), from: 1)
        lineUpAct(rules, .claim(spot: 0, round: rules.round), from: 1)
        lineUpAct(rules, .claim(spot: 1, round: rules.round + 1), from: 1)
        XCTAssertNil(rules.claims[1])
        // Two people can claim the same spot, and both show. A pick can change until the lock.
        lineUpAct(rules, .claim(spot: 2, round: rules.round), from: 0)
        lineUpAct(rules, .claim(spot: 2, round: rules.round), from: 1)
        let slots = try XCTUnwrap(lineUpView(rules, 3)).slots
        XCTAssertEqual(slots.count, 4)
        XCTAssertEqual(slots[1].names, ["Ann", "Bo"])
        XCTAssertFalse(rules.isWaiting(for: 0))
        lineUpAct(rules, .claim(spot: 3, round: rules.round), from: 1)
        XCTAssertEqual(rules.claims[1], 3)
        // Everyone in the right spot: a perfect line.
        lineUpClaimTrueSpots(rules)
        XCTAssertEqual(rules.phase, .line, "the line waits for the host to lock it")
        XCTAssertTrue(rules.canLock)
        lineUpAct(rules, .lock(step: rules.step), from: 2)
        XCTAssertEqual(rules.phase, .line, "only the host locks the line")
        lineUpAct(rules, .lock(step: rules.step - 1), from: 0)
        XCTAssertEqual(rules.phase, .line, "a lock for another step is ignored")
        lineUpAct(rules, .lock(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, Array(repeating: LineUpRules.exact, count: 4))
        let ann = try XCTUnwrap(lineUpView(rules, 0))
        XCTAssertTrue(ann.perfect)
        XCTAssertEqual(ann.right, 4)
        XCTAssertEqual(ann.gain, LineUpRules.exact)
        XCTAssertEqual(ann.perfects, 1)
        XCTAssertEqual(ann.places.map(\.number), numbers.sorted(), "the real line flips in lowest first")
        XCTAssertEqual(ann.places.map(\.spot), [1, 2, 3, 4])
        XCTAssertTrue(ann.places.allSatisfy(\.right))
        // Next round: the two lowest swap places. One off each, the other two spot on.
        lineUpAct(rules, .next, from: 1)
        XCTAssertEqual(rules.phase, .reveal, "only the host moves on")
        lineUpAct(rules, .next, from: 0)
        XCTAssertEqual(rules.round, 2)
        XCTAssertTrue(rules.claims.isEmpty)
        let order = rules.trueOrder
        lineUpClaimTrueSpots(rules, except: [order[0]: 2, order[1]: 1, order[3]: 1])
        lineUpAct(rules, .lock(step: rules.step), from: 0)
        let view = try XCTUnwrap(lineUpView(rules, 0))
        XCTAssertFalse(view.perfect)
        XCTAssertEqual(view.right, 1, "only the third spot was called right")
        XCTAssertEqual(rules.scores[order[0]], LineUpRules.exact + LineUpRules.close)
        XCTAssertEqual(rules.scores[order[1]], LineUpRules.exact + LineUpRules.close)
        XCTAssertEqual(rules.scores[order[2]], LineUpRules.exact * 2)
        XCTAssertEqual(rules.scores[order[3]], LineUpRules.exact, "three off scores nothing")
        XCTAssertEqual(view.teamRight, 5)
        XCTAssertEqual(view.teamSpots, 8)
        XCTAssertEqual(view.perfects, 1)
        XCTAssertEqual(try XCTUnwrap(lineUpView(rules, order[3])).gain, 0)
    }

    func testLineUpTheClockLocksTheLine() throws {
        PartyTimer.pace = 1
        let rules = try XCTUnwrap(LineUpRules(players: ["Ann", "Bo", "Cy"], file: lineUpFile(), settings: PartySettings()))
        XCTAssertEqual(rules.timeLimit, LineUpRules.lineSeconds)
        // Time runs out with no spots picked: a little more time, on a new clock.
        let first = rules.clock
        lineUpAct(rules, .timeUp(step: rules.step, clock: first), from: 0)
        XCTAssertEqual(rules.phase, .line)
        XCTAssertEqual(rules.clock, first + 1)
        XCTAssertEqual(try XCTUnwrap(lineUpView(rules, 1)).timeLimit, LineUpRules.extraSeconds)
        lineUpAct(rules, .claim(spot: 1, round: rules.round), from: 1)
        // An old clock, or a guest calling time, changes nothing.
        lineUpAct(rules, .timeUp(step: rules.step, clock: first), from: 0)
        lineUpAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: 2)
        XCTAssertEqual(rules.phase, .line)
        lineUpAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(try XCTUnwrap(lineUpView(rules, 0)).places.count, 3)
        XCTAssertNil(try XCTUnwrap(lineUpView(rules, 0)).mySpot)
        // No timer: the host locks by hand.
        PartyTimer.pace = 0
        let calm = try XCTUnwrap(LineUpRules(players: ["Ann", "Bo", "Cy"], file: lineUpFile(), settings: PartySettings()))
        XCTAssertEqual(calm.timeLimit, 0)
        PartyTimer.pace = 1
    }

    private func lineUpPlayOut(_ rules: LineUpRules, seats: Int) {
        for _ in 0..<200 where rules.phase != .over {
            for seat in 0..<seats {
                if let view = lineUpView(rules, seat), let action = LineUpRules.bot(view) {
                    lineUpAct(rules, action, from: seat)
                }
            }
            switch rules.phase {
            case .line:
                lineUpAct(rules, .lock(step: rules.step), from: 0)
            case .reveal:
                XCTAssertNil(lineUpView(rules, 0).flatMap { LineUpRules.bot($0) })
                lineUpAct(rules, .next, from: 0)
            case .peek, .over:
                break
            }
        }
    }

    func testLineUpBotsFinishAThreePlayerGame() throws {
        let rules = try XCTUnwrap(LineUpRules(players: ["Ann", "Bo", "Cy"], file: lineUpFile(), settings: PartySettings()))
        lineUpPlayOut(rules, seats: 3)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.round, 5)
        let end = try XCTUnwrap(lineUpView(rules, 0))
        XCTAssertEqual(end.scores.count, 3)
        XCTAssertEqual(end.teamSpots, 15)
        XCTAssertLessThanOrEqual(end.scores.map(\.score).reduce(0, +), 3 * 5 * LineUpRules.exact)
        XCTAssertNil(end.myNumber, "no numbers on the final scores")
        XCTAssertFalse(rules.canFinish)
        // Play again starts over with fresh scores.
        lineUpAct(rules, .again, from: 1)
        XCTAssertEqual(rules.phase, .over, "only the host starts another game")
        lineUpAct(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .line)
        XCTAssertEqual(rules.round, 1)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        XCTAssertEqual(rules.teamSpots, 0)
        // The host ends it early: the open line is dropped.
        lineUpAct(rules, .claim(spot: 1, round: rules.round), from: 0)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [0, 0, 0])
    }

    func testLineUpBotsFinishATwentyPlayerGame() throws {
        let names = (0..<20).map { "P\($0)" }
        let rules = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings()))
        XCTAssertEqual(rules.rounds, 4, "a big room plays one round fewer")
        XCTAssertEqual(rules.lineup.count, 20, "everyone stands in one line")
        let first = try XCTUnwrap(lineUpView(rules, 5))
        XCTAssertEqual(first.slots.count, 20)
        XCTAssertEqual(first.waitingFor.count, 20)
        lineUpPlayOut(rules, seats: 20)
        XCTAssertEqual(rules.phase, .over)
        let end = try XCTUnwrap(lineUpView(rules, 0))
        XCTAssertEqual(end.teamSpots, 80)
        XCTAssertGreaterThan(end.scores.map(\.score).reduce(0, +), 0, "the pretend players land near their spots")
        let night = LineUpRules.night(end)
        XCTAssertEqual(night.players.count, 20)
        XCTAssertTrue(night.losers.isEmpty, "a team game has no losers")
    }

    func testLineUpGuessesASpotFromTheNumber() {
        for _ in 0..<50 {
            XCTAssertTrue((1...2).contains(LineUpRules.guess(number: 1, size: 12)))
            XCTAssertTrue((11...12).contains(LineUpRules.guess(number: 100, size: 12)))
            XCTAssertTrue((5...8).contains(LineUpRules.guess(number: 55, size: 12)))
            XCTAssertEqual(LineUpRules.guess(number: 40, size: 1), 1)
        }
    }

    func testLineUpSecretsStayOnTheirOwnPhone() throws {
        let names = ["Ann", "Bo", "Cy", "Di", "Ed"]
        let rules = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings()))
        for seat in 0..<5 {
            let view = try XCTUnwrap(lineUpView(rules, seat))
            XCTAssertEqual(view.myNumber, rules.numbers[seat])
            XCTAssertTrue(view.places.isEmpty, "nobody else's number before the reveal")
            XCTAssertTrue(view.slots.allSatisfy { $0.names.isEmpty })
        }
        let table = try XCTUnwrap(lineUpView(rules, PartySeat.table))
        XCTAssertNil(table.myNumber, "the shared screen never shows a number")
        XCTAssertFalse(table.inLine)
        XCTAssertTrue(table.places.isEmpty)
        // A claim shows a name on the line, never a number.
        lineUpAct(rules, .claim(spot: 3, round: rules.round), from: 1)
        let other = try XCTUnwrap(lineUpView(rules, 4))
        XCTAssertEqual(other.slots[2].names, ["Bo"])
        XCTAssertEqual(other.myNumber, rules.numbers[4])
        XCTAssertNil(other.mySpot)
        lineUpAct(rules, .lock(step: rules.step), from: 0)
        // The reveal shows everyone's number to everyone.
        XCTAssertEqual(try XCTUnwrap(lineUpView(rules, PartySeat.table)).places.count, 5)
        // One phone: the curtain hands each person their own number, and the table never has one.
        let pass = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings(onePhone: true)))
        XCTAssertNil(try XCTUnwrap(lineUpView(pass, PartySeat.table)).myNumber)
        XCTAssertEqual(try XCTUnwrap(lineUpView(pass, 2)).myNumber, pass.numbers[2])
    }

    func testLineUpOnOnePhone() throws {
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings(onePhone: true)))
        XCTAssertEqual(rules.phase, .peek)
        XCTAssertEqual(rules.timeLimit, 0, "one phone has no clock")
        XCTAssertFalse(rules.stepTitle(for: 0).isEmpty)
        XCTAssertTrue((0..<4).allSatisfy { rules.isWaiting(for: $0) })
        for seat in 0..<4 {
            let view = try XCTUnwrap(lineUpView(rules, seat))
            XCTAssertEqual(LineUpRules.bot(view), .seen)
            lineUpAct(rules, .seen, from: seat)
        }
        XCTAssertEqual(rules.phase, .line)
        XCTAssertTrue((0..<4).allSatisfy { !rules.isWaiting(for: $0) }, "the phone goes in the middle while the room lines up")
        XCTAssertTrue(rules.stepTitle(for: 0).isEmpty)
        // Spots are entered on the shared screen, not claimed seat by seat.
        lineUpAct(rules, .claim(spot: 1, round: rules.round), from: 1)
        XCTAssertTrue(rules.claims.isEmpty)
        XCTAssertNil(LineUpRules.bot(try XCTUnwrap(lineUpView(rules, 1))))
        let table = try XCTUnwrap(lineUpView(rules, PartySeat.table))
        XCTAssertEqual(table.members.map(\.name), names)
        XCTAssertTrue(table.slots.isEmpty)
        // A line with somebody missing, or twice, is not taken.
        let order = rules.trueOrder
        lineUpAct(rules, .order(Array(order.prefix(3))), from: PartySeat.table)
        lineUpAct(rules, .order([order[0], order[0], order[1], order[2]]), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .line)
        lineUpAct(rules, .order(order), from: 2)
        XCTAssertEqual(rules.phase, .line, "only the shared screen puts the line in")
        lineUpAct(rules, .order(order), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .reveal)
        let view = try XCTUnwrap(lineUpView(rules, PartySeat.table))
        XCTAssertTrue(view.perfect)
        XCTAssertEqual(view.right, 4)
        lineUpAct(rules, .next, from: PartySeat.table)
        XCTAssertEqual(rules.phase, .peek)
        XCTAssertEqual(rules.round, 2)
    }

    func testLineUpADroppedPlayerDoesNotBlock() throws {
        let names = ["Ann", "Bo", "Cy", "Di"]
        // Cy's phone drops before the lock: the game stops waiting for it.
        let fresh = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings()))
        let order = fresh.trueOrder
        for (index, seat) in order.enumerated() where seat != 2 {
            lineUpAct(fresh, .claim(spot: index + 1, round: fresh.round), from: seat)
        }
        XCTAssertEqual(try XCTUnwrap(lineUpView(fresh, 0)).waitingFor, ["Cy"])
        fresh.setAway(2, true)
        XCTAssertEqual(try XCTUnwrap(lineUpView(fresh, 0)).waitingFor, [])
        lineUpAct(fresh, .lock(step: fresh.step), from: 0)
        XCTAssertEqual(fresh.phase, .reveal)
        XCTAssertTrue(try XCTUnwrap(lineUpView(fresh, 0)).perfect, "a dropped phone can't spoil a perfect line")
        // Away at the start of the next round: Cy sits that line out, and comes back after.
        lineUpAct(fresh, .next, from: 0)
        XCTAssertEqual(fresh.lineup, [0, 1, 3])
        XCTAssertFalse(try XCTUnwrap(lineUpView(fresh, 2)).inLine)
        XCTAssertNil(try XCTUnwrap(lineUpView(fresh, 2)).myNumber)
        fresh.setAway(2, false)
        lineUpAct(fresh, .claim(spot: 1, round: fresh.round), from: 2)
        XCTAssertNil(fresh.claims[2], "not in this line, so no spot")
        // One phone: somebody who leaves before peeking is taken out of the line.
        let pass = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings(onePhone: true)))
        for seat in [0, 1, 3] {
            lineUpAct(pass, .seen, from: seat)
        }
        XCTAssertEqual(pass.phase, .peek)
        pass.setAway(2, true)
        XCTAssertEqual(pass.phase, .line)
        XCTAssertEqual(pass.lineup, [0, 1, 3])
        XCTAssertEqual(try XCTUnwrap(lineUpView(pass, PartySeat.table)).size, 3)
        lineUpAct(pass, .order(pass.trueOrder), from: PartySeat.table)
        XCTAssertEqual(pass.phase, .reveal)
        // A latecomer stands in the line from the next round.
        let rules = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings()))
        lineUpClaimTrueSpots(rules)
        XCTAssertTrue(rules.admit("Eve"))
        XCTAssertFalse(rules.lineup.contains(4))
        XCTAssertFalse(rules.isWaiting(for: 4))
        lineUpAct(rules, .lock(step: rules.step), from: 0)
        lineUpAct(rules, .next, from: 0)
        XCTAssertTrue(rules.lineup.contains(4))
        XCTAssertNotNil(try XCTUnwrap(lineUpView(rules, 4)).myNumber)
    }

    func testLineUpNightResult() throws {
        let names = ["Ann", "Bo", "Cy"]
        let rules = try XCTUnwrap(LineUpRules(players: names, file: lineUpFile(), settings: PartySettings()))
        // A round with nobody right, then the end: no winners and no losers.
        let order = rules.trueOrder
        lineUpAct(rules, .claim(spot: 3, round: rules.round), from: order[0])
        lineUpAct(rules, .lock(step: rules.step), from: 0)
        rules.finishNow()
        let none = LineUpRules.night(try XCTUnwrap(lineUpView(rules, 0)))
        XCTAssertEqual(none.game, "party.lineup")
        XCTAssertEqual(none.players, names)
        XCTAssertTrue(none.winners.isEmpty)
        XCTAssertTrue(none.losers.isEmpty)
        // A perfect line once: everyone wins, and their points count toward reading the room.
        lineUpAct(rules, .again, from: 0)
        lineUpClaimTrueSpots(rules)
        lineUpAct(rules, .lock(step: rules.step), from: 0)
        rules.finishNow()
        let won = LineUpRules.night(try XCTUnwrap(lineUpView(rules, 0)))
        XCTAssertEqual(Set(won.winners), Set(names))
        XCTAssertTrue(won.losers.isEmpty)
        XCTAssertEqual(won.stats["Ann"]?[.reads], LineUpRules.exact)
    }

    func testLineUpContentShips() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("lineup", as: LineUpFile.self))
        XCTAssertGreaterThanOrEqual(file.scales.count, 110)
        XCTAssertGreaterThanOrEqual(file.wild?.count ?? 0, 25)
        let all = file.scales + (file.wild ?? [])
        XCTAssertEqual(Set(all.map { LineUpRules.key($0) }).count, all.count, "no scale twice")
        for scale in all {
            XCTAssertFalse(scale.low.isEmpty)
            XCTAssertFalse(scale.high.isEmpty)
            XCTAssertFalse(scale.prompt.isEmpty)
            XCTAssertNotEqual(scale.low, scale.high)
            for text in [scale.low, scale.high, scale.prompt] {
                XCTAssertFalse(text.contains("\u{2014}") || text.contains("\u{2013}") || text.contains(" - "), text)
                XCTAssertLessThanOrEqual(text.count, 60, text)
            }
        }
        XCTAssertNotNil(LineUpRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings(wild: 1)))
        XCTAssertNil(LineUpRules(players: ["Ann", "Bo", "Cy"], file: nil, settings: PartySettings()))
        XCTAssertNil(LineUpRules(players: ["Ann", "Bo"], file: file, settings: PartySettings()))
        XCTAssertNil(LineUpRules(players: ["Ann", "Bo", "Cy"], file: lineUpFile(2), settings: PartySettings()), "too thin to play")
        XCTAssertEqual(PartyGame.lineup.minPlayers, 3)
        XCTAssertEqual(PartyGame.lineup.maxPlayers, PartyGame.roomSize)
        XCTAssertNotNil(PartyGame.lineup.makeRules(players: ["Ann", "Bo", "Cy"], content: .shared))
        XCTAssertNotEqual(L("party.lineup.title"), "party.lineup.title")
    }
}

/// Ballpark: one of the new games for big rooms.
final class BallparkGameTests: XCTestCase {
    // MARK: Ballpark

    func testBallparkScoresTheClosestGuessAndItsBackers() throws {
        PartyMemory.forget(.ballpark)
        defer { PartyMemory.forget(.ballpark) }
        let file = BallparkFile(questions: (0..<20).map { BallparkQuestion(q: "Ballpark scoring question \($0)?", answer: 100, unit: "things") })
        let rules = try XCTUnwrap(BallparkRules(players: ["Ann", "Bo", "Cy", "Di"], file: file, settings: PartySettings()))
        func act(_ action: BallparkRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        XCTAssertEqual(rules.rounds, 7)
        XCTAssertEqual(BallparkRules.rounds(players: 12), 7)
        XCTAssertEqual(BallparkRules.rounds(players: 13), 6)
        XCTAssertEqual(rules.phase, .guess)
        act(.guess(90, step: rules.step), 0)
        act(.guess(130, step: rules.step), 1)
        act(.guess(110, step: rules.step), 2)
        // A guess sent for another step, or a second guess, changes nothing.
        act(.guess(100, step: rules.step - 1), 3)
        act(.guess(5, step: rules.step), 0)
        XCTAssertEqual(rules.guesses[0], 90)
        XCTAssertEqual(rules.phase, .guess)
        act(.guess(300, step: rules.step), 3)
        XCTAssertEqual(rules.phase, .back)
        XCTAssertEqual(rules.view(for: 1).spots.map(\.value), [90, 110, 130, 300], "the board reads low to high")
        // Only a number on the board can be backed.
        act(.back(100, step: rules.step), 0)
        XCTAssertNil(rules.backs[0])
        act(.back(130, step: rules.step), 0)
        act(.back(90, step: rules.step), 1)
        act(.back(110, step: rules.step), 2)
        XCTAssertEqual(rules.phase, .back)
        act(.back(300, step: rules.step), 3)
        XCTAssertEqual(rules.phase, .reveal)
        // 90 and 110 are both 10 off: a tie, and both score. Cy said 110 and backed it too.
        XCTAssertEqual(rules.closest, [90, 110])
        XCTAssertEqual(rules.scores, [3, 2, 5, 0])
        let cy = rules.view(for: 2)
        XCTAssertEqual(cy.answer, 100)
        XCTAssertEqual(cy.gain, 5)
        XCTAssertEqual(cy.spots.first(where: { $0.value == 90 })?.backers, ["Bo"])
        XCTAssertEqual(cy.spots.first(where: { $0.value == 300 })?.off, 200)
        XCTAssertEqual(cy.spots.filter { $0.closest == true }.map(\.value), [90, 110])
        XCTAssertEqual(cy.backedRight, 2)
        XCTAssertEqual(cy.backs, 4)
        XCTAssertTrue(cy.exact.isEmpty)
        // Only the host moves the game on.
        act(.next, 2)
        XCTAssertEqual(rules.phase, .reveal)
        act(.next, 0)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.round, 2)
        XCTAssertTrue(rules.guesses.isEmpty)
        XCTAssertTrue(rules.backs.isEmpty)
        // Round two: Ann says it on the nose, and two people with the same number share a spot.
        act(.guess(100, step: rules.step), 0)
        act(.guess(80, step: rules.step), 1)
        act(.guess(80, step: rules.step), 2)
        act(.guess(150, step: rules.step), 3)
        let board = rules.view(for: 0).spots
        XCTAssertEqual(board.map(\.value), [80, 100, 150])
        XCTAssertEqual(board.first?.names, ["Bo", "Cy"])
        XCTAssertEqual(board.first(where: { $0.mine })?.value, 100)
        act(.back(80, step: rules.step), 0)
        act(.back(100, step: rules.step), 1)
        act(.back(150, step: rules.step), 2)
        act(.back(100, step: rules.step), 3)
        XCTAssertEqual(rules.phase, .reveal)
        // Ann: 3 for the closest and 3 more for exact. Bo and Di backed her.
        XCTAssertEqual(rules.scores, [3 + 6, 2 + 2, 5, 2])
        XCTAssertEqual(rules.view(for: 0).exact, ["Ann"])
        XCTAssertEqual(rules.view(for: 0).gain, 6)
        XCTAssertEqual(rules.view(for: 3).spots.first(where: { $0.value == 100 })?.off, 0)
        XCTAssertEqual(rules.nearest, [2, 0, 1, 0])
    }

    func testBallparkPretendPlayersFinishSmallAndBigGames() throws {
        PartyMemory.forget(.ballpark)
        defer { PartyMemory.forget(.ballpark) }
        let file = BallparkFile(questions: (0..<30).map { BallparkQuestion(q: "Ballpark bot question \($0)?", answer: ($0 + 1) * 37, unit: "things") })
        for count in [3, 20] {
            let names = (0..<count).map { "P\($0)" }
            let rules = try XCTUnwrap(BallparkRules(players: names, file: file, settings: PartySettings()))
            XCTAssertEqual(rules.rounds, count >= 13 ? 6 : 7)
            var revealed = 0
            var asked: Set<String> = []
            for _ in 0..<200 where rules.phase != .over {
                asked.insert(rules.view(for: 0).question)
                for seat in 0..<count {
                    guard let view = PartyCoder.decode(BallparkRules.View.self, rules.viewData(for: seat)) else { continue }
                    if let action = BallparkRules.bot(view) {
                        rules.perform(PartyCoder.encode(action), from: seat)
                    }
                }
                if rules.phase == .reveal {
                    revealed += 1
                    let view = rules.view(for: 0)
                    XCTAssertNotNil(view.answer)
                    XCTAssertFalse(view.spots.isEmpty)
                    XCTAssertTrue(view.spots.contains(where: { $0.closest == true }))
                    XCTAssertEqual(view.spots.compactMap(\.backers).map(\.count).reduce(0, +), count, "everyone backed one guess")
                    XCTAssertEqual(view.spots.map(\.names.count).reduce(0, +), count, "every guess is on the board once")
                    XCTAssertNil(BallparkRules.bot(view), "nothing to do on the reveal")
                    rules.perform(PartyCoder.encode(BallparkRules.Action.next), from: 0)
                }
            }
            XCTAssertEqual(rules.phase, .over)
            XCTAssertEqual(revealed, rules.rounds)
            XCTAssertEqual(asked.count, rules.rounds, "no question comes up twice in a game")
            XCTAssertGreaterThan(rules.scores.reduce(0, +), 0)
            XCTAssertFalse(rules.view(for: 0).sharpest.isEmpty)
            XCTAssertLessThanOrEqual(rules.view(for: 0).sharpest.count, 3)
            XCTAssertNil(BallparkRules.bot(rules.view(for: 1)))
        }
    }

    func testBallparkPretendGuessesAreRoughAndSensible() throws {
        XCTAssertEqual(BallparkRules.roughly(253.4), 250)
        XCTAssertEqual(BallparkRules.roughly(1152), 1200)
        XCTAssertEqual(BallparkRules.roughly(7.4), 7)
        XCTAssertEqual(BallparkRules.roughly(0), 0)
        XCTAssertEqual(BallparkRules.number(1969), "1969", "a year reads like a year")
        for _ in 0..<200 {
            let hunch = BallparkRules.hunch(for: 206)
            XCTAssertTrue((100...320).contains(hunch), String(hunch))
        }
    }

    func testBallparkKeepsGuessesAndBacksSecret() throws {
        PartyMemory.forget(.ballpark)
        defer { PartyMemory.forget(.ballpark) }
        let file = BallparkFile(questions: (0..<20).map { BallparkQuestion(q: "Ballpark secret question \($0)?", answer: 4321, unit: "things", fact: "A fun fact") })
        let rules = try XCTUnwrap(BallparkRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings()))
        func act(_ action: BallparkRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        act(.guess(4000, step: rules.step), 0)
        for seat in [1, 2, PartySeat.table] {
            let view = try XCTUnwrap(PartyCoder.decode(BallparkRules.View.self, rules.viewData(for: seat)))
            XCTAssertNil(view.myGuess)
            XCTAssertTrue(view.spots.isEmpty, "nobody sees a guess before the board is up")
            XCTAssertNil(view.answer)
            XCTAssertNil(view.fact)
        }
        XCTAssertEqual(rules.view(for: 0).myGuess, 4000)
        XCTAssertNil(rules.view(for: PartySeat.table).hunch, "the shared screen gets no hint")
        let early = String(decoding: rules.viewData(for: PartySeat.table), as: UTF8.self)
        XCTAssertFalse(early.contains("4321"))
        XCTAssertFalse(early.contains("4000"))
        act(.guess(5000, step: rules.step), 1)
        act(.guess(4300, step: rules.step), 2)
        XCTAssertEqual(rules.phase, .back)
        act(.back(4300, step: rules.step), 0)
        for seat in [1, 2, PartySeat.table] {
            let view = try XCTUnwrap(PartyCoder.decode(BallparkRules.View.self, rules.viewData(for: seat)))
            XCTAssertEqual(view.spots.count, 3, "the guesses are public once the board is up")
            XCTAssertFalse(view.spots.contains(where: { $0.backed }), "nobody sees what Ann backed")
            XCTAssertTrue(view.spots.allSatisfy { $0.backers == nil && $0.off == nil && $0.closest == nil })
            XCTAssertNil(view.myBack)
            XCTAssertNil(view.answer)
            XCTAssertNil(view.hunch)
        }
        let board = String(decoding: rules.viewData(for: PartySeat.table), as: UTF8.self)
        XCTAssertFalse(board.contains("4321"))
        XCTAssertEqual(rules.view(for: 0).myBack, 4300)
        XCTAssertEqual(rules.view(for: 0).spots.first(where: { $0.backed })?.value, 4300)
        act(.back(5000, step: rules.step), 1)
        act(.back(4300, step: rules.step), 2)
        XCTAssertEqual(rules.phase, .reveal)
        let table = rules.view(for: PartySeat.table)
        XCTAssertEqual(table.answer, 4321)
        XCTAssertEqual(table.fact, "A fun fact")
        XCTAssertEqual(table.gain, 0)
        XCTAssertNil(table.myGuess)
        XCTAssertNil(table.myBack)
        XCTAssertEqual(table.spots.first(where: { $0.value == 4300 })?.backers, ["Ann", "Cy"])
    }

    func testBallparkOnePhonePassesAroundWithoutClocks() throws {
        PartyMemory.forget(.ballpark)
        defer { PartyMemory.forget(.ballpark) }
        let file = BallparkFile(questions: (0..<20).map { BallparkQuestion(q: "Ballpark pass question \($0)?", answer: 100) })
        let rules = try XCTUnwrap(BallparkRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings(onePhone: true)))
        func act(_ action: BallparkRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
        XCTAssertEqual(rules.view(for: PartySeat.table).timeLimit, 0)
        XCTAssertEqual(rules.view(for: 0).unit, "")
        XCTAssertFalse(rules.stepTitle(for: 0).isEmpty)
        // A clock running out means nothing when one phone is passed around.
        act(.timeUp(step: rules.step, clock: rules.clock), PartySeat.table)
        XCTAssertEqual(rules.phase, .guess)
        // The phone goes to each player in turn, once to guess and once to back.
        for seat in 0..<3 {
            XCTAssertTrue(rules.isWaiting(for: seat))
            act(.guess(10 * (seat + 1), step: rules.step), seat)
            // The last guess moves the game on to backing, so that player is wanted again at once.
            if seat < 2 {
                XCTAssertFalse(rules.isWaiting(for: seat))
            }
        }
        XCTAssertFalse(rules.isWaiting(for: PartySeat.table))
        XCTAssertEqual(rules.phase, .back)
        XCTAssertEqual(rules.view(for: 0).timeLimit, 0)
        XCTAssertFalse(rules.stepTitle(for: 1).isEmpty)
        for seat in 0..<3 {
            XCTAssertTrue(rules.isWaiting(for: seat))
            act(.back(30, step: rules.step), seat)
        }
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertFalse((0..<3).contains(where: { rules.isWaiting(for: $0) }))
        // Cy said 30, the closest, and everyone backed it.
        XCTAssertEqual(rules.scores, [2, 2, 5])
        // The shared screen moves the game on.
        act(.next, PartySeat.table)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.round, 2)
    }

    func testBallparkADroppedPhoneDoesNotHoldUpTheRoom() throws {
        PartyMemory.forget(.ballpark)
        defer { PartyMemory.forget(.ballpark) }
        let file = BallparkFile(questions: (0..<20).map { BallparkQuestion(q: "Ballpark drop question \($0)?", answer: 100, unit: "things") })
        let rules = try XCTUnwrap(BallparkRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings()))
        func act(_ action: BallparkRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        act(.guess(50, step: rules.step), 0)
        act(.guess(70, step: rules.step), 1)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.view(for: 0).waitingFor, ["Cy"])
        rules.setAway(2, true)
        XCTAssertEqual(rules.phase, .back, "everyone still here has guessed")
        XCTAssertFalse(rules.isWaiting(for: 2))
        act(.back(70, step: rules.step), 0)
        XCTAssertEqual(rules.phase, .back)
        rules.setAway(1, true)
        XCTAssertEqual(rules.phase, .reveal, "the only one left has backed")
        XCTAssertEqual(rules.scores, [2, 3, 0])
        // Back again, and dealt into the next round.
        rules.setAway(1, false)
        rules.setAway(2, false)
        act(.next, 0)
        XCTAssertTrue(rules.isWaiting(for: 2))
        XCTAssertEqual(rules.view(for: 0).waitingFor, ["Ann", "Bo", "Cy"])
    }

    func testBallparkClockAndTheHostCanMoveOn() throws {
        PartyMemory.forget(.ballpark)
        let pace = PartyTimer.pace
        defer {
            PartyMemory.forget(.ballpark)
            PartyTimer.pace = pace
        }
        PartyTimer.pace = 1
        let file = BallparkFile(questions: (0..<20).map { BallparkQuestion(q: "Ballpark clock question \($0)?", answer: 100, unit: "things") })
        let rules = try XCTUnwrap(BallparkRules(players: ["Ann", "Bo", "Cy", "Di"], file: file, settings: PartySettings()))
        func act(_ action: BallparkRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        XCTAssertEqual(rules.view(for: 0).timeLimit, BallparkRules.guessSeconds)
        XCTAssertFalse(rules.canSkip)
        // Time runs out with nothing on the board: a little more time, on a new clock.
        let first = rules.clock
        act(.timeUp(step: rules.step, clock: first), 0)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.clock, first + 1)
        XCTAssertEqual(rules.view(for: 0).timeLimit, BallparkRules.extraSeconds)
        act(.guess(120, step: rules.step), 1)
        XCTAssertFalse(rules.canSkip, "one guess is not a board yet")
        // A guest calling time, or an old clock, is ignored.
        act(.timeUp(step: rules.step, clock: rules.clock), 1)
        act(.timeUp(step: rules.step, clock: first), 0)
        XCTAssertEqual(rules.phase, .guess)
        act(.timeUp(step: rules.step, clock: rules.clock), 0)
        XCTAssertEqual(rules.phase, .back, "the extra time is up: one guess makes a board")
        XCTAssertEqual(rules.view(for: 0).timeLimit, BallparkRules.backSeconds)
        XCTAssertTrue(rules.canSkip)
        act(.skipWaiting(step: rules.step), 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, 3, 0, 0], "the closest guess scores even with nobody backing it")
        // The host's "Don't wait" needs two guesses, and belongs to one step only.
        act(.next, 0)
        act(.guess(1, step: rules.step), 0)
        act(.skipWaiting(step: rules.step), 0)
        XCTAssertEqual(rules.phase, .guess)
        act(.guess(2, step: rules.step), 3)
        act(.skipWaiting(step: rules.step - 1), 0)
        XCTAssertEqual(rules.phase, .guess)
        act(.skipWaiting(step: rules.step), 0)
        XCTAssertEqual(rules.phase, .back)
        XCTAssertEqual(rules.view(for: 0).waitingFor, ["Ann", "Bo", "Cy", "Di"], "everyone backs, guess or no guess")
        act(.skipWaiting(step: rules.step), 0)
        XCTAssertEqual(rules.phase, .reveal)
        // A round nobody guesses at all just shows the answer.
        act(.next, 0)
        act(.timeUp(step: rules.step, clock: rules.clock), 0)
        act(.timeUp(step: rules.step, clock: rules.clock), 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertTrue(rules.view(for: 0).spots.isEmpty)
        XCTAssertEqual(rules.view(for: 0).answer, 100)
    }

    func testBallparkFinishesEarlyTakesLatecomersAndPlaysAgain() throws {
        PartyMemory.forget(.ballpark)
        defer { PartyMemory.forget(.ballpark) }
        let file = BallparkFile(questions: (0..<20).map { BallparkQuestion(q: "Ballpark again question \($0)?", answer: 100, unit: "things") })
        let rules = try XCTUnwrap(BallparkRules(players: ["Ann", "Bo", "Cy", "Di"], file: file, settings: PartySettings()))
        func act(_ action: BallparkRules.Action, _ seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        var asked = [rules.view(for: 0).question]
        for seat in 0..<4 {
            act(.guess(100 + seat, step: rules.step), seat)
        }
        for seat in 0..<4 {
            act(.back(100, step: rules.step), seat)
        }
        XCTAssertEqual(rules.scores, [3 + 3 + 2, 2, 2, 2])
        act(.next, 0)
        asked.append(rules.view(for: 0).question)
        // A latecomer is dealt in on the spot.
        XCTAssertTrue(rules.admit("Eve"))
        XCTAssertTrue(rules.isWaiting(for: 4))
        XCTAssertNotNil(rules.view(for: 4).hunch)
        act(.guess(7, step: rules.step), 4)
        XCTAssertEqual(rules.view(for: 4).myGuess, 7)
        // The host ends it early: the open round is dropped, the finished one counts.
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.canFinish)
        XCTAssertEqual(rules.scores, [8, 2, 2, 2, 0])
        XCTAssertEqual(rules.view(for: 0).sharpest.first?.name, "Ann")
        XCTAssertFalse(rules.admit("Late"), "a game that is over takes nobody")
        act(.again, 1)
        XCTAssertEqual(rules.phase, .over, "only the host starts another game")
        act(.again, 0)
        XCTAssertEqual(rules.phase, .guess)
        XCTAssertEqual(rules.round, 1)
        XCTAssertEqual(rules.scores, [0, 0, 0, 0, 0])
        XCTAssertFalse(asked.contains(rules.view(for: 0).question), "a second game asks new questions")
        // A full room takes nobody.
        let names = (0..<PartyGame.roomSize).map { "P\($0)" }
        let full = try XCTUnwrap(BallparkRules(players: names, file: file, settings: PartySettings()))
        XCTAssertEqual(full.rounds, 6)
        XCTAssertFalse(full.admit("Late"))
    }

    func testBallparkContentLoads() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("ballpark", as: BallparkFile.self))
        XCTAssertGreaterThanOrEqual(file.questions.count, 150)
        XCTAssertEqual(Set(file.questions.map(\.q)).count, file.questions.count, "no question twice")
        for question in file.questions {
            XCTAssertTrue(question.q.hasSuffix("?"), question.q)
            XCTAssertGreaterThanOrEqual(question.answer, 0, question.q)
            for text in [question.q, question.unit ?? "", question.fact ?? ""] {
                let dashed = text.contains("\u{2014}") || text.contains("\u{2013}") || text.contains(" - ") || text.contains("--")
                XCTAssertFalse(dashed, text)
            }
        }
        PartyMemory.forget(.ballpark)
        defer { PartyMemory.forget(.ballpark) }
        XCTAssertNotNil(BallparkRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings()))
        XCTAssertNil(BallparkRules(players: ["Ann", "Bo"], file: file, settings: PartySettings()), "three players at least")
        XCTAssertNil(BallparkRules(players: ["Ann", "Bo", "Cy"], file: nil, settings: PartySettings()))
        XCTAssertNil(BallparkRules(players: ["Ann", "Bo", "Cy"], file: BallparkFile(questions: Array(file.questions.prefix(3))), settings: PartySettings()), "too few questions for a game")
    }
}

/// LetterBlitz: one of the new games for big rooms.
final class LetterBlitzGameTests: XCTestCase {
    // MARK: Letter Blitz

    func blitzFile(_ count: Int = 18) -> BlitzFile {
        BlitzFile(
            categories: (1...count).map { "Category \($0)" },
            wild: nil,
            letters: nil,
            bank: ["a": ["apple"], "b": ["banana"]],
            host: ["best": ["{name} wins with {n}"], "tie": ["{names} tie"], "nobody": ["Nobody"], "clash": ["{n} wrote {word}"]]
        )
    }

    func blitzAct(_ rules: BlitzRules, _ action: BlitzRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    func blitzView(_ rules: BlitzRules, _ seat: Int) -> BlitzRules.View? {
        PartyCoder.decode(BlitzRules.View.self, rules.viewData(for: seat))
    }

    /// Plays a whole game with the pretend players, the host tapping on. Returns the letters dealt.
    func blitzPlay(_ rules: BlitzRules, seats: Int) -> [String] {
        var letters: [String] = []
        var lastRound = 0
        for _ in 0..<3000 where rules.phase != .over {
            if rules.round != lastRound {
                letters.append(rules.letter)
                lastRound = rules.round
            }
            for seat in 0..<seats {
                guard let view = blitzView(rules, seat), let action = BlitzRules.bot(view) else { continue }
                blitzAct(rules, action, from: seat)
            }
            guard let host = blitzView(rules, 0) else { break }
            switch host.phase {
            case .write:
                blitzAct(rules, .skipWaiting(step: host.step), from: 0)
            case .challenge:
                blitzAct(rules, .nextPage(step: host.step), from: 0)
            case .reveal:
                blitzAct(rules, .next, from: 0)
            case .over:
                break
            }
        }
        return letters
    }

    func testBlitzNormalizing() throws {
        XCTAssertEqual(BlitzRules.normalized("  The Ice Cream! "), "ice cream")
        XCTAssertEqual(BlitzRules.normalized("An Apple"), "apple")
        XCTAssertEqual(BlitzRules.normalized("Crème brûlée"), "creme brulee")
        XCTAssertEqual(BlitzRules.normalized("a"), "a")
        XCTAssertEqual(BlitzRules.key("Apples"), BlitzRules.key("apple"))
        XCTAssertEqual(BlitzRules.key("ice cream"), BlitzRules.key("Icecream"))
        XCTAssertTrue(BlitzRules.fits("an apple", letter: "A"))
        XCTAssertTrue(BlitzRules.fits("The Tiger", letter: "T"))
        XCTAssertFalse(BlitzRules.fits("Banana", letter: "A"))
        XCTAssertFalse(BlitzRules.fits("   ", letter: "A"))
        XCTAssertEqual(BlitzRules.cleaned(["  one\ntwo ", "x"], count: 3), ["one two", "x", ""])
    }

    func testBlitzRejectsThinContent() throws {
        XCTAssertNil(BlitzRules(players: ["Ann", "Bo"], file: nil, settings: PartySettings()))
        XCTAssertNil(BlitzRules(players: ["Ann", "Bo"], file: blitzFile(5), settings: PartySettings()))
        XCTAssertNil(BlitzRules(players: ["Ann"], file: blitzFile(), settings: PartySettings()))
        XCTAssertNotNil(BlitzRules(players: ["Ann", "Bo"], file: blitzFile(), settings: PartySettings()))
    }

    func testBlitzScoringClashesAndStrikes() throws {
        let rules = try XCTUnwrap(BlitzRules(players: ["Ann", "Bo", "Cy"], file: blitzFile(), settings: PartySettings()))
        XCTAssertEqual(rules.categories.count, BlitzRules.perRound)
        XCTAssertEqual(rules.rounds, 4)
        let l = rules.letter.lowercased()
        blitzAct(rules, .send(["\(l)alpha", "\(l)same", "The \(l)beta", "", "zzz", "\(l)gamma"]), from: 0)
        blitzAct(rules, .send(["\(l)delta", "\(l)same", "\(l)betas", "", "", "\(l)omega"]), from: 1)
        XCTAssertEqual(rules.phase, .write)
        blitzAct(rules, .send(["", "\(l)SAME!", "", "", "", ""]), from: 2)
        XCTAssertEqual(rules.phase, .challenge)

        // The empty category is skipped: five pages.
        let first = try XCTUnwrap(blitzView(rules, 2)?.page)
        XCTAssertEqual(first.of, 5)
        XCTAssertEqual(first.category, 0)
        XCTAssertEqual(first.blank, ["Cy"])

        blitzAct(rules, .nextPage(step: rules.step), from: 0)
        let clashPage = try XCTUnwrap(blitzView(rules, 0)?.page)
        XCTAssertEqual(clashPage.category, 1)
        XCTAssertEqual(clashPage.answers.count, 1)
        XCTAssertTrue(clashPage.answers[0].clash)
        XCTAssertEqual(clashPage.answers[0].names, ["Ann", "Bo", "Cy"])
        // A page sent for an earlier step is ignored.
        blitzAct(rules, .nextPage(step: rules.step - 1), from: 0)
        XCTAssertEqual(blitzView(rules, 0)?.page?.category, 1)
        // Only the host turns pages.
        blitzAct(rules, .nextPage(step: rules.step), from: 1)
        XCTAssertEqual(blitzView(rules, 0)?.page?.category, 1)

        blitzAct(rules, .nextPage(step: rules.step), from: 0)
        blitzAct(rules, .nextPage(step: rules.step), from: 0)
        let wrong = try XCTUnwrap(blitzView(rules, 0)?.page)
        XCTAssertEqual(wrong.category, 4)
        XCTAssertTrue(wrong.answers[0].offLetter)
        blitzAct(rules, .nextPage(step: rules.step), from: 0)
        let last = try XCTUnwrap(blitzView(rules, 2)?.page)
        XCTAssertEqual(last.category, 5)
        let gamma = BlitzRules.key("\(l)gamma")
        // Writers can't turn down their own answer.
        blitzAct(rules, .down(category: 5, key: gamma), from: 0)
        XCTAssertEqual(blitzView(rules, 2)?.page?.answers.first { $0.id == gamma }?.downs, 0)
        // One of the two other players is half of them: struck. Tapping again takes it back.
        blitzAct(rules, .down(category: 5, key: gamma), from: 2)
        XCTAssertEqual(blitzView(rules, 2)?.page?.answers.first { $0.id == gamma }?.struck, true)
        XCTAssertEqual(blitzView(rules, 2)?.page?.answers.first { $0.id == gamma }?.downed, true)
        blitzAct(rules, .down(category: 5, key: gamma), from: 2)
        XCTAssertEqual(blitzView(rules, 2)?.page?.answers.first { $0.id == gamma }?.struck, false)
        blitzAct(rules, .down(category: 5, key: gamma), from: 2)
        // The table can't strike anything when everyone has a phone.
        blitzAct(rules, .down(category: 5, key: BlitzRules.key("\(l)omega")), from: PartySeat.table)
        blitzAct(rules, .nextPage(step: rules.step), from: 0)

        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [1, 2, 0])
        let ann = try XCTUnwrap(blitzView(rules, 0))
        XCTAssertEqual(ann.gain, 1)
        XCTAssertEqual(ann.cells.map(\.mark), [.scored, .clash, .clash, .blank, .offLetter, .struck])
        XCTAssertEqual(ann.best, ["Bo"])
        XCTAssertEqual(ann.bestCount, 2)
        XCTAssertEqual(ann.lines.first?.name, "Bo")
        XCTAssertEqual(ann.lines.first?.words, ["\(l)delta", "\(l)omega"])
        XCTAssertNotNil(ann.hostLine)
    }

    func testBlitzThreePlayerGameByBots() throws {
        let rules = try XCTUnwrap(BlitzRules(players: ["Ann", "Bo", "Cy"], file: blitzFile(), settings: PartySettings()))
        let letters = blitzPlay(rules, seats: 3)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.round, rules.rounds)
        XCTAssertEqual(letters.count, 4)
        // Never the same letter twice in a game.
        XCTAssertEqual(Set(letters).count, letters.count)
        let final = try XCTUnwrap(blitzView(rules, 1))
        XCTAssertEqual(final.scores.count, 3)
        // Again starts a new game with new letters.
        blitzAct(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(rules.round, 1)
        XCTAssertFalse(letters.contains(rules.letter))
    }

    func testBlitzTwentyPlayerGameByBots() throws {
        let names = (1...20).map { "P\($0)" }
        let file = ContentStore.shared.partyFile("blitz", as: BlitzFile.self) ?? blitzFile(40)
        let rules = try XCTUnwrap(BlitzRules(players: names, file: file, settings: PartySettings()))
        XCTAssertEqual(rules.rounds, 3)
        let letters = blitzPlay(rules, seats: 20)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(letters.count, 3)
        XCTAssertEqual(Set(letters).count, 3)
        XCTAssertEqual(blitzView(rules, 19)?.scores.count, 20)
    }

    func testBlitzAnswersStaySecretWhileWriting() throws {
        let rules = try XCTUnwrap(BlitzRules(players: ["Ann", "Bo", "Cy"], file: blitzFile(), settings: PartySettings()))
        let secret = rules.letter.lowercased() + "secretword"
        blitzAct(rules, .send([secret, "", "", "", "", ""]), from: 1)
        XCTAssertEqual(blitzView(rules, 1)?.mine.first, secret)
        XCTAssertEqual(blitzView(rules, 1)?.sent, true)
        for seat in [0, 2, PartySeat.table] {
            let text = String(data: rules.viewData(for: seat), encoding: .utf8) ?? ""
            XCTAssertFalse(text.contains("secretword"), "seat \(seat) can see an answer")
            XCTAssertEqual(blitzView(rules, seat)?.mine, [])
            XCTAssertNil(blitzView(rules, seat)?.page)
        }
        // A second send is ignored.
        blitzAct(rules, .send(["other"]), from: 1)
        XCTAssertEqual(rules.answers[1]?.first, secret)
    }

    func testBlitzOnePhone() throws {
        let rules = try XCTUnwrap(BlitzRules(players: ["Ann", "Bo", "Cy"], file: blitzFile(), settings: PartySettings(onePhone: true)))
        let l = rules.letter.lowercased()
        XCTAssertEqual(rules.timeLimit, 0)
        XCTAssertEqual(blitzView(rules, PartySeat.table)?.timeLimit, 0)
        XCTAssertTrue(rules.isWaiting(for: 0))
        XCTAssertFalse(rules.stepTitle(for: 0).isEmpty)
        // No clock on one phone: a time up does nothing.
        blitzAct(rules, .timeUp(step: rules.step, clock: rules.clock), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .write)
        blitzAct(rules, .send(["\(l)one", "", "", "", "", ""]), from: 0)
        XCTAssertFalse(rules.isWaiting(for: 0))
        XCTAssertTrue(rules.isWaiting(for: 1))
        blitzAct(rules, .send(["\(l)two", "", "", "", "", ""]), from: 1)
        blitzAct(rules, .send(["", "", "", "", "", ""]), from: 2)
        XCTAssertEqual(rules.phase, .challenge)
        XCTAssertFalse((0..<3).contains { rules.isWaiting(for: $0) })
        // The table strikes an answer with one tap.
        let one = BlitzRules.key("\(l)one")
        blitzAct(rules, .down(category: 0, key: one), from: PartySeat.table)
        XCTAssertEqual(blitzView(rules, PartySeat.table)?.page?.answers.first { $0.id == one }?.struck, true)
        blitzAct(rules, .nextPage(step: rules.step), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, 1, 0])
    }

    func testBlitzDroppedPlayerDoesNotBlock() throws {
        let rules = try XCTUnwrap(BlitzRules(players: ["Ann", "Bo", "Cy", "Di"], file: blitzFile(), settings: PartySettings()))
        let l = rules.letter.lowercased()
        blitzAct(rules, .send(["\(l)a", "", "", "", "", ""]), from: 0)
        blitzAct(rules, .send(["\(l)b", "", "", "", "", ""]), from: 1)
        blitzAct(rules, .send(["\(l)c", "", "", "", "", ""]), from: 2)
        XCTAssertEqual(rules.phase, .write)
        XCTAssertEqual(blitzView(rules, 0)?.waitingFor, ["Di"])
        rules.setAway(3, true)
        XCTAssertEqual(rules.phase, .challenge)
        XCTAssertFalse(rules.isWaiting(for: 3))
        // The writing clock running out moves on too, with whatever is in.
        let other = try XCTUnwrap(BlitzRules(players: ["Ann", "Bo", "Cy"], file: blitzFile(), settings: PartySettings()))
        blitzAct(other, .send([other.letter.lowercased() + "x", "", "", "", "", ""]), from: 0)
        blitzAct(other, .timeUp(step: other.step, clock: other.clock - 1), from: 0)
        XCTAssertEqual(other.phase, .write)
        blitzAct(other, .timeUp(step: other.step, clock: other.clock), from: 1)
        XCTAssertEqual(other.phase, .write)
        blitzAct(other, .timeUp(step: other.step, clock: other.clock), from: 0)
        XCTAssertEqual(other.phase, .challenge)
        // And a page's clock turns the page.
        blitzAct(other, .timeUp(step: other.step, clock: other.clock), from: 0)
        XCTAssertEqual(other.phase, .reveal)
    }

    func testBlitzFinishNowAndLatecomer() throws {
        let rules = try XCTUnwrap(BlitzRules(players: ["Ann", "Bo", "Cy"], file: blitzFile(), settings: PartySettings()))
        XCTAssertTrue(rules.admit("Di"))
        XCTAssertEqual(rules.players.count, 4)
        XCTAssertTrue(rules.isWaiting(for: 3))
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(blitzView(rules, 0)?.scores.count, 4)
        XCTAssertFalse(rules.admit("Eve"))
    }

    func testBlitzContentLoads() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("blitz", as: BlitzFile.self))
        XCTAssertGreaterThanOrEqual(file.categories.count, 150)
        XCTAssertEqual(Set(file.categories).count, file.categories.count)
        XCTAssertGreaterThanOrEqual(file.wild?.count ?? 0, 20)
        let letters = try XCTUnwrap(file.letters)
        XCTAssertGreaterThanOrEqual(letters.count, 15)
        for banned in ["Q", "X", "Z", "U", "V", "Y"] {
            XCTAssertFalse(letters.contains(banned))
        }
        let bank = try XCTUnwrap(file.bank)
        for letter in letters {
            let words = bank[letter.lowercased()] ?? []
            XCTAssertGreaterThanOrEqual(words.count, 10, "bank for \(letter)")
            for word in words {
                XCTAssertTrue(BlitzRules.fits(word, letter: letter), "\(word) for \(letter)")
            }
        }
        XCTAssertNotNil(file.host?["best"])
        let rules = BlitzRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings(wild: 0.5))
        XCTAssertNotNil(rules)
    }
}

/// SecretMissions: one of the new games for big rooms.
final class SecretMissionsGameTests: XCTestCase {
    // MARK: Secret Missions

    func testMissionsAYesScoresAndDealsANewTarget() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(MissionsRules(players: names, file: file, settings: PartySettings()))
        func act(_ action: MissionsRules.Action, from seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        XCTAssertEqual(rules.phase, .setup)
        XCTAssertNil(rules.view(for: 1).mission, "nobody has a mission before the host picks the length")
        XCTAssertNil(MissionsRules.bot(rules.view(for: 1)))
        act(.start(minutes: 20), from: 1)
        XCTAssertEqual(rules.phase, .setup, "only the host picks how long")
        act(.start(minutes: 7), from: 0)
        XCTAssertEqual(rules.phase, .setup, "seven minutes is not on offer")
        act(.start(minutes: 10), from: 0)
        XCTAssertEqual(rules.phase, .play)
        XCTAssertEqual(rules.minutes, 10)
        XCTAssertTrue(rules.canFinish)

        // Everyone has a mission on somebody else, and everyone starts with exactly one sneak on them.
        let targets = (0..<4).compactMap { rules.jobs[$0]?.target }
        XCTAssertEqual(targets.count, 4)
        XCTAssertEqual(Set(targets).count, 4)
        for seat in 0..<4 {
            XCTAssertNotEqual(rules.jobs[seat]?.target, seat)
        }

        let ann = rules.view(for: 0)
        XCTAssertGreaterThan(ann.left, 590)
        XCTAssertLessThanOrEqual(ann.left, 600)
        let job = try XCTUnwrap(rules.jobs[0])
        let target = job.target
        XCTAssertEqual(ann.target, names[target])
        let mission = try XCTUnwrap(ann.mission)
        XCTAssertTrue(mission.hasSuffix("on " + names[target] + "."), "the target's name is filled in")
        XCTAssertFalse(mission.contains("{target}"))

        act(.claim, from: 0)
        XCTAssertTrue(rules.view(for: 0).claiming)
        XCTAssertTrue(rules.isWaiting(for: target))
        let question = try XCTUnwrap(rules.view(for: target).questions.first)
        XCTAssertEqual(question.agent, "Ann")
        XCTAssertEqual(question.mission, mission)
        act(.claim, from: 0)
        XCTAssertEqual(rules.claims.count, 1, "one claim at a time")

        // Only the target can answer.
        let other = try XCTUnwrap((1..<4).first { $0 != target })
        act(.answer(claim: question.id, yes: true), from: other)
        XCTAssertEqual(rules.scores[0], 0)
        act(.answer(claim: question.id, yes: true), from: target)
        XCTAssertEqual(rules.scores[0], MissionsRules.donePoints)
        XCTAssertEqual(rules.done[0], 1)
        XCTAssertEqual(rules.scores.reduce(0, +), MissionsRules.donePoints, "the target gets nothing")
        XCTAssertFalse(rules.isWaiting(for: target))
        XCTAssertEqual(rules.view(for: 0).note?.kind, .yes)

        let next = try XCTUnwrap(rules.jobs[0])
        XCTAssertNotEqual(next.id, job.id)
        XCTAssertNotEqual(next.line, job.line)
        XCTAssertNotEqual(next.target, target, "a new mission goes to somebody new")
        XCTAssertNotEqual(next.target, 0)

        // The report pops up on every phone and on the big screen.
        let feed = rules.view(for: other).feed
        XCTAssertEqual(feed.count, 1)
        XCTAssertEqual(feed.first?.agent, "Ann")
        XCTAssertEqual(feed.first?.target, names[target])
        XCTAssertEqual(feed.first?.mission, mission)
        XCTAssertEqual(feed.first?.busted, false)
        XCTAssertEqual(rules.view(for: PartySeat.table).done, 1)
        XCTAssertEqual(rules.view(for: PartySeat.table).feed.count, 1)
    }

    func testMissionsANoKeepsTheMissionAndMakesItWait() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        let rules = try XCTUnwrap(MissionsRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings()))
        func act(_ action: MissionsRules.Action, from seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        act(.start(minutes: 30), from: 0)
        let job = try XCTUnwrap(rules.jobs[1])
        let target = job.target
        act(.claim, from: 1)
        let question = try XCTUnwrap(rules.view(for: target).questions.first)
        act(.answer(claim: question.id, yes: false), from: target)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        XCTAssertEqual(rules.jobs[1]?.id, job.id, "a no keeps the same mission")
        XCTAssertEqual(rules.jobs[1]?.known, true)
        let bo = rules.view(for: 1)
        XCTAssertEqual(bo.note?.kind, .no)
        XCTAssertGreaterThan(bo.claimWait, MissionsRules.retrySeconds - 5)
        act(.claim, from: 1)
        XCTAssertTrue(rules.claims.isEmpty, "the same mission waits before it can be claimed again")

        // The target has read it now, so calling Busted! on it does not count, and costs nothing.
        act(.bust(1), from: target)
        XCTAssertEqual(rules.scores[target], 0)
        XCTAssertEqual(rules.view(for: target).note?.kind, .known)
        XCTAssertEqual(rules.view(for: target).bustWait, 0)
        XCTAssertEqual(rules.jobs[1]?.id, job.id)

        // A claim can be taken back before it is answered.
        let agent = try XCTUnwrap((0..<3).first { $0 != 1 })
        act(.claim, from: agent)
        XCTAssertEqual(rules.claims.count, 1)
        act(.withdraw, from: agent)
        XCTAssertTrue(rules.claims.isEmpty)
        XCTAssertFalse(rules.view(for: agent).claiming)
    }

    func testMissionsBustedScoresARightCallAndLocksAWrongOne() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        let names = ["Ann", "Bo", "Cy", "Di"]
        let rules = try XCTUnwrap(MissionsRules(players: names, file: file, settings: PartySettings()))
        func act(_ action: MissionsRules.Action, from seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        act(.start(minutes: 10), from: 0)

        // Bo guesses wrong: no points, and Busted! is locked even for the right name.
        let sneakOnBo = try XCTUnwrap((0..<4).first { rules.jobs[$0]?.target == 1 })
        let innocent = try XCTUnwrap((0..<4).first { $0 != 1 && $0 != sneakOnBo })
        let boSneakJob = try XCTUnwrap(rules.jobs[sneakOnBo])
        act(.bust(innocent), from: 1)
        XCTAssertEqual(rules.scores[1], 0)
        XCTAssertEqual(rules.view(for: 1).note?.kind, .missed)
        XCTAssertGreaterThan(rules.view(for: 1).bustWait, MissionsRules.bustSeconds - 5)
        act(.bust(sneakOnBo), from: 1)
        XCTAssertEqual(rules.scores[1], 0)
        XCTAssertEqual(rules.jobs[sneakOnBo]?.id, boSneakJob.id)

        // Cy guesses right: a point, the sneak's mission is shown and swapped for a fresh one.
        let sneakOnCy = try XCTUnwrap((0..<4).first { rules.jobs[$0]?.target == 2 })
        let caught = try XCTUnwrap(rules.jobs[sneakOnCy])
        let text = caught.line.replacingOccurrences(of: "{target}", with: "Cy")
        act(.bust(sneakOnCy), from: 2)
        XCTAssertEqual(rules.scores[2], MissionsRules.bustPoints)
        XCTAssertEqual(rules.busts[2], 1)
        XCTAssertNotEqual(rules.jobs[sneakOnCy]?.id, caught.id)
        XCTAssertEqual(rules.view(for: 2).note?.kind, .caught)
        XCTAssertEqual(rules.view(for: sneakOnCy).note?.kind, .busted)
        XCTAssertEqual(rules.view(for: sneakOnCy).note?.mission, text)
        let report = try XCTUnwrap(rules.view(for: 3).feed.first)
        XCTAssertTrue(report.busted)
        XCTAssertEqual(report.agent, names[sneakOnCy])
        XCTAssertEqual(report.target, "Cy")
        XCTAssertEqual(report.mission, text)

        // Somebody with a claim to answer answers it before calling Busted!.
        let sneakOnDi = try XCTUnwrap((0..<4).first { rules.jobs[$0]?.target == 3 })
        act(.claim, from: sneakOnDi)
        XCTAssertTrue(rules.isWaiting(for: 3))
        act(.bust(sneakOnDi), from: 3)
        XCTAssertEqual(rules.scores[3], 0)
        XCTAssertEqual(rules.claims.count, 1)
    }

    func testMissionsTheGameClockEndsTheGame() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        let rules = try XCTUnwrap(MissionsRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings()))
        func act(_ action: MissionsRules.Action, from seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        act(.start(minutes: 10), from: 0)
        // Time called early starts the host's clock again for whatever is left.
        let first = rules.clock
        act(.timeUp(clock: first), from: 0)
        XCTAssertEqual(rules.phase, .play)
        XCTAssertEqual(rules.clock, first + 1)
        act(.timeUp(clock: rules.clock), from: 1)
        XCTAssertEqual(rules.phase, .play, "only the host calls time")
        // A second before the end: the old clock is ignored, the running one calls time.
        rules.deadline = PartyClock.now().addingTimeInterval(1)
        act(.timeUp(clock: first), from: 0)
        XCTAssertEqual(rules.phase, .play)
        act(.timeUp(clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.canFinish)
        XCTAssertEqual(rules.view(for: 0).secrets.count, 3, "the end shows what everyone was up to")

        // Another game: any tap after the end closes it too, and the host can end it early.
        act(.again, from: 1)
        XCTAssertEqual(rules.phase, .over)
        act(.again, from: 0)
        XCTAssertEqual(rules.phase, .setup)
        act(.start(minutes: 20), from: 0)
        XCTAssertEqual(rules.phase, .play)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        XCTAssertEqual(rules.view(for: 0).game, 2)
        rules.deadline = PartyClock.now().addingTimeInterval(-1)
        act(.claim, from: 1)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertTrue(rules.claims.isEmpty)
        act(.again, from: 0)
        act(.start(minutes: 10), from: 0)
        act(.end, from: 2)
        XCTAssertEqual(rules.phase, .play, "only the host ends it")
        act(.end, from: 0)
        XCTAssertEqual(rules.phase, .over)
    }

    func testMissionsSecretsStayOnTheirOwnPhone() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        let names = (0..<8).map { "P\($0)" }
        let rules = try XCTUnwrap(MissionsRules(players: names, file: file, settings: PartySettings()))
        func act(_ action: MissionsRules.Action, from seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        func seen(_ seat: Int) -> String {
            String(decoding: rules.viewData(for: seat), as: UTF8.self)
        }
        act(.start(minutes: 10), from: 0)
        let everyone = [PartySeat.table] + Array(0..<8)
        for seat in 0..<8 {
            let mission = try XCTUnwrap(rules.view(for: seat).mission)
            XCTAssertTrue(seen(seat).contains(mission))
            for other in everyone where other != seat {
                XCTAssertFalse(seen(other).contains(mission), "seat \(other) can read seat \(seat)'s mission")
            }
        }
        let table = rules.view(for: PartySeat.table)
        XCTAssertNil(table.mission)
        XCTAssertNil(table.target)
        XCTAssertTrue(table.questions.isEmpty)
        XCTAssertNil(table.note)

        // A claim shows the mission to its target, and to nobody else.
        let mission = try XCTUnwrap(rules.view(for: 0).mission)
        let target = try XCTUnwrap(rules.jobs[0]?.target)
        act(.claim, from: 0)
        XCTAssertTrue(seen(target).contains(mission))
        for other in everyone where other != 0 && other != target {
            XCTAssertFalse(seen(other).contains(mission))
        }
        // A no keeps it between the two of them.
        let question = try XCTUnwrap(rules.view(for: target).questions.first)
        act(.answer(claim: question.id, yes: false), from: target)
        for other in everyone where other != 0 {
            XCTAssertFalse(seen(other).contains(mission))
        }
    }

    func testMissionsNeedsEveryoneOnTheirOwnPhone() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        let names = ["Ann", "Bo", "Cy", "Di"]
        XCTAssertNil(MissionsRules(players: names, file: file, settings: PartySettings(onePhone: true)),
                     "one phone passed around can't keep everyone's mission secret")
        XCTAssertNotNil(MissionsRules(players: names, file: file, settings: PartySettings()))
        XCTAssertNil(MissionsRules(players: ["Ann", "Bo"], file: file, settings: PartySettings()))
        XCTAssertNil(MissionsRules(players: names, file: nil, settings: PartySettings()))
        let thin = MissionsFile(missions: (0..<10).map { "Thin \($0) on {target}" })
        XCTAssertNil(MissionsRules(players: names, file: thin, settings: PartySettings()))
        let nameless = MissionsFile(missions: (0..<40).map { "No name here \($0)" })
        XCTAssertNil(MissionsRules(players: names, file: nameless, settings: PartySettings()), "a mission without {target} is never dealt")
    }

    func testMissionsADroppedPlayerHoldsNothingUp() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        let names = ["Ann", "Bo", "Cy", "Di", "Eve"]
        let rules = try XCTUnwrap(MissionsRules(players: names, file: file, settings: PartySettings()))
        func act(_ action: MissionsRules.Action, from seat: Int) {
            rules.perform(PartyCoder.encode(action), from: seat)
        }
        act(.start(minutes: 10), from: 0)
        let sneak = try XCTUnwrap((0..<5).first { rules.jobs[$0]?.target == 2 })
        act(.claim, from: sneak)
        XCTAssertTrue(rules.isWaiting(for: 2))
        // Cy's phone drops before answering: the claim goes, and nobody is left chasing Cy.
        rules.setAway(2, true)
        XCTAssertFalse(rules.isWaiting(for: 2))
        XCTAssertTrue(rules.claims.isEmpty)
        for seat in [0, 1, 3, 4] {
            let aimed = try XCTUnwrap(rules.jobs[seat]?.target)
            XCTAssertNotEqual(aimed, 2)
            XCTAssertNotEqual(aimed, seat)
        }
        XCTAssertEqual(rules.view(for: sneak).note?.kind, .gone)
        XCTAssertFalse(rules.view(for: sneak).claiming)
        // The rest play on.
        act(.claim, from: sneak)
        XCTAssertEqual(rules.claims.count, 1)
        // Cy comes back and plays again with a mission of their own.
        rules.setAway(2, false)
        let cy = try XCTUnwrap(rules.jobs[2])
        XCTAssertNotEqual(cy.target, 2)
        XCTAssertNotNil(rules.view(for: 2).mission)
        // Somebody walking in mid game is dealt in at once.
        XCTAssertTrue(rules.admit("Flo"))
        let flo = try XCTUnwrap(rules.jobs[5])
        XCTAssertNotEqual(flo.target, 5)
        XCTAssertEqual(rules.view(for: 5).players.count, 6)
        rules.finishNow()
        XCTAssertFalse(rules.admit("Gus"))
    }

    func testMissionsBotsPlayThreeAndTwentyToTheEnd() throws {
        PartyMemory.forget(.missions)
        // Forty made up missions, each one different, so a test can look for one by its words.
        let file = MissionsFile(missions: (0..<40).map { "Mission number \($0) on {target}." })
        for count in [3, 20] {
            let names = (0..<count).map { "Agent \($0)" }
            let rules = try XCTUnwrap(MissionsRules(players: names, file: file, settings: PartySettings()))
            func act(_ action: MissionsRules.Action, from seat: Int) {
                rules.perform(PartyCoder.encode(action), from: seat)
            }
            act(.start(minutes: 10), from: 0)
            for _ in 0..<150 {
                for seat in 0..<count {
                    if let action = MissionsRules.bot(rules.view(for: seat)) {
                        act(action, from: seat)
                    }
                }
                // Everyone always has a mission on somebody else.
                var aimed: [Int: Int] = [:]
                for seat in 0..<count {
                    let job = try XCTUnwrap(rules.jobs[seat])
                    XCTAssertNotEqual(job.target, seat)
                    aimed[job.target, default: 0] += 1
                }
                if count >= 4 {
                    // Nobody has the room after them: at most two sneaks on anyone.
                    XCTAssertLessThanOrEqual(aimed.values.max() ?? 0, 2)
                }
            }
            XCTAssertEqual(rules.phase, .play)
            if count == 20 {
                XCTAssertGreaterThan(rules.done.reduce(0, +), 0, "the bots pull off missions")
            }
            act(.end, from: 0)
            XCTAssertEqual(rules.phase, .over)
            XCTAssertNil(MissionsRules.bot(rules.view(for: 1)))
            let end = rules.view(for: 0)
            XCTAssertEqual(end.scores.count, count)
            XCTAssertEqual(rules.scores.reduce(0, +),
                           rules.done.reduce(0, +) * MissionsRules.donePoints + rules.busts.reduce(0, +) * MissionsRules.bustPoints)
            XCTAssertEqual(end.secrets.count, min(count, MissionsRules.secretsShown))
            XCTAssertEqual(end.unrevealed, max(0, count - MissionsRules.secretsShown))
            XCTAssertLessThanOrEqual(end.feed.count, MissionsRules.feedSize)
            if count == 20 {
                XCTAssertNotNil(end.topAgent)
            }
        }
    }

    func testMissionsContentFileLoads() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("missions", as: MissionsFile.self))
        XCTAssertGreaterThanOrEqual(file.missions.count, 120)
        XCTAssertGreaterThanOrEqual(file.wild?.count ?? 0, 25)
        let all = file.missions + (file.wild ?? [])
        XCTAssertEqual(Set(all).count, all.count, "no mission twice")
        for line in all {
            XCTAssertTrue(line.contains("{target}"), line)
            XCTAssertFalse(line.contains("\u{2014}") || line.contains("\u{2013}"), line)
        }
        PartyMemory.forget(.missions)
        let names = (0..<24).map { "P\($0)" }
        XCTAssertNotNil(MissionsRules(players: names, file: file, settings: PartySettings()))
        XCTAssertNotNil(MissionsRules(players: names, file: file, settings: PartySettings(wild: 1)), "an all wild night still has enough")
    }
}

/// OneClue: one of the new games for big rooms.
final class OneClueGameTests: XCTestCase {
    // MARK: One Clue

    /// Ten words whose names never turn up inside the clues the tests write by hand.
    private func oneClueFile() -> OneClueFile {
        OneClueFile(words: [
            OneClueWord(word: "pizza", hints: ["cheese", "slice", "oven", "italy", "delivery"]),
            OneClueWord(word: "guitar", hints: ["strings", "rock", "strum", "band", "acoustic"]),
            OneClueWord(word: "penguin", hints: ["tuxedo", "ice", "waddle", "antarctica", "bird"]),
            OneClueWord(word: "volcano", hints: ["lava", "eruption", "mountain", "magma", "hot"]),
            OneClueWord(word: "pickle", hints: ["cucumber", "jar", "dill", "sour", "brine"]),
            OneClueWord(word: "rocket", hints: ["space", "launch", "fuel", "moon"]),
            OneClueWord(word: "castle", hints: ["king", "tower", "moat", "knight", "princess"]),
            OneClueWord(word: "sunflower", hints: ["yellow", "seeds", "petals", "tall", "field"]),
            OneClueWord(word: "dragon", hints: ["fire", "wings", "scales", "knight"]),
            OneClueWord(word: "tornado", hints: ["twister", "wind", "spin", "storm", "kansas"]),
        ])
    }

    private func oneClueView(_ rules: OneClueRules, _ seat: Int) throws -> OneClueRules.View {
        try XCTUnwrap(PartyCoder.decode(OneClueRules.View.self, rules.viewData(for: seat)))
    }

    private func oneClueAct(_ rules: OneClueRules, _ action: OneClueRules.Action, _ seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    /// Plays a whole game with pretend players. The host only taps the host buttons.
    private func oneClueRunBots(_ rules: OneClueRules) throws -> OneClueRules.View {
        for _ in 0..<3000 {
            let host = try oneClueView(rules, 0)
            if host.phase == .over { return host }
            var acted = false
            for seat in 0..<rules.players.count {
                let view = try oneClueView(rules, seat)
                if let action = OneClueRules.bot(view) {
                    oneClueAct(rules, action, seat)
                    acted = true
                }
            }
            if !acted {
                let now = try oneClueView(rules, 0)
                if now.phase == .result {
                    oneClueAct(rules, .next, 0)
                } else if now.canSkip {
                    oneClueAct(rules, .skipWaiting(step: now.step), 0)
                }
            }
        }
        XCTFail("One Clue never reached the final scores")
        return try oneClueView(rules, 0)
    }

    func testOneClueCluesAndGuesses() {
        XCTAssertNil(OneClueRules.problem("cheese", word: "pizza"))
        XCTAssertNil(OneClueRules.problem("  Cheese ", word: "pizza"))
        XCTAssertEqual(OneClueRules.problem("   ", word: "pizza"), .empty)
        XCTAssertEqual(OneClueRules.problem("!!", word: "pizza"), .empty)
        XCTAssertEqual(OneClueRules.problem("hot cheese", word: "pizza"), .spaces)
        XCTAssertEqual(OneClueRules.problem("PIZZA", word: "pizza"), .theWord)
        XCTAssertEqual(OneClueRules.problem("Pizzas", word: "pizza"), .theWord)
        XCTAssertEqual(OneClueRules.problem("pizzaman", word: "pizza"), .theWord)
        XCTAssertEqual(OneClueRules.problem("berries", word: "berry"), .theWord)
        XCTAssertEqual(OneClueRules.problem(String(repeating: "a", count: 30), word: "pizza"), .tooLong)
        XCTAssertTrue(OneClueRules.twins("cheese", "cheeses"))
        XCTAssertTrue(OneClueRules.twins("box", "boxes"))
        XCTAssertTrue(OneClueRules.twins("berry", "berries"))
        XCTAssertFalse(OneClueRules.twins("cheese", "cheddar"))
        XCTAssertTrue(OneClueRules.right("Pizza!", "pizza"))
        XCTAssertTrue(OneClueRules.right("the pizzas", "pizza"))
        XCTAssertFalse(OneClueRules.right("pasta", "pizza"))
        XCTAssertFalse(OneClueRules.right("", "pizza"))
        XCTAssertEqual(OneClueRules.rounds(players: 3), 3)
        XCTAssertEqual(OneClueRules.rounds(players: 8), 8)
        XCTAssertEqual(OneClueRules.rounds(players: 24), 8)
    }

    func testOneClueScoring() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let rules = try XCTUnwrap(OneClueRules(players: ["Ann", "Bo", "Cy", "Dee", "Eve"], file: oneClueFile(), settings: PartySettings()))
        var table = try oneClueView(rules, PartySeat.table)
        XCTAssertEqual(table.phase, .clue)
        XCTAssertEqual(table.rounds, 5)
        let guesser = table.guesserSeat
        let writers = (0..<5).filter { $0 != guesser }
        let word = try XCTUnwrap(try oneClueView(rules, writers[0]).word)

        // Clues that break the rules are refused.
        oneClueAct(rules, .clue("two words"), writers[0])
        oneClueAct(rules, .clue(word.uppercased()), writers[0])
        oneClueAct(rules, .clue(word + "s"), writers[0])
        XCTAssertNil(try oneClueView(rules, writers[0]).myClue)
        // The Guesser can't write one.
        oneClueAct(rules, .clue("hello"), guesser)
        XCTAssertNil(try oneClueView(rules, guesser).myClue)

        // Two people wrote the same clue, give or take a capital and a plural: both are wiped.
        oneClueAct(rules, .clue("Orbit"), writers[0])
        oneClueAct(rules, .clue("orbits"), writers[1])
        oneClueAct(rules, .clue("velvet"), writers[2])
        XCTAssertEqual(try oneClueView(rules, guesser).phase, .clue)
        oneClueAct(rules, .clue("lantern"), writers[3])
        let guessing = try oneClueView(rules, guesser)
        XCTAssertEqual(guessing.phase, .guess)
        XCTAssertEqual(guessing.survivors.map(\.text), ["lantern", "velvet"])
        XCTAssertTrue(guessing.wiped.isEmpty)
        XCTAssertEqual(guessing.wipedCount, 2)
        XCTAssertNil(guessing.word)
        let wipedWriter = try oneClueView(rules, writers[0])
        XCTAssertEqual(wipedWriter.wiped.first?.names.count, 2)
        XCTAssertTrue(wipedWriter.myClueWiped)
        XCTAssertFalse(try oneClueView(rules, writers[2]).myClueWiped)

        // Only the Guesser guesses. A little word and capitals don't matter.
        oneClueAct(rules, .guess(word), writers[0])
        XCTAssertEqual(try oneClueView(rules, guesser).phase, .guess)
        oneClueAct(rules, .guess("A " + word.uppercased()), guesser)
        let result = try oneClueView(rules, PartySeat.table)
        XCTAssertEqual(result.phase, .result)
        XCTAssertEqual(result.outcome, .right)
        XCTAssertEqual(result.word, word)
        XCTAssertEqual(result.roomScore, 1)
        XCTAssertEqual(result.wiped.count, 1)
        XCTAssertEqual(rules.scores[guesser], 1)
        XCTAssertEqual(rules.scores[writers[0]], 0)
        XCTAssertEqual(rules.scores[writers[1]], 0)
        XCTAssertEqual(rules.scores[writers[2]], 1)
        XCTAssertEqual(rules.scores[writers[3]], 1)
        XCTAssertEqual(try oneClueView(rules, writers[2]).gain, 1)
        // A right guess can't be counted again.
        oneClueAct(rules, .countIt, 0)
        XCTAssertEqual(rules.roomScore, 1)

        // Round two: a miss that the host counts as right.
        oneClueAct(rules, .next, 0)
        table = try oneClueView(rules, PartySeat.table)
        XCTAssertEqual(table.round, 2)
        let second = table.guesserSeat
        XCTAssertNotEqual(second, guesser)
        let others = (0..<5).filter { $0 != second }
        for (index, seat) in others.enumerated() {
            oneClueAct(rules, .clue(["alpha", "bravo", "charlie", "delta"][index]), seat)
        }
        oneClueAct(rules, .guess("zzzz"), second)
        XCTAssertEqual(try oneClueView(rules, 0).outcome, .wrong)
        XCTAssertEqual(rules.roomScore, 1)
        let before = rules.scores
        // Only the host can count it.
        oneClueAct(rules, .countIt, 1)
        XCTAssertEqual(rules.roomScore, 1)
        oneClueAct(rules, .countIt, 0)
        let counted = try oneClueView(rules, 0)
        XCTAssertEqual(counted.outcome, .right)
        XCTAssertTrue(counted.counted)
        XCTAssertEqual(rules.roomScore, 2)
        XCTAssertEqual(rules.scores[second], before[second] + 1)
        for seat in others {
            XCTAssertEqual(rules.scores[seat], before[seat] + 1)
        }
        oneClueAct(rules, .countIt, 0)
        XCTAssertEqual(rules.roomScore, 2)

        // Round three: a pass scores nothing and costs nothing.
        oneClueAct(rules, .next, 0)
        let third = try oneClueView(rules, PartySeat.table).guesserSeat
        XCTAssertFalse([guesser, second].contains(third))
        let kept = rules.scores
        for seat in 0..<5 where seat != third {
            oneClueAct(rules, .clue("echo" + String(seat)), seat)
        }
        oneClueAct(rules, .pass, third)
        XCTAssertEqual(try oneClueView(rules, PartySeat.table).outcome, .pass)
        XCTAssertEqual(rules.scores, kept)
        XCTAssertEqual(rules.roomScore, 2)
    }

    func testOneClueSecretsStayHidden() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let rules = try XCTUnwrap(OneClueRules(players: ["Ann", "Bo", "Cy", "Dee"], file: oneClueFile(), settings: PartySettings()))
        let guesser = try oneClueView(rules, PartySeat.table).guesserSeat
        let writers = (0..<4).filter { $0 != guesser }
        let word = try XCTUnwrap(try oneClueView(rules, writers[0]).word)
        func seen(_ seat: Int) -> String {
            (String(data: rules.viewData(for: seat), encoding: .utf8) ?? "").lowercased()
        }
        // While the clues are written, only the writers have the word or its clues.
        XCTAssertFalse(seen(guesser).contains(word))
        XCTAssertFalse(seen(PartySeat.table).contains(word))
        XCTAssertTrue(seen(writers[0]).contains(word))
        XCTAssertTrue(try oneClueView(rules, guesser).hints.isEmpty)
        XCTAssertTrue(try oneClueView(rules, PartySeat.table).hints.isEmpty)

        oneClueAct(rules, .clue("marble"), writers[0])
        oneClueAct(rules, .clue("Marble"), writers[1])
        oneClueAct(rules, .clue("violin"), writers[2])
        XCTAssertEqual(try oneClueView(rules, guesser).phase, .guess)
        // The Guesser and the shared screen see the clue that survived, never the wiped one or the word.
        for seat in [guesser, PartySeat.table] {
            XCTAssertFalse(seen(seat).contains("marble"))
            XCTAssertFalse(seen(seat).contains(word))
            XCTAssertTrue(seen(seat).contains("violin"))
        }
        XCTAssertTrue(seen(writers[2]).contains("marble"))

        // Once the guess is in, everyone sees everything.
        oneClueAct(rules, .pass, guesser)
        XCTAssertTrue(seen(guesser).contains(word))
        XCTAssertTrue(seen(PartySeat.table).contains("marble"))
    }

    func testOneClueOnePhone() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let rules = try XCTUnwrap(OneClueRules(players: ["Ann", "Bo", "Cy"], file: oneClueFile(), settings: PartySettings(onePhone: true)))
        let table = try oneClueView(rules, PartySeat.table)
        XCTAssertEqual(table.timeLimit, 0)
        XCTAssertNil(table.word)
        let guesser = table.guesserSeat
        let writers = (0..<3).filter { $0 != guesser }
        // The phone goes to the writers first, never to the Guesser.
        XCTAssertFalse(rules.isWaiting(for: guesser))
        for seat in writers {
            XCTAssertTrue(rules.isWaiting(for: seat))
            XCTAssertFalse(rules.stepTitle(for: seat).isEmpty)
        }
        oneClueAct(rules, .clue("marble"), writers[0])
        XCTAssertFalse(rules.isWaiting(for: writers[0]))
        XCTAssertFalse(rules.isWaiting(for: guesser))
        oneClueAct(rules, .clue("violin"), writers[1])
        // Then only the Guesser gets it.
        XCTAssertTrue(rules.isWaiting(for: guesser))
        for seat in writers {
            XCTAssertFalse(rules.isWaiting(for: seat))
        }
        let shared = try oneClueView(rules, PartySeat.table)
        XCTAssertEqual(shared.phase, .guess)
        XCTAssertNil(shared.word)
        XCTAssertTrue(shared.wiped.isEmpty)
        // No clocks on one phone: a time up changes nothing.
        oneClueAct(rules, .timeUp(step: shared.step, clock: shared.clock), PartySeat.table)
        XCTAssertEqual(try oneClueView(rules, PartySeat.table).phase, .guess)
        oneClueAct(rules, .guess("nope"), guesser)
        XCTAssertFalse(rules.isWaiting(for: guesser))
        let result = try oneClueView(rules, PartySeat.table)
        XCTAssertEqual(result.phase, .result)
        XCTAssertNotNil(result.word)
        // The shared screen moves the game on.
        oneClueAct(rules, .next, PartySeat.table)
        XCTAssertEqual(try oneClueView(rules, PartySeat.table).round, 2)
    }

    func testOneClueClockAddsTimeThenMovesOn() throws {
        PartyMemory.forget(.oneclue)
        let pace = PartyTimer.pace
        defer {
            PartyTimer.pace = pace
            PartyMemory.forget(.oneclue)
        }
        PartyTimer.pace = 1
        let rules = try XCTUnwrap(OneClueRules(players: ["Ann", "Bo", "Cy", "Dee"], file: oneClueFile(), settings: PartySettings()))
        var view = try oneClueView(rules, 0)
        XCTAssertEqual(view.timeLimit, OneClueRules.clueSeconds)
        // Not a clue in yet: more time instead of an empty round.
        oneClueAct(rules, .timeUp(step: view.step, clock: view.clock), 0)
        view = try oneClueView(rules, 0)
        XCTAssertEqual(view.phase, .clue)
        XCTAssertEqual(view.timeLimit, OneClueRules.extraSeconds)
        // A clock from before is ignored, and so is one sent by a guest.
        oneClueAct(rules, .timeUp(step: view.step, clock: view.clock - 1), 0)
        oneClueAct(rules, .timeUp(step: view.step, clock: view.clock), 1)
        XCTAssertEqual(try oneClueView(rules, 0).phase, .clue)
        oneClueAct(rules, .timeUp(step: view.step, clock: view.clock), 0)
        view = try oneClueView(rules, 0)
        XCTAssertEqual(view.phase, .guess)
        XCTAssertTrue(view.survivors.isEmpty)
        XCTAssertEqual(view.timeLimit, OneClueRules.guessSeconds)
        // The Guesser ran out of time: a pass.
        oneClueAct(rules, .timeUp(step: view.step, clock: view.clock), 0)
        XCTAssertEqual(try oneClueView(rules, 0).outcome, .pass)
    }

    func testOneClueDroppedPlayersDontBlock() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let rules = try XCTUnwrap(OneClueRules(players: ["Ann", "Bo", "Cy", "Dee"], file: oneClueFile(), settings: PartySettings()))
        let guesser = try oneClueView(rules, PartySeat.table).guesserSeat
        let writers = (0..<4).filter { $0 != guesser }
        rules.setAway(writers[2], true)
        oneClueAct(rules, .clue("marble"), writers[0])
        XCTAssertEqual(try oneClueView(rules, 0).phase, .clue)
        oneClueAct(rules, .clue("violin"), writers[1])
        XCTAssertEqual(try oneClueView(rules, 0).phase, .guess)
        // The Guesser's phone drops: the round is a pass and nobody waits.
        rules.setAway(guesser, true)
        let result = try oneClueView(rules, 0)
        XCTAssertEqual(result.phase, .result)
        XCTAssertEqual(result.outcome, .pass)
        // Nobody who is away is the next Guesser.
        oneClueAct(rules, .next, 0)
        let next = try oneClueView(rules, 0)
        XCTAssertFalse([guesser, writers[2]].contains(next.guesserSeat))
        // The host can't skip ahead before a single clue is in.
        oneClueAct(rules, .skipWaiting(step: next.step), 0)
        XCTAssertEqual(try oneClueView(rules, 0).phase, .clue)
        let lone = try XCTUnwrap([writers[0], writers[1]].first { $0 != next.guesserSeat })
        oneClueAct(rules, .clue("marble"), lone)
        XCTAssertEqual(try oneClueView(rules, 0).phase, .guess)
    }

    func testOneClueLatecomerWritesClues() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let rules = try XCTUnwrap(OneClueRules(players: ["Ann", "Bo", "Cy"], file: oneClueFile(), settings: PartySettings()))
        XCTAssertTrue(rules.admit("Zed"))
        let zed = try oneClueView(rules, 3)
        XCTAssertNotNil(zed.word)
        XCTAssertEqual(zed.scores.count, 4)
        XCTAssertTrue(rules.isWaiting(for: 3))
        // Finishing early ends on the final scores, with the unfinished round left out.
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        let end = try oneClueView(rules, 0)
        XCTAssertEqual(end.phase, .over)
        XCTAssertEqual(end.played, 0)
        XCTAssertFalse(rules.admit("Late"))
    }

    func testOneClueThreePlayerBotGame() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let rules = try XCTUnwrap(OneClueRules(players: ["Ann", "Bo", "Cy"], file: oneClueFile(), settings: PartySettings()))
        let end = try oneClueRunBots(rules)
        XCTAssertEqual(end.phase, .over)
        XCTAssertEqual(end.played, 3)
        XCTAssertEqual(end.history.count, 3)
        // Everyone took a turn as the Guesser.
        XCTAssertEqual(Set(end.history.map(\.guesser)), Set(["Ann", "Bo", "Cy"]))
        XCTAssertEqual(end.scores.count, 3)
        XCTAssertLessThanOrEqual(end.roomScore, 3)
        // Play again starts from nothing.
        oneClueAct(rules, .again, 0)
        let again = try oneClueView(rules, 0)
        XCTAssertEqual(again.phase, .clue)
        XCTAssertEqual(again.round, 1)
        XCTAssertEqual(again.roomScore, 0)
        XCTAssertTrue(again.scores.allSatisfy { $0.score == 0 })
    }

    func testOneClueTwentyPlayerBotGame() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let names = (1...20).map { "Player " + String($0) }
        let rules = try XCTUnwrap(OneClueRules(players: names, file: oneClueFile(), settings: PartySettings()))
        XCTAssertEqual(try oneClueView(rules, 0).rounds, 8)
        let end = try oneClueRunBots(rules)
        XCTAssertEqual(end.phase, .over)
        XCTAssertEqual(end.played, 8)
        // Eight different Guessers.
        XCTAssertEqual(Set(end.history.map(\.guesser)).count, 8)
        XCTAssertEqual(end.scores.count, 20)
        XCTAssertLessThanOrEqual(end.roomScore, 8)
    }

    func testOneClueContentLoads() throws {
        PartyMemory.forget(.oneclue)
        defer { PartyMemory.forget(.oneclue) }
        let file = try XCTUnwrap(ContentStore.shared.partyFile("oneclue", as: OneClueFile.self))
        XCTAssertGreaterThanOrEqual(file.words.count, 240)
        XCTAssertGreaterThanOrEqual(file.wild?.count ?? 0, 35)
        let all = file.words + (file.wild ?? [])
        XCTAssertEqual(Set(all.map { $0.word }).count, all.count)
        for entry in all {
            let hints = entry.hints ?? []
            XCTAssertTrue((4...6).contains(hints.count), entry.word)
            for hint in hints {
                // Every clue a pretend player writes is one the game accepts.
                XCTAssertNil(OneClueRules.problem(hint, word: entry.word), entry.word + ": " + hint)
            }
        }
        // A pretend Guesser can work a word out from its clues.
        XCTAssertEqual(OneClueRules.bestGuess(["cheese", "slice", "delivery"]), "pizza")
        XCTAssertNil(OneClueRules.bestGuess(["qwertyuiop"]))
        XCTAssertNotNil(OneClueRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings()))
        XCTAssertNotNil(OneClueRules(players: ["Ann", "Bo", "Cy"], file: file, settings: PartySettings(wild: 1)))
        XCTAssertNil(OneClueRules(players: ["Ann", "Bo"], file: file, settings: PartySettings()))
        XCTAssertNil(OneClueRules(players: ["Ann", "Bo", "Cy"], file: nil, settings: PartySettings()))
        XCTAssertNil(OneClueRules(players: ["Ann", "Bo", "Cy"], file: OneClueFile(words: [OneClueWord(word: "pizza", hints: ["cheese"])]), settings: PartySettings()))
    }
}
