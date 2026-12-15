# Card Voice

How every card in this game should sound, and how to write more of them.

## The voice in one line

**The card is the friend who knows too much.** It is specific, deadpan, and a little smug, and it is always on the players' side. It sets people up to be funny. It never tries to be the joke itself.

## The seven rules

1. **The room is the punchline.** A card is a setup. The laugh comes from what a player does with it and how everyone else reacts. If only the person holding the phone is involved, the card is half finished.
2. **Specific beats superlative.** "Reveal your naughtiest secret" gives a player nothing to grab. "Search your messages for the word 'sorry' and read the most recent one" tells them exactly what to do and guarantees a story.
3. **Give someone else the power.** The best cards hand control to another player or to the group: they vote, they guess, they pick the contact, they decide whether to announce what you whispered.
4. **The phone is the loaded gun.** Camera roll, search history, screen time, Notes app, recently deleted, blocked list, payment captions. Everyone has one and everyone is nervous about it.
5. **Nothing but the room.** Every card must work in under a minute with phones and people only. No whipped cream, no ice cubes, no blindfolds, no "go find a stranger."
6. **One twist, at the end.** Short sentences. Plain instruction first, then the turn: "Call anyone and sing happy birthday. It is not their birthday."
7. **Tease choices, never bodies.** Roast how someone texts, dates, flirts, or spends money. Leave looks, weight, and identity alone. Touch cards always let the other player choose or veto.

## Card types that work

| Type | Shape | Example |
| --- | --- | --- |
| Expose | Show or read something real from your phone | Open your recently deleted photos. Show the top one. |
| Verdict | The group votes, ranks, or points | Everyone points at the worst texter in the room. |
| Guess | The group guesses first, then you confirm | The group guesses your body count one by one. |
| Aim | You say something true about another player | Which player did you misjudge when you first met? |
| Bit | A performance with a constraint | Review your last date like a one-star restaurant review. |
| Send | A message leaves the room | Text the last person who left you on read: "anyway." |
| Handoff | Another player gets control of something of yours | The player on your left renames one contact. It stays until tomorrow. |
| Linger | A rule that lasts until your next turn | Use your customer service voice until your next turn. |
| Contact | Flirty or physical, with a choice built in | Kiss a player of your choice. They choose where it lands. |

Aim for a mix. A deck that is all one type feels like a quiz.

## The difficulty ladder

Skipping costs more on easy cards, so the levels have to mean something.

- **Easy (3 strikes to skip):** You look silly or give an opinion. Nothing real is at risk. Almost nobody should skip these.
- **Medium (2 strikes):** You reveal something true, or one other player gets involved, or your phone comes out.
- **Hard (1 strike):** Something leaves the room (a text, a post, a call), or the group takes control, or there is real tension with another player. Skipping should feel reasonable.

Never reuse the same card at two levels.

## Deck flavors

- **Adults Only:** the flagship. Even mix of every card type.
- **Even Adultier:** flirty and physical. Eye contact, proximity, clothing, kisses. Funny first, tense second.
- **Girls Night:** the debrief. Exes, group chats, screenshots, lore, hype.
- **Guys Night:** loud physical stupidity and bragging rights.
- **Truths Only:** questions with a second half ("and what number do you usually give?").
- **Never Have I Ever:** oddly specific things that half the room has done. Petty and relatable outnumber explicit about two to one.

## Words that are banned

wildest, naughtiest, spiciest, hottest, juiciest, steamy, sultry, seductive, scandalous, craziest.

If a card needs one of these to sound exciting, the card has no idea in it yet.

## Test for a new card

1. Could a player start doing it within three seconds of reading it?
2. Is at least one other person involved, even just as the audience who votes?
3. Would changing one word turn it into a card already in the deck? If yes, cut it.
4. Is it under 130 characters?
5. Can the bravest and the shyest person at the party both do some version of it?

## Before and after

| Before | After |
| --- | --- |
| Reveal the spiciest text you've sent this week. | Read the flirtiest message you've ever sent, out loud, in a complete monotone. |
| Confess who you'd hook up with in this room. | Marry one player, hook up with one, block one. All three must be in this room. |
| Describe your worst date in three words. | Worst first date, in two parts: what happened, and why you agreed to a second one. |
| Never have I ever hooked up with someone in a garage. | Never have I ever said "I love you" first and gotten a "thank you." |
| Let the player to your right drizzle honey on your collarbone. | Stand nose to nose with a player of your choice for ten seconds. No kissing. That's the hard part. |

## Where the cards live

Cards are data, not code. Each deck is one file in `Dare/Content/en/decks/`, and `Dare/Content/manifest.json` lists the decks (color, emoji, free or premium, which game mode). Adding a card means adding one line to a deck file. Adding a language means copying the `en` folder, translating it, and listing the new language in the manifest.

A card looks like this:

```json
{"id": "party-143", "text": "{p} swaps seats with {a}. Nobody explains why.", "level": 2, "kind": "dare", "tags": ["touch"]}
```

| Field | What it does |
| --- | --- |
| `id` | Unique across all decks. Never reuse one. |
| `text` | The card. `{p}` is the player whose turn it is, `{a}` and `{b}` are other players picked at random. Prefer `{a}` over "the player on your left": the app knows names, seating charts do not. |
| `level` | 1 easy, 2 medium, 3 hard. Skipping costs 3, 2 or 1 strikes. Doing a hard card removes a strike. |
| `kind` | `dare`, `truth`, `rule` (stays on until that player's next turn), `vote` (everyone points, most fingers takes a strike), `duel` (`{p}` against `{a}`, loser takes a strike), `never`, `question`. |
| `seconds` | Optional. Puts a timer button on the card. |
| `tags` | Optional. `phone` (shows what is on a phone), `send` (a text, call or post leaves the room), `touch`, `strip`. Players can switch any of these off in Options, so tag honestly. |
| `family` | Group cards only. `true` when the card is safe for the family deck. |
