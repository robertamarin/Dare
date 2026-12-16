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

        model.addPlayer("Ann")
        model.addPlayer("Bo")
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
        model.addPlayer("Ann")
        model.addPlayer("Bo")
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
        model.addPlayer("Ann")
        model.addPlayer("Bo")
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
}
