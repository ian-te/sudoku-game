#!/usr/bin/env python3
"""The App Store page's texts, from docs/store/listing.json to App Store Connect.

    python3 tools/ci/asc_metadata.py            # check the texts and rewrite app-store-listing.md
    python3 tools/ci/asc_metadata.py --push     # the same, then send them to App Store Connect
    python3 tools/ci/asc_metadata.py --pull     # read the page into listing.json (and
                                                # docs/store/asc_state.json: what is only shown)

--push sets, through the App Store Connect API (environment as for asc_version.py):
  - per language: name, subtitle and privacy policy URL (app information); description,
    keywords, promotional text, support and marketing URLs and, for an update, what's new
    (the version not yet sent for review); languages missing on the page are added;
  - category and subcategories, the content rights answer, copyright, manual or
    automatic release, and the notes for App Review (no sign-in needed).
  - the age rating answers (listing.json "age_rating", as --pull read them);
  - the screenshots, in file-name order: listing.json's "screenshot_sets" names a
    folder under docs/store/ per display type (iPhone, iPad), each with one folder
    per language; a set that differs is replaced;
  - likewise the app preview videos in docs/store/previews/<locale>/ (listing.json's
    "preview_type"; "preview_poster" is the frame shown before it plays).
Contact name and phone for App Review and screenshots are left as they are on the
website (personal details stay out of git); App Privacy has no API and is set there
too. Each part that fails is reported; the rest still goes.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
LISTING = os.path.join(HERE, "..", "..", "docs", "store", "listing.json")
MARKDOWN = os.path.join(HERE, "..", "..", "docs", "store", "app-store-listing.md")
LIMITS = {"name": 30, "subtitle": 30, "promotional_text": 170, "description": 4000, "keywords": 100, "whats_new": 4000}
NAMES = {"en-US": "English (U.S.)", "en-GB": "English (U.K.)", "es-MX": "Spanish (Mexico)", "ru": "Russian"}


def check(listing: dict) -> list:
    out = []
    for loc, d in listing["locales"].items():
        for k, lim in LIMITS.items():
            if len(d.get(k, "")) > lim:
                out.append(f"{loc} {k}: {len(d[k])} characters, the limit is {lim}")
        kw = d["keywords"].split(",")
        if any(w != w.strip() for w in kw):
            out.append(f"{loc} keywords: no spaces round the commas")
        words = set((d["name"] + " " + d["subtitle"]).lower().replace(":", " ").split())
        rep = [w for w in kw if w.strip().lower() in words]
        if rep:
            out.append(f"{loc} keywords repeat the name or subtitle: {rep}")
    return out


def write_md(listing: dict) -> None:
    def block(t):
        return "```text\n" + t + "\n```\n"
    first = next(iter(listing["locales"].values()))
    out = [f"""# App Store: what goes where

The texts of the App Store Connect page of {first['name']}, field by field. Generated from
`docs/store/listing.json` by `tools/ci/asc_metadata.py`: change them there. Actions →
"app store metadata" sends them to App Store Connect; this page is for reading and for
pasting by hand.

## Before submitting

- **Version**: x.y.z (e.g. `1.0.0`), as our builds are. A release run (Actions → build,
  "Release version") sets it and attaches the build by itself.
- **Sign-in required**: off, the game has no accounts (the metadata run sets it).
- **Release**: {"manual: you press release after approval" if listing["version"]["release_type"] == "MANUAL" else "automatic on approval"}.
- **Screenshots**: iPhone 6.1" (1206×2622) and iPad 12.9" (2048×2732), sent from
  `docs/store/` by the metadata run.
- **Age rating**: the answers in `listing.json` (all "none": 4+), sent by the metadata run.
- **App Privacy**: "Data Not Collected". It has no API: set it once on the website.
"""]
    for loc, d in listing["locales"].items():
        out.append(f"\n## {NAMES.get(loc, loc)}\n")
        out.append("\n**Name** (30)\n\n" + block(d["name"]))
        out.append("\n**Subtitle** (30)\n\n" + block(d["subtitle"]))
        out.append("\n**Promotional Text** (170)\n\n" + block(d["promotional_text"]))
        out.append("\n**Description** (4000)\n\n" + block(d["description"]))
        if d.get("whats_new"):
            out.append("\n**What's New in This Version** (4000)\n\n" + block(d["whats_new"]))
        out.append("\n**Keywords** (100; commas, no spaces; no words from the name or subtitle)\n\n" + block(d["keywords"]))
        out.append("\n**Support URL**\n\n" + block(d["support_url"]))
        out.append("\n**Marketing URL**\n\n" + block(d["marketing_url"]))
        out.append("\n**Privacy Policy URL**\n\n" + block(d["privacy_url"]))
    out.append("\n## Same for every language\n\n**Copyright**\n\n" + block(listing["version"]["copyright"]))
    out.append(f"\n**Category**: {listing['app']['primary_category']} ({', '.join(listing['app']['subcategories'])})\n")
    out.append("\n**App Review Information → Notes**\n\n" + block(listing["review"]["notes"]))
    out.append("\n**Contact Information** (on the website; personal details stay out of git): your name, phone and email.\n")
    open(MARKDOWN, "w").write("".join(out))


def push(listing: dict) -> list:
    from asc_version import call, ApiError, EDITABLE
    failed = []

    def step(what, fn):
        try:
            fn()
            print("ok:", what)
        except ApiError as e:
            failed.append(f"{what}: {e}")
            print("FAILED:", what, "-", e)

    a = listing["app"]
    apps = call("GET", "/apps", query={"filter[bundleId]": a["bundle_id"]})["data"]
    if not apps:
        return [f"no app with bundle id {a['bundle_id']}"]
    app = apps[0]["id"]
    step("content rights", lambda: call("PATCH", f"/apps/{app}", {"data": {"type": "apps", "id": app,
         "attributes": {"contentRightsDeclaration": a["content_rights"]}}}))

    # app information: the one still being prepared, else the live one
    infos = call("GET", f"/apps/{app}/appInfos")["data"]
    live = ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO")
    info = next((i for i in infos if i["attributes"].get("state", i["attributes"].get("appStoreState")) not in live), infos[0])
    iid = info["id"]
    rel = {"primaryCategory": {"data": {"type": "appCategories", "id": a["primary_category"]}}}
    for k, sub in zip(("primarySubcategoryOne", "primarySubcategoryTwo"), a["subcategories"]):
        rel[k] = {"data": {"type": "appCategories", "id": sub}}
    step("category", lambda: call("PATCH", f"/appInfos/{iid}", {"data": {"type": "appInfos", "id": iid, "relationships": rel}}))
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/appInfos/{iid}/appInfoLocalizations")["data"]}
    for loc, d in listing["locales"].items():
        attrs = {"name": d["name"], "subtitle": d["subtitle"], "privacyPolicyUrl": d["privacy_url"]}
        if loc in have:
            step(f"{loc} name and subtitle", lambda lid=have[loc], at=attrs: call("PATCH", f"/appInfoLocalizations/{lid}",
                 {"data": {"type": "appInfoLocalizations", "id": lid, "attributes": at}}))
        else:
            step(f"{loc} name and subtitle (new language)", lambda loc=loc, at=attrs: call("POST", "/appInfoLocalizations",
                 {"data": {"type": "appInfoLocalizations", "attributes": dict(at, locale=loc),
                           "relationships": {"appInfo": {"data": {"type": "appInfos", "id": iid}}}}}))

    # the version not yet sent for review
    versions = call("GET", f"/apps/{app}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]
    editable = [v for v in versions if v["attributes"].get("appStoreState") in EDITABLE]
    if not editable:
        failed.append("no version to edit: make one (a release run does) and run this again")
        return failed
    vid = editable[0]["id"]
    print("version", editable[0]["attributes"]["versionString"])
    v = listing["version"]
    step("copyright and release", lambda: call("PATCH", f"/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid,
         "attributes": {"copyright": v["copyright"], "releaseType": v["release_type"]}}}))
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]}
    for loc, d in listing["locales"].items():
        attrs = {"description": d["description"], "keywords": d["keywords"], "promotionalText": d["promotional_text"],
                 "supportUrl": d["support_url"], "marketingUrl": d["marketing_url"]}
        if d.get("whats_new"):   # an update's notes (a first version has none)
            attrs["whatsNew"] = d["whats_new"]
        if loc in have:
            step(f"{loc} description and keywords", lambda lid=have[loc], at=attrs: call("PATCH", f"/appStoreVersionLocalizations/{lid}",
                 {"data": {"type": "appStoreVersionLocalizations", "id": lid, "attributes": at}}))
        else:
            step(f"{loc} description and keywords (new language)", lambda loc=loc, at=attrs: call("POST", "/appStoreVersionLocalizations",
                 {"data": {"type": "appStoreVersionLocalizations", "attributes": dict(at, locale=loc),
                           "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))
    if listing.get("age_rating"):
        def age():
            dec = call("GET", f"/appInfos/{iid}/ageRatingDeclaration")["data"]
            call("PATCH", f"/ageRatingDeclarations/{dec['id']}", {"data": {"type": "ageRatingDeclarations", "id": dec["id"],
                 "attributes": listing["age_rating"]}})
        step("age rating", age)
    vlocs = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]}
    for display_type, folder in listing["screenshot_sets"].items():
        for loc in listing["locales"]:
            d = os.path.join(os.path.dirname(LISTING), folder, loc)
            if os.path.isdir(d) and loc in vlocs:
                step(f"{loc} {folder}", lambda loc=loc, d=d, t=display_type: sync_screenshots(call, vlocs[loc], d, loc, t))
    for loc in listing["locales"]:
        d = os.path.join(os.path.dirname(LISTING), "previews", loc)
        if os.path.isdir(d) and loc in vlocs and listing.get("preview_type"):
            step(f"{loc} app preview", lambda loc=loc, d=d: sync_media(call, vlocs[loc], d, loc, (".mp4", ".mov"), "appPreview",
                 "previewType", listing["preview_type"], {"previewFrameTimeCode": listing["preview_poster"]} if listing.get("preview_poster") else {}))
    r = listing["review"]
    attrs = {"notes": r["notes"], "demoAccountRequired": r["demo_account_required"]}
    detail = call("GET", f"/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    if detail and not detail["attributes"].get("contactFirstName"):
        # Apple takes no change to the notes until the contact is filled in on the website
        print("skipped: notes for App Review (fill in the App Review contact on the website, then run again)")
    elif detail:
        step("notes for App Review", lambda: call("PATCH", f"/appStoreReviewDetails/{detail['id']}",
             {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}}))
    else:
        step("notes for App Review", lambda: call("POST", "/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails",
             "attributes": attrs, "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))
    return failed


def sync_screenshots(call, vloc_id: str, folder: str, loc: str, display_type: str) -> None:
    """Make the language's screenshot set for display_type exactly the folder's files."""
    sync_media(call, vloc_id, folder, loc, (".png", ".jpg", ".jpeg"), "appScreenshot", "screenshotDisplayType", display_type)


def sync_media(call, vloc_id, folder, loc, exts, kind, type_key, type_value, extra=None) -> None:
    """kind "appScreenshot" or "appPreview": make the language's set of that type exactly
    the folder's files, in name order. Left alone when names and MD5s already match;
    otherwise emptied and uploaded anew (reserve, upload the parts, commit with the MD5),
    then put in order."""
    import hashlib
    import urllib.request
    files = sorted(f for f in os.listdir(folder) if f.lower().endswith(exts))
    datas = [open(os.path.join(folder, f), "rb").read() for f in files]
    want = [(f"{loc}_{f}", hashlib.md5(b).hexdigest()) for f, b in zip(files, datas)]
    sets_kind, set_type = kind + "Sets", kind[0].upper() + kind[1:] + "Set"
    sets = call("GET", f"/appStoreVersionLocalizations/{vloc_id}/{sets_kind}")["data"]
    mset = next((x for x in sets if x["attributes"][type_key] == type_value), None)
    if mset is None:
        mset = call("POST", f"/{sets_kind}", {"data": {"type": sets_kind, "attributes": {type_key: type_value},
                    "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": vloc_id}}}}})["data"]
    sid = mset["id"]
    have = call("GET", f"/{sets_kind}/{sid}/{kind}s")["data"]
    if [(x["attributes"].get("fileName"), x["attributes"].get("sourceFileChecksum")) for x in have] == want:
        print(f"  {loc}: {len(want)} {kind}s already there")
        return
    for x in have:
        call("DELETE", f"/{kind}s/{x['id']}")
    ids = []
    for (name, md5), data in zip(want, datas):
        item = call("POST", f"/{kind}s", {"data": {"type": f"{kind}s", "attributes": {"fileName": name, "fileSize": len(data)},
                    "relationships": {set_type[0].lower() + set_type[1:]: {"data": {"type": sets_kind, "id": sid}}}}})["data"]
        for op in item["attributes"]["uploadOperations"]:
            part = data[op["offset"]:op["offset"] + op["length"]]
            req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
            urllib.request.urlopen(req, timeout=300).read()
        call("PATCH", f"/{kind}s/{item['id']}", {"data": {"type": f"{kind}s", "id": item["id"],
             "attributes": dict(extra or {}, uploaded=True, sourceFileChecksum=md5)}})
        ids.append(item["id"])
        print(f"  {loc}: uploaded {name}")
    call("PATCH", f"/{sets_kind}/{sid}/relationships/{kind}s",
         {"data": [{"type": f"{kind}s", "id": i} for i in ids]})


def pull() -> None:
    """The page as it is now into listing.json; what can only be looked at (screenshot
    sets, the review contact being filled in or not) into asc_state.json."""
    from asc_version import call, EDITABLE
    listing = json.load(open(LISTING))
    a = listing["app"]
    app_rec = call("GET", "/apps", query={"filter[bundleId]": a["bundle_id"]})["data"][0]
    app = app_rec["id"]
    state = {"app": {"id": app, "name": app_rec["attributes"].get("name"), "sku": app_rec["attributes"].get("sku"),
                     "primaryLocale": app_rec["attributes"].get("primaryLocale")}}
    if app_rec["attributes"].get("contentRightsDeclaration"):
        a["content_rights"] = app_rec["attributes"]["contentRightsDeclaration"]
    infos = call("GET", f"/apps/{app}/appInfos")["data"]
    live = ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO")
    info = next((i for i in infos if i["attributes"].get("state", i["attributes"].get("appStoreState")) not in live), infos[0])
    iid = info["id"]
    rels = call("GET", f"/appInfos/{iid}", query={"include": "primaryCategory,primarySubcategoryOne,primarySubcategoryTwo"})["data"]["relationships"]
    cat = lambda k: ((rels.get(k) or {}).get("data") or {}).get("id")
    if cat("primaryCategory"):
        a["primary_category"] = cat("primaryCategory")
        a["subcategories"] = [x for x in (cat("primarySubcategoryOne"), cat("primarySubcategoryTwo")) if x]
    age = call("GET", f"/appInfos/{iid}/ageRatingDeclaration")["data"]
    # ageRatingOverride is the old field: Apple refuses it alongside ageRatingOverrideV2
    listing["age_rating"] = {k: v for k, v in age["attributes"].items() if v is not None and k != "ageRatingOverride"}
    for l in call("GET", f"/appInfos/{iid}/appInfoLocalizations")["data"]:
        at = l["attributes"]
        d = listing["locales"].setdefault(at["locale"], {})
        d.update({"name": at.get("name") or d.get("name", ""), "subtitle": at.get("subtitle") or d.get("subtitle", ""),
                  "privacy_url": at.get("privacyPolicyUrl") or d.get("privacy_url", "")})
    versions = call("GET", f"/apps/{app}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]
    editable = [v for v in versions if v["attributes"].get("appStoreState") in EDITABLE]
    ver = editable[0] if editable else versions[0]
    vid = ver["id"]
    state["version"] = {"version": ver["attributes"]["versionString"], "state": ver["attributes"].get("appStoreState")}
    v = listing["version"]
    v["copyright"] = ver["attributes"].get("copyright") or v["copyright"]
    v["release_type"] = ver["attributes"].get("releaseType") or v["release_type"]
    state["screenshots"] = {}
    for l in call("GET", f"/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]:
        at = l["attributes"]
        d = listing["locales"].setdefault(at["locale"], {})
        for k, api in (("description", "description"), ("keywords", "keywords"), ("promotional_text", "promotionalText"),
                       ("support_url", "supportUrl"), ("marketing_url", "marketingUrl"), ("whats_new", "whatsNew")):
            if at.get(api):
                d[k] = at[api]
        sets = call("GET", f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets")["data"]
        state["screenshots"][at["locale"]] = {}
        for ss in sets:
            shots = call("GET", f"/appScreenshotSets/{ss['id']}/appScreenshots")["data"]
            state["screenshots"][at["locale"]][ss["attributes"]["screenshotDisplayType"]] = [
                f"{x['attributes'].get('fileName')} {x['attributes'].get('imageAsset', {}) and x['attributes']['imageAsset'].get('width')}x"
                f"{x['attributes'].get('imageAsset', {}) and x['attributes']['imageAsset'].get('height')}" for x in shots]
    detail = call("GET", f"/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    if detail:
        at = detail["attributes"]
        listing["review"]["notes"] = at.get("notes") or listing["review"]["notes"]
        listing["review"]["demo_account_required"] = bool(at.get("demoAccountRequired"))
        state["review_contact"] = {k: bool(at.get(k)) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")}
    json.dump(listing, open(LISTING, "w"), ensure_ascii=False, indent=2)
    open(LISTING, "a").write("\n")
    json.dump(state, open(os.path.join(os.path.dirname(LISTING), "asc_state.json"), "w"), ensure_ascii=False, indent=2)
    print(json.dumps(state, ensure_ascii=False, indent=2))
    print("age rating:", json.dumps(listing["age_rating"], ensure_ascii=False))


def main() -> None:
    if "--pull" in sys.argv:
        pull()
    listing = json.load(open(LISTING))
    problems = check(listing)
    if problems:
        sys.exit("docs/store/listing.json:\n  " + "\n  ".join(problems))
    write_md(listing)
    print("texts within limits; app-store-listing.md rewritten")
    if "--push" in sys.argv:
        failed = push(listing)
        if failed:
            sys.exit("not everything went:\n  " + "\n  ".join(failed))
        print("App Store Connect is up to date")


if __name__ == "__main__":
    main()
