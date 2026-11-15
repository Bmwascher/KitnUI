-- ╔══════════════════════════════════════════════════════════════╗
-- ║  KitnUI_EUI/TopBar/ArrangeMode.lua                           ║
-- ║  Purpose: Arrange the real Top Bar where it lives: plain     ║
-- ║           handles over its launchers, an OFF tray and Done,  ║
-- ║           out of combat only.                                ║
-- ╚══════════════════════════════════════════════════════════════╝

local _, ns = ... ---@type string, KitnUINS

if ns.EUI_INERT then return end

local Geo = ns.TopBar.Geometry
local Drag = ns.TopBar.Drag

-- The tray is sized to its content; this is only its floor.
local TRAY_MIN_W, TRAY_H, TRAY_GAP = 160, 30, 10
local DONE_W, DONE_GAP = 70, 10
local STATUS_SIZE, STATUS_GAP = 11, 6
-- The status line's width, which wraps a long text; and the margin the tray,
-- Done and status block keeps from the screen's edges.
local STATUS_W, EDGE = 420, 8
local RING_REST, RING_HOVER = 0.5, 1
local REST_TEXT = "Arranging the Top Bar. Drag an icon to move it. Right-click switches it off."
local OFF_SCREEN_TEXT = "The Top Bar is not on screen right now, so it cannot be arranged in place."
local FAILED_TEXT = "The Top Bar could not be arranged in place."

local active = false
local redrawQueued = false
local holder, tray, statusText, doneButton
local view
local handles = {}
local centerX, topY
local barHooked = false

-- Nothing here is secure, parented to the bar or anchored to it: every frame
-- hangs off a holder on UIParent, placed from the bar's own geometry and its
-- measured rect, so hiding them in combat touches nothing protected.
local surface = {}

function surface.Geometry() return view and view.g end
function surface.Scale() return 1 end
function surface.Frame() return holder end
function surface.OverTray() return tray ~= nil and tray:IsMouseOver() end

function surface.ToBar(cx, cy)
    local ui = UIParent:GetEffectiveScale()
    if not (centerX and topY and ui and ui > 0) then return nil end
    return cx / ui - centerX, topY - cy / ui
end

function surface.Feedback(target, id) Drag.ShowFeedback(view, target, id) end
function surface.ClearFeedback() Drag.ClearFeedback(view) end
function surface.SyncHover() Drag.SyncHover(view, surface) end

function surface.Status(text)
    if statusText then statusText:SetText(text or REST_TEXT) end
end

function surface.OnHover(slot, on)
    if not slot._ring then return end
    local r, gr, b = ns.TopBar.AccentRGB()
    slot._ring:Color(r, gr, b, on and RING_HOVER or RING_REST)
end

local function Handle(id)
    local h = handles[id]
    if h then return h end
    h = CreateFrame("Button", nil, holder)
    h._icon = h:CreateTexture(nil, "ARTWORK")
    h._icon:SetPoint("CENTER")
    local el = ns.TopBar.ById[id]
    if el and el.icon then h._icon:SetTexture(el.icon) end
    h._ring = Drag.Outline(h)
    h._id = id
    Drag.Wire(h, surface)
    handles[id] = h
    view.slots[id] = h
    return h
end

local function Build()
    if holder then return end
    holder = CreateFrame("Frame", nil, UIParent)
    -- Above the options window's DIALOG strata, so nothing of the mode hides
    -- behind it where they overlap.
    holder:SetFrameStrata("FULLSCREEN_DIALOG")
    holder:EnableMouse(false)
    holder:Hide()
    holder:SetScript("OnEvent", function() ns.TopBar.ArrangeEnd("combat") end)

    -- The UI scale and the window size move the bar without an Apply, and
    -- EllesmereUI's own scale path fires no event, so UIParent's size is the
    -- one signal that covers them all. A child of the holder, so it runs only
    -- while the mode is on.
    local watch = CreateFrame("Frame", nil, holder)
    watch:SetAllPoints(UIParent)
    watch:SetScript("OnSizeChanged", function() ns.TopBar.ArrangeQueueRedraw() end)

    view = {
        frame = holder, slots = {},
        line = holder:CreateTexture(nil, "OVERLAY"),
        outline = Drag.Outline(holder),
        zones = { left = Drag.Outline(holder), right = Drag.Outline(holder) },
    }
    view.line:Hide()
    view.outline:SetShown(false)

    tray = CreateFrame("Frame", nil, holder)
    tray:EnableMouse(true)
    tray:SetSize(TRAY_MIN_W, TRAY_H)
    local shade = tray:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(Geo.PANEL_R, Geo.PANEL_G, Geo.PANEL_B, 0.85)
    view.tray = tray

    doneButton = CreateFrame("Button", nil, holder)
    doneButton:SetSize(DONE_W, TRAY_H)
    doneButton:SetPoint("LEFT", tray, "RIGHT", DONE_GAP, 0)
    doneButton._fill = doneButton:CreateTexture(nil, "BACKGROUND")
    doneButton._fill:SetAllPoints()
    doneButton._ring = Drag.Outline(doneButton)
    doneButton._ring:Place(doneButton, 0, 0, DONE_W, TRAY_H)
    local label = doneButton:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    label:SetPoint("CENTER")
    label:SetText("Done")
    doneButton:SetScript("OnClick", function() ns.TopBar.ArrangeEnd("done") end)

    statusText = holder:CreateFontString(nil, "OVERLAY")
    statusText:SetFont(STANDARD_TEXT_FONT, STATUS_SIZE, "OUTLINE")
    statusText:SetTextColor(0.87, 0.87, 0.87, 1)
    statusText:SetJustifyH("CENTER")
end

function ns.TopBar.ArrangeActive()
    return active
end

-- The bar's last geometry and its measured rect, or nil when it cannot be
-- placed: switched off, not built, hidden, or a rect the client does not
-- report or reports as secret (a link to a frame placed by protected data). A
-- linked bar or readout is put back on its link first, since Apply left it on
-- its saved spot and EllesmereUI moves it back only a frame or two later,
-- with no Apply after it to queue another redraw.
local function Placement()
    if ns.TopBar.HoldLinks then ns.TopBar.HoldLinks() end
    local bar = ns.TopBar.Frame()
    local g = ns.TopBar.BarGeometry and ns.TopBar.BarGeometry()
    if not (ns.TopBar.Enabled() and bar and g and bar:IsVisible()) then return nil end
    local Plain = ns.EUIPlain
    local cx, cy = bar:GetCenter()
    cx, cy = Plain(cx), Plain(cy)
    local top, bottom = Plain(bar:GetTop()), Plain(bar:GetBottom())
    if not (cx and cy and top and bottom) then return nil end
    return { g = g, cx = cx, cy = cy, top = top, bottom = bottom }
end

local function Draw(p)
    -- A press or drag on a handle was measured against the layout about to go.
    Drag.CancelSurface(surface)
    local g, cx, cy, top, bottom = p.g, p.cx, p.cy, p.top, p.bottom
    centerX, topY = cx, top
    view.g = g
    local r, gr, b = ns.TopBar.AccentRGB()

    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx - g.reach, top)
    holder:SetSize(math.max(1, 2 * g.reach), math.max(1, g.H))

    for _, h in pairs(handles) do h:Hide() end
    local iconDim = math.max(0, g.size - Geo.BTN_PAD)
    for _, side in ipairs({ "left", "right" }) do
        for _, id in ipairs(g.sides[side]) do
            local s, h = g.slots[id], Handle(id)
            h._where = side
            h:SetSize(s.w, s.h)
            h:SetAlpha(1)
            h._icon:SetSize(iconDim, iconDim)
            h._icon:SetVertexColor(1, 1, 1)
            h._ring:Place(h, 1, -1, s.w - 2, s.h - 2)
            h._ring:Color(r, gr, b, RING_REST)
            h._baseX, h._baseY = s.x + g.reach, -s.y
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", holder, "TOPLEFT", h._baseX, h._baseY)
            h:Show()
        end
    end
    Drag.ClearFeedback(view)
    Drag.DrawZones(view)

    -- Below the bar, and below the FPS readout when it sits right under it,
    -- centered or not, since any readout there would sit under the tray;
    -- above the bar when the bar is in the lower half of the screen.
    local low = bottom
    local sys = _G.KitnUITopBarSys
    if sys and sys:IsShown() then
        local sysTop, sysBottom = ns.EUIPlain(sys:GetTop()), ns.EUIPlain(sys:GetBottom())
        if sysTop and sysBottom and math.abs(sysTop - bottom) <= Geo.FPS_HOME_GAP
            and sysBottom < low then
            low = sysBottom
        end
    end
    -- The tray is sized to its content first, so Done, anchored to its right
    -- edge, never sits over an icon. Tray, Done and the status line are one
    -- block, centered on the bar but kept on screen: a saved spot can put a
    -- narrow bar near an edge. The status line keeps its own width, so a wide
    -- tray never changes where its text wraps.
    Drag.FillTray(tray, surface, TRAY_MIN_W)
    local rowW = (tray:GetWidth() or TRAY_MIN_W) + DONE_GAP + DONE_W
    local blockW = math.max(rowW, STATUS_W)
    local left = cx - blockW / 2
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
    if screenW then left = math.max(EDGE, math.min(left, screenW - blockW - EDGE)) end
    local rowX = (blockW - rowW) / 2
    local statusX = (blockW - STATUS_W) / 2
    statusText:SetWidth(STATUS_W)
    tray:ClearAllPoints()
    statusText:ClearAllPoints()
    -- The tray is pinned next to the bar on either side, and the status line
    -- hangs off its far edge, so a text that wraps to more lines grows away
    -- from the tray and never moves a chip out from under the pointer.
    if screenH and cy < screenH / 2 then
        tray:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left + rowX, top + TRAY_GAP)
        statusText:SetPoint("BOTTOMLEFT", tray, "TOPLEFT", statusX - rowX, STATUS_GAP)
    else
        tray:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + rowX, low - TRAY_GAP)
        statusText:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", statusX - rowX, -STATUS_GAP)
    end

    doneButton._fill:SetColorTexture(r, gr, b, 0.25)
    doneButton._ring:Color(r, gr, b, 1)
    Drag.SyncHover(view, surface)
end

-- Draws, sending any error to the error handler so BugSack still sees it.
-- False when the draw failed.
local function TryDraw(p)
    return (xpcall(function() Draw(p) end, geterrorhandler()))
end

local function Note(text)
    if ns.TopBar.PreviewNote then ns.TopBar.PreviewNote(text) end
end

-- Hides the mode's own frames. Run after the real bar is restored, so a
-- failure here never leaves the bar's icons transparent.
local function Teardown()
    holder:Hide()
    holder:UnregisterEvent("PLAYER_REGEN_DISABLED")
    Drag.Cancel()
end

-- Drops already made stay: each one was written on release.
function ns.TopBar.ArrangeEnd(_reason)
    if not active then return end
    active = false
    ns.TopBar.SetIconsHidden(false)
    ns.TopBar.SetArranging(false)
    xpcall(Teardown, geterrorhandler())
    Note(nil)
end

-- A bar that can no longer be placed, or a draw that failed, ends the mode
-- rather than leave handles over the wrong place.
function ns.TopBar.ArrangeRedraw()
    if not active then return end
    local p = Placement()
    if not (p and TryDraw(p)) then ns.TopBar.ArrangeEnd("lost") end
end

-- Next frame, so the bar's rect is read after Apply's layout, and once per
-- frame however many Applies a slider drag makes.
function ns.TopBar.ArrangeQueueRedraw()
    if not active or redrawQueued then return end
    redrawQueued = true
    C_Timer.After(0, function()
        redrawQueued = false
        ns.TopBar.ArrangeRedraw()
    end)
end

-- Every check that can refuse runs before anything changes, so a refused
-- start leaves nothing to undo; a draw that fails after it is undone at once.
local function Start()
    -- The lockdown can begin a moment after the combat event that ends the
    -- mode, so the player's own combat flag refuses a start in between.
    if InCombatLockdown() or UnitAffectingCombat("player") then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1, 1, 3)
        return
    end
    local p = Placement()
    if not p then
        Note(OFF_SCREEN_TEXT)
        return
    end
    Build()
    if not barHooked then
        barHooked = true
        -- A visibility rule, switching the bar off or a profile that does:
        -- the handles must not float over nothing.
        ns.TopBar.Frame():HookScript("OnHide", function()
            if active then ns.TopBar.ArrangeEnd("bar") end
        end)
    end
    active = true
    holder:RegisterEvent("PLAYER_REGEN_DISABLED")
    ns.TopBar.SetIconsHidden(true)
    ns.TopBar.SetArranging(true)
    holder:Show()
    Note(nil)
    if not TryDraw(p) then
        ns.TopBar.ArrangeEnd("failed")
        Note(FAILED_TEXT)
    end
end

function ns.TopBar.ArrangeToggle()
    if active then ns.TopBar.ArrangeEnd("button") else Start() end
end
