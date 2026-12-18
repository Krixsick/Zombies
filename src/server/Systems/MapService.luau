--!strict
-- Zones, paid doors/debris, wall buys and spawn points.
--
-- Expected layout of workspace.ZombiesMap:
--   PlayerSpawns/   Parts where players appear
--   Zones/<ZoneId>/ Folder per zone; attributes: DisplayName, StartActive (bool)
--       Spawners/   Parts where zombies appear. Attribute "Barrier" = name of a barrier in Barriers/
--                   (zombie must break in there). No attribute = zombie appears inside the zone.
--   Barriers/       see BarrierService
--   Doors/          Models; attributes: Cost, Opens ("ZoneA,ZoneB"), Label
--   WallBuys/       Parts; attribute Weapon (a key of Config.Weapons). Front face points into the room.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)
local PointsService = require(script.Parent.PointsService)
local WeaponService = require(script.Parent.WeaponService)

local MapService = {}

MapService.map = nil :: Instance?
local doorsBackup: Instance? = nil
local isPlayerBlocked: ((Player) -> boolean)? = nil
local rng = Random.new()

function MapService.setBlockedCheck(check: (Player) -> boolean)
	isPlayerBlocked = check
end

local function blocked(player: Player): boolean
	return isPlayerBlocked ~= nil and (isPlayerBlocked :: (Player) -> boolean)(player)
end

local function zonesFolder(): Instance?
	return MapService.map and (MapService.map :: Instance):FindFirstChild("Zones")
end

function MapService.isZoneActive(zoneId: string): boolean
	local zones = zonesFolder()
	local zone = zones and zones:FindFirstChild(zoneId)
	return zone ~= nil and zone:GetAttribute("Active") == true
end

function MapService.activateZone(zoneId: string)
	local zones = zonesFolder()
	local zone = zones and zones:FindFirstChild(zoneId)
	if zone and zone:GetAttribute("Active") ~= true then
		zone:SetAttribute("Active", true)
		local name = zone:GetAttribute("DisplayName") or zoneId
		State.banner(string.upper(tostring(name)) .. " OPENED", 2.5)
	end
end

function MapService.activeSpawners(): { BasePart }
	local list = {}
	local zones = zonesFolder()
	if not zones then
		return list
	end
	for _, zone in zones:GetChildren() do
		if zone:GetAttribute("Active") == true then
			local spawners = zone:FindFirstChild("Spawners")
			if spawners then
				for _, part in spawners:GetChildren() do
					if part:IsA("BasePart") then
						table.insert(list, part)
					end
				end
			end
		end
	end
	return list
end

function MapService.barrierFor(spawner: BasePart): Model?
	local name = spawner:GetAttribute("Barrier")
	if not name or not MapService.map then
		return nil
	end
	local barriers = (MapService.map :: Instance):FindFirstChild("Barriers")
	local barrier = barriers and barriers:FindFirstChild(name :: string)
	if barrier and barrier:IsA("Model") then
		return barrier
	end
	return nil
end

function MapService.randomPlayerSpawn(): CFrame
	local spawns = MapService.map and (MapService.map :: Instance):FindFirstChild("PlayerSpawns")
	if spawns then
		local parts = spawns:GetChildren()
		if #parts > 0 then
			local part = parts[rng:NextInteger(1, #parts)] :: BasePart
			return part.CFrame
		end
	end
	return CFrame.new(0, 5, 0)
end

---------------------------------------------------------------- Doors

local function openDoor(door: Model)
	if door:GetAttribute("Opened") then
		return
	end
	door:SetAttribute("Opened", true)
	for _, part in door:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			TweenService:Create(part, TweenInfo.new(0.8), {
				Transparency = 1,
				CFrame = part.CFrame + Vector3.new(0, 1.5, 0),
			}):Play()
		elseif part:IsA("ProximityPrompt") then
			part.Enabled = false
		elseif part:IsA("SurfaceGui") or part:IsA("BillboardGui") then
			part.Enabled = false
		end
	end
	local opens = tostring(door:GetAttribute("Opens") or "")
	for zoneId in string.gmatch(opens, "[^,%s]+") do
		MapService.activateZone(zoneId)
	end
	task.delay(1, function()
		door:Destroy()
	end)
end

local function largestPart(model: Instance): BasePart?
	local best: BasePart? = nil
	local bestSize = -1
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local s = part.Size.X * part.Size.Y * part.Size.Z
			if s > bestSize then
				best, bestSize = part, s
			end
		end
	end
	return best
end

local function setupDoor(door: Model)
	local cost = (door:GetAttribute("Cost") :: number?) or 1000
	local label = door:GetAttribute("Label") or "Door"
	local host = largestPart(door)
	if not host then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open (" .. tostring(cost) .. ")"
	prompt.ObjectText = tostring(label)
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = host
	prompt.Triggered:Connect(function(player: Player)
		if blocked(player) or door:GetAttribute("Opened") then
			return
		end
		if PointsService.trySpend(player, cost) then
			openDoor(door)
		end
	end)
end

local function setupDoors()
	local doors = MapService.map and (MapService.map :: Instance):FindFirstChild("Doors")
	if not doors then
		return
	end
	for _, door in doors:GetChildren() do
		if door:IsA("Model") then
			setupDoor(door)
		end
	end
end

---------------------------------------------------------------- Wall buys

local function setupWallBuy(part: BasePart)
	local weaponName = part:GetAttribute("Weapon") :: string?
	local def = weaponName and Config.Weapons[weaponName]
	if not weaponName or not def then
		warn("Wall buy has an unknown weapon:", part:GetFullName())
		return
	end
	local cost = def.Cost
	local ammoCost = Config.ammoCost(weaponName)

	-- Chalk-style label on the wall
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.2
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(235, 230, 210)
	label.Font = Enum.Font.SpecialElite
	label.TextScaled = true
	label.Text = string.upper(weaponName) .. "\n" .. tostring(cost)
	label.Parent = gui
	gui.Parent = part

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Buy " .. tostring(cost) .. " / Ammo " .. tostring(ammoCost)
	prompt.ObjectText = weaponName
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player: Player)
		if blocked(player) then
			return
		end
		local owned = WeaponService.find(player, weaponName)
		if owned then
			if WeaponService.isFull(owned) then
				State.banner("Ammo is already full", 1.5, player)
				return
			end
			if PointsService.trySpend(player, ammoCost) then
				WeaponService.refill(owned)
			end
		else
			if PointsService.trySpend(player, cost) then
				WeaponService.give(player, weaponName)
			end
		end
	end)
end

local function setupWallBuys()
	local wallBuys = MapService.map and (MapService.map :: Instance):FindFirstChild("WallBuys")
	if not wallBuys then
		return
	end
	for _, part in wallBuys:GetChildren() do
		if part:IsA("BasePart") then
			setupWallBuy(part)
		end
	end
end

---------------------------------------------------------------- Lifecycle

local function resetZones()
	local zones = zonesFolder()
	if not zones then
		return
	end
	for _, zone in zones:GetChildren() do
		zone:SetAttribute("Active", zone:GetAttribute("StartActive") == true)
		local spawners = zone:FindFirstChild("Spawners")
		if spawners then
			for _, part in spawners:GetChildren() do
				if part:IsA("BasePart") then
					part.Transparency = 1
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
					part.Anchored = true
				end
			end
		end
	end
end

function MapService.init(): Instance
	local map = workspace:WaitForChild("ZombiesMap")
	MapService.map = map

	local spawns = map:FindFirstChild("PlayerSpawns")
	if spawns then
		for _, part in spawns:GetChildren() do
			if part:IsA("BasePart") then
				part.Transparency = 1
				part.CanCollide = false
				part.CanQuery = false
			end
		end
	end

	local doors = map:FindFirstChild("Doors")
	if doors then
		doorsBackup = doors:Clone()
		;(doorsBackup :: Instance).Parent = ServerStorage
	end

	resetZones()
	setupDoors()
	setupWallBuys()
	return map
end

-- Debug: open every door and debris pile.
function MapService.openAllDoors()
	local doors = MapService.map and (MapService.map :: Instance):FindFirstChild("Doors")
	if not doors then
		return
	end
	for _, door in doors:GetChildren() do
		if door:IsA("Model") then
			openDoor(door)
		end
	end
end

-- Restore doors and zones for a new game.
function MapService.reset()
	local map = MapService.map
	if not map then
		return
	end
	local current = map:FindFirstChild("Doors")
	if current then
		current:Destroy()
	end
	if doorsBackup then
		local fresh = (doorsBackup :: Instance):Clone()
		fresh.Parent = map
	end
	resetZones()
	setupDoors()
end

return MapService
