repeat task.wait() until game:IsLoaded()
repeat task.wait() until game.Players and game.Players.LocalPlayer

-- Clean up previous instance if re-executed
local env = (type(getgenv) == "function" and getgenv()) or _G
if type(env._ServerHopperCleanup) == "function" then
    pcall(env._ServerHopperCleanup)
end

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Remove any leftover GUI
local oldGui = playerGui:FindFirstChild("ServerHopperGui")
if oldGui then
    oldGui:Destroy()
end

local connections = {}
local function track(conn)
    table.insert(connections, conn)
    return conn
end

local isDestroyed = false

-- ============================================================================
-- Local Player Mapping (preserved)
-- ============================================================================
local SERVER_URL = "http://127.0.0.1:8765/report_player"
local mappingAttempts = 0
local maxMappingAttempts = 12
local mappingInterval = 3
local isMappingComplete = false
local updateSyncVisual = function() end

local httpRequest = request or http_request or (syn and syn.request)

local function reportPlayerName()
    if isMappingComplete or isDestroyed then return end
    if type(httpRequest) ~= "function" then return end

    local playerName = player.Name
    mappingAttempts = mappingAttempts + 1
    updateSyncVisual("syncing")

    local success, result = pcall(function()
        local jsonData = '{"player_name":"' .. tostring(playerName) .. '"}'
        return httpRequest({
            Url = SERVER_URL,
            Method = "POST",
            Headers = {
                ["Content-Type"] = "application/json"
            },
            Body = jsonData
        })
    end)

    if success and result and result.Body then
        pcall(function()
            local responseData = HttpService:JSONDecode(result.Body)
            if responseData and responseData.status == "success" then
                isMappingComplete = true
            end
        end)
    end

    updateSyncVisual(isMappingComplete and "done" or "idle")
end

task.spawn(function()
    reportPlayerName()
    while not isDestroyed and mappingAttempts < maxMappingAttempts and not isMappingComplete do
        task.wait(mappingInterval)
        reportPlayerName()
    end
end)

-- ============================================================================
-- Remotes & Teleport / Rejoin Fix
-- ============================================================================
local ServerBrowser = ReplicatedStorage:WaitForChild("__ServerBrowser")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CommF_ = Remotes:WaitForChild("CommF_")

local function normalizeJobIdForTeleport(rawJobId)
    local jobId = tostring(rawJobId or ""):gsub("%s+", "")
    if jobId == "" then
        return "", false
    end

    local isCurrentServer = (jobId:lower() == game.JobId:lower())
    if isCurrentServer then
        -- Blox Fruits __ServerBrowser rejects exact match `jobId == game.JobId`,
        -- while Roblox's server-side UUID parser is case-insensitive.
        -- Flipping case bypasses the equality check and rejoins the exact same server.
        if jobId == game.JobId then
            local flipped = jobId:upper()
            if flipped == game.JobId then
                flipped = jobId:lower()
            end
            return flipped, true
        end
    end

    return jobId, isCurrentServer
end

local function teleportToServer(rawJobId)
    local targetJobId, isSameServer = normalizeJobIdForTeleport(rawJobId)
    if targetJobId == "" then
        return false, "Empty Job ID"
    end

    local teleportStarted = false
    local tpConn = player.OnTeleport:Connect(function(state)
        if state == Enum.TeleportState.RequestedFromServer
            or state == Enum.TeleportState.Started
            or state == Enum.TeleportState.InProgress then
            teleportStarted = true
        end
    end)

    local success, err = pcall(function()
        ServerBrowser:InvokeServer("teleport", targetJobId)
    end)

    if success and isSameServer and not teleportStarted then
        -- Give the server a brief moment to emit RequestedFromServer
        local deadline = os.clock() + 1.5
        while not teleportStarted and os.clock() < deadline do
            task.wait(0.05)
        end
        -- Fallback if JobId had no alphabetic hex characters (extremely rare)
        if not teleportStarted then
            local doRejoin = Remotes:FindFirstChild("DoRejoin")
            if doRejoin and doRejoin:IsA("RemoteEvent") then
                pcall(function()
                    doRejoin:FireServer()
                end)
            end
        end
    end

    tpConn:Disconnect()

    if not success then
        warn("Teleport failed:", err)
        return false, err
    end
    return true
end

-- ============================================================================
-- Detect Current Sea
-- ============================================================================
local currentSea = nil
local function detectCurrentSea()
    local ok, sea = pcall(function()
        local util = ReplicatedStorage:FindFirstChild("Util")
        local realmModule = util and util:FindFirstChild("Realm")
        if realmModule then
            return require(realmModule).safeGetCurrentSeaAsync()
        end
        return nil
    end)
    if ok and (sea == "Sea1" or sea == "Sea2" or sea == "Sea3") then
        return sea
    end
    -- Fallback by known Blox Fruits PlaceIds
    local pid = game.PlaceId
    if pid == 2753915549 then
        return "Sea1"
    elseif pid == 4442272183 then
        return "Sea2"
    elseif pid == 7449423635 or pid == 100117331123089 then
        return "Sea3"
    end
    return nil
end

-- ============================================================================
-- Theme & Design Tokens
-- ============================================================================
local THEME = {
    Bg = Color3.fromRGB(13, 17, 24),
    BgTop = Color3.fromRGB(19, 25, 36),
    BgBottom = Color3.fromRGB(10, 13, 19),
    Surface = Color3.fromRGB(23, 29, 40),
    SurfaceHover = Color3.fromRGB(32, 40, 55),
    Stroke = Color3.fromRGB(58, 74, 98),
    StrokeActive = Color3.fromRGB(56, 189, 248),
    Text = Color3.fromRGB(241, 245, 249),
    TextMuted = Color3.fromRGB(148, 163, 184),
    TextDim = Color3.fromRGB(100, 116, 139),
    Cyan = Color3.fromRGB(56, 189, 248),
    Emerald = Color3.fromRGB(16, 185, 129),
    EmeraldBright = Color3.fromRGB(52, 211, 153),
    Blue = Color3.fromRGB(59, 130, 246),
    Amber = Color3.fromRGB(245, 158, 11),
    Orange = Color3.fromRGB(249, 115, 22),
    Violet = Color3.fromRGB(192, 132, 252),
    Danger = Color3.fromRGB(248, 113, 113),
}

local PANEL_W = 224
local PANEL_H = 162
local HANDLE_W = 24
local HANDLE_H = 68
local EDGE_MARGIN = 10
local PROXIMITY_X = 34
local PROXIMITY_Y = 24
local EXPANDED_PAD = 18
local COLLAPSE_DELAY = 0.35

local dockSide = "Left" -- "Left" or "Right"
local dockY = 60
local isExpanded = false
local isPinned = false
local isDragging = false
local leaveTimestamp = nil

-- ============================================================================
-- Helper UI Constructors
-- ============================================================================
local function makeCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = parent
    return c
end

local function makeStroke(parent, color, thickness, transparency)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = thickness or 1
    s.Transparency = transparency or 0.5
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = parent
    return s
end

local function tween(obj, info, props)
    local t = TweenService:Create(obj, info, props)
    t:Play()
    return t
end

local FAST_TWEEN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SLIDE_IN = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local SLIDE_OUT = TweenInfo.new(0.20, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local function addButtonHover(btn, baseColor, hoverColor, stroke, baseStrokeTrans, hoverStrokeTrans)
    track(btn.MouseEnter:Connect(function()
        tween(btn, FAST_TWEEN, { BackgroundColor3 = hoverColor })
        if stroke and hoverStrokeTrans then
            tween(stroke, FAST_TWEEN, { Transparency = hoverStrokeTrans })
        end
    end))
    track(btn.MouseLeave:Connect(function()
        tween(btn, FAST_TWEEN, { BackgroundColor3 = baseColor })
        if stroke and baseStrokeTrans then
            tween(stroke, FAST_TWEEN, { Transparency = baseStrokeTrans })
        end
    end))
end

-- ============================================================================
-- Build Modern Auto-Hide Edge Dock UI
-- ============================================================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ServerHopperGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 50
screenGui.Parent = playerGui

-- Collapsed Edge Handle (hugs the screen edge)
local handleBtn = Instance.new("TextButton")
handleBtn.Name = "EdgeHandle"
handleBtn.Size = UDim2.fromOffset(HANDLE_W + 6, HANDLE_H)
handleBtn.Position = UDim2.fromOffset(-6, dockY)
handleBtn.BackgroundColor3 = THEME.Bg
handleBtn.BackgroundTransparency = 0.12
handleBtn.BorderSizePixel = 0
handleBtn.AutoButtonColor = false
handleBtn.Text = ""
handleBtn.ZIndex = 2
handleBtn.Parent = screenGui
makeCorner(handleBtn, 9)
local handleStroke = makeStroke(handleBtn, THEME.Stroke, 1, 0.35)

local handleAccent = Instance.new("Frame")
handleAccent.Name = "AccentBar"
handleAccent.Size = UDim2.fromOffset(3, 30)
handleAccent.AnchorPoint = Vector2.new(0.5, 0.5)
handleAccent.Position = UDim2.new(1, -4, 0.5, 0)
handleAccent.BackgroundColor3 = THEME.EmeraldBright
handleAccent.BorderSizePixel = 0
handleAccent.ZIndex = 3
handleAccent.Parent = handleBtn
makeCorner(handleAccent, 2)

local handleCountTop = Instance.new("TextLabel")
handleCountTop.Size = UDim2.fromOffset(18, 14)
handleCountTop.Position = UDim2.fromOffset(6, 9)
handleCountTop.BackgroundTransparency = 1
handleCountTop.Text = "0"
handleCountTop.TextColor3 = THEME.EmeraldBright
handleCountTop.TextSize = 10
handleCountTop.Font = Enum.Font.GothamBold
handleCountTop.ZIndex = 3
handleCountTop.Parent = handleBtn

local handleDivider = Instance.new("Frame")
handleDivider.Size = UDim2.fromOffset(10, 1)
handleDivider.Position = UDim2.fromOffset(10, 24)
handleDivider.BackgroundColor3 = THEME.Stroke
handleDivider.BackgroundTransparency = 0.35
handleDivider.BorderSizePixel = 0
handleDivider.ZIndex = 3
handleDivider.Parent = handleBtn

local handleCountBot = Instance.new("TextLabel")
handleCountBot.Size = UDim2.fromOffset(18, 12)
handleCountBot.Position = UDim2.fromOffset(6, 26)
handleCountBot.BackgroundTransparency = 1
handleCountBot.Text = "12"
handleCountBot.TextColor3 = THEME.TextMuted
handleCountBot.TextSize = 8
handleCountBot.Font = Enum.Font.GothamMedium
handleCountBot.ZIndex = 3
handleCountBot.Parent = handleBtn

local handleChevron = Instance.new("TextLabel")
handleChevron.Size = UDim2.fromOffset(18, 16)
handleChevron.Position = UDim2.fromOffset(6, 44)
handleChevron.BackgroundTransparency = 1
handleChevron.Text = "›"
handleChevron.TextColor3 = THEME.Cyan
handleChevron.TextSize = 14
handleChevron.Font = Enum.Font.GothamBold
handleChevron.ZIndex = 3
handleChevron.Parent = handleBtn

-- Main Expanded Panel
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainPanel"
mainFrame.Size = UDim2.fromOffset(PANEL_W, PANEL_H)
mainFrame.Position = UDim2.fromOffset(-PANEL_W - 16, dockY)
mainFrame.BackgroundColor3 = THEME.Bg
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.ZIndex = 5
mainFrame.Parent = screenGui
makeCorner(mainFrame, 10)
local mainStroke = makeStroke(mainFrame, THEME.Stroke, 1, 0.35)

local bgGradient = Instance.new("UIGradient")
bgGradient.Color = ColorSequence.new(THEME.BgTop, THEME.BgBottom)
bgGradient.Rotation = 90
bgGradient.Parent = mainFrame

-- Top subtle accent highlight line
local topGlow = Instance.new("Frame")
topGlow.Size = UDim2.new(1, -24, 0, 1)
topGlow.Position = UDim2.fromOffset(12, 0)
topGlow.BackgroundColor3 = THEME.Cyan
topGlow.BackgroundTransparency = 0.55
topGlow.BorderSizePixel = 0
topGlow.ZIndex = 6
topGlow.Parent = mainFrame

-- ============================================================================
-- Row 1: Header (Draggable) - Prominent Place ID + Sync + Pin
-- ============================================================================
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, -16, 0, 24)
header.Position = UDim2.fromOffset(8, 8)
header.BackgroundTransparency = 1
header.ZIndex = 6
header.Parent = mainFrame

local statusDot = Instance.new("Frame")
statusDot.Size = UDim2.fromOffset(7, 7)
statusDot.AnchorPoint = Vector2.new(0, 0.5)
statusDot.Position = UDim2.new(0, 0, 0.5, 0)
statusDot.BackgroundColor3 = THEME.EmeraldBright
statusDot.BorderSizePixel = 0
statusDot.ZIndex = 7
statusDot.Parent = header
makeCorner(statusDot, 4)

local placeBtn = Instance.new("TextButton")
placeBtn.Name = "PlaceIdBtn"
placeBtn.Size = UDim2.fromOffset(152, 22)
placeBtn.AnchorPoint = Vector2.new(0, 0.5)
placeBtn.Position = UDim2.new(0, 11, 0.5, 0)
placeBtn.BackgroundColor3 = Color3.fromRGB(14, 44, 70)
placeBtn.BackgroundTransparency = 0.05
placeBtn.BorderSizePixel = 0
placeBtn.AutoButtonColor = false
placeBtn.Text = "ID: " .. tostring(game.PlaceId)
placeBtn.TextColor3 = Color3.fromRGB(130, 236, 255)
placeBtn.TextSize = 11
placeBtn.Font = Enum.Font.GothamBold
placeBtn.ZIndex = 7
placeBtn.Parent = header
makeCorner(placeBtn, 6)
local placeStroke = makeStroke(placeBtn, THEME.Cyan, 1, 0.25)
addButtonHover(placeBtn, Color3.fromRGB(14, 44, 70), Color3.fromRGB(20, 62, 96), placeStroke, 0.25, 0.05)

-- Manual Map Sync Button
local syncBtn = Instance.new("TextButton")
syncBtn.Name = "SyncBtn"
syncBtn.Size = UDim2.fromOffset(18, 18)
syncBtn.AnchorPoint = Vector2.new(1, 0.5)
syncBtn.Position = UDim2.new(1, -22, 0.5, 0)
syncBtn.BackgroundColor3 = THEME.Surface
syncBtn.BackgroundTransparency = 0.1
syncBtn.BorderSizePixel = 0
syncBtn.AutoButtonColor = false
syncBtn.Text = "↻"
syncBtn.TextColor3 = THEME.TextMuted
syncBtn.TextSize = 11
syncBtn.Font = Enum.Font.GothamBold
syncBtn.ZIndex = 7
syncBtn.Parent = header
makeCorner(syncBtn, 5)
local syncStroke = makeStroke(syncBtn, THEME.Stroke, 1, 0.45)

-- Pin Toggle Button
local pinBtn = Instance.new("TextButton")
pinBtn.Name = "PinBtn"
pinBtn.Size = UDim2.fromOffset(18, 18)
pinBtn.AnchorPoint = Vector2.new(1, 0.5)
pinBtn.Position = UDim2.new(1, 0, 0.5, 0)
pinBtn.BackgroundColor3 = THEME.Surface
pinBtn.BackgroundTransparency = 0.1
pinBtn.BorderSizePixel = 0
pinBtn.AutoButtonColor = false
pinBtn.Text = "○"
pinBtn.TextColor3 = THEME.TextMuted
pinBtn.TextSize = 10
pinBtn.Font = Enum.Font.GothamBold
pinBtn.ZIndex = 7
pinBtn.Parent = header
makeCorner(pinBtn, 5)
local pinStroke = makeStroke(pinBtn, THEME.Stroke, 1, 0.45)

updateSyncVisual = function(state)
    if isDestroyed then return end
    if state == "done" then
        syncBtn.TextColor3 = THEME.EmeraldBright
        syncStroke.Color = THEME.Emerald
        syncStroke.Transparency = 0.35
    elseif state == "syncing" then
        syncBtn.TextColor3 = THEME.Amber
        syncStroke.Color = THEME.Amber
        syncStroke.Transparency = 0.35
    else
        syncBtn.TextColor3 = THEME.TextMuted
        syncStroke.Color = THEME.Stroke
        syncStroke.Transparency = 0.45
    end
end

-- ============================================================================
-- Row 2: Job ID Input + Copy (auto-join on paste/Enter/FocusLost)
-- ============================================================================
local jobRow = Instance.new("Frame")
jobRow.Size = UDim2.new(1, -16, 0, 26)
jobRow.Position = UDim2.fromOffset(8, 38)
jobRow.BackgroundTransparency = 1
jobRow.ZIndex = 6
jobRow.Parent = mainFrame

local jobInputWrap = Instance.new("Frame")
jobInputWrap.Size = UDim2.fromOffset(166, 26)
jobInputWrap.Position = UDim2.fromOffset(0, 0)
jobInputWrap.BackgroundColor3 = THEME.Surface
jobInputWrap.BackgroundTransparency = 0.05
jobInputWrap.BorderSizePixel = 0
jobInputWrap.ClipsDescendants = true
jobInputWrap.ZIndex = 7
jobInputWrap.Parent = jobRow
makeCorner(jobInputWrap, 6)
local jobInputStroke = makeStroke(jobInputWrap, THEME.Stroke, 1, 0.45)

local jobIdInput = Instance.new("TextBox")
jobIdInput.Name = "JobIdInput"
jobIdInput.Size = UDim2.new(1, -12, 1, 0)
jobIdInput.Position = UDim2.fromOffset(6, 0)
jobIdInput.BackgroundTransparency = 1
jobIdInput.Text = ""
jobIdInput.PlaceholderText = "Paste Job ID..."
jobIdInput.PlaceholderColor3 = THEME.TextDim
jobIdInput.TextColor3 = THEME.Text
jobIdInput.TextSize = 10
jobIdInput.Font = Enum.Font.Code
jobIdInput.TextXAlignment = Enum.TextXAlignment.Left
jobIdInput.ClearTextOnFocus = false
jobIdInput.ZIndex = 8
jobIdInput.Parent = jobInputWrap

track(jobIdInput.Focused:Connect(function()
    tween(jobInputStroke, FAST_TWEEN, { Color = THEME.Cyan, Transparency = 0.1 })
end))
track(jobIdInput.FocusLost:Connect(function()
    tween(jobInputStroke, FAST_TWEEN, { Color = THEME.Stroke, Transparency = 0.45 })
end))

local copyBtn = Instance.new("TextButton")
copyBtn.Name = "CopyBtn"
copyBtn.Size = UDim2.fromOffset(38, 26)
copyBtn.Position = UDim2.fromOffset(170, 0)
copyBtn.BackgroundColor3 = THEME.Surface
copyBtn.BackgroundTransparency = 0.05
copyBtn.BorderSizePixel = 0
copyBtn.AutoButtonColor = false
copyBtn.Text = "Copy"
copyBtn.TextColor3 = THEME.Text
copyBtn.TextSize = 10
copyBtn.Font = Enum.Font.GothamBold
copyBtn.ZIndex = 7
copyBtn.Parent = jobRow
makeCorner(copyBtn, 6)
local copyStroke = makeStroke(copyBtn, THEME.Stroke, 1, 0.4)
addButtonHover(copyBtn, THEME.Surface, THEME.SurfaceHover, copyStroke, 0.4, 0.15)

-- ============================================================================
-- Row 3: Primary Actions (Rejoin | Hop Low)
-- ============================================================================
local actionRow = Instance.new("Frame")
actionRow.Size = UDim2.new(1, -16, 0, 28)
actionRow.Position = UDim2.fromOffset(8, 70)
actionRow.BackgroundTransparency = 1
actionRow.ZIndex = 6
actionRow.Parent = mainFrame

local rejoinBtn = Instance.new("TextButton")
rejoinBtn.Name = "RejoinBtn"
rejoinBtn.Size = UDim2.fromOffset(96, 28)
rejoinBtn.Position = UDim2.fromOffset(0, 0)
rejoinBtn.BackgroundColor3 = Color3.fromRGB(30, 58, 110)
rejoinBtn.BackgroundTransparency = 0.05
rejoinBtn.BorderSizePixel = 0
rejoinBtn.AutoButtonColor = false
rejoinBtn.Text = "↻ Rejoin"
rejoinBtn.TextColor3 = Color3.fromRGB(191, 219, 254)
rejoinBtn.TextSize = 11
rejoinBtn.Font = Enum.Font.GothamBold
rejoinBtn.ZIndex = 7
rejoinBtn.Parent = actionRow
makeCorner(rejoinBtn, 6)
local rejoinStroke = makeStroke(rejoinBtn, THEME.Blue, 1, 0.35)
addButtonHover(rejoinBtn, Color3.fromRGB(30, 58, 110), Color3.fromRGB(39, 77, 146), rejoinStroke, 0.35, 0.05)

local hopBtn = Instance.new("TextButton")
hopBtn.Name = "HopBtn"
hopBtn.Size = UDim2.fromOffset(106, 28)
hopBtn.Position = UDim2.fromOffset(102, 0)
hopBtn.BackgroundColor3 = Color3.fromRGB(13, 88, 66)
hopBtn.BackgroundTransparency = 0.05
hopBtn.BorderSizePixel = 0
hopBtn.AutoButtonColor = false
hopBtn.Text = "» Hop Low"
hopBtn.TextColor3 = Color3.fromRGB(167, 243, 208)
hopBtn.TextSize = 11
hopBtn.Font = Enum.Font.GothamBold
hopBtn.ZIndex = 7
hopBtn.Parent = actionRow
makeCorner(hopBtn, 6)
local hopStroke = makeStroke(hopBtn, THEME.Emerald, 1, 0.3)
addButtonHover(hopBtn, Color3.fromRGB(13, 88, 66), Color3.fromRGB(18, 116, 86), hopStroke, 0.3, 0.05)

-- ============================================================================
-- Row 4: Sea Travel Switcher (Sea 1 | Sea 2 | Sea 3)
-- ============================================================================
local seaRow = Instance.new("Frame")
seaRow.Size = UDim2.new(1, -16, 0, 26)
seaRow.Position = UDim2.fromOffset(8, 104)
seaRow.BackgroundTransparency = 1
seaRow.ZIndex = 6
seaRow.Parent = mainFrame

local seaButtons = {}
local seaConfigs = {
    { key = "Sea1", label = "Sea 1", short = "S1", remote = "TravelMain",      accent = THEME.Amber,  baseBg = Color3.fromRGB(54, 39, 16), hoverBg = Color3.fromRGB(78, 55, 20) },
    { key = "Sea2", label = "Sea 2", short = "S2", remote = "TravelDressrosa", accent = THEME.Orange, baseBg = Color3.fromRGB(58, 30, 18), hoverBg = Color3.fromRGB(84, 42, 22) },
    { key = "Sea3", label = "Sea 3", short = "S3", remote = "TravelZou",       accent = THEME.Violet, baseBg = Color3.fromRGB(46, 28, 64), hoverBg = Color3.fromRGB(66, 38, 92) },
}

for idx, cfg in ipairs(seaConfigs) do
    local btn = Instance.new("TextButton")
    btn.Name = cfg.key .. "Btn"
    btn.Size = UDim2.fromOffset(66, 26)
    btn.Position = UDim2.fromOffset((idx - 1) * 71, 0)
    btn.BackgroundColor3 = cfg.baseBg
    btn.BackgroundTransparency = 0.1
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Text = cfg.label
    btn.TextColor3 = cfg.accent
    btn.TextSize = 10
    btn.Font = Enum.Font.GothamBold
    btn.ZIndex = 7
    btn.Parent = seaRow
    makeCorner(btn, 6)
    local st = makeStroke(btn, cfg.accent, 1, 0.55)
    addButtonHover(btn, cfg.baseBg, cfg.hoverBg, st, 0.55, 0.15)
    seaButtons[cfg.key] = { btn = btn, stroke = st, cfg = cfg }
end

-- ============================================================================
-- Row 5: Compact Status & Live Info Footer
-- ============================================================================
local footerDivider = Instance.new("Frame")
footerDivider.Size = UDim2.new(1, -16, 0, 1)
footerDivider.Position = UDim2.fromOffset(8, 135)
footerDivider.BackgroundColor3 = THEME.Stroke
footerDivider.BackgroundTransparency = 0.65
footerDivider.BorderSizePixel = 0
footerDivider.ZIndex = 6
footerDivider.Parent = mainFrame

local footerRow = Instance.new("Frame")
footerRow.Size = UDim2.new(1, -16, 0, 18)
footerRow.Position = UDim2.fromOffset(8, 140)
footerRow.BackgroundTransparency = 1
footerRow.ZIndex = 6
footerRow.Parent = mainFrame

local seaBadge = Instance.new("TextLabel")
seaBadge.Name = "SeaBadge"
seaBadge.Size = UDim2.fromOffset(24, 16)
seaBadge.AnchorPoint = Vector2.new(0, 0.5)
seaBadge.Position = UDim2.new(0, 0, 0.5, 0)
seaBadge.BackgroundColor3 = THEME.Surface
seaBadge.BackgroundTransparency = 0.15
seaBadge.BorderSizePixel = 0
seaBadge.Text = "S?"
seaBadge.TextColor3 = THEME.Cyan
seaBadge.TextSize = 9
seaBadge.Font = Enum.Font.GothamBold
seaBadge.ZIndex = 7
seaBadge.Parent = footerRow
makeCorner(seaBadge, 4)
local seaBadgeStroke = makeStroke(seaBadge, THEME.Cyan, 1, 0.6)

local playerBadge = Instance.new("TextLabel")
playerBadge.Name = "PlayerBadge"
playerBadge.Size = UDim2.fromOffset(38, 16)
playerBadge.AnchorPoint = Vector2.new(0, 0.5)
playerBadge.Position = UDim2.new(0, 29, 0.5, 0)
playerBadge.BackgroundTransparency = 1
playerBadge.Text = "0/0"
playerBadge.TextColor3 = THEME.EmeraldBright
playerBadge.TextSize = 10
playerBadge.Font = Enum.Font.GothamBold
playerBadge.TextXAlignment = Enum.TextXAlignment.Left
playerBadge.ZIndex = 7
playerBadge.Parent = footerRow

local shortJob = tostring(game.JobId)
if #shortJob > 8 then
    shortJob = shortJob:sub(1, 7) .. "…"
end

local jobChipBtn = Instance.new("TextButton")
jobChipBtn.Name = "JobChipBtn"
jobChipBtn.Size = UDim2.fromOffset(62, 16)
jobChipBtn.AnchorPoint = Vector2.new(0, 0.5)
jobChipBtn.Position = UDim2.new(0, 68, 0.5, 0)
jobChipBtn.BackgroundTransparency = 1
jobChipBtn.Text = shortJob
jobChipBtn.TextColor3 = THEME.TextDim
jobChipBtn.TextSize = 9
jobChipBtn.Font = Enum.Font.Code
jobChipBtn.TextXAlignment = Enum.TextXAlignment.Left
jobChipBtn.ZIndex = 7
jobChipBtn.Parent = footerRow

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "StatusLabel"
statusLabel.Size = UDim2.fromOffset(76, 16)
statusLabel.AnchorPoint = Vector2.new(1, 0.5)
statusLabel.Position = UDim2.new(1, 0, 0.5, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Ready"
statusLabel.TextColor3 = THEME.EmeraldBright
statusLabel.TextSize = 9
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.TextXAlignment = Enum.TextXAlignment.Right
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.ZIndex = 7
statusLabel.Parent = footerRow

local function highlightActiveSea(seaKey)
    for key, item in pairs(seaButtons) do
        local active = (key == seaKey)
        item.stroke.Thickness = active and 1.5 or 1
        item.stroke.Transparency = active and 0.1 or 0.58
        item.btn.Text = active and ("• " .. item.cfg.label) or item.cfg.label
        if active then
            seaBadge.Text = item.cfg.short
            seaBadge.TextColor3 = item.cfg.accent
            seaBadgeStroke.Color = item.cfg.accent
        end
    end
end

-- ============================================================================
-- Status & Player Count Helpers
-- ============================================================================
local statusVersion = 0
local function updateStatus(text, color, autoResetSeconds)
    statusVersion = statusVersion + 1
    local myVer = statusVersion
    local col = color or THEME.EmeraldBright
    statusLabel.Text = text
    statusLabel.TextColor3 = col
    statusDot.BackgroundColor3 = col
    handleAccent.BackgroundColor3 = col

    if autoResetSeconds then
        task.delay(autoResetSeconds, function()
            if not isDestroyed and statusVersion == myVer then
                statusLabel.Text = "Ready"
                statusLabel.TextColor3 = THEME.EmeraldBright
                statusDot.BackgroundColor3 = THEME.EmeraldBright
                handleAccent.BackgroundColor3 = THEME.EmeraldBright
            end
        end)
    end
end

local function updatePlayerCount()
    local cur = #Players:GetPlayers()
    local maxP = Players.MaxPlayers
    playerBadge.Text = string.format("%d/%d", cur, maxP)
    handleCountTop.Text = tostring(cur)
    handleCountBot.Text = tostring(maxP)
end

updatePlayerCount()
track(Players.PlayerAdded:Connect(updatePlayerCount))
track(Players.PlayerRemoving:Connect(updatePlayerCount))

task.spawn(function()
    currentSea = detectCurrentSea()
    if currentSea and not isDestroyed then
        highlightActiveSea(currentSea)
    end
end)

-- ============================================================================
-- Edge Docking, Proximity Auto-Reveal & Smooth Dragging
-- ============================================================================
local function getViewportSize()
    local cam = workspace.CurrentCamera
    return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

local function getGuiInsetY()
    local inset = GuiService:GetGuiInset()
    return inset.Y
end

local function clampDockY(y)
    local vp = getViewportSize()
    local minY = math.min(60, math.floor(getGuiInsetY()) + 2)
    local maxY = math.max(minY, math.floor(vp.Y - PANEL_H - 8))
    return math.clamp(math.floor(y), minY, maxY)
end

local function updateHandleAlignment()
    if dockSide == "Left" then
        handleAccent.Position = UDim2.new(1, -4, 0.5, 0)
        handleCountTop.Position = UDim2.fromOffset(6, 9)
        handleDivider.Position = UDim2.fromOffset(10, 24)
        handleCountBot.Position = UDim2.fromOffset(6, 26)
        handleChevron.Position = UDim2.fromOffset(6, 44)
        handleChevron.Text = "›"
    else
        handleAccent.Position = UDim2.new(0, 4, 0.5, 0)
        handleCountTop.Position = UDim2.fromOffset(6, 9)
        handleDivider.Position = UDim2.fromOffset(10, 24)
        handleCountBot.Position = UDim2.fromOffset(6, 26)
        handleChevron.Position = UDim2.fromOffset(6, 44)
        handleChevron.Text = "‹"
    end
end

local function getTargetPositions()
    local vp = getViewportSize()
    local y = clampDockY(dockY)
    dockY = y
    local handleY = y

    if dockSide == "Left" then
        return {
            panelExpanded = UDim2.fromOffset(EDGE_MARGIN, y),
            panelCollapsed = UDim2.fromOffset(-PANEL_W - 14, y),
            handleVisible = UDim2.fromOffset(-6, handleY),
            handleHidden = UDim2.fromOffset(-HANDLE_W - 10, handleY),
        }
    else
        return {
            panelExpanded = UDim2.fromOffset(vp.X - PANEL_W - EDGE_MARGIN, y),
            panelCollapsed = UDim2.fromOffset(vp.X + 14, y),
            handleVisible = UDim2.fromOffset(vp.X - HANDLE_W, handleY),
            handleHidden = UDim2.fromOffset(vp.X + 10, handleY),
        }
    end
end

local function setExpanded(state, instant)
    if isExpanded == state and not instant then return end
    isExpanded = state
    leaveTimestamp = nil
    updateHandleAlignment()

    local pos = getTargetPositions()
    if instant then
        mainFrame.Position = state and pos.panelExpanded or pos.panelCollapsed
        handleBtn.Position = state and pos.handleHidden or pos.handleVisible
    else
        local info = state and SLIDE_IN or SLIDE_OUT
        tween(mainFrame, info, { Position = state and pos.panelExpanded or pos.panelCollapsed })
        tween(handleBtn, info, { Position = state and pos.handleHidden or pos.handleVisible })
    end
end

-- Initialize neatly collapsed to the left edge
setExpanded(false, true)

-- Mouse proximity auto-reveal loop (GetMouseLocation is in full-window coords)
track(RunService.Heartbeat:Connect(function()
    if isDestroyed or isDragging then return end

    local mouse = UserInputService:GetMouseLocation()
    local vp = getViewportSize()
    local insetY = getGuiInsetY()

    if not isExpanded then
        local handleY = dockY
        local nearX = (dockSide == "Left" and mouse.X <= PROXIMITY_X)
            or (dockSide == "Right" and mouse.X >= vp.X - PROXIMITY_X)
        local nearY = (mouse.Y >= handleY - PROXIMITY_Y) and (mouse.Y <= handleY + HANDLE_H + PROXIMITY_Y)
        if nearX and nearY then
            setExpanded(true, false)
        end
    else
        if isPinned or jobIdInput:IsFocused() then
            leaveTimestamp = nil
            return
        end

        local pPos = mainFrame.AbsolutePosition
        local pSize = mainFrame.AbsoluteSize
        local panelTopY = pPos.Y + insetY
        local minX = (dockSide == "Left") and 0 or (pPos.X - EXPANDED_PAD)
        local maxX = (dockSide == "Right") and vp.X or (pPos.X + pSize.X + EXPANDED_PAD)
        local minY = panelTopY - EXPANDED_PAD
        local maxY = panelTopY + pSize.Y + EXPANDED_PAD

        local inside = (mouse.X >= minX and mouse.X <= maxX and mouse.Y >= minY and mouse.Y <= maxY)
        if inside then
            leaveTimestamp = nil
        else
            if not leaveTimestamp then
                leaveTimestamp = os.clock()
            elseif os.clock() - leaveTimestamp >= COLLAPSE_DELAY then
                setExpanded(false, false)
            end
        end
    end
end))

-- Clicking/tapping edge handle also opens immediately
track(handleBtn.MouseButton1Click:Connect(function()
    setExpanded(true, false)
end))

-- Handle viewport resize smoothly
local cam = workspace.CurrentCamera
if cam then
    track(cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
        if not isDragging then
            setExpanded(isExpanded, true)
        end
    end))
end

-- Header drag: move vertically & auto-snap to Left or Right edge on release
local dragStartMouse, dragStartPos
track(header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        isDragging = true
        dragStartMouse = input.Position
        dragStartPos = mainFrame.Position

        local endConn
        endConn = input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                isDragging = false
                if endConn then endConn:Disconnect() end

                local vp = getViewportSize()
                local centerX = mainFrame.AbsolutePosition.X + PANEL_W * 0.5
                dockSide = (centerX > vp.X * 0.5) and "Right" or "Left"
                dockY = clampDockY(mainFrame.AbsolutePosition.Y + getGuiInsetY())
                updateHandleAlignment()
                local pos = getTargetPositions()
                tween(mainFrame, SLIDE_IN, { Position = pos.panelExpanded })
                handleBtn.Position = pos.handleHidden
            end
        end)
    end
end))

track(UserInputService.InputChanged:Connect(function(input)
    if not isDragging then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        local delta = input.Position - dragStartMouse
        local newX = dragStartPos.X.Offset + delta.X
        local newY = clampDockY(dragStartPos.Y.Offset + delta.Y)
        mainFrame.Position = UDim2.fromOffset(newX, newY)
    end
end))

-- ============================================================================
-- Core Feature Actions
-- ============================================================================
local isHopping = false
local lastJoinAttempt = 0

local function copyText(str, label)
    if type(setclipboard) == "function" then
        setclipboard(tostring(str))
        updateStatus(label or "Copied!", THEME.EmeraldBright, 1.5)
    else
        updateStatus("No clip!", THEME.Danger, 1.5)
    end
end

local function joinServerByJobId(rawJobId)
    local cleaned = tostring(rawJobId or ""):gsub("%s+", "")
    if cleaned == "" then return end
    if os.clock() - lastJoinAttempt < 0.75 then return end
    lastJoinAttempt = os.clock()

    local isRejoin = (cleaned:lower() == game.JobId:lower())
    updateStatus(isRejoin and "Rejoin..." or "Joining...", THEME.Amber)

    task.spawn(function()
        local ok = teleportToServer(cleaned)
        if not ok then
            updateStatus("Failed!", THEME.Danger, 2)
        end
    end)
end

local function ensureTeamSelected()
    if not player.Team then
        updateStatus("Team...", THEME.Amber)
        local ok = pcall(function()
            CommF_:InvokeServer("SetTeam", (env and env.Team) or "Pirates")
        end)
        if ok then
            local deadline = os.clock() + 4
            while not player.Team and os.clock() < deadline do
                task.wait(0.1)
            end
            if player.Team then
                updateStatus("Team OK", THEME.EmeraldBright)
                task.wait(0.35)
            end
        end
    end
end

local function travelToSea(cfg)
    local char = player.Character
    if char and char:GetAttribute("InCombat") then
        updateStatus("In Combat!", THEME.Danger, 2)
        return
    end

    updateStatus(cfg.label .. "...", cfg.accent)
    task.spawn(function()
        ensureTeamSelected()
        local ok = pcall(function()
            CommF_:InvokeServer(cfg.remote)
        end)
        if ok then
            updateStatus("→ " .. cfg.label, THEME.EmeraldBright, 3)
        else
            updateStatus("Failed!", THEME.Danger, 2)
        end
    end)
end

local function hopViaServerBrowserFallback()
    local ok, list = pcall(function()
        return ServerBrowser:InvokeServer("list")
    end)
    if not ok or type(list) ~= "table" then
        return nil
    end

    local bestJobId, bestCount = nil, math.huge
    for jobId, info in pairs(list) do
        if type(jobId) == "string" and jobId ~= game.JobId and type(info) == "table" then
            local c = tonumber(info.Count) or 99
            if c >= 1 and c < bestCount then
                bestCount = c
                bestJobId = jobId
            end
        end
    end
    return bestJobId, bestCount
end

local function hopToLowPlayerServer()
    if isHopping then return end
    isHopping = true
    updateStatus("Search...", THEME.Amber)

    task.spawn(function()
        local cursor = ""
        local suitableServers = {}
        local attempts = 0
        local maxAttempts = 5

        repeat
            attempts = attempts + 1
            local url = "https://games.roblox.com/v1/games/"
                .. tostring(game.PlaceId)
                .. "/servers/Public?sortOrder=Asc&limit=100&cursor="
                .. tostring(cursor)

            local success, result = pcall(function()
                return HttpService:JSONDecode(game:HttpGet(url))
            end)

            if success and type(result) == "table" and type(result.data) == "table" then
                for _, server in pairs(result.data) do
                    if type(server) == "table"
                        and server.playing
                        and server.id
                        and server.playing >= 1
                        and server.playing <= 2
                        and server.id ~= game.JobId then
                        table.insert(suitableServers, server)
                        updateStatus("Low " .. #suitableServers .. "/10", THEME.Amber)

                        if #suitableServers >= 10 then
                            updateStatus("Hopping!", THEME.EmeraldBright)
                            task.wait(0.6)
                            local ok = teleportToServer(suitableServers[10].id)
                            if not ok then
                                updateStatus("Failed!", THEME.Danger, 2)
                            end
                            isHopping = false
                            return
                        end
                    end
                end
                cursor = result.nextPageCursor or ""
            else
                task.wait(1.2)
                if attempts >= maxAttempts then
                    break
                end
            end
        until cursor == "" or attempts >= maxAttempts

        if #suitableServers > 0 then
            updateStatus("Hop #" .. #suitableServers, THEME.Amber)
            task.wait(0.6)
            local ok = teleportToServer(suitableServers[#suitableServers].id)
            if not ok then
                updateStatus("Failed!", THEME.Danger, 2)
            end
        else
            -- Smart fallback: use in-game __ServerBrowser list if Roblox public API rate-limited
            updateStatus("Fallback...", THEME.Cyan)
            local fbJob, fbCount = hopViaServerBrowserFallback()
            if fbJob then
                updateStatus("Join (" .. tostring(fbCount) .. "p)", THEME.EmeraldBright)
                task.wait(0.4)
                local ok = teleportToServer(fbJob)
                if not ok then
                    updateStatus("Failed!", THEME.Danger, 2)
                end
            else
                updateStatus("No srv!", THEME.Danger, 2)
            end
        end

        isHopping = false
    end)
end

-- ============================================================================
-- Bind Events
-- ============================================================================
track(TeleportService.TeleportInitFailed:Connect(function(_, teleportResult, errorMessage)
    warn("TeleportInitFailed:", tostring(teleportResult), errorMessage)
    updateStatus("TP Err!", THEME.Danger, 2.5)
    isHopping = false
end))

track(syncBtn.MouseButton1Click:Connect(function()
    isMappingComplete = false
    mappingAttempts = 0
    task.spawn(reportPlayerName)
end))

track(pinBtn.MouseButton1Click:Connect(function()
    isPinned = not isPinned
    pinBtn.Text = isPinned and "●" or "○"
    pinBtn.TextColor3 = isPinned and THEME.Cyan or THEME.TextMuted
    pinStroke.Color = isPinned and THEME.Cyan or THEME.Stroke
    pinStroke.Transparency = isPinned and 0.15 or 0.45
    updateStatus(isPinned and "Pinned" or "Auto-hide", THEME.Cyan, 1.2)
end))

track(copyBtn.MouseButton1Click:Connect(function()
    copyText(game.JobId, "Copied!")
    tween(copyStroke, FAST_TWEEN, { Color = THEME.EmeraldBright, Transparency = 0.1 })
    task.delay(0.8, function()
        if not isDestroyed then
            tween(copyStroke, FAST_TWEEN, { Color = THEME.Stroke, Transparency = 0.4 })
        end
    end)
end))

track(placeBtn.MouseButton1Click:Connect(function()
    copyText(game.PlaceId, "ID Copied!")
end))

track(jobChipBtn.MouseButton1Click:Connect(function()
    copyText(game.JobId, "Copied!")
end))

track(jobIdInput.FocusLost:Connect(function(enterPressed)
    local cleaned = jobIdInput.Text:gsub("%s+", "")
    if cleaned ~= "" and (enterPressed or cleaned ~= "") then
        joinServerByJobId(cleaned)
    end
end))

track(rejoinBtn.MouseButton1Click:Connect(function()
    joinServerByJobId(game.JobId)
end))

track(hopBtn.MouseButton1Click:Connect(hopToLowPlayerServer))

for _, cfg in ipairs(seaConfigs) do
    local item = seaButtons[cfg.key]
    track(item.btn.MouseButton1Click:Connect(function()
        travelToSea(cfg)
    end))
end

-- Register clean teardown for re-executions
env._ServerHopperCleanup = function()
    isDestroyed = true
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(connections)
    if screenGui and screenGui.Parent then
        screenGui:Destroy()
    end
end
