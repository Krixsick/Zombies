--!strict
-- Damage to zombies and the points it earns. The Blaster template's server script calls
-- CombatService.applyBlasterHit for each validated hit; melee comes in through a remote.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)
local PointsService = require(script.Parent.PointsService)
local PlayerService = require(script.Parent.PlayerService)

local CombatService = {}

local ZOMBIE_TAG = "Zombie"
-- Body hits split into chest and stomach, since guns can multiply them differently.
local CHEST_PARTS = {
	UpperTorso = true,
	HumanoidRootPart = true,
	Torso = true,
}
local STOMACH_PARTS = {
	LowerTorso = true,
}

local lastMelee: { [Player]: number } = {}

-- Which part of the zombie did this shot hit? Returns the scoring region ("Head", "Body" or "Limb"),
-- where it hit, and the damage zone ("Head", "Chest", "Stomach" or "Limb").
function CombatService.hitRegion(model: Model, origin: Vector3, direction: Vector3): (string, Vector3?, string)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local reach = direction.Unit * (direction.Magnitude + 10)

	-- Check the head on its own first: zombie arms are held up in front of it.
	local head = model:FindFirstChild("Head")
	if head then
		params.FilterDescendantsInstances = { head }
		local headHit = workspace:Raycast(origin, reach, params)
		if headHit then
			return "Head", headHit.Position, "Head"
		end
	end

	params.FilterDescendantsInstances = { model }
	local result = workspace:Raycast(origin, reach, params) or workspace:Spherecast(origin, 0.5, reach, params)
	if not result then
		return "Body", nil, "Chest"
	end
	local name = result.Instance.Name
	if name == "Head" or name == "Eye" then
		return "Head", result.Position, "Head"
	elseif CHEST_PARTS[name] then
		return "Body", result.Position, "Chest"
	elseif STOMACH_PARTS[name] then
		return "Body", result.Position, "Stomach"
	end
	return "Limb", result.Position, "Limb"
end

local KILL_POINTS = {
	Head = Config.Points.KillHead,
	Body = Config.Points.KillBody,
	Limb = Config.Points.KillLimb,
	Melee = Config.Points.KillMelee,
}

function CombatService.damageZombie(player: Player, humanoid: Humanoid, damage: number, region: string, hitPosition: Vector3?)
	if humanoid.Health <= 0 then
		return
	end
	if State.get("InstaKill") then
		damage = humanoid.Health
	end
	local lethal = humanoid.Health - damage <= 0
	humanoid:TakeDamage(damage)

	-- Hit effects for everyone (damage numbers only show for the shooter, client-side).
	local model = humanoid.Parent
	if model and model:IsA("Model") then
		local fallback = model:FindFirstChild("UpperTorso") :: BasePart?
		local position = hitPosition or (fallback and fallback.Position) or model:GetPivot().Position
		State.remotes.ZombieHit:FireAllClients(model, position, math.floor(damage + 0.5), region, lethal, player.UserId)
	end
	if lethal then
		PointsService.add(player, KILL_POINTS[region] or Config.Points.KillBody)
		PointsService.addStat(player, "Kills")
	else
		PointsService.add(player, Config.Points.Hit)
	end
end

-- Called from the Blaster template's server script for each validated hit.
-- Returns true if the hit was on a zombie (and was handled here).
function CombatService.applyBlasterHit(
	player: Player,
	humanoid: Humanoid,
	origin: Vector3,
	direction: Vector3,
	damage: number
): boolean
	local model = humanoid.Parent
	if not model or not model:IsA("Model") or not CollectionService:HasTag(model, ZOMBIE_TAG) then
		return false
	end
	local region, position, zone = CombatService.hitRegion(model, origin, direction)
	-- Multipliers belong to the gun in the shooter's hands (the equipped Tool carries its WeaponName).
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local weaponName = tool and tool:GetAttribute("WeaponName") :: string?
	damage *= Config.damageMultiplier(weaponName, zone)
	CombatService.damageZombie(player, humanoid, damage, region, position)
	return true
end

local function onMelee(player: Player)
	local now = os.clock()
	if now - (lastMelee[player] or 0) < Config.Player.MeleeCooldown then
		return
	end
	if not PlayerService.isStanding(player) then
		return
	end
	lastMelee[player] = now

	local character = player.Character :: Model
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local best: Humanoid? = nil
	local bestDist = Config.Player.MeleeRange
	for _, model in CollectionService:GetTagged(ZOMBIE_TAG) do
		local zRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local zHum = model:FindFirstChildOfClass("Humanoid")
		if zRoot and zHum and zHum.Health > 0 then
			local offset = zRoot.Position - root.Position
			local dist = offset.Magnitude
			-- Anything hugging you can be knifed; further out it has to be in front.
			if dist <= bestDist and (dist < 3.5 or root.CFrame.LookVector:Dot(offset.Unit) > 0.3) then
				best, bestDist = zHum, dist
			end
		end
	end
	if best then
		CombatService.damageZombie(player, best, Config.Player.MeleeDamage, "Melee")
	end
end

function CombatService.init()
	State.remotes.Melee.OnServerEvent:Connect(onMelee)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastMelee[player] = nil
	end)
end

return CombatService
