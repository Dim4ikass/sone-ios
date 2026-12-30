"""Publishes an unsigned Sone IPA as a GitHub release and updates SideStore/AltStore v2 source.json.

Uses only the Python 3 standard library (macOS/Codemagic compatible).
Reads GITHUB_RELEASES_TOKEN from the environment and never prints or writes it.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import plistlib
import re
import struct
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Optional

DEFAULT_REPO = "Dim4ikass/sone-releases"
DEFAULT_BRANCH = "main"
DEFAULT_ASSET_NAME = "Sone.ipa"
SONE_BUNDLE = "com.dim4ikass.sone"
DEFAULT_ICON_DIR = Path("Sone/Assets.xcassets/AppIcon.appiconset")
MAX_VERSIONS = 10
DEFAULT_TINT_COLOR = "#4A7DFF"
SOURCE_SUBTITLE = "Music player for iPhone"
SOURCE_DESCRIPTION = "Official Sone iOS builds for SideStore and AltStore."
APP_DESCRIPTION = "Music player for iPhone with offline library, playlists, radio, equalizer, and cloud sync."

INFO_PLIST_RE = re.compile(r"^Payload/[^/]+\.app/Info\.plist$")
ENTITLEMENTS_RE = re.compile(
    r"^Payload/[^/]+\.app/(?:archived-expanded-entitlements\.xcent|[^/]+\.entitlements)$"
)
MOBILEPROVISION_RE = re.compile(r"^Payload/[^/]+\.app/embedded\.mobileprovision$")
IPA_PNG_RE = re.compile(r"^Payload/[^/]+\.app/[^/]+\.png$", re.IGNORECASE)
MARKETING_VERSION_RE = re.compile(r"^\s*MARKETING_VERSION\s*:\s*['\"]?(\d+\.\d+)(?:\.\d+)*['\"]?", re.MULTILINE)
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


class GitHubAPIError(RuntimeError):
    def __init__(self, status: int, url: str, detail: str) -> None:
        super().__init__(f"GitHub API {status} for {url}: {detail}")
        self.status = status
        self.url = url
        self.detail = detail


def resolve_version(project_yml: Path, build_number: str) -> str:
    """Derives `<major>.<minor>.<build>` from project.yml's MARKETING_VERSION (fallback `1.0`)."""
    cleaned_build = str(build_number).strip()
    if not cleaned_build:
        raise ValueError("Build number must not be empty")
    major_minor = "1.0"
    if project_yml.is_file():
        match = MARKETING_VERSION_RE.search(project_yml.read_text(encoding="utf-8"))
        if match:
            major_minor = match.group(1)
    return f"{major_minor}.{cleaned_build}"


def git_blob_sha(data: bytes) -> str:
    header = f"blob {len(data)}\0".encode("ascii")
    return hashlib.sha1(header + data).hexdigest()


def png_area(data: bytes) -> int:
    if len(data) >= 24 and data[:8] == PNG_SIGNATURE and data[12:16] == b"IHDR":
        width, height = struct.unpack(">II", data[16:24])
        return width * height
    return 0


def extract_app_icon(ipa: Path, icon_dir: Optional[Path] = None) -> bytes:
    """Picks the largest PNG from AppIcon.appiconset, falling back to PNGs inside the IPA."""
    candidates: list[tuple[tuple[int, int, int], bytes]] = []
    if icon_dir and icon_dir.is_dir():
        for png_path in sorted(icon_dir.glob("*.png")):
            data = png_path.read_bytes()
            if data:
                candidates.append(((1, png_area(data), len(data)), data))
    if candidates:
        return max(candidates, key=lambda item: item[0])[1]

    with zipfile.ZipFile(ipa) as archive:
        for name in archive.namelist():
            if not IPA_PNG_RE.match(name):
                continue
            data = archive.read(name)
            if not data:
                continue
            is_icon = 1 if "icon" in Path(name).name.lower() else 0
            candidates.append(((is_icon, png_area(data), len(data)), data))
    if not candidates:
        raise FileNotFoundError(f"No PNG app icon found in {icon_dir} or {ipa}")
    return max(candidates, key=lambda item: item[0])[1]


def extract_entitlements(archive: zipfile.ZipFile, entitlements_path: Optional[Path] = None) -> list[str]:
    keys: set[str] = set()
    if entitlements_path and entitlements_path.is_file():
        parsed = plistlib.loads(entitlements_path.read_bytes())
        if isinstance(parsed, dict):
            keys.update(str(k) for k in parsed.keys())

    for name in archive.namelist():
        if ENTITLEMENTS_RE.match(name):
            try:
                parsed = plistlib.loads(archive.read(name))
                if isinstance(parsed, dict):
                    keys.update(str(k) for k in parsed.keys())
            except Exception:
                pass
        elif MOBILEPROVISION_RE.match(name):
            raw = archive.read(name)
            start = raw.find(b"<plist")
            end = raw.find(b"</plist>")
            if start != -1 and end != -1:
                try:
                    parsed = plistlib.loads(raw[start : end + len(b"</plist>")])
                    ent = parsed.get("Entitlements") if isinstance(parsed, dict) else None
                    if isinstance(ent, dict):
                        keys.update(str(k) for k in ent.keys())
                except Exception:
                    pass
    return sorted(keys)


def read_ipa_metadata(ipa: Path, entitlements_path: Optional[Path] = None) -> dict[str, Any]:
    with zipfile.ZipFile(ipa) as archive:
        names = [name for name in archive.namelist() if INFO_PLIST_RE.match(name)]
        if len(names) != 1:
            raise ValueError(f"Expected exactly one Info.plist in {ipa}, found: {names}")
        info = plistlib.loads(archive.read(names[0]))
        entitlements = extract_entitlements(archive, entitlements_path)

    required = ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion", "MinimumOSVersion")
    missing = [key for key in required if not info.get(key)]
    if missing:
        raise ValueError(f"Info.plist is missing required keys: {', '.join(missing)}")

    privacy = {
        key: value
        for key, value in sorted(info.items())
        if key.startswith("NS") and key.endswith("UsageDescription") and isinstance(value, str)
    }
    return {
        "name": str(info.get("CFBundleDisplayName") or info.get("CFBundleName") or "Sone"),
        "bundle_id": str(info["CFBundleIdentifier"]),
        "version": str(info["CFBundleShortVersionString"]),
        "build_version": str(info["CFBundleVersion"]),
        "min_os_version": str(info["MinimumOSVersion"]),
        "size": ipa.stat().st_size,
        "privacy": privacy,
        "entitlements": entitlements,
    }


def get_recent_commit_notes(max_commits: int = 5, cwd: Optional[Path] = None) -> str:
    for extra in (["--no-merges"], []):
        result = subprocess.run(
            ["git", "log", f"-n{max_commits}", *extra, "--pretty=format:- %s (%h)"],
            cwd=str(cwd) if cwd else None,
            capture_output=True,
            text=True,
            check=False,
        )
        if result.returncode == 0 and result.stdout.strip():
            return result.stdout.strip()
    return ""


def merge_versions(
    new_entry: dict[str, Any],
    existing_versions: list[dict[str, Any]],
    limit: int = MAX_VERSIONS,
) -> list[dict[str, Any]]:
    key = (str(new_entry.get("version", "")), str(new_entry.get("buildVersion", "")))
    merged = [new_entry]
    seen = {key}
    for item in existing_versions:
        if not isinstance(item, dict):
            continue
        item_key = (str(item.get("version", "")), str(item.get("buildVersion", "")))
        if item_key in seen:
            continue
        seen.add(item_key)
        merged.append(item)
        if len(merged) >= limit:
            break
    return merged[:limit]


def build_source(
    meta: dict[str, Any],
    repo: str,
    branch: str,
    tag: str,
    asset_name: str,
    notes: str,
    existing_source: Optional[dict[str, Any]] = None,
    now: Optional[datetime] = None,
) -> dict[str, Any]:
    owner = repo.split("/", 1)[0]
    icon_url = f"https://raw.githubusercontent.com/{repo}/{branch}/icon.png"
    download_url = f"https://github.com/{repo}/releases/download/{tag}/{asset_name}"
    timestamp = (now or datetime.now(timezone.utc)).astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    new_version = {
        "version": meta["version"],
        "buildVersion": meta["build_version"],
        "date": timestamp,
        "localizedDescription": notes.strip() or f"Build {meta['build_version']}",
        "downloadURL": download_url,
        "size": int(meta["size"]),
        "minOSVersion": meta["min_os_version"],
    }

    existing_versions: list[dict[str, Any]] = []
    other_apps: list[dict[str, Any]] = []
    if isinstance(existing_source, dict) and isinstance(existing_source.get("apps"), list):
        for app in existing_source["apps"]:
            if not isinstance(app, dict):
                continue
            if app.get("bundleIdentifier") == meta["bundle_id"] and not existing_versions:
                if isinstance(app.get("versions"), list):
                    existing_versions = app["versions"]
            else:
                other_apps.append(app)

    app_entry = {
        "name": meta["name"],
        "bundleIdentifier": meta["bundle_id"],
        "developerName": owner,
        "subtitle": SOURCE_SUBTITLE,
        "localizedDescription": APP_DESCRIPTION,
        "iconURL": icon_url,
        "tintColor": DEFAULT_TINT_COLOR,
        "versions": merge_versions(new_version, existing_versions, limit=MAX_VERSIONS),
        "appPermissions": {
            "entitlements": meta["entitlements"],
            "privacy": meta["privacy"],
        },
    }
    return {
        "name": meta["name"],
        "subtitle": SOURCE_SUBTITLE,
        "description": SOURCE_DESCRIPTION,
        "iconURL": icon_url,
        "tintColor": DEFAULT_TINT_COLOR,
        "identifier": f"{meta['bundle_id']}.source",
        "apps": [app_entry, *other_apps],
    }


class GitHubClient:
    def __init__(self, repo: str, token: str) -> None:
        self.repo = repo
        self._token = token
        self.api_base = f"https://api.github.com/repos/{repo}"

    def _request(
        self,
        method: str,
        url: str,
        payload: Optional[dict[str, Any]] = None,
        raw_data: Optional[bytes] = None,
        content_type: Optional[str] = None,
        allow_404: bool = False,
        timeout: int = 30,
    ) -> tuple[int, Any]:
        headers = {
            "Authorization": f"Bearer {self._token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "sone-ios-publisher",
        }
        data: Optional[bytes] = raw_data
        if payload is not None:
            data = json.dumps(payload).encode("utf-8")
            headers["Content-Type"] = "application/json"
        elif content_type:
            headers["Content-Type"] = content_type
        if data is not None:
            headers["Content-Length"] = str(len(data))

        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                body = resp.read()
                return resp.status, (json.loads(body.decode("utf-8")) if body else None)
        except urllib.error.HTTPError as exc:
            if allow_404 and exc.code == 404:
                return 404, None
            detail = exc.read().decode("utf-8", errors="replace")[:400].replace(self._token, "***")
            raise GitHubAPIError(exc.code, url, detail) from None

    def get_file(self, path: str, branch: str) -> Optional[dict[str, Any]]:
        url = f"{self.api_base}/contents/{urllib.parse.quote(path)}?ref={urllib.parse.quote(branch)}"
        status, data = self._request("GET", url, allow_404=True)
        return data if status == 200 and isinstance(data, dict) else None

    def sync_file(
        self,
        path: str,
        data: bytes,
        message: str,
        branch: str,
        existing: Optional[dict[str, Any]] = None,
        fetch_existing: bool = True,
    ) -> bool:
        current = self.get_file(path, branch) if (existing is None and fetch_existing) else existing
        if current and current.get("sha") == git_blob_sha(data):
            return False
        payload: dict[str, Any] = {
            "message": message,
            "content": base64.b64encode(data).decode("ascii"),
            "branch": branch,
        }
        if current and current.get("sha"):
            payload["sha"] = current["sha"]
        url = f"{self.api_base}/contents/{urllib.parse.quote(path)}"
        self._request("PUT", url, payload=payload)
        return True

    def _prepare_release(self, tag: str, name: str, body: str, branch: str, asset_name: str) -> dict[str, Any]:
        tag_url = f"{self.api_base}/releases/tags/{urllib.parse.quote(tag)}"
        status, existing = self._request("GET", tag_url, allow_404=True)
        if status == 200 and isinstance(existing, dict):
            for asset in existing.get("assets", []):
                if asset.get("name") == asset_name and asset.get("id") is not None:
                    self._request("DELETE", f"{self.api_base}/releases/assets/{asset['id']}")
            _, updated = self._request(
                "PATCH",
                f"{self.api_base}/releases/{existing['id']}",
                payload={"name": name, "body": body, "draft": False, "prerelease": False, "make_latest": "true"},
            )
            return updated
        _, created = self._request(
            "POST",
            f"{self.api_base}/releases",
            payload={
                "tag_name": tag,
                "target_commitish": branch,
                "name": name,
                "body": body,
                "draft": False,
                "prerelease": False,
                "make_latest": "true",
            },
        )
        return created

    def publish_release(
        self, tag: str, fallback_tag: str, name: str, body: str, branch: str, ipa_path: Path, asset_name: str
    ) -> str:
        chosen_tag = tag
        try:
            release = self._prepare_release(tag, name, body, branch, asset_name)
        except GitHubAPIError as exc:
            if exc.status == 422 and fallback_tag != tag:
                chosen_tag = fallback_tag
                release = self._prepare_release(fallback_tag, name, body, branch, asset_name)
            else:
                raise
        upload_base = re.sub(r"\{[^}]*\}$", "", str(release["upload_url"]))
        upload_url = f"{upload_base}?{urllib.parse.urlencode({'name': asset_name})}"
        self._request(
            "POST",
            upload_url,
            raw_data=ipa_path.read_bytes(),
            content_type="application/octet-stream",
            timeout=180,
        )
        return chosen_tag


def verify_mix_art(ipa: Path) -> None:
    """Check the actual SideStore payload before any release files are uploaded."""
    root = Path(__file__).resolve().parent.parent / "Sone" / "MixArt"
    with zipfile.ZipFile(ipa) as archive:
        entries = set(archive.namelist())
        for style in ("liquidGlass", "aero", "neon", "scrapbook", "silk", "blockworld"):
            for slot in range(10):
                name = f"Mix-{style}-{slot}.jpg"
                entry = f"Payload/Sone.app/{name}"
                if entry not in entries or archive.read(entry) != (root / name).read_bytes():
                    raise ValueError(f"Missing or changed mix artwork in IPA: {name}")


def release_client(repo: str) -> GitHubClient:
    token = os.environ.get("GITHUB_RELEASES_TOKEN", "").strip()
    if not token:
        raise SystemExit("Missing GITHUB_RELEASES_TOKEN environment variable.")
    return GitHubClient(repo, token)


def read_source(client: GitHubClient, branch: str) -> tuple[dict[str, Any], dict[str, Any]]:
    file = client.get_file("source.json", branch)
    if not file or not file.get("content") or not file.get("sha"):
        raise ValueError("Cannot verify the current SideStore source. Check the release repository and token.")
    source = json.loads(base64.b64decode(file["content"]))
    return file, source


def next_build(source: dict[str, Any], requested: str) -> int:
    """Keep Sone's 1.0.N version and CFBundleVersion ahead of every published build."""
    app = next((a for a in source["apps"] if a["bundleIdentifier"] == SONE_BUNDLE), None)
    if app is None:
        raise ValueError("Sone is missing from the SideStore source.")
    number = max(1, int(requested))
    for entry in app["versions"]:
        number = max(number, int(entry["buildVersion"]) + 1, int(entry["version"].split(".")[-1]) + 1)
    return number


def publish(args: argparse.Namespace) -> dict[str, Any]:
    client = release_client(args.repo)

    verify_mix_art(args.ipa)
    meta = read_ipa_metadata(args.ipa, args.entitlements)
    notes = args.notes if args.notes is not None else get_recent_commit_notes()
    if not notes.strip():
        notes = f"Build {meta['build_version']}"
    icon_bytes = extract_app_icon(args.ipa, args.icon_dir)

    # Another build may have published while Xcode was compiling. Check before any writes.
    existing_file, existing_source = read_source(client, args.branch)
    if meta["bundle_id"] != SONE_BUNDLE or meta["version"] != resolve_version(
        Path(__file__).resolve().parents[1] / "project.yml", meta["build_version"]
    ):
        raise ValueError("The IPA does not match Sone's bundle ID or marketing version.")
    if next_build(existing_source, meta["build_version"]) != int(meta["build_version"]):
        raise ValueError("A newer or equal Sone build is already available in SideStore.")
    icon_updated = client.sync_file("icon.png", icon_bytes, "chore: update app icon", args.branch)
    print(f"icon.png {'updated' if icon_updated else 'unchanged'} in {args.repo}@{args.branch}")

    primary_tag = f"v{meta['version']}"
    fallback_tag = f"v{meta['version']}-b{meta['build_version']}"
    release_tag = client.publish_release(
        tag=primary_tag,
        fallback_tag=fallback_tag,
        name=f"{meta['name']} {meta['version']}",
        body=notes,
        branch=args.branch,
        ipa_path=args.ipa,
        asset_name=args.asset_name,
    )
    print(f"Published release {release_tag} with {args.asset_name} ({meta['size']} bytes)")

    source = build_source(
        meta=meta,
        repo=args.repo,
        branch=args.branch,
        tag=release_tag,
        asset_name=args.asset_name,
        notes=notes,
        existing_source=existing_source,
    )
    serialized = (json.dumps(source, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    if args.output:
        args.output.write_bytes(serialized)

    client.sync_file(
        "source.json",
        serialized,
        f"chore: publish {meta['name']} {meta['version']} (build {meta['build_version']})",
        args.branch,
        existing=existing_file,
        fetch_existing=False,
    )
    print(f"Updated source.json in {args.repo}@{args.branch} ({len(source['apps'][0]['versions'])} versions)")
    return source


def main(argv: Optional[list[str]] = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--next-build", action="store_true", help="Print a build number ahead of SideStore")
    parser.add_argument("--resolve-version", type=Path, help="Print <major>.<minor>.<build> from project.yml and exit")
    parser.add_argument("--build-number", help="Build number used with --resolve-version")
    parser.add_argument("--ipa", type=Path, help="Path to built .ipa file")
    parser.add_argument("--repo", default=DEFAULT_REPO, help="Target GitHub repo (owner/name)")
    parser.add_argument("--branch", default=DEFAULT_BRANCH, help="Target GitHub branch")
    parser.add_argument("--asset-name", default=DEFAULT_ASSET_NAME, help="Release asset filename")
    parser.add_argument("--icon-dir", type=Path, default=DEFAULT_ICON_DIR, help="AppIcon.appiconset directory")
    parser.add_argument("--entitlements", type=Path, default=None, help="Optional .entitlements plist path")
    parser.add_argument("--notes", default=None, help="Override release notes")
    parser.add_argument("--output", type=Path, default=None, help="Write source.json locally as well")
    args = parser.parse_args(argv)

    if args.next_build:
        _, source = read_source(release_client(args.repo), args.branch)
        print(next_build(source, args.build_number or "1"))
        return

    if args.resolve_version is not None:
        if not args.build_number:
            parser.error("--build-number is required with --resolve-version")
        print(resolve_version(args.resolve_version, args.build_number))
        return

    if args.ipa is None:
        parser.error("--ipa is required unless --resolve-version is specified")
    publish(args)


if __name__ == "__main__":
    main()
