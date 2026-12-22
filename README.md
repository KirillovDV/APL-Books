![APL-Books](docs/images/cover.svg)

<div align="center">

**[Download APL-Books.zip](https://github.com/KirillovDV/APL-Books/releases/download/v0.3.0-beta.1/APL-Books.zip)**　 ·　 [Releases](https://github.com/KirillovDV/APL-Books/releases)　 ·　 [По-русски](README.ru.md)　 ·　 [Report an issue](https://github.com/KirillovDV/APL-Books/issues/new/choose)

![Build](https://github.com/KirillovDV/APL-Books/actions/workflows/build.yml/badge.svg)
![Beta](https://img.shields.io/badge/public_beta-0.3.0-333333)
![KOReader](https://img.shields.io/badge/KOReader-v2026.07.1-666666)
![License](https://img.shields.io/badge/license-AGPL--3.0%2B-333333)

</div>

# APL-Books for KOReader

Pick up your last book, browse covers and adjust the light without losing your page. APL-Books is a touch interface that runs as a KOReader plugin. Your documents, progress and annotations stay in KOReader.

<table><tr><td width="33%"><img src="docs/images/homeEN.png" alt="Home"></td><td width="33%"><img src="docs/images/libraryEN.png" alt="Library"></td><td width="33%"><img src="docs/images/readingEN.png" alt="Reading menu"></td></tr>
<tr><th>Home</th><th>Library</th><th>Reading menu</th></tr></table>

## While you read

| Gesture | Action |
| --- | --- |
| Tap the middle of a page | Open contents, search, themes and settings |
| Swipe down | Open Control Center for light, warmth and connectivity |
| Swipe up from the bottom edge | Return to your library home |
| Hold a word | Look it up or start a selection |

Save a type layout under **My themes** and reuse it across reflowable books. Set a sleep image from your own folder or use the current cover. Sliders update small screen regions during drags. Refresh behavior depends on the display driver.

<table><tr><td width="33%"><img src="docs/images/themesEN.png" alt="Typography"></td><td width="33%"><img src="docs/images/control.png" alt="Control Center"></td><td width="33%"><img src="docs/images/chat.png" alt="Optional Assistant"></td></tr>
<tr><th>Typography</th><th>Control Center</th><th>Optional Assistant</th></tr></table>

*Actual KOReader SDL captures with sample books and simulated network and chat responses. The second row includes Russian UI.*

<details>
<summary>Sleep screens · view three examples</summary>

Open Interface settings → Sleep screen. Put personal images in the screensaver folder or choose a different directory. Try Preview before putting the reader to sleep.

<img width="32%" alt="Sleep settings" src="docs/images/sleepImages.png"> <img width="32%" alt="Lighthouse" src="docs/images/sleepLighthouse.png"> <img width="32%" alt="White Nights" src="docs/images/sleepBook.png">

</details>

## Install

1. Start with a working [KOReader](https://github.com/koreader/koreader/releases) installation. Back up your settings, disable competing home screen plugins and quit KOReader.
2. Download **[APL-Books.zip](https://github.com/KirillovDV/APL-Books/releases/download/v0.3.0-beta.1/APL-Books.zip)** from the release assets. Extract it on your computer.
3. Copy the **books.koplugin** folder from `koreader/plugins/` into the **plugins** directory of your KOReader data folder. The resulting path should end in `plugins/books.koplugin/main.lua`. On Android use KOReader’s writable data directory.
4. Restart KOReader. Enable external plugins and APL-Books in Plugin management if necessary. Choose your books folder, dark mode and contrast, then tap **Open library**.

The UI follows KOReader’s language after restart. English and Russian are included. Other languages fall back to English. Use **More → Interface settings** for startup behavior and the sleep screen. Swipe to the next menu page if needed.

## Compatibility

| Environment | Public beta status |
| --- | --- |
| KOReader v2026.07.1 · Linux ARM64 SDL | [Automated checks](docs/verification.md) at 600×800, 768×1024 and 1272×1696 |
| Kindle, Kobo, PocketBook, Android | Seeking physical device reports for this release |
| Button-only readers | Touch gestures required for the full experience |

Wi-Fi, light, warmth and suspend depend on the device. Bluetooth control is Kindle-specific. Some actions open native KOReader or third-party dialogs.

## Optional AI

Install [Assistant 1.22](https://github.com/omer-faruq/assistant.koplugin/releases/tag/v1.22) separately and configure your own provider. **AI** on Home opens a general chat. Hold it for history, or tap the pencil for a fresh conversation. Selecting text in a book gives you a separate conversation with a quote you can tap to return to the page.

Sending a request may share selected text, surrounding pages, attached content and prior messages with your provider. Saved history is optional and **unencrypted** in `settings/books-chats.json`. No provider keys are bundled.

## Update or remove

**Offline update** · Copy the trusted release’s `APL-Books.zip` and `SHA256SUMS` directly into the KOReader data folder. Open **More → Interface settings → About → Install update**, confirm and restart immediately. The checksum detects corruption. Only install files from the official release. A timestamped backup stays beside the plugin. Remove the two update files after success.

**Manual update or rollback** · Quit KOReader. Move the old folder outside plugins, then copy the new folder in or rename the backup to `books.koplugin`. Keep custom translations separately.

**Uninstall** · With KOReader closed, remove only `plugins/books.koplugin`. If startup fails, do this from a computer. Saved settings, chat history and the separate `screensaver` folder remain.

---

[Build and contribute](CONTRIBUTING.md) · [Translate](translations/README.md) · [Changelog](CHANGELOG.md) · [Credits](NOTICE.md) · [AGPL-3.0-or-later](LICENSE)
