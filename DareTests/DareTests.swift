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

    /// Plays one night: the Devils pick `victim`, the Angel protects `protect`.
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
                act(rules, NightRules.Action.ack, from: seat)
            default:
                let other = rules.players.indices.first { $0 != seat && rules.alive[$0] } ?? 0
                act(rules, NightRules.Action.pick(other), from: seat)
            }
        }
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
        act(rules, LinksRules.Action.again, from: 0)
        XCTAssertEqual(rules.phase, .clue)
        XCTAssertEqual(rules.turn, .moon)
        XCTAssertNotEqual(rules.captain(of: .sun), sunCaptain)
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
            // Nobody votes for their own answer.
            act(rules, PunchRules.Action.vote(0), from: 0)
            XCTAssertNil(rules.votes[0])
            act(rules, PunchRules.Action.vote(1), from: 0)
            act(rules, PunchRules.Action.vote(1), from: 2)
            act(rules, PunchRules.Action.vote(0), from: 1)
            XCTAssertEqual(rules.phase, .results)
            act(rules, PunchRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
        // Bo: 2 votes and a clean sweep each round, doubled in the last.
        let perRound = 2 * PunchRules.pointsPerVote + PunchRules.sweepBonus
        XCTAssertEqual(rules.scores[1], perRound * 2 + perRound * 2)
        XCTAssertEqual(rules.scores[0], PunchRules.pointsPerVote * 4)
        XCTAssertEqual(rules.scores[2], 0)
        XCTAssertEqual(rules.view(for: 0).scores.first?.name, "Bo")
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
            "buzz.nobody", "buzz.everyone", "buzz.only", "buzz.fastest",
            "blend.escaped", "blend.caught", "blend.stole",
            "night.morning.out", "night.morning.saved", "night.morning.quiet",
            "night.verdict.none", "night.verdict.devil", "night.verdict.wrong",
            "night.over.devils", "night.over.guests", "night.over.crasher",
            "final.tie", "final.blowout", "final.close", "final.last",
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
            XCTAssertFalse(rules.isWaiting(for: author))
            XCTAssertTrue(rules.view(for: author).isMine)
            XCTAssertNil(rules.view(for: author).author)
            let before = rules.scores
            // One right guess and one wrong one.
            let guessers = (0..<3).filter { $0 != author }
            act(rules, WhoSaidRules.Action.guess(author), from: guessers[0])
            act(rules, WhoSaidRules.Action.guess(guessers[0]), from: guessers[1])
            XCTAssertEqual(rules.phase, .reveal)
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
        // Hearts: not for your own, not for what hasn't been shown yet, and a second tap takes it back.
        act(rules, DoodleRules.Action.like(0, 0), from: 0)
        act(rules, DoodleRules.Action.like(2, 0), from: 0)
        XCTAssertEqual(rules.scores, [0, 0, 0])
        act(rules, DoodleRules.Action.like(0, 0), from: 1)
        act(rules, DoodleRules.Action.like(0, 0), from: 2)
        XCTAssertEqual(rules.scores[0], 2)
        act(rules, DoodleRules.Action.like(0, 0), from: 2)
        XCTAssertEqual(rules.scores[0], 1)
        XCTAssertTrue(rules.view(for: 1).shown[0].liked)
        // Three steps per chain, three chains, then the favorites.
        for _ in 0..<9 {
            act(rules, DoodleRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.view(for: 0).scores.first?.name, "Ann")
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
        XCTAssertEqual(view.dots.count, 3)
        for _ in 0..<4 {
            act(rules, VibeRules.Action.next, from: 0)
            for seat in 0..<3 {
                act(rules, VibeRules.Action.answer(me: 50, guess: 50), from: seat)
            }
        }
        act(rules, VibeRules.Action.next, from: 0)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [500, 460, 400])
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
        XCTAssertEqual(rules.view(for: 0).fastest, "Ann")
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
            act(rules, FibRules.Action.vote(lie), from: voters[0])
            act(rules, FibRules.Action.vote((lie + 1) % 3), from: voters[1])
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.scores[voters[0]], before[voters[0]] + 1)
            XCTAssertEqual(rules.scores[writer], before[writer] + 1)
            XCTAssertEqual(rules.view(for: 0).finders, [rules.players[voters[0]]])
            act(rules, FibRules.Action.next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
    }

    func testFoolingEveryoneEarnsAPokerFace() throws {
        let rules = try XCTUnwrap(FibRules(players: ["Ann", "Bo", "Cy"], ideas: ["A", "B", "C"]))
        for seat in 0..<3 {
            act(rules, FibRules.Action.write(["a", "b", "c"], lie: 2), from: seat)
        }
        let writer = rules.order[0]
        let lie = try XCTUnwrap(rules.lieShown)
        for seat in 0..<3 where seat != writer {
            act(rules, FibRules.Action.vote((lie + 1) % 3), from: seat)
        }
        XCTAssertEqual(rules.scores[writer], 2 + FibRules.pokerFaceBonus)
        XCTAssertTrue(rules.view(for: 0).pokerFace)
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
