--[[
	DataService — guarda y carga el progreso de cada jugador (DataStore).
	- Reintentos al cargar; si falla, expulsa al jugador para NO sobrescribir su progreso.
	- Autoguardado cada 90 s, al salir y al cerrar el servidor.
	Para un juego grande, considera migrar a ProfileStore (bloqueo de sesión).
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local DataService = {}
DataService.Profiles = {}
DataService.Loaded = Instance.new("BindableEvent") -- (player, data)

local store
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore no disponible (¿activaste 'Enable Studio Access to API Services'?):", result)
	end
end

local function template()
	return {
		Version = 1,
		Coins = 0,
		Orbs = 0,
		TotalCoins = 0,
		Rebirths = 0,
		Zone = 1,
		Upgrades = { Backpack = 0, Speed = 0, Magnet = 0, Health = 0 },
		Weapons = { Stick = true },
		Weapon = "Stick",
		WeaponSkins = {}, -- v22: [skinId] = true (skins de arma que tienes)
		WeaponSkin = "", -- skin de arma puesta ("" = ninguna)
		Comp = { Wins = 0, Losses = 0, Matches = 0, Points = 0 }, -- v23: modo competitivo
		Kills = 0,
		Deaths = 0,
		Pets = {}, -- { {U = uid, I = petId}, ... }
		Equipped = {}, -- { uid, uid, ... }
		NextUid = 1,
		Hatches = 0,
		Pity = 0,
		Daily = { Streak = 0, Last = 0 },
		BoostUntil = 0,
		Receipts = {},
		ExtraSlots = 0, -- casillas de mascota compradas con Robux
		SkinInv = {}, -- v21: [skinId] = cuántas tienes sin usar
		Stars = 0, -- ⭐ estrellas: de los jefes y la lluvia (para el huevo de skins)
		TpCredits = 0, -- viajes de teletransporte pagados que aún no se usaron
		Chests = {}, -- [isla] = os.time() de la última apertura del cofre secreto
		Index = {}, -- [petId] = true (mascotas descubiertas)
		History = {}, -- { {T = os.time(), X = "texto"}, ... } (más reciente primero)
		FirstJoin = os.time(),
	}
end

local function reconcile(data, tmpl)
	for k, v in pairs(tmpl) do
		if data[k] == nil then
			data[k] = type(v) == "table" and table.clone(v) or v
		elseif type(v) == "table" and type(data[k]) == "table" and next(v) ~= nil then
			reconcile(data[k], v)
		end
	end
end

local function key(player)
	return "u_" .. player.UserId
end

function DataService.Get(player)
	return DataService.Profiles[player]
end

function DataService.Load(player)
	local data
	if store then
		local ok, result
		for attempt = 1, 4 do
			ok, result = pcall(function()
				return store:GetAsync(key(player))
			end)
			if ok then
				break
			end
			task.wait(attempt)
		end
		if not ok then
			warn("[DataService] Error cargando", player.Name, result)
			player:Kick("No pudimos cargar tu progreso. Vuelve a entrar en unos segundos 🙏")
			return
		end
		data = result
	end
	if type(data) ~= "table" then
		data = template()
	end
	reconcile(data, template())
	if not player.Parent then
		return
	end
	DataService.Profiles[player] = data
	DataService.Loaded:Fire(player, data)
end

function DataService.Save(player)
	local data = DataService.Profiles[player]
	if not data or not store then
		return true
	end
	local ok, err = pcall(function()
		store:UpdateAsync(key(player), function()
			return data
		end)
	end)
	if not ok then
		warn("[DataService] Error guardando", player.Name, err)
	end
	return ok
end

function DataService.Release(player)
	if DataService.Profiles[player] then
		DataService.Save(player)
		DataService.Profiles[player] = nil
	end
end

function DataService.Init()
	task.spawn(function()
		while true do
			task.wait(90)
			for _, player in ipairs(Players:GetPlayers()) do
				task.spawn(DataService.Save, player)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in pairs(DataService.Profiles) do
			pending += 1
			task.spawn(function()
				DataService.Save(player)
				pending -= 1
			end)
		end
		local start = os.clock()
		while pending > 0 and os.clock() - start < 25 do
			task.wait(0.1)
		end
	end)
end

return DataService
