--[[
	车辆悬浮加速器 (常驻方块 + 惯性可调/可开关版)
	新增：UI内可直接开关惯性滑行、可调每帧惯性减速数值。
]]
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui") -- 若报错可改为 player:WaitForChild("PlayerGui")

local player = Players.LocalPlayer

-- ================= 配置区 =================
local DEFAULT_MAX_SPEED = 300
local DEFAULT_ACCELERATION = 10
local DEFAULT_COAST_DECEL = 1 -- 默认每帧减速 1（比之前3慢很多，滑行更久）

local currentSpeed = 0
local isBoosting = false
local isCoasting = false
local useInertia = true -- 默认开启惯性滑行
local boostDirection = 1
local targetDirection = 1
local baseCarSpeed = 0
local isLocked = false
local boostPart = nil
local currentSeat = nil

local bindKeyForward = Enum.KeyCode.LeftShift
local bindKeyBackward = Enum.KeyCode.LeftControl

-- ================= UI 界面 =================
local gui = Instance.new("ScreenGui")
gui.Name = "VehicleBoostGUI"
gui.ResetOnSpawn = false
gui.Parent = CoreGui

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 200, 0, 235)
mainFrame.Position = UDim2.new(0.5, -100, 0.5, -117)
mainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
mainFrame.BackgroundTransparency = 0.2
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = gui

local corner = Instance.new("UICorner", mainFrame)
corner.CornerRadius = UDim.new(0, 8)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 25)
title.BackgroundTransparency = 1
title.Text = "🚗 车辆双向加速器"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Parent = mainFrame

-- 1. 最大速度
local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(0.5, -10, 0, 25)
speedLabel.Position = UDim2.new(0, 10, 0, 30)
speedLabel.BackgroundTransparency = 1
speedLabel.Text = "最大速度:"
speedLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
speedLabel.Font = Enum.Font.Gotham
speedLabel.TextSize = 13
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Parent = mainFrame

local speedInput = Instance.new("TextBox")
speedInput.Size = UDim2.new(0.4, 0, 0, 25)
speedInput.Position = UDim2.new(0.55, 0, 0, 30)
speedInput.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
speedInput.TextColor3 = Color3.fromRGB(255, 255, 255)
speedInput.Font = Enum.Font.Gotham
speedInput.TextSize = 13
speedInput.Text = tostring(DEFAULT_MAX_SPEED)
speedInput.Parent = mainFrame
Instance.new("UICorner", speedInput).CornerRadius = UDim.new(0, 4)

-- 2. 每帧加速
local accelLabel = Instance.new("TextLabel")
accelLabel.Size = UDim2.new(0.5, -10, 0, 25)
accelLabel.Position = UDim2.new(0, 10, 0, 65)
accelLabel.BackgroundTransparency = 1
accelLabel.Text = "每帧加速:"
accelLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
accelLabel.Font = Enum.Font.Gotham
accelLabel.TextSize = 13
accelLabel.TextXAlignment = Enum.TextXAlignment.Left
accelLabel.Parent = mainFrame

local accelInput = Instance.new("TextBox")
accelInput.Size = UDim2.new(0.4, 0, 0, 25)
accelInput.Position = UDim2.new(0.55, 0, 0, 65)
accelInput.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
accelInput.TextColor3 = Color3.fromRGB(255, 255, 255)
accelInput.Font = Enum.Font.Gotham
accelInput.TextSize = 13
accelInput.Text = tostring(DEFAULT_ACCELERATION)
accelInput.Parent = mainFrame
Instance.new("UICorner", accelInput).CornerRadius = UDim.new(0, 4)

-- 3. 惯性减速（每帧）
local decelLabel = Instance.new("TextLabel")
decelLabel.Size = UDim2.new(0.5, -10, 0, 25)
decelLabel.Position = UDim2.new(0, 10, 0, 100)
decelLabel.BackgroundTransparency = 1
decelLabel.Text = "惯性减速/帧:"
decelLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
decelLabel.Font = Enum.Font.Gotham
decelLabel.TextSize = 13
decelLabel.TextXAlignment = Enum.TextXAlignment.Left
decelLabel.Parent = mainFrame

local decelInput = Instance.new("TextBox")
decelInput.Size = UDim2.new(0.4, 0, 0, 25)
decelInput.Position = UDim2.new(0.55, 0, 0, 100)
decelInput.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
decelInput.TextColor3 = Color3.fromRGB(255, 255, 255)
decelInput.Font = Enum.Font.Gotham
decelInput.TextSize = 13
decelInput.Text = tostring(DEFAULT_COAST_DECEL)
decelInput.Parent = mainFrame
Instance.new("UICorner", decelInput).CornerRadius = UDim.new(0, 4)

-- 4. 惯性开关按钮
local inertiaBtn = Instance.new("TextButton")
inertiaBtn.Size = UDim2.new(1, -20, 0, 28)
inertiaBtn.Position = UDim2.new(0, 10, 0, 135)
inertiaBtn.BackgroundColor3 = Color3.fromRGB(40, 140, 200)
inertiaBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
inertiaBtn.Font = Enum.Font.GothamBold
inertiaBtn.TextSize = 13
inertiaBtn.Text = "🔄 惯性滑行: 开启"
inertiaBtn.Parent = mainFrame
Instance.new("UICorner", inertiaBtn).CornerRadius = UDim.new(0, 6)

-- 5. 锁定位置按钮
local lockBtn = Instance.new("TextButton")
lockBtn.Size = UDim2.new(1, -20, 0, 25)
lockBtn.Position = UDim2.new(0, 10, 0, 170)
lockBtn.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
lockBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
lockBtn.Font = Enum.Font.GothamBold
lockBtn.TextSize = 13
lockBtn.Text = "🔓 位置: 未锁定 (可拖动)"
lockBtn.Parent = mainFrame
Instance.new("UICorner", lockBtn).CornerRadius = UDim.new(0, 6)

-- 6. 后退/前进按钮
local backBtn = Instance.new("TextButton")
backBtn.Size = UDim2.new(0.5, -15, 0, 35)
backBtn.Position = UDim2.new(0, 10, 1, -45)
backBtn.BackgroundColor3 = Color3.fromRGB(200, 100, 40)
backBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
backBtn.Font = Enum.Font.GothamBold
backBtn.TextSize = 14
backBtn.Text = "后退 (Ctrl)"
backBtn.Parent = mainFrame
Instance.new("UICorner", backBtn).CornerRadius = UDim.new(0, 6)

local forwardBtn = Instance.new("TextButton")
forwardBtn.Size = UDim2.new(0.5, -15, 0, 35)
forwardBtn.Position = UDim2.new(0.5, 5, 1, -45)
forwardBtn.BackgroundColor3 = Color3.fromRGB(40, 160, 40)
forwardBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
forwardBtn.Font = Enum.Font.GothamBold
forwardBtn.TextSize = 14
forwardBtn.Text = "前进 (Shift)"
forwardBtn.Parent = mainFrame
Instance.new("UICorner", forwardBtn).CornerRadius = UDim.new(0, 6)

-- ================= UI事件 =================
inertiaBtn.MouseButton1Click:Connect(function()
    useInertia = not useInertia
    if useInertia then
        inertiaBtn.Text = "🔄 惯性滑行: 开启"
        inertiaBtn.BackgroundColor3 = Color3.fromRGB(40, 140, 200)
    else
        inertiaBtn.Text = "⏹ 惯性滑行: 关闭"
        inertiaBtn.BackgroundColor3 = Color3.fromRGB(120, 120, 120)
        isCoasting = false
    end
end)

lockBtn.MouseButton1Click:Connect(function()
    isLocked = not isLocked
    mainFrame.Draggable = not isLocked
    lockBtn.Text = isLocked and "🔒 位置: 已锁定" or "🔓 位置: 未锁定 (可拖动)"
    lockBtn.BackgroundColor3 = isLocked and Color3.fromRGB(180, 60, 60) or Color3.fromRGB(80, 80, 80)
end)

-- ================= 核心逻辑 =================
local function setupBoostPart()
    local char = player.Character
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    currentSeat = humanoid and humanoid.SeatPart

    if currentSeat and (currentSeat:IsA("VehicleSeat") or currentSeat.Name:lower():find("seat")) then
        if not boostPart or not boostPart.Parent then
            boostPart = Instance.new("Part")
            boostPart.Name = "MagicBooster"
            boostPart.Size = Vector3.new(2, 2, 2)
            boostPart.Transparency = 1
            boostPart.CanCollide = false
            boostPart.Massless = true
            boostPart.CFrame = currentSeat.CFrame
            boostPart.Parent = currentSeat

            local weld = Instance.new("WeldConstraint")
            weld.Part0 = currentSeat
            weld.Part1 = boostPart
            weld.Parent = boostPart
        end
    end
end

local function startBoost(direction)
    setupBoostPart()
    if boostPart and boostPart.Parent then
        if not isBoosting then
            baseCarSpeed = math.clamp(boostPart.AssemblyLinearVelocity.Magnitude, 0, 80)
        end
        isBoosting = true
        isCoasting = false
        targetDirection = direction
        if currentSpeed < 20 then
            boostDirection = direction
        end
    end
end

local function stopBoost()
    if not isBoosting then return end
    isBoosting = false

    -- 只有开启惯性且当前速度明显高于正常车速时，才进入滑行
    if useInertia and boostPart and boostPart.Parent and currentSpeed > baseCarSpeed + 5 then
        isCoasting = true
    else
        -- 关闭惯性：直接停止覆写速度，让游戏自己接管物理
        isCoasting = false
        currentSpeed = 0
    end

    forwardBtn.BackgroundColor3 = Color3.fromRGB(40, 160, 40)
    backBtn.BackgroundColor3 = Color3.fromRGB(200, 100, 40)
end

RunService.Heartbeat:Connect(function()
    if not boostPart or not boostPart.Parent then return end

    local char = player.Character
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")

    if not currentSeat or not humanoid or humanoid.SeatPart ~= currentSeat then
        isBoosting = false
        isCoasting = false
        currentSpeed = 0
        if boostPart then
            boostPart:Destroy()
            boostPart = nil
        end
        return
    end

    if isBoosting then
        local maxSpd = tonumber(speedInput.Text) or DEFAULT_MAX_SPEED
        local frameAccel = tonumber(accelInput.Text) or DEFAULT_ACCELERATION
        if frameAccel < 0.1 then frameAccel = 0.1 end

        if boostDirection ~= targetDirection then
            currentSpeed = math.max(0, currentSpeed - frameAccel * 2)
            if currentSpeed <= 10 then boostDirection = targetDirection end
            boostPart.AssemblyLinearVelocity = currentSeat.CFrame.LookVector * boostDirection * currentSpeed
            return
        end

        local look = currentSeat.CFrame.LookVector * boostDirection
        currentSpeed = math.min(currentSpeed + frameAccel, maxSpd)
        boostPart.AssemblyLinearVelocity = look * currentSpeed

    elseif isCoasting then
        local decel = tonumber(decelInput.Text) or DEFAULT_COAST_DECEL
        if decel < 0.05 then decel = 0.05 end

        local look = currentSeat.CFrame.LookVector * boostDirection
        currentSpeed = currentSpeed - decel

        if currentSpeed > baseCarSpeed and currentSpeed > 1 then
            boostPart.AssemblyLinearVelocity = look * currentSpeed
        else
            isCoasting = false
            currentSpeed = 0
        end
    end
end)

-- ================= 输入监听 =================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == bindKeyForward then
        forwardBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
        startBoost(1)
    elseif input.KeyCode == bindKeyBackward then
        backBtn.BackgroundColor3 = Color3.fromRGB(255, 150, 50)
        startBoost(-1)
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.KeyCode == bindKeyForward or input.KeyCode == bindKeyBackward then
        stopBoost()
    end
end)

forwardBtn.MouseButton1Down:Connect(function()
    forwardBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
    startBoost(1)
end)
forwardBtn.MouseButton1Up:Connect(stopBoost)
forwardBtn.MouseLeave:Connect(stopBoost)

backBtn.MouseButton1Down:Connect(function()
    backBtn.BackgroundColor3 = Color3.fromRGB(255, 150, 50)
    startBoost(-1)
end)
backBtn.MouseButton1Up:Connect(stopBoost)
backBtn.MouseButtonLeave:Connect(stopBoost)