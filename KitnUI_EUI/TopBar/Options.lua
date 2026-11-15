-- ╔══════════════════════════════════════════════════════════════╗
-- ║  KitnUI_EUI/TopBar/Options.lua                                ║
-- ║  Purpose: The top bar's options page: TOP BAR, ELEMENTS,      ║
-- ║           APPEARANCE, VISIBILITY, CLOCK and HEARTHSTONE.      ║
-- ╚══════════════════════════════════════════════════════════════╝

local _, ns = ... ---@type string, KitnUINS

-- Core.lua sets this and stops when KitnUI's shared namespace is unreachable, so
-- ns has no title, no db and no data. Everything below needs all three.
if ns.EUI_INERT then return end

-- Where each part of the preview leads, from the page build on screen:
-- key = { section = header, row = row, side = "left", "mid" or "right" }.
local navRows = {}
local glow

local function PointY(f)
    return (select(5, f:GetPoint(1)))
end

-- Scrolls to the section that holds a part's setting and glows its row or
-- cell. A part whose rows are collapsed glows its section header.
function ns.TopBar.NavigateToSetting(key)
    local m = key and navRows[key]
    local EUI = EllesmereUI
    if not (m and m.section and EUI and EUI.SmoothScrollTo) then return end
    local ok, y = pcall(PointY, m.section)
    y = ok and ns.EUIPlain(y) or nil
    if type(y) ~= "number" then return end
    EUI.SmoothScrollTo(math.max(0, math.abs(y) - 40))
    local target = m.section
    if m.row then
        if m.side == "left" then target = m.row._leftRegion
        elseif m.side == "mid" then target = m.row._midRegion
        elseif m.side == "right" then target = m.row._rightRegion
        else target = m.row end
    end
    local play, built = glow, navRows
    if not (play and target and C_Timer and C_Timer.After) then return end
    -- A page built again meanwhile has new rows: no glow.
    C_Timer.After(0.15, function()
        if navRows == built then pcall(play, target) end
    end)
end

-- A checkbox click does not sweep the widget refresh list on its own: its
-- OnClick calls setValue and its own visual refresh and stops there. Only the
-- dropdown setters sweep.
function ns.TopBar.RefreshWidgets()
    local rl = EllesmereUI and EllesmereUI._widgetRefreshList
    if rl then for i = 1, #rl do rl[i]() end end
end

ns.EUIPages["Top Bar"] = function(parent, yOffset)
    -- The cold mount. getHeaderBuilder (Core.lua) only STASHES the builder for
    -- the page cache; this call is the one that actually mounts the header.
    -- During EllesmereUI's hidden pre-build pass SetContentHeader is stubbed to
    -- a no-op, so this is naturally inert there.
    if EllesmereUI and EllesmereUI.SetContentHeader
       and ns.TopBar and ns.TopBar.BuildPreviewHeader then
        EllesmereUI:SetContentHeader(ns.TopBar.BuildPreviewHeader)
    end

    local W = EllesmereUI.Widgets
    local y = yOffset
    local _, h, row
    local prebuild = EllesmereUI.IsSearchPrebuild and EllesmereUI.IsSearchPrebuild() == true
    local nav = {}

    local function Nav(key, section, navRow, side)
        nav[key] = { section = section, row = navRow, side = side }
    end

    -- Settings that change the preview's shape redraw it; color settings only
    -- recolor it; the rest leave it alone.
    local function Redraw()
        if ns.TopBar.PreviewRefresh then ns.TopBar.PreviewRefresh() end
    end
    local function Recolor()
        if ns.TopBar.PreviewRecolor then ns.TopBar.PreviewRecolor() end
    end

    -- Shared splits for every three-across checkbox grid on this page.
    local CB_SPLITS = { 0.333, 0.333, 0.334, rowHeight = 36 }

    -- The three clock controls all gray out together, so the test lives in one
    -- place rather than three closures that can drift.
    local function ClockOff() return ns.TopBar.IsOff("clock") end

    local RefreshWidgets = ns.TopBar.RefreshWidgets

    -- Bottom hairline that closes a TripleRow checkbox grid: TripleRow skips its
    -- own row divider, so a grid draws none. Nil-guarded on every EllesmereUI
    -- field it touches.
    local function CloseGrid(yPos)
        if not (EllesmereUI and EllesmereUI.BORDER_R and EllesmereUI.BORDER_G and EllesmereUI.BORDER_B
           and EllesmereUI.PanelPP and EllesmereUI.CONTENT_PAD) then return end
        local PP = EllesmereUI.PanelPP
        local totalW = parent:GetWidth() - EllesmereUI.CONTENT_PAD * 2
        local sep = parent:CreateTexture(nil, "ARTWORK", nil, 7)
        sep:SetColorTexture(EllesmereUI.BORDER_R, EllesmereUI.BORDER_G, EllesmereUI.BORDER_B, 0.02)
        PP.Size(sep, totalW, 1)
        PP.Point(sep, "TOPLEFT", parent, "TOPLEFT", EllesmereUI.CONTENT_PAD, yPos + 1)
    end

    local topHdr
    topHdr, h = W:SectionHeader(parent, "TOP BAR", y);                             y = y - h

    row, h = W:DualRow(parent, y,
        { type = "toggle", text = "Enable Top Bar",
          tooltip = "Draws the KitnUI top bar. Off by default: running /install turns it on, because that is you asking for the KitnUI look.",
          getValue = function() return ns.TopBar.Enabled() end,
          setValue = function(v) ns.TopBar.SetEnabled(v); Redraw(); RefreshWidgets() end },
        -- A labeled button: a bare button half carries no tooltip.
        { type = "labeledButton", text = "Reset Positions", buttonText = "Reset", width = 100,
          tooltip = "Puts the bar and the FPS readout back where they started. Use this if either has ended up off-screen after a UI scale change.",
          onClick = function() ns.TopBar.ResetPositions(); Redraw() end }
    );                                                                             y = y - h
    Nav("enable", topHdr, row, "left")
    Nav("resetPositions", topHdr, row, "right")

    local elemHdr
    elemHdr, h = W:SectionHeader(parent, "ELEMENTS", y);                           y = y - h

    -- Generated from the registry rather than listed, so adding an element to
    -- Elements.lua is the only edit an element ever needs. Filters out the
    -- clock, whose switch sits in the CLOCK section, and anything whose
    -- requires() predicate currently fails, leaving the set the checkbox grid
    -- below actually builds rows from.
    local rows = {}
    for _, el in ipairs(ns.TopBar.Elements) do
        -- clock has its own switch in the CLOCK section, beside the settings
        -- that only apply while it is drawn.
        if el.id ~= "clock" and (not el.requires or el.requires()) then
            rows[#rows + 1] = el
        end
    end

    -- Builds a `{ type = "checkbox", ... }` config for one grid slot. `el` is
    -- a function PARAMETER, not a closed-over loop variable -- every call
    -- gets its own fresh binding, so three checkboxes built per row can
    -- never end up sharing one and all driving the last element. _navKey is
    -- where a press on that element in the preview leads.
    local function ElementCheckboxCfg(el)
        if not el then return nil end
        return { type = "checkbox", text = el.label,
            _navKey = el.id == "fps" and "fpsElement" or el.id,
            getValue = function() return not ns.TopBar.IsOff(el.id) end,
            setValue = function(v)
                ns.TopBar.SetOff(el.id, not v); ns.TopBar.Apply(); Redraw()
            end }
    end

    -- The friends qualifier is a CELL of the grid, sitting in the slot
    -- immediately after the friends element's own checkbox, so the two read
    -- as a pair. It is therefore conditional again: no friends element in the
    -- grid, because its requires() failed, means no qualifier either -- which
    -- is how it behaved before the grid existed. A press on Friends in the
    -- preview leads here.
    --
    -- The tooltip rides a hit frame anchored to the slot's generic label, and
    -- the checkbox branch hides that label while drawing its own. The hit frame
    -- is separate and is not hidden with it, so the tooltip still works, but its
    -- hover area covers the box and the start of the text rather than the whole
    -- label.
    local FRIENDS_QUALIFIER = { type = "checkbox",
        text = "Only Friends In World Of Warcraft",
        _navKey = "friends",
        tooltip = "Counts and lists only friends who are actually playing WoW, ignoring anyone online in another Blizzard game.",
        getValue = function() return ns.TopBar.Get("tbFriendsInGameOnly") end,
        setValue = function(v)
            ns.TopBar.Set("tbFriendsInGameOnly", v and true or false); ns.TopBar.Apply()
        end }

    -- The second friends qualifier, sitting beside the first.
    local FRIENDS_SUBACCOUNTS = { type = "checkbox",
        text = "Count Sub Accounts",
        tooltip = "Counts every WoW game account a Battle.net friend has online, rather than counting that friend once. Only WoW accounts are expanded: a friend playing something else still counts once. Affects the number under the icon and the list in its tooltip together.",
        getValue = function() return ns.TopBar.Get("tbFriendsSubAccounts") end,
        setValue = function(v)
            ns.TopBar.Set("tbFriendsSubAccounts", v and true or false); ns.TopBar.Apply()
        end }

    -- One flat list of grid cells, so the qualifiers pack with the elements
    -- instead of the loop having to know about them.
    local cells = {}
    for _, el in ipairs(rows) do
        cells[#cells + 1] = ElementCheckboxCfg(el)
        if el.id == "friends" then
            cells[#cells + 1] = FRIENDS_QUALIFIER
            cells[#cells + 1] = FRIENDS_SUBACCOUNTS
        end
    end

    local CELL_SIDES = { "left", "mid", "right" }
    for i = 1, #cells, 3 do
        row, h = W:TripleRow(parent, y,
            cells[i], cells[i + 1], cells[i + 2],
            CB_SPLITS);                                                            y = y - h
        for j = 1, 3 do
            local cfg = cells[i + j - 1]
            if cfg and cfg._navKey then Nav(cfg._navKey, elemHdr, row, CELL_SIDES[j]) end
        end
    end
    CloseGrid(y)

    -- Arrange works on the real bar, out of combat. Reset restores ARRANGEMENT
    -- only -- it must never touch tbOff, which the checkboxes above own.
    _, h = W:DualRow(parent, y,
        { type = "labeledButton", text = "Arrange On The Bar", buttonText = "Arrange", width = 100,
          tooltip = "Lays drag handles over the Top Bar at the top of your screen, so you can arrange the bar where it lives. Out of combat only: combat ends it.",
          disabled = function() return not ns.TopBar.Enabled() end,
          onClick = function()
              if ns.TopBar.ArrangeToggle then ns.TopBar.ArrangeToggle() end
          end },
        { type = "labeledButton", text = "Reset Icon Arrangement", buttonText = "Reset", width = 100,
          tooltip = "Puts every icon back on its starting side and place. Icons you switched off stay off.",
          onClick = function()
              local d = ns.TopBar.DEFAULT_ORDER
              if not (d and d.left and d.centre and d.right) then return end
              ns.TopBar.SetOrder(d.left, d.centre, d.right)
              ns.TopBar.Apply()
              Redraw()
          end }
    );                                                                             y = y - h

    local appHdr
    appHdr, h = W:SectionHeader(parent, "APPEARANCE", y);                          y = y - h

    _, h = W:DualRow(parent, y,
        { type = "slider", text = "Icon Size", min = 12, max = 32, step = 1,
          tooltip = "Size of the launcher icons either side of the clock.",
          getValue = function() return ns.TopBar.Get("tbIconSize", 20) end,
          setValue = function(v) ns.TopBar.Set("tbIconSize", v); ns.TopBar.Apply(); Redraw() end },
        { type = "slider", text = "Clock Size", min = 10, max = 36, step = 1, disabled = ClockOff,
          tooltip = "Size of the clock text.",
          getValue = function() return ns.TopBar.Get("tbClockSize", 24) end,
          setValue = function(v) ns.TopBar.Set("tbClockSize", v); ns.TopBar.Apply(); Redraw() end }
    );                                                                             y = y - h

    row, h = W:DualRow(parent, y,
        { type = "slider", text = "FPS / MS Size", min = 6, max = 24, step = 1,
          tooltip = "Size of the FPS / MS readout text.",
          getValue = function() return ns.TopBar.Get("tbSysSize", 11) end,
          setValue = function(v) ns.TopBar.Set("tbSysSize", v); ns.TopBar.Apply(); Redraw() end },
        { type = "slider", text = "Panel Opacity", min = 0, max = 100, step = 5,
          tooltip = "How solid the bar's background panels are.",
          getValue = function() return ns.TopBar.Get("tbOpacity", 85) end,
          setValue = function(v) ns.TopBar.Set("tbOpacity", v); ns.TopBar.Apply(); Recolor() end }
    );                                                                             y = y - h
    Nav("fps", appHdr, row, "left")
    Nav("panel", appHdr, row, "right")

    _, h = W:DualRow(parent, y,
        { type = "slider", text = "Button Spacing", min = 4, max = 30, step = 1,
          tooltip = "Gap between the icons on each side of the bar.",
          getValue = function() return ns.TopBar.Get("tbSpacing", 14) end,
          setValue = function(v) ns.TopBar.Set("tbSpacing", v); ns.TopBar.Apply(); Redraw() end },
        { type = "toggle", text = "Panel Backdrop",
          tooltip = "Draws a dark panel behind the bar's icons and clock. Turning it off leaves the icons and the accent line.",
          getValue = function() return ns.TopBar.Get("tbBackdrop", true) end,
          setValue = function(v) ns.TopBar.Set("tbBackdrop", v and true or false); ns.TopBar.Apply(); Recolor() end }
    );                                                                             y = y - h

    -- The setter seeds from the live accent when the override is turned on, so
    -- the color does not jump.
    -- Forward-declared so the setter, built first, can reach the swatch and its
    -- repaint function built just below.
    local accentSwatch, updateAccentSwatch

    -- Show Tooltips rides this row's right half. Bar.lua's OnEnter handler
    -- already checks tbTooltips; this is only the switch that sets it.
    row, h = W:DualRow(parent, y,
        { type = "toggle", text = "Use A Custom Accent",
          tooltip = "Uses a fixed color for the bar's accent line instead of following EllesmereUI's own accent.",
          getValue = function() return ns.TopBar.Get("tbAccentOverride", false) end,
          setValue = function(v)
              if v and EllesmereUI and EllesmereUI.GetAccentColor then
                  local r, g, b = EllesmereUI.GetAccentColor()
                  if r then
                      ns.TopBar.Set("tbAccentR", r)
                      ns.TopBar.Set("tbAccentG", g)
                      ns.TopBar.Set("tbAccentB", b)
                      -- Repaints the swatch from the seeding write above.
                      -- Without this it keeps showing whatever color it was
                      -- last built with until the page happens to rebuild.
                      if updateAccentSwatch then updateAccentSwatch() end
                  end
              end
              ns.TopBar.Set("tbAccentOverride", v and true or false)
              if accentSwatch then
                  if v then accentSwatch:Show() else accentSwatch:Hide() end
              end
              ns.TopBar.Apply()
              Recolor()
          end },
        { type = "toggle", text = "Show Tooltips",
          tooltip = "Shows a tooltip when you hover a top bar icon.",
          getValue = function() return ns.TopBar.Get("tbTooltips", true) end,
          setValue = function(v) ns.TopBar.Set("tbTooltips", v and true or false); ns.TopBar.Apply() end }
    );                                                                             y = y - h
    Nav("accent", appHdr, row, "left")

    local leftRgn = row and row._leftRegion
    if leftRgn and leftRgn._control and EllesmereUI
       and EllesmereUI.BuildColorSwatch and EllesmereUI.PP then
        accentSwatch, updateAccentSwatch = EllesmereUI.BuildColorSwatch(leftRgn, leftRgn:GetFrameLevel() + 5,
            function()
                return ns.TopBar.Get("tbAccentR", 1), ns.TopBar.Get("tbAccentG", 0), ns.TopBar.Get("tbAccentB", 0.549)
            end,
            function(r, g, b)
                ns.TopBar.Set("tbAccentR", r)
                ns.TopBar.Set("tbAccentG", g)
                ns.TopBar.Set("tbAccentB", b)
                ns.TopBar.Apply()
                Recolor()
            end, nil, 20)
        if accentSwatch then
            EllesmereUI.PP.Point(accentSwatch, "RIGHT", leftRgn._control, "LEFT", -8, 0)
            -- Shown only when the override is on: AccentRGB() (Bar.lua) only
            -- reads tbAccentR/G/B while tbAccentOverride is true, so with the
            -- override off this is a dead control and stays hidden.
            if ns.TopBar.Get("tbAccentOverride", false) then
                accentSwatch:Show()
            else
                accentSwatch:Hide()
            end
        end
    end

    _, h = W:DualRow(parent, y,
        { type = "slider", text = "Accent Opacity", min = 0, max = 100, step = 5,
          tooltip = "How solid the accent line along the bottom of the bar is. Set it to zero and turn Panel Backdrop off to leave the bar with no background of its own.",
          getValue = function() return ns.TopBar.Get("tbAccentOpacity", 100) end,
          setValue = function(v) ns.TopBar.Set("tbAccentOpacity", v); ns.TopBar.Apply(); Recolor() end },
        { type = "spacer" }
    );                                                                             y = y - h

    _, h = W:SectionHeader(parent, "VISIBILITY", y);                              y = y - h

    -- Rarely touched once set, so collapsed by default behind the host's own
    -- expander. Nil-guarded so a host without one still renders every row,
    -- just always expanded.
    local visOpen = true
    if EllesmereUI and EllesmereUI.BuildLessCommonExpander then
        visOpen, y = EllesmereUI.BuildLessCommonExpander(parent, y, "kitnuiTbVisibility", "Show Visibility Options")
    end
    if visOpen then
        -- Both rows of this grid share one splits table: TripleRow draws a
        -- divider at each region boundary, so two touching rows with
        -- different splits would show their dividers at different x
        -- positions -- a visible jog between rows. The keystones label needs
        -- the wider third slot (below), so both rows use it, not just its own.
        local VIS_SPLITS = { 0.25, 0.25, 0.5, rowHeight = 36 }

        _, h = W:TripleRow(parent, y,
            { type = "checkbox", text = "Hide In Combat",
              tooltip = "Hides the bar the moment you enter combat.",
              getValue = function() return ns.TopBar.Get("tbHideCombat", false) end,
              setValue = function(v) ns.TopBar.Set("tbHideCombat", v and true or false); ns.TopBar.Apply() end },
            { type = "checkbox", text = "Hide In Pet Battles",
              tooltip = "Hides the bar during a pet battle. On by default, since the bar has nothing useful to show there.",
              getValue = function() return ns.TopBar.Get("tbHidePetBattle", true) end,
              setValue = function(v) ns.TopBar.Set("tbHidePetBattle", v and true or false); ns.TopBar.Apply() end },
            { type = "checkbox", text = "Hide In Vehicles",
              tooltip = "Hides the bar while you are in a vehicle.",
              getValue = function() return ns.TopBar.Get("tbHideVehicle", false) end,
              setValue = function(v) ns.TopBar.Set("tbHideVehicle", v and true or false); ns.TopBar.Apply() end },
            VIS_SPLITS
        );                                                                         y = y - h

        -- The keystones label is too long for a 33% column at this width, so it
        -- takes the wide rightmost slot.
        _, h = W:TripleRow(parent, y,
            { type = "checkbox", text = "Fade Until Moused Over",
              tooltip = "Rests the bar at low visibility until you move your mouse over it.",
              getValue = function() return ns.TopBar.Get("tbFade", false) end,
              setValue = function(v) ns.TopBar.Set("tbFade", v and true or false); ns.TopBar.Apply() end },
            nil,
            { type = "checkbox", text = "Hide In Keystones, Raids And Rated PvP",
              tooltip = "Hides the bar in a Mythic+ dungeon, a raid, or rated PvP. A normal dungeon or an unrated arena leaves it alone.",
              getValue = function() return ns.TopBar.Get("tbHideSerious", false) end,
              setValue = function(v) ns.TopBar.Set("tbHideSerious", v and true or false); ns.TopBar.Apply() end },
            VIS_SPLITS
        );                                                                         y = y - h

        CloseGrid(y)

        _, h = W:DualRow(parent, y,
            { type = "slider", text = "Fade Time", min = 0, max = 2, step = 0.05,
              tooltip = "How long the fade in and out takes, in seconds.",
              getValue = function() return ns.TopBar.Get("tbFadeTime", 0.25) end,
              setValue = function(v) ns.TopBar.Set("tbFadeTime", v); ns.TopBar.Apply() end },
            { type = "spacer" }
        );                                                                         y = y - h
    end
    if EllesmereUI and EllesmereUI.FinishLessCommonExpander then
        y = EllesmereUI.FinishLessCommonExpander(parent, y, "kitnuiTbVisibility", "Show Visibility Options")
    end

    local clockHdr
    clockHdr, h = W:SectionHeader(parent, "CLOCK", y);                             y = y - h

    row, h = W:TripleRow(parent, y,
        { type = "checkbox", text = "Show Clock",
          tooltip = "Draws the clock in the middle of the bar. Turn it off and the two halves close up around a thin divider, and your minimap gets its own clock back.",
          getValue = function() return not ns.TopBar.IsOff("clock") end,
          setValue = function(v)
              -- The layout half of Apply is protected, so a click taken
              -- mid-fight would hand the minimap its clock back and leave the
              -- bar drawing its own until the fight ended. Kept although the
              -- bar refuses to open this panel in combat, because another
              -- addon can still open it through EllesmereUI's Toggle.
              if InCombatLockdown() then
                  UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1, 1, 3)
                  return
              end
              ns.TopBar.SetOff("clock", not v)
              ns.TopBar.Apply()
              Redraw()
              RefreshWidgets()
          end },
        { type = "checkbox", text = "24-Hour Clock", disabled = ClockOff,
          tooltip = "Shows 18:30 rather than 6:30 PM.",
          getValue = function() return ns.TopBar.Get("tbUse24h", true) end,
          setValue = function(v) ns.TopBar.Set("tbUse24h", v and true or false); ns.TopBar.Apply(); Redraw() end },
        { type = "checkbox", text = "Server Time", disabled = ClockOff,
          tooltip = "Shows the realm's time instead of your computer's. Useful when your machine is in a different time zone from your raid.",
          getValue = function() return ns.TopBar.Get("tbServerTime", false) end,
          setValue = function(v) ns.TopBar.Set("tbServerTime", v and true or false); ns.TopBar.Apply() end },
        CB_SPLITS
    );                                                                             y = y - h
    Nav("clock", clockHdr, row)
    CloseGrid(y)

    local hearthHdr
    hearthHdr, h = W:SectionHeader(parent, "HEARTHSTONE", y);                      y = y - h

    -- Rarely touched once set, so collapsed by default behind the host's own
    -- expander. Nil-guarded so a host without one still renders every row,
    -- just always expanded.
    local hearthOpen = true
    if EllesmereUI and EllesmereUI.BuildLessCommonExpander then
        hearthOpen, y = EllesmereUI.BuildLessCommonExpander(parent, y, "kitnuiTbHearth", "Show Hearthstone Options")
    end
    if hearthOpen then
        -- All three dropdowns read the same owned-stone list HearthValues()
        -- returns: the ownership scan (Elements.lua) is paid once and shared
        -- here, never rescanned per dropdown.
        local hearthValues, hearthOrder = ns.TopBar.HearthValues()

        row, h = W:WideDropdown(parent, "Left Click", y, hearthValues,
            function() return ns.TopBar.Get("tbHearthLeft", ns.EUI_DEFAULTS.tbHearthLeft) end,
            function(v) ns.TopBar.Set("tbHearthLeft", v); ns.TopBar.Apply() end,
            hearthOrder);                                                          y = y - h
        Nav("hearthstone", hearthHdr, row)

        _, h = W:WideDropdown(parent, "Middle Click", y, hearthValues,
            function() return ns.TopBar.Get("tbHearthMiddle", ns.EUI_DEFAULTS.tbHearthMiddle) end,
            function(v) ns.TopBar.Set("tbHearthMiddle", v); ns.TopBar.Apply() end,
            hearthOrder);                                                          y = y - h

        _, h = W:WideDropdown(parent, "Right Click", y, hearthValues,
            function() return ns.TopBar.Get("tbHearthRight", ns.EUI_DEFAULTS.tbHearthRight) end,
            function(v) ns.TopBar.Set("tbHearthRight", v); ns.TopBar.Apply() end,
            hearthOrder);                                                          y = y - h
    else
        Nav("hearthstone", hearthHdr)
    end
    if EllesmereUI and EllesmereUI.FinishLessCommonExpander then
        y = EllesmereUI.FinishLessCommonExpander(parent, y, "kitnuiTbHearth", "Show Hearthstone Options")
    end

    -- The search prebuild's rows are never on screen.
    if not prebuild then
        navRows = nav
        glow = EllesmereUI.MakeSettingGlow and EllesmereUI.ELLESMERE_GREEN
            and EllesmereUI.MakeSettingGlow({ color = EllesmereUI.ELLESMERE_GREEN, noSnap = true }) or nil
    end

    return math.abs(y)
end

-- Live accent changes: recolors the bar and the preview without a reload,
-- unless the user has pinned it to a fixed color with Use A Custom Accent.
if EllesmereUI and EllesmereUI.RegAccent then
    EllesmereUI.RegAccent({ type = "callback", fn = function()
        if not ns.TopBar.Get("tbAccentOverride", false) then
            ns.TopBar.Apply()
            if ns.TopBar.PreviewRecolor then ns.TopBar.PreviewRecolor() end
        end
    end })
end
