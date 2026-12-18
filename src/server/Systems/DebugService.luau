--!strict
-- Debug tools for testing: infinite points, any gun, god mode, open doors, skip rounds,
-- pause spawns, teleport to rooms. Only Studio playtests and the place owner may use them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)
local PointsService = require(script.Parent.PointsService)
local WeaponService = require(script.Parent.WeaponService)
local MapService = require(script.Parent.MapService)
local ZombieService = require(script.Parent.ZombieService)
local PlayerService = require(script.Parent.PlayerService)

local DebugService = {}

-- Set by GameLoop so we can end a round without a circular require.
DebugService.skipRound = nil :: (() -> ())?

local INFINITE = 999999

local function isAllowed(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return table.find(Config.Debug.AllowedUserIds, player.UserId) ~= nil
end

DebugService.isAllowed = isAllowed

local function toggle(player: Player, attribute: string): boolean
	local on = not player:GetAttribute(attribute)
	player:SetAttribute(attribute, on)
	return on
end

local function teleport(player: Player, zoneId: string)
	local map = MapService.map
	local character = player.Character
	if not map or not character then
		return
	end
	local zones = (map :: Instance):FindFirstChild("Zones")
	local zone = zones and zones:FindFirstChild(zoneId)
	local target = zone and zone:FindFirstChild("DebugSpawn") :: BasePart?
	if not target then
		State.banner("No teleport point for " .. zoneId, 2, player)
		return
	end
	character:PivotTo((target :: BasePart).CFrame + Vector3.new(0, 3, 0))
end

local handlers: { [string]: (Player, any) -> () } = {
	InfinitePoints = function(player)
		local on = toggle(player, "InfinitePoints")
		if on then
			PointsService.set(player, INFINITE)
		end
		State.banner("Infinite points " .. (if on then "ON" else "OFF"), 1.5, player)
	end,
	AddPoints = function(player)
		PointsService.add(player, 5000)
	end,
	God = function(player)
		local on = toggle(player, "God")
		State.banner("God mode " .. (if on then "ON" else "OFF"), 1.5, player)
	end,
	GiveWeapon = function(player, name)
		if typeof(name) == "string" and Config.Weapons[name] then
			WeaponService.give(player, name)
		end
	end,
	RefillAmmo = function(player)
		WeaponService.refillAll(player)
	end,
	OpenAllDoors = function()
		MapService.openAllDoors()
	end,
	KillZombies = function()
		for _, model in ZombieService.living() do
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Health = 0
			end
		end
	end,
	SkipRound = function()
		if DebugService.skipRound then
			(DebugService.skipRound :: () -> ())()
		end
	end,
	PauseSpawns = function(player)
		local on = not State.get("DebugPauseSpawns")
		State.set("DebugPauseSpawns", on)
		State.banner("Zombie spawns " .. (if on then "PAUSED" else "RESUMED"), 1.5, player)
	end,
	Teleport = function(player, zoneId)
		if typeof(zoneId) == "string" then
			teleport(player, zoneId)
		end
	end,
	Revive = function(player)
		if PlayerService.isDowned(player) then
			PlayerService.revive(player, nil)
		end
	end,
}

function DebugService.init()
	State.set("DebugPauseSpawns", false)
	local remote = State.remotes.Debug

	local function setup(player: Player)
		player:SetAttribute("DebugAllowed", isAllowed(player))
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		setup(player)
	end

	remote.OnServerEvent:Connect(function(player: Player, action: unknown, arg: unknown)
		if not isAllowed(player) or typeof(action) ~= "string" then
			return
		end
		local handler = handlers[action]
		if handler then
			handler(player, arg)
		end
	end)

	-- Keep infinite-points players topped up after every purchase.
	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				if player:GetAttribute("InfinitePoints") and PointsService.get(player) < INFINITE then
					PointsService.set(player, INFINITE)
				end
			end
			task.wait(0.25)
		end
	end)
end

return DebugService
