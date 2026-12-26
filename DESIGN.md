# Design

How unfocused looks, reads and behaves. Every screen and every UI change follows this file. The flows below define what goes where; the visual language and words serve them.

- Domain words come from [GLOSSARY.md](GLOSSARY.md). Smaller calls are logged in [docs/DECISIONS.md](docs/DECISIONS.md).
- Change this file in the same PR as a UI change that departs from it, or the change doesn't land.
- Shared values live in `Sources/Unfocused/Style.swift`; use them instead of literals.

## Principles

1. **Finish before you start.** Ending a Loop is always closer at hand than starting one. Capturing a new Loop takes ⌘↩, never plain ↩: the extra key is deliberate friction. While Focused, Close Loop is the first action shown.
2. **The Focused Loop comes first.** When a Loop is Focused, the panel is about that Loop. Switching to another one is a deliberate step (↓ or typing), never the first thing offered.
3. **Calm, never judgmental.** Unfocused time is reported, not scolded. Let go is a legitimate outcome, not a failure. Normal actions never look like errors: no red for anything the user meant to do.
4. **Keyboard-first, keys visible, mouse welcome.** Every action has one key, shown as a keycap where the action applies. One action has one name and one key everywhere. Everything the keys do can also be done with the mouse: a keycap hint for an action is itself a button.
5. **Every action answers.** The user sees what happened (a confirmation, a notice, an animation), and anything that ends a Loop can be undone right there.
6. **Never lose the user's place.** Text fields have the cursor when they appear. Where I left off is asked before anything else can take the screen away.
7. **Say what it means.** UI words are the glossary's words. Where a term is abstract (Owed, Waiting), the label says it in plain language and the glossary term sits in the tooltip.

## Surfaces

| Surface | Purpose | Material |
|---|---|---|
| **Panel** (⌃Space by default) | Capture, Focus, switch, get back into a Loop, leave a Loop | Liquid Glass, floating |
| **Focus notice** | Confirms a Focus change for ~2 s | Glass, bottom center above the Dock |
| **Switch Focus banner** | "Looks like you're on …" after a dwell in another Loop's Anchor | Glass, top right |
| **Tie-off** | Walk the Loose Ends one at a time | Glass, floating |
| **Main window** | Sidebar: **Work** (Loops, People), **Look back** (Recap, Activity), **App** (Settings). ⌘, opens it at Settings | Solid |
| **Edit Loop** (⌘E) | Title, Where I left off, People, Anchors in one place | Solid |
| **Menu bar item** | Open-loop glyph; with a dot and the title (up to 18 characters) while Focused | Template image |

Glass is for floating chrome only. Anything with a lot of text to read (windows, forms) stays solid.

## Flows

### Open the panel, unfocused

- **Top to bottom:** search field (cursor in it), a chip for where you are (app icon and title), then Next up and the other Loops (a list/detail split once one is selected), then the key hints.
- **Nothing is selected** when the panel opens. ↓ selects the first Loop; typing selects the best match. With nothing selected, ↩ does nothing.
- **Next up:** with nothing typed, a card for the oldest Loose End sits on top: "Next up", how long it's been untouched (or who to follow up with), the title, Where I left off (two lines) and a **Focus** button. Below it, the other Loops as a plain list across the full width, as many as fit. Without a Loose End there is no card, only the list.
  - The card is a suggestion, not a selection. ↓ or a click selects it: it gets a stronger fill and edge, the button shows ↩, and the Loop's other actions appear beside it as keycaps. The button works with a click either way. Focus has no single-letter key, because the field has the cursor.
  - Selecting any other Loop, or typing, brings in the list/detail split; the Next up Loop is then the first row.
  - There is no card while a Loop is Focused: finishing that one comes first.
- **Where you are:** when a window is titled like its app, the chip shows only the app ("Claude", not "Claude: Claude").
- **Rows:** aging mark (every row keeps its slot, so titles line up; an empty ring means not aging), title, Loose End or follow-up line, how long ago it was last worked on ("now", "5m", "3h", "2d", "3w"), and a **You're here** badge when the window in front is one of the Loop's Anchors (not a Coarse Anchor, ADR 0009).
- **Detail of the selected Loop** (what you need to get back in): title, "Last worked on …", Where I left off as readable text in its own box, Loose End line, "Last seen in …", the Loop's actions as keycaps, People, Anchors with app icons.
- **Footer:** only panel-wide keys. ↑↓ Choose, ⌘↩ Capture new, ⌥↩ Add here (when a window is in front and a Loop is selected), @ Person, esc Hide.
- **With the mouse:** a click on a row selects it, a double-click Focuses it. Clicking a keycap hint does what its key does. The cursor stays in the field.

### Capture

- Type, then ⌘↩. With no match, an outlined row reads 'Capture "…"' with ⌘↩ on the right and a plus in the logo gradient; clicking the row captures too.
- Related Loops ("Add to an existing Loop instead?") appear under the field. ⌘1–⌘3, or a click on one, adds the current window and the mentioned People to that Loop instead.
- Several Loose Ends add one quiet line: "N Loose Ends are older than this idea." Capture is never blocked.
- `@Name` adds a Person; suggestions can be clicked. ⇥ or a click on the chip switches who's waiting. A click on the "where you are" chip fills in its title, like ⇥.

### Focus a Loop, or switch

- ↩ on a row Focuses it.
- Switching from another Loop asks **Where did you leave off?** first, in a freshly shown panel, and opens the new Loop's Anchors only after the answer (↩) or skip (esc). Otherwise those apps would take the screen away before the question is answered.
- The Focus notice fades in at the bottom: "Focused · <Loop>", plus Where I left off when there is one.

### While Focused

- **The panel is about the Focused Loop and nothing else:**
  - "Focused · for 12m", with the mark and "Focused" in the logo gradient;
  - ⌘U Unfocus at the right of that line, since it changes your state, not the Loop;
  - the title large, then Where I left off;
  - **⌘C Close Loop** as the one prominent button, with ⌘O Open Anchors beside it when there are Anchors.
- No "Last worked on", "Last seen", People, Anchor list or "where you are" chip here. ⌘E Edit has People and Anchors.
- **It never scrolls inside itself.** A note too long for the space is cut off with "…"; its tooltip and Edit show all of it.
- **Footer:** the search as quiet, footer-sized text on the left ("Type to switch or capture…"), then ⌘K All actions and esc Hide. The search has the cursor, so typing starts it at once, without ↓. It stays quiet so that Close Loop is the inviting action and switching isn't.
- **⌘K All actions** opens a short list above the footer: Close Loop, Open Anchors, Add as Anchor (when the window in front isn't one of the Loop's Anchors yet), Edit, Unfocus, Switch, Capture new, each with its key. Those keys work without opening the list. In the list, ↑↓ and ↩ or a click pick one; esc, ⌘K or a click beside it closes it, and typing goes on to the search.
- ⌥↩ adds the window in front to the Focused Loop as an Anchor; it stays Focused and the panel confirms "Added … to …".
- ⌘↩ with an empty field doesn't capture the window in front here: that would start a new Loop and switch Focus, one key away from ⌥↩. The panel says to type a title first.
- Typing or ↓ animates into the list: the Focused Loop collapses into a slim strip on top (logo-gradient tint), and the search moves up. ↑ past the first row, or a click on the strip, goes back.
- **Let go is not offered here.** Letting go of what you chose to Focus on takes Unfocus first.

### Leave a Loop: Where did you leave off?

- **Largest first:** "Leaving", then the Loop's title large.
- With a last note, it shows in its own box at reading size, followed by "Anything new?" and a field that says "Type a new note, or ↩ to keep the last one". The hint reads **↩ Keep** until you type, then **↩ Save**.
- esc skips. Close Loop and Let go never ask; a finished or let-go Loop needs no note.

### Close Loop and Let go

- **Close Loop (⌘C)** means the Loop is finished: you closed the loop. **Let go (⌘L)** means you consciously decided not to finish it. Both are endings and both are fine.
- The row animates out and a confirmation slides in above the key hints for 4 s, with **⌘Z Undo** (reopens the Loop):
  - **Close Loop:** "✓ Closed …" in the logo gradient, with a soft sound.
  - **Let go:** "Let go of …", neutral and silent.
- From the Focused view, the panel stays open, shows the confirmation and returns to the list.
- With nothing selected, ⌘L says "Select a Loop first: ↓" instead of doing nothing. ⌘C copies text as usual.

### Edit a Loop (⌘E)

- One solid window for the title, Where I left off, People and Anchors. Changes save as you go; esc or Done closes it.
- **People:** add by name, with suggestions from the People list; the direction in plain words ("They're waiting on me" / "I'm waiting on them"); Remove as a text button.
- **Anchors:** rename (only the shown title changes, not the spot it opens or matches), Open, Remove. Text buttons, never icon-only controls for actions.

### People

- The People section explains itself in one line, and each person's open Loops are grouped into **They're waiting on you** and **You're waiting on them**, plus Closed or let go.
- Chips read "Ada · waiting on me" / "Ada · I'm waiting".

### Interruptions and Welcome back

- Sleep ends Focus; idle (30 min by default) or a screen lock pauses it.
- On return: **Welcome back**, with ↩ Continue, ⌘C Close Loop, ⌘L Let go, ⌘U Unfocus, esc Ask me later.

### Switch Focus banner

- After 3 minutes without a break in another Open Loop's Anchor (not a Coarse Anchor, ADR 0009): "Looks like you're on <Loop>", with Switch Focus (prominent) and Not now. It never takes the keyboard. Not now silences it until the Focus changes.

### Tie-off

- One Loose End at a time, shown with the same summary as the panel's detail.
- Single keys, as keycaps on the buttons: F Focus (or Follow up with …), C Close Loop, L Let go, O Open Anchors, N Not now, esc Stop. ⌘Z takes back the last step and reopens a Loop that was Closed or let go.
- Focus here doesn't open the Loop's Anchors (those apps would take the keyboard from the Tie-off); O does.
- The end gets a bounce in the logo gradient, a sound, and a **Finish** button.

### Main window: Loops, People, Recap, Activity, Settings

- **Loops:** the detail is the same summary as the panel's (title and status, Where I left off, last seen, People, Anchors), with its actions as buttons (Focus, Close Loop, Let go, Edit…), then time worked on and history. Editing happens in Edit Loop, not inline. Close Loop and Let go confirm with Undo, as in the panel.
- **People:** a filter field and a one-line explanation above the list. Each name shows how many open Loops involve them. Deleting a person asks first, since it can't be undone.
- **Activity:** one day at a time with previous/next and Today. Figures (recorded, toward Loops, Unfocused time), a timeline, then entries grouped by hour, merged, with the app icon, the Loop chip and a short duration.
- **Recap:** day or week; Focus periods in the timeline use the logo gradient, Unfocused time is gray.
- **Settings:** a section like the others, not a window of its own, so everything the app keeps is one click away from it. ⌘, (from the menu or while the app is active) opens the main window there. Agent access is one of its groups (below).

### What an Agent did

An Agent the user allowed can Capture Loops and add Anchors (ADR 0008). The user can always tell which ones, and undo them. An Agent's change never looks like a warning: it's secondary text, no color, no icon.

- **"via Claude"** (the Agent's name as it announced itself) marks a Loop an Agent Captured: as a caption under the title in the panel's list and on its Next up card, the Loops list, and the Loop's summary. The user's own Loops carry no mark. The minimal Focused view doesn't show it.
- **Anchor added:** when an Agent added an Anchor to a Loop, the summary says "Claude added an Anchor 2 hours ago" under the status, for the latest one.
- **History** (main window): every entry says what happened, and "by Claude" for an Agent. As soon as a Loop's history has an Agent in it, the user's entries say "by you"; otherwise they carry no name.
- **Every Anchor shows where it leads:** the website or app after its title, in secondary text, in the summary and in Edit Loop. It comes from the link itself, never from the title, so a misleading title can't hide it.
- **Let go of a batch** (main window, under the Loop's actions): "Let go of 3 Loops via Claude" lets go of every Open Loop that Agent Captured in the same session. The count in the button is the confirmation up front; there is no dialog, because the bar afterwards ("Let go of 3 Loops via Claude", neutral and silent, 4 s) has ⌘Z Undo, which Reopens exactly those. Loops already Closed or let go stay as they are, and a Focused one is unfocused, as with Let go. It only shows while the batch has another Open Loop; for a single one, Let go is enough. It has no key.
- **The checklist below, run against this section:** (1) belongs to the Loop summary and the main window's Loops, keeps their order; (2) the batch button is a click, Tab and Space, ⌘Z undoes it; (3) nothing here starts a Loop, and the Focused view stays as it is; (4) "via", Let go, Anchor, Agent, no _Avoid_ terms; (5) confirmation with Undo; (6) no text field; (7) system text styles, no accent; (8) one more caption in a row, list widths unchanged; (9) to be compared side by side with the Recap on a Mac; (10) text only, so VoiceOver reads it, no motion of its own; (11) this file updated.

### Settings: Agent access

An Agent (an app the user chose, usually driven by an AI model) can read Loops, and separately Activity, and Capture Loops, through `unfocused-mcp`. Nothing is shared or changed until the user allows it here. Spec: #97 and #109, ADR 0007 and ADR 0008.

- **Place:** a titled group in Settings, below the existing groups, solid like the rest of the window. It is the only group that is about sharing, so it stays together and nothing else is mixed into it. No new sidebar entry and no extra window.
- **Top to bottom:**
  1. Title "Agent access" with a one-line explanation: "Let an app you chose read your Loops, for example Claude or a local model. It can only read, unless you also let it Capture."
  2. Switch **Loops**: "Let Agents read my Loops". Off by default.
  3. Switch **Activity**: "Let Agents read my Activity". Off by default. Caption under it: "Window titles, pages and conversations you were in, and your time."
  4. Switch **Capture**: "Agent can Capture Loops". Off by default. Caption under it: "Adds Loops and Anchors when you ask it to. It can't Close, let go, Reopen, Focus, rename or delete."
  5. While Capture is on: "3 of 20 Loops Captured by Agents in the last hour" with a **Reset** button (disabled at 0). A safety brake, not a setting to tune: no way to raise it here and no detail per Agent. Reset answers by setting the count to 0.
  6. Where the data goes (below).
  7. Setup command with a copy button (below).
  8. The "Last used by … at …" line (below).
- **Switches:** native switches with a text label to the left. The state is always the word as well as the control position ("On" / "Off" next to it), so meaning never depends on the control alone. Turning one on or off applies on the next call, even to an Agent that is already connected, and the caption says so: "Takes effect on the next request."
- **Activity depends on Loops.** While Agent access for Loops is off, the Activity switch is disabled and stays off, with the reason in its caption: "Turn on Loops first. Activity is shared in addition to Loops." Turning Loops off does not clear the user's Activity choice; the Activity switch shows disabled and Off until Loops is on again, then returns to what the user chose. (The tools check both switches on every call.) **Capture depends on Loops** in the same way, with the caption "Turn on Loops first. Capturing comes in addition to Loops."
- **Where answers go** (always visible, not a tooltip). A small semibold heading, then four rows, each a secondary SF Symbol and a callout line that wraps (never truncates). Plain and calm, it doesn't warn:
  - "To the app that calls unfocused."
  - "With a remote model, that app passes them on to the provider's servers."
  - "With a local model, they stay on this Mac."
  - "unfocused itself sends nothing anywhere."
- **Honest note** (secondary text under it): "These switches are your consent, not a lock. Any program running as you can open unfocused's data file directly. The switches make sure unfocused itself only shares and changes what you agreed to."
- **Setup command:** a monospaced, selectable line `claude mcp add unfocused -- unfocused-mcp` in a quiet rounded box (radius 10, `Style.rowBackground`), with a **Copy** button on the right (label "Copy", keycap-style button, no key because it is a Settings control). A click answers in place: the label changes to "Copied" for 2 s (and is announced to VoiceOver), then returns to "Copy". Below it, one secondary line: "Other apps: use `unfocused-mcp` as the command. It needs no macOS permission." The command is shown even while the switches are off, since the tools answer with how to turn access on.
- **Last used line:** "Last used by Claude at 14:32" for the most recent call (Agent name as it announced itself, time through `Style.relative` or a short time for today, English). Secondary text, below the setup command. A call that was refused because access was off still counts, with the suffix "(refused: access was off)", so the user notices use they didn't expect.
- **Empty state:** "Not used yet." No Agent name, no time. It is also what shows when the log can't be read.
- **Words:** "Agent" in all UI text, never "client", "bot", "assistant" or "integration". "MCP" appears only inside the command, since that is the tool's name. The log holds no Loop titles or Activity, and the Last used line shows none.
- **Mouse and keys:** everything is a standard control, so Tab reaches each switch and the Copy button, and Space toggles. No custom shortcuts. Cursor-in-field does not apply, since there is no text field.
- **Feedback:** switching changes the control and its caption at once; nothing ends a Loop here, so no Undo is needed.
- **The checklist below, run against this section:** (1) belongs to Settings in the main window, keeps the Settings order; (2) every action is a click as well as Tab and Space; (3) no conflict with "finish before you start" or the Focused Loop: an Agent only Captures what the user asked it to, never Focuses it, and an hourly limit keeps it from flooding the list; (4) glossary words, "Agent", no _Avoid_ terms; (5) Copy answers with "Copied"; (6) not applicable, no text field; (7) tokens, solid window, no glass, no system accent (the switches use `Style.brand`, not the default tint); (8) the Settings detail has an explanation above the controls, none scrolls under the title; (9) to be compared side by side with the Recap when built; (10) VoiceOver reads state and captions, Reduce Motion has nothing to change; (11) this file updated.
- **Departures from existing rules:** none in the rules. Two firsts to note: Settings now holds a group with switches (earlier Settings had none that share data), and the monospaced line with a Copy button is the first copyable text in the app. Both reuse existing tokens; the Copy button is a normal button, not a keycap hint, because it has no key.

## Window rules

These are rules, not suggestions. A screen that breaks one doesn't ship. The ones code can check are enforced by `scripts/check-design.sh`, which `make lint` and CI run: no `List(selection:)`, no `HSplitView`, `NavigationSplitView` only for the main window's sidebar, no system accent color.

**Layout:**
- A section with a list and a detail is an `HStack`: the list at a **fixed width** (Loops 340, People 320), a `Divider`, then the detail filling the rest. No `HSplitView` and no `NavigationSplitView` inside a section: they drift, nest badly and clip the detail.
- What sits above a list (segmented control, filter field, explanation) is **outside** the scrolling area and never scrolls under the window's title.
- Every detail area has an empty state that says what to do ("Select a Loop to see where you left off").

**Lists and selection:**
- Lists use `SelectableList`, never `List(selection:)`. macOS draws `List` selection in the system accent color, which the app can't tint, so it can turn red. The same goes for the sidebar: plain rows with `Style.rowBackground`.
- **One row anatomy everywhere:**
  - leading: a mark (aging ring, app icon or the open-loop glyph);
  - middle: the title (primary), then one secondary line (Where I left off, Loose End, the Loop it counts toward);
  - trailing: one short fact in tertiary, monospaced ("2d", "8m", "2 open").
- Rows have 8 pt vertical padding inside a 10 pt list inset. ↑/↓ move the selection.
- A list that can grow past about 15 entries gets a filter field above it (People has one).

**Data views (Recap, Activity, and anything that shows time):**
- Top to bottom: figures first (`FigureCard`), then a timeline bar (logo gradient for time toward a Loop, gray for Unfocused time), then the details, grouped (by hour, by Loop or by kind), never as a raw log.
- Consecutive entries in the same place that count the same way are merged before showing.
- Durations are short (`Style.shortDuration`: "45s", "8m", "1h 5m"; the Recap uses "1h 5m" / "<1m"), never "8 min, 18 secs".
- Each entry names what it counted toward (a Loop chip with the open-loop mark) or "Unfocused", in that order of emphasis.

**Mouse:** every action reachable by key is reachable by click. Keycap hints that stand for an action are buttons (`KeyHint` with an action) with a quiet hover fill (`HoverHighlight`), never chrome. Selectable rows select on click; rows whose ↩ does something do it on double-click. Hidden shortcut-only buttons are fine only when a visible control does the same.

**Polish bar:** if a screen looks less finished than the Recap, it isn't done. Compare side by side before merging.

## Keys

| Key | Action | Where |
|---|---|---|
| ⌃Space (configurable) | Open the panel | anywhere |
| ↩ | Focus the selected Loop · Save/Keep a note · Continue | panel |
| ⌘↩ | Capture a new Loop (never plain ↩) | panel |
| ⌥↩ | Add the window in front to the Focused Loop, or to the selected Loop and Focus it | panel |
| ⌘C | Close Loop (copies text when no Loop is selected) | panel, Welcome back |
| ⌘L | Let go | panel list, Welcome back |
| ⌘U | Unfocus | panel, Welcome back |
| ⌘O | Open Anchors | panel |
| ⌘E | Edit Loop | panel, Loops window |
| ⌘K | All actions | panel, while Focused |
| ⌘Z | Undo the last Close Loop or Let go | panel |
| ⌘R | Reopen the Closed or let-go Loop for the window in front | panel |
| ⌘1–⌘3 | Add to a related Loop instead of capturing | panel |
| ⇥ | Fill the window's title · complete a mention · switch who's waiting | panel |
| ↑ ↓ | Move through the list; ↓ leaves the Focused view, ↑ past the top returns | panel |
| esc | Close ⌘K's list · Hide · Skip · Ask me later · Stop | everywhere |

New keys must not collide with these or with text editing (⌘⌫ is taken by text fields; that's why Let go is ⌘L).

## Visual language

**Calm Glass:**
- Liquid Glass on floating chrome, with a 60% window-background backing (`Style.glassBacking`) so busy pages behind don't compete with text.
- No system window shadow on glass panels: macOS draws it from the window's rectangle. The panel draws its own shadow plus a crisp gradient edge with a tight halo (`GradientGlow`) inside a transparent margin (`Style.glowMargin`).

**Colors** (the system accent is never used for meaning, because a red accent turns every action into a warning):
- **Brand tint** (`Style.brand`, the icon's blue): cursor and controls.
- **Logo gradient** (`Style.logoGradient`, sky blue to peach): the glow, Focus states, Close Loop and the capture plus.
- **Prominent gradient** (`Style.prominentGradient`): the logo gradient, deep enough for white text, for the one action a surface invites (`ActionButton`): Close Loop while Focused, Focus on Next up. Never two on one surface.
- **Orange** (`Style.looseEnd`): aging and Loose Ends only.
- **Green** (`Style.focus`): the Focus notice's ring.
- **Neutral**: Let go, hints and everything else.

**Type and space:**
- 22 pt search and note fields (13 pt for the search while Focused, where it sits in the footer). Large titles where a Loop is the subject (26–28 pt semibold). Body text for notes the user must read. Captions only for secondary facts.
- Hierarchy comes from the system's primary, secondary and tertiary styles, never from opacity on text.
- Generous padding: panel content 22–32 pt from the edge.

**Shapes and controls:**
- Radii: panel 24, Tie-off 28, banner 18, cards inside the panel 14, rows 10.
- Selection is a quiet neutral fill with a hairline edge (`Style.rowBackground`).
- Keys are keycaps (`KeyHints`, `KeyHints.Keycap`) followed by a secondary-color label. The footer has a hairline on top.
- Anchors show their app's icon (`AppIcon`); SF Symbols at medium weight.
- **App icon:** frosted glass rounded square with an open ring, blue to peach (`Branding/AppIcon.png`). **Menu bar:** the open ring, as a template image.

## Words

- Glossary terms exactly, and one name per action:
  - **Close Loop**, never "Done" or "Complete";
  - **Let go**, never "Drop" or "Delete";
  - **Unfocus**, **Open Anchors**, **Edit**.
- Plain-language labels where a term is abstract: People directions read "They're waiting on me" / "I'm waiting on them".
- English everywhere, including dates, durations and relative times ("2 days ago", "just now" within a minute, through `Style.relative`). The app declares English as its only language (`CFBundleLocalizations`), so formatters speak English while keeping the user's region conventions (24-hour time, date order). Never mix in the system language.
- Say what will happen ("Open Anchors", not "Open"). Short, calm sentences; no exclamation marks, no blame.

## Motion and sound

- `.snappy` for state changes in the panel. With Reduce Motion, everything becomes a short fade, and the glow stops drifting.
- Sounds are rare and earned: a soft "Glass" for Close Loop (panel and Loops window) and at the end of a Tie-off. Inside a Tie-off, only the end makes a sound. Nothing else does.

## Feedback and timing

| What | How long |
|---|---|
| Focus notice | 1.6 s, 2.6 s with Where I left off |
| Close Loop / Let go confirmation | 4 s, with ⌘Z Undo |
| Switch Focus banner | after 3 min in another Loop's Anchor |
| Related-by-meaning suggestions | after a 400 ms pause in typing |

## Accessibility

- Every text field that appears has the cursor. The panel logs `Panel text field has the cursor: true/false` after each showing; the release checklist relies on it.
- The Focus notice is announced to VoiceOver. Reduce Motion is respected everywhere.
- Contrast comes from the glass backing and system text styles. Meaning never depends on color alone: every color comes with a word or a symbol.

## Checklist for a UI change

1. Which flow does it belong to, and does it keep that flow's order and keys?
2. Can every action be done with the mouse as well as the keys?
3. Does it respect the principles, especially "finish before you start" and "the Focused Loop comes first"?
4. Glossary words, one name and one key per action, and plain language where needed?
5. Feedback for every action, and Undo for anything that ends a Loop?
6. Does the cursor land in the field? (`--show panel|left-off|tie-off|banner|focus-preview`, then check the log.)
7. Style tokens instead of literals; glass only on floating chrome; no system accent (no `List(selection:)`, no default sidebar selection)?
8. Window rules: fixed list width next to the detail, nothing scrolls under the title, one row anatomy, a filter for long lists, data views as figures → timeline → grouped details?
9. Does it look as finished as the Recap, side by side?
10. Reduce Motion, VoiceOver, and readable over a busy background?
11. This file updated if anything here changed.
