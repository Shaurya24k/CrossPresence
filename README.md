# CrossPresence

A Mac menu bar app that shows the Windows games you play in CrossOver on your Discord profile, with the game's official name, artwork and a timer.

<img src="docs/discord.png" width="520" alt="Discord profile showing Playing The Last of Us Part II Remastered, with artwork and a timer">

## Install

Needs macOS 13 or newer (Apple silicon or Intel) and the Discord desktop app.

1. Download **[CrossPresence.dmg](https://github.com/Shaurya24k/CrossPresence/releases/latest/download/CrossPresence.dmg)**.
2. Open it and drag CrossPresence into Applications.
3. Open CrossPresence. A game controller icon appears in the menu bar.

### The first time you open it

macOS will say it can't check the app for malicious software. That's because CrossPresence isn't signed with a paid Apple Developer account, so Apple hasn't scanned it. All the code is in this repository, so you can read it or build the app yourself (below) instead.

If you're happy to go ahead: close the warning, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to CrossPresence. You only do this once per version. Only do this for a copy downloaded from this page.

### Build it yourself

Needs Apple's Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Shaurya24k/CrossPresence.git
cd CrossPresence
sh install.sh
```

This puts the app in `~/Applications`.

### Remove it

Quit CrossPresence and move it to the Trash. To also remove its saved data, run `sh uninstall.sh`.

In Discord, turn on activity sharing in the Activity Privacy settings.

## Use

Open CrossPresence when you want your games to show on Discord, and choose Quit from its menu when you don't. It never opens by itself.

## Menu

<img src="docs/menu.png" width="380" alt="CrossPresence menu with Automatic, Always On and Off modes">

- **Automatic (with CrossOver):** starts when CrossOver, one of its game shortcuts or Whisky opens. Stops about a minute after it closes and no Windows program is running.
- **Always On:** use this for other Wine apps.
- **Off:** shows nothing.
- **Fix a Game:** appears while a Windows program is running. Pick the right game if one is missing or wrong, or hide a program. Your choice is remembered.

<img src="docs/picker.png" width="340" alt="Window for choosing which game a program is, with a search box">

## How games are recognised

1. The exe and folder, against Discord's own game list (updated daily)
2. The Steam, Epic or GOG ID from the store's install files
3. The store's name for the game, or its install folder
4. For games outside a store: an exe name only one game uses, a folder named after a game, or an exe named after a game

## Privacy

- No Discord login, password or token is ever asked for.
- The only internet request downloads Discord's public game list.
- It reads the list of running programs to find Windows games. That stays on your Mac; only the matched game goes to the Discord app.

CrossPresence is unofficial and not affiliated with Discord or CodeWeavers. Built with AI assistance (Claude).

## Limits

- A game Discord doesn't list can't be shown under its own name.
- Editions that share an exe, such as a demo and the full game, can be mixed up if the folder is renamed. Use Fix a Game.

## License

CrossPresence is made by [Shaurya24k](https://github.com/Shaurya24k).

[MIT](LICENSE)
