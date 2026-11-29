#!/usr/bin/env python3
"""The Apple Development certificates that CI's Mac runners make, through the App Store
Connect API (environment as for asc_version.py).

Each fresh runner signs the archive with automatic signing and the API key, and Xcode
makes it a new Apple Development certificate (named "Created via API"); they pile up
until Apple's limit, and the next archive fails with "Your account has reached the
maximum number of certificates". The build job revokes them before it archives (those
left by earlier runs) and after (its own). Only certificates the API made are touched:
a person's own, made by Xcode on their Mac, carry their name and stay.

  python3 tools/ci/asc_certs.py            # list the development certificates
  python3 tools/ci/asc_certs.py --revoke   # revoke the ones the API made
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_version import ApiError, call  # noqa: E402

MADE_BY_API = "Created via API"


def main() -> None:
    revoke = "--revoke" in sys.argv[1:]
    certs = call("GET", "/certificates", query={"filter[certificateType]": "DEVELOPMENT,IOS_DEVELOPMENT", "limit": "200"})["data"]
    mine = []
    for c in certs:
        a = c["attributes"]
        name = a.get("name") or a.get("displayName") or ""
        by_api = MADE_BY_API in name or MADE_BY_API in (a.get("displayName") or "")
        print(f"{'API ' if by_api else '    '}{a.get('certificateType')} {name!r} expires {a.get('expirationDate')} ({c['id']})")
        if by_api:
            mine.append(c)
    if not revoke:
        print(f"{len(certs)} development certificates, {len(mine)} made by the API")
        return
    for c in mine:
        call("DELETE", f"/certificates/{c['id']}")
        print(f"revoked {c['id']}")
    print(f"revoked {len(mine)} of {len(certs)}")


if __name__ == "__main__":
    try:
        main()
    except ApiError as e:
        sys.exit(str(e))
