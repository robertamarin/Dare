import XCTest
import UIKit
@testable import Dare

/// Tests for Four Kings: the rule deck where the fourth King does every punishment in the Crown.
final class KingsTests: XCTestCase {

    private let names = ["Ann", "Bo", "Cy"]

    private func kingsAct(_ rules: KingsRules, _ action: KingsRules.Action, from seat: Int) {
        rules.perform(PartyCoder.encode(action), from: seat)
    }

    /// A deck with these cards on top, in this order, and the rest of the 52 after them.
    private func kingsDeck(_ top: [(Int, PlayingCard.Suit)]) -> [PlayingCard] {
        let first = top.map { PlayingCard(rank: $0.0, suit: $0.1) }
        let rest = PlayingCard.fullDeck.filter { !first.contains($0) }
        return first + rest
    }

    /// Plays every turn with the bot until the finale, showing each view to `inspect` first.
    /// Returns the number of moves it took.
    @discardableResult
    private func kingsPlayOut(_ rules: KingsRules, limit: Int = 2000, inspect: (KingsRules.View) -> Void = { _ in }) -> Int {
        var moves = 0
        while rules.phase != .over && moves < limit {
            let seat = rules.current
            let view = rules.view(for: seat)
            inspect(view)
            guard let action = KingsRules.bot(view) else { break }
            kingsAct(rules, action, from: seat)
            moves += 1
        }
        return moves
    }

    func testSetUpNeedsTwoToTwelvePlayers() throws {
        XCTAssertNil(KingsRules(players: ["Solo"], content: .shared, settings: PartySettings()))
        XCTAssertNil(KingsRules(players: (0...PartyGame.kings.maxPlayers).map { "P\($0)" }, content: .shared, settings: PartySettings()))
        XCTAssertNotNil(KingsRules(players: ["Ann", "Bo"], content: .shared, settings: PartySettings()))
        let rules = try XCTUnwrap(KingsRules(players: names, content: .shared, settings: PartySettings()))
        XCTAssertEqual(rules.game, .kings)
        XCTAssertEqual(rules.phase, .draw)
        XCTAssertEqual(rules.current, 0)
        XCTAssertEqual(rules.deck.count, 52)
        XCTAssertEqual(Set(rules.deck).count, 52)
        XCTAssertEqual(rules.deck.filter { $0.rank == 13 }.count, 4)
        XCTAssertEqual(rules.strikes, [0, 0, 0])
        XCTAssertTrue(rules.canFinish)
        XCTAssertTrue(rules.isWaiting(for: 0), "the drawer has their turn on their own phone")
        XCTAssertFalse(rules.isWaiting(for: 1))
        let view = rules.view(for: 0)
        XCTAssertTrue(view.myTurn)
        XCTAssertFalse(rules.view(for: 1).myTurn)
        XCTAssertEqual(view.left, 52)
        XCTAssertEqual(view.kings, 0)
        XCTAssertEqual(view.nextName, "Bo")
        XCTAssertFalse(rules.stepTitle(for: 0).isEmpty)
        // The view travels between phones.
        let decoded = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, rules.viewData(for: 1)))
        XCTAssertEqual(decoded, rules.view(for: 1))
        // A drawer who left before drawing is passed over.
        rules.setAway(0, true)
        XCTAssertEqual(rules.current, 1)
        XCTAssertFalse(rules.isWaiting(for: 0))
        rules.setAway(0, false)
        XCTAssertEqual(rules.current, 1)
    }

    func testEveryCardDoesWhatItSays() throws {
        let deck = kingsDeck([
            (13, .spades), (2, .hearts), (8, .clubs), (11, .diamonds), (5, .spades),
            (12, .clubs), (13, .hearts), (13, .diamonds), (13, .clubs),
        ])
        let rules = try XCTUnwrap(KingsRules(players: names, content: .shared, settings: PartySettings(), deck: deck))

        // Only the drawer (or the host) draws, and only on this turn.
        kingsAct(rules, .draw(turn: rules.turn), from: 1)
        XCTAssertEqual(rules.phase, .draw)
        kingsAct(rules, .draw(turn: rules.turn + 1), from: 0)
        XCTAssertEqual(rules.phase, .draw)

        // King 1: Ann puts a punishment in the Crown.
        kingsAct(rules, .draw(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.phase, .card)
        XCTAssertEqual(rules.kings, 1)
        var drawn = try XCTUnwrap(rules.drawn)
        XCTAssertEqual(drawn.kind, .crown)
        XCTAssertEqual(drawn.kingNumber, 1)
        XCTAssertFalse(drawn.ideas.isEmpty, "the Crown offers punishments to pick from")
        XCTAssertEqual(rules.view(for: 0).history.count, 1)
        kingsAct(rules, .write(text: "  Sing\n loudly  ", turn: rules.turn), from: 0)
        XCTAssertEqual(rules.crown.map { $0.text }, ["Sing loudly"])
        XCTAssertEqual(rules.crown.first?.by, "Ann")
        kingsAct(rules, .write(text: "Again", turn: rules.turn), from: 0)
        XCTAssertEqual(rules.crown.count, 1, "one punishment per King")
        kingsAct(rules, .next(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.current, 1)
        XCTAssertEqual(rules.phase, .draw)

        // 2: Bo hands a dare to Cy, who skips it for two strikes.
        kingsAct(rules, .draw(turn: rules.turn), from: 1)
        drawn = try XCTUnwrap(rules.drawn)
        XCTAssertEqual(drawn.kind, .you)
        XCTAssertFalse(drawn.prompt.isEmpty, "a dare comes with the card")
        kingsAct(rules, .pick(seat: 1, turn: rules.turn), from: 1)
        XCTAssertNil(rules.drawn?.target, "you can't pick yourself")
        kingsAct(rules, .pick(seat: 2, turn: rules.turn), from: 1)
        XCTAssertEqual(rules.drawn?.target, 2)
        XCTAssertEqual(rules.drawn?.targetName, "Cy")
        kingsAct(rules, .strike(seat: 2, count: 2, turn: rules.turn), from: 1)
        XCTAssertEqual(rules.strikes, [0, 0, 2])
        kingsAct(rules, .strike(seat: 0, count: 1, turn: rules.turn), from: 2)
        XCTAssertEqual(rules.strikes, [0, 0, 2], "only the drawer or the host hands out strikes")
        kingsAct(rules, .strike(seat: 0, count: 9, turn: rules.turn), from: 1)
        XCTAssertEqual(rules.strikes, [0, 0, 2])
        kingsAct(rules, .next(turn: rules.turn), from: 1)
        XCTAssertEqual(rules.current, 2)

        // 8: Cy picks Ann as a mate, and mates share every strike.
        kingsAct(rules, .draw(turn: rules.turn), from: 2)
        XCTAssertEqual(rules.drawn?.kind, .mate)
        XCTAssertTrue(rules.mates.isEmpty)
        kingsAct(rules, .pick(seat: 0, turn: rules.turn), from: 2)
        XCTAssertEqual(Set(rules.mates), [0, 2])
        kingsAct(rules, .strike(seat: 0, count: 1, turn: rules.turn), from: 2)
        XCTAssertEqual(rules.strikes, [1, 0, 3])
        XCTAssertEqual(rules.view(for: 2).turnStrikes, 1)
        kingsAct(rules, .undo(turn: rules.turn), from: 2)
        XCTAssertEqual(rules.strikes, [0, 0, 2], "undo takes back both halves")
        kingsAct(rules, .strike(seat: 2, count: 1, turn: rules.turn), from: 0)
        XCTAssertEqual(rules.strikes, [1, 0, 3], "the host can hand out strikes too")
        kingsAct(rules, .next(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.current, 0)

        // Jack: Ann moves on without writing, so the first suggestion becomes the house rule.
        kingsAct(rules, .draw(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.drawn?.kind, .rule)
        kingsAct(rules, .next(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.houseRules.count, 1)
        XCTAssertFalse(rules.houseRules[0].text.isEmpty)

        // 5 and Queen hand out powers.
        kingsAct(rules, .draw(turn: rules.turn), from: 1)
        XCTAssertEqual(rules.thumbMaster, 1)
        XCTAssertEqual(rules.view(for: 0).thumbMaster, "Bo")
        kingsAct(rules, .next(turn: rules.turn), from: 1)
        kingsAct(rules, .draw(turn: rules.turn), from: 2)
        XCTAssertEqual(rules.questionMaster, 2)
        kingsAct(rules, .next(turn: rules.turn), from: 2)

        // Kings 2 and 3 fill the Crown, written or not.
        kingsAct(rules, .draw(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.kings, 2)
        kingsAct(rules, .next(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.crown.count, 2)
        kingsAct(rules, .draw(turn: rules.turn), from: 1)
        XCTAssertEqual(rules.kings, 3)
        kingsAct(rules, .write(text: "Moonwalk", turn: rules.turn), from: 1)
        kingsAct(rules, .next(turn: rules.turn), from: 1)
        XCTAssertEqual(rules.crown.map { $0.text }.last, "Moonwalk")

        // The fourth King: Cy does all three. That's the finale.
        kingsAct(rules, .draw(turn: rules.turn), from: 2)
        XCTAssertEqual(rules.phase, .over)
        XCTAssertEqual(rules.kings, 4)
        XCTAssertEqual(rules.crowned, [2])
        XCTAssertFalse(rules.endedEarly)
        XCTAssertFalse(rules.canFinish)
        XCTAssertFalse(rules.isWaiting(for: 2))
        let view = rules.view(for: 0)
        XCTAssertEqual(view.crowned, ["Cy"])
        XCTAssertEqual(view.crown.count, 3)
        XCTAssertEqual(view.mostStrikes, ["Cy"])
        XCTAssertNil(KingsRules.bot(rules.view(for: 2)), "bots wait for Play again")
        kingsAct(rules, .strike(seat: 0, count: 1, turn: rules.turn), from: 0)
        XCTAssertEqual(rules.strikes, [1, 0, 3], "no strikes after the finale")

        let night = NightResult.kings(view)
        XCTAssertEqual(night.losers, ["Cy"])
        XCTAssertEqual(night.winners, ["Bo"])

        // Play again: only the host, and the Crown's owner starts.
        kingsAct(rules, .again, from: 1)
        XCTAssertEqual(rules.phase, .over)
        kingsAct(rules, .again, from: 0)
        XCTAssertEqual(rules.phase, .draw)
        XCTAssertEqual(rules.current, 2)
        XCTAssertEqual(rules.kings, 0)
        XCTAssertTrue(rules.crown.isEmpty)
        XCTAssertTrue(rules.houseRules.isEmpty)
        XCTAssertTrue(rules.mates.isEmpty)
        XCTAssertNil(rules.thumbMaster)
        XCTAssertEqual(rules.strikes, [0, 0, 0])
        XCTAssertEqual(rules.deck.count, 52)
        XCTAssertEqual(rules.gamesPlayed, 1)
    }

    func testBotsPlayAFullRoomGameToTheFourthKing() throws {
        let room = PartyRoom(host: "Host", device: "host", game: .kings, network: false)
        for name in ["Ava", "Ben", "Cleo"] {
            room.addBot(BotLink(name: name, delay: 0))
        }
        room.start()
        XCTAssertEqual(room.stage, .playing)
        var moves = 0
        var view = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertEqual(view.players.count, 4)
        while view.phase != .over && moves < 2000 {
            if let action = KingsRules.bot(view) {
                room.send(PartyCoder.encode(action), seat: 0)
            } else {
                // Never stuck: the host can always move a turn on.
                room.send(PartyCoder.encode(KingsRules.Action.skip(turn: view.turn)), seat: 0)
            }
            moves += 1
            view = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, try XCTUnwrap(room.views[0])))
        }
        XCTAssertEqual(view.phase, .over)
        XCTAssertEqual(view.kings, KingsRules.kingsToEnd)
        XCTAssertEqual(view.crown.count, KingsRules.kingsToEnd - 1, "every King before the last filled the Crown")
        XCTAssertEqual(view.crowned.count, 1)
        XCTAssertFalse(view.endedEarly)
        XCTAssertEqual(view.drawn?.kind, .crown)
        XCTAssertEqual(view.drawn?.kingNumber, KingsRules.kingsToEnd)
        XCTAssertFalse(room.canFinish)

        room.playAgain(PartyCoder.encode(KingsRules.Action.again))
        view = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, try XCTUnwrap(room.views[0])))
        XCTAssertNotEqual(view.phase, .over)
        XCTAssertEqual(view.games, 1)
    }

    func testHostCanFinishEarly() throws {
        let deck = kingsDeck([(4, .spades), (7, .hearts), (9, .clubs)])
        let rules = try XCTUnwrap(KingsRules(players: names, content: .shared, settings: PartySettings(), deck: deck))
        kingsAct(rules, .draw(turn: rules.turn), from: 0)
        XCTAssertEqual(rules.drawn?.kind, .floor)
        kingsAct(rules, .strike(seat: 1, count: 2, turn: rules.turn), from: 0)
        kingsAct(rules, .next(turn: rules.turn), from: 0)
        kingsAct(rules, .draw(turn: rules.turn), from: 1)
        XCTAssertEqual(rules.drawn?.kind, .heaven)
        kingsAct(rules, .strike(seat: 2, count: 1, turn: rules.turn), from: 1)
        XCTAssertTrue(rules.canFinish)
        let turn = rules.turn
        rules.finishNow()
        XCTAssertEqual(rules.phase, .over)
        XCTAssertTrue(rules.endedEarly)
        XCTAssertEqual(rules.crowned, [1], "most strikes takes the Crown")
        XCTAssertFalse(rules.canFinish)
        kingsAct(rules, .next(turn: turn), from: 1)
        XCTAssertEqual(rules.phase, .over, "a late tap does nothing")
        let view = rules.view(for: PartySeat.table)
        XCTAssertEqual(view.crowned, ["Bo"])
        XCTAssertEqual(view.mostStrikes, ["Bo"])
        XCTAssertEqual(rules.strikes, [0, 2, 1])
        kingsAct(rules, .again, from: PartySeat.table)
        XCTAssertEqual(rules.phase, .draw)
        XCTAssertEqual(rules.current, 1)

        // Ending before anyone took a strike leaves the Crown with nobody.
        let calm = try XCTUnwrap(KingsRules(players: names, content: .shared, settings: PartySettings()))
        calm.finishNow()
        XCTAssertEqual(calm.phase, .over)
        XCTAssertTrue(calm.crowned.isEmpty)
        XCTAssertTrue(calm.view(for: 0).mostStrikes.isEmpty)
        XCTAssertTrue(NightResult.kings(calm.view(for: 0)).losers.isEmpty)
    }

    func testOnePhonePlaysFromTheTableWithNoCurtain() throws {
        let room = try XCTUnwrap(PartyRoom(pass: .kings, names: ["Ann", "Bo", "Cy", "Di"]))
        XCTAssertTrue(room.waiting.isEmpty, "nothing is secret, so the phone stays in the middle")
        var view = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
        XCTAssertTrue(view.onePhone)
        var moves = 0
        while view.phase != .over && moves < 2000 {
            let action = try XCTUnwrap(KingsRules.bot(view))
            room.send(PartyCoder.encode(action), seat: PartySeat.table)
            XCTAssertTrue(room.waiting.isEmpty)
            moves += 1
            view = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
        }
        XCTAssertEqual(view.phase, .over)
        XCTAssertEqual(view.kings, KingsRules.kingsToEnd)
        XCTAssertEqual(view.crown.count, KingsRules.kingsToEnd - 1)
        XCTAssertEqual(view.crowned.count, 1)

        room.playAgain(PartyCoder.encode(KingsRules.Action.again))
        view = try XCTUnwrap(PartyCoder.decode(KingsRules.View.self, try XCTUnwrap(room.views[PartySeat.table])))
        XCTAssertEqual(view.phase, .draw)
        XCTAssertEqual(view.left, 52)
    }

    func testChillAndClassicStayClean() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("kings", as: KingsFile.self))
        var grown = Set<String>()
        for list in [file.wildDares, file.wildNevers, file.wildCategories, file.wildRhymes, file.wildRules, file.wildPunishments] {
            grown.formUnion(list ?? [])
        }
        let wildTitles = Set((file.wildCards ?? [:]).values.map { $0.title })
        XCTAssertFalse(grown.isEmpty)

        XCTAssertEqual(KingsRules.wildChance(share: 0, progress: 0), 0)
        XCTAssertEqual(KingsRules.wildChance(share: 0, progress: 1), 0)
        // Rising starts clean and heats up as the deck thins.
        XCTAssertEqual(KingsRules.wildChance(share: 0.45, progress: 0), 0)
        XCTAssertGreaterThan(KingsRules.wildChance(share: 0.45, progress: 0.9), KingsRules.wildChance(share: 0.45, progress: 0.3))
        XCTAssertGreaterThan(KingsRules.wildChance(share: 0.8, progress: 0), 0.5)

        // Chill and Classic both mix in no grown-up content at all.
        for _ in 0..<4 {
            let rules = try XCTUnwrap(KingsRules(players: names, content: .shared, settings: PartySettings(wild: 0)))
            kingsPlayOut(rules) { view in
                guard let drawn = view.drawn else { return }
                XCTAssertFalse(drawn.wild)
                XCTAssertFalse(wildTitles.contains(drawn.title), drawn.title)
                XCTAssertFalse(grown.contains(drawn.prompt), drawn.prompt)
                for idea in drawn.ideas {
                    XCTAssertFalse(grown.contains(idea), idea)
                }
            }
            XCTAssertEqual(rules.phase, .over)
        }

        // A wild night does get wild.
        var wildCards = 0
        for _ in 0..<2 {
            let rules = try XCTUnwrap(KingsRules(players: names, content: .shared, settings: PartySettings(wild: 0.8)))
            kingsPlayOut(rules) { view in
                if view.phase == .card, view.drawn?.wild == true {
                    wildCards += 1
                }
            }
        }
        XCTAssertGreaterThan(wildCards, 0)
    }

    func testEveryCardHasItsOwnStickerAndColor() {
        let kinds = KingsRules.Kind.allCases
        XCTAssertEqual(kinds.count, 13)
        XCTAssertEqual(Set(kinds.map { $0.sticker }).count, kinds.count, "every card type has its own sticker")
        for kind in kinds {
            XCTAssertNotNil(UIImage(named: kind.sticker), "\(kind.sticker) is in the asset catalog")
        }
        var art = [KingsArt.crown, KingsArt.crownEmpty, "Icon-game-kings"]
        art += (0...3).map { KingsArt.pot($0) }
        for name in art {
            XCTAssertNotNil(UIImage(named: name), "\(name) is in the asset catalog")
        }
        XCTAssertEqual(KingsArt.pot(-1), "Icon-kings-pot0")
        XCTAssertEqual(KingsArt.pot(9), "Icon-kings-pot3", "a full pot stays full")
    }

    func testContentHasNoDrinkingAndNoDashes() throws {
        let file = try XCTUnwrap(ContentStore.shared.partyFile("kings", as: KingsFile.self))
        XCTAssertGreaterThanOrEqual(file.dares?.count ?? 0, 30)
        XCTAssertGreaterThanOrEqual(file.nevers?.count ?? 0, 30)
        XCTAssertGreaterThanOrEqual(file.categories?.count ?? 0, 30)
        XCTAssertGreaterThanOrEqual(file.rhymes?.count ?? 0, 20)
        XCTAssertGreaterThanOrEqual(file.rules?.count ?? 0, 20)
        XCTAssertGreaterThanOrEqual(file.punishments?.count ?? 0, 20)
        var all: [String] = []
        for list in [file.dares, file.wildDares, file.nevers, file.wildNevers, file.categories, file.wildCategories,
                     file.rhymes, file.wildRhymes, file.rules, file.wildRules, file.punishments, file.wildPunishments] {
            all += list ?? []
        }
        for card in (file.wildCards ?? [:]).values {
            all += [card.title, card.rule]
        }
        for kind in KingsRules.Kind.allCases {
            let title = L("kings.card.\(kind.rawValue).title")
            XCTAssertNotEqual(title, "kings.card.\(kind.rawValue).title", "every card has a name")
            all += [title, L("kings.card.\(kind.rawValue).rule", ["name": "Ann"])]
        }
        // The wild cards only replace cards that exist.
        for key in (file.wildCards ?? [:]).keys {
            XCTAssertNotNil(KingsRules.Kind(rawValue: key), key)
        }
        let banned: Set<String> = ["drink", "drinks", "drinking", "drunk", "alcohol", "beer", "wine", "booze", "vodka", "tequila", "liquor", "chug", "sip", "shots", "cup"]
        for text in all {
            XCTAssertFalse(text.contains("--") || text.contains("\u{2013}") || text.contains("\u{2014}"), text)
            XCTAssertLessThanOrEqual(text.count, 220, text)
            let words = text.lowercased().split { !$0.isLetter }.map(String.init)
            XCTAssertTrue(banned.isDisjoint(with: words), text)
        }
        let rules = (file.rules ?? []) + (file.wildRules ?? []) + (file.punishments ?? []) + (file.wildPunishments ?? [])
        XCTAssertTrue(rules.allSatisfy { $0.count <= KingsRules.maxText }, "suggestions fit the text box")

        let host = try XCTUnwrap(ContentStore.shared.partyFile("host", as: [String: [String]].self))
        XCTAssertGreaterThanOrEqual(host["intro.kings"]?.count ?? 0, 2)
        var moments = ["kings.first", "kings.edge", "kings.king1", "kings.king2", "kings.king3", "kings.fourth", "kings.early", "kings.clean"]
        for kind in KingsRules.Kind.allCases where kind != .crown {
            moments.append("kings.drew." + kind.rawValue)
        }
        for moment in moments {
            XCTAssertGreaterThanOrEqual(host[moment]?.count ?? 0, 4, moment)
        }
        XCTAssertEqual(L("party.kings.title"), "Four Kings")
    }
}
