# Tickerbird: guide for AI assistants

macOS menu bar app (Swift, SwiftUI, Swift Package Manager). No dependencies, no API keys, no configuration.

## Install it for the user

1. Check the system: `sw_vers -productVersion` must be 14 or newer. It cannot run on Windows, Linux or iOS.
2. Check the tools: `xcode-select -p`. If that fails, run `xcode-select --install`, ask the user to click **Install** in the window and wait until they confirm it is finished. You cannot click it for them.
3. In the repository folder run `./install.sh`. The first build takes a few minutes, so use a timeout of at least 10 minutes.
4. Success looks like `✅ Done`. Verify with `pgrep -f Tickerbird.app/Contents/MacOS/Tickerbird`.
5. Tell the user: the icon is a small chart line in the menu bar (there is no Dock icon), the shortcut is ⌥⌘S, and the app opens at login unless that is switched off in Settings.

No `sudo` is needed, and Gatekeeper does not have to be disabled. If `/Applications` is not writable or contains another app called Tickerbird, use `APP_DIR=~/Applications ./install.sh`. Never delete the other app yourself.

## Change the code

- Build only: `swift build -c release`. Build, install and restart: `./install.sh`. There is no test suite.
- `App.swift` menu bar and window, `ContentView.swift` list and portfolio, `DetailView.swift` charts and key figures, `Store.swift` state and storage (UserDefaults), `Market.swift` and `Yahoo.swift` prices, `News.swift` headlines, `PortfolioImport.swift` CSV import, `Providers.swift` symbols and ECB rates.
- Texts: the keys are the English strings in `Resources/i18n/en.txt`. Every other language file has the same lines in the same order, so always add or remove a line in **all** files. Use `t("…")` in the code.
- Code comments are in German.
- Never commit personal data such as portfolio exports or backups.
