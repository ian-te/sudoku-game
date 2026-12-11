#!/usr/bin/env python3
"""The parts of a new App Store page that are set once, through the App Store Connect
API (environment as for asc_version.py):

  - the App Review contact (name, phone, email), copied from another app of the same
    account (FROM_BUNDLE), so that personal details never pass through the repository
    or the log; the notes come from docs/store/listing.json;
  - the price: free, if no price is set yet;
  - availability: every country and region, and new ones as Apple adds them, if none
    is set yet; the ones named in EXCLUDE (territory codes, e.g. "CHN") are turned off.
    China mainland asks the account's owner for declarations of its own (App Compliance:
    Security Assessment, AI Generated Content) that have no API; until they are answered
    on the website, a version of an app sold there cannot be sent for review.

With RELEASE set to AFTER_APPROVAL or MANUAL it also sets how the version that is being
prepared or reviewed comes out once Apple approves it (listing.json's "release_type" is
what the metadata run sends; this changes it on a version already sent for review).

Each part reports what it found and did; one that fails does not stop the others.
App Privacy has no API and stays a job for the website.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from asc_version import ApiError, EDITABLE, call  # noqa: E402

CONTACT = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")


def app_id(bundle: str) -> str:
    apps = call("GET", "/apps", query={"filter[bundleId]": bundle})["data"]
    if not apps:
        raise ApiError(f"no app with bundle id {bundle}")
    return apps[0]["id"]


def contact(app: str, source_bundle: str) -> None:
    src = app_id(source_bundle)
    found = None
    for v in call("GET", f"/apps/{src}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]:
        d = call("GET", f"/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
        if d and all(d["attributes"].get(k) for k in CONTACT):
            found = d["attributes"]
            break
    if not found:
        raise ApiError(f"{source_bundle} has no version with a complete App Review contact")
    listing = json.load(open(os.path.join(HERE, "..", "..", "docs", "store", "listing.json")))
    attrs = {k: found[k] for k in CONTACT}
    attrs.update(notes=listing["review"]["notes"], demoAccountRequired=listing["review"]["demo_account_required"])
    versions = call("GET", f"/apps/{app}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]
    editable = [v for v in versions if v["attributes"].get("appStoreState") in EDITABLE]
    if not editable:
        raise ApiError("no version that can still be edited")
    vid = editable[0]["id"]
    detail = call("GET", f"/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    if detail:
        call("PATCH", f"/appStoreReviewDetails/{detail['id']}", {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}})
    else:
        call("POST", "/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
             "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    print(f"contact: copied from {source_bundle} to version {editable[0]['attributes']['versionString']} (name, phone, email), notes set")


def price(app: str) -> None:
    try:
        sched = call("GET", f"/apps/{app}/appPriceSchedule")["data"]
        prices = call("GET", f"/appPriceSchedules/{sched['id']}/manualPrices", query={"include": "appPricePoint", "limit": "10"})
        if prices["data"]:
            shown = [p["attributes"].get("customerPrice") for p in prices.get("included", []) if p["type"] == "appPricePoints"]
            print("price: already set, customer price", shown or "?")
            return
    except ApiError as e:
        if " 404 " not in str(e):
            raise
    points = call("GET", f"/apps/{app}/appPricePoints", query={"filter[territory]": "USA", "limit": "200"})["data"]
    free = next((p for p in points if float(p["attributes"].get("customerPrice", "1")) == 0.0), None)
    if not free:
        raise ApiError("no free price point found")
    call("POST", "/appPriceSchedules", {
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": app}},
            "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${price1}"}]}}},
        "included": [{"type": "appPrices", "id": "${price1}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
    print("price: set to free")


def availability(app: str) -> None:
    exclude = [x.strip().upper() for x in os.environ.get("EXCLUDE", "").split(",") if x.strip()]
    try:
        av = call("GET", f"/apps/{app}/appAvailabilityV2")["data"]
        some = call("GET", f"/../v2/appAvailabilities/{av['id']}/territoryAvailabilities", query={"limit": "200", "include": "territory"})["data"]
        for t in some:
            code = ((t.get("relationships", {}).get("territory") or {}).get("data") or {}).get("id")
            if code in exclude and t["attributes"].get("available"):
                call("PATCH", f"/territoryAvailabilities/{t['id']}", {"data": {"type": "territoryAvailabilities", "id": t["id"],
                     "attributes": {"available": False}}})
                t["attributes"]["available"] = False
                print(f"availability: {code} turned off")
        on = sum(1 for t in some if t["attributes"].get("available"))
        print(f"availability: {on} of {len(some)} countries and regions on")
        return
    except ApiError as e:
        if " 404 " not in str(e):
            raise
    terr = [t["id"] for t in call("GET", "/territories", query={"limit": "200"})["data"] if t["id"] not in exclude]
    call("POST", "/../v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
            "app": {"data": {"type": "apps", "id": app}},
            "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${%s}" % t} for t in terr]}}},
        "included": [{"type": "territoryAvailabilities", "id": "${%s}" % t, "attributes": {"available": True},
                      "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in terr]})
    print(f"availability: {len(terr)} countries and regions, and new ones as they come")


def release(app: str, how: str) -> None:
    live = ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_VERSION", "REMOVED_FROM_SALE")
    versions = call("GET", f"/apps/{app}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]
    v = next((x for x in versions if x["attributes"].get("appStoreState") not in live), None)
    if not v:
        raise ApiError("no version on its way to the store")
    call("PATCH", f"/appStoreVersions/{v['id']}", {"data": {"type": "appStoreVersions", "id": v["id"], "attributes": {"releaseType": how}}})
    now = call("GET", f"/appStoreVersions/{v['id']}")["data"]["attributes"]
    print(f"release: version {now['versionString']} ({now.get('appStoreState')}) is now {now.get('releaseType')}")


def main() -> None:
    app = app_id(os.environ.get("BUNDLE_ID", "xyz.iante.sudoku"))
    failed = []
    steps = [("price", lambda: price(app)), ("availability", lambda: availability(app))]
    if os.environ.get("RELEASE"):
        steps.append(("release", lambda: release(app, os.environ["RELEASE"])))
    if os.environ.get("FROM_BUNDLE"):
        steps.insert(0, ("contact", lambda: contact(app, os.environ["FROM_BUNDLE"])))
    for name, fn in steps:
        try:
            fn()
        except ApiError as e:
            failed.append(name)
            print(f"FAILED: {name} - {e}")
    if failed:
        sys.exit("not everything went: " + ", ".join(failed))


if __name__ == "__main__":
    main()
