--[[
	CAZADORES DE ORBES — Cliente principal
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TextChatService = game:GetService("TextChatService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Effects = require(script.Effects)
local PetVisuals = require(script.PetVisuals)
local UI = require(script.UI)
local Ambience = require(script.Ambience)
local TeleportUI = require(script.TeleportUI)
local BossFX = require(script.BossFX)
local CompUI = require(script.CompUI)

local Client = { State = nil, StateTime = os.clock() }

-- Sonido al lograr cada acción
local ACTION_SOUNDS = {
	BuyZone = "Unlock", Rebirth = "Rebirth", Equip = "PetEquip", EquipBest = "PetEquip", Fuse = "Reveal",
}

function Client.Action(name, ...)
	local ok, res = pcall(Remotes.Action.InvokeServer, Remotes.Action, name, ...)
	if not ok then
		return nil
	end
	if res and not res.ok and res.err then
		Effects.Toast(res.err, "warn")
		Effects.Play("Error")
	elseif res and res.ok and ACTION_SOUNDS[name] then
		Effects.Play(ACTION_SOUNDS[name])
	end
	return res
end

-- Puertas: se abren SOLO para quien ya compró la zona
local function updateGates(state)
	local map = workspace:FindFirstChild("Map")
	local gates = map and map:FindFirstChild("Gates")
	if not gates then
		return
	end
	for _, gate in ipairs(gates:GetChildren()) do
		local unlocked = (gate:GetAttribute("Zone") or 99) <= state.Zone
		gate.CanCollide = not unlocked
		gate.Transparency = (unlocked or gate:GetAttribute("Hidden")) and 1 or 0.2
		for _, child in ipairs(gate:GetDescendants()) do
			if child:IsA("BillboardGui") or child:IsA("ProximityPrompt") then
				child.Enabled = not unlocked
			end
		end
	end
end

function Client.SetState(state)
	if state.History == nil then
		state.History = Client.State and Client.State.History or {}
	end
	Client.State = state
	Client.StateTime = os.clock()
	updateGates(state)
	UI.OnState(state)
end

Effects.Init()
Ambience.Init() -- partículas, tinte y música según la isla
Effects.SetMusicOn = Ambience.SetMusicOn
UI.Init(Client, Effects)
PetVisuals.Init()
TeleportUI.Init(Client, Effects)

-- 💲 Precios REALES desde Roblox (con "precios administrados" Roblox puede cambiar el precio
-- por país o por pruebas: así el botón muestra lo mismo que la ventana de compra)
task.spawn(function()
	local MarketplaceService = game:GetService("MarketplaceService")
	local changed = false
	local function fetch(item, infoType)
		if not item.Id or item.Id == 0 then
			return
		end
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, item.Id, infoType)
		if ok and info and type(info.PriceInRobux) == "number" and info.PriceInRobux > 0 then
			if item.Robux ~= info.PriceInRobux then
				item.Robux = info.PriceInRobux
				changed = true
			end
		end
	end
	for _, pass in pairs(Config.GamePasses) do
		fetch(pass, Enum.InfoType.GamePass)
	end
	for _, product in ipairs(Config.DevProducts) do
		fetch(product, Enum.InfoType.Product)
	end
	if changed then
		UI.Refresh(true)
	end
end)
BossFX.Init(Client, Effects)
CompUI.Init(Client, Effects)

Remotes.State.OnClientEvent:Connect(Client.SetState)

-- Oculta la barra de vida de Roblox (usamos la nuestra en el HUD)
pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

-- Huevos: giran suavemente y flotan (solo en tu pantalla, sin costo de red)
task.spawn(function()
	local eggs = workspace:WaitForChild("Map"):WaitForChild("Eggs")
	local bases = {}
	game:GetService("RunService").RenderStepped:Connect(function()
		local t = os.clock()
		for _, part in ipairs(eggs:GetChildren()) do
			if part:GetAttribute("EggShell") then
				bases[part] = bases[part] or part.CFrame
				part.CFrame = bases[part] * CFrame.new(0, math.sin(t * 1.6 + bases[part].X) * 0.35, 0) * CFrame.Angles(0, t * 0.5, 0)
			end
		end
	end)
end)

-- Monedas gigantes de los puntos de venta: giran sobre sí mismas (solo en tu pantalla)
task.spawn(function()
	local map = workspace:WaitForChild("Map")
	local coins, bases = {}, {}
	local function scan()
		for _, child in ipairs(map:GetChildren()) do
			if child:GetAttribute("SpinCoin") and not bases[child] then
				bases[child] = child.CFrame
				table.insert(coins, child)
			end
		end
	end
	scan()
	task.spawn(function()
		while true do
			task.wait(5)
			scan()
		end
	end)
	game:GetService("RunService").RenderStepped:Connect(function()
		local t = os.clock()
		for _, coin in ipairs(coins) do
			if coin.Parent then
				coin.CFrame = CFrame.new(bases[coin].Position + Vector3.new(0, math.sin(t * 2) * 0.4, 0)) * CFrame.Angles(0, t * 2, 0)
			end
		end
	end)
end)

-- Botón grande "COMPRAR ISLA" cuando estás frente a la puerta de la siguiente isla
task.spawn(function()
	while true do
		task.wait(0.25)
		local state = Client.State
		local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		local nearZone = nil
		if state and root and state.Zone < #Config.Zones then
			local nextZone = state.Zone + 1
			local c = Config.ZoneCenter(nextZone)
			local d = Vector2.new(root.Position.X - c.X, root.Position.Z - c.Z).Magnitude
			if d <= Config.BarrierRadius + 30 then
				nearZone = nextZone
			end
		end
		UI.SetZoneBuy(nearZone)
	end
end)
Remotes.Notify.OnClientEvent:Connect(Effects.Toast)
Remotes.Announce.OnClientEvent:Connect(Effects.Announce)
Remotes.Effect.OnClientEvent:Connect(Effects.Handle)
Remotes.Effect.OnClientEvent:Connect(function(kind, ...)
	if type(kind) == "string" and kind:sub(1, 4) == "Comp" then
		CompUI.Handle(kind, ...)
	elseif kind == "Teleported" then
		TeleportUI.Teleported()
	elseif string.sub(kind, 1, 4) == "Boss" then
		BossFX.Handle(kind, ...)
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local eggId = prompt:GetAttribute("EggId")
	if eggId then
		UI.OpenEgg(eggId)
	end
	local skinEggId = prompt:GetAttribute("SkinEggId")
	if skinEggId then
		UI.OpenSkinEgg(skinEggId)
	end
end)

-- Estado inicial (por si el servidor lo envió antes de que cargáramos)
task.spawn(function()
	while not Client.State do
		local res = Client.Action("GetState")
		if res and res.ok then
			Client.SetState(res.state)
			break
		end
		task.wait(1)
	end
end)

-- Etiqueta VIP en el chat
TextChatService.OnIncomingMessage = function(message)
	local source = message.TextSource
	local sender = source and Players:GetPlayerByUserId(source.UserId)
	if sender and sender:GetAttribute("VIP") then
		local props = Instance.new("TextChatMessageProperties")
		props.PrefixText = "<font color='#FFD700'>[👑 VIP]</font> " .. message.PrefixText
		return props
	end
	return nil
end

-- (v18: las islas flotan en el cielo, así que ya no suenan las olas del mar)
for _, name in ipairs({}) do
	if Config.Sounds[name] ~= "" then
		local loop = Instance.new("Sound")
		loop.Name = name
		loop.SoundId = Config.Sounds[name]
		loop.Looped = true
		loop.Volume = Config.SoundVolumes[name] or 0.3
		loop.Parent = SoundService
		loop:Play()
	end
end

-- Marcador de la ARENA (arriba al centro) mientras peleas: tu equipo y el tiempo que queda
task.spawn(function()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "ArenaHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 64)
	frame.Size = UDim2.fromOffset(300, 54)
	frame.BackgroundColor3 = Color3.fromRGB(30, 25, 45)
	frame.BackgroundTransparency = 0.15
	frame.Visible = false
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = frame
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = text
	while true do
		task.wait(0.2)
		local side = player:GetAttribute("ArenaSide")
		local ends = player:GetAttribute("ArenaEnd")
		if side and ends then
			local left = math.max(0, ends - os.time())
			stroke.Color = Config.Arena.TeamColors[side] or Color3.new(1, 1, 1)
			text.Text = string.format("⚔️ ARENA · Equipo %s · ⏱️ %d:%02d", Config.Arena.TeamNames[side] or "?", left // 60, left % 60)
			frame.Visible = true
		else
			frame.Visible = false
		end
	end
end)
