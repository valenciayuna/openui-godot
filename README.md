<div align="center">

# OpenUI for Godot

**Render [OpenUI Lang](https://www.openui.com/docs/openui-lang/syntax) as native Godot `Control` nodes — live, while the model is still streaming.**

`14/14 spec components` · `102 tests` · `pure GDScript` · `zero dependencies`

Built for [Burn The Chat](https://www.burnthechat.com) · Renderer track

</div>

---

<video src="https://github.com/valenciayuna/openui-godot/raw/master/docs/submission-demo.mp4" controls muted playsinline width="100%"></video>

**74 seconds.** Left: the OpenUI Lang a model writes. Right: the interface it becomes. Then the same renderer streams an NPC dialogue panel into a running dungeon whose buttons change real game state.

---

## The problem

Godot has no DOM.

Every generative-UI toolkit — every "the model answers with a screen" demo — assumes there is one. React, Vue, Svelte, SwiftUI, Compose, Vim, JavaFX: all solved. **Godot was not.**

So if you are building a game and you want an NPC to hand the player a menu, a shop, a quest board — generated live by a model rather than hardcoded — there was no path. You would have to invent the whole translation layer yourself:

```
root = Card([head, opts], "warning")        ← this is just text
head = TextContent("WARDEN · depth 3")      ← nothing on screen yet
opts = Buttons([pay, fight], "row")
```

This is that translation layer.

## What it does

Three stages, each a real pass over the text:

**1. Parse.** A line-oriented grammar becomes a 17-node AST. `auto_close()` repairs a half-arrived document by closing unclosed strings and brackets on the **last** line only, so a streamed prefix parses without corrupting earlier statements.

**2. Validate.** Every component is checked against its signature. A typo becomes a structured error with the same code `lang-core` emits — not an exception.

**3. Render.** The AST becomes Godot `Control` nodes. Real `PanelContainer`, `Label`, `Button`, `LineEdit`, `OptionButton`, `TabContainer`, `GridContainer`. A custom `Control` paints charts in `_draw()`.

```
OpenUI Lang  ──parse──▶  AST  ──validate──▶  findings
                                  │
                                  ▼
                          build Control tree  ──▶  native Godot UI
```

## Why not just fake it with textures

You could render a UI to an image and slap it on a quad. It would look identical in a screenshot and be useless in a game:

| | Textures | This renderer |
| --- | --- | --- |
| Player can type in it | ✗ | ✓ real `LineEdit` |
| Keyboard focus / tab order | ✗ | ✓ |
| Theme overrides apply | ✗ | ✓ any Godot `Theme` |
| Rescales with the viewport | ✗ | ✓ container layout |
| Buttons reach your game | ✗ | ✓ signals |
| Accessible text | ✗ | ✓ `Label.text` |

Every frame in this README is a screenshot of real Control nodes running in a real Godot viewport. Nothing is a mockup.

## Spec coverage — 14 / 14

| Component | Godot mapping |
| --- | --- |
| `Stack` | `VBoxContainer` / `HBoxContainer` by `direction` |
| `Card` | `PanelContainer` + `StyleBoxFlat`, variant-aware border |
| `TextContent` | `Label`, size-aware (body · large · large-heavy · small · caption) |
| `Form` | `PanelContainer` grouping fields and actions |
| `FormControl` | `VBoxContainer`: label + input + hint |
| `Input` | `LineEdit` (`type=password` sets `secret`) |
| `Select` | `OptionButton`, placeholder and preset value honoured |
| `Button` | `Button` with primary / secondary / ghost styles |
| `Buttons` | `HBoxContainer`, end-aligned |
| `Tabs` | `TabContainer` |
| `TabItem` | `VBoxContainer` named by its trigger |
| `Table` | `GridContainer`: header row per `Col`, one row per data index |
| `Col` | a table column; standalone renders as a caption |
| `BarChart` | custom `Control`, stacked or grouped series, axis labels |

`renderer.coverage()` returns the same number at runtime.

## Streaming

An LLM does not send a document. It sends a document **being written**.

The naive approach — re-parse the whole buffer every token — breaks the moment a string is cut mid-word. This parser repairs instead of rejecting:

```
root = Card([h, s          root = Card([h, s])
h = TextContent("Hel   →   h = TextContent("Hel")
```

Only the last line is repaired. A balanced bracket on a finished line is never reopened — that distinction was the first real bug in this codebase, and there is a test pinning it.

![Streaming](docs/05-streamed.png)

## Reactivity

`$name = value` populates a state dictionary. `StateRef` and ternaries read from it, so the same document renders differently against different state — no re-parse.

```
$mode = "warning"
root  = Card([t], $mode)
```

![Reactive](docs/02-reactive.png)

## Forms return values

A `Form` is not decoration. Every field carries its name; an action button collects them:

```gdscript
renderer.submitted.connect(func(form_name: String, values: Dictionary):
    print(form_name, values)   # prefs {"city": "Osaka", "budget": "Mid"}
```

![Form](docs/03-form.png)

## Validation instead of crashes

A model will eventually typo a component name. That should produce a message, not take down your game:

`unknown-component` · `missing-required` · `null-required` · `type-mismatch` · `excess-args`

The failing component degrades to a labelled placeholder. Everything else still renders.

![Validation](docs/04-validation.png)

## In a game

This is the demo that matters, because it is the one a chatbot cannot copy.

| | |
| --- | --- |
| **Dungeon keeps running** | The world simulates at 60 FPS behind the panel. No page, no reload, no pause. |
| **State is real** | `HP`, `GOLD`, `DEPTH` are game variables. The panel answers the state you are actually in. |
| **Buttons write back** | Paying the warden sets `gold` to 0 and heals you. That is a signal handler in the game, not a mockup. |
| **Streamed mid-fight** | The dialogue tree is built chunk by chunk while combat continues underneath. |

![NPC dialogue](docs/00-ingame.png)

![Streaming into a live game](docs/00-streaming-ingame.png)

## Install

```sh
cp -r addons/openui_lang your-project/addons/
```

```gdscript
const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

var ui := Renderer.new()
ui.size_flags_vertical = Control.SIZE_EXPAND_FILL
add_child(ui)

ui.render_source(document)        # whole document
ui.feed_token_chunk(buffer)       # or a growing buffer, per token

ui.action.connect(func(name, payload):
    print("pressed ", name, " with ", payload))

ui.submitted.connect(func(form, values):
    print(form, values))
```

Godot 4.4+. No dependencies, no plugins, no build step.

### See it work in one command

```sh
git clone https://github.com/valenciayuna/openui-godot
cd openui-godot
godot --path .          # opens the demo
```

The demo is an **editor**, not a video: type OpenUI Lang on the left, the
interface appears on the right. Press **Stream it** to watch the same document
assemble itself token by token.

## Repository

```
addons/openui_lang/
  openui_lang.gd        384 lines  lexer · statement splitter · auto_close
  openui_expr.gd        248 lines  expression parser · 17-node AST
  openui_library.gd     176 lines  component signatures · validation · coverage
  openui_renderer.gd    831 lines  AST → Godot Control tree
demo/
  demo.gd, demo.tscn    interactive editor: type OpenUI Lang, watch it render
tools/
  record_demo.gd        records the walkthrough video, frame by frame
  record_game.gd        records the in-game dungeon demo
tests/                  102 assertions, plain SceneTree scripts
```

1639 lines of implementation, 537 lines of tests.

## Tests

```sh
godot --headless --script tests/test_parser.gd       # 50
godot --headless --script tests/test_renderer.gd     # 24
godot --headless --script tests/test_validation.gd   # 12
godot --headless --script tests/test_features.gd     # 16
```

**102 assertions, 0 failures.** No test framework — plain `SceneTree` scripts you can run on a CI box with no display.

They assert against the **actual node tree**, not just "it did not throw": two `LineEdit`s for two `Input`s, two `Button`s for a `Buttons`, the chart present, the title text findable, a form submit returning the values that were typed.

## Recording the demo

```sh
xvfb-run -a godot --path . --script tools/record_demo.gd
```

Screenshots the viewport each frame to `/tmp/demo`, then `ffmpeg` cuts it to video. Works with no display because it never opens a window.

## Limits

Stated plainly, because a README that hides them is not useful:

- **No model transport.** `RuntimeRef` parses but does not resolve. This package renders; it does not call an LLM. Actions come out as signals for your code to handle — that is the boundary, and it is deliberate.
- **No animations.** Components appear. They do not transition. `Tween` is the right place to add it.
- **`Table` is a `GridContainer`.** Godot ships no data-grid control. No sorting, no column resize.
- **`BarChart` colours are hardcoded.** Stacked/grouped series and axis labels work; theming does not.
- **One region of the spec, not the full language.** Statement-level `Assign` and ternaries are handled; queries, mutations and tool calls are not.

---

<div align="center">

**102 tests · 14/14 components · 4 GDScript files, no dependencies**

[OpenUI](https://www.openui.com) · [OpenUI Lang spec](https://www.openui.com/docs/openui-lang/syntax) · [#BurnTheChat](https://www.burnthechat.com)

</div>
