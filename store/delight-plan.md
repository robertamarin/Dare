# Dare Daddy: delight plan

Research, audit and a prioritized plan for making the app feel more fun: motion, sheets, haptics, sound, pictures, emoji, copy and sharing.

Written December 2026 against branch `revamp`. The plan names files and views. Line numbers are left out on purpose because other work is changing these files.

Effort: **S** = under a day (most under an hour), **M** = 1 to 3 days, **L** = more than 3 days.

---

## Top 10 highest-impact items

| # | Item | Where | Effort | Section |
|---|------|-------|--------|---------|
| 1 | **Make the loser reveal a real moment.** Add a drumroll hold, then slam the loser's name in with a stamp, heavy haptic and sting. Make the forfeit draw a slot-machine roulette instead of an instant text swap. | `GameOverView` (`body`, `forfeitCard`), `PunishmentCard` in `Stakes.swift` | M | a1, a2 |
| 2 | **Deal and discard cards like a real deck.** "Done" flicks the card up and away, "Skip" drops it with a shake, and the next card is dealt from the pile behind it. | `GameView` (`CardView` transition, `did()`, `skip()`) | M | b1 |
| 3 | **Give each outcome its own haptic and sound, and put every haptic in one place.** Reveals currently play the same success buzz and `reveal` sound whether the imposter was caught or escaped. Two views also skip the haptics switch. | `PartyFX.swift` (`PartySuspense`), `Theme.swift` (`Feedback`), `PartyViews.swift` (`PartyPicker`), `Punchline.swift` | S to M | e |
| 4 | **Line up the winner moment.** Confetti, fanfare and the winner's name should hit on the same beat. Right now confetti starts before the podium has finished. Also stop the top bar cropping the crown sticker. | `PartyFinal` in `PartyViews.swift`, `ConfettiBurst` | S | a3 |
| 5 | **Reveal results from the bottom up.** Show answers from fewest votes to most, so the winner comes last. Also fix the pop animation that leaves each answer's sticker plate behind. | `PunchScreen.results` in `Punchline.swift`, matching result lists in `WhoSaid.swift`, `SpotTheFib.swift`, `VibeCheck.swift` | S | a4 |
| 6 | **Create an original Host mascot sticker with 5 expressions.** It replaces the gold mic circle next to every roast and becomes the face of the app. | `HostLine` in `PartyFX.swift`, toast in `GameView`, `GameOverView`, posters, empty states | M (art) + S (code) | c1 |
| 7 | **Add share cards for party games and for the best moments.** Today only the dare game has a poster. Add one for each party game's final, Punchline's "line of the night" and the Doodle telephone chain. | Generalize `PosterView` in `GameOverView.swift`; `PartyFinal`; `Punchline.swift`; `Doodle.swift` | M | g |
| 8 | **Give waiting players something to do.** Show live "done" chips that pop as each person submits. In phone mode, add emoji reactions that float up on the table screen. | `PartyWaiting` in `PartyViews.swift`, `PartyRoom` actions | M | a6, d |
| 9 | **Support Reduce Motion and Dynamic Type.** The code never checks Reduce Motion, and every font is a fixed size. | `PartyFX.slow`, `PartyBackdrop`, `ConfettiBurst`, `shelfMotion`, `HomeView.heroCarousel`, `Theme.rounded` | M | h |
| 10 | **Make the strike a stamp and size cards for the room.** A strike should land with a stamp, a heavy haptic and a thunk. Card text should fill the card so it reads at arm's length and across a table. | `StrikeMark`, `strikesHeader`, `CardView.textSize` in `GameView.swift` | S | a5, f |

Why these ten:

- **Items 1, 2 and 4 are the peaks and the ending of every session.** Peak-end says those moments decide how the whole night is remembered.
- **Item 2 is the most frequent interaction in the app.**
- **Item 3 fixes feedback that is wrong, not just plain.**
- **Items 6 to 8 are what turns a tool into a party.** That means a character, something people share afterwards, and nobody sitting idle.

---

## Part 1. What the evidence and expert practice say (19 principles)

Each principle has a one-line why and a source. Sources marked (seen) were confirmed in search results but not opened.

1. **Juice is layered feedback on unchanged rules.**
   - Why: in the classic demo, the same block-breaker goes from dull to delightful by adding particles, screen shake, sound and squash. The rules never change.
   - Sources: Jonasson & Purho, ["Juice it or lose it"](https://www.youtube.com/watch?v=Fy0aCDmgnxg) (2012). Jan Willem Nijman, ["The Art of Screenshake"](https://www.youtube.com/watch?v=AJdEqssNZ-U) (2013).
2. **Game feel comes from polish that is in harmony with input.**
   - Why: Swink defines feel as real-time control "with interactions emphasized by polish". Animation, sound and effects must agree with what your finger just did.
   - Source: Steve Swink, [Game Feel: The Secret Ingredient](https://gamasutra.com/design/game-feel-the-secret-ingredient) (seen).
3. **Causality, harmony and utility.**
   - Why: feedback should have an obvious cause and should "feel the way it looks, and the way it sounds". Haptic, sound and animation start on the same frame. Do not add feedback just because you can.
   - Source: Apple WWDC21, [Practice audio haptic design](https://developer.apple.com/videos/play/wwdc2021/10278/).
4. **Use different patterns for different meanings, and keep them restrained.**
   - Why: never use one haptic for both success and failure. Match intensity to the visual. "The best haptic experience is one that people may not be conscious of, but miss when it's turned off."
   - Source: Apple HIG, [Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics).
5. **Choose springs by duration first, then bounce.**
   - Why: use bounce 0 for everyday UI, about 0.15 for a brisk tail and about 0.3 for noticeable playfulness. Use above 0.4 with caution.
   - Why: springs keep a gesture's velocity, and anything with momentum but no overshoot "can often feel broken". Animations must be interruptible.
   - Sources: WWDC23, [Animate with springs](https://developer.apple.com/videos/play/wwdc2023/10158/). WWDC18, [Designing Fluid Interfaces](https://developer.apple.com/videos/play/wwdc2018/803/).
6. **Make exits shorter than entrances.**
   - Why: entering around 400 ms and exiting around 200 ms keeps pace. Things that leave should get out of the way.
   - Source: Material Design 3, [Easing and duration](https://m3.material.io/styles/motion/easing-and-duration) (seen).
7. **Keep motion purposeful, brief and optional.**
   - Why: motion should never be the only carrier of information. Keep frequent interactions calm and let people skip motion rather than wait for it.
   - Source: Apple HIG, [Motion](https://developer.apple.com/design/human-interface-guidelines/motion).
8. **Anticipation has value of its own.**
   - Why: people value a delayed pleasure partly for the savoring. Peggle's last-peg slow-motion is the textbook game version. A short hold before a reveal is the point, not a delay.
   - Sources: Loewenstein (1987), [Anticipation and the Valuation of Delayed Consumption](https://www.cmu.edu/dietrich/sds/docs/loewenstein/AnticipationDelayed.pdf) (seen). [Peggle](https://en.wikipedia.org/wiki/Peggle) (seen).
9. **Tease a curiosity gap before you close it.**
   - Why: curiosity needs a known gap. Show part of the answer, such as the word or "3 votes", before the name.
   - Source: Loewenstein's information-gap theory, [PBS NOVA](https://www.pbs.org/wgbh/nova/article/how-to-stimulate-curiosity/) (seen).
10. **Design the peak and the end.**
    - Why: people judge an experience by its most intense moment and how it ends. Build the high points and end on one.
    - Source: NN/g, [The Peak-End Rule](https://www.nngroup.com/articles/peak-end-rule/).
11. **Celebrate instantly, and make timing part of the art.**
    - Why: Duolingo plays the session-complete celebration at once while data saves in the background. Their streak milestone animation measurably raised 7-day retention, and "timing mattered as much as the artwork".
    - Sources: Duolingo, [Android performance](https://blog.duolingo.com/android-app-performance/). Duolingo, [Animating the streak](https://blog.duolingo.com/streak-milestone-design-animation/).
12. **Variable rewards keep a loop fresh, if you use them honestly.**
    - Why: a reward you cannot predict holds attention better than a fixed one. For a party game this means surprise content and rare special cards, not compulsion loops.
    - Source: Nir Eyal, [Variable Rewards](https://www.nirandfar.com/want-to-hook-your-users-drive-them-crazy/) (seen).
13. **Pace one task at a time, with an "illusion of awareness".**
    - Why: Jackbox's Jack Principles call for one clear next step, a host that reacts to what players actually did, and TV-style transitions that non-gamers can follow. Laughter matters more than winning.
    - Source: Built In Chicago, [These Design Principles Made Jackbox a Party Game Phenomenon](https://www.builtinchicago.org/articles/jackbox-games-design-party-pack).
14. **Everyone has something to do, and it must be easy enough for an aunt.**
    - Why: Jackbox playtests with 3 to 8 players. Allard Laban's test is that if he finds it hard to use, his aunt will too.
    - Sources: GDC 2021, [The Jackbox Party Pack Unboxed](https://gdcvault.com/play/1027202/). The same [Built In](https://www.builtinchicago.org/articles/jackbox-games-design-party-pack) article.
15. **Text must read across a room.**
    - Why: tvOS designs for about 10 ft, with 29 pt default text, 23 pt minimum and heavier weights. A phone held out at a table is the same problem at a smaller scale.
    - Sources: Apple WWDC16, [Designing for tvOS](https://developer.apple.com/videos/play/wwdc2016/802/) (seen). [HIG Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility).
16. **Sound sets the room's energy.**
    - Why: in a controlled Kahoot study, music had a significant effect on classroom dynamics while points mattered less. Sound should also respect the silent switch.
    - Sources: Wang, [Effect of points and audio in Kahoot](https://folk.idi.ntnu.no/alfw/publications/ECGBL2016-Effect_of_points_and_audio_in_Kahoot.pdf) (seen). Apple HIG, [Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio).
17. **Use one illustration system with a character at its heart.**
    - Why: Duolingo keeps a few clear shapes and minimal detail, and new characters must resemble the main one. That consistency lets a small team ship hundreds of assets.
    - Sources: Duolingo, [Shape language](https://blog.duolingo.com/shape-language-duolingos-art-style/). Duolingo, [Building character](https://blog.duolingo.com/building-character/) (seen).
18. **Use emoji and icons sparingly, keep the voice constant and the tone flexible, and teach through play.**
    - Why (emoji and icons): icons are ambiguous without labels. Emoji belong "infrequently and deliberately".
    - Why (humor): humor annoys people who are frustrated or who see the same message again and again.
    - Why (onboarding): tutorials did not improve task success. Contextual help at the moment of need did better.
    - Sources: NN/g, [Icon Usability](https://www.nngroup.com/articles/icon-usability/) (seen). Mailchimp, [Voice and Tone](https://styleguide.mailchimp.com/voice-and-tone/) (seen). NN/g, [Tone of voice dimensions](https://www.nngroup.com/articles/tone-of-voice-dimensions/). NN/g, [Mobile tutorials](https://www.nngroup.com/articles/mobile-tutorials/). [Miyamoto on World 1-1](https://www.gamedeveloper.com/design/how-miyamoto-built-i-super-mario-bros-i-legendary-world-1-1).
19. **Make it accessible and shareable.**
    - Why (motion): with Reduce Motion on, replace status motion with a dissolve or color change and stop decorative motion.
    - Why (flashing): never flash more than 3 times a second.
    - Why (sharing): people share what makes them look good and what moved them. Wrapped-style cards are fixed-size images built from data.
    - Sources: Apple, [Reduced Motion evaluation criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/reduced-motion-evaluation-criteria/) (seen). [WCAG 2.3.1](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html) (seen). [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/avoid-flickering-images-and-repetitive-patterns/). Jonah Berger, [STEPPS](https://knowledge.wharton.upenn.edu/article/contagious-jonah-berger-on-why-things-catch-on/). Spotify, [Wrapped share cards](https://engineering.atspotify.com/2022/3/jordan-loeser-web-engineer).

**SwiftUI tools on iOS 17 used in this plan:**

- [`sensoryFeedback(_:trigger:)`](https://developer.apple.com/documentation/swiftui/view/sensoryfeedback(_:trigger:condition:)). Feedback types include success, warning, error, selection, start, stop, increase, decrease, levelChange and `impact(weight:intensity:)`.
- `phaseAnimator` and `keyframeAnimator`, from WWDC23 [Wind your way through advanced animations in SwiftUI](https://developer.apple.com/videos/play/wwdc2023/10157/). Use keyframes when you need full control. Keyframe animations do not retarget mid-flight.
- `.spring(duration:bounce:)`, `.contentTransition(.numericText())`, `symbolEffect`, `matchedGeometryEffect`, `scrollTransition` and TipKit.

**Gaps in the evidence:**

- No rigorous research on reveal timing for game shows. The durations below are design judgment, tuned to the springs Apple recommends.
- No credible source on confetti amounts.
- No designer interview for Heads Up!.

---

## Part 2. Audit

### What is already good (keep it)

- **A real design system.**
  - `StickerPlate`, `.sticker()`, `.hardShadow()` and the die-cut SVG stickers all share one ink outline and one hard shadow.
  - The SVGs use the same recipe: viewBox -15 -15 150 150, about -5 degree tilt, 18.5 white die-cut border, 4.5 ink outline, ink shadow offset (3, 6) at 32 percent, and flat fills from about 8 colors.
  - This is exactly the consistency principle 17 asks for. The home screen, cards and posters look like one product.
- **Tactile buttons.** `BigButtonStyle` drops onto its shadow when pressed, in 80 ms. This is honest and physical, and it should not change.
- **The suspense machinery already exists.**
  - `PartySuspense` holds the result behind a 1.9 s drumroll card with a wobbling sticker and bouncing dots, then springs it in with a `reveal` sound.
  - `PartyFlipCard` does a 3D flip with sound and haptic. Its cover sticker bobs to invite the tap.
- **The podium already builds tension.** `PartyScores(podium: true)` brings places in last-first at 450 ms steps, bars grow and numbers count up (`CountUp`), then a fanfare and confetti play.
- **The Time Bomb is the best moment in the app.**
  - The fuse length is hidden (12 to 32 s), and the ticks speed up from 0.9 s down to 0.16 s, each with a tick sound and a haptic.
  - It ends in BOOM. This is anticipation done right.
- **No Peeking reads well.**
  - The 3, 2, 1 countdown plays a tick and a tap on each beat.
  - Correct answers get ding plus success, passes get a skip sound, and time's up gets a buzzer.
  - Words are huge on a full-bleed color screen (screenshot 36), which follows principle 15.
- **The host has an "illusion of awareness".** `HostSays` picks lines for the actual situation: a tie, a blowout, a close finish, a flop, a sweep, or a player on the edge. Lines never repeat twice in a row.
- **The basics are right.**
  - Sound uses the `.ambient` audio session, so it mixes with the party's music and respects the silent switch (HIG Playing audio).
  - Options has switches for sound and haptics.
  - The screen stays awake during games.
- **Sharing exists.** `PosterView` renders at 360 x 640 @3x, which gives 1080 x 1920 for stories. The Hall of Shame films the punishment, and `ShareLink` shares both.
- **The home screen has life.** `shelfMotion()` uses `scrollTransition` for a 3D card swing, the hero carousel auto-advances, and `bob()` floats the stickers.

### Gaps found (each is addressed in Part 3)

1. **Reduce Motion is never checked.**
   - There are zero references to `accessibilityReduceMotion` or `isReduceMotionEnabled`.
   - Always-on motion: `PartyBackdrop` (`TimelineView` at 30 fps), `phaseAnimator` bobs, 3D flips, `shelfMotion` 3D rotation, confetti and the carousel auto-advance.
2. **Fonts are all fixed sizes** (`Theme.rounded(size)`), so Dynamic Type has no effect.
3. **The haptic vocabulary has 3 words:** medium impact, warning and success.
   - `PartySuspense` always plays `reveal` + success, even when the result is bad news, such as "the imposter escaped". This breaks HIG principle 4.
4. **Two views ignore the haptics switch.** `PartyPicker` (`PartyViews.swift`) and the Punchline vote list call `Feedback.tap()` directly instead of `PartyFX.tap()` or `model.tap()`.
   - Generators are also created fresh per call without `prepare()`, which can add latency.
5. **The dare game's biggest moment is flat.**
   - `GameOverView` shows "Riley loses" at once and plays `loserSound` plus a warning with no build-up.
   - Drawing the forfeit is an instant text swap, in both `GameOverView.forfeitCard` and `PunishmentCard`.
6. **`PartyFinal` timing is off.**
   - `ConfettiBurst` starts on appear, before the podium finishes. The fanfare fires at `wait` while the winner name pops at `wait + 0.2`.
   - Screenshot 52 shows the crown sticker cropped under the top bar.
   - The winner uses `Icon-fearless`, which is also the "Fearless" award icon.
7. **Punchline results reveal the winner first.**
   - `partyPop(delay: 0.15 * index)` runs top-down, which spoils the suspense.
   - `.partyPop` is applied before `.sticker`, so the plate appears at once and only the text pops.
8. **Card change is a plain cross-fade** (`.scale(0.94)` + opacity), even though `CardView.plate` already draws a pile of cards behind. The pile is begging to be dealt from.
9. **Mid-game numbers jump without animating:** the strike count text, the card timer and the room head count.
10. **Waiting is passive.** `PartyWaiting` is a spinner plus a list of names. Players who are done have nothing to do, which breaks principle 14.
11. **System symbols break the sticker style.**
    - Status screens use SF Symbols (antenna, hourglass, wifi.exclamationmark, door, hand.raised), as does the hand-back thumbs-up.
    - The host is a mic in a gold circle, the stakes badge is an SF flame and the Hall of Shame button is SF film.stack. These read as generic next to the stickers.
12. **There are no emoji anywhere in UI strings.** This is mostly good, since the stickers carry the personality. The missed chance is reactions and share text.
13. **Card text leaves the card mostly empty.**
    - Text is 21 to 27 pt in a card that fills most of the screen (screenshot 09).
    - "Rule is on" (pink) and "Skip" (red) look nearly the same despite opposite meanings.
14. **Only the dare game gets a share poster.** No party game final, funniest answer or drawing chain can be shared.
15. **Small inconsistencies:**
    - The SVG ink is `#24104F` but `Theme.ink` is `#150833`.
    - `Start.wav` and `loserSound.wav` sit at the bundle root while the other sounds are in `Content/sounds`.

---

## Part 3. The plan

### Shared foundation (do first, S)

Add two small types to `Theme.swift`, or a new `Motion.swift`, so every item below uses the same tokens.

```swift
enum Motion {
    static let press  = Animation.spring(duration: 0.12, bounce: 0)      // buttons, chips
    static let settle = Animation.spring(duration: 0.35, bounce: 0)      // layout changes, sheets
    static let deal   = Animation.spring(duration: 0.45, bounce: 0.22)   // a new card arrives
    static let pop    = Animation.spring(duration: 0.50, bounce: 0.32)   // banners, chips, results
    static let slam   = Animation.spring(duration: 0.35, bounce: 0.45)   // only the loser and winner names
    static let exit   = Animation.easeIn(duration: 0.20)                 // anything leaving
}
```

How the tokens map to the current code:

- `spring(response:dampingFraction:)` maps roughly as response ≈ duration and dampingFraction ≈ 1 - bounce.
- Existing values like `(0.5, 0.5)` have about 0.5 bounce. Keep those for the two celebration slams only, and calm everything else down to 0 to 0.3 (principle 5).

`FX` is one entry point for haptics and sound that always respects the Options switches. Remove direct `Feedback.tap()` calls from views (`PartyPicker`, `PunchScreen.vote`). Where a view owns the trigger, prefer `.sensoryFeedback(..., trigger:)`. Keep prepared `UIImpactFeedbackGenerator`s in `Feedback` for imperative calls such as bomb ticks, and call `prepare()` when a screen appears.

### (a) Celebration and suspense moments

**a1. Loser reveal in the dare game (M)**

Where: `GameOverView.body`. Replace the instant show with three phases driven by `@State var stage`.

1. **Hold, 0 to 1600 ms.**
   - Show only the skull sticker, shaking with a `keyframeAnimator`: rotation -6, 6, -4, 4, 0 degrees, repeating every 400 ms.
   - Show the kicker "And the loser is..." with three bouncing dots, reusing `SuspenseCard`'s dots.
   - Sound: `drumroll`. Haptic: a light impact every 200 ms with intensity rising from 0.3 to 0.8, using `impact(weight: .light, intensity:)`.
2. **Slam at 1600 ms.**
   - "Riley loses" scales from 2.2 to 1.0 with `Motion.slam`, rotating from -8 to -2 degrees.
   - The screen shakes once: offset x keyframes 0, -10, 8, -5, 0 over 300 ms.
   - Play `.error` haptic, a new `stamp` sound and then `loserSound`.
3. **Then.** At 400 ms the verdict line pops (`partyPop`). Awards stagger in at 120 ms each.

- Why: peak-end (10), anticipation (8) and the Jack Principles' TV-style reveal (13).
- Reduce Motion: keep the 1.6 s hold and the sounds, and swap the shake and scale for a cross-fade.

**a2. Forfeit roulette (M)**

Where: `GameOverView.forfeitCard` and `PunishmentCard` in `Stakes.swift`.

- "Draw the forfeit" spins through 8 to 10 candidate lines in the text slot.
- The gaps grow from 60 ms to 320 ms with an ease-out (total about 1.4 s). Each line slides vertically like a slot reel, using `.transition(.push(from: .bottom))`, and plays `.selection` plus a `tick`.
- It lands with `Motion.slam`, a `stamp` sound and a heavy impact. A small red "FINAL" sticker tag rotates in at -6 degrees.
- "Draw a different one" spins faster (about 0.8 s). Players keep pressing it, so it should not drag (principle 7).
- Why: variable reward (12), anticipation (8), and it turns a passive moment into a group "ooooh".

**a3. Winner moment in party games (S)**

Where: `PartyFinal` in `PartyViews.swift`.

- Gate `ConfettiBurst` behind `@State var fired`. Set it at `wait + 0.2`, the moment the winner's name pops, and play `fanfare` and `.success` in that same call (principle 3).
- Fire two bursts from the left and right corners rather than one curtain. Use 60 pieces each over 2.5 s.
- Add `.padding(.top, 24)` above the trophy so the top bar no longer crops it (screenshot 52).
- Replace `Icon-fearless` with a new `Icon-trophy` (see c), so the winner icon is not the same as an award icon.
- Before the podium, add a 600 ms kicker "AND THE WINNER IS" with a short `drumroll`. The kicker already exists as text, so animate it in alone first.

**a4. Bottom-up result reveals (S)**

Where: `PunchScreen.results`. Apply the same idea to the result lists in `WhoSaid.swift`, `SpotTheFib.swift` and `VibeCheck.swift`.

- Reverse the delay to `partyPop(delay: 0.35 * Double(entries.count - 1 - index))`, so the fewest votes appear first and the winner last.
- The winner's row gets `Motion.slam`, a gold sticker plate and a `ding`.
- Move `.partyPop` after `.sticker(...)` so the whole plate pops, not just the text.
- Hold the vote count ("3 votes") 300 ms before the author's name on each row. That is the curiosity gap (9).

**a5. Strike stamp (S)**

Where: `StrikeMark` and `GameView.skip()`, `bombResult`, `brokeRule`.

- When a slot fills, a `keyframeAnimator` scales it 1.0, 1.7, 0.95, 1.1 over 350 ms and rotates it 0, -14, -8 degrees, like a rubber stamp landing.
- Play a heavy impact and a new `thunk` sound.
- When a player reaches limit minus 1 (`isOnTheEdge`), the remaining empty slot pulses red with `phaseAnimator` and plays a single `.warning`. The roast for "edge" already exists.
- Animate the "n of 10 strikes" label with `.contentTransition(.numericText())`.

**a6. Live submissions on shared screens (M)**

Where: `PartyWaiting`.

- Replace the spinner and name list with one chip per player: grey with a dashed outline, which flips to their accent color with a check when they submit.
- The flip uses `Motion.pop`, a `pop` sound and `.selection` on the table or host phone. When the last one lands, play `reveal`.
- Jackbox's "illusion of awareness" (13) applies here: the room watches itself fill up.

**a7. Suspense card per outcome (S)**

Where: `PartySuspense.start`.

- Add an `outcome: Outcome` parameter (`.good`, `.bad`, `.neutral`). Blend In knows caught vs escaped, Fib knows whether anyone was fooled, and so on.
- Good: `reveal` + `.success`. Bad: `fail` sting + `.error`. Neutral: `reveal` + medium impact.
- Keep the 1.9 s hold. That is in a good range and the screens are built around it.

**a8. Rare golden card (M)**

Where: `CardView` and the `GameEngine` draw.

- About 1 in 20 cards is drawn as a "Golden" card: gold foil plate, a shimmer sweep using `phaseAnimator` on a diagonal gradient mask every 2.5 s, and double reward (removes 2 strikes).
- It enters with `Motion.slam`, a `reveal` sound and `.success`.
- Why: variable reward (12), used for fun and not compulsion. Link Up already has gold and devil cards, so this matches the app's own language.

**a9. Timer endings (S)**

- **`CardView.startTimer`:** in the last 5 seconds play `tick` + light impact each second, and the capsule turns `Theme.danger` and pulses (scale 1.0 to 1.08, 0.5 s). At 0 play `buzzer` + `.warning`, which exists today but has no sound. Show the number with `.contentTransition(.numericText(countsDown: true))`.
- **`GuessView.beginCountdown`:** add light haptics to the last-5-seconds ticks. The player holds the phone on their forehead and cannot see the clock, so touch is their main channel. Escalate the 3, 2, 1 countdown haptics from light to medium to heavy, then `.success` on GO.

### (b) Transitions and sheets

**b1. Deal and discard (M)**

Where: `GameView`, the `CardView` `.transition`.

- Replace the transition with an asymmetric one that depends on the last move. Store `@State var lastMove: Move` (`.done`, `.skip`, `.vote`).
  - **Done:** removal flies up and right (offset y -500, x 120, rotation 12 degrees) with `Motion.exit` in 220 ms. Haptic: medium impact. Sound: new `swish`.
  - **Skip:** removal drops down (offset y 600, rotation -8 degrees) after a 120 ms horizontal shake. Haptic: `.warning`. Sound: `thunk`.
  - **Insertion:** the new card comes from the pile, starting at scale 0.92 with y offset 14 and rotation 2.5 degrees, which matches the back card in `CardView.plate`. It springs to identity with `Motion.deal` (450 ms) and plays a soft `deal` sound.
- Delay the insertion 80 ms after the removal starts so the two never overlap visually. Exits stay shorter than entrances (principle 6).
- Optional at M+: allow a swipe-up on the card as an alternative to "Done", with velocity carried into the spring (principle 5). Keep the buttons. Swipes are invisible to new players.

**b2. Hold-to-reveal secrets (S)**

Where: `PartyFlipCard`.

- Optionally, a press-and-hold of 400 ms fills a ring around the hand icon, with a haptic intensity ramp from 0.2 to 0.7. Then the card flips.
- This prevents accidental reveals while the phone is being passed, and builds a tiny anticipation.
- Move the flip haptic to the 90 degree point, half the flip duration (about 300 ms), so the "click" lands when the card is edge-on (principle 3).

**b3. Pass-the-phone curtain (S)**

Where: `PartyCurtain` and `PartyRootView.passContent`.

- When "I'm Sam" is pressed, two accent-colored halves slide apart from the middle over 350 ms with `Motion.settle` and a `whoosh`, instead of the 200 ms cross-fade.
- When the turn ends, they close (250 ms) before the next curtain shows. This reads as a privacy screen and gives a TV-style beat between players (13).

**b4. Round interstitials (S)**

Where: `PartyRootView`, on `room.stage` or round changes.

- Add a 900 ms full-screen "Round 2" card: the game sticker plus a large number, entering with `Motion.pop` and a `whoosh`, then leaving with `Motion.exit`.
- Skip it on round 1, and on the host's phone when it is also the table screen.

**b5. Score overtakes (M)**

Where: `PartyScores`.

- On the results screen, show rows in the previous round's order first. After 500 ms, apply the new order with `withAnimation(Motion.settle)`. The rows are already keyed by `element.id`, so they slide past each other.
- A player who climbs gets a small "+1 place" arrow sticker that pops.
- Overtakes are natural mini-peaks (10).

**b6. Sheet choices (S)**

- **Keep sheets** (`SheetScaffold`) for settings, rules, stakes, scoreboard and the party game page. Those are side trips, and the medium detent for the mid-game scoreboard is right.
- **Never use a sheet for a reveal or result.** Reveals must own the full screen. This is already true; keep it.
- Add `.presentationCornerRadius(30)` so sheets match the sticker radius.
- **`PosterSheet`:** animate the poster in as if it slid out of a printer (y offset -40 to 0 plus opacity, 500 ms, `Motion.deal`), with a camera shutter sound and `.success`. Today it appears in place.
- **Exit:** keep the system `confirmationDialog` for leaving a game. It is a destructive choice and should feel serious, not playful.

**b7. Root transitions (S)**

Where: `ContentView`.

- From home into a game, do a 300 ms wipe in the deck or game accent color, using a circle that grows from the center via `.transition(.scale)` on a colored overlay. Play the existing `Start` sound on top.
- Going back home: a plain 200 ms fade.

**b8. Number changes (S)**

Add `.contentTransition(.numericText())`, animated with `Motion.settle`, to:

- The strike count label and the round label in `GameView.topBar`
- The room head count in `PartyRootView.topBar`
- The No Peeking score pills
- The card timer

**b9. Toast (S)**

Where: `GameView` toast.

- Add a 2-keyframe wobble on entry (rotation -6, -2 degrees) and color by meaning: gold for good, `Theme.danger` for strikes, paper for neutral.
- Exit stays at 250 ms ease-in. That is already right.

### (c) Pictures and illustrations

**Style brief for every new sticker.** It must match what is already in `Assets.xcassets`.

- **Canvas and tilt:** SVG, viewBox `-15 -15 150 150`, artwork inside about 120 x 120, whole group rotated -5 degrees, or +5 for variety. Never more.
- **Outline stack:**
  - A 18.5 white die-cut border stroke under everything.
  - A 4.5 ink outline in `#24104F` (choose one ink and update `Theme.ink` or the SVGs to match).
  - A hard shadow: the shape in ink at 32 percent, offset (3, 6). No blur.
- **Color:** flat fills only, 3 to 4 per sticker, from `#FFD23F`, `#FF4B4B`, `#FF8A3D`, `#7A3CFF`, `#35C46B`, `#FF6FB5`, `#3DB8FF` and cream `#FFF6E6`. At most one white gloss highlight. No gradients and no text inside stickers.
- **Shape:** round joins and caps. One clear silhouette that reads at 20 pt, chunky and slightly caricatured with few details (principle 17).
- **Small sizes:** each sticker used in labels gets an `IconSmall-` variant with a thinner border and no shadow, as today.
- **Originality:** do not copy any existing game's characters, mascots or art. Design fresh shapes in this style.

**c1. The Host mascot (M art, S code), highest priority.**

- **Concept:** an original character, for example a chunky retro stage microphone with a pencil mustache, raised eyebrows and a gold bow tie. "The Daddy" of Dare Daddy.
- **Five expressions:**

| Expression | Used for |
|---|---|
| Smug | Default |
| Cackling | Roasts and skips |
| Gasp | Twists, imposter escaped, bomb |
| Side-eye | Chicken award, "Don't wait for them" |
| Sleepy | Waiting and empty states |

- **Where:**
  - `HostLine`: replace the mic in a gold circle with a 36 pt mascot and pick the expression from the host line's moment key.
  - The `GameView` toast: 28 pt, on the left.
  - `GameOverView`: next to the verdict.
  - `PosterView` footer.
  - Empty states: Hall of Shame, no rooms found.
- **Motion:** a 2-frame "talk" using `phaseAnimator` (scale y 1.0 to 1.04, 160 ms, 3 cycles) when a line appears. Static under Reduce Motion.
- Why: principles 17 and 13. A character gives the app a voice people talk about.

**c2. New stickers and where they go**

| Sticker | Replaces or adds | Where |
|---|---|---|
| `Icon-trophy` (gold cup with a star) | `Icon-fearless` on the winner | `PartyFinal`, party share cards |
| `Icon-ballot` (box with a card going in) | Wobbling game icon during "Counting the votes" | `SuspenseCard`, vote headlines |
| `Icon-stamp-strike` (red X rubber stamp) | Adds | Strike toast, a5 |
| `Icon-hand-off` (hand passing a phone) | Adds | `PartyCurtain` above the name, `PartyHandBack` (replaces SF thumbs-up) |
| `Icon-radar` (dish with waves) | SF antenna | `PartyJoin` looking, `PartyStatus` connecting, Join pill |
| `Icon-hourglass` | SF hourglass | `PartyStatus` loading and watching |
| `Icon-unplugged` (cable with a spark) | SF wifi.exclamationmark | `PartyStatus` lost |
| `Icon-door` | SF door | `PartyStatus` closed |
| `Icon-flame` | SF flame.fill | `StakesBadge`, stakes row on home |
| `Icon-clapper` (clapperboard) | SF film.stack | Hall of Shame button, `HallOfShameView` header, `RecordShameButton` |
| `Icon-stopwatch` | SF timer | `CardView` timer capsule (small variant) |
| `Icon-popper` (party popper) | Adds | Round winner banners, Night Awards |
| `Icon-golden` (gold card) | Adds | a8 golden card |
| Night Awards medal set (ribbons in 5 colors) | Adds | Night Awards cards |
| Empty-state scene: Host holding an empty picture frame | Adds | Hall of Shame empty state |

Keep SF Symbols inside buttons and system UI (xmark, gear, list.number, checkmark). They are controls, not characters. Where an SF Symbol stays visible on a waiting screen, give it a `symbolEffect`:

- `.variableColor.iterative` on the antenna while searching
- `.pulse` on the hourglass
- `.bounce` on the checkmark when a game row is picked in `PartyLobby.gameRow`

**c3. Fill the card (S)**

Where: `CardView`.

- Raise `textSize` to 34, 30 and 26 pt by length, plus `.minimumScaleFactor(0.7)`.
- Raise the faded deck sticker in the corner from 0.13 to 0.18 opacity.
- This follows the room-readability principle (15). See also h for Dynamic Type.

### (d) Emoji: where they add fun and where they clutter

Today there is no emoji in UI strings, and the sticker system carries the personality. That is right for chrome and should stay. Use emoji only where they are faster than art or need to travel outside the app.

**Add emoji here:**

1. **Live reactions (M)**
   - In phone mode, during reveal and result phases, show a bar of 5 big emoji buttons on players' phones: 😂 🔥 💀 😳 👏.
   - Tapping one sends a `react` action. On the table or host screen it floats up from a random x position over 1.6 s with a drift, then fades.
   - Cap at 3 per second per player. Play a soft `pop` on the table only.
   - Why: everyone gets something to do (14), it costs nothing in art, and emoji are universal.
2. **Share-as-text strings (S)**
   - `over.shareText`, party final text and Night Awards text, for example: "💀 Riley lost Dare Night. Forfeit: ..." or "🏆 Sam won Punchline. Line of the night: ...".
   - These render in iMessage and group chats, where emoji earn their keep.
3. **Heat picker labels (S, optional)**
   - A small emoji after each heat name: Chill 🧊, Classic 🙂, Rising 🌶️, Wild 😈.
   - It is instantly scannable, and the labels stay readable as text. Test it next to the stickers, and drop it if it looks busy.
4. **Hall of Shame clip titles (S)**
   - When saving, auto-title with a short emoji tag by game, such as 🎭 Blend In or 🎨 Doodle. Titles show up in share sheets and Photos.

**Do not add emoji to:**

- Button labels, card text or host lines. Screen readers read emoji names aloud ("face with tears of joy"), and they compete with the stickers.
- Error and status screens. Keep tone plain there (principle 18).
- Anything that already has a sticker. Never put an emoji and a sticker in the same element.
- The `DeckInfo.emoji` fallback. Keep it as a fallback only, and make sure every deck ships a sticker.

### (e) Sound and haptics map

New sounds to make or license (short, under 1.2 s except where noted, all at matched loudness): `stamp`, `thunk`, `swish`, `deal`, `fail` (a short original "wah" sting), `shutter`, `heartbeat`, `cheer` (2 s crowd). Move `Start.wav` and `loserSound.wav` into `Content/sounds` for consistency. Keep the `.ambient` session.

| Event | Where | Haptic (iOS 17 `SensoryFeedback` or generator) | Sound | Change |
|---|---|---|---|---|
| Any big button press | `BigButtonStyle` | none (frequent; principle 7) | none | keep |
| Pick a deck, game row, name chip, vote choice | `HomeView`, `PartyLobby.gameRow`, `PartyPicker` | `.selection` | none | change from medium impact, route through `FX` |
| Confirm vote or send answer | `PartyPicker`, `PunchScreen` | `.impact(weight: .light)` | `pop` | add haptic |
| Card done | `GameView.did()` | `.impact(weight: .medium)` | `swish` | add sound |
| New card dealt | `GameView` | none | `deal` (quiet) | add |
| Skip or strike | `GameView.skip()`, `StrikeMark` | `.impact(weight: .heavy)` then `.warning` 120 ms later | `thunk` | add sound, split haptic |
| One strike from losing | `isOnTheEdge` | `.error` | `heartbeat` (single) | add |
| Hard card done | `GameView.did()` | `.success` | `ding` | add |
| Golden card appears | a8 | `.success` | `reveal` | new |
| Bomb fuse tick | `lightFuse` | `.impact(weight: .light, intensity: 0.3 rising to 1.0)` as the gap shrinks | `tick` | make intensity rise |
| Bomb boom | `lightFuse` | `.error`, plus an AHAP rumble of 0.5 s at intensity 1 | `boom` | upgrade |
| Flip secret card | `PartyFlipCard` | `.impact(weight: .medium)` at the 90 degree mid-point | `flip` | retime |
| Hold-to-reveal fill | b2 | continuous ramp 0.2 to 0.7 (AHAP) | none | new |
| Hand phone over ("I'm Sam") | `PartyCurtain` | `.impact(weight: .medium)` | `whoosh` | keep |
| Drumroll hold | `PartySuspense` | light impacts every 250 ms, intensity 0.2 rising to 0.6 | `drumroll` | add haptic |
| Reveal, good outcome | `PartySuspense` | `.success` | `reveal` | outcome-aware |
| Reveal, bad outcome | `PartySuspense` | `.error` | `fail` | new |
| Player submits (shared screen) | a6 | `.selection` | `pop` | new |
| Player joins room | `PartyLobby` | `.impact(weight: .light)` (host only) | `pop` | new |
| Countdown 3, 2, 1 | `GuessView.beginCountdown` | light, medium, heavy impact | `tick` | escalate |
| GO | `GuessView` | `.success` | `Start` | add haptic |
| No Peeking correct | `GuessView.answer` | `.success` | `ding` | keep |
| No Peeking pass | `GuessView.answer` | `.impact(weight: .light)` twice, 80 ms apart | `skip` | make distinct from correct |
| Last 5 seconds | `GuessView`, `CardView` timer | `.impact(weight: .light)` per second | `tick` | add haptic |
| Time's up | both | `.warning` | `buzzer` | add sound to `CardView` |
| Forfeit roulette tick | a2 | `.selection` | `tick` | new |
| Forfeit lands | a2 | `.impact(weight: .heavy)` | `stamp` | new |
| Loser slam | a1 | `.error` | `stamp` then `loserSound` | new |
| Winner | `PartyFinal` | `.success` | `fanfare` (+ `cheer`) | resync with confetti |
| Score overtake | b5 | `.impact(weight: .light)` | `swish` (quiet) | new |
| Start recording or stop | `RecordShameButton` | `.start` / `.stop` | system | add |
| Poster created | `PosterSheet` | `.success` | `shutter` | new |
| Reaction received (table) | d1 | none | `pop` (quiet) | new |

Rules for this map:

- No haptic or sound on the table screen when a TV is attached. This already holds, via `partyOnTV`.
- Haptics fire only on the phone of the person who acted, except for shared-screen events.
- Never pair a "success" haptic with bad news (principle 4).
- Haptic, sound and the start of the animation fire in the same call (principle 3).

### (f) Copy and the host's voice

The host's voice in `lines.json` and `party/host.json` is the strongest copy in the app. Extend it to the flat system strings, but keep errors plain (principle 18).

| Key | Now | Suggested (rotate 2 to 4 variants where it repeats) |
|---|---|---|
| `over.title` | Game over | "The verdict is in" |
| `toast.did` | Done | variants: "Legend.", "Didn't even flinch.", "Respect." |
| `toast.hard` | Hard card done | "Hard card. Handled." |
| `toast.strike` | +1 strike | "+1 strike. Noted." |
| `party.counting` | Counting the votes | per game: "Counting the votes" / "Checking the evidence" / "Reading the room" |
| `party.handBack` | Everyone's done | "Phone in the middle." |
| `party.loading` | Getting ready | "Shuffling..." |
| `over.forfeit.hint` | {name} lost. Losing has consequences. | keep (good) |
| `party.lost`, `party.refused.*` | (errors) | keep plain and helpful, no jokes |

Other copy and teaching items:

- **Visual distinction (S):** make "Rule is on" use the deck color with a check icon and "Skip (+3 strikes)" use red with an X icon. Today both are pinkish-red. Labels with icons beat color alone.
- **Teach through play (M):** use TipKit, which is new in iOS 17, or a once-only host line on the first round of each game. Examples:
  - "First time? Tap the card. Only you look."
  - "Hold the phone on your forehead. Tilt down if they got it."

  Each shows once per game and never as a carousel before play. The 3-step "how" box on `PartyGameSheet` is good; keep it short. This follows NN/g and World 1-1 (principle 18).
- **Host expressions** tie copy to art (c1). Every `HostSays` moment key maps to an expression.

### (g) Shareable moments

Turn `PosterView` into a `ShareCard` template: fixed 360 x 640 pt rendered at @3x (1080 x 1920), the app's backdrop, the logo top, a sticker, a big name, the content, and the footer "Dare Daddy. Free on the App Store." Spotify's lesson: fixed-size cards fed by data, designed with localization in mind.

1. **Party final card (M).** Winner name, trophy, podium of the top 3, the host's line, and the punishment if any. Add a "Share" button to `PartyFinal` under "Play again". The winner gets something to brag about (social currency).
2. **Punchline "Line of the night" (S on top of 1).** The prompt card plus the winning answer in a gold sticker, with the author's name and vote count. Funny lines are the thing people screenshot already.
3. **Doodle telephone chain (M).** A tall strip: prompt, drawing, guess, drawing, final guess, rendered from the reveal data. How far a chain drifts is the funniest artifact the app produces. Offer it on `doodle-reveal`.
4. **Blend In "I fooled everyone" (S).** Shown when the imposter escapes: the imposter's name, the secret word they never knew, and "Nobody suspected a thing."
5. **Night Awards (in progress elsewhere).** Use the same template with 3 to 5 medals and a date, and keep the loser's punishment off the default card (see next item).
6. **Clean-version switch (S).** If any card text comes from Wild heat, show a "Hide the spicy bits" toggle on the share sheet that blurs or replaces adult text. People share to family group chats too.
7. **Hall of Shame video frame (L).** Burn a sticker frame into exported clips with `AVMutableVideoComposition` and a Core Animation layer: the Host mascot in a corner, the punishment as a caption, and the app name. A shared clip then explains itself.
8. **Timing.** Offer sharing at the peak: right after the slam or winner reveal settles (about 2 s), as a small sticker button that pops in next to the name. Do not hide it at the bottom.

Guardrails:

- Keep important content out of the top and bottom 250 px of the 1920 px card, where story apps overlay their UI. This is design judgment, not a sourced figure.
- Never include other players' adult content without the clean-version choice.

### (h) Accessibility and Reduce Motion

**h1. One switch for calm motion (S).**

- Add `PartyFX.calm`: true when `UIAccessibility.isReduceMotionEnabled` is on, or when an in-app "Screen effects" toggle in Options is off. Use the descriptive name; never call it "epilepsy safe" (Game Accessibility Guidelines).
- In views, read `@Environment(\.accessibilityReduceMotion)`.
- Keep `PartyFX.slow` for UI tests. Calm does not shorten the suspense holds; it swaps how things move.

**h2. What each effect becomes under calm (S to M):**

| Effect | Calm alternative |
|---|---|
| `PartyBackdrop` drifting blobs, twinkling stars | Draw one static frame (`TimelineView` paused) |
| `phaseAnimator` bobs (`bob()`, curtain sticker, flip cover, trophy) | Static |
| `PartyFlipCard` 3D flip | 250 ms cross-fade between faces |
| `shelfMotion` 3D swing | Scale-only 0.96, no rotation |
| Hero carousel auto-advance | Off |
| `ConfettiBurst` | 20 pieces falling straight, or a static sticker burst behind the trophy |
| Card fly-out and deal (b1) | 200 ms fade + 8 pt slide |
| Loser and winner slam, screen shake | Fade in at final size; keep sound and haptic |
| Score bars growing, `CountUp` | Show final values; keep the podium stagger as fades |
| Round interstitial, curtain wipe | Cross-fade |

**h3. Dynamic Type (M).**

- Change `Theme.rounded` to `.system(size:weight:design:)` scaled through `UIFontMetrics` or `relativeTo:`. Add `@ScaledMetric` for sticker sizes next to text.
- Cap growth with `.dynamicTypeSize(...DynamicTypeSize.accessibility2)` on dense screens such as the home shelves. Card text and reveal names should scale freely.

**h4. VoiceOver (S).**

- After each suspense hold, post `AccessibilityNotification.Announcement`, for example "Riley blended in. The word was Back seat." Today the result appears silently.
- Mark the drumroll card `.accessibilityHidden` so VoiceOver does not read the hold.

**h5. Not by color alone (S).** In `PartyLobby`, the connected dot is green or red only. Add an icon (checkmark or slash) and an accessibility label.

**h6. Flashing (S).**

- The No Peeking full-screen green or red flash is held 650 ms. That is under 3 flashes a second, so keep a minimum of 350 ms between flashes.
- No full-screen flashes anywhere else; the screen shake in a1 is motion, not flashing.
- Under calm, swap the flash for a border color change.

**h7. Haptics only on top of other cues.** Every haptic in (e) has a visual and usually a sound too, which matches the HIG's "make it optional" guidance. The existing Options switches stay.

### (i) Quick wins (each under about an hour)

1. Route `PartyPicker` and Punchline's vote-row `Feedback.tap()` through `PartyFX.tap()` so the haptics switch is respected, and switch them to `.selection`. (`PartyViews.swift`, `Punchline.swift`)
2. Fire `ConfettiBurst` at the winner pop, not on appear, and pad the top so the trophy is not cropped. (`PartyFinal`)
3. Reverse the Punchline result reveal order and move `.partyPop` after `.sticker`. (`PunchScreen.results`)
4. Add `.contentTransition(.numericText())` to the strike label, round label, card timer, head count and No Peeking score.
5. Add light haptics to the No Peeking last-5-second ticks, and make the pass haptic a double light tap. (`GuessView`)
6. Add the `buzzer` sound and last-5-second ticks to the dare card timer. (`CardView.startTimer`)
7. Make reveal feedback outcome-aware in Blend In (caught vs escaped), using `.error` and `skip` until the `fail` sound exists. (`PartySuspense` + `BlendScreen`)
8. Add `symbolEffect` to the remaining SF Symbols on waiting screens (antenna, hourglass) and `.bounce` to the picked-game checkmark.
9. Give "Rule is on" or "Done" and "Skip" visibly different colors and icons. (`GameView.strikeActions`)
10. Raise `CardView` text sizes to 34, 30 and 26 pt with a minimum scale factor.
11. Post a VoiceOver announcement after `PartySuspense` reveals.
12. Add an icon to the lobby's connected and disconnected dot.
13. Set `.presentationCornerRadius(30)` in `SheetScaffold`.
14. Gate the hero carousel auto-advance and `PartyBackdrop` animation on Reduce Motion (first step of h1).
15. Unify the ink color (`Theme.ink` vs SVG `#24104F`) and move the two root `.wav` files into `Content/sounds`.

---

## Suggested order of work

1. **Foundation:** `Motion` tokens and the `FX` haptic and sound entry point, plus quick wins 1 to 7. This takes about 1 day and fixes wrong feedback before adding more.
2. **Peaks:** a1 loser reveal, a2 roulette, a3 winner sync, a4 reveal order, a5 strike stamp, b1 deal and discard. About 3 to 4 days.
3. **Calm motion and Dynamic Type** (h1 to h3), done before more motion lands. About 2 days.
4. **Art:** the Host mascot with 5 expressions, then the c2 stickers. Commission or draw in parallel with step 2.
5. **Social:** a6 live submission chips, d1 reactions, then the g1 to g4 share cards.
6. **Extras:** b3 to b5 curtain, interstitials and overtakes, a8 golden card, TipKit first-round tips, the g7 video frame.

Test each step in the room, not at a desk. Jackbox playtests with 3 to 8 real players. Watch for three things: whether people look up at the reveal at the same moment, whether anyone sits idle, and whether anyone reaches for their own phone to take a picture.
