# Real+

A small planner for Tarnished Undermine Reals in WoW Forever. Open it, say what you want, and it tells you which
dungeons to run.

- **Gear:** search an item Pix Xizzix sells (typos are fine). Real+ shows the Reals you hold against its price, then
  the dungeons to run today, the one paying most first, with their total and one plain line: "Ring today in 4 runs",
  or how far short today leaves you.
- **Crates:** the dungeons worth running today and how many crates you end the day with. Bosses that cost far more
  time than their one Real (a summon, keys, a chase) are left out of these sums.
- **Nothing vanishes from a list.** Under the runs that count (white, the one paying most first) come the dungeons
  the item doesn't need (grey), the ones done today and the ones you skipped (dim, saying so). The dungeon you are
  standing in is on top, in gold.
- **Tick a dungeon's box** to skip the whole dungeon today; the plan is worked out again without it. Untick it to
  bring it back. "2 skipped" beside the tabs brings every skipped dungeon back at once.
- **Click a dungeon's name** and its bosses open in a panel beside the window. Tick the ones you already did today
  and the plan counts the rest. Click the dungeon again, or the x, to close the panel.
- Hover any dungeon for its bosses; the slow ones are orange, with a few words on why.

Open it with the minimap button or `/realplus`. Escape closes it. Drag it anywhere; it remembers.

## How it knows what's left today

Each boss pays Reals once a day, and the game has no lookup for which ones already paid. Real+ keeps its own note,
per character, and wipes it at the daily reset:

- Taking a Real from a boss's corpse marks that boss paid.
- A listed boss whose corpse holds no Real has already paid today, so opening it marks it too.

- If Dungeon Journal or Nova Instance Tracker is installed, Real+ reads their notes of looted bosses too, so runs
  from before Real+ was installed, or from a day it was off, still count.
- Where the game itself lists a dungeon's bosses as killed today (its saved-instances list, or the lock of the
  dungeon you are standing in), Real+ counts those too.
- Anything it still missed, you tick by hand.

- The game keeps a hidden "paid today" flag per boss. Real+ learns each boss's flag the first time you loot its Real,
  checks after the next reset that the flag went off again (so it really is a daily one), and from then on reads
  that boss straight from the game, on every character, whether or not Real+ was running when you killed it.

`/realplus debug` prints what each of these found, the flags it has learned and the flags that are on right now.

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
- [Dungeon Journal](https://www.curseforge.com/wow/addons/dungeonjournal) by Exehn: the list of bosses that pay was
  compared against its own (they agree, except that the journal counts the four raptors of Shaper's Terrace and
  gives King Gordok one Real where Real+ has three); the instance numbers of the two new dungeons and the room
  names that tell a dungeon's wings apart are from it.
- A visit to Pix updates the prices from his own window.

## For whoever works on it

`bash tools/test/run.sh` runs every check outside the game. A push to `main` runs them again and publishes a release.
The .toc's `## Version` is the number people see.

All rights reserved. Free to use; look, don't copy.
