--!strict
-- Debug panel for testing (F2 or the DEBUG button). Only shown when the server marks the
-- player as allowed (Studio playtests and the place owner). The server checks every action again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("ZombiesRemotes"):WaitForChild("Debug") :: RemoteEvent
local stateFolder = ReplicatedStorage:WaitForChild("ZombiesState")

local DebugPanel = {}

local DARK = Color3.fromRGB(22, 20, 24)
local CREAM = Color3.fromRGB(240, 232, 210)
local ON = Color3.fromRGB(90, 160, 90)
local OFF = Color3.fromRGB(60, 56, 64)

local function send(action: string, arg: any?)
	remote:FireServer(action, arg)
end

function DebugPanel.start(parentGui: ScreenGui)
	local gui = Instance.new("ScreenGui")
	gui.Name = "ZombiesDebug"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.Parent = parentGui.Parent

	-- Right side, below the player list: the chat window (top-left) and the player list (top-right) eat clicks.
	local toggleButton = Instance.new("TextButton")
	toggleButton.Name = "DebugToggle"
	toggleButton.Size = UDim2.fromOffset(70, 24)
	toggleButton.AnchorPoint = Vector2.new(1, 0)
	toggleButton.Position = UDim2.new(1, -12, 0, 150)
	toggleButton.BackgroundColor3 = DARK
	toggleButton.BackgroundTransparency = 0.2
	toggleButton.TextColor3 = CREAM
	toggleButton.Font = Enum.Font.SpecialElite
	toggleButton.TextSize = 14
	toggleButton.Text = "DEBUG F2"
	toggleButton.Parent = gui
	Instance.new("UICorner").Parent = toggleButton

	-- A plain Frame (not a ScrollingFrame): scrolling frames can swallow clicks meant for their buttons.
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromOffset(250, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 180)
	panel.BackgroundColor3 = DARK
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UICorner").Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local order = 0
	local function header(text: string)
		order += 1
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, 0, 0, 18)
		l.BackgroundTransparency = 1
		l.TextColor3 = Color3.fromRGB(200, 60, 60)
		l.Font = Enum.Font.SpecialElite
		l.TextSize = 14
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = text
		l.LayoutOrder = order
		l.Parent = panel
	end
	local function button(text: string, onClick: () -> ()): TextButton
		order += 1
		local b = Instance.new("TextButton")
		b.Name = (string.gsub(text, "[^%w]", ""))
		b.Size = UDim2.new(1, 0, 0, 22)
		b.BackgroundColor3 = OFF
		b.TextColor3 = CREAM
		b.Font = Enum.Font.SpecialElite
		b.TextSize = 13
		b.Text = text
		b.LayoutOrder = order
		b.AutoButtonColor = true
		b.Parent = panel
		Instance.new("UICorner").Parent = b
		b.Activated:Connect(function()
			onClick()
		end)
		return b
	end
	-- A toggle shows green while the attribute (on the player or the game state) is on.
	local function toggle(text: string, action: string, source: Instance, attribute: string)
		local b = button(text, function()
			send(action)
		end)
		local function refresh()
			b.BackgroundColor3 = if source:GetAttribute(attribute) then ON else OFF
		end
		source:GetAttributeChangedSignal(attribute):Connect(refresh)
		refresh()
	end

	header("PLAYER")
	toggle("Infinite points", "InfinitePoints", player, "InfinitePoints")
	button("+5000 points", function()
		send("AddPoints")
	end)
	toggle("God mode", "God", player, "God")
	button("Revive me", function()
		send("Revive")
	end)

	header("WEAPONS")
	local names: { { name: string, cost: number } } = {}
	for name, def in Config.Weapons do
		table.insert(names, { name = name, cost = def.Cost })
	end
	table.sort(names, function(a: { name: string, cost: number }, b: { name: string, cost: number }): boolean
		return a.cost < b.cost
	end)
	for _, entry in names do
		button("Give " .. entry.name, function()
			send("GiveWeapon", entry.name)
		end)
	end
	button("Refill all ammo", function()
		send("RefillAmmo")
	end)

	header("ROUND")
	toggle("Pause zombie spawns", "PauseSpawns", stateFolder, "DebugPauseSpawns")
	button("Kill all zombies", function()
		send("KillZombies")
	end)
	button("Skip round", function()
		send("SkipRound")
	end)

	header("MAP")
	button("Open all doors", function()
		send("OpenAllDoors")
	end)
	local map = workspace:WaitForChild("ZombiesMap", 10)
	local zones = map and map:FindFirstChild("Zones")
	if zones then
		for _, zone in zones:GetChildren() do
			local zoneName = tostring(zone:GetAttribute("DisplayName") or zone.Name)
			button("Go to " .. zoneName, function()
				send("Teleport", zone.Name)
			end)
		end
	end

	local function setOpen(open: boolean)
		panel.Visible = open
		-- Modal frees the mouse in first person; put the gun away so clicks don't shoot.
		toggleButton.Modal = open
		if open then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:UnequipTools()
			end
		end
		-- Free the mouse while the panel is open so buttons can be clicked in first person.
		UserInputService.MouseBehavior = if open then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = open
	end
	toggleButton.Activated:Connect(function()
		setOpen(not panel.Visible)
	end)

	-- F2 toggles the panel (Input Action System)
	local context = Instance.new("InputContext")
	context.Name = "DebugContext"
	context.Priority = 2000
	local action = Instance.new("InputAction")
	action.Name = "ToggleDebug"
	action.Type = Enum.InputActionType.Bool
	local binding = Instance.new("InputBinding")
	binding.KeyCode = Enum.KeyCode.F2
	binding.Parent = action
	action.Parent = context
	context.Parent = player:WaitForChild("PlayerScripts")
	action.Pressed:Connect(function()
		if gui.Enabled then
			setOpen(not panel.Visible)
		end
	end)

	-- Keep the mouse free every frame while open (the gun controller re-locks it).
	game:GetService("RunService").RenderStepped:Connect(function()
		if panel.Visible then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end
	end)

	local function refreshAllowed()
		gui.Enabled = player:GetAttribute("DebugAllowed") == true
		if not gui.Enabled then
			panel.Visible = false
		end
	end
	player:GetAttributeChangedSignal("DebugAllowed"):Connect(refreshAllowed)
	refreshAllowed()
end

return DebugPanel
