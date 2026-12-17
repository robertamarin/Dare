"""Render sticker SVGs on the app background so you can look at them.

    python -I store/art/render_svg.py OUT.png a.svg b.svg ...

Each SVG is shown big (220 px), medium (96 px) and small (40 px), the sizes it is used at in the app.
"""
import os, subprocess, sys, tempfile, pathlib

CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"

def main():
    out = os.path.abspath(sys.argv[1])
    svgs = [os.path.abspath(p) for p in sys.argv[2:]]
    cells = []
    for p in svgs:
        uri = pathlib.Path(p).as_uri()
        name = os.path.basename(p)
        cells.append(
            '<div class="cell"><div class="row">'
            f'<img src="{uri}" width="220" height="220">'
            f'<img src="{uri}" width="96" height="96">'
            f'<img src="{uri}" width="40" height="40">'
            f'</div><p>{name}</p></div>'
        )
    html = (
        '<html><body style="margin:0;background:#24105A;font-family:Arial;color:#fff">'
        '<style>.cell{display:inline-block;margin:14px;padding:10px;border:1px dashed #6b55b5;border-radius:12px}'
        '.row{display:flex;align-items:flex-end;gap:14px}p{margin:6px 0 0;font-size:13px}</style>'
        + "".join(cells) + "</body></html>"
    )
    tmp = tempfile.NamedTemporaryFile("w", suffix=".html", delete=False, encoding="utf-8")
    tmp.write(html)
    tmp.close()
    cols = min(3, max(1, len(svgs)))
    rows = (len(svgs) + cols - 1) // cols
    width, height = cols * 440 + 30, rows * 300 + 30
    subprocess.run(
        [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
         f"--window-size={width},{height}", f"--screenshot={out}", pathlib.Path(tmp.name).as_uri()],
        check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120,
    )
    os.unlink(tmp.name)
    print("wrote", out, f"{width}x{height}")

if __name__ == "__main__":
    main()
