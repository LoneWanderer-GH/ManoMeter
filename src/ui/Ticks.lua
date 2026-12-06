-- ManometerTicks-1.0: draws the cast-count ticks (at exact multiples of the spell cost, F20) and the count text over a
-- horizontal StatusBar. The core addon ships it but creates no frame by itself: display sub-addons (Manometer_Bar for
-- Blizzard's bar, Manometer_ElvUI for ElvUI's, ...) attach it to their bar. Everything is read from the public API.
local API = LibStub("Manometer-1.0")
local Ticks = LibStub:NewLibrary("ManometerTicks-1.0", 1)
if not Ticks then return end

local DEFAULT_MIN_SPACING = 3 -- px; denser ticks are noise, only the count text is shown
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local ALPHA = API.TICK_ALPHA or { lit = 0.9, dim = 0.35 }

local Decoration = {}
Decoration.__index = Decoration

-- The bar must show mana: a druid in cat form puts energy on the same bar, where mana ticks would be wrong.
local function showsMana()
    local powerType = UnitPowerType and UnitPowerType("player")
    return powerType == nil or powerType == MANA
end

local function countText(s)
    local function n(v) return v == math.huge and "inf" or v end
    if s.partial then return "max " .. n(s.max) end
    local parts = n(s.raw)
    if s.regen > 0 then parts = parts .. "+" .. n(s.regen) end
    if s.procs > 0 then parts = parts .. "+" .. n(s.procs) end
    if s.consumables > 0 then parts = parts .. "+" .. n(s.consumables) end
    if s.total ~= s.raw then parts = parts .. "=" .. n(s.total) end
    return parts
end

-- The count text of a snapshot ("7+2=9", or "max 21" while current mana is hidden and no curve can read it): the bar's
-- text, reusable elsewhere. While mana is hidden the curve path (API:GetSecretText) gives the same text, as a secret.
Ticks.CountText = countText

-- Attaches the decoration to a StatusBar and keeps it up to date on every MANOMETER_UPDATE (and, while current mana is
-- hidden, on every MANOMETER_POWER_CHANGED).
-- opts.minSpacing: smallest distance in px between ticks. opts.textPoint = { point, relativePoint, x, y }: where the
-- count text goes relative to the bar (default: above its right end). opts.noText: draw ticks only. opts.textKey: the
-- display option that switches the text (default "text").
function Ticks:Attach(statusBar, opts)
    opts = opts or {}
    local deco = setmetatable({ bar = statusBar, opts = opts, ticks = {}, fractions = {} }, Decoration)
    deco:ResetDrawn()

    local overlay = CreateFrame("Frame", nil, statusBar)
    overlay:SetAllPoints(statusBar)
    overlay:SetFrameLevel(statusBar:GetFrameLevel() + 5)
    deco.overlay = overlay
    if not opts.noText then
        local text = overlay:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
        local p = opts.textPoint or { "BOTTOMRIGHT", "TOPRIGHT", 0, 1 }
        text:SetPoint(p[1], overlay, p[2], p[3] or 0, p[4] or 0)
        deco.text = text
    end

    statusBar:HookScript("OnSizeChanged", function() deco:Refresh() end)
    statusBar:HookScript("OnShow", function() deco:Refresh() end)
    API.RegisterCallback(deco, "MANOMETER_UPDATE", "Refresh")
    API.RegisterCallback(deco, "MANOMETER_POWER_CHANGED", "OnPowerChanged")
    API.RegisterCallback(deco, "MANOMETER_OPTIONS_CHANGED", "OnOptionsChanged")
    deco:Refresh()
    return deco
end

function Decoration:OnOptionsChanged()
    self:ResetDrawn()
    self:Refresh()
end

function Decoration:ResetDrawn()
    self.drawn = { count = 0 }
    self.hiddenMana = false
end

function Decoration:Tick(i)
    local tex = self.ticks[i]
    if not tex then
        tex = self.overlay:CreateTexture(nil, "OVERLAY")
        tex:SetWidth(1)
        tex:SetColorTexture(1, 1, 1, 1)
        self.ticks[i] = tex
    end
    return tex
end

function Decoration:HideAll()
    for i = 1, #self.ticks do self.ticks[i]:Hide() end
    if self.text then self.text:SetText("") end
    self:ResetDrawn()
end

function Decoration:Detach()
    API.UnregisterCallback(self, "MANOMETER_UPDATE")
    API.UnregisterCallback(self, "MANOMETER_POWER_CHANGED")
    API.UnregisterCallback(self, "MANOMETER_OPTIONS_CHANGED")
    self.detached = true
    self:HideAll()
end

-- Hidden mana (F71): the engine lights each tick (alpha curve) and writes the count (secret string) from the real mana.
-- Nothing read back here may be looked at: values only go to the widgets.
function Decoration:DrawHiddenMana(snap)
    local drawn = self.drawn
    if not API:SetSecretTickAlphas(self.ticks, self.fractions, drawn.count, snap) then
        -- The curve API raised: give the path up and draw the plain version (every tick lit, "max N").
        self.hiddenMana, drawn.lit, drawn.text = false, nil, nil
        return self:Refresh()
    end
    if self.text then
        if API:GetDisplay()[self.opts.textKey or "text"] then
            self.text:SetText(API:GetSecretText("summary", snap))
        else
            self.text:SetText("")
        end
    end
end

-- Only the hidden-mana look depends on power events; everything else waits for MANOMETER_UPDATE.
function Decoration:OnPowerChanged()
    if self.detached or not self.hiddenMana or not self.bar:IsVisible() then return end
    local snap = API:GetSnapshot()
    if snap and snap.valid and snap.partial then self:DrawHiddenMana(snap) end
end

-- Redraws only what changed: the layout when cost, max mana, size or fill direction changed, the colours when the lit
-- count changed, the text when it changed. Nothing at all while the bar is hidden (its OnShow brings it back).
function Decoration:Refresh()
    if self.detached then return end
    local bar, snap, drawn = self.bar, API:GetSnapshot(), self.drawn
    if not bar:IsVisible() then return end
    if not snap or not snap.valid or not showsMana() then
        self:HideAll()
        return
    end

    local width, height = bar:GetWidth(), bar:GetHeight()
    local reverse = bar.GetReverseFill and bar:GetReverseFill() or false
    local vertical = bar.GetOrientation and bar:GetOrientation() == "VERTICAL"
    local display = API:GetDisplay()
    local minSpacing = self.opts.minSpacing or display.minSpacing or DEFAULT_MIN_SPACING
    local hidden = snap.partial and API:HasSecretCounts(snap) or false
    -- Lit up to the raw count; without it (hidden mana, no curve) the bar's own fill is the reference: every tick is lit.
    local lit = snap.partial and -1 or snap.raw

    if snap.cost ~= drawn.cost or snap.maxMana ~= drawn.maxMana or width ~= drawn.width or height ~= drawn.height
        or reverse ~= drawn.reverse then
        local fractions = (vertical or not display.ticks) and {} or API:GetTickFractions(snap)
        if fractions[1] and width * fractions[1] < minSpacing then fractions = {} end
        for k = 1, #fractions do
            local tex = self:Tick(k)
            tex:SetHeight(height)
            tex:ClearAllPoints()
            if reverse then
                tex:SetPoint("CENTER", bar, "RIGHT", -fractions[k] * width, 0)
            else
                tex:SetPoint("CENTER", bar, "LEFT", fractions[k] * width, 0)
            end
            tex:Show()
        end
        for k = #fractions + 1, #self.ticks do self.ticks[k]:Hide() end
        self.fractions = fractions
        drawn.cost, drawn.maxMana, drawn.width, drawn.height, drawn.reverse, drawn.count =
            snap.cost, snap.maxMana, width, height, reverse, #fractions
        drawn.lit = nil -- new ticks, colour them below
    end

    if hidden then
        self.hiddenMana, drawn.lit, drawn.text = true, nil, nil
        self:DrawHiddenMana(snap)
        return
    end
    self.hiddenMana = false

    if lit ~= drawn.lit then
        for k = 1, drawn.count do
            self.ticks[k]:SetAlpha((lit < 0 or k <= lit) and ALPHA.lit or ALPHA.dim)
        end
        drawn.lit = lit
    end

    if self.text then
        local label = display[self.opts.textKey or "text"] and countText(snap) or ""
        if label ~= drawn.text then
            self.text:SetText(label)
            drawn.text = label
        end
    end
end
