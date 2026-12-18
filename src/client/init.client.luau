--!strict
-- Zombies mode client: HUD, point popups, banners, sprint and melee input.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer
local stateFolder = ReplicatedStorage:WaitForChild("ZombiesState")
local remotes = ReplicatedStorage:WaitForChild("ZombiesRemotes")

local BLOOD = Color3.fromRGB(170, 20, 20)
local CREAM = Color3.fromRGB(240, 232, 210)

---------------------------------------------------------------- HUD

local gui = Instance.new("ScreenGui")
gui.Name = "ZombiesHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = CREAM
	l.TextStrokeTransparency = 0.4
	l.Font = Enum.Font.SpecialElite
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = gui
	return l
end

-- Round number, bottom-left, in blood red.
local roundLabel = label({
	Name = "Round",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 28, 1, -20),
	Size = UDim2.fromOffset(220, 110),
	Font = Enum.Font.Creepster,
	TextColor3 = BLOOD,
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
})

local statusLabel = label({
	Name = "Status",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 32, 1, -130),
	Size = UDim2.fromOffset(320, 26),
	TextSize = 20,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
})

-- Scoreboard: one row per player, bottom-right above the ammo.
local scoreFrame = Instance.new("Frame")
scoreFrame.Name = "Scores"
scoreFrame.AnchorPoint = Vector2.new(1, 1)
scoreFrame.Position = UDim2.new(1, -28, 1, -190)
scoreFrame.Size = UDim2.fromOffset(260, 140)
scoreFrame.BackgroundTransparency = 1
scoreFrame.Parent = gui
local scoreLayout = Instance.new("UIListLayout")
scoreLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
scoreLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
scoreLayout.SortOrder = Enum.SortOrder.LayoutOrder
scoreLayout.Padding = UDim.new(0, 2)
scoreLayout.Parent = scoreFrame

local ammoLabel = label({
	Name = "Ammo",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -28, 1, -110),
	Size = UDim2.fromOffset(300, 50),
	TextSize = 40,
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "",
})
local weaponLabel = label({
	Name = "WeaponName",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -28, 1, -160),
	Size = UDim2.fromOffset(300, 22),
	TextSize = 18,
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "",
})

local bannerLabel = label({
	Name = "Banner",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0.16, 0),
	Size = UDim2.new(0.8, 0, 0, 120),
	TextSize = 44,
	TextWrapped = true,
	TextTransparency = 1,
	TextStrokeTransparency = 1,
	Text = "",
})

local downedOverlay = Instance.new("Frame")
downedOverlay.Name = "Downed"
downedOverlay.Size = UDim2.fromScale(1, 1)
downedOverlay.BackgroundColor3 = Color3.fromRGB(90, 0, 0)
downedOverlay.BackgroundTransparency = 0.6
downedOverlay.Visible = false
downedOverlay.ZIndex = 0
downedOverlay.Parent = gui
local downedText = Instance.new("TextLabel")
downedText.BackgroundTransparency = 1
downedText.AnchorPoint = Vector2.new(0.5, 0.5)
downedText.Position = UDim2.fromScale(0.5, 0.62)
downedText.Size = UDim2.fromOffset(600, 60)
downedText.Font = Enum.Font.SpecialElite
downedText.TextSize = 28
downedText.TextColor3 = CREAM
downedText.TextStrokeTransparency = 0.3
downedText.Parent = downedOverlay

---------------------------------------------------------------- Scoreboard

local rows: { [Player]: TextLabel } = {}

local function refreshRow(p: Player)
	local row = rows[p]
	if not row then
		return
	end
	local pts = (p:GetAttribute("Points") :: number?) or 0
	row.Text = p.DisplayName .. "   " .. tostring(pts)
	row.LayoutOrder = if p == player then 1000 else 0
	row.TextColor3 = if p:GetAttribute("Downed") then BLOOD else CREAM
end

local function addRow(p: Player)
	local row = Instance.new("TextLabel")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(260, if p == player then 34 else 24)
	row.Font = Enum.Font.SpecialElite
	row.TextSize = if p == player then 30 else 20
	row.TextXAlignment = Enum.TextXAlignment.Right
	row.TextStrokeTransparency = 0.4
	row.Parent = scoreFrame
	rows[p] = row
	refreshRow(p)
	p:GetAttributeChangedSignal("Points"):Connect(function()
		refreshRow(p)
	end)
	p:GetAttributeChangedSignal("Downed"):Connect(function()
		refreshRow(p)
	end)
end

Players.PlayerAdded:Connect(addRow)
Players.PlayerRemoving:Connect(function(p)
	if rows[p] then
		rows[p]:Destroy()
		rows[p] = nil
	end
end)
for _, p in Players:GetPlayers() do
	addRow(p)
end

---------------------------------------------------------------- Point popups

(remotes:WaitForChild("PointsPopup") :: RemoteEvent).OnClientEvent:Connect(function(amount: number)
	local row = rows[player]
	if not row then
		return
	end
	local pop = Instance.new("TextLabel")
	pop.BackgroundTransparency = 1
	pop.Font = Enum.Font.SpecialElite
	pop.TextSize = 24
	pop.TextStrokeTransparency = 0.4
	pop.Text = if amount >= 0 then "+" .. amount else tostring(amount)
	pop.TextColor3 = if amount >= 0 then Color3.fromRGB(255, 215, 90) else BLOOD
	pop.AnchorPoint = Vector2.new(1, 1)
	local base = row.AbsolutePosition
	pop.Position = UDim2.fromOffset(base.X - 10 + math.random(-20, 20), base.Y + 50)
	pop.Size = UDim2.fromOffset(80, 30)
	pop.Parent = gui
	local tween = TweenService:Create(pop, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = pop.Position - UDim2.fromOffset(40 + math.random(0, 40), 50),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	tween:Play()
	tween.Completed:Once(function()
		pop:Destroy()
	end)
end)

---------------------------------------------------------------- Banners

local bannerToken = 0
(remotes:WaitForChild("Banner") :: RemoteEvent).OnClientEvent:Connect(function(text: string, seconds: number)
	bannerToken += 1
	local token = bannerToken
	bannerLabel.Text = text
	bannerLabel.TextColor3 = if string.find(text, "ROUND") or string.find(text, "GAME OVER") then BLOOD else CREAM
	bannerLabel.Font = if string.find(text, "ROUND") or string.find(text, "GAME OVER")
		then Enum.Font.Creepster
		else Enum.Font.SpecialElite
	bannerLabel.TextSize = if bannerLabel.Font == Enum.Font.Creepster then 72 else 34
	TweenService:Create(bannerLabel, TweenInfo.new(0.3), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	task.delay(seconds, function()
		if token == bannerToken then
			TweenService:Create(bannerLabel, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end)

---------------------------------------------------------------- Round / status / ammo / downed

local function refreshRound()
	local round = (stateFolder:GetAttribute("Round") :: number?) or 0
	roundLabel.Text = if round > 0 then tostring(round) else ""
end
stateFolder:GetAttributeChangedSignal("Round"):Connect(refreshRound)
refreshRound()

RunService.RenderStepped:Connect(function()
	-- Status line
	local phase = stateFolder:GetAttribute("Phase")
	local countdown = (stateFolder:GetAttribute("Countdown") :: number?) or 0
	if phase == "Intermission" and countdown > 0 then
		statusLabel.Text = "Next round in " .. countdown
	elseif phase == "Round" then
		statusLabel.Text = "Zombies left: " .. tostring((stateFolder:GetAttribute("ZombiesLeft") :: number?) or 0)
	elseif phase == "Waiting" then
		statusLabel.Text = "Waiting for players..."
	else
		statusLabel.Text = ""
	end

	-- Ammo of the equipped gun
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if tool and tool:GetAttribute("WeaponName") then
		local ammo = (tool:GetAttribute("_ammo") :: number?) or 0
		local reserve = (tool:GetAttribute("_reserve") :: number?) or 0
		ammoLabel.Text = tostring(ammo) .. " / " .. tostring(reserve)
		ammoLabel.TextColor3 = if ammo == 0 then BLOOD else CREAM
		weaponLabel.Text = string.upper(tool.Name)
	else
		ammoLabel.Text = ""
		weaponLabel.Text = ""
	end

	-- Downed overlay with bleed-out timer
	local downed = player:GetAttribute("Downed") == true
	downedOverlay.Visible = downed
	if downed then
		local at = player:GetAttribute("BleedOutAt") :: number?
		if at then
			local left = math.max(0, math.ceil(at - Workspace:GetServerTimeNow()))
			downedText.Text = "YOU ARE DOWN - a teammate can revive you (" .. left .. "s)"
		else
			downedText.Text = "YOU ARE DOWN"
		end
	end
end)

-- Never show our own revive prompt to ourselves.
local function hideOwnRevivePrompt(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	root.ChildAdded:Connect(function(child)
		if child:IsA("ProximityPrompt") and child.Name == "RevivePrompt" then
			child.Enabled = false
		end
	end)
end
player.CharacterAdded:Connect(hideOwnRevivePrompt)
if player.Character then
	task.spawn(hideOwnRevivePrompt, player.Character)
end

---------------------------------------------------------------- Input (Input Action System)

local context = Instance.new("InputContext")
context.Name = "ZombiesContext"

local function makeAction(name: string, keyCode: Enum.KeyCode, gamepad: Enum.KeyCode): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	local kb = Instance.new("InputBinding")
	kb.Name = "Keyboard"
	kb.KeyCode = keyCode
	kb.Parent = action
	local pad = Instance.new("InputBinding")
	pad.Name = "Gamepad"
	pad.KeyCode = gamepad
	pad.Parent = action
	action.Parent = context
	return action
end

local sprintAction = makeAction("Sprint", Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
local meleeAction = makeAction("Melee", Enum.KeyCode.V, Enum.KeyCode.ButtonR3)
context.Parent = player:WaitForChild("PlayerScripts")

local sprinting = false
local function applySpeed()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or player:GetAttribute("Downed") then
		return
	end
	humanoid.WalkSpeed = if sprinting then Config.Player.SprintSpeed else Config.Player.WalkSpeed
end
sprintAction.Pressed:Connect(function()
	sprinting = true
	applySpeed()
end)
sprintAction.Released:Connect(function()
	sprinting = false
	applySpeed()
end)

local meleeRemote = remotes:WaitForChild("Melee") :: RemoteEvent
meleeAction.Pressed:Connect(function()
	meleeRemote:FireServer()
end)

---------------------------------------------------------------- Zombie hit effects

local Debris = game:GetService("Debris")

local HEAD_COLOR = Color3.fromRGB(255, 220, 80)
local HIT_COLOR = Color3.fromRGB(235, 40, 40)

-- Red flash on the zombie that got hit.
local function flash(zombie: Model)
	local existing = zombie:FindFirstChild("HitFlash") :: Highlight?
	local highlight = existing or Instance.new("Highlight")
	highlight.Name = "HitFlash"
	highlight.FillColor = HIT_COLOR
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillTransparency = 0.35
	highlight.Adornee = zombie
	highlight.Parent = zombie
	TweenService:Create(highlight, TweenInfo.new(0.25), { FillTransparency = 1 }):Play()
end

-- A little burst of red bits where the bullet landed.
local function blood(position: Vector3, amount: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(150, 0, 0), Color3.fromRGB(70, 0, 0))
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
	emitter.Transparency = NumberSequence.new(0, 1)
	emitter.Lifetime = NumberRange.new(0.25, 0.5)
	emitter.Speed = NumberRange.new(6, 14)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -40, 0)
	emitter.LightInfluence = 1
	emitter.Enabled = false
	emitter.Parent = anchor
	anchor.Parent = Workspace
	emitter:Emit(amount)
	Debris:AddItem(anchor, 1)
end

-- Floating damage number (only for your own hits).
local function damageNumber(position: Vector3, damage: number, region: string, killed: boolean)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position + Vector3.new(math.random(-10, 10) / 10, 0.5, math.random(-10, 10) / 10)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(120, 40)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = 200
	billboard.Parent = anchor
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.SpecialElite
	text.TextScaled = true
	text.TextStrokeTransparency = 0.2
	text.TextColor3 = if region == "Head" then HEAD_COLOR else HIT_COLOR
	text.Text = tostring(damage) .. (if killed then "!" else "")
	text.Parent = billboard
	local scale = Instance.new("UIScale")
	scale.Scale = if killed or region == "Head" then 1.4 else 1
	scale.Parent = text
	anchor.Parent = Workspace
	TweenService:Create(anchor, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = anchor.Position + Vector3.new(0, 2.5, 0),
	}):Play()
	TweenService:Create(text, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(anchor, 0.85)
end

(remotes:WaitForChild("ZombieHit") :: RemoteEvent).OnClientEvent:Connect(
	function(zombie: Model?, position: Vector3, damage: number, region: string, killed: boolean, shooterUserId: number)
		if zombie and zombie.Parent then
			flash(zombie)
		end
		blood(position, if killed then 18 else 7)
		if shooterUserId == player.UserId then
			damageNumber(position, damage, region, killed)
		end
	end
)

---------------------------------------------------------------- Knife swing + controls hint

local swingKnifeOnScreen: () -> ()

local SLASH_ANIM = "rbxassetid://522635514" -- default R15 tool slash
local slashTrack: AnimationTrack? = nil
local lastSwing = 0

local function loadSlash(character: Model)
	slashTrack = nil
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local animator = humanoid and humanoid:WaitForChild("Animator", 10) :: Animator?
	if not animator then
		return
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = SLASH_ANIM
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(anim)
	end)
	if ok and track then
		track.Priority = Enum.AnimationPriority.Action
		slashTrack = track
	end
end
player.CharacterAdded:Connect(loadSlash)
if player.Character then
	task.spawn(loadSlash, player.Character)
end

-- First-person knife: a simple blade that sweeps across the screen in front of the camera.
local function buildKnife(): Model
	local knife = Instance.new("Model")
	knife.Name = "FirstPersonKnife"
	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p:SetAttribute("Offset", offset)
		p.Parent = knife
		return p
	end
	piece("Handle", Vector3.new(0.14, 0.14, 0.55), CFrame.new(0, 0, 0.3), Color3.fromRGB(45, 32, 24), Enum.Material.Wood)
	piece("Guard", Vector3.new(0.32, 0.06, 0.06), CFrame.new(0, 0, 0.02), Color3.fromRGB(80, 80, 85), Enum.Material.Metal)
	piece("Blade", Vector3.new(0.05, 0.13, 0.85), CFrame.new(0, 0.01, -0.42), Color3.fromRGB(205, 210, 215), Enum.Material.Metal)
	return knife
end

local knifeModel: Model? = nil
local knifeSwingToken = 0

swingKnifeOnScreen = function()
	knifeSwingToken += 1
	local token = knifeSwingToken
	local camera = Workspace.CurrentCamera
	if not knifeModel then
		knifeModel = buildKnife()
	end
	local knife = knifeModel :: Model
	knife.Parent = camera
	local duration = 0.28
	local start = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - start) / duration, 0, 1)
		if token ~= knifeSwingToken or t >= 1 then
			conn:Disconnect()
			if token == knifeSwingToken then
				knife.Parent = nil
			end
			return
		end
		-- Sweep from upper right to lower left, blade pointing forward.
		local eased = 1 - (1 - t) ^ 3
		local hand = camera.CFrame
			* CFrame.new(1.1 - 2.0 * eased, 0.35 - 0.9 * eased, -1.8)
			* CFrame.Angles(math.rad(-20 + 30 * eased), math.rad(25 - 70 * eased), math.rad(-60 + 40 * eased))
		for _, part in knife:GetChildren() do
			if part:IsA("BasePart") then
				part.CFrame = hand * ((part:GetAttribute("Offset") :: CFrame?) or CFrame.identity)
			end
		end
	end)
end

meleeAction.Pressed:Connect(function()
	local now = os.clock()
	if now - lastSwing < Config.Player.MeleeCooldown or player:GetAttribute("Downed") then
		return
	end
	lastSwing = now
	if slashTrack then
		slashTrack:Play(0.05)
		slashTrack:AdjustSpeed(1.5)
	end
	swingKnifeOnScreen()
end)

label({
	Name = "ControlsHint",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(520, 22),
	TextSize = 16,
	TextTransparency = 0.25,
	Text = "[V] Knife     [Shift] Sprint     [R] Reload     [E] Buy / Rebuild",
})

---------------------------------------------------------------- Debug panel (F2)

require(script:WaitForChild("DebugPanel")).start(gui)
require(script:WaitForChild("ZombieHealthBars")).start()
