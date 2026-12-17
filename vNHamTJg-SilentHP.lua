--[[
    ============================================================
    RO-NETRIUM MINI: SILENT AIM - MOBILE EDITION V2 (FIXED)
    Powered by: Zaycapcay & Exterminate0
    Mobile only: tap anywhere on screen -> the shot FIRES and locks on.
    PC (mouse aim / keyboard keybinds) removed - use the PC build there.
    Kill notifications removed (not needed).

    WHY V1 DID NOTHING ON PHONES (V2 FIXES):
    1. V1 was PASSIVE: it only re-aimed packets the GAME sent. On mobile
       the game often sends NO ShootGun packet when you tap (it wants an
       enemy exactly under your finger), so nothing ever happened.
       V2 is ACTIVE: every tap sends the packet itself (V22-verified
       protocol) - the tap always produces a hit.
    2. V1 guessed the shot origin (root + 1.5). The server can reject
       that. V2 uses the game's own CharacterRayOrigin module - the
       EXACT origin the real client sends (same fix as the PC V22 build).
    3. The hook no longer overwrites arg 1 (the game's own origin).
       It only redirects aimPos / hitInstance / hitPos.
    4. Jitter + gun Cooldown pacing on self-sent packets (no duplicate
       packets, no cooldown rejections).
    5. Double-fire guard: when V2 sends the tap packet, the game's own
       duplicate packet for the same tap is swallowed (one packet per tap).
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
            -- RN_MiniKillNotif = leftover from the old build (notifications removed)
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

local LocalPlayer = Players.LocalPlayer

-- // [1b] MOBILE ONLY GATE
-- This build is made for phones/tablets (the PC version already exists).
if not UserInputService.TouchEnabled then
    warn("[Ro-Netrium Mini Mobile] MOBILE ONLY build - no touch input found. Use the PC version instead.")
    return
end

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
local ShootGun = Remotes and Remotes:FindFirstChild("ShootGun")

-- // [2] STATE
local S = {
    Enabled = false,
    TapFire = true,      -- ACTIVE mode: tap sends the packet itself
    AimPart = "Torso",
    MaxDist = 0,
    WallCheck = true,
    TapMarker = false,   -- small dot at the current aim point
}
local lastReason = "idle"
local lastTargetName = "-"

-- // [3] REMOTE + ORIGIN RESOLVER (background - never runs inside the hook)
-- ShootGun = the gun kill remote. CharacterRayOrigin = the game's own
-- module that returns the EXACT origin the real client sends (the PC V22
-- build proved this passes the server's origin validation).
local RN_CharOrigin = nil

local function resolveCharOrigin()
    local ok, mod = pcall(function()
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        return modules and modules:FindFirstChild("CharacterRayOrigin")
    end)
    if ok and mod then
        local ok2, fn = pcall(require, mod)
        if ok2 and type(fn) == "function" then RN_CharOrigin = fn end
    end
end
pcall(resolveCharOrigin)

task.spawn(function()
    while true do
        if not ShootGun or not ShootGun.Parent then
            pcall(function()
                local r = ReplicatedStorage:FindFirstChild("Remotes")
                local g = r and r:FindFirstChild("ShootGun")
                if g then ShootGun = g end
            end)
        end
        if not RN_CharOrigin then
            pcall(resolveCharOrigin)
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

local function findBackpackGun()
    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not bp then return nil end
    for _, t in ipairs(bp:GetChildren()) do
        if isGun(t) then return t end
    end
    return nil
end

-- MOBILE UX: if the gun is in the backpack, equip it automatically so a
-- tap never dies just because the wrong tool was held.
local function equipGun()
    local tool = heldGun()
    if tool then return tool end
    local bpGun = findBackpackGun()
    if not bpGun then return nil end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end
    pcall(function() hum:EquipTool(bpGun) end)
    task.wait(0.08)
    return heldGun()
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

-- // [6] AIM POINT (tap tracking)
-- MOBILE AIM POINT: the last place you tapped on the game area.
-- Every tap moves the aim point, so wherever you tap / shoot on screen,
-- the enemy nearest to that point gets hit.
-- GetMouseLocation() and Camera:WorldToViewportPoint() share the SAME
-- screen space (both include the GUI inset) - no inset math needed.
local lastTap = Vector2.new(0, 0)
local hasTap = false

-- forward declaration - the real marker implementation lives in the UI section
local updateTapMarker = function() end

-- forward declaration - the full tap pipeline (marker + shooting) is
-- wired up in the engine section below
local handleTap = function(input, gameProcessed) end

trackConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.UserInputType ~= Enum.UserInputType.Touch then return end
    if gameProcessed then return end -- taps on UI (our menu, Roblox buttons) never aim
    handleTap(input, gameProcessed)
end))

local function tapScreenPos(input)
    local ok, m = pcall(UserInputService.GetMouseLocation, UserInputService)
    if ok and m then return Vector2.new(m.X, m.Y) end
    -- fallback: the touch position from the input object itself
    if input then return Vector2.new(input.Position.X, input.Position.Y) end
    return nil
end

local function aimCenter()
    local cam = Workspace.CurrentCamera
    if not cam then return Vector2.new(0, 0) end
    if hasTap then
        return lastTap
    end
    -- no tap yet: default to the middle of the screen
    return cam.ViewportSize / 2
end

-- // [7] PARTS + VISIBILITY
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
    if ap then n = n + 1 scratch[n] = ap end
    local t2 = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    if t2 and t2 ~= ap then n = n + 1 scratch[n] = t2 end
    local h2 = char:FindFirstChild("Head")
    if h2 and h2 ~= ap and h2 ~= t2 then n = n + 1 scratch[n] = h2 end
    if root and root ~= ap and root ~= t2 and root ~= h2 then n = n + 1 scratch[n] = root end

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
            count = count + 1
            ignoreBuf[count] = inst
            from = hit.Position + dir.Unit * 0.05
        else
            return false
        end
    end
    return false
end

-- // [8] TARGET (lightweight method, capped for performance)
local function computeTarget()
    lastTargetName = "-"
    local myRoot, why = myMatchRoot()
    if not myRoot then lastReason = why or "no root" return nil end
    if not heldGun() then lastReason = "not holding gun" return nil end
    local cam = Workspace.CurrentCamera
    if not cam then lastReason = "no camera" return nil end

    -- EXACT origin the real client sends (game module, chest fallback)
    local originObj, originVec = nil, nil
    if RN_CharOrigin then
        pcall(function()
            local res = RN_CharOrigin(myRoot.Parent)
            if res ~= nil then
                originObj = res
                if typeof(res) == "Vector3" then originVec = res
                else originVec = res.Position end
            end
        end)
    end
    if not originVec then
        originVec = myRoot.Position + Vector3.new(0, 1.5, 0)
        originObj = originVec
    end

    local myChar = LocalPlayer.Character
    local myTeam = LocalPlayer.Team
    local center = aimCenter()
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
                        nc = nc + 1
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
            nl = nl + 1 list[nl] = c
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
        return { origin = originObj, pos = c.part.Position, part = c.part, name = c.name }
    end

    -- [PERF] max 3 candidates, 2 parts each
    local limit = math.min(nl, 3)
    for i = 1, limit do
        local c = list[i]
        if c.part and c.part.Parent and saVisible(originVec, c.part, c.char, myChar, cam) then
            lastTargetName = c.name
            lastReason = "locked (visible)"
            return { origin = originObj, pos = c.part.Position, part = c.part, name = c.name }
        end
        local fb = c.char:FindFirstChild("UpperTorso")
            or c.char:FindFirstChild("Torso")
            or c.root
        if fb and fb ~= c.part and fb.Parent and saVisible(originVec, fb, c.char, myChar, cam) then
            lastTargetName = c.name
            lastReason = "locked (fallback)"
            return { origin = originObj, pos = fb.Position, part = fb, name = c.name }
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

-- // [9] SEND ENGINE (ported from the working PC V22 build)
-- ShootGun protocol (decompiled): ShootGun:FireServer(CharacterRayOrigin, aimPos, hitInstance, hitPos)
-- Fastest SAFE fire rate = the gun's own Cooldown attribute (+ margin).
local function getGunCooldown(tool)
    local cd = 0.1
    pcall(function()
        local c = tool and tool:GetAttribute("Cooldown")
        if type(c) == "number" and c > 0 then cd = math.max(c, 0.05) end
    end)
    return cd
end

-- Micro-jitter so no two packets ever carry identical Vector3s
-- (the server rejects duplicated packets)
local function jitterVec(v, amt)
    amt = amt or 0.35
    if amt <= 0 then return v end
    return v + Vector3.new(
        (math.random() - 0.5) * 2 * amt,
        (math.random() - 0.5) * 1.2 * amt,
        (math.random() - 0.5) * 2 * amt)
end

-- packet stamps for the double-fire guard:
--   gunLastShot = pacing   | selfShotAt = our packet just went out
--   anyPacketAt  = ANY ShootGun packet went out (ours or hook-redirected)
local gunLastShot, selfShotAt, anyPacketAt = 0, 0, 0

-- ACTIVE tap fire: WE send the packet ourselves (dot-call -> bypasses the
-- hook, no self-interception). Args follow the decompiled protocol.
local function fireGunPacket(target)
    if not ShootGun then return false end
    local part = (target.part and target.part.Parent) and target.part
    if not part then return false end
    local originObj = target.origin
    if not originObj then return false end
    local jp = jitterVec(part.Position)
    local ok = pcall(function()
        ShootGun.FireServer(ShootGun, originObj, jp, part, jp)
    end)
    local now = os.clock()
    gunLastShot, selfShotAt, anyPacketAt = now, now, now
    lastReason = "shot sent (tap)"
    lastTargetName = target.name or "-"
    return ok
end

-- forward declaration - filled in right below
local processTapShot = function() end

-- If the tap lands inside the gun's cooldown window, ONE retry is
-- scheduled right after the cooldown ends (no packet spam, no stacking).
local pendingShot = false

local function scheduleTapShot(remaining)
    if pendingShot or remaining > 1.5 then return end
    pendingShot = true
    task.delay(remaining + 0.02, function()
        pendingShot = false
        processTapShot()
    end)
end

processTapShot = function()
    if not S.Enabled or not S.TapFire then return end

    -- a ShootGun packet JUST went out (the hook redirected the game's own
    -- shot for this tap) - sending ours too would duplicate it
    if os.clock() - anyPacketAt < 0.35 then
        lastReason = "packet just sent - skipped"
        return
    end

    -- gun: held, or auto-equipped from the backpack (mobile friendly)
    local tool = heldGun() or equipGun()
    if not tool then
        lastReason = "no gun"
        return
    end

    -- Smart Rate: never fire inside the gun's Cooldown window
    local cd = getGunCooldown(tool) + 0.03
    local elapsed = os.clock() - gunLastShot
    if elapsed < cd then
        local remaining = cd - elapsed
        lastReason = string.format("cooldown %.1fs - queued", remaining)
        scheduleTapShot(remaining)
        return
    end

    local target = computeCached()
    if not target then return end
    fireGunPacket(target)
end

-- full tap pipeline: move the aim point -> draw the marker -> shoot
handleTap = function(input, gameProcessed)
    local pos = tapScreenPos(input)
    if pos then
        lastTap = pos
        hasTap = true
    end
    pcall(updateTapMarker)
    task.spawn(processTapShot)
end

-- // [10] HOOK (redirects the game's own shots + swallows tap duplicates)
-- If the executor lacks hook primitives the hook is skipped entirely:
-- ACTIVE tap fire never needs it, so the script still fully works.
local function installHook()
    if typeof(getrawmetatable) ~= "function" then return false end
    if typeof(getnamecallmethod) ~= "function" then return false end
    local okm, mt = pcall(getrawmetatable, game)
    if not okm or not mt then return false end
    local original = mt.__namecall
    local unpackArgs = table.unpack or unpack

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

            -- we just fired the tap packet ourselves: swallow the game's
            -- duplicate for the same tap (one packet per tap only)
            if os.clock() - selfShotAt < 0.6 then return nil end

            inHook = true; hookStamp = os.clock()
            local okc, target = pcall(computeCached)
            inHook = false

            -- no target: let the game's normal shot through untouched
            if not (okc and target) then return original(self, ...) end

            local part = (target.part and target.part.Parent) and target.part
            local jp = jitterVec((part and part.Position) or target.pos)

            -- keep a[1] (the game's own CharacterRayOrigin) untouched:
            -- it is the origin the server expects.
            local a = { ... }
            if #a >= 4 then
                a[2] = jp          -- aimPos    -> enemy part
                a[3] = part        -- hitInstance -> enemy part
                a[4] = jp          -- hitPos    -> enemy part
            elseif #a >= 2 then
                a[2] = jp
            end

            inHook = true; hookStamp = os.clock()
            local okr, r = pcall(original, self, unpackArgs(a))
            inHook = false

            if okr then
                anyPacketAt = os.clock()
                lastReason = "locked (redirect)"
                lastTargetName = target.name or "-"
                return r
            end
            return nil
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
    if not installed then warn("[Ro-Netrium Mini] Hook install failed (tap fire still works).") end
    return installed
end
local hooked = false
do
    local okH, resH = pcall(installHook)
    if okH and resH == true then hooked = true end
end

-- // [11] UI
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
    Subtitle = "By Ro-Netrium & Zeutron Team",
    Tag = "SILENT-MOBILE",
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

-- // [11b] TAP AIM MARKER (small dot at the current aim point)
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

-- called by the tap tracker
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
    Title = "Tap Fire (Shoot On Tap)",
    Default = true,
    Callback = function(v)
        S.TapFire = v
        notify(v and "Tap Fire ON - every tap shoots the nearest enemy"
            or "Tap Fire OFF - only redirect the game's own shots", 2)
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
tab:CreateLabel("Hook: " .. (hooked and "installed" or "tap-fire mode"))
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
        task.wait(0.5)
        if not Win or not Win.gui or not Win.gui.Parent then return end
        setLabel(lblState, "State: " .. (S.Enabled and "ON" or "OFF")
            .. "  |  Tap Fire: " .. (S.TapFire and "ON" or "OFF")
            .. "  |  Wall: " .. (S.WallCheck and "ON" or "OFF"))
        setLabel(lblReason, "Reason: " .. tostring(lastReason))
        setLabel(lblTarget, "Target: " .. tostring(lastTargetName))
    end
end)

tab:CreateSection("Info")
tab:CreateLabel("MOBILE: tap anywhere on screen = aim + fire.")
tab:CreateLabel("The tap locks onto the enemy nearest")
tab:CreateLabel("your tap and sends the shot itself,")
tab:CreateLabel("even if the game ignored your tap.")
tab:CreateLabel("Wall Check OFF = shoot through walls.")
tab:CreateLabel("Gun in backpack = equipped automatically.")
tab:CreateLabel("Tap Fire OFF = redirect-only mode.")

notify(hooked and "Silent aim" or "Mini Silent Aim ready", 4, "Welcome")
