#!/usr/bin/env python3
"""Build the game's microsite: a home page, support and the privacy policy, one
copy per language, from the templates in templates/ and the strings in strings/.

    python3 site/build.py <out dir>

English pages live at /, /support/, /privacy/; Russian ones under /ru/. Every page
links to its twin in the other language, and on a first visit a page whose language
the browser does not prefer moves to the twin that it does.

Templates take {{KEY}} for a string from strings/<lang>.po and {{@name}} for a value
the build fills in (paths, the language, the support address). Strings may hold
{{@...}} values and a little HTML (links, emphasis). The build stops if a template
uses a string that a language lacks, or if the languages have different keys.
"""
import json
import re
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent

## The support mailbox. Empty: the support page says an address is coming soon.
SUPPORT_EMAIL = "squeeze.game.support@gmail.com"
## The game on the App Store (no country in it: Apple opens the visitor's own store).
## Empty until the game is there: the pages then show no badge and no store link.
APP_STORE_URL = ""

LANGS = {"en": "/", "ru": "/ru/"}          # language -> where its pages live
PAGES = {"home": "", "support": "support/", "privacy": "privacy/"}
NAMES = {"en": "English", "ru": "Русский"}


def load_po(path: Path) -> dict:
    """msgid/msgstr pairs; a value may run on over several quoted lines."""
    out, key, cur, field = {}, None, None, None

    def unq(s: str) -> str:
        s = s.strip()
        assert s.startswith('"') and s.endswith('"'), f"{path}: not a quoted string: {s}"
        return s[1:-1].replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")

    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("msgid "):
            if key:
                out[key] = cur
            key, cur, field = unq(line[6:]), "", "id"
        elif line.startswith("msgstr "):
            cur, field = unq(line[7:]), "str"
        elif line.startswith('"'):
            if field == "id":
                key += unq(line)
            else:
                cur += unq(line)
    if key:
        out[key] = cur
    out.pop("", None)
    return out


def fill(text: str, strings: dict, values: dict, where: str) -> str:
    def s(m):
        k = m.group(1)
        if k not in strings:
            raise SystemExit(f"{where}: no string {k}")
        return strings[k]

    def v(m):
        k = m.group(1)
        if k not in values:
            raise SystemExit(f"{where}: no value @{k}")
        return values[k]

    text = re.sub(r"\{\{([A-Z0-9_]+)\}\}", s, text)
    text = re.sub(r"\{\{@([a-z_]+)\}\}", v, text)   # strings may carry these too
    left = re.findall(r"\{\{[^}]*\}\}", text)
    if left:
        raise SystemExit(f"{where}: left unfilled: {left}")
    return text


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    out = Path(sys.argv[1])
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    strings = {lang: load_po(HERE / "strings" / f"{lang}.po") for lang in LANGS}
    keys = {lang: set(s) for lang, s in strings.items()}
    first = next(iter(keys.values()))
    for lang, ks in keys.items():
        if ks != first:
            raise SystemExit(f"strings/{lang}.po differs: missing {sorted(first - ks)}, extra {sorted(ks - first)}")
        empty = [k for k, v in strings[lang].items() if not v.strip()]
        if empty:
            raise SystemExit(f"strings/{lang}.po: empty {empty}")
    layout = (HERE / "templates" / "layout.html").read_text(encoding="utf-8")
    # the name and subtitle are the App Store page's (docs/store/listing.json)
    store = json.loads((REPO / "docs" / "store" / "listing.json").read_text(encoding="utf-8"))["locales"]
    for lang, root in LANGS.items():
        st = strings[lang]
        contact = (st["CONTACT_EMAIL"] if SUPPORT_EMAIL else st["CONTACT_SOON"]).replace("{{@email}}", SUPPORT_EMAIL)
        for page, sub in PAGES.items():
            body = (HERE / "templates" / f"{page}.html").read_text(encoding="utf-8")
            other = [lg for lg in LANGS if lg != lang]
            values = {
                "lang": lang,
                "root": root,
                "page": page,
                "path": root + sub,
                "alt_lang": other[0],
                "alt_path": LANGS[other[0]] + sub,
                "alt_name": NAMES[other[0]],
                "en_path": LANGS["en"] + sub,
                "ru_path": LANGS["ru"] + sub,
                "email": SUPPORT_EMAIL,
                "app_name": store["en-US" if lang == "en" else lang]["name"],
                "app_subtitle": store["en-US" if lang == "en" else lang]["subtitle"],
                "store_badge": (f"<p class='store'><a href='{APP_STORE_URL}'><img src='/static/app-store-{lang}.svg' "
                                f"alt='{st['APP_STORE_ALT']}' width='162' height='54'></a></p>") if APP_STORE_URL else "",
                "store_link": f" · <a href='{APP_STORE_URL}'>App Store</a>" if APP_STORE_URL else "",
                "contact": contact,
                "here_home": ' aria-current="page"' if page == "home" else "",
                "here_support": ' aria-current="page"' if page == "support" else "",
                "here_privacy": ' aria-current="page"' if page == "privacy" else "",
            }
            where = f"{lang}/{page}"
            values["body"] = fill(body, st, values, where)
            values["title"] = fill(st[f"TITLE_{page.upper()}"], st, values, where)
            values["description"] = st[f"DESC_{page.upper()}"]
            html = fill(layout, st, values, where)
            dest = out / root.strip("/") / sub / "index.html"
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_text(html, encoding="utf-8")
    # static files: the stylesheet and pictures, plus the game's own font and icons
    shutil.copytree(HERE / "static", out / "static")
    shutil.copy(REPO / "assets" / "fonts" / "Nunito.ttf", out / "static" / "Nunito.ttf")
    shutil.copy(REPO / "assets" / "fonts" / "OFL.txt", out / "static" / "Nunito-OFL.txt")
    shutil.copy(REPO / "assets" / "app_icon.svg", out / "static" / "icon.svg")
    for icon in ["bulb", "book", "pencil", "gear"]:
        shutil.copy(REPO / "assets" / "ui" / f"{icon}.svg", out / "static" / f"{icon}.svg")
    print(f"site built in {out}:")
    for f in sorted(out.rglob("*.html")):
        print("  /" + str(f.relative_to(out)).replace("index.html", ""))


if __name__ == "__main__":
    main()
