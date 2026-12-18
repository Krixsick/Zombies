--!strict
-- Shared game state (replicated as attributes on ReplicatedStorage.ZombiesState),
-- remotes, and a few server-side signals that systems use to talk to each other.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = {}

local function getOrCreate(parent: Instance, className: string, name: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

State.folder = getOrCreate(ReplicatedStorage, "Folder", "ZombiesState")

local remotesFolder = getOrCreate(ReplicatedStorage, "Folder", "ZombiesRemotes")
State.remotes = {
	PointsPopup = getOrCreate(remotesFolder, "RemoteEvent", "PointsPopup") :: RemoteEvent,
	Banner = getOrCreate(remotesFolder, "RemoteEvent", "Banner") :: RemoteEvent,
	Melee = getOrCreate(remotesFolder, "RemoteEvent", "Melee") :: RemoteEvent,
	-- (zombie, hitPosition, damage, region, killed, shooterUserId) -> every client, for hit effects
	ZombieHit = getOrCreate(remotesFolder, "RemoteEvent", "ZombieHit") :: RemoteEvent,
	-- (action, arg) from the debug panel; see DebugService
	Debug = getOrCreate(remotesFolder, "RemoteEvent", "Debug") :: RemoteEvent,
}

-- Server-only signals
State.allPlayersDown = Instance.new("BindableEvent")

function State.set(name: string, value: any)
	State.folder:SetAttribute(name, value)
end

function State.get(name: string): any
	return State.folder:GetAttribute(name)
end

function State.banner(text: string, seconds: number?, player: Player?)
	if player then
		State.remotes.Banner:FireClient(player, text, seconds or 3)
	else
		State.remotes.Banner:FireAllClients(text, seconds or 3)
	end
end

State.set("Phase", "Waiting") -- Waiting | Intermission | Round | GameOver
State.set("Round", 0)
State.set("ZombiesLeft", 0)
State.set("Countdown", 0)

return State
