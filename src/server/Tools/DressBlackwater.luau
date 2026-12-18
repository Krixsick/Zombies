--!nocheck
-- Studio-only: dresses up workspace.ZombiesMap after BuildBlackwaterMap has run.
-- Cobblestone street, lit facade windows, cornices, a theatre marquee with bulbs, awnings,
-- a brick arch over the alley, litter and puddles, and props from ServerStorage.MapProps
-- (original meshes made with Studio's mesh generator: Sedan, GasLamp, Bench, Newsstand,
-- Hydrant, TrashCan). Safe to run again: it clears its own folder first.
--
-- Run from the command bar:
--   require(game.ServerScriptService.Server.Tools.DressBlackwater:Clone())

local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")

local map = workspace:WaitForChild("ZombiesMap")
local geometry = map:WaitForChild("Geometry")
local oldProps = map:FindFirstChild("Props")

local existing = map:FindFirstChild("Dressing")
if existing then
	existing:Destroy()
end
local dressing = Instance.new("Folder")
dressing.Name = "Dressing"
dressing.Parent = map

local rng = Random.new(1947)

local function part(cf: CFrame, size: Vector3, color: Color3, material: Enum.Material, parent: Instance, name: string?): Part
	local p = Instance.new("Part")
	p.Name = name or "Part"
	p.Anchored = true
	p.CFrame = cf
	p.Size = size
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function decor(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = dressing
	return f
end

local WARM = Color3.fromRGB(255, 196, 120)
local STONE = Color3.fromRGB(92, 84, 78)
local TRIM = Color3.fromRGB(70, 58, 50)

---------------------------------------------------------------- Ground

for _, p in geometry:GetChildren() do
	if p:IsA("BasePart") then
		if p.Name == "StreetRoad" then
			p.Material = Enum.Material.Cobblestone
			p.Color = Color3.fromRGB(88, 80, 74)
		elseif p.Name == "AlleyGround" then
			p.Color = Color3.fromRGB(78, 72, 66)
		elseif p.Name == "SidewalkNorth" or p.Name == "SidewalkSouth" then
			p.Material = Enum.Material.Slate
			p.Color = Color3.fromRGB(120, 112, 104)
		end
	end
end

-- Curbs along both sidewalks
local curbs = folder("Curbs")
for _, z in { 27, 73 } do
	local c = part(CFrame.new(0, 0.35, z), Vector3.new(100, 0.5, 0.6), Color3.fromRGB(140, 132, 122), Enum.Material.Concrete, curbs, "Curb")
	decor(c)
end

-- Puddles that catch the lamplight
local puddles = folder("Puddles")
for i = 1, 9 do
	local x = rng:NextNumber(-45, 45)
	local z = rng:NextNumber(32, 68)
	local p = part(CFrame.new(x, 0.08, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), Vector3.new(rng:NextNumber(3, 7), 0.05, rng:NextNumber(2, 5)), Color3.fromRGB(20, 22, 28), Enum.Material.Glass, puddles, "Puddle")
	p.Reflectance = 0.35
	p.Transparency = 0.15
	decor(p)
end

-- Loose newspaper pages
local litter = folder("Litter")
for i = 1, 40 do
	local x = rng:NextNumber(-48, 78)
	local z = rng:NextNumber(22, 78)
	local p = part(CFrame.new(x, 0.06, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), Vector3.new(rng:NextNumber(0.8, 1.6), 0.03, rng:NextNumber(1, 2)), Color3.fromRGB(200, 192, 170), Enum.Material.SmoothPlastic, litter, "Paper")
	decor(p)
end

---------------------------------------------------------------- Facades

-- A facade runs along a wall face. origin = bottom-left corner on the face, right = direction along
-- the wall, out = direction from the wall into the street.
local facades = folder("Facades")

local function windowRow(origin: Vector3, right: Vector3, out: Vector3, length: number, y: number, spacing: number, litChance: number)
	local count = math.floor(length / spacing)
	local start = (length - (count - 1) * spacing) / 2
	for i = 0, count - 1 do
		local center = origin + right * (start + i * spacing) + Vector3.new(0, y, 0) + out * 0.15
		local cf = CFrame.lookAt(center, center + out)
		-- frame, glass, sill
		local frame = part(cf, Vector3.new(3, 4.2, 0.3), TRIM, Enum.Material.Wood, facades, "WindowFrame")
		decor(frame)
		local lit = rng:NextNumber() < litChance
		local glass = part(cf * CFrame.new(0, 0, -0.1), Vector3.new(2.4, 3.6, 0.2), if lit then WARM else Color3.fromRGB(24, 26, 34), if lit then Enum.Material.Neon else Enum.Material.Glass, facades, "WindowGlass")
		decor(glass)
		if lit then
			glass.Transparency = 0.25
			-- some lit windows have a drawn blind
			if rng:NextNumber() < 0.5 then
				local blind = part(cf * CFrame.new(0, 0.9, -0.22), Vector3.new(2.4, 1.6, 0.05), Color3.fromRGB(150, 110, 70), Enum.Material.Fabric, facades, "Blind")
				decor(blind)
			end
		end
		local mullion = part(cf * CFrame.new(0, 0, -0.25), Vector3.new(0.15, 3.6, 0.1), TRIM, Enum.Material.Wood, facades, "Mullion")
		decor(mullion)
		local sill = part(cf * CFrame.new(0, -2.2, -0.3), Vector3.new(3.4, 0.25, 0.6), STONE, Enum.Material.Concrete, facades, "Sill")
		decor(sill)
	end
end

local function cornice(origin: Vector3, right: Vector3, out: Vector3, length: number, y: number)
	local center = origin + right * (length / 2) + Vector3.new(0, y, 0) + out * 0.5
	local cf = CFrame.lookAt(center, center + out)
	decor(part(cf, Vector3.new(length, 0.8, 1), STONE, Enum.Material.Concrete, facades, "Cornice"))
	decor(part(cf * CFrame.new(0, -0.7, -0.2), Vector3.new(length, 0.4, 0.6), STONE, Enum.Material.Concrete, facades, "CorniceLip"))
end

-- North side of the street (wall face at z = 79, facing -Z)
local northOrigin = Vector3.new(-50, 0, 79)
local right = Vector3.new(1, 0, 0)
local north = Vector3.new(0, 0, -1)
windowRow(northOrigin, right, north, 100, 13, 6, 0.35)
windowRow(northOrigin, right, north, 100, 19, 6, 0.3)
cornice(northOrigin, right, north, 100, 24.6)
cornice(northOrigin, right, north, 100, 10)

-- West end wall (face at x = -49, facing +X)
windowRow(Vector3.new(-49, 0, 80), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), 60, 13, 6, 0.3)
windowRow(Vector3.new(-49, 0, 80), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), 60, 19, 6, 0.3)
cornice(Vector3.new(-49, 0, 80), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), 60, 24.6)

-- East end wall (face at x = 49, facing -X)
windowRow(Vector3.new(49, 0, 20), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), 60, 13, 6, 0.3)
windowRow(Vector3.new(49, 0, 20), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), 60, 19, 6, 0.3)
cornice(Vector3.new(49, 0, 20), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), 60, 24.6)

---------------------------------------------------------------- Theatre marquee

local marquee = Instance.new("Model")
marquee.Name = "Marquee"
marquee.Parent = dressing
do
	local center = Vector3.new(22, 11.5, 76)
	local cf = CFrame.lookAt(center, center + north)
	local box = part(cf, Vector3.new(16, 3.2, 4), Color3.fromRGB(40, 30, 28), Enum.Material.Metal, marquee, "Box")
	decor(box)
	-- lettered boards on the front and both sides
	local function board(offset: CFrame, width: number, lines: string)
		local b = part(cf * offset, Vector3.new(width, 2.2, 0.15), Color3.fromRGB(245, 236, 210), Enum.Material.Neon, marquee, "Board")
		decor(b)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.TextColor3 = Color3.fromRGB(30, 20, 20)
		text.Font = Enum.Font.Bodoni
		text.TextScaled = true
		text.Text = lines
		text.Parent = gui
		gui.Parent = b
	end
	board(CFrame.new(0, 0, -2.05), 15, "MIDNIGHT ON MERCER ST.\nLATE SHOW 11:45")
	-- bulb rows along the top and bottom edges of the front
	for row = -1, 1, 2 do
		for i = -7.5, 7.5, 0.75 do
			local bulb = part(cf * CFrame.new(i, row * 1.5, -2.1), Vector3.new(0.3, 0.3, 0.3), Color3.fromRGB(255, 220, 150), Enum.Material.Neon, marquee, "Bulb")
			bulb.Shape = Enum.PartType.Ball
			decor(bulb)
		end
	end
	-- vertical blade sign above the marquee
	local blade = part(CFrame.new(22, 18.5, 77.5) * CFrame.Angles(0, math.rad(90), 0), Vector3.new(3, 9, 0.6), Color3.fromRGB(120, 20, 24), Enum.Material.Metal, marquee, "Blade")
	decor(blade)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.TextColor3 = Color3.fromRGB(255, 225, 160)
		text.Font = Enum.Font.Bodoni
		text.TextScaled = true
		text.Text = "R\nO\nX\nY"
		text.Parent = gui
		gui.Parent = blade
	end
	local glow = Instance.new("SurfaceLight")
	glow.Face = Enum.NormalId.Bottom
	glow.Color = WARM
	glow.Brightness = 3
	glow.Range = 18
	glow.Angle = 120
	glow.Parent = box
	local spill = Instance.new("PointLight")
	spill.Color = WARM
	spill.Brightness = 1.5
	spill.Range = 16
	spill.Parent = box
end

---------------------------------------------------------------- Awnings over the north shopfronts

local awnings = folder("Awnings")
local function awning(x: number, width: number, a: Color3, b: Color3)
	local stripes = math.floor(width / 1)
	for i = 0, stripes - 1 do
		local sx = x - width / 2 + 0.5 + i
		local cf = CFrame.new(sx, 9, 77.4) * CFrame.Angles(math.rad(-25), 0, 0)
		decor(part(cf, Vector3.new(1, 0.15, 3.4), if i % 2 == 0 then a else b, Enum.Material.Fabric, awnings, "Stripe"))
	end
end
awning(-36, 8, Color3.fromRGB(120, 30, 30), Color3.fromRGB(220, 210, 190))
awning(-2, 8, Color3.fromRGB(30, 70, 50), Color3.fromRGB(220, 210, 190))
awning(36, 8, Color3.fromRGB(40, 50, 90), Color3.fromRGB(220, 210, 190))

---------------------------------------------------------------- Brick arch over the alley

local arch = Instance.new("Model")
arch.Name = "AlleyArch"
arch.Parent = dressing
do
	local z = 56
	local brick = Color3.fromRGB(110, 60, 45)
	part(CFrame.new(52.5, 9, z), Vector3.new(3, 18, 3), brick, Enum.Material.Brick, arch, "PillarWest")
	part(CFrame.new(77.5, 9, z), Vector3.new(3, 18, 3), brick, Enum.Material.Brick, arch, "PillarEast")
	-- semicircle of voussoirs between the pillars
	local radius, cx, cy = 11, 65, 15
	local segments = 14
	for i = 0, segments - 1 do
		local a0 = math.pi * i / segments
		local a1 = math.pi * (i + 1) / segments
		local mid = (a0 + a1) / 2
		local pos = Vector3.new(cx + math.cos(mid) * (radius + 1), cy + math.sin(mid) * (radius + 1), z)
		local len = 2 * (radius + 1) * math.sin((a1 - a0) / 2) + 0.2
		local cf = CFrame.new(pos) * CFrame.Angles(0, 0, mid + math.pi / 2)
		part(cf, Vector3.new(len, 2, 3), brick, Enum.Material.Brick, arch, "Voussoir")
	end
	part(CFrame.new(65, 28, z), Vector3.new(28, 2, 3.4), STONE, Enum.Material.Concrete, arch, "Coping")
	local lantern = part(CFrame.new(65, 25.6, z - 1.8), Vector3.new(0.8, 1.2, 0.8), WARM, Enum.Material.Neon, arch, "Lantern")
	decor(lantern)
	local light = Instance.new("PointLight")
	light.Color = WARM
	light.Range = 22
	light.Brightness = 1.6
	light.Parent = lantern
end

---------------------------------------------------------------- Props

local library = ServerStorage:FindFirstChild("MapProps")
local propFolder = folder("Props")

local function place(name: string, cf: CFrame, light: boolean?)
	local template = library and library:FindFirstChild(name)
	if not template then
		warn("DressBlackwater: missing ServerStorage.MapProps." .. name)
		return nil
	end
	local p = template:Clone()
	p:PivotTo(cf)
	p.Parent = propFolder
	if light then
		local _, size = p:GetBoundingBox()
		local bulb = part(cf * CFrame.new(0, size.Y / 2 - 1.6, 0), Vector3.new(0.6, 0.8, 0.6), WARM, Enum.Material.Neon, p, "Glow")
		decor(bulb)
		bulb.Transparency = 0.2
		local l = Instance.new("PointLight")
		l.Color = WARM
		l.Range = 24
		l.Brightness = 1.8
		l.Shadows = true
		l.Parent = bulb
	end
	return p
end

-- Old blocky placeholder cars and lamp posts go away when the real props exist.
if library and oldProps then
	for _, child in oldProps:GetChildren() do
		local n = child.Name
		if n == "CarBody" or n == "CarCabin" or n == "CarGlass" or n == "Wheel" or n == "LampPost" or n == "LampHood" or n == "NewsStand" then
			child:Destroy()
		elseif n == "Lamp" and child:IsA("BasePart") then
			-- old street lamp heads and car headlights (street area only; rooms keep theirs)
			local pos = child.Position
			if pos.X < 50 and pos.Z > 20 and pos.Z < 80 then
				child:Destroy()
			end
		end
	end
end

-- Generated meshes come out a little small for some props.
local SCALE = { Sedan = 1.4, Newsstand = 1.25, Bench = 1.2 }

local function onGround(name: string, x: number, z: number, yaw: number, light: boolean?)
	local template = library and library:FindFirstChild(name)
	if not template then
		return
	end
	local p = place(name, CFrame.new(x, 50, z) * CFrame.Angles(0, math.rad(yaw), 0), light)
	if p and SCALE[name] then
		p:ScaleTo(SCALE[name])
	end
	if p then
		-- sit the bounding box on the ground, centred on (x, z)
		local box, size = p:GetBoundingBox()
		p:PivotTo(p:GetPivot() + Vector3.new(x - box.X, size.Y / 2 + 0.05 - box.Y, z - box.Z))
	end
	return p
end

-- Gas lamps along both sidewalks
for _, x in { -40, -16, 8, 32 } do
	onGround("GasLamp", x, 74.5, 0, true)
	onGround("GasLamp", x + 12, 25.5, 180, true)
end
-- Wrecked cars in the street
onGround("Sedan", -22, 46, 74)
onGround("Sedan", 26, 58, -100)
-- Street furniture
onGround("Bench", -28, 75.5, 180)
onGround("Bench", 14, 75.5, 180)
onGround("Newsstand", 40, 74, 180)
onGround("Hydrant", -8, 72.8, 0)
onGround("Hydrant", 44, 26.8, 0)
onGround("TrashCan", -45, 25, 20)
onGround("TrashCan", 4, 75, 0)
onGround("TrashCan", 70, 76, 0)
onGround("TrashCan", 56, 30, 0)

---------------------------------------------------------------- Lighting: warmer, smokier night

Lighting.Ambient = Color3.fromRGB(62, 56, 60)
Lighting.OutdoorAmbient = Color3.fromRGB(86, 82, 104)
local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
if atmo then
	atmo.Color = Color3.fromRGB(96, 86, 88)
	atmo.Decay = Color3.fromRGB(60, 46, 46)
	atmo.Density = 0.36
end
local grade = Lighting:FindFirstChild("NoirGrade") :: ColorCorrectionEffect?
if grade then
	grade.Saturation = -0.15
	grade.Contrast = 0.2
	grade.TintColor = Color3.fromRGB(255, 240, 225)
end

return "Dressed ZombiesMap"
