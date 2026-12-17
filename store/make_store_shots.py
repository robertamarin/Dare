"""Builds the App Store screenshots in the app's own look: a flat game colour with blobs, a sticker,
a short headline in the rounded type, and the screenshot in a sticker-style frame.

usage: python store/make_store_shots.py <iphone shots> <ipad shots> <output folder> [only-slide-number]

Each slide names one screenshot. A slide whose screenshot is missing is skipped with a note.
Renders with headless Chrome, so what you see is HTML and CSS.
"""
import os
import pathlib
import subprocess
import sys
import tempfile

CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "Dare" / "Assets.xcassets"
FONT = pathlib.Path("C:/Windows/Fonts/ARLRDBD.TTF")
INK = "#24104F"

# (screenshot name without its number, kicker, headline lines, colour, blob colour, sticker, tilt in degrees)
SLIDES = [
    ("home-players", "ALL FREE", ["Every party game.", "One app."], "#7A3CFF", "#FF5CA8", "Icon-host-smug", -3),
    ("blend-card", "IMPOSTER", ["Everyone knows the word.", "Except one of you."], "#0D9488", "#A3E635", "Icon-game-blend", 3),
    ("kings-card", "5 CARD GAMES", ["The phone", "is the deck."], "#B91C1C", "#FACC15", "Icon-game-kings", -3),
    ("derby-race", "HORSE RACE", ["Back a horse.", "Scream at the screen."], "#9A3412", "#A7F3D0", "Icon-game-derby", 3),
    ("blend-punishment", "THE STAKES", ["Loser does", "the punishment."], "#DC2626", "#FBBF24", "Icon-shame", -3),
    ("peek-word", "4HEAD", ["Phone on your forehead.", "Guess the word."], "#CA8A04", "#22C55E", "Icon-game-peek", 3),
    ("doodle-reveal", "SKETCHY", ["Draw it. Guess it.", "Watch it fall apart."], "#C026D3", "#7A3CFF", "Icon-game-doodle", -3),
    ("spoons-hand", "SPOONS", ["Four of a kind?", "Grab a spoon."], "#2563EB", "#F9A8D4", "Icon-game-spoons", 3),
    ("punch-vote", "FILL IN THE BLANK", ["Funniest answer", "wins the round."], "#4F46E5", "#38BDF8", "Icon-game-punch", -3),
    ("game-first-card", "1,800 DARES", ["Do the dare or", "take the strike."], "#EA580C", "#FBBF24", "Icon-host-cackle", 3),
]

SIZES = {
    "iphone-6.9": (1320, 2868, "iphone"),
    "iphone-6.3": (1206, 2622, "iphone"),
    "ipad": (2064, 2752, "ipad"),
}


def find_shot(folder, name):
    """The walkthrough numbers its pictures, and the numbers move. Match on the name."""
    for file in sorted(os.listdir(folder)):
        stem = file.rsplit(".", 1)[0]
        if file.endswith(".png") and stem.split("-", 1)[-1] == name:
            return pathlib.Path(folder) / file
    return None


def sticker(name):
    folder = ASSETS / (name + ".imageset")
    if not folder.is_dir():
        return None
    for file in sorted(os.listdir(folder)):
        if file.endswith((".svg", ".png")):
            return folder / file
    return None


def page(shot, kicker, lines, colour, blob, art, tilt, width, height, kind):
    u = width / 100.0
    phone = kind == "iphone"
    frame_w = (74 if phone else 78) * u
    radius = (9.5 if phone else 3.2) * u
    bezel = (1.5 if phone else 1.1) * u
    art_tag = ""
    if art is not None:
        side = "right" if tilt < 0 else "left"
        art_tag = (
            f'<img class="art" src="{art.as_uri()}" style="{side}:{(1.5 if phone else 4) * u}px;'
            f'transform:rotate({-tilt * 3}deg)">'
        )
    head = "".join(f"<div><span>{line}</span></div>" for line in lines)
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Round; src: url("{FONT.as_uri()}"); }}
html, body {{ margin: 0; width: {width}px; height: {height}px; overflow: hidden; }}
body {{ background: {colour}; font-family: Round, "Arial Rounded MT Bold", sans-serif; position: relative; }}
.dots {{ position: absolute; inset: 0; opacity: .10;
  background-image: radial-gradient(#fff {0.22 * u}px, transparent {0.26 * u}px);
  background-size: {3.2 * u}px {3.2 * u}px; }}
.blob {{ position: absolute; border-radius: 50%; background: {blob}; }}
.b1 {{ width: {96 * u}px; height: {96 * u}px; right: {-34 * u}px; top: {(40 if phone else 22) * u}px; opacity: .95; }}
.b2 {{ width: {62 * u}px; height: {62 * u}px; left: {-26 * u}px; bottom: {-14 * u}px; opacity: .55; }}
.top {{ position: absolute; left: 0; right: 0; top: {(7.2 if phone else 4.2) * u}px; text-align: center; }}
.kicker {{ display: inline-block; background: #fff; color: {INK}; border: {0.55 * u}px solid {INK};
  border-radius: {5 * u}px; padding: {0.9 * u}px {3 * u}px {0.75 * u}px; font-size: {(3.5 if phone else 2.3) * u}px;
  letter-spacing: {0.22 * u}px; box-shadow: 0 {0.7 * u}px 0 {INK}; }}
.head span {{ display: inline-block; }}
.head {{ margin-top: {(2.6 if phone else 1.6) * u}px; color: #fff; line-height: 1.08; white-space: nowrap;
  font-size: {(9.0 if phone else 6.0) * u}px; -webkit-text-stroke: {0.22 * u}px #fff; paint-order: stroke fill;
  text-shadow: 0 {0.75 * u}px 0 {INK}, {0.35 * u}px 0 0 {INK}, {-0.35 * u}px 0 0 {INK}, 0 {-0.3 * u}px 0 {INK}; }}
.frame {{ position: absolute; left: 50%; top: {(45 if phone else 28.5) * u}px; width: {frame_w}px;
  margin-left: {-frame_w / 2}px; transform: rotate({tilt}deg); transform-origin: 50% 30%;
  border: {bezel}px solid {INK}; border-radius: {radius + bezel}px; background: {INK}; overflow: hidden;
  box-shadow: 0 {2.6 * u}px 0 rgba(20, 8, 50, .45); }}
.frame img {{ display: block; width: 100%; border-radius: {radius}px; }}
.art {{ position: absolute; top: {(35.5 if phone else 21.5) * u}px; width: {(24 if phone else 15) * u}px;
  filter: drop-shadow(0 {0.8 * u}px 0 rgba(20, 8, 50, .45)); z-index: 3; }}
</style></head><body>
<div class="blob b1"></div><div class="blob b2"></div><div class="dots"></div>
<div class="top"><span class="kicker">{kicker}</span><div class="head" id="head">{head}</div></div>
<div class="frame"><img src="{shot.as_uri()}"></div>
{art_tag}
<script>
// Shrink the headline until its widest line fits.
var head = document.getElementById('head'), size = parseFloat(getComputedStyle(head).fontSize);
function widest() {{ var w = 0; head.querySelectorAll('span').forEach(function (s) {{ w = Math.max(w, s.offsetWidth); }}); return w; }}
while (widest() > {width * 0.88} && size > 20) {{ size -= 2; head.style.fontSize = size + 'px'; }}
</script></body></html>"""


def render(html, out, width, height):
    tmp = tempfile.NamedTemporaryFile("w", suffix=".html", delete=False, encoding="utf-8")
    tmp.write(html)
    tmp.close()
    subprocess.run(
        [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
         "--allow-file-access-from-files", "--virtual-time-budget=3000",
         f"--window-size={width},{height}", f"--screenshot={out}", pathlib.Path(tmp.name).as_uri()],
        check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180,
    )
    os.unlink(tmp.name)


def main():
    iphone_dir, ipad_dir, out_dir = sys.argv[1], sys.argv[2], sys.argv[3]
    only = int(sys.argv[4]) if len(sys.argv) > 4 else None
    for folder, (width, height, kind) in SIZES.items():
        source = iphone_dir if kind == "iphone" else ipad_dir
        target_dir = os.path.join(out_dir, folder)
        os.makedirs(target_dir, exist_ok=True)
        for number, (name, kicker, lines, colour, blob, art, tilt) in enumerate(SLIDES, start=1):
            if only is not None and number != only:
                continue
            shot = find_shot(source, name) if os.path.isdir(source) else None
            if shot is None:
                print("missing", folder, name)
                continue
            out = os.path.abspath(os.path.join(target_dir, "%02d-%s.png" % (number, name)))
            render(page(shot, kicker, lines, colour, blob, sticker(art), tilt, width, height, kind), out, width, height)
            print(out)


main()
