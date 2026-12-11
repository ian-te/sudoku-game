#!/usr/bin/env python3
"""The ASO dashboard as a static site, from the branch aso-data.

    python3 tools/aso_dash/build.py <aso-data checkout> <out dir> [--no-analytics]

<out dir> gets index.html (this folder's page, the same every day) and data/: ranks.csv,
ratings.csv, analytics.csv (tools/ci/aso_dashboard_data.py) and meta.json. The page reads
the CSVs, so a new day's data needs no change to it. --no-analytics keeps Apple's
impressions and downloads out, for while the site is open to anyone.
Actions > "aso data" runs this after each day's collection and deploys <out dir> to
Cloudflare Pages.
"""
import datetime
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "ci"))
from aso_dashboard_data import write  # noqa: E402


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    analytics = "--no-analytics" not in sys.argv
    src, out = args
    os.makedirs(os.path.join(out, "data"), exist_ok=True)
    shutil.copy(os.path.join(HERE, "index.html"), os.path.join(out, "index.html"))
    write(src, os.path.join(out, "data"), analytics)
    meta = {"updated": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
            "analytics": analytics}
    json.dump(meta, open(os.path.join(out, "data", "meta.json"), "w"))
    # keep search engines and caches off the data
    open(os.path.join(out, "_headers"), "w").write(
        "/*\n  X-Robots-Tag: noindex\n/data/*\n  Cache-Control: no-store\n")


if __name__ == "__main__":
    main()
