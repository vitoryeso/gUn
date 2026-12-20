"""Tests for tools/bump_version.py using a temporary repository copy."""
from __future__ import annotations

import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import bump_version  # noqa: E402


def _copy_targets(tmp_path: Path) -> None:
    files = {rel for rel, _desc, _pat in bump_version.LITERAL_TARGETS}
    files.update(rel for rel, _desc, _needle in bump_version.DERIVED_TARGETS)
    files.update(rel for rel, _pat in bump_version.HARDCODED_PATTERNS)
    files.add("VERSION")
    for rel in sorted(files):
        src = ROOT / rel
        dst = tmp_path / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)


def test_repo_version_is_consistent():
    assert bump_version.check(ROOT) == []


def test_set_updates_every_literal_and_check_passes(tmp_path):
    _copy_targets(tmp_path)
    old = bump_version.read_version(tmp_path)
    assert old == bump_version.read_version(ROOT)

    changed = bump_version.set_version("9.8.7", root=tmp_path)
    assert "VERSION" in " ".join(changed)
    assert bump_version.read_version(tmp_path) == "9.8.7"
    assert bump_version.check(tmp_path) == []

    for rel, _desc, pattern in bump_version.LITERAL_TARGETS:
        text = (tmp_path / rel).read_text(encoding="utf-8")
        assert all(m.group("v") == "9.8.7" for m in pattern.finditer(text)), rel


def test_check_reports_drift(tmp_path):
    _copy_targets(tmp_path)
    bump_version.set_version("9.8.7", root=tmp_path)

    wxs = tmp_path / "desktop/installer/wix/gUn.wxs"
    wxs.write_text(
        wxs.read_text(encoding="utf-8").replace('Version="9.8.7"', 'Version="9.8.6"'),
        encoding="utf-8",
    )
    problems = bump_version.check(tmp_path)
    assert any("gUn.wxs" in p and "9.8.6" in p for p in problems)

    # A hard-coded assignment in a build script must also be reported.
    ps1 = tmp_path / "desktop/build_installers.ps1"
    ps1.write_text(
        ps1.read_text(encoding="utf-8").replace(
            "(Get-Content $versionFile -Raw).Trim()", '"1.2.3"'
        ),
        encoding="utf-8",
    )
    problems = bump_version.check(tmp_path)
    assert any("build_installers.ps1" in p for p in problems)


def test_invalid_version_rejected(tmp_path):
    _copy_targets(tmp_path)
    try:
        bump_version.set_version("1.2", root=tmp_path)
    except SystemExit as exc:
        assert "inválida" in str(exc)
    else:
        raise AssertionError("set_version accepted a non-semver version")
