--[[
    ============================================================
    RO-NETRIUM MINI: SILENT AIM (LIGHT)
    Powered by: Zaycapcay & Exterminate0
    - Plain __namecall, no hook chaining
    - Lightweight target scan
    ============================================================
]]

-- // [0] ENV + CLEANUP
local AimEnv = (typeof(getgenv) == "function" and getgenv()) or _G

-- Putuskan koneksi lama
if AimEnv.RN_MiniConns then
    for _, c in ipairs(AimEnv.RN_MiniConns) do
        pcall(function() c:Disconnect() end)
    end
end
AimEnv.RN_MiniConns = {}

local function trackConn(conn)
    if conn then table.insert(AimEnv.RN_MiniConns, conn) end
    return conn
end

-- [FIX 1] RESTORE hook kita yang lama SEBELUM pasang baru -> tidak ada rantai
if type(AimEnv.RN_MiniRestore) == "function" then
    pcall(AimEnv.RN_MiniRestore)
    AimEnv.RN_MiniRestore = nil
end
AimEnv.RN_HookInstalled = nil
AimEnv.RN_TrueNamecall = nil
AimEnv.RN_InHook = nil

-- Hancurkan window lama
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
    MaxDist = 0,          -- 0 = unlimited
    WallCheck = true,
}

-- // [3] PAD CACHE (background, chunked — tidak pernah di dalam hook)
local pads = {}
local function refreshPads()
    local ok, all = pcall(function() return Workspace:GetDescendants() end)
    if not ok or type(all) ~= "table" then return end
    local found = {}
    for i = 1, #all do
        local d = all[i]
        if d:IsA("BasePart") and string.find(string.lower(d.Name), "pad", 1, true) then
            found[#found + 1] = d
        end
        if i % 1500 == 0 then task.wait() end
    end
    pads = found
end
task.spawn(function()
    while true do
        pcall(refreshPads)
        task.wait(20)
    end
end)

local function nearPad(pos)
    for i = 1, #pads do
        local pad = pads[i]
        if pad and pad.Parent and (pos - pad.Position).Magnitude <= 130 then
            return true
        end
    end
    return false
end

-- // [4] TEAM / TOOL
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
    if not teamOk(LocalPlayer) then return nil end
    local char = LocalPlayer.Character
    if not char or not char:IsDescendantOf(Workspace) then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 then return nil end
    if nearPad(root.Position) then return nil end
    return root
end

-- // [5] AIM HELPERS
local insetCached = Vector2.new(0, 0)
pcall(function() insetCached = GuiService:GetGuiInset() end)
local isTouch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local function aimCenter()
    local cam = Workspace.CurrentCamera
    if not cam then return Vector2.new(0, 0) end
    if isTouch then return cam.ViewportSize / 2 end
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

-- Wall check ringan: maksimal 3 langkah, skip part non-solid
local function wallVisible(origin, part, char, baseIgnore)
    if not part or not part.Parent then return false end
    local ignore = { baseIgnore[1], baseIgnore[2] }
    local from = origin
    for _ = 1, 3 do
        local dir = part.Position - from
        if dir.Magnitude < 0.05 then return true end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = ignore
        rp.IgnoreWater = true
        local hit = Workspace:Raycast(from, dir, rp)
        if not hit or not hit.Instance then return false end
        local inst = hit.Instance
        if inst:IsDescendantOf(char) then return true end
        if (not inst.CanCollide) or inst.Transparency >= 0.9 then
            ignore[#ignore + 1] = inst
            from = hit.Position + dir.Unit * 0.05
        else
            return false
        end
    end
    return false
end

-- // [6] TARGET: SATU PASS, tanpa sort / tabel besar
local function computeTarget()
    local myRoot = myMatchRoot()
    if not myRoot then return nil end
    if not heldGun() then return nil end
    local cam = Workspace.CurrentCamera
    if not cam then return nil end

    local center = aimCenter()
    local origin = myRoot.Position + Vector3.new(0, 1.5, 0)
    local maxDist = (S.MaxDist and S.MaxDist > 0) and S.MaxDist or math.huge
    local myTeam = LocalPlayer.Team

    local bestChar, bestPart, bestScore
    local altChar, altPart, altScore

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Team ~= myTeam and teamOk(plr) then
            local char = plr.Character
            if char then
                local hum = char:FindFirstChildOfClass("Humanoid")
                local rt = char:FindFirstChild("HumanoidRootPart")
                if hum and rt and hum.Health > 0 then
                    local d3 = (rt.Position - myRoot.Position).Magnitude
                    if d3 <= maxDist and not nearPad(rt.Position) then
                        local part = getAimPart(char)
                        if part then
                            local sp, on = cam:WorldToViewportPoint(part.Position)
                            if on and sp.Z > 0 then
                                local dx, dy = sp.X - center.X, sp.Y - center.Y
                                local score = dx * dx + dy * dy
                                if not bestScore or score < bestScore then
                                    altChar, altPart, altScore = bestChar, bestPart, bestScore
                                    bestChar, bestPart, bestScore = char, part, score
                                elseif not altScore or score < altScore then
                                    altChar, altPart, altScore = char, part, score
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if not bestPart then return nil end

    local ignore = { LocalPlayer.Character, cam }
    local chars = { bestChar, altChar }
    local parts = { bestPart, altPart }

    for i = 1, 2 do
        local char, part = chars[i], parts[i]
        if char and part and part.Parent then
            if not S.WallCheck then
                return { origin = origin, pos = part.Position, part = part }
            end
            if wallVisible(origin, part, char, ignore) then
                return { origin = origin, pos = part.Position, part = part }
            end
            -- fallback: torso / root kalau part utama kehalang
            local fb = char:FindFirstChild("UpperTorso")
                or char:FindFirstChild("Torso")
                or char:FindFirstChild("HumanoidRootPart")
            if fb and fb ~= part and wallVisible(origin, fb, char, ignore) then
                return { origin = origin, pos = fb.Position, part = fb }
            end
        end
    end
    return nil
end

-- // [7] PLAIN __NAMECALL (install fresh, restore old — no chain)
local function installHook()
    if not ShootGun then
        warn("[Ro-Netrium Mini] ShootGun remote not found.")
        return
    end

    local mt = getrawmetatable(game)
    local original = mt.__namecall

    local function unlock(v)
        if typeof(setreadonly) == "function" then
            pcall(setreadonly, mt, v)
        elseif typeof(make_writeable) == "function" and not v then
            pcall(make_writeable, mt)
        end
    end

    local busy = false

    unlock(false)
    local ok = pcall(function()
        mt.__namecall = newcclosure(function(self, ...)
            -- Re-entrancy guard: raycast / IsDescendantOf di dalam compute
            if busy then return original(self, ...) end

            if not S.Enabled then return original(self, ...) end
            if not rawequal(self, ShootGun) then return original(self, ...) end
            if getnamecallmethod() ~= "FireServer" then return original(self, ...) end

            busy = true
            local okc, target = pcall(computeTarget)
            busy = false

            if okc and target then
                local a = { ... }
                a[1] = target.origin
                a[2] = target.pos
                a[3] = target.part
                a[4] = target.pos
                return original(self, unpack(a))
            end

            return original(self, ...)
        end)
    end)
    unlock(true)

    if ok then
        AimEnv.RN_MiniRestore = function()
            local m = getrawmetatable(game)
            if typeof(setreadonly) == "function" then pcall(setreadonly, m, false) end
            pcall(function() m.__namecall = original end)
            if typeof(setreadonly) == "function" then pcall(setreadonly, m, true) end
        end
        AimEnv.RN_MiniHooked = true
    else
        warn("[Ro-Netrium Mini] Failed to install __namecall hook.")
    end
end
installHook()

-- // [8] UI (Mini)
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
    Tag = "MINI-VERSION",
    TagColor = Color3.fromRGB(235, 45, 65),
})
AimEnv.RN_MiniWin = Win

-- Perkecil UI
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

-- Matikan aim + lepas hook saat window ditutup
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
    Callback = function(v) S.Enabled = v end,
})
tab:CreateToggle({
    Title = "Wall Check",
    Default = true,
    Callback = function(v) S.WallCheck = v end,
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
    Min = 0,          -- [FIX] dulu Min 5000, jadi Default 0 tidak mungkin
    Max = 9999,
    Default = 0,
    Step = 100,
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

tab:CreateSection("Info")
tab:CreateLabel("Hold a gun + click. Shot redirects to the")
tab:CreateLabel("enemy nearest your aim point (1 bullet).")
tab:CreateLabel("In-match only, opposite team only.")
tab:CreateLabel("Max Distance 0 = Unlimited.")
tab:CreateLabel("Hook auto-removed when window closes.")

notify("Mini Silent Aim loaded", 4, "Welcome")
