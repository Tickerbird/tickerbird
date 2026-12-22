<p align="center"><img src="docs/banner.png" alt="Tickerbird: stocks, ETFs, crypto and your portfolio in the Mac menu bar. Free, open source, no account."></p>

<p align="center">
  <b><a href="#install">Install with one line</a></b> &nbsp;·&nbsp;
  <b><a href="https://tickerbird.github.io/">Try the demo</a></b> &nbsp;·&nbsp;
  <a href="#features">Features</a> &nbsp;·&nbsp;
  <a href="#your-data">Your data</a> &nbsp;·&nbsp;
  <a href="#problems">Help</a>
</p>

Tickerbird sits in your Mac's menu bar and shows your markets with one click, without a browser tab, a subscription or a sign-up.

<table>
  <tr>
    <td colspan="3"><img src="docs/news.png" width="841" alt="News about the stocks in your portfolio, next to the portfolio with total value and positions"><br><b>News and portfolio side by side.</b> Headlines only about the things you own or follow.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><img src="docs/portfolio.png" alt="Portfolio with total value, daily change and positions"><br><b>Portfolio.</b> Value, today's change and every position.</td>
    <td width="33%" valign="top"><img src="docs/details.png" alt="Price alerts, performance, key statistics and news of one stock"><br><b>Details.</b> Alerts, performance, key figures and news.</td>
    <td width="33%" valign="top"><img src="docs/light.png" alt="Favorites with prices and mini charts in light mode"><br><b>Favorites.</b> Mini charts, in light or dark.</td>
  </tr>
</table>
<p align="center"><sub>Portfolio and headlines in the pictures are made up.</sub></p>

## Features

| | |
|---|---|
| 📈 **Prices** | Stocks, ETFs, funds, indices, currencies, crypto and commodities from around the world. Refreshes every 15 seconds to 5 minutes. |
| 🖥️ **Menu bar** | Show the values you choose right in the menu bar, or just the icon. **⌥⌘S** opens Tickerbird from anywhere. |
| 💼 **Portfolios** | As many as you like, with profit and loss, average buy price and share of the total. Hide the amounts with one click. |
| 📥 **Import** | Drag a CSV export from your broker onto the icon. Buys and sells are added up for you. |
| 📰 **News** | Headlines for your portfolio, your favorites or the whole market. Search, sort and choose your sources by country. |
| 📰 **News notifications** | A macOS notification when there is a new headline about your stocks, even with the window closed. Checked every 10 minutes, can be turned off in Settings → News sources. |
| 🔔 **Price alerts** | A macOS notification when a price goes above or below your limit, or moves by a set percentage. |
| 📊 **Charts and figures** | From one day to the full history, performance from one month to five years, day range, 52-week high and low. |
| 🌍 **For everyone** | 16 languages, your own display currency, light and dark mode, a large view and backup to a file. |

## Install

Open the **Terminal** app, paste this line and press Return:

```bash
[ -d ~/tickerbird ] || git clone https://github.com/Tickerbird/tickerbird.git ~/tickerbird; cd ~/tickerbird && git pull -q && ./install.sh
```

That is all. The script builds the app on your Mac, puts it in your Applications folder and starts it. The first build takes a few minutes.

**To update later, paste the same line again.** It downloads the newest version and rebuilds the app. Your data stays.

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
3. To import a portfolio, drag a CSV export from your broker onto the menu bar icon. No export? Fill in [this template](docs/portfolio-template.csv).

## Your data

- Favorites, portfolios and alerts are stored **only on your Mac**. There is no Tickerbird server and no analytics.
- The app contacts Yahoo Finance (prices, search), Google News and the news sites selected in Settings (headlines) and the European Central Bank (exchange rates). They see your IP address and which symbols or names are requested, never your share counts or buy prices.
- Tickerbird never asks for broker logins. The broker button only opens the broker's own website.

## Update, move, remove

| | |
|---|---|
| **Update** | Paste the install line again (your data stays) |
| **Back up or move to another Mac** | Settings → Backup → Export |
| **Stop opening at login** | Settings → General (it is on by default) |
| **Remove** | Quit Tickerbird and move it to the Trash. To delete your data too: `defaults delete app.tickerbird.open` |

## Problems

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
