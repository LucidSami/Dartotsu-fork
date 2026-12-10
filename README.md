<div align="center">

<img src="assets/images/logo.png" alt="WeebVerse Logo" width="140" />

# WeebVerse

**Anime • Manga • Light Novels — v1.00 LTS**

<p>
  <img src="https://img.shields.io/badge/version-v1.00%20LTS-FF007F?style=for-the-badge&labelColor=000000" alt="Version v1.00 LTS" />
  <img src="https://img.shields.io/badge/package-com.weebverse.app-FF1744?style=for-the-badge&labelColor=000000" alt="Package ID" />
  <img src="https://img.shields.io/badge/platforms-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20macOS%20%7C%20iOS-FF007F?style=for-the-badge&labelColor=000000" alt="Supported Platforms" />
  <a href="https://github.com/LucidSami/Dartotsu-fork/releases"><img src="https://img.shields.io/github/v/release/LucidSami/Dartotsu-fork?style=for-the-badge&label=Releases&labelColor=000000&color=FF1744" alt="GitHub Releases" /></a>
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/license-UPL-FF5DAE?style=for-the-badge&labelColor=000000" alt="License UPL" /></a>
</p>

</div>

**WeebVerse** is an independent, multiplatform Flutter client built for **AniList**, **MyAnimeList (MAL)**, and **Simkl** tracking, seasonal discovery, modular third-party extensions, and smooth cross-device media playback & reading.

---

> [!IMPORTANT]
> ### 🛡️ DMCA & Copyright Disclaimer: Tracking Client Only
> **WeebVerse is strictly a personal library management and list-tracking application.**
>
> - **Zero Hosted Content**: This application and repository do **NOT** host, upload, scrape, stream, distribute, or store any copyrighted media files (no anime video streams, manga scanlations, novel text, or torrent files).
> - **Official API Frontend**: WeebVerse interfaces with official public tracking services ([AniList](https://anilist.co), [MyAnimeList](https://myanimelist.net), and [Simkl](https://simkl.com)) via their official APIs so users can manage watchlists, reading lists, scores, and progress.
> - **Third-Party Extensions**: External extension repositories and add-ons are completely decoupled, optional, and maintained by independent third parties. WeebVerse has no ownership or affiliation with any external extension sources; users are solely responsible for their own usage and compliance with local laws.

---

## ✨ Highlights in v1.00 LTS

- **Saikou + AMOLED Black Preset by Default**
  - True `#000000` AMOLED dark surfaces paired with Saikou crimson & hot-pink accents (`#FF1744` / `#FF007F` / `#FF5DAE`), zero glass/blur compositing overhead, matching splash/icon branding, and multiple selectable Material 3 themes.
- **Accurate Multi-Provider Discovery & Search (AniList, MAL & Simkl)**
  - Chronological **Previous Season**, **This Season**, and **Next Season** carousels, release calendar, interactive **Genres** & **Top Score** browsing, `SEARCH_MATCH`-ranked AniList search, seasonal/genre/format-filtered MAL search (with full fallback handling), and offline-first caching.
- **Robust Built-In Extension Runtime Across All Platforms**
  - Custom-built **Aniyomi** (Anime & Manga) and **CloudStream** runtimes—along with **Mangayomi** (Anime & Manga), **LNReader** (Light Novels), and bundled **Java 21 JRE** on Desktop / **OpenJDK Zero** on iOS—ship built directly into Android, Linux, Windows, macOS, and iOS packages with zero external runtime downloads, paired with interactive Cloudflare WebView verification and cookie syncing.
- **Dual Video Playback Engines & Dedicated Readers**
  - Choice of hardware-accelerated **ExoPlayer (Media3)** on Android or **MPV (`media_kit`)** across Android and Desktop, crisp subtitle rendering, locked `2×` long-press speed gesture, Rust-powered peer-to-peer torrent streaming, and dedicated Manga & Light Novel readers.
- **True Multiplatform Releases**
  - Native builds for **Android** (split-ABI & universal APKs), self-contained **Linux x64** bundle, portable **Windows x64** bundle, **macOS Universal** DMG, and **iOS** IPA.

---

## 📥 Downloads

Pre-built release packages are published on **[GitHub Releases](https://github.com/LucidSami/Dartotsu-fork/releases)**:

| Platform | Package | Notes |
| :--- | :--- | :--- |
| **Android (ARM64)** | `WeebVerse-Android-arm64-v8a.apk` | Recommended for modern 64-bit Android devices (`com.weebverse.app`) |
| **Android (ARMv7)** | `WeebVerse-Android-armeabi-v7a.apk` | For 32-bit ARM Android devices |
| **Android (x86_64)** | `WeebVerse-Android-x86_64.apk` | For x86_64 Android devices / emulators |
| **Android (Universal)** | `WeebVerse-Android-universal.apk` | Fat APK with all ABIs bundled |
| **Linux (x64)** | `WeebVerse-Linux-x64.tar.gz` | Self-contained bundle — extract and run `./WeebVerse.sh` or `./weebverse` |
| **Windows (x64)** | `WeebVerse-Windows-x64.zip` | Portable x64 Windows bundle — extract and launch `weebverse.exe` |
| **macOS (Universal)** | `WeebVerse-macOS-universal.dmg` | Universal Apple Silicon + Intel disk image |
| **iOS (Unsigned)** | `WeebVerse-iOS-unsigned.ipa` | Unsigned IPA for sideloading / self-signing |

---

## 🛠️ Building from Source

### Prerequisites
- **[Flutter SDK](https://flutter.dev)** (`3.47.5` stable recommended)
- **[Rust Toolchain](https://rustup.rs)** (required for building the native torrent library)
- **Android**: Java 21 JDK + Android SDK / NDK (`28.2.13676358`) + CMake / Ninja
- **Linux Desktop**: `clang`, `cmake`, `ninja`, `pkgconf`, `gtk3`, `mpv`, `wpewebkit` + `libwpe`, `patchelf`

### Build Commands

```bash
# Clone the repository (including submodules)
git clone --recursive https://github.com/LucidSami/Dartotsu-fork.git
cd Dartotsu-fork

# Fetch Flutter/Dart dependencies and generate localizations
flutter pub get
flutter gen-l10n

# Android Release APKs (Split per ABI or Universal)
flutter build apk --release --split-per-abi
flutter build apk --release

# Linux Desktop (Release + Self-Contained Bundle)
flutter config --enable-linux-desktop
flutter build linux --release
bash scripts/package_linux_bundle.sh build/linux/x64/release/bundle

# Windows Desktop
flutter config --enable-windows-desktop
flutter build windows --release

# macOS Desktop
flutter config --enable-macos-desktop
flutter build macos --release

# iOS Unsigned Release
flutter build ios --release --no-codesign
```

### Analysis & Tests

```bash
flutter analyze
flutter test
```

---

## 🤝 Upstream Ecosystem Acknowledgments

WeebVerse builds upon years of open-source innovation from the broader anime, manga, and light-novel community:
- **[Dartotsu](https://github.com/aayush2622/Dartotsu)**
- **[Saikou](https://github.com/saikou-app/saikou)**
- **[Dantotsu](https://git.rebelonion.dev/rebelonion/Dantotsu/)**
- **[AnymeX](https://github.com/RyanYuuki/AnymeX)**
- **[CloudStream](https://github.com/recloudstream/cloudstream)**
- **[LNReader](https://github.com/LNReader/lnreader)**

## 📄 License

WeebVerse is distributed under the **Unabandon Public License (UPL)**. See [LICENSE.md](LICENSE.md) for the full license text.
