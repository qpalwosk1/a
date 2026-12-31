--[[
	多功能总控面板 (WindUI整合版 - 按键捕获绑定版)
	车辆前进/后退按键改为：点击按钮 -> 直接按任意键保存；按退格清除并重新选择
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

-- 防止重复执行时旧循环继续叠加
local oldCleanup = getgenv().AllInOne_Cleanup
if type(oldCleanup) == "function" then
	pcall(oldCleanup)
end

-- 清理旧UI
for _, name in ipairs({
	"MultiPanelGui", "SandyButtonGui", "VehicleBoostGUI", "SandevistanFlashGui",
	"TopBallGui", "AutoInteractLocalUI", "AutoInteractTopBall", "CustomCodeEditorGui",
	"KeyCaptureHudGui"
}) do
	local old = playerGui:FindFirstChild(name)
	if old then old:Destroy() end
end

-- ================= 加载 WindUI =================
local WindUI
local ok = pcall(function()
	WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
end)
if not ok or not WindUI then
	pcall(function()
		WindUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()
	end)
end
if not WindUI then
	warn("WindUI 加载失败，请检查网络")
	return
end

-- ================= 按键名称美化 =================
local function formatKeyName(kc)
	if not kc then return "未绑定" end
	local map = {
		[Enum.KeyCode.Equals] = "= / +",
		[Enum.KeyCode.Minus] = "-",
		[Enum.KeyCode.LeftAlt] = "左Alt",
		[Enum.KeyCode.RightAlt] = "右Alt",
		[Enum.KeyCode.LeftShift] = "左Shift",
		[Enum.KeyCode.RightShift] = "右Shift",
		[Enum.KeyCode.LeftControl] = "左Ctrl",
		[Enum.KeyCode.RightControl] = "右Ctrl",
		[Enum.KeyCode.Space] = "空格",
		[Enum.KeyCode.Backspace] = "退格",
		[Enum.KeyCode.Return] = "回车",
		[Enum.KeyCode.Tab] = "Tab",
		[Enum.KeyCode.Up] = "上箭头",
		[Enum.KeyCode.Down] = "下箭头",
		[Enum.KeyCode.Left] = "左箭头",
		[Enum.KeyCode.Right] = "右箭头",
	}
	return map[kc] or kc.Name
end

-- ================= 全局配置 =================
local Config = {
	-- 斯安威斯坦
	SandyActive = false,
	SandySpeed = 80,
	SandyJump = 70,
	ShowSandyBtn = true,

	-- 车辆加速
	VehMax = 300,
	VehAccel = 10,
	VehDecel = 1,
	UseInertia = true,
	ShowVehUI = false,
	VehFwdKey = Enum.KeyCode.RightShift,
	VehBackKey = Enum.KeyCode.RightControl,

	-- 自动互动
	AutoInteract = false,
	InteractRange = 15,
	InteractRate = 20,
	InteractHoldTime = 0.05,

	-- 自定义代码执行器
	CustomRunning = false,
	CustomRate = 40,
	CustomThreads = 4,
	CustomCode = 'game:GetService("ReplicatedStorage"):WaitForChild("Progression"):WaitForChild("Click"):FireServer()'
}

-- ================= 按键捕获状态 =================
local capturingTarget = nil -- "fwd" / "back" / nil
local fwdBindBtn, backBindBtn -- 保存按钮对象用于更新文字

-- 捕获时的屏幕提示层
local captureGui = Instance.new("ScreenGui")
captureGui.Name = "KeyCaptureHudGui"
captureGui.ResetOnSpawn = false
captureGui.DisplayOrder = 2147483647
captureGui.Enabled = false
captureGui.Parent = playerGui

local captureFrame = Instance.new("Frame")
captureFrame.Size = UDim2.new(0, 340, 0, 64)
captureFrame.Position = UDim2.new(0.5, -170, 0.12, 0)
captureFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
captureFrame.BackgroundTransparency = 0.1
captureFrame.Parent = captureGui
Instance.new("UICorner", captureFrame).CornerRadius = UDim.new(0, 8)

local captureLabel = Instance.new("TextLabel")
captureLabel.Size = UDim2.new(1, -16, 1, -16)
captureLabel.Position = UDim2.new(0, 8, 0, 8)
captureLabel.BackgroundTransparency = 1
captureLabel.Text = ""
captureLabel.TextColor3 = Color3.fromRGB(255, 220, 80)
captureLabel.Font = Enum.Font.SourceSansBold
captureLabel.TextSize = 15
captureLabel.TextWrapped = true
captureLabel.Parent = captureFrame

local function refreshBindButtons()
	pcall(function()
		if fwdBindBtn then
			fwdBindBtn:SetTitle("⌨️ 前进加速按键（当前: " .. formatKeyName(Config.VehFwdKey) .. "）")
		end
	end)
	pcall(function()
		if backBindBtn then
			backBindBtn:SetTitle("⌨️ 后退加速按键（当前: " .. formatKeyName(Config.VehBackKey) .. "）")
		end
	end)
end

local function beginCapture(target)
	capturingTarget = target
	captureGui.Enabled = true
	local label = (target == "fwd") and "前进加速键" or "后退加速键"
	captureLabel.Text = "⌨️ 正在监听【" .. label .. "】\n请直接按任意键保存；按 退格/Delete/Esc 清除绑定"
	pcall(function()
		WindUI:Notify({
			Title = "请按下按键",
			Content = "正在设置" .. label .. "，按退格可清除",
			Duration = 4
		})
	end)
end

-- =====================================================================
-- 模块1：斯安威斯坦
-- =====================================================================
local sandyChar, sandyHum
local sandyOrigSpeed, sandyOrigJump
local sandyClones = {}
local sandySpawning = false
local sandyFlashGui, sandyShakeConn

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
sandySound.Name = "SandevistanSound"
sandySound.SoundId = "rbxassetid://130840290979991"
sandySound.Volume = 1
sandySound.Parent = Workspace

local function sandyFlash()
	if sandyFlashGui then sandyFlashGui:Destroy() end
	sandyFlashGui = Instance.new("ScreenGui")
	sandyFlashGui.Name = "SandevistanFlashGui"
	sandyFlashGui.IgnoreGuiInset = true
	sandyFlashGui.ResetOnSpawn = false
	sandyFlashGui.DisplayOrder = 2147483647
	sandyFlashGui.Parent = playerGui

	local f = Instance.new("Frame")
	f.Size = UDim2.new(1,0,1,0)
	f.BackgroundColor3 = Color3.new(1,1,1)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = 2147483647
	f.Parent = sandyFlashGui

	local t1 = TweenService:Create(f, TweenInfo.new(0.05), {BackgroundTransparency=0})
	t1:Play(); t1.Completed:Wait()
	local t2 = TweenService:Create(f, TweenInfo.new(0.3), {BackgroundTransparency=1})
	t2:Play(); t2.Completed:Wait()
	sandyFlashGui:Destroy()
end

local function sandyShake(dur, mag)
	if sandyShakeConn then sandyShakeConn:Disconnect() end
	local st = tick()
	sandyShakeConn = RunService.RenderStepped:Connect(function()
		if tick() - st > dur then
			sandyShakeConn:Disconnect(); sandyShakeConn = nil; return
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
	clone.PrimaryPart = clone:FindFirstChild("HumanoidRootPart") or root
	clone.Parent = workspace
	if clone.PrimaryPart then
		clone:SetPrimaryPartCFrame(root.CFrame * CFrame.new(0,1.5,0))
	end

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
		sandyOrigSpeed = sandyHum.WalkSpeed
		sandyOrigJump = sandyHum.JumpPower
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
		sandyHum.WalkSpeed = sandyOrigSpeed or 16
		sandyHum.JumpPower = sandyOrigJump or 50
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
		sandyHum.JumpPower = Config.SandyJump
	end
end)
if player.Character then
	sandyChar = player.Character
	sandyHum = sandyChar:WaitForChild("Humanoid")
end

-- 原版右下角“斯安”按钮
local sandyBtnGui = Instance.new("ScreenGui")
sandyBtnGui.Name = "SandyButtonGui"
sandyBtnGui.ResetOnSpawn = false
sandyBtnGui.IgnoreGuiInset = true
sandyBtnGui.DisplayOrder = 2147483646
sandyBtnGui.Enabled = Config.ShowSandyBtn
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
sandyBtn.Font = Enum.Font.SourceSansBold
sandyBtn.Parent = sandyBtnGui
Instance.new("UICorner", sandyBtn).CornerRadius = UDim.new(1,0)
sandyBtn.MouseButton1Click:Connect(sandyToggle)

-- =====================================================================
-- 模块2：车辆双向加速（常驻方块 + 惯性 + 按键捕获）
-- =====================================================================
local vehPart, vehSeat
local vehSpeed, vehBoosting, vehCoasting = 0, false, false
local vehDir, vehTargetDir, baseCarSpeed = 1, 1, 0
local vehActiveKey = nil

local function setupVeh()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	vehSeat = hum and hum.SeatPart
	if vehSeat and (vehSeat:IsA("VehicleSeat") or vehSeat.Name:lower():find("seat")) then
		if not vehPart or not vehPart.Parent then
			vehPart = Instance.new("Part")
			vehPart.Name = "MagicBooster"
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

-- 原版车辆小窗
local vehGui = Instance.new("ScreenGui")
vehGui.Name = "VehicleBoostGUI"
vehGui.ResetOnSpawn = false
vehGui.DisplayOrder = 2147483646
vehGui.Enabled = Config.ShowVehUI
vehGui.Parent = playerGui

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
vt.Font = Enum.Font.SourceSansBold
vt.TextSize = 15
vt.Parent = vf

local vbBack = Instance.new("TextButton")
vbBack.Size = UDim2.new(0.5,-14,0,36)
vbBack.Position = UDim2.new(0,10,1,-46)
vbBack.BackgroundColor3 = Color3.fromRGB(200,100,40)
vbBack.Text = "后退"
vbBack.TextColor3 = Color3.new(1,1,1)
vbBack.Font = Enum.Font.SourceSansBold
vbBack.Parent = vf
Instance.new("UICorner", vbBack).CornerRadius = UDim.new(0,6)

local vbFwd = Instance.new("TextButton")
vbFwd.Size = UDim2.new(0.5,-14,0,36)
vbFwd.Position = UDim2.new(0.5,4,1,-46)
vbFwd.BackgroundColor3 = Color3.fromRGB(40,160,40)
vbFwd.Text = "前进"
vbFwd.TextColor3 = Color3.new(1,1,1)
vbFwd.Font = Enum.Font.SourceSansBold
vbFwd.Parent = vf
Instance.new("UICorner", vbFwd).CornerRadius = UDim.new(0,6)

vbFwd.MouseButton1Down:Connect(function() startVeh(1) end)
vbFwd.MouseButton1Up:Connect(stopVeh)
vbFwd.MouseLeave:Connect(stopVeh)
vbBack.MouseButton1Down:Connect(function() startVeh(-1) end)
vbBack.MouseButton1Up:Connect(stopVeh)
vbBack.MouseLeave:Connect(stopVeh)

-- =====================================================================
-- 模块3：自动互动周围物体
-- =====================================================================
local interactTracked = {}

local function registerInteractObj(obj)
	if obj:IsA("ProximityPrompt") then
		interactTracked[obj] = "prompt"
	elseif obj:IsA("ClickDetector") then
		interactTracked[obj] = "click"
	end
end

local function scanInteractAll()
	table.clear(interactTracked)
	local okScan = pcall(function()
		for _, obj in ipairs(Workspace:GetDescendants()) do
			registerInteractObj(obj)
		end
	end)
	if not okScan then
		for _, obj in ipairs(Workspace:GetChildren()) do
			if obj:IsA("ProximityPrompt") then interactTracked[obj] = "prompt"
			elseif obj:IsA("ClickDetector") then interactTracked[obj] = "click" end
		end
	end
end

scanInteractAll()
Workspace.DescendantAdded:Connect(registerInteractObj)
Workspace.DescendantRemoving:Connect(function(obj)
	interactTracked[obj] = nil
end)

local function getInteractPart(obj, kind)
	local p = obj.Parent
	if not p then return nil end
	if kind == "prompt" then
		if p:IsA("Attachment") then p = p.Parent end
		if p and p:IsA("BasePart") then return p end
	elseif kind == "click" then
		if p:IsA("BasePart") then return p end
		if p:IsA("Model") then
			return p.PrimaryPart or p:FindFirstChildWhichIsA("BasePart")
		end
	end
	return nil
end

local function firePrompt(prompt)
	if not prompt or not prompt.Parent or prompt.Enabled == false then return end
	pcall(function()
		prompt.HoldDuration = math.clamp(Config.InteractHoldTime, 0, 1)
	end)

	if fireproximityprompt then
		pcall(fireproximityprompt, prompt)
	else
		pcall(function()
			prompt:InputHoldBegin()
			task.wait(math.clamp(Config.InteractHoldTime, 0, 1))
			prompt:InputHoldEnd()
		end)
	end
end

local function fireClickDetector(detector)
	if not detector or not detector.Parent then return end
	if fireclickdetector then
		pcall(fireclickdetector, detector)
	end
end

local interactRR = 0

task.spawn(function()
	while true do
		if Config.AutoInteract then
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local nearby = {}
				local myPos = hrp.Position
				local range = math.clamp(Config.InteractRange, 1, 200)

				for obj, kind in pairs(interactTracked) do
					if obj.Parent then
						if kind == "prompt" and obj.Enabled == false then
							continue
						end
						local part = getInteractPart(obj, kind)
						if part and part ~= hrp then
							local dist = (part.Position - myPos).Magnitude
							if dist <= range then
								table.insert(nearby, {obj = obj, kind = kind, dist = dist})
							end
						end
					else
						interactTracked[obj] = nil
					end
				end

				table.sort(nearby, function(a, b) return a.dist < b.dist end)

				if #nearby > 0 then
					interactRR = interactRR % #nearby + 1
					local target = nearby[interactRR]
					if target.kind == "prompt" then
						firePrompt(target.obj)
					elseif target.kind == "click" then
						fireClickDetector(target.obj)
					end
				end
			end
		end
		local rate = math.clamp(Config.InteractRate, 1, 200)
		task.wait(1 / rate)
	end
end)

-- =====================================================================
-- 模块4：自定义代码循环执行器
-- =====================================================================
local customGen = 0

local function startCustomCode()
	if Config.CustomRunning then return end
	local code = Config.CustomCode or ""
	if code:gsub("%s", "") == "" then
		pcall(function()
			WindUI:Notify({Title="提示", Content="请先编辑并填写要执行的代码", Duration=4})
		end)
		return
	end

	local func, err = loadstring(code)
	if not func then
		pcall(function()
			WindUI:Notify({Title="代码语法错误", Content=tostring(err), Duration=5})
		end)
		return
	end

	Config.CustomRunning = true
	customGen += 1
	local myGen = customGen

	local rate = math.max(1, tonumber(Config.CustomRate) or 40)
	local threads = math.max(1, math.floor(tonumber(Config.CustomThreads) or 4))
	local waitTime = threads / rate

	for _ = 1, threads do
		task.spawn(function()
			while Config.CustomRunning and customGen == myGen do
				pcall(func)
				task.wait(waitTime)
			end
		end)
	end
end

local function stopCustomCode()
	Config.CustomRunning = false
	customGen += 1
end

getgenv().AllInOne_Cleanup = function()
	Config.AutoInteract = false
	Config.CustomRunning = false
	sandySpawning = false
	capturingTarget = nil
	customGen = customGen + 1
end

-- 多行代码编辑窗口
local editorGui = Instance.new("ScreenGui")
editorGui.Name = "CustomCodeEditorGui"
editorGui.ResetOnSpawn = false
editorGui.DisplayOrder = 2147483647
editorGui.Enabled = false
editorGui.Parent = playerGui

local editorFrame = Instance.new("Frame")
editorFrame.Size = UDim2.new(0, 520, 0, 340)
editorFrame.Position = UDim2.new(0.5, -260, 0.5, -170)
editorFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
editorFrame.BackgroundTransparency = 0.05
editorFrame.Active = true
editorFrame.Draggable = true
editorFrame.Parent = editorGui
Instance.new("UICorner", editorFrame).CornerRadius = UDim.new(0, 10)

local editorTitle = Instance.new("TextLabel")
editorTitle.Size = UDim2.new(1, -20, 0, 28)
editorTitle.Position = UDim2.new(0, 10, 0, 4)
editorTitle.BackgroundTransparency = 1
editorTitle.Text = "📝 编辑自定义执行代码（只填单次代码，不要写while循环）"
editorTitle.TextColor3 = Color3.new(1,1,1)
editorTitle.Font = Enum.Font.SourceSansBold
editorTitle.TextSize = 14
editorTitle.TextXAlignment = Enum.TextXAlignment.Left
editorTitle.Parent = editorFrame

local codeBox = Instance.new("TextBox")
codeBox.Size = UDim2.new(1, -20, 1, -90)
codeBox.Position = UDim2.new(0, 10, 0, 36)
codeBox.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
codeBox.TextColor3 = Color3.new(1,1,1)
codeBox.Font = Enum.Font.Code
codeBox.TextSize = 13
codeBox.TextWrapped = true
codeBox.MultiLine = true
codeBox.ClearTextOnFocus = false
codeBox.Text = Config.CustomCode
codeBox.Parent = editorFrame
Instance.new("UICorner", codeBox).CornerRadius = UDim.new(0, 6)

local saveBtn = Instance.new("TextButton")
saveBtn.Size = UDim2.new(0, 120, 0, 34)
saveBtn.Position = UDim2.new(1, -260, 1, -44)
saveBtn.BackgroundColor3 = Color3.fromRGB(40, 150, 80)
saveBtn.Text = "保存代码"
saveBtn.TextColor3 = Color3.new(1,1,1)
saveBtn.Font = Enum.Font.SourceSansBold
saveBtn.Parent = editorFrame
Instance.new("UICorner", saveBtn).CornerRadius = UDim.new(0, 6)

local cancelBtn = Instance.new("TextButton")
cancelBtn.Size = UDim2.new(0, 120, 0, 34)
cancelBtn.Position = UDim2.new(1, -130, 1, -44)
cancelBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 60)
cancelBtn.Text = "关闭"
cancelBtn.TextColor3 = Color3.new(1,1,1)
cancelBtn.Font = Enum.Font.SourceSansBold
cancelBtn.Parent = editorFrame
Instance.new("UICorner", cancelBtn).CornerRadius = UDim.new(0, 6)

saveBtn.MouseButton1Click:Connect(function()
	Config.CustomCode = codeBox.Text
	editorGui.Enabled = false
	pcall(function()
		WindUI:Notify({Title="已保存", Content="自定义代码已更新", Duration=3})
	end)
end)

cancelBtn.MouseButton1Click:Connect(function()
	codeBox.Text = Config.CustomCode
	editorGui.Enabled = false
end)

-- =====================================================================
-- 模块5：退出与重生
-- =====================================================================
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

-- =====================================================================
-- 创建 WindUI 主界面
-- =====================================================================
local Window = WindUI:CreateWindow({
	Title = "⚡ 多功能总控台",
	Icon = "sliders",
	Author = "AI整合",
	Folder = "AllInOnePanel",
	Size = UDim2.fromOffset(480, 360),
	ToggleKey = Enum.KeyCode.RightAlt,
	Theme = "Dark",
	Transparent = true,
})

-- 标签1：斯安威斯坦
local SandyTab = Window:Tab({ Title = "斯安威斯坦", Icon = "zap" })
SandyTab:Button({
	Title = "⚡ 开启 / 关闭 斯安威斯坦",
	Desc = "也可按 F 键切换",
	Icon = "play",
	Variant = "Primary",
	Callback = sandyToggle,
})
SandyTab:Input({
	Title = "移动速度 (WalkSpeed)",
	Desc = "开启时的移动速度，默认80",
	Value = tostring(Config.SandySpeed),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0 then
			Config.SandySpeed = n
			if Config.SandyActive and sandyHum then sandyHum.WalkSpeed = n end
		end
	end,
})
SandyTab:Input({
	Title = "跳跃力 (JumpPower)",
	Desc = "开启时的跳跃力，默认70",
	Value = tostring(Config.SandyJump),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0 then
			Config.SandyJump = n
			if Config.SandyActive and sandyHum then sandyHum.JumpPower = n end
		end
	end,
})
SandyTab:Toggle({
	Title = "显示右下角“斯安”悬浮按钮",
	Desc = "关闭后隐藏原版Sandy按钮，仅用面板/F键控制",
	Value = Config.ShowSandyBtn,
	Callback = function(state)
		Config.ShowSandyBtn = state
		sandyBtnGui.Enabled = state
	end,
})

-- 标签2：车辆加速
local VehicleTab = Window:Tab({ Title = "车辆加速", Icon = "car" })
VehicleTab:Input({
	Title = "最大速度",
	Desc = "建议100~1000",
	Value = tostring(Config.VehMax),
	Callback = function(text)
		local n = tonumber(text)
		if n then Config.VehMax = n end
	end,
})
VehicleTab:Input({
	Title = "每帧加速",
	Desc = "推背感强弱，建议5~30",
	Value = tostring(Config.VehAccel),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0.1 then Config.VehAccel = n end
	end,
})
VehicleTab:Input({
	Title = "惯性减速/帧",
	Desc = "松手后每帧降多少速度，越小滑行越远",
	Value = tostring(Config.VehDecel),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0 then Config.VehDecel = n end
	end,
})
VehicleTab:Toggle({
	Title = "惯性滑行开关",
	Desc = "关闭后松手直接交还游戏物理",
	Value = Config.UseInertia,
	Callback = function(state)
		Config.UseInertia = state
	end,
})
VehicleTab:Toggle({
	Title = "显示原版车辆小窗（前进/后退）",
	Desc = "也可以通过自定义按键控制",
	Value = Config.ShowVehUI,
	Callback = function(state)
		Config.ShowVehUI = state
		vehGui.Enabled = state
	end,
})

fwdBindBtn = VehicleTab:Button({
	Title = "⌨️ 前进加速按键（当前: " .. formatKeyName(Config.VehFwdKey) .. "）",
	Desc = "点击后直接按任意键保存；按退格(Backspace)清除绑定",
	Icon = "keyboard",
	Callback = function()
		beginCapture("fwd")
	end,
})

backBindBtn = VehicleTab:Button({
	Title = "⌨️ 后退加速按键（当前: " .. formatKeyName(Config.VehBackKey) .. "）",
	Desc = "点击后直接按任意键保存；按退格(Backspace)清除绑定",
	Icon = "keyboard",
	Callback = function()
		beginCapture("back")
	end,
})

-- 标签3：自动互动
local InteractTab = Window:Tab({ Title = "自动互动", Icon = "mouse-pointer-click" })
InteractTab:Toggle({
	Title = "自动互动开关",
	Desc = "自动触发附近 ProximityPrompt / ClickDetector",
	Value = Config.AutoInteract,
	Callback = function(state)
		Config.AutoInteract = state
	end,
})
InteractTab:Input({
	Title = "互动范围（格）",
	Desc = "建议5~50",
	Value = tostring(Config.InteractRange),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0 then Config.InteractRange = math.clamp(n, 1, 200) end
	end,
})
InteractTab:Input({
	Title = "每秒互动次数",
	Desc = "建议5~50，太高可能被限流",
	Value = tostring(Config.InteractRate),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0 then Config.InteractRate = math.clamp(n, 1, 200) end
	end,
})
InteractTab:Input({
	Title = "互动速度（长按秒数）",
	Desc = "越小越快，0为瞬发（建议 0 ~ 0.5）",
	Value = tostring(Config.InteractHoldTime),
	Callback = function(text)
		local n = tonumber(text)
		if n and n >= 0 then
			Config.InteractHoldTime = math.clamp(n, 0, 1)
		end
	end,
})
InteractTab:Button({
	Title = "🔄 重新扫描周围物体",
	Desc = "地图动态加载后可点一下",
	Icon = "refresh-cw",
	Callback = function()
		scanInteractAll()
		pcall(function()
			WindUI:Notify({Title="扫描完成", Content="已重新记录可互动物体", Duration=3})
		end)
	end,
})

-- 标签4：自定义代码循环
local CustomTab = Window:Tab({ Title = "自定义循环", Icon = "terminal" })
CustomTab:Button({
	Title = "📝 编辑要循环执行的代码",
	Desc = "点击打开多行编辑框（只填单次代码，不要写while循环）",
	Icon = "edit",
	Callback = function()
		codeBox.Text = Config.CustomCode
		editorGui.Enabled = true
	end,
})
CustomTab:Input({
	Title = "每秒执行总次数",
	Desc = "例如40次/秒，配合4线程等于每线程0.1秒一次",
	Value = tostring(Config.CustomRate),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0 then Config.CustomRate = math.clamp(n, 1, 2000) end
	end,
})
CustomTab:Input({
	Title = "线程数",
	Desc = "同时运行的协程数量，建议1~8",
	Value = tostring(Config.CustomThreads),
	Callback = function(text)
		local n = tonumber(text)
		if n and n > 0 then Config.CustomThreads = math.clamp(math.floor(n), 1, 16) end
	end,
})
CustomTab:Toggle({
	Title = "自动执行自定义代码",
	Desc = "开启后按设定次数与线程循环执行",
	Value = Config.CustomRunning,
	Callback = function(state)
		if state then startCustomCode() else stopCustomCode() end
	end,
})
CustomTab:Button({
	Title = "⏹ 强制停止自定义代码",
	Icon = "square",
	Callback = function() stopCustomCode() end,
})

-- 标签5：退出/重生
local ExitTab = Window:Tab({ Title = "退出/重生", Icon = "power" })
ExitTab:Button({
	Title = "🚪 退出游戏",
	Desc = "立即踢出当前服务器",
	Icon = "log-out",
	Variant = "Primary",
	Callback = kickSelf,
})
ExitTab:Button({
	Title = "🔄 重生（死亡法）",
	Desc = "血量归零+断开关节",
	Icon = "skull",
	Callback = rebirthDeath,
})
ExitTab:Button({
	Title = "🕳️ 重生（坠落法）",
	Desc = "传送到地图销毁线以下",
	Icon = "arrow-down-circle",
	Callback = rebirthVoid,
})
ExitTab:Button({
	Title = "💥 强制双重重生",
	Desc = "两种方法依次执行",
	Icon = "zap",
	Variant = "Primary",
	Callback = rebirthBoth,
})

-- =====================================================================
-- 顶部悬浮⚡球
-- =====================================================================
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
	pcall(function()
		if Window.Toggle then Window:Toggle() end
	end)
end)

-- =====================================================================
-- 按键捕获 + 快捷键监听
-- =====================================================================
UserInputService.InputBegan:Connect(function(input, gp)
	-- 1. 如果正在捕获按键，优先处理
	if capturingTarget then
		if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
			local kc = input.KeyCode
			local label = (capturingTarget == "fwd") and "前进加速键" or "后退加速键"

			-- 退格 / Delete / Esc：清除当前绑定，提示重新选
			if kc == Enum.KeyCode.Backspace or kc == Enum.KeyCode.Delete or kc == Enum.KeyCode.Escape then
				if capturingTarget == "fwd" then
					Config.VehFwdKey = nil
				else
					Config.VehBackKey = nil
				end
				capturingTarget = nil
				captureGui.Enabled = false
				refreshBindButtons()
				pcall(function()
					WindUI:Notify({
						Title = "已清除按键",
						Content = label .. " 绑定已删除，请重新点击按钮选择",
						Duration = 4
					})
				end)
				return
			end

			-- 正常保存按键
			if capturingTarget == "fwd" then
				Config.VehFwdKey = kc
			else
				Config.VehBackKey = kc
			end
			capturingTarget = nil
			captureGui.Enabled = false
			refreshBindButtons()
			pcall(function()
				WindUI:Notify({
					Title = "绑定成功",
					Content = label .. " 已设置为: " .. formatKeyName(kc),
					Duration = 3
				})
			end)
		end
		return
	end

	-- 2. 正常快捷键触发
	if gp then return end

	if input.KeyCode == Enum.KeyCode.F then
		sandyToggle()
	end

	if Config.VehFwdKey and input.KeyCode == Config.VehFwdKey then
		vehActiveKey = input.KeyCode
		startVeh(1)
	elseif Config.VehBackKey and input.KeyCode == Config.VehBackKey then
		vehActiveKey = input.KeyCode
		startVeh(-1)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if capturingTarget then return end
	if not vehActiveKey then return end

	if input.KeyCode == Config.VehFwdKey
		or input.KeyCode == Config.VehBackKey
		or input.KeyCode == vehActiveKey
	then
		vehActiveKey = nil
		stopVeh()
	end
end)

pcall(function()
	WindUI:Notify({
		Title = "多功能总控台已加载",
		Content = "点顶部⚡球或按右Alt打开；车辆按键请在车辆加速页点击按钮后直接按键绑定",
		Duration = 6,
	})
end)