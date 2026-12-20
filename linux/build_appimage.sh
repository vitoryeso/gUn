#!/usr/bin/env bash
# Build a portable gUn AppImage (no root required).
# Usage: linux/build_appimage.sh [--binary PATH] [--out DIR] [--version X.Y.Z]
# Requires the gUn Linux binary (Ship build) and appimagetool; if appimagetool
# is not on PATH, the script downloads it to ~/.cache/gun/ (or set APPIMAGETOOL).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION=""
BINARY=""
OUT="$ROOT/dist/linux"
APPIMAGETOOL="${APPIMAGETOOL:-}"

usage() {
    cat <<'EOF'
Uso: linux/build_appimage.sh [--binary PATH] [--out DIR] [--version X.Y.Z]

Gera dist/linux/gUn-<version>-x86_64.AppImage (portátil, sem root).
Sem --binary, usa build/gUn ou `ship build apps/gUn@live --release -o build/gUn`.
APPIMAGETOOL=/caminho/appimagetool substitui a busca no PATH/download.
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

if [[ -z "$APPIMAGETOOL" ]]; then
    APPIMAGETOOL="$(command -v appimagetool || true)"
fi
if [[ -z "$APPIMAGETOOL" ]]; then
    cache="${XDG_CACHE_HOME:-$HOME/.cache}/gun/appimagetool-x86_64.AppImage"
    if [[ ! -x "$cache" ]]; then
        mkdir -p "$(dirname "$cache")"
        url="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
        echo "Baixando appimagetool para $cache ..."
        if command -v curl >/dev/null 2>&1; then
            curl -fL --retry 3 -o "$cache" "$url"
        elif command -v wget >/dev/null 2>&1; then
            wget -O "$cache" "$url"
        else
            echo "erro: appimagetool não encontrado e sem curl/wget para baixá-lo" >&2
            exit 1
        fi
        chmod +x "$cache"
    fi
    APPIMAGETOOL="$cache"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/gun-appimage.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
APPDIR="$WORK/gUn.AppDir"
mkdir -p "$APPDIR/usr/libexec/gUn" "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" \
    "$APPDIR/usr/share/doc/gun" "$APPDIR/usr/share/icons" "$APPDIR/usr/share/metainfo"
install -m 0755 "$BINARY" "$APPDIR/usr/libexec/gUn/gUn"
ln -s ../libexec/gUn/gUn "$APPDIR/usr/bin/gUn"
cp -a "$ROOT/linux/icons/hicolor" "$APPDIR/usr/share/icons/"
install -m 0644 "$ROOT/linux/gUn.desktop" "$APPDIR/usr/share/applications/gUn.desktop"
install -m 0644 "$ROOT/README.md" "$APPDIR/usr/share/doc/gun/README.md"
install -m 0644 "$ROOT/LATENCY.md" "$APPDIR/usr/share/doc/gun/LATENCY.md"
install -m 0644 "$ROOT/CHANGELOG.md" "$APPDIR/usr/share/doc/gun/CHANGELOG.md"
install -m 0644 "$ROOT/LICENSE" "$APPDIR/usr/share/doc/gun/LICENSE"
cp "$ROOT/linux/icons/hicolor/512x512/apps/gUn.png" "$APPDIR/gUn.png"
cp "$ROOT/linux/icons/hicolor/scalable/apps/gUn.svg" "$APPDIR/gUn.svg"
install -m 0644 "$ROOT/linux/gUn.desktop" "$APPDIR/gUn.desktop"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
# AppRun: sobe o servidor local na 8787 (se ainda não estiver) e abre o navegador.
set -e
HERE="$(dirname "$(readlink -f "$0")")"
SERVER="$HERE/usr/libexec/gUn/gUn"
export PATH="$HOME/.local/bin:/usr/local/bin:$PATH"
URL="http://127.0.0.1:8787/"

port_open() {
    (exec 3<>/dev/tcp/127.0.0.1/8787) 2>/dev/null
}

if port_open; then
    if command -v xdg-open >/dev/null 2>&1; then
        xdg-open "$URL" >/dev/null 2>&1 &
    fi
    exit 0
fi

"$SERVER" &
SERVER_PID=$!
trap 'kill "$SERVER_PID" 2>/dev/null || true' EXIT INT TERM
i=0
while [ "$i" -lt 50 ]; do
    port_open && break
    sleep 0.1
    i=$((i + 1))
done
if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$URL" >/dev/null 2>&1 &
else
    printf 'gUn rodando em %s\n' "$URL" >&2
fi
wait "$SERVER_PID"
EOF
chmod +x "$APPDIR/AppRun"

cat > "$APPDIR/gUn.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=gUn
GenericName=DJ Console
Comment=Console DJ para YouTube Music
Comment[pt_BR]=Console DJ básica para YouTube Music
Exec=gUn-launcher
Icon=gUn
Terminal=false
Categories=AudioVideo;Audio;Player;
Keywords=DJ;music;YouTube Music;mixer;deck;
StartupNotify=true
X-AppImage-Version=__VERSION__
EOF
sed -i "s/__VERSION__/$VERSION/" "$APPDIR/gUn.desktop"

cat > "$APPDIR/usr/share/metainfo/io.github.vitoryeso.gUn.appdata.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>io.github.vitoryeso.gUn</id>
  <name>gUn</name>
  <summary>Console DJ para YouTube Music</summary>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <url type="homepage">https://github.com/vitoryeso/gUn</url>
  <releases>
    <release version="$VERSION" date="2026-12-20"/>
  </releases>
  <content_rating type="oars-1.1"/>
</component>
EOF

mkdir -p "$OUT"
OUTPUT="$OUT/gUn-${VERSION}-x86_64.AppImage"
rm -f "$OUTPUT"
export ARCH=x86_64
case "$APPIMAGETOOL" in
    *.AppImage)
        if ! "$APPIMAGETOOL" --appimage-extract-and-run "$APPDIR" "$OUTPUT" 2>/dev/null; then
            "$APPIMAGETOOL" "$APPDIR" "$OUTPUT"
        fi
        ;;
    *)
        "$APPIMAGETOOL" "$APPDIR" "$OUTPUT"
        ;;
esac

if [[ ! -s "$OUTPUT" ]]; then
    echo "erro: AppImage não foi gerado em $OUTPUT" >&2
    exit 1
fi
chmod +x "$OUTPUT"
echo "AppImage: $OUTPUT"
sha256sum "$OUTPUT"
