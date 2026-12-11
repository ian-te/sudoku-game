#!/usr/bin/env python3
"""Where the game shows up in App Store search, for the terms in docs/store/aso_terms.json.

Asks Apple's public iTunes Search API (no key needed) for each term in each country and
records our position among the first 200 results (None: not among them), the top five
with their rating counts, and how many results there were. It is the Search API's order,
which follows the App Store's own closely but not exactly: good for trends, not gospel.

    python3 tools/ci/aso_ranks.py [out.json]

Prints a Markdown table (CI puts it on the run's summary page) and writes everything to
out.json (default aso_ranks.json). The API allows about 20 calls a minute, so it waits
between terms and backs off when refused.
"""
import datetime
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
TERMS = os.path.join(HERE, "..", "..", "docs", "store", "aso_terms.json")


def search(term: str, country: str) -> list:
    url = "https://itunes.apple.com/search?" + urllib.parse.urlencode(
        {"term": term, "country": country, "entity": "software", "limit": 200})
    for wait in (0, 30, 60, 120, 240):
        time.sleep(wait)
        try:
            with urllib.request.urlopen(url, timeout=30) as r:
                return json.load(r)["results"]
        except urllib.error.HTTPError as e:
            if e.code not in (403, 429, 503):
                raise
    raise RuntimeError(f"refused: {country} {term!r}")


def main() -> None:
    out = sys.argv[1] if len(sys.argv) > 1 else "aso_ranks.json"
    cfg = json.load(open(TERMS))
    app = cfg["app_id"]
    rows = []
    for country, terms in cfg["terms"].items():
        for term in terms:
            try:
                res = search(term, country)
            except Exception as e:  # one term refused should not lose the rest
                print(f"{country} {term!r}: {e}", file=sys.stderr)
                rows.append({"country": country, "term": term, "error": str(e)})
                continue
            pos = next((i + 1 for i, r in enumerate(res) if r["trackId"] == app), None)
            rows.append({"country": country, "term": term, "rank": pos, "results": len(res),
                         "top": [{"name": r["trackName"], "id": r["trackId"],
                                  "ratings": r.get("userRatingCount", 0)} for r in res[:5]]})
            time.sleep(4)
    json.dump({"date": datetime.date.today().isoformat(), "app_id": app, "rows": rows},
              open(out, "w"), ensure_ascii=False, indent=1)
    print(f"| country | term | our place | results | first |\n|---|---|---|---|---|")
    for r in rows:
        if "error" in r:
            print(f"| {r['country']} | {r['term']} | refused | | |")
            continue
        first = r["top"][0] if r["top"] else None
        print(f"| {r['country']} | {r['term']} | {r['rank'] or '—'} | {r['results']} | "
              f"{first['name'] + ' (' + str(first['ratings']) + ')' if first else ''} |")


if __name__ == "__main__":
    main()
