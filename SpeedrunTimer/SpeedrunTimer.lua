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
local ToggleRecords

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

-- A saved run older than this (seconds) is considered abandoned, not resumed.
local RESUME_LIMIT = 3 * 60 * 60

local function StartRun(key, nice)
    running    = true
    startTime  = GetTime()
    elapsed    = 0
    currentKey  = key
    currentName = nice
    -- Persist the run so a /reload or relog can pick it back up. time() is an
    -- absolute timestamp, so this survives a full client restart too.
    SpeedrunTimerDB.active = { key = key, name = nice, startEpoch = time() }
    UI:Refresh()
    Print("Started timing |cffffd100" .. nice .. "|r.")
end

-- Continue a run that was interrupted by a /reload or relog.
local function ResumeRun(active)
    running     = true
    currentKey  = active.key
    currentName = active.name
    local already = time() - active.startEpoch
    startTime   = GetTime() - already
    elapsed     = 0
    UI:Refresh()
    Print("Resumed |cffffd100" .. (active.name or "run")
          .. "|r at " .. FormatTime(already) .. ".")
end

-- Stops the run and records the result against your personal best.
local function FinishRun()
    if not running then return end
    running = false
    elapsed = GetTime() - startTime
    SpeedrunTimerDB.active = nil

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
    if SpeedrunTimerRecords and SpeedrunTimerRecords:IsShown() then
        SpeedrunTimerRecords:Update()
    end
end

local function ResetRun()
    running = false
    elapsed = 0
    startTime = 0
    SpeedrunTimerDB.active = nil
    UI:Refresh()
end

--------------------------------------------------------------------------- --
-- UI
--------------------------------------------------------------------------- --

UI = CreateFrame("Frame", "SpeedrunTimerFrame", UIParent)
UI:SetWidth(176)
UI:SetHeight(94)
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
UI.title:SetPoint("TOP", 0, -7)
UI.title:SetWidth(160)
UI.title:SetText("Speedrun Timer")

UI.timer = UI:CreateFontString(nil, "OVERLAY")
UI.timer:SetFont("Fonts\\FRIZQT__.TTF", 18, "OUTLINE")
UI.timer:SetPoint("TOP", UI.title, "BOTTOM", 0, -2)
UI.timer:SetText("0:00.0")

UI.record = UI:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
UI.record:SetPoint("BOTTOM", 0, 30)
UI.record:SetText("No record yet")

-- Control buttons ---------------------------------------------------------- --
local function MakeButton(width, label)
    local b = CreateFrame("Button", nil, UI, "UIPanelButtonTemplate")
    b:SetWidth(width)
    b:SetHeight(18)
    b:SetText(label)
    return b
end

local startBtn = MakeButton(40, "Start")
startBtn:SetPoint("BOTTOMLEFT", 5, 8)
startBtn:SetScript("OnClick", function()
    local key, nice = GetDungeonInfo()
    if key then
        StartRun(key, nice)
    else
        StartRun("manual", "Manual run")
    end
end)

local stopBtn = MakeButton(38, "Stop")
stopBtn:SetPoint("LEFT", startBtn, "RIGHT", 2, 0)
stopBtn:SetScript("OnClick", function() FinishRun() end)

local resetBtn = MakeButton(42, "Reset")
resetBtn:SetPoint("LEFT", stopBtn, "RIGHT", 2, 0)
resetBtn:SetScript("OnClick", function()
    ResetRun()
    Print("Timer reset.")
end)

local recordsBtn = MakeButton(30, "PB")
recordsBtn:SetPoint("LEFT", resetBtn, "RIGHT", 2, 0)
recordsBtn:SetScript("OnClick", function() ToggleRecords() end)

--------------------------------------------------------------------------- --
-- Records window
--------------------------------------------------------------------------- --

local Records = CreateFrame("Frame", "SpeedrunTimerRecords", UIParent)
Records:SetWidth(340)
Records:SetHeight(300)
Records:SetPoint("CENTER")
Records:SetFrameStrata("DIALOG")
Records:SetMovable(true)
Records:EnableMouse(true)
Records:EnableMouseWheel(true)
Records:RegisterForDrag("LeftButton")
Records:SetBackdrop({
    bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
Records:SetScript("OnDragStart", Records.StartMoving)
Records:SetScript("OnDragStop", Records.StopMovingOrSizing)
Records:Hide()

local rTitle = Records:CreateFontString(nil, "OVERLAY", "GameFontNormal")
rTitle:SetPoint("TOP", 0, -16)
rTitle:SetText("Speedrun Records")

local rClose = CreateFrame("Button", nil, Records, "UIPanelCloseButton")
rClose:SetPoint("TOPRIGHT", -8, -8)

local rHeadL = Records:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
rHeadL:SetPoint("TOPLEFT", 20, -40)
rHeadL:SetText("Dungeon")
local rHeadR = Records:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
rHeadR:SetPoint("TOPRIGHT", -20, -40)
rHeadR:SetText("Best  /  Last  /  Runs")

local VISIBLE_ROWS = 11
local rowOffset = 0
local rows = {}
for i = 1, VISIBLE_ROWS do
    local y = -54 - (i - 1) * 20
    local name = Records:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("TOPLEFT", 20, y)
    name:SetWidth(150)
    name:SetJustifyH("LEFT")
    local info = Records:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("TOPRIGHT", -20, y)
    info:SetWidth(150)
    info:SetJustifyH("RIGHT")
    rows[i] = { name = name, info = info }
end

local rEmpty = Records:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
rEmpty:SetPoint("CENTER", 0, -10)
rEmpty:SetText("No records yet. Go run a dungeon!")
rEmpty:Hide()

function Records:Update()
    local list = {}
    for _, rec in pairs(SpeedrunTimerDB.records) do
        list[#list + 1] = rec
    end
    table.sort(list, function(a, b) return a.name < b.name end)

    if #list == 0 then rEmpty:Show() else rEmpty:Hide() end

    local maxOffset = math.max(0, #list - VISIBLE_ROWS)
    if rowOffset > maxOffset then rowOffset = maxOffset end
    if rowOffset < 0 then rowOffset = 0 end

    for i = 1, VISIBLE_ROWS do
        local rec = list[i + rowOffset]
        if rec then
            rows[i].name:SetText(rec.name)
            rows[i].info:SetText(string.format("%s  /  %s  /  %d",
                FormatTime(rec.best), FormatTime(rec.last), rec.runs))
        else
            rows[i].name:SetText("")
            rows[i].info:SetText("")
        end
    end
end

Records:SetScript("OnMouseWheel", function(self, delta)
    rowOffset = rowOffset - delta
    self:Update()
end)

ToggleRecords = function()
    if Records:IsShown() then
        Records:Hide()
    else
        Records:Update()
        Records:Show()
    end
end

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
            if running then
                if key ~= currentKey then
                    -- Walked into a different dungeon without finishing: restart.
                    StartRun(key, nice)
                end
            else
                local active = SpeedrunTimerDB.active
                if active and active.key == key
                   and (time() - active.startEpoch) < RESUME_LIMIT then
                    -- Came back after a /reload or relog: keep the same run going.
                    ResumeRun(active)
                else
                    StartRun(key, nice)
                end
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
