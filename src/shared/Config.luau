--!strict
-- All tuning numbers for the zombies mode live here.
-- Values marked [SHEET] come from the design sheet; [ASSUMPTION] values are placeholders to tune.

local Config = {}

---------------------------------------------------------------- Points
Config.Points = {
	Start = 0, -- overrides the sheet's 500 (our choice)
	Hit = 10, -- [SHEET] any non-lethal bullet hit
	KillLimb = 50, -- [SHEET]
	KillBody = 60, -- [SHEET]
	KillNeck = 70, -- [SHEET] (no separate neck part on R15; unused for now)
	KillHead = 100, -- [SHEET]
	KillMelee = 130, -- [SHEET]
	RebuildBoard = 10, -- [SHEET]
	RebuildCapPerRound = 50, -- [SHEET] cap = 50 x round ...
	RebuildCapMax = 500, -- [SHEET] ... max 500
	DownLossFraction = 0.05, -- [SHEET] points you lose when you go down
	BleedOutTeamLossFraction = 0.10, -- [SHEET] each teammate loses this when you bleed out
	RespawnTopUp = 1500, -- [SHEET] respawn topped up to 1,500 if past round 6
	RespawnTopUpFromRound = 7,
}

---------------------------------------------------------------- Rounds
Config.Rounds = {
	MaxAlive = 24, -- [SHEET]
	BreakSeconds = 10, -- [SHEET]
	FirstRoundDelay = 5, -- [ASSUMPTION]
	SpawnGapShrink = 0.95, -- [SHEET] 5% shorter per round
	SpawnGapMin = 0.1, -- [SHEET]
	-- [SHEET] spawn gap in round 1, by player count (1..4)
	SpawnGapRound1 = { 2, 1.5, 0.89, 0.67 },
	-- Health: [SHEET] 150 in round 1, +100 per round to round 9, then +10% per round
	HealthStart = 150,
	HealthLinearStep = 100,
	HealthLinearUntil = 9,
	HealthGrowth = 1.1,
	HealthCap = 2_000_000_000,
	AllSprintFromRound = 18, -- [SHEET]
	LastZombieSprintsFrom = 4, -- [SHEET]
	GameOverScreenSeconds = 12, -- [ASSUMPTION]
}

-- [SHEET] Zombies per normal round, rounds 1..40, columns = 1,2,3,4 players.
Config.ZombieCounts = {
	{ 6, 7, 9, 10 }, { 8, 9, 10, 12 }, { 13, 15, 18, 21 }, { 18, 21, 25, 29 }, { 24, 27, 32, 37 },
	{ 27, 31, 38, 45 }, { 28, 32, 40, 49 }, { 28, 33, 43, 52 }, { 29, 34, 45, 56 }, { 33, 42, 60, 78 },
	{ 34, 45, 67, 89 }, { 36, 49, 75, 101 }, { 39, 54, 84, 115 }, { 41, 59, 94, 129 }, { 44, 64, 105, 145 },
	{ 47, 70, 116, 162 }, { 50, 76, 128, 180 }, { 53, 82, 140, 198 }, { 56, 88, 153, 218 }, { 60, 96, 168, 240 },
	{ 63, 103, 182, 262 }, { 67, 111, 198, 285 }, { 71, 119, 214, 309 }, { 75, 127, 231, 335 }, { 80, 136, 249, 361 },
	{ 84, 145, 267, 389 }, { 89, 155, 286, 417 }, { 94, 165, 306, 447 }, { 99, 175, 326, 478 }, { 105, 186, 348, 510 },
	{ 110, 196, 369, 542 }, { 116, 208, 392, 576 }, { 122, 220, 416, 612 }, { 128, 232, 440, 648 }, { 134, 244, 465, 685 },
	{ 140, 257, 490, 723 }, { 147, 270, 516, 763 }, { 153, 283, 543, 803 }, { 160, 297, 571, 845 }, { 168, 312, 600, 888 },
}

-- [SHEET] Speed mix by round: { round, walkers, runners, sprinters }. Uses the closest listed round at or below.
Config.SpeedMix = {
	{ 1, 1.0, 0.0, 0.0 },
	{ 2, 0.8, 0.2, 0.0 },
	{ 3, 0.69, 0.31, 0.0 },
	{ 4, 0.57, 0.43, 0.0 },
	{ 5, 0.46, 0.54, 0.0 },
	{ 6, 0.34, 0.66, 0.0 },
	{ 7, 0.23, 0.77, 0.0 },
	{ 8, 0.11, 0.89, 0.0 },
	{ 9, 0.0, 1.0, 0.0 },
	{ 10, 0.0, 0.89, 0.11 },
	{ 12, 0.0, 0.66, 0.34 },
	{ 15, 0.0, 0.31, 0.69 },
	{ 18, 0.0, 0.0, 1.0 },
}

---------------------------------------------------------------- Zombies
Config.Zombie = {
	WalkSpeed = 7, -- [ASSUMPTION]
	RunSpeed = 13, -- [ASSUMPTION]
	SprintSpeed = 19, -- [ASSUMPTION] a bit slower than a sprinting player
	AttackRange = 4.5, -- [ASSUMPTION]
	AttackDamage = 45, -- [ASSUMPTION] 3 hits downs a 100 HP player
	AttackCooldown = 1.2, -- [ASSUMPTION]
	BoardTearSeconds = 1.5, -- [ASSUMPTION] time to rip one board
	HeadshotMultiplier = 2, -- [ASSUMPTION] default for guns without their own "headshot" in Config.Weapons
	CorpseSeconds = 4, -- ragdoll stays this long, then fades out
	RepathSeconds = 0.6,
}

---------------------------------------------------------------- Players
Config.Player = {
	MaxHealth = 100, -- [SHEET] base 100
	-- Height of the head's center above the floor. Players are scaled to this on spawn so every
	-- avatar is as tall as a zombie (default R15 zombie measures 4.78; update if the zombie rig changes).
	EyeHeight = 4.78,
	WalkSpeed = 16,
	SprintSpeed = 27, -- [ASSUMPTION]
	RegenDelay = 4, -- [ASSUMPTION] seconds without damage before healing
	RegenPerSecond = 40, -- [ASSUMPTION]
	DownedWalkSpeed = 3,
	ReviveSeconds = 3, -- [SHEET]
	BleedOutSeconds = 45, -- [SHEET]
	MeleeDamage = 150, -- [ASSUMPTION] one-hit kill in round 1
	MeleeRange = 7.5, -- reaches zombies standing at a window
	MeleeCooldown = 0.9,
	MaxGuns = 2,
	StartingWeapon = "Pistol",
}

---------------------------------------------------------------- Barriers
---------------------------------------------------------------- Debug
-- The debug panel (F2) works in Studio playtests and for the place owner.
-- Add other testers' user ids here to let them use it in live servers.
Config.Debug = {
	AllowedUserIds = {} :: { number },
}

Config.Barrier = {
	RebuildHoldSeconds = 0.6, -- [ASSUMPTION] seconds per board while holding E
}

---------------------------------------------------------------- Weapons
-- Template = which tool in ServerStorage.WeaponTemplates to clone (one per gun, built from the Blaster template with its own model).
-- Stats override the template's attributes. Ammo refill cost = half the price, rounded up to 10 [SHEET].
export type WeaponDef = {
	Template: string,
	Cost: number,
	damage: number,
	magazineSize: number,
	reserve: number,
	rateOfFire: number,
	fireMode: string,
	spread: number,
	raysPerShot: number,
	reloadTime: number,
	-- Camera recoil per shot (degrees per second, X = sideways, Y = up), random between min and max.
	recoilMin: Vector2,
	recoilMax: Vector2,
	-- How hard the gun kicks back on screen.
	kick: number,
	-- Damage multipliers by where the bullet lands. Left out = Zombie.HeadshotMultiplier for the head, x1 elsewhere.
	headshot: number?,
	chest: number?,
	stomach: number?,
}

Config.Weapons = {
	-- MR6 (starting pistol): damage, mag, reserve, fire rate and mode from the sheet's "Weapon damage" tab.
	Pistol = {
		Template = "Pistol", Cost = 0,
		damage = 20, magazineSize = 8, reserve = 80, rateOfFire = 500, fireMode = "Semi",
		spread = 1.5, raysPerShot = 1, reloadTime = 1.2,
		recoilMin = Vector2.new(-3, 14), recoilMax = Vector2.new(3, 20), kick = 6,
		headshot = 3.5, chest = 1.25, stomach = 1.1,
	},
	Carbine = {
		Template = "Carbine", Cost = 500,
		damage = 90, magazineSize = 10, reserve = 60, rateOfFire = 300, fireMode = "Semi",
		spread = 0.8, raysPerShot = 1, reloadTime = 1.6,
		recoilMin = Vector2.new(-3, 22), recoilMax = Vector2.new(3, 30), kick = 9,
	},
	Shotgun = {
		Template = "Shotgun", Cost = 900,
		damage = 35, magazineSize = 6, reserve = 36, rateOfFire = 90, fireMode = "Semi",
		spread = 7, raysPerShot = 6, reloadTime = 2.2,
		recoilMin = Vector2.new(-5, 38), recoilMax = Vector2.new(5, 48), kick = 14,
	},
	SMG = {
		Template = "SMG", Cost = 1000,
		damage = 25, magazineSize = 32, reserve = 192, rateOfFire = 800, fireMode = "Auto",
		spread = 2.5, raysPerShot = 1, reloadTime = 1.6,
		recoilMin = Vector2.new(-4, 5), recoilMax = Vector2.new(4, 9), kick = 4,
	},
	["Assault Rifle"] = {
		Template = "Assault Rifle", Cost = 1200,
		damage = 40, magazineSize = 30, reserve = 180, rateOfFire = 600, fireMode = "Auto",
		spread = 1.5, raysPerShot = 1, reloadTime = 2,
		recoilMin = Vector2.new(-3, 7), recoilMax = Vector2.new(3, 11), kick = 5,
	},
} :: { [string]: WeaponDef }

function Config.ammoCost(weaponName: string): number
	local def = Config.Weapons[weaponName]
	if not def then
		return 0
	end
	return math.ceil((def.Cost / 2) / 10) * 10
end

---------------------------------------------------------------- Helpers
-- Damage multiplier for a bullet from this gun. zone = "Head", "Chest", "Stomach" or "Limb".
function Config.damageMultiplier(weaponName: string?, zone: string): number
	local def = if weaponName then Config.Weapons[weaponName] else nil
	if zone == "Head" then
		return (def and def.headshot) or Config.Zombie.HeadshotMultiplier
	elseif zone == "Chest" then
		return (def and def.chest) or 1
	elseif zone == "Stomach" then
		return (def and def.stomach) or 1
	end
	return 1
end

function Config.zombieCount(round: number, playerCount: number): number
	local col = math.clamp(playerCount, 1, 4)
	local last = #Config.ZombieCounts
	if round <= last then
		return Config.ZombieCounts[round][col]
	end
	-- Past the table: keep growing ~5% per round from the last listed value. [ASSUMPTION]
	return math.floor(Config.ZombieCounts[last][col] * 1.05 ^ (round - last))
end

function Config.zombieHealth(round: number): number
	local r = Config.Rounds
	if round <= r.HealthLinearUntil then
		return r.HealthStart + r.HealthLinearStep * (round - 1)
	end
	local base = r.HealthStart + r.HealthLinearStep * (r.HealthLinearUntil - 1)
	return math.min(math.floor(base * r.HealthGrowth ^ (round - r.HealthLinearUntil)), r.HealthCap)
end

function Config.spawnGap(round: number, playerCount: number): number
	local r = Config.Rounds
	local base = r.SpawnGapRound1[math.clamp(playerCount, 1, 4)]
	return math.max(base * r.SpawnGapShrink ^ (round - 1), r.SpawnGapMin)
end

-- Returns "Walk", "Run" or "Sprint" for a new zombie this round.
function Config.rollSpeed(round: number, rng: Random): string
	if round >= Config.Rounds.AllSprintFromRound then
		return "Sprint"
	end
	local row = Config.SpeedMix[1]
	for _, entry in Config.SpeedMix do
		if entry[1] <= round then
			row = entry
		end
	end
	local roll = rng:NextNumber()
	if roll < row[2] then
		return "Walk"
	elseif roll < row[2] + row[3] then
		return "Run"
	end
	return "Sprint"
end

function Config.speedValue(kind: string): number
	if kind == "Sprint" then
		return Config.Zombie.SprintSpeed
	elseif kind == "Run" then
		return Config.Zombie.RunSpeed
	end
	return Config.Zombie.WalkSpeed
end

return Config
