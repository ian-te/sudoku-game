#!/usr/bin/env python3
"""Everything players and testers have told us, in one place, through the App Store
Connect API (environment as for asc_version.py):

  - App Store reviews (rating, title, text, country, date);
  - TestFlight feedback: the tester's comment, the screenshot(s) they sent, device,
    iOS and build;
  - TestFlight crash reports: the tester's comment and the crash log.

Written to OUT (default feedback/): feedback.md, newest first, the screenshots and crash
logs as files beside it, and feedback.json with everything read. DAYS (default 30)
limits how far back. Testers' email addresses are left out. Each part that fails is
reported in feedback.md; the rest still comes.

  python3 tools/ci/asc_feedback.py
"""
import datetime as dt
import json
import os
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_version import API, ApiError, call  # noqa: E402

OUT = os.environ.get("OUT", "feedback")
DAYS = int(os.environ.get("DAYS", "30"))
SINCE = dt.datetime.now(dt.timezone.utc) - dt.timedelta(days=DAYS)


def when(s: str) -> dt.datetime:
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00")) if s else dt.datetime.min.replace(tzinfo=dt.timezone.utc)


def pages(path: str, query: dict, newest_first: bool = False, limit_pages: int = 10):
    """Every item of a list since SINCE, following its next links; a list known to come
    newest first stops at the first older one, any other is read through."""
    doc = call("GET", path, query=query)
    for _ in range(limit_pages):
        included = {(i["type"], i["id"]): i for i in doc.get("included", [])}
        for item in doc.get("data", []):
            if when(item["attributes"].get("createdDate", "")) < SINCE:
                if newest_first:
                    return
                continue
            yield item, included
        nxt = doc.get("links", {}).get("next")
        if not nxt:
            return
        doc = call("GET", nxt[len(API):])


def fetch(url: str, dest: str) -> bool:
    try:
        with urllib.request.urlopen(url, timeout=60) as r, open(dest, "wb") as f:
            f.write(r.read())
        return True
    except OSError as e:
        print("could not fetch", dest, "-", e)
        return False


def build_of(item, included) -> str:
    rel = item.get("relationships", {}).get("build", {}).get("data")
    if not rel:
        return ""
    b = included.get(("builds", rel["id"]))
    return b["attributes"].get("version", "") if b else ""


def header(a: dict, extra: str = "") -> str:
    """When, which build, which device: what is known of it."""
    parts = [a.get("createdDate", "")[:16].replace("T", " "), ("build " + a["build"]) if a.get("build") else "", device(a), extra]
    return " · ".join(p for p in parts if p)


def device(a: dict) -> str:
    return ", ".join(x for x in (a.get("deviceModel"), ("iOS " + a["osVersion"]) if a.get("osVersion") else None,
                                 a.get("locale")) if x)


def main() -> None:
    os.makedirs(os.path.join(OUT, "screenshots"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "crashes"), exist_ok=True)
    bundle = os.environ.get("BUNDLE_ID", "xyz.iante.sudoku")
    app = call("GET", "/apps", query={"filter[bundleId]": bundle})["data"][0]["id"]
    md = [f"# Feedback, the last {DAYS} days\n\nRead {dt.datetime.now(dt.timezone.utc):%Y-%m-%d %H:%M} UTC.\n"]
    everything = {"reviews": [], "testflight": [], "crashes": [], "failed": []}

    # App Store reviews
    md.append("\n## App Store reviews\n")
    try:
        for r, _ in pages(f"/apps/{app}/customerReviews", {"sort": "-createdDate", "limit": "200"}, newest_first=True):
            a = r["attributes"]
            everything["reviews"].append(a)
            stars = "★" * int(a.get("rating", 0)) + "☆" * (5 - int(a.get("rating", 0)))
            md.append(f"\n**{stars}** {a.get('title') or ''} — {a.get('territory', '')}, {a.get('createdDate', '')[:10]}\n\n"
                      f"> {(a.get('body') or '').strip().replace(chr(10), chr(10) + '> ')}\n")
        if not everything["reviews"]:
            md.append("\nNone yet.\n")
    except ApiError as e:
        everything["failed"].append(f"reviews: {e}")
        md.append(f"\nCould not read them: {e}\n")

    # TestFlight feedback with screenshots
    md.append("\n## TestFlight feedback\n")
    try:
        subs = sorted(pages(f"/apps/{app}/betaFeedbackScreenshotSubmissions", {"limit": "200", "include": "build"}),
                      key=lambda x: x[0]["attributes"].get("createdDate", ""), reverse=True)
        for s, inc in subs:
            a = dict(s["attributes"])
            a.pop("email", None)
            a["build"] = build_of(s, inc)
            files = []
            for k, shot in enumerate(a.get("screenshots") or []):
                name = f"screenshots/{a.get('createdDate', '')[:10]}_{s['id'][:8]}_{k + 1}.jpg"
                if shot.get("url") and fetch(shot["url"], os.path.join(OUT, name)):
                    files.append(name)
            a["files"] = files
            everything["testflight"].append(a)
            md.append(f"\n**{header(a)}**\n\n"
                      f"> {(a.get('comment') or '(no comment)').strip().replace(chr(10), chr(10) + '> ')}\n")
            for f in files:
                md.append(f"\n![screenshot]({f})\n")
        if not everything["testflight"]:
            md.append("\nNone in this time.\n")
    except ApiError as e:
        everything["failed"].append(f"testflight feedback: {e}")
        md.append(f"\nCould not read it: {e}\n")

    # TestFlight crashes: the list, else the ids and each one
    md.append("\n## TestFlight crashes\n")
    try:
        try:
            crashes = list(pages(f"/apps/{app}/betaFeedbackCrashSubmissions", {"limit": "200", "include": "build"}))
        except ApiError:
            ids = call("GET", f"/apps/{app}/relationships/betaFeedbackCrashSubmissions", query={"limit": "200"})["data"]
            crashes = []
            for i in ids:
                d = call("GET", f"/betaFeedbackCrashSubmissions/{i['id']}", query={"include": "build"})
                if when(d["data"]["attributes"].get("createdDate", "")) >= SINCE:
                    crashes.append((d["data"], {(x["type"], x["id"]): x for x in d.get("included", [])}))
        crashes.sort(key=lambda x: x[0]["attributes"].get("createdDate", ""), reverse=True)
        for c, inc in crashes:
            a = dict(c["attributes"])
            a.pop("email", None)
            a["build"] = build_of(c, inc)
            name = f"crashes/{a.get('createdDate', '')[:10]}_{c['id'][:8]}.txt"
            try:
                log = call("GET", f"/betaFeedbackCrashSubmissions/{c['id']}/crashLog")["data"]["attributes"].get("logText", "")
                with open(os.path.join(OUT, name), "w") as f:
                    f.write(log)
                a["file"] = name
            except ApiError as e:
                a["file"] = ""
                print("no crash log for", c["id"], "-", e)
            everything["crashes"].append(a)
            md.append(f"\n**{header(a)}**{' · [log](' + a['file'] + ')' if a['file'] else ''}\n\n"
                      f"> {(a.get('comment') or '(no comment)').strip().replace(chr(10), chr(10) + '> ')}\n")
        if not everything["crashes"]:
            md.append("\nNone in this time.\n")
    except ApiError as e:
        everything["failed"].append(f"crashes: {e}")
        md.append(f"\nCould not read them: {e}\n")

    with open(os.path.join(OUT, "feedback.md"), "w") as f:
        f.write("".join(md))
    with open(os.path.join(OUT, "feedback.json"), "w") as f:
        json.dump(everything, f, ensure_ascii=False, indent=2)
    print(f"{len(everything['reviews'])} reviews, {len(everything['testflight'])} TestFlight feedback, "
          f"{len(everything['crashes'])} crashes; failed: {everything['failed'] or 'nothing'}")
    print("".join(md))


if __name__ == "__main__":
    try:
        main()
    except ApiError as e:
        sys.exit(str(e))
