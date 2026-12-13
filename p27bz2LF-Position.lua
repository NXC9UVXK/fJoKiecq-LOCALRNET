--[[
    RO-NETRIUM POSITION COPIER v3
    - Live coordinate input (auto-update saat bergerak)
    - RGB HANYA di border (stroke) + background frame
    - Tombol, teks, X close, title, input = tanpa RGB
    - Partikel mengambang + animasi smooth (intro, drag, hover, ripple)
    - Teks: putih | Teks tombol: hitam
]]

-- // [1] SERVICES & UTILITIES
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local function toClipboard(str)
    local fn = setclipboard or toclipboard or set_clipboard or (Clipboard and Clipboard.set)
    if fn then
        local ok = pcall(fn, str)
        return ok
    end
    return false
end

-- Bersihkan GUI lama (CoreGui & PlayerGui)
for _, parent in ipairs({game:GetService("CoreGui"), LocalPlayer:FindFirstChild("PlayerGui")}) do
    if parent then
        local old = parent:FindFirstChild("RoNetriumPosCopier")
        if old then pcall(function() old:Destroy() end) end
    end
end

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function corner(parent, r)
    return new("UICorner", {CornerRadius = UDim.new(0, r)}, parent)
end

-- Rainbow sequence (dipakai HANYA untuk stroke & background)
local function rainbowSeq(darken)
    local pts = {
        {0.00, Color3.fromRGB(255, 0, 0)},
        {0.17, Color3.fromRGB(255, 150, 0)},
        {0.33, Color3.fromRGB(0, 255, 120)},
        {0.50, Color3.fromRGB(0, 200, 255)},
        {0.67, Color3.fromRGB(90, 80, 255)},
        {0.83, Color3.fromRGB(255, 0, 200)},
        {1.00, Color3.fromRGB(255, 0, 0)},
    }
    local keys = {}
    for _, p in ipairs(pts) do
        local c = p[2]
        if darken then c = c:Lerp(Color3.new(0, 0, 0), darken) end
        table.insert(keys, ColorSequenceKeypoint.new(p[1], c))
    end
    return ColorSequence.new(keys)
end

-- // [2] GUI ROOT
local gui = new("ScreenGui", {
    Name = "RoNetriumPosCopier",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    IgnoreGuiInset = true,
    DisplayOrder = 9999,
})
pcall(function() gui.Parent = game:GetService("CoreGui") end)
if not gui.Parent then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

-- CanvasGroup supaya bisa fade seluruh isi dengan smooth
local frame = new("CanvasGroup", {
    Name = "MainFrame",
    Size = UDim2.fromOffset(280, 178),
    Position = UDim2.new(0.5, -140, 0.5, -89),
    BackgroundColor3 = Color3.fromRGB(14, 14, 18),
    BorderSizePixel = 0,
    Active = true,
    ClipsDescendants = true,
    GroupTransparency = 1,
}, gui)
corner(frame, 12)

local uiScale = new("UIScale", {Scale = 0.86}, frame)

-- [RGB #1] Border / Stroke
local stroke = new("UIStroke", {
    Thickness = 2,
    ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    Transparency = 0,
}, frame)
local strokeGrad = new("UIGradient", {Color = rainbowSeq(0), Rotation = 0}, stroke)

-- [RGB #2] Background layer (di dalam frame, di bawah semua konten)
local bgRGB = new("Frame", {
    Name = "RGBBackground",
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.new(1, 1, 1),
    BackgroundTransparency = 0.86,
    BorderSizePixel = 0,
    ZIndex = 1,
}, frame)
corner(bgRGB, 12)
local bgGrad = new("UIGradient", {Color = rainbowSeq(0), Rotation = 0}, bgRGB)

-- Lapisan partikel (dekorasi background)
local particleLayer = new("Frame", {
    Name = "Particles",
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
    ZIndex = 2,
}, frame)

-- Area drag (bar atas) supaya tidak bentrok dengan tombol/input
local dragBar = new("Frame", {
    Name = "DragBar",
    Size = UDim2.new(1, 0, 0, 44),
    BackgroundTransparency = 1,
    Active = true,
    ZIndex = 5,
}, frame)

-- // [3] KONTEN (tanpa RGB)
local title = new("TextLabel", {
    Size = UDim2.new(1, -62, 0, 24),
    Position = UDim2.fromOffset(16, 12),
    BackgroundTransparency = 1,
    Text = "Ro-Netrium Pos",
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = Color3.fromRGB(255, 255, 255), -- putih
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 10,
}, frame)

local closeButton = new("TextButton", {
    Size = UDim2.fromOffset(24, 24),
    Position = UDim2.new(1, -36, 0, 12),
    BackgroundColor3 = Color3.fromRGB(255, 60, 60),
    Text = "X",
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    TextColor3 = Color3.fromRGB(255, 255, 255), -- putih
    BorderSizePixel = 0,
    AutoButtonColor = false,
    ZIndex = 11,
}, frame)
corner(closeButton, 6)
local closeScale = new("UIScale", {Scale = 1}, closeButton)

-- [BARU] Input koordinat LIVE
local input = new("TextBox", {
    Name = "CoordInput",
    Size = UDim2.new(1, -32, 0, 36),
    Position = UDim2.fromOffset(16, 52),
    BackgroundColor3 = Color3.fromRGB(26, 26, 32),
    BorderSizePixel = 0,
    Text = "waiting for character...",
    PlaceholderText = "x, y, z",
    PlaceholderColor3 = Color3.fromRGB(130, 130, 140),
    Font = Enum.Font.Code,
    TextSize = 15,
    TextColor3 = Color3.fromRGB(255, 255, 255), -- putih
    TextXAlignment = Enum.TextXAlignment.Center,
    ClearTextOnFocus = false,
    ZIndex = 10,
}, frame)
corner(input, 8)
new("UIStroke", {
    Color = Color3.fromRGB(72, 72, 82),
    Thickness = 1,
    ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
}, input)
local inputScale = new("UIScale", {Scale = 1}, input)

-- [BARU] Tombol copy DI BAWAH input
local copyButton = new("TextButton", {
    Name = "CopyButton",
    Size = UDim2.new(1, -32, 0, 40),
    Position = UDim2.fromOffset(16, 98),
    BackgroundColor3 = Color3.fromRGB(238, 238, 243),
    Text = "copy position",
    Font = Enum.Font.GothamBold,
    TextSize = 15,
    TextColor3 = Color3.fromRGB(0, 0, 0), -- hitam
    BorderSizePixel = 0,
    AutoButtonColor = false,
    ClipsDescendants = true,
    ZIndex = 10,
}, frame)
corner(copyButton, 8)
local copyScale = new("UIScale", {Scale = 1}, copyButton)

local statusText = new("TextLabel", {
    Size = UDim2.new(1, -32, 0, 18),
    Position = UDim2.fromOffset(16, 146),
    BackgroundTransparency = 1,
    Text = "move around — coordinates update live",
    Font = Enum.Font.GothamMedium,
    TextSize = 11,
    TextColor3 = Color3.fromRGB(255, 255, 255), -- putih
    TextTransparency = 0.35,
    TextXAlignment = Enum.TextXAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 10,
}, frame)

-- // [4] PARTIKEL
local particles = {}
for _ = 1, 20 do
    local sz = math.random(2, 5)
    local p = new("Frame", {
        Size = UDim2.fromOffset(sz, sz),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = math.random(55, 85) / 100,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, particleLayer)
    corner(p, 99)
    table.insert(particles, {
        f = p,
        x = math.random(),
        y = math.random(),
        speed = 0.035 + math.random() * 0.075,
        sway = 0.01 + math.random() * 0.03,
        freq = 0.5 + math.random() * 1.5,
        phase = math.random() * math.pi * 2,
        hue = math.random(),
        baseT = p.BackgroundTransparency,
    })
end

-- // [5] SMOOTH DRAG
local dragging = false
local dragStart, startPos = nil, nil
local targetPos = frame.Position

dragBar.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = inp.Position
        startPos = targetPos
        TweenService:Create(stroke, TweenInfo.new(0.2), {Thickness = 3}):Play()
    end
end)

UserInputService.InputChanged:Connect(function(inp)
    if not dragging then return end
    if inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch then
        local d = inp.Position - dragStart
        local vp = workspace.CurrentCamera.ViewportSize
        local nx = math.clamp(startPos.X.Offset + d.X, -vp.X / 2 + 40, vp.X / 2 - 40)
        local ny = math.clamp(startPos.Y.Offset + d.Y, -vp.Y / 2 + 30, vp.Y / 2 - 30)
        targetPos = UDim2.new(startPos.X.Scale, nx, startPos.Y.Scale, ny)
    end
end)

UserInputService.InputEnded:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
        if dragging then
            dragging = false
            TweenService:Create(stroke, TweenInfo.new(0.25), {Thickness = 2}):Play()
        end
    end
end)

-- // [6] EFEK: RIPPLE + HOVER
local function ripple(btn, x, y)
    local abs = btn.AbsolutePosition
    local r = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset((x or abs.X + btn.AbsoluteSize.X / 2) - abs.X,
                                    (y or abs.Y + btn.AbsoluteSize.Y / 2) - abs.Y),
        Size = UDim2.fromOffset(0, 0),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.82,
        BorderSizePixel = 0,
        ZIndex = btn.ZIndex + 1,
    }, btn)
    corner(r, 99)
    local big = math.max(btn.AbsoluteSize.X, btn.AbsoluteSize.Y) * 2.2
    TweenService:Create(r, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
        {Size = UDim2.fromOffset(big, big), BackgroundTransparency = 1}):Play()
    task.delay(0.5, function() if r then r:Destroy() end end)
end

local function pressAnim(scaleObj)
    TweenService:Create(scaleObj, TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
        {Scale = 0.94}):Play()
    task.delay(0.08, function()
        TweenService:Create(scaleObj, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
            {Scale = 1}):Play()
    end)
end

copyButton.MouseEnter:Connect(function()
    TweenService:Create(copyButton, TweenInfo.new(0.16), {BackgroundColor3 = Color3.fromRGB(255, 255, 255)}):Play()
    TweenService:Create(copyScale, TweenInfo.new(0.16), {Scale = 1.025}):Play()
end)
copyButton.MouseLeave:Connect(function()
    TweenService:Create(copyButton, TweenInfo.new(0.16), {BackgroundColor3 = Color3.fromRGB(238, 238, 243)}):Play()
    TweenService:Create(copyScale, TweenInfo.new(0.16), {Scale = 1}):Play()
end)

closeButton.MouseEnter:Connect(function()
    TweenService:Create(closeButton, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(255, 95, 95)}):Play()
    TweenService:Create(closeScale, TweenInfo.new(0.15), {Scale = 1.1}):Play()
end)
closeButton.MouseLeave:Connect(function()
    TweenService:Create(closeButton, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(255, 60, 60)}):Play()
    TweenService:Create(closeScale, TweenInfo.new(0.15), {Scale = 1}):Play()
end)

input.Focused:Connect(function()
    TweenService:Create(inputScale, TweenInfo.new(0.15), {Scale = 1.02}):Play()
end)
input.FocusLost:Connect(function()
    TweenService:Create(inputScale, TweenInfo.new(0.15), {Scale = 1}):Play()
end)

-- // [7] LOGIC KOORDINAT
local currentFormatted = "0, 0, 0"
local busy = false

local function getFormatted()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local p = hrp.Position
    return string.format("%d, %d, %d", math.floor(p.X + 0.5), math.floor(p.Y + 0.5), math.floor(p.Z + 0.5))
end

local function copyCoordinates()
    if busy then return end
    local formatted = getFormatted()
    if not formatted then
        statusText.Text = "Character Not Found"
        return
    end

    busy = true
    local ok = toClipboard(formatted)

    if ok then
        copyButton.Text = "Copied!"
        statusText.Text = "Copied Position: " .. formatted
        -- flash lembut pada tombol (tetap teks hitam)
        TweenService:Create(copyButton, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(200, 255, 210)}):Play()
        task.delay(0.14, function()
            TweenService:Create(copyButton, TweenInfo.new(0.25), {BackgroundColor3 = Color3.fromRGB(238, 238, 243)}):Play()
        end)
    else
        copyButton.Text = "Clipboard Blocked"
        statusText.Text = "Please Unlock Clipboard For Use this script"
    end

    task.delay(1.5, function()
        if copyButton and copyButton.Parent then
            copyButton.Text = "Copy Position"
            statusText.Text = "By Ro-Netrium & Zeutron"
        end
        busy = false
    end)
end

copyButton.MouseButton1Click:Connect(function()
    local m = UserInputService:GetMouseLocation()
    ripple(copyButton, m.X, m.Y)
    pressAnim(copyScale)
    copyCoordinates()
end)

-- // [8] CLOSE (animasi keluar)
local closing = false
local renderConn

local function closeGui()
    if closing then return end
    closing = true
    TweenService:Create(frame, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
        {GroupTransparency = 1}):Play()
    TweenService:Create(uiScale, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
        {Scale = 0.86}):Play()
    task.delay(0.3, function()
        if renderConn then pcall(function() renderConn:Disconnect() end) end
        pcall(function() gui:Destroy() end)
    end)
end

closeButton.MouseButton1Click:Connect(function()
    pressAnim(closeScale)
    task.delay(0.1, closeGui)
end)

-- // [9] LOOP ANIMASI (RGB + partikel + drag smooth + live input)
local inputAcc = 0
renderConn = RunService.RenderStepped:Connect(function(dt)
    dt = tonumber(dt) or 0.016
    local t = tick()

    -- RGB HANYA di stroke + background
    strokeGrad.Rotation = (t * 70) % 360
    bgGrad.Rotation = (t * 45) % 360
    bgGrad.Offset = Vector2.new((t * 0.12) % 1, 0)
    stroke.Transparency = 0.05 + 0.05 * math.sin(t * 2)

    -- Partikel mengambang
    for _, d in ipairs(particles) do
        if d.f and d.f.Parent then
            d.y -= d.speed * dt
            if d.y < -0.06 then
                d.y = 1.06
                d.x = math.random()
            end
            local px = d.x + math.sin(t * d.freq + d.phase) * d.sway
            d.f.Position = UDim2.new(px, 0, d.y, 0)
            d.f.BackgroundTransparency = math.clamp(d.baseT - 0.15 * math.sin(t * 1.6 + d.phase), 0.3, 0.92)
            d.f.BackgroundColor3 = Color3.fromHSV((d.hue + t * 0.08) % 1, 0.65, 1)
        end
    end

    -- Drag halus (lerp)
    frame.Position = frame.Position:Lerp(targetPos, math.clamp(dt * 18, 0, 1))

    -- Live update input (jangan timpa saat user sedang mengetik/select)
    inputAcc += dt
    if inputAcc >= 0.06 then
        inputAcc = 0
        if not input:IsFocused() then
            local f = getFormatted()
            if f then
                currentFormatted = f
                if input.Text ~= f then input.Text = f end
            else
                input.Text = "Waiting for Character..."
            end
        end
    end
end)

-- // [10] INTRO ANIMASI
TweenService:Create(uiScale, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
    {Scale = 1}):Play()
TweenService:Create(frame, TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    {GroupTransparency = 0}):Play()
