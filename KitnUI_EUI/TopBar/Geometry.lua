-- ╔══════════════════════════════════════════════════════════════╗
-- ║  KitnUI_EUI/TopBar/Geometry.lua                              ║
-- ║  Purpose: The Top Bar's shape as plain arithmetic: panels,   ║
-- ║           slots, fit, drops, order moves and the clock       ║
-- ║           width. No WoW call, so the headless tests load it. ║
-- ╚══════════════════════════════════════════════════════════════╝

local _, ns = ... ---@type string, KitnUINS

if ns.EUI_INERT then return end

ns.TopBar = ns.TopBar or {}

local G = {}
ns.TopBar.Geometry = G

local floor, max, abs = math.floor, math.max, math.abs

-- Outer cushion of the bar frame, and the button footprint around an icon.
G.PAD = 8
G.BTN_PAD = 8
-- Clock button padding: this much each side, half of it in height.
G.CLOCK_PAD = 6
G.BADGE_SIZE = 10
-- The center divider's inset from the panel ends, and its share of the
-- accent's alpha.
G.DIVIDER_INSET = 2
G.DIVIDER_DIM = 0.35
G.PANEL_R, G.PANEL_G, G.PANEL_B = 0.03, 0.03, 0.04
-- Pixels a press must travel before it is a drag rather than a click.
G.DRAG_THRESHOLD = 3
-- How far neighbors part around an insert point, as a share of one step.
G.NUDGE_SHARE = 0.15
-- How far the FPS readout's top may sit from the bar's bottom, and its center
-- from the bar's center, and still be at home under the bar. Its default
-- spot is 2 under and centered.
G.FPS_HOME_GAP = 4
G.FPS_HOME_DX = 2

-- Every string a clock face is built from, measured one at a time.
G.TIME_GLYPHS = { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", ":", " AM", " PM" }

local function Span(n, size, sp)
    if n <= 0 then return 0 end
    return n * size + (n - 1) * sp
end

-- x runs from the bar's center line, negative to the left; y runs down from
-- the bar's top. No panel is shorter than a button, an empty side is one unit
-- wide, and an empty center collapses to one spacing with no gaps.
function G.Bar(spec)
    local size = spec.iconSize + G.BTN_PAD
    local sp = spec.spacing
    local left, right, centre = spec.left or {}, spec.right or {}, spec.centre or {}

    local cw, ch = 0, size
    for i, item in ipairs(centre) do
        if i > 1 then cw = cw + sp end
        cw = cw + item.w
        if item.h > ch then ch = item.h end
    end
    local collapsed = #centre == 0
    local gap = sp
    if collapsed then cw, gap = sp, 0 end

    local lw = max(1, Span(#left, size, sp))
    local rw = max(1, Span(#right, size, sp))
    local half = cw / 2 + gap
    local sideY = (ch - size) / 2

    local g = {
        size = size, sp = sp, cw = cw, ch = ch, H = ch, gap = gap, half = half,
        lw = lw, rw = rw, collapsed = collapsed, divider = collapsed,
        reach = half + max(lw, rw),
        fpsY = ch + 2,
        panels = {
            left   = { x = -half - lw, y = sideY, w = lw, h = size },
            centre = { x = -cw / 2,    y = 0,     w = cw, h = ch },
            right  = { x = half,       y = sideY, w = rw, h = size },
        },
        slots = {},
        sides = { left = {}, right = {} },
    }
    for _, side in ipairs({ "left", "right" }) do
        local list = side == "left" and left or right
        local x0 = g.panels[side].x
        for rank, id in ipairs(list) do
            g.sides[side][rank] = id
            g.slots[id] = { side = side, rank = rank, x = x0 + (rank - 1) * (size + sp),
                y = sideY, w = size, h = size }
        end
    end
    local x = -cw / 2
    for rank, item in ipairs(centre) do
        g.slots[item.id] = { side = "centre", rank = rank, x = x, y = (ch - item.h) / 2,
            w = item.w, h = item.h }
        x = x + item.w + sp
    end
    return g
end

function G.Fit(g, availW)
    if not (availW and availW > 0) then return 1 end
    local scale = availW / (2 * g.reach)
    if scale > 1 then return 1 end
    return scale
end

-- A side's drop zone, from its inner edge out to the wider reach and at least
-- one button wide.
function G.Zone(g, side)
    local outer = max(g.reach, g.half + g.size)
    local w = outer - g.half
    if side == "left" then return -outer, w end
    return g.half, w
end

-- Returns side, k, where k is the place among the side's icons other than the
-- dragged one, or nil. The center band, the space beyond the reach and
-- anything outside the row's band refuse.
function G.DropTarget(g, x, y, dragId)
    local top = g.panels.left.y
    if y < top - g.size * 0.5 or y > top + g.size * 1.5 then return nil end
    local inner = g.half - g.sp / 2
    if x >= -inner and x < inner then return nil end
    local outer = max(g.reach, g.half + g.size) + g.sp / 2
    if x < -outer or x > outer then return nil end
    local side = x < 0 and "left" or "right"
    local k = 1
    for _, id in ipairs(g.sides[side]) do
        if id ~= dragId then
            local s = g.slots[id]
            if s.x + s.w / 2 < x then k = k + 1 end
        end
    end
    return side, k
end

function G.Parting(g, dragId, side, k)
    local out, n = {}, 0
    local nudge = floor((g.size + g.sp) * G.NUDGE_SHARE)
    for _, id in ipairs(g.sides[side] or {}) do
        if id ~= dragId then
            n = n + 1
            if n < k then out[id] = -nudge else out[id] = nudge end
        end
    end
    return out
end

function G.InsertX(g, dragId, side, k)
    local others = {}
    for _, id in ipairs(g.sides[side] or {}) do
        if id ~= dragId then others[#others + 1] = g.slots[id] end
    end
    if #others == 0 then
        local x = g.half + g.size / 2
        if side == "left" then return -x end
        return x
    end
    if k <= 1 then return others[1].x - g.sp / 2 end
    if k > #others then
        local last = others[#others]
        return last.x + last.w + g.sp / 2
    end
    local before = others[k - 1]
    return (before.x + before.w + others[k].x) / 2
end

local function RemoveId(arr, id)
    local out = {}
    for i = 1, #arr do
        if arr[i] ~= id then out[#out + 1] = arr[i] end
    end
    return out
end

-- Inserts id so it becomes the k-th visible entry; past the last, it appends.
local function InsertAtVisible(arr, id, k, visible)
    local out, seen, placed = {}, 0, false
    for i = 1, #arr do
        if visible(arr[i]) then
            seen = seen + 1
            if seen == k and not placed then
                out[#out + 1] = id
                placed = true
            end
        end
        out[#out + 1] = arr[i]
    end
    if not placed then out[#out + 1] = id end
    return out
end

-- Folds a reordered visible sequence back into the stored array, hidden ids
-- in their slots. A visible count that no longer matches is refused: the fold
-- would duplicate one id and drop another.
local function SpliceWithin(stored, newVisible, visible)
    local nVis = 0
    for i = 1, #stored do
        if visible(stored[i]) then nVis = nVis + 1 end
    end
    if nVis ~= #newVisible then return nil end
    local out, n = {}, 0
    for i = 1, #stored do
        if visible(stored[i]) then
            n = n + 1
            out[i] = newVisible[n]
        else
            out[i] = stored[i]
        end
    end
    return out
end

-- Returns newLeft, newRight, off. The arrays are nil when the order does not
-- change; off is true, false or nil. All three nil writes nothing.
function G.Move(order, visible, id, from, to, k)
    if to == "off" then
        if from == "off" then return nil end
        return nil, nil, true
    end
    if to ~= "left" and to ~= "right" then return nil end
    k = k or 1
    if from == "off" then
        local l, r = RemoveId(order.left, id), RemoveId(order.right, id)
        if to == "left" then l = InsertAtVisible(l, id, k, visible)
        else r = InsertAtVisible(r, id, k, visible) end
        return l, r, false
    end
    if from == to then
        local stored, vis, at = order[from], {}, nil
        for i = 1, #stored do
            if visible(stored[i]) then
                vis[#vis + 1] = stored[i]
                if stored[i] == id then at = #vis end
            end
        end
        if not at then return nil end
        table.remove(vis, at)
        if k < 1 then k = 1 end
        if k > #vis + 1 then k = #vis + 1 end
        if k == at then return nil end
        table.insert(vis, k, id)
        local folded = SpliceWithin(stored, vis, visible)
        if not folded then return nil end
        if from == "left" then return folded, order.right, nil end
        return order.left, folded, nil
    end
    local src = RemoveId(order[from], id)
    local dst = InsertAtVisible(RemoveId(order[to], id), id, k, visible)
    if from == "left" then return src, dst, nil end
    return dst, src, nil
end

local function WidestDigit(adv, lo, hi)
    local best, bestW
    for d = lo, hi do
        local c = tostring(d)
        if not bestW or adv[c] > bestW then best, bestW = c, adv[c] end
    end
    return best, bestW
end

-- widths: each TIME_GLYPHS string measured alone; pair: "00" measured. The
-- overhead a string pays once (outline, side bearing) is taken off every
-- glyph and added back once. Returns the widest face and its width.
function G.WidestTime(widths, pair, use24h)
    local over = max(0, 2 * widths["0"] - pair)
    local adv = {}
    for _, glyph in ipairs(G.TIME_GLYPHS) do adv[glyph] = widths[glyph] - over end

    local lo, hi = 0, 23
    if not use24h then lo, hi = 1, 12 end
    local hour, hourW
    for h = lo, hi do
        local s = use24h and string.format("%02d", h) or tostring(h)
        local w = 0
        for i = 1, #s do w = w + adv[s:sub(i, i)] end
        if not hourW or w > hourW then hour, hourW = s, w end
    end
    local tens, tensW = WidestDigit(adv, 0, 5)
    local units, unitsW = WidestDigit(adv, 0, 9)
    local text = hour .. ":" .. tens .. units
    local width = hourW + adv[":"] + tensW + unitsW
    if not use24h then
        if adv[" AM"] >= adv[" PM"] then
            text, width = text .. " AM", width + adv[" AM"]
        else
            text, width = text .. " PM", width + adv[" PM"]
        end
    end
    return text, width + over
end

-- True when the FPS readout sits at home under the bar: its top within
-- FPS_HOME_GAP of the bar's bottom and its center within FPS_HOME_DX of the
-- bar's center. Where it sits decides, not what it is linked to.
function G.FpsHome(barCX, barBottom, sysCX, sysTop)
    return abs(sysTop - barBottom) <= G.FPS_HOME_GAP
        and abs(sysCX - barCX) <= G.FPS_HOME_DX
end
