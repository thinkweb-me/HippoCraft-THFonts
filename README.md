# HippoCraft-THFonts

Scripts to install **HippoCraft 0.18.1-th27.1+** with Thai official fonts (`CRAFT_FONTS_DIR`) on Windows and Linux.

HippoCraft is a Thai-focused fork of [PdfCraft](https://github.com/storytold/pdfcraft) by [Dojo-mAn](https://dojojin.tech). Version 0.18.1-th27.1+ includes **TH12** — Thai text rendering in Fill & Sign, text boxes, form fields, watermarks, headers, and footers (upstream [PR #6632](https://github.com/storytold/pdfcraft/pull/6632)).

---

## Windows — `Install-HippoCraft-Full.ps1`

Installs/upgrades HippoCraft + sets `CRAFT_FONTS_DIR` to TH Sarabun New. No admin required (per-user install).

```powershell
Set-ExecutionPolicy -Scope CurrentUser Bypass -Force
.\Install-HippoCraft-Full.ps1
```

**Prerequisite:** TH Sarabun New requires the Windows Thai language pack.  
Settings → Time & language → Language & region → Add a language → Thai (Language pack + Basic typing).

---

## Windows — `Set-HippoCraftThaiFont.ps1`

Font-only setup: copies TH Sarabun New into HippoCraft's fonts dir and sets `CRAFT_FONTS_DIR`. Use this if HippoCraft is already installed.

```powershell
.\Set-HippoCraftThaiFont.ps1
```

---

## Linux — `HippoCraft-TH.sh`

Installs HippoCraft (`.deb` on Debian/Ubuntu/Kali, AppImage fallback) + downloads Thai official fonts into `CRAFT_FONTS_DIR`.

```zsh
zsh HippoCraft-TH.sh
```

**Thai fonts included:**

| Font | Source |
|---|---|
| Sarabun | Google Fonts (TLWG / TH Sarabun derivative) |
| Noto Sans Thai | Google Fonts |
| Noto Serif Thai | Google Fonts |
| Kanit | Google Fonts |
| Prompt | Google Fonts |
| fonts-tlwg-* | apt (Kinnari, Norasi, Waree, Garuda, Umpush, Purisa, Loma) |

> HippoCraft 0.18.1-th27.1 also bundles Sarabun, Noto Sans Thai, and IBM Plex Sans Thai internally — `CRAFT_FONTS_DIR` is optional but lets you override the font used.

---

## Download URLs (0.18.1-th27.1.b4713, released 2026-11-21)

| Platform | URL |
|---|---|
| Windows x64 MSI | `https://upl.dojojin.tech/pub/fil/ux5v3u46` |
| Windows x86 MSI | `https://upl.dojojin.tech/pub/fil/1xfrmles` |
| Windows ARM64 MSI | `https://upl.dojojin.tech/pub/fil/oowxgic2` |
| Windows x64 portable | `https://upl.dojojin.tech/pub/fil/zozagraa` |
| Microsoft Store | https://apps.microsoft.com/detail/9PLQ0VDJ6NW4 |
| Linux AppImage | `https://upl.dojojin.tech/pub/fil/ptgs762t` |
| Linux .deb | `https://upl.dojojin.tech/pub/fil/8pvbdxyu` |
| Linux CLI tar.gz | `https://upl.dojojin.tech/pub/fil/48o09gkd` |
| macOS universal DMG | `https://upl.dojojin.tech/pub/fil/6uurxfs9` |
| macOS CLI zip | `https://upl.dojojin.tech/pub/fil/6v7b686e` |
