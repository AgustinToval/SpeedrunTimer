--[[--------------------------------------------------------------------------
    Speedrun Timer
    A lightweight dungeon timer for World of Warcraft 3.3.5a (WotLK).

    - Auto-starts a timer when you enter a 5-man dungeon.
    - Shows your live elapsed time and your personal best for that dungeon.
    - When the run finishes, compares against your record and saves a new PB.

    Slash commands: /srt  (alias /speedrun)
----------------------------------------------------------------------------]]

local ADDON_NAME = "SpeedrunTimer"

-- Runtime state -------------------------------------------------------------
local running   = false      -- is a run currently being timed?
local startTime = 0          -- GetTime() value when the run started
local elapsed   = 0          -- frozen elapsed time once a run is finished
local currentKey  = nil      -- unique key for the current dungeon+difficulty
local currentName = nil      -- pretty name shown in the UI

-- Forward declarations
local UI

--------------------------------------------------------------------------- --
-- Helpers
--------------------------------------------------------------------------- --

-- Returns a stable key + a display name for the dungeon you are standing in,
-- or nil if you are not in a 5-man dungeon.
local function GetDungeonInfo()
    local inInstance, instanceType = IsInInstance()
    if not inInstance or instanceType ~= "party" then
        return nil, nil
    end

    local name = GetRealZoneText()
    if not name or name == "" then
        return nil, nil
    end

    local diff = GetInstanceDifficulty() -- 1 = Normal, 2 = Heroic (5-man)
    local diffText = (diff == 2) and "Heroic" or "Normal"

    local key  = name .. "|" .. tostring(diff)
    local nice = name .. " (" .. diffText .. ")"
    return key, nice
end

-- "12:04.3" style formatting.
local function FormatTime(t)
    if not t or t < 0 then t = 0 end
    local minutes = math.floor(t / 60)
    local seconds = t - minutes * 60
    return string.format("%d:%04.1f", minutes, seconds)
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Speedrun Timer:|r " .. msg)
end

local function GetRecord(key)
    return SpeedrunTimerDB.records[key]
end

--------------------------------------------------------------------------- --
-- Timer control
--------------------------------------------------------------------------- --

local function StartRun(key, nice)
    running    = true
    startTime  = GetTime()
    elapsed    = 0
    currentKey  = key
    currentName = nice
    UI:Refresh()
    Print("Started timing |cffffd100" .. nice .. "|r.")
end

-- Stops the run and records the result against your personal best.
local function FinishRun()
    if not running then return end
    running = false
    elapsed = GetTime() - startTime

    local key  = currentKey
    local nice = currentName or "this dungeon"
    local best = key and GetRecord(key)

    if key then
        local rec = SpeedrunTimerDB.records[key]
        if not rec then
            rec = { name = nice, best = elapsed, last = elapsed, runs = 0 }
            SpeedrunTimerDB.records[key] = rec
        end
        rec.runs = rec.runs + 1
        rec.last = elapsed

        if elapsed < rec.best or best == nil then
            local improved = best and (best.best - elapsed) or nil
            rec.best = elapsed
            if improved then
                Print(string.format(
                    "|cff00ff00NEW RECORD!|r %s in |cffffd100%s|r (%.1fs faster).",
                    nice, FormatTime(elapsed), improved))
            else
                Print(string.format(
                    "|cff00ff00First record set:|r %s in |cffffd100%s|r.",
                    nice, FormatTime(elapsed)))
            end
        else
            Print(string.format(
                "Finished %s in |cffffd100%s|r. Best is |cffffd100%s|r.",
                nice, FormatTime(elapsed), FormatTime(rec.best)))
        end
    end

    UI:Refresh()
end

local function ResetRun()
    running = false
    elapsed = 0
    startTime = 0
    UI:Refresh()
end

--------------------------------------------------------------------------- --
-- UI
--------------------------------------------------------------------------- --

UI = CreateFrame("Frame", "SpeedrunTimerFrame", UIParent)
UI:SetWidth(220)
UI:SetHeight(74)
UI:SetPoint("CENTER", 0, 200)
UI:SetMovable(true)
UI:EnableMouse(true)
UI:RegisterForDrag("LeftButton")
UI:SetBackdrop({
    bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
})

UI:SetScript("OnDragStart", function(self) self:StartMoving() end)
UI:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    SpeedrunTimerDB.point = { point = point, relPoint = relPoint, x = x, y = y }
end)

UI.title = UI:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
UI.title:SetPoint("TOP", 0, -8)
UI.title:SetText("Speedrun Timer")

UI.timer = UI:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
UI.timer:SetPoint("TOP", UI.title, "BOTTOM", 0, -4)
UI.timer:SetText("0:00.0")

UI.record = UI:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
UI.record:SetPoint("BOTTOM", 0, 8)
UI.record:SetText("No record yet")

function UI:Refresh()
    if currentName then
        self.title:SetText(currentName)
    else
        self.title:SetText("Speedrun Timer")
    end

    local rec = currentKey and GetRecord(currentKey)
    if rec then
        self.record:SetText("PB: " .. FormatTime(rec.best))
    else
        self.record:SetText("No record yet")
    end

    if not running then
        self.timer:SetText(FormatTime(elapsed))
    end
end

-- Live ticking + colored delta vs. your personal best.
local throttle = 0
UI:SetScript("OnUpdate", function(self, dt)
    if not running then return end
    throttle = throttle + dt
    if throttle < 0.1 then return end
    throttle = 0

    local now = GetTime() - startTime
    self.timer:SetText(FormatTime(now))

    local rec = currentKey and GetRecord(currentKey)
    if rec then
        if now <= rec.best then
            self.timer:SetTextColor(0, 1, 0)        -- green: ahead of PB
        else
            self.timer:SetTextColor(1, 0.3, 0.3)    -- red: behind PB
        end
    else
        self.timer:SetTextColor(1, 1, 1)            -- white: no PB to beat
    end
end)

--------------------------------------------------------------------------- --
-- Events
--------------------------------------------------------------------------- --

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")

events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        -- Initialise / migrate SavedVariables.
        SpeedrunTimerDB = SpeedrunTimerDB or {}
        SpeedrunTimerDB.records = SpeedrunTimerDB.records or {}

        -- Restore window position.
        local p = SpeedrunTimerDB.point
        if p then
            UI:ClearAllPoints()
            UI:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
        end
        UI:Refresh()
        return
    end

    -- Zone / instance transitions.
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local key, nice = GetDungeonInfo()

        if key then
            -- We are in a dungeon.
            if not running then
                StartRun(key, nice)
            elseif key ~= currentKey then
                -- Walked into a different dungeon without finishing: restart.
                StartRun(key, nice)
            end
        else
            -- We left the dungeon. If a run was active, record it.
            if running then
                FinishRun()
            end
        end
    end
end)

--------------------------------------------------------------------------- --
-- Slash commands
--------------------------------------------------------------------------- --

local function PrintRecords()
    local any = false
    Print("Personal records:")
    for _, rec in pairs(SpeedrunTimerDB.records) do
        any = true
        DEFAULT_CHAT_FRAME:AddMessage(string.format(
            "  |cffffd100%s|r  best %s  (last %s, %d run%s)",
            rec.name, FormatTime(rec.best), FormatTime(rec.last),
            rec.runs, rec.runs == 1 and "" or "s"))
    end
    if not any then
        DEFAULT_CHAT_FRAME:AddMessage("  (none yet)")
    end
end

SLASH_SPEEDRUNTIMER1 = "/srt"
SLASH_SPEEDRUNTIMER2 = "/speedrun"
SlashCmdList["SPEEDRUNTIMER"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")

    if msg == "start" then
        local key, nice = GetDungeonInfo()
        if key then
            StartRun(key, nice)
        else
            StartRun("manual", "Manual run")
        end

    elseif msg == "stop" or msg == "finish" then
        FinishRun()

    elseif msg == "reset" then
        ResetRun()
        Print("Timer reset.")

    elseif msg == "pb" or msg == "records" then
        PrintRecords()

    elseif msg == "clear" then
        SpeedrunTimerDB.records = {}
        UI:Refresh()
        Print("All records cleared.")

    elseif msg == "show" then
        UI:Show()
    elseif msg == "hide" then
        UI:Hide()

    else
        Print("Commands:")
        DEFAULT_CHAT_FRAME:AddMessage("  /srt start  - start timing manually")
        DEFAULT_CHAT_FRAME:AddMessage("  /srt stop   - finish & record the run")
        DEFAULT_CHAT_FRAME:AddMessage("  /srt reset  - reset the current timer")
        DEFAULT_CHAT_FRAME:AddMessage("  /srt pb     - list personal records")
        DEFAULT_CHAT_FRAME:AddMessage("  /srt clear  - delete all records")
        DEFAULT_CHAT_FRAME:AddMessage("  /srt show|hide - toggle the window")
    end
end
