-- ╔══════════════════════════════════════════════════════════════╗
-- ║  topbar-geometry.lua                                         ║
-- ║  Purpose: Gate for the Top Bar's pure geometry: shape, fit,  ║
-- ║           drops, order moves and the clock width rule.       ║
-- ║           Loads the SHIPPED code, never a copy.              ║
-- ╚══════════════════════════════════════════════════════════════╝
--
-- Run from the repo root:
--   lua dev/tests/topbar-geometry.lua

local failures = 0
local checks = 0

local function check(ok, label, detail)
    checks = checks + 1
    if not ok then
        failures = failures + 1
        print("FAIL  " .. label .. (detail and ("  [" .. tostring(detail) .. "]") or ""))
    end
end

local function eq(actual, expected, label)
    check(actual == expected, label, "got " .. tostring(actual) .. ", wanted " .. tostring(expected))
end

local function near(actual, expected, label)
    check(type(actual) == "number" and math.abs(actual - expected) < 1e-6, label,
        "got " .. tostring(actual) .. ", wanted " .. tostring(expected))
end

local function join(t)
    if type(t) ~= "table" then return tostring(t) end
    return "{" .. table.concat(t, ",") .. "}"
end

local function same(actual, expected, label)
    local ok = type(actual) == "table" and #actual == #expected
    if ok then
        for i = 1, #expected do
            if actual[i] ~= expected[i] then ok = false end
        end
    end
    check(ok, label, "got " .. join(actual) .. ", wanted " .. join(expected))
end

local ns = {}
local chunk, err = loadfile("KitnUI_EUI/TopBar/Geometry.lua")
if not chunk then
    print("FAIL  could not load KitnUI_EUI/TopBar/Geometry.lua: " .. tostring(err))
    os.exit(1)
end
chunk("KitnUI_EUI", ns)
local G = ns.TopBar and ns.TopBar.Geometry
if not G then
    print("FAIL  Geometry.lua did not publish ns.TopBar.Geometry")
    os.exit(1)
end

local function ids(prefix, n)
    local t = {}
    for i = 1, n do t[i] = prefix .. i end
    return t
end

-- Constants the bar, the preview and the readouts share.
eq(G.PAD, 8, "the bar's outer cushion")
eq(G.BTN_PAD, 8, "the button footprint")
eq(G.CLOCK_PAD, 6, "the clock padding")
eq(G.BADGE_SIZE, 10, "the badge size")
eq(G.DRAG_THRESHOLD, 3, "the drag threshold")
eq(#G.TIME_GLYPHS, 13, "thirteen clock glyphs")

-- Defaults: icon 20, spacing 14, six left, twelve right, a measured clock.
local g1 = G.Bar({ iconSize = 20, spacing = 14, left = ids("L", 6), right = ids("R", 12),
    centre = { { id = "clock", w = 86, h = 34 } } })
eq(g1.size, 28, "defaults: a button is the icon plus its footprint")
eq(g1.gap, 14, "defaults: a gap either side of the clock")
eq(g1.H, 34, "defaults: the clock sets the height")
eq(g1.half, 57, "defaults: half the center plus a gap")
eq(g1.lw, 238, "defaults: the left span")
eq(g1.rw, 490, "defaults: the right span")
eq(g1.reach, 547, "defaults: the wider side's reach")
eq(g1.fpsY, 36, "defaults: the readout two below the bar")
eq(g1.panels.left.x, -295, "defaults: the left panel ends one gap left of the clock")
eq(g1.panels.left.y, 3, "defaults: the sides centered on the clock")
eq(g1.panels.centre.x, -43, "defaults: the center on the center line")
eq(g1.panels.centre.h, 34, "defaults: the center as tall as the clock")
eq(g1.panels.right.x, 57, "defaults: the right panel one gap right of the clock")
eq(g1.slots.L1.x, -295, "defaults: the first left icon")
eq(g1.slots.L6.x, -85, "defaults: the sixth left icon")
eq(g1.slots.L6.x + g1.slots.L6.w, -57, "defaults: the left side ends at -half")
eq(g1.slots.R12.x + g1.slots.R12.w, 547, "defaults: the right side ends at the reach")
eq(g1.slots.R3.rank, 3, "defaults: ranks count from the center outward on the right")
eq(g1.slots.clock.x, -43, "defaults: the clock slot")
eq(g1.slots.clock.y, 0, "defaults: the clock fills the center's height")
eq(g1.divider, false, "defaults: no divider with a clock")

-- Clock off: the center collapses to one spacing with no gaps.
local g2 = G.Bar({ iconSize = 20, spacing = 14, left = ids("L", 6), right = ids("R", 12), centre = {} })
eq(g2.cw, 14, "clock off: the center is one spacing")
eq(g2.gap, 0, "clock off: no gaps")
eq(g2.divider, true, "clock off: the divider shows")
eq(g2.H, 28, "clock off: the height is a button")
eq(g2.panels.left.x + g2.panels.left.w, -7, "clock off: the left side ends at -spacing/2")
eq(g2.reach, 497, "clock off: the reach")

-- An empty side is one unit wide; the reach comes from the other side.
local g3 = G.Bar({ iconSize = 20, spacing = 14, left = {}, right = ids("R", 4),
    centre = { { id = "clock", w = 86, h = 34 } } })
eq(g3.lw, 1, "empty side: one unit wide")
eq(g3.panels.left.x, -58, "empty side: still hung off the center")
eq(g3.reach, 211, "empty side: the reach is the other side's")

-- A small clock with large icons: no panel is shorter than a button.
local g4 = G.Bar({ iconSize = 32, spacing = 14, left = ids("L", 2), right = ids("R", 2),
    centre = { { id = "clock", w = 40, h = 16 } } })
eq(g4.panels.centre.h, 40, "small clock: the center is a button tall")
eq(g4.panels.left.y, 0, "small clock: the sides level with the center")
eq(g4.slots.clock.y, 12, "small clock: the clock centered in its panel")

-- A large clock with small icons: the sides center on the clock.
local g5 = G.Bar({ iconSize = 12, spacing = 14, left = ids("L", 2), right = ids("R", 2),
    centre = { { id = "clock", w = 120, h = 45 } } })
eq(g5.H, 45, "large clock: the clock sets the height")
eq(g5.panels.left.y, 12.5, "large clock: the sides centered")

-- Fit: never above 1, no floor.
local narrow = G.Bar({ iconSize = 22, spacing = 4, left = ids("L", 5), right = ids("R", 4),
    centre = { { id = "clock", w = 120, h = 30 } } })
eq(G.Fit(narrow, 915), 1, "fit: a nine-icon bar shows at full size")
local worst = G.Bar({ iconSize = 32, spacing = 30, left = ids("L", 18), right = {}, centre = {} })
near(G.Fit(worst, 915), 915 / 2490, "fit: the worst case the sliders allow")
near(G.Fit(worst, 10), 10 / 2490, "fit: no lower clamp")

-- DropTarget on the defaults: band [-11, 45], center band [-50, 50), outer 554.
local side, k = G.DropTarget(g1, -200, 17, "R2")
eq(side, "left", "drop: left of the center")
eq(k, 3, "drop: after the two icons whose centers it passed")
eq((G.DropTarget(g1, 0, 17, "R2")), nil, "drop: the clock's place refuses")
side, k = G.DropTarget(g1, -52, 17, "R2")
eq(side, "left", "drop: just left of the center band")
eq(k, 7, "drop: after the last left icon")
side, k = G.DropTarget(g1, 52, 17, "L2")
eq(side, "right", "drop: just right of the center band")
eq(k, 1, "drop: before the first right icon")
eq((G.DropTarget(g1, -560, 17, "R2")), nil, "drop: beyond the reach refuses")
eq((G.DropTarget(g1, -550, 17, "R2")), "left", "drop: inside the reach")
eq((G.DropTarget(g1, -200, 50, "R2")), nil, "drop: below the row refuses")
eq((G.DropTarget(g1, -200, -12, "R2")), nil, "drop: above the row refuses")
eq((G.DropTarget(g1, -200, -11, "R2")), "left", "drop: the top of the band")
side, k = G.DropTarget(g1, -197, 17, "L3")
eq(side, "left", "drop: over its own place")
eq(k, 3, "drop: its own rank, a no-op")
eq((G.DropTarget(g2, 0, 10, "L1")), "right", "drop: clock off, no center band")
eq((G.DropTarget(g2, -0.5, 10, "R1")), "left", "drop: clock off, the left half")
side, k = G.DropTarget(g3, -100, 17, "R1")
eq(side, "left", "drop: an empty side takes a drop")
eq(k, 1, "drop: first on an empty side")
eq((G.DropTarget(g3, -215, 17, "R1")), "left", "drop: an empty side reaches the other side's reach")

-- Parting: rank among the side's other icons.
local part = G.Parting(g1, "R2", "left", 3)
eq(part.L2, -6, "part: before the insert point moves left")
eq(part.L3, 6, "part: after it moves right")
eq(part.R1, nil, "part: only the target side moves")
part = G.Parting(g1, "L2", "left", 1)
eq(part.L1, 6, "part: within a side, everything after k moves right")
eq(part.L2, nil, "part: never the dragged icon")

-- InsertX.
eq(G.InsertX(g1, "R2", "left", 3), -218, "insert: between the second and third icons")
eq(G.InsertX(g1, "R2", "left", 1), -302, "insert: before the first")
eq(G.InsertX(g1, "R2", "left", 7), -50, "insert: after the last")
eq(G.InsertX(g3, "R1", "left", 1), -71, "insert: an empty side")

-- Zone.
local zx, zw = G.Zone(g3, "left")
eq(zx, -211, "zone: out to the reach")
eq(zw, 154, "zone: from the inner edge")
zx = G.Zone(g3, "right")
eq(zx, 57, "zone: the right side starts at +half")

-- Move. "h" is hidden; it keeps its stored slot.
local hidden = { h = true }
local function visible(id) return not hidden[id] end
local order = { left = { "a", "h", "b", "c" }, right = { "x", "y" } }
local l, r, off = G.Move(order, visible, "a", "left", "left", 2)
same(l, { "b", "h", "a", "c" }, "move: a same-side reorder keeps a hidden id in place")
same(r, { "x", "y" }, "move: the other side unchanged")
eq(off, nil, "move: nothing switched")
l, r, off = G.Move(order, visible, "a", "left", "left", 1)
check(l == nil and r == nil and off == nil, "move: its own place is a no-op")
local calls = 0
local function flips(id)
    calls = calls + 1
    if id == "h" then return calls > 4 end
    return true
end
l, r, off = G.Move(order, flips, "a", "left", "left", 2)
check(l == nil and r == nil and off == nil, "move: a visible count that changes mid-move is refused")
l, r, off = G.Move(order, visible, "b", "left", "right", 2)
same(l, { "a", "h", "c" }, "move across: out of the source")
same(r, { "x", "b", "y" }, "move across: into the target at k")
eq(off, nil, "move across: nothing switched")
l, r, off = G.Move(order, visible, "h", "off", "right", 1)
same(l, { "a", "b", "c" }, "move from off: out of its old side")
same(r, { "h", "x", "y" }, "move from off: in at k")
eq(off, false, "move from off: switched on")
l, r, off = G.Move(order, visible, "a", "left", "off")
check(l == nil and r == nil, "move to off: the order unchanged")
eq(off, true, "move to off: switched off")
l, r, off = G.Move(order, visible, "h", "off", "off")
check(l == nil and r == nil and off == nil, "move off to off: nothing")
l, r, off = G.Move(order, visible, "z", "off", "left", 99)
same(l, { "a", "h", "b", "c", "z" }, "move: an id in neither side is appended")
same(r, { "x", "y" }, "move: the other side keeps its order")
eq(off, false, "move: and switched on")
same(order.left, { "a", "h", "b", "c" }, "move: the stored arrays are never written in place")

-- WidestTime from synthetic widths.
local function widths(over)
    local w = { [":"] = 4, [" AM"] = 30, [" PM"] = 30 }
    for d = 0, 9 do w[tostring(d)] = 10 end
    for key, v in pairs(over or {}) do w[key] = v end
    return w
end
local text, width = G.WidestTime(widths(), 20, true)
eq(text, "00:00", "time: equal digits keep the first candidate")
eq(width, 44, "time: equal digits, the width")
text, width = G.WidestTime(widths(), 20, false)
eq(text, "10:00 AM", "time: a two-digit hour beats a one-digit one")
eq(width, 74, "time: 12-hour width")
local expressway = widths({ ["9"] = 12, ["5"] = 11, ["1"] = 8, ["2"] = 8, ["3"] = 8, ["4"] = 8,
    ["6"] = 8, ["7"] = 8, ["8"] = 8, [" PM"] = 28 })
text, width = G.WidestTime(expressway, 20, true)
eq(text, "09:59", "time: Expressway-like 24-hour")
eq(width, 49, "time: Expressway-like 24-hour width")
text, width = G.WidestTime(expressway, 20, false)
eq(text, "10:59 AM", "time: Expressway-like 12-hour")
eq(width, 75, "time: Expressway-like 12-hour width")
local twos = widths({ ["0"] = 8, ["1"] = 8, ["2"] = 12, ["3"] = 8, ["4"] = 8, ["5"] = 8,
    ["6"] = 8, ["7"] = 8, ["8"] = 8, ["9"] = 8, [" AM"] = 28 })
text, width = G.WidestTime(twos, 16, true)
eq(text, "22:22", "time: 2 widest, 24-hour")
eq(width, 52, "time: 2 widest, 24-hour width")
text, width = G.WidestTime(twos, 16, false)
eq(text, "12:22 PM", "time: 2 widest, 12-hour stops at 12")
eq(width, 78, "time: 2 widest, 12-hour width")
text, width = G.WidestTime(widths(), 18, true)
eq(text, "00:00", "time: an overhead leaves the face unchanged")
eq(width, 36, "time: the per-string overhead is paid once")
text, width = G.WidestTime(widths(), 25, true)
eq(text, "00:00", "time: a negative overhead leaves the face unchanged")
eq(width, 44, "time: the overhead is never below 0")

-- FpsHome: the readout's default spot, a linked readout 1 under, and each
-- tolerance at and past its edge. y grows upward, as in the game.
eq(G.FpsHome(0, 100, 0, 98), true, "fps home: the default spot, 2 under the bar")
eq(G.FpsHome(500, 100, 500, 99), true, "fps home: a readout 1 under, centered")
eq(G.FpsHome(0, 100, 2, 96), true, "fps home: both tolerances at their edge")
eq(G.FpsHome(0, 100, 0, 95), false, "fps home: 5 under the bar is away")
eq(G.FpsHome(0, 100, 0, 105), false, "fps home: 5 over the bar's bottom is away")
eq(G.FpsHome(0, 100, -2.5, 98), false, "fps home: off center is away")

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
