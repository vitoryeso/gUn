#!/usr/bin/env python3
"""Single source of truth for the gUn version.

`VERSION` at the repository root is canonical. This tool either rewrites every
hard-coded release version from it (`--set X.Y.Z`) or verifies that all files
match (`--check`).

Files that read VERSION at build time are checked for the read itself; files
whose format requires a literal (Inno Setup, WiX) are rewritten by `--set`.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION_FILE = ROOT / "VERSION"
SEMVER = r"\d+\.\d+\.\d+"
SEMVER_RE = re.compile(r"^" + SEMVER + r"$")

# Each literal target: (relative path, description, regex, version group).
# The regex must have exactly one named group `v` holding the version.
LITERAL_TARGETS = [
    (
        "README.md",
        "linux package example command",
        re.compile(r"bash linux/build_linux_packages\.sh --version (?P<v>" + SEMVER + r")"),
    ),
    (
        "README.md",
        "deb package filename",
        re.compile(r"gun_(?P<v>" + SEMVER + r")_amd64\.deb"),
    ),
    (
        "README.md",
        "rpm package filename",
        re.compile(r"gun-(?P<v>" + SEMVER + r")-1\.x86_64\.rpm"),
    ),
    (
        "README.md",
        "windows setup filename",
        re.compile(r"gUnSetup-(?P<v>" + SEMVER + r")\.exe"),
    ),
    (
        "README.md",
        "windows msi filename",
        re.compile(r"gUn-(?P<v>" + SEMVER + r")\.msi"),
    ),
    (
        "desktop/README.md",
        "windows setup filename",
        re.compile(r"gUnSetup-(?P<v>" + SEMVER + r")\.exe"),
    ),
    (
        "desktop/README.md",
        "windows msi filename",
        re.compile(r"gUn-(?P<v>" + SEMVER + r")\.msi"),
    ),
    (
        "desktop/installer/inno/gUn.iss",
        "InnoSetup MyAppVersion",
        re.compile(r'^#define MyAppVersion "(?P<v>' + SEMVER + r')"', re.M),
    ),
    (
        "desktop/installer/inno/gUn.iss",
        "InnoSetup VersionInfoVersion",
        re.compile(r"^VersionInfoVersion=(?P<v>" + SEMVER + r")\.0$", re.M),
    ),
    (
        "desktop/installer/inno/gUn.iss",
        "InnoSetup VersionInfoProductVersion",
        re.compile(r"^VersionInfoProductVersion=(?P<v>" + SEMVER + r")\.0$", re.M),
    ),
    (
        "desktop/installer/wix/gUn.wxs",
        "WiX Package Version",
        re.compile(r'Version="(?P<v>' + SEMVER + r')"'),
    ),
    (
        "linux/gUn.spec",
        "RPM default gun_version",
        re.compile(r"%\{!\?gun_version:%global gun_version (?P<v>" + SEMVER + r")\}"),
    ),
    (
        "site/index.html",
        "site windows setup filename",
        re.compile(r"gUnSetup-(?P<v>" + SEMVER + r")\.exe"),
    ),
    (
        "site/index.html",
        "site deb filename",
        re.compile(r"gun_(?P<v>" + SEMVER + r")_amd64\.deb"),
    ),
    (
        "site/index.html",
        "site rpm filename",
        re.compile(r"gun-(?P<v>" + SEMVER + r")-1\.x86_64\.rpm"),
    ),
    (
        "site/index.html",
        "site AppImage filename",
        re.compile(r"gUn-(?P<v>" + SEMVER + r")-x86_64\.AppImage"),
    ),
]

# Files that must obtain the version from VERSION instead of hard-coding it.
DERIVED_TARGETS = [
    ("desktop/build_installers.ps1", "reads VERSION at build time", "VERSION"),
    ("linux/build_linux_packages.sh", "reads VERSION at build time", "VERSION"),
    ("linux/build_appimage.sh", "reads VERSION at build time", "VERSION"),
    ("linux/build_flatpak.sh", "reads VERSION at build time", "VERSION"),
]

# These patterns catch a literal version assignment (dependency versions such
# as WiX extensions are fine; only the build's own version must come from VERSION).
HARDCODED_PATTERNS = [
    ("desktop/build_installers.ps1", re.compile(r'\$version\s*=\s*["\']\d+\.\d+\.\d+["\']')),
    ("linux/build_linux_packages.sh", re.compile(r'^VERSION="\d+\.\d+\.\d+"', re.M)),
    ("linux/build_appimage.sh", re.compile(r'^VERSION="\d+\.\d+\.\d+"', re.M)),
    ("linux/build_flatpak.sh", re.compile(r'^VERSION="\d+\.\d+\.\d+"', re.M)),
]


def read_version(root: Path = ROOT) -> str:
    path = root / "VERSION"
    if not path.is_file():
        raise SystemExit("VERSION file not found: %s" % path)
    value = path.read_text(encoding="utf-8").strip()
    if not SEMVER_RE.match(value):
        raise SystemExit("VERSION must be X.Y.Z (got %r)" % value)
    return value


def _read(root: Path, rel: str) -> str:
    return (root / rel).read_text(encoding="utf-8")


def check(root: Path = ROOT) -> list[str]:
    version = read_version(root)
    problems: list[str] = []

    for rel, desc, pattern in LITERAL_TARGETS:
        path = root / rel
        if not path.is_file():
            problems.append("%s: arquivo ausente (%s)" % (rel, desc))
            continue
        text = _read(root, rel)
        matches = list(pattern.finditer(text))
        if not matches:
            problems.append("%s: padrão não encontrado (%s)" % (rel, desc))
            continue
        for m in matches:
            found = m.group("v")
            if found != version:
                problems.append(
                    "%s: %s está %s, VERSION está %s" % (rel, desc, found, version)
                )

    for rel, desc, needle in DERIVED_TARGETS:
        path = root / rel
        if not path.is_file():
            problems.append("%s: arquivo ausente (%s)" % (rel, desc))
            continue
        text = _read(root, rel)
        if "VERSION" not in text:
            problems.append("%s: não referencia VERSION (%s)" % (rel, desc))

    for rel, pattern in HARDCODED_PATTERNS:
        path = root / rel
        if not path.is_file():
            continue
        text = _read(root, rel)
        m = pattern.search(text)
        if m:
            problems.append(
                "%s: versão hardcoded (%s); leia VERSION" % (rel, m.group(0))
            )

    return problems


def set_version(new_version: str, root: Path = ROOT) -> list[str]:
    if not SEMVER_RE.match(new_version):
        raise SystemExit("versão inválida %r: use X.Y.Z" % new_version)
    changed: list[str] = []
    vf = root / "VERSION"
    old = vf.read_text(encoding="utf-8").strip() if vf.is_file() else ""
    if old != new_version:
        vf.write_text(new_version + "\n", encoding="utf-8", newline="\n")
        changed.append("VERSION (%s -> %s)" % (old or "?", new_version))

    by_file: dict[str, list] = {}
    for rel, desc, pattern in LITERAL_TARGETS:
        by_file.setdefault(rel, []).append((desc, pattern))
    for rel, patterns in by_file.items():
        path = root / rel
        if not path.is_file():
            raise SystemExit("arquivo não encontrado: %s" % rel)
        text = path.read_text(encoding="utf-8")
        updated = text
        for desc, pattern in patterns:
            def repl(m, ver=new_version):
                return m.group(0)[: m.start("v") - m.start()] + ver + m.group(0)[m.end("v") - m.start():]
            updated, n = pattern.subn(repl, updated)
            if n == 0:
                raise SystemExit("%s: padrão não encontrado (%s)" % (rel, desc))
        if updated != text:
            path.write_text(updated, encoding="utf-8", newline="\n")
            changed.append(rel)

    problems = check(root)
    if problems:
        raise SystemExit("verificação falhou após atualizar:\n  " + "\n  ".join(problems))
    return changed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="gUn version bump/check")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true", help="verifica se todos os arquivos batem com VERSION")
    group.add_argument("--set", metavar="X.Y.Z", help="define a nova versão em VERSION e nos arquivos derivados")
    parser.add_argument("--show", action="store_true", help="apenas imprime a versão atual")
    args = parser.parse_args(argv)

    if args.show:
        print(read_version())
        return 0
    if args.check:
        problems = check()
        if problems:
            print("bump_version: %d divergência(s):" % len(problems), file=sys.stderr)
            for p in problems:
                print("  - " + p, file=sys.stderr)
            return 1
        print("OK: versão %s consistente" % read_version())
        return 0
    changed = set_version(args.set)
    print("Versão atualizada para %s." % args.set)
    for item in changed:
        print("  - " + item)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
