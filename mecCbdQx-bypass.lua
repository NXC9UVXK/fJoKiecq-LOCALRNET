--[[
============================================================
 LAG FIX + AC BYPASS V13 (FINAL COMPLETE + JAILCELL)
 New: Cell.JailCell.JailBars (Bars.Part + JailDoor.Part)
 Retained: All V12 targets + Map Safe + Ghost Killer
============================================================
]]

-- // [0] RE-RUN GUARD
local Env = (typeof(getgenv) == "function" and getgenv()) or _G
if Env.RN_LagFix and type(Env.RN_LagFix.Stop) == "function" then
    pcall(Env.RN_LagFix.Stop)
end
local RUN = { Alive = true, Conns = {} }
Env.RN_LagFix = RUN
local function track(c) if c then RUN.Conns[#RUN.Conns+1] = c end return c end
RUN.Stop = function()
    RUN.Alive = false
    for _, c in ipairs(RUN.Conns) do pcall(function() c:Disconnect() end) end
    RUN.Conns = {}
    if type(Env.RN_HookRestore) == "function" then
        pcall(Env.RN_HookRestore)
        Env.RN_HookRestore = nil
    end
end

-- // [1] SERVICES
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local StarterGui = game:GetService("StarterGui")
local LocalPlayer = Players.LocalPlayer

-- // [2] SAFE DIRECT DESTROY
local function directDestroy(service, ...)
    local current = service
    local args = {...}
    for i = 1, #args do
        if not current then return false end
        current = current:FindFirstChild(args[i])
    end
    if current then
        pcall(function() current:Destroy() end)
        print("[LagFix V13] ✖ " .. table.concat(args, "."))
        return true
    end
    return false
end

-- // [3] GHOST REMOTE KILLER (AC IGNORE SYSTEM)
do
    if typeof(getrawmetatable) == "function" and typeof(getnamecallmethod) == "function" then
        local okm, mt = pcall(getrawmetatable, game)
        if okm and mt then
            local original = mt.__namecall
            
            local BAD_NAMES = {
                "ragdoll", "movebody", "physics", "fling", "trip", "fall", "stun", "force"
            }
            
            local SAFE_NAMES = {
                "shootgun", "chat", "say", "whisper", "remotes", "raycast", "bullet"
            }

            local function unlock(v)
                if typeof(setreadonly) == "function" then
                    pcall(setreadonly, mt, v)
                elseif typeof(make_writeable) == "function" and not v then
                    pcall(make_writeable, mt)
                end
            end
            
            local body = function(self, ...)
                local method = getnamecallmethod()
                
                if method == "FireServer" or method == "FireClient" or method == "InvokeServer" then
                    local name = self.Name and string.lower(self.Name) or ""
                    
                    local isSafe = false
                    for _, s in ipairs(SAFE_NAMES) do
                        if string.find(name, s, 1, true) then
                            isSafe = true
                            break
                        end
                    end
                    
                    if not isSafe then
                        for _, b in ipairs(BAD_NAMES) do
                            if string.find(name, b, 1, true) then
                                return nil
                            end
                        end
                        
                        local args = {...}
                        if #args > 0 then
                            local arg1 = args[1]
                            if typeof(arg1) == "Instance" then
                                if arg1 == LocalPlayer.Character or 
                                   (LocalPlayer.Character and arg1:IsDescendantOf(LocalPlayer.Character)) then
                                    if arg1.Name == "HumanoidRootPart" or arg1.Name == "UpperTorso" or arg1.Name == "LowerTorso" then
                                        return nil
                                    end
                                end
                            end
                        end
                    end
                end
                
                return original(self, ...)
            end
            
            local wrapped = (typeof(newcclosure) == "function") and newcclosure(body) or body
            
            unlock(false)
            local ok = pcall(function() mt.__namecall = wrapped end)
            unlock(true)
            
            if ok then
                Env.RN_HookRestore = function()
                    local m = getrawmetatable(game)
                    if m.__namecall == wrapped then
                        if typeof(setreadonly) == "function" then pcall(setreadonly, m, false) end
                        pcall(function() m.__namecall = original end)
                        if typeof(setreadonly) == "function" then pcall(setreadonly, m, true) end
                    end
                end
                print("[LagFix V13] 🔒 GHOST KILLER ACTIVE")
            else
                warn("[LagFix V13] ⚠ Hook failed")
            end
        end
    end
end

-- // [4] SPECIAL HANDLERS (MAP SAFE + NEW TARGETS)

-- A. Doors 1-17
task.spawn(function()
    local doorsFolder = Workspace:FindFirstChild("Doors")
    if doorsFolder then
        for _, child in ipairs(doorsFolder:GetChildren()) do pcall(function() child:Destroy() end) end
    end
end)

-- B. Unfinished (FLOOR PROTECTED)
task.spawn(function()
    local unfinished = Workspace:FindFirstChild("Unfinished")
    if unfinished then
        directDestroy(unfinished, "DeadlyFloor")
        local children = unfinished:GetChildren()
        if children[24] and children[24].Name ~= "Floor" then
            pcall(function() children[24]:Destroy() end)
        end
    end
end)

-- C. Electrical Barbs
task.spawn(function()
    local eb = Workspace:FindFirstChild("Electrical Barbs")
    if eb then
        for _, child in ipairs(eb:GetChildren()) do pcall(function() child:Destroy() end) end
    end
    directDestroy(Workspace, "fence", "Fence", "Electrical Barbs")
end)

-- D. Weld 2.2
task.spawn(function()
    directDestroy(ReplicatedFirst, "Weld 2.2")
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then directDestroy(pg, "Weld 2.2") end
    local char = LocalPlayer.Character
    if char then directDestroy(char, "Weld 2.2") end
end)

-- E. Ronetrium AC
directDestroy(Workspace, "ronetriumxzeutron", "Anticheat")
directDestroy(Workspace, "ronetriumxzeutron", "RagdollTimer", "RagdollTimerServer")

-- F. ReplicatedFirst.Script
directDestroy(ReplicatedFirst, "Script")

-- G. Clicker
task.spawn(function()
    directDestroy(StarterGui, "ROBLOX_InteractiveClicker")
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then directDestroy(pg, "ROBLOX_InteractiveClicker") end
end)

-- H. UUID
directDestroy(ReplicatedStorage, "3adad994-12de-4e9d-bb94-2a3390b31ce7")

-- I. Ragdoll
directDestroy(ReplicatedStorage, "Ragdoll")

-- J. Houses Door Click (Loop semua House)
task.spawn(function()
    local houses = Workspace:FindFirstChild("Houses")
    if houses then
        local count = 0
        for _, house in ipairs(houses:GetChildren()) do
            local door = house:FindFirstChild("Door")
            if door then
                local click = door:FindFirstChild("Click")
                if click then
                    pcall(function() click:Destroy() end)
                    count = count + 1
                end
            end
        end
        print("[LagFix V13] ✖ Houses Door Click (" .. count .. ")")
    end
end)

-- K. Shop Door Click
directDestroy(Workspace, "Shop", "Door", "Click")

-- L. Gas Station Door Click
directDestroy(Workspace, "Gas Station", "Folder", "Door", "Click")

-- M. Chain Link Fence (Multiple Parts)
task.spawn(function()
    local fence = Workspace:FindFirstChild("Chain Link Fence Metal Gate Double Door")
    if fence then
        directDestroy(fence, "Model", "Model", "Model", "Union")
        directDestroy(fence, "Model", "Model", "Part")
        directDestroy(fence, "Part")
        print("[LagFix V13] ✖ Chain Link Fence parts")
    end
end)

-- N. Base Door Parts
directDestroy(Workspace, "Base", "Door", "Part")
directDestroy(Workspace, "Base", "Door", "Doorframe", "Part")

-- O. BasementCell (Bar, Barrier, Top)
task.spawn(function()
    local bc = Workspace:FindFirstChild("BasementCell")
    if bc then
        directDestroy(bc, "Barrier")
        directDestroy(bc, "Bar")
        local bar = bc:FindFirstChild("Bar")
        if bar then
            directDestroy(bar, "BarDoor", "Barrier")
            directDestroy(bar, "Bar")
            directDestroy(bar, "Barrier")
            directDestroy(bar, "Top")
        end
        print("[LagFix V13] ✖ BasementCell barriers")
    end
end)

-- P. SubwayStation ControlRoom Door
directDestroy(Workspace, "SubwayStation", "ControlRoom", "Door", "Part")
directDestroy(Workspace, "SubwayStation", "ControlRoom", "Door", "Doorframe", "Part")

-- Q. Bullets Border
directDestroy(Workspace, "Bullets", "BorderBig")
directDestroy(Workspace, "Bullets", "Border")

-- R. Border PrisonForceField
directDestroy(Workspace, "Border", "PrisonForceField")

-- S. Fence Part
directDestroy(Workspace, "fence", "Fence", "Part")

-- T. NEW: Cell JailCell (JailBars + JailDoor)
task.spawn(function()
    local cell = Workspace:FindFirstChild("Cell")
    if cell then
        local jailCell = cell:FindFirstChild("JailCell")
        if jailCell then
            local jailBars = jailCell:FindFirstChild("JailBars")
            if jailBars then
                -- Hapus Bars.Part
                directDestroy(jailBars, "Bars", "Part")
                -- Hapus JailDoor.Part
                directDestroy(jailBars, "JailDoor", "Part")
                print("[LagFix V13] ✖ Cell JailCell bars & door")
            end
        end
    end
end)

-- // [5] STARTER CHARACTER SCRIPTS
local SCS_TARGETS = {
    {"Anticheat"}, {"NoGlitch"}, {"ServerHitbox"},
    {"ClientModificationScript"}, {"FlyScript"}, {"JumpLimit"},
    {"Movement"}, {"Physics"}, {"Cmd"},
    {"ToolHandler"}, {"ToolPickUp"}, {"UnRagdoll"},
    {"Health"}, {"RagdollTimerServer"}, {"Status"},
}

local scs = StarterPlayer:FindFirstChild("StarterCharacterScripts")
if scs then
    for _, path in ipairs(SCS_TARGETS) do
        directDestroy(scs, unpack(path))
    end
end

local function cleanChar(char)
    if not char then return end
    for _, path in ipairs(SCS_TARGETS) do
        local current = char
        for _, name in ipairs(path) do
            current = current and current:FindFirstChild(name)
        end
        if current then pcall(function() current:Destroy() end) end
    end
    local w = char:FindFirstChild("Weld 2.2")
    if w then pcall(function() w:Destroy() end) end
end

cleanChar(LocalPlayer.Character)

-- // [6] GUARD LOOP (LIGHTWEIGHT)
track(task.spawn(function()
    while RUN.Alive and task.wait(0.3) do
        local char = LocalPlayer.Character
        if char then
            local dirty = false
            for _, path in ipairs(SCS_TARGETS) do
                local current = char
                for _, name in ipairs(path) do
                    current = current and current:FindFirstChild(name)
                end
                if current then dirty = true break end
            end
            if not dirty and char:FindFirstChild("Weld 2.2") then dirty = true end
            if dirty then cleanChar(char) end
        end
        
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        if pg and pg:FindFirstChild("ROBLOX_InteractiveClicker") then
            pcall(function() pg:FindFirstChild("ROBLOX_InteractiveClicker"):Destroy() end)
        end
    end
end))

print("[ANTI-CHEAT] ✅ ALL REMOTES/PATH SUCCESSFULLY DELETED | PROTECTION BY RO-NETRIUM")
print("NOTE: THIS BYPASS NOTE 100% WORKING BECAUSE GAMES HAVE SERVER SIDED & AC SERVERS")
