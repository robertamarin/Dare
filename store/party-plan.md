# Dare Daddy: party games plan

How to make the party games match the best "phones as controllers, one shared screen, a host who narrates" party packs, then beat them.

Written December 2026 against branch `revamp`. File names and view names are given. Line numbers are left out because other work is changing these files (the Doodle redesign is in flight and touches `Doodle.swift`, `PartyViews.swift`, `PartyFX.swift`, `Punchline.swift`, `host.json` and `strings.json`).

Sizes: **S** under a day, **M** 1 to 3 days, **L** more than 3 days.

We copy no commercial game's name, art, characters, exact rules or text. Everything below is genre mechanics and design principles, written in our own words and with our own twists.


## 1. Principles (what the best packs do)

Sources marked (S) were seen only as search summaries because the page blocked fetching. Treat them as lower confidence.

1. **One task per moment, and the show moves on if you are slow.** The Jack Principles: keep the player on one task, react to action and inaction, adjust to the number of players. [builtin.com](https://builtin.com/articles/jackbox-games-design-party-pack), [Medium, The Jack Principles](https://medium.com/the-charming-device/please-read-the-jack-principles-4a7ee4820875) (S)
2. **The big screen is the stage. The phone is a private controller.** Shared, social, readable things go on the TV. Secrets and inputs go on the phone. Showing questions on phones as well is an accessibility option, not the default. [builtin.com](https://builtin.com/articles/jackbox-games-design-party-pack), [Kahoot blog](https://kahoot.com/blog/2021/03/04/questions-answers-on-students-devices/)
3. **Every input has a clock, and the step ends early once everyone is in.** Extended Timers and No Timers settings exist for accessibility. A clock that keeps running after everyone has voted is a top complaint. [TechCrunch](https://techcrunch.com/2020/05/04/all-product-creators-can-learn-something-from-jackbox-games-user-experiences/), [Jackbox PP10 accessibility](https://jackboxgames.com/blog/accessibility-features-in-the-jackbox-party-pack-10), [Shacknews review](https://www.shacknews.com/article/90364/quiplash-review-just-add-people-and-lash-away)
4. **Teach by playing, not by reading.** The test is a 30 second explanation or "intuited as you play". The same few input types are used everywhere, and tutorials can be skipped. [TechCrunch](https://techcrunch.com/2020/05/04/all-product-creators-can-learn-something-from-jackbox-games-user-experiences/), [builtin.com](https://builtin.com/articles/jackbox-games-design-party-pack), [Jackbox survey answers](https://www.jackboxgames.com/blog/responding-to-your-questions-from-the-jackbox-customer-survey)
5. **Points escalate, and the last round changes shape.** Round 2 doubles. The final round is a different format worth triple points, so a comeback is always possible. [Wikipedia, Quiplash](https://en.wikipedia.org/wiki/Quiplash), [Wikipedia, Fibbage](https://en.wikipedia.org/wiki/Fibbage), [Shacknews](https://www.shacknews.com/article/90364/quiplash-review-just-add-people-and-lash-away)
6. **Nobody is ever stuck.** A "write it for me" button gives a game-written answer for reduced points. [Wikipedia, Fibbage](https://en.wikipedia.org/wiki/Fibbage), [TV Tropes](https://tvtropes.org/pmwiki/pmwiki.php/VideoGame/TheJackboxPartyPack) (S)
7. **Anonymous until the votes are in, then credit lands.** Answers are judged blind and authors are named after. There is a bonus for a unanimous win, self-votes are not allowed, and identical answers cancel each other. [Wikipedia, Quiplash](https://en.wikipedia.org/wiki/Quiplash)
8. **Nobody sits out.** An audience of extra phones votes and affects the result. Eliminated players come back as ghosts who still play. [PlayStation Blog](https://blog.playstation.com/2015/06/30/quiplash-new-party-game-expands-audience-participation-to-10000/), [Jackbox audience guide](https://www.jackboxgames.com/how-audience-play-along-differs-in-each-jackbox-game), [Making Party Pack 3](https://www.jackboxgames.com/making-the-jackbox-party-pack-3)
9. **Tune for 3 players and for 8.** Playtests use both sizes on purpose. Reviews say these games are weakest at their minimum player count. [builtin.com](https://builtin.com/articles/jackbox-games-design-party-pack), [Poly Post](https://thepolypost.com/?p=45554)
10. **Content controls cover prompts and also what players type.** A family filter that only removes prompts still lets players type anything. Hence word filters, moderation and kick tools. [Jackbox stream-safe guide](https://www.jackboxgames.com/how-to-keep-your-stream-safe-while-playing-jackbox-games/) (S), [Jackbox on harassment](https://jackboxgames.com/combating-hateful-speech-and-harassment-in-jackbox-games)
11. **Audio sets the vibe without stealing attention.** Each game has its own sound palette, one memorable alert sting, and lobby beds reused as ambience. [Jackbox PP10 audio](https://jackboxgames.com/blog/behind-the-scenes-of-pp10-audio)
12. **Time to laughter near zero, and leave with something to share.** Drawing GIFs, galleries and even T-shirts carry the night outside the room. [Nintendo Life](https://www.nintendolife.com/features/time-to-laughter-is-like-zero-jackbox-games-ceo-on-quiplash-t-shirts-and-10-years-of-party-packs), [GameSpot](https://www.gamespot.com/articles/ps4xbox-onepc-sequel-to-the-game-where-you-draw-te/1100-6441114/) (S)
13. **What players complain about (our openings):**
    - You need a PC or console, and purchases are locked to one platform.
    - Each pack is bought separately, and there is no one place to pick a game from.
    - Connections drop.
    - Clocks keep running after everyone is done.
    - Games drag, or are weak with few players.
    - Hidden-role games leak who is who through timing.

    Sources: [Jackbox how to play](https://www.jackboxgames.com/how-to-play), [Jackbox survey answers](https://www.jackboxgames.com/blog/responding-to-your-questions-from-the-jackbox-customer-survey), [CGMagazine](https://www.cgmagonline.com/?p=178186), [Vaporlens Steam summary](https://vaporlens.app/app/1211630/the_jackbox_party_pack_7) (S)


## 2. Where we stand today (audit summary)

What is already good:
- **The Host.** He is a character with five faces and roasts every result (`HostLine`, `host.json`). He opens each game in two lines (`PartyIntro`).
- **Reveals.** A drumroll comes before every reveal (`partySuspense`), and Punchline reveals its results bottom-up.
- **Waiting chips.** Chips fill in as people finish (`PartyWaiting`), and the host can always say "Don't wait".
- **Reconnect.** Dropped phones rejoin on their own.
- **Heat.** One heat setting covers the whole app: Chill and Classic mix in no wild content, and Wild requires the 18+ check (`AppModel.wildShare`).
- **Night extras.** Stakes, the Hall of Shame and Night Awards.
- **Big screen.** AirPlay works, and so does any iPad or phone acting as the screen.

Gaps, grouped by principle:

1. **Clocks.**
   - Only Punchline (75 s write, 30 s vote), Trivia Night (15 s) and Fishbowl (45 s turns) are timed.
   - `PartyClockBar` in `PartyFX.swift` is never used. Punchline has its own copy of it.
   - Time-up depends on the host's game screen being alive. Each game rolls its own timing code.
   - Punchline hides its clock on the TV (`timed` is false when `onTV`), so the room cannot see the countdown.
   - Imposter, Mafia, Code Words, Who Said That, Be Honest and Two Truths have no clock at all.
2. **What goes where.**
   - The big screen draws the phone's own screen, a 760 point column scaled up (`TVRoomView`). That is not a landscape stage layout.
   - Phones show the full prompt and all the answers even when a big screen is on, so everyone reads from their own phone instead of looking up.
3. **Host and teaching.**
   - `PartyIntro` shows once per app launch, and only on phones. It never shows on the big screen, which is where the room is looking.
   - The lobby still shows three lines of rules per game (`party.<game>.how1..3`).
   - There are no round-start cards, no final-round card, no clock warnings, and no lines for stragglers.
   - Code Words has no host lines except its intro.
4. **Escalation and finale.**
   - Punchline doubles only its last round.
   - Who Said That, Be Honest, Two Truths and Trivia Night score every round the same.
   - Imposter has no fixed length (the host taps End whenever).
   - No game has a final round with a different format.
5. **Safety nets.**
   - Fishbowl has "Fill it for me" and Two Truths has idea sparks.
   - Punchline and Who Said That have none, even though both already ship bot answer lists (`PunchRules.botLines`, `WhoSaidRules.botLines`).
6. **Reveal staging.**
   - Two Truths colors all three statements at once.
   - Votes in Punchline arrive as totals, with no "who voted for what" moment.
   - Imposter and Mafia show vote tallies without a staged count.
7. **Nobody sits out.**
   - A phone that joins mid-game gets a spinner ("A game is on").
   - The 13th phone is refused.
   - Players knocked out in Mafia only watch.
8. **Group size.**
   - A Punchline sweep needs 3 other voters, so it can never happen in a 3-player game.
   - At 10 to 12 players, Punchline asks everyone to read and vote over up to 11 answers on a phone.
9. **Audio.**
   - There are 11 synthesized sound effects (`Content/sounds`, `store/make_party_sounds.py`) and no music.
   - The big screen is silent.
   - In host mode every phone plays the drumroll at the same moment, slightly out of sync.
10. **Family safety.**
    - Heat filters our content. Nothing checks what players type, and the host cannot hide an answer before it hits the big screen.


## 3. Platform-wide upgrades, ranked by impact

### P1. One room-owned clock, on every step (M, risk: low to medium)

**What to build:**
- **Protocol.** Add `var clock: PartyClock? { get }` and `func timeUp(_ id: Int)` to `PartyRules`, with default implementations so untimed games compile unchanged.
- **`PartyClock`.** A struct with `id`, `seconds`, `elapsed` (seconds already gone, so a rejoining phone keeps the same clock, the way Trivia Night does today) and `warnAt`.
- **`PartyRoom` (host or passed phone).** Runs one `Task` per clock id and calls `rules.timeUp(id)` when it fires. That takes expiry out of the game screens.
- **`PartyClockBar`.** Takes a `PartyClock`. Adds a tick through the last 5 seconds on the stage device only, and a red pulse. Big variant for the TV.
- **Timer setting.** `PartySettings.timer`: Normal, Relaxed (x1.5) or Off. Off is the default on one phone.
- **Ending early.** Every step still ends early when everyone is in (`moveOnIfReady` already does this; keep it in every game).

**Files:** `Party.swift` (protocol, `PartySettings`, room scheduler, bump `PartyMessage.version`), `PartyFX.swift` (`PartyClockBar`). The lobby toggle goes in `PartyViews.swift` (lobby settings).

**Risk:**
- A version bump means phones on old builds are refused. That is already handled with a clear message.
- The host phone going to the background pauses the clock. That is acceptable, and the same as today.

**Suggested clocks (Normal / Relaxed):**

| Game | Clocks |
| - | - |
| Punchline | write 75/110, vote 30/45 |
| Who Said That | write 60/90, guess 20/30 |
| Two Truths | write 120/180, vote 25/40 |
| Be Honest | answer 30/45 |
| Trivia Night | 15/25 |
| Imposter | clue turn 15 (soft), debate 60/90, vote 20/30, steal guess 20/30 |
| Mafia | night 45/60, day talk 3 min (2, 3 or 5), vote 30/45 |
| Code Words | clue 90/120 and guess 120/180, optional and off by default |
| Fishbowl | 45/60 |

### P2. Big screen first: a stage layout, and screen-aware phones (L, risk: medium)

**Stage layout.** Build `PartyStage` in a new file `PartyStage.swift`. It is a 16:9 template with three regions:
- **Left, the hero:** prompt, question or board.
- **Right, the room:** answers, votes, chips, scores.
- **Bottom strip:** clock, round label, room number and the Host's line.

It also needs a portrait variant for an upright iPad.

**Screen-aware phones.** Add a room flag `bigScreen` (true when `TVScreen.connected || ScreenNet.casting`) and send it to every phone in its view or a new `PartyMessage.screen(Bool)`. When it is on, a phone shows only its input:
- letter or color buttons for votes,
- the text box for writing,
- the chips while waiting.

It also shows a one-line "Look up" note. When no screen is on, phones look as they do today. Accessibility: a "Show everything on my phone" switch in Options.

**Files:**
- `PartyStage.swift` (new).
- `TVScreen.swift`: `TVRoomView` gives full width to games that adopt the stage.
- `Party.swift`: the flag.
- `PartyViews.swift`: `PartyContext.bigScreen`.
- Each game adopts it in its own file in wave 2.

**Risk:** layout regressions on iPad. The UI walkthrough screenshots catch most of them.

### P3. The Host runs the show (M, risk: low)

**What to build:**
- **Intro on the stage.** `PartyIntro` also plays on the table view and the TV, every time a game starts from the lobby (not on Play again), with a "Skip" for the host. The lobby's three rules lines move behind a small "Rules" disclosure, so the Host's two lines are the default teaching.
- **`PartyRoundCard`.** A full-screen card between rounds: "Round 2. Points double." or "Final round." It has a sting and a Host line, and holds for 2.5 seconds or until the host taps.
- **Clock lines.** At 10 seconds the Host warns, for example "Ten seconds. Type anything. Anything." The same hook can tease whoever is still writing ("Still waiting on {name}. No pressure. Some pressure.").
- **Code Words host lines** (none today besides the intro).

**Files:** `PartyViews.swift` (`PartyIntro`, new `PartyRoundCard`), `PartyFX.swift` (`HostLine` big variant for the stage), `store/make_host_lines.py` to `host.json` (new moments `round.*`, `final.*`, `clock.ten`, `wait.*`, `links.*`), `strings.json`.

### P4. A "final round" standard (S framework, M per game, risk: low)

Every scored game ends with a round that is worth more **and** plays differently. Points escalate x1, x2, then x3 for the final. Each final is announced by `PartyRoundCard(.final)`. The per-game designs are in section 4.

**Files:** `PartyViews.swift` (card), each game file.

### P5. Safety answers standard (S framework, S per game, risk: low)

**What to build:**
- **`PartySafetyButton`.** "Write it for me" offers two game-written picks. Choosing one sends it as a normal answer flagged `safe: true`. A safe answer scores half. On the reveal, the Host can roast it ("{name} let me write that one. You're welcome.").
- **Content.** Move the bot answer lists out of the Swift files into content (`punch.json` `safety`, `whosaid.json` `safety`, `fib.json` `lies`), so the lists respect heat.

**Files:** `PartyViews.swift` (button), each game's rules and content file.

### P6. Audience and reactions: nobody sits out (L, risk: medium)

**Step 1 (M): reactions.**
- Who can react: late joiners, phones past the 12 player cap, Mafia ghosts, and players waiting on others.
- What they get: five sticker reactions, sent as `PartyMessage.react(kind)`.
- What the room sees: reactions float up on the stage, rate limited to one per phone per 2 seconds.

**Step 2 (L): audience voting.**
- Audience phones get `rules.audienceView()` and send `audienceAction`. Both have default nil implementations, so a game opts in.
- The audience's combined pick counts as **one extra vote**, shown as a crowd chip:
  - Punchline: crowd vote.
  - Two Truths: crowd's lie pick.
  - Who Said That: crowd's guess.
  - Be Honest: crowd's average guess.
  - Trivia Night: audience plays along on its own small leaderboard.
  - Imposter and Mafia: the crowd's suspect bar shows only on the stage.
- **Cap:** 20 audience phones. Bonjour is local, so this is about the host's CPU, not servers.

**Files:** `Party.swift` (audience links without seats, replace the `.watching` dead end and the "full" refusal), new `PartyAudience.swift` (audience shell screen), `PartyViews.swift` (watching stage), then per-game hooks in wave 4.

**Risk:**
- Another protocol bump.
- Host phone load at 30 or more connections. Test with bots (`BotLink` exists).

### P7. Staged reveals standard (M, risk: low)

**What to build:** a `PartyRevealSequence` helper in `PartyFX.swift` that plays a list of beats with set gaps, on the stage only. Phones get the final state right away. The beats:
1. Votes fly in as voter chips.
2. Counts land.
3. The author or the lie is stamped last.
4. The Host speaks.

This builds on the delight plan's bottom-up reveal (item 5, done in Punchline).

**Files:** `PartyFX.swift`, then each game.

### P8. Music beds and stingers, from one speaker (M code, L audio production, risk: low)

**Today:** 11 synthesized one-shot sounds, no music, a silent big screen, and every phone playing the drumroll at once.

**Audio to make:**
- **Beds (4):** lobby, think/write, vote, results. Each 60 to 90 seconds, loopable, AAC `.m4a` at 128 kbps, about 1 MB a minute.
- **Final round bed (1):** a tenser variation.
- **Night ambience (1):** for Mafia.
- **Stingers (8 to 10):** round start, final round, 10 second warning, reveal hit, sweep or perfect, steal or twist, game over, join chime.
- **Total:** about 6 to 9 MB.

**How to get it:**
- Commission a composer. A buyout license that allows bundling in an app is the best quality.
- Or buy royalty-free tracks whose license allows app bundling.
- Or extend `make_party_sounds.py` to synthesize simple beds. That is cheapest, and will sound like it.

**Engine:** `PartyAudio` with `AVAudioPlayer` loops, crossfades between beds, and ducking under stingers. Rules for who plays what:
- **Show sounds play from one place.** That is the device acting as the screen. If there is none, the host phone; in one-phone mode, the passed phone.
- **Guest phones** only play personal sounds: send, pick, and their own last-5-second tick.

A separate Music switch goes in Options, next to Sounds.

**Files:**
- `PartyAudio.swift` (new).
- `Content/sounds/` and a new `Content/music/` (the Content folder is a folder reference, so no project edit is needed).
- `PartyFX.swift`: route `PartyFX.play` and `partySuspense` through `PartyAudio`.
- `ScreenLink.swift` and `TVScreen.swift`: the screen device plays the show audio.
- `OptionsView.swift`, `AppModel.swift`: the Music preference.

### P9. Family night and a typed-text guard (M, risk: low)

**What to build:**
- **Family night.** A lobby switch that forces wild share to 0 for this room, whatever the heat.
- **Typed-text guard.** `PartyFilter` masks words from an on-device list (`Content/en/party/filter.json`) in player-typed text before it reaches the stage. Phones still see their own text.
- **Hide an answer.** During a reveal, the host can long-press an answer on their phone to hide it from the stage.
- **No change needed for kicking.** The host can already remove a player in `PartyPeopleSheet`.

**Files:** new `PartyFilter.swift`, `filter.json`, `Party.swift` (setting), `PartyViews.swift` (switch), then each typing game calls `PartyFilter.clean` (wave 4).

### P10. Shareable moments (M, risk: low)

Generalize `PosterView` (`GameOverView.swift`) into a party poster. Cards to make:
- Punchline: "Line of the night" (the top-voted answer, plus its author).
- Two Truths: "Best liar".
- Who Said That: "Most mysterious".
- Be Honest: the room line as an image.
- Every game: the final podium.

Every poster carries the app name and "free on the App Store". This is delight-plan item 7.

**Files:** `GameOverView.swift`, `PartyViews.swift` (`PartyFinal` share button), and the games that feed a "moment".

### P11. Group-size tuning (M, risk: medium)

- **3 to 4 players: the house answer.** In Punchline and Two Truths, the Host slips in one answer of his own. Voting for it earns the voter nothing and earns them a roast. This makes small games feel full.
- **7 or more players, Punchline:** split the room into two prompts per round (half the room on each), so nobody votes over 11 answers.
- **Sweep at 3 players:** make the bonus possible with 2 voters.
- **Rounds scale with group size,** as Who Said That already does.

**Files:** game files only.

### P12. "Why you scored" chips (S, risk: low)

A standard `PartyGain` row on every phone after a reveal, for example:
- "+200: 2 votes".
- "+100: you fooled Sam".
- "x2 final round".

The stage shows a compact version beside each name.

**Files:** `PartyViews.swift`, then games.


## 4. Per-game fixes, ranked

The same pattern applies to every game: adopt the shared clock (P1), the stage layout (P2), the final round (P4) and staged reveals (P7). Only game-specific work is listed below. Strings go through `store/set_strings.py` with a change file per builder (section 5).

### Punchline (Fill in the Blank) `Punchline.swift`, `punch.json`

1. **Safety answer.** "Write it for me" draws from `punch.json` `safety` (the `botLines` moved to content) and scores half. S
2. **Clock on the stage.** Delete the local `clockBar` and `runClock` and adopt P1. The TV must show the countdown. S
3. **Final round "Last Word".**
   - One prompt for everyone.
   - Each voter gives a **gold** pick (2 points) and a **silver** pick (1 point) to two different answers.
   - x3 points.
   - The rounds run x1, x2, x3 (today: x1, x1, x2). M
4. **Stage layout.**
   - Writing: the prompt is huge, with chips and the clock.
   - Voting: answers are lettered A to L on the stage, and phones show only letter buttons when a screen is on.
   - Reveal: voter chips fly to each answer, then the author is stamped. M
5. **Jinx.** Two identical answers (after normalizing) both score 0, and the Host says so. S
6. **Group size.** Use the house answer at 3 to 4 players and two prompts per round at 7 or more (P11). Make the sweep possible with 2 voters. M
7. **Line of the night poster** at the end (P10). S

### Who Said That `WhoSaid.swift`, `whosaid.json`

1. **Clocks.** Write 60 s, guess 20 s per answer. S
2. **Safety answer.** "Answer for me" uses `whosaid.json` `safety` (generic but plausible personal answers). A safe answer earns no fooling points. S
3. **Stage reveal.**
   - The answer card is huge, with a grid of names under it.
   - Chips turn as people lock in, without showing the picks.
   - Reveal: each guess draws in as a chip on a name, then the author's name gets the stamp. M
4. **Final round "Copycat".**
   - Each player is secretly assigned another player and answers **as them**.
   - The room guesses who is being imitated.
   - The writer scores for every right guess (a good impression), and the person being imitated gets a Host roast.
   - x2. M
5. **Scoring chips** in the form "+1 for you, +3 for Sam (fooled 3)". S
6. **Groups of 8 or more** keep one regular round and still get the final. S

### Two Truths and a Lie (Spot the Fib) `SpotTheFib.swift`, `fib.json`

1. **Staged reveal.** Today all three statements turn red or green at once. Instead:
   - Vote counts and voter chips land under each statement.
   - The two truths flip to TRUE one at a time.
   - The lie stamps last with the sting. M
2. **Clocks.** Write 120 s for the three statements, vote 25 s per writer. S
3. **Safety: "Fib for me".** A game-written lie from `fib.json` `lies`, on top of today's idea sparks. Fooling points are halved. S
4. **Final round "Whose truth?".** No new writing:
   - The Host pulls one true statement from each player.
   - The stage shows them all.
   - Everyone matches statements to people.
   - x2. It is quick and personal, and ends the game on a laugh. M
5. **Stage layout.** Three big cards labeled 1, 2 and 3 with the writer's name. Phones show only 1, 2 and 3 when a screen is on. S
6. **House fib at 3 players** (P11). S

### Be Honest (Vibe Check) `VibeCheck.swift`, `vibe.json`

1. **Clock.** Answer 30 s. S
2. **Staged room line.**
   - Dots drop onto the line one at a time, from the lowest score to the highest.
   - The average marker slides in.
   - Guess markers appear.
   - The closest guess slams. M
3. **Final round "Spotlight".**
   - The Host picks the player the room has read worst so far.
   - Everyone guesses where **they** put themselves.
   - x2, and the spotlighted player scores if the room is far off. M
4. **Escalation.** Rounds 1 to 3 x1, round 4 x2, round 5 the final. S
5. **Scoring chip.** "You guessed 62, the room was 55: +72". S

### Trivia Night (Buzz In) `BuzzIn.swift`, `buzz.json`

1. **Stage first.**
   - The question and four colored tiles show on the TV.
   - With a screen on, phones show only the four colored shapes, the classic quiz show split.
   - Without a screen, phones keep the full question. M
2. **Answer spread reveal.**
   - A bar for each option rises on the stage.
   - Then the right answer lights up.
   - Then the names of the players who got it, fastest first. S
3. **Final question "All In".**
   - The category shows first.
   - Everyone wagers part or all of their points, with a minimum of 500 so trailing players can catch up.
   - Then the question, with 20 s. M
4. **Comeback.** The last place player picks the category for the next question, using `buzz.json` `cat`. M
5. **Escalation.** Questions 8 and 9 are worth x2, and 10 is the final. S
6. **Clock.** Adopt P1. Relaxed timers give 25 s. One phone stays untimed. S

### Imposter (Blend In) `BlendIn.swift`, `blend.json`

1. **A clear game length.** 5 rounds by default, instead of open-ended. The host can still end early. S
2. **Turn ring on the stage.**
   - The seat order is shown with the current speaker lit.
   - Each speaker gets a soft 15 s clock, with "Next" on the host phone.
   - Then a 60 s debate clock, then the vote opens by itself. M
3. **Simultaneous vote reveal.**
   - The stage counts down "3, 2, 1, point!".
   - Then every voter's chip flies to its target together.
   - The tally slams before the steal guess. M
4. **Final round "Double Agent".** The number of Imposters is secret: 0, 1 or 2. Points x2. S
5. **Safety for the Imposter: "Help me blend".** Three loose words from the same topic, never the secret word. This makes new and young players less afraid to be the Imposter. S
6. **Scoring chips.** "+1 found the Imposter", "+2 got away", "+1 stole it". S
7. **Optional typed clues** for loud rooms. Clues appear on the stage in order. M (later)

### Mafia (After Dark) `AfterDark.swift`

1. **Day talk clock.**
   - Choose 2, 3 or 5 minutes.
   - The host can add 30 s or end early.
   - The Host warns at 30 s, and the vote opens by itself. S
2. **Night clock.** 45 s, so one sleepy phone cannot stall the night. The existing everyone-taps design keeps timing from leaking roles, which beats a known complaint about other games. S
3. **Ghosts.**
   - Players who are out get a ghost screen: each night they guess one Mafia member.
   - Right guesses feed a "Best Ghost" Night Award.
   - Ghosts can send reactions (P6). M
4. **Narrated night on the stage.**
   - The Host narrates: "Night falls...".
   - A night ambience bed plays, then a morning sting.
   - The news is revealed with a role card flip.
   - Needs P8 for the audio. M
5. **Staged day vote.** Votes appear one at a time in random order, then the tally slams, then the role flips. M
6. **Final twist "Last Call".** With 3 players left, votes are open (everyone sees who votes for whom, live) and the day clock halves. S

### Code Words (Link Up) `LinkUp.swift`, `links.json`

1. **Host lines** (none today except the intro):
   - the Devil word hit,
   - the Gold word,
   - 3 or more right in one turn,
   - flipping the other team's word,
   - a comeback. S (the content, plus `HostLine` calls)
2. **Stage board.** A full-width 5 by 4 grid on a landscape TV, with tiles flipping in team colors. The key never shows on the stage. Add a turn summary banner: "Moon flipped 3, hit a Sun word". M
3. **Optional clocks.** Clue 90 s, guess 120 s, off by default. S
4. **Sudden death.** When both teams have 2 or fewer words left, the next wrong flip loses. It gets its own round card. S
5. **Clue check messages** that explain why a clue was refused (the `ClueProblem` cases already exist). Keep them short and in the Host's voice. S

### Fishbowl `Fishbowl.swift`, `fishbowl.json`

Already strong: three escalating rounds, 45 s turns and "Fill it for me".

1. **Stage layout.**
   - A giant clock, the two team scores, how many slips are left in the bowl, and the next three clue givers.
   - A recap of the last turn showing the words guessed. S
2. **Leftover time carries over.** If the bowl empties mid-turn, the clue giver keeps the remaining seconds for the next round. S
3. **The final round counts double,** announced with the round card. S
4. **Adopt the shared clock** (it has its own today). S

### The dare game `GameView.swift`, `GameEngine.swift`, `TVDareView` in `TVScreen.swift`

1. **The Host on the stage.** The roast lines (just added on phones) also show on `TVDareView` with the big `HostLine`. S
2. **Timed cards.** An optional on-screen clock (30 or 60 s) for cards marked timed, shown huge on the TV. S
3. **Sudden death.** When every player is one strike from losing, the Host calls "Sudden death" and Time Bombs come up more often. S

### 4Head `GuessView.swift`, `GuessGame.swift`, `TVGuessView` in `TVScreen.swift`

1. **TV clock.** A huge clock with a tick through the last 5 seconds on the TV, and a Host line after each turn. S
2. **Final "Lightning lap".** A 30 s turn for everyone with double points, announced by the round card. S

Sketchy (`Doodle.swift`) is left out on purpose while it is redesigned. Once that lands, it should adopt P1, P2, P4 and P7 like the rest.


## 5. Build order in waves (disjoint files within each wave)

**Hot spots to plan around:**
- `Dare.xcodeproj/project.pbxproj`: every new Swift file has to be added to it.
- `DareTests/DareTests.swift`: one 2,836 line test file.
- `strings.json`.
- `host.json`: generated by `store/make_host_lines.py`.

Wave 0 removes all of these as conflict points.

### Wave 0: prep (one builder, S)

Wait for the Doodle redesign to land first, because it holds `PartyViews.swift`, `PartyFX.swift`, `Punchline.swift` and both JSON files. Then:

- **Project file.** Add the new files to `project.pbxproj` in one go as compiling stubs:
  - app: `PartyStage.swift`, `PartyAudio.swift`, `PartyAudience.swift`, `PartyFilter.swift`;
  - tests: `DareTests/PartyClockTests.swift` and one test file per game (`PunchTests.swift`, `WhoSaidTests.swift`, `FibTests.swift`, `VibeTests.swift`, `BuzzTests.swift`, `BlendTests.swift`, `NightTests.swift`, `LinksTests.swift`, `FishbowlTests.swift`).
- **Host lines.** Make `make_host_lines.py` also merge `store/host/*.json`, so each builder owns one host-lines file.
- **Strings.** Agree that each builder writes `store/strings/<feature>.json` and runs `set_strings.py` on it. Additions append at the end, so merges stay trivial. If two branches append at once, the second rebase reruns the script.
- **APIs.** Write down the shared signatures from P1, P2, P3, P5, P7 and P12 so wave 1 and wave 2 builders code against the same names.

### Wave 1: foundations (5 builders in parallel)

| Builder | Builds | Files (only these) | Size |
| - | - | - | - |
| A | Room clock scheduler, `PartyClock`, `PartySettings.timer` and `familyNight`, `bigScreen` flag, version bump | `Party.swift`, `PartyClockTests.swift` | M |
| B | `PartyClockBar` v2, `PartyRevealSequence`, big `HostLine` variant | `PartyFX.swift` | M |
| C | `PartyIntro` on the stage, `PartyRoundCard`, `PartySafetyButton`, `PartyGain`, `PartyContext.bigScreen`, the lobby's Timers and Family night switches, rules behind a disclosure | `PartyViews.swift` | M |
| D | The `PartyStage` template and the full-width `TVRoomView` | `PartyStage.swift`, `TVScreen.swift` | M |
| E | `PartyAudio` engine (works with the existing sounds until music arrives), the Music switch | `PartyAudio.swift`, `OptionsView.swift`, `AppModel.swift` | M |

A content writer can work alongside them: host lines for round cards, finals, clock warnings, stragglers and Code Words, in `store/host/platform.json`.

Order inside the wave: A and C both reference `PartySettings` fields and `PartyContext.bigScreen`, so A merges first. Or C adds the context field with a default and wires it once A lands.

### Wave 2: every game in parallel (one builder per game, plus one for the two solo games)

Each builder touches only:
- its game file,
- its content JSON,
- its own `store/strings/<game>.json` and `store/host/<game>.json`,
- its own test file.

| Builder | Files |
| - | - |
| Punchline | `Punchline.swift`, `punch.json` |
| Who Said That | `WhoSaid.swift`, `whosaid.json` |
| Two Truths | `SpotTheFib.swift`, `fib.json` |
| Be Honest | `VibeCheck.swift`, `vibe.json` |
| Trivia Night | `BuzzIn.swift`, `buzz.json` |
| Imposter | `BlendIn.swift`, `blend.json` |
| Mafia | `AfterDark.swift` |
| Code Words | `LinkUp.swift`, `links.json` |
| Fishbowl | `Fishbowl.swift`, `fishbowl.json` |
| Dare game and 4Head | `GameView.swift`, `GameEngine.swift`, `GuessView.swift`, `GuessGame.swift`, `TVScreen.swift` (`TVDareView`, `TVGuessView`). Free now that builder D is done with `TVScreen.swift`. |

Scope in this wave, per game: clocks, the stage layout, the final round, the safety answer, staged reveals, scoring chips and group-size tuning (section 4, items ranked 1 to 6).

### Wave 3: room features (3 builders in parallel)

| Builder | Builds | Files |
| - | - | - |
| F | Audience plumbing and reactions: `react` and `audience` messages, audience links, no more "full" refusals or the watching dead end | `Party.swift`, `PartyNet.swift` |
| G | Audience shell screen and reaction overlay on the stage | `PartyAudience.swift`, `PartyStage.swift` |
| H | Typed-text guard and word list | `PartyFilter.swift`, `Content/en/party/filter.json` |

Music production (P8 audio files) can land any time after wave 1 into `Content/music/`. No code conflicts.

### Wave 4: hooks and sharing (parallel, one builder per game again)

- **Each game:** `audienceView()` and `audienceAction` (P6 step 2), `PartyFilter.clean` on typed text (P9), and feeding its "moment" to the poster. Each builder touches its own game file only.
- **One builder:** the party poster and `PartyFinal` share (`GameOverView.swift`, `PartyViews.swift`).
- **Mafia builder:** ghosts (they need the reactions from wave 3).
- **Who runs this wave:** the wave 2 builders can come back for it.

### Wave 5: polish

- Wire music beds into each game's phases: one line per phase change, through `PartyAudio`.
- Run the UI walkthrough screenshots on iPhone, iPad and a TV-sized frame.
- Rename the strings that still say "rules".


## 6. Where we beat the commercial packs, and how to lean in

1. **Free, and every game in one app.** No pack to buy, no "megapicker" problem, no license locked to one platform.
   - Say "Ten party games. One free app. No console." on the store page and on every share poster.
   - The Netflix-style home is our megapicker.
2. **No console or PC. Any iPad or spare phone is the screen.**
   - Their games need a host PC or console plus a web join (see the [how to play page](https://www.jackboxgames.com/how-to-play)). Ours needs only phones, and joining needs no room code to type.
   - Make "Be the screen" a first-class tile on the home screen and in the lobby. Show a "Big screen on" badge in the lobby once one connects.
3. **Local Wi-Fi, no servers.** No lag from a server, no outages, and a reconnect that rejoins by itself.
   - Lean in by making the Reconnecting overlay charming (the Host: "Lost you for a second. Don't do that.").
4. **One-phone mode.** No other pack plays well with a single phone passed around a table: a camping trip, a bar, a family with one phone.
   - Keep every game playable passed around.
   - Keep clocks off by default there.
   - Make the curtain screen part of the show: "Hand it to Sam. Sam, don't let them see."
5. **Stakes and punishments.** No other pack has real-world consequences. The loser of every party game pays the stakes or draws a forfeit.
   - Show the stakes on the stage during the final round ("Loser does: ...") to raise the tension.
   - At the end, show the forfeit draw as a slot machine on the big screen.
6. **Night Awards across games.** One evening, many games, one awards card: a story of the whole night, not of one game.
   - Add awards fed by the new mechanics: Best Ghost, Most Write-It-For-Me, Crowd Favorite (audience votes), Biggest Comeback (the final round).
7. **Hall of Shame.** Filmed punishments are the most shareable thing any party game makes.
   - Offer to film the moment the stakes come due, then put the clip with the party poster.
8. **Heat levels.** One heat setting for the whole app (Chill to Wild, behind an 18+ check). Others offer an on/off family filter.
   - Add Family night (P9) so a mixed room can go safer for a single game without changing the app's heat.
   - Write content in four heat tiers for every game, starting with the final round prompts, which should be the spiciest at each heat.
9. **Mixed screen and no screen.** The same room works with or without a TV. Players never need to read rules, and the Host teaches in two lines.
   - Promote this as "Start in 10 seconds".

Remaining risks to watch:
- **Protocol bumps in waves 1 and 3.** Tell testers to update every phone.
- **Audience load on older host phones.** Test with 20 bots.
- **Music budget and licensing.** Decide before wave 5.
