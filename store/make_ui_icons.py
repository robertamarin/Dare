"""Builds the Dare Daddy UI sticker icons and monochrome template glyphs.

Usage: python make_ui_icons.py <path to Assets.xcassets> <contact sheet html> [--new]

With --new only the Host mascot (Icon-host-*), the second sticker batch
and the second glyph batch are written, with their own contact sheet.

Stickers follow store/make_icons.py exactly: 120 x 120 grid, hard offset
shadow, white die-cut border, flat fills with deep purple ink outline.
Glyphs are single color black shapes on a 100 x 100 grid, marked as
template images so SwiftUI can tint them.
"""
import math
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
ICE = "#BAE6FD"
ICE_TOP = "#E6F9FF"
ICE_SIDE = "#7DD3FC"
SLATE = "#4A3A82"
SILVER = "#C9C3E6"
DEEPRED = "#C8213F"

BORDER = 7
INK_W = 4.5


def fill(geom, color, w=INK_W):
    return ("fill", geom, color, w)


def line(geom, width=INK_W, color=INK):
    return ("line", geom, color, width)


def detail(geom, color, opacity=1.0):
    return ("detail", geom, color, opacity)


def hl(d, width=5, opacity=0.6):
    """Soft white highlight stroke."""
    return detail(f'<path d="{d}" fill="none" stroke="#FFFFFF" stroke-width="{width}" stroke-linecap="round"/>', None, opacity)


def inkline(d, width=4.5, opacity=1.0):
    """An ink stroke that is not part of the die-cut border."""
    return detail(f'<path d="{d}" fill="none" stroke="#24104F" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>', None, opacity)


def colorline(d, color, width):
    return detail(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>', None, 1.0)


def outlined_line(d, color, inner=6, outer=13):
    """A colored stroke with an ink rim (two stacked strokes)."""
    return [line(f'<path d="{d}"/>', outer), line(f'<path d="{d}"/>', inner, color)]


def f(x):
    s = f"{x:.1f}"
    return s[:-2] if s.endswith(".0") else s


def star(cx, cy, R, r, n=5, rot=-90):
    pts = []
    for i in range(2 * n):
        rad = R if i % 2 == 0 else r
        a = math.radians(rot + i * 180 / n)
        pts.append(f"{f(cx + rad * math.cos(a))} {f(cy + rad * math.sin(a))}")
    return "M" + " L".join(pts) + " Z"


def sparkle(cx, cy, R, r):
    return star(cx, cy, R, r, n=4)


def gear(cx, cy, R, r, teeth=8, half_out=9, half_in=15, rot=0):
    pts = []
    step = 360 / teeth
    for i in range(teeth):
        a = rot + i * step
        for ang, rad in ((a - half_in, r), (a - half_out, R), (a + half_out, R), (a + half_in, r)):
            t = math.radians(ang)
            pts.append(f"{f(cx + rad * math.cos(t))} {f(cy + rad * math.sin(t))}")
    return "M" + " L".join(pts) + " Z"


def scallop(cx, cy, r, bumps=12, bump_r=11):
    pts = []
    for i in range(bumps):
        t = math.radians(-90 + i * 360 / bumps)
        pts.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    d = f"M{f(pts[0][0])} {f(pts[0][1])}"
    for i in range(bumps):
        x, y = pts[(i + 1) % bumps]
        d += f" A{bump_r} {bump_r} 0 0 1 {f(x)} {f(y)}"
    return d + " Z"


SPADE = "M0 -12 C5 -5 11 -1 9 5 C7 10 2 10 0 6 C-2 10 -7 10 -9 5 C-11 -1 -5 -5 0 -12 Z"

MASK = "M-24 -22 C-24 -32 24 -32 24 -22 L24 4 C24 20 12 30 0 30 C-12 30 -24 20 -24 4 Z"

# name: (tilt, (dx, dy), shapes)
STICKERS = {
    # Heat 1: a smiling ice cube
    "heat-chill": (-6, (0, 0), [
        fill('<path d="M19 42 L41 20 L101 20 L79 42 Z"/>', ICE_TOP),
        fill('<path d="M79 42 L101 20 L101 82 L79 104 Z"/>', ICE_SIDE),
        fill('<rect x="19" y="42" width="60" height="62" rx="9"/>', ICE),
        detail('<ellipse cx="37" cy="66" rx="4.5" ry="6"/>', INK),
        detail('<ellipse cx="61" cy="66" rx="4.5" ry="6"/>', INK),
        inkline("M38 81 C44 90 54 90 60 81"),
        detail('<circle cx="29" cy="78" r="4.5"/>', PINK, 0.6),
        detail('<circle cx="69" cy="78" r="4.5"/>', PINK, 0.6),
        hl("M27 52 L27 62", 5, 0.8),
        hl("M48 31 L82 31", 4, 0.8),
        detail(f'<path d="{sparkle(90, 62, 8, 3)}"/>', WHITE, 0.9),
    ]),
    # Heat 2: a pair of dice mid-roll
    "heat-classic": (0, (0, 0), [
        line('<path d="M78 88 L100 88"/>', 5),
        line('<path d="M84 100 L106 100"/>', 5),
        fill('<rect x="14" y="40" width="50" height="50" rx="11" transform="rotate(-16 39 65)"/>', CREAM),
        detail("".join(f'<circle cx="{x}" cy="{y}" r="5" transform="rotate(-16 39 65)"/>'
                       for x, y in ((27, 53), (51, 53), (39, 65), (27, 77), (51, 77))), INK),
        fill('<rect x="58" y="22" width="46" height="46" rx="10" transform="rotate(20 81 45)"/>', RED),
        detail('<circle cx="69" cy="33" r="5" transform="rotate(20 81 45)"/>', WHITE),
        detail('<circle cx="81" cy="45" r="5" transform="rotate(20 81 45)"/>', WHITE),
        detail('<circle cx="93" cy="57" r="5" transform="rotate(20 81 45)"/>', WHITE),
        hl("M66 30 L66 40", 4, 0.6),
    ]),
    # Heat 3: a thermometer about to burst
    "heat-rising": (6, (0, 0), [
        line('<path d="M36 22 L26 12"/>', 5),
        line('<path d="M84 22 L94 12"/>', 5),
        line('<path d="M60 12 L60 2"/>', 5),
        fill('<rect x="46" y="20" width="28" height="70" rx="14"/>', CREAM),
        fill('<circle cx="60" cy="94" r="19"/>', RED),
        detail('<rect x="53" y="24" width="14" height="72" rx="7"/>', RED),
        inkline("M74 40 L66 40 M74 52 L68 52 M74 64 L66 64", 3.5),
        inkline("M50 30 L56 36 L52 40", 3.5),
        hl("M48 90 C48 84 51 80 55 78", 5, 0.6),
        hl("M57 30 L57 52", 3.5, 0.6),
        fill(f'<path d="{star(96, 44, 9, 4)}"/>', YELLOW),
    ]),
    # Heat 4: a devilish flame with horns and a grin
    "heat-wild": (-6, (0, 0), [
        fill('<path d="M34 52 C26 42 22 32 22 20 C32 26 40 34 46 44 Z"/>', DEEPRED),
        fill('<path d="M86 52 C94 42 98 32 98 20 C88 26 80 34 74 44 Z"/>', DEEPRED),
        fill('<path d="M60 10 C70 26 98 42 98 74 C98 96 81 112 60 112 C39 112 22 96 22 74 C22 58 32 48 40 40 C42 50 46 54 52 56 C50 42 52 24 60 10 Z"/>', ORANGE),
        detail('<path d="M60 58 C66 66 80 72 80 86 C80 98 71 104 60 104 C49 104 40 98 40 86 C40 72 54 66 60 58 Z"/>', YELLOW, 0.55),
        inkline("M38 62 L52 68", 5),
        inkline("M82 62 L68 68", 5),
        detail('<ellipse cx="47" cy="74" rx="5" ry="6"/>', INK),
        detail('<ellipse cx="73" cy="74" rx="5" ry="6"/>', INK),
        fill('<path d="M40 84 C48 100 72 100 80 84 Z"/>', WHITE),
        inkline("M52 87 L52 93 M60 88 L60 95 M68 87 L68 93", 3),
        hl("M31 80 C30 70 34 62 40 56", 5, 0.6),
    ]),
    # Loser's punishment: a chunky three tongue flame
    "flame": (6, (0, 0), [
        fill('<path d="M60 6 C68 24 80 30 84 46 C88 40 90 32 88 24 C102 36 108 56 104 76 C100 98 82 112 60 112 C38 112 20 98 16 76 C12 58 20 42 30 34 C30 44 34 50 40 54 C38 34 46 18 60 6 Z"/>', RED),
        fill('<path d="M60 44 C70 58 84 66 84 84 C84 98 74 106 60 106 C46 106 36 98 36 84 C36 72 44 66 48 58 C50 64 54 66 56 66 C54 58 56 50 60 44 Z"/>', ORANGE),
        fill('<path d="M60 74 C66 82 72 86 72 94 C72 100 66 104 60 104 C54 104 48 100 48 94 C48 86 54 82 60 74 Z"/>', YELLOW),
        hl("M26 74 C25 62 30 52 36 46", 5, 0.6),
    ]),
    # Winner: a gold crown with gems and ball tips
    "crown": (8, (0, 0), [
        fill('<path d="M22 88 L16 40 L40 62 L60 28 L80 62 L104 40 L98 88 Z"/>', YELLOW),
        fill('<circle cx="16" cy="38" r="7"/>', YELLOW),
        fill('<circle cx="60" cy="24" r="8"/>', YELLOW),
        fill('<circle cx="104" cy="38" r="7"/>', YELLOW),
        fill('<rect x="18" y="84" width="84" height="22" rx="7"/>', ORANGE),
        fill('<ellipse cx="60" cy="66" rx="7" ry="9"/>', PINK),
        fill('<circle cx="60" cy="95" r="6"/>', RED),
        fill('<path d="M36 89 L42 95 L36 101 L30 95 Z"/>', BLUE),
        fill('<path d="M84 89 L90 95 L84 101 L78 95 Z"/>', GREEN),
        hl("M26 76 L23 52", 5, 0.6),
        detail('<circle cx="57" cy="21" r="2.5"/>', WHITE, 0.8),
    ]),
    # Timers: a stopwatch
    "stopwatch": (-6, (0, -2), [
        fill('<rect x="56" y="16" width="8" height="12" rx="2"/>', SILVER),
        fill('<rect x="48" y="6" width="24" height="13" rx="5"/>', RED),
        fill('<rect x="88" y="22" width="12" height="16" rx="4" transform="rotate(45 94 30)"/>', SILVER),
        fill('<circle cx="60" cy="68" r="42"/>', RED),
        fill('<circle cx="60" cy="68" r="32"/>', CREAM),
        detail('<path d="M60 68 L60 40 A28 28 0 0 1 84.2 54 Z"/>', YELLOW),
        inkline("M60 40 L60 45 M88 68 L83 68 M60 96 L60 91 M32 68 L37 68", 4),
        inkline("M60 68 L79 57", 6),
        detail('<circle cx="60" cy="68" r="5"/>', INK),
        hl("M30 56 C33 44 41 36 52 32", 5, 0.7),
    ]),
    # Film it: a retro movie camera with a red record dot
    "camera": (-5, (0, 0), [
        fill('<circle cx="34" cy="42" r="16"/>', CREAM),
        fill('<circle cx="66" cy="36" r="19"/>', CREAM),
        detail('<circle cx="34" cy="42" r="4"/>', INK),
        detail('<circle cx="34" cy="33" r="3"/><circle cx="26" cy="46" r="3"/><circle cx="42" cy="46" r="3"/>', SLATE),
        detail('<circle cx="66" cy="36" r="4.5"/>', INK),
        detail('<circle cx="66" cy="25" r="3.5"/><circle cx="56.5" cy="41.5" r="3.5"/><circle cx="75.5" cy="41.5" r="3.5"/>', SLATE),
        fill('<path d="M82 68 L106 56 L106 100 L82 88 Z"/>', SLATE),
        fill('<rect x="14" y="54" width="70" height="48" rx="11"/>', PURPLE),
        fill('<circle cx="33" cy="76" r="9"/>', RED),
        detail('<circle cx="30" cy="73" r="2.8"/>', WHITE, 0.9),
        detail('<rect x="50" y="66" width="24" height="7" rx="3.5"/>', WHITE, 0.55),
        detail('<rect x="50" y="80" width="16" height="7" rx="3.5"/>', WHITE, 0.55),
    ]),
    # Hall of Shame: a film reel with a tiny devil tail
    "shame": (-6, (-2, 3), [
        fill('<rect x="54" y="84" width="54" height="20" rx="3"/>', SLATE),
        detail('<rect x="84" y="87" width="6" height="4" rx="1.5"/><rect x="96" y="87" width="6" height="4" rx="1.5"/><rect x="84" y="97" width="6" height="4" rx="1.5"/><rect x="96" y="97" width="6" height="4" rx="1.5"/>', CREAM),
        *outlined_line("M86 46 C102 48 106 34 97 29 C90 25 92 14 102 13", RED, 5, 12),
        fill(f'<path d="{SPADE}" transform="translate(107 12) rotate(80) scale(0.9)"/>', RED),
        fill('<circle cx="54" cy="56" r="40"/>', PURPLE),
        detail('<circle cx="54" cy="34" r="9"/><circle cx="74.9" cy="49.2" r="9"/><circle cx="66.9" cy="73.8" r="9"/><circle cx="41.1" cy="73.8" r="9"/><circle cx="33.1" cy="49.2" r="9"/>', INK),
        fill('<circle cx="54" cy="56" r="6"/>', CREAM),
        hl("M22 48 C25 36 33 27 44 22", 5, 0.6),
    ]),
    # Put it on the TV: a retro TV with antenna and a sparkle
    "tv": (5, (0, 0), [
        line('<path d="M30 100 L26 110"/>', 6),
        line('<path d="M90 100 L94 110"/>', 6),
        line('<path d="M60 38 L38 12"/>', 5),
        line('<path d="M60 38 L84 10"/>', 5),
        fill('<circle cx="38" cy="12" r="5.5"/>', RED),
        fill('<circle cx="84" cy="10" r="5.5"/>', RED),
        fill('<rect x="12" y="36" width="96" height="66" rx="16"/>', ORANGE),
        fill('<rect x="22" y="46" width="62" height="46" rx="10"/>', BLUE),
        fill('<circle cx="96" cy="58" r="6"/>', CREAM),
        fill('<circle cx="96" cy="78" r="6"/>', CREAM),
        inkline("M92 92 L100 92", 3.5),
        detail(f'<path d="{sparkle(55, 69, 13, 4.5)}"/>', WHITE),
        detail(f'<path d="{sparkle(73, 55, 6, 2.2)}"/>', YELLOW),
        hl("M30 82 L30 56", 5, 0.5),
    ]),
    # Join a game: a phone with radio waves
    "join": (6, (0, 0), [
        *outlined_line("M66.4 30.2 A14 14 0 0 1 77.8 41.6", YELLOW, 7, 14),
        *outlined_line("M68.5 18.4 A26 26 0 0 1 89.6 39.5", YELLOW, 7, 14),
        *outlined_line("M70.6 6.6 A38 38 0 0 1 101.4 37.4", YELLOW, 7, 14),
        fill('<rect x="18" y="40" width="46" height="72" rx="12"/>', PURPLE),
        detail('<rect x="25" y="50" width="32" height="48" rx="5"/>', BLUE),
        detail('<circle cx="41" cy="105" r="3"/>', WHITE),
        detail(f'<path d="{sparkle(41, 74, 9, 3)}"/>', WHITE),
        hl("M30 56 L30 68", 4, 0.7),
    ]),
    # Player count: two little round heads
    "people": (-5, (1, 0), [
        fill('<path d="M52 94 C52 74 64 62 78 62 C92 62 104 74 104 94 C104 98 102 100 98 100 L58 100 C54 100 52 98 52 94 Z"/>', PINK),
        fill('<circle cx="78" cy="36" r="18"/>', PINK),
        detail('<circle cx="72" cy="34" r="2.8"/><circle cx="84" cy="34" r="2.8"/>', INK),
        inkline("M72 42 C75 46 81 46 84 42", 3.5),
        fill('<path d="M14 100 C14 80 28 70 44 70 C60 70 74 80 74 100 C74 104 72 106 68 106 L20 106 C16 106 14 104 14 100 Z"/>', YELLOW),
        fill('<circle cx="44" cy="46" r="20"/>', YELLOW),
        detail('<circle cx="37" cy="44" r="3.2"/><circle cx="51" cy="44" r="3.2"/>', INK),
        inkline("M36 53 C40 59 48 59 52 53", 4),
        detail('<circle cx="31" cy="52" r="3.5"/><circle cx="57" cy="52" r="3.5"/>', RED, 0.45),
        hl("M30 38 C31 33 34 30 38 29", 4.5, 0.7),
        hl("M66 30 C67 26 70 23 74 22", 4, 0.7),
    ]),
    # Host and announcements: a megaphone
    "megaphone": (-8, (0, 0), [
        line('<path d="M97 40 L107 34"/>', 5),
        line('<path d="M99 60 L111 60"/>', 5),
        line('<path d="M97 80 L107 86"/>', 5),
        fill('<rect x="32" y="66" width="14" height="30" rx="5" transform="rotate(-10 39 66)"/>', PURPLE),
        fill('<rect x="9" y="46" width="18" height="28" rx="6"/>', PURPLE),
        fill('<path d="M23 48 L77 22 L77 98 L23 72 Z"/>', RED),
        fill('<ellipse cx="79" cy="60" rx="10" ry="40"/>', YELLOW),
        detail('<ellipse cx="80" cy="60" rx="4.5" ry="28"/>', ORANGE),
        hl("M30 54 L66 36", 5, 0.55),
    ]),
    # Likes: a big glossy heart
    "heart": (-6, (0, 0), [
        fill('<path d="M60 106 C20 78 6 54 14 34 C22 14 48 12 60 32 C72 12 98 14 106 34 C114 54 100 78 60 106 Z"/>', "#FF3D7F"),
        hl("M24 46 C23 35 29 27 38 25", 6, 0.65),
        detail('<circle cx="28" cy="56" r="3.5"/>', WHITE, 0.65),
        detail('<path d="M72 84 C82 76 90 66 94 56" fill="none" stroke="#24104F" stroke-width="5" stroke-linecap="round"/>', None, 0.18),
        detail(f'<path d="{sparkle(96, 18, 9, 3)}"/>', YELLOW),
    ]),
    # Trophy: a cup with a star
    "trophy": (5, (0, -2), [
        *outlined_line("M32 32 C14 30 14 58 36 60", YELLOW, 6, 13),
        *outlined_line("M88 32 C106 30 106 58 84 60", YELLOW, 6, 13),
        fill('<rect x="52" y="72" width="16" height="20" rx="3"/>', ORANGE),
        fill('<rect x="32" y="88" width="56" height="20" rx="6"/>', PURPLE),
        fill('<path d="M28 18 L92 18 L92 44 C92 64 78 78 60 78 C42 78 28 64 28 44 Z"/>', YELLOW),
        fill(f'<path d="{star(60, 46, 16, 7)}"/>', ORANGE),
        detail('<rect x="46" y="95" width="28" height="6" rx="3"/>', WHITE, 0.5),
        hl("M37 28 L37 46", 5, 0.7),
    ]),
    # Party popper burst
    "confetti": (0, (-2, 0), [
        *outlined_line("M64 52 C70 40 82 46 88 34", GREEN, 5, 12),
        *outlined_line("M72 68 C82 62 90 74 102 66", PINK, 5, 12),
        fill('<rect x="58" y="16" width="9" height="16" rx="2.5" transform="rotate(24 62 24)"/>', BLUE),
        fill('<circle cx="84" cy="18" r="6"/>', PINK),
        fill(f'<path d="{star(102, 44, 9, 4)}"/>', YELLOW),
        fill('<circle cx="44" cy="30" r="5"/>', YELLOW),
        fill('<rect x="92" y="84" width="9" height="15" rx="2.5" transform="rotate(-30 96 91)"/>', YELLOW),
        fill('<path d="M14 106 L40 50 L70 80 Z"/>', PURPLE),
        colorline("M33 72 L48 87", YELLOW, 5),
        colorline("M24 90 L31 97", YELLOW, 5),
        fill('<ellipse cx="55" cy="65" rx="21" ry="7" transform="rotate(45 55 65)"/>', ORANGE),
    ]),
    # Two Truths and a Lie: comedy and tragedy masks
    "masks": (0, (0, 0), [
        fill(f'<path d="{MASK}" transform="translate(77 50) rotate(14)"/>', BLUE),
        detail('<ellipse cx="-10" cy="-8" rx="5.5" ry="4" transform="translate(77 50) rotate(14) rotate(18 -10 -8)"/>', INK),
        detail('<ellipse cx="10" cy="-8" rx="5.5" ry="4" transform="translate(77 50) rotate(14) rotate(-18 10 -8)"/>', INK),
        detail('<path d="M-11 15 C-6 7 6 7 11 15" fill="none" stroke="#24104F" stroke-width="4.5" stroke-linecap="round" transform="translate(77 50) rotate(14)"/>', None),
        detail('<path d="M-12 -2 C-14 2 -14 5 -11 6 C-8 5 -9 2 -12 -2 Z" transform="translate(77 50) rotate(14)"/>', WHITE, 0.9),
        fill(f'<path d="{MASK}" transform="translate(43 66) rotate(-12)"/>', YELLOW),
        detail('<path d="M-16 -6 C-13 -12 -6 -12 -3 -6 M3 -6 C6 -12 13 -12 16 -6" fill="none" stroke="#24104F" stroke-width="4.5" stroke-linecap="round" transform="translate(43 66) rotate(-12)"/>', None),
        detail('<path d="M-13 5 C-10 21 10 21 13 5 Z" fill="#24104F" stroke="#24104F" stroke-width="3" stroke-linejoin="round" transform="translate(43 66) rotate(-12)"/>', None),
        detail('<circle cx="-15" cy="4" r="3.5" transform="translate(43 66) rotate(-12)"/><circle cx="15" cy="4" r="3.5" transform="translate(43 66) rotate(-12)"/>', RED, 0.45),
        detail('<path d="M-17 -18 C-14 -24 -8 -26 -2 -26" fill="none" stroke="#FFFFFF" stroke-width="4.5" stroke-linecap="round" transform="translate(43 66) rotate(-12)"/>', None, 0.7),
    ]),
    # Peek: a big cartoon eye
    "eye": (-4, (0, 0), [
        fill('<path d="M8 60 C26 30 44 22 60 22 C76 22 94 30 112 60 C94 90 76 98 60 98 C44 98 26 90 8 60 Z"/>', WHITE),
        fill('<circle cx="60" cy="60" r="25"/>', BLUE),
        detail('<circle cx="60" cy="60" r="12"/>', INK),
        detail('<circle cx="67" cy="52" r="5"/>', WHITE),
        detail('<circle cx="53" cy="68" r="2.5"/>', WHITE, 0.8),
        detail('<path d="M28 46 C36 36 46 31 56 30" fill="none" stroke="#24104F" stroke-width="4" stroke-linecap="round"/>', None, 0.15),
    ]),
    # No peeking: the same eye shut with lashes
    "eye-closed": (-4, (0, -11), [
        line('<path d="M24.6 67.2 L15 81"/>', 5.5),
        line('<path d="M41.4 75.3 L37 91"/>', 5.5),
        line('<path d="M60 78 L60 95"/>', 5.5),
        line('<path d="M78.6 75.3 L83 91"/>', 5.5),
        line('<path d="M95.4 67.2 L105 81"/>', 5.5),
        fill('<path d="M10 48 C30 66 90 66 110 48 C92 88 28 88 10 48 Z"/>', "#C4B5FD"),
        hl("M30 66 C44 72 58 73 70 72", 4, 0.6),
    ]),
    # Hum it / host voice: a retro microphone
    "mic": (-8, (0, 0), [
        line('<path d="M60 84 L60 100"/>', 7),
        fill('<rect x="34" y="96" width="52" height="14" rx="7"/>', PURPLE),
        line('<path d="M28 46 C28 70 40 84 60 84 C80 84 92 70 92 46"/>', 7),
        fill('<rect x="36" y="8" width="48" height="66" rx="24"/>', SILVER),
        inkline("M44 22 L76 22 M42 31 L78 31 M42 58 L78 58 M44 66 L76 66", 3.5),
        fill('<rect x="32" y="38" width="56" height="12" rx="6"/>', RED),
        hl("M45 16 C48 13 52 12 56 12", 4.5, 0.8),
    ]),
    # A cartoon finger tap with motion lines
    # index finger on the left edge of the fist, thumb tucked across the front
    "hand-tap": (-10, (4, 0), [
        line('<path d="M22 28 L12 22"/>', 5),
        line('<path d="M28 12 L22 4"/>', 5),
        line('<path d="M58 28 L68 22"/>', 5),
        line('<path d="M52 12 L58 4"/>', 5),
        fill('<rect x="28" y="56" width="66" height="52" rx="18"/>', YELLOW),
        fill('<rect x="48" y="48" width="16" height="28" rx="8"/>', YELLOW),
        fill('<rect x="63" y="50" width="16" height="28" rx="8"/>', YELLOW),
        fill('<rect x="78" y="54" width="15" height="26" rx="7.5"/>', YELLOW),
        fill('<rect x="30" y="20" width="20" height="62" rx="10"/>', YELLOW),
        fill('<rect x="22" y="76" width="48" height="17" rx="8.5" transform="rotate(-8 46 84)"/>', YELLOW),
        hl("M36 28 L36 50", 4.5, 0.6),
    ]),
    # Thumbs up
    "thumbs-up": (-6, (4, 0), [
        fill('<rect x="14" y="50" width="26" height="58" rx="7"/>', BLUE),
        fill('<rect x="36" y="48" width="44" height="60" rx="13"/>', YELLOW),
        fill('<path d="M40 56 L50 24 C53 13 70 14 68 27 L64 52 Z"/>', YELLOW),
        fill('<rect x="62" y="48" width="36" height="16" rx="8"/>', YELLOW),
        fill('<rect x="62" y="63" width="36" height="16" rx="8"/>', YELLOW),
        fill('<rect x="62" y="78" width="34" height="15" rx="7.5"/>', YELLOW),
        fill('<rect x="62" y="92" width="30" height="15" rx="7.5"/>', YELLOW),
        detail('<circle cx="27" cy="96" r="3.5"/>', WHITE, 0.8),
        hl("M53 30 L49 44", 4.5, 0.65),
    ]),
    # Verified / done: a rosette with a check
    "check-seal": (6, (0, -2), [
        fill('<path d="M42 84 L30 114 L44 108 L52 118 L60 90 Z"/>', RED),
        fill('<path d="M78 84 L90 114 L76 108 L68 118 L60 90 Z"/>', RED),
        fill(f'<path d="{scallop(60, 54, 40, 12, 11)}"/>', GREEN),
        detail('<circle cx="60" cy="54" r="31" fill="none" stroke="#FFFFFF" stroke-width="3.5"/>', None, 0.45),
        line('<path d="M44 55 L55 66 L77 42"/>', 15),
        line('<path d="M44 55 L55 66 L77 42"/>', 7.5, WHITE),
    ]),
    # Settings: a chunky gear with a tiny devil tail
    "gear": (-8, (-2, -2), [
        *outlined_line("M84 86 C92 104 106 106 108 94", RED, 5, 12),
        fill(f'<path d="{SPADE}" transform="translate(109 86) rotate(15) scale(0.85)"/>', RED),
        fill(f'<path d="{gear(56, 56, 46, 36, 8, 10, 15, -90)}"/>', SILVER),
        fill('<circle cx="56" cy="56" r="20"/>', PURPLE),
        fill('<circle cx="56" cy="56" r="8"/>', CREAM),
        hl("M24 46 C27 36 33 29 42 25", 5, 0.7),
    ]),
}


def render(shapes, tilt, offset=(0, 0), border_w=BORDER, with_shadow=True):
    shadow, border, art = [], [], []
    for kind, geom, color, extra in shapes:
        body = geom[:-2]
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
                # a detail may hold several elements: color each one
                art.append(geom.replace("/>", f' fill="{color}"{op}/>'))
    nl = "\n      "
    pad = border_w + (8 if with_shadow else 3)
    box = 120 + 2 * pad
    dx, dy = offset
    move = f" translate({dx} {dy})" if (dx or dy) else ""
    shadow_layer = f'''
    <g transform="translate(3 6)" opacity="0.32">
      {nl.join(shadow)}
    </g>''' if with_shadow else ""
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-pad} {-pad} {box} {box}" width="{box}" height="{box}">
  <g transform="rotate({tilt} 60 60){move}" stroke-linejoin="round" stroke-linecap="round">{shadow_layer}
    <g>
      {nl.join(border)}
    </g>
    <g>
      {nl.join(art)}
    </g>
  </g>
</svg>
'''


# ---------- glyphs: 100 x 100, black, rounded strokes ----------

def P(d, w=14):
    return f'<path d="{d}" fill="none" stroke="#000000" stroke-width="{w}"/>'


def F(d):
    return f'<path d="{d}" fill="#000000"/>'


def C(cx, cy, r, w=None):
    if w is None:
        return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#000000"/>'
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="#000000" stroke-width="{w}"/>'


HEART = "M50 84 C26 68 14 54 16 39 C18 26 28 19 37 19 C43 19 48 23 50 28 C52 23 57 19 63 19 C72 19 82 26 84 39 C86 54 74 68 50 84 Z"
FLAME = "M50 10 C57 28 78 38 78 62 C78 78 66 90 50 90 C34 90 22 78 22 62 C22 49 28 41 35 34 C37 43 40 47 45 48 C43 34 45 22 50 10 Z"
GMASK = "M-18 -16 C-18 -24 18 -24 18 -16 L18 2 C18 14 9 22 0 22 C-9 22 -18 14 -18 2 Z"

SNOW_ARM = 'M50 14 L50 86 M39 20 L50 30 L61 20 M39 80 L50 70 L61 80'

GLYPHS = {
    "close": [P("M28 28 L72 72 M72 28 L28 72")],
    "back": [P("M80 50 L22 50 M46 25 L21 50 L46 75")],
    "forward": [P("M20 50 L78 50 M54 25 L79 50 L54 75")],
    "chevron": [P("M38 21 L66 50 L38 79")],
    "check": [P("M20 52 L41 73 L80 29")],
    "plus": [P("M50 18 L50 82 M18 50 L82 50")],
    "share": [P("M36 42 L30 42 C25 42 22 45 22 50 L22 80 C22 85 25 88 30 88 L70 88 C75 88 78 85 78 80 L78 50 C78 45 75 42 70 42 L64 42", 12),
              P("M50 62 L50 12 M34 28 L50 12 L66 28", 12)],
    "trash": [P("M16 26 L84 26", 12),
              P("M38 24 L38 19 C38 15 40 13 44 13 L56 13 C60 13 62 15 62 19 L62 24", 10),
              P("M25 28 L29 81 C29 85 32 88 36 88 L64 88 C68 88 71 85 71 81 L75 28", 12),
              P("M50 42 L50 72", 11)],
    "undo": [P("M22 40 L60 40 C72 40 80 50 80 61 C80 72 72 82 60 82 L42 82"),
             P("M42 21 L22 40 L42 59")],
    "play": ['<path d="M34 22 L78 50 L34 78 Z" fill="#000000" stroke="#000000" stroke-width="14"/>'],
    "heart": [P(HEART, 12)],
    "heart-fill": [f'<path d="{HEART}" fill="#000000" stroke="#000000" stroke-width="12"/>'],
    "timer": [C(50, 57, 30, 12), P("M40 12 L60 12 M50 12 L50 26", 12), P("M78 25 L84 19", 12), P("M50 57 L50 41", 10)],
    "flame": [P(FLAME, 12), F("M50 58 C55 64 61 68 61 75 C61 81 56 84 50 84 C44 84 39 81 39 75 C39 68 45 64 50 58 Z")],
    "people": [C(36, 34, 11, 12), P("M14 84 C14 67 24 58 36 58 C48 58 58 67 58 84", 12),
               C(68, 30, 10, 11), P("M65 52 C78 51 88 60 88 74", 11)],
    "phone": ['<rect x="29" y="11" width="42" height="78" rx="11" fill="none" stroke="#000000" stroke-width="12"/>',
              P("M44 75 L56 75", 10)],
    "antenna": [C(50, 50, 8), P("M35.9 35.9 A20 20 0 0 0 35.9 64.1 M64.1 35.9 A20 20 0 0 1 64.1 64.1", 11),
                P("M24.5 24.5 A36 36 0 0 0 24.5 75.5 M75.5 24.5 A36 36 0 0 1 75.5 75.5", 11)],
    "video": ['<rect x="12" y="29" width="54" height="42" rx="10" fill="none" stroke="#000000" stroke-width="12"/>',
              '<path d="M66 44 L88 32 L88 68 L66 56 Z" fill="#000000" stroke="#000000" stroke-width="10"/>'],
    "video-plus": ['<rect x="12" y="29" width="54" height="42" rx="10" fill="none" stroke="#000000" stroke-width="12"/>',
                   '<path d="M66 44 L88 32 L88 68 L66 56 Z" fill="#000000" stroke="#000000" stroke-width="10"/>',
                   P("M39 42 L39 58 M31 50 L47 50", 9)],
    "mic": ['<rect x="36" y="10" width="28" height="46" rx="14" fill="#000000"/>',
            P("M22 46 C22 64 34 74 50 74 C66 74 78 64 78 46 M50 74 L50 89 M36 89 L64 89", 11)],
    "eye": [P("M10 50 C23 30 36 24 50 24 C64 24 77 30 90 50 C77 70 64 76 50 76 C36 76 23 70 10 50 Z", 11), C(50, 50, 12)],
    "eye-off": [P("M12 38 C29 62 71 62 88 38", 12), P("M26.1 48.6 L18 60 M50 56 L50 70 M73.9 48.6 L82 60", 11)],
    "crown": ['<path d="M19 70 L14 28 L34 44 L50 18 L66 44 L86 28 L81 70 Z" fill="none" stroke="#000000" stroke-width="12"/>',
              P("M20 84 L80 84", 12)],
    "dice": ['<rect x="14" y="14" width="72" height="72" rx="18" fill="none" stroke="#000000" stroke-width="12"/>',
             C(35, 35, 7.5), C(50, 50, 7.5), C(65, 65, 7.5)],
    "snowflake": [P(SNOW_ARM, 10),
                  P(SNOW_ARM, 10).replace("/>", ' transform="rotate(60 50 50)"/>'),
                  P(SNOW_ARM, 10).replace("/>", ' transform="rotate(120 50 50)"/>')],
    "thermometer": [P("M38 56 L38 22 A12 12 0 0 1 62 22 L62 56 A18 18 0 1 1 38 56 Z", 11),
                    C(50, 69.4, 8), P("M50 68 L50 34", 6)],
    "tap": [P("M36 60 L36 30 A9 9 0 0 1 54 30 L54 58", 11),
            '<rect x="28" y="56" width="56" height="34" rx="14" fill="none" stroke="#000000" stroke-width="11"/>',
            P("M24 30 L14 24 M66 30 L76 24 M28 14 L22 8 M62 14 L68 8", 8)],
    "thumbsup": ['<rect x="12" y="45" width="15" height="42" rx="4" fill="#000000"/>',
                 '<path d="M38 46 L50 19 C53 12 63 13 62 23 L60 40 L77 40 C84 40 88 46 86 52 L80 79 C79 84 76 87 71 87 L38 87 Z" fill="none" stroke="#000000" stroke-width="11"/>'],
    "masks": [P(GMASK, 8).replace("/>", ' transform="translate(30 47) rotate(-12)"/>'),
              '<circle cx="-7" cy="-6" r="3.8" fill="#000000" transform="translate(30 47) rotate(-12)"/>',
              '<circle cx="7" cy="-6" r="3.8" fill="#000000" transform="translate(30 47) rotate(-12)"/>',
              P("M-8 5 C-4 12 4 12 8 5", 6).replace("/>", ' transform="translate(30 47) rotate(-12)"/>'),
              P(GMASK, 8).replace("/>", ' transform="translate(70 55) rotate(12)"/>'),
              '<circle cx="-7" cy="-6" r="3.8" fill="#000000" transform="translate(70 55) rotate(12)"/>',
              '<circle cx="7" cy="-6" r="3.8" fill="#000000" transform="translate(70 55) rotate(12)"/>',
              P("M-8 12 C-4 5 4 5 8 12", 6).replace("/>", ' transform="translate(70 55) rotate(12)"/>')],
    "gear": [f'<path d="{gear(50, 50, 40, 30, 8, 9, 15, -90)}" fill="none" stroke="#000000" stroke-width="10"/>',
             C(50, 50, 10, 10)],
    "tv": ['<rect x="12" y="34" width="76" height="54" rx="12" fill="none" stroke="#000000" stroke-width="12"/>',
           P("M34 12 L50 32 L66 12", 11)],
}


# ---------- the Host mascot and the second sticker batch ----------

def ell_x(cx, rx, cy, ry, y, side):
    t = max(-1.0, min(1.0, (y - cy) / ry))
    return cx + side * rx * math.sqrt(1 - t * t)


def lid(cx, cy, rx, ry, yl, yr):
    """The part of an eye above a lid line from (left edge, yl) to (right edge, yr)."""
    x1, x2 = ell_x(cx, rx, cy, ry, yl, -1), ell_x(cx, rx, cy, ry, yr, 1)
    a1 = math.atan2((yl - cy) / ry, (x1 - cx) / rx)
    a2 = math.atan2((yr - cy) / ry, (x2 - cx) / rx)
    large = 1 if (a2 - a1) % (2 * math.pi) > math.pi else 0
    return f"M{f(x1)} {f(yl)} A{rx} {ry} 0 {large} 1 {f(x2)} {f(yr)} Z"


def arcp(cx, cy, r, a1, a2):
    t1, t2 = math.radians(a1), math.radians(a2)
    return (f"M{f(cx + r * math.cos(t1))} {f(cy + r * math.sin(t1))} "
            f"A{r} {r} 0 0 1 {f(cx + r * math.cos(t2))} {f(cy + r * math.sin(t2))}")


# eye centres, shared by every expression
EL, ER, EY = 41, 79, 43
MUSTACHE = "M60 64 C54 59.5 46 59.5 40 63.5 C37 65.5 33.5 64.5 34 61 M60 64 C66 59.5 74 59.5 80 63.5 C83 65.5 86.5 64.5 86 61"


def eye_whites(rx=12, ry=14, cy=EY):
    return [fill(f'<ellipse cx="{EL}" cy="{cy}" rx="{rx}" ry="{ry}"/>', WHITE),
            fill(f'<ellipse cx="{ER}" cy="{cy}" rx="{rx}" ry="{ry}"/>', WHITE)]


def pupils(dx, dy, r=6.5, cy=EY):
    out = []
    for cx in (EL, ER):
        out.append(detail(f'<circle cx="{f(cx + dx)}" cy="{f(cy + dy)}" r="{r}"/>', INK))
        out.append(detail(f'<circle cx="{f(cx + dx + r * 0.35)}" cy="{f(cy + dy - r * 0.4)}" r="{f(r * 0.36)}"/>', WHITE))
    return out


def brows(dl, dr, w=7.5):
    return [inkline(dl, w), inkline(dr, w)]


HOST_FACES = {
    # default: heavy lids, one brow cocked, a one sided smirk
    "smug": (-5, [
        *eye_whites(),
        *pupils(2, 5),
        fill(f'<path d="{lid(EL, EY, 12, 14, EY + 1, EY + 1)}"/>', SILVER),
        fill(f'<path d="{lid(ER, EY, 12, 14, EY + 1, EY + 1)}"/>', SILVER),
        *brows("M28 27 C36 25 45 26 53 29", "M66 21 C71 11 84 10 91 18"),
        inkline("M47 75 C55 78.5 66 77 74 69.5", 5),
        inkline("M72.5 66 L76 72.5", 3.5),
    ]),
    # roasts and skips: eyes squeezed, mouth wide open, a tear of joy
    "cackle": (4, [
        inkline(f"M{EL - 9} {EY - 8} L{EL + 7} {EY} L{EL - 9} {EY + 8}", 6.5),
        inkline(f"M{ER + 9} {EY - 8} L{ER - 7} {EY} L{ER + 9} {EY + 8}", 6.5),
        *brows("M28 23 C33 15 43 13 52 18", "M68 18 C77 13 87 15 92 23"),
        fill('<path d="M37 66 C38 89 82 89 83 66 C70 70 50 70 37 66 Z"/>', INK),
        detail('<path d="M49 80.5 C53 75 67 75 71 80.5 C66 84 54 84 49 80.5 Z"/>', RED),
        detail('<path d="M41 68 C52 71.5 68 71.5 79 68 L78 72.5 C67 75.5 53 75.5 42 72.5 Z"/>', WHITE),
        fill('<path d="M95 47 C98 52 100 55 100 57.5 C100 60.5 97.8 62.5 95 62.5 C92.2 62.5 90 60.5 90 57.5 C90 55 92 52 95 47 Z"/>', BLUE, 3.5),
    ]),
    # twists and bombs: eyes wide, brows up, an O mouth
    "gasp": (0, [
        *eye_whites(13, 16, EY - 1),
        *pupils(0, 0, 5, EY - 1),
        *brows("M28 18 C33 10 44 8 52 12", "M68 12 C76 8 87 10 92 18"),
        fill('<ellipse cx="60" cy="77" rx="7.5" ry="9"/>', INK),
        detail('<ellipse cx="60" cy="81.5" rx="4" ry="2.5"/>', RED),
    ]),
    # unimpressed: flat lids, eyes slid to one side, a flat mouth
    "sideeye": (-3, [
        *eye_whites(),
        *pupils(-5.5, 3.5, 6),
        fill(f'<path d="{lid(EL, EY, 12, 14, EY - 2, EY - 1)}"/>', SILVER),
        fill(f'<path d="{lid(ER, EY, 12, 14, EY - 1, EY - 2)}"/>', SILVER),
        *brows("M28 26 L53 24.5", "M67 24.5 L92 27"),
        inkline("M49 76.5 L71 74.5", 5),
    ]),
    # waiting: eyes shut, brows drooping, a little zzz
    "sleepy": (5, [
        inkline(f"M{EL - 11} {EY + 1} C{EL - 6} {EY + 8} {EL + 6} {EY + 8} {EL + 11} {EY + 1}", 5.5),
        inkline(f"M{ER - 11} {EY + 1} C{ER - 6} {EY + 8} {ER + 6} {EY + 8} {ER + 11} {EY + 1}", 5.5),
        *brows("M29 33 C34 27 44 25 52 27", "M68 27 C76 25 86 27 91 33"),
        fill('<ellipse cx="62" cy="76" rx="4.5" ry="5"/>', INK),
        line('<path d="M94 2 L107 2 L94 15 L107 15"/>', 5),
        line('<path d="M108 -10 L116 -10 L108 -2 L116 -2"/>', 4),
    ]),
}


HEAD_X, HEAD_Y, HEAD_W, HEAD_H, HEAD_R = 12, 2, 96, 84, 40
def in_head(x, y, inset):
    r = HEAD_R - inset
    x0, x1 = HEAD_X + HEAD_R, HEAD_X + HEAD_W - HEAD_R
    y0, y1 = HEAD_Y + HEAD_R, HEAD_Y + HEAD_H - HEAD_R
    dx = x - min(max(x, x0), x1)
    dy = y - min(max(y, y0), y1)
    return dx * dx + dy * dy <= r * r


def grille(step=13, inset=6):
    """A diamond mesh over the whole head, clipped by hand to the rounded edge."""
    d = []
    for sign in (1, -1):
        for k in range(-140, 160, step):
            pts = []
            for i in range(0, 1201):
                x = i / 10
                y = sign * x + k
                if in_head(x, y, inset):
                    pts.append((x, y))
            if len(pts) > 20:
                (ax, ay), (bx, by) = pts[0], pts[-1]
                d.append(f"M{f(ax)} {f(ay)} L{f(bx)} {f(by)}")
    return " ".join(d)


def host(expr):
    tilt, face = HOST_FACES[expr]
    gasp = expr == "gasp"
    return (tilt, (0, 0), [
        # the handle with an on switch, below the bow tie
        fill('<path d="M43 80 L77 80 L72 110 C71.5 114.5 69 117 65.5 117 L54.5 117 C51 117 48.5 114.5 48 110 Z"/>', PURPLE),
        detail('<circle cx="60" cy="109.5" r="3"/>', RED),
        # the grille head
        fill(f'<rect x="{HEAD_X}" y="{HEAD_Y}" width="{HEAD_W}" height="{HEAD_H}" rx="{HEAD_R}"/>', SILVER),
        inkline(grille(), 2.5, 0.14),
        detail('<circle cx="23" cy="61" r="6.5"/><circle cx="97" cy="61" r="6.5"/>', PINK, 0.55),
        *face,
        inkline(MUSTACHE, 5.5) if not gasp else detail(
            f'<path d="{MUSTACHE}" fill="none" stroke="#24104F" stroke-width="5.5" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 -2)"/>', None),
        # gold bow tie at the neck
        fill('<path d="M60 94 L38 84 C34 82.5 31 84.5 31 88.5 L31 99.5 C31 103.5 34 105.5 38 104 Z"/>', YELLOW),
        fill('<path d="M60 94 L82 84 C86 82.5 89 84.5 89 88.5 L89 99.5 C89 103.5 86 105.5 82 104 Z"/>', YELLOW),
        fill('<rect x="52.5" y="87" width="15" height="14" rx="5"/>', ORANGE),
        hl("M19 54 C18 44 20 35 24 29", 5, 0.7),
    ])


TEAR = "M0 -9 C3 -4 5 -1 5 1.5 C5 4.5 2.8 6.5 0 6.5 C-2.8 6.5 -5 4.5 -5 1.5 C-5 -1 -3 -4 0 -9 Z"

NEW_STICKERS = {
    **{f"host-{k}": host(k) for k in HOST_FACES},
    # Counting the votes: a ballot box with a card dropping in
    "ballot": (-5, (0, 0), [
        line('<path d="M88 14 L98 8"/>', 5),
        line('<path d="M92 28 L104 26"/>', 5),
        fill('<path d="M94 60 L108 48 L108 98 L94 110 Z"/>', SLATE),
        fill('<rect x="12" y="60" width="82" height="50" rx="8"/>', PURPLE),
        fill('<path d="M12 60 L28 48 L108 48 L94 60 Z"/>', BLUE),
        fill('<rect x="44" y="6" width="34" height="46" rx="5" transform="rotate(8 61 29)"/>', CREAM),
        detail('<path d="M51 29 L58 37 L71 21" fill="none" stroke="#35C46B" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" transform="rotate(8 61 29)"/>', None),
        inkline("M38 54 L84 54", 7),
        fill(f'<path d="{star(53, 85, 13, 6)}"/>', YELLOW),
        hl("M22 72 L22 98", 5, 0.5),
    ]),
    # Strike: a red rubber stamp over the X it just printed
    "stamp-strike": (-5, (0, 0), [
        fill('<rect x="8" y="50" width="78" height="62" rx="8" transform="rotate(-6 47 81)"/>', CREAM),
        detail('<circle cx="46" cy="82" r="22" fill="none" stroke="#FF4B4B" stroke-width="5.5"/>', None),
        colorline("M35 71 L57 93 M57 71 L35 93", RED, 8),
        fill('<rect x="76" y="2" width="20" height="28" rx="6" transform="rotate(24 86 46)"/>', ORANGE),
        fill('<circle cx="86" cy="2" r="13" transform="rotate(24 86 46)"/>', ORANGE),
        fill('<rect x="62" y="28" width="48" height="22" rx="6" transform="rotate(24 86 46)"/>', RED),
        fill('<rect x="66" y="49" width="40" height="9" rx="3" transform="rotate(24 86 46)"/>', INK),
        hl("M70 33 L86 33", 4.5, 0.6),
    ]),
    # Pass the phone: a hand holding a phone out, with a swoosh
    "hand-off": (5, (2, 0), [
        line('<path d="M96 22 L108 16"/>', 5),
        line('<path d="M100 38 L114 38"/>', 5),
        line('<path d="M96 54 L108 60"/>', 5),
        fill('<rect x="76" y="34" width="20" height="13" rx="6.5" transform="rotate(-8 68 60)"/>', YELLOW),
        fill('<rect x="76" y="48" width="20" height="13" rx="6.5" transform="rotate(-8 68 60)"/>', YELLOW),
        fill('<rect x="74" y="62" width="18" height="13" rx="6.5" transform="rotate(-8 68 60)"/>', YELLOW),
        fill('<rect x="44" y="8" width="46" height="76" rx="10" transform="rotate(-8 68 60)"/>', PURPLE),
        detail('<rect x="51" y="17" width="32" height="54" rx="5" transform="rotate(-8 68 60)"/>', BLUE),
        detail(f'<path d="{sparkle(67, 42, 10, 3.5)}" transform="rotate(-8 68 60)"/>', WHITE),
        fill('<rect x="4" y="84" width="30" height="24" rx="6" transform="rotate(-30 19 96)"/>', BLUE),
        fill('<path d="M24 76 C30 66 40 62 52 66 L68 74 C74 77 74 86 68 90 C60 100 44 106 34 102 C26 98 20 86 24 76 Z"/>', YELLOW),
        fill('<rect x="38" y="44" width="15" height="34" rx="7.5" transform="rotate(-28 45 72)"/>', YELLOW),
        hl("M56 24 L54 40", 4, 0.7),
    ]),
    # Looking for a room: a dish sending waves
    "radar": (-4, (0, 0), [
        *outlined_line(arcp(68, 38, 15, -78, -12), YELLOW, 6.5, 13.5),
        *outlined_line(arcp(68, 38, 28, -80, -10), YELLOW, 6.5, 13.5),
        *outlined_line(arcp(68, 38, 41, -82, -8), YELLOW, 6.5, 13.5),
        fill('<rect x="30" y="96" width="44" height="14" rx="7"/>', PURPLE),
        fill('<path d="M44 74 L60 74 L58 100 L46 100 Z"/>', PURPLE),
        fill('<path d="M-36 0 C-36 30 36 30 36 0 Z" transform="translate(50 62) rotate(36)"/>', SILVER),
        fill('<ellipse cx="0" cy="0" rx="36" ry="9" transform="translate(50 62) rotate(36)"/>', CREAM),
        line('<path d="M0 0 L0 -28" transform="translate(50 62) rotate(36)"/>', 5),
        fill('<circle cx="68" cy="38" r="7"/>', RED),
        detail('<path d="M-26 13 C-22 19 -14 21 -6 22" fill="none" stroke="#FFFFFF" stroke-width="4.5" stroke-linecap="round" transform="translate(50 62) rotate(36)"/>', None, 0.6),
    ]),
    # Loading: an hourglass mid-pour
    "hourglass": (6, (0, 0), [
        fill('<path d="M34 22 L86 22 C86 46 66 50 66 60 C66 70 86 74 86 98 L34 98 C34 74 54 70 54 60 C54 50 34 46 34 22 Z"/>', WHITE),
        detail('<path d="M41 36 L79 36 C77 46 64 50 62 57 L58 57 C56 50 43 46 41 36 Z"/>', YELLOW),
        colorline("M60 58 L60 88", YELLOW, 4),
        detail('<path d="M37 96 C39 84 51 79 60 79 C69 79 81 84 83 96 Z"/>', YELLOW),
        inkline("M41 36 L79 36", 3, 0.35),
        fill('<rect x="24" y="16" width="8" height="88" rx="4"/>', PURPLE),
        fill('<rect x="88" y="16" width="8" height="88" rx="4"/>', PURPLE),
        fill('<rect x="16" y="6" width="88" height="15" rx="7.5"/>', ORANGE),
        fill('<rect x="16" y="99" width="88" height="15" rx="7.5"/>', ORANGE),
        hl("M41 27 C42 34 45 39 50 43", 4.5, 0.8),
    ]),
    # Connection lost: a plug pulled from its socket with a spark
    "unplugged": (0, (0, 0), [
        line('<path d="M-6 60 L22 60" transform="rotate(-30 60 60)"/>', 17),
        line('<path d="M-6 60 L22 60" transform="rotate(-30 60 60)"/>', 9, PURPLE),
        line('<path d="M110 60 L126 60" transform="rotate(-30 60 60)"/>', 17),
        line('<path d="M110 60 L126 60" transform="rotate(-30 60 60)"/>', 9, ORANGE),
        fill('<rect x="44" y="46" width="20" height="9" rx="3" transform="rotate(-30 60 60)"/>', SILVER),
        fill('<rect x="44" y="65" width="20" height="9" rx="3" transform="rotate(-30 60 60)"/>', SILVER),
        fill('<rect x="16" y="40" width="32" height="40" rx="10" transform="rotate(-30 60 60)"/>', PURPLE),
        fill('<rect x="80" y="38" width="32" height="44" rx="10" transform="rotate(-30 60 60)"/>', ORANGE),
        detail('<rect x="84" y="47" width="9" height="8" rx="2.5" transform="rotate(-30 60 60)"/><rect x="84" y="65" width="9" height="8" rx="2.5" transform="rotate(-30 60 60)"/>', INK),
        line('<path d="M72 30 L72 21 M58 34 L52 27 M86 34 L92 27 M72 90 L72 99 M58 86 L52 93 M86 86 L92 93" transform="rotate(-30 60 60)"/>', 4.5),
        fill(f'<path d="{star(72, 60, 16, 6.5, 4, -90)}" transform="rotate(-30 60 60)"/>', YELLOW),
        detail('<path d="M23 48 L23 66" fill="none" stroke="#FFFFFF" stroke-width="4.5" stroke-linecap="round" transform="rotate(-30 60 60)"/>', None, 0.6),
    ]),
    # Room closed: a door left ajar with light spilling out
    "door": (-5, (0, 0), [
        fill('<path d="M58 108 L82 108 L112 116 L66 116 Z"/>', YELLOW),
        line('<path d="M96 30 L106 24"/>', 5),
        line('<path d="M98 52 L110 52"/>', 5),
        fill('<rect x="20" y="6" width="72" height="104" rx="8"/>', PURPLE),
        fill('<rect x="30" y="16" width="52" height="94" rx="3"/>', YELLOW),
        fill('<path d="M30 16 L60 26 L60 102 L30 110 Z"/>', RED),
        fill('<circle cx="53" cy="66" r="5"/>', YELLOW),
        detail(f'<path d="{sparkle(72, 40, 9, 3)}"/>', WHITE),
        hl("M36 30 L36 56", 4.5, 0.5),
    ]),
    # Hall of Shame: a clapperboard snapping shut
    "clapper": (5, (0, 2), [
        line('<path d="M100 22 L110 16"/>', 5),
        line('<path d="M104 38 L114 38"/>', 5),
        fill('<rect x="12" y="52" width="94" height="58" rx="9"/>', PURPLE),
        fill('<rect x="12" y="40" width="94" height="16" rx="4"/>', WHITE),
        detail('<path d="M30 40 L42 40 L34 56 L22 56 Z M54 40 L66 40 L58 56 L46 56 Z M78 40 L90 40 L82 56 L70 56 Z"/>', INK),
        fill('<rect x="12" y="20" width="94" height="16" rx="4" transform="rotate(-18 14 40)"/>', WHITE),
        detail('<path d="M30 20 L42 20 L34 36 L22 36 Z M54 20 L66 20 L58 36 L46 36 Z M78 20 L90 20 L82 36 L70 36 Z" transform="rotate(-18 14 40)"/>', INK),
        fill('<circle cx="14" cy="40" r="5"/>', SILVER),
        fill('<circle cx="34" cy="81" r="9"/>', RED),
        detail('<rect x="52" y="70" width="38" height="7" rx="3.5"/><rect x="52" y="85" width="26" height="7" rx="3.5"/>', WHITE, 0.55),
    ]),
    # Round winner: a striped party popper firing straight up
    "popper": (-5, (0, 0), [
        *outlined_line("M50 40 C44 28 30 32 26 18 C24 10 30 4 36 8", BLUE, 5.5, 12.5),
        *outlined_line("M68 40 C76 30 90 36 96 24 C99 17 94 10 88 13", GREEN, 5.5, 12.5),
        fill(f'<path d="{star(60, 14, 11, 5)}"/>', YELLOW),
        fill('<circle cx="14" cy="44" r="6"/>', RED),
        fill('<circle cx="104" cy="46" r="5"/>', PINK),
        fill('<rect x="78" y="0" width="8" height="14" rx="2.5" transform="rotate(30 82 7)"/>', ORANGE),
        fill('<rect x="34" y="0" width="8" height="14" rx="2.5" transform="rotate(-24 38 7)"/>', PINK),
        fill('<path d="M-22 -22 L0 40 L22 -22 Z" transform="translate(60 70)"/>', PINK),
        colorline("M51 66 L71 57", YELLOW, 6.5),
        colorline("M55 83 L66 78", YELLOW, 6.5),
        fill('<ellipse cx="60" cy="48" rx="22" ry="7"/>', PURPLE),
        hl("M44 58 L52 80", 4.5, 0.55),
    ]),
    # Golden card: a glowing gold card with a star
    "golden": (6, (0, 0), [
        *outlined_line("M14 36 L4 30", YELLOW, 5, 12),
        *outlined_line("M10 60 L0 60", YELLOW, 5, 12),
        *outlined_line("M14 84 L4 90", YELLOW, 5, 12),
        *outlined_line("M106 36 L116 30", YELLOW, 5, 12),
        *outlined_line("M110 60 L120 60", YELLOW, 5, 12),
        *outlined_line("M106 84 L116 90", YELLOW, 5, 12),
        fill('<rect x="28" y="10" width="64" height="98" rx="11"/>', YELLOW),
        detail('<rect x="36" y="18" width="48" height="82" rx="6" fill="none" stroke="#FF8A3D" stroke-width="3.5"/>', None),
        fill(f'<path d="{star(60, 59, 21, 9)}"/>', ORANGE),
        detail(f'<path d="{sparkle(42, 28, 7, 2.5)}"/>', WHITE),
        detail(f'<path d="{sparkle(78, 90, 7, 2.5)}"/>', WHITE),
        hl("M38 40 L38 70", 4.5, 0.6),
    ]),
    # Fishbowl team one: a goldfish
    "fishbowl-goldfish": (-5, (0, 0), [
        fill('<circle cx="100" cy="26" r="7"/>', WHITE),
        fill('<circle cx="110" cy="8" r="4.5"/>', WHITE),
        fill('<path d="M40 60 C30 44 18 32 6 32 C10 44 13 52 18 60 C13 68 10 76 6 88 C18 88 30 76 40 60 Z"/>', YELLOW),
        fill('<path d="M52 38 C56 20 78 18 84 36 Z"/>', YELLOW),
        fill('<path d="M58 84 C62 96 72 98 76 86 Z"/>', YELLOW),
        fill('<ellipse cx="66" cy="60" rx="38" ry="28"/>', ORANGE),
        inkline("M50 50 C54 56 54 64 50 70", 3.5, 0.35),
        detail('<circle cx="81" cy="52" r="10"/>', WHITE),
        detail('<circle cx="83" cy="53" r="5.5"/>', INK),
        detail('<circle cx="85" cy="50.5" r="2"/>', WHITE),
        inkline("M86 70 C90 73 95 72 97 68", 4),
        detail('<circle cx="72" cy="68" r="4.5"/>', PINK, 0.6),
        hl("M42 48 C46 40 54 36 62 35", 4.5, 0.6),
    ]),
    # Fishbowl team two: a jellyfish
    "fishbowl-jellyfish": (5, (0, 0), [
        *outlined_line("M32 62 C26 74 38 82 32 96", PURPLE, 6.5, 13.5),
        *outlined_line("M50 66 C44 80 56 88 50 108", PURPLE, 6.5, 13.5),
        *outlined_line("M70 66 C64 80 76 88 70 108", PURPLE, 6.5, 13.5),
        *outlined_line("M88 62 C82 74 94 82 88 96", PURPLE, 6.5, 13.5),
        fill('<path d="M16 60 C16 30 36 10 60 10 C84 10 104 30 104 60 C100 67 92 67 88 62 C84 68 76 68 72 63 C68 69 52 69 48 63 C44 68 36 68 32 62 C28 67 20 67 16 60 Z"/>', PINK),
        detail('<ellipse cx="46" cy="42" rx="5" ry="6.5"/><ellipse cx="74" cy="42" rx="5" ry="6.5"/>', INK),
        detail('<circle cx="47.5" cy="39.5" r="1.8"/><circle cx="75.5" cy="39.5" r="1.8"/>', WHITE),
        inkline("M53 51 C57 56 63 56 67 51", 4),
        detail('<circle cx="36" cy="52" r="4.5"/><circle cx="84" cy="52" r="4.5"/>', RED, 0.4),
        hl("M28 40 C30 30 36 22 44 18", 5, 0.65),
    ]),
    # Offline: a droopy wifi fan with a sad face and a small x
    "wifi-off": (-5, (0, 2), [
        *outlined_line(arcp(54, 82, 52, -140, -40), SILVER, 9, 17),
        *outlined_line(arcp(54, 82, 33, -140, -40), SILVER, 9, 17),
        fill('<circle cx="54" cy="82" r="15"/>', BLUE),
        detail('<circle cx="49" cy="80" r="2.4"/><circle cx="59" cy="80" r="2.4"/>', INK),
        inkline("M49 89 C52 86 56 86 59 89", 3),
        fill('<circle cx="96" cy="92" r="15"/>', RED),
        colorline("M90 86 L102 98 M102 86 L90 98", WHITE, 5),
        hl("M47 75 C49 72 52 71 55 71", 3, 0.6),
    ]),
    # 18+: a padlock
    "lock": (-5, (0, 0), [
        *outlined_line("M38 54 L38 36 C38 22 48 13 60 13 C72 13 82 22 82 36 L82 54", SILVER, 9, 18),
        fill('<rect x="20" y="48" width="80" height="62" rx="15"/>', RED),
        detail('<path d="M60 64 C65 64 68 67.5 68 72 C68 75 66.5 77 64.5 78.5 L66.5 94 L53.5 94 L55.5 78.5 C53.5 77 52 75 52 72 C52 67.5 55 64 60 64 Z"/>', INK),
        hl("M31 62 L31 90", 5, 0.55),
        detail(f'<path d="{sparkle(90, 22, 8, 3)}"/>', YELLOW),
    ]),
    # How to play: a chunky speech bubble with a big question mark
    "question": (-5, (0, 0), [
        fill('<path d="M34 10 L86 10 C100 10 110 20 110 34 L110 64 C110 78 100 88 86 88 L56 88 L30 110 L34 88 C20 88 10 78 10 64 L10 34 C10 20 20 10 34 10 Z"/>', PURPLE),
        line('<path d="M45 38 C45 27 53 22 61 22 C70 22 77 28 77 36 C77 49 61 48 61 61"/>', 18),
        line('<path d="M45 38 C45 27 53 22 61 22 C70 22 77 28 77 36 C77 49 61 48 61 61"/>', 9, YELLOW),
        fill('<circle cx="61" cy="75" r="6.5"/>', YELLOW),
        hl("M20 44 C20 32 24 24 32 21", 5, 0.5),
    ]),
}


def R(d):
    """A filled glyph path (also stroked so its corners round off)."""
    return f'<path d="{d}" fill="#000000" stroke="#000000" stroke-width="6"/>'


def hole(cx, cy, r):
    """A counter clockwise circle sub path: cuts a hole out of a clockwise shape."""
    return f"M{f(cx)} {f(cy - r)} A{r} {r} 0 0 0 {f(cx)} {f(cy + r)} A{r} {r} 0 0 0 {f(cx)} {f(cy - r)} Z"


SUN_RAYS = " ".join(
    f"M{f(50 + 28 * math.cos(math.radians(a)))} {f(50 + 28 * math.sin(math.radians(a)))} "
    f"L{f(50 + 40 * math.cos(math.radians(a)))} {f(50 + 40 * math.sin(math.radians(a)))}"
    for a in range(0, 360, 45))

NEW_GLYPHS = {
    "up": [P("M50 82 L50 20 M25 45 L50 19 L75 45")],
    "down": [P("M50 18 L50 80 M25 55 L50 81 L75 55")],
    "door": [P("M24 88 L24 19 C24 14 27 11 32 11 L68 11 C73 11 76 14 76 19 L76 88", 12),
             P("M12 88 L88 88", 12), C(62, 52, 6.5)],
    "film": ['<rect x="13" y="44" width="74" height="42" rx="8" fill="none" stroke="#000000" stroke-width="11"/>',
             '<g transform="rotate(-16 13 34)"><rect x="13" y="22" width="74" height="13" rx="3" fill="none" stroke="#000000" stroke-width="9"/>'
             + P("M36 22 L29 35 M58 22 L51 35 M80 22 L73 35", 8) + "</g>"],
    "fish": [f'<path d="M24 50 C32 32 52 26 66 29 C78 32 87 41 91 50 C87 59 78 68 66 71 C52 74 32 68 24 50 Z '
             f'M28 50 L8 31 C5 44 5 56 8 69 Z {hole(72, 46, 5.5)}" fill="#000000" stroke="#000000" stroke-width="5"/>'],
    "jelly": [f'<path d="M15 56 C15 31 31 14 50 14 C69 14 85 31 85 56 Z {hole(39, 38, 5)} {hole(61, 38, 5)}" fill="#000000" stroke="#000000" stroke-width="6"/>',
              P("M28 66 C22 74 34 80 28 90 M50 66 C44 75 56 82 50 92 M72 66 C66 74 78 80 72 90", 8)],
    "hand-raised": ['<rect x="26" y="46" width="52" height="44" rx="18" fill="#000000"/>',
                    P("M34 54 L29 27 M46 50 L45 16 M58 50 L60 17 M70 56 L76 30", 10.5),
                    P("M30 70 L15 55", 11)],
    "hourglass": [P("M22 11 L78 11 M22 89 L78 89", 11),
                  P("M31 13 C31 36 45 42 45 50 C45 58 31 64 31 87 M69 13 C69 36 55 42 55 50 C55 58 69 64 69 87", 8),
                  R("M38 84 C40 74 46 70 50 70 C54 70 60 74 62 84 Z")],
    "lock": [P("M32 46 L32 32 C32 19 40 11 50 11 C60 11 68 19 68 32 L68 46", 11),
             f'<path d="M30 42 L70 42 A10 10 0 0 1 80 52 L80 80 A10 10 0 0 1 70 90 L30 90 A10 10 0 0 1 20 80 L20 52 A10 10 0 0 1 30 42 Z '
             f'M50 56 A7 7 0 0 0 45.5 67.4 L44 78 L56 78 L54.5 67.4 A7 7 0 0 0 50 56 Z" fill="#000000"/>'],
    "moon": [R("M56 14 C36 16 20 32 20 54 C20 74 36 88 56 88 C67 88 76 84 82 77 C62 79 45 65 45 47 C45 33 50 22 56 14 Z"),
             f'<path d="{star(74, 30, 13, 5.5)}" fill="#000000" stroke="#000000" stroke-width="3"/>'],
    "sun": [C(50, 50, 17), P(SUN_RAYS, 9)],
    "save": [P("M16 58 L16 78 C16 84 20 88 26 88 L74 88 C80 88 84 84 84 78 L84 58", 12),
             P("M50 12 L50 62 M32 44 L50 62 L68 44", 12)],
    "trophy": [R("M30 13 L70 13 L70 34 C70 48 61 57 50 57 C39 57 30 48 30 34 Z"),
               P("M30 21 L21 21 C17 21 15 23 15 27 C15 37 22 43 30 43 M70 21 L79 21 C83 21 85 23 85 27 C85 37 78 43 70 43", 7),
               P("M50 58 L50 74", 10),
               '<rect x="29" y="74" width="42" height="15" rx="5" fill="#000000"/>'],
    "wifi-off": [C(44, 78, 8), P(arcp(44, 78, 24, -135, -45), 10), P(arcp(44, 78, 42, -135, -45), 10),
                 P("M70 64 L86 80 M86 64 L70 80", 9)],
    "search": [C(43, 43, 27, 11), P("M63 63 L85 85", 13)],
    "list": [C(19, 24, 8), C(19, 50, 8), C(19, 76, 8), P("M38 24 L84 24 M38 50 L84 50 M38 76 L72 76", 11)],
    "question": [C(50, 50, 38, 9), P("M38 40 C38 31 44 26 51 26 C58 26 63 31 63 38 C63 47 51 47 51 57", 10), C(51, 71, 6)],
    "pause": ['<rect x="22" y="18" width="20" height="64" rx="7" fill="#000000"/>',
              '<rect x="58" y="18" width="20" height="64" rx="7" fill="#000000"/>'],
}


def sheet_new(stickers, smalls, glyphs):
    hosts = [k for k in stickers if k.startswith("host-")]
    others = [k for k in stickers if not k.startswith("host-")]

    def sized(svg, px):
        return f'<span style="display:inline-block;width:{px}px;height:{px}px;vertical-align:middle">{svg.replace("<svg ", "<svg style=\'width:100%;height:100%\' ", 1)}</span>'

    big = "".join(f'<div class="t"><div class="s">{stickers[k]}</div><b>Icon-{k}</b></div>' for k in hosts)
    rows = ""
    for bg, fg in (("#2A1466", "#fff"), ("#FFF6E6", "#150833"), ("#FFD23F", "#150833")):
        cells = "".join(f'<span style="margin-right:18px">{sized(smalls[k], 36)}{sized(smalls[k], 28)}</span>' for k in hosts)
        rows += f'<div class="row" style="background:{bg};color:{fg}">{cells}<span>IconSmall at 36 and 28</span></div>'
    line_mock = "".join(
        f'<div class="hostline">{sized(smalls["host-" + e], 36)}<span>{t}</span></div>'
        for e, t in (("smug", "Oh, you thought that was the hard one?"), ("cackle", "Skipped. Bold of you."),
                     ("gasp", "Plot twist. The imposter escaped."), ("sideeye", "Don't wait for them."),
                     ("sleepy", "Waiting for the others...")))
    st = "".join(f'<div class="t"><div class="s">{stickers[k]}</div><div class="sm">{smalls[k]}</div><b>Icon-{k}</b></div>' for k in others)
    gl = "".join(
        f'<div class="g"><span class="g44">{svg.replace("#000000", "currentColor")}</span>'
        f'<span class="g24">{svg.replace("#000000", "currentColor")}</span>'
        f'<span class="btn">{svg.replace("#000000", "currentColor")} Label</span><b>Glyph-{k}</b></div>'
        for k, svg in glyphs.items())
    return f'''<!doctype html><meta charset="utf-8"><title>Dare Daddy icons 2</title>
<style>
body{{margin:0;background:#2A1466;color:#fff;font-family:"Segoe UI",Arial,sans-serif;padding:28px;width:1340px}}
h2{{font-size:22px;margin:18px 0 10px}}
.grid{{display:flex;flex-wrap:wrap;gap:14px}}
.t{{width:200px;text-align:center}}
.s{{width:120px;height:120px;margin:0 auto;display:inline-block}}.s svg{{width:100%;height:100%}}
.sm{{width:40px;height:40px;display:inline-block;vertical-align:bottom}}.sm svg{{width:100%;height:100%}}
.t b,.g b{{display:block;font-size:13px;font-weight:600;opacity:.85;margin-top:2px}}
.row{{display:flex;align-items:center;padding:10px 16px;border-radius:16px;margin:8px 0;font-size:13px;font-weight:700}}
.hostline{{display:inline-flex;align-items:center;gap:10px;background:#3B1F8F;border-radius:18px;padding:6px 16px 6px 8px;margin:4px 8px 4px 0;font-weight:700;font-size:16px}}
.g{{width:150px;text-align:center;color:#fff}}
.g44{{display:inline-block;width:44px;height:44px;vertical-align:middle}}.g44 svg{{width:100%;height:100%}}
.g24{{display:inline-block;width:24px;height:24px;vertical-align:middle;margin-left:12px}}.g24 svg{{width:100%;height:100%}}
.btn{{display:inline-flex;align-items:center;gap:6px;margin-top:6px;padding:6px 12px;border-radius:20px;background:#FFD23F;color:#150833;font-weight:800;font-size:15px}}
.btn svg{{width:18px;height:18px}}
</style>
<h2>The Host (120px)</h2><div class="grid">{big}</div>
{rows}
<div>{line_mock}</div>
<h2>New stickers (120px, small version at 40px)</h2><div class="grid">{st}</div>
<h2>New glyphs (44px, 24px, and tinted in a button)</h2><div class="grid">{gl}</div>
'''


def render_glyph(parts):
    body = "\n    ".join(parts)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100">
  <g stroke-linejoin="round" stroke-linecap="round">
    {body}
  </g>
</svg>
'''


def write_imageset(catalog, asset, svg, template=False):
    folder = os.path.join(catalog, asset + ".imageset")
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, asset + ".svg"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(svg)
    props = '    "preserves-vector-representation" : true'
    if template:
        props += ',\n    "template-rendering-intent" : "template"'
    contents = (
        '{\n  "images" : [\n    {\n      "filename" : "' + asset + '.svg",\n'
        '      "idiom" : "universal"\n    }\n  ],\n'
        '  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  },\n'
        '  "properties" : {\n' + props + '\n  }\n}\n'
    )
    with open(os.path.join(folder, "Contents.json"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(contents)


EXISTING = ["spicy", "skull", "chaos", "fearless", "peek-dirty", "game-buzz"]


def sheet(catalog, stickers, smalls, glyphs):
    def existing(name):
        with open(os.path.join(catalog, f"Icon-{name}.imageset", f"Icon-{name}.svg"), encoding="utf-8") as fh:
            return fh.read()
    st = "".join(f'<div class="t"><div class="s">{svg}</div><div class="sm">{smalls[k]}</div><b>Icon-{k}</b></div>' for k, svg in stickers.items())
    ex = "".join(f'<div class="t"><div class="s">{existing(k)}</div><b>Icon-{k} (existing)</b></div>' for k in EXISTING)
    gl = "".join(
        f'<div class="g"><span class="g44">{svg.replace("#000000", "currentColor")}</span>'
        f'<span class="g24">{svg.replace("#000000", "currentColor")}</span>'
        f'<span class="btn">{svg.replace("#000000", "currentColor")} Label</span><b>Glyph-{k}</b></div>'
        for k, svg in glyphs.items())
    return f'''<!doctype html><meta charset="utf-8"><title>Dare Daddy icons</title>
<style>
body{{margin:0;background:#2A1466;color:#fff;font-family:"Segoe UI",Arial,sans-serif;padding:32px;width:1400px}}
h2{{font-size:24px;margin:24px 0 14px}}
.grid{{display:flex;flex-wrap:wrap;gap:18px}}
.t{{width:200px;text-align:center}}
.s{{width:120px;height:120px;margin:0 auto;display:inline-block}}.s svg{{width:100%;height:100%}}
.sm{{width:40px;height:40px;display:inline-block;vertical-align:bottom}}.sm svg{{width:100%;height:100%}}
.t b,.g b{{display:block;font-size:13px;font-weight:600;opacity:.85;margin-top:4px}}
.g{{width:150px;text-align:center;color:#fff}}
.g44{{display:inline-block;width:44px;height:44px;vertical-align:middle}}.g44 svg{{width:100%;height:100%}}
.g24{{display:inline-block;width:24px;height:24px;vertical-align:middle;margin-left:12px}}.g24 svg{{width:100%;height:100%}}
.btn{{display:inline-flex;align-items:center;gap:6px;margin-top:6px;padding:6px 12px;border-radius:20px;background:#FFD23F;color:#150833;font-weight:800;font-size:15px}}
.btn svg{{width:18px;height:18px}}
</style>
<h2>New stickers (120px, small version at 40px)</h2><div class="grid">{st}</div>
<h2>Existing stickers for comparison</h2><div class="grid">{ex}</div>
<h2>Glyphs (44px, 24px, and tinted in a button)</h2><div class="grid">{gl}</div>
'''


def main_new(catalog, sheet_path):
    """Only the Host mascot, the second sticker batch and the new glyphs."""
    stickers, smalls, glyphs = {}, {}, {}
    for name, (tilt, off, shapes) in NEW_STICKERS.items():
        stickers[name] = render(shapes, tilt, off)
        smalls[name] = render(shapes, tilt, off, border_w=3.5, with_shadow=False)
        write_imageset(catalog, "Icon-" + name, stickers[name])
        write_imageset(catalog, "IconSmall-" + name, smalls[name])
    for name, parts in NEW_GLYPHS.items():
        glyphs[name] = render_glyph(parts)
        write_imageset(catalog, "Glyph-" + name, glyphs[name], template=True)
    with open(sheet_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(sheet_new(stickers, smalls, glyphs))
    print(f"{len(stickers)} new stickers, {len(smalls)} small, {len(glyphs)} glyphs")


def main():
    catalog, sheet_path = sys.argv[1], sys.argv[2]
    if "--new" in sys.argv[3:]:
        return main_new(catalog, sheet_path)
    stickers, smalls, glyphs = {}, {}, {}
    for name, (tilt, off, shapes) in STICKERS.items():
        stickers[name] = render(shapes, tilt, off)
        smalls[name] = render(shapes, tilt, off, border_w=3.5, with_shadow=False)
        write_imageset(catalog, "Icon-" + name, stickers[name])
        write_imageset(catalog, "IconSmall-" + name, smalls[name])
    for name, parts in GLYPHS.items():
        glyphs[name] = render_glyph(parts)
        write_imageset(catalog, "Glyph-" + name, glyphs[name], template=True)
    with open(sheet_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(sheet(catalog, stickers, smalls, glyphs))
    print(f"{len(stickers)} stickers, {len(smalls)} small, {len(glyphs)} glyphs")


if __name__ == "__main__":
    main()
