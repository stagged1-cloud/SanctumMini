# Changelog

## [0.9.7] - 2026-12-06 (WoW: Forever 1.60.1)

- Fixed: a buff watch alert kept coming back when a stronger buff covered yours and the game refused the cast with "A more powerful spell is already active" (for example a First Aid Kit stamina buff over Power Word: Fortitude). The cover used to end when any buff on you dropped off, such as your own shield or a heal over time. It now ignores your own spells and buffs of 3 minutes or less, so it ends when a long buff from elsewhere goes, or after an hour as before
- A covered buff stays covered through a reload or relog
- The cover recognises a cast on yourself when the game gives your full name, family name included, as the target
- Fixed: the training checklist only refreshed at the trainer when its "already known" filter was ticked. Opening your class trainer is now enough. If the list cannot be read, Sanctum Mini says so in chat and in the self-check

## [0.9.6] - 2026-12-05 (WoW: Forever 1.60.1)

- New "What's new" window: after an update it lists the highlights since the version you last used, once per character. Characters new to Sanctum Mini get a short welcome instead, followed by the bar style chooser. Show it again with the What's new button in the Options title bar or `/sanc new`
- Test mode: the fake party bars no longer try to cast when clicked; Test fight reads what your own bar would cast instead. Rehearsal clicks no longer upset the self-check
- The chooser, What's new and new-rank windows always open on top of Options, and closing What's new with Escape counts as closing it
- Test fight debuffs now come and go instead of only changing type

## [0.9.5] - 2026-12-05 (WoW: Forever 1.60.1)

- Spell per third: when you learn a new rank of a spell that a third is fixed to an older rank of, a small window says so ("Flash Heal (Rank 4) learnt - Left click, left third still casts Rank 3") with Use Rank 4 and Keep Rank 3 buttons. Several ranks learnt together share one window. It never appears in combat; it waits until combat ends. Thirds set to "top rank" upgrade by themselves and are not listed

## [0.9.4] - 2026-12-05 (WoW: Forever 1.60.1)

- Spell per third: the spell picker lists every rank you know, for example Heal (top rank), Heal (Rank 1) to Heal (Rank 4), so each third can cast an exact rank. "Top rank" always casts your best rank and upgrades when you train. Ranks more than 16 levels below you are greyed and marked weak. A chosen rank casts by spell id; if you no longer know it, that third casts the click's normal spell
- The grid's picker opens beside the grid instead of over it, hides damage spells unless you tick "Show all spells", and drops the fallback hint that does not apply there. Boxes show ranks short, for example "Heal R2"
- The spell picker's last row no longer overlaps its footer

## [0.9.3] - 2026-12-05 (WoW: Forever 1.60.1)

- Bar style chooser: the "Current" tag moved to the top right of the card, clear of the button

## [0.9.2] - 2026-12-05 (WoW: Forever 1.60.1)

- Bar style chooser: each drawn bar has a white outline, and its health rises and falls like a bar in play

## [0.9.1] - 2026-12-05 (WoW: Forever 1.60.1)

- Bar style chooser tidied: the drawn bars are fully filled, so no third looks unused, and the window is shorter with each button closer to its text

## [0.9.0] - 2026-12-05 (WoW: Forever 1.60.1)

- Three bar styles, chosen per character:
  - Whole bar: each mouse click casts one spell wherever you click on the bar
  - Ranks per third: the click picks the spell, the third picks the rank (the old "Downranking zones")
  - Spell per third: each third of a bar casts its own spell for each click, for example Renew on the left third, Levitate in the middle and Power Word: Shield on the right
- A chooser with a small drawing of each style appears once per character on first login (your current style is highlighted, so closing it changes nothing). Open it again with the Bar style button in Options or `/sanc style`
- In Spell per third, Options shows a grid: rows are mouse clicks, columns the three thirds. Click a box to pick a spell, right-click to clear it. An empty box casts that click's normal spell. Left and right click show first; tick "All clicks" for the rest. The thirds get a faint colour tint on the bars
- The "Downranking zones" tick is replaced by the Bar style button in the same place

## [0.8.5] - 2026-12-05 (WoW: Forever 1.60.1)

- Click-casting rows now say "Left click", "Shift + Right click", "Mouse button 4" and so on, under the heading "Mouse clicks on any bar", so they cannot be mistaken for the three parts of one bar. Tooltips use the same names

## [0.8.4] - 2026-12-05 (WoW: Forever 1.60.1)

- Test fight no longer shows what each click would cast, unless you tick the new "Test fight: show casts" option in Options (off by default)

## [0.8.3] - 2026-12-05 (WoW: Forever 1.60.1)

- The right third now names the rank it casts, for example "Power Word: Shield (Rank 5, top)", in its tooltip and in Test fight. It still casts by name, so it always uses your best rank

## [0.8.2] - 2026-12-05 (WoW: Forever 1.60.1)

- New Test fight button in Options (or `/sanc test fight`): the fake party goes through a scripted fight with damage, healing back up, debuffs, aggro moving off the tank, one death and a battle res. Sanctum behaves as in combat (no bar tooltips). Clicking a fake bar shows above it what that third would cast, for example "Heal(Rank 2) on Tankadin", so you can rehearse the thirds and check your bindings. Press the button again to stop; a real fight stops it too. Rehearsal clicks are counted as "test" in insights

## [0.8.1] - 2026-12-05 (WoW: Forever 1.60.1)

- Bar tooltips no longer get in the way: in combat, hovering your bars shows no tooltip at all (tick "Tooltips in combat" in Options to have them back)
- Out of combat a third shows one short line, for example "Left third: Heal (Rank 2) / Renew (Rank 1)". Hold Shift for every binding
- Tooltips now appear beside the bars instead of in the bottom-right corner, and one left open is put away when combat starts

## [0.8.0] - 2026-12-05 (WoW: Forever 1.60.1)

- Talents brought up to date with the live game. Blizzard changed every healer tree on 15 Oct and 2 Nov, so most planner builds no longer fitted. New trees for Priest, Druid, Paladin and Shaman, and new or updated builds from current guides. Builds with no current source are removed for now: Priest and Druid raid builds (back after raids open), Druid feral and balance levelling, Paladin retribution, Holy Shock and protection, Shaman elemental. If your saved build was removed, the planner falls back to your class default
- New `/sanc talents dump` saves the live talent tree to your SavedVariables, so the data can be checked against the game
- Spell data updated: Binding Heal is gone (Holy Binding is passive), Riptide is a heal over time, Bloom replaces Gift of the Earthmother, Blessing of Salvation, Light and Sanctuary and Sanctity Aura are removed, Totemic Projection is now Totemic Call, Righteous Fury is learnt at 10, Lacerate is a talent. Druids get Revive (level 12) on middle click for new characters. New reagent checks: Sacred Candle, Symbol of Kings, Wild Berries and Wild Thornroot. Prayer of Mending and Oath of Light show on the bars
- Fixed: the Training section of the goals panel showed every spell as "(unavailable)" and could not tell what you had already trained. Forever's trainer returns its list in a different order. Open your class trainer once after updating to rebuild the list
- Fixed: downranking thirds most likely cast the top rank everywhere, because Forever's spellbook does not list ranks. Lower ranks are now found by spell id and the thirds cast them by id. The left third now skips ranks more than 16 levels below you, which heal far less. If a third casts nothing on your client, `/sanc ranks name` switches to casting by name. Hover a third to see what it casts
- Fewer wasted reads in combat: a blocked aura list now stops after three tries instead of forty, each list is read once per update, and the party frames only listen to you and your party (not every nameplate)
- Learning spells no longer rebuilds everything several times over, and sequence errors are printed once, not on every rebuild
- The weapon tooltip is only read when you track a weapon imbue
- The sequence cast log keeps 50 entries and only logs casts within 2 seconds of a press (or everything while the log window is open). It was 300 entries of every cast you made
- New self-check: a few seconds after login it checks what this game client supports (spell ranks, talents, gear and tooltip APIs, which gear addons are loaded). Other checks finish as you play: your first trainer visit, your first click on a third, the first fight with a pet in the group. A problem prints one line in chat. `/sanc check` shows the list, `/sanc check copy` gives text to paste, and Options has a Self-check button
- New insights: Sanctum Mini counts, per day, which heals you click on which part of which bar, which of those casts went off or failed, sequence presses, alerts and whether you acted on them, which windows you open, time solo, grouped, in dungeons and in combat, and any errors. It stays in your SavedVariables, nothing leaves your PC, and old days are dropped after 45 days. `/sanc insights` shows it, `/sanc insights note <text>` adds a dated note, `/sanc insights off` stops it. Options has an Insights button
- Tip: Resurrection is not on any click binding by default once you have rebound your buttons. Mouse 5 is a good home for it

## [0.7.3] - 2026-11-16 (WoW: Forever 1.60.1)

- Sanctum Mini is now a full release, as WoW: Forever is out of beta
- Fixed: buff watch did not notice buff changes in combat. Forever blocks addons from reading any aura in combat, so Sanctum now works from what it can still see: a tracked buff you cast on yourself mid-fight shows as up straight away (with its timer, once Sanctum has seen that buff out of combat), and a buff whose known timer runs out mid-fight shows as missing straight away instead of when combat ends. A buff cancelled or dispelled in combat still shows as missing only when combat ends (the game gives addons no way to see it), and a buff someone else recasts on you mid-fight shows as missing until combat ends
- If the game ever hides only some auras, Sanctum now still reads the rest
- Fixed: buff watch showed a buff as missing when a stronger buff covered it and the game refused the cast with "A more powerful spell is already active" (for example a scroll, or another priest's higher rank). When you get that error casting a tracked buff on yourself, the icon now shows as up, with "Covered by a stronger buff" in its tooltip, until a buff that was on you at the time wears off (or after an hour). Casts on other players are ignored. Untested on Forever
- Closing the Buff watch window now locks the alert panel if you left it unlocked, so its preview no longer stays on screen
- Changed: Power Word: Shield is now on the downrank list (Data.lua), so with Downranking zones ticked a bar bound to it casts the lowest known rank in the left third and higher ranks in the middle and right. Untested on Forever

## [0.7.2] - 2026-10-18 (Beta, WoW: Forever 1.60.1)

- Fixed: buff watch always showed the Shaman weapon imbue as missing, so the alert panel stayed up with Rockbiter (or any imbue) active. Forever returns nothing from the weapon enchant API for imbues, so Sanctum now reads the imbue from your main-hand tooltip, with an imbue aura and a timer from your own imbue cast as fallbacks
- Swapping to a different main-hand weapon resets the imbue timer
- `/sanc probe` now shows the weapon imbue reading and which source it came from

## [0.7.1] - 2026-10-09 (Beta, WoW: Forever 1.60.1)

- New optional "Downranking zones" tick box (Options, off by default). When on, each unit bar is split into three zones: left third casts the lowest rank of the bound heal, middle third a middle rank, right third the highest. Ranks are picked automatically from the spells you know (re-checked on level-up, respec and new spells, out of combat only). Spells with no ranks, and non-heals, cast as normal in every zone. With the option off nothing changes. Hovering a zone shows the spell and rank it will cast. Untested on Forever
- Buff watch no longer shows false "missing" alerts, or overwrites its last known state, when the game hides aura names in combat
- Buff watch no longer flashes "missing" when you recast a buff during a fight with aura reads blocked, and no longer shows a false amber warning from an out-of-date timer
- The 8-icon limit now counts only bar icons (alert panel entries have their own limit of 12), and a warning appears at login if a saved list has more than can be drawn
- Buff watch keeps updating while the UI is hidden (Alt-Z)
- The goals checklist no longer refreshes repeatedly while an item never loads
- The login message now shows the real version
- Buff watch refreshes aura changes in batches instead of on every event
- The goals checklist batches its refreshes and skips them during combat
- Adding a ninth buff to the watch list now tells you the list is full (limit 8)
- An error in one event handler no longer stops the others, and it is reported once
- Saved settings now carry a version number, so upgrades migrate once and corrupt saved data falls back to defaults
- Development: GitHub Actions workflows for tests and releases, luacheck config
- Test suite: see tests/run.lua

## [0.7.0] - 2026-10-07 (Beta, WoW: Forever 1.60.1)

- Alert panel: a big, moveable, resizable, lockable panel for the buffs you care about most. In the Buff watch dropdown each ticked entry has a mode button: Bar (the small icon, as before), Panel: gone (flashes red when it is NOT on you) or Panel: on (flashes red while it IS on you)
- Debuffs on you can now be tracked (shown in red in the dropdown): Weakened Soul (Priest), Forbearance (Paladin), Resurrection Sickness, Recently Bandaged, and anything harmful currently on you. Debuffs always use the panel
- Amber warning before a Panel: gone buff runs out (Off, or 10, 15, 20, 25 or 30 seconds from a dropdown; default 30) so you can recast before it drops
- Buff watch is now its own window: drag it by the title bar and it reopens where you left it (it no longer pops up on the Options button or closes with Options). New dark look with a proper border (the old one drew its blue border over the whole background), striped rows, colour-coded mode buttons (grey Bar, red Panel: gone, amber Panel: on) and dropdowns that show the current pick
- Same dark look across every window: Options, spell picker (it had the same blue border bug), talent planner, cast log, and the party frame drag header
- Bar icon size: pick 16 to 44 px from the Bar size dropdown next to the hide tick (default 22, as before)
- "Hide icons while the buff is up" also applies to the unlocked alert panel preview, and its label is now clickable as well as the box
- Alert sounds, played once when an alert starts, picked from the Sound dropdown (each plays when picked): Sad Trombone, Panic Duck, Boing Bonk, Kazoo Fanfare, Cuckoo Clock, Slide Whistle, Honk Honk, Awooga, the game's raid warning, or off. Restart the game (not just /reload) after updating so it loads the new sound files
- The panel is locked and hidden until you first move something to it, then unlocks so you can place it. /sanc alert locks or unlocks it; /sanc alert reset puts it back in the middle; /sanc alert test plays the sound
- Buff watch now treats a buff as gone once its timer has run out, even while Forever blocks reading auras in combat (the bar icon used to sit at 0s until combat ended). A buff removed early in combat (charges used up, dispelled) still shows from the next readable update
- Test suite: 264 tests

## [0.6.0] - 2026-10-06 (Beta, WoW: Forever 1.60.1)

- Goals panel: new Training section. Lists spells you can learn now ("Trainer: Renew - level 8") straight away, and once you have opened your class trainer it also tracks every new rank and its level, with the total cost in the heading
- Class quest spells (Druid Bear Form and Aquatic Form, Paladin Redemption) are flagged as quests, not trainer visits; race-only Priest spells are never asked for
- Buff watch: pick self buffs from a dropdown (Options > Buff watch, or /sanc buffs). Icons sit on your own bar, show time left while up and flash red when a buff is missing or falls off. Offers your class buffs (Paladin auras, blessings and seals as "any"; Shaman main-hand imbue), Well Fed, and anything currently on you. Optional: hide icons while the buff is up
- Buff watch keeps the last known state when Forever blocks reading auras in combat, so icons never flash falsely
- Test suite: 243 tests

## [0.5.1] - 2026-10-06 (Beta, WoW: Forever 1.60.1)

- Goals panel widens to fit its text (up to 420 px) and wraps anything longer, so lines no longer run off the edge
- Closing the goals panel with its X now clears the Options tick straight away; the tick and the panel can no longer get out of step
- Enchant suggestions: a missing enchant now names the best healer enchant for your level (Forever names, e.g. Lesser Intellect chest, Lesser Healing Power bracers, Revelation weapon)
- Enchant checks start at level 15 (was 40). Existing settings above 15 are lowered once on upgrade; change it back in Options if you prefer
- Slots with nothing worth enchanting yet are skipped: gloves until 60, one-handed weapons until 22. Staves get their own list
- Options explains the enchant setting under the level box
- Test suite: 221 tests

## [0.5.0] - 2026-10-05 (Beta, WoW: Forever 1.60.1)

All four healing classes are now fully supported.

- Talent planner for Druid, Paladin and Shaman: full Forever talent trees, six builds each (dungeon and raid healing, solo levelling, hybrids), next point on level-up and off-plan warnings
- Each class gets its own tree letters in the planner
- Sequence templates per build: Feral and Balance (Druid), Ret, Holy and Prot (Paladin), Enhancement, Elemental and Resto (Shaman)
- First-login default sequences for Druid, Paladin and Shaman, replacing the empty /startattack sequence
- Frame indicators: Wild Growth (Druid), Light's Vigil and Forbearance (Paladin), Riptide and Ancestral Fortitude (Shaman)
- Non-healers opening the planner now see which classes it covers, instead of "Priest only"
- Test suite: 213 tests, including legality checks on every shipped build for all four classes

Known: talent data is datamined beta data (client 1.60.1.70009 to 70205). Several guide builds predate the 24 Sep beta update, which removed Crusade, Improved Holy Strike and King of the Jungle; those builds were adapted and are marked in the planner.

## [0.4.3] - 2026-10-05 (Beta, WoW: Forever 1.60.1)

- Cast log hint text tidied. No behaviour change

## [0.4.2] - 2026-10-05 (Beta, WoW: Forever 1.60.1)

First public build, published as **Sanctum Mini** (addon folder `SanctumMini`).

- Own party frames (player + party1-4) with click-casting and class kits for Priest, Druid, Paladin and Shaman
- Dispellable debuff and tracked buff indicators
- GSE-style sequence button with KeyPress/PostMacro, priority mode, key binding and persistent cast log
- Talent planner with recommended WoW: Forever Priest builds and level-up prompts
- Per-level goals checklist (gear, enchants, consumables, buff food, reagents)
- Minimap button, options window, test mode, `/sanc probe` diagnostic
- Headless test suite (97 tests)

Known: item IDs are vanilla 1.12 references, unverified on Forever; required levels self-correct from the client when cached.
