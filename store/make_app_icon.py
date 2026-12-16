"""Draws app icon options for Dare Daddy in the same sticker style as the in-app icons.

Usage: python store/make_app_icon.py <output folder>

Writes one 1024 x 1024 SVG per option (square, no transparency, as the App Store wants)
and options.html, a sheet that shows each one large and at home-screen size.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_icons import ICONS, INK, RED, YELLOW, WHITE, fill, line, detail, render  # noqa: E402

PURPLE = "#5B21E6"
LOGO_PINK = "#FFB3D9"

# A chunky letter D with devil horns: the name and the attitude in one shape.
HORNED_D = (-4, [
    fill('<path d="M27 26 L14 0 L50 17 Z"/>', RED),
    fill('<path d="M60 17 L92 1 L95 32 Z"/>', RED),
    fill('<path d="M26 16 L62 16 C92 16 106 38 106 62 C106 86 92 108 62 108 L26 108 Z"/>', PURPLE),
    fill('<path d="M54 42 L62 42 C72 42 78 51 78 62 C78 73 72 82 62 82 L54 82 Z"/>', LOGO_PINK),
    detail('<path d="M36 28 L36 94" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.35),
])

# The devil from the Daredevil award, with a wider grin for the icon.
DEVIL = (-5, [
    fill('<path d="M28 44 L12 4 L50 26 Z"/>', RED),
    fill('<path d="M92 44 L108 4 L70 26 Z"/>', RED),
    fill('<circle cx="60" cy="66" r="44"/>', RED),
    line('<path d="M32 46 L52 55"/>', 5.5),
    line('<path d="M88 46 L68 55"/>', 5.5),
    detail('<ellipse cx="44" cy="64" rx="6.5" ry="8.5"/>', INK),
    detail('<ellipse cx="76" cy="64" rx="6.5" ry="8.5"/>', INK),
    fill('<path d="M34 78 C46 100 74 100 86 78 Z"/>', WHITE),
    detail('<path d="M30 52 C32 40 40 32 50 30" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>', None, 0.4),
])

# name, title, background, second color, sticker
OPTIONS = [
    ("devil", "The Devil", "#5B21E6", "#FF9ED2", DEVIL),
    ("horned-d", "The Horned D", "#FF9ED2", "#FFD23F", HORNED_D),
    ("flame", "The Flame", "#FFD23F", "#FF8A3D", ICONS["party"]),
    ("bomb", "The Time Bomb", "#FF2D6F", "#FFD23F", ICONS["chaos"]),
]


def icon_svg(background, second, sticker):
    tilt, shapes = sticker
    art = render(shapes, tilt, border_w=6)
    # Drop the outer <svg> wrapper's size so it can be placed and scaled inside the icon.
    art = art.replace('width="148" height="148"', 'x="92" y="92" width="840" height="840"', 1)
    dots = []
    step = 64
    for row in range(0, 34):
        y = row * step / 2
        offset = 0 if row % 2 == 0 else step / 2
        for col in range(0, 18):
            dots.append(f'<circle cx="{col * step + offset:.0f}" cy="{y:.0f}" r="5"/>')
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <rect width="1024" height="1024" fill="{background}"/>
  <circle cx="170" cy="140" r="470" fill="{second}"/>
  <circle cx="980" cy="1010" r="250" fill="{second}" opacity="0.45"/>
  <g fill="{INK}" opacity="0.07">{"".join(dots)}</g>
  {art}
</svg>
'''


def sheet(names):
    big = "".join(
        f'<figure><img class="big" src="{name}.svg"><figcaption>{index + 1}. {title}</figcaption></figure>'
        for index, (name, title) in enumerate(names)
    )
    small = "".join(
        f'<figure><img class="small" src="{name}.svg"><figcaption class="app">Dare Daddy</figcaption></figure>'
        for name, _ in names
    )
    return f'''<!doctype html>
<meta charset="utf-8">
<style>
  body {{ margin: 0; padding: 36px 40px; background: #14072F; color: #fff; font: 700 20px system-ui, sans-serif; width: 1280px; }}
  h1 {{ font-size: 26px; margin: 0 0 22px; }}
  .row {{ display: flex; gap: 32px; }}
  figure {{ margin: 0; text-align: center; }}
  .big {{ width: 290px; height: 290px; border-radius: 22.4%; display: block; }}
  figcaption {{ margin-top: 14px; }}
  .home {{ margin-top: 34px; padding: 26px 34px; border-radius: 28px; display: flex; gap: 46px; align-items: flex-start;
           background: linear-gradient(135deg, #1e3a5f, #0b1b2e 60%, #2b1a3f); width: fit-content; }}
  .small {{ width: 76px; height: 76px; border-radius: 22.4%; display: block; margin: 0 auto; }}
  .app {{ font: 500 13px system-ui, sans-serif; margin-top: 7px; }}
  .note {{ font: 500 15px system-ui, sans-serif; opacity: 0.7; margin: 30px 0 12px; }}
</style>
<h1>Dare Daddy app icon options</h1>
<div class="row">{big}</div>
<p class="note">At home-screen size:</p>
<div class="home">{small}</div>
'''


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    names = []
    for name, title, background, second, sticker in OPTIONS:
        with open(os.path.join(out, f"{name}.svg"), "w", encoding="utf-8", newline="\n") as f:
            f.write(icon_svg(background, second, sticker))
        names.append((name, title))
    with open(os.path.join(out, "options.html"), "w", encoding="utf-8", newline="\n") as f:
        f.write(sheet(names))
    print(f"{len(names)} icon options written to {out}")


if __name__ == "__main__":
    main()
