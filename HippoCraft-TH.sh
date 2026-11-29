#!/bin/zsh
# HippoCraft-TH.sh — install HippoCraft (Linux) + TH official fonts → CRAFT_FONTS_DIR
# Run on: Debian/Ubuntu/Kali (apt hosts).
# HippoCraft 0.18.1-th27.1 includes TH12: Thai in Fill & Sign, text boxes,
# form fields, watermarks, headers/footers (pdfcraft PR #6632).

set -euo pipefail

FONTS_DIR="${CRAFT_FONTS_DIR:-$HOME/.local/share/hippocraft/fonts}"
INSTALL_DIR="$HOME/.local/bin"

# HippoCraft 0.18.1-th27.1 Linux downloads (bundled fonts: Sarabun, Noto Sans Thai, IBM Plex Sans Thai)
HC_DEB_URL='https://upl.dojojin.tech/pub/fil/8pvbdxyu'       # .deb (Debian 13+/Ubuntu 24.04+)
HC_APPIMAGE_URL='https://upl.dojojin.tech/pub/fil/ptgs762t'  # AppImage (glibc 2.39+, all distros)
HC_CLI_URL='https://upl.dojojin.tech/pub/fil/48o09gkd'       # CLI tar.gz (server/headless)

# ── 1. Thai fonts ─────────────────────────────────────────────────────────────
echo "==> Installing Thai official fonts → $FONTS_DIR"
mkdir -p "$FONTS_DIR"

# 1a. apt packages (TLWG + Noto Thai + Google Noto core)
if command -v apt-get &>/dev/null; then
    echo "  apt: TLWG + Noto Thai..."
    sudo apt-get install -y \
        fonts-tlwg-sarabun \
        fonts-tlwg-kinnari \
        fonts-tlwg-norasi \
        fonts-tlwg-waree \
        fonts-tlwg-garuda \
        fonts-tlwg-umpush \
        fonts-tlwg-purisa \
        fonts-tlwg-loma \
        fonts-tlwg-mono \
        fonts-noto-core \
        fonts-noto-extra \
        2>/dev/null || true
fi

# 1b. Collect all Thai TTFs from system font dirs into CRAFT_FONTS_DIR
echo "  scanning system fonts for Thai TTFs..."
_copied=0
find /usr/share/fonts /usr/local/share/fonts ~/.fonts ~/.local/share/fonts \
    \( -iname '*thai*' \
    -o -iname '*sarabun*' \
    -o -iname '*kinnari*' \
    -o -iname '*norasi*' \
    -o -iname '*waree*' \
    -o -iname '*garuda*' \
    -o -iname '*purisa*' \
    -o -iname '*umpush*' \
    -o -iname '*loma*' \
    -o -iname '*noto*thai*' \
    -o -iname '*THSarabun*' \
    -o -iname '*THNiramit*' \
    -o -iname '*THKodchasal*' \
    -o -iname '*THChakra*' \
    \) -type f \( -iname '*.ttf' -o -iname '*.otf' \) 2>/dev/null | sort -u | \
while read -r f; do
    cp "$f" "$FONTS_DIR/" && echo "  + $(basename "$f")" && (( _copied++ )) || true
done

# 1c. Download official NECTEC/SIPA fonts (freely distributable, Thai government set)
#     Source: Google Fonts static (Sarabun = web-optimised TH Sarabun derivative)
# GitHub raw URLs (master branch, correct subdirs per repo)
declare -A GF_FONTS=(
    ['Sarabun-Regular.ttf']='https://raw.githubusercontent.com/cadsondemak/sarabun/master/fonts/Sarabun-Regular.ttf'
    ['Sarabun-Bold.ttf']='https://raw.githubusercontent.com/cadsondemak/sarabun/master/fonts/Sarabun-Bold.ttf'
    ['Sarabun-Italic.ttf']='https://raw.githubusercontent.com/cadsondemak/sarabun/master/fonts/Sarabun-Italic.ttf'
    ['Sarabun-BoldItalic.ttf']='https://raw.githubusercontent.com/cadsondemak/sarabun/master/fonts/Sarabun-BoldItalic.ttf'
    ['Kanit-Regular.ttf']='https://raw.githubusercontent.com/cadsondemak/Kanit/master/fonts/ttf/Kanit-Regular.ttf'
    ['Kanit-Bold.ttf']='https://raw.githubusercontent.com/cadsondemak/Kanit/master/fonts/ttf/Kanit-Bold.ttf'
    ['Prompt-Regular.ttf']='https://raw.githubusercontent.com/cadsondemak/Prompt/master/font/Prompt-Regular.ttf'
    ['Prompt-Bold.ttf']='https://raw.githubusercontent.com/cadsondemak/Prompt/master/font/Prompt-Bold.ttf'
    ['NotoSansThai-Regular.ttf']='https://raw.githubusercontent.com/googlefonts/noto-fonts/main/hinted/ttf/NotoSansThai/NotoSansThai-Regular.ttf'
    ['NotoSansThai-Bold.ttf']='https://raw.githubusercontent.com/googlefonts/noto-fonts/main/hinted/ttf/NotoSansThai/NotoSansThai-Bold.ttf'
    ['NotoSerifThai-Regular.ttf']='https://raw.githubusercontent.com/googlefonts/noto-fonts/main/hinted/ttf/NotoSerifThai/NotoSerifThai-Regular.ttf'
)

echo "  downloading Google Fonts Thai..."
for fname url in ${(kv)GF_FONTS}; do
    dest="$FONTS_DIR/$fname"
    if [[ ! -f "$dest" ]]; then
        curl -fsSL "$url" -o "$dest" 2>/dev/null && echo "  + $fname" || echo "  ! failed: $fname"
    else
        echo "  = $fname (exists)"
    fi
done

# Remove __MACOSX artifact (from macOS zip extraction)
rm -rf "$FONTS_DIR/__MACOSX"

echo ""
echo "  fonts in $FONTS_DIR:"
ls "$FONTS_DIR/" | sed 's/^/    /'

# ── 2. CRAFT_FONTS_DIR ────────────────────────────────────────────────────────
echo ""
echo "==> Setting CRAFT_FONTS_DIR=$FONTS_DIR"
if ! grep -qF 'CRAFT_FONTS_DIR' ~/.zshenv 2>/dev/null; then
    print "export CRAFT_FONTS_DIR=\"$FONTS_DIR\"" >> ~/.zshenv
    echo "  added to ~/.zshenv"
else
    sed -i "s|^export CRAFT_FONTS_DIR=.*|export CRAFT_FONTS_DIR=\"$FONTS_DIR\"|" ~/.zshenv
    echo "  updated in ~/.zshenv"
fi
export CRAFT_FONTS_DIR="$FONTS_DIR"

# ── 3. HippoCraft binary ──────────────────────────────────────────────────────
# Bundled Thai fonts: Sarabun, Noto Sans Thai, IBM Plex Sans Thai (CRAFT_FONTS_DIR optional)
echo ""
echo "==> Installing HippoCraft 0.18.1-th27.1..."

if command -v hippocraft &>/dev/null; then
    echo "  hippocraft already in PATH — skipping (run with --version to verify)"
elif command -v dpkg &>/dev/null && command -v apt-get &>/dev/null; then
    # Debian/Ubuntu/Kali — try .deb first, fall back to AppImage if too old
    _deb="$TMPDIR/hippocraft.deb"
    echo "  downloading .deb..."
    curl -fL "$HC_DEB_URL" -o "$_deb"
    if sudo dpkg -i "$_deb" 2>/dev/null; then
        echo "  installed via dpkg"
    else
        echo "  dpkg failed (distro too old?) — falling back to AppImage"
        rm -f "$_deb"
        mkdir -p "$INSTALL_DIR"
        curl -fL "$HC_APPIMAGE_URL" -o "$INSTALL_DIR/hippocraft.AppImage"
        chmod +x "$INSTALL_DIR/hippocraft.AppImage"
        ln -sf "$INSTALL_DIR/hippocraft.AppImage" "$INSTALL_DIR/hippocraft"
        echo "  installed: $INSTALL_DIR/hippocraft.AppImage"
    fi
    rm -f "$_deb" 2>/dev/null || true
else
    # Non-apt: AppImage
    echo "  downloading AppImage..."
    mkdir -p "$INSTALL_DIR"
    curl -fL "$HC_APPIMAGE_URL" -o "$INSTALL_DIR/hippocraft.AppImage"
    chmod +x "$INSTALL_DIR/hippocraft.AppImage"
    ln -sf "$INSTALL_DIR/hippocraft.AppImage" "$INSTALL_DIR/hippocraft"
    echo "  installed: $INSTALL_DIR/hippocraft.AppImage"
fi

echo ""
echo "Done. CRAFT_FONTS_DIR=$FONTS_DIR"
echo "Open a new shell (or: source ~/.zshenv) then launch HippoCraft/pdfcraft."
