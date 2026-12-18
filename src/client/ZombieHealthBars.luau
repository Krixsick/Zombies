--!strict
-- Health bars above zombies. A bar appears when a zombie is first hurt, drains as it takes damage
-- (a pale "chip" trails behind the red fill), fades out if nobody shoots it for a few seconds,
-- and is removed the moment the zombie dies.

local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local ZOMBIE_TAG = "Zombie"

local BAR_STUDS = Vector2.new(3.6, 0.42) -- width, height in studs
local HEIGHT_ABOVE_HEAD = 1.5
local MAX_DISTANCE = 80
local HIDE_AFTER_SECONDS = 5

local BACK_COLOR = Color3.fromRGB(18, 14, 12)
local EDGE_COLOR = Color3.fromRGB(95, 70, 55)
local FILL_COLOR = Color3.fromRGB(180, 24, 24)
local LOW_COLOR = Color3.fromRGB(230, 70, 30) -- fill turns orange-red when nearly dead
local CHIP_COLOR = Color3.fromRGB(235, 215, 170)

local FILL_TWEEN = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CHIP_TWEEN = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE_TWEEN = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local ZombieHealthBars = {}

local bars: { [Model]: { destroy: () -> () } } = {}

local function create(model: Model)
	local humanoid = model:WaitForChild("Humanoid", 5) :: Humanoid?
	local head = model:WaitForChild("Head", 5) :: BasePart?
	if not humanoid or not head or bars[model] or not model:IsDescendantOf(workspace) then
		return
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Adornee = head
	billboard.Size = UDim2.fromScale(BAR_STUDS.X, BAR_STUDS.Y)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, HEIGHT_ABOVE_HEAD, 0)
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = MAX_DISTANCE
	billboard.ResetOnSpawn = false

	local group = Instance.new("CanvasGroup")
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundTransparency = 1
	group.GroupTransparency = 1
	group.Parent = billboard

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = BACK_COLOR
	back.BorderSizePixel = 0
	back.Parent = group
	local stroke = Instance.new("UIStroke")
	stroke.Color = EDGE_COLOR
	stroke.Thickness = 1.5
	stroke.Parent = back

	local chip = Instance.new("Frame")
	chip.Name = "Chip"
	chip.Size = UDim2.fromScale(1, 1)
	chip.BackgroundColor3 = CHIP_COLOR
	chip.BorderSizePixel = 0
	chip.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = FILL_COLOR
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = back

	billboard.Parent = head

	local connections: { RBXScriptConnection } = {}
	local hideToken = 0
	local lastRatio = 1
	local destroyed = false

	local function fade(visible: boolean)
		TweenService:Create(group, if visible then FILL_TWEEN else FADE_TWEEN, {
			GroupTransparency = if visible then 0 else 1,
		}):Play()
	end

	local function update()
		local maxHealth = math.max(humanoid.MaxHealth, 1)
		local ratio = math.clamp(humanoid.Health / maxHealth, 0, 1)
		if ratio >= lastRatio and ratio >= 1 then
			lastRatio = ratio
			return -- full health (spawn): stay hidden
		end

		hideToken += 1
		local token = hideToken

		TweenService:Create(fill, FILL_TWEEN, {
			Size = UDim2.fromScale(ratio, 1),
			BackgroundColor3 = if ratio <= 0.25 then LOW_COLOR else FILL_COLOR,
		}):Play()
		if ratio < lastRatio then
			-- The pale chip waits a beat, then slides down to the fill.
			task.delay(0.25, function()
				if not destroyed and token == hideToken then
					TweenService:Create(chip, CHIP_TWEEN, { Size = UDim2.fromScale(ratio, 1) }):Play()
				end
			end)
		else
			chip.Size = UDim2.fromScale(ratio, 1)
		end
		lastRatio = ratio

		fade(true)
		task.delay(HIDE_AFTER_SECONDS, function()
			if not destroyed and token == hideToken then
				fade(false)
			end
		end)
	end

	table.insert(connections, humanoid.HealthChanged:Connect(update))
	table.insert(connections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update))

	bars[model] = {
		destroy = function()
			destroyed = true
			for _, connection in connections do
				connection:Disconnect()
			end
			billboard:Destroy()
		end,
	}

	-- Joined a zombie that is already hurt.
	if humanoid.Health < humanoid.MaxHealth and humanoid.Health > 0 then
		lastRatio = 1.01
		update()
	end
end

local function remove(model: Instance)
	local bar = bars[model :: Model]
	if bar then
		bars[model :: Model] = nil
		bar.destroy()
	end
end

function ZombieHealthBars.start()
	CollectionService:GetInstanceAddedSignal(ZOMBIE_TAG):Connect(function(instance)
		if instance:IsA("Model") then
			task.spawn(create, instance)
		end
	end)
	-- Zombies lose the tag when they die, which is when the bar goes away.
	CollectionService:GetInstanceRemovedSignal(ZOMBIE_TAG):Connect(remove)
	for _, instance in CollectionService:GetTagged(ZOMBIE_TAG) do
		if instance:IsA("Model") then
			task.spawn(create, instance)
		end
	end
end

return ZombieHealthBars
