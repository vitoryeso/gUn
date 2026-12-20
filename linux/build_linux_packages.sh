#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION=""
BINARY=""
OUT="$ROOT/dist/linux"
DO_DEB=1
DO_RPM=1
RPM_IMAGE="gun-rpm-builder:local"

usage() {
    cat <<'EOF'
Uso: linux/build_linux_packages.sh [--version X.Y.Z] [--binary PATH] [--out DIR] [--deb-only|--rpm-only]

A versão padrão vem do arquivo VERSION na raiz do repositório.
Sem --binary, o script usa `ship build apps/gUn@live --release -o build/gUn`
quando `ship` está no PATH, ou `build/gUn` se já existir.

Requer dpkg-deb + fakeroot (ou dpkg-deb com --root-owner-group) para .deb.
Para .rpm usa rpmbuild se instalado, ou Docker com linux/Dockerfile.rpm.
EOF
}

while (($#)); do
    case "$1" in
        --version) VERSION="${2:?faltou versão}"; shift 2 ;;
        --binary) BINARY="${2:?faltou caminho do binário}"; shift 2 ;;
        --out) OUT="${2:?faltou diretório de saída}"; shift 2 ;;
        --deb-only) DO_RPM=0; shift ;;
        --rpm-only) DO_DEB=0; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "opção desconhecida: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ -z "$VERSION" ]]; then
    VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
fi
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "erro: versão inválida '$VERSION' (use X.Y.Z ou o arquivo VERSION)" >&2
    exit 1
fi

if [[ -z "$BINARY" ]]; then
    if [[ -x "$ROOT/build/gUn" ]]; then
        BINARY="$ROOT/build/gUn"
    elif command -v ship >/dev/null 2>&1; then
        mkdir -p "$ROOT/build"
        (cd "$ROOT" && ship build apps/gUn@live --release -o "$ROOT/build/gUn")
        BINARY="$ROOT/build/gUn"
    else
        echo "erro: informe --binary PATH (ou tenha ship/build/gUn)" >&2
        exit 1
    fi
fi

if [[ ! -x "$BINARY" ]]; then
    echo "erro: binário não encontrado ou não executável: $BINARY" >&2
    exit 1
fi
BINARY="$(realpath "$BINARY")"

if command -v bash >/dev/null 2>&1; then
    bash -n "$ROOT/linux/gUn-launcher"
fi
if command -v desktop-file-validate >/dev/null 2>&1; then
    desktop-file-validate "$ROOT/linux/gUn.desktop"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/gun-pkg.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"

make_stage() {
    local root="$1"
    mkdir -p "$root/usr/libexec/gUn" "$root/usr/bin" \
        "$root/usr/share/applications" "$root/usr/share/doc/gun" \
        "$root/usr/share/icons"
    install -m 0755 "$BINARY" "$root/usr/libexec/gUn/gUn"
    ln -s ../libexec/gUn/gUn "$root/usr/bin/gUn"
    install -m 0755 "$ROOT/linux/gUn-launcher" "$root/usr/bin/gUn-launcher"
    install -m 0644 "$ROOT/linux/gUn.desktop" "$root/usr/share/applications/gUn.desktop"
    install -m 0644 "$ROOT/README.md" "$root/usr/share/doc/gun/README.md"
    install -m 0644 "$ROOT/LATENCY.md" "$root/usr/share/doc/gun/LATENCY.md"
    install -m 0644 "$ROOT/CHANGELOG.md" "$root/usr/share/doc/gun/CHANGELOG.md"
    install -m 0644 "$ROOT/LICENSE" "$root/usr/share/doc/gun/LICENSE"
    cp -a "$ROOT/linux/icons/hicolor" "$root/usr/share/icons/"
}

build_deb() {
    if ! command -v dpkg-deb >/dev/null 2>&1; then
        echo "erro: dpkg-deb não encontrado (necessário para .deb)" >&2
        exit 1
    fi

    local debroot="$WORK/deb-root"
    make_stage "$debroot"
    mkdir -p "$debroot/DEBIAN"

    local installed_size
    installed_size="$(du -sk "$debroot/usr" | cut -f1)"

    cat > "$debroot/DEBIAN/control" <<EOF
Package: gun
Version: $VERSION
Section: sound
Priority: optional
Architecture: amd64
Maintainer: Vitor Yeso <vitoryeso@outlook.com>
Installed-Size: $installed_size
Depends: libc6 (>= 2.34), bash
Recommends: yt-dlp, xdg-utils, chromium | firefox
Homepage: https://github.com/vitoryeso/gUn
Description: Console DJ para YouTube Music
 gUn e um console DJ basico com dois decks, hot cues, loops, pitch, mixer,
 crossfader, equalizador Web Audio de 10 bandas, saidas independentes MASTER
 e FONE/PFL, split cue e biblioteca de musicas, artistas, albuns, EPs e
 playlists do YouTube Music.
EOF

    cat > "$debroot/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t /usr/share/icons/hicolor || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications || true
fi
exit 0
EOF
    cp "$debroot/DEBIAN/postinst" "$debroot/DEBIAN/postrm"
    chmod 0755 "$debroot/DEBIAN/postinst" "$debroot/DEBIAN/postrm"

    local deb="$OUT/gun_${VERSION}_amd64.deb"
    if dpkg-deb --help 2>&1 | grep -q -- '--root-owner-group'; then
        dpkg-deb --root-owner-group -Zxz --build "$debroot" "$deb" >/dev/null
    else
        fakeroot dpkg-deb -Zxz --build "$debroot" "$deb" >/dev/null
    fi
    echo "deb: $deb"
}

build_rpm() {
    local rpmbuild_dir="$WORK/rpmbuild"
    local src="$WORK/rpm-src/gun-$VERSION"
    mkdir -p "$rpmbuild_dir"/{BUILD,RPMS,SOURCES,SPECS,SRPMS,BUILDROOT}
    mkdir -p "$src/root"
    make_stage "$src/root"
    tar -C "$WORK/rpm-src" -czf "$rpmbuild_dir/SOURCES/gun-$VERSION.tar.gz" "gun-$VERSION"

    local spec="$ROOT/linux/gUn.spec"
    local topdir="$rpmbuild_dir"

    if command -v rpmbuild >/dev/null 2>&1; then
        rpmbuild -bb --define "_topdir $topdir" --define "gun_version $VERSION" "$spec" >/dev/null
    elif command -v docker >/dev/null 2>&1; then
        docker info >/dev/null 2>&1 || { echo "erro: Docker daemon indisponível" >&2; exit 1; }
        local image="$RPM_IMAGE"
        docker build -q -t "$image" -f "$ROOT/linux/Dockerfile.rpm" "$ROOT/linux" >/dev/null
        mkdir -p "$WORK/home"
        docker run --rm --user "$(id -u):$(id -g)" -e HOME=/work/home \
            -v "$WORK:/work" -v "$spec:/work/gUn.spec:ro" "$image" \
            rpmbuild -bb --define "_topdir /work/rpmbuild" --define "gun_version $VERSION" /work/gUn.spec >/dev/null
        topdir="$WORK/rpmbuild"
    else
        echo "erro: rpmbuild não encontrado e Docker indisponível (necessário para .rpm)" >&2
        exit 1
    fi

    local built
    built="$(find "$topdir/RPMS" -name 'gun-*.rpm' -print -quit)"
    [[ -n "$built" ]] || { echo "erro: rpmbuild não gerou .rpm" >&2; exit 1; }
    local rpm
    rpm="$OUT/$(basename "$built")"
    install -m 0644 "$built" "$rpm"
    echo "rpm: $rpm"
}

if ((DO_DEB)); then build_deb; fi
if ((DO_RPM)); then build_rpm; fi

echo
echo "Pacotes gerados em $OUT:"
ls -lh "$OUT"
sha256sum "$OUT"/*
