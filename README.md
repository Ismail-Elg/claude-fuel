<img src="Assets/banner.png" alt="">

# Fuel

A macOS menu bar app for tracking your Claude Code usage limits. It uses no tokens and never sees your sign-in.

Unofficial, not affiliated with Anthropic.

<img src="Assets/screenshot.png" width="600" alt="Fuel in the menu bar with its popover open, showing the limits, when they reset, the extra usage and the estimated cost">

The menu bar shows how much of your 5-hour and weekly limits you've used. Click it for per-model limits, reset times and what your usage would cost at API prices.

## Install

You need macOS 14 or later and Claude Code, signed in with a Claude subscription.

1. Download the `.dmg` from the [latest release](https://github.com/Ismail-Elg/claude-fuel/releases/latest) and drag Fuel to Applications.
2. Open it. macOS blocks it the first time, so go to System Settings > Privacy & Security and click **Open Anyway**.

Or clone the repo and run `./install.sh` to build it yourself. macOS doesn't block it that way.

Fuel starts when you log in and checks for updates once a day. If there's a new version, you'll see it when you click the menu bar icon.

## How it works

Fuel gets your limits from the Claude Code on your Mac and estimates the cost from its logs. It checks GitHub for updates and doesn't connect to anything else.

## License

[MIT](LICENSE)
