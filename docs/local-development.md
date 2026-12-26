# Local development

How to build, run and check unfocused on your own Mac, and the macOS details that make it work. CI and releases are in [github-repo-settings.md](github-repo-settings.md) and [release-checklist.md](release-checklist.md).

## Toolchain

- Swift Package Manager only, no Xcode project ([ADR 0006](adr/0006-swiftpm-only-build.md)). Every command goes through the Makefile, the same targets CI runs.
- **Command Line Tools are enough** (`xcode-select --install`, Swift 6.2 or later). With only the Command Line Tools selected, the Makefile and `scripts/build-app.sh` pin the **macOS 26 SDK**: the macOS 27 SDK's SwiftUI macros (`@State`, `@Entry`) need compiler plugins that ship with full Xcode only.
  - With the 26 SDK overridden, SwiftPM no longer finds the Swift Testing macro plugin, so `make test` passes `-plugin-path` to it explicitly.
- **With full Xcode selected** (`sudo xcode-select -s /Applications/Xcode.app`), the pin doesn't apply and local builds use the macOS 27 SDK. The app still targets macOS 26. CI builds with Xcode 26, so APIs renamed in the 27 SDK are picked with `#if compiler(>=6.4)`. The 27 SDK also adds a SwiftUI `Anchor` type, so code in the app target spells ours as `UnfocusedCore.Anchor` where both are visible.
- Check what's selected with `xcode-select -p`.

## Commands

```bash
make setup   # once: use the repo's pre-commit hook (swift format lint)
make lint    # format check + build with warnings as errors + scripts/check-design.sh
make format  # fix formatting
make test    # Swift Testing suite
make app     # assemble build/Unfocused Dev.app
make run     # make app, then open it
```

`make app` builds the release configuration and wraps it into a bundle with `scripts/build-app.sh` (Info.plist, icon from `Branding/AppIcon.png`, signing).

`unfocused-mcp` (ADR 0007) lives inside the bundle at `Contents/MacOS/unfocused-mcp`: `build/Unfocused Dev.app/Contents/MacOS/unfocused-mcp` locally, `Unfocused.app/Contents/MacOS/unfocused-mcp` in a release. The cask links the release one onto `PATH`. It is signed before the bundle (inside out, hardened runtime, no entitlements), with the same certificate. `scripts/check-bundle.sh <app>` verifies both signatures and that the binary answers `initialize`; CI and the release workflow (dry run included) run it.

## Dev builds vs. releases

| | Local (`make app`) | Release (CI, `UNFOCUSED_VERSION` set) |
|---|---|---|
| Bundle | `build/Unfocused Dev.app` | `build/Unfocused.app` |
| Display name | "unfocused dev" | "unfocused" |
| Version | `0.0.0-dev` | CalVer |

- The different file name keeps them apart in **System Settings → Privacy & Security**, which lists apps by file name. The display name shows in notifications and Activity Monitor.
- **Both use the same bundle ID** (`com.stefanhoth.unfocused`) **and the same data**: the database in `~/Library/Application Support/unfocused/`, logs in `~/Library/Logs/unfocused/`. Testing a dev build changes your real Loops. Back up `unfocused.sqlite*` first if you're about to try something destructive.
- The app is a menu bar app (`LSUIElement`): no Dock icon. Run one copy at a time.

## Signing and permissions

macOS ties Accessibility and Automation permissions to the app's **code signature**, not its name. An ad-hoc signed build gets a new signature on every rebuild, so macOS treats each one as a new app: the switch in System Settings stays on but points at a build that no longer exists, and the "can't see window titles" note never goes away.

So dev builds are signed with the **same stable self-signed certificate as releases** ([ADR 0003](adr/0003-homebrew-cask-in-public-repo.md)):

- `build-app.sh` looks in `~/Library/Application Support/unfocused-dev/signing/` (override with `UNFOCUSED_SIGNING_DIR`) for `unfocused-signing.p12` and `p12-password.txt`. If both are there, it calls `scripts/sign-app.sh` and prints "Signed with the stable certificate". Otherwise it signs ad hoc, and permissions must be granted again after every rebuild.
- `sign-app.sh` imports the certificate into a throwaway keychain, adds it to the search list, signs by the certificate's SHA-1 hash (`codesign` doesn't find a name in a keychain it only just added), and restores your keychain search list on exit. The certificate **doesn't need to be trusted**, so no sudo. The designated requirement pins the certificate leaf, which is what lets macOS keep the grant.
- The same certificate is in the Actions secrets `SIGNING_CERT_P12_BASE64` and `SIGNING_CERT_PASSWORD`. **Keep it.** A new certificate makes every Mac forget the Accessibility grant once.
- On another Mac, copy the whole `signing/` folder (mode 700, files 600). Never commit it.

How the certificate was made, for the record (only if it's ever lost; this resets the grants):

```bash
# cert.cnf: CN = unfocused self-signed, O = Stefan Hoth,
# basicConstraints = critical,CA:false, keyUsage = critical,digitalSignature,
# extendedKeyUsage = critical,codeSigning
openssl req -x509 -newkey rsa:3072 -nodes -keyout key.pem -out cert.pem -days 7300 -config cert.cnf
openssl pkcs12 -export -inkey key.pem -in cert.pem -out unfocused-signing.p12 -passout "pass:$PW" -legacy
```

`-legacy` is needed because macOS's `security import` can't read OpenSSL 3's default PKCS#12 encryption.

Check a build's signature:

```bash
codesign -d -r- "build/Unfocused Dev.app"
```

It should show `certificate leaf = H"…"`, not `cdhash`, which means it was signed ad hoc.

### Granting Accessibility

- macOS only adds the app to the Accessibility list when it asks with the prompt option. The panel's "unfocused can't see window titles yet" note has **Open Settings**, which does that.
- After switching from ad-hoc to stable signing, or from `Unfocused.app` to `Unfocused Dev.app`, remove the stale entry with **−** and switch on the new one. After that, rebuilds keep the grant.
- The Automation prompts (Safari, Chrome, Mail, Finder) appear the first time unfocused reads from each app.

## Running and reviewing surfaces

`--show` opens one surface right after launch, for design review and screenshots:

```bash
open "build/Unfocused Dev.app" --args --show panel
```

| Value | Opens |
|---|---|
| `panel` | the panel |
| `left-off` | Where did you leave off? for the newest Open Loop (nothing is saved unless ↩ is pressed) |
| `tie-off` | the Tie-off (the finish screen when there are no Loose Ends) |
| `banner` | the Switch Focus banner for the newest Open Loop |
| `loops`, `people`, `recap`, `activity`, `settings` | the main window at that section |
| `focus-preview` | the Focus notice and menu bar title for a made-up Loop, without changing data |

- **`open` ignores `--args` when the app is already running**; it just brings it forward. Quit the running copy first:

  ```bash
  pkill -f "Unfocused Dev.app/Contents/MacOS/Unfocused"; sleep 1; open "build/Unfocused Dev.app" --args --show panel
  ```

- The panel hides as soon as another window becomes active, such as a terminal or this chat. ⌃Space brings it back.
- The menu bar item can be hidden under the camera notch on a full menu bar. ⌘-drag it further right.

### Screenshots without clicking

The app has no Dock icon and the panel hides when it loses focus, so tools that drive apps by name may not find the dev build. A window can still be captured by its ID:

```bash
cat > /tmp/wins.swift <<'EOF'
import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
for w in list where ((w[kCGWindowOwnerName as String] as? String) ?? "").lowercased().contains("unfocused") {
  print(w[kCGWindowNumber as String]!, w[kCGWindowLayer as String]!, w[kCGWindowBounds as String]!)
}
EOF
swift /tmp/wins.swift              # window ID, layer, bounds
screencapture -x -o -l <id> /tmp/unfocused.png
```

The owner name is the display name ("unfocused dev"), in lower case.

### Screenshots on made-up data

Screenshots for the site, docs or issues must not show your own Loops. `make demo` launches the dev build with its home folder in `build/demo-home`, filled by `scripts/demo-data.py` with made-up Loops, People and two weeks of Activity:

```bash
make demo SHOW=panel           # or left-off, banner, loops, recap, activity, people
make demo SHOW=panel FOCUSED=1 # with one Loop Focused (build/demo-home-focused)
```

- Each run resets the demo data, with dates relative to now. Your real database and settings in `~/Library` aren't touched (defaults such as the hotkey still come from your real preferences).
- Launching through `open` makes the app its own responsible process, so it keeps your Accessibility grant and the panel shows no "can't see window titles" note.
- The "where you are" chip shows the window that was in front when the panel opened. Put a neutral window there first, for example a local page in a browser.
- While it runs, the demo copy records Activity like any other, so the Activity view also shows what you had in front.
- Panel windows include a transparent margin with the glow. To crop it: `cwebp -crop 76 74 1752 874` on a 1904×1024 capture.

## Logs and diagnostics

- App log: `~/Library/Logs/unfocused/unfocused.log` (rotating). Unified log: subsystem `com.stefanhoth.unfocused`:

  ```bash
  log show --last 30m --predicate 'subsystem == "com.stefanhoth.unfocused"' --style compact
  ```

- After each showing, the panel logs `Panel text field has the cursor: true/false`. Use it to check the cursor without typing (DESIGN.md checklist).
- If the app hangs, sample the main thread:

  ```bash
  sample "$(pgrep -f 'Unfocused Dev.app/Contents/MacOS/Unfocused')" 3 -file /tmp/unfocused-sample.txt
  ```

  This is how the Automation-permission hang was found: a system call made on the main thread on every Activity sample.
- **Settings → Troubleshooting → Export diagnostics** collects logs and the app version, with no Loops, People or Activity.

## Git

- Commits are signed through the 1Password SSH agent. If 1Password is locked, `git commit` fails; unlock it rather than turning signing off.
- Dependent PRs go through `gh stack`, not by setting `--base` and rebasing by hand.

## unfocused-mcp

`swift run unfocused-mcp` speaks MCP over stdio (one JSON-RPC message per line; ADR 0007). Try it with `printf '{"jsonrpc":"2.0","id":1,"method":"tools/list"}\n' | swift run -q unfocused-mcp`. It opens `~/Library/Application Support/unfocused/unfocused.sqlite` read-only for the read tools, writes protocol messages to stdout only, and logs to `~/Library/Logs/unfocused/unfocused-mcp.log` and stderr. To add a tool, create `Sources/UnfocusedMCP/Tools/<Name>Tool.swift` (an `MCPTool`) and add it to `ToolRegistry.all`. A tool that changes something conforms to `MCPWriteTool` instead (ADR 0008).

### Running it against your builds

- **Which binary:** the dev bundle's `build/Unfocused Dev.app/Contents/MacOS/unfocused-mcp` (after `make app`) is what your changes produced; `swift run unfocused-mcp` builds a debug one. The cask's `PATH` link points at the installed release. Check with `which unfocused-mcp`.
- **Shared database:** dev builds and releases use the same file, so `unfocused-mcp` reads whatever the app last wrote. It never creates or migrates it. A fresh `HOME` (`HOME=$(mktemp -d) unfocused-mcp`) answers "Open unfocused once", which is the quick way to see the never-opened error.
- **Superseded by a dev build:** if a dev build has added migrations, the installed (older) `unfocused-mcp` refuses with "The data was written by a newer unfocused. Update unfocused." Run the dev binary instead, or upgrade the release. The reverse ("open unfocused once to update") appears when the binary is newer than what the app has migrated: open the app once.
- **Switches:** calls are refused until **Settings → Agent access** is on (Activity tools need the second switch too). The binary cannot change them, so flip them in the dev build's Settings. `capture_loop` and `add_anchor` are only listed while **Agent can Capture Loops** is on as well.
- **Testing with an inspector:** `npx @modelcontextprotocol/inspector "build/Unfocused Dev.app/Contents/MacOS/unfocused-mcp"` lists the tools and lets you call them. Or add it to Claude Code with `claude mcp add unfocused-dev -- "$PWD/build/Unfocused Dev.app/Contents/MacOS/unfocused-mcp"`.
- **Logs:** `tail -f ~/Library/Logs/unfocused/unfocused-mcp.log` shows each call (time, the Agent's name, the tool, answered or refused; never Loop titles or arguments). stderr carries the same lines, which most Agents show in their MCP log. stdout is protocol only, so never print to it.

### Writing from two processes

The app and `unfocused-mcp` write to the same database (ADR 0008).

- **Write open:** each `capture_loop` or `add_anchor` opens its own connection with `UnfocusedDatabase.openForAgentWriting(at:)` and closes it again. It never creates or migrates the file, and checks the schema inside the write transaction, so a dev build that migrates the shared database also stops an installed binary that is already running.
- **Waiting:** both sides wait up to 5 s for each other's write, and GRDB starts write transactions as `IMMEDIATE`. To see it, hold a lock with `sqlite3 ~/Library/Application\ Support/unfocused/unfocused.sqlite` and `BEGIN IMMEDIATE;`, then let an Agent Capture.
- **Change notification:** after each write the binary posts the Darwin notification `com.stefanhoth.unfocused.changed` (`ChangeSignal` in `Sources/UnfocusedChangeSignal`), and the app refreshes. Watch it with `notifyutil -w com.stefanhoth.unfocused.changed`; `notifyutil -p com.stefanhoth.unfocused.changed` makes a running app refresh.
