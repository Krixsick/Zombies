--!strict
-- Spawning, health regen, downs, revives, bleed-outs and the "everyone is down" check.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)
local PointsService = require(script.Parent.PointsService)
local WeaponService = require(script.Parent.WeaponService)

local PlayerService = {}

local lastDamage: { [Player]: number } = {}
local bleedTasks: { [Player]: thread } = {}
local spawnPointProvider: (() -> CFrame)? = nil

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

function PlayerService.isDowned(player: Player): boolean
	return player:GetAttribute("Downed") == true
end

-- Alive, on their feet, in the game.
function PlayerService.isStanding(player: Player): boolean
	local humanoid = getHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0 and not PlayerService.isDowned(player)
end

function PlayerService.standingPlayers(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if PlayerService.isStanding(player) then
			table.insert(list, player)
		end
	end
	return list
end

function PlayerService.hasLivingCharacter(player: Player): boolean
	local humanoid = getHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0
end

function PlayerService.setSpawnPointProvider(provider: () -> CFrame)
	spawnPointProvider = provider
end

local function checkAllDown()
	if State.get("Phase") ~= "Round" and State.get("Phase") ~= "Intermission" then
		return
	end
	if #Players:GetPlayers() == 0 then
		return
	end
	if #PlayerService.standingPlayers() == 0 then
		State.allPlayersDown:Fire()
	end
end

local function setCollisionGroup(character: Model)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Players"
		end
	end
	character.DescendantAdded:Connect(function(part)
		if part:IsA("BasePart") then
			part.CollisionGroup = "Players"
		end
	end)
end

local function clearDowned(player: Player)
	player:SetAttribute("Downed", false)
	player:SetAttribute("BleedOutAt", nil)
	local bleed = bleedTasks[player]
	if bleed then
		bleedTasks[player] = nil
		if coroutine.status(bleed) == "suspended" then
			task.cancel(bleed)
		end
	end
	local character = player.Character
	if character then
		local root = character:FindFirstChild("HumanoidRootPart")
		local prompt = root and root:FindFirstChild("RevivePrompt")
		if prompt then
			prompt:Destroy()
		end
	end
end

-- Avatars come in every size; scale this one uniformly so its head sits at the zombies' height.
local SCALE_VALUES = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" }

local function eyeHeight(character: Model, humanoid: Humanoid): number?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = character:FindFirstChild("Head") :: BasePart?
	if not root or not head then
		return nil
	end
	return (head.Position.Y - root.Position.Y) + humanoid.HipHeight + root.Size.Y / 2
end

local function scaleToEyeHeight(character: Model, humanoid: Humanoid): boolean
	local current = eyeHeight(character, humanoid)
	if not current or current <= 0.1 then
		return false
	end
	local factor = Config.Player.EyeHeight / current
	if math.abs(factor - 1) < 0.02 then
		return false
	end
	for _, name in SCALE_VALUES do
		local value = humanoid:FindFirstChild(name)
		if value and value:IsA("NumberValue") then
			value.Value *= factor
		end
	end
	return true
end

-- The first reading is taken before the rig has settled, so measure again once the new scale
-- has been applied and correct the remainder.
local function matchZombieHeight(character: Model, humanoid: Humanoid)
	if not scaleToEyeHeight(character, humanoid) then
		return
	end
	task.delay(0.5, function()
		if character.Parent and humanoid.Health > 0 then
			scaleToEyeHeight(character, humanoid)
		end
	end)
end

local function onCharacterAdded(player: Player, character: Model)
	clearDowned(player)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	matchZombieHeight(character, humanoid)
	-- We handle regen ourselves.
	local defaultHealth = character:FindFirstChild("Health")
	if defaultHealth then
		defaultHealth:Destroy()
	end
	humanoid.MaxHealth = Config.Player.MaxHealth
	humanoid.Health = Config.Player.MaxHealth
	humanoid.WalkSpeed = Config.Player.WalkSpeed
	setCollisionGroup(character)

	if spawnPointProvider then
		task.defer(function()
			if character.Parent then
				character:PivotTo((spawnPointProvider :: () -> CFrame)() + Vector3.new(0, 3, 0))
			end
		end)
	end

	task.defer(WeaponService.giveStartingLoadout, player)

	humanoid.Died:Connect(function()
		clearDowned(player)
		checkAllDown()
	end)
end

function PlayerService.spawn(player: Player)
	local ok, err = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok then
		warn("Could not spawn", player.Name, err)
	end
end

-- Called by zombies.
function PlayerService.damage(player: Player, amount: number)
	if not PlayerService.isStanding(player) then
		return
	end
	-- Debug panel: "God" ignores zombie damage (only for players allowed to debug).
	if player:GetAttribute("God") and (RunService:IsStudio() or player:GetAttribute("DebugAllowed")) then
		return
	end
	local humanoid = getHumanoid(player) :: Humanoid
	lastDamage[player] = os.clock()
	if humanoid.Health - amount <= 0 then
		PlayerService.down(player)
	else
		humanoid.Health -= amount
	end
end

local function bleedOut(player: Player)
	bleedTasks[player] = nil
	if not PlayerService.isDowned(player) then
		return
	end
	-- Teammates lose points when someone bleeds out. [SHEET]
	for _, other in Players:GetPlayers() do
		if other ~= player then
			PointsService.loseFraction(other, Config.Points.BleedOutTeamLossFraction)
		end
	end
	clearDowned(player)
	local humanoid = getHumanoid(player)
	if humanoid then
		humanoid.Health = 0
	end
	State.banner(player.DisplayName .. " bled out", 3)
end

function PlayerService.down(player: Player)
	local humanoid = getHumanoid(player)
	if not humanoid or PlayerService.isDowned(player) then
		return
	end
	player:SetAttribute("Downed", true)
	PointsService.addStat(player, "Downs")
	PointsService.loseFraction(player, Config.Points.DownLossFraction)
	humanoid.Health = 1
	humanoid.WalkSpeed = Config.Player.DownedWalkSpeed
	humanoid.JumpHeight = 0

	-- If nobody else is standing, it's over (solo has no self-revive yet). [SHEET]
	if #PlayerService.standingPlayers() == 0 then
		checkAllDown()
		return
	end

	State.banner(player.DisplayName .. " is down!", 2.5)
	player:SetAttribute("BleedOutAt", workspace:GetServerTimeNow() + Config.Player.BleedOutSeconds)

	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "RevivePrompt"
		prompt.ActionText = "Revive"
		prompt.ObjectText = player.DisplayName
		prompt.HoldDuration = Config.Player.ReviveSeconds
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.Parent = root
		prompt.Triggered:Connect(function(reviver: Player)
			if reviver ~= player and PlayerService.isStanding(reviver) then
				PlayerService.revive(player, reviver)
			end
		end)
	end

	bleedTasks[player] = task.delay(Config.Player.BleedOutSeconds, bleedOut, player)
end

function PlayerService.revive(player: Player, reviver: Player?)
	if not PlayerService.isDowned(player) then
		return
	end
	clearDowned(player)
	local humanoid = getHumanoid(player)
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
		humanoid.WalkSpeed = Config.Player.WalkSpeed
		humanoid.JumpHeight = 7.2
	end
	if reviver then
		PointsService.addStat(reviver, "Revives")
		State.banner(reviver.DisplayName .. " revived " .. player.DisplayName, 2.5)
	end
end

-- At the start of each round, anyone without a living character comes back. [SHEET]
function PlayerService.respawnDead(round: number)
	for _, player in Players:GetPlayers() do
		if not PlayerService.hasLivingCharacter(player) then
			if round >= Config.Points.RespawnTopUpFromRound then
				PointsService.set(player, math.max(PointsService.get(player), Config.Points.RespawnTopUp))
			end
			PlayerService.spawn(player)
		end
	end
end

function PlayerService.resetForNewGame()
	for _, player in Players:GetPlayers() do
		PointsService.reset(player)
		clearDowned(player)
		PlayerService.spawn(player)
	end
end

local function waitUntilLoaded(player: Player)
	-- Start gameplay only once the player's device has loaded (and any pre-roll ad ended).
	local ok, presence = pcall(function()
		return (player :: any).Presence
	end)
	if not ok or presence == nil then
		return
	end
	while player.Parent and (player :: any).Presence ~= Enum.PlayerPresence.Connected do
		player:GetPropertyChangedSignal("Presence" :: any):Wait()
	end
end

local function onPlayerAdded(player: Player)
	PointsService.setup(player)
	player:SetAttribute("Downed", false)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	waitUntilLoaded(player)
	if player.Parent and State.get("Phase") ~= "GameOver" then
		PlayerService.spawn(player)
	end
end

function PlayerService.init()
	Players.CharacterAutoLoads = false

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastDamage[player] = nil
		local bleed = bleedTasks[player]
		if bleed then
			task.cancel(bleed)
			bleedTasks[player] = nil
		end
		task.defer(checkAllDown)
	end)

	-- Health regen after a few seconds without damage.
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			if PlayerService.isStanding(player) and now - (lastDamage[player] or 0) >= Config.Player.RegenDelay then
				local humanoid = getHumanoid(player) :: Humanoid
				if humanoid.Health < humanoid.MaxHealth then
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + Config.Player.RegenPerSecond * dt)
				end
			end
		end
	end)
end

return PlayerService
