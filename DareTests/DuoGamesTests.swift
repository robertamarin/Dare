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
        game.rematch()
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

    // MARK: On Home

    func testTheGamesForTwoAreOnHomeWithTheirWords() {
        for game in [HomeGame.faceoff, .snap, .four, .showdown] {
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
}
