--[[
    ============================================================
    RO-NETRIUM MINI: SILENT AIM - MOBILE EDITION (NO OVERFLOW / LIGHT)
    Powered by: Zaycapcay & Exterminate0
    Mobile only: tap anywhere on screen and the shot locks on.
    PC (mouse aim / keyboard keybinds) removed - use the PC build there.
    Extras: rainbow kill notifications + tap aim marker.
    ============================================================
]]

-- // [0] ENV + CLEANUP
local AimEnv = (typeof(getgenv) == "function" and getgenv()) or _G

if AimEnv.RN_MiniConns then
    for _, c in ipairs(AimEnv.RN_MiniConns) do pcall(function() c:Disconnect() end) end
end
AimEnv.RN_MiniConns = {}

-- Track a connection so it gets cleaned up on re-execution
local function trackConn(conn)
    if conn then
        AimEnv.RN_MiniConns[#AimEnv.RN_MiniConns + 1] = conn
    end
    return conn
end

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
            for _, name in ipairs({ "MonkeHubV4", "MonkeNotifiesV4", "RN_MiniKillNotif", "RN_MiniTapMarker" }) do
                local g = p:FindFirstChild(name)
                if g then g:Destroy() end
            end
        end)
    end
end

-- // [1] SERVICES
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
local ShootGun = Remotes and Remotes:FindFirstChild("ShootGun")

-- // [1b] MOBILE ONLY GATE
-- This build is made for phones/tablets (the PC version already exists).
if not UserInputService.TouchEnabled then
    warn("[Ro-Netrium Mini Mobile] MOBILE ONLY build - no touch input found. Use the PC version instead.")
    return
end

-- // [2] STATE
local S = {
    Enabled = false,
    AimPart = "Torso",
    MaxDist = 0,
    WallCheck = true,
    NotifKill = false,   -- custom rainbow kill notification
    TapMarker = false,   -- small dot at the current aim point
}
local lastReason = "idle"
local lastTargetName = "-"

-- // [3] REMOTE RESOLVER (background - never runs inside the hook)
-- KillNotify: the object behind the vanilla kill notification. The hook
-- suppresses its Push(victimName) call and reuses the victim name for our
-- own rainbow notification.
local KillNotifyRef = nil
local function resolveKillNotify()
    local r = ReplicatedStorage:FindFirstChild("Remotes")
    local hit = r and r:FindFirstChild("KillNotify")
    if not hit then hit = ReplicatedStorage:FindFirstChild("KillNotify") end
    if not hit then
        for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
            if d.Name == "KillNotify" then hit = d break end
        end
    end
    KillNotifyRef = hit
end
pcall(resolveKillNotify)
task.spawn(function()
    while true do
        if not ShootGun or not ShootGun.Parent then
            pcall(function()
                local r = ReplicatedStorage:FindFirstChild("Remotes")
                local g = r and r:FindFirstChild("ShootGun")
                if g then ShootGun = g end
            end)
        end
        if not (KillNotifyRef and KillNotifyRef.Parent) then
            pcall(resolveKillNotify)
        end
        task.wait(2)
    end
end)

-- // [4] PAD CACHE (Vector3 only -> nearPad never uses namecall)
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

-- forward declaration - the real marker implementation lives in the UI section
local updateTapMarker = function() end

-- MOBILE AIM POINT: the last place you tapped on the game area.
-- Every tap (aiming or firing) moves the aim point, so wherever you tap /
-- shoot on screen, the enemy nearest to that point gets hit.
local lastTap = Vector2.new(0, 0)
local hasTap = false

trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.UserInputType ~= Enum.UserInputType.Touch then return end
    if gameProcessed then return end -- taps on UI (our menu, Roblox buttons) never move the aim
    local ok, m = pcall(UserInputService.GetMouseLocation, UserInputService)
    if not ok or not m then return end
    lastTap = Vector2.new(m.X + insetCached.X, m.Y + insetCached.Y)
    hasTap = true
    updateTapMarker()
end))

local function aimCenter()
    local cam = Workspace.CurrentCamera
    if not cam then return Vector2.new(0, 0) end
    if hasTap then
        return lastTap
    end
    -- no tap yet: default to the middle of the screen
    return cam.ViewportSize / 2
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

-- reuse scratch table (no new table per call)
local scratch = {}
-- returns the first aimable part that is IN FRONT of the camera.
-- Mobile "tap anywhere": parts slightly outside the viewport edge still
-- count - only parts behind the camera are rejected.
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
            local sp = cam:WorldToViewportPoint(p.Position)
            if sp.Z > 0 then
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

-- // [7] TARGET (lightweight method, capped for performance)
local function computeTarget()
    lastTargetName = "-"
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
                        cands[nc] = { char = char, root = rt, part = part, sp = sp, team = plr.Team, name = plr.Name, d3 = d3 }
                    end
                end
            end
        end
    end
    if nc == 0 then lastReason = "no valid enemy" return nil end

    local oppTeam, oppD
    for i = 1, nc do
        local c = cands[i]
        if c.team ~= myTeam and (not oppD or c.d3 < oppD) then
            oppD, oppTeam = c.d3, c.team
        end
    end
    if not oppTeam then lastReason = "same team only" return nil end

    local list, nl = {}, 0
    for i = 1, nc do
        local c = cands[i]
        if c.team == oppTeam then
            c.aimDist = (c.sp - center).Magnitude
            nl += 1 list[nl] = c
        end
    end
    if nl == 0 then lastReason = "no opp team" return nil end
    if nl > 1 then
        table.sort(list, function(a, b) return a.aimDist < b.aimDist end)
    end

    if not S.WallCheck then
        local c = list[1]
        lastTargetName = c.name
        lastReason = "locked (no wallcheck)"
        return { origin = origin, pos = c.part.Position, part = c.part }
    end

    -- [PERF] max 3 candidates, 2 parts each
    local limit = math.min(nl, 3)
    for i = 1, limit do
        local c = list[i]
        if c.part and c.part.Parent and saVisible(origin, c.part, c.char, myChar, cam) then
            lastTargetName = c.name
            lastReason = "locked (visible)"
            return { origin = origin, pos = c.part.Position, part = c.part }
        end
        local fb = c.char:FindFirstChild("UpperTorso")
            or c.char:FindFirstChild("Torso")
            or c.root
        if fb and fb ~= c.part and fb.Parent and saVisible(origin, fb, c.char, myChar, cam) then
            lastTargetName = c.name
            lastReason = "locked (fallback)"
            return { origin = origin, pos = fb.Position, part = fb }
        end
    end

    lastReason = "all blocked by wall"
    return nil
end

-- [PERF] cache the result for 0.03s (rapid shots skip the recalculation)
local cacheTarget, cacheAt = nil, 0
local function computeCached()
    local now = os.clock()
    if now - cacheAt < 0.03 then return cacheTarget end
    cacheAt = now
    cacheTarget = computeTarget()
    return cacheTarget
end

-- forward declaration - the real kill queue lives in the notification module
local queueKill = function(victim) end

-- // [8] HOOK (full guard + cheapest filters first)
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
        if not S.Enabled and not S.NotifKill then return original(self, ...) end

        -- 2) recursion guard (active WHILE the original runs too)
        if inHook then
            if os.clock() - hookStamp > 2 then
                inHook = false
            else
                return original(self, ...)
            end
        end

        -- 3) rawequal: C builtin, extremely fast
        if ShootGun and rawequal(self, ShootGun) then
            -- 4) method check (only our remote reaches this point)
            if getnamecallmethod() ~= "FireServer" then return original(self, ...) end
            if not S.Enabled then return original(self, ...) end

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

            -- main fix: the original runs WITH the guard active (no re-entry)
            inHook = true; hookStamp = os.clock()
            local okr, r = pcall(original, self, unpack(a))
            inHook = false

            if okr then return r end
            return nil
        end

        -- 5) the vanilla kill notification: Push(victimName) draws the skull
        --    feed. When our notification toggle is ON it gets suppressed and
        --    the victim name is reused for our own rainbow notification
        --    (queued - this path never yields).
        if KillNotifyRef and rawequal(self, KillNotifyRef) then
            local m = getnamecallmethod()
            if m == "Push" or m == "FireServer" then
                local a = { ... }
                local victim = (type(a[1]) == "string") and a[1] or tostring(a[1])
                if m == "Push" then
                    if S.NotifKill then
                        queueKill(victim)
                        return nil -- suppressed: the vanilla skull feed never shows
                    end
                    return original(self, ...)
                end
                -- FireServer fallback (if KillNotify is a RemoteEvent):
                -- register the kill but let the packet go through untouched.
                if S.NotifKill then queueKill(victim) end
                return original(self, ...)
            end
            return original(self, ...)
        end

        return original(self, ...)
    end

    local wrapped = (typeof(newcclosure) == "function") and newcclosure(body) or body

    local installed = false
    unlock(false)
    local ok = pcall(function() mt.__namecall = wrapped end)
    unlock(true)

    if ok then
        installed = true
        AimEnv.RN_MiniRestore = function()
            local m = getrawmetatable(game)
            -- restore ONLY if our wrapper is still active (anti-chaining)
            local cur = m.__namecall
            if cur == wrapped then
                if typeof(setreadonly) == "function" then pcall(setreadonly, m, false) end
                pcall(function() m.__namecall = original end)
                if typeof(setreadonly) == "function" then pcall(setreadonly, m, true) end
            end
        end
    elseif typeof(hookmetamethod) == "function" then
        local ok2 = pcall(function()
            local old = hookmetamethod(game, "__namecall", wrapped)
            AimEnv.RN_MiniRestore = function()
                pcall(function() hookmetamethod(game, "__namecall", old) end)
            end
        end)
        installed = ok2
    end

    AimEnv.RN_MiniHooked = installed or nil
    if not installed then warn("[Ro-Netrium Mini] Hook install failed.") end
    return installed
end
local hooked = installHook()

-- // [9] UI
local Lib = loadstring(game:HttpGet("https://raw.githubusercontent.com/NXC9UVXK/LEKz4VKd-BASERNET/refs/heads/main/Uzn2kX7R-Monke.luau"))()

pcall(function() Lib:SetTheme("Crimson") end)
pcall(function() Lib:SetAccent(Color3.fromRGB(235, 45, 65)) end)
pcall(function() Lib:SetRainbow(false) end)
pcall(function() Lib:SetParticles(false) end)
-- MOBILE: no keyboard toggle key - the floating mini button opens the UI

local function notify(msg, dur, kind)
    pcall(function() Lib:Notify(msg, dur or 3, kind or "Silent Aim") end)
end

local Win = Lib:CreateWindow({
    Title = "Ro-Netrium",
    Subtitle = "By Zaycapcay & Exterminate0",
    Tag = "MINI-VERSION",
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

-- // [9b] KILL NOTIFICATIONS (rainbow / midnight / royal / hecker)
-- Custom notification at the vanilla kill-feed spot:
--   [ skull icon ] | [ praise text + victim name ]
-- Effects and texts cycle per kill: 1=Rainbow/Legendary, 2=Midnight/Good Job,
-- 3=Royal/Impossible, 4=Hecker/Insane, then repeat. One notification plays
-- at a time - new kills queue in order (no overlapping frames). Each one
-- auto-hides after 2 seconds with smooth enter/exit tweens + particles.
local KILL_TEXTS = { "Legendary", "Good Job", "Impossible", "Insane" }
local KILL_THEMES = {
    [1] = { Name = "Rainbow" }, -- animated hue cycle, applied at show time
    [2] = { Name = "Midnight", BG = Color3.fromRGB(16, 18, 42), Stroke = Color3.fromRGB(124, 112, 255), Text = Color3.fromRGB(198, 198, 255) },
    [3] = { Name = "Royal", BG = Color3.fromRGB(40, 16, 58), Stroke = Color3.fromRGB(255, 196, 64), Text = Color3.fromRGB(255, 214, 92) },
    [4] = { Name = "Hecker", BG = Color3.fromRGB(6, 12, 7), Stroke = Color3.fromRGB(0, 255, 92), Text = Color3.fromRGB(64, 255, 128) },
}

-- lucide "skull" (same icon sheet the Ro-Netrium PC library uses)
local SKULL_IMAGE = "rbxassetid://16898613777"
local SKULL_OFFSET = Vector2.new(49, 869)
local SKULL_SIZE = Vector2.new(48, 48)

local killCount = 0
local notifQueue = {}
local notifShowing = false
local lastKillVictim, lastKillAt = "", 0

-- real implementation of the forward-declared local (called by the hook).
-- Never yields - safe to run inside the namecall path.
queueKill = function(victim)
    victim = tostring(victim or "Enemy")
    local now = os.clock()
    -- dedupe: Push + FireServer can both fire for the same kill
    if victim == lastKillVictim and now - lastKillAt < 0.75 then return end
    lastKillVictim, lastKillAt = victim, now
    killCount += 1
    if #notifQueue >= 4 then table.remove(notifQueue, 1) end
    notifQueue[#notifQueue + 1] = { victim = victim, index = killCount }
end

-- executor-safe ScreenGui parent (same chain as the [0] cleanup)
local function makeScreenGui(name, ignoreInset, order)
    local sg = Instance.new("ScreenGui")
    sg.Name = name
    sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = ignoreInset and true or false
    sg.DisplayOrder = order or 50
    local parents = {}
    if typeof(gethui) == "function" then
        pcall(function() local h = gethui(); if h then parents[#parents + 1] = h end end)
    end
    pcall(function() parents[#parents + 1] = game:GetService("CoreGui") end)
    pcall(function()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        if pg then parents[#parents + 1] = pg end
    end)
    for _, p in ipairs(parents) do
        local ok = pcall(function() sg.Parent = p end)
        if ok and sg.Parent then return sg end
    end
    return sg
end

-- mirror the position of the game's own kill feed when we can find one
local notifAnchor = nil
local anchorChecked = false
local function findKillFeedAnchor()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return end
    local best, bestArea
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("Frame") or d:IsA("ImageLabel") or d:IsA("TextLabel") then
            local n = string.lower(tostring(d.Name))
            if string.find(n, "kill", 1, true) then
                local sz = d.AbsoluteSize
                if sz.X >= 80 and sz.X <= 600 and sz.Y >= 20 and sz.Y <= 150 then
                    local area = sz.X * sz.Y
                    if not bestArea or area > bestArea then
                        best, bestArea = d, area
                    end
                end
            end
        end
    end
    if best then
        notifAnchor = UDim2.new(0, best.AbsolutePosition.X + best.AbsoluteSize.X / 2, 0, best.AbsolutePosition.Y)
    end
end

local notifGui = makeScreenGui("RN_MiniKillNotif", false, 999)

local card = Instance.new("Frame")
card.Name = "KillCard"
card.AnchorPoint = Vector2.new(0.5, 0)
card.Position = UDim2.new(0.5, 0, 0, 64)
card.Size = UDim2.new(0, 300, 0, 52)
card.BackgroundColor3 = Color3.fromRGB(16, 18, 42)
card.BackgroundTransparency = 1
card.BorderSizePixel = 0
card.Visible = false
card.Parent = notifGui
pcall(function()
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 12)
    c.Parent = card
end)

local bgStroke = Instance.new("UIStroke")
bgStroke.Thickness = 2
bgStroke.Color = Color3.fromRGB(124, 112, 255)
bgStroke.Parent = card

local icon = Instance.new("ImageLabel")
icon.Name = "Skull"
icon.Size = UDim2.new(0, 34, 0, 34)
icon.Position = UDim2.new(0, 9, 0.5, -17)
icon.BackgroundTransparency = 1
icon.Image = SKULL_IMAGE
icon.ImageRectOffset = SKULL_OFFSET
icon.ImageRectSize = SKULL_SIZE
icon.ImageColor3 = Color3.new(1, 1, 1)
icon.Parent = card

local divider = Instance.new("Frame")
divider.Name = "Divider"
divider.Size = UDim2.new(0, 2, 0, 30)
divider.Position = UDim2.new(0, 52, 0.5, -15)
divider.BackgroundColor3 = Color3.fromRGB(124, 112, 255)
divider.BackgroundTransparency = 0.2
divider.BorderSizePixel = 0
divider.Parent = card

local praiseLbl = Instance.new("TextLabel")
praiseLbl.Name = "Praise"
praiseLbl.Position = UDim2.new(0, 64, 0, 6)
praiseLbl.Size = UDim2.new(1, -72, 0, 22)
praiseLbl.BackgroundTransparency = 1
praiseLbl.Font = Enum.Font.GothamBold
praiseLbl.TextSize = 17
praiseLbl.TextXAlignment = Enum.TextXAlignment.Left
praiseLbl.TextColor3 = Color3.new(1, 1, 1)
praiseLbl.Text = ""
praiseLbl.Parent = card

local victimLbl = Instance.new("TextLabel")
victimLbl.Name = "Victim"
victimLbl.Position = UDim2.new(0, 64, 0, 28)
victimLbl.Size = UDim2.new(1, -72, 0, 16)
victimLbl.BackgroundTransparency = 1
victimLbl.Font = Enum.Font.Gotham
victimLbl.TextSize = 12
victimLbl.TextXAlignment = Enum.TextXAlignment.Left
victimLbl.TextColor3 = Color3.new(1, 1, 1)
victimLbl.TextTransparency = 0.25
victimLbl.TextTruncate = Enum.TextTruncate.AtEnd
victimLbl.Text = ""
victimLbl.Parent = card

local currentStroke = bgStroke.Color
local rainbowConn = nil
local function stopRainbow()
    if rainbowConn then
        pcall(function() rainbowConn:Disconnect() end)
        rainbowConn = nil
    end
end

local function applyTheme(theme)
    stopRainbow()
    if not theme.Stroke then
        -- RAINBOW: animated hue cycle on the whole card
        local t0 = os.clock()
        rainbowConn = RunService.RenderStepped:Connect(function()
            local hue = ((os.clock() - t0) * 0.45) % 1
            currentStroke = Color3.fromHSV(hue, 1, 1)
            card.BackgroundColor3 = Color3.fromHSV(hue, 0.72, 0.15)
            bgStroke.Color = currentStroke
            divider.BackgroundColor3 = currentStroke
        end)
        praiseLbl.TextColor3 = Color3.new(1, 1, 1)
        icon.ImageColor3 = Color3.new(1, 1, 1)
        return
    end
    currentStroke = theme.Stroke
    card.BackgroundColor3 = theme.BG
    bgStroke.Color = theme.Stroke
    divider.BackgroundColor3 = theme.Stroke
    praiseLbl.TextColor3 = theme.Text
    icon.ImageColor3 = theme.Text
end

local function spawnParticles()
    for _ = 1, 10 do
        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, math.random(4, 8), 0, math.random(4, 8))
        dot.AnchorPoint = Vector2.new(0.5, 0.5)
        dot.Position = UDim2.new(math.random(), 0, math.random(), 0)
        dot.BackgroundColor3 = currentStroke
        dot.BackgroundTransparency = 0.15
        dot.BorderSizePixel = 0
        dot.ZIndex = 6
        dot.Parent = card
        pcall(function()
            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(1, 0)
            c.Parent = dot
        end)
        local dirX = (math.random() - 0.5) * 120
        local dirY = (math.random() < 0.5 and -1 or 1) * (16 + math.random(30))
        local tw = TweenService:Create(dot,
            TweenInfo.new(math.random(7, 13) / 10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { Position = dot.Position + UDim2.new(0, dirX, 0, dirY), BackgroundTransparency = 1 })
        tw:Play()
        Debris:AddItem(dot, 1.6)
    end
end

local function showKillNotif(item)
    local idx = ((item.index - 1) % 4) + 1
    local theme = KILL_THEMES[idx]
    if not anchorChecked then
        anchorChecked = true
        pcall(findKillFeedAnchor)
    end
    card.Position = notifAnchor or UDim2.new(0.5, 0, 0, 64)
    praiseLbl.Text = KILL_TEXTS[idx]
    victimLbl.Text = tostring(item.victim or "Enemy")
    applyTheme(theme)

    local targetPos = card.Position
    card.Visible = true
    card.Position = targetPos - UDim2.new(0, 0, 0, 26)
    card.BackgroundTransparency = 1
    bgStroke.Transparency = 1
    praiseLbl.TextTransparency = 1
    victimLbl.TextTransparency = 1
    icon.ImageTransparency = 1

    local eIn = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    TweenService:Create(card, eIn, { Position = targetPos, BackgroundTransparency = 0.08 }):Play()
    TweenService:Create(bgStroke, eIn, { Transparency = 0 }):Play()
    TweenService:Create(praiseLbl, eIn, { TextTransparency = 0 }):Play()
    TweenService:Create(victimLbl, eIn, { TextTransparency = 0.25 }):Play()
    TweenService:Create(icon, eIn, { ImageTransparency = 0 }):Play()
    spawnParticles()
    task.delay(0.9, function()
        if card.Visible then spawnParticles() end
    end)

    -- hold for 2 seconds (the queue waits - one notification at a time)
    task.wait(2)

    if not S.NotifKill or not card.Visible then
        stopRainbow()
        card.Visible = false
        return
    end

    local eOut = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    TweenService:Create(card, eOut, { Position = targetPos - UDim2.new(0, 0, 0, 22), BackgroundTransparency = 1 }):Play()
    TweenService:Create(bgStroke, eOut, { Transparency = 1 }):Play()
    TweenService:Create(praiseLbl, eOut, { TextTransparency = 1 }):Play()
    TweenService:Create(victimLbl, eOut, { TextTransparency = 1 }):Play()
    TweenService:Create(icon, eOut, { ImageTransparency = 1 }):Play()
    task.wait(0.26)
    stopRainbow()
    card.Visible = false
end

-- sequential queue worker: one notification at a time, ever
task.spawn(function()
    while true do
        if not S.NotifKill then
            if #notifQueue > 0 then notifQueue = {} end
            task.wait(0.2)
        elseif notifShowing or #notifQueue == 0 then
            task.wait(0.1)
        else
            local item = table.remove(notifQueue, 1)
            notifShowing = true
            pcall(showKillNotif, item)
            notifShowing = false
        end
    end
end)

-- // [9c] TAP AIM MARKER (small dot at the current aim point)
local markerGui = makeScreenGui("RN_MiniTapMarker", true, 998)
local marker = Instance.new("Frame")
marker.Name = "Dot"
marker.AnchorPoint = Vector2.new(0.5, 0.5)
marker.Size = UDim2.new(0, 16, 0, 16)
marker.Position = UDim2.fromOffset(-100, -100)
marker.BackgroundColor3 = Color3.fromRGB(235, 45, 65)
marker.BackgroundTransparency = 0.3
marker.BorderSizePixel = 0
marker.Visible = false
marker.Parent = markerGui
pcall(function()
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = marker
end)
pcall(function()
    local s = Instance.new("UIStroke")
    s.Color = Color3.new(1, 1, 1)
    s.Thickness = 1.5
    s.Transparency = 0.3
    s.Parent = marker
end)

-- real implementation of the forward-declared local (used by the tap tracker)
updateTapMarker = function()
    if not S.TapMarker or not hasTap or not markerGui.Parent then
        marker.Visible = false
        return
    end
    marker.Position = UDim2.fromOffset(lastTap.X, lastTap.Y)
    marker.Visible = true
end

local tab = Win:CreateTab("SILENT AIM")

tab:CreateSection("Silent Aim")
tab:CreateToggle({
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
    Title = "Notifications Kill Player",
    Default = false,
    Callback = function(v)
        S.NotifKill = v
        notify(v and "Kill notifications ON - rainbow effects" or "Kill notifications OFF", 2)
    end,
})
tab:CreateToggle({
    Title = "Tap Aim Marker",
    Default = false,
    Callback = function(v)
        S.TapMarker = v
        pcall(updateTapMarker)
        notify(v and "Tap marker ON" or "Tap marker OFF", 2)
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

tab:CreateSection("Status")
tab:CreateLabel("Hook: " .. (hooked and "installed" or "FAILED"))
local lblState = tab:CreateLabel("State: OFF")
local lblReason = tab:CreateLabel("Reason: idle")
local lblTarget = tab:CreateLabel("Target: -")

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
    end
end)

tab:CreateSection("Info")
tab:CreateLabel("MOBILE: tap anywhere on screen to aim.")
tab:CreateLabel("The shot locks onto the enemy nearest")
tab:CreateLabel("your tap (1 bullet per shot).")
tab:CreateLabel("Wall Check OFF = shoot through walls.")
tab:CreateLabel("Max Distance 0 = Unlimited.")
tab:CreateLabel("Kill notifications: rainbow effects,")
tab:CreateLabel("one at a time (Legendary -> Insane).")

notify(hooked and "Mini Silent Aim ready" or "Hook FAILED — check console", 4, "Welcome")
