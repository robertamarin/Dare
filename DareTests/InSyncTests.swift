import XCTest
@testable import Dare

/// In Sync: one player answers a this-or-that about themselves, the rest guess what they picked.
final class InSyncTests: XCTestCase {
    private func act(_ rules: SyncRules, _ action: SyncRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private let questions = (0..<12).map { SyncQuestion(q: "Would {name} pick \($0)?", a: "This \($0)", b: "That \($0)") }

    func testARightGuessScoresAndTheHotSeatDoesNot() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions))
        XCTAssertEqual(rules.starSeat, 0)
        XCTAssertTrue(rules.isWaiting(for: 0))
        XCTAssertTrue(rules.isWaiting(for: 1))
        // The guess can come in first: the game still waits for the hot seat.
        act(rules, .pick(1), from: 1)
        XCTAssertEqual(rules.phase, .pick)
        XCTAssertFalse(rules.isWaiting(for: 1))
        act(rules, .pick(1), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, SyncRules.right])
        XCTAssertEqual(rules.sync, 100)
        let view = rules.view(for: 1)
        XCTAssertEqual(view.answer, 1)
        XCTAssertEqual(view.guesses.map(\.name), ["Bo"])
        XCTAssertTrue(view.allRight)
        XCTAssertEqual(view.scores.first?.name, "Bo")
    }

    func testAWrongGuessScoresNothing() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions))
        act(rules, .pick(0), from: 0)
        act(rules, .pick(1), from: 1)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, 0])
        XCTAssertEqual(rules.sync, 0)
        let view = rules.view(for: PartySeat.table)
        XCTAssertFalse(view.allRight)
        XCTAssertEqual(view.guesses.first?.right, false)
    }

    func testNothingLeaksBeforeTheReveal() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy"], questions: questions))
        act(rules, .pick(1), from: 0)
        act(rules, .pick(0), from: 1)
        let guesser = rules.view(for: 2)
        XCTAssertEqual(guesser.phase, .pick)
        XCTAssertNil(guesser.answer)
        XCTAssertTrue(guesser.guesses.isEmpty)
        XCTAssertNil(guesser.myPick)
        XCTAssertFalse(guesser.isStar)
        XCTAssertEqual(guesser.waitingFor, ["Cy"])
        XCTAssertNil(rules.view(for: PartySeat.table).myPick)
        XCTAssertEqual(rules.view(for: 0).myPick, 1)
        XCTAssertTrue(rules.view(for: 0).isStar)
    }

    func testTheQuestionCarriesTheHotSeatsName() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions))
        let view = rules.view(for: 1)
        XCTAssertTrue(view.question.contains("Ann"))
        XCTAssertFalse(view.question.contains("{name}"))
        XCTAssertEqual(view.options.count, 2)
        XCTAssertEqual(view.star, "Ann")
        XCTAssertFalse(rules.stepTitle(for: 0).isEmpty)
        XCTAssertTrue(rules.stepTitle(for: 1).contains("Ann"))
    }

    func testTheHotSeatGoesRoundAndEveryoneGetsTheSameTurns() throws {
        XCTAssertEqual(SyncRules.turnsEach(players: 2), 5)
        XCTAssertEqual(SyncRules.turnsEach(players: 3), 3)
        XCTAssertEqual(SyncRules.turnsEach(players: 5), 2)
        XCTAssertEqual(SyncRules.turnsEach(players: 12), 1)
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions))
        XCTAssertEqual(rules.rounds, 10)
        var stars: [Int] = []
        var asked: [String] = []
        for round in 1...10 {
            XCTAssertEqual(rules.round, round)
            stars.append(rules.starSeat)
            asked.append(rules.view(for: 0).options[0])
            act(rules, .pick(0), from: 0)
            act(rules, .pick(0), from: 1)
            XCTAssertEqual(rules.phase, .reveal)
            // Only the host moves the game on.
            act(rules, .next, from: 1)
            XCTAssertEqual(rules.phase, .reveal)
            act(rules, .next, from: 0)
        }
        XCTAssertEqual(stars, [0, 1, 0, 1, 0, 1, 0, 1, 0, 1])
        XCTAssertEqual(Set(asked).count, 10, "no question comes up twice in a game")
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [5 * SyncRules.right, 5 * SyncRules.right])
        XCTAssertEqual(rules.sync, 100)
        XCTAssertFalse(rules.canFinish)
    }

    func testInSyncIsTheShareOfRightGuesses() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy"], questions: questions))
        act(rules, .pick(0), from: 0)
        act(rules, .pick(0), from: 1)
        act(rules, .pick(1), from: 2)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, SyncRules.right, 0])
        XCTAssertEqual(rules.sync, 50)
        act(rules, .next, from: 0)
        XCTAssertEqual(rules.starSeat, 1)
        act(rules, .pick(1), from: 1)
        act(rules, .pick(1), from: 0)
        act(rules, .pick(1), from: 2)
        // Three right out of four.
        XCTAssertEqual(rules.sync, 75)
        XCTAssertEqual(rules.scores, [SyncRules.right, SyncRules.right, SyncRules.right])
    }

    func testAPickCountsOnceAndHasToBeOneOfTheTwo() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions))
        act(rules, .pick(2), from: 0)
        act(rules, .pick(-1), from: 0)
        XCTAssertTrue(rules.isWaiting(for: 0))
        act(rules, .pick(0), from: 0)
        act(rules, .pick(1), from: 0)
        XCTAssertEqual(rules.picks[0], 0)
        // The shared screen is nobody's seat.
        act(rules, .pick(1), from: PartySeat.table)
        XCTAssertEqual(rules.phase, .pick)
    }

    func testTheHostCanMoveOnWithoutAStraggler() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy"], questions: questions))
        let step = rules.step
        act(rules, .pick(0), from: 1)
        act(rules, .pick(0), from: 2)
        // Not without the hot seat's own answer.
        XCTAssertFalse(rules.canSkip)
        act(rules, .skipWaiting(step: step), from: 0)
        XCTAssertEqual(rules.phase, .pick)
        act(rules, .next, from: 0)
        XCTAssertEqual(rules.round, 1)

        let second = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy"], questions: questions))
        act(second, .pick(1), from: 0)
        XCTAssertFalse(second.canSkip)
        act(second, .pick(1), from: 1)
        XCTAssertTrue(second.canSkip)
        // A skip meant for another step, or from a guest, does nothing.
        act(second, .skipWaiting(step: second.step + 10), from: 0)
        act(second, .skipWaiting(step: second.step), from: 2)
        XCTAssertEqual(second.phase, .pick)
        act(second, .skipWaiting(step: second.step), from: 0)
        XCTAssertEqual(second.phase, .reveal)
        XCTAssertEqual(second.scores, [0, SyncRules.right, 0])
        XCTAssertEqual(second.view(for: 0).guesses.count, 1)
    }

    func testTheHotSeatPassesOnWhenTheyLeave() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy"], questions: questions))
        act(rules, .pick(0), from: 1)
        rules.setAway(0, true)
        XCTAssertEqual(rules.starSeat, 1)
        XCTAssertEqual(rules.phase, .pick)
        // The round starts over, so Bo answers about Bo now.
        XCTAssertTrue(rules.isWaiting(for: 1))
        XCTAssertFalse(rules.isWaiting(for: 0))
        act(rules, .pick(1), from: 1)
        act(rules, .pick(1), from: 2)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, 0, SyncRules.right])
        // Rounds two and three are Bo's and Cy's anyway. Round four would be Ann's: it skips to Bo.
        act(rules, .next, from: 0)
        XCTAssertEqual(rules.starSeat, 1)
        act(rules, .pick(0), from: 1)
        act(rules, .pick(0), from: 2)
        act(rules, .next, from: 0)
        XCTAssertEqual(rules.starSeat, 2)
        act(rules, .pick(0), from: 2)
        act(rules, .pick(0), from: 1)
        act(rules, .next, from: 0)
        XCTAssertEqual(rules.round, 4)
        XCTAssertEqual(rules.starSeat, 1)
    }

    func testOnOnePhoneTheGameEndsWhenOnlyTheHotSeatIsLeft() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions, onePhone: true))
        act(rules, .pick(0), from: 0)
        XCTAssertEqual(rules.phase, .pick)
        rules.setAway(1, true)
        XCTAssertEqual(rules.phase, .over, "nobody is left to guess, so the table is not left waiting")
    }

    func testOnPhonesTheHostCanStopWaitingForTheOnlyGuesser() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions))
        act(rules, .pick(0), from: 0)
        XCTAssertFalse(rules.canSkip)
        rules.setAway(1, true)
        XCTAssertEqual(rules.phase, .pick, "a dropped phone may come back")
        XCTAssertTrue(rules.canSkip)
        XCTAssertEqual(rules.view(for: 0).waitingFor, ["Bo"])
        act(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .over)
    }

    func testAGuesserLeavingDoesNotHoldUpTheRound() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy"], questions: questions))
        act(rules, .pick(0), from: 0)
        act(rules, .pick(0), from: 1)
        XCTAssertEqual(rules.phase, .pick)
        rules.setAway(2, true)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [0, SyncRules.right, 0])
    }

    func testFinishingEarlyDropsTheOpenRoundAndPlayAgainStartsClean() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo"], questions: questions))
        act(rules, .pick(0), from: 0)
        act(rules, .pick(0), from: 1)
        act(rules, .next, from: 0)
        act(rules, .pick(1), from: 1)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [0, SyncRules.right])
        XCTAssertEqual(rules.sync, 100)
        // Guests cannot start a new game.
        act(rules, .again, from: 1)
        XCTAssertEqual(rules.phase, .over)
        act(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .pick)
        XCTAssertEqual(rules.round, 1)
        XCTAssertEqual(rules.scores, [0, 0])
        XCTAssertEqual(rules.sync, 0)
        XCTAssertEqual(rules.starSeat, 0)
    }

    func testItNeedsTwoPlayersAndQuestions() {
        XCTAssertNil(SyncRules(players: ["Ann"], questions: questions))
        XCTAssertNil(SyncRules(players: ["Ann", "Bo"], questions: []))
        XCTAssertEqual(PartyGame.sync.minPlayers, 2)
        XCTAssertTrue(HomeGame.forTwo.contains(.sync))
    }

    func testBotsPlayAWholeGame() throws {
        let rules = try XCTUnwrap(SyncRules(players: ["Ann", "Bo", "Cy", "Di"], questions: questions))
        XCTAssertEqual(rules.rounds, 8)
        var turns = 0
        while rules.phase != .over && turns < 200 {
            turns += 1
            for seat in 0..<4 {
                if let action = SyncRules.bot(rules.view(for: seat)) {
                    act(rules, action, from: seat)
                }
            }
            if rules.phase == .reveal {
                act(rules, .next, from: 0)
            }
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.guessesMade, 8 * 3)
        XCTAssertEqual(rules.scores.reduce(0, +), rules.guessesRight * SyncRules.right)
    }

    func testTheQuestionsThatShipAreGood() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("sync", as: SyncFile.self))
        XCTAssertGreaterThanOrEqual(file.questions.count, 60)
        XCTAssertGreaterThanOrEqual(file.wild?.count ?? 0, 25)
        let all = file.questions + (file.wild ?? [])
        for question in all {
            XCTAssertTrue(question.q.contains("{name}"), question.q)
            XCTAssertFalse(question.a.isEmpty || question.b.isEmpty, question.q)
            XCTAssertNotEqual(question.a, question.b, question.q)
        }
        XCTAssertEqual(Set(all.map { $0.q + $0.a + $0.b }).count, all.count, "no question twice")
    }
}
