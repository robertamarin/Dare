# Card games for Dare Daddy

Research for the question "what games can also be played with a deck of cards, things like Spoons?" Two angles: (A) the classic party card games and how each could live in the app, and (B) the five best fits, with design sketches for the top two. Sources are numbered and listed at the bottom.

## The short answer

1. **Four Kings (a Kings / Ring of Fire style rule deck).** Size M. The phone is the deck, every card is a rule, the fourth King does the pot of punishments on camera.
2. **Spoons (digital).** Size L. Everyone passes cards on their own phone, a spoon quietly vanishes, and the slowest person in the room gets a letter.
3. **Horse Race.** Size S. Four aces race across the TV, everyone bets strikes on a suit, and the Host calls the race.
4. **Ride the Bus.** Size S. Red or black, higher or lower, inside or outside, suit. Lose and you ride the bus (the punishment). Works on one phone.
5. **Cheat (Bluff).** Size M. Your hand is on your phone, the pile is on the TV, and anyone can call "Cheat!". A busted liar takes a dare.

Quick win that is not a new game: a **Real Deck mode** (size S) that keeps score for any game played with a physical deck (letters like SPOON or PIG, who lost the round, timers) and hands the final loser the stakes. See the end of section B.

## Two rules before building anything

**1. No drinking, ever.** App Store guideline 1.4.3 bars apps that encourage excessive alcohol consumption, and developers report drinking game apps being rejected even after removing the word "drink" [17]. Most of these games are usually played as drinking games (Kings, Horse Race, Ride the Bus). Dare Daddy is already "the dare game where nobody has to drink", so every "drink" becomes a strike, a dare from our decks, or a share of the stakes. Never mention alcohol in card text, art or the store listing.

**2. Use folk names, not product names.** All the games below are traditional and public domain. Avoid these names, which belong to commercial products or are crude:

| Avoid | Why | Use instead |
|:-|:-|:-|
| Kings Cup, King's Cup | Several trademark filings; KING'S CUP EXTREME is a live registration [18]. Also reads as a drinking game | Four Kings (a folk alt name [4]), The Crown |
| Ring of Fire | Drinking game association, plus a famous song title | (same as above) |
| UNO | Mattel's trademark; UNO is a commercial version of Crazy Eights [10] | Crazy Eights |
| Dutch Blitz, Ligretto | Commercial boxed cousins of Nertz | Nertz, Race Solitaire |
| The Great Dalmuti | Commercial cousin of President | President |
| Giant Spoons | Commercial boxed Spoons product [20] | Spoons |
| Killer Wink | Commercial product name [16] | Wink Murder |
| Asshole, Shithead, Egyptian Rat Screw, Bullshit | Crude folk names, bad for the store and for Chill heat | President, Palace, Slap, Cheat |

## A. The classic party card games

### At a glance

Companion = the group plays with a real deck and the app adds the host, rules, timers, letters and punishments. Digital = each phone is a hand and the TV is the table. "One phone" = works on a single phone passed around or sitting in the middle.

| Game | Players | Companion | Digital | One phone | The hard part |
|:-|:-|:-|:-|:-|:-|
| Spoons | 3 to 12 | Good | Great, but hard | Companion only | Real-time passing and a fair grab over Wi-Fi |
| Pig / Donkey | 3 to 13 | Good | Great (Spoons engine) | Companion only | Same as Spoons |
| Kemps | 4 to 8 (teams of 2) | Good | Good (Spoons engine) | Companion only | Signals happen in real life, that is the point |
| Four Kings (Kings rules) | 3 to 12 | Great | Great | Great | Replacing drinks; editing rules |
| Horse Race | 2 to 12 | Good | Great | Great | Nothing, it is a spectacle |
| Ride the Bus / Higher or Lower | 2 to 8 | Good | Great | Great | Many look-alike apps already exist |
| Egyptian Ratscrew (Slap) | 2 to 6 | OK | Good, but hard | No | Simultaneous slaps, timing fairness |
| Slapjack / Snap | 2 to 6 | OK | Good, but hard | No | Same as Slap, and a bit young |
| Speed / Spit | 2 | Poor | OK | No | Two players only, pure real time |
| Nertz | 2 to 8 | Poor | Hard | No | Real-time shared piles, a lot of UI |
| Cheat (Bluff, I Doubt It) | 3 to 10 | OK | Great | No (too many hand-offs) | Turn order and big hands on small screens |
| President | 4 to 8 | OK | Good | No | Long game, card trading UI |
| Palace / Shed | 2 to 6 | OK | Good | No | Three card zones per player |
| Crazy Eights | 2 to 8 | Poor | Good | No | Plain without twists; UNO comparisons |
| Mao | 4 to 10 | Good (secret rules) | Great (the app is the judge) | No | Teaching a game whose rules are secret |
| Go Fish / Old Maid | 2 to 6 | Poor | OK | No | Kid games; Old Maid has a nice loser hook |
| Wink Murder (with cards) | 6+ | Great | Good | Great | Mostly done already by our Mafia / Imposter |

### Grab and race games

**Spoons** [1][2][3]
- How it plays: everyone holds four cards and passes one to the left as fast as they can. Get four of a kind and grab a spoon from the middle; there is one spoon fewer than players, so everyone scrambles and the one left empty-handed gets a letter of S P O O N.
- Party fun: musical chairs with cards. You split your attention between your hand and the spoons, and the best moments are the players still sorting cards long after the spoons are gone [3]. Sneaky grabs and fake grabs are common house rules [1].
- Companion: the group uses a real deck and real spoons; the app tracks letters, roasts the slow, and runs the stakes at the end.
- Digital: each phone is a hand, the spoons sit on every screen and on the TV. See the full sketch in section B.
- Hard part: continuous passing and a fair "who grabbed first". See "The real-time problem" below.
- Name: folk, free to use. Avoid "Giant Spoons" (boxed product).

**Pig, Donkey and cousins** [1]
- How it plays: Spoons without spoons. Get four of a kind and quietly touch your nose (Pig) or slam your hand down (the Bosnian version, Vatra); the last to copy loses a letter of P I G or D O N K E Y. Pagat notes a Bosnian version where the loser takes a physical punishment set by the cards [1].
- Party fun: same chaos, and you can play it anywhere with no props.
- App fit: a mode of the Spoons engine. The "grab" becomes a nose emoji you tap, or in Companion mode the app just tracks letters.

**Kemps** [15]
- How it plays: Spoons in teams of two. When you get four of a kind you give your partner a secret signal you agreed on beforehand, and they shout "Kemps!". Opponents who spot your signal can shout "Stop Kemps!" first.
- Party fun: inventing ridiculous secret signals and catching the other team's.
- App fit: digital hands on phones, signals happen across the room, and a big "KEMPS" button. A cheap add-on once the Spoons engine exists. The app can validate calls instantly because it knows every hand.

**Egyptian Ratscrew, here "Slap"** [5]
- How it plays: everyone flips cards onto a central pile in turn; slap the pile on a double (two of a rank in a row) or a sandwich (a double with one card between) to win it. Face cards force the next player to answer with a face card within a few tries.
- Party fun: loud, physical, hands everywhere.
- App fit: digital works with the TV as the pile and a slap button on every phone, but it lives or dies on timing fairness (same fix as Spoons). Companion mode adds little. A later game once Spoons proves the timing approach.

**Slapjack and Snap** [21]
- How it plays: turn cards onto a pile; slap a Jack (Slapjack) or shout "Snap" when two match.
- App fit: a kid-friendly cut of Slap. Could be a Chill variant of Slap rather than its own game.

**Speed and Spit** [11]
- How it plays: two players race to dump their cards on two shared piles, one rank up or down, no turns.
- App fit: two players only and pure reflex. Poor fit for a group party app.

**Nertz** [12]
- How it plays: everyone plays solitaire at the same time onto shared foundation piles in the middle; first to empty their Nertz pile calls it.
- App fit: fun but a big real-time build with many shared piles to sync. Skip.

### Rule decks and dealer games

**Kings (here "Four Kings")** [4]
- How it plays: cards are spread in a ring, players draw in turn, and each rank is a rule: Categories, Rhyme, Heaven (last hand up loses), Thumb Master, Question Master, Make a Rule, and the Kings. The fourth King drawn ends it badly for whoever drew it.
- Party fun: zero skill, everyone knows it, and the made-up rules ("no saying names", "left hand only") snowball. Groups always customize the card meanings [4].
- Companion: great. The group uses a physical deck; the app shows what each rank means tonight, keeps the list of made-up rules, runs the timers.
- Digital: great, and works on one phone. The phone is the deck. See the full sketch in section B.
- Hard part: the classic version is built around drinking and has two crude gendered cards. Both get replaced.

**Horse Race** [13]
- How it plays: the four Aces are horses lined up next to a track of face-down cards. The dealer flips cards one by one and the Ace of that suit moves up a step; first past the finish wins. Players bet on a suit before the race. Pagat lists it as an old betting game [13].
- Party fun: everyone watches and yells at a card. Nobody can be bad at it. A good announcer makes it.
- App fit: digital and on the TV is perfect. Bets on phones (or one phone in the middle), flips automated, the Host calls the race. Bets are strikes or dares, never money or drinks.

**Ride the Bus and Higher or Lower** [14]
- How it plays: four guesses in a row about your next card: red or black, higher or lower, inside or outside the first two, then the suit. Then a pyramid of face-down cards is flipped and cards that match your hand hand out penalties. Whoever is left worst off "rides the bus": a final run of guesses that restarts every time they miss.
- Party fun: simple, suspenseful, and the bus ride makes one person suffer in front of everyone.
- App fit: digital on one phone is easy. The bus ride is a perfect stakes moment for Dare Daddy. Downside: the App Store already has several "Ride the Bus" apps [14], so it is not a headline feature by itself.

**Old Maid** [21]
- How it plays: three Queens come out, pairs are discarded, players draw blind from each other, and whoever is stuck with the last Queen loses.
- App fit: a small "who is stuck with it" round could be a fun tie-breaker, but it is a kid game. Low priority.

### Bluffing and shedding games

**Cheat (Bluff, I Doubt It)** [6]
- How it plays: deal out the whole deck. In turn, play one or more cards face down and claim a rank ("two Sevens"). Anyone can call "Cheat!". If the claim was a lie, the liar picks up the pile; if it was true, the caller does. First to empty their hand wins.
- Party fun: lying with a straight face, the same muscle as our Imposter and Two Truths and a Lie.
- Companion: weak. The app cannot see the real cards.
- Digital: great. Hands on phones, the pile on the TV, a Cheat button on every phone, and the app reveals the truth with a flip. A busted liar takes a dare at the current heat.
- Hard part: up to 26 cards per hand on a phone screen at low player counts; fine with sorting and grouping by rank.

**President** [7]
- How it plays: a climbing game where you beat the last play with higher cards, first out becomes President, last becomes the bottom rank. Next round the bottom player hands over their best cards.
- Party fun: the social ranking across rounds and the humiliating card hand-over.
- App fit: good digital game, but long rounds and a card trading screen. A later pick.

**Palace / Shed** [8]
- How it plays: three cards face down, three face up on top, three in hand. Play equal or higher; a 10 burns the pile, a 2 resets it. The last player holding cards loses.
- Party fun: the blind face-down flips at the end are pure suspense.
- App fit: good digital game, a medium build. Loser-based ending suits our stakes.

**Crazy Eights** [10]
- How it plays: match the top card by suit or rank; an 8 is wild and changes the suit. First out wins.
- App fit: fine, but plain, and every player compares it to UNO. Only worth it with a twist (for example, every 8 also triggers a dare).

**Mao** [9]
- How it plays: a shedding game where the rules are secret. Break one and someone hands you a penalty card and names the offence ("bad card"); you are not allowed to explain the rules, so newcomers work them out from penalties.
- Party fun: the slow realization, and veterans enjoying the confusion.
- Companion: good. The app secretly picks tonight's extra rules and shows them only to the rule keeper.
- Digital: the most interesting digital fit on this list, because the app can be the judge. It knows the hidden rules and hands out penalties automatically ("Penalty: forgot to say thank you"), so nobody has to already know the game.
- Hard part: some rules are spoken ("say thank you"), which the app can only do with a button. A great second-wave game.

**Go Fish** [21]
- How it plays: ask a player for a rank you hold; if they have none, "go fish" from the pile. Make books of four.
- App fit: a kid game. Skip unless we make a family mode.

### Hidden role with cards

**Wink Murder** [16]
- How it plays: everyone draws a card; one card means murderer, one means detective. The murderer "kills" people by winking at them; the detective has to name them.
- App fit: our phones already deal secret roles for Mafia and Imposter, so the "deal a card" part is done. Could be a 10-minute mode of Mafia with no voting, or skipped.

### The real-time problem (Spoons, Slap, Kemps)

- What our network gives us: Bonjour over local Wi-Fi. Developers report 20 to 80 ms of jitter between devices with Bonjour plus TCP, and spikes up to about 300 ms with MultipeerConnectivity [19]. A grab race is often decided by less than that.
- What the code does today: Trivia measures speed by when the answer arrives at the host phone (`BuzzIn.swift`, the `time` set in the answer action). That favors whoever holds the host phone and anyone with a better Wi-Fi spot. Fine for trivia, unfair for Spoons.
- The fix: measure reaction time on each phone, not arrival time at the host. When the host announces "a spoon is gone", each phone notes the moment it showed that on its own screen and the moment its player tapped, and sends the difference. The host ranks by that number. Network lag then delays the result by a fraction of a second, but it no longer decides who won.
- The first grab is different: it is a claim, not a race. The host already knows every hand (the rules live on one phone), so it just checks for four of a kind.
- Cards passing between phones can tolerate lag; a card that arrives 100 ms late does not change the game.
- One phone cannot play these games digitally. In one-phone mode they fall back to Companion mode with a real deck.

## B. Shortlist: the 5 best fits

Ranked by how well each one uses what Dare Daddy already has, how much the group will love it, and how much it costs to build.

| Rank | Game | Size | Hook | What it reuses |
|:-|:-|:-|:-|:-|
| 1 | Four Kings | M (S without the rule editor) | Everyone already knows the game, but nobody remembers the rules or the made-up rules. The app does, and the fourth King triggers the punishment pot on camera. | One-phone mode, heat (rule sets per heat), dare decks (2 and 3 deal dares), strikes, stakes and the slot machine, Hall of Shame, the Host, the TV |
| 2 | Spoons | L | The spoon disappears quietly from every screen and the room slowly notices. Replays show everyone's reaction time, so the slowest person is caught on record. | Multi-phone rooms and reconnect, card flick animations, the TV, letters as strikes, stakes, the Host, Night Awards (Slowest Hands) |
| 3 | Horse Race | S | A horse race on the TV with the Host as the race caller. Anyone can play, nobody can be bad at it, and the whole room yells at the screen. | The TV, the Host, strikes as bets, dares for losers, one-phone mode |
| 4 | Ride the Bus | S | Four simple guesses, then one person rides the bus in front of everyone. A built-in punishment machine. | One-phone mode, the drumroll, stakes, the Host, heat for what the bus costs |
| 5 | Cheat (Bluff) | M | Lie about your cards with your hand safe on your own phone; the TV flips the pile to expose liars. | Multi-phone rooms, the TV, dares for busted liars, the Host, the bluffing crowd from Imposter |

Honorable mentions for a second wave: **Mao** (the app as the secret rule judge is something a real deck cannot do), **Kemps** (nearly free once Spoons exists), and **Slap** (reuses the Spoons timing fix).

### Design sketch 1: Four Kings (rule deck)

**Pitch:** the phone is the deck. Tap to draw, the card's rule appears big, and the app remembers every power and every made-up rule so the group never argues.

**Setup**
- Players from the Home screen, 3 to 12. Heat from the Home screen. Stakes set as usual.
- Play on one phone in the middle of the table, on everyone's phone (you draw on your own phone when it is your turn), or with the TV showing the ring of cards.
- Real Deck switch: the group uses a physical deck and taps the rank they drew; everything else works the same.

**The table (TV or the shared phone)**
- 52 face-down cards in a ring. The drawn card flips large in the middle with its rule.
- A sidebar of active powers: who holds Snake Eyes, Thumb Master, Question Master, who is Mates with whom.
- The House Rules list: every rule made with a Jack, shown all game.
- The Crown: a pot that fills with one punishment per King drawn.
- Strike counts per player.

**Default card meanings (Classic heat, no drinking)**

| Card | Name | Rule |
|:-|:-|:-|
| A | Snake Eyes | Anyone who meets your eyes takes a strike, until the next Ace |
| 2 | You | Hand a dare from the deck to anyone |
| 3 | Me | Take a dare from the deck yourself (or a strike) |
| 4 | Floor | Last to touch the floor takes a strike |
| 5 | Thumb Master | Put your thumb on the table any time; last to copy takes a strike |
| 6 | Truth | Answer a truth card from the deck, or take a strike |
| 7 | Heaven | Last hand up takes a strike |
| 8 | Mate | Pick a mate; you share every strike until the next 8 |
| 9 | Rhyme | Say a word, go around rhyming; a 5 second timer on screen; first to fail takes a strike |
| 10 | Categories | The app suggests a category (or you pick); same timer |
| J | Make a Rule | Type a rule; it joins the House Rules list; breaking it costs a strike |
| Q | Question Master | Anyone who answers your question takes a strike, until the next Queen |
| K | The Crown | Kings 1 to 3 each add a punishment to the Crown (typed, or the slot machine picks). King 4 does every punishment in the Crown, on camera, into the Hall of Shame |

**Heat**
- Chill: no dares, only strikes and silly rules (Categories, Rhyme, Heaven, Thumb Master). Family safe.
- Classic: the table above, dares from the decks the group picked.
- Heat Up (rising): starts as Chill and swaps in harder meanings as the deck thins, so the last Kings land hardest.
- Wild (18+): adult dare and truth cards, and a few adult rule cards, all from the existing 18+ content and comfort filters.

**Ending:** the game ends on the fourth King. The Crown punishment is the big moment; the player with the most strikes also does the stakes, with the drumroll. Night Awards after.

**Rule editor (makes it M):** tap any rank to pick a different rule from a library or type your own. Save presets ("Our house rules"). Share them as a card image.

**The Host:** reacts to each draw ("A 3. Your own medicine, {name}."), counts down the Kings ("Three Kings down. Somebody's hands are shaking."), and reads the House Rules back when someone breaks one.

**Build notes:** mostly content plus a turn loop. Pass mode needs no curtain (nothing is secret). Multi-phone is optional sugar; the one-phone version can ship first.

### Design sketch 2: Spoons (digital)

**Pitch:** everyone holds four cards on their own phone and flicks cards to the left as fast as they can. When someone gets four of a kind, a spoon quietly disappears from every screen. The last person to notice gets a letter.

**Setup**
- 3 to 12 phones, everyone on their own phone (one-phone mode falls back to Real Deck mode with physical spoons).
- Deck: four cards of one rank per player, so somebody always completes a set (Pig rules [1]). Each player is dealt four.
- Spoons: one fewer than players. Letters: S P O O N (long game) or P I G (short game, chosen at setup).

**Your phone**
- Your four cards fanned along the bottom, big enough to read at a glance.
- Incoming cards slide in from the right into a fifth slot. Flick any card left to pass it on.
- If you are slow, incoming cards stack up ("+3 waiting") and the next player is starved. The pressure is the fun.
- A row of spoons along the top, the same count as the table. Always tappable.

**The TV (optional, but the best way to play)**
- Players in a circle with face-down cards flying between them, the spoons in the middle, letters under every name.
- Shows which player is the bottleneck.

**The grab**
- First grab: tap a spoon with four of a kind. The host phone checks the hand. Holding a fake four, or tapping a spoon without one, is a foul: a letter at Classic heat, a 2 second freeze at Chill.
- Sneaky mode (default): that spoon simply vanishes from every phone and from the TV. No sound, no flash. After the first grab anyone can grab (free-for-all rule [1]).
- Loud mode: the TV shouts SPOON and everyone races.
- Fairness: each phone measures its own reaction time from the moment its screen lost the spoon to the tap (see "The real-time problem"). The host ranks by those times, so Wi-Fi lag never decides the loser.
- The player left with no spoon gets a letter. Ties within a few hundredths of a second get a photo finish.

**After each round**
- Spoon Cam replay on the TV: grab order with reaction times ("Maya 0.31 s. Dev 0.48 s. Sam 6.2 s, still sorting his hand.").
- The Host roasts the loser and the bottleneck ("{name} held up the whole table for nine seconds.").
- Heat sets what a letter costs: Chill, just the letter; Classic, a letter plus a dare; Wild, an adult dare.
- Elimination variant: losers drop out and a spoon is removed each round, until two players fight over one spoon [1].

**Ending:** first to spell the word loses and does the stakes, filmed for the Hall of Shame. Night Awards could add "Slowest Hands" and "Spoon Thief".

**Build notes (why it is L)**
- New real-time loop: card passes stream between phones instead of turn-by-turn actions. Messages are small (pass a card, claim a grab, reaction time).
- The host phone owns every hand, as the party rules already do, so cheating with a modified client is not a concern.
- Reuses the card deal and flick animations from the dare game, room reconnect, and the TV layout.
- Needs real testing on a crowded home Wi-Fi with 8+ phones before shipping [19].
- Kemps and Pig become small modes on top of this engine.

### Quick win: Real Deck mode (size S)

A companion screen for any card game the group plays with a physical deck:
- Pick a game (Spoons, Pig, Slap, President, Palace, or "Our own game") or just a loss word (SPOON, PIG, DONKEY).
- After each hand, tap who lost. The app adds the letter, the Host reacts, and at Classic and Wild a dare comes with it.
- Optional timers and a rules card for each game.
- When someone spells the word, the drumroll, the stakes and the Hall of Shame take over.

It turns every card game the group already plays into a Dare Daddy game, with no card logic to build.

## Sources

1. Pagat, Pig and Spoons (and Donkey, Vatra and other variants): https://www.pagat.com/passing/pig.html
2. Bicycle Cards, Spoons: https://bicyclecards.com/rules/spoons
3. The Game Gal, Spoons: https://www.thegamegal.com/2010/11/13/spoons/
4. Wikipedia, Kings (card game): https://en.wikipedia.org/wiki/Kings_(card_game)
5. Wikipedia, Egyptian Ratscrew: https://en.wikipedia.org/wiki/Egyptian_Ratscrew
6. Pagat, Cheat / I Doubt It: https://pagat.com/beating/cheat.html
7. Pagat, President: https://www.pagat.com/climbing/president.html
8. Pagat, Palace / Shed (under its crude folk name): https://www.pagat.com/beating/shithead.html
9. Wikipedia, Mao: https://en.wikipedia.org/wiki/Mao_(card_game)
10. Wikipedia, Crazy Eights: https://en.wikipedia.org/wiki/Crazy_Eights and University of Idaho game library on UNO as a commercial Crazy Eights: https://www.lib.uidaho.edu/games/items/games_0145.html
11. Pagat, Spit and Speed: https://www.pagat.com/patience/spit.html
12. Pagat, Nerts: https://www.pagat.com/patience/nerts.html
13. Wikipedia, Horserace: https://en.wikipedia.org/wiki/Horserace_(drinking_game) and Pagat, Horse Race: https://www.pagat.com/race/horse_race.html
14. GameRules, Ride the Bus: https://gamerules.com/rules/ride-the-bus-drinking-game/ and existing App Store apps, for example https://apps.apple.com/us/app/id1634678911
15. Wikipedia, Kemps: https://en.wikipedia.org/wiki/Kemps_(card_game) and Pagat: https://pagat.com/commerce/kemps.html
16. Wikipedia, Wink murder: https://en.wikipedia.org/wiki/Wink_murder and the commercial Killer Wink listing: https://thegamecrafter.com/games/killer-wink-3-the-sombreval-manor
17. Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/ and developer reports on drinking game rejections: https://developer.apple.com/forums/thread/649488 , https://developer.apple.com/forums/thread/689498
18. Trademark records (third party aggregator, check USPTO TSDR before relying on them): KINGS KUP / KINGS CUP, cancelled: https://trademark.justia.com/789/03/kings-78903400.html ; KING'S CUP EXTREME, registered: https://trademark.justia.com/970/13/king-s-cup-97013718.html
19. Local network latency reports: https://developer.apple.com/forums/thread/694882 (MultipeerConnectivity spikes) and https://developer.apple.com/forums/thread/736689 (NWConnection jitter)
20. Geeky Hobbies, Giant Spoons review: https://www.geekyhobbies.com/giant-spoons-board-game-review-and-instructions/
21. Bicycle Cards, Slapjack: https://bicyclecards.com/rules/slapjack (Go Fish and Old Maid rules are standard and summarized from general card game references)
