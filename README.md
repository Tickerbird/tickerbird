<p align="center"><img src="icon/icon.png" width="112" alt=""></p>
<h1 align="center">Tickerbird</h1>
<p align="center">Stocks, ETFs, crypto and your portfolio in the Mac menu bar.<br>Free, open source, no account, no tracking.</p>

<p align="center"><img src="docs/overview.png" width="841" alt="Tickerbird window: favorites with prices and mini charts, next to it the details of Apple with chart and position"></p>

<table align="center">
  <tr>
    <th>Portfolio</th>
    <th>Light mode</th>
    <th>Settings</th>
  </tr>
  <tr>
    <td><img src="docs/portfolio.png" height="380" alt="Portfolio with total value, daily change and positions"></td>
    <td><img src="docs/light.png" height="380" alt="Favorites in light mode"></td>
    <td><img src="docs/settings.png" height="380" alt="Settings for language, currency, refresh rate and menu bar"></td>
  </tr>
</table>
<p align="center"><sub>The portfolio shown is made up.</sub></p>

## Install

Open the **Terminal** app, paste this line and press Return:

```bash
git clone https://github.com/Tickerbird/tickerbird.git && cd tickerbird && ./install.sh
```

That is all. The script builds the app on your Mac, puts it in your Applications folder and starts it. The first build takes a few minutes.

- **You need:** macOS 14 (Sonoma) or newer, Apple Silicon or Intel. No Xcode, no Apple developer account.
- **If macOS asks to install the "Command Line Tools":** click *Install*, wait until it is finished, then paste the line again. They are free and come from Apple.
- **No "unidentified developer" warning:** the app is built on your own Mac, so macOS does not block it.

<details>
<summary><b>Let an AI do it</b> (Claude Code, Codex, Cursor …)</summary>

Paste this into your coding assistant:

> Install Tickerbird on my Mac from https://github.com/Tickerbird/tickerbird. Clone the repository, read AGENTS.md and follow the installation steps. Tell me when it is running.

</details>

<details>
<summary><b>Without git</b></summary>

1. Click **Code → Download ZIP** above and unzip it.
2. In Terminal, type `zsh ` (with a space), drag the file `install.sh` from the unzipped folder into the window and press Return.

</details>

## First steps

1. Click the chart line in the menu bar at the top right, or press **⌥⌘S**.
2. Search for a stock, ETF, coin or ISIN and add it to your favorites.
3. To import a portfolio, drag a CSV export from your broker onto the menu bar icon. No export? Fill in [this template](examples/portfolio-template.csv).

## Features

- Live list with mini charts, optional prices right in the menu bar
- Several portfolios with profit and loss, CSV import and average buy price
- Charts, key figures, performance and dividends
- Price alerts as macOS notifications
- News for your own values, sources selectable by country
- Indices, currencies, crypto and commodities
- 16 languages, light and dark mode

## Your data

- Favorites, portfolios and alerts are stored **only on your Mac**. There is no Tickerbird server and no analytics.
- The app contacts Yahoo Finance (prices, search), Google News (headlines) and the European Central Bank (exchange rates). They see your IP address and which symbols or names are requested, never your share counts or buy prices.
- Tickerbird never asks for broker logins. The broker button only opens the broker's own website.

## Update, move, remove

| | |
|---|---|
| **Update** | `cd tickerbird && git pull && ./install.sh` (your data stays) |
| **Back up or move to another Mac** | Settings → Backup → Export |
| **Stop opening at login** | Settings → General (it is on by default) |
| **Remove** | Quit Tickerbird and move it to the Trash. To delete your data too: `defaults delete app.tickerbird.open` |

## Problems?

| Message | Solution |
|---|---|
| `Command Line Tools are missing` | Click *Install* in the window, wait, run the command again |
| `The build failed` | Install pending updates in System Settings → General → Software Update, then try again |
| `is a different app` or `Could not write to` | Run `APP_DIR=~/Applications ./install.sh` |
| No icon in the menu bar | The menu bar may be full. Press **⌥⌘S** or close another menu bar app |
| "No quote" or source busy | Yahoo sometimes limits requests. Wait a minute or choose a longer refresh interval in Settings |

## Please note

- **Not investment advice.** Prices can be delayed, incomplete or wrong. Check them with your broker before you trade.
- Yahoo Finance has no official public API. Tickerbird uses the same unofficial interface as many other open-source tools, and it can stop working at any time. Prices and Google News feeds are meant for **personal, non-commercial use**. Their terms apply to you as the user.
- Tickerbird is not affiliated with Yahoo, Google, Apple or any broker named in the app. All trademarks belong to their owners.

## License

[MIT](LICENSE). The license covers the code, not the price and news data of third parties.
