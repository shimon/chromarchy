#!/usr/bin/env python3
"""Generate the Chromarchy logo SVGs from bitmap letterforms on a 15-unit grid.

An original block wordmark in the spirit of Omarchy's chunky, stepped-corner style
(not Omarchy's artwork). Usage:
  python3 tools/make-logo.py <outdir>          the SVGs (default site/static)
  python3 tools/make-logo.py --boot [outdir]   the firmware boot logo (default fixes/boot-logo)
"""
import gzip
import struct
import sys
from pathlib import Path

U = 15  # grid unit
H = 14  # cap height in cells
S = 3   # stroke in cells


def blank(w):
    return [[0] * w for _ in range(H)]


def fill(g, x0, y0, x1, y1, v=1):  # inclusive-exclusive
    for y in range(y0, y1):
        for x in range(x0, x1):
            g[y][x] = v


def chamfer(g, corners):
    w = len(g[0])
    for c in corners:
        cells = {"tl": [(0, 0), (1, 0), (0, 1)], "tr": [(w - 1, 0), (w - 2, 0), (w - 1, 1)],
                 "bl": [(0, H - 1), (1, H - 1), (0, H - 2)], "br": [(w - 1, H - 1), (w - 2, H - 1), (w - 1, H - 2)]}[c]
        for x, y in cells:
            g[y][x] = 0


def letter(ch):
    if ch == "c":
        g = blank(8); fill(g, 0, 0, 8, H); fill(g, S, S, 8, H - S, 0); chamfer(g, ["tl", "tr", "bl", "br"])
    elif ch == "h":
        g = blank(8); fill(g, 0, 0, S, H); fill(g, 0, 5, 8, 5 + S); fill(g, 8 - S, 5, 8, H)
        chamfer(g, ["tl"]); g[5][7] = 0; g[5][6] = 0; g[6][7] = 0
    elif ch == "r":
        g = blank(8); fill(g, 0, 0, S, H); fill(g, 0, 0, 8, S); fill(g, 8 - S, 0, 8, 6); chamfer(g, ["tl", "tr"])
    elif ch == "o":
        g = blank(8); fill(g, 0, 0, 8, H); fill(g, S, S, 8 - S, H - S, 0); chamfer(g, ["tl", "tr", "bl", "br"])
    elif ch == "m":
        g = blank(13); fill(g, 0, 0, 13, S)
        for x in (0, 5, 10):
            fill(g, x, 0, x + S, H)
        chamfer(g, ["tl", "tr"])
    elif ch == "a":
        g = blank(8); fill(g, 0, 0, 8, H); fill(g, S, S, 8 - S, 6, 0); fill(g, S, 6 + S, 8 - S, H, 0)
        chamfer(g, ["tl", "tr"])
    elif ch == "y":
        g = blank(8); fill(g, 0, 0, S, 8); fill(g, 0, 6, 8, 6 + S); fill(g, 8 - S, 0, 8, H); fill(g, 0, H - S, 8, H)
        chamfer(g, ["bl", "br"]); g[8][0] = 0; g[8][1] = 0; g[7][0] = 0
    else:
        raise ValueError(ch)
    return g


def compose(parts, gap=2):
    width = sum(len(p[0]) for p in parts) + gap * (len(parts) - 1)
    g = blank(width)
    x = 0
    for p in parts:
        for y in range(H):
            for i, v in enumerate(p[y]):
                if v:
                    g[y][x + i] = 1
        x += len(p[0]) + gap
    return g


def outline(g, ox=0, oy=0):
    """Trace the union of filled cells into closed loops (clockwise outer, holes reversed)."""
    h, w = len(g), len(g[0])
    on = lambda x, y: 0 <= x < w and 0 <= y < h and g[y][x]
    edges = {}
    for y in range(h):
        for x in range(w):
            if not on(x, y):
                continue
            if not on(x, y - 1): edges[(x, y)] = (x + 1, y)
            if not on(x + 1, y): edges[(x + 1, y)] = (x + 1, y + 1) if (x + 1, y) not in edges else edges[(x + 1, y)]
            if not on(x, y + 1): edges.setdefault((x + 1, y + 1), (x, y + 1))
            if not on(x - 1, y): edges.setdefault((x, y + 1), (x, y))
    # rebuild robustly as a multimap
    em = {}
    for y in range(h):
        for x in range(w):
            if not on(x, y):
                continue
            if not on(x, y - 1): em.setdefault((x, y), []).append((x + 1, y))
            if not on(x + 1, y): em.setdefault((x + 1, y), []).append((x + 1, y + 1))
            if not on(x, y + 1): em.setdefault((x + 1, y + 1), []).append((x, y + 1))
            if not on(x - 1, y): em.setdefault((x, y + 1), []).append((x, y))
    paths = []
    while em:
        start = next(iter(em))
        pts = [start]
        cur = start
        while True:
            nxt = em[cur].pop()
            if not em[cur]:
                del em[cur]
            if nxt == start:
                break
            pts.append(nxt)
            cur = nxt
        # drop collinear points
        simp = [p for i, p in enumerate(pts)
                if not ((pts[i - 1][0] == p[0] == pts[(i + 1) % len(pts)][0]) or
                        (pts[i - 1][1] == p[1] == pts[(i + 1) % len(pts)][1]))]
        paths.append("M" + " ".join(f"{(x + ox) * U} {(y + oy) * U}" for x, y in simp) + "Z")
    return "".join(paths)


def svg(w, h, body, label):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" '
            f'role="img" aria-label="{label}">{body}</svg>\n')


def mark_cells():
    """The mark: a block C with a terminal cursor in its mouth."""
    c = blank(14); fill(c, 0, 0, 14, H); fill(c, S, S, 14, H - S, 0); chamfer(c, ["tl", "tr", "bl", "br"])
    cur = blank(14); fill(cur, 9, 5, 13, 9)
    return c, cur


# Pixels per cell for small (1366x768), medium (1920x1080) and large (2560x1600) panels.
BOOT_SCALES = (5, 7, 10)


def boot_grid():
    """Mark above wordmark as a grid of RGB cells on black, the firmware's own background."""
    word = compose([letter(c) for c in "chromarchy"])
    c, cur = mark_cells()
    w, gap = len(word[0]), 8
    g = [[(0, 0, 0)] * w for _ in range(2 * H + gap + H)]
    left = (w - 28) // 2
    for y in range(2 * H):
        for x in range(28):
            if c[y // 2][x // 2]:
                g[y][left + x] = (0xc8, 0xcd, 0xe8)
            elif cur[y // 2][x // 2]:
                g[y][left + x] = (0x7a, 0xa2, 0xf7)
    for y in range(H):
        for x in range(w):
            if word[y][x]:
                g[2 * H + gap + y][x] = (0xe6, 0xe9, 0xff)
    return g


def bmp(grid, scale):
    """Uncompressed 24-bit BMP with the 40-byte header, the form edk2's decoder documents."""
    w, h = len(grid[0]) * scale, len(grid) * scale
    pad = b"\0" * (-w * 3 % 4)
    data = b"".join((b"".join(bytes((b, g, r)) * scale for r, g, b in row) + pad) * scale for row in reversed(grid))
    return (struct.pack("<2sIHHI", b"BM", 54 + len(data), 0, 0, 54)
            + struct.pack("<IiiHHIIiiII", 40, w, h, 1, 24, 0, len(data), 2835, 2835, 0, 0) + data)


def boot(out):
    out = Path(out); out.mkdir(parents=True, exist_ok=True)
    grid = boot_grid()
    for scale in BOOT_SCALES:
        name = f"logo-{len(grid[0]) * scale}x{len(grid) * scale}.bmp.gz"
        (out / name).write_bytes(gzip.compress(bmp(grid, scale), 9, mtime=0))


def main(out):
    out = Path(out); out.mkdir(parents=True, exist_ok=True)
    word = compose([letter(c) for c in "chromarchy"])
    ww = len(word[0])
    d = outline(word)
    (out / "chromarchy-wordmark.svg").write_text(
        svg(ww * U, H * U, f'<path fill="currentColor" fill-rule="evenodd" d="{d}"/>', "Chromarchy"))

    c, cur = mark_cells()
    mark_c, mark_cur = outline(c, 1, 1), outline(cur, 1, 1)
    m = 16 * U
    mark = (f'<path fill="currentColor" fill-rule="evenodd" d="{mark_c}"/>'
            f'<path fill="#7aa2f7" d="{mark_cur}"/>')
    (out / "chromarchy-mark.svg").write_text(svg(m, m, mark, "Chromarchy"))
    fav = (f'<rect width="{m}" height="{m}" rx="{2 * U}" fill="#1a1b26"/>'
           f'<path fill="#c8cde8" fill-rule="evenodd" d="{mark_c}"/><path fill="#7aa2f7" d="{mark_cur}"/>')
    (out / "favicon.svg").write_text(svg(m, m, fav, "Chromarchy"))

    # Lockup: mark + wordmark, light-on-dark, for README and social
    gap = 3
    lw = (16 + gap + ww + 2) * U
    lock = (f'<rect width="{lw}" height="{m}" fill="#1a1b26"/>'
            f'<path fill="#c8cde8" fill-rule="evenodd" d="{mark_c}"/><path fill="#7aa2f7" d="{mark_cur}"/>'
            f'<path fill="#e6e9ff" fill-rule="evenodd" d="{outline(word, 16 + gap, 1)}"/>')
    (out / "chromarchy-lockup.svg").write_text(svg(lw, m, lock, "Chromarchy"))


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["--boot"]:
        boot(args[1] if len(args) > 1 else "fixes/boot-logo")
    else:
        main(args[0] if args else "site/static")
