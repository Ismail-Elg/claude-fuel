<img src="Assets/banner.png" alt="">

# Fuel

See your Claude Code usage limits in the macOS menu bar. Unofficial, not affiliated with Anthropic.

<img src="Assets/screenshot.png" width="600" alt="Fuel in the menu bar with its popover open, showing the limits, when they reset and the estimated cost">

## Install

You need macOS 14 or later and Claude Code, signed in with a Claude subscription.

1. Download the `.dmg` from the [latest release](https://github.com/Ismail-Elg/claude-fuel/releases/latest) and drag Fuel to Applications.
2. Open it. macOS blocks it the first time, so go to System Settings > Privacy & Security and click **Open Anyway**.

Fuel starts when you log in and tells you when there's an update. To build it yourself, run `./install.sh`.

## How it works

Fuel asks the Claude Code on your Mac for your limits and estimates the cost from its logs. This uses no tokens, and Fuel never sees your sign-in. It only goes online itself to look for updates.

## License

[MIT](LICENSE)
