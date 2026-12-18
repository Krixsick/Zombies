--!strict
-- Boarded windows/doorways that zombies tear down and players rebuild for points.
--
-- Each barrier is a Model in Map.Barriers with:
--   Boards (Folder of BaseParts)  - visual boards, no collision
--   Outside (BasePart)            - where zombies stand while tearing boards
--   Inside (BasePart)             - where zombies step to after breaking in; rebuild prompt lives here
--   Blocker (BasePart)            - invisible wall that only blocks players

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)
local PointsService = require(script.Parent.PointsService)

local BarrierService = {}

type BarrierData = {
	model: Model,
	boards: { BasePart },
	homes: { [BasePart]: CFrame },
	intact: { [BasePart]: boolean },
	prompt: ProximityPrompt,
}

local barriers: { [Model]: BarrierData } = {}
local isPlayerBlocked: ((Player) -> boolean)? = nil

-- check(player) returns true when the player is NOT allowed to rebuild (e.g. downed).
function BarrierService.setBlockedCheck(check: (Player) -> boolean)
	isPlayerBlocked = check
end

local function updatePrompt(data: BarrierData)
	data.prompt.Enabled = BarrierService.intactCount(data.model) < #data.boards
end

function BarrierService.intactCount(model: Model): number
	local data = barriers[model]
	if not data then
		return 0
	end
	local n = 0
	for _, board in data.boards do
		if data.intact[board] then
			n += 1
		end
	end
	return n
end

-- Called by zombies at the window. Each barrier loses at most one board per BoardTearSeconds,
-- however many zombies are pulling at it.
function BarrierService.tryTear(model: Model): boolean
	local now = os.clock()
	if now - ((model:GetAttribute("LastTear") :: number?) or 0) < Config.Zombie.BoardTearSeconds then
		return false
	end
	model:SetAttribute("LastTear", now)
	return BarrierService.tearOne(model)
end

function BarrierService.tearOne(model: Model): boolean
	local data = barriers[model]
	if not data then
		return false
	end
	-- Tear from the last intact board backwards.
	for i = #data.boards, 1, -1 do
		local board = data.boards[i]
		if data.intact[board] then
			data.intact[board] = false
			local outside = model:FindFirstChild("Outside") :: BasePart?
			local away = outside and (outside.CFrame * CFrame.new(0, -2, 0)) or board.CFrame * CFrame.new(0, -3, 0)
			local tween = TweenService:Create(board, TweenInfo.new(0.35), { CFrame = away, Transparency = 1 })
			tween:Play()
			updatePrompt(data)
			return true
		end
	end
	return false
end

function BarrierService.rebuildOne(model: Model): boolean
	local data = barriers[model]
	if not data then
		return false
	end
	for _, board in data.boards do
		if not data.intact[board] then
			data.intact[board] = true
			board.Transparency = 0
			local tween = TweenService:Create(board, TweenInfo.new(0.25, Enum.EasingStyle.Back), { CFrame = data.homes[board] })
			tween:Play()
			updatePrompt(data)
			return true
		end
	end
	return false
end

function BarrierService.rebuildAll()
	for model in barriers do
		while BarrierService.rebuildOne(model) do
		end
	end
end

function BarrierService.brokenCount(): number
	local n = 0
	for model, data in barriers do
		if BarrierService.intactCount(model) < #data.boards then
			n += 1
		end
	end
	return n
end

local function rebuildCap(): number
	local round = State.get("Round") or 1
	return math.min(Config.Points.RebuildCapPerRound * round, Config.Points.RebuildCapMax)
end

function BarrierService.onRoundStart()
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RebuildPointsThisRound", 0)
	end
end

local function setupBarrier(model: Model)
	local boardsFolder = model:FindFirstChild("Boards")
	local inside = model:FindFirstChild("Inside") :: BasePart?
	if not boardsFolder or not inside then
		warn("Barrier is missing Boards or Inside:", model:GetFullName())
		return
	end

	local boards: { BasePart } = {}
	for _, child in boardsFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(boards, child)
		end
	end
	table.sort(boards, function(a: BasePart, b: BasePart)
		return a.Name < b.Name
	end)

	local data: BarrierData = {
		model = model,
		boards = boards,
		homes = {},
		intact = {},
		prompt = Instance.new("ProximityPrompt"),
	}
	for _, board in boards do
		board.Anchored = true
		board.CanCollide = false
		board.CanQuery = false -- bullets pass through boards
		data.homes[board] = board.CFrame
		data.intact[board] = true
	end

	local blocker = model:FindFirstChild("Blocker") :: BasePart?
	if blocker then
		blocker.Transparency = 1
		blocker.CanCollide = true
		blocker.CanQuery = false
		blocker.CollisionGroup = "PlayerBlockers"
	end
	for _, name in { "Outside", "Inside" } do
		local part = model:FindFirstChild(name) :: BasePart?
		if part then
			part.Transparency = 1
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end

	local prompt = data.prompt
	prompt.ActionText = "Hold to rebuild"
	prompt.ObjectText = "Barrier"
	prompt.HoldDuration = 0 -- press and hold: Triggered on press, TriggerEnded on release
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = inside

	-- While a player holds E, put a board back every RebuildHoldSeconds until the window is full,
	-- they let go, walk away or get downed.
	local holding: { [Player]: boolean } = {}
	prompt.Triggered:Connect(function(player: Player)
		if holding[player] then
			return
		end
		holding[player] = true
		task.spawn(function()
			while holding[player] and player.Parent do
				if isPlayerBlocked and (isPlayerBlocked :: (Player) -> boolean)(player) then
					break
				end
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root or (root.Position - inside.Position).Magnitude > prompt.MaxActivationDistance + 2 then
					break
				end
				task.wait(Config.Barrier.RebuildHoldSeconds)
				if not holding[player] then
					break
				end
				if not BarrierService.rebuildOne(model) then
					break -- full
				end
				local earned = (player:GetAttribute("RebuildPointsThisRound") :: number?) or 0
				if earned < rebuildCap() then
					player:SetAttribute("RebuildPointsThisRound", earned + Config.Points.RebuildBoard)
					PointsService.add(player, Config.Points.RebuildBoard)
				end
			end
			holding[player] = nil
		end)
	end)
	prompt.TriggerEnded:Connect(function(player: Player)
		holding[player] = nil
	end)

	barriers[model] = data
end

function BarrierService.init(map: Instance)
	local folder = map:FindFirstChild("Barriers")
	if not folder then
		warn("Map has no Barriers folder")
		return
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") then
			setupBarrier(model)
		end
	end
end

return BarrierService
