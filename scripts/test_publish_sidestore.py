"""Local unit tests for scripts/publish_sidestore.py and codemagic.yaml (no network calls)."""
from __future__ import annotations

import base64
import json
import os
import plistlib
import re
import struct
import sys
import tempfile
import unittest
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import publish_sidestore as ps  # noqa: E402


def make_png(width: int, height: int, extra_bytes: int = 0) -> bytes:
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + struct.pack(">I", len(ihdr)) + b"IHDR" + ihdr + b"\x00" * (4 + extra_bytes)


def make_mock_ipa(
    path: Path,
    info: dict[str, Any],
    entitlements: dict[str, Any] | None = None,
    icons: dict[str, bytes] | None = None,
    binary_plist: bool = True,
) -> Path:
    fmt = plistlib.FMT_BINARY if binary_plist else plistlib.FMT_XML
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("Payload/Sone.app/Info.plist", plistlib.dumps(info, fmt=fmt))
        archive.writestr("Payload/Sone.app/Sone", b"\xcf\xfa\xed\xfe" + b"\x00" * 64)
        if entitlements is not None:
            archive.writestr(
                "Payload/Sone.app/archived-expanded-entitlements.xcent",
                plistlib.dumps(entitlements, fmt=plistlib.FMT_XML),
            )
        for name, data in (icons or {}).items():
            archive.writestr(f"Payload/Sone.app/{name}", data)
    return path


def parse_yaml_strict(text: str) -> Any:
    """Strict YAML parser for CI workflow files when PyYAML is not installed."""
    try:
        import yaml  # type: ignore

        return yaml.safe_load(text)
    except ImportError:
        pass

    lines = text.splitlines()
    for idx, line in enumerate(lines, start=1):
        if "\t" in line:
            raise ValueError(f"Tab character not allowed in YAML (line {idx})")

    def parse_scalar(raw: str) -> Any:
        val = raw.strip()
        if not val:
            return ""
        if val.startswith("[") and val.endswith("]"):
            inner = val[1:-1].strip()
            return [] if not inner else [parse_scalar(part) for part in inner.split(",")]
        if (val.startswith('"') and val.endswith('"')) or (val.startswith("'") and val.endswith("'")):
            if len(val) < 2:
                raise ValueError(f"Unclosed quote: {raw}")
            return val[1:-1]
        if val.startswith(('"', "'")):
            raise ValueError(f"Unclosed quote: {raw}")
        if re.fullmatch(r"-?\d+", val):
            return int(val)
        if val in ("true", "false"):
            return val == "true"
        return val

    def parse_block(index: int, min_indent: int) -> tuple[Any, int]:
        while index < len(lines) and (not lines[index].strip() or lines[index].lstrip().startswith("#")):
            index += 1
        if index >= len(lines):
            return None, index

        indent = len(lines[index]) - len(lines[index].lstrip(" "))
        if indent < min_indent:
            return None, index

        if lines[index][indent:].startswith("- "):
            items: list[Any] = []
            while index < len(lines):
                if not lines[index].strip() or lines[index].lstrip().startswith("#"):
                    index += 1
                    continue
                cur_indent = len(lines[index]) - len(lines[index].lstrip(" "))
                if cur_indent < indent:
                    break
                if cur_indent != indent or not lines[index][cur_indent:].startswith("- "):
                    raise ValueError(f"Invalid sequence indentation at line {index + 1}")
                rest = lines[index][cur_indent + 2 :]
                if ":" in rest and not rest.startswith(('"', "'")):
                    key, _, val = rest.partition(":")
                    entry: dict[str, Any] = {}
                    index += 1
                    entry[key.strip()], index = _parse_value(val, index, cur_indent + 2)
                    while index < len(lines):
                        if not lines[index].strip() or lines[index].lstrip().startswith("#"):
                            index += 1
                            continue
                        sub_indent = len(lines[index]) - len(lines[index].lstrip(" "))
                        if sub_indent <= cur_indent:
                            break
                        if sub_indent != cur_indent + 2:
                            raise ValueError(f"Unexpected mapping indentation at line {index + 1}")
                        sub_line = lines[index][sub_indent:]
                        if ":" not in sub_line:
                            raise ValueError(f"Expected key: value at line {index + 1}")
                        sk, _, sv = sub_line.partition(":")
                        sk = sk.strip()
                        if sk in entry:
                            raise ValueError(f"Duplicate YAML key '{sk}' at line {index + 1}")
                        index += 1
                        entry[sk], index = _parse_value(sv, index, sub_indent)
                    items.append(entry)
                else:
                    items.append(parse_scalar(rest))
                    index += 1
            return items, index

        mapping: dict[str, Any] = {}
        while index < len(lines):
            if not lines[index].strip() or lines[index].lstrip().startswith("#"):
                index += 1
                continue
            cur_indent = len(lines[index]) - len(lines[index].lstrip(" "))
            if cur_indent < indent:
                break
            if cur_indent != indent:
                raise ValueError(f"Invalid mapping indentation at line {index + 1}")
            content = lines[index][cur_indent:]
            if ":" not in content:
                raise ValueError(f"Expected key: value at line {index + 1}")
            key, _, val = content.partition(":")
            key = key.strip()
            if key in mapping:
                raise ValueError(f"Duplicate YAML key '{key}' at line {index + 1}")
            index += 1
            mapping[key], index = _parse_value(val, index, cur_indent)
        return mapping, index

    def _parse_value(val: str, index: int, parent_indent: int) -> tuple[Any, int]:
        stripped = val.strip()
        if stripped in ("|", "|-", "|+"):
            block_lines: list[str] = []
            block_indent: int | None = None
            while index < len(lines):
                line = lines[index]
                if not line.strip():
                    block_lines.append("")
                    index += 1
                    continue
                cur_indent = len(line) - len(line.lstrip(" "))
                if cur_indent <= parent_indent:
                    break
                if block_indent is None:
                    block_indent = cur_indent
                if cur_indent < block_indent:
                    raise ValueError(f"Invalid literal block indentation at line {index + 1}")
                block_lines.append(line[block_indent:])
                index += 1
            return "\n".join(block_lines) + "\n", index
        if stripped == "":
            return parse_block(index, parent_indent + 1)
        return parse_scalar(stripped), index

    parsed, end_idx = parse_block(0, 0)
    while end_idx < len(lines) and (not lines[end_idx].strip() or lines[end_idx].lstrip().startswith("#")):
        end_idx += 1
    if end_idx != len(lines):
        raise ValueError(f"Unexpected trailing YAML at line {end_idx + 1}")
    return parsed


class PublishSideStoreTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.tmp_path = Path(self.tmp.name)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def test_resolve_version_uses_project_yml_major_minor(self) -> None:
        self.assertEqual(ps.resolve_version(ROOT / "project.yml", "42"), "1.0.42")
        custom_yml = self.tmp_path / "project.yml"
        custom_yml.write_text('settings:\n  base:\n    MARKETING_VERSION: "2.3.9"\n', encoding="utf-8")
        self.assertEqual(ps.resolve_version(custom_yml, "7"), "2.3.7")
        self.assertEqual(ps.resolve_version(self.tmp_path / "missing.yml", "15"), "1.0.15")

    def test_side_store_counter_survives_reset_and_ignores_other_apps(self) -> None:
        source = {"apps": [
            {"bundleIdentifier": "other", "versions": [{"version": "2.0.999", "buildVersion": "999"}]},
            {"bundleIdentifier": ps.SONE_BUNDLE, "versions": [
                {"version": "1.0.33", "buildVersion": "33"},
                {"version": "1.0.32", "buildVersion": "32"},
            ]},
        ]}
        self.assertEqual(ps.next_build(source, "1"), 34)
        self.assertEqual(ps.next_build(source, "33"), 34)
        self.assertEqual(ps.next_build(source, "35"), 35)
        with self.assertRaises(ValueError):
            ps.next_build({"apps": []}, "34")

    def test_missing_source_stops_before_upload(self) -> None:
        client = mock.Mock()
        client.get_file.return_value = None
        with self.assertRaises(ValueError):
            ps.read_source(client, "main")

    def test_read_ipa_metadata_and_entitlements(self) -> None:
        info = {
            "CFBundleDisplayName": "Sone",
            "CFBundleIdentifier": "com.dim4ikass.sone",
            "CFBundleShortVersionString": "1.0.42",
            "CFBundleVersion": "42",
            "MinimumOSVersion": "18.0",
            "NSPhotoLibraryUsageDescription": "Pick wallpaper photos.",
            "NSLocalNetworkUsageDescription": "Connect to sync server.",
            "UIBackgroundModes": ["audio"],
        }
        ipa = make_mock_ipa(
            self.tmp_path / "Sone.ipa",
            info=info,
            entitlements={"keychain-access-groups": ["$(AppIdentifierPrefix)com.dim4ikass.sone"]},
        )
        meta = ps.read_ipa_metadata(ipa)
        self.assertEqual(meta["name"], "Sone")
        self.assertEqual(meta["bundle_id"], "com.dim4ikass.sone")
        self.assertEqual(meta["version"], "1.0.42")
        self.assertEqual(meta["build_version"], "42")
        self.assertEqual(meta["min_os_version"], "18.0")
        self.assertEqual(meta["size"], ipa.stat().st_size)
        self.assertEqual(
            meta["privacy"],
            {
                "NSLocalNetworkUsageDescription": "Connect to sync server.",
                "NSPhotoLibraryUsageDescription": "Pick wallpaper photos.",
            },
        )
        self.assertEqual(meta["entitlements"], ["keychain-access-groups"])

    def test_extract_app_icon_prefers_largest_png(self) -> None:
        icon_dir = self.tmp_path / "AppIcon.appiconset"
        icon_dir.mkdir()
        small = make_png(120, 120, extra_bytes=200)
        large = make_png(1024, 1024, extra_bytes=10)
        (icon_dir / "Icon-120.png").write_bytes(small)
        (icon_dir / "AppIcon.png").write_bytes(large)

        ipa = make_mock_ipa(
            self.tmp_path / "Sone.ipa",
            info={
                "CFBundleIdentifier": "com.dim4ikass.sone",
                "CFBundleShortVersionString": "1.0.1",
                "CFBundleVersion": "1",
                "MinimumOSVersion": "18.0",
            },
            icons={"AppIcon60x60@3x.png": make_png(180, 180)},
        )
        self.assertEqual(ps.extract_app_icon(ipa, icon_dir), large)
        # Fallback to IPA when icon_dir is missing
        self.assertEqual(ps.extract_app_icon(ipa, self.tmp_path / "missing"), make_png(180, 180))

    def test_build_source_v2_schema_dedup_and_cap_10(self) -> None:
        meta = {
            "name": "Sone",
            "bundle_id": "com.dim4ikass.sone",
            "version": "1.0.12",
            "build_version": "12",
            "min_os_version": "18.0",
            "size": 12345678,
            "privacy": {"NSPhotoLibraryUsageDescription": "Wallpapers only."},
            "entitlements": [],
        }
        existing_versions = [
            # Duplicate of the incoming version that must be replaced and not duplicated.
            {
                "version": "1.0.12",
                "buildVersion": "12",
                "date": "2026-01-01T00:00:00Z",
                "localizedDescription": "Old notes",
                "downloadURL": "https://example.invalid/old.ipa",
                "size": 1,
                "minOSVersion": "18.0",
            },
            *[
                {
                    "version": f"1.0.{n}",
                    "buildVersion": str(n),
                    "date": f"2026-01-{n:02d}T10:00:00Z",
                    "localizedDescription": f"Build {n}",
                    "downloadURL": f"https://github.com/Dim4ikass/sone-releases/releases/download/v1.0.{n}/Sone.ipa",
                    "size": 1000 + n,
                    "minOSVersion": "18.0",
                }
                for n in range(11, 0, -1)
            ],
        ]
        existing_source = {"apps": [{"bundleIdentifier": "com.dim4ikass.sone", "versions": existing_versions}]}
        fixed_now = datetime(2026, 12, 25, 18, 30, 45, 999999, tzinfo=timezone.utc)

        source = ps.build_source(
            meta=meta,
            repo="Dim4ikass/sone-releases",
            branch="main",
            tag="v1.0.12",
            asset_name="Sone.ipa",
            notes="- feat: new release (abc1234)",
            existing_source=existing_source,
            now=fixed_now,
        )

        # Root v2 fields
        self.assertEqual(source["name"], "Sone")
        self.assertEqual(source["identifier"], "com.dim4ikass.sone.source")
        self.assertEqual(source["iconURL"], "https://raw.githubusercontent.com/Dim4ikass/sone-releases/main/icon.png")
        self.assertTrue(source["subtitle"])
        self.assertTrue(source["description"])
        self.assertRegex(source["tintColor"], r"^#[0-9A-Fa-f]{6}$")
        self.assertEqual(len(source["apps"]), 1)

        # App entry fields
        app = source["apps"][0]
        self.assertEqual(app["name"], "Sone")
        self.assertEqual(app["bundleIdentifier"], "com.dim4ikass.sone")
        self.assertEqual(app["developerName"], "Dim4ikass")
        self.assertEqual(app["iconURL"], source["iconURL"])
        self.assertEqual(app["tintColor"], source["tintColor"])
        self.assertTrue(app["subtitle"])
        self.assertTrue(app["localizedDescription"])
        self.assertEqual(app["appPermissions"], {"entitlements": [], "privacy": meta["privacy"]})

        # Versions: newest first, deduplicated, capped at 10
        versions = app["versions"]
        self.assertEqual(len(versions), 10)
        self.assertEqual([v["buildVersion"] for v in versions], [str(n) for n in range(12, 2, -1)])
        latest = versions[0]
        self.assertEqual(latest["version"], "1.0.12")
        self.assertEqual(latest["buildVersion"], "12")
        self.assertEqual(latest["date"], "2026-12-25T18:30:45Z")
        self.assertEqual(latest["localizedDescription"], "- feat: new release (abc1234)")
        self.assertEqual(
            latest["downloadURL"],
            "https://github.com/Dim4ikass/sone-releases/releases/download/v1.0.12/Sone.ipa",
        )
        self.assertEqual(latest["size"], 12345678)
        self.assertEqual(latest["minOSVersion"], "18.0")

    def test_incomplete_mix_bundle_is_rejected(self) -> None:
        ipa = make_mock_ipa(self.tmp_path / "incomplete.ipa", {})
        with self.assertRaisesRegex(ValueError, "Mix-liquidGlass-0"):
            ps.verify_mix_art(ipa)

    def test_publish_end_to_end_with_mocked_github_api(self) -> None:
        ipa = make_mock_ipa(
            self.tmp_path / "Sone.ipa",
            info={
                "CFBundleDisplayName": "Sone",
                "CFBundleIdentifier": "com.dim4ikass.sone",
                "CFBundleShortVersionString": "1.0.9",
                "CFBundleVersion": "9",
                "MinimumOSVersion": "18.0",
                "NSPhotoLibraryUsageDescription": "Photos for wallpapers.",
            },
        )
        with zipfile.ZipFile(ipa, "a") as archive:
            for image in (ROOT / "Sone" / "MixArt").glob("*.jpg"):
                archive.write(image, f"Payload/Sone.app/{image.name}")
        icon_dir = self.tmp_path / "AppIcon.appiconset"
        icon_dir.mkdir()
        icon_bytes = make_png(1024, 1024)
        (icon_dir / "AppIcon.png").write_bytes(icon_bytes)
        output_path = self.tmp_path / "source.json"

        calls: list[tuple[str, str]] = []

        def fake_request(self_client: ps.GitHubClient, method: str, url: str, **kwargs: Any) -> tuple[int, Any]:
            calls.append((method, url))
            if method == "GET" and "/contents/icon.png" in url:
                return 200, {"sha": ps.git_blob_sha(icon_bytes)}
            if method == "GET" and "/releases/tags/v1.0.9" in url:
                return 404, None
            if method == "POST" and url.endswith("/releases"):
                return 201, {
                    "id": 99,
                    "upload_url": "https://uploads.github.com/repos/Dim4ikass/sone-releases/releases/99/assets{?name,label}",
                }
            if method == "POST" and "uploads.github.com" in url:
                self.assertEqual(kwargs.get("raw_data"), ipa.read_bytes())
                return 201, {"id": 500}
            if method == "GET" and "/contents/source.json" in url:
                old = {"apps": [{"bundleIdentifier": "com.dim4ikass.sone", "versions": []}]}
                encoded = base64.b64encode(json.dumps(old).encode("utf-8")).decode("ascii")
                return 200, {"sha": "oldsha", "content": encoded}
            if method == "PUT" and "/contents/source.json" in url:
                self.assertEqual(kwargs["payload"]["sha"], "oldsha")
                return 200, {"content": {"sha": "newsha"}}
            raise AssertionError(f"Unexpected API call: {method} {url}")

        args = mock.MagicMock(
            ipa=ipa,
            repo="Dim4ikass/sone-releases",
            branch="main",
            asset_name="Sone.ipa",
            icon_dir=icon_dir,
            entitlements=None,
            notes="- fix: smooth playback (1234567)",
            output=output_path,
        )
        with mock.patch.dict(os.environ, {"GITHUB_RELEASES_TOKEN": "ghp_secret_test_token"}), mock.patch.object(
            ps.GitHubClient, "_request", autospec=True, side_effect=fake_request
        ):
            source = ps.publish(args)

        self.assertTrue(output_path.is_file())
        self.assertEqual(json.loads(output_path.read_text(encoding="utf-8")), source)
        # icon.png SHA matched so no PUT /contents/icon.png was issued.
        self.assertFalse(any(m == "PUT" and "icon.png" in u for m, u in calls))
        self.assertTrue(any(m == "POST" and "uploads.github.com" in u for m, u in calls))
        self.assertTrue(any(m == "PUT" and "source.json" in u for m, u in calls))

        # A duplicate or late build must leave the active IPA and its source entry intact.
        with mock.patch.object(ps, "release_client") as make_client, mock.patch.object(
            ps, "read_source", return_value=({"sha": "latest"}, source)
        ):
            with self.assertRaisesRegex(ValueError, "already available"):
                ps.publish(args)
            make_client.return_value.sync_file.assert_not_called()
            make_client.return_value.publish_release.assert_not_called()

    def test_codemagic_yaml_valid_and_wired_correctly(self) -> None:
        raw = (ROOT / "codemagic.yaml").read_text(encoding="utf-8")
        doc = parse_yaml_strict(raw)
        workflow = doc["workflows"]["sone-ios"]

        self.assertIn("sone_releases", workflow["environment"]["groups"])
        scripts = workflow["scripts"]
        self.assertIn("--next-build", scripts[0]["script"])
        self.assertGreaterEqual(len(scripts), 4)

        ipa_idx = next(i for i, step in enumerate(scripts) if "zip -qry Sone.ipa Payload" in step["script"])
        pub_idx = next(i for i, step in enumerate(scripts) if "scripts/publish_sidestore.py --ipa" in step["script"] or "publish_sidestore.py" in step["script"] and "--ipa Sone.ipa" in step["script"])
        self.assertEqual(pub_idx, len(scripts) - 1, "Publish script must be the final step")
        self.assertGreater(pub_idx, ipa_idx, "Publish step must run after IPA creation")

        # Ensure the token is never echoed or printed anywhere in codemagic.yaml.
        self.assertNotIn("GITHUB_RELEASES_TOKEN", raw)
        self.assertIn("Sone.ipa", workflow["artifacts"])
        self.assertIn("source.json", workflow["artifacts"])

    def test_release_replaces_existing_asset_and_handles_422_fallback(self) -> None:
        ipa = make_mock_ipa(
            self.tmp_path / "Sone.ipa",
            info={
                "CFBundleIdentifier": "com.dim4ikass.sone",
                "CFBundleShortVersionString": "1.0.5",
                "CFBundleVersion": "5",
                "MinimumOSVersion": "18.0",
            },
        )
        client = ps.GitHubClient("Dim4ikass/sone-releases", "secret_tok")
        seen: list[tuple[str, str]] = []

        def replace_existing(_self: ps.GitHubClient, method: str, url: str, **kwargs: Any) -> tuple[int, Any]:
            seen.append((method, url))
            if method == "GET" and url.endswith("/releases/tags/v1.0.5"):
                return 200, {"id": 77, "assets": [{"id": 88, "name": "Sone.ipa"}]}
            if method == "DELETE" and url.endswith("/releases/assets/88"):
                return 204, None
            if method == "PATCH" and url.endswith("/releases/77"):
                return 200, {"id": 77, "upload_url": "https://uploads.github.com/r/77/assets{?name}"}
            if method == "POST" and "uploads.github.com/r/77/assets?name=Sone.ipa" in url:
                return 201, {"id": 89}
            raise AssertionError(f"Unexpected call: {method} {url}")

        with mock.patch.object(ps.GitHubClient, "_request", autospec=True, side_effect=replace_existing):
            tag = client.publish_release("v1.0.5", "v1.0.5-b5", "Sone 1.0.5", "notes", "main", ipa, "Sone.ipa")
        self.assertEqual(tag, "v1.0.5")
        self.assertTrue(any(m == "DELETE" and u.endswith("/releases/assets/88") for m, u in seen))

        def conflict_fallback(_self: ps.GitHubClient, method: str, url: str, **kwargs: Any) -> tuple[int, Any]:
            if method == "GET" and "/releases/tags/" in url:
                return 404, None
            if method == "POST" and url.endswith("/releases"):
                if kwargs["payload"]["tag_name"] == "v1.0.5":
                    raise ps.GitHubAPIError(422, url, "already_exists")
                return 201, {"id": 78, "upload_url": "https://uploads.github.com/r/78/assets{?name}"}
            if method == "POST" and "uploads.github.com/r/78/assets?name=Sone.ipa" in url:
                return 201, {"id": 90}
            raise AssertionError(f"Unexpected call: {method} {url}")

        with mock.patch.object(ps.GitHubClient, "_request", autospec=True, side_effect=conflict_fallback):
            tag = client.publish_release("v1.0.5", "v1.0.5-b5", "Sone 1.0.5", "notes", "main", ipa, "Sone.ipa")
        self.assertEqual(tag, "v1.0.5-b5")

    def test_real_repo_icon_is_valid_1024_png(self) -> None:
        ipa = make_mock_ipa(
            self.tmp_path / "Sone.ipa",
            info={
                "CFBundleIdentifier": "com.dim4ikass.sone",
                "CFBundleShortVersionString": "1.0.1",
                "CFBundleVersion": "1",
                "MinimumOSVersion": "18.0",
            },
        )
        icon_bytes = ps.extract_app_icon(ipa, ROOT / ps.DEFAULT_ICON_DIR)
        self.assertEqual(ps.png_area(icon_bytes), 1024 * 1024)


if __name__ == "__main__":
    unittest.main()
