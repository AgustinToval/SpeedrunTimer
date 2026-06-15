# Speedrun Timer

A lightweight dungeon timer for **World of Warcraft 3.3.5a (Wrath of the Lich King)**.
Times your 5-man dungeon runs and compares them against your own personal records.

Built and tested for private servers such as **UltimoWow**.

## Features

- ⏱️ **Auto-start** — the timer begins the moment you zone into a 5-man dungeon.
- 🥇 **Personal records** — saves your best time per dungeon *and difficulty* (Normal / Heroic).
- 🎯 **Live pace** — the timer turns **green** while you're ahead of your PB and **red** when you fall behind.
- 💾 **Persistent** — records are stored per character and survive logouts/reloads.
- 🪟 **Movable window** — drag it anywhere; position is remembered.

## Download

➡️ **[Download the latest release](https://github.com/AgustinToval/SpeedrunTimer/releases/latest)** — grab `SpeedrunTimer.zip` from the assets.

All releases are listed on the [Releases page](https://github.com/AgustinToval/SpeedrunTimer/releases).

## Installation

1. Download `SpeedrunTimer.zip` from the [latest release](https://github.com/AgustinToval/SpeedrunTimer/releases/latest).
2. Extract it so that the folder lands here:
   ```
   World of Warcraft\Interface\AddOns\SpeedrunTimer\
   ```
   The folder must contain `SpeedrunTimer.toc` directly inside it.
3. Restart the game (or `/reload` if already logged in).
4. Make sure **Speedrun Timer** is enabled in the AddOns list at the character screen.

## Usage

Just walk into a dungeon — the timer starts automatically and stops when you leave,
recording your time. You can also drive it manually:

| Command | Action |
|---------|--------|
| `/srt start` | Start timing manually |
| `/srt stop`  | Finish the run and save it |
| `/srt reset` | Reset the current timer |
| `/srt pb`    | List your personal records |
| `/srt clear` | Delete all saved records |
| `/srt show` / `/srt hide` | Toggle the window |

`/speedrun` works as an alias for `/srt`.

## How "finishing" works

The current version records a run when you **leave the instance**. A future version
can be wired to stop on the final boss kill — open an issue if you want that for a
specific dungeon.

## Building a release

Tag a commit and push it; the GitHub Action packages the addon automatically:

```bash
git tag v1.0.0
git push origin v1.0.0
```

This produces a correctly-structured `SpeedrunTimer.zip` attached to the release.

## License

MIT — see [LICENSE](LICENSE).
