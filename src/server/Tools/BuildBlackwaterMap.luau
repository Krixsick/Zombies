-- Builds the "Blackwater District" map (original 1940s noir city block at night) into workspace.ZombiesMap.
-- Run from the Studio command bar (Edit mode): require(game.ServerScriptService.Server.Tools.BuildBlackwaterMap:Clone())
-- The built map is not synced by Rojo: it lives in the place file, so save the place after building.
--
-- Layout (top view, +X east, +Z north, floor at y = 0):
--   Tenement (start)     x -30..30, z -20..20
--   Blackwater Street    x -50..50, z  20..80   (door from Tenement, 750)
--   Velvet Lantern club  x  30..80, z -20..20   (door from Tenement, 1000)
--   Back Alley           x  50..80, z  20..80   (gate from Street 1000, stockroom door from club 750)

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local old = Workspace:FindFirstChild("ZombiesMap")
if old then
	old:Destroy()
end

local map = Instance.new("Model")
map.Name = "ZombiesMap"
local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end
local geometry = folder("Geometry", map)
local props = folder("Props", map)
local zones = folder("Zones", map)
local barriers = folder("Barriers", map)
local doors = folder("Doors", map)
local wallBuys = folder("WallBuys", map)
local playerSpawns = folder("PlayerSpawns", map)

local BRICK = Color3.fromRGB(92, 52, 44)
local BRICK_DARK = Color3.fromRGB(64, 40, 36)
local PLASTER = Color3.fromRGB(150, 136, 112)
local WOOD = Color3.fromRGB(86, 58, 38)
local WOOD_LIGHT = Color3.fromRGB(128, 92, 58)
local ASPHALT = Color3.fromRGB(38, 38, 42)
local STONE = Color3.fromRGB(88, 86, 84)
local METAL = Color3.fromRGB(40, 42, 46)
local WARM = Color3.fromRGB(255, 196, 120)

local function part(props_: { [string]: any }, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props_ do
		(p :: any)[k] = v
	end
	p.Parent = parent or geometry
	return p
end

local function box(cf: CFrame, size: Vector3, color: Color3, material: Enum.Material, parent: Instance?, name: string?): Part
	return part({ CFrame = cf, Size = size, Color = color, Material = material, Name = name or "Part" }, parent)
end

---------------------------------------------------------------- Zones

local zoneDefs = {
	{ id = "Tenement", name = "Tenement", start = true },
	{ id = "Street", name = "Blackwater Street" },
	{ id = "Club", name = "Velvet Lantern" },
	{ id = "Alley", name = "Back Alley" },
}
local zoneSpawners: { [string]: Folder } = {}
for _, z in zoneDefs do
	local f = folder(z.id, zones)
	f:SetAttribute("DisplayName", z.name)
	f:SetAttribute("StartActive", z.start == true)
	zoneSpawners[z.id] = folder("Spawners", f)
end

---------------------------------------------------------------- Walls with openings
-- A wall runs from (x1,z1) to (x2,z2) along X or Z. openings: { {at = offset from wall start, width, height, kind, ...} }

local WALL_T = 2

local barrierCount = 0
local function makeBarrier(zoneId: string, center: Vector3, along: Vector3, outward: Vector3, width: number, height: number)
	barrierCount += 1
	local model = Instance.new("Model")
	model.Name = "Barricade" .. barrierCount
	model:SetAttribute("Zone", zoneId)

	local look = CFrame.lookAt(center, center + outward) -- -Z faces outward
	local blocker = box(look * CFrame.new(0, height / 2, 0), Vector3.new(width, height, WALL_T), Color3.new(), Enum.Material.SmoothPlastic, model, "Blocker")
	blocker.Transparency = 1

	local boards = folder("Boards", model)
	for i = 1, 5 do
		local y = 1.3 + (i - 1) * 1.6
		local tilt = math.rad(((i * 37) % 11) - 5)
		local b = box(look * CFrame.new(0, y, -WALL_T / 2 - 0.25) * CFrame.Angles(0, 0, tilt), Vector3.new(width + 1.2, 0.9, 0.3), WOOD_LIGHT, Enum.Material.WoodPlanks, boards, "Board" .. i)
		b.CanCollide = false
	end
	-- Frame around the opening
	box(look * CFrame.new(-width / 2 - 0.3, height / 2, 0), Vector3.new(0.6, height, WALL_T + 0.4), WOOD, Enum.Material.Wood, model, "Frame")
	box(look * CFrame.new(width / 2 + 0.3, height / 2, 0), Vector3.new(0.6, height, WALL_T + 0.4), WOOD, Enum.Material.Wood, model, "Frame")

	local outside = box(look * CFrame.new(0, 1, -3.2), Vector3.new(2, 2, 2), Color3.new(1, 0, 0), Enum.Material.SmoothPlastic, model, "Outside")
	local inside = box(look * CFrame.new(0, 1, 3.6), Vector3.new(2, 2, 2), Color3.new(0, 1, 0), Enum.Material.SmoothPlastic, model, "Inside")
	for _, p in { outside, inside } do
		p.Transparency = 1
		p.CanCollide = false
	end
	model.Parent = barriers

	-- Zombie spawner out in the dark, facing the window
	local spawnPos = center + outward * 14
	local spawner = box(CFrame.lookAt(spawnPos + Vector3.new(0, 1, 0), center + Vector3.new(0, 1, 0)), Vector3.new(3, 1, 3), Color3.new(1, 0, 0), Enum.Material.SmoothPlastic, zoneSpawners[zoneId], "Spawner")
	spawner.Transparency = 1
	spawner.CanCollide = false
	spawner:SetAttribute("Barrier", model.Name)
end

local function makeDoor(label: string, cost: number, opens: string, center: Vector3, along: Vector3, width: number, height: number, style: string)
	local model = Instance.new("Model")
	model.Name = label:gsub("%s", "")
	model:SetAttribute("Cost", cost)
	model:SetAttribute("Opens", opens)
	model:SetAttribute("Label", label)
	local cf = CFrame.lookAt(center, center + along:Cross(Vector3.yAxis))
	if style == "Debris" then
		-- Pile of crates and a toppled cart
		for i = 0, 5 do
			local w = 2.4 + (i % 3) * 0.6
			local col = i % 3
			local row = math.floor(i / 3)
			box(cf * CFrame.new(-width / 2 + 1.5 + col * (width / 3), w / 2 + row * 2.6, (i % 2) * 0.6 - 0.3) * CFrame.Angles(0, math.rad(i * 13), 0), Vector3.new(w, w, w), WOOD_LIGHT, Enum.Material.WoodPlanks, model, "Crate")
		end
		box(cf * CFrame.new(0, height / 2, 0), Vector3.new(width, height, 1), WOOD, Enum.Material.Wood, model, "Barrier").Transparency = 0.999
	else
		box(cf * CFrame.new(0, height / 2, 0), Vector3.new(width, height, 0.8), WOOD, Enum.Material.Wood, model, "Door")
		box(cf * CFrame.new(width / 2 - 1, height / 2, -0.5), Vector3.new(0.4, 0.4, 0.4), Color3.fromRGB(190, 160, 80), Enum.Material.Metal, model, "Knob")
		-- Sign with the price
		local sign = box(cf * CFrame.new(0, height - 1.5, -0.5), Vector3.new(width - 2, 1.4, 0.1), Color3.fromRGB(30, 26, 22), Enum.Material.SmoothPlastic, model, "Sign")
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.LightInfluence = 0.3
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.TextScaled = true
			t.Font = Enum.Font.SpecialElite
			t.TextColor3 = Color3.fromRGB(240, 220, 170)
			t.Text = string.upper(label) .. "  -  " .. cost
			t.Parent = gui
			gui.Parent = sign
		end
	end
	model.Parent = doors
end

local function wall(x1: number, z1: number, x2: number, z2: number, height: number, color: Color3, material: Enum.Material, openings: { any }?)
	local a = Vector3.new(x1, 0, z1)
	local b = Vector3.new(x2, 0, z2)
	local length = (b - a).Magnitude
	local dir = (b - a).Unit
	local function segment(s: number, e: number, y0: number, y1: number)
		if e - s <= 0.01 or y1 - y0 <= 0.01 then
			return
		end
		local mid = a + dir * ((s + e) / 2)
		local cf = CFrame.lookAt(mid + Vector3.new(0, (y0 + y1) / 2, 0), mid + Vector3.new(0, (y0 + y1) / 2, 0) + dir)
		box(cf, Vector3.new(WALL_T, y1 - y0, e - s), color, material)
	end
	local list = openings or {}
	table.sort(list, function(p, q)
		return p.at < q.at
	end)
	local cursor = 0
	for _, o in list do
		local s = o.at - o.width / 2
		local e = o.at + o.width / 2
		segment(cursor, s, 0, height)
		segment(s, e, o.height, height) -- lintel
		cursor = e
		local center = a + dir * o.at
		if o.kind == "barrier" then
			makeBarrier(o.zone, center, dir, o.outward, o.width, o.height)
		elseif o.kind == "door" then
			makeDoor(o.label, o.cost, o.opens, center, dir, o.width, o.height, o.style or "Door")
		end
	end
	segment(cursor, length, 0, height)
end

local function barrier(at: number, zone: string, outward: Vector3)
	return { at = at, width = 6, height = 9, kind = "barrier", zone = zone, outward = outward }
end
local function door(at: number, label: string, cost: number, opens: string, style: string?)
	return { at = at, width = 8, height = 10, kind = "door", label = label, cost = cost, opens = opens, style = style }
end

local N, S, E, W = Vector3.new(0, 0, 1), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0)

-- Tenement (start)
wall(-30, -20, -30, 20, 14, BRICK, Enum.Material.Brick, { barrier(20, "Tenement", W) }) -- west
wall(-30, -20, 30, -20, 14, BRICK, Enum.Material.Brick, { barrier(20, "Tenement", S) }) -- south
wall(-30, 20, 30, 20, 14, BRICK, Enum.Material.Brick, { door(30, "Front Door", 750, "Street") }) -- north, to street
wall(30, -20, 30, 20, 14, PLASTER, Enum.Material.Plaster, { door(20, "Club Back Door", 1000, "Club") }) -- east, to club

-- Velvet Lantern club
wall(30, -20, 80, -20, 14, BRICK_DARK, Enum.Material.Brick, { barrier(25, "Club", S) }) -- south
wall(80, -20, 80, 20, 14, BRICK_DARK, Enum.Material.Brick, { barrier(20, "Club", E) }) -- east
wall(30, 20, 80, 20, 14, BRICK_DARK, Enum.Material.Brick, { door(35, "Stockroom Door", 750, "Alley") }) -- north, to alley

-- Street + alley outer facades (taller, no roof)
wall(-50, 20, -30, 20, 26, BRICK, Enum.Material.Brick)
wall(-50, 20, -50, 80, 26, BRICK, Enum.Material.Brick, { barrier(30, "Street", W) })
wall(-50, 80, 80, 80, 26, BRICK, Enum.Material.Brick, {
	barrier(25, "Street", N),
	barrier(75, "Street", N),
	barrier(115, "Alley", N),
})
wall(80, 20, 80, 80, 26, BRICK_DARK, Enum.Material.Brick, { barrier(30, "Alley", E) })
wall(50, 20, 50, 80, 26, BRICK, Enum.Material.Brick, { door(30, "Alley Gate", 1000, "Alley", "Debris") }) -- street | alley

task.wait()

---------------------------------------------------------------- Floors, roofs, ground

box(CFrame.new(0, 0.1, 0), Vector3.new(60, 0.2, 40), WOOD, Enum.Material.WoodPlanks, geometry, "TenementFloor")
box(CFrame.new(55, 0.1, 0), Vector3.new(50, 0.2, 40), Color3.fromRGB(60, 20, 26), Enum.Material.Carpet, geometry, "ClubFloor")
box(CFrame.new(0, 0.1, 50), Vector3.new(100, 0.2, 60), ASPHALT, Enum.Material.Asphalt, geometry, "StreetRoad")
box(CFrame.new(0, 0.35, 76), Vector3.new(100, 0.3, 6), STONE, Enum.Material.Concrete, geometry, "SidewalkNorth")
box(CFrame.new(0, 0.35, 24), Vector3.new(100, 0.3, 6), STONE, Enum.Material.Concrete, geometry, "SidewalkSouth")
box(CFrame.new(65, 0.1, 50), Vector3.new(30, 0.2, 60), Color3.fromRGB(70, 66, 62), Enum.Material.Cobblestone, geometry, "AlleyGround")
-- Dark ground out where zombies come from
box(CFrame.new(15, 0.05, 30), Vector3.new(220, 0.1, 180), Color3.fromRGB(22, 22, 24), Enum.Material.Ground, geometry, "Outskirts")

box(CFrame.new(0, 14.5, 0), Vector3.new(62, 1, 42), Color3.fromRGB(50, 44, 40), Enum.Material.Wood, geometry, "TenementCeiling")
box(CFrame.new(55, 14.5, 0), Vector3.new(52, 1, 42), Color3.fromRGB(40, 30, 30), Enum.Material.Wood, geometry, "ClubCeiling")

task.wait()

---------------------------------------------------------------- Lights and props

local function lamp(pos: Vector3, range: number, brightness: number, color: Color3, parent: Instance?)
	local bulb = part({
		Name = "Lamp",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1, 1, 1),
		Position = pos,
		Material = Enum.Material.Neon,
		Color = color,
		CanCollide = false,
	}, parent or props)
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness * 1.8
	light.Color = color
	light.Shadows = true
	light.Parent = bulb
	return bulb
end

local function streetLamp(x: number, z: number)
	box(CFrame.new(x, 6, z), Vector3.new(0.6, 12, 0.6), METAL, Enum.Material.Metal, props, "LampPost")
	box(CFrame.new(x, 12.2, z), Vector3.new(1.6, 0.6, 1.6), METAL, Enum.Material.Metal, props, "LampHood")
	lamp(Vector3.new(x, 11.6, z), 28, 1.6, WARM)
end

local function car(x: number, z: number, color: Color3, yaw: number)
	local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw), 0)
	box(cf * CFrame.new(0, 2, 0), Vector3.new(6, 2.2, 14), color, Enum.Material.Metal, props, "CarBody")
	box(cf * CFrame.new(0, 3.9, 1), Vector3.new(5.4, 1.8, 6.5), color, Enum.Material.Metal, props, "CarCabin")
	box(cf * CFrame.new(0, 3.9, 1), Vector3.new(5.5, 1.3, 6.2), Color3.fromRGB(20, 24, 30), Enum.Material.Glass, props, "CarGlass").Transparency = 0.3
	for _, w in { { -3, -4.5 }, { 3, -4.5 }, { -3, 4.5 }, { 3, 4.5 } } do
		box(cf * CFrame.new(w[1], 1.1, w[2]) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(2.2, 0.8, 2.2), Color3.fromRGB(15, 15, 15), Enum.Material.Rubber, props, "Wheel").Shape = Enum.PartType.Cylinder
	end
	lamp((cf * CFrame.new(-2, 2.3, -7.1)).Position, 10, 0.6, Color3.fromRGB(255, 235, 180))
end

local function crate(x: number, z: number, s: number, yaw: number)
	box(CFrame.new(x, s / 2 + 0.2, z) * CFrame.Angles(0, math.rad(yaw), 0), Vector3.new(s, s, s), WOOD_LIGHT, Enum.Material.WoodPlanks, props, "Crate")
end

local function neonSign(text: string, cf: CFrame, size: Vector3, color: Color3)
	local board = box(cf, size, Color3.fromRGB(20, 18, 18), Enum.Material.SmoothPlastic, props, "Sign")
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.Brightness = 2
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.Fondamento
	t.TextColor3 = color
	t.Text = text
	t.Parent = gui
	gui.Parent = board
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Front
	light.Color = color
	light.Range = 14
	light.Brightness = 1.2
	light.Parent = board
end

-- Tenement interior
lamp(Vector3.new(-12, 13, 0), 30, 1.2, WARM)
lamp(Vector3.new(14, 13, 0), 30, 1.2, WARM)
box(CFrame.new(-18, 1.6, 14), Vector3.new(8, 3.2, 3), Color3.fromRGB(70, 40, 40), Enum.Material.Fabric, props, "Couch")
box(CFrame.new(-6, 1.2, 12), Vector3.new(5, 0.4, 3), WOOD, Enum.Material.Wood, props, "Table")
box(CFrame.new(25, 4, -17.5), Vector3.new(8, 8, 2), WOOD, Enum.Material.Wood, props, "Bookshelf")
box(CFrame.new(8, 1.5, -12), Vector3.new(4, 3, 2), METAL, Enum.Material.Metal, props, "Radio")
crate(-22, -12, 3, 10)
crate(-19, -14, 2.5, 35)

-- Club interior
box(CFrame.new(44, 2, 8), Vector3.new(12, 4, 3), Color3.fromRGB(70, 34, 22), Enum.Material.Wood, props, "BarCounter")
box(CFrame.new(44, 4.1, 8), Vector3.new(12.4, 0.3, 3.4), Color3.fromRGB(120, 90, 50), Enum.Material.Marble, props, "BarTop")
box(CFrame.new(44, 4, 18), Vector3.new(14, 8, 1.5), Color3.fromRGB(50, 26, 20), Enum.Material.Wood, props, "BackBar")
box(CFrame.new(42, 1.2, -12), Vector3.new(10, 2.4, 8), Color3.fromRGB(40, 20, 30), Enum.Material.Wood, props, "Stage")
for i = 0, 2 do
	box(CFrame.new(50 + i * 7, 1.5, -6), Vector3.new(3, 0.3, 3), WOOD, Enum.Material.Wood, props, "ClubTable")
	box(CFrame.new(50 + i * 7, 0.8, -6), Vector3.new(0.5, 1.4, 0.5), METAL, Enum.Material.Metal, props, "ClubTableLeg")
end
lamp(Vector3.new(45, 13, 0), 26, 1, Color3.fromRGB(255, 80, 110))
lamp(Vector3.new(68, 13, 0), 26, 1, Color3.fromRGB(255, 160, 90))
neonSign("The Velvet Lantern", CFrame.new(44, 10, 17), Vector3.new(14, 3, 0.3), Color3.fromRGB(255, 70, 120))

-- Street
streetLamp(-35, 27)
streetLamp(0, 73)
streetLamp(35, 27)
streetLamp(-20, 73)
car(-30, 50, Color3.fromRGB(30, 34, 40), 90)
car(20, 58, Color3.fromRGB(70, 20, 22), 80)
crate(40, 70, 3, 15)
crate(43, 72, 2.4, 40)
box(CFrame.new(-44, 2, 40), Vector3.new(3, 4, 6), Color3.fromRGB(40, 70, 50), Enum.Material.Metal, props, "NewsStand")
neonSign("HOTEL MERIDIAN", CFrame.new(-10, 18, 78.8), Vector3.new(20, 4, 0.3), Color3.fromRGB(120, 200, 255))
neonSign("BLACKWATER ST.", CFrame.new(-48.8, 12, 60) * CFrame.Angles(0, math.rad(-90), 0), Vector3.new(12, 2.5, 0.3), Color3.fromRGB(255, 220, 140))

-- Alley
lamp(Vector3.new(78, 12, 40), 26, 1.2, Color3.fromRGB(170, 220, 255))
box(CFrame.new(60, 2.5, 70), Vector3.new(6, 5, 3.5), Color3.fromRGB(40, 60, 40), Enum.Material.Metal, props, "Dumpster")
crate(74, 26, 3, 5)
crate(56, 40, 2.6, 25)
box(CFrame.new(72, 1.5, 62), Vector3.new(2.5, 3, 2.5), METAL, Enum.Material.CorrodedMetal, props, "Barrel").Shape = Enum.PartType.Cylinder

---------------------------------------------------------------- Wall buys (front face points into the room)

local function wallBuy(weapon: string, pos: Vector3, facing: Vector3)
	local p = box(CFrame.lookAt(pos, pos + facing), Vector3.new(5, 3, 0.2), Color3.fromRGB(30, 28, 26), Enum.Material.SmoothPlastic, wallBuys, weapon:gsub("%s", "") .. "Buy")
	p:SetAttribute("Weapon", weapon)
end
wallBuy("Carbine", Vector3.new(-28.9, 6, -8), E) -- Tenement west wall
wallBuy("Shotgun", Vector3.new(-48.9, 6, 66), E) -- Street west facade
wallBuy("SMG", Vector3.new(79.0 - 0.1, 6, -10), W) -- Club east wall
wallBuy("Assault Rifle", Vector3.new(65, 6, 78.9), S) -- Alley north wall

-- Debug teleport points (used by the debug panel), a few studs in front of each zone's wall buy.
local function debugSpawn(zoneId: string, pos: Vector3, facing: Vector3)
	local zone = zones:FindFirstChild(zoneId) :: Instance
	local p = box(CFrame.lookAt(pos, pos + facing), Vector3.new(2, 0.2, 2), Color3.new(), Enum.Material.SmoothPlastic, zone, "DebugSpawn")
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end
debugSpawn("Tenement", Vector3.new(-23, 1, -8), E)
debugSpawn("Street", Vector3.new(-43, 1, 66), E)
debugSpawn("Club", Vector3.new(73, 1, -10), W)
debugSpawn("Alley", Vector3.new(65, 1, 73), S)

---------------------------------------------------------------- Player spawns

for i, xz in { { -8, -6 }, { 8, -6 }, { -8, 6 }, { 8, 6 } } do
	local p = box(CFrame.new(xz[1], 0.5, xz[2]), Vector3.new(3, 1, 3), Color3.new(0, 0, 1), Enum.Material.SmoothPlastic, playerSpawns, "Spawn" .. i)
	p.Transparency = 1
	p.CanCollide = false
end

map.Parent = Workspace
map.WorldPivot = CFrame.new()

---------------------------------------------------------------- Lighting (night, fog)

Lighting.ClockTime = 0.5
Lighting.Brightness = 2
Lighting.Ambient = Color3.fromRGB(70, 70, 86)
Lighting.OutdoorAmbient = Color3.fromRGB(96, 100, 128)
Lighting.EnvironmentDiffuseScale = 0.2
Lighting.EnvironmentSpecularScale = 0.3
local atmo = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
atmo.Density = 0.32
atmo.Offset = 0.1
atmo.Color = Color3.fromRGB(70, 76, 96)
atmo.Decay = Color3.fromRGB(40, 40, 60)
atmo.Glare = 0
atmo.Haze = 2.2
atmo.Parent = Lighting
local cc = Lighting:FindFirstChild("NoirGrade") or Instance.new("ColorCorrectionEffect")
cc.Name = "NoirGrade"
cc.Saturation = -0.35
cc.Contrast = 0.15
cc.TintColor = Color3.fromRGB(235, 230, 255)
cc.Parent = Lighting
local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
bloom.Intensity = 0.6
bloom.Size = 30
bloom.Threshold = 1.2
bloom.Parent = Lighting

return "Built ZombiesMap: " .. barrierCount .. " barricades, " .. #doors:GetChildren() .. " doors, " .. #wallBuys:GetChildren() .. " wall buys"
