# Agents Panel

A macOS menu bar app that tracks usage across your AI coding agents — Claude Code, Codex, a self-hosted LiteLLM proxy, and Fireworks — in one place.

Inspired by [Omarchy](https://omarchy.org)'s agents panel (a Hyprland/Linux desktop by Basecamp's DHH), which puts a usage-tracking widget for AI coding agents directly in the top bar. This project is an independent macOS take on that idea — not affiliated with or endorsed by Omarchy/Basecamp.

![Screenshot](docs/screenshot.png)

## Features

- **Claude Code**: 5-hour session % and weekly % (from Anthropic's own usage endpoint, the same data `claude`'s `/usage` command shows), plus local token usage by day and by model. Detected automatically from `~/.claude` — no setup needed.
- **Codex**: local token usage by day and by model, parsed from `~/.codex/sessions`. Detected automatically — no setup needed.
- **LiteLLM**: budget % and per-day/per-model token + spend breakdown from a self-hosted LiteLLM proxy, using a virtual key.
- **Fireworks**: per-day/per-model token usage from Fireworks' billing API (best-effort — see Caveats).
- Only the agents you actually use show up: each is independent, and none is assumed to be installed.
- Chip switcher between agents once more than one is configured.
- Menu bar only (no Dock icon).

## Building

Requires Swift 6 toolchain (Xcode Command Line Tools or Xcode).

```sh
swift build            # debug binary at .build/debug/AgentsPanel
swift run               # build and run directly
```

To use "Launch at Login," it needs to run as a real `.app` bundle from a stable path:

```sh
./scripts/build-app.sh          # produces AgentsPanel.app
mv AgentsPanel.app /Applications/
open /Applications/AgentsPanel.app
```

## Configuration

Click the menu bar icon, then the gear icon, to open Settings:

- **LiteLLM**: proxy base URL + virtual key.
- **Fireworks**: account ID + API key.
- **Launch at Login**: only works from the packaged `/Applications` build (see above).

## Testing without live accounts

Run with `AGENTS_PANEL_MOCK=1` to populate all four agents with fake data, useful for UI work without hitting any real API:

```sh
AGENTS_PANEL_MOCK=1 .build/debug/AgentsPanel
```

## Caveats

- Claude Code's usage endpoint (`/api/oauth/usage`) is undocumented — it's the same one Claude Code's own CLI uses internally, but Anthropic could change it without notice.
- Codex's session log format is explicitly called "experimental and evolving" by the community tooling that inspired this parser; it may need updates as the format changes.
- Fireworks' billing API response shape isn't fully documented publicly, so that integration is best-effort. It has no known balance/credit endpoint, so only token usage is shown, not remaining balance.

## License

MIT — see [LICENSE](LICENSE).
