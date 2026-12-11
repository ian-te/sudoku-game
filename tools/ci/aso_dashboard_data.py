#!/usr/bin/env python3
"""The ASO dashboard's three files, from what Actions > "aso data" keeps on the branch aso-data.

    git fetch origin aso-data && git worktree add /tmp/aso-data FETCH_HEAD
    python3 tools/ci/aso_dashboard_data.py /tmp/aso-data <out dir>

Writes to <out dir>:
  ranks.csv      date, country, term, rank (empty: not in the first 200), results,
                 leader, leader_ratings: one row per day, store and search term
  ratings.csv    date, country, count, average, version
  analytics.csv  date, report (engagement or downloads), event, source, count
"""
import csv
import glob
import json
import os
import sys


def main() -> None:
    write(sys.argv[1], sys.argv[2])


def write(src: str, out: str, analytics: bool = True) -> None:
    """analytics=False leaves analytics.csv with its header only (a page open to all)."""
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "ranks.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "country", "term", "rank", "results", "leader", "leader_ratings"])
        for path in sorted(glob.glob(os.path.join(src, "ranks", "*.json"))):
            day = json.load(open(path, encoding="utf-8"))
            for r in day["rows"]:
                if "error" in r:
                    continue
                top = r["top"][0] if r.get("top") else {}
                w.writerow([day["date"], r["country"], r["term"], r["rank"] or "", r["results"],
                            top.get("name", ""), top.get("ratings", "")])
    rpath = os.path.join(src, "ratings.json")
    with open(os.path.join(out, "ratings.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "country", "count", "average", "version"])
        hist = json.load(open(rpath)) if os.path.exists(rpath) else {}
        for date in sorted(hist):
            for c, v in sorted(hist[date].items()):
                w.writerow([date, c, v.get("count", 0), v.get("average", 0), v.get("version", "")])
    apath = os.path.join(src, "analytics.json")
    with open(os.path.join(out, "analytics.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "report", "event", "source", "count"])
        days = json.load(open(apath)) if analytics and os.path.exists(apath) else {}
        for date in sorted(days):
            for key, n in sorted(days[date].items()):
                if key.startswith("_"):
                    continue
                report, event, source = (key.split("|") + ["", ""])[:3]
                w.writerow([date, report, event, source, n])
    print("wrote", ", ".join(os.path.join(out, n) for n in ("ranks.csv", "ratings.csv", "analytics.csv")))


if __name__ == "__main__":
    main()
