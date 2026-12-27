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
local AttackDelay = 0.02        -- attack cadence (separate from snap)
local AcquireInterval = 0.05    -- how often to rescan for targets
local lastAttack = 0
local lastAcquire = 0
local CurrentTarget = nil
local CachedNape = nil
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

local ToastText = Instance.new("TextLabel")
ToastText.Size = UDim2.new(0, 200, 0, 35)
ToastText.Position = UDim2.new(0.5, -100, 0, 30)
ToastText.BackgroundTransparency = 1
ToastText.Text = "Auto Nape: OFF"
ToastText.TextColor3 = Color3.fromRGB(255, 60, 60)
ToastText.Font = Enum.Font.GothamBold
ToastText.TextSize = 16
ToastText.TextXAlignment = Enum.TextXAlignment.Center
ToastText.TextStrokeTransparency = 0.3
ToastText.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
ToastText.Parent = ToastGui

local function UpdateToast(isEnabled)
    if isEnabled then
        ToastText.Text = "Auto Nape: ON"
        ToastText.TextColor3 = Color3.fromRGB(0, 255, 100)
    else
        ToastText.Text = "Auto Nape: OFF"
        ToastText.TextColor3 = Color3.fromRGB(255, 60, 60)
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
        if not AutoFarmEnabled then
            CurrentTarget = nil
            CachedNape = nil
        end
    end,
})

MainTab:CreateButton({
    Name = "Terminate Script",
    Callback = function()
        AutoFarmEnabled = false
        CurrentTarget = nil
        CachedNape = nil
        pcall(function() ToastGui:Destroy() end)
        Rayfield:Destroy()
    end,
})

-- ============================================================
-- LOGIC FUNCTIONS
-- ============================================================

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
    for _, d in ipairs(titan:GetDescendants()) do
        if d:IsA("BasePart") then
            local n = d.Name:lower()
            if n:find("nape") or n:find("weak") then return d end
        end
    end
    return titan:FindFirstChild("Head", true)
        or titan:FindFirstChild("HumanoidRootPart", true)
        or titan.PrimaryPart
end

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

    return false
end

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
-- MAIN LOOP
-- ============================================================
RunService.Heartbeat:Connect(function()
    if not AutoFarmEnabled then return end
    local character = player.Character
    if not character then return end
    local myRoot = character:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end

    -- 1. Target dead? clear it
    if CurrentTarget and IsTitanDead(CurrentTarget) then
        CurrentTarget = nil
        CachedNape = nil
    end

    -- 2. Rescan for target on interval (or if we have none)
    local now = tick()
    if (not CurrentTarget) and (now - lastAcquire >= AcquireInterval) then
        lastAcquire = now
        local closestTitan = nil
        local closestNape = nil
        local minDistance = AttackRange

        for _, folder in ipairs(getTitanFolders()) do
            for _, titan in ipairs(folder:GetChildren()) do
                if titan:IsA("Model") and not IsTitanDead(titan) then
                    local nape = findNape(titan)
                    if nape then
                        local d = (myRoot.Position - nape.Position).Magnitude
                        if d <= minDistance then
                            closestTitan = titan
                            closestNape = nape
                            minDistance = d
                        end
                    end
                end
            end
        end

        CurrentTarget = closestTitan
        CachedNape = closestNape
    end

    -- 3. Snap + attack
    if CurrentTarget then
        local nape = CachedNape
        if not nape or not nape.Parent then
            nape = findNape(CurrentTarget)
            CachedNape = nape
        end

        if nape and myRoot then
            -- SNAP every frame (frame-rate bound, not AttackDelay bound)
            local lookDirection = (nape.Position - myRoot.Position).Unit
            myRoot.CFrame = CFrame.lookAt(nape.Position + (lookDirection * -2), nape.Position)

            -- ATTACK on its own cadence
            if now - lastAttack >= AttackDelay then
                SimulateM1()
                lastAttack = now
            end
        else
            CurrentTarget = nil
            CachedNape = nil
        end
    end
end)

print("✅ Auto Nape Snap + Anti-AFK Loaded. Press V.")
print("✅ Script by QueezZy123")
