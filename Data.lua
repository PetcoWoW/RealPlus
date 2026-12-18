-- Real+: what the planner knows. Which bosses pay Tarnished Undermine Reals and how many, which dungeons are quick
-- enough to plan around, and what Pix Xizzix sells for Reals.
--
-- Where it comes from (December 2026, all agreeing boss for boss):
--   * Method's WoW Forever guide: every boss with its Real count.
--     https://www.method.gg/wow-forever/tarnished-undermine-reals-in-wow-forever-how-to-farm-them-and-all-items
--   * Wowhead Forever, the currency's "Dropped by" tab, as compiled in GG Forge's daily-reals (MIT):
--     NPC ids and Real counts. Encounter ids there are from DBM-Dungeons. https://github.com/GG-Forge-Dev/daily-reals
--   * Rares, summoned bosses and the bosses not listed here pay nothing.
-- Still open: The Seven (Blackrock Depths) and the four raptors of Shaper's Terrace are left out (reports say they
-- pay nothing). If one ever pays, Track.lua counts the Reals anyway.
--
-- "fast" is Jay's call (Dec 18): the dungeons worth running for crates. The slow ones (Blackrock Depths, Shaper's
-- Terrace, Sunken Temple, Dire Maul North, Blackmaw Hold) stay off the Crates tab; on the Gear tab every dungeon is
-- listed by what it pays, with no slow marker (Update 5).
-- (Update 6) A boss can carry a fifth field: why it costs far more time than the Real it pays (a summon, keys, a
-- chase, a long detour). Those show in orange in a dungeon's boss list, and the Crates tab leaves them out of its
-- sums; the Gear tab and the day's tally count every boss. From the Dec 18 study (Icy Veins' Forever dungeon
-- guides, Method, the Blizzard forums); the two in Blackrock Depths are from how the dungeon is laid out in Classic.
-- "minutes" is a full clear by Method's Reals-per-hour figures (kept for reference: since Update 5 the lists go by
-- Reals, most first, which is what Jay reads them by).
local ADDON, RP = ...

RP.CURRENCY = 3469
RP.REAL_ITEM = 226404
RP.CRATE_COST = 5

-- boss: { name, reals, { npc ids }, { encounter ids }, why it is slow (most have none) }
RP.DUNGEONS = {
    { key = "scholo", name = "Scholomance", fast = true, minutes = 71, bosses = {
        { "Kirtonos the Herald", 1, { 10506 }, { 2805 }, "needs Blood of Innocents" },
        { "Jandice Barov", 1, { 10503 }, { 2804 } },
        { "Rattlegore", 1, { 11622 }, { 2811 } },
        { "Marduk Blackpool", 1, { 10433 }, { 2809 } },
        { "Vectus", 1, { 10432 }, { 2813 } },
        { "Ras Frostwhisper", 1, { 10508 }, { 2810 } },
        { "Instructor Malicia", 1, { 10505 }, { 2803 } },
        { "Doctor Theolen Krastinov", 1, { 11261 }, { 2802 } },
        { "Lorekeeper Polkelt", 1, { 10901 }, { 2808 } },
        { "The Ravenian", 1, { 10507 }, { 2812 } },
        { "Lord Alexei Barov", 1, { 10504 }, { 2807 } },
        { "Lady Illucia Barov", 1, { 10502 }, { 2806 } },
        { "Darkmaster Gandling", 1, { 1853 }, { 2801 } },
    } },
    { key = "stratlive", name = "Stratholme (Living)", fast = true, minutes = 44, bosses = {
        { "The Unforgiven", 1, { 10516 }, { 472 } },
        { "Timmy the Cruel", 1, { 10808 }, { 474 } },
        { "Malor the Zealous", 1, { 11032 }, { 476 } },
        { "Postmaster Malown", 1, { 11143 }, { 1885 }, "courier keys, three postboxes" },
        { "Ezra Grimm", 1, { 11058 }, {} },
        { "Cannon Master Willey", 1, { 10997 }, { 475 } },
        { "Archivist Galford", 1, { 10811 }, { 477 } },
        { "Balnazzar", 1, { 10812, 10813 }, { 478 } },
    } },
    { key = "lbrs", name = "Lower Blackrock Spire", fast = true, minutes = 67, bosses = {
        { "Highlord Omokk", 1, { 9196 }, { 267 } },
        { "Shadow Hunter Vosh'gajin", 1, { 9236 }, { 268 } },
        { "War Master Voone", 1, { 9237 }, { 269 } },
        { "Mother Smolderweb", 1, { 10596 }, { 270 } },
        { "Urok Doomhowl", 1, { 10584 }, { 271 }, "summoned, five waves first" },
        { "Halycon", 1, { 10220 }, { 274 } },
        { "Gizrul the Slavener", 1, { 10268 }, { 273 } },
        { "Overlord Wyrmthalak", 3, { 9568 }, { 275 } },
    } },
    { key = "ubrs", name = "Upper Blackrock Spire", fast = true, minutes = 40, bosses = {
        { "Pyroguard Emberseer", 1, { 9816 }, { 3062 } },
        { "Warchief Rend Blackhand", 1, { 10429 }, { 3063 } },
        { "The Beast", 1, { 10430 }, { 3068 } },
        { "General Drakkisath", 3, { 10363 }, { 3069 } },
    } },
    { key = "stratdead", name = "Stratholme (Undead)", fast = true, minutes = 53, bosses = {
        { "Nerub'enkan", 1, { 10437 }, { 480 } },
        { "Baroness Anastari", 1, { 10436 }, { 479 } },
        { "Maleki the Pallid", 1, { 10438 }, { 481 } },
        { "Magistrate Barthilas", 1, { 10435 }, { 482 } },
        { "Ramstein the Gorger", 1, { 10439 }, { 483 } },
        { "Baron Rivendare", 2, { 10440 }, { 484 } },
    } },
    { key = "dmeast", name = "Dire Maul East", fast = true, minutes = 43, bosses = {
        { "Pusillin", 1, { 14354 }, {}, "chase him across the wing" },
        { "Zevrim Thornhoof", 1, { 11490 }, { 343 } },
        { "Hydrospawn", 1, { 13280 }, { 344 } },
        { "Lethtendris", 1, { 14327 }, { 345 } },
        { "Alzzin the Wildshaper", 1, { 11492 }, { 346 } },
    } },
    { key = "dmwest", name = "Dire Maul West", fast = true, minutes = 60, bosses = {
        { "Tendris Warpwood", 1, { 11489 }, { 350 } },
        { "Illyanna Ravenoak", 1, { 11488 }, { 347 } },
        { "Magister Kalendris", 1, { 11487 }, { 348 } },
        { "Immol'thar", 1, { 11496 }, { 349 } },
        { "Prince Tortheldrin", 1, { 11486 }, { 361 } },
    } },
    -- the slow ones: counted, never suggested
    { key = "blackmaw", name = "Blackmaw Hold", bosses = {
        { "Impaan the Imprisoner", 1, { 247206 }, { 3316 } },
        { "Bonesnout the Unbroken", 1, { 247198 }, { 3322 } },
        { "Withermaw", 1, { 247195 }, { 3315 } },
        { "Elder Shaman Bloodmane", 1, { 247209 }, { 3327 } },
        { "Blackmaw Behemoth", 1, { 247207 }, { 3323 } },
        { "Unbound Spirit", 1, { 247231 }, { 3336 } },
        { "Varrox Bleakhoof", 1, { 247234 }, { 3334 } },
    } },
    { key = "shaper", name = "Shaper's Terrace", bosses = {
        { "Titanosaur", 1, { 253201 }, { 3498 } },
        { "Venomridge", 1, { 261813 }, { 3501 } },
        { "Thunderhoof", 1, { 261812 }, { 3500 } },
        { "Direhorn Matriarch", 1, { 262127 }, { 3507 } },
        { "Izha'Rel and Tor'Rel", 1, { 261811, 253218 }, {} },
        { "Nanaya", 1, { 261809 }, { 3502 }, "four raptors first, 60 crystals" },
    } },
    { key = "st", name = "Sunken Temple", bosses = {
        { "Atal'alarion", 1, { 8580 }, { 3582 } },
        { "Morphaz", 1, { 5719 }, { 490, 3586 } },
        { "Jammal'an the Prophet", 1, { 5710 }, { 488, 3589 } },
        { "Dreamscythe", 1, { 5721 }, { 486, 3588 } },
        { "Shade of Eranikus", 1, { 5709 }, { 493, 3584 } },
        { "Avatar of Hakkar", 1, { 8440, 8443 }, {}, "needs the scroll, then waves" },
    } },
    { key = "dmnorth", name = "Dire Maul North", bosses = {
        { "King Gordok", 3, { 11501 }, { 368 } },
    } },
    { key = "brd", name = "Blackrock Depths", bosses = {
        { "Fineous Darkvire", 1, { 9056 }, { 234 } },
        { "Lord Incendius", 1, { 9017 }, { 232 }, "far off the Emperor route" },
        { "Bael'Gar", 1, { 9016 }, { 235 }, "far off the Emperor route" },
        { "General Angerforge", 1, { 9033 }, { 236 } },
        { "Golem Lord Argelmach", 1, { 8983 }, { 237 } },
        { "Hurley Blackbreath", 1, { 9537 }, { 238 } },
        { "Phalanx", 1, { 9502 }, { 239 } },
        { "Ambassador Flamelash", 1, { 9156 }, { 242 } },
        { "Magmus", 1, { 9938 }, { 244 } },
        { "Emperor Dagran Thaurissan", 2, { 9019 }, { 245, 2790 } },
    } },
}

-- Every boss becomes { id, name, reals, dungeon, npcs, encs, slow }: id (its first NPC id) is what the daily note is kept under.
RP.BY_NPC, RP.BY_ENC = {}, {}
RP.TOTAL = 0
for _, d in ipairs(RP.DUNGEONS) do
    d.total = 0
    for i, b in ipairs(d.bosses) do
        local boss = { id = b[3][1], name = b[1], reals = b[2], dungeon = d, npcs = b[3], encs = b[4], slow = b[5] }
        d.bosses[i] = boss
        d.total = d.total + boss.reals
        for _, npc in ipairs(b[3]) do RP.BY_NPC[npc] = boss end
        for _, enc in ipairs(b[4]) do RP.BY_ENC[enc] = boss end
    end
    RP.TOTAL = RP.TOTAL + d.total
end

-- What Pix Xizzix (Booty Bay) sells for Reals: { name, slot, cost, classes it is for (nil: anyone) }.
-- Names and prices from Method's guide; a visit to Pix updates the prices and adds anything missing (Track.lua).
RP.ITEMS = {
    { "Assassin's Waistguard", "Belt", 100, "ROGUE" },
    { "Magician's Cord", "Belt", 100, "MAGE WARLOCK PRIEST" },
    { "Penitent's Cinch", "Belt", 100, "PRIEST" },
    { "Caretaker's Cord", "Belt", 100, "DRUID" },
    { "Elunite Cord", "Belt", 100, "DRUID" },
    { "Shifter's Belt", "Belt", 100, "DRUID" },
    { "Ranger's Belt", "Belt", 100, "HUNTER" },
    { "Prophet's Waistcord", "Belt", 100, "SHAMAN" },
    { "Stormseeker's Girdle", "Belt", 100, "SHAMAN" },
    { "Windseeker's Belt", "Belt", 100, "SHAMAN" },
    { "Valiant's Waistguard", "Belt", 100, "WARRIOR" },
    { "Redeemer's Waistcord", "Belt", 100, "PALADIN" },
    { "Vindicator's Belt", "Belt", 100, "PALADIN" },
    { "Arcanoweave Cloak", "Cloak", 75 },
    { "Drape of Recovery", "Cloak", 75 },
    { "Howler's Furs", "Cloak", 75 },
    { "Stalwart Cloak", "Cloak", 75 },
    { "Blessed Band of Light", "Ring", 75 },
    { "Channeler's Ring", "Ring", 75 },
    { "Cutthroat's Signet", "Ring", 75 },
    { "Ring of Awareness", "Ring", 75 },
    { "Adaptive Combat Assistant", "Trinket", 125 },
    { "Defender's Grip Stabilizer", "Trinket", 125 },
    { "Serenity Field", "Trinket", 125 },
    { "Weakness Analyzer", "Trinket", 125 },
    { "Enraged Idol", "Relic", 50, "DRUID" },
    { "Howling Idol", "Relic", 50, "DRUID" },
    { "Idol of Synthesis", "Relic", 50, "DRUID" },
    { "Swarming Idol", "Relic", 50, "DRUID" },
    { "Libram of Economy", "Relic", 50, "PALADIN" },
    { "Libram of Law", "Relic", 50, "PALADIN" },
    { "Sentinel's Libram", "Relic", 50, "PALADIN" },
    { "Libram of Holy Alacrity", "Relic", 15, "PALADIN" },
    { "Burning Totem", "Relic", 50, "SHAMAN" },
    { "Tidal Totem", "Relic", 50, "SHAMAN" },
    { "Totem of the Maelstrom", "Relic", 50, "SHAMAN" },
    { "Totem of Thunder", "Relic", 15, "SHAMAN" },
}
