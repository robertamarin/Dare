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
        XCTAssertEqual(rules.scores[faker], 2)

        // A caught Faker who guesses the word scores one.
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
        let before = second == faker ? 2 : 0
        XCTAssertEqual(rules.scores[second], before + 1)
    }

    func testBlendInDoesNotWaitForAPhoneThatLeft() throws {
        let rules = try XCTUnwrap(BlendRules(players: ["Ann", "Bo", "Cy"], topics: topics))
        act(rules, BlendRules.Action.seen, from: 0)
        act(rules, BlendRules.Action.seen, from: 1)
        XCTAssertEqual(rules.phase, .reveal)
        rules.setAway(2, true)
        XCTAssertEqual(rules.phase, .clues)
        XCTAssertFalse(rules.isWaiting(for: 2))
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
        XCTAssertEqual(answered, 6, "two rounds of three answers")
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores.reduce(0, +), 12)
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
        // The caught one scores nothing, the one who slipped by scores two,
        // and second's vote for a fellow Imposter does not count as a find.
        XCTAssertEqual(seven.scores[first], 0)
        XCTAssertEqual(seven.scores[second], 2)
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
        XCTAssertEqual(rules.scores, [100, 60, 0])
        let view = rules.view(for: 0)
        XCTAssertEqual(view.closest, "Ann")
        XCTAssertEqual(view.best, [0])
        XCTAssertEqual(view.dots.count, 3)
        // 20 and 80 sit the same distance out, so neither is on their own.
        XCTAssertNil(view.outlier)
        var asked = [view.scale.q]
        for _ in 0..<4 {
            act(rules, VibeRules.Action.next, from: 0)
            asked.append(rules.view(for: 0).scale.q)
            for seat in 0..<3 {
                act(rules, VibeRules.Action.answer(me: 50, guess: 50), from: seat)
            }
            // Everyone in the same spot: nobody is an outlier, and the best guess is shared.
            let same = rules.view(for: 0)
            XCTAssertNil(same.outlier)
            XCTAssertEqual(same.closest, "Ann & Bo & Cy")
            XCTAssertEqual(same.best, [0, 1, 2])
        }
        act(rules, VibeRules.Action.next, from: 0)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [500, 460, 400])
        // A second game starts on a question the first one didn't ask.
        XCTAssertEqual(Set(asked).count, 5)
        act(rules, VibeRules.Action.again, from: 0)
        XCTAssertEqual(rules.round, 1)
        XCTAssertFalse(asked.contains(rules.view(for: 0).scale.q))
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
            XCTAssertEqual(rules.view(for: 0).statements[lie], "\(writer) " + ["one", "two", "three"][writer])
            XCTAssertTrue(rules.view(for: writer).isMine)
            XCTAssertFalse(rules.isWaiting(for: writer))
            let voters = (0..<3).filter { $0 != writer }
            let before = rules.scores
            act(rules, FibRules.Action.vote(lie, step: rules.step), from: voters[0])
            act(rules, FibRules.Action.vote((lie + 1) % 3, step: rules.step), from: voters[1])
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.scores[voters[0]], before[voters[0]] + 1)
            XCTAssertEqual(rules.scores[writer], before[writer] + 1)
            let reveal = rules.view(for: 0)
            XCTAssertEqual(reveal.finders, [rules.players[voters[0]]])
            XCTAssertEqual(reveal.fooled, 1)
            XCTAssertEqual(reveal.writerPoints, 1)
            act(rules, FibRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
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
            act(rules, FibRules.Action.next, from: PartySeat.table)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [2, 2, 2])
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
        XCTAssertEqual(rules.scores[writer], 2 + FibRules.pokerFaceBonus)
        XCTAssertTrue(rules.view(for: 0).pokerFace)
        XCTAssertEqual(rules.view(for: 0).writerPoints, 2 + FibRules.pokerFaceBonus)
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
                    XCTAssertEqual(rules.scores[team.rawValue], points + 1)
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
        XCTAssertEqual(rules.scores.reduce(0, +), 45)
        XCTAssertEqual(rules.roundScores.map { $0.reduce(0, +) }, [15, 15, 15])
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
        // Cleo turns up mid-game and watches this one.
        room.addBot(BotLink(name: "Cleo", delay: 0))
        XCTAssertEqual(room.players.count, 4)
        let first = try XCTUnwrap(PartyCoder.decode(BuzzRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(first.scores.count, 3)
        room.setForfeit("  Sing the anthem  ")
        XCTAssertEqual(room.forfeit, "Sing the anthem")
        // The room changed, so Play again deals a fresh game with Cleo in it.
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
        XCTAssertEqual(PartyMessage.version, 4)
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
