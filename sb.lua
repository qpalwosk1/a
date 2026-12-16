-- 整合面板（纯本地UI，不依赖外部库，100%能加载）
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = Workspace.CurrentCamera

-- 清理旧UI
for _, name in ipairs({"MultiPanelGui","SandyButtonGui","VehicleBoostGUI","SandevistanFlashGui","TopBallGui"}) do
	local old = playerGui:FindFirstChild(name)
	if old then old:Destroy() end
end

local Config = {
	SandyActive = false,
	SandySpeed = 80,
	SandyJump = 70,
	ShowSandyBtn = true,
	VehMax = 300,
	VehAccel = 10,
	VehDecel = 1,
	UseInertia = true,
	ShowVehUI = false,
}

-- ================= 斯安威斯坦 =================
local sandyChar, sandyHum
local sandyClones = {}
local sandySpawning = false
local flashGui, shakeConn

local sandyColorSeq = {
	Color3.fromRGB(75,255,33), Color3.fromRGB(0,240,255),
	Color3.fromRGB(244,213,253), Color3.fromRGB(119,34,137),
	Color3.fromRGB(248,230,2)
}
local sandyEffect = {
	Active = {Contrast=0.5, Saturation=0.25, TintColor=Color3.fromRGB(85,255,127)},
	Inactive = {Contrast=0, Saturation=0, TintColor=Color3.new(1,1,1)}
}

local sandyCC = Instance.new("ColorCorrectionEffect")
sandyCC.Name = "SandevistanEffect"
sandyCC.Parent = Lighting

local sandySound = Instance.new("Sound")
sandySound.SoundId = "rbxassetid://130840290979991"
sandySound.Volume = 1
sandySound.Parent = Workspace

local function sandyFlash()
	if flashGui then flashGui:Destroy() end
	flashGui = Instance.new("ScreenGui")
	flashGui.Name = "SandevistanFlashGui"
	flashGui.IgnoreGuiInset = true
	flashGui.ResetOnSpawn = false
	flashGui.DisplayOrder = 2147483647
	flashGui.Parent = playerGui

	local f = Instance.new("Frame")
	f.Size = UDim2.new(1,0,1,0)
	f.BackgroundColor3 = Color3.new(1,1,1)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = 2147483647
	f.Parent = flashGui

	local t1 = TweenService:Create(f, TweenInfo.new(0.05), {BackgroundTransparency=0})
	t1:Play(); t1.Completed:Wait()
	local t2 = TweenService:Create(f, TweenInfo.new(0.3), {BackgroundTransparency=1})
	t2:Play(); t2.Completed:Wait()
	flashGui:Destroy()
end

local function sandyShake(dur, mag)
	if shakeConn then shakeConn:Disconnect() end
	local st = tick()
	shakeConn = RunService.RenderStepped:Connect(function()
		if tick() - st > dur then
			shakeConn:Disconnect(); shakeConn = nil; return
		end
		camera.CFrame = camera.CFrame * CFrame.new(
			(math.random()-0.5)*2*mag,
			(math.random()-0.5)*2*mag,
			(math.random()-0.5)*2*mag
		)
	end)
end

local function sandyCreateClone()
	if not sandyChar or not sandyChar:FindFirstChild("HumanoidRootPart") then return end
	sandyChar.Archivable = true
	local clone = sandyChar:Clone()
	local root = sandyChar:FindFirstChild("HumanoidRootPart")
	if not root then return end
	clone.Name = "SandevistanClone"
	clone.Parent = workspace
	clone:SetPrimaryPartCFrame(root.CFrame * CFrame.new(0,1.5,0))

	local hc = clone:FindFirstChildOfClass("Humanoid")
	if hc then hc:Destroy() end

	for _, o in ipairs(clone:GetDescendants()) do
		if o:IsA("BasePart") then
			o.Anchored = true; o.CanCollide = false; o.Transparency = 0
		elseif o:IsA("Decal") then
			o.Transparency = 0
		end
	end

	local hl = Instance.new("Highlight")
	hl.FillColor = sandyColorSeq[1]
	hl.OutlineColor = sandyColorSeq[1]
	hl.FillTransparency = 0.3
	hl.OutlineTransparency = 0.6
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = clone

	task.spawn(function()
		local idx = 1
		while clone.Parent do
			idx = idx % #sandyColorSeq + 1
			local tw = TweenService:Create(hl, TweenInfo.new(0.2), {
				FillColor = sandyColorSeq[idx],
				OutlineColor = sandyColorSeq[idx]
			})
			tw:Play(); tw.Completed:Wait()
		end
	end)

	table.insert(sandyClones, {clone=clone, hl=hl})

	task.spawn(function()
		task.wait(0.6)
		if clone and clone.Parent then
			TweenService:Create(hl, TweenInfo.new(0.3), {FillTransparency=1, OutlineTransparency=1}):Play()
			for _, p in ipairs(clone:GetDescendants()) do
				if p:IsA("BasePart") or p:IsA("Decal") then
					TweenService:Create(p, TweenInfo.new(0.3), {Transparency=1}):Play()
				end
			end
			task.wait(0.3)
			if clone and clone.Parent then clone:Destroy() end
			for i, v in ipairs(sandyClones) do
				if v.clone == clone then table.remove(sandyClones, i); break end
			end
		end
	end)
end

local function sandyCleanup()
	for _, d in ipairs(sandyClones) do
		if d.clone and d.clone.Parent then d.clone:Destroy() end
	end
	sandyClones = {}
end

local function sandyVisuals(on)
	TweenService:Create(sandyCC, TweenInfo.new(0.4), sandyEffect[on and "Active" or "Inactive"]):Play()
end

local function sandyActivate()
	if Config.SandyActive then return end
	Config.SandyActive = true
	if sandyHum then
		sandyHum.WalkSpeed = Config.SandySpeed
		sandyHum.JumpPower = Config.SandyJump
	end
	sandyVisuals(true)
	sandySound:Play()
	task.spawn(function() sandyFlash(); sandyShake(0.25,0.2) end)
	sandySpawning = true
	coroutine.wrap(function()
		while sandySpawning do
			sandyCreateClone()
			task.wait(0.03)
		end
	end)()
end

local function sandyDeactivate()
	if not Config.SandyActive then return end
	Config.SandyActive = false
	sandySpawning = false
	task.wait(0.04)
	if sandyHum then
		sandyHum.WalkSpeed = 16
		sandyHum.JumpPower = 50
	end
	sandyVisuals(false)
	if sandySound.IsPlaying then sandySound:Stop() end
	task.spawn(function() sandyFlash(); sandyShake(0.25,0.2) end)
	sandyCleanup()
end

local function sandyToggle()
	if Config.SandyActive then sandyDeactivate() else sandyActivate() end
end

player.CharacterAdded:Connect(function(c)
	sandyChar = c
	sandyHum = c:WaitForChild("Humanoid")
	if Config.SandyActive and sandyHum then
		sandyHum.WalkSpeed = Config.SandySpeed
	end
end)
if player.Character then
	sandyChar = player.Character
	sandyHum = sandyChar:WaitForChild("Humanoid")
end

-- ================= 车辆加速 =================
local vehPart, vehSeat
local vehSpeed, vehBoosting, vehCoasting = 0, false, false
local vehDir, vehTargetDir, baseCarSpeed = 1, 1, 0

local function setupVeh()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	vehSeat = hum and hum.SeatPart
	if vehSeat and (vehSeat:IsA("VehicleSeat") or vehSeat.Name:lower():find("seat")) then
		if not vehPart or not vehPart.Parent then
			vehPart = Instance.new("Part")
			vehPart.Size = Vector3.new(2,2,2)
			vehPart.Transparency = 1
			vehPart.CanCollide = false
			vehPart.Massless = true
			vehPart.CFrame = vehSeat.CFrame
			vehPart.Parent = vehSeat
			local w = Instance.new("WeldConstraint")
			w.Part0 = vehSeat; w.Part1 = vehPart; w.Parent = vehPart
		end
	end
end

local function startVeh(dir)
	setupVeh()
	if vehPart and vehPart.Parent then
		if not vehBoosting then
			baseCarSpeed = math.clamp(vehPart.AssemblyLinearVelocity.Magnitude, 0, 80)
		end
		vehBoosting = true
		vehCoasting = false
		vehTargetDir = dir
		if vehSpeed < 20 then vehDir = dir end
	end
end

local function stopVeh()
	if not vehBoosting then return end
	vehBoosting = false
	if Config.UseInertia and vehPart and vehPart.Parent and vehSpeed > baseCarSpeed + 5 then
		vehCoasting = true
	else
		vehCoasting = false
		vehSpeed = 0
	end
end

RunService.Heartbeat:Connect(function()
	if not vehPart or not vehPart.Parent then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not vehSeat or not hum or hum.SeatPart ~= vehSeat then
		vehBoosting = false; vehCoasting = false; vehSpeed = 0
		vehPart:Destroy(); vehPart = nil; return
	end
	if vehBoosting then
		local acc = Config.VehAccel
		if acc < 0.1 then acc = 0.1 end
		if vehDir ~= vehTargetDir then
			vehSpeed = math.max(0, vehSpeed - acc*2)
			if vehSpeed <= 10 then vehDir = vehTargetDir end
			vehPart.AssemblyLinearVelocity = vehSeat.CFrame.LookVector * vehDir * vehSpeed
			return
		end
		vehSpeed = math.min(vehSpeed + acc, Config.VehMax)
		vehPart.AssemblyLinearVelocity = vehSeat.CFrame.LookVector * vehDir * vehSpeed
	elseif vehCoasting then
		local dec = Config.VehDecel
		if dec < 0.05 then dec = 0.05 end
		vehSpeed = vehSpeed - dec
		if vehSpeed > baseCarSpeed and vehSpeed > 1 then
			vehPart.AssemblyLinearVelocity = vehSeat.CFrame.LookVector * vehDir * vehSpeed
		else
			vehCoasting = false; vehSpeed = 0
		end
	end
end)

-- ================= 退出/重生 =================
local function kickSelf() player:Kick("主动退出游戏") end
local function rebirthDeath()
	local c = player.Character
	if not c then return end
	pcall(function()
		local h = c:FindFirstChildOfClass("Humanoid")
		if h then h.Health = 0 end
		c:BreakJoints()
	end)
end
local function rebirthVoid()
	local c = player.Character
	if not c then return end
	local r = c:FindFirstChild("HumanoidRootPart")
	if r then
		local h = workspace.FallenPartsDestroyHeight or -500
		r.CFrame = CFrame.new(0, h - 50, 0)
	end
end
local function rebirthBoth()
	rebirthDeath()
	task.delay(0.2, rebirthVoid)
end

-- ================= 原版 Sandy 悬浮按钮 =================
local sandyBtnGui = Instance.new("ScreenGui")
sandyBtnGui.Name = "SandyButtonGui"
sandyBtnGui.ResetOnSpawn = false
sandyBtnGui.IgnoreGuiInset = true
sandyBtnGui.DisplayOrder = 2147483646
sandyBtnGui.Parent = playerGui

local sandyBtn = Instance.new("TextButton")
sandyBtn.Size = UDim2.new(0,60,0,60)
sandyBtn.Position = UDim2.new(1,-110,1,-100)
sandyBtn.BackgroundColor3 = Color3.fromRGB(30,30,30)
sandyBtn.BackgroundTransparency = 0.5
sandyBtn.BorderSizePixel = 0
sandyBtn.Text = "斯安"
sandyBtn.TextColor3 = Color3.fromRGB(248,230,2)
sandyBtn.TextSize = 15
sandyBtn.Font = Enum.Font.SourceHanSansBold
sandyBtn.Parent = sandyBtnGui
Instance.new("UICorner", sandyBtn).CornerRadius = UDim.new(1,0)
sandyBtn.MouseButton1Click:Connect(sandyToggle)

-- ================= 原版车辆小窗 =================
local vehGui = Instance.new("ScreenGui")
vehGui.Name = "VehicleBoostGUI"
vehGui.ResetOnSpawn = false
vehGui.DisplayOrder = 2147483646
vehGui.Parent = playerGui
vehGui.Enabled = Config.ShowVehUI

local vf = Instance.new("Frame")
vf.Size = UDim2.new(0,190,0,170)
vf.Position = UDim2.new(0.5,-95,0.5,-85)
vf.BackgroundColor3 = Color3.fromRGB(25,25,25)
vf.BackgroundTransparency = 0.2
vf.Active = true
vf.Draggable = true
vf.Parent = vehGui
Instance.new("UICorner", vf).CornerRadius = UDim.new(0,8)

local vt = Instance.new("TextLabel")
vt.Size = UDim2.new(1,0,0,26)
vt.BackgroundTransparency = 1
vt.Text = "🚗 车辆加速"
vt.TextColor3 = Color3.new(1,1,1)
vt.Font = Enum.Font.SourceHanSansBold
vt.TextSize = 15
vt.Parent = vf

local vbBack = Instance.new("TextButton")
vbBack.Size = UDim2.new(0.5,-14,0,36)
vbBack.Position = UDim2.new(0,10,1,-46)
vbBack.BackgroundColor3 = Color3.fromRGB(200,100,40)
vbBack.Text = "后退"
vbBack.TextColor3 = Color3.new(1,1,1)
vbBack.Font = Enum.Font.SourceHanSansBold
vbBack.Parent = vf
Instance.new("UICorner", vbBack).CornerRadius = UDim.new(0,6)

local vbFwd = Instance.new("TextButton")
vbFwd.Size = UDim2.new(0.5,-14,0,36)
vbFwd.Position = UDim2.new(0.5,4,1,-46)
vbFwd.BackgroundColor3 = Color3.fromRGB(40,160,40)
vbFwd.Text = "前进"
vbFwd.TextColor3 = Color3.new(1,1,1)
vbFwd.Font = Enum.Font.SourceHanSansBold
vbFwd.Parent = vf
Instance.new("UICorner", vbFwd).CornerRadius = UDim.new(0,6)

vbFwd.MouseButton1Down:Connect(function() startVeh(1) end)
vbFwd.MouseButton1Up:Connect(stopVeh)
vbFwd.MouseLeave:Connect(stopVeh)
vbBack.MouseButton1Down:Connect(function() startVeh(-1) end)
vbBack.MouseButton1Up:Connect(stopVeh)
vbBack.MouseLeave:Connect(stopVeh)

-- ================= 主整合面板 UI =================
local mainGui = Instance.new("ScreenGui")
mainGui.Name = "MultiPanelGui"
mainGui.ResetOnSpawn = false
mainGui.DisplayOrder = 2147483647
mainGui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0,260,0,320)
panel.Position = UDim2.new(0.5,-130,0.5,-160)
panel.BackgroundColor3 = Color3.fromRGB(25,25,25)
panel.BackgroundTransparency = 0.1
panel.Active = true
panel.Draggable = true
panel.Parent = mainGui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0,10)

local pTitle = Instance.new("TextLabel")
pTitle.Size = UDim2.new(1,-40,0,32)
pTitle.Position = UDim2.new(0,10,0,0)
pTitle.BackgroundTransparency = 1
pTitle.Text = "⚡ 多功能面板"
pTitle.TextColor3 = Color3.fromRGB(255,255,255)
pTitle.Font = Enum.Font.SourceHanSansBold
pTitle.TextSize = 16
pTitle.TextXAlignment = Enum.TextXAlignment.Left
pTitle.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0,28,0,28)
closeBtn.Position = UDim2.new(1,-34,0,2)
closeBtn.BackgroundColor3 = Color3.fromRGB(180,50,50)
closeBtn.Text = "×"
closeBtn.TextColor3 = Color3.new(1,1,1)
closeBtn.TextSize = 18
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = panel
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0,6)
closeBtn.MouseButton1Click:Connect(function() mainGui.Enabled = false end)

-- 标签页按钮
local tabs = {}
local tabBtns = {}
local tabNames = {"斯安", "车辆", "退出"}
for i, n in ipairs(tabNames) do
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0,76,0,28)
	b.Position = UDim2.new(0, 10 + (i-1)*80, 0, 36)
	b.BackgroundColor3 = i==1 and Color3.fromRGB(40,120,200) or Color3.fromRGB(55,55,55)
	b.Text = n
	b.TextColor3 = Color3.new(1,1,1)
	b.Font = Enum.Font.SourceHanSansBold
	b.TextSize = 14
	b.Parent = panel
	Instance.new("UICorner", b).CornerRadius = UDim.new(0,6)
	tabBtns[i] = b

	local page = Instance.new("Frame")
	page.Size = UDim2.new(1,-16,1,-76)
	page.Position = UDim2.new(0,8,0,68)
	page.BackgroundTransparency = 1
	page.Parent = panel
	page.Visible = (i==1)
	tabs[i] = page

	b.MouseButton1Click:Connect(function()
		for j=1,#tabs do
			tabs[j].Visible = (i==j)
			tabBtns[j].BackgroundColor3 = (i==j) and Color3.fromRGB(40,120,200) or Color3.fromRGB(55,55,55)
		end
	end)
end

-- 通用创建按钮/输入框
local function addBtn(page, text, y, color, cb)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1,0,0,36)
	b.Position = UDim2.new(0,0,0,y)
	b.BackgroundColor3 = color or Color3.fromRGB(60,60,60)
	b.Text = text
	b.TextColor3 = Color3.new(1,1,1)
	b.Font = Enum.Font.SourceHanSansBold
	b.TextSize = 14
	b.Parent = page
	Instance.new("UICorner", b).CornerRadius = UDim.new(0,6)
	b.MouseButton1Click:Connect(cb)
	return b
end

local function addInput(page, label, default, y, cb)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(0.45,0,0,30)
	l.Position = UDim2.new(0,2,0,y+4)
	l.BackgroundTransparency = 1
	l.Text = label
	l.TextColor3 = Color3.fromRGB(210,210,210)
	l.Font = Enum.Font.SourceHanSansBold
	l.TextSize = 14
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = page

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(0.48,0,0,30)
	box.Position = UDim2.new(0.5,0,0,y)
	box.BackgroundColor3 = Color3.fromRGB(50,50,50)
	box.TextColor3 = Color3.new(1,1,1)
	box.Font = Enum.Font.Gotham
	box.TextSize = 14
	box.Text = tostring(default)
	box.Parent = page
	Instance.new("UICorner", box).CornerRadius = UDim.new(0,5)

	box.FocusLost:Connect(function()
		local n = tonumber(box.Text)
		if n then cb(n) else box.Text = tostring(default) end
	end)
	return box
end

-- 页1：斯安威斯坦
local p1 = tabs[1]
addBtn(p1, "⚡ 开启 / 关闭 斯安威斯坦", 5, Color3.fromRGB(40,140,200), sandyToggle)
addInput(p1, "移动速度", Config.SandySpeed, 48, function(v)
	if v > 0 then
		Config.SandySpeed = v
		if Config.SandyActive and sandyHum then sandyHum.WalkSpeed = v end
	end
end)
addInput(p1, "跳跃力", Config.SandyJump, 84, function(v)
	if v > 0 then
		Config.SandyJump = v
		if Config.SandyActive and sandyHum then sandyHum.JumpPower = v end
	end
end)
addBtn(p1, "👁 开关右下角斯安按钮", 122, Color3.fromRGB(80,80,80), function()
	Config.ShowSandyBtn = not Config.ShowSandyBtn
	sandyBtnGui.Enabled = Config.ShowSandyBtn
end)

-- 页2：车辆
local p2 = tabs[2]
addInput(p2, "最大速度", Config.VehMax, 2, function(v) Config.VehMax = v end)
addInput(p2, "每帧加速", Config.VehAccel, 36, function(v) if v > 0.1 then Config.VehAccel = v end end)
addInput(p2, "惯性减速/帧", Config.VehDecel, 70, function(v) if v > 0 then Config.VehDecel = v end end)
addBtn(p2, "🔄 惯性滑行：开启", 106, Color3.fromRGB(40,140,200), function(btn)
	Config.UseInertia = not Config.UseInertia
	btn.Text = Config.UseInertia and "🔄 惯性滑行：开启" or "⏹ 惯性滑行：关闭"
	btn.BackgroundColor3 = Config.UseInertia and Color3.fromRGB(40,140,200) or Color3.fromRGB(100,100,100)
end)
addBtn(p2, "🪟 开关原版车辆小窗", 146, Color3.fromRGB(80,80,80), function()
	Config.ShowVehUI = not Config.ShowVehUI
	vehGui.Enabled = Config.ShowVehUI
end)

-- 页3：退出/重生
local p3 = tabs[3]
addBtn(p3, "🚪 退出游戏", 5, Color3.fromRGB(190,50,50), kickSelf)
addBtn(p3, "🔄 重生（死亡法）", 48, Color3.fromRGB(50,130,190), rebirthDeath)
addBtn(p3, "🕳 重生（坠落法）", 91, Color3.fromRGB(130,90,190), rebirthVoid)
addBtn(p3, "💥 强制双重重生", 134, Color3.fromRGB(210,120,30), rebirthBoth)

-- 顶部悬浮球，点一下显示/隐藏面板
local ballGui = Instance.new("ScreenGui")
ballGui.Name = "TopBallGui"
ballGui.ResetOnSpawn = false
ballGui.DisplayOrder = 2147483647
ballGui.Parent = playerGui

local ball = Instance.new("TextButton")
ball.Size = UDim2.new(0,44,0,44)
ball.Position = UDim2.new(0.5,-22,0,12)
ball.BackgroundColor3 = Color3.fromRGB(35,35,35)
ball.BackgroundTransparency = 0.15
ball.Text = "⚡"
ball.TextColor3 = Color3.fromRGB(248,230,2)
ball.TextSize = 20
ball.Font = Enum.Font.GothamBold
ball.Parent = ballGui
Instance.new("UICorner", ball).CornerRadius = UDim.new(1,0)
ball.MouseButton1Click:Connect(function()
	mainGui.Enabled = not mainGui.Enabled
end)

-- 键盘快捷键
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.F then sandyToggle() end
	if input.KeyCode == Enum.KeyCode.LeftShift then startVeh(1) end
	if input.KeyCode == Enum.KeyCode.LeftControl then startVeh(-1) end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.LeftControl then
		stopVeh()
	end
end)