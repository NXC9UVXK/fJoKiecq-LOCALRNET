--[[
    ============================================================
    RO-NETRIUM MINI: SILENT AIM (NO OVERFLOW / LIGHT)
    Powered by: Zaycapcay & Exterminate0
    ============================================================
]]

-- // [0] ENV + CLEANUP
local AimEnv = (typeof(getgenv) == "function" and getgenv()) or _G

if AimEnv.RN_MiniConns then
    for _, c in ipairs(AimEnv.RN_MiniConns) do pcall(function() c:Disconnect() end) end
end
AimEnv.RN_MiniConns = {}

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
            for _, name in ipairs({ "MonkeHubV4", "MonkeNotifiesV4" }) do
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

local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
local ShootGun = Remotes and Remotes:FindFirstChild("ShootGun")

-- // [2] STATE
local S = {
    Enabled = false,
    AimPart = "Torso",
    MaxDist = 0,
    WallCheck = true,
    IgnoreScreen = false,
    RedirectAll = false,
}
local lastReason = "idle"

-- // [3] REMOTE RESOLVER (background — TIDAK di dalam hook)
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

-- // [4] PAD CACHE (Vector3 saja -> nearPad tanpa namecall)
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

local function aimCenter()
    local cam = Workspace.CurrentCamera
    if not cam then return Vector2.new(0, 0) end
    if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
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

-- reuse scratch table (tidak bikin tabel baru tiap call)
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
    if S.IgnoreScreen then
        local p = ap or root
        if p then
            local sp = cam:WorldToViewportPoint(p.Position)
            return p, Vector2.new(sp.X, sp.Y)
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

-- // [7] TARGET (method lama, dibatasi biar ringan)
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
                        cands[nc] = { char = char, root = rt, part = part, sp = sp, team = plr.Team, d3 = d3 }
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
        lastReason = "locked (no wallcheck)"
        return { origin = origin, pos = c.part.Position, part = c.part }
    end

    -- [PERF] max 3 kandidat, 2 part each
    local limit = math.min(nl, 3)
    for i = 1, limit do
        local c = list[i]
        if c.part and c.part.Parent and saVisible(origin, c.part, c.char, myChar, cam) then
            lastReason = "locked (visible)"
            return { origin = origin, pos = c.part.Position, part = c.part }
        end
        local fb = c.char:FindFirstChild("UpperTorso")
            or c.char:FindFirstChild("Torso")
            or c.root
        if fb and fb ~= c.part and fb.Parent and saVisible(origin, fb, c.char, myChar, cam) then
            lastReason = "locked (fallback)"
            return { origin = origin, pos = fb.Position, part = fb }
        end
    end

    lastReason = "all blocked by wall"
    return nil
end

-- [PERF] cache hasil 0.03s (shot beruntun tidak hitung ulang)
local cacheTarget, cacheAt = nil, 0
local function computeCached()
    local now = os.clock()
    if now - cacheAt < 0.03 then return cacheTarget end
    cacheAt = now
    cacheTarget = computeTarget()
    return cacheTarget
end

-- // [8] HOOK (guard penuh + filter murah dulu)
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
        -- 1) filter TERMURAH dulu (mayoritas call keluar di sini)
        if not S.Enabled then return original(self, ...) end

        -- 2) guard rekursi (aktif JUGA saat original dipanggil)
        if inHook then
            if os.clock() - hookStamp > 2 then
                inHook = false
            else
                return original(self, ...)
            end
        end

        -- 3) rawequal: C builtin, sangat cepat
        if not ShootGun or not rawequal(self, ShootGun) then return original(self, ...) end

        -- 4) baru cek method (hanya untuk remote kita)
        if getnamecallmethod() ~= "FireServer" then return original(self, ...) end

        if not S.RedirectAll and checkcaller and checkcaller() then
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

        -- [FIX UTAMA] original dipanggil DENGAN guard aktif
        inHook = true; hookStamp = os.clock()
        local okr, r = pcall(original, self, unpack(a))
        inHook = false

        if okr then return r end
        return nil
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
            -- restore HANYA kalau wrapper kita masih aktif (anti rantai)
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
Lib.ToggleKey = Enum.KeyCode.K

local function notify(msg, dur, kind)
    pcall(function() Lib:Notify(msg, dur or 3, kind or "Silent Aim") end)
end

local Win = Lib:CreateWindow({
    Title = "Ro-Netrium",
    Subtitle = "By Zaycapcay & Exterminate0",
    Tag = "SILENT-COMPUTER",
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
    Title = "Ignore Screen Check",
    Default = false,
    Callback = function(v) S.IgnoreScreen = v end,
})
tab:CreateToggle({
    Title = "Redirect Executor Calls",
    Default = false,
    Callback = function(v) S.RedirectAll = v end,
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
local lblState = tab:CreateLabel("State: OFF")
local lblReason = tab:CreateLabel("Reason: idle")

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
    end
end)

tab:CreateSection("Info")
tab:CreateLabel("Hold a gun + click. Shot redirects to the")
tab:CreateLabel("enemy nearest your aim point (1 bullet).")
tab:CreateLabel("Wall Check OFF = shoot through walls.")
tab:CreateLabel("Max Distance 0 = Unlimited.")

notify(hooked and "Mini Silent Aim ready" or "Hook FAILED — check console", 4, "Welcome")
