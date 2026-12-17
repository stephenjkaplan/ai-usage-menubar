# Usage Bar

A small macOS menu bar app that shows your AI usage at a glance. Each service is its own menu bar item; left-click for details.

- **Claude** (subscription): plan limits as bars — current 5-hour session and weekly. Choose what the menu bar shows (session bar, weekly bar, both, or percentages).
- **OpenAI API** (pay-as-you-go): spend today / last 7 days / this month, optionally filtered to one project. Choose which horizon the menu bar shows.

**Today:** Claude = subscription usage, OpenAI = API usage. See [docs/PROVIDERS.md](docs/PROVIDERS.md) for what each provider can and can't report.

Unofficial, not affiliated with Anthropic or OpenAI. Native Swift, no dependencies.

## Build and run

Requires macOS and the Xcode command line tools.

```sh
./build.sh
open UsageBar.app
```

`build.sh` compiles against a specific SDK path (`MacOSX15.5.sdk`). If your SDKs differ, edit the `-sdk` flag, or remove it if your toolchain and SDK already match.

## Claude setup

The app reads data that Claude Code already receives about your plan limits. No tokens, no network calls.

1. Requires [`jq`](https://jqlang.github.io/jq/) (`brew install jq`) and a Claude Pro/Max/Ultra plan.
2. Make the script executable if needed (`chmod +x claude-statusline.sh`) and add it to `~/.claude/settings.json` using its **absolute path**:

   ```json
   {
     "statusLine": {
       "type": "command",
       "command": "/absolute/path/to/ai-usage-menubar/claude-statusline.sh"
     }
   }
   ```

3. Start a new Claude Code session and send a message. The script saves your limits to `~/.cache/usagebar/claude.json`, and the app picks them up.

Notes:
- Numbers update **only while Claude Code is running**; the dropdown shows when they were last updated. Usage from claude.ai or Claude Desktop appears the next time Claude Code runs.
- Claude Code only sends the 5-hour and weekly windows. Per-model limits are not available this way.
- The script replaces any existing `statusLine` command. If you already have one, call it from inside `claude-statusline.sh`.
- Windows depend on your plan; the app draws whichever ones are present.

## OpenAI setup

Cost data requires an **Admin key** (`sk-admin-…`), created by an organization Owner at platform.openai.com → Settings → Admin keys. The app asks for it on first launch (menu → *Set Admin Key…*) and stores it in your macOS Keychain. It is only sent to `api.openai.com`, and the app only makes read requests (`/v1/organization/costs` and `/v1/organization/projects`).

Use *Set Project Filter…* to count only projects whose name contains some text; leave it empty for the whole organization. Days are UTC, and OpenAI's cost data can lag by a while.

## Adding another service

Each service is a module in `Sources/` that owns one menu bar item and exposes `start()`. See `ClaudeModule.swift`, then start yours in `main.swift`. Shared helpers (Keychain, menu items, bar drawing) are in `Shared.swift`.

## License

Public domain ([Unlicense](LICENSE)).
