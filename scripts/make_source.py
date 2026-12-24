"""Writes the SideStore/AltStore source (apps.json) for one build.

Every value that SideStore compares with the app is read from the Info.plist inside the IPA, so the
two cannot drift apart. Runs on the Python that ships with the GitHub runner, without packages.
"""
import argparse
import json
import plistlib
import re
import zipfile
from datetime import datetime, timezone
from pathlib import Path

INFO_PLIST = re.compile(r"^Payload/[^/]+\.app/Info\.plist$")


def read_info_plist(ipa: Path) -> dict:
    with zipfile.ZipFile(ipa) as archive:
        names = [name for name in archive.namelist() if INFO_PLIST.match(name)]
        if len(names) != 1:
            raise SystemExit(f"Expected one app in {ipa}, found: {names}")
        return plistlib.loads(archive.read(names[0]))


def make_source(info: dict, size: int, repository: str, tag: str, ipa_name: str, notes: str) -> dict:
    owner = repository.split("/")[0]
    name = info["CFBundleDisplayName"]
    icon_url = f"https://raw.githubusercontent.com/{repository}/main/assets/icon.png"
    return {
        "name": name,
        "identifier": f"{info['CFBundleIdentifier']}.source",
        "iconURL": icon_url,
        "apps": [
            {
                "name": name,
                "bundleIdentifier": info["CFBundleIdentifier"],
                "developerName": owner,
                "localizedDescription": "Music player for iPhone.",
                "iconURL": icon_url,
                # SideStore refuses the installation if these differ from the app.
                "appPermissions": {
                    "entitlements": [],
                    "privacy": {
                        key: value for key, value in sorted(info.items()) if key.endswith("UsageDescription")
                    },
                },
                "versions": [
                    {
                        "version": info["CFBundleShortVersionString"],
                        "buildVersion": info["CFBundleVersion"],
                        # SideStore cannot parse fractional seconds.
                        "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                        "localizedDescription": notes,
                        "downloadURL": f"https://github.com/{repository}/releases/download/{tag}/{ipa_name}",
                        "size": size,
                        "minOSVersion": info["MinimumOSVersion"],
                    }
                ],
            }
        ],
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ipa", type=Path, required=True)
    parser.add_argument("--repository", required=True, help="owner/name")
    parser.add_argument("--tag", required=True)
    parser.add_argument("--notes", required=True)
    parser.add_argument("--output", type=Path, default=Path("apps.json"))
    args = parser.parse_args()

    source = make_source(
        info=read_info_plist(args.ipa),
        size=args.ipa.stat().st_size,
        repository=args.repository,
        tag=args.tag,
        ipa_name=args.ipa.name,
        notes=args.notes,
    )
    args.output.write_text(json.dumps(source, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
