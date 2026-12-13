--[[
    ============================================================
    RO-NETRIUM MINI: SILENT AIM (NO OVERFLOW / LIGHT) - V2
    Powered by: Zaycapcay & Exterminate0
    V2: Mobile tap-to-aim, animated Kill Notifications
    (Lucide skull icon, 4 themes, queue), Team Check,
    Target Priority, FOV circle, Target Highlight.
    Removed: Ignore Screen Check + Redirect Executor Calls.
    ============================================================
]]

-- // [0] ENV + CLEANUP
local AimEnv = (typeof(getgenv) == "function" and getgenv()) or _G

if AimEnv.RN_MiniConns then
    for _, c in ipairs(AimEnv.RN_MiniConns) do pcall(function() c:Disconnect() end) end
end
AimEnv.RN_MiniConns = {}

-- restore callbacks (metatable hook, KillNotify hook, visuals) get collected here
AimEnv.RN_RestoreFns = AimEnv.RN_RestoreFns or {}

if type(AimEnv.RN_MiniRestore) == "function" then
    pcall(AimEnv.RN_MiniRestore)
    AimEnv.RN_MiniRestore = nil
end
AimEnv.RN_MiniHooked = nil

if AimEnv.RN_MiniWin then
    pcall(function() AimEnv.RN_MiniWin:Destroy() end)
    AimEnv.RN_MiniWin = nil
end

do
    local parents = {}
    pcall(function() table.insert(parents, game:GetService("CoreGui")) end)
    pcall(function()
        local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
        if pg then table.insert(parents, pg) end
    end)
    if typeof(gethui) == "function" then
        pcall(function() local h = gethui(); if h then table.insert(parents, h) end end)
    end
    for _, p in ipairs(parents) do
        pcall(function()
            for _, name in ipairs({ "MonkeHubV4", "MonkeNotifiesV4", "RN_MiniKillNotify", "RN_Mini_FOV" }) do
                local g = p:FindFirstChild(name)
                if g then g:Destroy() end
            end
        end)
    end
    pcall(function()
        local f = game:GetService("Workspace"):FindFirstChild("RN_Mini_SA")
        if f then f:Destroy() end
    end)
end

-- Track a connection so re-execution cleans everything up
local function trackConn(conn)
    if conn then AimEnv.RN_MiniConns[#AimEnv.RN_MiniConns + 1] = conn end
    return conn
end

-- // [1] SERVICES
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
local ShootGun = Remotes and Remotes:FindFirstChild("ShootGun")

local IS_MOBILE = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

-- // [2] STATE
local S = {
    Enabled = false,
    AimPart = "Torso",
    MaxDist = 0,
    WallCheck = true,
    TeamCheck = true,                    -- only target the opposite team
    Priority = "Nearest to Crosshair",   -- / "Lowest Health" / "Nearest Distance"
    FOVSize = 0,                         -- 0 = unlimited (PC only)
    ShowFOV = false,
    ShowHighlight = false,
}
local lastReason = "idle"
local lastTargetName = "none"

-- // [3] REMOTE RESOLVER (background loop - never runs inside the hook)
task.spawn(function()
    while true do
        if not ShootGun or not ShootGun.Parent then
            pcall(function()
                local r = ReplicatedStorage:FindFirstChild("Remotes")
                local g = r and r:FindFirstChild("ShootGun")
                if g then ShootGun = g end
            end)
        end
        task.wait(2)
    end
end)

-- // [4] PAD CACHE (Vector3 only -> namecall-free nearPad)
local padPos = {}
local function scanPads()
    local ok, all = pcall(function() return Workspace:GetDescendants() end)
    if not ok or type(all) ~= "table" then return end
    local found = {}
    for i = 1, #all do
        local d = all[i]
        if d:IsA("BasePart") then
            local n = d.Name
            if string.find(n, "Pad", 1, true) or string.find(n, "pad", 1, true) then
                found[#found + 1] = d.Position
            end
        end
        if i % 800 == 0 then task.wait() end
    end
    padPos = found
end
task.spawn(function()
    task.wait(1)
    pcall(scanPads)
    while true do
        task.wait(30)
        pcall(scanPads)
    end
end)

local function nearPad(pos)
    for i = 1, #padPos do
        if (pos - padPos[i]).Magnitude <= 130 then return true end
    end
    return false
end

-- // [5] TEAM / TOOL
local LOBBY = {
    lobby = true, choosing = true, choose = true, spectator = true, spectators = true,
    watching = true, watch = true, waiting = true, wait = true,
    none = true, afk = true, menu = true, idle = true,
}
local function teamOk(p)
    local t = p.Team
    if not t then return false end
    local n = string.lower(tostring(t.Name or ""))
    return n ~= "" and not LOBBY[n]
end

local function isKnife(t)
    if not t:IsA("Tool") then return false end
    if t:GetAttribute("ThrowSpeed") ~= nil then return true end
    local n = string.lower(t.Name)
    return n:find("knife") or n:find("blade") or n:find("karambit") or n:find("bayonet")
end

local function isGun(t)
    if not t:IsA("Tool") then return false end
    if isKnife(t) then return false end
    if t:GetAttribute("Cooldown") ~= nil then return true end
    local n = string.lower(t.Name)
    return n:find("gun") or n:find("pistol") or n:find("revolver") or n:find("shotgun")
        or n:find("rifle") or n:find("deagle") or n:find("glock") or n:find("usp")
        or n:find("awp") or n:find("ak") or n:find("m4")
end

local function heldGun()
    local char = LocalPlayer.Character
    local held = char and char:FindFirstChildOfClass("Tool")
    return (held and isGun(held)) and held or nil
end

local function myMatchRoot()
    if not teamOk(LocalPlayer) then return nil, "no team / lobby" end
    local char = LocalPlayer.Character
    if not char or not char:IsDescendantOf(Workspace) then return nil, "no character" end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then return nil, "no humanoid/root" end
    if hum.Health <= 0 then return nil, "dead" end
    if nearPad(root.Position) then return nil, "near spawn pad" end
    return root
end

-- // [6] AIM HELPERS
local insetCached = Vector2.new(0, 0)
pcall(function() insetCached = GuiService:GetGuiInset() end)
task.spawn(function()
    while true do
        task.wait(10)
        pcall(function() insetCached = GuiService:GetGuiInset() end)
    end
end)

-- MOBILE: remember the latest tap so the shot follows the finger.
-- Tap anywhere - the enemy nearest your tap gets hit (FOV never restricts it).
local lastTapPos, lastTapAt = nil, 0
trackConn(UserInputService.TouchStarted:Connect(function(touches)
    local t = touches and touches[1]
    if t then
        lastTapPos = Vector2.new(t.Position.X, t.Position.Y)
        lastTapAt = os.clock()
    end
end))

local TAP_WINDOW = 0.4 -- a fresh tap steers the aim for this long

local function aimCenter()
    local cam = Workspace.CurrentCamera
    if not cam then return Vector2.new(0, 0) end
    if IS_MOBILE then
        if lastTapPos and (os.clock() - lastTapAt) <= TAP_WINDOW then
            return Vector2.new(lastTapPos.X + insetCached.X, lastTapPos.Y + insetCached.Y)
        end
        return cam.ViewportSize / 2
    end
    local m = UserInputService:GetMouseLocation()
    return Vector2.new(m.X + insetCached.X, m.Y + insetCached.Y)
end

local PART_LISTS = {
    Head = { "Head", "HumanoidRootPart" },
    Arm  = { "RightUpperArm", "RightLowerArm", "RightHand", "Right Arm",
             "LeftUpperArm", "LeftLowerArm", "LeftHand", "Left Arm", "HumanoidRootPart" },
    Leg  = { "RightUpperLeg", "RightLowerLeg", "RightFoot", "Right Leg",
             "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "Left Leg", "HumanoidRootPart" },
    Torso = { "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart" },
}

local function getAimPart(char)
    local list = PART_LISTS[S.AimPart] or PART_LISTS.Torso
    for i = 1, #list do
        local p = char:FindFirstChild(list[i])
        if p and p:IsA("BasePart") then return p end
    end
    return nil
end

-- reuse one scratch table (no new table per call)
local scratch = {}
local function firstOnScreen(cam, char, root)
    local n = 0
    local ap = getAimPart(char)
    if ap then n += 1 scratch[n] = ap end
    local t2 = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    if t2 and t2 ~= ap then n += 1 scratch[n] = t2 end
    local h2 = char:FindFirstChild("Head")
    if h2 and h2 ~= ap and h2 ~= t2 then n += 1 scratch[n] = h2 end
    if root and root ~= ap and root ~= t2 and root ~= h2 then n += 1 scratch[n] = root end

    for i = 1, n do
        local p = scratch[i]
        if p and p.Parent then
            local sp, on = cam:WorldToViewportPoint(p.Position)
            if on and sp.Z > 0 then
                return p, Vector2.new(sp.X, sp.Y)
            end
        end
    end
    return nil
end

-- [PERF] reuse RaycastParams + ignore table
local rpShared = RaycastParams.new()
rpShared.FilterType = Enum.RaycastFilterType.Exclude
rpShared.IgnoreWater = true
local ignoreBuf = {}

local function saVisible(origin, part, targetChar, myChar, cam)
    if not part or not part.Parent then return false end
    ignoreBuf[1], ignoreBuf[2] = myChar, cam
    local count = 2
    local from = origin
    for _ = 1, 4 do
        local dir = part.Position - from
        if dir.Magnitude <= 0.05 then return true end
        for i = count + 1, #ignoreBuf do ignoreBuf[i] = nil end
        rpShared.FilterDescendantsInstances = ignoreBuf
        local hit = Workspace:Raycast(from, dir, rpShared)
        if not hit or not hit.Instance then return false end
        local inst = hit.Instance
        if inst:IsDescendantOf(targetChar) then return true end
        if (not inst.CanCollide) or inst.Transparency >= 0.9 then
            count += 1
            ignoreBuf[count] = inst
            from = hit.Position + dir.Unit * 0.05
        else
            return false
        end
    end
    return false
end

-- // [6b] FOV CIRCLE VISUAL (desktop only - follows the mouse)
local fovGui, fovCircle
do
    fovGui = Instance.new("ScreenGui")
    fovGui.Name = "RN_Mini_FOV"
    fovGui.ResetOnSpawn = false
    fovGui.DisplayOrder = 500
    fovGui.IgnoreGuiInset = true
    local parented = false
    pcall(function()
        if typeof(gethui) == "function" then
            local h = gethui()
            if h then fovGui.Parent = h parented = true end
        end
    end)
    if not parented then
        pcall(function() fovGui.Parent = game:GetService("CoreGui") parented = true end)
    end
    if not fovGui.Parent then
        pcall(function() fovGui.Parent = LocalPlayer:FindFirstChild("PlayerGui") end)
    end

    fovCircle = Instance.new("Frame")
    fovCircle.Name = "Circle"
    fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
    fovCircle.Position = UDim2.fromOffset(-500, -500)
    fovCircle.Size = UDim2.fromOffset(240, 240)
    fovCircle.BackgroundTransparency = 1
    fovCircle.BorderSizePixel = 0
    fovCircle.Visible = false
    fovCircle.Parent = fovGui

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = fovCircle

    local st = Instance.new("UIStroke")
    st.Color = Color3.fromRGB(235, 45, 65)
    st.Thickness = 1.5
    st.Transparency = 0.35
    st.Parent = fovCircle

    table.insert(AimEnv.RN_RestoreFns, function() pcall(function() fovGui:Destroy() end) end)
end

task.spawn(function()
    while true do
        task.wait(0.03)
        if not fovGui or not fovGui.Parent then break end
        local show = S.ShowFOV and (not IS_MOBILE) and (S.FOVSize > 0)
        if show then
            local cam = Workspace.CurrentCamera
            if cam then
                local c = aimCenter()
                fovCircle.Position = UDim2.fromOffset(math.floor(c.X), math.floor(c.Y))
                local d = math.floor(S.FOVSize * 2)
                fovCircle.Size = UDim2.fromOffset(d, d)
                fovCircle.Visible = true
            end
        else
            fovCircle.Visible = false
        end
    end
end)

-- // [7] TARGET (lightweight, capped for performance)
local function computeTarget()
    local myRoot, why = myMatchRoot()
    if not myRoot then lastReason = why or "no root" return nil end
    if not heldGun() then lastReason = "not holding gun" return nil end
    local cam = Workspace.CurrentCamera
    if not cam then lastReason = "no camera" return nil end

    local myChar = LocalPlayer.Character
    local myTeam = LocalPlayer.Team
    local center = aimCenter()
    local origin = myRoot.Position + Vector3.new(0, 1.5, 0)
    local maxDist = (S.MaxDist and S.MaxDist > 0) and S.MaxDist or math.huge

    local cands, nc = {}, 0
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and teamOk(plr) then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local rt = char and char:FindFirstChild("HumanoidRootPart")
            if char and hum and rt and hum.Health > 0 then
                local d3 = (rt.Position - myRoot.Position).Magnitude
                if d3 <= maxDist and not nearPad(rt.Position) then
                    local part, sp = firstOnScreen(cam, char, rt)
                    if part and sp then
                        nc += 1
                        cands[nc] = { char = char, plr = plr, hp = hum.Health,
                                      root = rt, part = part, sp = sp, team = plr.Team, d3 = d3 }
                    end
                end
            end
        end
    end
    if nc == 0 then lastReason = "no valid enemy" return nil end

    -- final list: opposite team only (Team Check ON) or everyone (OFF)
    local list, nl = {}, 0
    if S.TeamCheck then
        local oppTeam, oppD
        for i = 1, nc do
            local c = cands[i]
            if c.team ~= myTeam and (not oppD or c.d3 < oppD) then
                oppD, oppTeam = c.d3, c.team
            end
        end
        if not oppTeam then lastReason = "same team only" return nil end
        for i = 1, nc do
            local c = cands[i]
            if c.team == oppTeam then
                c.aimDist = (c.sp - center).Magnitude
                nl += 1 list[nl] = c
            end
        end
    else
        for i = 1, nc do
            local c = cands[i]
            c.aimDist = (c.sp - center).Magnitude
            nl += 1 list[nl] = c
        end
    end
    if nl == 0 then lastReason = "no targets after team check" return nil end

    -- FOV gate (desktop only - mobile taps are never restricted)
    if not IS_MOBILE and S.FOVSize > 0 then
        local fl, fn = {}, 0
        for i = 1, nl do
            if list[i].aimDist <= S.FOVSize then fn += 1 fl[fn] = list[i] end
        end
        list, nl = fl, fn
        if nl == 0 then lastReason = "out of FOV" return nil end
    end

    -- Target Priority
    if S.Priority == "Lowest Health" then
        table.sort(list, function(a, b) return a.hp < b.hp end)
    elseif S.Priority == "Nearest Distance" then
        table.sort(list, function(a, b) return a.d3 < b.d3 end)
    else -- "Nearest to Crosshair"
        table.sort(list, function(a, b) return a.aimDist < b.aimDist end)
    end

    if not S.WallCheck then
        local c = list[1]
        lastReason = "locked (no wallcheck)"
        lastTargetName = c.plr.Name
        return { origin = origin, pos = c.part.Position, part = c.part, char = c.char, name = c.plr.Name }
    end

    -- [PERF] max 3 candidates, 2 parts each
    local limit = math.min(nl, 3)
    for i = 1, limit do
        local c = list[i]
        if c.part and c.part.Parent and saVisible(origin, c.part, c.char, myChar, cam) then
            lastReason = "locked (visible)"
            lastTargetName = c.plr.Name
            return { origin = origin, pos = c.part.Position, part = c.part, char = c.char, name = c.plr.Name }
        end
        local fb = c.char:FindFirstChild("UpperTorso")
            or c.char:FindFirstChild("Torso")
            or c.root
        if fb and fb ~= c.part and fb.Parent and saVisible(origin, fb, c.char, myChar, cam) then
            lastReason = "locked (fallback)"
            lastTargetName = c.plr.Name
            return { origin = origin, pos = fb.Position, part = fb, char = c.char, name = c.plr.Name }
        end
    end

    lastReason = "all blocked by wall"
    return nil
end

-- [PERF] cache the result for 0.03s (rapid shots skip recomputation)
local cacheTarget, cacheAt = nil, 0
local function computeCached()
    local now = os.clock()
    if now - cacheAt < 0.03 then return cacheTarget end
    cacheAt = now
    cacheTarget = computeTarget()
    return cacheTarget
end

-- // [7b] TARGET HIGHLIGHT (client-side visual on the current silent aim target)
do
    local folder = Instance.new("Folder")
    folder.Name = "RN_Mini_SA"
    local okParent = pcall(function() folder.Parent = Workspace end)
    if okParent then
        local hl = Instance.new("Highlight")
        hl.Name = "TargetHL"
        hl.FillColor = Color3.fromRGB(235, 45, 65)
        hl.OutlineColor = Color3.new(1, 1, 1)
        hl.FillTransparency = 0.55
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Adornee = nil
        hl.Parent = folder

        task.spawn(function()
            while true do
                task.wait(0.1)
                if not folder.Parent then break end
                local adornee = nil
                if S.Enabled and S.ShowHighlight then
                    local t = computeCached()
                    if t and t.char and t.char.Parent then adornee = t.char end
                end
                pcall(function() hl.Adornee = adornee end)
            end
        end)

        table.insert(AimEnv.RN_RestoreFns, function() pcall(function() folder:Destroy() end) end)
    end
end

-- // [8] KILL NOTIFICATION ENGINE
-- Custom animated banner (skull icon | divider | theme label) that replaces the
-- game's own KillNotify:Push(victimName) banner while the toggle is ON.
-- Every kill cycles theme + particles: RAINBOW -> MIDNIGHT -> ROYAL -> HECKER
-- with the labels Legendary / Good Job / Impossible / Insane.
-- A notification stays ~2 seconds; the next kill QUEUES behind it (no doubles).

local KN = {
    Enabled = false,
    Mode = "off",     -- "hook" = game Push replaced / "event" = remote based / "watch" = shot based
    Queue = {},
    Busy = false,
    Count = 0,        -- kill counter - picks the theme (cycles 1..4)
    Lifetime = 2.2,   -- total seconds a notification is visible
    SpinSpeed = 0.6,  -- current gradient rotation speed (rainbow spins fast)
}
AimEnv.RN_KN = KN

-- Lucide "skull" icon (same 48px sprite sheet the Ro-Netrium library uses)
local KN_SKULL_ASSET  = "rbxassetid://16898613777"
local KN_SKULL_OFFSET = Vector2.new(49, 869)
local KN_SKULL_SIZE   = Vector2.new(48, 48)

local RAINBOW_SEQ = ColorSequence.new({
    ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 64, 64)),
    ColorSequenceKeypoint.new(0.20, Color3.fromRGB(255, 170, 40)),
    ColorSequenceKeypoint.new(0.40, Color3.fromRGB(255, 232, 70)),
    ColorSequenceKeypoint.new(0.60, Color3.fromRGB(64, 232, 110)),
    ColorSequenceKeypoint.new(0.80, Color3.fromRGB(70, 140, 255)),
    ColorSequenceKeypoint.new(1.00, Color3.fromRGB(196, 84, 255)),
})

local KN_THEMES = {
    [1] = {
        Key = "rainbow", Label = "LEGENDARY",
        Accent = Color3.fromRGB(255, 255, 255),
        Title  = Color3.fromRGB(255, 216, 92),
        Rainbow = true,
    },
    [2] = {
        Key = "midnight", Label = "GOOD JOB",
        BG1 = Color3.fromRGB(14, 12, 36), BG2 = Color3.fromRGB(56, 28, 112),
        Accent = Color3.fromRGB(168, 134, 255),
        Title  = Color3.fromRGB(216, 198, 255),
    },
    [3] = {
        Key = "royal", Label = "IMPOSSIBLE",
        BG1 = Color3.fromRGB(40, 8, 86), BG2 = Color3.fromRGB(162, 110, 26),
        Accent = Color3.fromRGB(255, 206, 80),
        Title  = Color3.fromRGB(255, 226, 132),
    },
    [4] = {
        Key = "hecker", Label = "INSANE",
        BG1 = Color3.fromRGB(2, 18, 6), BG2 = Color3.fromRGB(0, 78, 32),
        Accent = Color3.fromRGB(0, 255, 118),
        Title  = Color3.fromRGB(152, 255, 192),
    },
}

local function themeGradient(theme)
    if theme.Rainbow then return RAINBOW_SEQ end
    return ColorSequence.new(theme.BG1, theme.BG2)
end

local knGui, knRoot, knGradient, knStroke, knIcon, knTitle, knVictim, knDivider

local function knGuiParent()
    local ok, result = pcall(function()
        if typeof(gethui) == "function" then
            local h = gethui()
            if h then return h end
        end
        local cg = game:GetService("CoreGui")
        if cg and cg.Parent then return cg end
        return LocalPlayer:FindFirstChild("PlayerGui")
    end)
    if ok and result then return result end
    return LocalPlayer:FindFirstChild("PlayerGui")
end

-- banner position: same top-center spot as the game's skull kill banner (see screenshot)
local KN_POS = UDim2.new(0.5, 0, 0.24, 0)
local KN_HIDDEN = UDim2.new(0.5, 0, 0.24, -26)

local function knBuild()
    if knGui and knGui.Parent then return end
    local parent = knGuiParent()
    if not parent then return end

    knGui = Instance.new("ScreenGui")
    knGui.Name = "RN_MiniKillNotify"
    knGui.ResetOnSpawn = false
    knGui.DisplayOrder = 999
    knGui.IgnoreGuiInset = true
    knGui.Parent = parent

    knRoot = Instance.new("CanvasGroup")
    knRoot.Name = "Banner"
    knRoot.AnchorPoint = Vector2.new(0.5, 0.5)
    knRoot.Position = KN_POS
    knRoot.Size = UDim2.new(0, 330, 0, 64)
    knRoot.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    knRoot.BackgroundTransparency = 0.06
    knRoot.BorderSizePixel = 0
    knRoot.ClipsDescendants = true
    knRoot.GroupTransparency = 1
    knRoot.Visible = false
    knRoot.Parent = knGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 14)
    corner.Parent = knRoot

    knGradient = Instance.new("UIGradient")
    knGradient.Color = RAINBOW_SEQ
    knGradient.Rotation = 25
    knGradient.Parent = knRoot

    knStroke = Instance.new("UIStroke")
    knStroke.Color = Color3.new(1, 1, 1)
    knStroke.Thickness = 1.6
    knStroke.Transparency = 0.25
    knStroke.Parent = knRoot

    knIcon = Instance.new("ImageLabel")
    knIcon.Name = "Skull"
    knIcon.BackgroundTransparency = 1
    knIcon.Image = KN_SKULL_ASSET
    knIcon.ImageRectOffset = KN_SKULL_OFFSET
    knIcon.ImageRectSize = KN_SKULL_SIZE
    knIcon.ImageColor3 = Color3.new(1, 1, 1)
    knIcon.Size = UDim2.fromOffset(30, 30)
    knIcon.Position = UDim2.new(0, 16, 0.5, -15)
    knIcon.ScaleType = Enum.ScaleType.Fit
    knIcon.Parent = knRoot

    knDivider = Instance.new("Frame") -- the divider between the icon and the text
    knDivider.Name = "Divider"
    knDivider.BackgroundColor3 = Color3.new(1, 1, 1)
    knDivider.BackgroundTransparency = 0.4
    knDivider.BorderSizePixel = 0
    knDivider.Size = UDim2.new(0, 2, 0, 34)
    knDivider.Position = UDim2.new(0, 60, 0.5, -17)
    knDivider.Parent = knRoot

    knTitle = Instance.new("TextLabel")
    knTitle.Name = "Title"
    knTitle.BackgroundTransparency = 1
    knTitle.Font = Enum.Font.GothamBlack
    knTitle.TextSize = 21
    knTitle.TextXAlignment = Enum.TextXAlignment.Left
    knTitle.Text = "LEGENDARY!"
    knTitle.TextColor3 = Color3.fromRGB(255, 216, 92)
    knTitle.TextStrokeTransparency = 0.75
    knTitle.Position = UDim2.new(0, 76, 0, 9)
    knTitle.Size = UDim2.new(1, -90, 0, 26)
    knTitle.Parent = knRoot

    knVictim = Instance.new("TextLabel")
    knVictim.Name = "Victim"
    knVictim.BackgroundTransparency = 1
    knVictim.Font = Enum.Font.Gotham
    knVictim.TextSize = 14
    knVictim.TextXAlignment = Enum.TextXAlignment.Left
    knVictim.Text = "You have slain Enemy"
    knVictim.TextColor3 = Color3.fromRGB(235, 235, 245)
    knVictim.TextTransparency = 0.15
    knVictim.TextTruncate = Enum.TextTruncate.AtEnd
    knVictim.Position = UDim2.new(0, 76, 0, 34)
    knVictim.Size = UDim2.new(1, -90, 0, 18)
    knVictim.Parent = knRoot

    local scale = Instance.new("UIScale")
    scale.Scale = IS_MOBILE and 0.85 or 1
    scale.Parent = knRoot

    -- smooth gradient spin (rainbow spins fast, solid themes drift slowly)
    task.spawn(function()
        while knGui and knGui.Parent do
            task.wait(0.03)
            pcall(function()
                knGradient.Rotation = (knGradient.Rotation + KN.SpinSpeed) % 360
            end)
        end
    end)

    table.insert(AimEnv.RN_RestoreFns, function() pcall(function() knGui:Destroy() end) end)
end

-- themed particle effects (spawned inside the banner, clipped by it)
local function knParticles(theme)
    if not knRoot or not knRoot.Parent then return end
    local rng = Random.new()
    local key = theme.Key
    for i = 1, 16 do
        task.spawn(function()
            local p = Instance.new("Frame")
            p.BorderSizePixel = 0
            p.AnchorPoint = Vector2.new(0.5, 0.5)
            if key == "hecker" then
                -- matrix streaks falling down
                p.BackgroundColor3 = Color3.fromHSV(0.36 + rng:NextNumber() * 0.06, 1, 1)
                p.Size = UDim2.fromOffset(2, rng:NextInteger(10, 20))
                p.Position = UDim2.new(rng:NextNumber(), 0, -0.1, 0)
                p.Parent = knRoot
                local tw = TweenService:Create(p, TweenInfo.new(rng:NextNumber(0.6, 1.1), Enum.EasingStyle.Linear), {
                    Position = UDim2.new(p.Position.X.Scale, 0, 1.15, 0),
                    BackgroundTransparency = 1,
                })
                tw:Play()
                tw.Completed:Wait()
                p:Destroy()
            elseif key == "royal" then
                -- gold diamonds drifting up
                p.BackgroundColor3 = Color3.fromRGB(255, rng:NextInteger(190, 225), rng:NextInteger(60, 110))
                local sz = rng:NextInteger(5, 9)
                p.Size = UDim2.fromOffset(sz, sz)
                p.Rotation = 45
                p.Position = UDim2.new(rng:NextNumber(), 0, 1.1, 0)
                p.Parent = knRoot
                local tw = TweenService:Create(p, TweenInfo.new(rng:NextNumber(0.7, 1.2), Enum.EasingStyle.Linear), {
                    Position = UDim2.new(rng:NextNumber(), 0, -0.15, 0),
                    BackgroundTransparency = 1,
                    Rotation = 405,
                })
                tw:Play()
                tw.Completed:Wait()
                p:Destroy()
            elseif key == "midnight" then
                -- pale star dust twinkling up
                p.BackgroundColor3 = Color3.fromRGB(rng:NextInteger(200, 255), rng:NextInteger(200, 255), 255)
                local sz = rng:NextInteger(3, 6)
                p.Size = UDim2.fromOffset(sz, sz)
                p.Position = UDim2.new(rng:NextNumber(), 0, 1.1, 0)
                p.Parent = knRoot
                local tw = TweenService:Create(p, TweenInfo.new(rng:NextNumber(0.9, 1.5), Enum.EasingStyle.Linear), {
                    Position = UDim2.new(rng:NextNumber(), 0, -0.2, 0),
                    BackgroundTransparency = 1,
                })
                tw:Play()
                tw.Completed:Wait()
                p:Destroy()
            else
                -- rainbow confetti circles rising
                p.BackgroundColor3 = Color3.fromHSV(rng:NextNumber(), 0.95, 1)
                local sz = rng:NextInteger(4, 9)
                p.Size = UDim2.fromOffset(sz, sz)
                p.Position = UDim2.new(rng:NextNumber(), 0, 1.1, 0)
                p.Parent = knRoot
                local corner = Instance.new("UICorner")
                corner.CornerRadius = UDim.new(1, 0)
                corner.Parent = p
                local tw = TweenService:Create(p, TweenInfo.new(rng:NextNumber(0.7, 1.3), Enum.EasingStyle.Linear), {
                    Position = UDim2.new(rng:NextNumber(), 0, -0.2, 0),
                    BackgroundTransparency = 1,
                })
                tw:Play()
                tw.Completed:Wait()
                p:Destroy()
            end
        end)
        if i % 4 == 0 then task.wait(0.06) end
    end
end

local function knShow(item)
    knBuild()
    if not (knRoot and knRoot.Parent) then return end
    local theme = KN_THEMES[item.Theme] or KN_THEMES[1]

    -- apply the theme
    knGradient.Color = themeGradient(theme)
    KN.SpinSpeed = theme.Rainbow and 4 or 0.6
    knStroke.Color = theme.Accent
    knDivider.BackgroundColor3 = theme.Accent
    knTitle.Text = theme.Label .. "!"
    knTitle.TextColor3 = theme.Title
    knVictim.Text = "You have slain " .. tostring(item.Victim)
    knIcon.ImageColor3 = Color3.new(1, 1, 1)

    -- smooth slide-in + fade (Back easing = a small pop)
    knRoot.Visible = true
    knRoot.GroupTransparency = 1
    knRoot.Position = KN_HIDDEN
    local tin = TweenService:Create(knRoot, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        GroupTransparency = 0,
        Position = KN_POS,
    })
    tin:Play()

    -- particles: two waves for a lively but cheap effect
    task.spawn(knParticles, theme)
    task.delay(0.45, knParticles, theme)

    task.wait(KN.Lifetime - 0.55)

    -- smooth slide-out + fade
    local tout = TweenService:Create(knRoot, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
        GroupTransparency = 1,
        Position = KN_HIDDEN,
    })
    tout:Play()
    tout.Completed:Wait()
    knRoot.Visible = false
end

local function knProcess()
    if KN.Busy then return end
    KN.Busy = true
    task.spawn(function()
        while #KN.Queue > 0 do
            local item = table.remove(KN.Queue, 1)
            pcall(knShow, item)
        end
        KN.Busy = false
    end)
end

-- public push: a new notification QUEUES behind the previous one (no doubles)
function KN.Push(victim)
    if not KN.Enabled then return end
    KN.Count = (KN.Count % 4) + 1
    if #KN.Queue >= 4 then table.remove(KN.Queue, 1) end
    table.insert(KN.Queue, { Victim = tostring(victim or "Enemy"), Theme = KN.Count })
    knProcess()
end

-- PRIMARY: replace the game's own KillNotify module (its Push() draws the skull banner)
local KN_hookInstalled = false
local function installKillNotifyHook()
    if KN_hookInstalled then return true end
    local mod
    do
        local roots = { ReplicatedStorage, ReplicatedFirst }
        pcall(function()
            local pg = LocalPlayer:FindFirstChild("PlayerGui")
            if pg then roots[#roots + 1] = pg end
        end)
        for _, r in ipairs(roots) do
            local ok, f = pcall(function() return r:FindFirstChild("KillNotify", true) end)
            if ok and f then mod = f break end
        end
    end
    if not mod then return false end

    local okReq, KNt = pcall(require, mod)
    if not (okReq and type(KNt) == "table" and type(KNt.Push) == "function") then
        return false
    end

    local oldPush = KNt.Push
    KNt.Push = function(a, b, ...)
        -- support both KillNotify:Push(name) and KillNotify.Push(name)
        local victim = (a == KNt or type(a) ~= "string") and b or a
        if KN.Enabled then
            KN.Push(tostring(victim or "Enemy"))
            return nil -- block the game's own skull banner
        end
        return oldPush(a, b, ...) -- toggle OFF: normal game behavior
    end
    KN_hookInstalled = true
    KN.Mode = "hook"
    table.insert(AimEnv.RN_RestoreFns, function()
        pcall(function() KNt.Push = oldPush end)
    end)
    return true
end

-- FALLBACK 1: the game also mirrors kills through a remote named KillNotify
local function installKillNotifyEvent()
    local ok, ev = pcall(function() return ReplicatedStorage:FindFirstChild("KillNotify", true) end)
    if not (ok and ev) then return false end
    local handler = function(...)
        if not KN.Enabled then return end
        local args = { ... }
        for i = 1, #args do
            if type(args[i]) == "string" then KN.Push(args[i]) return end
        end
    end
    if ev:IsA("RemoteEvent") then
        trackConn(ev.OnClientEvent:Connect(handler))
    elseif ev:IsA("BindableEvent") then
        trackConn(ev.Event:Connect(handler))
    else
        return false
    end
    KN.Mode = "event"
    return true
end

task.spawn(function()
    if installKillNotifyHook() then return end
    if installKillNotifyEvent() then return end
    KN.Mode = "watch" -- FALLBACK 2: watch the targets our redirected shots hit
end)

-- FALLBACK 2 helper: called by the hook after each redirected shot
local KN_watched = {}
local function knWatchKill(char, name)
    if not (KN.Enabled and KN.Mode == "watch") then return end
    if not char or KN_watched[char] then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    KN_watched[char] = true
    local conn
    conn = hum.Died:Connect(function()
        KN_watched[char] = nil
        if conn then pcall(function() conn:Disconnect() end) end
        KN.Push(name or (char and char.Name) or "Enemy")
    end)
    task.delay(3, function()
        if KN_watched[char] then KN_watched[char] = nil end
        if conn then pcall(function() conn:Disconnect() end) end
    end)
end

-- // [9] HOOK (full guard + cheapest filters first)
local function installHook()
    local mt = getrawmetatable(game)
    local original = mt.__namecall

    local inHook = false
    local hookStamp = 0

    local function unlock(v)
        if typeof(setreadonly) == "function" then
            pcall(setreadonly, mt, v)
        elseif typeof(make_writeable) == "function" and not v then
            pcall(make_writeable, mt)
        end
    end

    local body = function(self, ...)
        -- 1) cheapest filter first (most calls exit here)
        if not S.Enabled then return original(self, ...) end

        -- 2) recursion guard (also active while the original runs)
        if inHook then
            if os.clock() - hookStamp > 2 then
                inHook = false
            else
                return original(self, ...)
            end
        end

        -- 3) rawequal: C builtin, very fast
        if not ShootGun or not rawequal(self, ShootGun) then return original(self, ...) end

        -- 4) only now check the method (our remote only)
        if getnamecallmethod() ~= "FireServer" then return original(self, ...) end

        -- executor calls always pass through untouched (fixed behavior)
        if checkcaller and checkcaller() then
            return original(self, ...)
        end

        inHook = true; hookStamp = os.clock()
        local okc, target = pcall(computeCached)
        inHook = false

        if not (okc and target) then return original(self, ...) end

        local part = target.part
        local pos = (part and part.Parent) and part.Position or target.pos

        local a = { ... }
        a[1] = target.origin
        a[2] = pos
        a[3] = part
        a[4] = pos

        -- [KEY FIX] the original is called WITH the guard active
        inHook = true; hookStamp = os.clock()
        local okr, r = pcall(original, self, unpack(a))
        inHook = false

        -- kill watch fallback: if the target dies right after our shot, count it
        if okr then
            pcall(knWatchKill, target.char, target.name)
            return r
        end
        return nil
    end

    local wrapped = (typeof(newcclosure) == "function") and newcclosure(body) or body

    local installed = false
    unlock(false)
    local ok = pcall(function() mt.__namecall = wrapped end)
    unlock(true)

    if ok then
        installed = true
        table.insert(AimEnv.RN_RestoreFns, function()
            local m = getrawmetatable(game)
            -- restore ONLY if our wrapper is still active (anti-chain)
            local cur = m.__namecall
            if cur == wrapped then
                if typeof(setreadonly) == "function" then pcall(setreadonly, m, false) end
                pcall(function() m.__namecall = original end)
                if typeof(setreadonly) == "function" then pcall(setreadonly, m, true) end
            end
        end)
    elseif typeof(hookmetamethod) == "function" then
        local ok2 = pcall(function()
            local old = hookmetamethod(game, "__namecall", wrapped)
            table.insert(AimEnv.RN_RestoreFns, function()
                pcall(function() hookmetamethod(game, "__namecall", old) end)
            end)
        end)
        installed = ok2
    end

    AimEnv.RN_MiniHooked = installed or nil
    if not installed then warn("[Ro-Netrium Mini] Hook install failed.") end
    return installed
end
local hooked = installHook()

-- combined restore entry point (metatable + KillNotify + visuals)
AimEnv.RN_MiniRestore = function()
    local fns = AimEnv.RN_RestoreFns or {}
    AimEnv.RN_RestoreFns = {}
    for _, f in ipairs(fns) do pcall(f) end
end

-- // [10] UI
local Lib = loadstring(game:HttpGet("https://raw.githubusercontent.com/NXC9UVXK/LEKz4VKd-BASERNET/refs/heads/main/Uzn2kX7R-Monke.luau"))()

pcall(function() Lib:SetTheme("Crimson") end)
pcall(function() Lib:SetAccent(Color3.fromRGB(235, 45, 65)) end)
pcall(function() Lib:SetRainbow(false) end)
pcall(function() Lib:SetParticles(false) end)
Lib.ToggleKey = Enum.KeyCode.K

local function notify(msg, dur, kind)
    pcall(function() Lib:Notify(msg, dur or 3, kind or "Silent Aim") end)
end

local Win = Lib:CreateWindow({
    Title = "Ro-Netrium",
    Subtitle = "By Zaycapcay & Exterminate0",
    Tag = "MINI-V2",
    TagColor = Color3.fromRGB(235, 45, 65),
})
AimEnv.RN_MiniWin = Win

task.spawn(function()
    for _ = 1, 20 do
        local done = false
        pcall(function()
            local gui = Win.gui
            local main = gui and gui:FindFirstChild("Main")
            if main then
                for _, ch in ipairs(main:GetChildren()) do
                    if ch:IsA("UIScale") then ch.Scale = 0.78 done = true end
                end
            end
        end)
        if done then break end
        task.wait(0.2)
    end
end)

pcall(function()
    Win.gui.Destroying:Connect(function()
        S.Enabled = false
        if type(AimEnv.RN_MiniRestore) == "function" then
            pcall(AimEnv.RN_MiniRestore)
            AimEnv.RN_MiniRestore = nil
        end
    end)
end)

local tab = Win:CreateTab("SILENT AIM")

tab:CreateSection("Silent Aim")
local tAim = tab:CreateToggle({
    Title = "Enable Silent Aim",
    Default = false,
    Callback = function(v)
        S.Enabled = v
        notify(v and "Silent Aim ON" or "Silent Aim OFF", 2)
    end,
})
tab:CreateToggle({
    Title = "Wall Check",
    Default = true,
    Callback = function(v)
        S.WallCheck = v
        notify(v and "Wall Check ON" or "Wall Check OFF", 2)
    end,
})
tab:CreateToggle({
    Title = "Team Check",
    Default = true,
    Callback = function(v)
        S.TeamCheck = v
        notify(v and "Team Check ON - enemies only" or "Team Check OFF - everyone is a target", 2)
    end,
})
tab:CreateDropdown({
    Title = "Target Priority",
    Options = { "Nearest to Crosshair", "Lowest Health", "Nearest Distance" },
    Default = "Nearest to Crosshair",
    Callback = function(opt)
        S.Priority = opt
        notify("Target Priority: " .. tostring(opt), 2)
    end,
})
tab:CreateDropdown({
    Title = "Aim Part",
    Options = { "Leg", "Arm", "Torso", "Head" },
    Default = "Torso",
    Callback = function(opt)
        S.AimPart = opt
        notify("Aim Part: " .. tostring(opt), 2)
    end,
})
tab:CreateSlider({
    Title = "Max Distance (0 = Unlimited)",
    Min = 0, Max = 9999, Default = 0, Step = 100,
    Callback = function(v) S.MaxDist = v end,
})
tab:CreateSlider({
    Title = "FOV Size (0 = Unlimited, PC only)",
    Min = 0, Max = 600, Default = 0, Step = 10,
    Callback = function(v) S.FOVSize = v end,
})
tab:CreateToggle({
    Title = "Show FOV Circle (PC)",
    Default = false,
    Callback = function(v)
        S.ShowFOV = v
        notify(v and "FOV Circle ON (PC only)" or "FOV Circle OFF", 2)
    end,
})
tab:CreateToggle({
    Title = "Show Target Highlight",
    Default = false,
    Callback = function(v)
        S.ShowHighlight = v
        notify(v and "Target Highlight ON" or "Target Highlight OFF", 2)
    end,
})

tab:CreateSection("Kill Notification")
tab:CreateToggle({
    Title = "Notifications Kill Player",
    Default = false,
    Callback = function(v)
        KN.Enabled = v
        if v then
            local modeTxt = (KN.Mode == "hook" and "replaces the game's KillNotify")
                or (KN.Mode == "event" and "remote detection")
                or "shot-based detection"
            notify("Kill Notifications ON (" .. modeTxt .. ")", 3, "Kill Notify")
        else
            notify("Kill Notifications OFF", 2, "Kill Notify")
        end
    end,
})
tab:CreateLabel("Animated banner at the game's skull kill spot.")
tab:CreateLabel("Themes cycle per kill: RAINBOW > MIDNIGHT")
tab:CreateLabel("> ROYAL > HECKER (each with its own")
tab:CreateLabel("particles: Legendary / Good Job /")
tab:CreateLabel("Impossible / Insane). 2s lifetime, queued.")

tab:CreateSection("Keybind")
local bindKey = Enum.KeyCode.J
tab:CreateKeybind({
    Title = "Toggle Silent Aim",
    Default = bindKey,
    Callback = function(key)
        if key == bindKey then
            local newState = not S.Enabled
            S.Enabled = newState
            pcall(function() tAim:Set(newState) end)
            notify(newState and "Silent Aim ON" or "Silent Aim OFF", 2)
        else
            bindKey = key
        end
    end,
})

tab:CreateSection("Status")
tab:CreateLabel("Hook: " .. (hooked and "installed" or "FAILED"))
tab:CreateLabel("Platform: " .. (IS_MOBILE and "Mobile (tap to aim)" or "PC (mouse aim)"))
local lblState = tab:CreateLabel("State: OFF")
local lblReason = tab:CreateLabel("Reason: idle")
local lblTarget = tab:CreateLabel("Target: none")
local lblNotify = tab:CreateLabel("Kill Notify: OFF (" .. tostring(KN.Mode) .. ")")

local function setLabel(lbl, txt)
    if not lbl then return end
    pcall(function()
        if lbl.Set then lbl:Set(txt)
        elseif lbl.SetText then lbl:SetText(txt) end
    end)
end

task.spawn(function()
    while true do
        task.wait(1)
        if not Win or not Win.gui or not Win.gui.Parent then return end
        setLabel(lblState, "State: " .. (S.Enabled and "ON" or "OFF")
            .. "  |  Wall: " .. (S.WallCheck and "ON" or "OFF"))
        setLabel(lblReason, "Reason: " .. tostring(lastReason))
        setLabel(lblTarget, "Target: " .. tostring(lastTargetName))
        setLabel(lblNotify, "Kill Notify: " .. (KN.Enabled and "ON" or "OFF")
            .. " (" .. tostring(KN.Mode) .. ")")
    end
end)

tab:CreateSection("Info")
tab:CreateLabel("Hold a gun + click. Shot redirects to the")
tab:CreateLabel("enemy nearest your aim point (1 bullet).")
tab:CreateLabel("PC: FOV circle follows your mouse when")
tab:CreateLabel("enabled; 0 = unlimited range.")
tab:CreateLabel("Mobile: tap ANYWHERE - the enemy nearest")
tab:CreateLabel("your tap gets hit (FOV never restricts it).")
tab:CreateLabel("Wall Check OFF = shoot through walls.")

notify(hooked and "Mini Silent Aim V2 ready" or "Hook FAILED - check console", 4, "Welcome")
