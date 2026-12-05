--[[
    ============================================================
    RO-NETRIUM MINI: SILENT AIM
    Powered by: Zaycapcay & Exterminate0
    Mini-Version Interface (Silent Aim only)
    ============================================================
]]

-- // [0] GLOBAL STATE & CLEANUP (re-execution safe)
local AimEnv = (typeof(getgenv) == "function" and getgenv()) or _G

-- Disconnect all previous Mini connections to prevent stacking
if AimEnv.RN_MiniConns then
    for _, c in ipairs(AimEnv.RN_MiniConns) do
        pcall(function() c:Disconnect() end)
    end
end
AimEnv.RN_MiniConns = {}
AimEnv.RN_MiniConnCount = 0

local function trackConn(conn)
    if conn then
        AimEnv.RN_MiniConnCount = AimEnv.RN_MiniConnCount + 1
        AimEnv.RN_MiniConns[AimEnv.RN_MiniConnCount] = conn
    end
    return conn
end

-- Destroy previous Mini window instance (if re-executed)
if AimEnv.RN_MiniWin then
    pcall(function() AimEnv.RN_MiniWin:Destroy() end)
    AimEnv.RN_MiniWin = nil
end

-- Destroy stale Monke GUIs left over from previous executions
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
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
local ShootGun = Remotes and Remotes:FindFirstChild("ShootGun")

-- // [2] CONFIGURATION & STATE
local S = {
    SilentAimEnabled = false,
    SilentAimPart = "Torso",
    SilentAimMaxDist = 0,              -- 0 = UNLIMITED
    SilentAimWallCheck = true,
}

-- // [3] UTILITY FUNCTIONS
local padList, padLast = {}, 0
local function getPads()
    if tick() - padLast > 5 then
        padList = {}
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("BasePart") and d.Name:lower():find("pad") then table.insert(padList, d) end
        end
        padLast = tick()
    end
    return padList
end

local function nearPad(pos)
    for _, pad in ipairs(getPads()) do
        if pad and pad.Parent and (pos - pad.Position).Magnitude <= 130 then return true end
    end
    return false
end

local LOBBY_TEAMS = {
    lobby = true, choosing = true, choose = true, spectator = true, spectators = true,
    watching = true, watch = true, waiting = true, wait = true,
    none = true, afk = true, menu = true, idle = true,
}
local function teamOk(p)
    local t = p.Team
    if not t then return false end
    local n = string.lower(tostring(t.Name or ""))
    if n == "" or LOBBY_TEAMS[n] then return false end
    return true
end

local function getRoot()
    local c = LocalPlayer.Character
    return c and c:FindFirstChild("HumanoidRootPart")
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
        or n:find("rifle") or n:find("deagle") or n:find("glock") or n:find("usp") or n:find("awp") or n:find("ak") or n:find("m4")
end

local function heldGun()
    local char = LocalPlayer.Character
    local held = char and char:FindFirstChildOfClass("Tool")
    if held and isGun(held) then return held end
    return nil
end

-- // [4] VISUALS & EFFECTS
local function makeSound(id, parent, vol)
    local s = Instance.new("Sound")
    s.SoundId = "rbxassetid://" .. tostring(id)
    s.Volume = vol or 1
    s.Parent = parent or Workspace
    s:Play()
    Debris:AddItem(s, 5)
    return s
end

local tracers = {}
local function makeTracer(a, b)
    local p = Instance.new("Part")
    p.Name = "RN_Tracer"
    p.Anchored = true
    p.CanCollide = false
    p.Material = Enum.Material.Neon
    p.Color = Color3.new(1, 1, 1)
    p.Size = Vector3.new(0.12, 0.12, (a - b).Magnitude)
    p.CFrame = CFrame.new(a:Lerp(b, 0.5), b)
    p.Parent = Workspace
    table.insert(tracers, p)
    Debris:AddItem(p, 1.5)
end

local function clearTracers()
    for _, p in ipairs(tracers) do if p and p.Parent then p:Destroy() end end
    tracers = {}
end

trackConn(LocalPlayer.CharacterAdded:Connect(function() clearTracers() end))

-- // [5] SILENT AIM CORE
local function aimCenter()
    local cam = Workspace.CurrentCamera
    if not cam then return Vector2.new(0, 0) end
    if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
        return cam.ViewportSize / 2
    end
    local inset = GuiService:GetGuiInset()
    local m = UserInputService:GetMouseLocation()
    return Vector2.new(m.X + inset.X, m.Y + inset.Y)
end

local function getAimPart(char)
    if not char then return nil end
    local function pick(list)
        for _, n in ipairs(list) do
            local p = char:FindFirstChild(n)
            if p and p:IsA("BasePart") then return p end
        end
        return nil
    end
    local c = S.SilentAimPart
    if c == "Head" then
        return pick({ "Head", "HumanoidRootPart" })
    elseif c == "Arm" then
        return pick({ "RightUpperArm", "RightLowerArm", "RightHand", "Right Arm",
                      "LeftUpperArm", "LeftLowerArm", "LeftHand", "Left Arm", "HumanoidRootPart" })
    elseif c == "Leg" then
        return pick({ "RightUpperLeg", "RightLowerLeg", "RightFoot", "Right Leg",
                      "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "Left Leg", "HumanoidRootPart" })
    else
        return pick({ "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart" })
    end
end

local function firstOnScreen(cam, tc, root)
    local list = {}
    local ap = getAimPart(tc)
    if ap then list[#list + 1] = ap end
    local t2 = tc:FindFirstChild("UpperTorso") or tc:FindFirstChild("Torso")
    local h2 = tc:FindFirstChild("Head")
    if t2 then list[#list + 1] = t2 end
    if h2 then list[#list + 1] = h2 end
    if root then list[#list + 1] = root end
    for _, p in ipairs(list) do
        if p and p.Parent then
            local sp, on = cam:WorldToViewportPoint(p.Position)
            if on and sp.Z > 0 then
                return p, Vector2.new(sp.X, sp.Y)
            end
        end
    end
    return nil
end

local function saVisible(origin, part, targetChar, baseIgnore)
    if not part or not part.Parent then return false end
    local ignore = {}
    for _, v in ipairs(baseIgnore) do ignore[#ignore + 1] = v end
    local from = origin
    for _ = 1, 8 do
        local dir = part.Position - from
        if dir.Magnitude <= 0.05 then return true end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = ignore
        rp.IgnoreWater = true
        local hit = Workspace:Raycast(from, dir, rp)
        if not hit or not hit.Instance then return false end
        if hit.Instance:IsDescendantOf(targetChar) then return true end
        local solid, trans = true, 0
        pcall(function() solid = hit.Instance.CanCollide end)
        pcall(function() trans = hit.Instance.Transparency end)
        if (not solid) or trans >= 0.9 then
            ignore[#ignore + 1] = hit.Instance
            from = hit.Position + dir.Unit * 0.05
        else
            return false
        end
    end
    return false
end

-- Compute the best silent-aim target (0 = unlimited distance)
local function computeSilentTarget()
    if not ShootGun then return nil end
    local myRoot = myMatchRoot()
    if not myRoot then return nil end
    if not heldGun() then return nil end
    local cam = Workspace.CurrentCamera
    if not cam then return nil end
    local myTeam = LocalPlayer.Team
    local center = aimCenter()
    local origin = myRoot.Position + Vector3.new(0, 1.5, 0)
    local maxDist = (S.SilentAimMaxDist and S.SilentAimMaxDist > 0) and S.SilentAimMaxDist or math.huge

    local cands = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and teamOk(plr) then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local rt = char and char:FindFirstChild("HumanoidRootPart")
            if char and hum and rt and hum.Health > 0 and char:IsDescendantOf(Workspace) then
                local d3 = (rt.Position - myRoot.Position).Magnitude
                if d3 <= maxDist and not nearPad(rt.Position) then
                    local part, sp = firstOnScreen(cam, char, rt)
                    if part and sp then
                        cands[#cands + 1] = { char = char, root = rt, part = part, sp = sp, team = plr.Team, d3 = d3 }
                    end
                end
            end
        end
    end
    if #cands == 0 then return nil end

    local oppTeam, oppD
    for _, c in ipairs(cands) do
        if c.team ~= myTeam and (not oppD or c.d3 < oppD) then
            oppD, oppTeam = c.d3, c.team
        end
    end
    if not oppTeam then return nil end

    local list = {}
    for _, c in ipairs(cands) do
        if c.team == oppTeam then
            c.aimDist = (c.sp - center).Magnitude
            list[#list + 1] = c
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.aimDist < b.aimDist end)

    local baseIgnore = { LocalPlayer.Character, cam }
    for _, c in ipairs(list) do
        local tryParts = { c.part }
        local t2 = c.char:FindFirstChild("UpperTorso") or c.char:FindFirstChild("Torso")
        local h2 = c.char:FindFirstChild("Head")
        if t2 then tryParts[#tryParts + 1] = t2 end
        if h2 then tryParts[#tryParts + 1] = h2 end
        if c.root then tryParts[#tryParts + 1] = c.root end
        for _, p in ipairs(tryParts) do
            if p and p.Parent then
                local visible = true
                if S.SilentAimWallCheck then
                    visible = saVisible(origin, p, c.char, baseIgnore)
                end
                if visible then
                    return {
                        origin = origin,
                        pos = p.Position,
                        part = p,
                        root = myRoot,
                    }
                end
            end
        end
    end
    return nil
end

-- // [5b] NATIVE SINGLE-PACKET __namecall HOOK (C-stack-overflow proof)
-- FIX 1: native IsA -> game.IsA taken via __index (raw C function),
--         type check does NOT go through __namecall (not recursive).
-- FIX 2: 1 bullet = 1 namecall -> hook calls the native original EXACTLY ONCE
--         then returns; re-entrancy guard prevents the hook re-processing itself.
-- FIX 3: install ONCE only (idempotent). Re-execution only updates the live
--         config, never installs a new hook -> no hook chain -> no C stack overflow.
-- FIX 4: auto-pauses while the MAIN Ro-Netrium script's combat features are
--         active (Kill All / Auto Shoot / Crash All / Server Lag) or while
--         its own remote spam is firing (RN_InternalFire global).

local NativeIsA = game.IsA -- native C function, bypasses __namecall

-- Live config read by the SINGLE hook (updated every execution)
AimEnv.RN_HookCfg = {
    ShootGun = ShootGun,
    S = S,
    compute = computeSilentTarget,
    tracer = makeTracer,
    sound = makeSound,
    mainCombat = function()
        local f = rawget(AimEnv, "RN_MainCombat")
        if type(f) == "function" then
            local ok, active = pcall(f)
            return ok and active or false
        end
        return false
    end,
    internalFire = function() return rawget(AimEnv, "RN_InternalFire") end,
}

-- Capture the TRUE original namecall only once (first run = pure C function)
if not AimEnv.RN_TrueNamecall then
    AimEnv.RN_TrueNamecall = getrawmetatable(game).__namecall
end
local TRUE_NAMECALL = AimEnv.RN_TrueNamecall

local function installSilentHook()
    if AimEnv.RN_HookInstalled then return end -- never re-install (anti-chain)
    local mt = getrawmetatable(game)
    local ok = pcall(function()
        setreadonly(mt, false)
        mt.__namecall = newcclosure(function(self, ...)
            -- GUARD: if already inside the hook, go straight to native (1 packet)
            if rawget(AimEnv, "RN_InHook") then
                return TRUE_NAMECALL(self, ...)
            end

            local cfg = rawget(AimEnv, "RN_HookCfg")
            local method = getnamecallmethod()

            if method == "FireServer"
                and cfg and cfg.ShootGun
                and rawequal(self, cfg.ShootGun)       -- rawequal, not __eq
                and NativeIsA(self, "RemoteEvent")     -- native IsA (FIX 1)
                and cfg.S.SilentAimEnabled
                and not cfg.mainCombat()                -- main script combat features (FIX 4)
                and not cfg.internalFire()              -- main script remote spam (FIX 4)
            then
                local isOurs = false
                pcall(function() isOurs = checkcaller and checkcaller() end)
                if not isOurs then
                    local target = cfg.compute()
                    if target then
                        local args = {...}
                        args[1] = target.origin
                        args[2] = target.pos
                        args[3] = target.part
                        args[4] = target.pos

                        -- exactly ONE namecall packet per shot (FIX 2)
                        AimEnv.RN_InHook = true
                        pcall(function()
                            cfg.tracer(target.origin, target.pos)
                            cfg.sound(139527135965700, target.root, 1)
                        end)
                        local ok2, r = pcall(TRUE_NAMECALL, self, unpack(args))
                        AimEnv.RN_InHook = false
                        if ok2 then return r else error(r, 2) end
                    end
                end
            end

            -- Default: exactly ONE native call, never re-processed
            return TRUE_NAMECALL(self, ...)
        end)
        setreadonly(mt, true)
    end)
    if ok then
        AimEnv.RN_HookInstalled = true
        AimEnv.RN_SilentHooked = true
    else
        warn("[Ro-Netrium Mini] Silent Aim hook failed to install")
    end
end
installSilentHook()
-- Hook is persistent: no re-install needed on respawn (install-once).

-- // [6] UI (Mini-Version, compact)
local Lib = loadstring(game:HttpGet("https://raw.githubusercontent.com/NXC9UVXK/LEKz4VKd-BASERNET/refs/heads/main/Uzn2kX7R-Monke.luau"))()

Lib:SetTheme("Crimson")
if Lib.ThemeName ~= "Crimson" then
    Lib:SetTheme("Crimson")
    Lib:SetAccent(Color3.fromRGB(235, 45, 65))
end
Lib:SetRainbow(false)
Lib:SetParticles(false)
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

-- Make the window SMALLER (compact mini interface)
-- The Monke window contains a UIScale on its Main frame; lowering it
-- shrinks the entire UI uniformly. 0.78 = about 22% smaller.
task.spawn(function()
    for _ = 1, 20 do
        local done = false
        pcall(function()
            local gui = Win.gui
            local main = gui and gui:FindFirstChild("Main")
            if main then
                for _, ch in ipairs(main:GetChildren()) do
                    if ch:IsA("UIScale") then
                        ch.Scale = 0.78
                        done = true
                    end
                end
            end
        end)
        if done then break end
        task.wait(0.2)
    end
end)

-- Turn Silent Aim off when the Mini window is destroyed/closed
pcall(function()
    Win.gui.Destroying:Connect(function()
        pcall(function() S.SilentAimEnabled = false end)
    end)
end)

local tab = Win:CreateTab("SILENT AIM")

tab:CreateSection("Silent Aim")
local tAim = tab:CreateToggle({
    Title = "Enable Silent Aim",
    Default = false,
    Callback = function(v)
        S.SilentAimEnabled = v
    end,
})
local tWall = tab:CreateToggle({
    Title = "Wall Check",
    Default = true,
    Callback = function(v)
        S.SilentAimWallCheck = v
    end,
})
tab:CreateDropdown({
    Title = "Aim Part",
    Options = { "Leg", "Arm", "Torso", "Head" },
    Default = "Torso",
    Callback = function(opt)
        S.SilentAimPart = opt
        notify("Aim Part: " .. tostring(opt), 2, "Silent Aim")
    end,
})
tab:CreateSlider({
    Title = "Max Distance (0 = Unlimited)",
    Min = 1000,
    Max = 5000,
    Default = 0,
    Callback = function(v)
        S.SilentAimMaxDist = v
    end,
})

tab:CreateSection("Keybind")
local bindKey = Enum.KeyCode.J
tab:CreateKeybind({
    Title = "Toggle Silent Aim",
    Default = bindKey,
    Callback = function(key)
        if key == bindKey then
            -- the key was pressed: toggle
            local newState = not S.SilentAimEnabled
            S.SilentAimEnabled = newState
            pcall(function() tAim.Set(newState) end)
            notify(newState and "Silent Aim ON" or "Silent Aim OFF", 2, "Silent Aim")
        else
            -- the user assigned a new key: just store it, don't toggle
            bindKey = key
        end
    end,
})

tab:CreateSection("Info")
tab:CreateLabel("Hold a gun + click. The shot redirects to the")
tab:CreateLabel("enemy nearest your aim point (1 bullet, no doubles).")
tab:CreateLabel("Works in-match only (targets the opposite team).")
tab:CreateLabel("Max Distance 0 = Unlimited.")
tab:CreateLabel("Auto-pauses while the main Ro-Netrium script's")
tab:CreateLabel("Kill All / Auto Shoot / Crash All / Server Lag is ON.")

-- // [7] WELCOME
notify("Mini Silent Aim loaded! Hold a gun and click", 4, "Welcome")
