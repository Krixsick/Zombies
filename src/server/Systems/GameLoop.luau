--!strict
-- The round loop: wait for players -> rounds of zombies with breaks -> game over -> reset.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)
local PlayerService = require(script.Parent.PlayerService)
local MapService = require(script.Parent.MapService)
local BarrierService = require(script.Parent.BarrierService)
local ZombieService = require(script.Parent.ZombieService)

local GameLoop = {}

local rng = Random.new()
local gameOver = false
local queue = 0 -- zombies still to spawn this round
local remaining = 0 -- zombies still to kill this round (queued + alive)
local round = 0

local function setRemaining(n: number)
	remaining = math.max(n, 0)
	State.set("ZombiesLeft", remaining)
end

local function countdown(seconds: number)
	for t = seconds, 1, -1 do
		if gameOver then
			return
		end
		State.set("Countdown", t)
		task.wait(1)
	end
	State.set("Countdown", 0)
end

-- Prefer spawners near players so zombies don't spend the round walking.
local function pickSpawner(): BasePart?
	local spawners = MapService.activeSpawners()
	if #spawners == 0 then
		return nil
	end
	local near: { BasePart } = {}
	for _, spawner in spawners do
		for _, player in PlayerService.standingPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and (root.Position - spawner.Position).Magnitude < 140 then
				table.insert(near, spawner)
				break
			end
		end
	end
	local pool = if #near > 0 then near else spawners
	return pool[rng:NextInteger(1, #pool)]
end

local function lastZombieSprints()
	if round >= Config.Rounds.LastZombieSprintsFrom and remaining == 1 and queue == 0 then
		for _, model in ZombieService.living() do
			ZombieService.makeSprinter(model)
		end
	end
end

local function playRound()
	local playerCount = math.max(#Players:GetPlayers(), 1)
	local total = Config.zombieCount(round, playerCount)
	local health = Config.zombieHealth(round)
	local gap = Config.spawnGap(round, playerCount)

	queue = total
	setRemaining(total)
	State.set("Phase", "Round")
	State.banner("ROUND " .. round, 3)

	while not gameOver and remaining > 0 do
		if queue > 0 and ZombieService.aliveCount() < Config.Rounds.MaxAlive and not State.get("DebugPauseSpawns") then
			local spawner = pickSpawner()
			if spawner then
				local kind = Config.rollSpeed(round, rng)
				if round >= Config.Rounds.LastZombieSprintsFrom and remaining == 1 then
					kind = "Sprint"
				end
				queue -= 1
				ZombieService.spawn(spawner, health, kind)
				task.wait(gap)
				continue
			end
		end
		task.wait(0.2)
	end
end

local function resetGame()
	ZombieService.clearAll()
	MapService.reset()
	BarrierService.rebuildAll()
	State.set("InstaKill", false)
	State.set("PointsMultiplier", 1)
	PlayerService.resetForNewGame()
end

-- Debug: end the current round right away.
function GameLoop.skipRound()
	if State.get("Phase") ~= "Round" then
		return
	end
	queue = 0
	ZombieService.clearAll()
	setRemaining(0)
end

function GameLoop.run()
	ZombieService.onKilled = function()
		setRemaining(remaining - 1)
		lastZombieSprints()
	end
	ZombieService.onDespawned = function()
		-- Stuck or fell: send it back to the queue.
		if State.get("Phase") == "Round" then
			queue += 1
		end
	end
	State.allPlayersDown.Event:Connect(function()
		gameOver = true
	end)

	while true do
		-- Wait for at least one player in the world.
		State.set("Phase", "Waiting")
		while #PlayerService.standingPlayers() == 0 do
			task.wait(0.5)
		end

		gameOver = false
		round = 0
		State.set("Round", 0)
		State.set("Phase", "Intermission")
		countdown(Config.Rounds.FirstRoundDelay)

		while not gameOver do
			round += 1
			State.set("Round", round)
			BarrierService.onRoundStart()
			PlayerService.respawnDead(round)
			playRound()
			if gameOver then
				break
			end
			State.set("Phase", "Intermission")
			countdown(Config.Rounds.BreakSeconds)
		end

		-- Game over
		State.set("Phase", "GameOver")
		State.set("FinalRound", round)
		ZombieService.clearAll()
		queue = 0
		setRemaining(0)
		local s = if round == 1 then "" else "S"
		State.banner("GAME OVER\nYOU SURVIVED " .. round .. " ROUND" .. s, Config.Rounds.GameOverScreenSeconds)
		task.wait(Config.Rounds.GameOverScreenSeconds)
		resetGame()
	end
end

return GameLoop
