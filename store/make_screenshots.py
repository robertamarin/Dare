"""Builds App Store screenshots: a headline over a framed screenshot on a deck-coloured background.

usage: python store/make_screenshots.py <source folder> <output folder> <width> <height>
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SLIDES = [
    ("40-home-top", ["Every party game.", "One free app."], ("#FF2D6F", "#FF8A3D")),
    ("48-blend-card", ["Everyone knows the word.", "Except the Imposter."], ("#16A34A", "#0D9488")),
    ("53-blend-punishment", ["Set the stakes.", "Film the loser."], ("#DC2626", "#F59E0B")),
    ("36-peek-word", ["Phone on your forehead.", "Guess the word."], ("#EAB308", "#16A34A")),
    ("65-punch-vote", ["Funniest answer", "wins the round."], ("#7A3CFF", "#3B82F6")),
    ("73-doodle-reveal", ["Draw it. Guess it.", "Watch it fall apart."], ("#D946EF", "#7A3CFF")),
    ("09-game-first-card", ["Do the dare or", "take the strike."], ("#EA580C", "#FBBF24")),
    ("25-likely-card", ["Most Likely To.", "Everybody points."], ("#3B82F6", "#06B6D4")),
]

FONT = "C:/Windows/Fonts/seguibl.ttf"


def rgb(hex_color):
    h = hex_color.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def gradient(size, top, bottom):
    w, h = size
    a, b = rgb(top), rgb(bottom)
    column = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / (h - 1)
        column.putpixel((0, y), tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3)))
    return column.resize((w, h))


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return mask


def build(source, lines, colors, size):
    W, H = size
    canvas = gradient(size, *colors).convert("RGBA")
    shot = Image.open(source).convert("RGB")

    # The framed screenshot takes the lower part of the picture.
    head = round(H * 0.215)
    bottom_gap = round(H * 0.035)
    bezel = round(W * 0.012)
    shot_h = H - head - bottom_gap - 2 * bezel
    shot_w = round(shot.width * shot_h / shot.height)
    max_w = round(W * 0.80)
    if shot_w > max_w:
        shot_w = max_w
        shot_h = round(shot.height * shot_w / shot.width)
    shot = shot.resize((shot_w, shot_h), Image.LANCZOS)
    # Phones have rounder corners than tablets.
    radius = round(shot_w * (0.085 if shot.height > shot.width * 1.6 else 0.035))

    frame_w, frame_h = shot_w + 2 * bezel, shot_h + 2 * bezel
    fx = (W - frame_w) // 2
    fy = H - bottom_gap - frame_h

    shadow = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [fx, fy + round(H * 0.012), fx + frame_w, fy + frame_h + round(H * 0.012)],
        radius=radius + bezel, fill=(0, 0, 0, 120))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(round(W * 0.03))))

    frame = Image.new("RGBA", (frame_w, frame_h), (10, 10, 16, 255))
    canvas.paste(frame, (fx, fy), rounded_mask((frame_w, frame_h), radius + bezel))
    canvas.paste(shot, (fx + bezel, fy + bezel), rounded_mask((shot_w, shot_h), radius))

    # Headline, as large as fits the width.
    draw = ImageDraw.Draw(canvas)
    font_size = round(W * 0.105)
    while True:
        font = ImageFont.truetype(FONT, font_size)
        widest = max(draw.textlength(line, font=font) for line in lines)
        if widest <= W * 0.88:
            break
        font_size -= 2
    line_h = round(font_size * 1.12)
    block = line_h * len(lines)
    y = (fy - block) // 2 + round(H * 0.006)
    for line in lines:
        x = (W - draw.textlength(line, font=font)) / 2
        draw.text((x + 3, y + 5), line, font=font, fill=(0, 0, 0, 60))
        draw.text((x, y), line, font=font, fill=(255, 255, 255, 255))
        y += line_h
    return canvas.convert("RGB")


def main():
    source_dir, out_dir, w, h = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    os.makedirs(out_dir, exist_ok=True)
    for number, (name, lines, colors) in enumerate(SLIDES, start=1):
        source = os.path.join(source_dir, name + ".png")
        if not os.path.exists(source):
            print("missing", source)
            continue
        picture = build(source, lines, colors, (w, h))
        target = os.path.join(out_dir, "%d-%s.png" % (number, name.split("-", 1)[1]))
        picture.save(target, optimize=True)
        print(target, picture.size, os.path.getsize(target) // 1024, "KB")


main()
