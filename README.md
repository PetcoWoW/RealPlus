# Real+

A small planner for Tarnished Undermine Reals in WoW Forever. Open it, say what you want, and it tells you which
dungeons to run.

- **Gear:** search an item Pix Xizzix sells (typos are fine). Real+ shows the Reals you hold against its price, then
  the dungeons to run today, the one paying most first, with their total and one plain line: "Ring today in 4 runs",
  or how far short today leaves you.
- **Crates:** the dungeons worth running today and how many crates you end the day with. Bosses that cost far more
  time than their one Real (a summon, keys, a chase) are left out of these sums.
- **Skip a dungeon:** click any dungeon in either list to leave it out today (already ran it, or just don't want
  to). The plan fills up from what is left. "2 skipped" beside the tabs brings them all back.
- Hover any dungeon for its bosses; the slow ones are orange, with a few words on why.

Open it with the minimap button or `/realplus`. Escape closes it. Drag it anywhere; it remembers.

## How it knows what's left today

Each boss pays Reals once a day, and the game has no lookup for which ones already paid. Real+ keeps its own note,
per character, and wipes it at the daily reset:

- Taking a Real from a boss's corpse marks that boss paid.
- A listed boss whose corpse holds no Real has already paid today, so opening it marks it too.

- If Nova Instance Tracker is installed, Real+ reads its note of looted bosses too, so runs from before Real+
  was installed still count.
- Anything it still missed, you skip with a click.

## Which dungeons it lists

The Gear tab lists every dungeon by what it still pays. The Crates tab sticks to the quick ones: Scholomance, both
Stratholme sides, Lower and Upper Blackrock Spire, Dire Maul East and West. The window is only as tall as what it
shows; a list longer than fits scrolls with the mouse wheel.

## Install

- **WowUp:** Get Addons > Install from URL > `https://github.com/PetcoWoW/RealPlus`
- **By hand:** download the newest zip from [Releases](https://github.com/PetcoWoW/RealPlus/releases) and unpack it
  into `World of Warcraft/_forever_/Interface/AddOns`.

## Where the numbers come from

- [Method's WoW Forever guide](https://www.method.gg/wow-forever/tarnished-undermine-reals-in-wow-forever-how-to-farm-them-and-all-items):
  Reals per boss, clear speeds, Pix's prices.
- Wowhead Forever's "Dropped by" list for the currency, as compiled in
  [GG Forge's daily-reals](https://github.com/GG-Forge-Dev/daily-reals) (MIT): NPC ids and Real counts. Its encounter
  ids come from DBM-Dungeons.
- A visit to Pix updates the prices from his own window.

## For whoever works on it

`bash tools/test/run.sh` runs every check outside the game. A push to `main` runs them again and publishes a release.
The .toc's `## Version` is the number people see.

All rights reserved. Free to use; look, don't copy.
