# Changelog

All notable changes to CrossPresence are listed here.
This project follows [Keep a Changelog](https://keepachangelog.com/), and versions aim for
[Semantic Versioning](https://semver.org/).

## [1.1] - 2026-12-23

### Added
- Ready-made download. No Terminal, Python or developer tools needed.

### Changed
- Detection is now built into the app instead of a separate Python script.
- The timer counts from when the game really started, even if CrossPresence or Discord was opened later.

## [1.0] - 2026-12-23 (CrossPresence)

### Added
- Menu bar app with Automatic, Always On and Off modes. It replaces the background service and never opens by itself.
- Fix a Game: pick the right game, or hide a program, from the menu.
- Recognises games outside store folders by exe name, folder name or a unique exe on Discord's list.

### Fixed
- Games whose launcher starts them with a relative path, such as `./game.exe`, are now detected.
- When several entries match an exe, the most specific path wins.
