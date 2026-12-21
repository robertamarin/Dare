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
        // Everyone is waiting on the hot seat, so the host passes it to the next one along.
        XCTAssertTrue(rules.canSkip)
        act(rules, .skipWaiting(step: step), from: 0)
        XCTAssertEqual(rules.phase, .pick)
        XCTAssertEqual(rules.starSeat, 1)
        XCTAssertTrue(rules.picks.isEmpty)
        act(rules, .next, from: 0)
        XCTAssertEqual(rules.round, 1)
        // With the new hot seat still thinking and a guesser missing, there is nothing to skip.
        act(rules, .pick(0), from: 0)
        XCTAssertFalse(rules.canSkip)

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

/// Most Likely To: everyone votes for a name at once, and voting with the room scores.
final class MostLikelyTests: XCTestCase {
    private func act(_ rules: MostlyRules, _ action: MostlyRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    private let prompts = (0..<30).map { "do thing \($0)" }
    private let four = ["Ann", "Bo", "Cy", "Di"]

    func testVotingWithTheRoomScores() throws {
        let rules = try XCTUnwrap(MostlyRules(players: four, prompts: prompts))
        XCTAssertEqual(rules.rounds, 10)
        XCTAssertEqual(MostlyRules.rounds(players: 18), 8)
        XCTAssertTrue(rules.isWaiting(for: 0))
        XCTAssertEqual(rules.view(for: 0).choices.map(\.name), four, "you can vote for anyone, yourself included")
        act(rules, .pick(3), from: 0)
        XCTAssertFalse(rules.isWaiting(for: 0))
        XCTAssertEqual(rules.view(for: 0).myPick, "Di")
        XCTAssertTrue(rules.view(for: 1).tally.isEmpty, "no votes show before the count")
        // A second vote from the same seat changes nothing.
        act(rules, .pick(1), from: 0)
        XCTAssertEqual(rules.picks[0], 3)
        act(rules, .pick(3), from: 1)
        act(rules, .pick(3), from: 2)
        XCTAssertEqual(rules.phase, .vote)
        act(rules, .pick(0), from: 3)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.scores, [MostlyRules.withRoom, MostlyRules.withRoom, MostlyRules.withRoom, 0])
        let ann = rules.view(for: 0)
        XCTAssertEqual(ann.top, ["Di"])
        XCTAssertEqual(ann.tally.map(\.name), ["Di", "Ann"])
        XCTAssertEqual(ann.tally.first?.voters, ["Ann", "Bo", "Cy"])
        XCTAssertEqual(ann.gain, MostlyRules.withRoom)
        XCTAssertFalse(ann.everyone)
        XCTAssertFalse(ann.ownVote)
        let di = rules.view(for: 3)
        XCTAssertEqual(di.gain, 0)
        XCTAssertEqual(di.myPick, "Ann")
        XCTAssertEqual(rules.view(for: PartySeat.table).gain, 0)
        // Only the host moves the game on.
        act(rules, .next, from: 2)
        XCTAssertEqual(rules.phase, .reveal)
        act(rules, .next, from: 0)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertEqual(rules.round, 2)
        XCTAssertTrue(rules.picks.isEmpty)
    }

    func testATiedRoomSplitsThePoints() throws {
        let rules = try XCTUnwrap(MostlyRules(players: four, prompts: prompts))
        act(rules, .pick(1), from: 0)
        act(rules, .pick(0), from: 1)
        act(rules, .pick(1), from: 2)
        act(rules, .pick(0), from: 3)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.view(for: 0).top, ["Ann", "Bo"])
        XCTAssertEqual(rules.scores, Array(repeating: MostlyRules.splitRoom, count: 4))
        XCTAssertEqual(rules.view(for: 2).gain, MostlyRules.splitRoom)
    }

    func testAUnanimousVoteAndAVoteForYourself() throws {
        let rules = try XCTUnwrap(MostlyRules(players: ["Ann", "Bo", "Cy"], prompts: prompts))
        for seat in 0..<3 {
            act(rules, .pick(0), from: seat)
        }
        let view = rules.view(for: 1)
        XCTAssertEqual(view.top, ["Ann"])
        XCTAssertTrue(view.everyone)
        XCTAssertTrue(view.ownVote)
        XCTAssertEqual(rules.scores, [100, 100, 100])
        XCTAssertEqual(rules.named, [3, 0, 0])
    }

    func testTheClockAndTheHostCanCallTheVote() throws {
        let rules = try XCTUnwrap(MostlyRules(players: four, prompts: prompts))
        XCTAssertEqual(rules.view(for: 0).timeLimit, MostlyRules.voteSeconds)
        XCTAssertFalse(rules.canSkip)
        // Time runs out with nothing to count: a little more time, on a new clock.
        let first = rules.clock
        act(rules, .timeUp(step: rules.step, clock: first), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertEqual(rules.clock, first + 1)
        XCTAssertEqual(rules.view(for: 0).timeLimit, MostlyRules.extraSeconds)
        act(rules, .pick(2), from: 1)
        XCTAssertFalse(rules.canSkip, "one vote is not a room")
        // The old clock running out again is ignored. So is a guest calling time.
        act(rules, .timeUp(step: rules.step, clock: first), from: 0)
        act(rules, .timeUp(step: rules.step, clock: rules.clock), from: 1)
        XCTAssertEqual(rules.phase, .vote)
        // The extra time is up too: the one vote is the room.
        act(rules, .timeUp(step: rules.step, clock: rules.clock), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.view(for: 0).top, ["Cy"])
        XCTAssertEqual(rules.view(for: 0).myPick, nil)
        // The host's "Don't wait" needs two votes, and belongs to one step only.
        act(rules, .next, from: 0)
        act(rules, .pick(0), from: 1)
        act(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        act(rules, .pick(0), from: 2)
        XCTAssertTrue(rules.view(for: 0).canSkip)
        act(rules, .skipWaiting(step: rules.step - 10), from: 0)
        XCTAssertEqual(rules.phase, .vote)
        act(rules, .skipWaiting(step: rules.step), from: 0)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.view(for: 0).waitingFor, [])
    }

    func testAPhoneThatDropsDoesNotHoldUpTheVote() throws {
        let rules = try XCTUnwrap(MostlyRules(players: ["Ann", "Bo", "Cy"], prompts: prompts))
        act(rules, .pick(2), from: 0)
        act(rules, .pick(2), from: 1)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertEqual(rules.view(for: 0).waitingFor, ["Cy"])
        rules.setAway(2, true)
        XCTAssertEqual(rules.phase, .reveal, "everyone still here has voted")
        // Cy was not here to vote, and can still be the room's pick.
        XCTAssertEqual(rules.view(for: 0).top, ["Cy"])
        XCTAssertEqual(rules.scores, [100, 100, 0])
    }

    func testAWholeGameNamesItsMostNamedAndPlaysAgain() throws {
        let rules = try XCTUnwrap(MostlyRules(players: four, prompts: prompts))
        var asked: [String] = []
        for round in 1...rules.rounds {
            XCTAssertEqual(rules.round, round)
            asked.append(rules.view(for: 0).prompt)
            XCTAssertTrue(rules.view(for: 0).named.isEmpty)
            for seat in 0..<4 {
                act(rules, .pick(seat == 1 ? 2 : 1), from: seat)
            }
            XCTAssertEqual(rules.phase, .reveal)
            act(rules, .next, from: 0)
        }
        XCTAssertEqual(Set(asked).count, rules.rounds, "no question comes up twice in a game")
        XCTAssertEqual(rules.phase, .over)
        XCTAssertFalse(rules.canFinish)
        let end = rules.view(for: 0)
        XCTAssertEqual(end.named.map(\.name), ["Bo", "Cy"])
        XCTAssertEqual(end.named.first?.score, 3 * rules.rounds)
        XCTAssertEqual(end.scores.last?.name, "Bo", "Bo was the only one who never voted with the room")
        act(rules, .again, from: 1)
        XCTAssertEqual(rules.phase, .over, "only the host starts another game")
        act(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .vote)
        XCTAssertEqual(rules.round, 1)
        XCTAssertEqual(rules.scores, [0, 0, 0, 0])
        XCTAssertEqual(rules.named, [0, 0, 0, 0])
        XCTAssertFalse(asked.contains(rules.view(for: 0).prompt), "a second game asks new questions")
        // The host ends it early: the open vote is dropped.
        act(rules, .pick(0), from: 0)
        XCTAssertTrue(rules.canFinish)
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.scores, [0, 0, 0, 0])
    }

    func testALatecomerVotesAndCanBeVotedFor() throws {
        let rules = try XCTUnwrap(MostlyRules(players: ["Ann", "Bo", "Cy"], prompts: prompts))
        act(rules, .pick(1), from: 0)
        XCTAssertTrue(rules.admit("Di"))
        XCTAssertEqual(rules.players.count, 4)
        XCTAssertEqual(rules.view(for: 3).choices.count, 4)
        XCTAssertTrue(rules.isWaiting(for: 3))
        act(rules, .pick(3), from: 1)
        act(rules, .pick(3), from: 2)
        XCTAssertEqual(rules.phase, .vote, "the room waits for the newcomer's vote too")
        act(rules, .pick(3), from: 3)
        XCTAssertEqual(rules.phase, .reveal)
        XCTAssertEqual(rules.view(for: 3).top, ["Di"])
        XCTAssertEqual(rules.scores, [0, 100, 100, 100])
        // A full room, or a game that is over, takes nobody.
        let names = (0..<PartyGame.roomSize).map { "P\($0)" }
        let full = try XCTUnwrap(MostlyRules(players: names, prompts: prompts))
        XCTAssertFalse(full.admit("Late"))
        rules.finishNow()
        XCTAssertFalse(rules.admit("Eve"))
    }

    func testThePretendPlayersFinishAGame() throws {
        let names = (0..<12).map { "P\($0)" }
        let rules = try XCTUnwrap(MostlyRules(players: names, prompts: prompts))
        XCTAssertEqual(rules.rounds, 8)
        for _ in 0..<40 where rules.phase != .over {
            for seat in 0..<12 {
                if let action = MostlyRules.bot(rules.view(for: seat)) {
                    act(rules, action, from: seat)
                }
            }
            XCTAssertEqual(rules.phase, .reveal)
            XCTAssertEqual(rules.view(for: 0).tally.map(\.votes).reduce(0, +), 12)
            XCTAssertNil(MostlyRules.bot(rules.view(for: 0)))
            act(rules, .next, from: 0)
        }
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.named.reduce(0, +), 12 * 8)
    }

    func testTheQuestionsAndTheHostLinesShip() throws {
        let content = ContentStore.shared
        let file = try XCTUnwrap(content.partyFile("mostly", as: PromptList.self))
        XCTAssertGreaterThanOrEqual(file.prompts.count, 100)
        XCTAssertGreaterThanOrEqual(file.wild?.count ?? 0, 30)
        for prompt in file.prompts + (file.wild ?? []) {
            XCTAssertFalse(prompt.hasSuffix("?"), prompt)
            XCTAssertLessThanOrEqual(prompt.count, 64, prompt)
        }
        XCTAssertEqual(PartyGame.mostly.minPlayers, 3)
        XCTAssertEqual(PartyGame.mostly.maxPlayers, PartyGame.roomSize)
        XCTAssertEqual(HomeGame.mostly.party, .mostly)
        XCTAssertTrue(HomeGame.mostly.isNew)
        XCTAssertTrue(HomeGame.picks(players: 5).contains(.mostly))
        XCTAssertFalse(HomeGame.forTwo.contains(.mostly))
        for moment in ["intro.mostly", "mostly.pick", "mostly.sweep", "mostly.own"] {
            let line = try XCTUnwrap(HostSays(moment, ["name": "Ann"], salt: "test"), moment)
            XCTAssertFalse(line.contains("{"), line)
        }
        let split = try XCTUnwrap(HostSays("mostly.split", ["names": "Ann & Bo"], salt: "test"))
        XCTAssertTrue(split.contains("Ann & Bo"))
        for key in ["mostly.lead", "mostly.step", "mostly.pick.detail", "mostly.locked", "mostly.waiting", "mostly.suspense", "mostly.votes", "mostly.you.none", "mostly.named"] {
            XCTAssertFalse(L(key).hasPrefix("mostly."), key)
        }
        XCTAssertEqual(L("mostly.banner.detail", ["prompt": "burn toast"]), "Most likely to burn toast.")
    }
}
