#!/usr/bin/env python3
"""Get the App Store version ready for a release build, through the App Store
Connect API, so nobody has to type the version number on the website:

  1. finds the app by its bundle id;
  2. finds the iOS version that can still be edited (not yet sent for review) and
     sets its number to VERSION, or creates version VERSION if there is none;
  3. waits until Apple has processed build BUILD of VERSION (it shows in TestFlight)
     and attaches it to that version, so its icon and build show on the page.

Environment: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (the whole .p8 file, as for the
TestFlight upload), VERSION (1.2.3), BUILD (the build number, the CI run number),
BUNDLE_ID (default xyz.iante.sudoku), WAIT_MINUTES (default 45).
Needs PyJWT and cryptography: pip install pyjwt cryptography.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com/v1"
# states in which a version's number and build can still be changed
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}


def token() -> str:
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method: str, path: str, body=None, query=None):
    # "/../v2/..." reaches the API's second version
    url = (API.replace("/v1", "") + path[3:] if path.startswith("/../") else API + path) + ("?" + urllib.parse.urlencode(query, safe="[],") if query else "")
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        raise ApiError(f"App Store Connect said {e.code} to {method} {path}: {detail[:800]}") from None


class ApiError(RuntimeError):
    pass


def main() -> None:
    version = os.environ["VERSION"].lstrip("v")   # a tag's name works too
    build = os.environ["BUILD"]
    bundle = os.environ.get("BUNDLE_ID", "xyz.iante.sudoku")
    wait = float(os.environ.get("WAIT_MINUTES", "45"))

    apps = call("GET", "/apps", query={"filter[bundleId]": bundle})["data"]
    if not apps:
        sys.exit(f"no app with bundle id {bundle} in App Store Connect")
    app = apps[0]["id"]
    print(f"app {apps[0]['attributes'].get('name')} ({app})")

    # 1. the version on the page
    versions = call("GET", f"/apps/{app}/appStoreVersions", query={"filter[platform]": "IOS", "limit": "20"})["data"]
    editable = [v for v in versions if v["attributes"].get("appStoreState") in EDITABLE]
    same = [v for v in versions if v["attributes"].get("versionString") == version]
    if same and same[0] not in editable:
        sys.exit(f"version {version} is already {same[0]['attributes'].get('appStoreState')}: use a new version number")
    if editable:
        v = editable[0]
        vid = v["id"]
        if v["attributes"]["versionString"] != version:
            call("PATCH", f"/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid,
                                                                  "attributes": {"versionString": version}}})
            print(f"version {v['attributes']['versionString']} renamed to {version}")
        else:
            print(f"version {version} is ready ({v['attributes']['appStoreState']})")
    else:
        vid = call("POST", "/appStoreVersions", {"data": {
            "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": version},
            "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]["id"]
        print(f"version {version} created")

    # 2. the build, once Apple has processed it
    deadline = time.time() + wait * 60
    while True:
        builds = call("GET", "/builds", query={"filter[app]": app, "filter[version]": build,
                                               "filter[preReleaseVersion.version]": version})["data"]
        state = builds[0]["attributes"].get("processingState") if builds else "not uploaded yet"
        if state == "VALID":
            break
        if state in ("FAILED", "INVALID"):
            sys.exit(f"build {version} ({build}) is {state} in App Store Connect")
        if time.time() > deadline:
            sys.exit(f"build {version} ({build}) still {state} after {wait:.0f} minutes; attach it by hand under Build")
        print(f"build {version} ({build}): {state}, waiting")
        time.sleep(60)
    bid = builds[0]["id"]
    call("PATCH", f"/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": bid}})
    print(f"build {version} ({build}) attached to version {version}")


if __name__ == "__main__":
    try:
        main()
    except ApiError as e:
        sys.exit(str(e))
