--!strict
-- Placeholder zombies: an R15 rig with zombie colors, pathfinding chase, board tearing and melee.

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local BarrierService = require(script.Parent.BarrierService)
local MapService = require(script.Parent.MapService)
local PlayerService = require(script.Parent.PlayerService)

local ZombieService = {}

local ZOMBIE_TAG = "Zombie"
-- Roblox-made zombie animation pack clips (placeholder animations).
local ANIMS: { [string]: string } = {
	Idle = "rbxassetid://616158929",
	Walk = "rbxassetid://616168032",
	Run = "rbxassetid://616163682",
	-- Default R15 "tool slash" clip, used as the claw swing.
	Attack = "rbxassetid://522635514",
}
local CORPSE_FADE = 1

local template: Model? = nil
local zombiesFolder: Folder
local alive = 0
local animTracks: { [Model]: { [string]: AnimationTrack } } = {}

-- Callbacks set by the game loop.
ZombieService.onKilled = nil :: ((Model) -> ())?
ZombieService.onDespawned = nil :: ((Model) -> ())? -- removed without a kill (stuck / fell) -> requeue

local function buildTemplate(): Model
	local desc = Instance.new("HumanoidDescription")
	local skin = Color3.fromRGB(118, 138, 96)
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = Color3.fromRGB(70, 62, 55) -- grimy coat
	desc.LeftLegColor = Color3.fromRGB(45, 42, 40)
	desc.RightLegColor = Color3.fromRGB(45, 42, 40)

	local model = Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
	model.Name = "Zombie"
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false -- we ragdoll them ourselves
	humanoid.RequiresNeck = true
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Zombies"
		end
	end
	-- Glowing eyes so they read in the dark.
	local head = model:FindFirstChild("Head") :: BasePart?
	if head then
		local face = head:FindFirstChildOfClass("Decal")
		if face then
			face:Destroy()
		end
		for _, x in { -0.18, 0.18 } do
			local eye = Instance.new("Part")
			eye.Name = "Eye"
			eye.Shape = Enum.PartType.Ball
			eye.Size = Vector3.new(0.18, 0.18, 0.18)
			eye.Material = Enum.Material.Neon
			eye.Color = Color3.fromRGB(255, 170, 40)
			eye.CanCollide = false
			eye.CanQuery = false
			eye.Massless = true
			eye.CFrame = head.CFrame * CFrame.new(x, 0.1, -0.55)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = head
			weld.Part1 = eye
			weld.Parent = eye
			eye.CollisionGroup = "Zombies"
			eye.Parent = model
		end
	end
	model.Parent = ServerStorage
	return model
end

function ZombieService.aliveCount(): number
	return alive
end

local function rootOf(model: Model): BasePart?
	return model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function nearestTarget(from: Vector3): (Player?, BasePart?)
	local best: Player?, bestRoot: BasePart? = nil, nil
	local bestDist = math.huge
	for _, player in PlayerService.standingPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local d = (root.Position - from).Magnitude
			if d < bestDist then
				best, bestRoot, bestDist = player, root, d
			end
		end
	end
	return best, bestRoot
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

local function hasClearLine(from: Vector3, to: Vector3): boolean
	local exclude: { Instance } = { zombiesFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	losParams.FilterDescendantsInstances = exclude
	return workspace:Raycast(from, to - from, losParams) == nil
end

local function loadAnimations(humanoid: Humanoid): { [string]: AnimationTrack }
	local animator: Animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local tracks: { [string]: AnimationTrack } = {}
	for name, id in ANIMS do
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(anim)
		end)
		if ok and track then
			if name == "Attack" then
				track.Looped = false
				track.Priority = Enum.AnimationPriority.Action
			else
				track.Looped = true
				track.Priority = Enum.AnimationPriority.Movement
			end
			tracks[name] = track
		end
	end
	return tracks
end

-- Pick idle / walk / run from how fast the zombie is actually moving, and match the clip speed to it.
local function updateMoveAnim(tracks: { [string]: AnimationTrack }, humanoid: Humanoid, root: BasePart)
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local want = if speed < 0.8 then "Idle" elseif humanoid.WalkSpeed > 10 then "Run" else "Walk"
	for name, track in tracks do
		if name == "Attack" then
			continue
		end
		if name == want then
			if not track.IsPlaying then
				track:Play(0.25)
			end
			if name == "Walk" then
				track:AdjustSpeed(math.clamp(speed / 6, 0.6, 1.6))
			elseif name == "Run" then
				track:AdjustSpeed(math.clamp(speed / 14, 0.7, 1.6))
			end
		elseif track.IsPlaying then
			track:Stop(0.25)
		end
	end
end

-- Turn the dead zombie into a ragdoll: swap each Motor6D for a ball socket.
local function ragdoll(model: Model)
	for _, motor in model:GetDescendants() do
		if motor:IsA("Motor6D") and motor.Part0 and motor.Part1 then
			local a0 = Instance.new("Attachment")
			a0.CFrame = motor.C0
			a0.Parent = motor.Part0
			local a1 = Instance.new("Attachment")
			a1.CFrame = motor.C1
			a1.Parent = motor.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = 50
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -40
			socket.TwistUpperAngle = 40
			socket.Parent = motor.Part0
			motor.Enabled = false
		end
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Corpses"
			part.CanQuery = false -- bullets pass through bodies
			part.CanCollide = part.Name ~= "HumanoidRootPart" and part.Name ~= "Eye"
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Massless = true
		local torso = model:FindFirstChild("UpperTorso") :: BasePart?
		if torso then
			-- Knock it back a little so it falls instead of folding in place.
			torso:ApplyImpulse(-torso.CFrame.LookVector * torso.AssemblyMass * 18 + Vector3.new(0, 6, 0) * torso.AssemblyMass)
		end
	end
end

local function fadeAndDestroy(model: Model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			TweenService:Create(part, TweenInfo.new(CORPSE_FADE), { Transparency = 1 }):Play()
		elseif part:IsA("Decal") then
			TweenService:Create(part, TweenInfo.new(CORPSE_FADE), { Transparency = 1 }):Play()
		end
	end
	task.delay(CORPSE_FADE, function()
		model:Destroy()
	end)
end

-- Walk to a point, re-issuing MoveTo (it times out after 8s). Returns true if reached.
local function walkTo(model: Model, humanoid: Humanoid, point: Vector3, radius: number, timeout: number): boolean
	local root = rootOf(model)
	local start = os.clock()
	while model.Parent and humanoid.Health > 0 and root do
		local flat = Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z)
		if flat.Magnitude <= radius then
			return true
		end
		if os.clock() - start > timeout then
			return false
		end
		humanoid:MoveTo(point)
		task.wait(0.25)
	end
	return false
end

function ZombieService.makeSprinter(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		model:SetAttribute("SpeedKind", "Sprint")
		humanoid.WalkSpeed = Config.Zombie.SprintSpeed
	end
end

local function despawn(model: Model)
	if model:GetAttribute("Gone") then
		return
	end
	model:SetAttribute("Gone", true)
	alive -= 1
	CollectionService:RemoveTag(model, ZOMBIE_TAG)
	model:Destroy()
	if ZombieService.onDespawned then
		(ZombieService.onDespawned :: (Model) -> ())(model)
	end
end

local function attack(model: Model, target: Player, state: { lastAttack: number })
	local now = os.clock()
	if now - state.lastAttack < Config.Zombie.AttackCooldown then
		return
	end
	state.lastAttack = now
	local tracks = animTracks[model]
	local swing = tracks and tracks.Attack
	if swing then
		swing:Play(0.05)
		swing:AdjustSpeed(1.6)
	end
	-- Damage lands partway through the swing, if they're still in reach.
	task.delay(0.3, function()
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local character = target.Character
		local targetRoot = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not humanoid or humanoid.Health <= 0 or not root or not targetRoot then
			return
		end
		if (targetRoot.Position - root.Position).Magnitude <= Config.Zombie.AttackRange + 2 then
			PlayerService.damage(target, Config.Zombie.AttackDamage)
		end
	end)
end

local function brain(model: Model, humanoid: Humanoid, barrier: Model?)
	local root = rootOf(model)
	if not root then
		return
	end

	local tracks = loadAnimations(humanoid)
	animTracks[model] = tracks
	task.spawn(function()
		while model.Parent and humanoid.Health > 0 do
			updateMoveAnim(tracks, humanoid, root :: BasePart)
			task.wait(0.2)
		end
	end)
	humanoid.Died:Once(function()
		animTracks[model] = nil
		for _, t in tracks do
			t:Stop(0.1)
		end
	end)
	model.Destroying:Once(function()
		animTracks[model] = nil
	end)

	local state = { lastAttack = 0 }

	local function standingTargetWithin(range: number): Player?
		local player, targetRoot = nearestTarget(root.Position)
		if player and targetRoot and (targetRoot.Position - root.Position).Magnitude <= range then
			return player
		end
		return nil
	end

	-- 1) Break in through the barrier.
	if barrier then
		local outside = barrier:FindFirstChild("Outside") :: BasePart?
		local inside = barrier:FindFirstChild("Inside") :: BasePart?
		if outside and inside then
			walkTo(model, humanoid, outside.Position, 2.5, 12)
			local tearTimer = 0
			while model.Parent and humanoid.Health > 0 and BarrierService.intactCount(barrier) > 0 do
				-- Swipe at players standing at the window.
				local victim = standingTargetWithin(Config.Zombie.AttackRange + 1.5)
				if victim then
					attack(model, victim, state)
				end
				humanoid:MoveTo(outside.Position)
				task.wait(0.25)
				tearTimer += 0.25
				local swing: AnimationTrack? = tracks.Attack
				if tearTimer >= Config.Zombie.BoardTearSeconds and BarrierService.tryTear(barrier) and swing then
					swing:Play(0.05) -- rip the board off
				end
			end
			if humanoid.Health <= 0 or not model.Parent then
				return
			end
			if not walkTo(model, humanoid, inside.Position, 2.5, 4) then
				model:PivotTo(inside.CFrame + Vector3.new(0, 3, 0))
			end
		end
	end

	-- 2) Hunt the nearest standing player.
	local path = PathfindingService:CreatePath({
		AgentRadius = 2,
		AgentHeight = 5,
		AgentCanJump = true,
		WaypointSpacing = 4,
	})
	local waypoints: { PathWaypoint } = {}
	local waypointIndex = 0
	local lastPathTime = 0
	local lastGoal = Vector3.zero
	local stuckCheckPos = root.Position
	local stuckCheckTime = os.clock()

	while model.Parent and humanoid.Health > 0 do
		local target, targetRoot = nearestTarget(root.Position)
		if not target or not targetRoot then
			humanoid:MoveTo(root.Position)
			task.wait(0.5)
			continue
		end

		local goal = targetRoot.Position
		local offset = goal - root.Position
		local dist = offset.Magnitude

		if dist <= Config.Zombie.AttackRange then
			attack(model, target, state)
		end

		if dist < 30 and math.abs(offset.Y) < 4 and hasClearLine(root.Position, goal) then
			-- Straight at them.
			waypoints = {}
			humanoid:MoveTo(goal)
		else
			local now = os.clock()
			if now - lastPathTime > 1.5 or (goal - lastGoal).Magnitude > 8 or waypointIndex > #waypoints then
				lastPathTime = now
				lastGoal = goal
				local ok = pcall(function()
					path:ComputeAsync(root.Position, goal)
				end)
				if ok and path.Status == Enum.PathStatus.Success then
					waypoints = path:GetWaypoints()
					waypointIndex = 2
				else
					waypoints = {}
					humanoid:MoveTo(goal)
				end
			end
			local wp = waypoints[waypointIndex]
			if wp then
				local flat = Vector3.new(wp.Position.X - root.Position.X, 0, wp.Position.Z - root.Position.Z)
				if flat.Magnitude < 2.5 then
					waypointIndex += 1
					wp = waypoints[waypointIndex]
				end
				if wp then
					if wp.Action == Enum.PathWaypointAction.Jump then
						humanoid.Jump = true
					end
					humanoid:MoveTo(wp.Position)
				end
			end
		end

		-- Stuck or fell out of the world: remove and let the round requeue it.
		if root.Position.Y < -50 then
			despawn(model)
			return
		end
		if os.clock() - stuckCheckTime > 8 then
			if (root.Position - stuckCheckPos).Magnitude < 2 and dist > Config.Zombie.AttackRange + 2 then
				despawn(model)
				return
			end
			stuckCheckPos = root.Position
			stuckCheckTime = os.clock()
		end

		task.wait(0.15)
	end
end

function ZombieService.spawn(spawner: BasePart, health: number, speedKind: string): Model?
	if not template then
		return nil
	end
	local model = (template :: Model):Clone()
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.MaxHealth = health
	humanoid.Health = health
	humanoid.WalkSpeed = Config.speedValue(speedKind)
	model:SetAttribute("SpeedKind", speedKind)
	model:PivotTo(spawner.CFrame + Vector3.new(0, 3, 0))
	model.Parent = zombiesFolder
	CollectionService:AddTag(model, ZOMBIE_TAG)
	alive += 1

	local root = rootOf(model)
	if root then
		pcall(function()
			(root :: BasePart):SetNetworkOwner(nil)
		end)
	end

	humanoid.Died:Once(function()
		if model:GetAttribute("Gone") then
			return
		end
		model:SetAttribute("Gone", true)
		alive -= 1
		CollectionService:RemoveTag(model, ZOMBIE_TAG)
		if ZombieService.onKilled then
			(ZombieService.onKilled :: (Model) -> ())(model)
		end
		ragdoll(model)
		task.delay(Config.Zombie.CorpseSeconds, function()
			if model.Parent then
				fadeAndDestroy(model)
			end
		end)
	end)

	task.spawn(brain, model, humanoid, MapService.barrierFor(spawner))
	return model
end

-- Remove every zombie. Killed zombies here do not count as kills.
function ZombieService.clearAll()
	for _, model in zombiesFolder:GetChildren() do
		if model:IsA("Model") and not model:GetAttribute("Gone") then
			model:SetAttribute("Gone", true)
			alive -= 1
			CollectionService:RemoveTag(model, ZOMBIE_TAG)
		end
		model:Destroy()
	end
	alive = 0
end

function ZombieService.living(): { Model }
	local list = {}
	for _, model in CollectionService:GetTagged(ZOMBIE_TAG) do
		if model:IsA("Model") and not model:GetAttribute("Gone") then
			table.insert(list, model)
		end
	end
	return list
end

function ZombieService.init()
	zombiesFolder = workspace:FindFirstChild("Zombies") :: Folder
	if not zombiesFolder then
		zombiesFolder = Instance.new("Folder")
		zombiesFolder.Name = "Zombies"
		zombiesFolder.Parent = workspace
	end
	template = buildTemplate()
end

ZombieService.TAG = ZOMBIE_TAG

return ZombieService
