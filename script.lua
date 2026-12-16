-- ============================================================
-- AOT AUTO NAPE SNAP & M1 (Toggle: V) + Screen Toast + Anti-AFK
-- Original structure, enhanced functions
-- Faster clears: non-blocking kill cooldown, tuned AttackDelay
-- ============================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local VirtualUser = game:GetService("VirtualUser")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera
local CoreGui = game:GetService("CoreGui")

-- State
local AutoFarmEnabled = false
local AttackRange = 5000
local AttackDelay = 0.08      -- was 0.15 (faster, still safe)
local lastAttack = 0
local lastKillCheck = 0       -- NEW: non-blocking kill cooldown timestamp
local CurrentTarget = nil
local DEBUG = false

local function log(...) if DEBUG then print("[AOT]", ...) end end

-- ============================================================
-- AUTO ANTI-AFK (ALWAYS ON)
-- ============================================================
player.Idled:Connect(function()
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end)

-- ============================================================
-- SCREEN TOAST UI
-- ============================================================
local ToastGui = Instance.new("ScreenGui")
ToastGui.Name = "AOT_StatusToast"
ToastGui.ResetOnSpawn = false
ToastGui.IgnoreGuiInset = true
ToastGui.DisplayOrder = 100
ToastGui.Parent = CoreGui

local ToastFrame = Instance.new("Frame")
ToastFrame.Size = UDim2.new(0, 200, 0, 35)
ToastFrame.Position = UDim2.new(0.5, -100, 0, 30)
ToastFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
ToastFrame.BackgroundTransparency = 0.2
ToastFrame.BorderSizePixel = 0
ToastFrame.Parent = ToastGui

local ToastCorner = Instance.new("UICorner")
ToastCorner.CornerRadius = UDim.new(1, 0)
ToastCorner.Parent = ToastFrame

local ToastStroke = Instance.new("UIStroke")
ToastStroke.Color = Color3.fromRGB(60, 60, 60)
ToastStroke.Thickness = 1
ToastStroke.Parent = ToastFrame

local StatusDot = Instance.new("Frame")
StatusDot.Size = UDim2.new(0, 10, 0, 10)
StatusDot.Position = UDim2.new(0, 15, 0.5, -5)
StatusDot.BackgroundColor3 = Color3.fromRGB(255, 50, 50)
StatusDot.BorderSizePixel = 0
StatusDot.Parent = ToastFrame

local DotCorner = Instance.new("UICorner")
DotCorner.CornerRadius = UDim.new(1, 0)
DotCorner.Parent = StatusDot

local ToastText = Instance.new("TextLabel")
ToastText.Size = UDim2.new(1, -40, 1, 0)
ToastText.Position = UDim2.new(0, 30, 0, 0)
ToastText.BackgroundTransparency = 1
ToastText.Text = "Auto Nape: OFF"
ToastText.TextColor3 = Color3.fromRGB(255, 255, 255)
ToastText.Font = Enum.Font.GothamBold
ToastText.TextSize = 13
ToastText.TextXAlignment = Enum.TextXAlignment.Left
ToastText.Parent = ToastFrame

local function UpdateToast(isEnabled)
    if isEnabled then
        ToastText.Text = "Auto Nape: ON"
        StatusDot.BackgroundColor3 = Color3.fromRGB(0, 255, 100)
        ToastStroke.Color = Color3.fromRGB(0, 255, 100)
    else
        ToastText.Text = "Auto Nape: OFF"
        StatusDot.BackgroundColor3 = Color3.fromRGB(255, 50, 50)
        ToastStroke.Color = Color3.fromRGB(60, 60, 60)
    end
end

-- ============================================================
-- RAYFIELD UI
-- ============================================================
local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Window = Rayfield:CreateWindow({
    Name = "AOT Nape Snap",
    LoadingTitle = "Loading Snap...",
    LoadingSubtitle = "Press V to Toggle",
})

local MainTab = Window:CreateTab("Combat", nil)
MainTab:CreateSection("Settings")

MainTab:CreateKeybind({
    Name = "Toggle Auto Nape (V)",
    CurrentKeybind = "V",
    HoldToInteract = false,
    Flag = "NapeToggle",
    Callback = function()
        AutoFarmEnabled = not AutoFarmEnabled
        UpdateToast(AutoFarmEnabled)
        if not AutoFarmEnabled then CurrentTarget = nil end
    end,
})

MainTab:CreateButton({
    Name = "Terminate Script",
    Callback = function()
        AutoFarmEnabled = false
        CurrentTarget = nil
        pcall(function() ToastGui:Destroy() end)
        Rayfield:Destroy()
    end,
})

-- ============================================================
-- LOGIC FUNCTIONS
-- ============================================================

-- Search candidate folders by name, or scan whole Workspace for titans
local function getTitanFolders()
    local folders = {}
    for _, obj in ipairs(Workspace:GetChildren()) do
        if obj:IsA("Folder") or obj:IsA("Model") then
            local n = obj.Name:lower()
            if n:find("titan") or n:find("enem") or n:find("mob") or n:find("aot") then
                table.insert(folders, obj)
            end
        end
    end
    return folders
end

-- findNape: checks many names, then scans for any BasePart with nape/weak in name
local function findNape(titan)
    local napeNames = {
        "Nape", "Neck", "WeakPoint", "Weakspot", "Weakpoint",
        "Weak_Point", "NaPe", "NapeHitbox", "WeakSpot",
        "Torso", "UpperTorso", "Back"
    }
    for _, name in ipairs(napeNames) do
        local part = titan:FindFirstChild(name, true)
        if part and part:IsA("BasePart") then return part end
    end
    -- scan all BaseParts for nape/weak
    for _, d in ipairs(titan:GetDescendants()) do
        if d:IsA("BasePart") then
            local n = d.Name:lower()
            if n:find("nape") or n:find("weak") then return d end
        end
    end
    -- fallbacks
    return titan:FindFirstChild("Head", true)
        or titan:FindFirstChild("HumanoidRootPart", true)
        or titan.PrimaryPart
end

-- IsTitanDead: also checks Health Value and Died bool anywhere
local function IsTitanDead(titan)
    if not titan or not titan.Parent then return true end
    local humanoid = titan:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health <= 0 then return true end

    local main = titan:FindFirstChild("Main", true)
    if main then
        local died = main:FindFirstChild("Died", true)
        if died and died:IsA("BoolValue") and died.Value then return true end
    end

    local hp = titan:FindFirstChild("Health", true)
    if hp and (hp:IsA("NumberValue") or hp:IsA("IntValue")) and hp.Value <= 0 then
        return true
    end

    -- if no humanoid at all and no health value, treat as alive (some games)
    return false
end

-- SimulateM1: multi-method
local function SimulateM1()
    local character = player.Character
    if not character then return end

    if type(mouse1click) == "function" then
        pcall(mouse1click)
    end

    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton1(Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2))
    end)

    if type(mouse1press) == "function" and type(mouse1release) == "function" then
        pcall(function() mouse1press(); mouse1release() end)
    end

    local tool = character:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function() tool:Activate() end)
    end
end

-- ============================================================
-- MAIN LOOP (faster clears)
-- ============================================================
RunService.Heartbeat:Connect(function()
    if not AutoFarmEnabled then return end
    if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then return end

    -- 1. Target dead? clear it (no yield)
    if CurrentTarget and IsTitanDead(CurrentTarget) then
        CurrentTarget = nil
        lastKillCheck = tick()
    end

    -- 2. Small non-blocking cooldown before re-acquiring
    if not CurrentTarget and tick() - lastKillCheck < 0.05 then return end

    -- 3. Find new target
    if not CurrentTarget then
        local myRoot = player.Character.HumanoidRootPart
        local closestTitan = nil
        local minDistance = AttackRange
        local folders = getTitanFolders()

        for _, folder in ipairs(folders) do
            for _, titan in ipairs(folder:GetChildren()) do
                if titan:IsA("Model") and not IsTitanDead(titan) then
                    local nape = findNape(titan)
                    if nape then
                        local distance = (myRoot.Position - nape.Position).Magnitude
                        if distance <= minDistance then
                            closestTitan = titan
                            minDistance = distance
                        end
                    end
                end
            end
        end
        CurrentTarget = closestTitan
    end

    -- 4. Attack
    if CurrentTarget then
        if tick() - lastAttack < AttackDelay then return end   -- gate BEFORE nape lookup

        local nape = findNape(CurrentTarget)
        local myRoot = player.Character:FindFirstChild("HumanoidRootPart")

        if nape and myRoot then
            local lookDirection = (nape.Position - myRoot.Position).Unit
            myRoot.CFrame = CFrame.lookAt(nape.Position + (lookDirection * -2), nape.Position)
            SimulateM1()
            lastAttack = tick()
        else
            CurrentTarget = nil
        end
    end
end)

print("✅ Auto Nape Snap + Anti-AFK Loaded. Press V.")
print("✅ Script by QueezZy123")
