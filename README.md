# Notchi — Pet Farm edition

A fork of [Notchi](https://github.com/sk-ruban/notchi) by Ruban that turns its grass island into a little pet farm: every Claude Code session gets its own pet, its own color and its own spot, and the whole farm can pop out of the notch into a floating window.

![Notchi Pet Farm demo](assets/farm/notchi-demo.gif)

[▶ Watch the full demo (MP4, 49 s)](assets/farm/notchi-demo.mp4) · [⬇ Download the app](https://github.com/EstebanRicom/notchi/releases/latest)

## Why a fork

I run five to seven Claude Code sessions at once, and in the notch they were a row of identical orange Claudes: I couldn't tell which one needed me without opening the panel, and the panel hides half the screen. I wanted a farm I could keep in sight, with pets I can tell apart at a glance.

The original author has said Notchi stays notch-only, since that's the core of the app ([#12](https://github.com/sk-ruban/notchi/issues/12)), and most of this goes beyond that. Every change has been sent upstream as a pull request; until they land, they live here, so nobody else has to build them again. Issues and pull requests are welcome.

## Meet Peach and Nabito

<table>
  <tr>
    <td align="center"><img src="assets/farm/peach.gif" alt="Peach, the orange-and-white cat" width="200"><br><b>Peach</b><br>the orange-and-white cat</td>
    <td align="center"><img src="assets/farm/nabito.gif" alt="Nabito, the black cat" width="200"><br><b>Nabito</b><br>the black cat</td>
  </tr>
</table>

Nine cats in twenty are Peach, nine are Nabito, and the rest are cats in one of the farm's colors.

## What the Pet Farm adds

- **A pet for every session.** Half of them are Claudes in color (70% of those orange), the other half a cat, frog, ghost or octopus. Each conversation keeps its pet and color for good: through restarts, `/rename` and resuming it under a new session id.
- **Your pick.** Right-click a pet or a session row to choose its color or its animal.
- **Names on hover.** Point at a pet to see which session it is.
- **Pets that wander.** Idle and working pets stroll the grass, passing in front of and behind each other; a pet that is waiting for you stands still. A crowded island zooms out so six or seven fit.
- **Growing with context.** A pet grows from 100% to 140% of its size as its session's context fills up.
- **Pick them up.** Drag a pet to a new spot and it stays there. It does not like being held.
- **Subagents in the family look.** A session's subagents show up as minis in their parent's animal and color.
- **A floating window.** Pop the farm out of the notch into a window you can move, resize (80–140%), snap to a corner of the screen, lock and fade. Locked and see-through, clicks pass to the window behind it. It stays put across Spaces and steps aside while the notch is open.
- **A reload button for usage**, for when you switch Claude accounts.
- **A chime when a session finishes replying**, even with the terminal in front (Settings → General).

These are proposed upstream as [#186](https://github.com/sk-ruban/notchi/pull/186), [#187](https://github.com/sk-ruban/notchi/pull/187), [#188](https://github.com/sk-ruban/notchi/pull/188), [#189](https://github.com/sk-ruban/notchi/pull/189), [#190](https://github.com/sk-ruban/notchi/pull/190), [#191](https://github.com/sk-ruban/notchi/pull/191) and [#192](https://github.com/sk-ruban/notchi/pull/192). This fork follows the original's `main` and stays GPL-3.0.

## Install the Pet Farm edition

1. Download the DMG (`Notchi-PetFarm-….dmg`) from the [latest release](https://github.com/EstebanRicom/notchi/releases/latest).
2. Open it and drag Notchi to Applications. It replaces the original Notchi if you have it (they share the same app id and settings).
3. The app is signed ad hoc, not notarized, so the first time macOS refuses to open it. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Notchi, or run `xattr -dr com.apple.quarantine /Applications/Notchi.app`.
4. Everything else (hooks, keychain, settings) works as described below.

Automatic updates are off in this build: "Check for Updates" would install the original Notchi over it.

---

## About Notchi (original README)

A macOS notch companion that reacts to Claude Code and Codex activity in real-time.

[![Download for macOS](assets/download-macos.svg)][dmg]

https://github.com/user-attachments/assets/e417bd40-cae8-47c0-998a-905166cf3513

## What it does

- Reacts to Claude Code and Codex events in real-time (thinking, working, permission requests, compaction, errors, completions)
- Analyzes prompt sentiment via Anthropic or OpenAI APIs to show emotions (happy, elated, sad, neutral, sob)
- Click to expand and see session time and usage quota
- Tracks daily cost and token usage over the last 30 days, per provider or combined
- Supports multiple concurrent sessions, each with its own mascot from the Claude or Codex sprite family
- Shows running subagents as mini mascots beside their parent, and lets you click into each one's activity
- Sound effects for events with support for importable custom sounds (optional, auto-muted when terminal is focused)
- Available in English, 日本語, 简体中文 / 繁體中文, 한국어, and Tiếng Việt (follows your system language)
- Auto-updates via Sparkle

## Requirements

- macOS 15.0+ (Sequoia)
- MacBook with notch
- [Claude Code](https://docs.anthropic.com/en/docs/claude-code) and/or [Codex](https://openai.com/codex/) installed

## Install

1. [Download the latest DMG][dmg] (all versions are on the [releases page](https://github.com/sk-ruban/notchi/releases))
2. Open the DMG and drag Notchi to Applications
3. Launch Notchi, it auto-installs Claude Code and Codex hooks on first launch (whichever are present)
4. If a macOS keychain popup appears asking for access (used for API usage stats), click **Always Allow** so it won't prompt again

   <img src="assets/keychain-popup.png" alt="Keychain access popup" width="450">

5. *(Optional)* Click the notch to expand → open Settings → paste your Anthropic or OpenAI API key. This enables sentiment analysis of your prompts so the mascot reacts emotionally

   <img src="assets/emotion-settings.png" alt="Emotion analysis settings" width="400">

6. Start using Claude Code or Codex and watch Notchi react
7. Track usage by clicking on the usage bar

   <img src="assets/usage-dashboard.png" alt="Usage dashboard with cost chart and quota bars" width="450">

### Finish Codex setup

If Codex shows **Needs Approval**, open **Settings → Agent Hooks → Codex**.

<img src="assets/codex-setup.png" alt="Codex hook approval setup in Notchi" width="400">

Click **Open in Terminal**, enter `/hooks`, and approve the three Notchi hooks. Then **start a new Codex chat and send a message**.

## How it works

```
Claude Code / Codex --> Hooks (shell scripts) --> Unix Socket --> Event Parser --> State Machine --> Animated Sprites
```

Notchi registers shell script hooks with Claude Code and Codex on launch. When either agent emits events (tool use, thinking, prompts, permission requests, compaction, session start/end), the hook script sends JSON payloads to a Unix socket. The app parses these events, runs them through a state machine that maps to sprite animations (idle, working, sleeping, compacting, waiting), and uses Anthropic or OpenAI to analyze user prompt sentiment for emotional reactions.

Each session gets its own sprite on the grass island, drawn from the Claude or Codex sprite family depending on which agent it came from. Clicking expands the notch panel to show a live activity feed, session info, and Claude/Codex usage stats. Subagents get a smaller sprite beside their parent and their own activity feed.

## Contributing

If you have any bugs, ideas, or would like to contribute through pull requests, please check out [Contributing to Notchi](CONTRIBUTING.md).

## Support

Notchi is free and open source. If it's useful to you, you can [sponsor development](https://github.com/sponsors/sk-ruban), which helps cover the Apple Developer account that keeps builds signed and notarized.

## Community Ports

- [notchi-for-windows](https://github.com/AptatoX/notchi-for-windows) by [@AptatoX](https://github.com/AptatoX), a community-made Windows port of Notchi
- [pixel-companion](https://github.com/Emi-Dz/pixel-companion) by [@Emi-Dz](https://github.com/Emi-Dz), a community-made Windows desktop companion inspired by Notchi

## Credits

- [Claude Island](https://github.com/farouqaldori/claude-island): design inspiration for the app
- [Readout](https://readout.org): design inspiration for [notchi.app](https://notchi.app)
- [Aseprite](https://www.aseprite.org/): sprite design

## License

GPL-3.0-only. See [LICENSE](LICENSE).

[dmg]: https://github.com/sk-ruban/notchi/releases/download/v1.3.2/Notchi-1.3.2.dmg
