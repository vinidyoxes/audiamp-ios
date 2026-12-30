"""Create the Feather/AltStore feed from the actual packaged app."""

import json
import os
import plistlib
from datetime import datetime, timezone
from pathlib import Path
from zipfile import ZipFile


def make_source(ipa, version, repository):
    with ZipFile(ipa) as archive:
        info = plistlib.loads(archive.read("Payload/Audiamp.app/Info.plist"))
    if info["CFBundleShortVersionString"] != version or info["CFBundleVersion"] != version.split(".")[-1]:
        raise ValueError("IPA marketing/build version does not match the workflow")
    if info["CFBundleIdentifier"] != "com.vinidyoxes.audiamp":
        raise ValueError("Unexpected bundle identifier")

    base = f"https://github.com/{repository}/releases/download/v{version}"
    release = {
        "version": version,
        "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "downloadURL": f"{base}/{ipa.name}",
        "size": ipa.stat().st_size,
        "minOSVersion": info["MinimumOSVersion"],
    }
    app = {
        "name": "Audiamp",
        "bundleIdentifier": info["CFBundleIdentifier"],
        "developerName": repository.split("/")[0],
        "localizedDescription": "Player offline para músicas e audiobooks.",
        "iconURL": f"{base}/icon.png",
        "tintColor": "FF965C",
        "versions": [release],
        "appPermissions": {"entitlements": [], "privacy": {}},
        # Older clients also look for version metadata directly on the app.
        "version": version,
        "versionDate": release["date"],
        "downloadURL": release["downloadURL"],
        "size": release["size"],
    }
    return {
        "name": "Audiamp",
        "identifier": "com.vinidyoxes.audiamp.source",
        "iconURL": app["iconURL"],
        "apps": [app],
        "news": [],
    }


if __name__ == "__main__":
    version = os.environ["BUILD_VERSION"]
    ipa = Path(f"Audiamp-v{version}-unsigned.ipa")
    source = make_source(ipa, version, os.environ["GITHUB_REPOSITORY"])
    Path("feather.json").write_text(json.dumps(source, ensure_ascii=False, indent=2), encoding="utf-8")
