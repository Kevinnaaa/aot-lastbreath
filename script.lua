-- ============================================================
-- AOT AUTO NAPE SNAP & M1 (Toggle: V) + Screen Toast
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
local AttackRange = 1000
local AttackDelay = 0.15
local lastAttack = 0
local CurrentTarget = nil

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
StatusDot.BackgroundColor3 = Color3.fromRGB(255, 50, 50) -- Red default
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

-- Function to update the Toast UI
local function UpdateToast(isEnabled)
    if isEnabled then
        ToastText.Text = "Auto Nape: ON"
        StatusDot.BackgroundColor3 = Color3.fromRGB(0, 255, 100) -- Green
        ToastStroke.Color = Color3.fromRGB(0, 255, 100)
    else
        ToastText.Text = "Auto Nape: OFF"
        StatusDot.BackgroundColor3 = Color3.fromRGB(255, 50, 50) -- Red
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
    ConfigurationSaving = { Enabled = false },
    Discord = { Enabled = false },
    KeySystem = false,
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
        UpdateToast(AutoFarmEnabled) -- Update the Toast UI
        if not AutoFarmEnabled then CurrentTarget = nil end
        print("Auto Nape Farm: " .. tostring(AutoFarmEnabled))
    end,
})

MainTab:CreateButton({
    Name = "Terminate Script",
    Callback = function()
        AutoFarmEnabled = false
        CurrentTarget = nil
        pcall(function() ToastGui:Destroy() end) -- Destroy Toast on terminate
        Rayfield:Destroy()
    end,
})

-- ============================================================
-- LOGIC FUNCTIONS
-- ============================================================

local function findNape(titan)
    local napeNames = {"Nape", "Neck", "WeakPoint", "Weakspot", "Torso", "UpperTorso"}
    for _, name in ipairs(napeNames) do
        local part = titan:FindFirstChild(name, true)
        if part then return part end
    end
    return titan:FindFirstChild("Head") or titan:FindFirstChild("HumanoidRootPart")
end

local function IsTitanDead(titan)
    if not titan or not titan.Parent then return true end
    local humanoid = titan:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return true end
    
    local main = titan:FindFirstChild("Main")
    if main then
        local diedValue = main:FindFirstChild("Died")
        if diedValue and diedValue:IsA("BoolValue") and diedValue.Value == true then
            return true
        end
    end
    return false
end

local function SimulateM1()
    local character = player.Character
    if not character then return end

    if mouse1click then
        pcall(function() mouse1click() end)
    end

    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton1(Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2))
    end)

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
    if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then return end
    
    -- Check if target died
    if CurrentTarget and IsTitanDead(CurrentTarget) then
        CurrentTarget = nil
        task.wait(0.15) 
    end
    
    -- Find new target
    if not CurrentTarget then
        local myRoot = player.Character.HumanoidRootPart
        local closestTitan = nil
        local minDistance = AttackRange
        
        local folders = {
            Workspace:FindFirstChild("Titans"),
            Workspace:FindFirstChild("Enemies"),
            Workspace:FindFirstChild("Mobs")
        }
        
        for _, folder in ipairs(folders) do
            if folder then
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
        end
        CurrentTarget = closestTitan
    end
    
    -- Attack target
    if CurrentTarget then
        if tick() - lastAttack < AttackDelay then return end
        
        local nape = findNape(CurrentTarget)
        local myRoot = player.Character:FindFirstChild("HumanoidRootPart")
        
        if nape and myRoot then
            -- Orient and teleport
            local lookDirection = (nape.Position - myRoot.Position).Unit
            myRoot.CFrame = CFrame.lookAt(nape.Position + (lookDirection * -2), nape.Position)
            
            SimulateM1()
            lastAttack = tick()
        else
            CurrentTarget = nil
        end
    end
end)

print("✅ Auto Nape Snap with Toast UI Loaded. Press V.")
