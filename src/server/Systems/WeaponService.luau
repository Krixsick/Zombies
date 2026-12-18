--!strict
-- Gives guns built from the Blaster template tools (ServerStorage.WeaponTemplates),
-- with stats from Config.Weapons. Adds a reserve-ammo pool ("_reserve" attribute).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local WeaponService = {}

local templates = ServerStorage:WaitForChild("WeaponTemplates")

local STAT_KEYS = {
	"damage",
	"magazineSize",
	"rateOfFire",
	"fireMode",
	"spread",
	"raysPerShot",
	"reloadTime",
	"recoilMin",
	"recoilMax",
	"kick",
}

function WeaponService.makeTool(weaponName: string): Tool?
	local def = Config.Weapons[weaponName]
	if not def then
		warn("Unknown weapon", weaponName)
		return nil
	end
	local template = templates:FindFirstChild(def.Template) :: Tool?
	if not template then
		warn("Missing weapon template", def.Template)
		return nil
	end
	local tool = template:Clone()
	tool.Name = weaponName
	for _, key in STAT_KEYS do
		tool:SetAttribute(key, (def :: any)[key])
	end
	tool:SetAttribute("WeaponName", weaponName)
	tool:SetAttribute("_ammo", def.magazineSize)
	tool:SetAttribute("_reserve", def.reserve)
	tool:SetAttribute("_reloading", false)
	return tool
end

function WeaponService.getGuns(player: Player): { Tool }
	local guns = {}
	local containers: { Instance? } = { player:FindFirstChildOfClass("Backpack"), player.Character }
	for _, container in containers do
		if container then
			for _, child in container:GetChildren() do
				if child:IsA("Tool") and child:GetAttribute("WeaponName") then
					table.insert(guns, child)
				end
			end
		end
	end
	return guns
end

function WeaponService.find(player: Player, weaponName: string): Tool?
	for _, gun in WeaponService.getGuns(player) do
		if gun:GetAttribute("WeaponName") == weaponName then
			return gun
		end
	end
	return nil
end

function WeaponService.isFull(tool: Tool): boolean
	local def = Config.Weapons[tool:GetAttribute("WeaponName") :: string]
	if not def then
		return true
	end
	return ((tool:GetAttribute("_ammo") :: number?) or 0) >= def.magazineSize and ((tool:GetAttribute("_reserve") :: number?) or 0) >= def.reserve
end

function WeaponService.refill(tool: Tool)
	local def = Config.Weapons[tool:GetAttribute("WeaponName") :: string]
	if not def then
		return
	end
	tool:SetAttribute("_ammo", def.magazineSize)
	tool:SetAttribute("_reserve", def.reserve)
end

-- Gives a gun. If the player already holds the max, the equipped gun (or the newest) is swapped out.
function WeaponService.give(player: Player, weaponName: string): Tool?
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	if not backpack or not character then
		return nil
	end
	local tool = WeaponService.makeTool(weaponName)
	if not tool then
		return nil
	end

	local guns = WeaponService.getGuns(player)
	local equipNew = false
	if #guns >= Config.Player.MaxGuns then
		local replace: Tool? = character:FindFirstChildOfClass("Tool")
		if not replace or not replace:GetAttribute("WeaponName") then
			replace = guns[#guns]
		end
		if replace then
			equipNew = replace.Parent == character
			replace:Destroy()
		end
	end

	tool.Parent = backpack
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and (equipNew or not character:FindFirstChildOfClass("Tool")) then
		humanoid:EquipTool(tool)
	end
	return tool
end

function WeaponService.giveStartingLoadout(player: Player)
	for _, gun in WeaponService.getGuns(player) do
		gun:Destroy()
	end
	WeaponService.give(player, Config.Player.StartingWeapon)
end

function WeaponService.refillAll(player: Player)
	for _, gun in WeaponService.getGuns(player) do
		WeaponService.refill(gun)
	end
end

return WeaponService
