#!/usr/bin/env python3
"""Real+ outside the game: load every file the .toc lists into a fake WoW (wowmock.lua), open the window, search,
loot bosses, pass the daily reset, visit Pix. Prints one line per check; exit 1 if any failed.
    python3 tools/test/test.py [repo root]
"""
import os, sys, time
import lupa.lua51 as L51

root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', '..'))
lua = L51.LuaRuntime(unpack_returned_tuples=True)
lua.execute(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'wowmock.lua')).read())
G = lua.globals()
mock = G.mock
fails = []


def check(name, ok, detail=''):
    print(('ok    ' if ok else 'FAIL  ') + name + ('' if ok else '   ' + str(detail)))
    if not ok:
        fails.append(name)


def errors():
    return [mock.errors[i] for i in range(1, len(mock.errors) + 1)]


def ev(code):
    return lua.eval(code)


# --- load, the way the game does: each file gets the addon's name and one shared table
toc = [l.strip().replace('\\', '/') for l in open(os.path.join(root, 'RealPlus.toc'))
       if l.strip() and not l.startswith('#')]
load = lua.eval('''function(src, name, RP)
    local f, e = loadstring(src, "@" .. name)
    if not f then return e end
    local ok, err = pcall(f, "RealPlus", RP)
    if not ok then return err end
end''')
lua.execute('RPNS = {}; mock.base = {}; for k in pairs(_G) do mock.base[k] = true end')
for path in toc:
    e = load(open(os.path.join(root, path), encoding='utf-8').read(), path, G.RPNS)
    check('loads: ' + path, e is None, e)
lua.execute('RP = RPNS')

mock.reals = 40
mock.fire('ADDON_LOADED', 'RealPlus')
mock.fire('PLAYER_LOGIN')
mock.fire('PLAYER_ENTERING_WORLD')
check('starts without errors', not errors(), errors())

# --- the minimap button
mb = G.RealPlusMinimapButton
check('minimap button is made at login and shown', mb is not None and mb.IsShown(mb))
icon = lua.eval('''(function() for _, o in ipairs(mock.objects) do
    if o.__kind == "Texture" and o.__parent == RealPlusMinimapButton and o.__tex == RP.ICON then return true end end return false end)()''')
check('the icon path points into the addon folder', ev('RP.ICON') == 'Interface\\AddOns\\RealPlus\\media\\icon', ev('RP.ICON'))
check("minimap button wears Real+'s own icon", icon is True)
check('the icon file is a 64 x 64 image the game can read', os.path.getsize(os.path.join(root, 'media', 'icon.tga')) == 16428
      and list(open(os.path.join(root, 'media', 'icon.tga'), 'rb').read(18)) == [0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 64, 0, 64, 0, 32, 40])
mb.Click(mb)
check('clicking it opens the window', G.RealPlusFrame is not None and G.RealPlusFrame.IsShown(G.RealPlusFrame))
mb.Click(mb)
check('clicking it again closes it', not G.RealPlusFrame.IsShown(G.RealPlusFrame))
# one handler failing must not cost the others their turn
lua.execute('''RP.On("RP_TEST", function() error("boom") end); RP.On("RP_TEST", function() mock.after = true end); RP.Fire("RP_TEST")''')
check('a failing handler is reported and the next still runs', mock.after is True and len(errors()) == 1, errors())
lua.execute('mock.errors = {}')

# --- the data
check('a full day pays 87 Reals', ev('RP.TOTAL') == 87, ev('RP.TOTAL'))
totals = {d.key: d.total for d in G.RP.DUNGEONS.values()}
want = dict(scholo=13, stratlive=8, lbrs=10, ubrs=6, stratdead=7, dmeast=5, dmwest=5, blackmaw=7, shaper=6, st=6,
            dmnorth=3, brd=11)
check('every dungeon pays what the sources say', totals == want, totals)
fast = [d.key for d in G.RP.DUNGEONS.values() if d.fast]
check('seven fast dungeons', sorted(fast) == sorted(['scholo', 'stratlive', 'lbrs', 'ubrs', 'stratdead', 'dmeast', 'dmwest']), fast)
ids = lua.eval('''(function() local n, seen = 0, {} for id, b in pairs(RP.BY_NPC) do n = n + 1 end return n end)()''')
check('every boss has an NPC id (no id shared by two bosses)', ids == lua.eval(
    '(function() local n = 0 for _, d in ipairs(RP.DUNGEONS) do for _, b in ipairs(d.bosses) do n = n + 1 end end return n end)()') + 3, ids)

# --- the window
G.SlashCmdList.REALPLUS('')
f = G.RealPlusFrame
check('/realplus opens the window', f is not None and f.IsShown(f))


def texts():
    t = mock.texts(f)
    return [t[i] for i in range(1, len(t) + 1)]


def has(s):
    return any(s in t for t in texts())


check('window is 400 wide and only as tall as what it shows', f.__w == 400 and f.__h < 200, (f.__w, f.__h))
check('shows the Reals held', '40' in texts() and 'Reals' in texts(), texts())
check('Gear: nothing picked yet', has('Search for what you want from Pix.') and has('Search item or slot'), texts())
check('Gear: tally of the day', has('87|r of 87 left today'), texts())

# find the search box and the list buttons
box = lua.eval('''(function() for _, o in ipairs(mock.objects) do if o.__kind == "EditBox" then return o end end end)()''')
box.SetFocus(box)
box.SetText(box, 'ring')
rings = [t for t in texts() if t in ("Blessed Band of Light", "Channeler's Ring", "Cutthroat's Signet", "Ring of Awareness")]
check('search "ring" lists the four rings', len(rings) == 4, texts())
box.SetText(box, 'zzzz')
check('search with no match says so', has('No item by that name.'), texts())
box.SetText(box, 'cutthr')
click = lua.eval('''function(label) for _, o in ipairs(mock.objects) do
    if o.__kind == "Button" and mock.visible(o) then
        if (o.name and o.name.__text == label) or (o.label and o.label.__text == label) then o:Click() return true end
    end end return false end''')
check('click the result', click("Cutthroat's Signet"))
check('Gear: item picked and saved', ev('RP.C.pick') == "Cutthroat's Signet" and has("Cutthroat's Signet"))
check('Gear: 40 of 75, 35 to go', has('40 / 75') and has('35 to go'), texts())
check('Gear: four runs today, and what they add up to', has('Ring today in 4 runs') and '+42' in texts(), texts())
names = [ev('RP.GearPlan(75).rows[%d].name' % i) for i in range(1, 5)]
check('Gear: the dungeon paying most comes first', names == ['Scholomance', 'Blackrock Depths', 'Lower Blackrock Spire', 'Stratholme (Living)'], names)
check('Gear: five lines of list, no taller', f.__h == 78 + (64 + 5 * 20 + 6 + 8 + 16) + 12, f.__h)
check('no errors so far', not errors(), errors())

# --- (Update 3) the pick lands even when the game takes the box's focus on the same click
mock.focusDrops = True
box.SetFocus(box)
box.SetText(box, 'stalw')
check('focus dropped by the click: the pick still lands', click('Stalwart Cloak') and ev('RP.C.pick') == 'Stalwart Cloak'
      and has('40 / 75') and box.GetText(box) == 'Stalwart Cloak', (ev('RP.C.pick'), texts()))
mock.focusDrops = False
box.SetFocus(box)
box.SetText(box, 'rin')
box.ClearFocus(box)
check('clicking away: the list lingers a moment, nothing is picked', has('Ring of Awareness') and ev('RP.C.pick') == 'Stalwart Cloak')
mock.run(2)
check('then it closes and the box shows the pick again', not has('Ring of Awareness') and box.GetText(box) == 'Stalwart Cloak', texts())
box.SetFocus(box)
box.SetText(box, 'cutthr')
enter = box.GetScript(box, 'OnEnterPressed')
enter(box)
check('Enter picks the first result', ev('RP.C.pick') == "Cutthroat's Signet" and has('Ring today in 4 runs'), texts())

# --- (Update 3) forgiving search
first = lambda q: lua.eval('function(q) local r = RP.Search(q) return r[1] and r[1].name end')(q)
count = lambda q: lua.eval('function(q) return #RP.Search(q) end')(q)
check('typo: "cuthroat"', first('cuthroat') == "Cutthroat's Signet", first('cuthroat'))
check('typo: "ring awarness"', first('ring awarness') == 'Ring of Awareness', first('ring awarness'))
check('typo: "trinkt" finds the four trinkets', count('trinkt') == 4, count('trinkt'))
check('typo: "asasin"', first('asasin') == "Assassin's Waistguard", first('asasin'))
check('half a word with a slip: "weaknes anal"', first('weaknes anal') == 'Weakness Analyzer', first('weaknes anal'))
check('a straight match is not padded with near misses: "ring" is the four rings', count('ring') == 4, count('ring'))
check('by class: "druid" finds the druid pieces', count('druid') == 7, count('druid'))
check('nonsense finds nothing', count('zzzz') == 0 and count('qqq xyz') == 0)
check('no errors after searching', not errors(), errors())

# --- looting
mock.loot = lua.eval('{ { real = true, amount = 1, npc = 10506 }, { npc = 10506 } }')  # Kirtonos
mock.fire('LOOT_READY')
mock.fire('LOOT_SLOT_CLEARED', 1)
mock.reals = 41
mock.fire('CURRENCY_DISPLAY_UPDATE', 3469)
check('a Real from Kirtonos marks him paid', ev('RP.C.looted[10506]') == 1)
check('window follows: 41 held, 86 left', '41' in texts() and has('86|r of 87 left today'), texts())

mock.loot = lua.eval('{ { npc = 10503 } }')  # Jandice, corpse without a Real: already paid today
mock.fire('LOOT_READY')
check('a corpse with no Real counts as paid', ev('RP.C.looted[10503]') == 0 and has('85|r of 87 left today'), texts())

mock.loot = lua.eval('{}')
mock.run(10)
mock.fire('ENCOUNTER_END', 2811, 'Rattlegore', 1, 5, 1)
mock.run(4)
mock.reals = 42
mock.fire('CURRENCY_DISPLAY_UPDATE', 3469)
check('no loot owner: the Real goes to the boss that just died', ev('RP.C.looted[11622]') == 1)
check('Scholomance has 10 left', lua.eval('(function() for _, d in ipairs(RP.DUNGEONS) do if d.key == "scholo" then return RP.Left(d) end end end)()') == 10)
mock.loot = lua.eval('{ { npc = 99999 }, { real = true, npc = 99999 } }')  # someone not on the list
mock.fire('LOOT_READY')
mock.fire('LOOT_SLOT_CLEARED', 2)
check('a Real from an unlisted mob breaks nothing', not errors(), errors())

# --- crates
check('click Crates', click('Crates'))
plan = lua.eval('RP.CratePlan()')
gain = 50 - 2  # (Update 6) the fast dungeons pay 54, 50 without their four slow bosses; Jandice and Rattlegore are paid
check('Crates: every fast dungeon that pays, and the total', len(plan.rows) == 7 and plan.gain == gain and plan.crates == (42 + gain) // 5,
      (len(plan.rows), plan.gain, plan.crates))
check('Crates: the window says it', has('%d crates today' % ((42 + gain) // 5)) and has('+%d' % gain), texts())
check('Crates: no tally, no search box', not has('left today') and not has("Cutthroat's Signet"), texts())
check('click Gear', click('Gear') and has('42 / 75'))

# --- bigger items, other days
# (Update 5) today only: biggest dungeon first, as many as it takes, and their total
lua.execute('RP.C.pick = "Assassin\'s Waistguard"; RP.Fire("RP_CHANGED")')
plan = lua.eval('RP.GearPlan(100)')
rows = [(plan.rows[i].name, plan.rows[i].reals) for i in range(1, len(plan.rows) + 1)]
check('Belt (58 to go): seven runs, most Reals first', has('58 to go') and [r[1] for r in rows] == [11, 10, 10, 8, 7, 7, 6]
      and rows[0][0] == 'Blackrock Depths' and plan.gain == 59 and plan.short == 0, rows)
check('Belt: the window says it and adds it up', has('Belt today in 7 runs') and '+59' in texts(), texts())
vis = lambda: lua.eval('''(function() local out = {} for _, o in ipairs(mock.objects) do
    if o.__kind == "Frame" and o.box and o.name and mock.visible(o) then out[#out + 1] = o.kind .. " " .. o.name.__text end end
    return table.concat(out, "|") end)()''').split('|')
check('Belt: five of the seven show, with a scroll bar', len(vis()) == 5 and vis()[0] == 'plan Blackrock Depths', vis())
wheel = lua.eval('''function(delta) for _, o in ipairs(mock.objects) do
    if o.__scripts.OnMouseWheel and mock.visible(o) then o.__scripts.OnMouseWheel(o, delta) return true end end end''')
wheel(-1); wheel(-1); wheel(-1)
check('Belt: the mouse wheel scrolls on to the rest of the runs', len(vis()) == 5 and vis()[0].startswith('plan ') and vis()[3].startswith('plan ') and vis()[4].startswith('more '), vis())
for _ in range(12):
    wheel(-1)
check('Belt: and stops at the last dungeon', len(vis()) == 5 and vis()[0].startswith('more '), vis())
for _ in range(15):
    wheel(1)
check('Belt: and back to the top', vis()[0] == 'plan Blackrock Depths', vis())
check('Belt: at full height the window is still within 290', f.__h <= 290 and f.__h == 78 + (64 + 5 * 20 + 6 + 8 + 16) + 12, f.__h)
lua.execute('RP.C.pick = "Weakness Analyzer"; RP.Fire("RP_CHANGED")')
check('Trinket (83 to go): today takes every dungeon there is', has('83 to go') and ev('#RP.GearPlan(125).rows') == 12
      and has('Trinket today in 12 runs') and '+84' in texts(), texts())
mock.reals = 0
mock.fire('CURRENCY_DISPLAY_UPDATE', 3469)
check('Trinket from nothing: everything left today, and how far short', ev('#RP.GearPlan(125).rows') == 12
      and ev('RP.GearPlan(125).short') == 41 and has('41 short after today') and '+84' in texts(), texts())
mock.reals = 42
mock.fire('CURRENCY_DISPLAY_UPDATE', 3469)
lua.execute('RP.C.pick = "Cutthroat\'s Signet"; RP.Fire("RP_CHANGED")')
check('Ring (33 to go): four runs', has('Ring today in 4 runs') and '+39' in texts(), texts())
mock.reals = 130
mock.fire('CURRENCY_DISPLAY_UPDATE', 3469)
check('enough Reals: buy it now, and the window shrinks to that', has('You can buy it now.') and has('enough') and f.__h < 190, (f.__h, texts()))
mock.reals = 42
mock.fire('CURRENCY_DISPLAY_UPDATE', 3469)
lua.execute('''for _, d in ipairs(RP.DUNGEONS) do if d.fast then for _, b in ipairs(d.bosses) do RP.C.looted[b.id] = b.reals end end end
RP.C.pick = "Cutthroat's Signet"; RP.Fire("RP_CHANGED")''')
check('nothing fast left today: the slow ones can still do it', has('Ring today in 5 runs') and '+33' in texts(), texts())
lua.execute('for _, d in ipairs(RP.DUNGEONS) do RP.C.marked[d.key] = true end RP.Fire("RP_CHANGED")')
check('nothing left at all today', has('Nothing left today.') and has('0|r of 87 left today'), texts())
lua.execute('RP.C.marked = {}')
check('Crates with nothing left', ev('RP.CratePlan().gain') == 0 and ev('#RP.CratePlan().rows') == 0)

# --- everything fits inside the window, and the window is no taller than what it shows
lua.execute('RP.C.looted = {}; RP.C.marked = {}; RP.C.pick = "Weakness Analyzer"; RP.Fire("RP_CHANGED")')
lowest = lua.eval('''function(text) for _, o in ipairs(mock.objects) do
    if o.__kind == "FontString" and mock.visible(o) and o.__text:find(text, 1, true) then
        local p = o.__points[#o.__points] return -(p[#p]) end end end''')
y = lowest('Trinket today in 11 runs')
check('Gear: the last line sits inside the window', y is not None and 78 + y + 16 <= f.__h <= 290, (y, f.__h))
click('Crates')
y = lowest('crates today')
check('Crates: the last line sits inside the window', y is not None and 78 + y + 16 <= f.__h <= 290, (y, f.__h))
tall = f.__h
lua.execute('RP.C.marked.scholo = true; RP.C.marked.lbrs = true; RP.C.marked.ubrs = true; RP.Fire("RP_CHANGED")')
check('Crates: skipped dungeons stay in the list, saying so', f.__h == tall and texts().count('skipped') == 3 and '3 skipped' in texts()
      and ev('#RP.CratePlan().rows') == 4, (tall, f.__h, texts()))
lua.execute('RP.C.marked = {}; RP.Fire("RP_CHANGED")')
names = [ev('RP.CratePlan().rows[%d].name' % i) for i in range(1, 8)]
check('Crates: most Reals first too', names == ['Scholomance', 'Lower Blackrock Spire', 'Stratholme (Living)', 'Stratholme (Undead)',
      'Upper Blackrock Spire', 'Dire Maul West', 'Dire Maul East'], names)
# --- (Update 6) slow bosses: orange in the boss list, left out of the Crates sums, counted everywhere else
left = lua.eval('function(key, quick) for _, d in ipairs(RP.DUNGEONS) do if d.key == key then return RP.Left(d, quick) end end end')
nslow = lua.eval('(function() local n = 0 for _, d in ipairs(RP.DUNGEONS) do for _, b in ipairs(d.bosses) do if b.slow then n = n + 1 end end end return n end)()')
check('eight bosses are marked slow', nslow == 8, nslow)
check('Scholomance: 13 in all, 12 without Kirtonos', left('scholo') == 13 and left('scholo', True) == 12, (left('scholo'), left('scholo', True)))
check('a dungeon with no slow boss counts the same both ways', left('ubrs') == 6 and left('ubrs', True) == 6)
rows = {ev('RP.CratePlan().rows[%d].name' % i): ev('RP.CratePlan().rows[%d].reals' % i) for i in range(1, 8)}
check('Crates rows leave the slow bosses out', rows == {'Scholomance': 12, 'Lower Blackrock Spire': 9, 'Stratholme (Living)': 7,
      'Stratholme (Undead)': 7, 'Upper Blackrock Spire': 6, 'Dire Maul West': 5, 'Dire Maul East': 4}, rows)
check('Crates: 50 for the day, and the crates follow', ev('RP.CratePlan().gain') == 50 and ev('RP.CratePlan().crates') == (42 + 50) // 5
      and has('+50') and has('%d crates today' % ((42 + 50) // 5)), texts())
row = lua.eval('''function(name) for _, o in ipairs(mock.objects) do
    if o.__kind == "Frame" and o.d and o.d.name == name and o.reals and mock.visible(o) then return o end end end''')
r = row('Scholomance')
check('Crates: the Scholomance row says +12', r is not None and r.reals.__text == '+12', r and r.reals.__text)
enter = r.GetScript(r, 'OnEnter'); enter(r)
tip = {l.left: l for l in lua.eval('GameTooltip.__lines').values()}
k, j = tip.get('Kirtonos the Herald'), tip.get('Jandice Barov')
orange = lambda l: l is not None and l.r > 0.9 and 0.5 < l.g < 0.65 and l.b < 0.3
check('hover: Kirtonos is orange, still +1, with why under him', orange(k) and k.right == '+1' and '   needs Blood of Innocents' in tip, list(tip))
check('hover: an ordinary boss is white, no reason line', j is not None and j.r == 1 and j.g == 1 and j.b == 1 and len(tip) == 1 + 13 + 1 + 1, len(tip))
lua.execute('RP.C.looted[10506] = 1; RP.Fire("RP_CHANGED")')
enter(r)
tip = {l.left: l for l in lua.eval('GameTooltip.__lines').values()}
check('hover: a slow boss already paid just says done', tip['Kirtonos the Herald'].right == 'done' and '   needs Blood of Innocents' not in tip, list(tip))
check('Crates: a paid slow boss changes nothing there', ev('RP.CratePlan().gain') == 50)
lua.execute('RP.C.looted[10506] = nil; RP.Fire("RP_CHANGED")')
check('no errors after hovering', not errors(), errors())
click('Gear')
drop = f.GetScript(f, 'OnDragStop'); drop(f)
check('dragging it keeps it by its top left corner', ev('RP.C.pos.x') == 321 and ev('RP.C.pos.y') == 654)

# --- (Update 10) nothing vanishes from the list; a click opens a dungeon's bosses in a panel beside the window
check('the Today tab is gone', not click('Today') and 'Today' not in texts(), texts())
lua.execute('RP.C.pick = "Cutthroat\'s Signet"; RP.Fire("RP_CHANGED")')
planned = lambda cost: [ev('RP.GearPlan(%d).rows[%d].name' % (cost, i)) for i in range(1, ev('#RP.GearPlan(%d).rows' % cost) + 1)]
listed = lambda tab, cost=75: [(r.name, r.kind, r.n) for r in lua.eval('(RP.Rows("%s", %d))' % (tab, cost)).values()]
tiplines = lambda: [l.left for l in lua.eval('GameTooltip.__lines').values()]
bcell = lua.eval("""function(name) for _, o in ipairs(mock.objects) do
    if o.__kind == "Button" and o.boss and o.boss.name == name and mock.visible(o) then return o end end end""")
labelled = lua.eval("""function(text) for _, o in ipairs(mock.objects) do
    if o.__kind == "Button" and o.label and o.label.__text == text and mock.visible(o) then return o end end end""")


def press(r, button='LeftButton', drag=False):
    r.GetScript(r, 'OnMouseDown')(r, button)
    if drag:
        r.GetScript(r, 'OnDragStart')(r)
        r.GetScript(r, 'OnDragStop')(r)
    r.GetScript(r, 'OnMouseUp')(r, button)


rows = listed('gear')
check('Ring (33 to go): three numbered runs, then every other dungeon, unnumbered', rows[:4] == [('Scholomance', 'plan', 1), ('Blackrock Depths', 'plan', 2),
      ('Lower Blackrock Spire', 'plan', 3), ('Stratholme (Living)', 'more', None)] and len(rows) == 12
      and has('Ring today in 3 runs') and '+34' in texts() and not has('skipped'), rows)
check('the fourth line on screen is a dungeon the item does not need', row('Stratholme (Living)') is not None
      and row('Stratholme (Living)').kind == 'more' and row('Stratholme (Living)').reals.__text == '+8'
      and not row('Stratholme (Living)').box.tick.__shown and '1' not in texts() and '2' not in texts(), texts())
r = row('Blackrock Depths')
r.GetScript(r, 'OnEnter')(r)
check('hover says what a click does', tiplines()[0] == 'Blackrock Depths' and tiplines()[-1] == 'Click to open', tiplines())
press(r, drag=True)
check('dragging a row moves the window and opens nothing', not has('Tick what you already did'), texts())
press(r, 'RightButton')
check('a right click opens nothing', not has('Tick what you already did'), texts())
tall = f.__h
press(r)
panel = bcell('Fineous Darkvire').__parent
check('a click opens the bosses in a panel, and the window stays as it was', 'Blackrock Depths' in texts() and has('+11 left today')
      and has('Tick what you already did') and has('Ring today in 3 runs') and row('Scholomance') is not None
      and f.__h == tall and bcell('Emperor Dagran Thaurissan').reals.__text == '+2', texts())
check('the panel is as tall as its ten bosses and sits on the window\'s right', panel.__w == 214 and panel.__h == 56 + 10 * 19 + 6 + 18 + 10
      and panel.__points[1][1] == 'TOPLEFT' and len([1 for _ in panel.__points.values()]) == 1, (panel.__w, panel.__h, panel.__points[1][1]))
check('nothing is skipped or ticked by opening it', ev('next(RP.C.marked)') is None and ev('next(RP.C.ticked)') is None)
lua.execute('GameTooltip.__lines = {}')
r.GetScript(r, 'OnEnter')(r)
check('with the panel open, hovering a row shows no second boss list', tiplines() == [], tiplines())
inc = bcell('Lord Incendius')
inc.GetScript(inc, 'OnEnter')(inc)
check('a slow boss says why when pointed at', tiplines() == ['Lord Incendius', 'far off the Emperor route'], tiplines())
c = bcell('Fineous Darkvire')
c.Click(c)
check('a click ticks one boss, and the plan beside it follows at once', c.reals.__text == 'done' and has('+10 left today') and ev('RP.C.ticked[9056]') is True
      and planned(75) == ['Scholomance', 'Lower Blackrock Spire', 'Blackrock Depths'] and '+33' in texts() and has('86|r of 87 left today'), texts())
c.Click(c)
check('a second click takes the tick off', c.reals.__text == '+1' and has('+11 left today') and ev('RP.C.ticked[9056]') is None and '+34' in texts(), texts())
c.Click(c)
m = bcell('Magmus'); m.Click(m)
check('two ticked: the dungeon counts for what is left of it', planned(75) == ['Scholomance', 'Lower Blackrock Spire', 'Blackrock Depths', 'Stratholme (Living)']
      and has('Ring today in 4 runs') and '+40' in texts() and row('Blackrock Depths').reals.__text == '+9', texts())
press(row('Blackrock Depths'))
check('clicking the same dungeon again closes the panel', not has('Tick what you already did') and has('Ring today in 4 runs'), texts())
press(row('Blackrock Depths'))
# (Update 14) the box on a dungeon's line: tick it and the whole dungeon is skipped today
bx = row('Blackrock Depths').box
bx.GetScript(bx, 'OnEnter')(bx)
check('the box says what it does', tiplines() == ['Skip this dungeon today'], tiplines())
bx.Click(bx)
check('ticking the box skips the dungeon, and the plan is worked out again', ev('RP.C.marked.brd') is True
      and planned(75) == ['Scholomance', 'Lower Blackrock Spire', 'Stratholme (Living)', 'Stratholme (Undead)']
      and '+38' in texts() and listed('gear')[-1] == ('Blackrock Depths', 'skipped', None) and '1 skipped' in texts(), listed('gear'))
check('the open panel says it is skipped', has('skipped today') and has('Untick it in the list to bring it back')
      and not has('Tick what you already did') and bcell('Fineous Darkvire').reals.__text == 'done' and bcell('Phalanx').reals.__text == '+1', texts())
ph = bcell('Phalanx'); ph.Click(ph)
check('bosses of a skipped dungeon cannot be ticked', ev('RP.C.ticked[9502]') is None)
for _ in range(12):
    wheel(-1)
sb = row('Blackrock Depths')
check('the skipped dungeon is at the end of the list with its box ticked', sb is not None and sb.kind == 'skipped' and sb.reals.__text == 'skipped'
      and sb.box.tick.__shown and row('Scholomance') is None, vis())
sb.box.GetScript(sb.box, 'OnEnter')(sb.box)
check('its box offers to bring it back', tiplines() == ['Skipped today. Click to bring it back.'], tiplines())
sb.box.Click(sb.box)
check('unticking brings it back into the plan, boss ticks kept', ev('next(RP.C.marked)') is None and has('+9 left today')
      and 'Blackrock Depths' in planned(75) and not has('skipped') and ev('RP.C.ticked[9056]') is True, texts())
for _ in range(15):
    wheel(1)
bx = row('Blackrock Depths').box
bx.Click(bx)
sk = labelled('1 skipped')
sk.GetScript(sk, 'OnEnter')(sk)
check('hovering "1 skipped" names it', tiplines() == ['Skipped today', 'Blackrock Depths', 'Click to bring them all back'], tiplines())
check('clicking it brings every skipped dungeon back', click('1 skipped') and ev('next(RP.C.marked)') is None and not has('skipped today')
      and ev('RP.C.ticked[9056]') is True, texts())
check('the x closes the panel', click('x') and not has('Tick what you already did') and bcell('Magmus') is None, texts())
lua.execute('for _, b in ipairs(RP.BY_NPC[10363].dungeon.bosses) do RP.C.ticked[b.id] = true end RP.Fire("RP_CHANGED")')  # all of Upper Blackrock Spire
check('a dungeon with nothing left stays in the list as done', ('Upper Blackrock Spire', 'done', None) in listed('gear')
      and 'Upper Blackrock Spire' not in planned(125), listed('gear'))
click('Crates')
u = row('Upper Blackrock Spire')
check('Crates: the runs, then the done one, each saying what it is', u is not None and u.reals.__text == 'done' and u.kind == 'done'
      and u.box.tick.__shown and [k for _, k, _ in listed('crates')] == ['plan'] * 6 + ['done'] and row('Scholomance').kind == 'plan', listed('crates'))
u.box.Click(u.box)
check('the box of a done dungeon opens its bosses', has('done today') and bcell('General Drakkisath') is not None and ev('next(RP.C.marked)') is None, texts())
click('x')
check('Crates: the window is as tall as its seven lines', f.__h == 78 + (7 * 21 + 6 + 8 + 16) + 12 <= 290, f.__h)
press(u)
ud = bcell('General Drakkisath')
check('a done dungeon opens too, and a tick comes off there', has('done today') and ud.reals.__text == 'done', texts())
ud.Click(ud)
check('unticking brings it back into the plan', has('+3 left today') and [k for _, k, _ in listed('crates')] == ['plan'] * 7, listed('crates'))
check('the panel stays open across tabs', click('Gear') and has('+3 left today') and has('Ring today'), texts())
mock.screen = 800
lua.execute('RP.Fire("RP_CHANGED")')
check('near the screen\'s right edge the panel opens on the left', bcell('The Beast').__parent.__points[1][1] == 'TOPRIGHT', bcell('The Beast').__parent.__points[1][1])
mock.screen = 1920
G.RealPlus_Toggle(); G.RealPlus_Toggle()
check('closing the window closes the panel', not has('Tick what you already did') and has('Ring today'), texts())
lua.execute('RP.C.ticked = {}; RP.C.marked = {}; RP.C.looted[11622] = 1; RP.Fire("RP_CHANGED")')  # Rattlegore: a Real that Real+ saw looted
press(row('Scholomance'))
rt = bcell('Rattlegore')
check('a boss Real+ noted by itself shows as done, and can be unticked as well', rt.reals.__text == 'done' and has('+12 left today'), texts())
rt.Click(rt)
check('unticking it drops the note', ev('RP.C.looted[11622]') is None and rt.reals.__text == '+1' and has('+13 left today'), texts())
click('x')
check('the version is in the title bar', 'v1' in texts(), texts())
check('no errors after ticking and skipping', not errors(), errors())

# --- (Update 8) the game's own instance records
check('nothing listed by the game: nothing borrowed', left('scholo') == 13
      and ev('RP.GameStatus()') == "Game's own records: dungeon locks ending today 0, bosses listed in this dungeon 0, bosses it counts as done 0", ev('RP.GameStatus()'))
lua.execute('''mock.saved = {
    { reset = 3000, locked = true, raid = false, bosses = { { "Kirtonos the Herald", true }, { "Jandice Barov", true }, { "Rattlegore", false } } },
    { reset = 3000, locked = true, raid = true, bosses = { { "Baron Rivendare", true } } },          -- a raid lock: not ours
    { reset = 86400 * 3, locked = true, raid = false, bosses = { { "Timmy the Cruel", true } } },    -- runs past today: says nothing
    { reset = "soon", locked = true, raid = false, bosses = { { "Vectus", true } } },                -- nonsense: ignored
}''')
mock.fire('UPDATE_INSTANCE_INFO')
check('bosses the game lists as killed in a lock ending today are done', left('scholo') == 11 and left('stratlive') == 8 and left('stratdead') == 7
      and has('85|r of 87 left today')
      and ev('RP.GameStatus()') == "Game's own records: dungeon locks ending today 1, bosses listed in this dungeon 0, bosses it counts as done 2", ev('RP.GameStatus()'))
lua.execute('RP.Tick(RP.BY_NPC[10506])')
check('a boss the game has as done cannot be unticked by hand', left('scholo') == 11 and ev('next(RP.C.ticked)') is None)
lua.execute('mock.here = { left = 2000, bosses = { { "Highlord Omokk", true }, { "War Master Voone", false }, { "Somebody Else", true } } }')
asked = mock.asked or 0
mock.fire('PLAYER_ENTERING_WORLD')
check('the lock of the dungeon you are standing in counts too', left('lbrs') == 9 and (mock.asked or 0) == asked + 1
      and ev('RP.GameStatus()') == "Game's own records: dungeon locks ending today 1, bosses listed in this dungeon 3, bosses it counts as done 3", ev('RP.GameStatus()'))
lua.execute('mock.saved = {}; mock.here = nil')
mock.fire('UPDATE_INSTANCE_INFO')
check('when the game stops listing them they count again', left('scholo') == 13 and left('lbrs') == 10 and has('87|r of 87 left today') and not errors(), errors())

# --- (Update 8) the recorder: which hidden flags turn on when a Real lands
mock.run(5)  # let the recorder finish with the Reals looted further up
lua.execute('RP.DB.probe = {}')
check('recorder: nothing yet', ev('RP.ProbeLines(12)[1]').startswith('Recorder: nothing yet'))
lua.execute('mock.flags = { [100] = true, [200] = true }')
mock.fire('PLAYER_ENTERING_WORLD')
mock.loot = lua.eval('{ { real = true, amount = 1, npc = 10433 } }')  # Marduk Blackpool
mock.fire('LOOT_READY')
mock.fire('LOOT_SLOT_CLEARED', 1)
lua.execute('mock.flags[91234] = true')
mock.run(3)
check('recorder: the flag that turned on with the Real is written down', ev('RP.DB.probe[10433].flags[1]') == 91234 and ev('#RP.DB.probe[10433].flags') == 1
      and ev('RP.ProbeLines(12)[1]') == 'Recorder: Marduk Blackpool (10433): 91234+', ev('RP.ProbeLines(12)[1]'))
lua.execute('mock.flags[91234] = nil')
check('recorder: and shown as off once the game clears it', ev('RP.ProbeLines(12)[1]') == 'Recorder: Marduk Blackpool (10433): 91234-', ev('RP.ProbeLines(12)[1]'))
mock.loot = lua.eval('{ { real = true, amount = 1, npc = 10432 } }')  # Vectus, and no flag changes
mock.fire('LOOT_READY')
mock.fire('LOOT_SLOT_CLEARED', 1)
mock.run(3)
check('recorder: a Real with no flag change says so', ev('RP.ProbeLines(12)[1]') == 'Recorder: Vectus (10432): no flag changed', ev('RP.ProbeLines(12)[1]'))
mock.loot = lua.eval('{}')
# --- (Update 9) learning the "paid today" flags and reading the day from them
flagof = lambda boss: (ev('RP.DB.flags[%d] and RP.DB.flags[%d].flag' % (boss, boss)), ev('RP.DB.flags[%d] and RP.DB.flags[%d].daily' % (boss, boss)))
check('a flag outside the Reals\' block teaches nothing', ev('RP.DB.flags[10433]') is None)
check('a Real with no flag change teaches nothing', ev('RP.DB.flags[10432]') is None)
lua.execute('mock.flags = { [100] = true, [200] = true, [83934] = true }')
mock.resetIn = 500


def loot(npc, *flags):
    mock.loot = lua.eval('{ { real = true, amount = 1, npc = %d } }' % npc)
    mock.fire('LOOT_READY')
    mock.fire('LOOT_SLOT_CLEARED', 1)
    for fl in flags:
        lua.execute('mock.flags[%d] = true' % fl)
    mock.run(3)
    mock.loot = lua.eval('{}')


mock.fire('PLAYER_ENTERING_WORLD')
mock.run(6)
loot(11622, 83973)           # Rattlegore: one flag
loot(10503, 83961, 55555)    # Jandice: one flag in the block, and some other quest finishing at the same moment
loot(10505, 83990)           # Malicia: a flag that will turn out not to be daily
check('learned: Rattlegore 83973; for Jandice only the flag inside the block', flagof(11622) == (83973, None) and flagof(10503) == (83961, None)
      and flagof(10505) == (83990, None), (flagof(11622), flagof(10503), flagof(10505)))
check('an untrusted flag marks nothing by itself', ev('RP.FlagPaid(RP.BY_NPC[11622])') is False)
lines = [l for l in lua.eval('RP.FlagLines()').values()]
check('debug lists what is learned, the flags on in the block, and the bosses looted',
      lines[0] == 'Flags learned: 3 (0 trusted)' and lines[1] == '  10503=83961? 10505=83990? 11622=83973?'
      and lines[2] == 'Flags on now, 83900 to 84400: 83934 83961 83973 83990' and lines[3] == 'Flags on now, 96000 to 96500: none'
      and lines[4] == 'Looted today (boss ids): 10432 10433 10503 10505 11622' and len(lines) == 5, lines)
# the reset passes: the game clears the daily flags; 83990 stays on; Marduk's was learned for a reset already gone
lua.execute('mock.flags[83973] = nil; mock.flags[83961] = nil; mock.flags[91234] = nil')
saved = lua.eval('mock.flags')
lua.execute('mock.keep = mock.flags; mock.flags = {}')
mock.fire('PLAYER_ENTERING_WORLD')
mock.run(6)
check('a quest log that has not loaded yet is not taken for flags being off', flagof(11622) == (83973, None), flagof(11622))
lua.execute('mock.flags = mock.keep')
mock.resetIn = 400  # (the fake game's countdown stands still, so the reset is walked through by hand)
lua.execute('RP.CheckReset()')
mock.resetIn = 86400
mock.run(600)
mock.fire('PLAYER_ENTERING_WORLD')
mock.run(6)
check('after the reset: off again means daily and trusted; still on means not daily',
      flagof(11622) == (83973, True) and flagof(10503) == (83961, True) and flagof(10505) == (83990, False) and ev('next(RP.C.looted)') is None, (flagof(11622), flagof(10505)))
check('nothing is on, so nothing is marked', left('scholo') == 13 and has('87|r of 87 left today'), texts())
lua.execute('mock.flags[83973] = true; mock.flags[83990] = true')  # looted with Real+ off, or before it was installed
mock.run(5)
lua.execute('RP.Fire("RP_CHANGED")')
check('a trusted flag that is on marks its boss done, with no note from Real+', left('scholo') == 12 and ev('RP.C.looted[11622]') is None
      and has('86|r of 87 left today') and ev('RP.Paid(RP.BY_NPC[10505])') is False, texts())
lua.execute('RP.Tick(RP.BY_NPC[11622])')
check('a boss the game flags as paid cannot be unticked by hand', left('scholo') == 12 and ev('next(RP.C.ticked)') is None)
lines = [l for l in lua.eval('RP.FlagLines()').values()]
check('debug marks trusted and not-daily flags', lines[0] == 'Flags learned: 3 (2 trusted)' and lines[1] == '  10503=83961* 10505=83990x 11622=83973*', lines)
lua.execute('for flag = 83971, 83983 do mock.flags[flag] = true end')
check('debug writes a run of flags short', lua.eval('RP.FlagLines()')[3] == 'Flags on now, 83900 to 84400: 83934 83971-83983 83990', lua.eval('RP.FlagLines()')[3])
lua.execute('for flag = 83971, 83983 do mock.flags[flag] = nil end mock.flags[83973] = true')
mock.fire('PLAYER_ENTERING_WORLD')  # a loading screen: the recorder takes stock of the flags again
mock.run(6)
loot(9568, 83950, 83951, 83952)          # Wyrmthalak, with three flags of the block turning on at once
probe = [l for l in lua.eval('RP.ProbeLines(12)').values()]
check('several flags of the block at once teach nothing, and debug shows them', ev('RP.DB.flags[9568]') is None
      and 'Recorder: Overlord Wyrmthalak (9568): 83950+ 83951+ 83952+' in probe, probe)
lua.execute('for flag = 83950, 83952 do mock.flags[flag] = nil end RP.C.looted[9568] = nil')
# (Update 15) the dungeons new in WoW Forever have their flags in a second block; other flags turn on beside them
loot(253201, 96198, 100487, 100488)      # Titanosaur, as Jay's recording had it
check('a flag of the second block is learned, the ones far outside both are left alone', flagof(253201) == (96198, None), flagof(253201))
check('debug lists the second block too', lua.eval('RP.FlagLines()')[4] == 'Flags on now, 96000 to 96500: 96198', lua.eval('RP.FlagLines()')[4])
lua.execute('RP.DB.flags[253201] = nil; RP.C.looted[253201] = nil; mock.flags[96198] = nil; mock.flags[100487] = nil; mock.flags[100488] = nil')
# another character: a flag learned there is not judged here, a trusted one is used here
lua.execute('RP.DB.flags[10506] = { flag = 83960, on = mock.now - 90000, reset = mock.now - 3000, char = "Other-Forever" }')
mock.fire('PLAYER_ENTERING_WORLD')
mock.run(6)
check('a flag learned on another character is left for that character to judge', flagof(10506) == (83960, None), flagof(10506))
lua.execute('mock.flags[96203] = true; RP.DB.flags = {}; RP.DB.probe = { [11622] = { name = "Rattlegore", flags = { 83973 }, at = mock.now - 600 }, [10508] = { name = "Ras Frostwhisper", flags = { 83975 }, at = mock.now - 600 }, [261809] = { name = "Nanaya", flags = { 96203, 100486 }, at = mock.now - 600 } }')
mock.resetIn = 80000  # 6400 seconds into the day, so a recording from 600 seconds ago is today's
mock.fire('PLAYER_ENTERING_WORLD')
mock.run(6)
mock.resetIn = 86400
check("what Update 8's recorder wrote today is taken over when the flag is on for this character", flagof(11622) == (83973, None)
      and ev('RP.DB.flags[11622].char') == 'Petco-Forever' and ev('RP.DB.flags[10508]') is None and flagof(261809) == (96203, None), (flagof(11622), flagof(261809)))
lua.execute('mock.flags[96203] = nil')
lua.execute('mock.flags[83973] = nil; mock.flags[83990] = nil; RP.DB.flags = {}; RP.DB.probe = {}')
mock.run(5)
lua.execute('RP.C.looted = {}; RP.Fire("RP_CHANGED")')
check('no errors after learning flags', not errors() and left('scholo') == 13, errors())

lua.execute('RP.C.looted = {}; RP.C.pick = "Weakness Analyzer"; RP.Fire("RP_CHANGED")')
check('no errors after the records and the recorder', not errors(), errors())

# --- (Update 10) the dungeon you are standing in leads the list
inst = lambda name, num: lua.execute('mock.here = { name = "%s", id = %d, left = 0, bosses = {} }' % (name, num))
check('outside: nowhere', ev('RP.HereStatus()') == 'Where: not in a dungeon' and ev('next(RP.Here())') is None, ev('RP.HereStatus()'))
lua.execute('RP.C.pick = "Cutthroat\'s Signet"; for _, b in ipairs(RP.BY_NPC[10506].dungeon.bosses) do RP.C.looted[b.id] = 1 end '
            'RP.C.looted[10506] = nil; RP.C.looted[1853] = nil; RP.Fire("RP_CHANGED")')  # Scholomance: two bosses left
check('Scholomance with 2 left is too small for the plan', planned(75) == ['Blackrock Depths', 'Lower Blackrock Spire', 'Stratholme (Living)', 'Stratholme (Undead)'], planned(75))
inst('Scholomance', 289)
mock.fire('PLAYER_ENTERING_WORLD')
s = row('Scholomance')
check('walk into it and it leads the list, in the plan', ev('RP.HereStatus()') == 'Where: Scholomance (number 289)'
      and planned(75)[0] == 'Scholomance' and s is not None and s.name.__text == 'Scholomance  (here)' and s.kind == 'plan' and s.reals.__text == '+2'
      and has('Ring today in 5 runs'), (ev('RP.HereStatus()'), planned(75), texts()))
lua.execute('RP.C.looted[10506] = 1; RP.C.looted[1853] = 1; RP.Fire("RP_CHANGED")')
s = row('Scholomance')
check('finished there: still on top, saying done, and out of the count', s is not None and s.name.__text == 'Scholomance  (here)' and s.reals.__text == 'done'
      and s.kind == 'done' and listed('gear')[0] == ('Scholomance', 'done', None) and 'Scholomance' not in planned(75), listed('gear'))
lua.execute('mock.here = nil')
mock.fire('PLAYER_ENTERING_WORLD')
lua.execute('RP.C.looted = {}; RP.C.marked.scholo = true; RP.Fire("RP_CHANGED")')
check('skipped and outside: it stays skipped', listed('gear')[-1] == ('Scholomance', 'skipped', None))
inst('Scholomance', 289)
mock.fire('PLAYER_ENTERING_WORLD')
check('walking into a skipped dungeon brings it back', ev('RP.C.marked.scholo') is None and planned(75)[0] == 'Scholomance' and not has('skipped'), texts())
inst('Stratholme', 329)
mock.fire('ZONE_CHANGED_NEW_AREA')
check('Stratholme holds two of ours: both lead until a boss tells which', ev('RP.HereStatus()') == 'Where: Stratholme (Living) / Stratholme (Undead) (number 329)'
      and planned(75)[:2] == ['Stratholme (Living)', 'Stratholme (Undead)'], (ev('RP.HereStatus()'), planned(75)))
loot(10808)  # Timmy the Cruel
check('a boss of the Living side paid: it is the Living side', ev('RP.HereStatus()') == 'Where: Stratholme (Living) (number 329)'
      and planned(75)[0] == 'Stratholme (Living)' and planned(75)[1] != 'Stratholme (Undead)', (ev('RP.HereStatus()'), planned(75)))
lua.execute('mock.here = { name = "Stratholme", id = 329, left = 0, bosses = {}, room = "Elders\' Square" }')
mock.fire('ZONE_CHANGED')
check('the room you stand in tells the two Stratholmes apart', ev('RP.HereStatus()') == 'Where: Stratholme (Undead) (number 329)'
      and planned(75)[0] == 'Stratholme (Undead)', (ev('RP.HereStatus()'), planned(75)))
lua.execute('mock.here = { name = "Blackrock Spire", id = 229, left = 0, bosses = {}, room = "Hall of Binding" }')
mock.fire('PLAYER_ENTERING_WORLD')
check('and the two halves of Blackrock Spire', ev('RP.HereStatus()') == 'Where: Upper Blackrock Spire (number 229)', ev('RP.HereStatus()'))
lua.execute('mock.here.room = "Somewhere Unnamed"')
mock.fire('ZONE_CHANGED_INDOORS')
check('a room not on the list keeps what was known', ev('RP.HereStatus()') == 'Where: Upper Blackrock Spire (number 229)', ev('RP.HereStatus()'))
inst('Fortaleza Fauzanegra', 2974)
mock.fire('PLAYER_ENTERING_WORLD')
check('Blackmaw Hold is known by its number, whatever the language', ev('RP.HereStatus()') == 'Where: Blackmaw Hold (number 2974)', ev('RP.HereStatus()'))
inst('Blackmaw Hold', 2801)
mock.fire('PLAYER_ENTERING_WORLD')
check('a new dungeon is found by its name', ev('RP.HereStatus()') == 'Where: Blackmaw Hold (number 2801)' and ev('RP.DB.instances') is None, ev('RP.HereStatus()'))
loot(247195)  # Withermaw
inst('Bastion Fauzanegra', 2801)
mock.fire('PLAYER_ENTERING_WORLD')
check('and by its number in any language once a boss there was noted', ev('RP.DB.instances[2801]') == 'blackmaw'
      and ev('RP.HereStatus()') == 'Where: Blackmaw Hold (number 2801)', ev('RP.HereStatus()'))
inst('Blackrock Depths', 230)
mock.fire('PLAYER_ENTERING_WORLD')
click('Crates')
check('Crates counts a slow dungeon while you are in it, without its slow bosses', ev('RP.CratePlan().rows[1].name') == 'Blackrock Depths'
      and ev('RP.CratePlan().rows[1].reals') == 9 and row('Blackrock Depths').name.__text == 'Blackrock Depths  (here)', texts())
click('Gear')
inst('The Deadmines', 36)
mock.fire('PLAYER_ENTERING_WORLD')
check('an instance that is not ours changes nothing', ev('RP.HereStatus()') == 'Where: in an instance Real+ does not list (number 36, The Deadmines)'
      and ev('next(RP.Here())') is None and planned(75)[0] == 'Scholomance', (ev('RP.HereStatus()'), planned(75)))
lua.execute('mock.here = nil')
mock.fire('PLAYER_ENTERING_WORLD')
mock.run(6)
lua.execute('RP.C.looted = {}; RP.C.marked = {}; RP.DB.probe = {}; RP.DB.flags = {}; RP.DB.instances = nil; RP.C.pick = "Weakness Analyzer"; RP.Fire("RP_CHANGED")')
check('no errors after walking around', not errors() and ev('RP.HereStatus()') == 'Where: not in a dungeon', errors())

# --- (Update 12) Dungeon Journal's own note of looted Reals counts too
check('without Dungeon Journal: nothing borrowed', ev('RP.JournalStatus()') == 'Dungeon Journal: not found (Real+ uses its own note only)'
      and left('scholo') == 13, ev('RP.JournalStatus()'))
lua.execute('''mock.dj = { ["Kirtonos the Herald"] = true, ["Rattlegore"] = true, ["Grand Crusader Dathrohan"] = true, ["Hazzas"] = true,
    ["Edwin VanCleef"] = true, ["King Gordok"] = true }
ForeverDungeonJournal_NS = {
    ORDER = { "The Deadmines", "Scholomance", "Stratholme: Living", "Sunken Temple", "Dire Maul: North" },
    RealDungeon = function(name) return name ~= "The Deadmines" end,
    RealEntries = function(name)
        if name == "Scholomance" then
            return { { members = { "Kirtonos the Herald" } }, { members = { "Jandice Barov" } }, { members = { "Rattlegore" } } }
        elseif name == "Stratholme: Living" then
            return { { key = "Balnazzar", members = { "Grand Crusader Dathrohan", "Balnazzar" } }, { members = { "Timmy the Cruel" } } }
        elseif name == "Sunken Temple" then
            return { { key = "Morphaz & Hazzas", members = { "Hazzas", "Morphaz" } }, { members = { "Somebody New" } } }
        elseif name == "Dire Maul: North" then
            return { { members = { "King Gordok" }, worth = 3 } }
        end
        return { { members = { "Edwin VanCleef" } } }
    end,
    RealLooted = function(dungeon, boss) return mock.dj[boss] == true end,
}''')
check('the bosses the journal has as looted today are done, pairs and other names included',
      ev('RP.JournalStatus()') == 'Dungeon Journal: found, it has 5 bosses as looted today' and left('scholo') == 11
      and left('stratlive') == 7 and left('st') == 5 and left('dmnorth') == 0 and ev('next(RP.C.looted)') is None, ev('RP.JournalStatus()'))
lua.execute('RP.Fire("RP_CHANGED")')
check('and the window counts them', has('80|r of 87 left today'), texts())
lua.execute('RP.C.looted[10506] = 1')
only = [l for l in lua.eval('RP.FlagLines()').values()][-1]
check('debug names the bosses only the journal has', only == 'Only Dungeon Journal has (boss ids): 5719 10812 11501 11622', only)
lua.execute('RP.C.looted[10506] = nil')
lua.execute('RP.Tick(RP.BY_NPC[10506])')
check('a boss the journal has as done cannot be unticked by hand', left('scholo') == 11 and ev('next(RP.C.ticked)') is None)
lua.execute('mock.dj["Jandice Barov"] = true')
check('it is asked again only every few seconds', left('scholo') == 11)
mock.run(6)
check('and then sees what changed', left('scholo') == 10)
lua.execute('ForeverDungeonJournal_NS.RealEntries = function() error("changed in a later version") end')
check('a journal that answers differently is ignored quietly', ev('RP.JournalStatus()') == 'Dungeon Journal: found, it has 0 bosses as looted today'
      and left('scholo') == 13 and not errors(), (ev('RP.JournalStatus()'), errors()))
lua.execute('ForeverDungeonJournal_NS = { RealLooted = true }')
check('an older journal without Real tracking counts as not found', ev('RP.JournalStatus()').startswith('Dungeon Journal: not found'))
lua.execute('ForeverDungeonJournal_NS = nil; mock.dj = nil')
check('gone again: nothing borrowed', ev('RP.JournalStatus()').startswith('Dungeon Journal: not found') and left('scholo') == 13 and not errors(), errors())
lua.execute('RP.Fire("RP_CHANGED")')

# --- (Update 4) Nova Instance Tracker's own note counts too
check('without Nova: nothing borrowed', ev('RP.NovaStatus()').startswith('Nova Instance Tracker: not found'))
lua.execute('''NIT = { data = { myChars = { Petco = { bossKills = {
    [10506] = { looted = { [226404] = true }, resetTime = mock.now + 5000 },   -- Kirtonos, by NPC id
    [2804]  = { looted = { [3469] = true }, resetTime = mock.now + 5000 },     -- Jandice, by encounter id
    [11622] = { looted = { [226404] = true }, resetTime = mock.now - 10 },     -- Rattlegore: yesterday's, expired
    [10503] = { resetTime = mock.now + 5000 },                                 -- killed, not looted
} } } } }; RP.Fire("RP_CHANGED")''')
check('Nova: two bosses looted today are counted, an expired one and an unlooted one are not',
      left('scholo') == 11 and has('85|r of 87 left today')
      and ev('RP.NovaStatus()') == 'Nova Instance Tracker: found, it has 2 bosses as looted today', (texts(), ev('RP.NovaStatus()')))
lua.execute('NIT = { data = "broken" }; RP.Fire("RP_CHANGED")')
check('Nova: data in an unknown shape is ignored quietly', has('87|r of 87 left today') and not errors(), errors())
lua.execute('NIT = nil; RP.Fire("RP_CHANGED")')
check('click Gear again', click('Gear') and has('Trinket today in 11 runs'))
click('Crates')
y = lowest('crates today')
check('Crates: the last line sits inside the window', y is not None and y + 16 <= 202, y)
click('Gear')

# --- the daily reset
lua.execute('RP.C.looted = {}; RP.C.looted[10506] = 1; RP.C.marked.brd = true; RP.Fire("RP_CHANGED")')
lua.execute('RP.C.ticked[10503] = true; RP.Fire("RP_CHANGED")')
check('before the reset: one skipped, one ticked', '1 skipped' in texts() and ev('RP.C.ticked[10503]') is True, texts())
mock.resetIn = 100
lua.execute('RP.CheckReset()')
mock.resetIn = 86400
mock.run(110)
check('the daily reset wipes the note, the skips and the ticks', ev('next(RP.C.looted)') is None and ev('next(RP.C.marked)') is None
      and ev('next(RP.C.ticked)') is None and not has('skipped') and has('87|r of 87 left today'), texts())

# --- Pix
mock.merchant = lua.eval('{ { name = "Cutthroat\'s Signet", cost = 80 }, { name = "Recipe: Flask of the Titans", cost = 50 }, { name = "Damaged Undermine Supply Crate", cost = 5 } }')
mock.fire('MERCHANT_SHOW')
check('Pix: his price replaces the built-in one', ev('RP.FindItem("Cutthroat\'s Signet").cost') == 80)
check('Pix: something new becomes searchable, the crate does not',
      ev('#RP.Search("flask")') == 1 and ev('#RP.Search("crate")') == 0)

# --- other classes, saved data, closing
mock['class'] = 'DRUID'
belts = lua.eval('(function() local r, out = RP.Search("belt"), {} for i = 1, 3 do out[i] = r[i].name end return table.concat(out, "|") end)()')
check('your class first in search', ev('RP.Search("")[1].mine') is True
      and sorted(belts.split('|')) == ["Caretaker's Cord", 'Elunite Cord', "Shifter's Belt"], belts)
lua.execute('RP.C.tab = "today"')  # saved by a version that still had the Today tab
mock.fire('PLAYER_LOGIN')
check('a saved Today tab opens Gear', ev('RP.C.tab') == 'gear', ev('RP.C.tab'))
check('saved data survives a second login', ev('RP.C.pick') == 'Weakness Analyzer' and ev('RP.DB.vendor["Cutthroat\'s Signet"].cost') == 80)
G.RealPlus_Toggle()
check('toggle closes it', not f.IsShown(f))
G.RealPlus_Toggle()

# --- /realplus debug, and the errors it keeps
lua.execute('RP.Guard(function() error("kaboom") end)()')
check('a failing script is kept for /realplus debug', len(errors()) == 1 and 'kaboom' in ev('RP.DB.errors[1]'), errors())
lua.execute('mock.errors = {}')
G.SlashCmdList.REALPLUS('debug')
check('/realplus debug runs', not errors(), errors())
t0 = time.time()
lua.execute('for i = 1, 200 do RP.Search("cuthroat signt") end')
ms = (time.time() - t0) * 1000 / 200
check('a search takes under 2 ms (%.3f ms)' % ms, ms < 2.0)

# --- speed: a redraw is a handful of sums
t0 = time.time()
lua.execute('for i = 1, 300 do RP.Fire("RP_CHANGED") end')
ms = (time.time() - t0) * 1000 / 300
check('a redraw takes under 1 ms (%.3f ms)' % ms, ms < 1.0)

# --- lint: no global written by accident, none read that the game doesn't have
allowed_unknown = {'issecretvalue', 'GetAddOnMetadata', 'GetItemCount', 'C_MerchantFrame', 'RealPlusDB', 'NIT', 'ForeverDungeonJournal_NS'}
unknown = sorted(k for k in mock.unknown.keys() if k not in allowed_unknown)
check('reads no global the game lacks', not unknown, unknown)
ours = {'RealPlusDB', 'RealPlus_Toggle', 'SLASH_REALPLUS1', 'RealPlusFrame', 'RealPlusMinimapButton', 'NIT', 'ForeverDungeonJournal_NS'}
leaked = lua.eval('''(function() local out = {} for k in pairs(_G) do if not mock.base[k] then out[#out + 1] = k end end return table.concat(out, " ") end)()''')
leaked = sorted(k for k in leaked.split() if k not in ours and k != 'RP')
check('writes no global but its own', not leaked, leaked)
check('no errors at all', not errors(), errors())

print('ALL GOOD' if not fails else 'SOMETHING FAILED: %d' % len(fails))
sys.exit(1 if fails else 0)
