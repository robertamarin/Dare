# Sketchy: how it should be built and scored

## What we heard
Four friends played it. The drawing was "so so so fun", but the game "doesn't make that much sense", and "how do you even win?" Points were optional hearts, nobody tapped them, and the end crowned a four-way tie at zero. Only the host could move the replay on, so everyone waited on one person.

## The classic rules we follow
The boxed telephone-pictionary game with sketchbooks and dry-erase markers (we never use its name) plays like this:

- **Your book, your word.** Everyone gets a sketchbook and secretly writes a word in it. With an even number of players you draw your own word on page 1. With an odd number you pass first and the next player draws it. Books then go around: look at the page before, draw it or guess it, pass. Each book ends on a guess when it comes back to its owner. A sand timer gives 60 seconds a page. ([rules, rulespal](https://rulespal.com/telestrations/rulebook), [officialgamerules](https://officialgamerules.org/game-rules/telestrations/))
- **The reveal is owner-led.** Once everyone has their own book back, owners take turns flipping through theirs for the table. Reviews agree this flip-through is where the laughs are. ([coopboardgames review](https://coopboardgames.com/cooperative-board-game-reviews/telestrations/), [Wikipedia](https://en.wikipedia.org/wiki/Telestrations))
- **Friendly scoring.** After revealing your own book you give 1 point to your favorite sketch, 1 point to your favorite guess, and 1 point to yourself if the last guess matches your word. ([rulespal](https://rulespal.com/telestrations/rulebook), [boardgamecapital](https://www.boardgamecapital.com/telestrations-rules.htm))
- **Competitive scoring.** A guesser gets 1 point if their guess matches the word before the drawing. The sketcher gets 1 point when their sketch helps a guesser match. The owner gets 1 if the book comes back matching. ([rulespal](https://rulespal.com/telestrations/rulebook), [ultraboardgames](https://ultraboardgames.com/telestrations/game-rules.php))
- Scoring is optional in the box, and most groups skip it ([coopboardgames](https://coopboardgames.com/cooperative-board-game-reviews/telestrations/)). On phones we can score automatically, so nobody has to.

## What the online games add
- **Clocks on every turn.** Online drawing telephone games put a timer on each turn, with players quoting defaults from about 45 seconds to 60 to 90 seconds for drawing, and much shorter speed modes ([HelloRoam](https://www.helloroam.com/blog/how-to-play-gartic-phone-complete-2026-guide-to-all-modes-and-tips), [Gadget Hacks](https://smartphones.gadgethacks.com/news/gartic-phone-halloween-party-game-how-to-set-up-a-round/)). Their reveal replays each chain step by step with every player's name on their page ([HelloRoam](https://www.helloroam.com/blog/gartic-phone-how-to-play-all-game-modes-and-hosting-tips)). One scored mode rewards keeping the meaning: when the next person describes your drawing correctly, you both score ([Gartic blog](https://medium.com/gartic/cracking-the-code-decoding-gartic-phones-score-mode-point-system-f96312aa2373)).
- **Draw-and-guess games** score the guesser and the drawer for every right guess, so a clear drawing pays as well as a sharp eye ([skribbl guides](https://progameguides.com/skribbl/what-is-skribbl-io-how-to-play-it), [Critical Play](https://mechanicsofmagic.com/2024/04/24/critical-play-scribbl-io-2/)).
- **Optional likes don't work as scoring.** One well-known drawing party game keeps its "likes" separate from the score for exactly this reason ([Jackbox](https://jackboxgames.com/drawful)). Our hearts were optional, so nobody tapped them and nobody scored.

## Our design
**Turns.** Everyone is dealt a secret word on page one of their book. They can keep it or write their own. With an even number of players the owner draws their own word first, so every book visits everyone and still ends on a guess. Books go draw, guess, draw, guess. Each page is on a clock: 30 seconds for the word, 70 to draw, 30 to guess. Five seconds out the clock turns red and says "Pencils down". At zero, whatever is on the screen is sent. A blank page or no-show is passed along as "(skipped)", never a blank. The host can still say "Don't wait", which gives everyone 5 seconds. On one phone passed around, nothing is timed.

**Every screen says what you are doing.** "FROM JAZ: DRAW THIS". "Jaz drew it. Get it right and you both score 2. Then Sam draws your guess." Or "Yours is the last page." Page N of M is at the top.

**The reveal is the show.** Books come home one at a time, in seat order. The owner turns the pages ("Next page", "The last page"). The host can always turn them too, so an absent owner never stalls it. Everyone sees the same page on their own phone, and on the TV. A guess that matched its drawing lands with a ding and a green "Nailed it! +2 Mango, +2 Jaz" badge, and the Host reacts to every guess. The last page comes after a drumroll, as a side-by-side payoff: "STARTED AS" next to "CAME BACK AS". If it made it all the way around, everyone in the book gets "+1".

**Scoring, all automatic or required:**
- **Nailed it:** +2 to the guesser and +2 to the drawer whenever a guess matches the words the drawing was of. Matching is forgiving: case, accents, punctuation, little words (a, the, it's), plurals and word order don't matter. One typo is allowed in a long word. Sharing at least half the meaningful words counts, measured against the longer side, so listing ten ideas doesn't work. "horse" is not "house".
- **Owner's picks:** after the payoff, the owner must pick the best drawing (+1) and then the best guess (+1) in their own book. It's one tap each, never their own page, with 20 seconds on the clock. The host can skip. These are the votes, so no hearts.
- **Made it around:** +1 to everyone who took a real turn in a book whose last guess still matches its first word.
- After each book: its picks ("+1 Best drawing (Sara's pick)"), the points from that book per player with the reasons, and the running scoreboard. Then the next book's owner taps "Open my book".
- **The end:** "Everyone's picks" (every owner's best drawing and best guess), a plain "How the points worked" note, then the podium. With required picks, a normal game always has at least 2 points per book, so it can't end on a tie at zero.

**Cut:** the hearts, and the per-chain everyone-votes idea. The owner's picks replaced them, as the owner asked.
