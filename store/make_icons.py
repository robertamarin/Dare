"""Builds the Dare Daddy sticker icon set as SVG files plus an HTML preview sheet.

Usage: python store/make_icons.py <preview folder> [<path to Assets.xcassets>]

With the second argument the icons are also written into the asset catalog as
Icon-<name> (full sticker) and IconSmall-<name> (thinner border, no shadow,
for the label on a card).

Every icon is drawn on a 120 x 120 grid and gets the same treatment:
a hard offset shadow, a thick white die-cut border, then flat fills with a
deep purple ink outline. Only plain shapes and strokes are used so the files
load in an Xcode asset catalog.
"""
import os
import sys

INK = "#24104F"
WHITE = "#FFFFFF"
RED = "#FF4B4B"
ORANGE = "#FF8A3D"
YELLOW = "#FFD23F"
PINK = "#FF6FB5"
PURPLE = "#7A3CFF"
GREEN = "#35C46B"
BLUE = "#3DB8FF"
CREAM = "#FFF6E6"

BORDER = 7      # white die-cut border beyond the ink line
INK_W = 4.5     # ink outline width


def fill(geom, color):
    """A filled shape with an ink outline."""
    return ("fill", geom, color, INK_W)


def line(geom, width=INK_W, color=INK):
    """A stroke with no fill (strings, question marks, teeth)."""
    return ("line", geom, color, width)


def detail(geom, color, opacity=1.0):
    """A flat detail with no outline (highlights, glints). Not part of the border."""
    return ("detail", geom, color, opacity)


ICONS = {
    # Adults Only
    "party": (-4, [
        fill('<path d="M62 8 C66 30 94 42 94 72 C94 95 79 110 60 110 C41 110 26 95 26 72 C26 57 34 48 41 39 C43 50 48 55 53 55 C50 40 53 22 62 8 Z"/>', RED),
        fill('<path d="M60 58 C66 68 76 74 76 88 C76 99 69 106 60 106 C51 106 44 99 44 88 C44 77 54 70 60 58 Z"/>', YELLOW),
    ]),
    # Even Adultier
    "spicy": (-8, [
        fill('<path d="M32 44 C28 62 40 88 66 99 C84 106 101 100 107 86 C95 92 82 86 74 72 C66 58 62 44 52 36 C44 30 34 34 32 44 Z"/>', RED),
        fill('<path d="M27 46 C26 34 36 26 49 28 L52 14 C53 9 61 10 61 16 L58 32 C60 36 58 41 54 43 C46 39 36 41 27 46 Z"/>', GREEN),
        detail('<path d="M44 54 C48 68 58 80 72 88" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.55),
    ]),
    # Girls Night
    "girls": (-6, [
        fill('<path d="M10 58 C26 38 46 30 60 42 C74 30 94 38 110 58 C96 84 78 94 60 94 C42 94 24 84 10 58 Z"/>', PINK),
        fill('<path d="M22 58 C42 53 52 58 60 58 C68 58 78 53 98 58 C82 68 38 68 22 58 Z"/>', INK),
        detail('<path d="M44 80 C54 85 66 85 76 80" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.7),
    ]),
    # Guys Night
    "guys": (6, [
        fill('<path d="M70 6 L26 66 L52 66 L42 114 L96 48 L68 48 Z"/>', YELLOW),
    ]),
    # Never Have I Ever
    "never": (-6, [
        fill('<path d="M36 94 L12 68 C5 60 16 50 24 57 L46 78 Z"/>', YELLOW),
        fill('<rect x="30" y="24" width="15" height="52" rx="7.5"/>', YELLOW),
        fill('<rect x="46" y="12" width="15" height="60" rx="7.5"/>', YELLOW),
        fill('<rect x="62" y="14" width="15" height="58" rx="7.5"/>', YELLOW),
        fill('<rect x="78" y="26" width="14" height="50" rx="7"/>', YELLOW),
        fill('<rect x="30" y="56" width="62" height="54" rx="22"/>', YELLOW),
        detail('<rect x="33" y="50" width="56" height="20" rx="8"/>', YELLOW),
    ]),
    # Truths Only
    "truths": (-5, [
        fill('<ellipse cx="38" cy="60" rx="24" ry="34"/>', WHITE),
        fill('<ellipse cx="84" cy="60" rx="24" ry="34"/>', WHITE),
        detail('<circle cx="47" cy="68" r="13"/>', INK),
        detail('<circle cx="93" cy="68" r="13"/>', INK),
        detail('<circle cx="51" cy="63" r="4.5"/>', WHITE),
        detail('<circle cx="97" cy="63" r="4.5"/>', WHITE),
    ]),
    # Family Friendly
    "family": (8, [
        line('<path d="M60 86 C50 94 70 100 60 114"/>', 4.5),
        fill('<path d="M52 88 L60 76 L68 88 Z"/>', PINK),
        fill('<ellipse cx="60" cy="44" rx="34" ry="40"/>', PINK),
        detail('<path d="M40 34 C42 24 48 17 56 14" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>', None, 0.7),
    ]),
    # Curious Questions
    "questions": (-5, [
        fill('<path d="M28 14 L92 14 C102 14 110 22 110 32 L110 70 C110 80 102 88 92 88 L60 88 L36 110 L40 88 L28 88 C18 88 10 80 10 70 L10 32 C10 22 18 14 28 14 Z"/>', WHITE),
        line('<path d="M46 40 C46 28 74 26 74 42 C74 52 60 52 60 62"/>', 9, PURPLE),
        detail('<circle cx="60" cy="75" r="5.5"/>', PURPLE),
    ]),
    # Stranger Missions
    "public": (-6, [
        fill('<path d="M30 52 C28 22 44 14 60 22 C76 14 92 22 90 52 Z"/>', PURPLE),
        fill('<path d="M30 40 L90 40 L90 52 L30 52 Z"/>', YELLOW),
        fill('<ellipse cx="60" cy="54" rx="52" ry="11"/>', PURPLE),
        fill('<path d="M20 74 L56 74 C56 92 48 100 38 100 C28 100 20 92 20 74 Z"/>', INK),
        fill('<path d="M64 74 L100 74 C100 92 92 100 82 100 C72 100 64 92 64 74 Z"/>', INK),
        line('<path d="M54 77 L66 77"/>', 5),
        detail('<path d="M27 80 L40 80" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>', None, 0.6),
        detail('<path d="M71 80 L84 80" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>', None, 0.6),
    ]),
    # Game over
    "skull": (-5, [
        fill('<path d="M60 8 C87 8 106 28 106 54 C106 70 98 81 86 87 L86 100 C86 107 81 112 74 112 L46 112 C39 112 34 107 34 100 L34 87 C22 81 14 70 14 54 C14 28 33 8 60 8 Z"/>', CREAM),
        detail('<ellipse cx="41" cy="56" rx="12" ry="14"/>', INK),
        detail('<ellipse cx="79" cy="56" rx="12" ry="14"/>', INK),
        detail('<path d="M60 68 L53 81 L67 81 Z"/>', INK),
        line('<path d="M50 96 L50 112"/>', 4),
        line('<path d="M60 96 L60 112"/>', 4),
        line('<path d="M70 96 L70 112"/>', 4),
    ]),
    # Fearless award
    "fearless": (-6, [
        fill('<path d="M18 90 L10 36 L38 58 L60 18 L82 58 L110 36 L102 90 Z"/>', YELLOW),
        fill('<rect x="16" y="86" width="88" height="18" rx="6"/>', ORANGE),
        detail('<circle cx="60" cy="68" r="7"/>', RED),
        detail('<circle cx="34" cy="74" r="5"/>', PURPLE),
        detail('<circle cx="86" cy="74" r="5"/>', PURPLE),
    ]),
    # Chicken award
    "chicken": (5, [
        fill('<circle cx="38" cy="30" r="11"/>', RED),
        fill('<circle cx="55" cy="22" r="13"/>', RED),
        fill('<circle cx="72" cy="30" r="11"/>', RED),
        fill('<path d="M84 54 L112 66 L84 78 Z"/>', ORANGE),
        fill('<circle cx="54" cy="68" r="38"/>', WHITE),
        fill('<ellipse cx="82" cy="96" rx="8" ry="12"/>', RED),
        detail('<circle cx="66" cy="58" r="7"/>', INK),
        detail('<circle cx="68.5" cy="55.5" r="2.5"/>', WHITE),
    ]),
    # Untouchable award
    "untouchable": (5, [
        fill('<path d="M60 8 L102 22 L102 58 C102 85 83 104 60 112 C37 104 18 85 18 58 L18 22 Z"/>', PURPLE),
        fill('<path d="M60 30 L68 50 L90 52 L73 66 L79 88 L60 76 L41 88 L47 66 L30 52 L52 50 Z"/>', YELLOW),
    ]),
    # Most Likely To: a foam finger
    "likely": (-10, [
        fill('<rect x="36" y="84" width="48" height="26" rx="7"/>', WHITE),
        fill('<ellipse cx="27" cy="68" rx="13" ry="11"/>', RED),
        fill('<rect x="48" y="6" width="21" height="66" rx="10.5"/>', RED),
        fill('<rect x="26" y="48" width="68" height="44" rx="17"/>', RED),
        line('<path d="M70 58 L70 76"/>', 3.5),
        line('<path d="M82 60 L82 76"/>', 3.5),
        detail('<path d="M55 16 L55 40" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>', None, 0.55),
    ]),
    # Roast Battle: a microphone
    "roast": (0, [
        fill('<path d="M50 56 L66 72 L34 110 C30 114 22 114 18 110 C14 106 14 98 18 94 Z"/>', PURPLE),
        fill('<circle cx="74" cy="40" r="30"/>', CREAM),
        line('<path d="M47 52 L98 22"/>', 3.5),
        line('<path d="M58 66 L92 16" />', 3.5),
        line('<path d="M52 24 L96 58"/>', 3.5),
        detail('<path d="M56 30 C60 22 66 17 74 15" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.9),
    ]),
    # Phone Roulette
    "phone": (8, [
        fill('<rect x="28" y="10" width="62" height="102" rx="14"/>', PURPLE),
        detail('<rect x="36" y="22" width="46" height="70" rx="6"/>', INK),
        detail('<rect x="41" y="30" width="28" height="13" rx="6.5"/>', WHITE),
        detail('<rect x="49" y="49" width="28" height="13" rx="6.5"/>', YELLOW),
        detail('<rect x="41" y="68" width="20" height="13" rx="6.5"/>', WHITE),
        detail('<circle cx="59" cy="102" r="4.5"/>', WHITE),
        fill('<circle cx="90" cy="16" r="15"/>', RED),
        detail('<rect x="87.5" y="7" width="5" height="11" rx="2.5"/>', WHITE),
        detail('<circle cx="90" cy="23" r="2.8"/>', WHITE),
    ]),
    # Chaos Mode: a bomb
    "chaos": (-6, [
        line('<path d="M76 38 C84 22 94 28 100 16"/>', 5.5),
        fill('<path d="M66 28 L88 40 L78 58 L56 46 Z"/>', "#8E86A8"),
        fill('<circle cx="52" cy="74" r="38"/>', "#4A3A82"),
        fill('<path d="M101 2 L105 11 L114 14 L105 17 L101 26 L97 17 L88 14 L97 11 Z"/>', YELLOW),
        detail('<path d="M28 64 C30 52 38 44 48 42" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.5),
    ]),
    # House Deck: a pencil
    "house": (0, [
        fill('<rect x="48" y="24" width="24" height="60" transform="rotate(40 60 60)"/>', YELLOW),
        fill('<rect x="48" y="8" width="24" height="18" rx="6" transform="rotate(40 60 60)"/>', PINK),
        fill('<path d="M48 84 L72 84 L60 110 Z" transform="rotate(40 60 60)"/>', CREAM),
        detail('<path d="M55 99 L65 99 L60 110 Z" transform="rotate(40 60 60)"/>', INK),
        detail('<rect x="55" y="30" width="5" height="48" rx="2.5" transform="rotate(40 60 60)"/>', WHITE, 0.55),
    ]),
    # No Peeking, Anything Goes: a light bulb
    "peek-mix": (-6, [
        fill('<rect x="42" y="84" width="36" height="24" rx="7"/>', "#8E86A8"),
        fill('<path d="M60 8 C83 8 100 25 100 47 C100 62 91 71 82 80 L82 90 L38 90 L38 80 C29 71 20 62 20 47 C20 25 37 8 60 8 Z"/>', YELLOW),
        line('<path d="M49 66 L55 52 L65 66 L71 52"/>', 3.5),
        detail('<path d="M36 40 C38 29 45 22 55 19" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>', None, 0.8),
    ]),
    # No Peeking, No Talking: a zipped mouth
    "peek-act": (6, [
        fill('<circle cx="60" cy="60" r="48"/>', YELLOW),
        detail('<ellipse cx="43" cy="48" rx="7" ry="9"/>', INK),
        detail('<ellipse cx="77" cy="48" rx="7" ry="9"/>', INK),
        line('<path d="M32 80 L80 80"/>', 5),
        line('<path d="M40 73 L40 87 M50 73 L50 87 M60 73 L60 87 M70 73 L70 87"/>', 3.5),
        fill('<rect x="78" y="72" width="13" height="22" rx="5"/>', "#8E86A8"),
    ]),
    # No Peeking, Zoo Break: a paw print
    "peek-zoo": (-8, [
        fill('<ellipse cx="24" cy="52" rx="11" ry="14"/>', ORANGE),
        fill('<ellipse cx="46" cy="28" rx="11" ry="15"/>', ORANGE),
        fill('<ellipse cx="74" cy="28" rx="11" ry="15"/>', ORANGE),
        fill('<ellipse cx="96" cy="52" rx="11" ry="14"/>', ORANGE),
        fill('<path d="M60 54 C80 54 96 72 94 90 C92 106 76 106 60 101 C44 106 28 106 26 90 C24 72 40 54 60 54 Z"/>', ORANGE),
    ]),
    # No Peeking, Snack Attack: a slice of pizza
    "peek-food": (-10, [
        fill('<path d="M22 38 C44 24 76 24 98 38 L60 114 Z"/>', YELLOW),
        fill('<path d="M12 30 C40 6 80 6 108 30 L99 44 C76 28 44 28 21 44 Z"/>', "#E8A04A"),
        detail('<circle cx="49" cy="50" r="8"/>', RED),
        detail('<circle cx="72" cy="54" r="8"/>', RED),
        detail('<circle cx="59" cy="76" r="7"/>', RED),
    ]),
    # No Peeking, Movie Night: a clapperboard
    "peek-movies": (-5, [
        fill('<rect x="16" y="48" width="88" height="58" rx="9"/>', "#4A3A82"),
        fill('<rect x="16" y="24" width="90" height="20" rx="5" transform="rotate(-12 16 44)"/>', WHITE),
        detail('<path d="M30 24 L44 24 L36 44 L22 44 Z" transform="rotate(-12 16 44)"/>', INK),
        detail('<path d="M56 24 L70 24 L62 44 L48 44 Z" transform="rotate(-12 16 44)"/>', INK),
        detail('<path d="M82 24 L96 24 L88 44 L74 44 Z" transform="rotate(-12 16 44)"/>', INK),
        detail('<rect x="28" y="64" width="42" height="7" rx="3.5"/>', WHITE, 0.7),
        detail('<rect x="28" y="82" width="62" height="7" rx="3.5"/>', WHITE, 0.7),
    ]),
    # No Peeking, Day Jobs: a briefcase
    "peek-jobs": (5, [
        line('<path d="M44 38 L44 26 C44 21 47 18 52 18 L68 18 C73 18 76 21 76 26 L76 38"/>', 7),
        fill('<rect x="12" y="36" width="96" height="68" rx="13"/>', ORANGE),
        line('<path d="M12 66 L50 66"/>', 4),
        line('<path d="M70 66 L108 66"/>', 4),
        fill('<rect x="50" y="56" width="20" height="20" rx="6"/>', YELLOW),
    ]),
    # No Peeking, Around the World: a globe
    "peek-world": (-8, [
        fill('<circle cx="60" cy="60" r="49"/>', BLUE),
        detail('<path d="M32 30 C42 20 58 22 63 33 C66 43 53 46 49 56 C45 65 34 61 27 52 C22 44 25 36 32 30 Z"/>', GREEN),
        detail('<path d="M70 58 C81 53 96 58 98 70 C98 83 88 94 77 92 C68 90 63 79 65 68 Z"/>', GREEN),
        detail('<path d="M40 86 C46 82 54 84 56 92 C54 98 46 100 40 96 Z"/>', GREEN),
        detail('<path d="M78 22 C88 28 95 36 98 46" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.6),
    ]),
    # No Peeking, Hum It: two beamed notes
    "peek-hum": (-6, [
        line('<path d="M44 30 L44 88"/>', 6),
        line('<path d="M98 18 L98 76"/>', 6),
        fill('<path d="M41 20 L101 8 L101 28 L41 40 Z"/>', YELLOW),
        fill('<ellipse cx="30" cy="90" rx="17" ry="13"/>', YELLOW),
        fill('<ellipse cx="84" cy="78" rx="17" ry="13"/>', YELLOW),
    ]),
    # No Peeking, Bad Decisions: a broken heart
    "peek-adult": (-6, [
        fill('<path d="M60 106 C20 78 6 54 14 34 C22 14 48 12 60 32 C72 12 98 14 106 34 C114 54 100 78 60 106 Z"/>', RED),
        line('<path d="M60 32 L49 52 L67 64 L54 84"/>', 4.5),
        detail('<path d="M24 44 C24 34 30 27 38 25" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.6),
    ]),
    # Blend In: a masquerade mask
    "game-blend": (-8, [
        line('<path d="M96 78 L110 112"/>', 7),
        fill('<path d="M8 44 C8 32 20 26 33 28 C44 30 51 37 60 37 C69 37 76 30 87 28 C100 26 112 32 112 44 C112 70 98 86 81 86 C70 86 64 78 60 71 C56 78 50 86 39 86 C22 86 8 70 8 44 Z"/>', "#14B8A6"),
        detail('<ellipse cx="36" cy="54" rx="12" ry="8"/>', INK),
        detail('<ellipse cx="84" cy="54" rx="12" ry="8"/>', INK),
        detail('<path d="M20 40 C26 34 34 33 40 35" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.6),
        fill('<path d="M60 14 L64 24 L74 25 L66 31 L69 41 L60 35 L51 41 L54 31 L46 25 L56 24 Z"/>', YELLOW),
    ]),
    # After Dark: a horned moon
    "game-night": (-6, [
        fill('<path d="M30 44 L16 14 L48 28 Z"/>', RED),
        fill('<path d="M54 24 L64 0 L74 18 Z"/>', RED),
        fill('<path d="M72 14 C44 14 22 36 22 64 C22 92 44 112 72 112 C88 112 101 105 108 93 C98 98 86 99 76 95 C58 88 48 70 51 52 C54 36 62 23 72 14 Z"/>', YELLOW),
        detail('<circle cx="44" cy="70" r="5"/>', ORANGE, 0.55),
        detail('<circle cx="58" cy="92" r="4"/>', ORANGE, 0.55),
        fill('<path d="M96 52 L99 60 L107 61 L101 66 L103 74 L96 70 L89 74 L91 66 L85 61 L93 60 Z"/>', WHITE),
    ]),
    # Link Up: two chain links
    "game-links": (-10, [
        line('<rect x="8" y="42" width="60" height="36" rx="18"/>', 15),
        line('<rect x="8" y="42" width="60" height="36" rx="18"/>', 8, ORANGE),
        line('<rect x="52" y="42" width="60" height="36" rx="18"/>', 15),
        line('<rect x="52" y="42" width="60" height="36" rx="18"/>', 8, "#6366F1"),
        line('<path d="M52 52 L52 60"/>', 15),
        line('<path d="M52 52 L52 60"/>', 8, ORANGE),
    ]),
    # Punchline: a microphone
    "game-punch": (8, [
        line('<path d="M60 84 L60 106"/>', 7),
        line('<path d="M40 110 L80 110"/>', 7),
        line('<path d="M34 54 C34 74 46 84 60 84 C74 84 86 74 86 54"/>', 6),
        fill('<rect x="40" y="8" width="40" height="64" rx="20"/>', PINK),
        detail('<path d="M48 24 L72 24 M48 36 L72 36 M48 48 L72 48" fill="none" stroke="#24104F" stroke-width="3.5" stroke-linecap="round"/>', None, 0.45),
        detail('<path d="M48 18 C50 14 54 12 58 12" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.6),
    ]),
    # Who Said That: a speech bubble with a question mark
    "game-whosaid": (-6, [
        fill('<path d="M60 10 C88 10 110 28 110 52 C110 76 88 94 60 94 C54 94 48 93 43 92 L20 108 L26 86 C16 78 10 66 10 52 C10 28 32 10 60 10 Z"/>', BLUE),
        line('<path d="M46 40 C46 30 54 25 61 25 C69 25 76 30 76 38 C76 50 61 50 61 62"/>', 8, WHITE),
        fill('<circle cx="61" cy="76" r="6"/>', WHITE),
    ]),
    # After Dark roles
    "night-angel": (-6, [
        line('<ellipse cx="60" cy="22" rx="30" ry="10"/>', 8, YELLOW),
        fill('<path d="M60 108 C30 88 14 68 20 50 C26 32 48 32 60 48 C72 32 94 32 100 50 C106 68 90 88 60 108 Z"/>', "#7DD3FC"),
        detail('<path d="M30 56 C30 48 35 43 42 42" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.7),
    ]),
    "night-snoop": (-10, [
        line('<path d="M80 80 L108 108"/>', 14),
        line('<path d="M80 80 L108 108"/>', 7, ORANGE),
        fill('<circle cx="52" cy="52" r="38"/>', WHITE),
        fill('<circle cx="52" cy="52" r="27"/>', "#BAE6FD"),
        detail('<path d="M38 42 C42 34 50 31 57 32" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>', None, 0.9),
    ]),
    "night-guest": (6, [
        line('<path d="M60 70 L60 104"/>', 7),
        line('<path d="M40 108 L80 108"/>', 7),
        fill('<path d="M18 18 L102 18 L60 70 Z"/>', GREEN),
        detail('<path d="M30 30 L90 30" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.5),
        fill('<circle cx="86" cy="22" r="11"/>', RED),
        line('<path d="M70 4 L58 42"/>', 4),
    ]),
    "night-crasher": (-8, [
        fill('<path d="M60 8 L98 104 L22 104 Z"/>', PINK),
        detail('<path d="M44 48 L72 62 M34 74 L86 90" fill="none" stroke="#FFD23F" stroke-width="7" stroke-linecap="round"/>', None, 1.0),
        fill('<circle cx="60" cy="10" r="10"/>', YELLOW),
        fill('<path d="M16 100 C34 112 86 112 104 100 L104 108 C86 118 34 118 16 108 Z"/>', PURPLE),
    ]),
    # Link Up's Gold word
    "links-gold": (0, [
        fill('<circle cx="60" cy="60" r="50"/>', YELLOW),
        fill('<path d="M60 26 L69 48 L93 49 L74 63 L81 86 L60 72 L39 86 L46 63 L27 49 L51 48 Z"/>', ORANGE),
        detail('<path d="M26 44 C30 32 40 22 52 18" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>', None, 0.7),
    ]),
    # Doodle Chain: a pencil finishing a squiggle
    "game-doodle": (4, [
        line('<path d="M10 100 C22 82 34 112 48 96"/>', 7, "#C026D3"),
        fill('<path d="M40 80 L84 36 L100 52 L56 96 Z"/>', YELLOW),
        fill('<path d="M40 80 L56 96 L32 104 Z"/>', CREAM),
        detail('<path d="M32 104 L36 94 L42 100 Z"/>', INK),
        fill('<path d="M84 36 L92 28 L108 44 L100 52 Z"/>', PINK),
        detail('<path d="M50 78 L86 42" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>', None, 0.55),
    ]),
    # Vibe Check: a meter from one end to the other
    "game-vibe": (-6, [
        fill('<path d="M8 94 L8 84 A52 52 0 0 1 112 84 L112 94 Z"/>', GREEN),
        detail('<path d="M24 84 A36 36 0 0 1 60 48" fill="none" stroke="#3DB8FF" stroke-width="12"/>', None),
        detail('<path d="M60 48 A36 36 0 0 1 96 84" fill="none" stroke="#FF6FB5" stroke-width="12"/>', None),
        line('<path d="M60 84 L86 52"/>', 7),
        fill('<circle cx="60" cy="84" r="10"/>', YELLOW),
    ]),
    # Face Off: two fists meeting in the middle, with a spark between them
    "game-faceoff": (-5, [
        fill('<rect x="6" y="42" width="44" height="40" rx="14"/>', PINK),
        fill('<rect x="70" y="42" width="44" height="40" rx="14"/>', BLUE),
        line('<path d="M22 50 L22 62 M34 50 L34 62"/>', 4),
        line('<path d="M86 50 L86 62 M98 50 L98 62"/>', 4),
        fill('<path d="M60 22 L64 48 L78 40 L68 60 L82 68 L64 70 L60 98 L56 70 L38 68 L52 60 L42 40 L56 48 Z"/>', YELLOW),
    ]),
    # Snap Race: two cards and a bolt of speed
    "game-snap": (-6, [
        fill('<rect x="12" y="28" width="52" height="72" rx="9" transform="rotate(-12 38 64)"/>', WHITE),
        fill('<rect x="54" y="24" width="52" height="72" rx="9" transform="rotate(10 80 60)"/>', CREAM),
        detail('<circle cx="24" cy="46" r="6"/>', RED),
        detail('<circle cx="92" cy="80" r="6"/>', INK),
        fill('<path d="M70 12 L44 62 L60 62 L50 108 L88 50 L71 50 L82 12 Z"/>', YELLOW),
    ]),
    # Showdown: a pink card and a blue card squaring up under the prize
    "game-showdown": (-4, [
        fill('<rect x="8" y="44" width="48" height="66" rx="9" transform="rotate(-10 32 77)"/>', PINK),
        fill('<rect x="64" y="44" width="48" height="66" rx="9" transform="rotate(10 88 77)"/>', BLUE),
        detail('<path d="M32 62 L43 77 L32 92 L21 77 Z" transform="rotate(-10 32 77)"/>', WHITE),
        detail('<path d="M88 62 L99 77 L88 92 L77 77 Z" transform="rotate(10 88 77)"/>', WHITE),
        fill('<path d="M60.0 6.0 L66.2 21.5 L82.8 22.6 L70.0 33.2 L74.1 49.4 L60.0 40.5 L45.9 49.4 L50.0 33.2 L37.2 22.6 L53.8 21.5 Z"/>', YELLOW),
    ]),
    # Pair Up: four cards, two of them turned over and matching
    "game-pairs": (-5, [
        detail('<rect x="50" y="50" width="20" height="20"/>', WHITE),
        fill('<rect x="8" y="8" width="48" height="48" rx="11"/>', CREAM),
        fill('<rect x="64" y="8" width="48" height="48" rx="11"/>', PURPLE),
        fill('<rect x="8" y="64" width="48" height="48" rx="11"/>', PURPLE),
        fill('<rect x="64" y="64" width="48" height="48" rx="11"/>', CREAM),
        fill('<path d="M32 45 C14 32 22 19 32 29 C42 19 50 32 32 45 Z"/>', PINK),
        fill('<path d="M88 101 C70 88 78 75 88 85 C98 75 106 88 88 101 Z"/>', PINK),
        detail('<path d="M88 22 L98 32 L88 42 L78 32 Z"/>', WHITE, 0.45),
        detail('<path d="M32 78 L42 88 L32 98 L22 88 Z"/>', WHITE, 0.45),
    ]),
    # Box Out: nine dots, some lines drawn and two boxes closed
    "game-boxes": (-5, [
        fill('<rect x="20" y="20" width="40" height="40"/>', PINK),
        fill('<rect x="60" y="60" width="40" height="40"/>', BLUE),
        line('<path d="M60 20 H100 M20 60 V100"/>', 7),
        fill('<circle cx="20" cy="20" r="8"/>', YELLOW),
        fill('<circle cx="60" cy="20" r="8"/>', YELLOW),
        fill('<circle cx="100" cy="20" r="8"/>', YELLOW),
        fill('<circle cx="20" cy="60" r="8"/>', YELLOW),
        fill('<circle cx="60" cy="60" r="8"/>', YELLOW),
        fill('<circle cx="100" cy="60" r="8"/>', YELLOW),
        fill('<circle cx="20" cy="100" r="8"/>', YELLOW),
        fill('<circle cx="60" cy="100" r="8"/>', YELLOW),
        fill('<circle cx="100" cy="100" r="8"/>', YELLOW),
    ]),
    # Vanish: a ring, a cross, and the puff where a mark just disappeared
    "game-vanish": (-5, [
        fill('<circle cx="38" cy="44" r="27"/>', PINK),
        fill('<circle cx="38" cy="44" r="11"/>', CREAM),
        line('<path d="M66 70 L104 108 M104 70 L66 108"/>', 21),
        line('<path d="M66 70 L104 108 M104 70 L66 108"/>', 11, BLUE),
        line('<path d="M88 14 V28 M106 22 L96 32 M70 22 L80 32"/>', 6),
    ]),
    # Flip Side: two discs and the arrow that turns one into the other
    "game-flip": (-4, [
        fill('<circle cx="36" cy="78" r="27"/>', PINK),
        fill('<circle cx="86" cy="78" r="27"/>', BLUE),
        detail('<circle cx="36" cy="78" r="15"/>', WHITE, 0.35),
        detail('<circle cx="86" cy="78" r="15"/>', WHITE, 0.35),
        line('<path d="M34 38 C44 12 78 12 88 36"/>', 7),
        fill('<path d="M76 30 L98 26 L92 46 Z"/>', YELLOW),
    ]),
    # Short Fuse: letter tiles with one still blank, and a flame burning down to them
    "game-fuse": (-4, [
        line('<path d="M60 40 V58"/>', 6),
        fill('<path d="M60 4 C74 18 80 30 72 42 C68 50 52 50 48 42 C42 32 50 20 60 4 Z"/>', ORANGE),
        detail('<path d="M60 24 C67 32 67 39 63 43 C59 46 54 42 55 37 C56 32 58 29 60 24 Z"/>', YELLOW),
        fill('<rect x="4" y="58" width="34" height="46" rx="8"/>', CREAM),
        fill('<rect x="43" y="58" width="34" height="46" rx="8"/>', PURPLE),
        fill('<rect x="82" y="58" width="34" height="46" rx="8"/>', CREAM),
        line('<path d="M12 94 L21 68 L30 94 M16 85 H26"/>', 5),
        line('<path d="M52 94 H68"/>', 5, WHITE),
        line('<path d="M91 68 H107 L91 94 H107"/>', 5),
    ]),
    # Pebble Pits: a wooden board with six pits and a few pebbles in them
    "game-pits": (-6, [
        fill('<rect x="20" y="6" width="80" height="108" rx="22"/>', ORANGE),
        detail('<circle cx="42" cy="30" r="14"/>', INK, 0.45),
        detail('<circle cx="78" cy="30" r="14"/>', INK, 0.45),
        detail('<circle cx="42" cy="60" r="14"/>', INK, 0.45),
        detail('<circle cx="78" cy="60" r="14"/>', INK, 0.45),
        detail('<circle cx="42" cy="90" r="14"/>', INK, 0.45),
        detail('<circle cx="78" cy="90" r="14"/>', INK, 0.45),
        fill('<circle cx="38" cy="28" r="6"/>', PINK),
        fill('<circle cx="47" cy="34" r="6"/>', CREAM),
        fill('<circle cx="78" cy="60" r="6"/>', BLUE),
        fill('<circle cx="39" cy="92" r="6"/>', CREAM),
        fill('<circle cx="75" cy="88" r="6"/>', YELLOW),
        fill('<circle cx="83" cy="94" r="6"/>', PINK),
    ]),
    # Yes or No: a green yes bubble and a red no bubble
    "game-yesno": (-5, [
        fill('<path d="M20 12 H66 a12 12 0 0 1 12 12 V48 a12 12 0 0 1 -12 12 H40 L24 76 V60 H20 a12 12 0 0 1 -12 -12 V24 a12 12 0 0 1 12 -12 Z"/>', GREEN),
        line('<path d="M27 36 L38 47 L60 25"/>', 7),
        fill('<path d="M56 48 H100 a12 12 0 0 1 12 12 V82 a12 12 0 0 1 -12 12 H98 V110 L82 94 H56 a12 12 0 0 1 -12 -12 V60 a12 12 0 0 1 12 -12 Z"/>', RED),
        line('<path d="M67 60 L89 82 M89 60 L67 82"/>', 7),
    ]),
    # Four in a Row: a board with a winning slant of four
    "game-four": (-4, [
        fill('<rect x="8" y="8" width="104" height="104" rx="18"/>', BLUE),
        detail('<circle cx="26" cy="26" r="9"/>', INK, 0.45),
        detail('<circle cx="49" cy="26" r="9"/>', INK, 0.45),
        detail('<circle cx="72" cy="26" r="9"/>', INK, 0.45),
        detail('<circle cx="26" cy="49" r="9"/>', INK, 0.45),
        detail('<circle cx="49" cy="49" r="9"/>', INK, 0.45),
        detail('<circle cx="95" cy="49" r="9"/>', INK, 0.45),
        detail('<circle cx="26" cy="72" r="9"/>', INK, 0.45),
        detail('<circle cx="95" cy="72" r="9"/>', INK, 0.45),
        fill('<circle cx="26" cy="95" r="9"/>', PINK),
        fill('<circle cx="49" cy="72" r="9"/>', PINK),
        fill('<circle cx="72" cy="49" r="9"/>', PINK),
        fill('<circle cx="95" cy="26" r="9"/>', PINK),
        fill('<circle cx="49" cy="95" r="9"/>', YELLOW),
        fill('<circle cx="72" cy="95" r="9"/>', YELLOW),
        fill('<circle cx="95" cy="95" r="9"/>', YELLOW),
        fill('<circle cx="72" cy="72" r="9"/>', YELLOW),
    ]),
    # Great Minds: two heads, one shared idea
    "game-greatminds": (-4, [
        fill('<path d="M6 116 C6 98 18 92 34 92 C50 92 62 98 62 116 Z"/>', PINK),
        fill('<circle cx="34" cy="74" r="17"/>', PINK),
        fill('<path d="M58 116 C58 98 70 92 86 92 C102 92 114 98 114 116 Z"/>', BLUE),
        fill('<circle cx="86" cy="74" r="17"/>', BLUE),
        fill('<rect x="51" y="44" width="18" height="13" rx="4"/>', CREAM),
        fill('<circle cx="60" cy="28" r="21"/>', YELLOW),
        detail('<path d="M48 24 C49 17 53 13 59 12" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.8),
    ]),
    # Line Up: four people, shortest to tallest
    "game-lineup": (-3, [
        fill('<rect x="7" y="92" width="22" height="20" rx="9"/>', BLUE),
        fill('<circle cx="18" cy="80" r="9"/>', BLUE),
        fill('<rect x="34" y="76" width="22" height="36" rx="9"/>', GREEN),
        fill('<circle cx="45" cy="64" r="9"/>', GREEN),
        fill('<rect x="61" y="58" width="22" height="54" rx="9"/>', YELLOW),
        fill('<circle cx="72" cy="46" r="9"/>', YELLOW),
        fill('<rect x="89" y="38" width="22" height="74" rx="9"/>', PINK),
        fill('<circle cx="100" cy="26" r="9"/>', PINK),
        detail('<path d="M95 24 C96 20 98 18 101 18" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>', None, 0.8),
    ]),
    # Ballpark: a baseball
    "game-ballpark": (-8, [
        fill('<circle cx="60" cy="60" r="48"/>', CREAM),
        line('<path d="M30 22 C44 44 44 76 30 98"/>', 5, RED),
        line('<path d="M90 22 C76 44 76 76 90 98"/>', 5, RED),
        line('<path d="M31 36 L43 33 M36 50 L46 49 M36 64 L46 66 M32 80 L43 84"/>', 4, RED),
        line('<path d="M89 36 L77 33 M84 50 L74 49 M84 64 L74 66 M88 80 L77 84"/>', 4, RED),
        detail('<path d="M50 20 C56 16 64 15 70 16" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.8),
    ]),
    # Letter Blitz: a letter tile struck by lightning
    "game-blitz": (-6, [
        fill('<rect x="12" y="20" width="76" height="86" rx="14"/>', CREAM),
        line('<path d="M30 90 L50 38 L70 90 M38 72 L62 72"/>', 9, INK),
        fill('<path d="M94 4 L72 52 L88 52 L76 96 L114 36 L96 36 L108 4 Z"/>', YELLOW),
    ]),
    # Secret Missions: a sealed envelope
    "game-missions": (-5, [
        fill('<rect x="8" y="28" width="104" height="70" rx="10"/>', PURPLE),
        line('<path d="M12 33 L60 70 L108 33"/>', 5, INK),
        fill('<circle cx="60" cy="72" r="17"/>', RED),
        detail('<path d="M60.0 63.0 L62.4 68.8 L68.6 69.2 L63.8 73.2 L65.3 79.3 L60.0 76.0 L54.7 79.3 L56.2 73.2 L51.4 69.2 L57.6 68.8 Z"/>', YELLOW),
        detail('<path d="M20 44 L38 58" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>', None, 0.5),
    ]),
    # One Clue: one card under a magnifying glass
    "game-oneclue": (-4, [
        fill('<rect x="14" y="10" width="64" height="86" rx="10" transform="rotate(-8 46 53)"/>', CREAM),
        line('<path d="M34 34 L46 26 L46 74 M36 74 L56 74"/>', 8, INK),
        fill('<rect x="82" y="92" width="34" height="14" rx="7" transform="rotate(45 99 99)"/>', ORANGE),
        fill('<circle cx="76" cy="74" r="24"/>', BLUE),
        detail('<path d="M64 66 C65 60 69 56 75 55" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.8),
    ]),
    # In Sync: two hearts that overlap
    "game-sync": (-6, [
        fill('<path d="M44 96 C22 78 6 64 6 44 C6 30 16 20 28 20 C36 20 41 24 44 30 C47 24 52 20 60 20 C72 20 82 30 82 44 C82 64 66 78 44 96 Z"/>', PINK),
        fill('<path d="M78 106 C58 90 44 78 44 60 C44 48 52 40 62 40 C69 40 75 44 78 49 C81 44 87 40 94 40 C104 40 112 48 112 60 C112 78 98 90 78 106 Z"/>', PURPLE),
        detail('<path d="M18 40 C19 33 23 29 29 28" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.7),
        detail('<path d="M55 58 C56 53 59 50 63 49" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.6),
    ]),
    # Most Likely To: three arrows all pointing at one person
    "game-mostly": (-5, [
        fill('<path d="M32 112 C32 92 44 84 60 84 C76 84 88 92 88 112 Z"/>', YELLOW),
        fill('<circle cx="60" cy="66" r="16"/>', YELLOW),
        fill('<path d="M52 4 L68 4 L68 22 L79 22 L60 42 L41 22 L52 22 Z"/>', PINK),
        fill('<path transform="translate(2 34) rotate(24)" d="M0 -7 L18 -7 L18 -16 L36 0 L18 16 L18 7 L0 7 Z"/>', BLUE),
        fill('<path transform="translate(118 34) rotate(156)" d="M0 -7 L18 -7 L18 -16 L36 0 L18 16 L18 7 L0 7 Z"/>', GREEN),
        detail('<path d="M50 62 C51 57 54 54 58 53" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.7),
    ]),
    # Buzz In: a big buzzer with a spark
    "game-buzz": (-4, [
        fill('<rect x="12" y="76" width="96" height="28" rx="10"/>', PURPLE),
        fill('<path d="M24 78 C24 46 40 32 60 32 C80 32 96 46 96 78 Z"/>', RED),
        detail('<path d="M38 56 C40 46 48 40 56 39" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>', None, 0.7),
        fill('<path d="M96 2 L82 24 L94 24 L86 42 L108 16 L96 16 Z"/>', YELLOW),
    ]),
    # Spot the Fib: two true cards and the fib
    "game-fib": (0, [
        fill('<rect x="12" y="32" width="44" height="64" rx="8" transform="rotate(-16 34 64)"/>', GREEN),
        fill('<rect x="64" y="32" width="44" height="64" rx="8" transform="rotate(16 86 64)"/>', GREEN),
        fill('<rect x="38" y="18" width="44" height="68" rx="8"/>', RED),
        detail('<path d="M17 66 L24 74 L33 60" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>', None),
        detail('<path d="M88 76 L95 84 L104 70" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>', None),
        line('<path d="M51 41 L69 63 M69 41 L51 63"/>', 7, WHITE),
    ]),
    # Public Enemy award: a target
    "target": (0, [
        fill('<circle cx="60" cy="60" r="50"/>', WHITE),
        fill('<circle cx="60" cy="60" r="35"/>', RED),
        fill('<circle cx="60" cy="60" r="20"/>', WHITE),
        detail('<circle cx="60" cy="60" r="8"/>', RED),
    ]),
    # Outlaw award: a yellow card and a red card
    "outlaw": (0, [
        fill('<rect x="20" y="26" width="52" height="76" rx="8" transform="rotate(-14 46 64)"/>', YELLOW),
        fill('<rect x="46" y="14" width="52" height="76" rx="8" transform="rotate(8 72 52)"/>', RED),
    ]),
    # Daredevil award
    "daredevil": (-5, [
        fill('<path d="M28 44 L16 8 L48 28 Z"/>', RED),
        fill('<path d="M92 44 L104 8 L72 28 Z"/>', RED),
        fill('<circle cx="60" cy="66" r="42"/>', RED),
        line('<path d="M34 46 L52 54"/>', 5),
        line('<path d="M86 46 L68 54"/>', 5),
        detail('<ellipse cx="45" cy="63" rx="6" ry="8"/>', INK),
        detail('<ellipse cx="75" cy="63" rx="6" ry="8"/>', INK),
        fill('<path d="M40 80 C50 96 70 96 80 80 Z"/>', WHITE),
    ]),
}


def render(shapes, tilt, border_w=BORDER, with_shadow=True):
    shadow, border, art = [], [], []
    for kind, geom, color, extra in shapes:
        body = geom[:-2]  # drop the closing "/>"
        if kind == "fill":
            shadow.append(f'{body} fill="{INK}" stroke="{INK}" stroke-width="{INK_W + 2 * border_w}"/>')
            border.append(f'{body} fill="{WHITE}" stroke="{WHITE}" stroke-width="{INK_W + 2 * border_w}"/>')
            art.append(f'{body} fill="{color}" stroke="{INK}" stroke-width="{extra}"/>')
        elif kind == "line":
            shadow.append(f'{body} fill="none" stroke="{INK}" stroke-width="{extra + 2 * border_w}"/>')
            border.append(f'{body} fill="none" stroke="{WHITE}" stroke-width="{extra + 2 * border_w}"/>')
            art.append(f'{body} fill="none" stroke="{color}" stroke-width="{extra}"/>')
        else:
            op = "" if extra == 1.0 else f' opacity="{extra}"'
            if color is None:
                art.append(f'{body}{op}/>')
            else:
                art.append(f'{body} fill="{color}"{op}/>')
    nl = "\n      "
    pad = border_w + (8 if with_shadow else 3)
    box = 120 + 2 * pad
    shadow_layer = f'''
    <g transform="translate(3 6)" opacity="0.32">
      {nl.join(shadow)}
    </g>''' if with_shadow else ""
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-pad} {-pad} {box} {box}" width="{box}" height="{box}">
  <g transform="rotate({tilt} 60 60)" stroke-linejoin="round" stroke-linecap="round">{shadow_layer}
    <g>
      {nl.join(border)}
    </g>
    <g>
      {nl.join(art)}
    </g>
  </g>
</svg>
'''


DECKS = [
    ("party", "Adults Only", "#FF2D6F", "#FF8A3D"),
    ("likely", "Most Likely To", "#DC2626", "#FBBF24"),
    ("roast", "Roast Battle", "#EA580C", "#FDE047"),
    ("phone", "Phone Roulette", "#4F46E5", "#EC4899"),
    ("chaos", "Chaos Mode", "#1F2937", "#F43F5E"),
    ("spicy", "Even Adultier", "#E0115F", "#7B1FA2"),
    ("girls", "Girls Night", "#FF5FA2", "#FFA45B"),
    ("guys", "Guys Night", "#00B4D8", "#3D5AFE"),
    ("never", "Never Have I Ever", "#F59E0B", "#EF4444"),
    ("truths", "Truths Only", "#8B5CF6", "#3B82F6"),
    ("family", "Family Friendly", "#16A34A", "#84CC16"),
    ("questions", "Curious Questions", "#0D9488", "#3B82F6"),
    ("public", "Stranger Missions", "#475569", "#0EA5E9"),
    ("house", "House Deck", "#C026D3", "#FDE047"),
    ("peek-mix", "Anything Goes", "#F97316", "#FACC15"),
    ("peek-act", "No Talking", "#0891B2", "#A3E635"),
    ("peek-zoo", "Zoo Break", "#15803D", "#FBBF24"),
    ("peek-food", "Snack Attack", "#DC2626", "#FB923C"),
    ("peek-movies", "Movie Night", "#6D28D9", "#F472B6"),
    ("peek-jobs", "Day Jobs", "#2563EB", "#38BDF8"),
    ("peek-world", "Around the World", "#0F766E", "#5EEAD4"),
    ("peek-hum", "Hum It", "#DB2777", "#A78BFA"),
    ("peek-adult", "Bad Decisions", "#9F1239", "#F59E0B"),
]
AWARDS = [
    ("skull", "Game over"), ("fearless", "Fearless"), ("chicken", "Chicken"), ("untouchable", "Untouchable"),
    ("daredevil", "Daredevil"), ("target", "Public Enemy"), ("outlaw", "Outlaw"),
]


def preview(svgs, small_svgs):
    tiles = "".join(
        f'<div class="tile" style="background:{a}"><div class="disc" style="background:{b}"></div>'
        f'<div class="ic">{svgs[k]}</div><div class="nm">{name}</div></div>'
        for k, name, a, b in DECKS
    )
    small = "".join(
        f'<span class="chip" style="background:linear-gradient(135deg,{a},{b})">'
        f'<span class="cic">{small_svgs[k]}</span>{name}</span>'
        for k, name, a, b in DECKS[:6]
    )
    awards = "".join(
        f'<div class="aw"><div class="aic">{svgs[k]}</div><div class="anm">{name}</div></div>'
        for k, name in AWARDS
    )
    return f'''<!doctype html><meta charset="utf-8">
<style>
body{{margin:0;background:#1E0D4D;font-family:"Segoe UI",Arial,sans-serif;color:#fff;width:1500px}}
.wrap{{padding:48px}}
h2{{font-size:26px;font-weight:800;margin:0 0 20px;opacity:.9}}
.grid{{display:grid;grid-template-columns:repeat(4,1fr);gap:22px;margin-bottom:46px}}
.tile{{border-radius:30px;height:230px;padding:14px 18px;position:relative;box-sizing:border-box;overflow:hidden;border:5px solid #150833;box-shadow:0 9px 0 #150833}}
.disc{{position:absolute;left:-60px;top:-76px;width:250px;height:250px;border-radius:50%}}
.ic{{width:130px;height:130px;position:relative}}.ic svg{{width:100%;height:100%}}
.nm{{position:absolute;left:18px;bottom:18px;font-size:27px;font-weight:900;text-shadow:0 3px 0 #150833}}
.chips{{display:flex;gap:14px;flex-wrap:wrap;margin-bottom:46px;background:#FFFDF8;padding:26px;border-radius:26px}}
.chip{{display:inline-flex;align-items:center;gap:8px;border-radius:40px;padding:6px 20px 6px 8px;font-weight:800;font-size:22px}}
.cic{{width:36px;height:36px;display:inline-block}}.cic svg{{width:100%;height:100%}}
.row{{display:flex;gap:22px}}
.aw{{flex:1;background:#3B1F8F;border:4px solid #150833;border-radius:26px;padding:22px;text-align:center}}
.aic{{width:120px;height:120px;margin:0 auto}}.aic svg{{width:100%;height:100%}}
.anm{{font-size:19px;font-weight:800;margin-top:6px}}
</style>
<div class="wrap">
<h2>Deck tiles</h2><div class="grid">{tiles}</div>
<h2>Small, as the label on a card</h2><div class="chips">{small}</div>
<h2>Game over and awards</h2><div class="row">{awards}</div>
</div>'''


def write_imageset(catalog, asset, svg):
    folder = os.path.join(catalog, asset + ".imageset")
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, asset + ".svg"), "w", encoding="utf-8", newline="\n") as f:
        f.write(svg)
    contents = (
        '{\n  "images" : [\n    {\n      "filename" : "' + asset + '.svg",\n'
        '      "idiom" : "universal"\n    }\n  ],\n'
        '  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  },\n'
        '  "properties" : {\n    "preserves-vector-representation" : true\n  }\n}\n'
    )
    with open(os.path.join(folder, "Contents.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write(contents)


def main():
    out = sys.argv[1]
    catalog = sys.argv[2] if len(sys.argv) > 2 else None
    os.makedirs(out, exist_ok=True)
    deck_names = {k for k, _, _, _ in DECKS}
    svgs, small_svgs = {}, {}
    for name, (tilt, shapes) in ICONS.items():
        svgs[name] = render(shapes, tilt)
        with open(os.path.join(out, f"{name}.svg"), "w", encoding="utf-8", newline="\n") as f:
            f.write(svgs[name])
        if catalog:
            write_imageset(catalog, "Icon-" + name, svgs[name])
        if name in deck_names:
            small_svgs[name] = render(shapes, tilt, border_w=3.5, with_shadow=False)
            if catalog:
                write_imageset(catalog, "IconSmall-" + name, small_svgs[name])
    with open(os.path.join(out, "preview.html"), "w", encoding="utf-8", newline="\n") as f:
        f.write(preview(svgs, small_svgs))
    print(f"{len(svgs)} icons and {len(small_svgs)} small icons written")


if __name__ == "__main__":
    main()
