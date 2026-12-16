"""Writes Dare/Content/en/party/host.json: the party host's one-liners, by moment.

The host reacts to what just happened in a group game. Dry, quick, on the players' side.
Tease choices and luck, never bodies, looks or identity. Every phone shows the same line.
Placeholders: {name} and the others listed per moment.
"""
import json
import os
import sys

LINES = {
    # Spot the Fib. {name} wrote the three. {finder} is one person who found the fib.
    "fib.nobody": [
        "Nobody found it. {name}, we're going to need to check everything you've ever told us.",
        "Not one person. {name} lies like it's a paid position.",
        "The whole room got played. {name}, that was a little scary.",
        "{name} fooled everyone, which raises questions about every story they've ever told.",
        "Clean getaway for {name}. Somebody should check their alibi for last weekend.",
        "Zero. {name} could sell sand at the beach.",
        "{name} just showed us their poker face, and now none of us can trust it.",
        "Everyone fell for it. {name}, your parents must be exhausted.",
    ],
    "fib.everyone": [
        "Everyone saw through that. {name}, never play poker.",
        "The whole room found it. {name}, your face told on you.",
        "Unanimous. {name} lies like a toddler with chocolate on their face.",
        "That fib fooled nobody. {name}, we say this with love: you are a terrible liar.",
        "Instantly busted. {name}, the truth was not even hiding.",
        "Every single vote. {name}, that was the least believable thing said tonight.",
        "{name} fooled no one. Honestly, that's kind of sweet.",
        "Caught by the whole room. {name}, go practice in a mirror.",
    ],
    "fib.some": [
        "Half the room bought it. The other half is now suspicious of the first half.",
        "{finder} saw right through it. Keep an eye on {finder}.",
        "A split room. Some of you trust {name} way too much.",
        "{name} got some of you. You know who you are.",
        "Not bad, {name}. Not good either. Medium liar.",
        "{finder} wasn't fooled. {finder} has trust issues, and tonight they paid off.",
        "Some of you fell for that. We'll talk later.",
        "A respectable fib, {name}. A few of you need to wake up.",
    ],
    # Who Said That. {name} wrote the answer.
    "whosaid.fooledAll": [
        "Nobody guessed {name}. Who even are you, {name}?",
        "{name} fooled the entire room. Identity theft is not a joke, {name}.",
        "Not one person said {name}. Turns out you don't know {name} at all.",
        "{name}, a complete mystery. Your friends have been living a lie.",
        "Zero right guesses. {name} has been hiding a whole second personality.",
        "The room had no idea that was {name}. That's either impressive or concerning.",
        "Everyone missed. {name} just got away with something.",
        "{name} wrote that? The room is going to need a minute.",
    ],
    "whosaid.obvious": [
        "Everyone knew it was {name}. Everyone.",
        "That was so {name} it practically had their name on it.",
        "Unanimous. {name}, you are extremely predictable and we love that for you.",
        "The room took one look and said {name}. Brand consistency.",
        "{name} might as well have signed it.",
        "Nobody was fooled. {name}, you're an open book, and it's a short one.",
        "Easiest guess of the night. That answer is pure {name}.",
        "Instantly {name}. Some people just have a voice.",
    ],
    "whosaid.some": [
        "Some of you know {name}. Some of you clearly don't.",
        "A split decision. {name} is harder to read than we thought.",
        "{name} fooled a few of you. Friendships have been tested.",
        "Half the room saw {name} coming. The other half is in shock.",
        "Mixed results. {name} keeps us guessing.",
        "A few of you got it. The rest should spend more time with {name}.",
        "{name} split the room right down the middle.",
        "Some of you were way off. {name} is taking notes.",
    ],
    # Punchline. {name} wrote the top answer, {other} tied with them, {flop} got no votes.
    "punch.silence": [
        "Not a single vote. Tough room. Tough, tough room.",
        "No votes at all. Comedy is dead and you all killed it.",
        "Nobody voted. The jokes were that bad, or you're all asleep.",
        "Zero votes. Let's never speak of this round again.",
        "Silence. A rare and beautiful thing in comedy.",
        "The room has chosen nothing. Brutal, but fair.",
    ],
    "punch.sweep": [
        "Every single vote. {name}, take a bow.",
        "Clean sweep for {name}. The rest of you, back to the writers' room.",
        "{name} took every vote. Somebody get them a microphone.",
        "Unanimous. {name} is carrying this whole party.",
        "That's a sweep. {name}, please stop, you're embarrassing everyone else.",
        "{name} won the whole room. Everyone else, a moment of silence for your answers.",
        "Every vote went to {name}. Your comedy special is in production.",
        "{name} swept it. The rest of you just got outwritten.",
    ],
    "punch.tie": [
        "{name} and {other}, tied. Settle it outside. Kidding. Mostly.",
        "A tie between {name} and {other}. The room can't decide who's funnier and neither can we.",
        "Dead even. {name} and {other} are now rivals.",
        "{name} and {other} split the room. Comedy duo or bitter enemies? Time will tell.",
        "Tied at the top. {name} and {other}, this isn't over.",
        "{name} and {other} share the crown. It's a small crown. Take turns.",
    ],
    "punch.flop": [
        "{name} wins the round. {flop}, zero votes, but we admire the confidence.",
        "Big round for {name}. {flop}, that answer is in witness protection now.",
        "{name} takes it. {flop}, you got nothing, and you know what you did.",
        "{name} on top. {flop}, the silence was deafening.",
        "{name} wins. Thoughts and prayers for whatever {flop} wrote.",
        "{name} gets the laughs. {flop} gets a participation trophy, metaphorically.",
        "{name} takes the round. {flop}, maybe next time try being funny.",
        "Round to {name}. {flop}, bold choice. Wrong, but bold.",
    ],
    "punch.win": [
        "{name} takes the round. Everyone got at least one vote, so nobody cry.",
        "Round to {name}. Strong field. Mostly.",
        "{name} wins it. Nice work, you menace.",
        "That's {name}'s round. The rest of you were close. Ish.",
        "{name} gets the most laughs. Write that on your résumé.",
        "{name} wins this one. Everyone else, sharpen your pencils.",
    ],
    # Vibe Check. {name} is the outlier or the closest. {n} is the room's average.
    "vibe.outlier": [
        "{name} is out there on their own. Nobody here thinks like {name}, and that's probably fine.",
        "{name}, the rest of the room would like a word.",
        "Everyone huddled together, and then there's {name}.",
        "{name} marches to their own drum. Loudly. Off beat.",
        "Somebody check on {name}. They're nowhere near the rest of you.",
        "The room agrees on something, except {name}. Classic {name}.",
        "{name} said what nobody else would. Respect, and also concern.",
        "Lone wolf alert: {name}.",
    ],
    "vibe.closest": [
        "{name} read the room like a book. A slightly unsettling book.",
        "{name} knows exactly who you all are. Be careful around {name}.",
        "Nailed it, {name}. Are you reading minds or just paying attention?",
        "{name} called it. You're all more predictable than you think.",
        "{name} gets the room. The room should be a little nervous.",
        "Spot on, {name}. Therapist energy.",
    ],
    "vibe.room": [
        "The room lands on {n}. Make of that what you will.",
        "{n}. That's who you are as a group. Live with it.",
        "The verdict is {n}. Somebody here is lying about their number.",
        "{n} on average. A very normal number from a not very normal group.",
    ],
    # Buzz In. {name} was fastest or the only one right.
    "buzz.nobody": [
        "Not one of you. Incredible, really.",
        "Nobody got it. Your teachers are crying somewhere.",
        "Zero for everyone. A team effort in being wrong.",
        "No one. Let's pretend that question never happened.",
        "The whole room missed. At least you're wrong together.",
        "Nobody knew that. It's fine. It's a weird fact. Moving on.",
        "Everyone wrong. That's honestly harder than getting it right.",
        "Not a single correct answer. Bold strategy.",
    ],
    "buzz.everyone": [
        "Everyone got it. Too easy. We'll make the next one meaner.",
        "The whole room knew that. Show-offs.",
        "Full marks across the board. Who invited all the geniuses?",
        "Everybody's right. Enjoy it, it won't last.",
        "All correct. That question was a gift and you all unwrapped it.",
        "Everyone nailed it. Speed is everything now.",
    ],
    "buzz.only": [
        "Only {name} knew that. Everyone else, look at {name} with respect.",
        "{name} and nobody else. Big brain alert.",
        "Just {name}. The rest of you should be ashamed, a little.",
        "{name} alone. Where did you even learn that?",
        "{name} was the only one. Carrying the group's GPA.",
        "One person knew it: {name}. Suspicious. Did you write the questions?",
    ],
    "buzz.fastest": [
        "{name} got there first. Fast fingers, faster brain.",
        "{name} with the quickest answer. Reflexes of a cat.",
        "Speed goes to {name}. The rest of you were still reading.",
        "{name} buzzed first. Someone check their phone for notes.",
        "{name}, fastest in the room. Calm down, it's a party.",
        "First in: {name}. Everyone else, that was slow.",
        "{name} answered before the question finished loading. Respect.",
        "{name} was fastest. Speed is a personality trait now.",
    ],
    # Imposter. {name} is the Imposter, {word} the secret word.
    "blend.escaped": [
        "{name} walked right past you. Nobody knew. Nobody.",
        "The Imposter was {name} the whole time. Some of you even defended them.",
        "{name} got away with it. Trust no one, especially {name}.",
        "{name} had no idea what the word was and still fooled you all.",
        "Imposter escaped. {name}, that was cold.",
        "{name} blended in perfectly. Watch {name} closely from now on.",
        "You voted out the wrong person. {name} is smiling right now.",
        "{name} didn't even know the word. You all got played by guesswork.",
    ],
    "blend.caught": [
        "Got you, {name}. You were sweating and we all saw it.",
        "{name} is caught. That clue was way too vague, buddy.",
        "Imposter found: {name}. Not your finest acting.",
        "The room smelled it on {name}. Busted.",
        "{name}, caught. Maybe stick to your day job.",
        "Caught! {name} was bluffing and the room noticed.",
        "Justice for the word {word}. {name} is done.",
        "{name} has been exposed. Hold your head high. Or don't.",
    ],
    "blend.stole": [
        "Caught, but {name} guessed {word} anyway. A heist.",
        "{name} got caught and stole the win right back. Unbelievable.",
        "You caught {name}, and {name} still won. Your clues gave it away.",
        "{name} figured out {word} from your clues. Too obvious, everyone.",
        "A steal! {name} pieced it together. Blame whoever said the giveaway clue.",
        "{name} lost the vote and won the round. That's a comeback.",
    ],
    # After Dark. {name} is who went home, or the winning side.
    "night.morning.out": [
        "{name} went home. Nobody saw it coming. Well, one person did.",
        "Rest in peace to {name}'s night out.",
        "{name} is gone. Somebody in this room did that.",
        "Goodbye, {name}. The Devils have spoken.",
        "{name} didn't make it to sunrise. Look around. One of you is smiling.",
        "{name} has left the party. Not by choice.",
        "Bad night for {name}. Worse night for whoever gets blamed next.",
        "{name} is out. Act shocked, everyone. Especially the Devils.",
    ],
    "night.morning.saved": [
        "The Angel saved someone tonight. Somebody owes somebody a thank you.",
        "The Devils struck and missed. The Angel is on fire tonight.",
        "A save! Someone here is a guardian angel. Or got very lucky.",
        "Nobody went home, thanks to a well-timed Angel.",
    ],
    "night.morning.quiet": [
        "A quiet night. Too quiet.",
        "Nothing happened. That's the scariest thing that could happen.",
        "Everyone's still here. The Devils are planning something.",
        "Nobody went home. Suspicious, honestly.",
    ],
    "night.verdict.none": [
        "No decision. The Devils are thrilled.",
        "A split vote. Democracy is hard.",
        "Nobody goes home. The Devils thank you for your indecision.",
        "The room couldn't agree. The Devils are taking notes.",
    ],
    "night.verdict.devil": [
        "Got one! {name} was a Devil. Good work, detectives.",
        "{name}, Devil, exposed. Justice.",
        "Right call. {name} was guilty all along.",
        "The room found a Devil: {name}. Somebody give the room a medal.",
        "{name} was a Devil. Who defended {name} earlier? Hmm.",
        "Caught {name}. One Devil down.",
    ],
    "night.verdict.wrong": [
        "Oops. {name} was innocent. The Devils are cackling.",
        "You sent {name} home for nothing. The Devils say thanks.",
        "{name} was not a Devil. Somebody here owes {name} an apology.",
        "Wrong person. {name} is gone and the real Devils are still here.",
        "{name} was innocent. Remember who pushed for that vote.",
        "That was a mistake. {name} did nothing wrong.",
    ],
    "night.over.devils": [
        "The Devils win. {name}, you were very convincing. Too convincing.",
        "{name} took over the party. Everyone else, look how easily you were fooled.",
        "Devils win! {name} will be insufferable about this.",
        "{name} played all of you. Remember this next time {name} says trust me.",
    ],
    "night.over.guests": [
        "The guests win! {name}, you weren't as sneaky as you thought.",
        "Every Devil caught. {name}, better luck next life.",
        "The party is saved. {name} is going straight to the naughty list.",
        "Guests win. {name} put up a fight, though.",
    ],
    "night.over.crasher": [
        "{name} wanted to get voted out, and you all fell for it.",
        "The Party Crasher wins. {name} played you like a fiddle.",
        "{name} got exactly what they wanted. Chaos wins.",
        "You voted {name} out. That was {name}'s plan the whole time.",
    ],
    # Final scores. {name} won, {second} came second. final.last: {name} came last.
    "final.tie": [
        "A tie. {name} share the win, and neither of them will ever let it go.",
        "Dead heat. {name}, you're co-champions. Rematch required.",
        "{name}, tied at the top. Settle it with a rematch.",
        "It's a tie. {name}, please shake hands like adults.",
    ],
    "final.blowout": [
        "{name} won by a mile. Everyone else, it wasn't even close.",
        "That wasn't a game, that was a {name} performance.",
        "{name} ran away with it. {second}, you had a nice view of the back of their head.",
        "A blowout. {name}, save some wins for the rest of us.",
        "{name} dominated. We're going to need a handicap next round.",
        "{name} won so hard it felt personal.",
    ],
    "final.close": [
        "{name} by a whisker. {second}, so close you can taste it.",
        "A photo finish. {name} edges out {second}. Rematch?",
        "{name} wins. {second} is going to think about this all week.",
        "Close one. {name} on top, {second} right behind.",
        "{name} takes it. {second}, one more round and that was yours.",
        "{name} barely held on. {second}, demand a rematch.",
    ],
    "final.last": [
        "{name} came last, but nobody had more fun. Probably.",
        "{name} in last. Still mathematically a legend. Spiritually, we'll see.",
        "Last place: {name}. Someone has to hold the group up from the bottom.",
        "{name}, last. You'll get them next time. Maybe.",
        "{name} finished last, which is a kind of first if you think about it.",
        "Shoutout to {name}, the backbone of this leaderboard.",
        "{name} came last. Not a loser, just a different kind of winner.",
    ],
}

DASHES = ["—", "–", "--"]


def main(out):
    problems = []
    seen = set()
    for moment, lines in LINES.items():
        if len(lines) < 4:
            problems.append(f"{moment}: only {len(lines)} lines")
        for line in lines:
            if any(d in line for d in DASHES):
                problems.append(f"dash in {moment}: {line}")
            if line in seen:
                problems.append(f"duplicate: {line}")
            seen.add(line)
            if len(line) > 120:
                problems.append(f"too long ({len(line)}): {line}")
    if problems:
        print("\n".join(problems))
        sys.exit(1)
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        json.dump(LINES, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"wrote {sum(len(v) for v in LINES.values())} host lines in {len(LINES)} moments to {out}")


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    main(os.path.join(here, "..", "Dare", "Content", "en", "party", "host.json"))
