--[[
	多功能整合面板 (WindUI版)
	包含：斯安威斯坦(可调速度+原版UI开关)、车辆双向加速(带惯性+原版UI开关)、退出/重生
	适配：平板/手机/PC
]]
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = Workspace.CurrentCamera

-- 清理重复执行的旧界面
for _, name in ipairs({"SandevistanFlashGui", "SandyButtonGui", "VehicleBoostGUI", "WindUI_ControlPanel", "MainToggleBall"}) do
	local old = playerGui:FindFirstChild(name)
	if old then old:Destroy() end
end

-- ================= 加载 WindUI =================
local WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
if not WindUI then
	WindUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
end

-- ================= 共享配置 =================
local Config = {
	-- 斯安威斯坦
	SandyActive = false,
	SandySpeed = 80,
	SandyNormalSpeed = 16,
	SandyJump = 70,
	SandyNormalJump = 50,
	ShowOrigSandyBtn = true,

	-- 车辆加速
	VehicleMaxSpeed = 300,
	VehicleFrameAccel = 10,
	VehicleCoastDecel = 1,
	UseInertia = true,
	ShowOrigVehicleUI = true,
}

-- ================= 斯安威斯坦核心逻辑 =================
local sandyCharacter, sandyHumanoid
local activeClones = {}
local sandyCloneSpawning = false
local sandyFlashGui = nil
local sandyShakeConn = nil

local sandyColorSeq = {
	Color3.fromRGB(75, 255, 33),
	Color3.fromRGB(0, 240, 255),
	Color3.fromRGB(244, 213, 253),
	Color3.fromRGB(119, 34, 137),
	Color3.fromRGB(248, 230, 2)
}
local sandyEffectColors = {
	Active = { Contrast = 0.5, Saturation = 0.25, TintColor = Color3.fromRGB(85, 255, 127) },
	Inactive = { Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }
}

local sandyColorCorrection = Instance.new("ColorCorrectionEffect")
sandyColorCorrection.Name = "SandevistanEffect"
sandyColorCorrection.Parent = Lighting

local sandySound = Instance.new("Sound")
sandySound.Name = "SandevistanSound"
sandySound.SoundId = "rbxassetid://130840290979991"
sandySound.Volume = 1
sandySound.Looped = false
sandySound.Parent = Workspace

local function sandyFlashScreen()
	if sandyFlashGui then sandyFlashGui:Destroy() end
	sandyFlashGui = Instance.new("ScreenGui")
	sandyFlashGui.Name = "SandevistanFlashGui"
	sandyFlashGui.IgnoreGuiInset = true
	sandyFlashGui.ResetOnSpawn = false
	sandyFlashGui.DisplayOrder = 2147483647
	sandyFlashGui.Parent = playerGui

	local flash = Instance.new("Frame")
	flash.Size = UDim2.new(1, 0, 1, 0)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BorderSizePixel = 0
	flash.BackgroundTransparency = 1
	flash.ZIndex = 2147483647
	flash.Parent = sandyFlashGui

	local tweenIn = TweenService:Create(flash, TweenInfo.new(0.05), { BackgroundTransparency = 0 })
	tweenIn:Play()
	tweenIn.Completed:Wait()

	local tweenOut = TweenService:Create(flash, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
	tweenOut:Play()
	tweenOut.Completed:Wait()
	sandyFlashGui:Destroy()
end

local function sandyCameraShake(duration, magnitude)
	if sandyShakeConn then sandyShakeConn:Disconnect() end
	local startTime = tick()
	sandyShakeConn = RunService.RenderStepped:Connect(function()
		if tick() - startTime > duration then
			sandyShakeConn:Disconnect()
			sandyShakeConn = nil
			return
		end
		local offset = CFrame.new(
			(math.random() - 0.5) * 2 * magnitude,
			(math.random() - 0.5) * 2 * magnitude,
			(math.random() - 0.5) * 2 * magnitude
		)
		camera.CFrame = camera.CFrame * offset
	end)
end

local function sandyCreateClone()
	if not sandyCharacter or not sandyCharacter:FindFirstChild("HumanoidRootPart") then return end
	sandyCharacter.Archivable = true
	local clone = sandyCharacter:Clone()
	local root = sandyCharacter:FindFirstChild("HumanoidRootPart")
	if not root then return end

	clone.Name = "SandevistanClone"
	clone.Parent = workspace
	clone:SetPrimaryPartCFrame(root.CFrame * CFrame.new(0, 1.5, 0))

	local humClone = clone:FindFirstChildOfClass("Humanoid")
	if humClone then humClone:Destroy() end

	for _, obj in ipairs(clone:GetDescendants()) do
		if obj:IsA("BasePart") then
			obj.Anchored = true
			obj.CanCollide = false
			obj.Transparency = 0
		elseif obj:IsA("Decal") then
			obj.Transparency = 0
		end
	end

	local highlight = Instance.new("Highlight")
	highlight.FillColor = sandyColorSeq[1]
	highlight.OutlineColor = sandyColorSeq[1]
	highlight.FillTransparency = 0.3
	highlight.OutlineTransparency = 0.6
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = clone

	local index = 1
	task.spawn(function()
		while clone.Parent do
			index = index % #sandyColorSeq + 1
			local tween = TweenService:Create(highlight, TweenInfo.new(0.2), {
				FillColor = sandyColorSeq[index],
				OutlineColor = sandyColorSeq[index]
			})
			tween:Play()
			tween.Completed:Wait()
		end
	end)

	table.insert(activeClones, { clone = clone, highlight = highlight })

	task.spawn(function()
		task.wait(0.6)
		if clone and clone.Parent then
			TweenService:Create(highlight, TweenInfo.new(0.3), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
			for _, part in ipairs(clone:GetDescendants()) do
				if part:IsA("BasePart") or part:IsA("Decal") then
					TweenService:Create(part, TweenInfo.new(0.3), { Transparency = 1 }):Play()
				end
			end
			task.wait(0.3)
			if clone and clone.Parent then clone:Destroy() end
			for i, v in ipairs(activeClones) do
				if v.clone == clone then
					table.remove(activeClones, i)
					break
				end
			end
		end
	end)
end

local function sandyCleanupClones()
	for _, data in ipairs(activeClones) do
		if data.clone and data.clone.Parent then data.clone:Destroy() end
	end
	activeClones = {}
end

local function sandySetVisuals(active)
	TweenService:Create(sandyColorCorrection, TweenInfo.new(0.4), sandyEffectColors[active and "Active" or "Inactive"]):Play()
end

local function sandyActivate()
	if Config.SandyActive then return end
	Config.SandyActive = true

	if sandyHumanoid then
		sandyHumanoid.WalkSpeed = Config.SandySpeed
		sandyHumanoid.JumpPower = Config.SandyJump
	end

	sandySetVisuals(true)
	sandySound:Play()
	task.spawn(function()
		sandyFlashScreen()
		sandyCameraShake(0.25, 0.2)
	end)

	sandyCloneSpawning = true
	coroutine.wrap(function()
		while sandyCloneSpawning do
			sandyCreateClone()
			task.wait(0.03)
		end
	end)()
end

local function sandyDeactivate()
	if not Config.SandyActive then return end
	Config.SandyActive = false

	sandyCloneSpawning = false
	task.wait(0.05)

	if sandyHumanoid then
		sandyHumanoid.WalkSpeed = Config.SandyNormalSpeed
		sandyHumanoid.JumpPower = Config.SandyNormalJump
	end

	sandySetVisuals(false)
	if sandySound.IsPlaying then sandySound:Stop() end

	task.spawn(function()
		sandyFlashScreen()
		sandyCameraShake(0.25, 0.2)
	end)

	sandyCleanupClones()
end

local function sandyToggle()
	if Config.SandyActive then sandyDeactivate() else sandyActivate() end
end

local function bindSandyChar(char)
	sandyCharacter = char
	sandyHumanoid = char:WaitForChild("Humanoid")
	if Config.SandyActive and sandyHumanoid then
		sandyHumanoid.WalkSpeed = Config.SandySpeed
	end
end

player.CharacterAdded:Connect(bindSandyChar)
if player.Character then bindSandyChar(player.Character) end

-- ================= 原版 Sandy 悬浮按钮 UI =================
local origSandyGui = Instance.new("ScreenGui")
origSandyGui.Name = "SandyButtonGui"
origSandyGui.ResetOnSpawn = false
origSandyGui.IgnoreGuiInset = true
origSandyGui.DisplayOrder = 2147483647
origSandyGui.Parent = playerGui

local origSandyBtn = Instance.new("TextButton")
origSandyBtn.Size = UDim2.new(0, 60, 0, 60)
origSandyBtn.Position = UDim2.new(1, -110, 1, -100)
origSandyBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
origSandyBtn.BackgroundTransparency = 0.5
origSandyBtn.BorderSizePixel = 0
origSandyBtn.Text = "斯安"
origSandyBtn.TextColor3 = Color3.fromRGB(248, 230, 2)
origSandyBtn.TextSize = 15
origSandyBtn.Font = Enum.Font.SourceHanSansBold
origSandyBtn.ZIndex = 2147483647
origSandyBtn.Parent = origSandyGui
Instance.new("UICorner", origSandyBtn).CornerRadius = UDim.new(1, 0)

origSandyBtn.MouseButton1Click:Connect(sandyToggle)

-- ================= 车辆加速核心逻辑 =================
local vehicleBoostPart = nil
local vehicleSeat = nil
local vehicleSpeed = 0
local vehicleBoosting = false
local vehicleCoasting = false
local vehicleBoostDir = 1
local vehicleTargetDir = 1
local baseCarSpeed = 0

local function setupVehiclePart()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	vehicleSeat = hum and hum.SeatPart

	if vehicleSeat and (vehicleSeat:IsA("VehicleSeat") or vehicleSeat.Name:lower():find("seat")) then
		if not vehicleBoostPart or not vehicleBoostPart.Parent then
			vehicleBoostPart = Instance.new("Part")
			vehicleBoostPart.Name = "MagicBooster"
			vehicleBoostPart.Size = Vector3.new(2, 2, 2)
			vehicleBoostPart.Transparency = 1
			vehicleBoostPart.CanCollide = false
			vehicleBoostPart.Massless = true
			vehicleBoostPart.CFrame = vehicleSeat.CFrame
			vehicleBoostPart.Parent = vehicleSeat

			local weld = Instance.new("WeldConstraint")
			weld.Part0 = vehicleSeat
			weld.Part1 = vehicleBoostPart
			weld.Parent = vehicleBoostPart
		end
	end
end

local function startVehicleBoost(dir)
	setupVehiclePart()
	if vehicleBoostPart and vehicleBoostPart.Parent then
		if not vehicleBoosting then
			baseCarSpeed = math.clamp(vehicleBoostPart.AssemblyLinearVelocity.Magnitude, 0, 80)
		end
		vehicleBoosting = true
		vehicleCoasting = false
		vehicleTargetDir = dir
		if vehicleSpeed < 20 then vehicleBoostDir = dir end
	end
end

local function stopVehicleBoost()
	if not vehicleBoosting then return end
	vehicleBoosting = false

	if Config.UseInertia and vehicleBoostPart and vehicleBoostPart.Parent and vehicleSpeed > baseCarSpeed + 5 then
		vehicleCoasting = true
	else
		vehicleCoasting = false
		vehicleSpeed = 0
	end
end

RunService.Heartbeat:Connect(function()
	if not vehicleBoostPart or not vehicleBoostPart.Parent then return end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not vehicleSeat or not hum or hum.SeatPart ~= vehicleSeat then
		vehicleBoosting = false
		vehicleCoasting = false
		vehicleSpeed = 0
		vehicleBoostPart:Destroy()
		vehicleBoostPart = nil
		return
	end

	if vehicleBoosting then
		local maxSpd = Config.VehicleMaxSpeed
		local frameAccel = Config.VehicleFrameAccel
		if frameAccel < 0.1 then frameAccel = 0.1 end

		if vehicleBoostDir ~= vehicleTargetDir then
			vehicleSpeed = math.max(0, vehicleSpeed - frameAccel * 2)
			if vehicleSpeed <= 10 then vehicleBoostDir = vehicleTargetDir end
			vehicleBoostPart.AssemblyLinearVelocity = vehicleSeat.CFrame.LookVector * vehicleBoostDir * vehicleSpeed
			return
		end

		local look = vehicleSeat.CFrame.LookVector * vehicleBoostDir
		vehicleSpeed = math.min(vehicleSpeed + frameAccel, maxSpd)
		vehicleBoostPart.AssemblyLinearVelocity = look * vehicleSpeed

	elseif vehicleCoasting then
		local decel = Config.VehicleCoastDecel
		if decel < 0.05 then decel = 0.05 end
		local look = vehicleSeat.CFrame.LookVector * vehicleBoostDir
		vehicleSpeed = vehicleSpeed - decel

		if vehicleSpeed > baseCarSpeed and vehicleSpeed > 1 then
			vehicleBoostPart.AssemblyLinearVelocity = look * vehicleSpeed
		else
			vehicleCoasting = false
			vehicleSpeed = 0
		end
	end
end)

-- ================= 原版车辆悬浮窗 UI =================
local origVehicleGui = Instance.new("ScreenGui")
origVehicleGui.Name = "VehicleBoostGUI"
origVehicleGui.ResetOnSpawn = false
origVehicleGui.DisplayOrder = 2147483647
origVehicleGui.Parent = playerGui

local vFrame = Instance.new("Frame")
vFrame.Size = UDim2.new(0, 200, 0, 235)
vFrame.Position = UDim2.new(0.5, -100, 0.5, -117)
vFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
vFrame.BackgroundTransparency = 0.2
vFrame.BorderSizePixel = 0
vFrame.Active = true
vFrame.Draggable = true
vFrame.Parent = origVehicleGui
Instance.new("UICorner", vFrame).CornerRadius = UDim.new(0, 8)

local vTitle = Instance.new("TextLabel")
vTitle.Size = UDim2.new(1, 0, 0, 25)
vTitle.BackgroundTransparency = 1
vTitle.Text = "🚗 车辆双向加速器"
vTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
vTitle.Font = Enum.Font.GothamBold
vTitle.TextSize = 14
vTitle.Parent = vFrame

-- 原版悬浮窗里的参数行（和 WindUI 共享 Config）
local function makeVRow(labelText, yPos, getVal, setVal)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.5, -10, 0, 25)
	lbl.Position = UDim2.new(0, 10, 0, yPos)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = Color3.fromRGB(200, 200, 200)
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = vFrame

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(0.4, 0, 0, 25)
	box.Position = UDim2.new(0.55, 0, 0, yPos)
	box.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
	box.TextColor3 = Color3.fromRGB(255, 255, 255)
	box.Font = Enum.Font.Gotham
	box.TextSize = 13
	box.Text = tostring(getVal())
	box.Parent = vFrame
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)

	box.FocusLost:Connect(function()
		local num = tonumber(box.Text)
		if num then setVal(num) else box.Text = tostring(getVal()) end
	end)
	return box
end

makeVRow("最大速度:", 30, function() return Config.VehicleMaxSpeed end, function(v) Config.VehicleMaxSpeed = v end)
makeVRow("每帧加速:", 65, function() return Config.VehicleFrameAccel end, function(v) Config.VehicleFrameAccel = v end)
makeVRow("惯性减速/帧:", 100, function() return Config.VehicleCoastDecel end, function(v) Config.VehicleCoastDecel = v end)

local vInertiaBtn = Instance.new("TextButton")
vInertiaBtn.Size = UDim2.new(1, -20, 0, 28)
vInertiaBtn.Position = UDim2.new(0, 10, 0, 135)
vInertiaBtn.BackgroundColor3 = Color3.fromRGB(40, 140, 200)
vInertiaBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
vInertiaBtn.Font = Enum.Font.GothamBold
vInertiaBtn.TextSize = 13
vInertiaBtn.Text = "🔄 惯性滑行: 开启"
vInertiaBtn.Parent = vFrame
Instance.new("UICorner", vInertiaBtn).CornerRadius = UDim.new(0, 6)

vInertiaBtn.MouseButton1Click:Connect(function()
	Config.UseInertia = not Config.UseInertia
	vInertiaBtn.Text = Config.UseInertia and "🔄 惯性滑行: 开启" or "⏹ 惯性滑行: 关闭"
	vInertiaBtn.BackgroundColor3 = Config.UseInertia and Color3.fromRGB(40, 140, 200) or Color3.fromRGB(120, 120, 120)
end)

local vLockBtn = Instance.new("TextButton")
vLockBtn.Size = UDim2.new(1, -20, 0, 25)
vLockBtn.Position = UDim2.new(0, 10, 0, 170)
vLockBtn.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
vLockBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
vLockBtn.Font = Enum.Font.GothamBold
vLockBtn.TextSize = 13
vLockBtn.Text = "🔓 位置: 未锁定 (可拖动)"
vLockBtn.Parent = vFrame
Instance.new("UICorner", vLockBtn).CornerRadius = UDim.new(0, 6)

vLockBtn.MouseButton1Click:Connect(function()
	vFrame.Draggable = not vFrame.Draggable
	vLockBtn.Text = vFrame.Draggable and "🔓 位置: 未锁定 (可拖动)" or "🔒 位置: 已锁定"
	vLockBtn.BackgroundColor3 = vFrame.Draggable and Color3.fromRGB(80, 80, 80) or Color3.fromRGB(180, 60, 60)
end)

local vBackBtn = Instance.new("TextButton")
vBackBtn.Size = UDim2.new(0.5, -15, 0, 35)
vBackBtn.Position = UDim2.new(0, 10, 1, -45)
vBackBtn.BackgroundColor3 = Color3.fromRGB(200, 100, 40)
vBackBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
vBackBtn.Font = Enum.Font.GothamBold
vBackBtn.TextSize = 14
vBackBtn.Text = "后退"
vBackBtn.Parent = vFrame
Instance.new("UICorner", vBackBtn).CornerRadius = UDim.new(0, 6)

local vFwdBtn = Instance.new("TextButton")
vFwdBtn.Size = UDim2.new(0.5, -15, 0, 35)
vFwdBtn.Position = UDim2.new(0.5, 5, 1, -45)
vFwdBtn.BackgroundColor3 = Color3.fromRGB(40, 160, 40)
vFwdBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
vFwdBtn.Font = Enum.Font.GothamBold
vFwdBtn.TextSize = 14
vFwdBtn.Text = "前进"
vFwdBtn.Parent = vFrame
Instance.new("UICorner", vFwdBtn).CornerRadius = UDim.new(0, 6)

vFwdBtn.MouseButton1Down:Connect(function() startVehicleBoost(1) end)
vFwdBtn.MouseButton1Up:Connect(stopVehicleBoost)
vFwdBtn.MouseLeave:Connect(stopVehicleBoost)
vBackBtn.MouseButton1Down:Connect(function() startVehicleBoost(-1) end)
vBackBtn.MouseButton1Up:Connect(stopVehicleBoost)
vBackBtn.MouseLeave:Connect(stopVehicleBoost)

-- ================= 退出与重生逻辑 =================
local function kickPlayer()
	player:Kick("主动退出游戏")
end

local function rebirthByDeath()
	local char = player.Character
	if not char then return end
	pcall(function()
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then hum.Health = 0 end
		char:BreakJoints()
	end)
end

local function rebirthByVoid()
	local char = player.Character
	if not char then return end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root then
		local destroyHeight = workspace.FallenPartsDestroyHeight or -500
		root.CFrame = CFrame.new(0, destroyHeight - 50, 0)
	end
end

local function forceRebirth()
	rebirthByDeath()
	task.delay(0.2, rebirthByVoid)
end

-- ================= 创建 WindUI 主面板 =================
local Window = WindUI:CreateWindow({
	Title = "⚡ 多功能整合面板",
	Icon = "sliders",
	Author = "AI整合",
	Folder = "MultiPanel",
	Size = UDim2.fromOffset(460, 320),
	ToggleKey = Enum.KeyCode.RightShift,
	Theme = "Dark",
	Transparent = true,
})

-- 标签页1：斯安威斯坦
local SandyTab = Window:Tab({ Title = "斯安威斯坦", Icon = "zap" })

SandyTab:Button({
	Title = "⚡ 开启 / 关闭 斯安威斯坦",
	Desc = "按一次开，再按一次关",
	Icon = "play",
	Variant = "Primary",
	Callback = function() sandyToggle() end,
})

SandyTab:Input({
	Title = "斯安威斯坦移动速度",
	Desc = "开启技能时的 WalkSpeed（默认 80）",
	Value = tostring(Config.SandySpeed),
	Callback = function(text)
		local num = tonumber(text)
		if num and num > 0 then
			Config.SandySpeed = num
			if Config.SandyActive and sandyHumanoid then
				sandyHumanoid.WalkSpeed = num
			end
		end
	end,
})

SandyTab:Button({
	Title = "👁️ 打开 / 关闭 原版 Sandy 悬浮按钮",
	Desc = "控制右下角那个 Sandy 按钮的显示",
	Icon = "layout",
	Callback = function()
		Config.ShowOrigSandyBtn = not Config.ShowOrigSandyBtn
		origSandyGui.Enabled = Config.ShowOrigSandyBtn
	end,
})

-- 标签页2：车辆加速
local VehicleTab = Window:Tab({ Title = "车辆加速", Icon = "car" })

VehicleTab:Input({
	Title = "最大速度",
	Desc = "建议 100 ~ 1000，太大容易飞天",
	Value = tostring(Config.VehicleMaxSpeed),
	Callback = function(text)
		local num = tonumber(text)
		if num then Config.VehicleMaxSpeed = num end
	end,
})

VehicleTab:Input({
	Title = "每帧加速",
	Desc = "数值越大推背感越猛（建议 5 ~ 30）",
	Value = tostring(Config.VehicleFrameAccel),
	Callback = function(text)
		local num = tonumber(text)
		if num then Config.VehicleFrameAccel = num end
	end,
})

VehicleTab:Input({
	Title = "惯性减速/帧",
	Desc = "松手后每帧掉多少速度，越小滑行越远",
	Value = tostring(Config.VehicleCoastDecel),
	Callback = function(text)
		local num = tonumber(text)
		if num then Config.VehicleCoastDecel = num end
	end,
})

VehicleTab:Toggle({
	Title = "惯性滑行开关",
	Desc = "关闭后松手直接交还游戏物理，不再额外干预",
	Value = Config.UseInertia,
	Callback = function(state)
		Config.UseInertia = state
		vInertiaBtn.Text = state and "🔄 惯性滑行: 开启" or "⏹ 惯性滑行: 关闭"
		vInertiaBtn.BackgroundColor3 = state and Color3.fromRGB(40, 140, 200) or Color3.fromRGB(120, 120, 120)
	end,
})

VehicleTab:Button({
	Title = "🪟 打开 / 关闭 原版车辆悬浮窗",
	Desc = "控制原本那个带前进/后退按钮的小窗口",
	Icon = "window-maximize",
	Callback = function()
		Config.ShowOrigVehicleUI = not Config.ShowOrigVehicleUI
		origVehicleGui.Enabled = Config.ShowOrigVehicleUI
	end,
})

VehicleTab:Button({
	Title = "🚀 直接前进加速（按住无效，这是开关）",
	Desc = "不方便按Shift时可以用原版悬浮窗或键盘",
	Icon = "arrow-up",
	Callback = function() startVehicleBoost(1) end,
})

VehicleTab:Button({
	Title = "🛑 停止车辆加速",
	Desc = "立刻停止推力（是否滑行看惯性开关）",
	Icon = "square",
	Callback = function() stopVehicleBoost() end,
})

-- 标签页3：退出与重生
local ExitTab = Window:Tab({ Title = "退出/重生", Icon = "power" })

ExitTab:Button({
	Title = "🚪 退出游戏",
	Desc = "立即将自己踢出当前服务器",
	Icon = "log-out",
	Variant = "Primary",
	Callback = kickPlayer,
})

ExitTab:Button({
	Title = "🔄 重生 (死亡法)",
	Desc = "生命值归零并断开关节",
	Icon = "skull",
	Callback = rebirthByDeath,
})

ExitTab:Button({
	Title = "🕳️ 重生 (坠落法)",
	Desc = "传送到地图销毁线以下",
	Icon = "arrow-down-circle",
	Callback = rebirthByVoid,
})

ExitTab:Button({
	Title = "💥 强制双重重生",
	Desc = "两种方法一起上，确保重生",
	Icon = "zap",
	Variant = "Primary",
	Callback = forceRebirth,
})

-- ================= 移动端：顶部悬浮开关球 =================
local ballGui = Instance.new("ScreenGui")
ballGui.Name = "MainToggleBall"
ballGui.ResetOnSpawn = false
ballGui.DisplayOrder = 2147483647
ballGui.Parent = playerGui

local toggleBall = Instance.new("TextButton")
toggleBall.Size = UDim2.new(0, 44, 0, 44)
toggleBall.Position = UDim2.new(0.5, -22, 0, 10)
toggleBall.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
toggleBall.BackgroundTransparency = 0.15
toggleBall.Text = "⚡"
toggleBall.TextColor3 = Color3.fromRGB(248, 230, 2)
toggleBall.TextSize = 20
toggleBall.Font = Enum.Font.GothamBold
toggleBall.Parent = ballGui
Instance.new("UICorner", toggleBall).CornerRadius = UDim.new(1, 0)

-- 这个球用 Draggable 需要父级 Frame，这里简单点击开关 WindUI
toggleBall.MouseButton1Click:Connect(function()
	if Window.Toggle then
		Window:Toggle()
	end
end)

-- 初始化原版 UI 显示状态
origSandyGui.Enabled = Config.ShowOrigSandyBtn
origVehicleGui.Enabled = Config.ShowOrigVehicleUI

-- 键盘 F 键依然可以开关斯安威斯坦
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.F then
		sandyToggle()
	end
end)

WindUI:Notify({
	Title = "多功能面板已加载",
	Content = "点顶部⚡圆球或按右Shift打开面板；按F开关斯安威斯坦",
	Duration = 5,
})