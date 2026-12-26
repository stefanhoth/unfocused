# unfocused

A local-only macOS menu bar app that keeps track of the work you've already started across all your apps (Slack threads, emails, docs, pages, tasks) and helps you finish it instead of starting yet another thing.

No server, no account. Your data, logs and on-device AI stay on your Mac.

Website: <https://unfocused.stefanhoth.com>

> Status: early development. See the [v1 spec](https://github.com/stefanhoth/unfocused/issues/1).

## Install

```bash
brew tap stefanhoth/unfocused https://github.com/stefanhoth/unfocused
brew install --cask stefanhoth/unfocused/unfocused
```

Update with `brew upgrade --cask unfocused`. Builds aren't notarized yet (ADR 0003): on first launch after installing or updating, approve unfocused in **System Settings → Privacy & Security → Open Anyway**.

## Agent access

An **Agent** (Claude, ChatGPT, a local model: an app you chose, usually driven by an AI model) can read your Loops through `unfocused-mcp`, a small program that ships inside the app and speaks the Model Context Protocol over stdio. It only reads, unless you also let it Capture Loops for you ([below](#let-an-agent-capture-loops)). It needs no macOS permission.

1. Install unfocused and open it once, so it has data.
2. In **Settings → Agent access**, turn on **Let Agents read my Loops**. Nothing is shared until you do. **Let Agents read my Activity** is a second switch, also off by default, because window titles, pages and conversations reveal far more than Loops. Turning a switch off applies on the next request, even to an Agent that is already connected.
3. Add it to your Agent. For Claude Code:

   ```bash
   claude mcp add unfocused -- unfocused-mcp
   ```

   For other apps that support MCP servers, use `unfocused-mcp` as the command, with no arguments. In the JSON form most of them use:

   ```json
   {
     "mcpServers": {
       "unfocused": { "command": "unfocused-mcp" }
     }
   }
   ```

   If the app can't find it, use the full path `/Applications/Unfocused.app/Contents/MacOS/unfocused-mcp` (or wherever Homebrew put the app) as the command.

**Where answers go.** What an Agent asks for is sent to the app that calls unfocused. With a remote model, that app passes it on to the provider's servers. With a local model, it stays on your Mac. unfocused itself sends nothing anywhere. The switch is your consent, not a lock: any program running as you can read unfocused's data file directly. Loop and Anchor titles reach the model as they are, so a crafted page title could try to steer the Agent.

**Tools.** With Loops allowed: `focused_loop`, `list_loops`, `search_open_loops`, `get_loop`, `loose_ends`, `loops_involving`. With Activity allowed as well: `activity`, `unfocused_time`, `time_spent`, `work_log`, `recap`. While a switch is off the tools are still listed, but calls answer with how to turn it on. Settings shows when access was last used and by which Agent.

**If an Agent gets an error instead of data:**

- *"There is no unfocused data yet. Open unfocused once."* unfocused was never started on this Mac. Open it, then try again.
- *"unfocused has not finished updating its data. Open unfocused once to update."* A new version hasn't migrated your data yet. Open the app.
- *"The data was written by a newer unfocused. Update unfocused."* A newer build (for example a dev build) changed the data. Run `brew upgrade --cask unfocused`.

### Let an Agent Capture Loops

If you plan your day somewhere else, for example in an Obsidian daily note with Claude, the Agent can put your priorities into unfocused as Loops, with Anchors back to where the work lives.

Turn on **Agent can Capture Loops** in **Settings → Agent access**. It's off by default and only works while **Let Agents read my Loops** is on. It adds two tools, listed only while the switch is on (an Agent that is already connected may need to reconnect to see them):

- `capture_loop` Captures a Loop with a title, Anchors and People.
- `add_anchor` adds an Anchor to an Open Loop. That isn't Engagement: a Loop you don't work on still becomes a Loose End.

An Agent can't Close, let go, Reopen, Focus, rename or delete. You do that in the app.

A sample instruction for your Agent:

> Every morning, ask me for my three priorities. For each one, look for an Open Loop with `search_open_loops`. If there is none, Capture it with `capture_loop`, with links to today's note and to the page or conversation where the work lives. If unfocused answers that a Loop already has one of these Anchors, ask me which one I mean before you do anything else.

- **Shared Anchors are your decision.** When a Loop, in any state, already has one of the exact Anchors, nothing is Captured and the Agent gets those Loops back to ask you. You pick one, and the Agent adds what's missing (Reopen it yourself first if it's Closed or Let go), or you confirm that it's new work. A Loop with no Anchor, or only a Coarse Anchor, can't be recognized: Capturing it twice makes two Loops.
- **Links.** Web pages and `obsidian://`, `slack://`, `notion://`, `todoist://` and `message://` links that open something. Everything else is refused, such as `file:`, `javascript:` or `obsidian://new`. Every Anchor shows the website or app it opens.
- **You see what an Agent did.** Its Loops say "via Claude", and a Loop's history in the main window names who made each change.
- **Undo.** Select one of the Loops in the main window and click **Let go of 3 Loops via Claude**: it lets go of every Open Loop from the same session of that Agent. ⌘Z brings them back.
- **Capture limit.** Agents can Capture 20 Loops an hour together, so a crafted page can't flood your panel. **Reset** in Settings makes room at once.

The decisions behind it: [ADR 0007](docs/adr/0007-agent-access-via-mcp.md) (reading) and [ADR 0008](docs/adr/0008-agents-capture-loops.md) (Capturing).

## Requirements

- macOS 26 or later
- To build: the Xcode Command Line Tools (`xcode-select --install`) with Swift 6.2 or later. Full Xcode is optional.

## Develop

```bash
make setup   # install the pre-commit hook
make test    # run the tests
make lint    # format check + build with warnings as errors
make format  # fix formatting
make run     # build build/Unfocused Dev.app and launch it
```

The app stores its database in `~/Library/Application Support/unfocused/` and logs in `~/Library/Logs/unfocused/`. Dev builds share both with releases. Signing, permissions, review flags and debugging: [docs/local-development.md](docs/local-development.md).

## Project docs

- [GLOSSARY.md](GLOSSARY.md): the domain language (Loop, Focus, Anchor, Loose End, Tie-off, …)
- [docs/adr/](docs/adr/): architecture decisions
- [docs/DECISIONS.md](docs/DECISIONS.md): smaller decisions
- [docs/release-checklist.md](docs/release-checklist.md): the manual checks before and after a release
- [docs/local-development.md](docs/local-development.md): building and running locally
- [docs/github-repo-settings.md](docs/github-repo-settings.md): one-time repo setup
- [site/README.md](site/README.md): the landing page
