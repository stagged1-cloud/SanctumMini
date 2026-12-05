# Sanctum Mini

Healer party frames with click-casting, a GSE-style sequence button, a talent planner and a per-level goals checklist. Built for **WoW: Forever** (Interface 16001, levels 5-60). Supports all four healing classes: Priest, Druid, Paladin and Shaman.

> Spell, item and talent data are researched against WoW: Forever build 1.60.1 and may shift between patches.

## Features

- **Own party frames** - player + party1-4 as secure unit buttons. Health, mana, dispellable debuffs and tracked buffs. Click-cast any mouse button / modifier combination. Nothing protected is touched in combat.
- **Bar styles** - choose per character how a bar responds to clicks: *Whole bar* (one spell per click), *Ranks per third* (downranking: the click picks the spell, the left, middle and right third pick a low, middle or top rank; ranks more than 16 levels below you are skipped) or *Spell per third* (each third casts its own spell for each click, set in a grid in Options). A chooser with a drawing of each appears on first login; change it later with the Bar style button or `/sanc style`.
- **Test fight** - a button in Options puts a fake party through a scripted fight (damage, debuffs, aggro, a death) so you can rehearse your clicks; Sanctum behaves as in combat. `/sanc test fight`.
- **Quiet tooltips** - no bar tooltips in combat by default; out of combat one short line per third, hold Shift for every binding.
- **What's new** - after an update a short window lists what changed since you last played; `/sanc new` shows it again.
- **Sequence button** - GSE-style stepping macro (KeyPress / steps / PostMacro). Steps advance in a secure snippet, so it works in combat. Priority mode for a single smart macro. Bind a key with `/sanc bind F` or use `/click SanctumSeqButton`.
- **Cast log** - sequence presses and the casts, fails and errors within 2 seconds of them (`/sanc log`).
- **Self-check** - checks what the game client supports after login and as you play; `/sanc check`.
- **Insights** - a local, per-day count of what you use (heals per bar third, windows, alerts), so the addon can be tuned to how you play. Nothing leaves your PC; `/sanc insights`, `/sanc insights off`.
- **Talent planner** - recommended Forever builds for Priest, Druid, Paladin and Shaman, what you should have at your level, what you actually have, and the next point printed on every level-up.
- **Goals checklist** - per-level gear, enchants, consumables, buff food and reagents; anything missing or wrong shows in red. From level 15 (configurable) a missing enchant names the best healer enchant for your level, e.g. "Wrist: no enchant - get Minor Spirit". Gloves are not checked before 60, as there is no healer glove enchant until then.
- **Training** - the goals panel lists spells and ranks you can learn now. Open your class trainer once per character so new ranks are tracked too.
- **Buff watch** - pick self buffs to track (Options > Buff watch or `/sanc buffs`); icons sit on your own bar and flash when a buff is missing or falls off. Shaman weapon imbues (Rockbiter, Flametongue, Frostbrand, Windfury) are tracked from the weapon tooltip, as Forever does not report them through the usual weapon enchant API.
- **Alert panel** - any tracked buff, or a debuff on you, can move from the bar to a big alert panel you can drag, resize from the corner and lock. Per entry: flash red when it is gone (with an amber warning before it runs out) or while it is on you. Eight alert sounds to pick from (Sad Trombone, Panic Duck, Boing Bonk, Kazoo Fanfare, Cuckoo Clock, Slide Whistle, Honk Honk, Awooga), the game's raid warning, or off.
- **Minimap button** - left-click options, right-click lock/unlock, shift-click goals, drag to move.
- **Forever-safe** - prefers `C_*` APIs, falls back to legacy globals, and degrades quietly on secret or blocked values. `/sanc probe` reports what the client exposes.

## Commands

| Command | Does |
|---|---|
| `/sanc` | Options window |
| `/sanc lock` / `unlock` | Lock or move the frames |
| `/sanc test` | Test mode (fake party); `/sanc test fight` for a rehearsal fight |
| `/sanc goals` | Goals checklist |
| `/sanc buffs` | Buff watch dropdown |
| `/sanc alert` | Lock or unlock the alert panel (`reset`, `test`) |
| `/sanc talents` | Talent planner (`dump` saves the live tree) |
| `/sanc check` | Self-check (`copy`, `run`) |
| `/sanc insights` | Usage summary (`note <text>`, `size`, `off`, `on`, `reset`) |
| `/sanc ranks id` / `name` | How the thirds cast lower ranks |
| `/sanc style` | Choose the bar style (`bar`, `ranks`, `spells`) |
| `/sanc new` | What's new in this version |
| `/sanc bind <KEY>` / `unbind` | Bind the sequence button |
| `/sanc seq` | Sequence status |
| `/sanc log` | Sequence cast log |
| `/sanc defaults` | Reset click bindings to your class kit |
| `/sanc reset` | Reset frame positions |
| `/sanc minimap` | Show or hide the minimap icon |
| `/sanc probe` | API diagnostic for the Forever client |

## Install

CurseForge app (Forever flavour, search **Sanctum Mini**), or unzip into `World of Warcraft\_forever_\Interface\AddOns\` so you end up with `AddOns\SanctumMini\SanctumMini_Camelot.toc`.

## Development

Pure logic lives in `Logic.lua` and is tested headless:

```
lua5.1 tests/run.lua
```

The suite covers the logic, the secure step snippet, and a smoke-load of every file against a mocked WoW API.

Releases: push a `v*` tag. GitHub Actions runs the tests, packages with the BigWigs packager and uploads to CurseForge (needs the `CF_API_TOKEN` repo secret and `X-Curse-Project-ID` in the TOC).

## Licence

MIT - see [LICENSE](LICENSE).
