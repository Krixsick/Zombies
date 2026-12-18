--!strict
-- Zombies mode server entry point.

local PhysicsService = game:GetService("PhysicsService")

local Systems = script:WaitForChild("Systems")

-- Collision groups: zombies pass through each other and through window blockers;
-- window blockers stop players only.
local function setupCollisionGroups()
	for _, name in { "Players", "Zombies", "PlayerBlockers", "Corpses" } do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	-- Ragdolls only land on the floor; they never block players, zombies or each other.
	for _, other in { "Players", "Zombies", "PlayerBlockers", "Corpses" } do
		PhysicsService:CollisionGroupSetCollidable("Corpses", other, false)
	end
	PhysicsService:CollisionGroupSetCollidable("Zombies", "Zombies", false)
	PhysicsService:CollisionGroupSetCollidable("PlayerBlockers", "Zombies", false)
	PhysicsService:CollisionGroupSetCollidable("PlayerBlockers", "Default", false)
	PhysicsService:CollisionGroupSetCollidable("PlayerBlockers", "Players", true)
end

setupCollisionGroups()

local State = require(Systems.State)
local MapService = require(Systems.MapService)
local BarrierService = require(Systems.BarrierService)
local PlayerService = require(Systems.PlayerService)
local ZombieService = require(Systems.ZombieService)
local CombatService = require(Systems.CombatService)
local GameLoop = require(Systems.GameLoop)
local DebugService = require(Systems.DebugService)

local function cannotInteract(player: Player): boolean
	return not PlayerService.isStanding(player) or State.get("Phase") == "GameOver"
end

local map = MapService.init()
BarrierService.init(map)
BarrierService.setBlockedCheck(cannotInteract)
MapService.setBlockedCheck(cannotInteract)
PlayerService.setSpawnPointProvider(MapService.randomPlayerSpawn)
ZombieService.init()
CombatService.init()
PlayerService.init()
DebugService.skipRound = GameLoop.skipRound
DebugService.init()

GameLoop.run()
