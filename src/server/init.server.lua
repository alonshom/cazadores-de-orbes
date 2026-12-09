--[[
	CAZADORES DE ORBES — Servidor principal
	Crea los Remotes, conecta los servicios y enruta las acciones del cliente.
	Regla de oro: el cliente PIDE, el servidor DECIDE (anti-exploits).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

-- Remotes ---------------------------------------------------------------
local Remotes = Instance.new("Folder")
Remotes.Name = "Remotes"
local function remoteEvent(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = Remotes
	return r
end
local StateEvent = remoteEvent("State")
local NotifyEvent = remoteEvent("Notify")
local EffectEvent = remoteEvent("Effect")
local AnnounceEvent = remoteEvent("Announce")
remoteEvent("Comp") -- modo competitivo: usar arma/objeto apuntando
local Action = Instance.new("RemoteFunction")
Action.Name = "Action"
Action.Parent = Remotes
Remotes.Parent = ReplicatedStorage

-- Servicios -------------------------------------------------------------
local DataService = require(script.DataService)
local Stats = require(script.Stats)
local Monetization = require(script.MonetizationService)
local World = require(script.WorldService)
local Progression = require(script.ProgressionService)
local PetService = require(script.PetService)
local Rewards = require(script.RewardService)
local Leaderboard = require(script.LeaderboardService)
local Combat = require(script.CombatService)
local Quests = require(script.QuestService)
local Teams = require(script.TeamService)
local Boss = require(script.BossService)
local Arena = require(script.ArenaService)
local Comp = require(script.CompService)

local dirty = {}
local Deps = {
	DataService = DataService,
	Stats = Stats,
	Monetization = Monetization,
	World = World,
	Progression = Progression,
	PetService = PetService,
	Rewards = Rewards,
	Leaderboard = Leaderboard,
	Combat = Combat,
	Quests = Quests,
	Teams = Teams,
	Boss = Boss,
	Arena = Arena,
	Comp = Comp,
}
function Deps.MarkDirty(player)
	dirty[player] = true
end
function Deps.Notify(player, text, kind)
	NotifyEvent:FireClient(player, text, kind)
end
function Deps.Announce(text, color)
	-- a quien está peleando en el competitivo no se le tapa la pantalla
	for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
		if p:GetAttribute("CompState") ~= "Match" then
			AnnounceEvent:FireClient(p, text, color)
		end
	end
end
function Deps.Effect(player, kind, ...)
	EffectEvent:FireClient(player, kind, ...)
end
function Deps.EffectAll(kind, ...)
	EffectEvent:FireAllClients(kind, ...)
end

DataService.Init()
Stats.Init(Deps)
Monetization.Init(Deps)
World.Init(Deps)
Progression.Init(Deps)
PetService.Init(Deps)
Rewards.Init(Deps)
Leaderboard.Init(Deps)
Combat.Init(Deps)
Quests.Init(Deps)
Teams.Init(Deps)
Boss.Init(Deps)
Arena.Init(Deps)
Comp.Init(Deps)

-- Acciones del cliente ---------------------------------------------------
local handlers = {
	GetState = function(player)
		local data = DataService.Get(player)
		return data and { ok = true, state = Stats.Snapshot(player, data) } or { ok = false }
	end,
	Upgrade = Progression.Upgrade,
	BuyZone = Progression.BuyZone,
	Rebirth = Progression.Rebirth,
	Hatch = PetService.Hatch,
	Equip = PetService.Equip,
	EquipBest = PetService.EquipBest,
	DeletePet = PetService.Delete,
	DeleteWeak = PetService.DeleteWeak,
	ClaimDaily = Rewards.ClaimDaily,
	ClaimPlaytime = Rewards.ClaimPlaytime,
	GoSell = World.GoSell,
	Teleport = World.Teleport,
	BuyWeapon = Combat.BuyWeapon,
	EquipWeapon = Combat.EquipWeapon,
	BuyWeaponSkin = Combat.BuyWeaponSkin,
	EquipWeaponSkin = Combat.EquipWeaponSkin,
	Fuse = PetService.Fuse,
	HatchSkin = PetService.HatchSkin,
	ApplySkin = PetService.ApplySkin,
	RemoveSkin = PetService.RemoveSkin,
	ClaimQuest = Quests.Claim,
	TeamInvite = Teams.Invite,
	TeamAccept = Teams.Accept,
	TeamLeave = Teams.Leave,
	CompGo = Comp.GoToLobby,
	CompExit = Comp.ExitLobby,
	CompPick = Comp.Pick,
}

local rate = {} -- límite de peticiones por jugador
Action.OnServerInvoke = function(player, name, ...)
	local now = os.clock()
	local r = rate[player]
	if not r or now - r.t > 1 then
		r = { t = now, n = 0 }
		rate[player] = r
	end
	r.n += 1
	if r.n > 20 then
		return { ok = false, err = "Más despacio 🙂" }
	end
	local handler = type(name) == "string" and handlers[name]
	if not handler or not DataService.Get(player) then
		return { ok = false, err = "Cargando..." }
	end
	local ok, result = pcall(handler, player, ...)
	if not ok then
		warn("[Action]", name, result)
		return { ok = false, err = "Error, inténtalo de nuevo" }
	end
	return result
end

-- Enviar estado a los clientes (agrupado, máx. 5 veces/seg) ---------------
task.spawn(function()
	local tick = 0
	while true do
		task.wait(0.2)
		tick += 1
		if tick % 25 == 0 then -- cada 5 s refresca temporizadores
			for _, player in ipairs(Players:GetPlayers()) do
				dirty[player] = true
			end
		end
		for player in pairs(dirty) do
			dirty[player] = nil
			local data = DataService.Get(player)
			if data and player.Parent then
				StateEvent:FireClient(player, Stats.Snapshot(player, data))
				Leaderboard.UpdateLeaderstats(player, data)
				Combat.UpdateTag(player)
			end
		end
	end
end)

-- Ciclo de vida del jugador -----------------------------------------------
DataService.Loaded.Event:Connect(function(player)
	-- (BindableEvent copia las tablas: usamos SIEMPRE la tabla real de DataService)
	local data = DataService.Get(player)
	if not data then
		return
	end
	Stats.Session[player] = { Start = os.time(), Claimed = {} }
	for _, pet in ipairs(data.Pets) do -- jugadores antiguos: llena el Índice con lo que ya tienen
		data.Index[pet.I] = true
	end
	Leaderboard.CreateLeaderstats(player)
	Stats.UpdatePetAttribute(player, data)

	player.CharacterAdded:Connect(function(character)
		Combat.OnCharacter(player, character)
	end)
	if player.Character then
		task.spawn(Combat.OnCharacter, player, player.Character)
	end

	Deps.MarkDirty(player)
	task.spawn(Rewards.RecalcFriends)

	task.delay(3, function()
		if not player.Parent then
			return
		end
		Deps.Notify(player, "¡Bienvenid@ a " .. Config.GameName .. "! Recoge orbes ✨ y cuidado: ¡otros jugadores pueden robártelos! ⚔️", "info")
		if data.Daily.Last == 0 or os.time() - data.Daily.Last >= Config.DailyCooldown then
			task.wait(2)
			Deps.Notify(player, "🎁 ¡Tu recompensa diaria está lista!", "gold")
		end
	end)
end)

local function onPlayerAdded(player)
	task.spawn(Monetization.LoadPlayer, player)
	DataService.Load(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	DataService.Release(player)
	Monetization.Unload(player)
	Stats.Session[player] = nil
	rate[player] = nil
	dirty[player] = nil
end)
