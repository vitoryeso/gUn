#!/usr/bin/env python3
"""Generate the gUn release update manifest and SHA-256 checksums."""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import quote

VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")
EXCLUDED_NAMES = {"latest.json", "SHA256SUMS.txt", "SHA256SUMS"}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def classify_asset(name: str) -> tuple[str, str]:
    lower = name.lower()
    if lower.startswith("gunsetup-") and lower.endswith(".exe"):
        return "windows", "installer"
    if lower == "gun.exe":
        return "windows", "portable"
    if lower.endswith(".msi"):
        return "windows", "msi"
    if lower.endswith(".deb"):
        return "linux", "deb"
    if lower.endswith(".rpm"):
        return "linux", "rpm"
    if lower.endswith(".appimage"):
        return "linux", "appimage"
    if lower.endswith(".flatpak"):
        return "linux", "flatpak"
    return "unknown", "file"


def build_manifest(assets_dir: Path, *, version: str, tag: str, repo: str,
                   published_at: str | None = None) -> tuple[dict, dict[str, str]]:
    version = str(version).strip().lstrip("vV")
    if not VERSION_RE.match(version):
        raise ValueError(f"VERSION invalido: {version!r} (esperado X.Y.Z)")
    tag = str(tag).strip() or "v" + version
    if tag.lstrip("vV") != version:
        raise ValueError(f"tag {tag!r} nao corresponde a VERSION {version!r}")
    if not repo or "/" not in repo:
        raise ValueError(f"repositorio invalido: {repo!r}")
    if published_at is None:
        published_at = datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")

    release_url = f"https://github.com/{repo}/releases/tag/{quote(tag, safe='')}"
    download_base = f"https://github.com/{repo}/releases/download/{quote(tag, safe='')}"
    assets = []
    hashes: dict[str, str] = {}
    for path in sorted(assets_dir.iterdir(), key=lambda item: item.name):
        if not path.is_file() or path.name in EXCLUDED_NAMES or path.name.startswith("."):
            continue
        digest = sha256_file(path)
        hashes[path.name] = digest
        platform, kind = classify_asset(path.name)
        assets.append({
            "name": path.name,
            "url": f"{download_base}/{quote(path.name, safe='')}",
            "size": path.stat().st_size,
            "sha256": digest,
            "platform": platform,
            "kind": kind,
        })
    if not assets:
        raise ValueError(f"nenhum asset encontrado em {assets_dir}")
    manifest = {
        "schema": 1,
        "version": version,
        "tag": tag,
        "published_at": published_at,
        "release_url": release_url,
        "assets": assets,
    }
    return manifest, hashes


def write_manifest(manifest: dict, hashes: dict[str, str], output_dir: Path) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / "latest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    checksum_lines = [f"{hashes[name]}  {name}" for name in sorted(hashes)]
    (output_dir / "SHA256SUMS.txt").write_text("\n".join(checksum_lines) + "\n", encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Gera latest.json e SHA256SUMS.txt do gUn.")
    parser.add_argument("--version", required=True, help="versao X.Y.Z (normalmente lida de VERSION)")
    parser.add_argument("--tag", default="", help="tag da release (padrao: vVERSION)")
    parser.add_argument("--repo", default="vitoryeso/gUn", help="repositorio owner/name")
    parser.add_argument("--assets-dir", required=True, type=Path, help="diretorio com os assets da release")
    parser.add_argument("--output-dir", required=True, type=Path, help="diretorio de saida")
    parser.add_argument("--published-at", default="", help="timestamp ISO-8601 opcional")
    args = parser.parse_args(argv)

    manifest, hashes = build_manifest(
        args.assets_dir,
        version=args.version,
        tag=args.tag,
        repo=args.repo,
        published_at=args.published_at or None,
    )
    write_manifest(manifest, hashes, args.output_dir)
    print(f"Manifesto gerado: {args.output_dir / 'latest.json'} ({len(hashes)} assets, v{manifest['version']})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
