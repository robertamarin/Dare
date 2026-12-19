import XCTest
@testable import Dare

/// Face Off: the match score, and the rules of each of the five duels.
final class FaceOffTests: XCTestCase {

    // MARK: The match

    func testFirstToThreeWinsTheMatch() {
        var match = FaceOffMatch(names: ["Ann", "Bo"], order: [.draw, .race, .tug, .flip, .puck])
        XCTAssertEqual(match.duel, .draw)
        match.finish(winner: 0)
        match.finish(winner: 1)
        XCTAssertEqual(match.duel, .tug)
        XCTAssertFalse(match.isOver)
        match.finish(winner: 0)
        match.finish(winner: 0)
        XCTAssertTrue(match.isOver)
        XCTAssertEqual(match.winner, 0)
        XCTAssertEqual(match.loser, 1)
        XCTAssertEqual(match.wins, [3, 1])
        // Nothing counts after the match is won.
        match.finish(winner: 1)
        XCTAssertEqual(match.wins, [3, 1])
    }

    func testADrawScoresNobodyAndMovesOn() {
        var match = FaceOffMatch(names: ["Ann", "Bo"], order: [.flip, .race])
        match.finish(winner: nil)
        XCTAssertEqual(match.wins, [0, 0])
        XCTAssertEqual(match.duel, .race)
        // The bag goes round again when it runs out.
        match.finish(winner: nil)
        XCTAssertEqual(match.duel, .flip)
    }

    func testAMatchAlwaysHasTwoNamesAndEveryDuel() {
        let match = FaceOffMatch(names: ["Ann"])
        XCTAssertEqual(match.names.count, 2)
        XCTAssertEqual(match.names[0], "Ann")
        XCTAssertFalse(match.names[1].isEmpty)
        XCTAssertEqual(Set(match.order), Set(Duel.allCases))
        XCTAssertEqual(FaceOffMatch(names: ["Ann", "Bo", "Cy"]).names, ["Ann", "Bo"])
    }

    // MARK: Quick Draw

    func testQuickDrawFirstTapAfterTheFlashWins() {
        var draw = QuickDraw()
        draw.go()
        draw.tap(1)
        XCTAssertEqual(draw.winner, 1)
        XCTAssertNil(draw.jumped)
        // The slower tap changes nothing.
        draw.tap(0)
        XCTAssertEqual(draw.winner, 1)
    }

    func testQuickDrawTappingEarlyLoses() {
        var draw = QuickDraw()
        draw.tap(0)
        XCTAssertEqual(draw.jumped, 0)
        XCTAssertEqual(draw.winner, 1)
        // The flash never comes once the duel is decided.
        draw.go()
        XCTAssertFalse(draw.live)
    }

    // MARK: Tap Race

    func testTapRaceFirstToTheGoal() {
        var race = TapRace(goal: 3)
        race.tap(0)
        race.tap(1)
        race.tap(1)
        XCTAssertNil(race.winner)
        XCTAssertEqual(race.progress(1), 2.0 / 3.0, accuracy: 0.001)
        race.tap(1)
        XCTAssertEqual(race.winner, 1)
        race.tap(0)
        XCTAssertEqual(race.taps, [1, 3])
    }

    // MARK: Tug of War

    func testTugOfWarPullsTowardTheTapper() {
        var tug = TugOfWar(reach: 2)
        tug.tap(0)
        tug.tap(1)
        XCTAssertEqual(tug.pull, 0)
        tug.tap(1)
        XCTAssertEqual(tug.position, -0.5, accuracy: 0.001)
        tug.tap(1)
        XCTAssertEqual(tug.winner, 1)
        tug.tap(0)
        XCTAssertEqual(tug.pull, -2)
    }

    // MARK: Memory Flip

    func testMemoryFlipAPairScoresAndKeepsTheTurn() {
        var flip = MemoryFlip(cards: [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5], first: 0)
        XCTAssertTrue(flip.pick(0))
        XCTAssertTrue(flip.pick(1))
        XCTAssertEqual(flip.found, [1, 0])
        XCTAssertEqual(flip.turn, 0)
        XCTAssertFalse(flip.waiting)
        XCTAssertTrue(flip.isUp(0))
        // A card that is taken cannot be picked again.
        XCTAssertFalse(flip.pick(0))
    }

    func testMemoryFlipAMissPassesTheTurn() {
        var flip = MemoryFlip(cards: [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5], first: 0)
        flip.pick(0)
        flip.pick(2)
        XCTAssertTrue(flip.waiting)
        // Nothing can be flipped while the miss is showing.
        XCTAssertFalse(flip.pick(4))
        flip.settle()
        XCTAssertFalse(flip.isUp(0))
        XCTAssertEqual(flip.turn, 1)
        XCTAssertEqual(flip.found, [0, 0])
    }

    func testMemoryFlipEndsWithAWinnerOrADraw() {
        var flip = MemoryFlip(cards: [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5], first: 1)
        for index in 0..<12 {
            flip.pick(index)
        }
        XCTAssertTrue(flip.isOver)
        XCTAssertEqual(flip.found, [0, 6])
        XCTAssertEqual(flip.winner, 1)

        var level = MemoryFlip(cards: [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5], first: 0)
        for index in 0..<6 {
            level.pick(index)
        }
        // A miss hands the turn over, then the other player takes the last three pairs.
        level.pick(6)
        level.pick(8)
        level.settle()
        for index in 6..<12 {
            level.pick(index)
        }
        XCTAssertTrue(level.isOver)
        XCTAssertEqual(level.found, [3, 3])
        XCTAssertNil(level.winner)
    }

    func testAFreshMemoryFlipHasSixPairs() {
        let flip = MemoryFlip()
        XCTAssertEqual(flip.cards.count, 12)
        for picture in 0..<MemoryFlip.pairs {
            XCTAssertEqual(flip.cards.filter { $0 == picture }.count, 2)
        }
    }

    // MARK: Puck Shot

    func testAPuckShotUpTheMiddleScoresForTheBottomPlayer() {
        var table = PuckTable(length: 1.8, serveTo: 1)
        // Both paddles out of the way.
        table.aim(0, at: Vec(x: 0.1, y: 1.7))
        table.aim(1, at: Vec(x: 0.9, y: 0.1))
        table.shoot(Vec(x: 0, y: -2))
        for _ in 0..<600 where table.scorer == nil {
            table.step(1.0 / 120)
        }
        XCTAssertEqual(table.scorer, 0)
    }

    func testAPuckBouncesOffTheEndWallBesideTheGoal() {
        var table = PuckTable(length: 1.8, serveTo: 0)
        // Both paddles out of the way, on the right.
        table.aim(0, at: Vec(x: 0.9, y: 1.7))
        table.aim(1, at: Vec(x: 0.9, y: 0.1))
        // Down and to the left: it reaches the bottom wall well outside the goal mouth.
        table.shoot(Vec(x: -1, y: 2))
        for _ in 0..<80 {
            table.step(1.0 / 120)
        }
        XCTAssertNil(table.scorer)
        XCTAssertLessThan(table.speed.y, 0)
        XCTAssertLessThan(table.puck.y, 1.8)
    }

    func testAPaddleKnocksThePuckAway() {
        var table = PuckTable(length: 1.8, serveTo: 0)
        let start = table.puck
        // The bottom player's paddle drives up into the puck.
        var y = 1.5
        for _ in 0..<40 {
            y = max(start.y + 0.02, y - 0.01)
            table.aim(0, at: Vec(x: 0.5, y: y))
            table.step(1.0 / 120)
        }
        XCTAssertNil(table.scorer)
        XCTAssertLessThan(table.puck.y, start.y)
        XCTAssertLessThan(table.speed.y, 0)
    }

    func testAPaddleStaysInItsOwnHalf() {
        var table = PuckTable(length: 1.8, serveTo: 0)
        table.aim(0, at: Vec(x: 0.5, y: 0.1))
        table.aim(1, at: Vec(x: 2, y: 1.7))
        table.step(1.0 / 120)
        XCTAssertGreaterThanOrEqual(table.paddles[0].y, 0.9)
        XCTAssertLessThanOrEqual(table.paddles[1].y, 0.9)
        XCTAssertLessThanOrEqual(table.paddles[1].x, 1)
    }

    // MARK: A whole match

    func testTheGameWalksFromIntroToTheEnd() {
        let game = FaceOffGame(names: ["Ann", "Bo"], quick: true)
        XCTAssertEqual(game.phase, .intro)
        XCTAssertEqual(game.duel, .draw)
        XCTAssertNil(game.nightResult)
        // Touches before the duel starts do nothing.
        game.touch(DuelTouch(kind: .down, finger: 1, point: CGPoint(x: 100, y: 700), size: CGSize(width: 390, height: 760)))
        XCTAssertEqual(game.phase, .intro)
        XCTAssertNil(game.draw.winner)
    }
}
