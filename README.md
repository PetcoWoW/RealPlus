# Real+

A small planner for Tarnished Undermine Reals in WoW Forever. Open it, say what you want, and it tells you which
dungeons to run.

- **Gear:** search an item Pix Xizzix sells. Real+ shows the Reals you hold against its price, the dungeons to run
  (best first), and one line saying when you'll have it.
- **Crates:** the dungeons worth running today and how many crates you end the day with.

Open it with the minimap button or `/realplus`. Escape closes it. Drag it anywhere; it remembers.

## How it knows what's left today

Each boss pays Reals once a day, and the game has no lookup for which ones already paid. Real+ keeps its own note,
per character, and wipes it at the daily reset:

- Taking a Real from a boss's corpse marks that boss paid.
- A listed boss whose corpse holds no Real has already paid today, so opening it marks it too.

So it is exact from the first full day it's installed. Bosses looted before installing it that day, or on another
computer, aren't counted unless you open their corpse again.

## Which dungeons it plans around

Scholomance, both Stratholme sides, Lower and Upper Blackrock Spire, Dire Maul East and West. Blackrock Depths,
Shaper's Terrace, Sunken Temple, Dire Maul North and Blackmaw Hold take too long for what they pay, so Real+ never
sends you there. Reals you loot there still count.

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
