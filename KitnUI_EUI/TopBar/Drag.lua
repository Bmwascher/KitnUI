-- ╔══════════════════════════════════════════════════════════════╗
-- ║  KitnUI_EUI/TopBar/Drag.lua                                  ║
-- ║  Purpose: One press, click, drag and commit engine for the   ║
-- ║           preview and the arrange mode, the OFF tray, and    ║
-- ║           the drawing helpers both surfaces share.           ║
-- ╚══════════════════════════════════════════════════════════════╝

local _, ns = ... ---@type string, KitnUINS

if ns.EUI_INERT then return end

ns.TopBar = ns.TopBar or {}

local Geo = ns.TopBar.Geometry
local D = {}
ns.TopBar.Drag = D

local THRESHOLD = Geo.DRAG_THRESHOLD
local TRAY_ICON, TRAY_GLYPH, TRAY_STEP = 18, 14, 24
local TRAY_END_PAD = 8
local TRAY_REST_A = 0.12
local SOURCE_ALPHA = 0.3

-- The one press in progress, of either button, on a slot, a tray icon or a
-- chip: { frame, button, surface, x, y, watch }. It owns the gesture until
-- its own button is released on its own frame, or it is cancelled.
local press
local drag    -- the drag in progress
local ghost

local function Label(id)
    local el = ns.TopBar.ById and ns.TopBar.ById[id]
    return el and el.label or tostring(id)
end

---------------------------------------------------------------------------------
-- Drawing helpers
---------------------------------------------------------------------------------

local function OutlinePlace(o, anchor, x, y, w, h)
    local e = o.edges
    for i = 1, 4 do e[i]:ClearAllPoints() end
    e[1]:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y)
    e[1]:SetSize(w, 1)
    e[2]:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y - h + 1)
    e[2]:SetSize(w, 1)
    e[3]:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y)
    e[3]:SetSize(1, h)
    e[4]:SetPoint("TOPLEFT", anchor, "TOPLEFT", x + w - 1, y)
    e[4]:SetSize(1, h)
end

local function OutlineColor(o, r, gr, b, a)
    for i = 1, 4 do o.edges[i]:SetColorTexture(r, gr, b, a) end
end

local function OutlineShown(o, on)
    for i = 1, 4 do o.edges[i]:SetShown(on) end
end

-- A 1-unit rectangle of four textures on `parent`, placed by TOPLEFT offsets.
function D.Outline(parent)
    local o = { edges = {}, Place = OutlinePlace, Color = OutlineColor, SetShown = OutlineShown }
    for i = 1, 4 do o.edges[i] = parent:CreateTexture(nil, "OVERLAY") end
    return o
end

-- A view is { frame, g, slots, line, outline, zones, tray }: geometry x is
-- drawn at x + g.reach and y at -y inside frame.
function D.ClearFeedback(view)
    if view.line then view.line:Hide() end
    if view.outline then view.outline:SetShown(false) end
    for _, slot in pairs(view.slots) do
        if slot._baseX and slot:IsShown() then
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", view.frame, "TOPLEFT", slot._baseX, slot._baseY)
        end
    end
    if view.tray and view.tray._border then view.tray._border:Color(1, 1, 1, TRAY_REST_A) end
end

function D.ShowFeedback(view, target, dragId)
    D.ClearFeedback(view)
    local g = view.g
    if not (target and g) then return end
    local r, gr, b = ns.TopBar.AccentRGB()
    if target.side == "off" then
        if view.tray and view.tray._border then view.tray._border:Color(r, gr, b, 1) end
        return
    end
    local p = g.panels[target.side]
    local x, w = p.x, p.w
    local others = 0
    for _, id in ipairs(g.sides[target.side]) do
        if id ~= dragId then others = others + 1 end
    end
    if others == 0 then x, w = Geo.Zone(g, target.side) end
    view.outline:Place(view.frame, x + g.reach, -p.y, w, p.h)
    view.outline:Color(r, gr, b, 1)
    view.outline:SetShown(true)
    for id, dx in pairs(Geo.Parting(g, dragId, target.side, target.k)) do
        local slot = view.slots[id]
        if slot and slot._baseX then
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", view.frame, "TOPLEFT", slot._baseX + dx, slot._baseY)
        end
    end
    local lx = Geo.InsertX(g, dragId, target.side, target.k) + g.reach
    view.line:SetColorTexture(r, gr, b, 0.9)
    view.line:ClearAllPoints()
    view.line:SetPoint("TOPLEFT", view.frame, "TOPLEFT", lx - 1, -p.y)
    view.line:SetSize(2, g.size)
    view.line:Show()
end

-- An empty side always shows where a drop lands.
function D.DrawZones(view)
    local g = view.g
    for _, side in ipairs({ "left", "right" }) do
        local zone = view.zones[side]
        if g and #g.sides[side] == 0 then
            local x, w = Geo.Zone(g, side)
            zone:Place(view.frame, x + g.reach, -g.panels[side].y, w, g.size)
            zone:Color(1, 1, 1, 0.14)
            zone:SetShown(true)
        else
            zone:SetShown(false)
        end
    end
end

---------------------------------------------------------------------------------
-- Status texts
---------------------------------------------------------------------------------

function D.HoverText(id, where, g, canJump)
    local name = Label(id)
    if where == "chip" then
        if canJump then return name .. " is off. Right-click to switch it on, click for its setting." end
        return name .. " is off. Right-click to switch it on."
    end
    if where == "off" then
        if canJump then
            return name .. " is off. Drag it onto the bar to switch it on there, right-click to switch it on in its old place, click for its setting."
        end
        return name .. " is off. Drag it onto the bar to switch it on there, or right-click to switch it on in its old place."
    end
    local slot = g and g.slots[id]
    local place = ""
    if slot and g.sides[where] then
        place = string.format(" %s side, %d of %d.", where == "left" and "Left" or "Right",
            slot.rank, #g.sides[where])
    end
    if canJump then
        return name .. "." .. place .. " Click for its setting, right-click to switch it off, drag to move it."
    end
    return name .. "." .. place .. " Right-click to switch it off, drag to move it."
end

function D.MoveText(d)
    local name = Label(d.id)
    local t = d.target
    if not t then return "Release here to leave " .. name .. " where it was." end
    if t.side == "off" then return "Release to switch " .. name .. " off." end
    local own = d.g.slots[d.id]
    if own and own.side == t.side and own.rank == t.k then
        return "Release here to leave " .. name .. " where it was."
    end
    local n = 1
    for _, id in ipairs(d.g.sides[t.side]) do
        if id ~= d.id then n = n + 1 end
    end
    return string.format("Moving %s to the %s side, %d of %d.", name, t.side, t.k, n)
end

---------------------------------------------------------------------------------
-- Writes
---------------------------------------------------------------------------------

-- The arrange handles need nothing here: every Apply queues their redraw.
function ns.TopBar.RefreshSurfaces()
    if ns.TopBar.PreviewRefresh then ns.TopBar.PreviewRefresh() end
    if ns.TopBar.PreviewShown and ns.TopBar.PreviewShown() and ns.TopBar.RefreshWidgets then
        ns.TopBar.RefreshWidgets()
    end
end

function D.Commit(id, from, to, k)
    local order = ns.TopBar.Order()
    local left, right, off = Geo.Move(order, ns.TopBar.Visible, id, from, to, k)
    if left == nil and off == nil then return end
    if left then ns.TopBar.SetOrder(left, order.centre, right) end
    if off ~= nil then ns.TopBar.SetOff(id, off) end
    ns.TopBar.Apply()
    ns.TopBar.RefreshSurfaces()
end

-- Reached only from a resolved release, and no release resolves while a drag
-- runs: every press during one is ignored.
function D.SetOff(id, off)
    ns.TopBar.SetOff(id, off)
    ns.TopBar.Apply()
    ns.TopBar.RefreshSurfaces()
end

-- The minimap gets its own clock back only through Apply's protected half,
-- so the clock is refused in combat, as its checkbox is.
function D.SwitchOnChip(id)
    if id == "clock" and InCombatLockdown() then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1, 1, 3)
        return
    end
    D.SetOff(id, false)
end

---------------------------------------------------------------------------------
-- The drag
---------------------------------------------------------------------------------

-- On UIParent: the content header and the scroll frame clip their children.
local function Ghost()
    if ghost then return ghost end
    ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetAlpha(0.7)
    ghost._icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost._icon:SetAllPoints()
    ghost:Hide()
    return ghost
end

local function ClearPress()
    if not press then return end
    if press.watch then press.frame:SetScript("OnUpdate", nil) end
    press = nil
end

-- True once the pointer is DRAG_THRESHOLD or more from where press `p`
-- began. Read at every release as well as while the button is held, so a
-- gesture is classed by where it ended, not by whether a frame ran.
local function Moved(p)
    local nx, ny = GetCursorPosition()
    if not (nx and ny) then return false end
    local dx, dy = nx - p.x, ny - p.y
    return dx * dx + dy * dy >= THRESHOLD * THRESHOLD
end

-- Every press is watched until its button comes up, wherever that happens,
-- so a release outside its frame or the window still closes it. Only a frame
-- hidden while held stops its watch, and then its release is lost. That
-- record is stale when the same button goes down again (it cannot without
-- first coming up), when its button is up, or when its frame is hidden; it is
-- dropped here before anything else is decided.
local function DropStale(button)
    local p = press
    if p and (p.button == button or not IsMouseButtonDown(p.button) or not p.frame:IsVisible()) then
        ClearPress()
    end
end

-- The press, closed, when this release is its owner's: the same frame and
-- the same button. Any other release, of an ignored, cancelled or already
-- resolved press, gets nil and does nothing.
local function TakeRelease(frame, button)
    local p = press
    if not (p and p.frame == frame and p.button == button) then return nil end
    ClearPress()
    return p
end

local function Hover(slot, surface, on)
    if drag then return end
    if slot._icon then
        if on then slot._icon:SetVertexColor(ns.TopBar.AccentRGB())
        else slot._icon:SetVertexColor(1, 1, 1) end
    end
    if surface.OnHover then surface.OnHover(slot, on) end
    if on then
        surface.Status(D.HoverText(slot._id, slot._where, surface.Geometry(), surface.Click ~= nil))
    else
        surface.Status(nil)
    end
end

local function Unhover(slot, surface)
    if slot._icon then slot._icon:SetVertexColor(1, 1, 1) end
    if surface.OnHover then surface.OnHover(slot, false) end
end

-- Puts hover styling and the status line right for wherever the pointer is
-- now. Needed after a drag, which hover ignores, and after a redraw: a frame
-- that moves under a still pointer gets no OnEnter.
function D.SyncHover(view, surface)
    if drag or not view then return end
    local over
    for _, slot in pairs(view.slots) do
        Unhover(slot, surface)
        if slot:IsShown() and slot:IsMouseOver() then over = slot end
    end
    if view.tray and view.tray._icons then
        for _, b in pairs(view.tray._icons) do
            Unhover(b, surface)
            if b:IsShown() and b:IsMouseOver() then over = b end
        end
    end
    if over then Hover(over, surface, true) else surface.Status(nil) end
end

-- Ends the drag without writing. The caller commits, if it commits at all.
local function EndDrag()
    local d = drag
    drag = nil
    local f = d.surface.Frame()
    if f then f:SetScript("OnUpdate", nil) end
    if ghost then ghost:Hide() end
    d.slot:SetAlpha(d.alpha or 1)
    d.surface.ClearFeedback()
    d.surface.SyncHover()
    return d
end

-- Moves the ghost and resolves the target under the pointer. Feedback runs
-- only when the target changes.
local function Track(d)
    local cx, cy = GetCursorPosition()
    local ui = UIParent:GetEffectiveScale()
    if not (cx and cy and ui and ui > 0) then return end
    ghost:ClearAllPoints()
    ghost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / ui, cy / ui)
    local side, k
    if d.from ~= "off" and d.surface.OverTray() then
        side = "off"
    else
        local x, y = d.surface.ToBar(cx, cy)
        if x then side, k = Geo.DropTarget(d.g, x, y, d.id) end
    end
    local t = d.target
    if (t and t.side) ~= side or (t and t.k) ~= k then
        d.target = side and { side = side, k = k } or nil
        d.surface.Feedback(d.target, d.id)
        d.surface.Status(D.MoveText(d))
    end
end

-- Ends the drag at its release: on the target its caller has just resolved
-- at the pointer with Track, or with no write. The tick and the source's
-- OnMouseUp call it, whichever sees the release first; drag is nil for the
-- other. EndDrag sets the hover and status for the pointer; a commit redraws
-- and sets them again for the new layout.
local function FinishDrag()
    local d = drag
    if not d then return end
    EndDrag()
    local t = d.target
    if t then D.Commit(d.id, d.from, t.side, t.k) end
end

-- Resolves the target under the pointer first, then ends the drag if the
-- button is up, so a release anywhere, outside the window included, drops
-- where it was released.
local function Tick()
    local d = drag
    if not d then return end
    Track(d)
    if not IsMouseButtonDown("LeftButton") then FinishDrag() end
end

-- Opens the one press, or returns nil and records nothing: while a drag or
-- another live press is in progress every press is ignored, and so is its
-- release. During a drag, a left press, or any press with the left button
-- up, proves the drag's release already happened unseen (the left button
-- cannot go down again while the drag holds it). Where it was released is
-- not known, so the drag ends with no write, like every other drag that ends
-- without a seen release, and that press is ignored too: it never continues
-- the drag.
local function StartPress(frame, button, surface)
    if drag and (button == "LeftButton" or not IsMouseButtonDown("LeftButton")) then
        EndDrag()
        return nil
    end
    DropStale(button)
    if drag or press then return nil end
    if button ~= "LeftButton" and button ~= "RightButton" then return nil end
    local cx, cy = GetCursorPosition()
    if not (cx and cy) then return nil end
    press = { frame = frame, button = button, surface = surface, x = cx, y = cy }
    return press
end

local function Begin(slot, surface)
    local g = surface.Geometry()
    local f = surface.Frame()
    if not (g and f and slot._id) then return end
    drag = { slot = slot, surface = surface, id = slot._id, from = slot._where, g = g,
        alpha = slot:GetAlpha() }
    local gh = Ghost()
    local w = g.size * surface.Scale()
    gh:SetSize(w, w)
    if slot._icon then gh._icon:SetTexture(slot._icon:GetTexture()) end
    gh:Show()
    slot:SetAlpha(SOURCE_ALPHA)
    surface.Status(D.MoveText(drag))
    f:SetScript("OnUpdate", Tick)
end

-- A closed slot press. Left: past the threshold it is a drag that ended
-- before any drag frame ran, so it drops under the pointer like any other;
-- short of it, over the slot, it is a click. Right: short of the threshold,
-- over the slot, it switches the icon off, or on from the tray.
local function ResolveSlot(p)
    local slot, surface = p.frame, p.surface
    if p.button == "LeftButton" then
        if Moved(p) then
            Begin(slot, surface)
            Tick()
        elseif slot:IsMouseOver() and surface.Click then
            surface.Click(slot._id, slot._where)
        end
    elseif slot:IsMouseOver() and not Moved(p) then
        D.SetOff(slot._id, slot._where ~= "off")
    end
end

-- The watch on press `p`, an OnUpdate on its own frame that lives only while
-- its button is held. It and OnMouseUp both close the press; whichever runs
-- first resolves it and the other finds it gone. A left press on a draggable
-- frame also becomes a drag here once it crosses the threshold.
local function Watch(p, resolve, draggable)
    p.watch = true
    p.frame:SetScript("OnUpdate", function(f)
        if press ~= p then
            f:SetScript("OnUpdate", nil)
        elseif not IsMouseButtonDown(p.button) then
            ClearPress()
            resolve(p)
        elseif draggable and p.button == "LeftButton" and Moved(p) then
            ClearPress()
            Begin(f, p.surface)
        end
    end)
end

-- slot._id and slot._where ("left", "right" or "off") are set by the surface.
function D.Wire(slot, surface)
    slot:SetScript("OnMouseDown", function(self, button)
        local p = StartPress(self, button, surface)
        if p then Watch(p, ResolveSlot, true) end
    end)
    slot:SetScript("OnMouseUp", function(self, button)
        -- The drag's own release, seen at once: inside the window the
        -- source gets it before any later press, so a quick re-press can
        -- never find the drag still running.
        if button == "LeftButton" and drag and drag.slot == self then
            Track(drag)
            FinishDrag()
            return
        end
        local p = TakeRelease(self, button)
        if p then ResolveSlot(p) end
    end)
    slot:SetScript("OnEnter", function(self) Hover(self, surface, true) end)
    slot:SetScript("OnLeave", function(self) Hover(self, surface, false) end)
end

-- True while a drag owns the status line. Every hover text outside this file
-- tests it, as Hover and the tray chips do.
function D.Dragging()
    return drag ~= nil
end

-- Tears a press or a drag down without writing anything.
function D.Cancel()
    ClearPress()
    if drag then EndDrag() end
end

-- The same, for the gesture on one surface only, of either button, on a slot,
-- a tray icon or a chip. A surface calls it before it replaces the layout a
-- gesture was measured against, so no release or drop acts on the new one.
function D.CancelSurface(surface)
    if press and press.surface == surface then ClearPress() end
    if drag and drag.surface == surface then EndDrag() end
end

---------------------------------------------------------------------------------
-- The OFF tray
---------------------------------------------------------------------------------

local function TrayIcon(tray, el, surface)
    local b = CreateFrame("Button", nil, tray)
    b:SetSize(TRAY_ICON, TRAY_ICON)
    b._icon = b:CreateTexture(nil, "ARTWORK")
    b._icon:SetPoint("CENTER")
    b._icon:SetSize(TRAY_GLYPH, TRAY_GLYPH)
    if el.icon then b._icon:SetTexture(el.icon) end
    b._id, b._where = el.id, "off"
    D.Wire(b, surface)
    return b
end

-- A closed chip press: short of the threshold, over the chip, a left click
-- goes to its setting and a right click switches the part back on.
local function ResolveChip(p)
    local c, surface = p.frame, p.surface
    if Moved(p) or not c:IsMouseOver() then return end
    if p.button == "RightButton" then
        D.SwitchOnChip(c._id)
    elseif surface.Click then
        surface.Click(c._id, "chip")
    end
end

local function TrayChip(tray, id, surface)
    local c = CreateFrame("Button", nil, tray)
    c._text = c:CreateFontString(nil, "OVERLAY")
    c._text:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    c._text:SetTextColor(0.75, 0.78, 0.82, 1)
    c._text:SetPoint("CENTER")
    c._text:SetText(Label(id))
    c._box = D.Outline(c)
    c._box:Color(1, 1, 1, 0.25)
    c._id = id
    -- During a drag the status line belongs to the drag, as for a launcher.
    c:SetScript("OnEnter", function(self)
        if drag then return end
        surface.Status(D.HoverText(self._id, "chip", nil, surface.Click ~= nil))
    end)
    c:SetScript("OnLeave", function()
        if drag then return end
        surface.Status(nil)
    end)
    -- The same press ownership, watch and click rule as a launcher, with no drag.
    c:SetScript("OnMouseDown", function(self, button)
        local p = StartPress(self, button, surface)
        if p then Watch(p, ResolveChip, false) end
    end)
    c:SetScript("OnMouseUp", function(self, button)
        local p = TakeRelease(self, button)
        if p then ResolveChip(p) end
    end)
    return c
end

-- The label, every switched-off launcher this client can show, in registry
-- order, then a chip for the clock and the FPS readout when they are off.
-- With minWidth, the tray is sized to its content and never narrower than
-- that; without it, the tray keeps the size the caller gave it. Returns the
-- width the content needs.
function D.FillTray(tray, surface, minWidth)
    if not tray._label then
        tray._label = tray:CreateFontString(nil, "OVERLAY")
        tray._label:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        tray._label:SetTextColor(0.6, 0.6, 0.6, 1)
        tray._label:SetText("OFF")
        tray._label:SetPoint("LEFT", tray, "LEFT", 8, 0)
        tray._empty = tray:CreateFontString(nil, "OVERLAY")
        tray._empty:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        tray._empty:SetTextColor(0.5, 0.5, 0.5, 1)
        tray._empty:SetText("Nothing is switched off. Drag an icon here, or right-click it, to switch it off.")
        tray._icons, tray._chips = {}, {}
        tray._border = D.Outline(tray)
    end
    for _, b in pairs(tray._icons) do b:Hide() end
    for _, c in pairs(tray._chips) do c:Hide() end

    local x = 8 + (tray._label:GetStringWidth() or 20) + 10
    local any = false
    for _, el in ipairs(ns.TopBar.Elements or {}) do
        if el.kind == "launcher" and el.panel and ns.TopBar.IsOff(el.id)
           and (not el.requires or el.requires()) then
            local b = tray._icons[el.id] or TrayIcon(tray, el, surface)
            tray._icons[el.id] = b
            b:SetAlpha(0.5)
            b._icon:SetVertexColor(1, 1, 1)
            b:ClearAllPoints()
            b:SetPoint("LEFT", tray, "LEFT", x, 0)
            b:Show()
            x = x + TRAY_STEP
            any = true
        end
    end
    for _, id in ipairs({ "clock", "fps" }) do
        if ns.TopBar.ById[id] and ns.TopBar.IsOff(id) then
            local c = tray._chips[id] or TrayChip(tray, id, surface)
            tray._chips[id] = c
            local w = (c._text:GetStringWidth() or 40) + 12
            c:SetSize(w, 16)
            c._box:Place(c, 0, 0, w, 16)
            c:ClearAllPoints()
            c:SetPoint("LEFT", tray, "LEFT", x, 0)
            c:Show()
            x = x + w + 6
            any = true
        end
    end
    tray._empty:ClearAllPoints()
    tray._empty:SetPoint("LEFT", tray, "LEFT", x, 0)
    tray._empty:SetShown(not any)
    if not any then x = x + (tray._empty:GetStringWidth() or 0) end
    local needed = x + TRAY_END_PAD
    if minWidth then tray:SetWidth(math.max(minWidth, needed)) end
    tray._border:Place(tray, 0, 0, tray:GetWidth() or 1, tray:GetHeight() or 1)
    tray._border:Color(1, 1, 1, TRAY_REST_A)
    return needed
end
