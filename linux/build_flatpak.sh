#!/usr/bin/env bash
# Stage linux/flatpak/files and build a local Flatpak bundle for gUn.
# Usage: linux/build_flatpak.sh [--binary PATH] [--out DIR] [--version X.Y.Z]
# Requires flatpak + flatpak-builder + the org.freedesktop.Platform/Sdk 24.08.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION=""
BINARY=""
OUT="$ROOT/dist/linux"
APP_ID="io.github.vitoryeso.gUn"

usage() {
    cat <<'EOF'
Uso: linux/build_flatpak.sh [--binary PATH] [--out DIR] [--version X.Y.Z]

Gera dist/linux/gUn-<version>.flatpak e deixa o app instalável com:
  flatpak install --user dist/linux/gUn-<version>.flatpak
Requer flatpak-builder e os runtimes org.freedesktop.Platform/Sdk 24.08.
Sem --binary, usa build/gUn ou `ship build apps/gUn@live --release -o build/gUn`.
EOF
}

while (($#)); do
    case "$1" in
        --version) VERSION="${2:?faltou versão}"; shift 2 ;;
        --binary) BINARY="${2:?faltou caminho do binário}"; shift 2 ;;
        --out) OUT="${2:?faltou diretório de saída}"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "opção desconhecida: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ -z "$VERSION" ]]; then
    VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
fi
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "erro: versão inválida '$VERSION'" >&2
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

if ! command -v flatpak-builder >/dev/null 2>&1; then
    echo "erro: flatpak-builder não encontrado. Instale com:" >&2
    echo "  sudo apt install flatpak flatpak-builder" >&2
    echo "  flatpak remote-add --if-not-exists --user flathub https://flathub.org/repo/flathub.flatpakrepo" >&2
    exit 1
fi

MANIFEST_DIR="$ROOT/linux/flatpak"
FILES="$MANIFEST_DIR/files"
rm -rf "$FILES"
mkdir -p "$FILES/icons" "$FILES/docs"
install -m 0755 "$BINARY" "$FILES/gUn"
install -m 0755 "$ROOT/linux/gUn-launcher" "$FILES/gUn-launcher"
install -m 0644 "$ROOT/linux/icons/hicolor/512x512/apps/gUn.png" "$FILES/icons/gUn.png"
install -m 0644 "$ROOT/linux/icons/hicolor/scalable/apps/gUn.svg" "$FILES/icons/gUn.svg"
install -m 0644 "$ROOT/README.md" "$FILES/docs/README.md"
install -m 0644 "$ROOT/LATENCY.md" "$FILES/docs/LATENCY.md"
install -m 0644 "$ROOT/CHANGELOG.md" "$FILES/docs/CHANGELOG.md"
install -m 0644 "$ROOT/LICENSE" "$FILES/docs/LICENSE"
sed -e 's|^Exec=.*|Exec=gUn-launcher|' -e 's|^TryExec=.*|TryExec=gUn-launcher|' \
    -e 's|^Icon=.*|Icon=io.github.vitoryeso.gUn|' \
    "$ROOT/linux/gUn.desktop" > "$FILES/gUn.desktop"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/gun-flatpak.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"
REPO="$WORK/repo"
BUILD_DIR="$WORK/build"
if command -v ostree >/dev/null 2>&1; then
    ostree init --repo="$REPO" --mode=archive
    ostree config --repo="$REPO" set core.min-free-space-percent 1
fi
flatpak-builder --force-clean --state-dir="$WORK/state" --repo="$REPO" "$BUILD_DIR" \
    "$MANIFEST_DIR/io.github.vitoryeso.gUn.yml"

BUNDLE="$OUT/gUn-${VERSION}.flatpak"
rm -f "$BUNDLE"
flatpak build-bundle "$REPO" "$BUNDLE" "$APP_ID" master
echo "Flatpak: $BUNDLE"
sha256sum "$BUNDLE"
