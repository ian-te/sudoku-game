#!/usr/bin/env python3
"""The App Store screenshots: each raw screenshot of the game in a device frame on a
coloured card, with a headline and a line under it.

    python3 tools/store/frame.py <raw dir>

<raw dir> holds p_<lang>_<n>_<name>.png (iPhone, 1206x2622) and t_... (iPad,
2048x2732), as tools/store/shots.sh makes them. Writes docs/store/screenshots/ and
docs/store/screenshots-ipad/ (what the App Store gets) and the small copies for the
website in site/static/shots/. The texts are below, per language.
"""
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
FONT = os.path.join(ROOT, "assets", "fonts", "Nunito.ttf")
## store language -> (the language of the game in the screenshot, the language of the texts)
SETS = {"en-US": ("en", "en"), "en-GB": ("en", "en"), "es-MX": ("en", "es"), "ru": ("ru", "ru")}

TEXT = {
    1: {"en": ("Sudoku with no ads", "No purchases, no account"),
        "es": ("Sudoku sin anuncios", "Sin compras ni cuenta"),
        "ru": ("Судоку без рекламы", "Без покупок и аккаунта")},
    2: {"en": ("Hints explain the move", "Where to look first, then why"),
        "es": ("Las pistas explican la jugada", "Primero dónde mirar, luego por qué"),
        "ru": ("Подсказка объясняет ход", "Сначала куда смотреть, потом почему")},
    3: {"en": ("1200 levels, all open", "Four difficulties, 300 in each"),
        "es": ("1200 niveles, todos abiertos", "Cuatro dificultades, 300 en cada una"),
        "ru": ("1200 уровней, все открыты", "Четыре сложности, по 300 в каждой")},
    4: {"en": ("Lessons if you are new", "From the rules to the X-Wing"),
        "es": ("Lecciones para empezar", "De las reglas al X-Wing"),
        "ru": ("Уроки для новичков", "От правил до X-Wing")},
    5: {"en": ("Notes that tidy themselves", "And a dark theme for the evening"),
        "es": ("Notas que se ordenan solas", "Y un tema oscuro para la noche"),
        "ru": ("Заметки убираются сами", "И тёмная тема на вечер")},
    6: {"en": ("Or plain black and white", "Light and dark, like the pastel look"),
        "es": ("O sobrio, en blanco y negro", "Claro y oscuro, como el estilo pastel"),
        "ru": ("Или строго, чёрно-белое", "Светлое и тёмное, как и пастельное")},
}
# card: top colour, bottom colour, headline, line under it, decoration tiles
CARD = {
    1: ("#f9b3c4", "#ee6d8d", "#ffffff", "#fff1f4", "#ffffff"),
    2: ("#b9ecdf", "#7fd3bd", "#17463a", "#2a6658", "#ffffff"),
    3: ("#f9b3c4", "#ee6d8d", "#ffffff", "#fff1f4", "#ffffff"),
    4: ("#b9ecdf", "#7fd3bd", "#17463a", "#2a6658", "#ffffff"),
    5: ("#5a3f68", "#2c1f35", "#ffffff", "#d9c6e2", "#c3a6ff"),
    6: ("#efede9", "#cfccc5", "#2a2927", "#5f5c57", "#ffffff"),
}
BEZEL = "#1c1620"


def font(size: int, weight: int) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(FONT, size)
    f.set_variation_by_axes([weight])
    return f


def gradient(w: int, h: int, top: str, bottom: str) -> Image.Image:
    a = Image.new("RGB", (w, h), top)
    b = Image.new("RGB", (w, h), bottom)
    mask = Image.linear_gradient("L").resize((w, h))
    return Image.composite(b, a, mask)


def fit(draw: ImageDraw.ImageDraw, text: str, width: int, size: int, weight: int):
    """The text on one or two lines, at the largest size up to `size` that fits."""
    while True:
        f = font(size, weight)
        if draw.textlength(text, font=f) <= width:
            return [text], f
        words = text.split(" ")
        best = None
        for k in range(1, len(words)):
            a, b = " ".join(words[:k]), " ".join(words[k:])
            wide = max(draw.textlength(a, font=f), draw.textlength(b, font=f))
            if wide <= width and (best is None or wide < best[0]):
                best = (wide, [a, b])
        if best:
            return best[1], f
        size -= 4


def card(raw: Image.Image, n: int, lang: str, tablet: bool) -> Image.Image:
    w, h = raw.size
    u = w / 1206.0 if not tablet else w / 1500.0   # the unit sizes are drawn in
    top, bottom, c_head, c_sub, c_tile = CARD[n]
    img = gradient(w, h, top, bottom).convert("RGBA")

    # a few of the icon's tiles, faint, behind everything
    deco = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    t = int(150 * u)
    for x, y, alpha in ((-0.35, 0.6, 46), (0.75, -0.3, 40), (1.9, 0.5, 30), (6.6, -0.25, 40), (7.5, 0.85, 46), (5.6, 0.95, 26)):
        px, py = int(x * t * 1.12 * (w / (8.2 * t * 1.12)) * 1.0), int(y * t * 1.12)
        d.rounded_rectangle([px, py, px + t, py + t], radius=int(t * 0.24), fill=c_tile + "%02x" % alpha)
    img.alpha_composite(deco)

    draw = ImageDraw.Draw(img)
    head, sub = TEXT[n][lang]
    margin = int(80 * u)
    lines, f_head = fit(draw, head, w - 2 * margin, int(118 * u), 900)
    y = int(150 * u) if len(lines) == 2 else int(200 * u)
    for line in lines:
        draw.text((w / 2, y), line, font=f_head, fill=c_head, anchor="ma")
        y += int(f_head.size * 1.12)
    sub_lines, f_sub = fit(draw, sub, w - 2 * margin, int(58 * u), 700)
    y += int(22 * u)
    for line in sub_lines:
        draw.text((w / 2, y), line, font=f_sub, fill=c_sub, anchor="ma")
        y += int(f_sub.size * 1.2)

    # the device: as large as fits under the text
    bez = int(26 * u)
    dev_top = int(590 * u)
    room = h - dev_top - int(70 * u) - 2 * bez
    k = min(room / h, (w - 2 * int(110 * u) - 2 * bez) / w)
    sw, sh = int(w * k), int(h * k)
    shot = raw.convert("RGB").resize((sw, sh), Image.LANCZOS)
    r_out = int((118 if not tablet else 74) * u)
    dw, dh = sw + 2 * bez, sh + 2 * bez
    dx, dy = (w - dw) // 2, dev_top
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([dx, dy + int(24 * u), dx + dw, dy + dh + int(24 * u)], radius=r_out, fill=(30, 10, 30, 110))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(int(34 * u))))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle([dx, dy, dx + dw, dy + dh], radius=r_out, fill=BEZEL)
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw, sh], radius=r_out - bez, fill=255)
    img.paste(shot, (dx + bez, dy + bez), mask)
    return img.convert("RGB")


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    raw_dir = sys.argv[1]
    made = 0
    for dev, folder in (("p", "screenshots"), ("t", "screenshots-ipad")):
        for loc, (shot_lang, lang) in SETS.items():
            out = os.path.join(ROOT, "docs", "store", folder, loc)
            os.makedirs(out, exist_ok=True)
            for old in glob.glob(os.path.join(out, "*.jpg")):
                os.remove(old)
            for path in sorted(glob.glob(os.path.join(raw_dir, f"{dev}_{shot_lang}_*.png"))):
                n, name = os.path.basename(path)[len(dev) + len(shot_lang) + 2:-4].split("_", 1)
                img = card(Image.open(path), int(n), lang, dev == "t")
                img.save(os.path.join(out, f"{n}_{name}.jpg"), quality=92)
                made += 1
                if dev == "p" and loc in ("en-US", "ru"):
                    web = os.path.join(ROOT, "site", "static", "shots")
                    os.makedirs(web, exist_ok=True)
                    img.resize((540, 1174), Image.LANCZOS).save(os.path.join(web, f"{lang}_{n}.webp"), quality=84)
    print(f"{made} screenshots framed")


if __name__ == "__main__":
    main()
