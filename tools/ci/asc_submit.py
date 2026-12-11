#!/usr/bin/env python3
"""Send the iOS version that is being prepared to App Review, through the App Store
Connect API (environment as for asc_version.py; VERSION optional, to make sure it is
the one meant):

  1. finds the version not yet sent for review, and checks a build is attached;
  2. opens a review submission for the app (or reuses one still being put together),
     adds the version to it, and submits it.

What App Store Connect finds missing on the page comes back as its error.

With WITHDRAW=1 it does the opposite: takes the submission that is waiting for review
(or in review) back, and waits until the version can be edited again.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_version import ApiError, EDITABLE, call  # noqa: E402


def withdraw(app: str) -> None:
    subs = call("GET", "/reviewSubmissions", query={"filter[app]": app, "filter[platform]": "IOS",
                                                    "filter[state]": "WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES"})["data"]
    if not subs:
        sys.exit("nothing is waiting for review")
    for s in subs:
        call("PATCH", f"/reviewSubmissions/{s['id']}", {"data": {"type": "reviewSubmissions", "id": s["id"], "attributes": {"canceled": True}}})
        print(f"taken back: submission {s['id']} (was {s['attributes'].get('state')})")
    for _ in range(40):   # Apple takes a moment to hand the version back
        versions = call("GET", f"/apps/{app}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]
        editable = [v for v in versions if v["attributes"].get("appStoreState") in EDITABLE]
        if editable:
            print(f"version {editable[0]['attributes']['versionString']} can be edited again: {editable[0]['attributes'].get('appStoreState')}")
            return
        time.sleep(15)
    sys.exit("the version is still not editable; look at the page")


def main() -> None:
    bundle = os.environ.get("BUNDLE_ID", "xyz.iante.sudoku")
    want = os.environ.get("VERSION", "").lstrip("v")
    app = call("GET", "/apps", query={"filter[bundleId]": bundle})["data"][0]["id"]
    if os.environ.get("WITHDRAW") == "1":
        withdraw(app)
        return
    versions = call("GET", f"/apps/{app}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]
    editable = [v for v in versions if v["attributes"].get("appStoreState") in EDITABLE]
    if not editable:
        sys.exit("no version waiting to be sent: " + ", ".join(
            f"{v['attributes']['versionString']} {v['attributes'].get('appStoreState')}" for v in versions[:5]))
    v = editable[0]
    vid, vs = v["id"], v["attributes"]["versionString"]
    if want and vs != want:
        sys.exit(f"the version being prepared is {vs}, not {want}")
    build = call("GET", f"/appStoreVersions/{vid}/build").get("data")
    if not build:
        sys.exit(f"version {vs} has no build attached")
    print(f"version {vs}, build {build['attributes'].get('version')}, release {v['attributes'].get('releaseType')}")

    # a submission still being put together is reused; otherwise a new one
    subs = call("GET", "/reviewSubmissions", query={"filter[app]": app, "filter[platform]": "IOS",
                                                    "filter[state]": "READY_FOR_REVIEW"})["data"]
    if subs:
        sid = subs[0]["id"]
        items = call("GET", f"/reviewSubmissions/{sid}/items")["data"]
    else:
        sid = call("POST", "/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                   "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]["id"]
        items = []
    if not items:
        call("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
             "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
             "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    call("PATCH", f"/reviewSubmissions/{sid}", {"data": {"type": "reviewSubmissions", "id": sid, "attributes": {"submitted": True}}})
    state = call("GET", f"/reviewSubmissions/{sid}")["data"]["attributes"].get("state")
    print(f"sent to App Review: submission {sid}, {state}")


if __name__ == "__main__":
    try:
        main()
    except ApiError as e:
        sys.exit(str(e))
