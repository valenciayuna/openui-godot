# OpenUI for Godot

Render [OpenUI Lang](https://www.openui.com/docs/openui-lang/syntax) as **native
Godot `Control` nodes**, live while the model is still streaming.

Built for the [Burn The Chat](https://www.burnthechat.com) buildathon, Renderer track.

```
root = Card([head, sub, stats, chart, tbl, actions])
head = TextContent("Your Tokyo weekend", "large-heavy")
sub  = TextContent("Sat 20 – Sun 21 Dec · 22°C, clear", "small")
stats = Stack([s1, s2, s3], "row")
s1 = TextContent("Budget ¥42,800")
...
chart = BarChart([d1, d2, d3, d4], [cost], "bar", "day", "yen", 130)
tbl  = Table([c1, c2, c3])
c1 = Col("When", [Times], "string")
actions = Buttons([book], "row")
book = Button("Book the shinkansen", @ToAssistant("book"), "primary")
```

That is the answer to *"plan my weekend in Tokyo"* — a screen instead of a
paragraph. It becomes a real card with a heading, a stat row, a drawn bar chart,
a three-column table and a working button. Not a texture of a UI: an actual
`PanelContainer` holding `Label`, `Button` and a custom `Control` that paints the
chart in `_draw()`.

<video src="https://github.com/valenciayuna/openui-godot/raw/master/docs/submission-demo.mp4" controls muted playsinline width="100%"></video>

*74 seconds, no narration needed: OpenUI Lang on the left, the interface it
becomes on the right, then the same renderer streaming an NPC dialogue panel
into a running dungeon whose buttons change real game state.*

![In-game dialogue](docs/00-ingame.png)

<video src="https://github.com/valenciayuna/openui-godot/raw/master/docs/openui-demo.mp4" controls muted playsinline width="100%"></video>

*The renderer on its own: render, reactivity, forms, validation, streaming.*

![Rendered dashboard](docs/01-rendered.png)

## Why this is not a chat window

Generative UI demos all look alike because they all render the same thing: a card
in a browser tab. The interesting part of running OpenUI **inside a game engine**
is that the interface is not the destination — it is part of a world that is
still running.

Three things that only work because this is Godot, not a web page:

1. **The panel is drawn over a live world.** The dungeon behind it keeps
   simulating at 60 FPS. No page. No reload. The dialogue box lands on top of a
   character who is mid-animation.
2. **It reads real game state.** `HP`, `GOLD`, `DEPTH` in the HUD are variables
   the game owns. The panel is not describing a fictional scenario — it is
   answering the state the player is actually in, and its buttons write back:
   paying the warden sets `gold` to zero and heals you through the gate.
3. **Streaming is not typing.** On the web, streaming a UI means text appearing
   in a box. Here the control tree is rebuilt per chunk while the game loop
   keeps its frame budget. The panel assembles itself without ever pausing the
   world.

That is the thing a chatbot cannot copy. An NPC that can hand you a new interface
mid-fight, built from what the model knows about your run.

![Streaming into a live game](docs/00-streaming-ingame.png)

## Why native matters

Godot has no DOM. A renderer that fakes UI with textures is a picture of an
interface; you cannot type into it, tab through it, or theme it. This one builds
`Control` nodes, so everything the engine does for a hand-built scene works here:

- inputs are real `LineEdit` and `OptionButton` — keyboard focus, IME, selection
- buttons emit signals, and `@ToAssistant(...)` actions reach your code
- the whole tree rescales with the viewport because it uses Godot's container
  layout, not fixed pixel positions
- you can restyle it with any Godot `Theme` without touching the renderer

## Spec coverage: 14 / 14

Every component in the official `openuiLibrary` has a builder:

| Component | Godot mapping |
| --- | --- |
| `Stack` | `VBoxContainer` / `HBoxContainer` by `direction` |
| `Card` | `PanelContainer` with a `StyleBoxFlat`, variant-aware border |
| `TextContent` | `Label`, size-aware (body / large / large-heavy / small / caption) |
| `Form` | `PanelContainer` grouping fields and actions |
| `FormControl` | `VBoxContainer` of label + input + hint |
| `Input` | `LineEdit`, `type=password` sets `secret` |
| `Select` | `OptionButton` populated from the items array |
| `Button` | `Button` with primary / secondary / ghost styles |
| `Buttons` | `HBoxContainer` aligned to the end |
| `Tabs` | `TabContainer` |
| `TabItem` | `VBoxContainer` named by its trigger |
| `Table` | `GridContainer` with a header row per `Col` and one row per data index |
| `Col` | a table column; standalone renders as a caption |
| `BarChart` | custom `Control` painting bars in `_draw()` |

Run `renderer.coverage()` to get the same number at runtime — the demo prints it.

## Streaming

An LLM sends a partial document on every token. `auto_close()` repairs the one
thing that can actually be broken — the **last** line — by closing unclosed
strings and brackets, so a half-arrived document still parses:

```
root = Card([h, s        →     root = Card([h, s])
h = TextContent("Hel            h = TextContent("Hel")
```

Earlier lines are already complete, so a balanced bracket on a finished line is
never reopened. That distinction was the first real bug found in this codebase
and there is a test for it.

The demo renders mid-stream and writes `docs/04-streamed.png` from a buffer that
is deliberately cut mid-string:

![Streamed](docs/05-streamed.png)

## Reactivity

`$name = value` statements populate a state dictionary. `StateRef` and ternary
expressions read from it, so changing state changes what renders — no
re-parsing, no rebuild from scratch:

```
$mode = "warning"
root = Card([t], $mode)
```

![Reactive](docs/02-reactive.png)

## Forms that return values

A `Form` is not decoration. Every `LineEdit` and `OptionButton` inside it carries
its field name, and pressing an action button collects them into a dictionary:

```gdscript
renderer.submitted.connect(func(form_name: String, values: Dictionary):
    print(form_name, values)     # prefs {"city": "Osaka", "budget": "Mid", ...})
```

`Select` honours both its placeholder (shown, disabled, when there are no items)
and its preset `value` argument, so a form can arrive with a choice already made.

![Form](docs/03-form.png)

## Validation instead of crashes

A typo in a component name should produce a message, not an exception. The
library registry carries every component's signature — required args, optional
args, expected types — and reports the same codes `lang-core` uses:

`unknown-component` · `missing-required` · `null-required` · `type-mismatch` · `excess-args`

A component that fails lookup still renders as a labelled placeholder, so the
rest of the document stays usable:

![Validation](docs/04-validation.png)

## Install

Copy the addon into your project:

```sh
cp -r addons/openui_lang your-project/addons/
```

Then, in any scene:

```gdscript
const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

var renderer := Renderer.new()
renderer.size_flags_vertical = Control.SIZE_EXPAND_FILL
add_child(renderer)

# full document
renderer.render_source("root = Card([t])\nt = TextContent(\"Hello\")")

# or feed a growing buffer as the model streams
renderer.feed_token_chunk(buffer)

# actions come back as a signal
renderer.action.connect(func(name: String, payload: Variant):
    print("user pressed ", name, " with ", payload))
```

Requires Godot 4.4+. No dependencies, no plugins, pure GDScript.

## Files

```
addons/openui_lang/
  openui_lang.gd        lexer + statement splitter + auto_close
  openui_expr.gd        expression parser, 17-node AST
  openui_library.gd     component signatures + validation + coverage
  openui_renderer.gd    AST -> Godot Control tree
demo/
  demo.gd, demo.tscn    the scene that produced every screenshot here
tests/
  test_parser.gd        50 tests
  test_renderer.gd      23 tests
  test_validation.gd    12 tests
  test_features.gd      16 tests (forms, select, tabs, stacked charts)
```

## Tests

```sh
godot --headless --script tests/test_parser.gd
godot --headless --script tests/test_renderer.gd
godot --headless --script tests/test_validation.gd
```

102 assertions, plain GDScript `SceneTree` scripts — no test framework to
install. They cover the lexer, statement splitting, operator precedence, the
streaming repair, every component builder, the action signal, reactive state,
ternary branches, unknown-component degradation, and the full validation set.

The renderer tests assert against the **actual node tree**: two `LineEdit`s for
two `Input`s, two `Button`s, the chart present, the title text findable.

## Recording the demo

```sh
xvfb-run -a godot --path .
```

Writes `docs/01-rendered.png` … `docs/04-streamed.png` and exits. Works headless
because it screenshots the viewport rather than needing a window.

## What it does not do

- **No queries or mutations.** `RuntimeRef` nodes are parsed but not resolved;
  there is no transport to a model in this package. Actions are emitted as
  signals for the host app to handle.
- **No animations.** Components appear; they do not transition. Godot's `Tween`
  would be the place to add it.
- **`Table` is a `GridContainer`,** not a sortable data grid. Godot ships no
  table control, and a real one is a project of its own.
- **`BarChart` styling is fixed.** It draws stacked or grouped series and axis
  labels, but colours are hardcoded rather than theme-driven.
