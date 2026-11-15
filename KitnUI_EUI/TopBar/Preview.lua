-- ╔══════════════════════════════════════════════════════════════╗
-- ║  KitnUI_EUI/TopBar/Preview.lua                               ║
-- ║  Purpose: The preview pinned above the Top Bar options page: ║
-- ║           the real bar's shape, its OFF tray and a status    ║
-- ║           line, arranged through Drag.lua.                   ║
-- ╚══════════════════════════════════════════════════════════════╝

local _, ns = ... ---@type string, KitnUINS

if ns.EUI_INERT then return end

local Geo = ns.TopBar.Geometry
local Drag = ns.TopBar.Drag
local Get = ns.TopBar.Get

local STAGE_PAD_Y = 6
local TRAY_GAP, TRAY_H = 6, 22
local STATUS_GAP, STATUS_SIZE, STATUS_PAD = 6, 10, 4
local OFF_ALPHA = 0.5
-- Frame levels above previewFrame: backdrop hits, accent-line hits, slots,
-- clock and readout hits. The off cover sits above all of them.
local PANEL_HIT, STRIP_HIT, SLOT_LEVEL, TEXT_HIT = 1, 2, 5, 6
local COVER_LEVEL = 30
local SAMPLE_HOUR, SAMPLE_MINUTE = 18, 30
local SAMPLE_FPS, SAMPLE_MS = 118, 24
local BADGE_SAMPLE = { friends = "7", guild = "23" }
local REST_TEXT = "Drag an icon to arrange the bar. Right-click switches it off. Click any part for its setting."
local ARRANGING_TEXT = "Arranging on the bar. Press Done there to finish."

-- previewWrap is centered on the stage and never scaled; previewFrame holds
-- the content and the fit scale at offset 0,0 inside it. A SetPoint offset is
-- in the anchored frame's own scaled space, so an offset on the scaled frame
-- would drift the preview off the controls below it.
local previewStage, previewWrap, previewFrame
local tray, movedNote, statusText, offCover
local availW
local lastG
local note
local view
local panelFrames = {}
local clockSlot, fpsSlot, divider
local hitsBuilt = false

local function Pad()
    return (EllesmereUI and EllesmereUI.CONTENT_PAD) or 10
end

local function Navigate(key)
    if ns.TopBar.NavigateToSetting then ns.TopBar.NavigateToSetting(key) end
end

local function SetStatus(text)
    if not statusText then return end
    local rest = REST_TEXT
    if ns.TopBar.ArrangeActive and ns.TopBar.ArrangeActive() then rest = ARRANGING_TEXT end
    statusText:SetText(text or note or rest)
end

-- For the parts that are not launchers: a drag owns the status line.
local function HoverStatus(text)
    if Drag.Dragging() then return end
    SetStatus(text)
end

-- Apply places the bar and the FPS readout from their saved spots with no link
-- test, and EllesmereUI puts a linked one back on its link only a frame or two
-- later, from a deferred SetPoint check. Putting each linked one back now, in
-- the same frame, makes a rect read right after an Apply show where it will
-- rest. The bar holds secure buttons and the readout hangs off it, so in
-- combat both are left alone and a read may be a frame early.
local function HoldLink(EUI, key)
    local ok, linked = pcall(EUI.IsAnchored, key)
    if ok and linked then pcall(EUI.ReapplyOwnAnchor, key) end
end

function ns.TopBar.HoldLinks()
    local EUI = EllesmereUI
    if InCombatLockdown() or not (EUI and EUI.IsAnchored and EUI.ReapplyOwnAnchor) then return end
    HoldLink(EUI, "KitnUI_TopBar")
    HoldLink(EUI, "KitnUI_TopBarFPS")
end

-- Where the real readout sits, read once per layout: true at home under the
-- bar, false away from it, nil when the client reports no rect for the bar or
-- the readout (the bar off, hidden or not yet laid out).
local function FpsAtHome()
    local bar = ns.TopBar.Frame and ns.TopBar.Frame()
    local sys = _G.KitnUITopBarSys
    if not (bar and sys) then return nil end
    -- A secret rect or scale reads as none: a link to a frame placed by
    -- protected data could make one secret in combat.
    local Plain = ns.EUIPlain
    local bl, br, bb = Plain(bar:GetLeft()), Plain(bar:GetRight()), Plain(bar:GetBottom())
    local sl, sr, st = Plain(sys:GetLeft()), Plain(sys:GetRight()), Plain(sys:GetTop())
    local ui = Plain(UIParent:GetEffectiveScale())
    local bs, ss = Plain(bar:GetEffectiveScale()), Plain(sys:GetEffectiveScale())
    if not (bl and br and bb and sl and sr and st and ui and bs and ss and ui > 0) then return nil end
    local kb, ks = bs / ui, ss / ui
    return Geo.FpsHome((bl + br) / 2 * kb, bb * kb, (sl + sr) / 2 * ks, st * ks)
end

-- nil when the readout is at home, wherever its link or saved spot points;
-- "linked" when an Unlock Mode link holds it away, which Reset Positions does
-- not undo; "moved" when a saved spot does, which Reset Positions clears.
-- With no rect to read, the stored state decides: the default spot always
-- follows the bar, and a link or a saved spot may hold it anywhere.
local function FpsPlacement()
    local linked = false
    local EUI = EllesmereUI
    if EUI and EUI.IsAnchored then
        local ok, anchored = pcall(EUI.IsAnchored, "KitnUI_TopBarFPS")
        linked = (ok and anchored) and true or false
    end
    local moved = type(Get("tbSysPos")) == "table"
    ns.TopBar.HoldLinks()
    local home = FpsAtHome()
    if home == nil then home = not (linked or moved) end
    if home then return nil end
    if linked then return "linked" end
    return "moved"
end

local PLACEMENT_NOTE = {
    moved = { label = "FPS readout: moved",
        status = "The FPS readout was moved in Unlock Mode. Click for Reset Positions." },
    linked = { label = "FPS readout: linked",
        status = "The FPS readout is linked in Unlock Mode and sits away from the bar. Move it back under the bar or unlink it there; Reset Positions cannot." },
}

---------------------------------------------------------------------------------
-- The Drag surface
---------------------------------------------------------------------------------

local surface = { Status = SetStatus }

function surface.Geometry() return lastG end
function surface.Frame() return previewFrame end
function surface.OverTray() return tray ~= nil and tray:IsMouseOver() end

function surface.Scale()
    local ui = UIParent:GetEffectiveScale()
    if not (previewFrame and ui and ui > 0) then return 1 end
    return previewFrame:GetEffectiveScale() / ui
end

function surface.ToBar(cx, cy)
    if not (previewFrame and lastG) then return nil end
    local left, top = previewFrame:GetLeft(), previewFrame:GetTop()
    if not (left and top) then return nil end
    local es = previewFrame:GetEffectiveScale()
    return (cx - left * es) / es - lastG.reach, (top * es - cy) / es
end

function surface.Feedback(target, id) Drag.ShowFeedback(view, target, id) end
function surface.ClearFeedback() Drag.ClearFeedback(view) end
function surface.SyncHover() Drag.SyncHover(view, surface) end

function surface.Click(id, where)
    if where == "chip" and id == "fps" then
        Navigate("fpsElement")
        return
    end
    Navigate(id)
end

---------------------------------------------------------------------------------
-- Frames, made once and reused across mounts
---------------------------------------------------------------------------------

local function LauncherSlot(id)
    local slot = view.slots[id]
    if slot then return slot end
    slot = CreateFrame("Button", nil, previewFrame)
    slot:SetFrameLevel(previewFrame:GetFrameLevel() + SLOT_LEVEL)
    slot._icon = slot:CreateTexture(nil, "ARTWORK")
    slot._icon:SetPoint("CENTER")
    local el = ns.TopBar.ById[id]
    if el and el.icon then slot._icon:SetTexture(el.icon) end
    if BADGE_SAMPLE[id] then
        slot._badge = slot:CreateFontString(nil, "OVERLAY")
        slot._badge:SetFont(STANDARD_TEXT_FONT, Geo.BADGE_SIZE, "OUTLINE")
        slot._badge:SetPoint("BOTTOM", slot, "BOTTOM", 0, -2)
        slot._badge:SetText(BADGE_SAMPLE[id])
    end
    slot._id = id
    Drag.Wire(slot, surface)
    view.slots[id] = slot
    return slot
end

local function PanelFrame(side)
    local p = panelFrames[side]
    if p then return p end
    p = CreateFrame("Frame", nil, previewFrame)
    p._bg = p:CreateTexture(nil, "BACKGROUND")
    p._bg:SetAllPoints()
    p._accent = p:CreateTexture(nil, "ARTWORK")
    p._accent:SetPoint("BOTTOMLEFT")
    p._accent:SetPoint("BOTTOMRIGHT")
    p._accent:SetHeight(1)
    -- A strip along the accent line, so the line has something to press.
    p._strip = CreateFrame("Frame", nil, p)
    p._strip:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, -3)
    p._strip:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, -3)
    p._strip:SetHeight(6)
    panelFrames[side] = p
    return p
end

local function TextSlot()
    local s = CreateFrame("Frame", nil, previewFrame)
    s._text = s:CreateFontString(nil, "OVERLAY")
    s._text:SetPoint("CENTER")
    return s
end

local function Hit(element, key, level, label)
    local ok, btn = pcall(EllesmereUI.CreatePreviewHitOverlay, element, Navigate, key, false,
        previewFrame:GetFrameLevel() + level, { parent = previewFrame, showWith = element })
    if not (ok and btn) then return end
    -- The host's own OnEnter shows its green border and its OnLeave hides it.
    -- During a drag the accent outline is the only feedback, so the border is
    -- hidden again at once through the host's own OnLeave.
    local hostLeave = btn:GetScript("OnLeave")
    btn:HookScript("OnEnter", function(self)
        if Drag.Dragging() then
            if hostLeave then hostLeave(self) end
            return
        end
        HoverStatus(label .. " Click for its setting.")
    end)
    btn:HookScript("OnLeave", function() HoverStatus(nil) end)
end

-- The parts that cannot be dragged navigate on the press, as the XP Bar's do.
-- Launchers never get one: it would take the press that starts a drag.
local function BuildHits()
    if hitsBuilt then return end
    local EUI = EllesmereUI
    if not (EUI and EUI.CreatePreviewHitOverlay and EUI.ELLESMERE_GREEN and EUI.PP and EUI.PP.CreateBorder) then
        return
    end
    hitsBuilt = true
    for _, side in ipairs({ "left", "centre", "right" }) do
        local p = PanelFrame(side)
        Hit(p, "panel", PANEL_HIT, "Panel backdrop.")
        Hit(p._strip, "accent", STRIP_HIT, "Accent line.")
    end
    Hit(clockSlot, "clock", TEXT_HIT, "Clock.")
    Hit(fpsSlot, "fps", TEXT_HIT, "FPS readout.")
end

local function BuildMovedNote()
    if movedNote then return end
    movedNote = CreateFrame("Button", nil, tray)
    movedNote._text = movedNote:CreateFontString(nil, "OVERLAY")
    movedNote._text:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    movedNote._text:SetTextColor(0.75, 0.78, 0.82, 1)
    movedNote._text:SetPoint("RIGHT")
    movedNote:SetPoint("RIGHT", tray, "RIGHT", -8, 0)
    -- Only a saved spot has a setting that undoes it.
    movedNote:SetScript("OnMouseDown", function(self)
        if self._kind == "moved" then Navigate("resetPositions") end
    end)
    movedNote:SetScript("OnEnter", function(self)
        local n = PLACEMENT_NOTE[self._kind]
        if n then HoverStatus(n.status) end
    end)
    movedNote:SetScript("OnLeave", function() HoverStatus(nil) end)
    movedNote:Hide()
end

local function ShowMovedNote(kind)
    local n = PLACEMENT_NOTE[kind]
    movedNote._kind = kind
    if not n then
        movedNote:Hide()
        return
    end
    movedNote._text:SetText(n.label)
    movedNote:SetSize((movedNote._text:GetStringWidth() or 100) + 4, 16)
    movedNote:Show()
end

local function BuildOffCover(parent)
    if not offCover then
        offCover = CreateFrame("Button", nil, parent)
        local shade = offCover:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        shade:SetColorTexture(0, 0, 0, 0.55)
        local label = offCover:CreateFontString(nil, "OVERLAY")
        label:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
        label:SetPoint("CENTER")
        label:SetText("Top Bar is off")
        offCover:SetScript("OnMouseDown", function() Navigate("enable") end)
        offCover:SetScript("OnEnter", function() HoverStatus("Top Bar is off. Click to go to Enable Top Bar.") end)
        offCover:SetScript("OnLeave", function() HoverStatus(nil) end)
    end
    offCover:SetParent(parent)
    offCover:ClearAllPoints()
    offCover:SetPoint("TOPLEFT", previewStage, "TOPLEFT")
    offCover:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT")
    offCover:SetFrameLevel(previewWrap:GetFrameLevel() + COVER_LEVEL)
end

---------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------

-- Colors only: no layout and no height change.
local function Paint()
    if not lastG then return end
    local opacity = Get("tbOpacity", ns.EUI_DEFAULTS.tbOpacity) / 100
    local backdrop = Get("tbBackdrop", ns.EUI_DEFAULTS.tbBackdrop) and true or false
    local accentA = Get("tbAccentOpacity", ns.EUI_DEFAULTS.tbAccentOpacity) / 100
    local r, gr, b = ns.TopBar.AccentRGB()
    for _, p in pairs(panelFrames) do
        p._bg:SetColorTexture(Geo.PANEL_R, Geo.PANEL_G, Geo.PANEL_B, opacity)
        p._bg:SetShown(backdrop)
        p._accent:SetColorTexture(r, gr, b, accentA)
    end
    if divider then divider:SetColorTexture(r, gr, b, accentA * Geo.DIVIDER_DIM) end
    if fpsSlot and fpsSlot:IsShown() and ns.TopBar.SysText then
        fpsSlot._text:SetText(ns.TopBar.SysText(SAMPLE_FPS, SAMPLE_MS))
    end
    for _, slot in pairs(view.slots) do
        if slot:IsShown() and slot:IsMouseOver() then slot._icon:SetVertexColor(r, gr, b) end
    end
end

-- The whole layout pass. Returns the header height in the parent's units.
local function Layout()
    -- A press or drag here was measured against the layout about to go.
    Drag.CancelSurface(surface)
    for _, slot in pairs(view.slots) do slot:Hide() end
    local order = ns.TopBar.Order()
    local sides = ns.TopBar.VisibleSides(order)
    local spec = {
        iconSize = Get("tbIconSize", ns.EUI_DEFAULTS.tbIconSize),
        spacing = Get("tbSpacing", ns.EUI_DEFAULTS.tbSpacing),
        left = sides.left, right = sides.right, centre = {},
    }
    clockSlot = clockSlot or TextSlot()
    clockSlot:Hide()
    if ns.TopBar.Visible("clock") then
        clockSlot._text:SetFont(STANDARD_TEXT_FONT, Get("tbClockSize", ns.EUI_DEFAULTS.tbClockSize), "OUTLINE")
        local w, h = ns.TopBar.ClockFaceWidth(clockSlot._text, ns.TopBar.FormatHM(SAMPLE_HOUR, SAMPLE_MINUTE))
        spec.centre[1] = { id = "clock", w = w + Geo.CLOCK_PAD * 2, h = h + Geo.CLOCK_PAD }
    end
    local g = Geo.Bar(spec)
    lastG = g
    view.g = g
    local reach = g.reach

    for _, side in ipairs({ "left", "centre", "right" }) do
        local p, rect = PanelFrame(side), g.panels[side]
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", previewFrame, "TOPLEFT", rect.x + reach, -rect.y)
        p:SetSize(rect.w, rect.h)
        p:Show()
    end
    if not divider then
        divider = panelFrames.centre:CreateTexture(nil, "OVERLAY")
        divider:SetPoint("TOP", panelFrames.centre, "TOP", 0, -Geo.DIVIDER_INSET)
        divider:SetPoint("BOTTOM", panelFrames.centre, "BOTTOM", 0, Geo.DIVIDER_INSET)
        divider:SetWidth(1)
    end
    divider:SetShown(g.divider)

    local iconDim = math.max(0, g.size - Geo.BTN_PAD)
    for _, side in ipairs({ "left", "right" }) do
        for _, id in ipairs(g.sides[side]) do
            local s, slot = g.slots[id], LauncherSlot(id)
            slot:SetSize(s.w, s.h)
            slot:SetAlpha(1)
            slot._icon:SetSize(iconDim, iconDim)
            slot._icon:SetVertexColor(1, 1, 1)
            slot._where = side
            slot._baseX, slot._baseY = s.x + reach, -s.y
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", previewFrame, "TOPLEFT", slot._baseX, slot._baseY)
            slot:Show()
        end
    end

    local clock = g.slots.clock
    if clock then
        clockSlot:SetSize(clock.w, clock.h)
        clockSlot:ClearAllPoints()
        clockSlot:SetPoint("TOPLEFT", previewFrame, "TOPLEFT", clock.x + reach, -clock.y)
        clockSlot:Show()
    end

    fpsSlot = fpsSlot or TextSlot()
    fpsSlot:Hide()
    local fpsOn = ns.TopBar.Visible("fps")
    local placed = fpsOn and FpsPlacement() or nil
    local contentH = g.H
    if fpsOn and not placed and ns.TopBar.SysText then
        -- Font before text: SetText on a FontString with no font throws.
        fpsSlot._text:SetFont(STANDARD_TEXT_FONT, Get("tbSysSize", ns.EUI_DEFAULTS.tbSysSize), "OUTLINE")
        fpsSlot._text:SetText(ns.TopBar.SysText(SAMPLE_FPS, SAMPLE_MS))
        local w = fpsSlot._text:GetStringWidth() or 0
        local h = fpsSlot._text:GetStringHeight() or 0
        fpsSlot:SetSize(math.max(1, w), math.max(1, h))
        fpsSlot:ClearAllPoints()
        fpsSlot:SetPoint("TOP", previewFrame, "TOPLEFT", reach, -g.fpsY)
        fpsSlot:Show()
        contentH = g.fpsY + math.max(1, h)
    end

    local scale = Geo.Fit(g, availW)
    previewFrame:SetScale(scale)
    previewFrame:SetSize(math.max(1, 2 * reach), contentH)
    previewWrap:SetSize(math.max(1, 2 * reach * scale), contentH * scale)
    previewStage:SetSize(math.max(1, availW), contentH * scale + STAGE_PAD_Y * 2)

    Drag.ClearFeedback(view)
    Drag.DrawZones(view)

    -- Its widest content (every launcher off, both chips, the note) is about
    -- 700 units, inside the header's width.
    tray:SetSize(math.max(1, availW), TRAY_H)
    Drag.FillTray(tray, surface)
    ShowMovedNote(placed)

    local on = ns.TopBar.Enabled()
    previewWrap:SetAlpha(on and 1 or OFF_ALPHA)
    previewStage:SetAlpha(on and 1 or OFF_ALPHA)
    tray:SetAlpha(on and 1 or OFF_ALPHA)
    offCover:SetShown(not on)

    note = nil
    Paint()
    Drag.SyncHover(view, surface)
    BuildHits()

    local statusH = statusText:GetStringHeight() or STATUS_SIZE
    return contentH * scale + STAGE_PAD_Y * 2 + TRAY_GAP + TRAY_H + STATUS_GAP + statusH + STATUS_PAD
end

-- The host hides previewFrame when the page is left or the panel closes, with
-- the mouse button possibly still down. Nothing is written on the way out.
-- The arrange mode ends first: it restores the real bar before any cleanup
-- that could fail, and cancels its own gesture inside that guard.
local function OnHide()
    if ns.TopBar.ArrangeEnd then ns.TopBar.ArrangeEnd("page") end
    Drag.Cancel()
end

-- The host's hidden pre-build pass stubs every content-header method and
-- never reaches this, so no pre-build guard is needed.
function ns.TopBar.BuildPreviewHeader(parent, width)
    if not parent then return 0 end
    availW = math.max(1, (width or 1) - Pad() * 2)

    previewWrap = previewWrap or CreateFrame("Frame", nil, parent)
    previewWrap:SetParent(parent)

    -- The stage stands for the screen the bar sits centered on. It is parented
    -- to the header, never into the scaled chain.
    if not previewStage then
        previewStage = CreateFrame("Frame", nil, parent)
        if EllesmereUI and EllesmereUI.SolidTex then
            previewStage._fill = EllesmereUI.SolidTex(previewStage, "BACKGROUND", 0, 0, 0, 0.22)
            if previewStage._fill then previewStage._fill:SetAllPoints() end
        end
        if EllesmereUI and EllesmereUI.MakeBorder and EllesmereUI.BORDER_R and EllesmereUI.BORDER_G
           and EllesmereUI.BORDER_B and EllesmereUI.PanelPP then
            EllesmereUI.MakeBorder(previewStage, EllesmereUI.BORDER_R, EllesmereUI.BORDER_G,
                EllesmereUI.BORDER_B, 0.35, EllesmereUI.PanelPP)
        end
    end
    previewStage:SetParent(parent)
    previewStage:SetFrameLevel(previewWrap:GetFrameLevel() - 1)
    previewStage:ClearAllPoints()
    previewStage:SetPoint("TOP", parent, "TOP", 0, 0)
    previewStage:Show()

    previewWrap:ClearAllPoints()
    previewWrap:SetPoint("TOP", previewStage, "TOP", 0, -STAGE_PAD_Y)
    previewWrap:Show()

    previewFrame = previewFrame or CreateFrame("Frame", nil, previewWrap)
    previewFrame:SetParent(previewWrap)
    previewFrame:ClearAllPoints()
    previewFrame:SetPoint("TOPLEFT", previewWrap, "TOPLEFT", 0, 0)
    previewFrame:Show()
    previewFrame:SetScript("OnHide", OnHide)

    if not view then
        view = {
            frame = previewFrame, slots = {},
            line = previewFrame:CreateTexture(nil, "OVERLAY"),
            outline = Drag.Outline(previewFrame),
            zones = { left = Drag.Outline(previewFrame), right = Drag.Outline(previewFrame) },
        }
        view.line:Hide()
        view.outline:SetShown(false)
    end

    tray = tray or CreateFrame("Frame", nil, parent)
    tray:SetParent(parent)
    tray:ClearAllPoints()
    tray:SetPoint("TOP", previewStage, "BOTTOM", 0, -TRAY_GAP)
    tray:Show()
    view.tray = tray
    BuildMovedNote()

    if not statusText then
        statusText = parent:CreateFontString(nil, "OVERLAY")
        statusText:SetFont(STANDARD_TEXT_FONT, STATUS_SIZE, "OUTLINE")
        statusText:SetJustifyH("CENTER")
        statusText:SetTextColor(0.6, 0.6, 0.6, 1)
    end
    statusText:SetParent(parent)
    statusText:ClearAllPoints()
    statusText:SetPoint("TOP", tray, "BOTTOM", 0, -STATUS_GAP)
    statusText:SetWidth(math.max(1, availW))
    statusText:Show()

    BuildOffCover(parent)
    return Layout()
end

-- previewFrame survives leaving the page, so IsVisible (the whole parent
-- chain) is the test: callers such as the accent callback and the re-apply
-- reach this with another module's header mounted.
function ns.TopBar.PreviewShown()
    return previewFrame ~= nil and previewFrame:IsVisible()
end

function ns.TopBar.PreviewRefresh()
    if not ns.TopBar.PreviewShown() then return end
    local h = Layout()
    if EllesmereUI and EllesmereUI.UpdateContentHeaderHeight then
        EllesmereUI:UpdateContentHeaderHeight(h)
    end
end

function ns.TopBar.PreviewRecolor()
    if ns.TopBar.PreviewShown() then Paint() end
end

-- A revisited page is not rebuilt; its frames survive, so this only redraws.
function ns.TopBar.PreviewRestore()
    ns.TopBar.PreviewRefresh()
end

-- A one-off message in the status line, until the next layout.
function ns.TopBar.PreviewNote(text)
    note = text
    SetStatus(nil)
end
