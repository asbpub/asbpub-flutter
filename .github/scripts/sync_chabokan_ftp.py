#!/usr/bin/env python3
"""Sync latest Flutter app releases from GitHub Releases directly to Chabokan FTP.

Only touches files inside `/app/download` (never any nginx config or parent site
HTML files). Supports `--dry-run --out-dir <dir>` to download, SHA256-verify,
and build the merged `version.json` locally without attempting an FTP upload.
"""
from __future__ import annotations

import argparse
import ftplib
import hashlib
import json
import os
import shutil
import sys
import tempfile
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

DEFAULT_API_URL = (
    "https://api.github.com/repos/asbpub/asbpub-flutter/releases?per_page=30"
)
DEFAULT_FALLBACK_BASE = "https://dl.asbpub.ir/download"
DEFAULT_REMOTE_DIR = "/app/download"

PLATFORM_META_FILES: dict[str, str] = {
    "android": "release-meta-android.json",
    "windows": "release-meta-windows.json",
    "macos": "release-meta-macos.json",
}

PLATFORM_BINARY_FILES: dict[str, tuple[str, ...]] = {
    "android": ("asbpub-arm64-v8a.apk", "asbpub-armeabi-v7a.apk"),
    "windows": ("AsbPub-Setup.exe",),
    "macos": ("asbpub-macos.dmg",),
}

ALL_PLATFORMS = ("android", "windows", "macos")


def _headers(token: str, accept: str) -> dict[str, str]:
    headers = {
        "User-Agent": "asbpub-chabokan-ftp-sync/1.0",
        "Accept": accept,
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest().lower()


def fetch_json(url: str, token: str, timeout: int = 25) -> Any:
    req = urllib.request.Request(
        url, headers=_headers(token, "application/vnd.github+json")
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8-sig"))


def download_asset(
    asset: dict[str, Any], dest: Path, token: str, timeout: int = 180
) -> None:
    asset_url = str(
        asset.get("browser_download_url") or asset.get("url") or ""
    ).strip()
    if not asset_url:
        raise ValueError(f"Asset {asset.get('name')} has no download URL")
    accept = (
        "application/octet-stream"
        if "api.github.com" in asset_url
        else "*/*"
    )
    req = urllib.request.Request(asset_url, headers=_headers(token, accept))
    tmp = dest.with_suffix(dest.suffix + ".part")
    with urllib.request.urlopen(req, timeout=timeout) as resp, tmp.open("wb") as out:
        shutil.copyfileobj(resp, out)
    tmp.replace(dest)


def _read_json(path: Path) -> dict[str, Any]:
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(data, dict):
        raise ValueError(f"Expected JSON object in {path.name}")
    return data


def _release_sort_key(rel: dict[str, Any]) -> tuple[str, int]:
    ts = str(rel.get("published_at") or rel.get("created_at") or "").strip()
    try:
        rid = int(rel.get("id") or 0)
    except (TypeError, ValueError):
        rid = 0
    return (ts, rid)


def select_latest_assets(
    releases: list[dict[str, Any]],
) -> tuple[dict[str, dict[str, Any]], dict[str, str]]:
    """Walk non-draft releases newest-to-oldest per platform independently."""
    selected: dict[str, dict[str, Any]] = {}
    bodies: dict[str, str] = {}
    resolved: set[str] = set()

    ordered = [r for r in releases if isinstance(r, dict) and not r.get("draft")]
    ordered.sort(key=_release_sort_key, reverse=True)

    for rel in ordered:
        raw_assets = rel.get("assets")
        if not isinstance(raw_assets, list) or not raw_assets:
            continue
        by_name = {
            str(a.get("name") or "").strip(): a
            for a in raw_assets
            if isinstance(a, dict) and a.get("name")
        }
        rel_body = str(rel.get("body") or "").strip()
        tag = str(rel.get("tag_name") or "release")

        for platform in ALL_PLATFORMS:
            if platform in resolved:
                continue
            wanted = (PLATFORM_META_FILES[platform],) + PLATFORM_BINARY_FILES[platform]
            matched = {name: by_name[name] for name in wanted if name in by_name}
            if matched and PLATFORM_META_FILES[platform] in matched:
                selected.update(matched)
                bodies[platform] = rel_body
                resolved.add(platform)
                print(f"[sync-chabokan-ftp] Selected {platform} from {tag}")

        if len(resolved) == len(ALL_PLATFORMS):
            break

    return selected, bodies


def build_merged_version_json(
    meta_by_platform: dict[str, dict[str, Any]],
    bodies: dict[str, str],
    fallback_base: str,
) -> dict[str, Any]:
    fb_base = fallback_base.strip().rstrip("/")
    version_data: dict[str, Any] = {}

    android_meta = meta_by_platform.get("android")
    if android_meta:
        urls_out: dict[str, str] = {}
        fallback_urls: dict[str, str] = {}
        raw_urls = android_meta.get("urls")
        if isinstance(raw_urls, dict):
            for arch, raw_name in raw_urls.items():
                if arch == "universal":
                    continue
                fname = Path(str(raw_name)).name
                if fname:
                    urls_out[arch] = f"/download/{fname}"
                    if fb_base:
                        fallback_urls[arch] = f"{fb_base}/{fname}"
        primary_file = Path(
            str(android_meta.get("url") or "asbpub-arm64-v8a.apk")
        ).name
        version_data["versionCode"] = int(android_meta.get("versionCode") or 0)
        version_data["versionName"] = str(android_meta.get("versionName") or "1.0")
        if android_meta.get("releasedAt"):
            version_data["releasedAt"] = str(android_meta["releasedAt"])
        version_data["url"] = f"/download/{primary_file}"
        primary_sha = str(android_meta.get("sha256") or "").strip().lower()
        if primary_sha:
            version_data["sha256"] = primary_sha
        if urls_out:
            version_data["urls"] = urls_out
        if isinstance(android_meta.get("sha256s"), dict):
            version_data["sha256s"] = {
                arch: str(val).strip().lower()
                for arch, val in android_meta["sha256s"].items()
                if arch != "universal"
            }
        if fb_base:
            version_data["fallbackUrl"] = f"{fb_base}/{primary_file}"
        if fallback_urls:
            version_data["fallbackUrls"] = fallback_urls
        notes = (
            str(android_meta.get("notes") or bodies.get("android") or "")
            .replace("\r\n", "\n")
            .strip()
        )
        if notes:
            version_data["notes"] = notes

    for platform, default_file in (
        ("windows", "AsbPub-Setup.exe"),
        ("macos", "asbpub-macos.dmg"),
    ):
        meta = meta_by_platform.get(platform)
        if not meta:
            continue
        fname = Path(str(meta.get("file") or default_file)).name
        sha = str(meta.get("sha256") or "").strip().lower()
        block: dict[str, Any] = {
            "versionCode": int(meta.get("versionCode") or 0),
            "versionName": str(meta.get("versionName") or "1.0"),
            "url": f"/download/{fname}",
        }
        if meta.get("releasedAt"):
            block["releasedAt"] = str(meta["releasedAt"])
        if sha:
            block["sha256"] = sha
        if fb_base:
            block["fallbackUrl"] = f"{fb_base}/{fname}"
        notes = (
            str(meta.get("notes") or bodies.get(platform) or "")
            .replace("\r\n", "\n")
            .strip()
        )
        if notes:
            block["notes"] = notes
        version_data[platform] = block

    return version_data


def expected_sha_for_binary(
    filename: str, meta_by_platform: dict[str, dict[str, Any]]
) -> str:
    if filename == "asbpub-arm64-v8a.apk":
        android = meta_by_platform.get("android") or {}
        sha256s = android.get("sha256s") or {}
        return str(sha256s.get("arm64-v8a") or android.get("sha256") or "").strip().lower()
    if filename == "asbpub-armeabi-v7a.apk":
        android = meta_by_platform.get("android") or {}
        sha256s = android.get("sha256s") or {}
        return str(sha256s.get("armeabi-v7a") or "").strip().lower()
    if filename == "AsbPub-Setup.exe":
        return str((meta_by_platform.get("windows") or {}).get("sha256") or "").strip().lower()
    if filename == "asbpub-macos.dmg":
        return str((meta_by_platform.get("macos") or {}).get("sha256") or "").strip().lower()
    return ""


def _connect_ftp(
    host: str, port: int, user: str, password: str, tls_mode: str
) -> ftplib.FTP:
    def open_tls() -> ftplib.FTP_TLS:
        ftps = ftplib.FTP_TLS()
        ftps.connect(host, port, timeout=45)
        ftps.auth()
        ftps.login(user, password)
        ftps.prot_p()
        ftps.set_pasv(True)
        return ftps

    def open_plain() -> ftplib.FTP:
        ftp = ftplib.FTP()
        ftp.connect(host, port, timeout=45)
        ftp.login(user, password)
        ftp.set_pasv(True)
        return ftp

    mode = tls_mode.strip().lower() or "auto"
    if mode == "true":
        return open_tls()
    if mode == "false":
        return open_plain()
    try:
        return open_tls()
    except Exception as exc:  # noqa: BLE001
        print(f"[sync-chabokan-ftp] FTPS handshake failed ({exc}); retrying plain FTP.")
        return open_plain()


def _ensure_remote_dir(ftp: ftplib.FTP, remote_dir: str) -> None:
    cleaned = remote_dir.strip() or DEFAULT_REMOTE_DIR
    try:
        ftp.cwd(cleaned)
        return
    except ftplib.error_perm:
        pass

    parts = [p for p in cleaned.split("/") if p]
    if cleaned.startswith("/"):
        ftp.cwd("/")
    for part in parts:
        try:
            ftp.cwd(part)
        except ftplib.error_perm:
            ftp.mkd(part)
            ftp.cwd(part)


def _upload_one(ftp: ftplib.FTP, local_path: Path) -> None:
    name = local_path.name
    expected_size = local_path.stat().st_size
    tmp_name = f"{name}.{os.getpid()}.tmp"
    uploaded_final = False

    with local_path.open("rb") as fh:
        ftp.storbinary(f"STOR {tmp_name}", fh, blocksize=65536)

    try:
        ftp.rename(tmp_name, name)
        uploaded_final = True
    except ftplib.error_perm:
        try:
            ftp.delete(name)
            ftp.rename(tmp_name, name)
            uploaded_final = True
        except ftplib.error_perm:
            try:
                ftp.delete(tmp_name)
            except Exception:  # noqa: BLE001
                pass

    if not uploaded_final:
        with local_path.open("rb") as fh:
            ftp.storbinary(f"STOR {name}", fh, blocksize=65536)

    remote_size = ftp.size(name)
    if remote_size is None or int(remote_size) != expected_size:
        raise RuntimeError(
            f"Remote size mismatch for {name}: expected {expected_size}, got {remote_size}"
        )
    print(f"[sync-chabokan-ftp] Uploaded {name} ({expected_size} bytes verified)")


def parse_platforms(raw: str) -> list[str]:
    items = [p.strip().lower() for p in raw.split(",") if p.strip()]
    if not items:
        return list(ALL_PLATFORMS)
    invalid = [p for p in items if p not in ALL_PLATFORMS]
    if invalid:
        raise ValueError(f"Unsupported platform(s): {', '.join(invalid)}")
    return items


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--api-url", default=DEFAULT_API_URL)
    parser.add_argument(
        "--upload-platforms",
        default=",".join(ALL_PLATFORMS),
        help="Comma-separated platforms whose binaries should be downloaded/uploaded.",
    )
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--out-dir", default="")
    args = parser.parse_args()

    upload_platforms = parse_platforms(args.upload_platforms)
    token = os.environ.get("GITHUB_TOKEN", "").strip()
    fallback_base = (
        os.environ.get("PUBLIC_RELEASES_BASE_URL", "").strip() or DEFAULT_FALLBACK_BASE
    )

    ftp_host = os.environ.get("CHABOKAN_FTP_HOST", "").replace("\r", "").replace("\n", "").strip()
    for scheme in ("ftps://", "ftp://"):
        if ftp_host.lower().startswith(scheme):
            ftp_host = ftp_host[len(scheme):]
    ftp_host = ftp_host.rstrip("/")
    ftp_user = os.environ.get("CHABOKAN_FTP_USER", "").replace("\r", "").replace("\n", "").strip()
    ftp_pass = os.environ.get("CHABOKAN_FTP_PASS", "").replace("\r", "").replace("\n", "").strip()
    raw_port = os.environ.get("CHABOKAN_FTP_PORT", "").replace("\r", "").replace("\n", "").strip()
    if ":" in ftp_host:
        host_part, maybe_port = ftp_host.rsplit(":", 1)
        if maybe_port.isdigit():
            ftp_host = host_part.strip()
            if not raw_port:
                raw_port = maybe_port
    ftp_port = int(raw_port) if raw_port else 21
    ftp_dir = (
        os.environ.get("CHABOKAN_FTP_DIR", "").replace("\r", "").replace("\n", "").strip()
        or DEFAULT_REMOTE_DIR
    )
    ftp_tls = (
        os.environ.get("CHABOKAN_FTP_TLS", "").replace("\r", "").replace("\n", "").strip()
        or "auto"
    )

    if not args.dry_run and (not ftp_host or not ftp_user or not ftp_pass):
        print(
            "[sync-chabokan-ftp] Chabokan FTP secrets not configured; "
            "skipping direct Chabokan upload."
        )
        return 0

    try:
        payload = fetch_json(args.api_url.strip(), token)
    except urllib.error.HTTPError as exc:
        print(f"[sync-chabokan-ftp] ERROR: GitHub Releases API HTTP {exc.code}", file=sys.stderr)
        return 1

    releases = payload if isinstance(payload, list) else [payload]
    selected, bodies = select_latest_assets(releases)
    if not selected:
        print("[sync-chabokan-ftp] ERROR: No release assets found.", file=sys.stderr)
        return 1

    if args.out_dir:
        work_dir = Path(args.out_dir)
        work_dir.mkdir(parents=True, exist_ok=True)
        temp_ctx = None
    else:
        temp_ctx = tempfile.TemporaryDirectory(prefix="asb-chabokan-")
        work_dir = Path(temp_ctx.name)

    try:
        meta_by_platform: dict[str, dict[str, Any]] = {}
        for platform in ALL_PLATFORMS:
            meta_name = PLATFORM_META_FILES[platform]
            if meta_name not in selected:
                continue
            meta_path = work_dir / meta_name
            download_asset(selected[meta_name], meta_path, token)
            meta_by_platform[platform] = _read_json(meta_path)
            if not args.out_dir or args.dry_run:
                meta_path.unlink(missing_ok=True)

        files_to_upload: list[Path] = []
        for platform in upload_platforms:
            for fname in PLATFORM_BINARY_FILES[platform]:
                if fname not in selected:
                    raise RuntimeError(f"Missing expected asset {fname} for {platform}")
                dest = work_dir / fname
                download_asset(selected[fname], dest, token)
                expected_sha = expected_sha_for_binary(fname, meta_by_platform)
                actual_sha = sha256_file(dest)
                if expected_sha and actual_sha != expected_sha:
                    raise RuntimeError(
                        f"SHA256 mismatch for {fname}: expected {expected_sha}, got {actual_sha}"
                    )
                print(
                    f"[sync-chabokan-ftp] Verified {fname} "
                    f"({dest.stat().st_size} bytes, sha256={actual_sha[:12]}...)"
                )
                files_to_upload.append(dest)

        version_data = build_merged_version_json(meta_by_platform, bodies, fallback_base)
        if not version_data:
            raise RuntimeError("Merged version.json is empty")
        version_path = work_dir / "version.json"
        version_path.write_text(
            json.dumps(version_data, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(
            f"[sync-chabokan-ftp] Prepared version.json "
            f"(android={version_data.get('versionCode')}, "
            f"windows={(version_data.get('windows') or {}).get('versionCode')}, "
            f"macos={(version_data.get('macos') or {}).get('versionCode')})"
        )

        # Upload binaries first, then version.json atomically last so clients never
        # see the new version metadata before the binaries finish uploading.
        files_to_upload.append(version_path)

        if args.dry_run:
            print(f"[sync-chabokan-ftp] Dry run complete in {work_dir}")
            return 0

        ftp = _connect_ftp(ftp_host, ftp_port, ftp_user, ftp_pass, ftp_tls)
        try:
            _ensure_remote_dir(ftp, ftp_dir)
            for path in files_to_upload:
                _upload_one(ftp, path)
        finally:
            try:
                ftp.quit()
            except Exception:  # noqa: BLE001
                ftp.close()
        return 0
    finally:
        if temp_ctx is not None:
            temp_ctx.cleanup()


if __name__ == "__main__":
    sys.exit(main())
