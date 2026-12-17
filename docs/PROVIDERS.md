# What each provider can report

Every provider has two kinds of usage, and they're tracked in different places:

- **Subscription**: a consumer plan (Claude Pro/Max/Ultra, ChatGPT Plus/Pro) with usage *limits* (percent used, resets at).
- **API**: pay-as-you-go billing for developers, measured in *dollars/tokens spent*.

## At a glance

| Provider | Subscription usage | API usage |
|---|---|---|
| **Claude (Anthropic)** | ✅ **Supported** (5-hour + weekly limits) | ➖ Possible, not implemented |
| **OpenAI** | ❌ No known way to read it | ✅ **Supported** (spend by project) |

So today: **Claude = subscription only, OpenAI = API only.**

## Claude

### Subscription — supported
- **Source:** Claude Code's documented status line feature. For Pro/Max/Ultra plans, Claude Code passes `rate_limits` to the `statusLine` command; `claude-statusline.sh` saves it to `~/.cache/usagebar/claude.json`, and the app reads that file.
- **Available:** `five_hour` and `seven_day` windows (`used_percentage` 0–100, `resets_at`). Windows depend on plan and can be absent (e.g. no 5-hour window on some plans). `spend_limit` is only sent behind a Claude apps gateway; the app will draw it if present.
- **Needs:** Claude Code, `jq`, no tokens or network calls.
- **Limits:**
  - Updates **only while Claude Code is running** (and after its first response in a session). Use of claude.ai or Claude Desktop appears the next time Claude Code runs.
  - **No per-model limits** (e.g. Opus/Sonnet/Fable) — Claude Code doesn't send them. Those numbers are visible at claude.ai/settings/usage.
- **Not used:** an undocumented endpoint (`/api/oauth/usage`) reportedly returns more, but it needs the OAuth token from Claude Code's Keychain login, which expires within hours. Tokens from `claude setup-token` reportedly lack the required scope. This project deliberately avoids it.

### API — not implemented
- Anthropic has an **Admin API** with a cost report (`GET /v1/organizations/cost_report`; newer: `/v1/organizations/analytics/cost_report`) and usage reports.
- **Needs:** an Admin API key (`sk-ant-admin…`) from an organization admin in the Anthropic Console, sent as `x-api-key`. Docs: [Usage and Cost API](https://platform.claude.com/docs/en/manage-claude/usage-cost-api).
- It would fit the same shape as the OpenAI module. Note: docs mix API version headers, and Priority Tier costs aren't included, so check the current reference before building.

## OpenAI

### API — supported
- **Source:** the Costs API (`GET /v1/organization/costs`, daily buckets grouped by project) plus `GET /v1/organization/projects` for project names. Read-only.
- **Needs:** an **Admin key** (`sk-admin-…`), created by an organization Owner at platform.openai.com → Settings → Admin keys. Stored in your macOS Keychain.
- **Shows:** spend today / last 7 days / this month, per-project breakdown, optional project-name filter.
- **Limits:** days are UTC; cost data lags (minutes to hours); amounts are rounded to cents in the UI.
- **Not used:** the separate token-count Usage API (requests/tokens per model). Could be added as extra detail.

### Subscription (ChatGPT Plus/Pro) — not available
- We found no official API or documented data source for ChatGPT plan usage or limits, so there's nothing to build on. Scraping the web app's private endpoints would be unofficial and fragile, so it's not attempted here.

## Adding a provider

Write a module in `Sources/` (see `ClaudeModule.swift` / `OpenAIModule.swift`), then add it to this table with: what source it uses, what credentials it needs, and what it can't show.
