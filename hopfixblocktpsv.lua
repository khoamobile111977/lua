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
    if pid == 2753915549 or pid == 85211729168715 then
        return "Sea1"
    elseif pid == 4442272183 or pid == 79091703265657 then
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
local PANEL_H_TP = 330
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
local isTpOpen = false
local isDragging = false
local leaveTimestamp = nil

local function getCurrentPanelHeight()
    return isTpOpen and PANEL_H_TP or PANEL_H
end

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
placeBtn.Size = UDim2.fromOffset(138, 22)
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

-- Island TP Drawer Toggle Button
local tpBtn = Instance.new("TextButton")
tpBtn.Name = "TpToggleBtn"
tpBtn.Size = UDim2.fromOffset(30, 18)
tpBtn.AnchorPoint = Vector2.new(1, 0.5)
tpBtn.Position = UDim2.new(1, -22, 0.5, 0)
tpBtn.BackgroundColor3 = THEME.Surface
tpBtn.BackgroundTransparency = 0.1
tpBtn.BorderSizePixel = 0
tpBtn.AutoButtonColor = false
tpBtn.Text = "TP"
tpBtn.TextColor3 = THEME.Cyan
tpBtn.TextSize = 10
tpBtn.Font = Enum.Font.GothamBold
tpBtn.ZIndex = 7
tpBtn.Parent = header
makeCorner(tpBtn, 5)
local tpStroke = makeStroke(tpBtn, THEME.Cyan, 1, 0.45)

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

-- ============================================================================
-- Expandable Island TP Drawer (Hidden by default; toggled via TP button)
-- ============================================================================
local tpDrawer = Instance.new("Frame")
tpDrawer.Name = "TpDrawer"
tpDrawer.Size = UDim2.new(1, -16, 0, PANEL_H_TP - PANEL_H - 6)
tpDrawer.Position = UDim2.fromOffset(8, PANEL_H)
tpDrawer.BackgroundTransparency = 1
tpDrawer.Visible = false
tpDrawer.ZIndex = 6
tpDrawer.Parent = mainFrame

local tpDivider = Instance.new("Frame")
tpDivider.Size = UDim2.new(1, 0, 0, 1)
tpDivider.Position = UDim2.fromOffset(0, 0)
tpDivider.BackgroundColor3 = THEME.Stroke
tpDivider.BackgroundTransparency = 0.55
tpDivider.BorderSizePixel = 0
tpDivider.ZIndex = 6
tpDivider.Parent = tpDrawer

local tpHeaderRow = Instance.new("Frame")
tpHeaderRow.Size = UDim2.new(1, 0, 0, 20)
tpHeaderRow.Position = UDim2.fromOffset(0, 5)
tpHeaderRow.BackgroundTransparency = 1
tpHeaderRow.ZIndex = 6
tpHeaderRow.Parent = tpDrawer

local tpTitleLabel = Instance.new("TextLabel")
tpTitleLabel.Name = "TpTitleLabel"
tpTitleLabel.Size = UDim2.new(1, -54, 1, 0)
tpTitleLabel.Position = UDim2.fromOffset(0, 0)
tpTitleLabel.BackgroundTransparency = 1
tpTitleLabel.Text = "Islands"
tpTitleLabel.TextColor3 = THEME.TextMuted
tpTitleLabel.TextSize = 10
tpTitleLabel.Font = Enum.Font.GothamBold
tpTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
tpTitleLabel.ZIndex = 7
tpTitleLabel.Parent = tpHeaderRow

local stopTweenBtn = Instance.new("TextButton")
stopTweenBtn.Name = "StopTweenBtn"
stopTweenBtn.Size = UDim2.fromOffset(48, 18)
stopTweenBtn.AnchorPoint = Vector2.new(1, 0.5)
stopTweenBtn.Position = UDim2.new(1, 0, 0.5, 0)
stopTweenBtn.BackgroundColor3 = Color3.fromRGB(72, 24, 30)
stopTweenBtn.BackgroundTransparency = 0.1
stopTweenBtn.BorderSizePixel = 0
stopTweenBtn.AutoButtonColor = false
stopTweenBtn.Text = "Stop"
stopTweenBtn.TextColor3 = THEME.Danger
stopTweenBtn.TextSize = 9
stopTweenBtn.Font = Enum.Font.GothamBold
stopTweenBtn.Visible = false
stopTweenBtn.ZIndex = 7
stopTweenBtn.Parent = tpHeaderRow
makeCorner(stopTweenBtn, 5)
local stopTweenStroke = makeStroke(stopTweenBtn, THEME.Danger, 1, 0.35)
addButtonHover(stopTweenBtn, Color3.fromRGB(72, 24, 30), Color3.fromRGB(104, 32, 40), stopTweenStroke, 0.35, 0.1)

local islandScroll = Instance.new("ScrollingFrame")
islandScroll.Name = "IslandScroll"
islandScroll.Size = UDim2.new(1, 0, 1, -29)
islandScroll.Position = UDim2.fromOffset(0, 29)
islandScroll.BackgroundTransparency = 1
islandScroll.BorderSizePixel = 0
islandScroll.ScrollBarThickness = 3
islandScroll.ScrollBarImageColor3 = THEME.Cyan
islandScroll.ScrollBarImageTransparency = 0.35
islandScroll.CanvasSize = UDim2.fromOffset(0, 0)
islandScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
islandScroll.ZIndex = 7
islandScroll.Parent = tpDrawer

local islandListLayout = Instance.new("UIListLayout")
islandListLayout.SortOrder = Enum.SortOrder.LayoutOrder
islandListLayout.Padding = UDim.new(0, 4)
islandListLayout.Parent = islandScroll

local islandListPad = Instance.new("UIPadding")
islandListPad.PaddingRight = UDim.new(0, 5)
islandListPad.PaddingBottom = UDim.new(0, 2)
islandListPad.Parent = islandScroll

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

local populateIslandList = function() end

task.spawn(function()
    currentSea = detectCurrentSea()
    if currentSea and not isDestroyed then
        highlightActiveSea(currentSea)
        populateIslandList(currentSea)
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
    local maxY = math.max(minY, math.floor(vp.Y - getCurrentPanelHeight() - 8))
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

local setTpDrawerOpen = function() end

local function setExpanded(state, instant)
    if isExpanded == state and not instant then return end
    isExpanded = state
    leaveTimestamp = nil
    if not state and isTpOpen then
        setTpDrawerOpen(false, instant)
    end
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
-- Island Tween System (Supports Sea 1, Sea 2, Sea 3)
-- ============================================================================
local ISLANDS_BY_SEA = {
    Sea1 = {
        { name = "Starter Pirate",      cf = CFrame.new(1124, 18, 1396) },
        { name = "Starter Marine",      cf = CFrame.new(-2774, 57, 1935) },
        { name = "Middle Town",         cf = CFrame.new(-657, 10, 1570) },
        { name = "Jungle",              cf = CFrame.new(-1252, 19, 339) },
        { name = "Pirate Village",      cf = CFrame.new(-1094, 25, 3881) },
        { name = "Desert",              cf = CFrame.new(1016, 8, 4220) },
        { name = "Frozen Village",      cf = CFrame.new(1153, 19, -1177) },
        { name = "Marine Fortress",     cf = CFrame.new(-4844, 25, 4281) },
        { name = "Skylands (Lower)",    cf = CFrame.new(-4851, 927, -1021) },
        { name = "Skylands (Upper)",    cf = CFrame.new(-6139, 5549, 2103) },
        { name = "Prison",              cf = CFrame.new(4871, 10, 750) },
        { name = "Colosseum",           cf = CFrame.new(-1436, 34, -2703) },
        { name = "Magma Village",       cf = CFrame.new(-5335, 15, 8293) },
        { name = "Whirlpool (Fishman)", cf = CFrame.new(3931, 10, -1781) },
        { name = "Underwater City",     cf = CFrame.new(61379, 15, 1221) },
        { name = "Fountain City",       cf = CFrame.new(4946, 8, 3972) },
        { name = "North Pole",          cf = CFrame.new(422, 19, -3346) },
    },
    Sea2 = {
        { name = "Cafe",             cf = CFrame.new(-384, 77, 280) },
        { name = "Kingdom of Rose",  cf = CFrame.new(-387, 123, 1243) },
        { name = "Port (Dock)",      cf = CFrame.new(-14, 25, 2827) },
        { name = "Swan Mansion",     cf = CFrame.new(-394, 370, 687) },
        { name = "Factory",          cf = CFrame.new(430, 241, -434) },
        { name = "Colosseum",        cf = CFrame.new(-1837, 75, 1360) },
        { name = "Green Zone",       cf = CFrame.new(-2119, 66, -2695) },
        { name = "Graveyard",        cf = CFrame.new(-5407, 32, -771) },
        { name = "Dark Arena",       cf = CFrame.new(3807, 14, -3453) },
        { name = "Snow Mountain",    cf = CFrame.new(449, 403, -5346) },
        { name = "Hot & Cold (Fire)",cf = CFrame.new(-5779, 35, -5489) },
        { name = "Hot & Cold (Ice)", cf = CFrame.new(-6112, 33, -5215) },
        { name = "Cursed Ship",      cf = CFrame.new(826, 126, 32924) },
        { name = "Ice Castle",       cf = CFrame.new(5663, 33, -6112) },
        { name = "Forgotten Island", cf = CFrame.new(-3024, 241, -10197) },
        { name = "North Pole",       cf = CFrame.new(-5478, 19, 1504) },
    },
    Sea3 = {
        { name = "Port Town",         cf = CFrame.new(-335, 22, 5520) },
        { name = "Hydra Island",      cf = CFrame.new(5339, 1012, 229) },
        { name = "Hydra Arena",       cf = CFrame.new(3499, 66, 1719) },
        { name = "Dragon Dojo",       cf = CFrame.new(5704, 1171, 937) },
        { name = "Great Tree",        cf = CFrame.new(2193, 24, -6695) },
        { name = "Castle on the Sea", cf = CFrame.new(-5015, 321, -3005) },
        { name = "Mansion",           cf = CFrame.new(-12549, 344, -7488) },
        { name = "Floating Turtle",   cf = CFrame.new(-11337, 336, -10364) },
        { name = "Haunted Castle",    cf = CFrame.new(-9453, 144, 5529) },
        { name = "Peanut Land",       cf = CFrame.new(-2054, 39, -10214) },
        { name = "Ice Cream Land",    cf = CFrame.new(-879, 64, -10956) },
        { name = "Cake Land",         cf = CFrame.new(-1921, 39, -11931) },
        { name = "Chocolate Land",    cf = CFrame.new(157, 26, -12148) },
        { name = "Candy Land",        cf = CFrame.new(-1075, 19, -14222) },
        { name = "Tiki Outpost",      cf = CFrame.new(-16218, 15, 446) },
        { name = "Submerged Island",  cf = CFrame.new(11235, -2192, 9956) },
    },
}

local TWEEN_SPEED = 200 -- Verified infinite-distance zero-snapback speed (235+ exhausts server burst buffer at ~8.5s)
local tweenSessionId = 0
local isIslandTweening = false
local activeIslandName = nil
local activeBodyVel = nil
local noclipConn = nil
local islandRowItems = {}

local function getWaterSafeY()
    local map = workspace:FindFirstChild("Map")
    local wb = map and map:FindFirstChild("WaterBase-Plane")
    if wb and wb:IsA("BasePart") then
        return math.max(35, wb.Position.Y + (wb.Size.Y * 0.5) + 35)
    end
    return 35
end

local function setTweenNoclip(enabled)
    if enabled and not noclipConn then
        noclipConn = RunService.Stepped:Connect(function()
            if not isIslandTweening or isDestroyed then return end
            local char = player.Character
            if not char then return end
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then
                    part.CanCollide = false
                end
            end
        end)
    elseif not enabled and noclipConn then
        noclipConn:Disconnect()
        noclipConn = nil
    end
end

local function attachTweenLock(hrp)
    if activeBodyVel and activeBodyVel.Parent == hrp then
        activeBodyVel.Velocity = Vector3.zero
        return activeBodyVel
    end
    if activeBodyVel then
        pcall(function() activeBodyVel:Destroy() end)
        activeBodyVel = nil
    end
    local existing = hrp:FindFirstChild("_HopperTweenLock")
    if existing then existing:Destroy() end
    local bv = Instance.new("BodyVelocity")
    bv.Name = "_HopperTweenLock"
    bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bv.Velocity = Vector3.zero
    bv.P = 1e5
    bv.Parent = hrp
    activeBodyVel = bv
    return bv
end

local function updateTpVisuals()
    if isDestroyed then return end
    stopTweenBtn.Visible = isIslandTweening

    if isIslandTweening then
        tpBtn.BackgroundColor3 = Color3.fromRGB(13, 88, 66)
        tpBtn.TextColor3 = THEME.EmeraldBright
        tpStroke.Color = THEME.EmeraldBright
        tpStroke.Transparency = 0.05
    elseif isTpOpen then
        tpBtn.BackgroundColor3 = Color3.fromRGB(14, 54, 82)
        tpBtn.TextColor3 = Color3.fromRGB(186, 230, 253)
        tpStroke.Color = THEME.Cyan
        tpStroke.Transparency = 0.05
    else
        tpBtn.BackgroundColor3 = THEME.Surface
        tpBtn.TextColor3 = THEME.Cyan
        tpStroke.Color = THEME.Cyan
        tpStroke.Transparency = 0.45
    end

    for _, item in ipairs(islandRowItems) do
        local isActive = isIslandTweening and (item.island.name == activeIslandName)
        item.dot.BackgroundColor3 = isActive and THEME.EmeraldBright or THEME.Cyan
        item.stroke.Color = isActive and THEME.EmeraldBright or THEME.Stroke
        item.stroke.Transparency = isActive and 0.1 or 0.55
        item.btn.BackgroundColor3 = isActive and Color3.fromRGB(13, 62, 52) or THEME.Surface
        item.nameLbl.TextColor3 = isActive and THEME.EmeraldBright or THEME.Text
    end
end

local function stopIslandTween(silent)
    tweenSessionId = tweenSessionId + 1
    local wasMoving = isIslandTweening
    isIslandTweening = false
    activeIslandName = nil
    if activeBodyVel then
        pcall(function() activeBodyVel:Destroy() end)
        activeBodyVel = nil
    end
    setTweenNoclip(false)
    updateTpVisuals()
    if wasMoving and not silent and not isDestroyed then
        updateStatus("Stopped", THEME.Amber, 1.5)
    end
end

local function startIslandTween(island)
    if not island or typeof(island.cf) ~= "CFrame" then return end

    -- Clicking the already-active island toggles tween off
    if isIslandTweening and activeIslandName == island.name then
        stopIslandTween(false)
        return
    end

    stopIslandTween(true)
    tweenSessionId = tweenSessionId + 1
    local mySession = tweenSessionId
    isIslandTweening = true
    activeIslandName = island.name
    updateTpVisuals()
    updateStatus("TP " .. island.name, THEME.Cyan)

    task.spawn(function()
        ensureTeamSelected()
        if isDestroyed or tweenSessionId ~= mySession then return end

        local targetPos = island.cf.Position
        local isDeepSubmerged = (targetPos.Y < -50)
        local finalPos = isDeepSubmerged and targetPos or Vector3.new(targetPos.X, math.max(targetPos.Y, 12), targetPos.Z)
        local safeY = getWaterSafeY()
        local lastStatusTick = 0

        while not isDestroyed and isIslandTweening and tweenSessionId == mySession do
            local char = player.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local hrp = char and char:FindFirstChild("HumanoidRootPart")

            if not (char and hum and hrp) or hum.Health <= 0 then
                setTweenNoclip(false)
                if activeBodyVel then
                    pcall(function() activeBodyVel:Destroy() end)
                    activeBodyVel = nil
                end
                updateStatus("Respawn...", THEME.Danger)
                task.wait(0.3)
                continue
            end

            if hum.Sit or hum.SeatPart ~= nil then
                hum.Sit = false
                pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
                hrp.CFrame = hrp.CFrame + Vector3.new(0, 5, 0)
            end

            if hum:GetState() == Enum.HumanoidStateType.Swimming then
                pcall(function() hum:ChangeState(Enum.HumanoidStateType.Freefall) end)
            end

            setTweenNoclip(true)
            attachTweenLock(hrp)

            local curPos = hrp.Position
            local totalDist = (finalPos - curPos).Magnitude

            if totalDist <= 10 then
                hrp.CFrame = CFrame.new(finalPos)
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
                stopIslandTween(true)
                updateStatus("Arrived!", THEME.EmeraldBright, 2)
                return
            end

            local horizDist = Vector3.new(finalPos.X - curPos.X, 0, finalPos.Z - curPos.Z).Magnitude
            local desiredGoal
            if horizDist > 25 then
                if curPos.Y < safeY - 2 and not isDeepSubmerged then
                    desiredGoal = Vector3.new(curPos.X, safeY + 6, curPos.Z)
                else
                    local flightY = isDeepSubmerged and math.max(safeY, curPos.Y) or math.max(safeY, finalPos.Y)
                    desiredGoal = Vector3.new(finalPos.X, flightY, finalPos.Z)
                end
            else
                desiredGoal = finalPos
            end

            local dt = RunService.Heartbeat:Wait()
            dt = math.min(dt, 0.05)
            if not hrp.Parent or tweenSessionId ~= mySession then break end

            local stepVec = desiredGoal - hrp.Position
            local stepDist = stepVec.Magnitude
            local moveDist = math.min(stepDist, TWEEN_SPEED * dt)

            if stepDist > 0.01 then
                local nextPos = hrp.Position + (stepVec / stepDist) * moveDist
                if horizDist > 28 and not isDeepSubmerged and nextPos.Y < safeY then
                    nextPos = Vector3.new(nextPos.X, safeY, nextPos.Z)
                end
                hrp.CFrame = CFrame.new(nextPos)
            end

            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero

            local now = os.clock()
            if now - lastStatusTick >= 0.2 then
                lastStatusTick = now
                updateStatus(string.format("%dm", math.floor(totalDist)), THEME.Cyan)
            end
        end

        if tweenSessionId == mySession then
            stopIslandTween(true)
        end
    end)
end

local function formatDistance(dist)
    if dist >= 1000 then
        return string.format("%.1fk", dist / 1000)
    end
    return string.format("%dm", math.floor(dist))
end

local function buildIslandListForSea(seaKey)
    local list = {}
    local curated = ISLANDS_BY_SEA[seaKey]
    if curated then
        for _, entry in ipairs(curated) do
            table.insert(list, { name = entry.name, cf = entry.cf })
        end
    end

    -- Enrich with any live PlayerSpawns not already covered (future-proof across updates)
    local wo = workspace:FindFirstChild("_WorldOrigin")
    local spawns = wo and wo:FindFirstChild("PlayerSpawns")
    local folder = spawns and (spawns:FindFirstChild("Marines") or spawns:FindFirstChild("Pirates") or spawns:GetChildren()[1])
    if folder then
        for _, sp in ipairs(folder:GetChildren()) do
            local pos = sp:IsA("BasePart") and sp.Position or (sp:IsA("Model") and sp:GetPivot().Position)
            if pos then
                local nearExisting = false
                for _, item in ipairs(list) do
                    if (item.cf.Position - pos).Magnitude < 650 then
                        nearExisting = true
                        break
                    end
                end
                if not nearExisting then
                    local cleanName = sp.Name:gsub("(%l)(%u)", "%1 %2")
                    table.insert(list, { name = cleanName, cf = CFrame.new(pos + Vector3.new(0, 4, 0)) })
                end
            end
        end
    end

    return list
end

populateIslandList = function(seaKey)
    if isDestroyed then return end
    for _, child in ipairs(islandScroll:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end
    table.clear(islandRowItems)

    local seaDisplay = (seaKey == "Sea1" and "Sea 1")
        or (seaKey == "Sea2" and "Sea 2")
        or (seaKey == "Sea3" and "Sea 3")
        or "Current Sea"
    tpTitleLabel.Text = "Islands · " .. seaDisplay

    local islands = buildIslandListForSea(seaKey)
    for idx, island in ipairs(islands) do
        local row = Instance.new("TextButton")
        row.Name = "Island_" .. tostring(idx)
        row.LayoutOrder = idx
        row.Size = UDim2.new(1, 0, 0, 24)
        row.BackgroundColor3 = THEME.Surface
        row.BackgroundTransparency = 0.08
        row.BorderSizePixel = 0
        row.AutoButtonColor = false
        row.Text = ""
        row.ZIndex = 8
        row.Parent = islandScroll
        makeCorner(row, 5)
        local rowStroke = makeStroke(row, THEME.Stroke, 1, 0.55)

        local dot = Instance.new("Frame")
        dot.Size = UDim2.fromOffset(5, 5)
        dot.AnchorPoint = Vector2.new(0, 0.5)
        dot.Position = UDim2.new(0, 7, 0.5, 0)
        dot.BackgroundColor3 = THEME.Cyan
        dot.BorderSizePixel = 0
        dot.ZIndex = 9
        dot.Parent = row
        makeCorner(dot, 3)

        local nameLbl = Instance.new("TextLabel")
        nameLbl.Size = UDim2.new(1, -54, 1, 0)
        nameLbl.Position = UDim2.fromOffset(17, 0)
        nameLbl.BackgroundTransparency = 1
        nameLbl.Text = island.name
        nameLbl.TextColor3 = THEME.Text
        nameLbl.TextSize = 10
        nameLbl.Font = Enum.Font.GothamMedium
        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
        nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
        nameLbl.ZIndex = 9
        nameLbl.Parent = row

        local distLbl = Instance.new("TextLabel")
        distLbl.Size = UDim2.fromOffset(34, 16)
        distLbl.AnchorPoint = Vector2.new(1, 0.5)
        distLbl.Position = UDim2.new(1, -6, 0.5, 0)
        distLbl.BackgroundTransparency = 1
        distLbl.Text = "--"
        distLbl.TextColor3 = THEME.TextDim
        distLbl.TextSize = 9
        distLbl.Font = Enum.Font.Code
        distLbl.TextXAlignment = Enum.TextXAlignment.Right
        distLbl.ZIndex = 9
        distLbl.Parent = row

        track(row.MouseEnter:Connect(function()
            if not (isIslandTweening and activeIslandName == island.name) then
                tween(row, FAST_TWEEN, { BackgroundColor3 = THEME.SurfaceHover })
                tween(rowStroke, FAST_TWEEN, { Transparency = 0.2 })
            end
        end))
        track(row.MouseLeave:Connect(function()
            if not (isIslandTweening and activeIslandName == island.name) then
                tween(row, FAST_TWEEN, { BackgroundColor3 = THEME.Surface })
                tween(rowStroke, FAST_TWEEN, { Transparency = 0.55 })
            end
        end))
        track(row.MouseButton1Click:Connect(function()
            startIslandTween(island)
        end))

        table.insert(islandRowItems, {
            island = island,
            btn = row,
            stroke = rowStroke,
            dot = dot,
            nameLbl = nameLbl,
            distLbl = distLbl,
        })
    end

    updateTpVisuals()
end

local function refreshIslandDistances()
    if not isTpOpen or isDestroyed then return end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local pos = hrp.Position
    for _, item in ipairs(islandRowItems) do
        local d = (item.island.cf.Position - pos).Magnitude
        item.distLbl.Text = formatDistance(d)
    end
end

setTpDrawerOpen = function(open, instant)
    if isTpOpen == open and not instant then return end
    isTpOpen = open

    if open and #islandRowItems == 0 then
        populateIslandList(currentSea or detectCurrentSea())
    end

    local targetH = getCurrentPanelHeight()
    local newY = clampDockY(dockY)
    dockY = newY
    local pos = getTargetPositions()

    if open then
        tpDrawer.Visible = true
        refreshIslandDistances()
    end

    if instant then
        mainFrame.Size = UDim2.fromOffset(PANEL_W, targetH)
        if isExpanded then
            mainFrame.Position = pos.panelExpanded
        end
        if not open then
            tpDrawer.Visible = false
        end
    else
        local info = open and SLIDE_IN or SLIDE_OUT
        local anim = tween(mainFrame, info, {
            Size = UDim2.fromOffset(PANEL_W, targetH),
            Position = isExpanded and pos.panelExpanded or pos.panelCollapsed,
        })
        if not open then
            anim.Completed:Once(function()
                if not isTpOpen and not isDestroyed then
                    tpDrawer.Visible = false
                end
            end)
        end
    end

    updateTpVisuals()
end

-- Lightweight live distance refresh only while TP drawer is open
task.spawn(function()
    while not isDestroyed do
        if isTpOpen and isExpanded then
            refreshIslandDistances()
        end
        task.wait(0.5)
    end
end)

-- ============================================================================
-- Bind Events
-- ============================================================================
track(TeleportService.TeleportInitFailed:Connect(function(_, teleportResult, errorMessage)
    warn("TeleportInitFailed:", tostring(teleportResult), errorMessage)
    updateStatus("TP Err!", THEME.Danger, 2.5)
    isHopping = false
end))

track(tpBtn.MouseButton1Click:Connect(function()
    setTpDrawerOpen(not isTpOpen, false)
end))

track(stopTweenBtn.MouseButton1Click:Connect(function()
    stopIslandTween(false)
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
    stopIslandTween(true)
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(connections)
    if screenGui and screenGui.Parent then
        screenGui:Destroy()
    end
end
