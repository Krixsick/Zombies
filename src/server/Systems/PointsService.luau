--!strict
-- Player points (the in-match currency). Truth lives in the player's "Points" attribute;
-- leaderstats mirror it for the player list.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)

local PointsService = {}

local function mirror(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		return
	end
	for _, name in { "Points", "Kills", "Downs" } do
		local value = stats:FindFirstChild(name) :: IntValue?
		if value then
			value.Value = (player:GetAttribute(name) :: number?) or 0
		end
	end
end

function PointsService.setup(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	for _, name in { "Points", "Kills", "Downs" } do
		local value = Instance.new("IntValue")
		value.Name = name
		value.Parent = stats
	end
	stats.Parent = player
	PointsService.reset(player)
	for _, name in { "Points", "Kills", "Downs" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			mirror(player)
		end)
	end
end

function PointsService.reset(player: Player)
	player:SetAttribute("Points", Config.Points.Start)
	player:SetAttribute("Kills", 0)
	player:SetAttribute("Downs", 0)
	player:SetAttribute("Revives", 0)
	mirror(player)
end

function PointsService.get(player: Player): number
	return (player:GetAttribute("Points") :: number?) or 0
end

function PointsService.set(player: Player, amount: number)
	player:SetAttribute("Points", math.max(0, math.floor(amount)))
end

-- Earn points. Applies the team multiplier (for a future double-points power-up).
function PointsService.add(player: Player, amount: number)
	local multiplier = State.get("PointsMultiplier") or 1
	local earned = math.floor(amount * multiplier)
	PointsService.set(player, PointsService.get(player) + earned)
	State.remotes.PointsPopup:FireClient(player, earned)
end

-- Lose a fraction of points (going down, a teammate bleeding out). Rounded to 10.
function PointsService.loseFraction(player: Player, fraction: number)
	local current = PointsService.get(player)
	local loss = math.floor(current * fraction / 10) * 10
	if loss > 0 then
		PointsService.set(player, current - loss)
		State.remotes.PointsPopup:FireClient(player, -loss)
	end
end

function PointsService.trySpend(player: Player, cost: number): boolean
	local current = PointsService.get(player)
	if current < cost then
		State.banner("Not enough points", 1.5, player)
		return false
	end
	PointsService.set(player, current - cost)
	if cost > 0 then
		State.remotes.PointsPopup:FireClient(player, -cost)
	end
	return true
end

function PointsService.addStat(player: Player, name: string, amount: number?)
	player:SetAttribute(name, ((player:GetAttribute(name) :: number?) or 0) + (amount or 1))
end

return PointsService
