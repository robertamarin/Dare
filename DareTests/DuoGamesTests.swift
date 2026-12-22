import XCTest
@testable import Dare

/// Snap Race and Four in a Row: the rules of the two one-phone games for two.
final class DuoGamesTests: XCTestCase {
    private func card(_ rank: Int, _ suit: PlayingCard.Suit = .spades) -> PlayingCard {
        PlayingCard(rank: rank, suit: suit)
    }

    /// A hand with these cards and the rest of the slots empty.
    private func hand(_ cards: PlayingCard...) -> [PlayingCard?] {
        let filled: [PlayingCard?] = cards
        return filled + Array(repeating: nil, count: SnapRace.handSize - cards.count)
    }

    // MARK: Snap Race

    func testTheDealGivesEachPlayerFifteenCards() {
        let race = SnapRace()
        for side in 0..<2 {
            XCTAssertEqual(race.left(side), 15)
            XCTAssertEqual(race.hands[side].compactMap { $0 }.count, SnapRace.handSize)
            XCTAssertEqual(race.stocks[side].count, SnapRace.stockSize)
        }
        XCTAssertEqual(race.piles.map(\.count), [1, 1])
        XCTAssertEqual(race.reserve.count, 20)
        let all = race.hands.flatMap { $0.compactMap { $0 } } + race.stocks.flatMap { $0 } + race.piles.flatMap { $0 } + race.reserve
        XCTAssertEqual(Set(all).count, 52)
        XCTAssertNil(race.winner)
    }

    func testNeighborsFitAndKingsMeetAces() {
        XCTAssertTrue(SnapRace.fits(card(5), on: card(6, .hearts)))
        XCTAssertTrue(SnapRace.fits(card(6), on: card(5, .hearts)))
        XCTAssertFalse(SnapRace.fits(card(5), on: card(5, .hearts)))
        XCTAssertFalse(SnapRace.fits(card(5), on: card(7, .hearts)))
        XCTAssertTrue(SnapRace.fits(card(13), on: card(1, .hearts)))
        XCTAssertTrue(SnapRace.fits(card(1), on: card(13, .hearts)))
        XCTAssertFalse(SnapRace.fits(card(12), on: card(1, .hearts)))
    }

    func testPlayingACardRefillsTheSlot() {
        var race = SnapRace(
            hands: [hand(card(5), card(9)), hand(card(2, .hearts))],
            stocks: [[card(12), card(3)], []],
            piles: [[card(6, .hearts)], [card(10, .hearts)]],
            reserve: []
        )
        XCTAssertEqual(race.pile(for: 0, slot: 0), 0)
        XCTAssertEqual(race.pile(for: 0, slot: 1), 1)
        XCTAssertNil(race.pile(for: 0, slot: 2))
        XCTAssertEqual(race.left(0), 4)
        XCTAssertEqual(race.play(0, slot: 0), 0)
        XCTAssertEqual(race.top(0), card(5))
        // The next card of the pile takes the empty slot.
        XCTAssertEqual(race.hands[0][0], card(3))
        XCTAssertEqual(race.stocks[0], [card(12)])
        XCTAssertEqual(race.left(0), 3)
        // A two fits on neither a five nor a ten.
        XCTAssertNil(race.play(1, slot: 0))
        XCTAssertEqual(race.left(1), 1)
        // An empty slot and a slot that is not there play nothing.
        XCTAssertNil(race.play(0, slot: 4))
        XCTAssertNil(race.play(0, slot: 9))
        XCTAssertNil(race.play(2, slot: 0))
    }

    func testACardThatFitsBothPilesGoesOnTheFirst() {
        var race = SnapRace(
            hands: [hand(card(6)), hand(card(11, .hearts))],
            stocks: [[], [card(1, .clubs)]],
            piles: [[card(5, .hearts)], [card(7, .hearts)]],
            reserve: []
        )
        XCTAssertEqual(race.play(0, slot: 0), 0)
        XCTAssertEqual(race.piles[0].count, 2)
        XCTAssertEqual(race.piles[1].count, 1)
    }

    func testTheLastCardWinsTheRace() {
        var race = SnapRace(
            hands: [hand(card(5)), hand(card(9, .hearts))],
            stocks: [[], []],
            piles: [[card(4, .hearts)], [card(1, .hearts)]],
            reserve: [card(2), card(3)]
        )
        XCTAssertNil(race.winner)
        XCTAssertTrue(race.canMove(0))
        XCTAssertFalse(race.canMove(1))
        XCTAssertFalse(race.stuck)
        race.play(0, slot: 0)
        XCTAssertEqual(race.winner, 0)
        XCTAssertNil(race.hands[0][0])
        XCTAssertEqual(race.left(0), 0)
        // Nothing moves once the race is won.
        XCTAssertFalse(race.stuck)
        let before = race
        race.flip()
        XCTAssertEqual(race, before)
    }

    func testStuckPlayersGetAFreshCardOnEachPile() {
        var race = SnapRace(
            hands: [hand(card(5)), hand(card(9, .hearts))],
            stocks: [[], []],
            piles: [[card(1, .hearts), card(2, .hearts)], [card(12, .hearts)]],
            reserve: [card(6, .clubs), card(7, .clubs)]
        )
        XCTAssertTrue(race.stuck)
        race.flip()
        XCTAssertEqual(race.top(0), card(7, .clubs))
        XCTAssertEqual(race.top(1), card(6, .clubs))
        XCTAssertTrue(race.reserve.isEmpty)
        XCTAssertFalse(race.stuck)
        XCTAssertEqual(race.pile(for: 0, slot: 0), 1)
    }

    func testBuriedCardsGoRoundAgainWhenTheFreshOnesRunOut() {
        var race = SnapRace(
            hands: [hand(card(5)), hand(card(9, .hearts))],
            stocks: [[], []],
            piles: [[card(1, .hearts), card(3, .hearts), card(2, .hearts)], [card(11, .hearts), card(12, .hearts)]],
            reserve: []
        )
        race.flip()
        // Three cards were buried: two go onto the piles and one waits.
        XCTAssertEqual(race.reserve.count, 1)
        XCTAssertEqual(race.piles.map(\.count), [2, 2])
        XCTAssertEqual(race.piles[0].first, card(2, .hearts))
        XCTAssertEqual(race.piles[1].first, card(12, .hearts))
        XCTAssertEqual(Set(race.piles.flatMap { $0 } + race.reserve).count, 5)
    }

    func testAnyRaceCanBePlayedToTheEnd() {
        for _ in 0..<30 {
            var race = SnapRace()
            var steps = 0
            while race.winner == nil && steps < 5000 {
                steps += 1
                var moved = false
                for side in 0..<2 {
                    for slot in 0..<SnapRace.handSize {
                        if race.play(side, slot: slot) != nil {
                            moved = true
                        }
                    }
                }
                if !moved && race.winner == nil {
                    XCTAssertTrue(race.stuck)
                    race.flip()
                }
            }
            XCTAssertNotNil(race.winner)
            let all = race.hands.flatMap { $0.compactMap { $0 } } + race.stocks.flatMap { $0 } + race.piles.flatMap { $0 } + race.reserve
            XCTAssertEqual(Set(all).count, 52, "no card is lost or doubled")
        }
    }

    func testATapLandsOnTheCardUnderIt() {
        let layout = SnapLayout(size: CGSize(width: 390, height: 760))
        for side in 0..<2 {
            for slot in 0..<SnapRace.handSize {
                let frame = layout.frame(side: side, slot: slot)
                let hit = layout.slot(at: CGPoint(x: frame.midX, y: frame.midY))
                XCTAssertEqual(hit?.side, side)
                XCTAssertEqual(hit?.slot, slot)
                XCTAssertGreaterThanOrEqual(frame.minX, 0)
                XCTAssertLessThanOrEqual(frame.maxX, 390)
            }
        }
        XCTAssertNil(layout.slot(at: CGPoint(x: 195, y: 380)))
        // Each player counts from their own left.
        XCTAssertLessThan(layout.frame(side: 0, slot: 0).midX, layout.frame(side: 0, slot: 4).midX)
        XCTAssertGreaterThan(layout.frame(side: 1, slot: 0).midX, layout.frame(side: 1, slot: 4).midX)
        // The hands stay clear of the piles in the middle, on a small phone too.
        let small = SnapLayout(size: CGSize(width: 375, height: 600))
        XCTAssertLessThan(small.frame(side: 1, slot: 0).maxY, small.pileCenter(0).y - small.pileWidth / 2 - 40)
        XCTAssertGreaterThan(small.frame(side: 0, slot: 0).minY, small.pileCenter(0).y + small.pileWidth / 2 + 40)
        XCTAssertLessThan(small.pileCenter(0).x, small.pileCenter(1).x)
    }

    func testASnapMatchStartsOnTheIntroAndIgnoresEarlyTaps() {
        let game = SnapGame(names: ["Ann", "Bo"], quick: false)
        XCTAssertEqual(game.phase, .intro)
        XCTAssertEqual(game.toWin, 2)
        XCTAssertEqual(game.wins, [0, 0])
        let before = game.race
        game.tap(side: 0, slot: 0)
        game.tap(side: 1, slot: 3)
        XCTAssertEqual(game.race, before)
        XCTAssertNil(game.winner)
        XCTAssertNil(game.nightResult)
        game.stop()
    }

    // MARK: Four in a Row

    private func play(_ columns: [Int], first: Int = 0) -> FourBoard {
        var board = FourBoard(first: first)
        for column in columns {
            board.drop(column)
        }
        return board
    }

    func testFourUpAColumnWins() {
        var board = play([0, 1, 0, 1, 0, 1])
        XCTAssertNil(board.winner)
        XCTAssertEqual(board.turn, 0)
        XCTAssertEqual(board.drop(0), FourBoard.Cell(column: 0, row: 3))
        XCTAssertEqual(board.winner, 0)
        XCTAssertEqual(Set(board.line), Set((0..<4).map { FourBoard.Cell(column: 0, row: $0) }))
        XCTAssertTrue(board.isOver)
        // Nothing drops after the game is won.
        XCTAssertNil(board.drop(3))
        XCTAssertEqual(board.moves, 7)
    }

    func testFourAcrossWinsForTheSecondPlayerToo() {
        // Blue starts here and lines up the bottom row.
        let board = play([0, 0, 1, 1, 2, 2, 3], first: 1)
        XCTAssertEqual(board.winner, 1)
        XCTAssertEqual(Set(board.line), Set((0..<4).map { FourBoard.Cell(column: $0, row: 0) }))
    }

    func testAWinInTheMiddleOfALineCounts() {
        // Pink holds columns 0, 1 and 3 of the bottom row and fills the gap last.
        let board = play([0, 0, 1, 1, 3, 3, 2])
        XCTAssertEqual(board.winner, 0)
        XCTAssertEqual(board.line.count, 4)
    }

    func testFourOnASlantWinsBothWays() {
        let rising = play([0, 1, 1, 2, 2, 3, 2, 3, 3, 6, 3])
        XCTAssertEqual(rising.winner, 0)
        XCTAssertEqual(Set(rising.line), Set((0..<4).map { FourBoard.Cell(column: $0, row: $0) }))
        let falling = play([6, 5, 5, 4, 4, 3, 4, 3, 3, 0, 3])
        XCTAssertEqual(falling.winner, 0)
        XCTAssertEqual(Set(falling.line), Set((0..<4).map { FourBoard.Cell(column: 6 - $0, row: $0) }))
    }

    func testThreeInALineIsNotEnough() {
        let board = play([0, 6, 1, 6, 2])
        XCTAssertNil(board.winner)
        XCTAssertTrue(board.line.isEmpty)
        XCTAssertEqual(board.turn, 1)
        XCTAssertFalse(board.isOver)
    }

    func testAFullColumnTakesNoMoreDiscs() {
        var board = play([0, 0, 0, 0, 0, 0])
        XCTAssertNil(board.winner)
        XCTAssertFalse(board.canDrop(0))
        XCTAssertTrue(board.canDrop(1))
        XCTAssertNil(board.drop(0))
        // The turn does not pass on a move that did not happen.
        XCTAssertEqual(board.turn, 0)
        XCTAssertEqual(board.moves, 6)
        XCTAssertNil(board.drop(-1))
        XCTAssertNil(board.drop(7))
        XCTAssertEqual(board.owner(0, 0), 0)
        XCTAssertEqual(board.owner(0, 5), 1)
        XCTAssertNil(board.owner(0, 6))
        XCTAssertNil(board.owner(1, 0))
    }

    func testAFullBoardWithNoLineIsADraw() {
        // Three columns that start pink, one disc at the far side to swap the order, three columns
        // that start blue, then the rest of the far column. No line of four anywhere.
        var columns: [Int] = []
        for column in 0..<3 { columns += Array(repeating: column, count: 6) }
        columns.append(6)
        for column in 3..<6 { columns += Array(repeating: column, count: 6) }
        columns += Array(repeating: 6, count: 5)
        let board = play(columns)
        XCTAssertEqual(board.moves, 42)
        XCTAssertTrue(board.isFull)
        XCTAssertNil(board.winner)
        XCTAssertTrue(board.isOver)
        XCTAssertFalse(board.canDrop(3))
    }

    func testTheLoserStartsTheRematch() {
        let game = FourGame(names: ["Ann", "Bo"])
        XCTAssertEqual(game.board.turn, 0)
        for column in [0, 1, 0, 1, 0, 1, 0] {
            game.drop(column)
        }
        XCTAssertEqual(game.winner, 0)
        XCTAssertEqual(game.loser, 1)
        XCTAssertEqual(game.nightResult?.winners, ["Ann"])
        XCTAssertEqual(game.nightResult?.losers, ["Bo"])
        // The board is closed once the game is won.
        game.drop(3)
        XCTAssertEqual(game.board.moves, 7)
        XCTAssertEqual(game.wins, [1, 0])
        game.rematch()
        XCTAssertEqual(game.wins, [1, 0], "the score carries into the rematch")
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.board.moves, 0)
        XCTAssertEqual(game.board.turn, 1)
        XCTAssertNil(game.winner)
        game.stop()
    }

    // MARK: Showdown

    func testTheHigherCardTakesThePrize() {
        var game = Showdown(prizes: [5, 2, 3, 4, 6, 7, 8])
        XCTAssertEqual(game.prize, 5)
        XCTAssertEqual(game.worth, 5)
        let round = game.play(3, 8)
        XCTAssertEqual(round?.winner, 1)
        XCTAssertEqual(round?.worth, 5)
        XCTAssertEqual(game.scores, [0, 5])
        XCTAssertFalse(game.holds(0, 3))
        XCTAssertFalse(game.holds(1, 8))
        XCTAssertTrue(game.holds(0, 8))
        XCTAssertEqual(game.round, 1)
        XCTAssertEqual(game.prize, 2)
        XCTAssertEqual(game.last, round)
    }

    func testATieRollsThePointsIntoTheNextRound() {
        var game = Showdown(prizes: [5, 2, 3, 4, 6, 7, 8])
        let tie = game.play(4, 4)
        XCTAssertNil(tie?.winner)
        XCTAssertEqual(game.scores, [0, 0])
        XCTAssertEqual(game.carried, 5)
        XCTAssertEqual(game.worth, 7, "the next prize and the five left on the table")
        let next = game.play(8, 2)
        XCTAssertEqual(next?.winner, 0)
        XCTAssertEqual(next?.worth, 7)
        XCTAssertEqual(game.scores, [7, 0])
        XCTAssertEqual(game.carried, 0)
    }

    func testACardThatIsGoneCannotBePlayedTwice() {
        var game = Showdown(prizes: [5, 2, 3, 4, 6, 7, 8])
        game.play(8, 2)
        let before = game
        XCTAssertNil(game.play(8, 3), "the eight is already spent")
        XCTAssertNil(game.play(3, 2), "so is the other two")
        XCTAssertNil(game.play(9, 3), "and nobody holds a nine")
        XCTAssertEqual(game, before)
        XCTAssertEqual(game.lowest(0), 2)
        XCTAssertEqual(game.lowest(1), 3)
    }

    func testSevenRoundsEndTheGameAndEveryPointIsCounted() {
        for _ in 0..<40 {
            var game = Showdown()
            XCTAssertEqual(Set(game.prizes), Set(Showdown.ranks))
            let bottom = Showdown.ranks.shuffled()
            let top = Showdown.ranks.shuffled()
            for round in 0..<7 {
                XCTAssertFalse(game.isOver)
                XCTAssertNil(game.winner, "nobody has won before the last prize")
                XCTAssertNotNil(game.play(bottom[round], top[round]))
            }
            XCTAssertTrue(game.isOver)
            XCTAssertNil(game.prize)
            XCTAssertEqual(game.scores[0] + game.scores[1] + game.carried, Showdown.ranks.reduce(0, +))
            if game.scores[0] == game.scores[1] {
                XCTAssertNil(game.winner)
            } else {
                XCTAssertEqual(game.winner, game.scores[0] > game.scores[1] ? 0 : 1)
            }
            XCTAssertNil(game.play(2, 2))
        }
    }

    func testAFingerLandsOnTheShowdownCardUnderIt() {
        for size in [CGSize(width: 393, height: 760), CGSize(width: 320, height: 520), CGSize(width: 1024, height: 1300)] {
            let layout = ShowLayout(size: size)
            for side in 0..<2 {
                for rank in Showdown.ranks {
                    let frame = layout.frame(side: side, rank: rank)
                    XCTAssertGreaterThanOrEqual(frame.minX, 0)
                    XCTAssertLessThanOrEqual(frame.maxX, size.width)
                    let hit = layout.card(at: CGPoint(x: frame.midX, y: frame.midY))
                    XCTAssertEqual(hit?.side, side)
                    XCTAssertEqual(hit?.rank, rank)
                }
            }
            XCTAssertNil(layout.card(at: layout.center), "the prize is nobody's card")
            // Each player reads their own hand low to high from their own left.
            XCTAssertLessThan(layout.frame(side: 0, rank: 2).midX, layout.frame(side: 0, rank: 8).midX)
            XCTAssertGreaterThan(layout.frame(side: 1, rank: 2).midX, layout.frame(side: 1, rank: 8).midX)
        }
    }

    func testAShowdownPickFollowsTheFingerAndStaysWhenItLifts() {
        let game = ShowdownGame(names: ["Ann", "Bo"], quick: false)
        let size = CGSize(width: 393, height: 760)
        let layout = ShowLayout(size: size)
        func touch(_ kind: DuelTouch.Kind, side: Int, rank: Int, finger: Int) {
            let frame = layout.frame(side: side, rank: rank)
            game.touch(DuelTouch(kind: kind, finger: finger, point: CGPoint(x: frame.midX, y: frame.midY), size: size))
        }
        // Nothing to pick before the first prize is down.
        touch(.down, side: 0, rank: 5, finger: 1)
        XCTAssertEqual(game.aim, [nil, nil])
        game.ready()
        XCTAssertTrue(game.isBidding)
        touch(.down, side: 0, rank: 5, finger: 1)
        touch(.down, side: 1, rank: 7, finger: 2)
        XCTAssertEqual(game.aim, [5, 7])
        // A slide to another card changes the pick, and lifting the finger keeps it.
        touch(.move, side: 0, rank: 6, finger: 1)
        touch(.up, side: 0, rank: 2, finger: 1)
        XCTAssertEqual(game.aim, [6, 7])
        game.rematch()
        XCTAssertEqual(game.phase, .intro)
        XCTAssertEqual(game.aim, [nil, nil])
        game.stop()
    }

    // MARK: Yes or No

    func testTwentyQuestionsThenOneLastGuess() {
        var round = YesNoRound(secret: "Owl")
        XCTAssertEqual(round.left, 20)
        XCTAssertFalse(round.lastGuess)
        for step in 1...20 {
            round.answer(step % 2 == 0 ? .yes : .no)
            XCTAssertEqual(round.left, 20 - step)
        }
        XCTAssertTrue(round.lastGuess)
        XCTAssertFalse(round.isOver)
        // There is no twenty first question.
        round.answer(.sortOf)
        XCTAssertEqual(round.answers.count, 20)
        XCTAssertEqual(round.count(.yes), 10)
        XCTAssertEqual(round.count(.no), 10)
        XCTAssertEqual(round.count(.sortOf), 0)
        round.gotIt()
        XCTAssertEqual(round.solved, true)
        XCTAssertEqual(round.solvedOn, 21, "the guess after all twenty counts as one more")
        XCTAssertFalse(round.lastGuess)
        // Nothing changes once it is over.
        round.missed()
        round.undo()
        XCTAssertEqual(round.solved, true)
        XCTAssertEqual(round.answers.count, 20)
    }

    func testAGuessCountsAsAQuestionAndASlipCanBeTakenBack() {
        var lucky = YesNoRound(secret: "Owl")
        lucky.gotIt()
        XCTAssertEqual(lucky.solvedOn, 1)

        var round = YesNoRound(secret: "Owl")
        round.undo()
        XCTAssertEqual(round.left, 20)
        round.answer(.yes)
        round.answer(.no)
        round.answer(.sortOf)
        round.undo()
        XCTAssertEqual(round.answers, [.yes, .no])
        round.gotIt()
        XCTAssertEqual(round.solvedOn, 3)

        var lost = YesNoRound(secret: "Owl")
        lost.answer(.no)
        lost.missed()
        XCTAssertEqual(lost.solved, false)
        XCTAssertNil(lost.solvedOn)
        XCTAssertTrue(lost.isOver)
    }

    /// Plays one round of Yes or No: the keeper picks, hides, answers, and the asker gets it or not.
    private func playYesNo(_ game: YesNoGame, kind: YesNoKind, answers: Int, solved: Bool) {
        game.choose(kind)
        XCTAssertEqual(game.phase, .secret)
        game.hide()
        XCTAssertEqual(game.phase, .asking)
        for _ in 0..<answers {
            game.answer(.no)
        }
        if solved {
            game.gotIt()
        } else {
            game.missed()
        }
        XCTAssertEqual(game.phase, .result)
    }

    func testFewerQuestionsWinsYesOrNo() {
        let game = YesNoGame(names: ["Ann", "Bo"]) { kind in ["\(kind.rawValue) one", "\(kind.rawValue) two"] }
        XCTAssertEqual(game.phase, .handoff)
        XCTAssertEqual(game.keeper, 0)
        XCTAssertEqual(game.asker, 1)
        // Nothing can be answered before there is a secret.
        game.answer(.yes)
        game.gotIt()
        XCTAssertEqual(game.phase, .handoff)
        game.choose(.animals)
        let first = game.round.secret
        XCTAssertTrue(first.hasPrefix("animals"))
        game.another()
        XCTAssertNotEqual(game.round.secret, first, "a different secret while there is one left")
        game.hide()
        for _ in 0..<6 {
            game.answer(.no)
        }
        game.undo()
        XCTAssertEqual(game.round.left, 15)
        game.gotIt()
        XCTAssertEqual(game.outcomes[1]?.solvedOn, 6)
        XCTAssertNil(game.outcomes[0])
        XCTAssertFalse(game.bothPlayed)
        XCTAssertNil(game.winner, "nobody wins before both have had a turn")
        game.next()
        XCTAssertEqual(game.phase, .handoff)
        XCTAssertEqual(game.keeper, 1, "now the other one holds the secret")
        XCTAssertNil(game.kind)
        playYesNo(game, kind: .food, answers: 9, solved: true)
        XCTAssertTrue(game.bothPlayed)
        game.next()
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.winner, 1, "Bo got there on question 6, Ann on question 10")
        XCTAssertEqual(game.loser, 0)
        XCTAssertEqual(game.nightResult?.winners, ["Bo"])
        XCTAssertEqual(game.nightResult?.losers, ["Ann"])
        game.rematch()
        XCTAssertEqual(game.phase, .handoff)
        XCTAssertEqual(game.keeper, 1, "the other player keeps the first secret in the rematch")
        XCTAssertEqual(game.outcomes, [nil, nil])
        XCTAssertNil(game.winner)
    }

    func testYesOrNoIsLevelWhenNeitherOrBothDoEquallyWell() {
        let words: (YesNoKind) -> [String] = { _ in ["Owl", "Cat", "Dog", "Fox"] }
        let missed = YesNoGame(names: ["Ann", "Bo"], words: words)
        playYesNo(missed, kind: .jobs, answers: 20, solved: false)
        missed.next()
        playYesNo(missed, kind: .jobs, answers: 3, solved: false)
        missed.next()
        XCTAssertEqual(missed.phase, .over)
        XCTAssertNil(missed.winner)
        XCTAssertNil(missed.nightResult)

        let level = YesNoGame(names: ["Ann", "Bo"], words: words)
        playYesNo(level, kind: .places, answers: 4, solved: true)
        level.next()
        playYesNo(level, kind: .places, answers: 4, solved: true)
        level.next()
        XCTAssertNil(level.winner)

        let oneGotIt = YesNoGame(names: ["Ann", "Bo"], words: words)
        playYesNo(oneGotIt, kind: .random, answers: 20, solved: true)
        oneGotIt.next()
        playYesNo(oneGotIt, kind: .random, answers: 1, solved: false)
        oneGotIt.next()
        XCTAssertEqual(oneGotIt.winner, 1, "getting it on the last guess still beats never getting it")
    }

    func testEveryKindOfSecretHasWordsAndAHint() {
        for kind in YesNoKind.allCases {
            XCTAssertNotEqual(kind.title, "yesno.kind.\(kind.rawValue)")
            XCTAssertNotEqual(kind.hint, "yesno.hint.\(kind.rawValue)")
            guard let deck = kind.deck else {
                XCTAssertEqual(kind, .own, "only a made up secret has no deck")
                continue
            }
            let words = ContentStore.shared.deck(deck)?.cards ?? []
            XCTAssertGreaterThan(words.count, 50, "\(kind.rawValue) has a deck to draw from")
            XCTAssertFalse(kind.spares.isEmpty)
        }
        // A secret the keeper makes up: the phone never knows it, and there is no other to ask for.
        let game = YesNoGame(names: ["Ann", "Bo"])
        game.choose(.own)
        XCTAssertEqual(game.phase, .secret)
        XCTAssertEqual(game.round.secret, "")
        game.another()
        XCTAssertEqual(game.round.secret, "")
        game.hide()
        game.answer(.yes)
        game.gotIt()
        XCTAssertEqual(game.outcomes[1]?.solvedOn, 2)
        XCTAssertEqual(game.outcomes[1]?.secret, "")
        for answer in YesNoRound.Answer.allCases {
            XCTAssertNotEqual(L("yesno.answer.\(answer.rawValue)"), "yesno.answer.\(answer.rawValue)")
        }
        XCTAssertEqual(YesNoGame.tally(1), L("yesno.count.one"))
        XCTAssertEqual(YesNoGame.tally(21), L("yesno.count.all"))
        XCTAssertTrue(YesNoGame.tally(7).contains("7"))
    }

    // MARK: Pair Up

    func testAPairIsKeptAndEarnsAnotherTurn() {
        var board = PairBoard(first: 0, faces: [0, 1, 0, 1, 2, 2])
        XCTAssertEqual(board.turn, 0)
        XCTAssertFalse(board.isUp(0))
        XCTAssertEqual(board.flip(0), .first)
        XCTAssertTrue(board.isUp(0))
        XCTAssertNil(board.flip(0), "the same card cannot be turned twice")
        XCTAssertNil(board.flip(9), "there is no such card")
        XCTAssertEqual(board.flip(2), .match)
        XCTAssertEqual(board.scores, [1, 0])
        XCTAssertEqual(board.cards[0].owner, 0)
        XCTAssertEqual(board.cards[2].owner, 0)
        XCTAssertEqual(board.turn, 0, "a pair earns another go")
        XCTAssertFalse(board.waiting)
        XCTAssertEqual(board.tries, 1)
        XCTAssertNil(board.flip(0), "a found card stays found")
        XCTAssertFalse(board.isOver)
        XCTAssertNil(board.winner)
    }

    func testAMissGoesBackFaceDownAndPassesTheTurn() {
        var board = PairBoard(first: 1, faces: [0, 1, 0, 1, 2, 2])
        XCTAssertEqual(board.flip(0), .first)
        XCTAssertEqual(board.flip(1), .miss)
        XCTAssertTrue(board.waiting)
        XCTAssertTrue(board.isUp(0))
        XCTAssertTrue(board.isUp(1))
        XCTAssertEqual(board.turn, 1, "the turn passes only when the cards go back")
        XCTAssertNil(board.flip(4), "nothing turns over while a miss is on show")
        board.settle()
        XCTAssertFalse(board.waiting)
        XCTAssertFalse(board.isUp(0))
        XCTAssertFalse(board.isUp(1))
        XCTAssertEqual(board.turn, 0)
        XCTAssertEqual(board.scores, [0, 0])
        XCTAssertEqual(board.tries, 1)
        // Putting back with nothing on show changes nothing.
        board.settle()
        XCTAssertEqual(board.turn, 0)
        // The other player clears the board.
        XCTAssertEqual(board.flip(0), .first)
        XCTAssertEqual(board.flip(2), .match)
        XCTAssertEqual(board.flip(1), .first)
        XCTAssertEqual(board.flip(3), .match)
        XCTAssertEqual(board.flip(4), .first)
        XCTAssertEqual(board.flip(5), .match)
        XCTAssertTrue(board.isOver)
        XCTAssertEqual(board.scores, [3, 0])
        XCTAssertEqual(board.winner, 0)
    }

    func testAShuffledBoardHasNinePairs() {
        let board = PairBoard(first: 0)
        XCTAssertEqual(board.cards.count, PairBoard.pairs * 2)
        XCTAssertEqual(board.cards.count % PairBoard.columns, 0, "the cards fill every row")
        var counts: [Int: Int] = [:]
        for card in board.cards {
            counts[card.face, default: 0] += 1
            XCTAssertTrue(PairBoard.art.indices.contains(card.face))
            XCTAssertNil(card.owner)
        }
        XCTAssertEqual(counts.count, PairBoard.pairs)
        XCTAssertTrue(counts.values.allSatisfy { $0 == 2 })
        XCTAssertEqual(PairBoard.pairs % 2, 1, "an odd number of pairs cannot end level")
        XCTAssertEqual(Set(PairBoard.art).count, PairBoard.art.count, "no sticker is in the pool twice")
        XCTAssertGreaterThanOrEqual(PairBoard.art.count, PairBoard.pairs)
        XCTAssertEqual(PairBoard.ordered.count, PairBoard.pairs * 2)
    }

    func testPairUpPlaysToAWinnerAndTheLoserStartsTheRematch() {
        let game = PairGame(names: ["Ann", "Bo"], quick: true)
        XCTAssertEqual(game.board.cards.map { $0.face }, PairBoard.ordered)
        // Ann misses, and a tap puts the cards back without turning anything over.
        game.tap(0)
        XCTAssertEqual(game.last, .first)
        game.tap(2)
        XCTAssertEqual(game.last, .miss)
        XCTAssertTrue(game.board.waiting)
        game.tap(5)
        XCTAssertFalse(game.board.waiting)
        XCTAssertFalse(game.board.isUp(5))
        XCTAssertEqual(game.board.turn, 1)
        XCTAssertNil(game.last)
        // Bo takes every pair.
        for index in 0..<(PairBoard.pairs * 2) {
            game.tap(index)
        }
        XCTAssertTrue(game.board.isOver)
        XCTAssertEqual(game.board.scores, [0, PairBoard.pairs])
        XCTAssertEqual(game.winner, 1)
        XCTAssertEqual(game.loser, 0)
        XCTAssertEqual(game.wins, [0, 1])
        XCTAssertEqual(game.nightResult?.winners, ["Bo"])
        XCTAssertEqual(game.nightResult?.losers, ["Ann"])
        game.rematch()
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.board.turn, 0, "the loser flips first next time")
        XCTAssertEqual(game.board.scores, [0, 0])
        XCTAssertEqual(game.wins, [0, 1], "the score carries into the rematch")
        XCTAssertNil(game.winner)
        game.stop()
    }

    func testEveryPairUpStickerIsInTheApp() {
        for name in PairBoard.art {
            XCTAssertNotNil(UIImage(named: name), "\(name) is missing from the assets")
        }
    }

    // MARK: Box Out

    private func across(_ column: Int, _ row: Int) -> BoxBoard.Line {
        BoxBoard.Line(across: true, column: column, row: row)
    }

    private func down(_ column: Int, _ row: Int) -> BoxBoard.Line {
        BoxBoard.Line(across: false, column: column, row: row)
    }

    func testTheBoxBoardHasEveryLineOnce() {
        let size = BoxBoard.size
        XCTAssertEqual(BoxBoard.lines.count, 2 * size * (size + 1))
        XCTAssertEqual(Set(BoxBoard.lines).count, BoxBoard.lines.count)
        XCTAssertTrue(BoxBoard.lines.allSatisfy { BoxBoard.isReal($0) })
        XCTAssertFalse(BoxBoard.isReal(across(size, 0)))
        XCTAssertFalse(BoxBoard.isReal(down(0, size)))
        XCTAssertFalse(BoxBoard.isReal(across(-1, 0)))
        XCTAssertEqual((size * size) % 2, 1, "an odd number of boxes cannot end level")
        // A line on the edge is a side of one box. Any other is a side of two.
        XCTAssertEqual(BoxBoard.touching(across(0, 0)), [0])
        XCTAssertEqual(BoxBoard.touching(across(0, size)), [size * (size - 1)])
        XCTAssertEqual(BoxBoard.touching(down(0, 0)), [0])
        XCTAssertEqual(BoxBoard.touching(down(1, 0)), [0, 1])
        XCTAssertEqual(BoxBoard.touching(across(2, 1)), [2, size + 2])
        for line in BoxBoard.lines {
            for box in BoxBoard.touching(line) {
                XCTAssertTrue(BoxBoard.sides(column: box % size, row: box / size).contains(line))
            }
        }
    }

    func testTheFourthSideClosesTheBoxAndEarnsAnotherTurn() {
        var board = BoxBoard(first: 0)
        XCTAssertEqual(board.draw(across(0, 0)), 0)
        XCTAssertEqual(board.turn, 1, "a line that closes nothing passes the turn")
        XCTAssertNil(board.draw(across(0, 0)), "a line cannot be drawn twice")
        XCTAssertNil(board.draw(across(9, 9)), "there is no such line")
        XCTAssertEqual(board.turn, 1)
        XCTAssertEqual(board.draw(down(0, 0)), 0)
        XCTAssertEqual(board.draw(across(0, 1)), 0)
        XCTAssertEqual(board.sidesDrawn(column: 0, row: 0), 3)
        XCTAssertNil(board.owner(column: 0, row: 0))
        XCTAssertEqual(board.turn, 1)
        XCTAssertEqual(board.draw(down(1, 0)), 1)
        XCTAssertEqual(board.owner(column: 0, row: 0), 1)
        XCTAssertEqual(board.scores, [0, 1])
        XCTAssertEqual(board.turn, 1, "closing a box earns another go")
        XCTAssertEqual(board.last, down(1, 0))
        XCTAssertEqual(board.drawn[across(0, 0)], 0)
        XCTAssertEqual(board.drawn[down(1, 0)], 1)
        XCTAssertFalse(board.isOver)
    }

    func testOneLineCanCloseTwoBoxes() {
        var board = BoxBoard(first: 0)
        for line in [across(0, 0), across(1, 0), across(0, 1), across(1, 1), down(0, 0), down(2, 0)] {
            XCTAssertEqual(board.draw(line), 0)
        }
        XCTAssertEqual(board.turn, 0)
        XCTAssertEqual(board.draw(down(1, 0)), 2)
        XCTAssertEqual(board.scores, [2, 0])
        XCTAssertEqual(board.owner(column: 0, row: 0), 0)
        XCTAssertEqual(board.owner(column: 1, row: 0), 0)
        XCTAssertEqual(board.turn, 0)
    }

    func testBoxOutPlaysToAWinnerAndTheLoserStartsTheRematch() {
        let game = BoxGame(names: ["Ann", "Bo"])
        for line in BoxBoard.lines {
            XCTAssertNil(game.winner)
            game.draw(line)
        }
        XCTAssertTrue(game.board.isOver)
        XCTAssertEqual(game.board.scores[0] + game.board.scores[1], BoxBoard.size * BoxBoard.size)
        XCTAssertTrue(game.board.boxes.allSatisfy { $0 != nil })
        guard let winner = game.winner, let loser = game.loser else {
            return XCTFail("every finished game has a winner")
        }
        XCTAssertGreaterThan(game.board.scores[winner], game.board.scores[loser])
        XCTAssertEqual(game.wins[winner], 1)
        XCTAssertEqual(game.wins[loser], 0)
        XCTAssertEqual(game.nightResult?.winners, [game.names[winner]])
        XCTAssertEqual(game.nightResult?.losers, [game.names[loser]])
        // Nothing more can be drawn.
        game.draw(across(0, 0))
        XCTAssertEqual(game.board.scores[0] + game.board.scores[1], BoxBoard.size * BoxBoard.size)
        game.rematch()
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.board.turn, loser, "the loser draws first next time")
        XCTAssertEqual(game.board.scores, [0, 0])
        XCTAssertTrue(game.board.drawn.isEmpty)
        XCTAssertEqual(game.wins[winner], 1, "the score carries into the rematch")
        game.stop()
    }

    // MARK: Vanish

    func testThreeInARowWinsTheRound() {
        var board = VanishBoard(first: 0)
        for cell in [0, 3, 1, 4] {
            XCTAssertTrue(board.play(cell))
        }
        XCTAssertFalse(board.play(0), "a taken square cannot be played")
        XCTAssertFalse(board.play(9), "there is no such square")
        XCTAssertEqual(board.turn, 0)
        XCTAssertNil(board.winner)
        XCTAssertNil(board.fading, "nothing fades until someone has three marks down")
        XCTAssertTrue(board.play(2))
        XCTAssertEqual(board.winner, 0)
        XCTAssertEqual(board.line, [0, 1, 2])
        XCTAssertTrue(board.isOver)
        XCTAssertEqual(board.turn, 0, "the turn does not pass once it is won")
        XCTAssertFalse(board.play(8), "nothing more goes down after a win")
        XCTAssertEqual(board.moves, 5)
    }

    func testTheOldestMarkVanishesWhenAFourthGoesDown() {
        var board = VanishBoard(first: 1)
        for cell in [3, 0, 4, 1, 8, 6] {
            XCTAssertTrue(board.play(cell))
        }
        XCTAssertEqual(board.marks, [[0, 1, 6], [3, 4, 8]])
        XCTAssertEqual(board.turn, 1)
        XCTAssertEqual(board.fading, 3, "the first mark that went down is next to go")
        XCTAssertFalse(board.canPlay(3), "the fading mark is still there until the move is made")
        XCTAssertTrue(board.play(7))
        XCTAssertNil(board.cells[3])
        XCTAssertEqual(board.marks[1], [4, 8, 7])
        XCTAssertEqual(board.cells.compactMap { $0 }.count, 6, "never more than three marks each")
        XCTAssertEqual(board.fading, 0)
        XCTAssertTrue(board.play(2))
        XCTAssertNil(board.cells[0])
        XCTAssertNil(board.winner, "a row with a mark that just vanished is not a row")
        XCTAssertTrue(board.play(3))
        XCTAssertNil(board.cells[4])
        XCTAssertTrue(board.play(4))
        XCTAssertEqual(board.winner, 0)
        XCTAssertEqual(Set(board.line), [2, 4, 6])
    }

    func testARoundThatGoesOnForeverIsCalledOff() {
        var board = VanishBoard(first: 0)
        // Both players walk round the same squares without ever lining up.
        let loop = [[0, 1, 5, 6], [2, 3, 7, 8]]
        var step = 0
        while !board.isOver {
            let side = board.turn
            XCTAssertTrue(board.play(loop[side][(step / 2) % 4]), "move \(step)")
            step += 1
            XCTAssertLessThanOrEqual(step, VanishBoard.longest)
        }
        XCTAssertTrue(board.isStuck)
        XCTAssertNil(board.winner)
        XCTAssertEqual(board.moves, VanishBoard.longest)
        XCTAssertFalse(board.play(4))
        XCTAssertNil(board.fading)
    }

    func testVanishIsFirstToTwoInTheWalkthroughAndTheLoserStarts() {
        let game = VanishGame(names: ["Ann", "Bo"], quick: true)
        XCTAssertEqual(game.toWin, 2)
        XCTAssertEqual(VanishGame(names: ["Ann", "Bo"], quick: false).toWin, 3)
        for cell in [0, 3, 1, 4, 2] {
            game.play(cell)
        }
        XCTAssertEqual(game.phase, .between)
        XCTAssertEqual(game.wins, [1, 0])
        XCTAssertNil(game.winner)
        game.play(8)
        XCTAssertEqual(game.board.moves, 5, "nothing goes down between rounds")
        game.nextRound()
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.board.moves, 0)
        XCTAssertEqual(game.board.turn, 1, "whoever lost the round goes first")
        for cell in [3, 0, 4, 1, 8, 6, 7, 2, 3, 4] {
            game.play(cell)
        }
        XCTAssertEqual(game.wins, [2, 0])
        XCTAssertEqual(game.phase, .between)
        game.nextRound()
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.winner, 0)
        XCTAssertEqual(game.loser, 1)
        XCTAssertEqual(game.nightResult?.winners, ["Ann"])
        XCTAssertEqual(game.nightResult?.losers, ["Bo"])
        game.rematch()
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.wins, [0, 0])
        XCTAssertEqual(game.board.turn, 1, "the loser starts the rematch")
        game.stop()
    }

    // MARK: Flip Side

    func testTheOpeningHasFourMovesEach() {
        let board = DiscBoard(first: 0)
        let size = DiscBoard.size
        XCTAssertEqual(board.cells.count, size * size)
        XCTAssertEqual(board.count(0), 2)
        XCTAssertEqual(board.count(1), 2)
        XCTAssertEqual(board.moves(for: 0).count, 4)
        XCTAssertEqual(board.moves(for: 1).count, 4)
        XCTAssertFalse(board.isOver)
        XCTAssertNil(board.winner)
        XCTAssertTrue(board.flips(for: 0, at: 0).isEmpty, "a corner traps nothing at the start")
        XCTAssertTrue(board.flips(for: 0, at: 14).isEmpty, "a square with a disc on it cannot be played")
        XCTAssertTrue(board.flips(for: 0, at: 99).isEmpty)
    }

    func testAMoveFlipsTheDiscsItTraps() {
        var board = DiscBoard(first: 0)
        // Blue sits on 14 and 21, pink on 15 and 20. Pink on 13 traps the blue disc on 14.
        XCTAssertEqual(board.cells[14], 1)
        XCTAssertEqual(board.cells[15], 0)
        XCTAssertEqual(board.flips(for: 0, at: 13), [14])
        XCTAssertFalse(board.play(0), "a move has to trap something")
        XCTAssertEqual(board.turn, 0)
        XCTAssertTrue(board.play(13))
        XCTAssertEqual(board.cells[13], 0)
        XCTAssertEqual(board.cells[14], 0)
        XCTAssertEqual(board.count(0), 4)
        XCTAssertEqual(board.count(1), 1)
        XCTAssertEqual(board.turn, 1)
        XCTAssertEqual(board.last, 13)
        XCTAssertEqual(board.flipped, [14])
        XCTAssertNil(board.passed)
        XCTAssertFalse(board.play(13))
    }

    func testAPlayerWithNowhereToGoMissesATurn() {
        let size = DiscBoard.size
        var cells: [Int?] = Array(repeating: nil, count: size * size)
        // Top row: pink, blue, blue, empty. Pink takes the end and blue has nothing left to trap.
        cells[0] = 0
        cells[1] = 1
        cells[2] = 1
        // A blue disc far away that pink can still trap afterwards.
        cells[24] = 0
        cells[25] = 1
        var board = DiscBoard(cells: cells, turn: 0)
        XCTAssertTrue(board.play(3))
        XCTAssertEqual(board.cells[1], 0)
        XCTAssertEqual(board.cells[2], 0)
        XCTAssertTrue(board.moves(for: 1).isEmpty)
        XCTAssertEqual(board.passed, 1)
        XCTAssertEqual(board.turn, 0, "the same player goes again")
        XCTAssertFalse(board.isOver)
        XCTAssertTrue(board.play(26))
        XCTAssertTrue(board.isOver, "blue has no discs left and nobody can move")
        XCTAssertEqual(board.count(1), 0)
        XCTAssertEqual(board.winner, 0)
        XCTAssertNil(board.passed)
    }

    func testFlipSidePlaysToTheEnd() {
        let game = FlipGame(names: ["Ann", "Bo"])
        var guardrail = 0
        while !game.board.isOver {
            guard let move = game.board.moves(for: game.board.turn).first else {
                return XCTFail("the player to move always has somewhere to go")
            }
            let before = game.board.count(0) + game.board.count(1)
            game.play(move)
            XCTAssertEqual(game.board.count(0) + game.board.count(1), before + 1)
            guardrail += 1
            XCTAssertLessThanOrEqual(guardrail, DiscBoard.size * DiscBoard.size)
        }
        XCTAssertEqual(game.phase, .playing, "the board stays up for a moment")
        if let winner = game.winner, let loser = game.loser {
            XCTAssertGreaterThan(game.board.count(winner), game.board.count(loser))
            XCTAssertEqual(game.wins[winner], 1)
            XCTAssertEqual(game.nightResult?.losers, [game.names[loser]])
        } else {
            XCTAssertEqual(game.board.count(0), game.board.count(1))
            XCTAssertNil(game.nightResult)
            XCTAssertEqual(game.wins, [0, 0])
        }
        let loser = game.loser
        game.rematch()
        XCTAssertEqual(game.board.count(0) + game.board.count(1), 4)
        XCTAssertEqual(game.board.turn, loser ?? 1)
        game.stop()
    }

    // MARK: Short Fuse

    func testARightLetterTurnsOverEveryOneOfIt() {
        var round = FuseRound(word: "Hot dog", kind: "Food")
        XCTAssertEqual(round.letters.count, 7)
        XCTAssertTrue(round.isShown(" "), "a space is never a blank tile")
        XCTAssertFalse(round.isShown("H"))
        XCTAssertEqual(round.guess("o"), 2, "small letters count the same as capitals")
        XCTAssertTrue(round.isShown("O"))
        XCTAssertNil(round.guess("O"), "a letter can only be picked once")
        XCTAssertNil(round.guess("3"))
        XCTAssertNil(round.guess(" "))
        XCTAssertEqual(round.guess("z"), 0)
        XCTAssertEqual(round.misses, 1)
        XCTAssertEqual(round.left, FuseRound.fuse - 1)
        XCTAssertEqual(round.tried, ["O", "Z"])
        for letter in "HTDG" {
            XCTAssertFalse(round.isSolved)
            XCTAssertEqual(round.guess(letter), 1)
        }
        XCTAssertTrue(round.isSolved)
        XCTAssertTrue(round.isOver)
        XCTAssertFalse(round.isBurned)
        XCTAssertNil(round.guess("q"), "nothing more once the word is done")
    }

    func testSixWrongLettersBurnTheFuseOut() {
        var round = FuseRound(word: "Cat", kind: "Animals")
        for (index, letter) in "QWXYZV".enumerated() {
            XCTAssertFalse(round.isOver)
            XCTAssertEqual(round.guess(letter), 0)
            XCTAssertEqual(round.misses, index + 1)
        }
        XCTAssertTrue(round.isBurned)
        XCTAssertTrue(round.isOver)
        XCTAssertFalse(round.isSolved)
        XCTAssertEqual(round.left, 0)
        XCTAssertNil(round.guess("c"))
    }

    func testOnlyWordsThatFitTheTilesArePlayed() {
        XCTAssertTrue(FuseRound.isPlayable("Elephant"))
        XCTAssertTrue(FuseRound.isPlayable("Hot dog"))
        XCTAssertTrue(FuseRound.isPlayable("Statue of Liberty"))
        XCTAssertFalse(FuseRound.isPlayable("Cat"), "too short to be a game")
        XCTAssertFalse(FuseRound.isPlayable("Mother-in-law"), "plain letters only")
        XCTAssertFalse(FuseRound.isPlayable("Peanut butter and jelly"), "too many words")
        XCTAssertFalse(FuseRound.isPlayable("Photosynthesis"), "too long for one line of tiles")
        XCTAssertFalse(FuseRound.isPlayable(""))
        for word in FuseGame.quickWords {
            XCTAssertTrue(FuseRound.isPlayable(word), word)
        }
        // Every deck the game draws from has plenty of words that fit.
        for kind in YesNoKind.allCases {
            guard let deck = kind.deck else { continue }
            let words = ContentStore.shared.deck(deck)?.cards.map { $0.text } ?? []
            XCTAssertGreaterThan(words.filter { FuseRound.isPlayable($0) }.count, 30, kind.rawValue)
        }
        // The real game deals words that fit, and a different one each time.
        let game = FuseGame(names: ["Ann", "Bo"], quick: false)
        XCTAssertEqual(game.rounds, 3)
        XCTAssertTrue(FuseRound.isPlayable(game.round.word), game.round.word)
    }

    func testShortFuseScoresLettersBonusesAndATiebreak() {
        var deck = ["Abba", "Cat", "Dog", "Egg", "Fig"]
        let game = FuseGame(names: ["Ann", "Bo"], quick: false) {
            FuseRound(word: deck.removeFirst(), kind: "Test")
        }
        // Word one: Ann finds two, misses, and Bo finishes it.
        XCTAssertEqual(game.turn, 0)
        game.guess("a")
        XCTAssertEqual(game.scores, [2, 0])
        XCTAssertEqual(game.turn, 0, "a right letter earns another go")
        XCTAssertEqual(game.last, FuseGame.Pick(letter: "A", found: 2, by: 0))
        game.guess("a")
        XCTAssertEqual(game.scores, [2, 0], "the same letter again does nothing")
        game.guess("z")
        XCTAssertEqual(game.turn, 1, "a wrong letter passes the turn")
        XCTAssertEqual(game.round.misses, 1)
        game.guess("B")
        XCTAssertEqual(game.scores, [2, 2 + FuseRound.bonus])
        XCTAssertEqual(game.bonusTo, 1)
        XCTAssertEqual(game.phase, .between)
        game.guess("c")
        XCTAssertEqual(game.scores, [2, 5], "nothing counts between words")
        XCTAssertFalse(game.isLastWord)
        game.advance()
        // Word two: the other player starts, and the fuse burns out on Ann.
        XCTAssertEqual(game.number, 2)
        XCTAssertEqual(game.turn, 1)
        XCTAssertEqual(game.round.word, "Cat")
        XCTAssertNil(game.last)
        for letter in "QWXYZV" {
            game.guess(letter)
        }
        XCTAssertTrue(game.round.isBurned)
        XCTAssertEqual(game.bonusTo, 1, "the one who did not light the last of it gets the bonus")
        XCTAssertEqual(game.scores, [2, 8])
        game.advance()
        // Word three: Ann spells it all and draws level, so there is one more word.
        XCTAssertEqual(game.turn, 0)
        for letter in "DOG" {
            game.guess(letter)
        }
        XCTAssertEqual(game.scores, [8, 8])
        XCTAssertFalse(game.isLastWord, "a level score cannot end the game")
        XCTAssertFalse(game.isTiebreak)
        game.advance()
        XCTAssertEqual(game.phase, .playing)
        XCTAssertTrue(game.isTiebreak)
        XCTAssertNil(game.winner)
        XCTAssertEqual(game.turn, 1)
        game.guess("e")
        game.guess("g")
        XCTAssertEqual(game.scores, [8, 14])
        XCTAssertTrue(game.isLastWord)
        game.advance()
        XCTAssertEqual(game.phase, .over)
        XCTAssertEqual(game.winner, 1)
        XCTAssertEqual(game.loser, 0)
        XCTAssertEqual(game.nightResult?.winners, ["Bo"])
        XCTAssertEqual(game.nightResult?.losers, ["Ann"])
        game.rematch()
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.scores, [0, 0])
        XCTAssertEqual(game.number, 1)
        XCTAssertEqual(game.turn, 0, "the loser picks first in the rematch")
        XCTAssertEqual(game.round.word, "Fig")
        game.stop()
    }

    func testTheWalkthroughGetsTheSameShortFuseWords() {
        let game = FuseGame(names: ["Ann", "Bo"], quick: true)
        XCTAssertEqual(game.rounds, 2)
        XCTAssertEqual(game.round.word, FuseGame.quickWords[0])
        for letter in FuseGame.quickWords[0] {
            game.guess(letter)
        }
        XCTAssertEqual(game.phase, .between)
        game.advance()
        XCTAssertEqual(game.round.word, FuseGame.quickWords[1])
    }

    // MARK: Pebble Pits

    func testThePitsStartFullAndTheStoresEmpty() {
        let board = PitBoard(first: 0)
        XCTAssertEqual(board.cells.count, PitBoard.places)
        XCTAssertEqual(board.cells.reduce(0, +), 48)
        XCTAssertEqual(board.score(0), 0)
        XCTAssertEqual(board.score(1), 0)
        XCTAssertEqual(board.left(on: 0), 24)
        XCTAssertEqual(board.left(on: 1), 24)
        XCTAssertEqual(PitBoard.owner(of: 0), 0)
        XCTAssertEqual(PitBoard.owner(of: 12), 1)
        XCTAssertNil(PitBoard.owner(of: PitBoard.store(0)))
        XCTAssertNil(PitBoard.owner(of: PitBoard.store(1)))
        for pit in PitBoard.pits(of: 0) {
            let across = PitBoard.opposite(pit)
            XCTAssertEqual(PitBoard.owner(of: across), 1)
            XCTAssertEqual(PitBoard.opposite(across), pit)
        }
        XCTAssertTrue(board.canPlay(0))
        XCTAssertFalse(board.canPlay(7), "not the other player's pits")
        XCTAssertFalse(board.canPlay(PitBoard.store(0)), "a store is never scooped")
        XCTAssertFalse(board.isOver)
    }

    func testTheLastPebbleInYourStoreEarnsAnotherTurn() {
        var board = PitBoard(first: 0)
        XCTAssertEqual(board.play(2), .again)
        XCTAssertEqual(board.cells, [4, 4, 0, 5, 5, 5, 1, 4, 4, 4, 4, 4, 4, 0])
        XCTAssertEqual(board.turn, 0)
        XCTAssertEqual(board.last, 2)
        XCTAssertNil(board.play(2), "an empty pit cannot be scooped")
        XCTAssertNil(board.play(8))
        var other = PitBoard(first: 0)
        XCTAssertEqual(other.play(0), .moved)
        XCTAssertEqual(other.cells, [0, 5, 5, 5, 5, 4, 0, 4, 4, 4, 4, 4, 4, 0])
        XCTAssertEqual(other.turn, 1)
    }

    func testLandingInYourOwnEmptyPitStealsWhatIsAcross() {
        var cells = Array(repeating: 0, count: PitBoard.places)
        cells[0] = 1
        cells[3] = 2
        cells[11] = 5
        cells[7] = 1
        var board = PitBoard(cells: cells, turn: 0)
        XCTAssertEqual(board.play(0), .stole(6))
        XCTAssertEqual(board.score(0), 6)
        XCTAssertEqual(board.cells[1], 0)
        XCTAssertEqual(board.cells[11], 0)
        XCTAssertEqual(board.turn, 1)
        XCTAssertFalse(board.isOver)
        // With nothing across, there is nothing to steal and the pebble stays where it landed.
        cells[11] = 0
        var quiet = PitBoard(cells: cells, turn: 0)
        XCTAssertEqual(quiet.play(0), .moved)
        XCTAssertEqual(quiet.cells[1], 1)
        XCTAssertEqual(quiet.score(0), 0)
    }

    func testPebblesSkipTheOtherStoreAndASideRunningDryEndsIt() {
        var cells = Array(repeating: 0, count: PitBoard.places)
        cells[5] = 8
        cells[7] = 1
        var board = PitBoard(cells: cells, turn: 0)
        // Eight pebbles from the last pit go right round: one in the store, six down the other
        // side, none in the other store, and the last into an empty pit, which steals.
        XCTAssertEqual(board.play(5), .stole(2))
        XCTAssertTrue(board.isOver)
        XCTAssertEqual(board.score(0), 3)
        XCTAssertEqual(board.score(1), 6, "the other player keeps what was left on their side")
        XCTAssertEqual(board.swept, [0, 6])
        XCTAssertEqual(board.winner, 1)
        XCTAssertEqual(board.left(on: 0), 0)
        XCTAssertEqual(board.left(on: 1), 0)
        XCTAssertNil(board.play(7))
    }

    func testPebblePitsPlaysToTheEnd() {
        let game = PitGame(names: ["Ann", "Bo"])
        var moves = 0
        while !game.board.isOver {
            guard let pit = (0..<PitBoard.places).first(where: { game.board.canPlay($0) }) else {
                return XCTFail("the player to move always has a pit to scoop")
            }
            game.play(pit)
            XCTAssertEqual(game.board.cells.reduce(0, +), 48, "no pebble is ever lost")
            moves += 1
            XCTAssertLessThan(moves, 400)
        }
        XCTAssertEqual(game.board.score(0) + game.board.score(1), 48)
        XCTAssertEqual(game.winner, 1)
        XCTAssertEqual(game.board.score(1), 36)
        XCTAssertEqual(game.wins, [0, 1])
        XCTAssertEqual(game.nightResult?.winners, ["Bo"])
        XCTAssertEqual(game.nightResult?.losers, ["Ann"])
        XCTAssertEqual(game.phase, .playing, "the board stays up for a moment")
        game.rematch()
        XCTAssertEqual(game.board.turn, 0, "the loser scoops first next time")
        XCTAssertEqual(game.board.left(on: 0), 24)
        XCTAssertNil(game.last)
        game.stop()
    }

    func testTheBoardGamesAreDrawnBiggerOnAnIPad() {
        XCTAssertEqual(DuoStage.scale(for: CGSize(width: 393, height: 760)), 1, "a phone is left alone")
        XCTAssertEqual(DuoStage.scale(for: CGSize(width: 932, height: 400)), 1, "so is a phone on its side")
        let small = DuoStage.scale(for: CGSize(width: 834, height: 1150))
        let big = DuoStage.scale(for: CGSize(width: 1032, height: 1320))
        XCTAssertGreaterThan(small, 1.2)
        XCTAssertGreaterThan(big, small)
        XCTAssertLessThanOrEqual(big, 1.6)
        // Whatever the screen, what is laid out stays at least as wide and tall as a phone.
        for size in [CGSize(width: 834, height: 1150), CGSize(width: 1194, height: 790), CGSize(width: 1376, height: 990), CGSize(width: 744, height: 1090)] {
            let scale = DuoStage.scale(for: size)
            XCTAssertGreaterThanOrEqual(scale, 1)
            XCTAssertGreaterThanOrEqual(size.width / scale, 620)
            XCTAssertGreaterThanOrEqual(size.height / scale, 700)
        }
    }

    // MARK: On Home

    func testTheGamesForTwoAreOnHomeWithTheirWords() {
        for game in [HomeGame.faceoff, .snap, .four, .showdown, .yesno, .pairs, .boxes, .vanish, .flip, .fuse, .pits] {
            XCTAssertTrue(game.isDuo)
            XCTAssertNil(game.party)
            XCTAssertTrue(HomeGame.forTwo.contains(game))
            XCTAssertNotEqual(game.title, "home.game.\(game.rawValue)")
            XCTAssertNotEqual(game.tagline, "home.game.\(game.rawValue).tagline")
            for key in ["how1", "how2", "how3", "start.detail"] {
                XCTAssertNotEqual(L("\(game.rawValue).\(key)"), "\(game.rawValue).\(key)")
            }
        }
        XCTAssertEqual(Set(HomeGame.forTwo).count, HomeGame.forTwo.count, "no game twice on the row")
        XCTAssertFalse(HomeGame.sync.isDuo)
    }

    // MARK: Around the games

    private func freshModel() throws -> AppModel {
        let name = "dare.tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return AppModel(defaults: defaults)
    }

    func testFavoritesKeepTheNewestHeartFirstAndComeOffAgain() throws {
        let model = try freshModel()
        XCTAssertTrue(model.favoriteGames.isEmpty)
        model.toggleFavorite(.four)
        model.toggleFavorite(.blend)
        XCTAssertEqual(model.favoriteGames, [.blend, .four])
        XCTAssertTrue(model.isFavorite(.four))
        model.toggleFavorite(.four)
        XCTAssertEqual(model.favoriteGames, [.blend])
        XCTAssertFalse(model.isFavorite(.four))

        // Hearts are saved with the rest of the settings, and old settings read as no hearts.
        let saved = try JSONEncoder().encode(model.prefs)
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: saved).favorites, ["blend"])
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8)).favorites, [])
        XCTAssertFalse(L("home.shelf.favorites").hasPrefix("home."))
        XCTAssertFalse(L("fav.add").hasPrefix("fav."))
    }

    func testWhatsNewIsOnlyForPhonesThatHadTheAppBefore() throws {
        XCTAssertEqual(Preferences().seenNews, Preferences.news)
        let brandNew = try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8))
        XCTAssertEqual(brandNew.seenNews, Preferences.news)
        let returning = try JSONDecoder().decode(Preferences.self, from: Data(#"{"names":["Sam"]}"#.utf8))
        XCTAssertNotEqual(returning.seenNews, Preferences.news)

        let model = try freshModel()
        model.prefs = returning
        model.finishNews()
        XCTAssertEqual(model.prefs.seenNews, Preferences.news)
        XCTAssertFalse(model.needsNews)

        // The page lists the games that wear the New tag, and every line of it has words.
        XCTAssertEqual(Set(WhatsNewView.games), HomeGame.fresh)
        for key in ["news.title", "news.tap", "news.done", "options.about.news"] {
            XCTAssertFalse(L(key).hasPrefix(key), key)
        }
        XCTAssertTrue(L("news.detail", ["n": "8"]).contains("8"))
    }

    func testPickForUsOnlyOffersGamesTheGroupCanPlay() throws {
        for players in 0...12 {
            let pool = HomeGame.picks(players: players)
            XCTAssertFalse(pool.isEmpty, "\(players) players")
            for game in pool {
                XCTAssertTrue(game.isDuo || game.party != nil, "\(game) has no page to open")
                if players == 2 {
                    XCTAssertTrue(HomeGame.forTwo.contains(game), "\(game) is not for two")
                }
                if players > 2 {
                    XCTAssertFalse(game.isDuo, "\(game) is for two, not \(players)")
                    XCTAssertLessThanOrEqual(game.party?.minPlayers ?? 99, players, "\(game)")
                }
            }
        }
        XCTAssertFalse(HomeGame.picks(players: 3).contains(.night))
        XCTAssertTrue(HomeGame.picks(players: 5).contains(.night))

        // Asking twice in a row never opens the same game twice.
        let model = try freshModel()
        model.prefs.names = ["Sam", "Alex"]
        var last = model.pickGame()
        XCTAssertNotNil(last)
        for _ in 0..<20 {
            let next = model.pickGame()
            XCTAssertNotEqual(next, last)
            last = next
        }
        for key in ["home.pick", "home.pick.any", "fav.is"] {
            XCTAssertFalse(L(key).hasPrefix(key), key)
        }
        XCTAssertTrue(L("home.pick.for", ["n": "4"]).contains("4"))
    }

    func testTheVersusCardOpensTheTurnBasedGamesForTwoOnly() throws {
        for game in AppModel.versusGames {
            XCTAssertTrue(game.isDuo, "\(game) is not a game for two")
        }
        // The quick games start at once, and Face Off has an opening of its own.
        for game in [HomeGame.faceoff, .snap, .showdown] {
            XCTAssertFalse(AppModel.versusGames.contains(game), "\(game)")
        }
        XCTAssertFalse(AppModel.versusGames.contains(.blend))

        // Ending the game takes the card with it.
        let model = try freshModel()
        model.versus = AppModel.Versus(game: .four, names: ["Sam", "Alex"])
        model.endDuo()
        XCTAssertNil(model.versus)
    }

    func testTheScoreboardCountsGamesAndPairsUpRivals() throws {
        let model = try freshModel()
        XCTAssertTrue(model.mostPlayed.isEmpty)
        XCTAssertTrue(model.rivalries.isEmpty)
        XCTAssertEqual(model.totalPlays, 0)

        model.notePlayed(.four)
        model.notePlayed(.blend)
        model.notePlayed(.four)
        XCTAssertEqual(model.totalPlays, 3)
        XCTAssertEqual(model.mostPlayed.map(\.game), [.four, .blend])
        XCTAssertEqual(model.mostPlayed.first?.count, 2)

        // Sam beats Alex twice and loses once: one pair, the leader first, under the names on Home.
        model.prefs.names = ["Sam", "Alex", "Jo"]
        let wins = NightResult(game: "Four in a Row", players: ["Sam", "Alex"], winners: ["Sam"], losers: ["Alex"])
        let loss = NightResult(game: "Vanish", players: ["Sam", "Alex"], winners: ["Alex"], losers: ["Sam"])
        let again = NightResult(game: "Box Out", players: ["Alex", "Sam"], winners: ["Sam"], losers: ["Alex"])
        model.recordNight(wins)
        model.recordNight(loss)
        model.recordNight(again)
        XCTAssertEqual(model.rivalries.count, 1)
        let rivalry = try XCTUnwrap(model.rivalries.first)
        XCTAssertEqual(rivalry.first, "Sam")
        XCTAssertEqual(rivalry.second, "Alex")
        XCTAssertEqual(rivalry.firstWins, 2)
        XCTAssertEqual(rivalry.secondWins, 1)

        // Plays are saved with the rest of the settings.
        let saved = try JSONEncoder().encode(model.prefs)
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: saved).plays["four"], 2)
        for key in ["scores.title", "scores.none", "scores.games", "scores.duels", "scores.hearts",
                    "scores.played", "scores.rivals", "scores.done", "home.scores", "home.scores.hint"] {
            XCTAssertFalse(L(key).hasPrefix(key), key)
        }
        // Every player gets a color, however many there are.
        _ = AppModel.playerColor(0)
        _ = AppModel.playerColor(11)
        _ = AppModel.playerColor(-1)
    }

    func testBadgesAreEarnedOnceAndKept() throws {
        let model = try freshModel()
        XCTAssertTrue(model.claimBadges().isEmpty)
        XCTAssertEqual(model.progress(.first), 0)

        // The first game earns the first badge, once.
        model.notePlayed(.four)
        XCTAssertEqual(model.claimBadges(), [.first])
        XCTAssertTrue(model.hasEarned(.first))
        XCTAssertTrue(model.claimBadges().isEmpty)

        // Three hearts earn Collector, and taking a heart back does not take the badge.
        model.toggleFavorite(.four)
        model.toggleFavorite(.blend)
        XCTAssertEqual(model.progress(.collector), 2)
        model.toggleFavorite(.fuse)
        XCTAssertEqual(model.claimBadges(), [.collector])
        model.toggleFavorite(.fuse)
        XCTAssertTrue(model.hasEarned(.collector))

        // Progress never runs past the goal, and ten games is Regular.
        for _ in 0..<12 {
            model.notePlayed(.vanish)
        }
        XCTAssertEqual(model.progress(.regular), AppModel.Badge.regular.goal)
        XCTAssertTrue(model.claimBadges().contains(.regular))
        XCTAssertEqual(model.progress(.explorer), 2)

        // Every badge has a name, a way to earn it and a picture that exists.
        for badge in AppModel.Badge.allCases {
            XCTAssertGreaterThan(badge.goal, 0)
            XCTAssertFalse(badge.title.hasPrefix("badge."), badge.rawValue)
            XCTAssertFalse(badge.how.hasPrefix("badge."), badge.rawValue)
        }
        for key in ["badge.earned", "badge.done", "scores.badges"] {
            XCTAssertFalse(L(key).hasPrefix(key), key)
        }
        XCTAssertTrue(L("badge.earned.many", ["n": "3"]).contains("3"))
    }

    func testPlayAgainRemembersTheLastGamesNewestFirst() throws {
        let model = try freshModel()
        XCTAssertTrue(model.recentGames.isEmpty)
        model.notePlayed(.four)
        model.notePlayed(.blend)
        model.notePlayed(.four)
        XCTAssertEqual(model.recentGames, [.four, .blend], "a game played again moves to the front, once")
        for game in HomeGame.allCases {
            model.notePlayed(game)
        }
        XCTAssertEqual(model.recentGames.count, AppModel.maxRecent)
        XCTAssertEqual(model.recentGames.first, HomeGame.allCases.last)
        XCTAssertEqual(Set(model.recentGames).count, AppModel.maxRecent)
        // Starting a game counts as playing it.
        model.startDuo(.vanish, names: ["Ann", "Bo"])
        XCTAssertEqual(model.recentGames.first, .vanish)
        model.endDuo()
        // A name the app no longer knows is skipped, not a crash.
        model.prefs.recent = ["nothing", "pits"]
        XCTAssertEqual(model.recentGames, [.pits])
    }

    func testHeadToHeadKeepsTheAllTimeScoreBetweenTwoNames() throws {
        let model = try freshModel()
        model.prefs.names = ["Ann", "Bo", "Cy"]
        XCTAssertEqual(model.headToHead("Ann", "Bo").first, 0)
        let annWins = NightResult(game: "four", players: ["Ann", "Bo"], winners: ["Ann"], losers: ["Bo"])
        model.recordNight(annWins)
        model.recordNight(annWins)
        XCTAssertEqual(model.headToHead("Ann", "Bo").first, 1, "the same screen showing twice is one game")
        model.nightMovesOn()
        model.recordNight(annWins)
        model.nightMovesOn()
        model.recordNight(NightResult(game: "pits", players: ["Ann", "Bo"], winners: ["Bo"], losers: ["Ann"]))
        let score = model.headToHead(" ann", "BO")
        XCTAssertEqual(score.first, 2)
        XCTAssertEqual(score.second, 1)
        let turned = model.headToHead("Bo", "Ann")
        XCTAssertEqual(turned.first, 1)
        XCTAssertEqual(turned.second, 2)
        XCTAssertEqual(model.headToHead("Ann", "Cy").first + model.headToHead("Ann", "Cy").second, 0)
        // A game without names on Home could be anybody, so it is not kept.
        model.nightMovesOn()
        model.recordNight(NightResult(game: "four", players: ["Pink", "Blue"], winners: ["Pink"], losers: ["Blue"]))
        XCTAssertEqual(model.headToHead("Pink", "Blue").first, 0)
        // Nor is a game with more than two players.
        model.nightMovesOn()
        model.recordNight(NightResult(game: "blend", players: ["Ann", "Bo", "Cy"], winners: ["Ann"], losers: ["Bo"]))
        XCTAssertEqual(model.headToHead("Ann", "Bo").first, 2)
        // It is saved with everything else.
        let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(model.prefs))
        XCTAssertEqual(saved.rivalry, model.prefs.rivalry)
        XCTAssertEqual(saved.rivalry.values.reduce(0, +), 3)
        model.resetHeadToHead()
        XCTAssertEqual(model.headToHead("Ann", "Bo").first, 0)
    }

    func testTheWelcomePagesShowOnceToNewPlayersOnly() throws {
        let model = try freshModel()
        XCTAssertFalse(model.prefs.seenWelcome)
        XCTAssertTrue(model.needsWelcome)
        model.finishWelcome()
        XCTAssertFalse(model.needsWelcome)
        let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(model.prefs))
        XCTAssertTrue(saved.seenWelcome)
        // Settings saved before the welcome pages existed: a phone with names on it has been here before.
        let old = try JSONDecoder().decode(Preferences.self, from: Data("{\"names\":[\"Ann\",\"Bo\"]}".utf8))
        XCTAssertTrue(old.seenWelcome)
        XCTAssertEqual(old.recent, [])
        let blank = try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8))
        XCTAssertFalse(blank.seenWelcome)
        XCTAssertEqual(WelcomeView.pages.count, 3)
        XCTAssertEqual(WelcomeView.pages.map(\.id), [0, 1, 2])
        for page in WelcomeView.pages {
            XCTAssertFalse(page.title.hasPrefix("welcome."))
            XCTAssertFalse(page.detail.hasPrefix("welcome."))
            XCTAssertFalse(page.detail.contains("{"), "every blank in the words is filled in")
        }
    }

    func testEveryGameIsOnTheAllGamesPageAndSearchFindsIt() {
        XCTAssertEqual(GameShelf.all.games.count, HomeGame.allCases.count)
        XCTAssertEqual(Set(GameShelf.all.games), Set(HomeGame.allCases))
        XCTAssertEqual(GameShelf.two.games, HomeGame.forTwo)
        XCTAssertEqual(Set(GameShelf.cards.games), Set([HomeGame.kings, .spoons, .cheat]))
        XCTAssertFalse(HomeGame.allCases.contains(.derby), "Horse Race is put away")
        XCTAssertFalse(HomeGame.allCases.contains(.bus), "Ride the Bus is put away")
        XCTAssertTrue(Set(GameShelf.party.games).isDisjoint(with: Set(GameShelf.cards.games)))
        XCTAssertFalse(GameShelf.party.games.isEmpty)
        XCTAssertEqual(GameShelf.cards.search("  "), GameShelf.cards.games, "an empty search is the group itself")
        XCTAssertEqual(GameShelf.cards.search("pebble"), [.pits], "a search looks through every group")
        XCTAssertTrue(GameShelf.all.search("SHORT fuse").contains(.fuse))
        XCTAssertTrue(GameShelf.all.search("zzzz").isEmpty)
        for shelf in GameShelf.allCases {
            XCTAssertFalse(shelf.title.hasPrefix("browse."))
        }
        // Only the newest batch wears the New tag.
        XCTAssertTrue(HomeGame.greatminds.isNew)
        XCTAssertFalse(HomeGame.pits.isNew)
        XCTAssertFalse(HomeGame.dares.isNew)
        XCTAssertFalse(HomeGame.blend.isNew)
        XCTAssertLessThan(HomeGame.fresh.count, HomeGame.allCases.count / 2)
        XCTAssertTrue(AppLinks.review.absoluteString.hasSuffix("action=write-review"))
        XCTAssertTrue(AppLinks.store.absoluteString.hasSuffix(AppLinks.appID))
        XCTAssertEqual(AppLinks.support.fragment, "support")
        XCTAssertEqual(AppLinks.privacy.fragment, "privacy")
        XCTAssertEqual(AppLinks.support.host, AppLinks.privacy.host)
        XCTAssertFalse(L("options.about.promise").hasPrefix("options."))
    }
}
