#!/usr/bin/env python3
"""How people find the App Store page and how many install: Apple's analytics reports.

    python3 tools/ci/asc_analytics.py <out dir>

Through the App Store Connect Analytics Reports API: makes sure the app has an ongoing
report request (Apple starts producing daily reports a day or two after the first
one), then reads the daily instances of

  - "App Store Discovery and Engagement Standard": impressions and product page views,
  - "App Downloads Standard": first-time downloads and redownloads,

and sums them per day, per event and per source (App Store search, browse, web
referrer, app referrer, ...) into <out dir>/analytics.json, merging with what is
already there (days Apple has dropped stay). Also writes ratings.json: each store's
rating count and average from the public lookup. Needs ASC_KEY_ID, ASC_ISSUER_ID and
ASC_KEY_P8; a key without access to analytics is said so, and the ratings still come.
"""
import csv
import datetime
import gzip
import io
import json
import os
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_version import ApiError, call  # noqa: E402

BUNDLE = "xyz.iante.sudoku"
APP_ID = 6840770881
REPORTS = {
    "App Store Discovery and Engagement Standard": "engagement",
    "App Downloads Standard": "downloads",
}
COUNTRIES = ["us", "gb", "ca", "au", "de", "ru", "kz", "mx"]


def _all(path: str, query=None) -> list:
    out, q = [], dict(query or {}, limit="200")
    while path:
        r = call("GET", path, query=q)
        out += r.get("data", [])
        nxt = r.get("links", {}).get("next")
        if not nxt:
            break
        path, q = nxt.split("/v1", 1)[1], None
    return out


def _request_id(app: str) -> str:
    reqs = _all(f"/apps/{app}/analyticsReportRequests")
    ongoing = [r for r in reqs if r["attributes"].get("accessType") == "ONGOING" and not r["attributes"].get("stoppedDueToInactivity")]
    if ongoing:
        return ongoing[0]["id"]
    r = call("POST", "/analyticsReportRequests", {"data": {"type": "analyticsReportRequests",
             "attributes": {"accessType": "ONGOING"},
             "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
    print("asked Apple for ongoing analytics reports: the first ones come in a day or two")
    return r["data"]["id"]


def _rows(url: str) -> list:
    with urllib.request.urlopen(url, timeout=120) as r:
        raw = r.read()
    try:
        raw = gzip.decompress(raw)
    except OSError:
        pass
    return list(csv.DictReader(io.StringIO(raw.decode("utf-8-sig")), delimiter="\t"))


def _col(row: dict, *names: str) -> str:
    for n in names:
        if n in row:
            return row[n] or ""
    return ""


def analytics(days: dict) -> None:
    apps = call("GET", "/apps", query={"filter[bundleId]": BUNDLE})["data"]
    app = apps[0]["id"]
    req = _request_id(app)
    fresh = {}
    for rep in _all(f"/analyticsReportRequests/{req}/reports"):
        kind = REPORTS.get(rep["attributes"].get("name"))
        if not kind:
            continue
        for inst in _all(f"/analyticsReports/{rep['id']}/instances", {"filter[granularity]": "DAILY"}):
            for seg in _all(f"/analyticsReportInstances/{inst['id']}/segments"):
                for row in _rows(seg["attributes"]["url"]):
                    date = _col(row, "Date")
                    if not date:
                        continue
                    event = _col(row, "Event", "Download Type") or kind
                    source = _col(row, "Source Type") or "Unknown"
                    try:
                        n = int(float(_col(row, "Counts", "Count") or 0))
                    except ValueError:
                        continue
                    key = f"{kind}|{event}|{source}"
                    fresh.setdefault(date, {})
                    fresh[date][key] = fresh[date].get(key, 0) + n
    # what was read now replaces those days' counts; older days Apple no longer lists stay
    for date, counts in fresh.items():
        days.setdefault(date, {}).update(counts)


def ratings() -> dict:
    out = {}
    for c in COUNTRIES:
        with urllib.request.urlopen(f"https://itunes.apple.com/lookup?id={APP_ID}&country={c}", timeout=30) as r:
            res = json.load(r).get("results", [])
        if res:
            out[c] = {"count": res[0].get("userRatingCount", 0), "average": res[0].get("averageUserRating", 0),
                      "version": res[0].get("version")}
    return out


def main() -> None:
    out = sys.argv[1] if len(sys.argv) > 1 else "aso-data"
    os.makedirs(out, exist_ok=True)
    today = datetime.date.today().isoformat()
    rpath = os.path.join(out, "ratings.json")
    hist = json.load(open(rpath)) if os.path.exists(rpath) else {}
    hist[today] = ratings()
    json.dump(hist, open(rpath, "w"), indent=1, sort_keys=True)
    print("ratings:", hist[today])
    apath = os.path.join(out, "analytics.json")
    days = json.load(open(apath)) if os.path.exists(apath) else {}
    try:
        analytics(days)
    except ApiError as e:
        print("analytics not read:", e)
    json.dump(days, open(apath, "w"), indent=1, sort_keys=True)
    print(f"analytics: {len(days)} days")


if __name__ == "__main__":
    main()
