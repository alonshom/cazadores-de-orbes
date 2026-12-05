--[[
	Stats — cálculos derivados (capacidad, multiplicadores...) y la
	"foto" del estado que se envía al cliente.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Stats = {}
Stats.FriendBoost = {} -- [player] = 0..0.5
Stats.Session = {} -- [player] = { Start = os.time(), Claimed = {} }

local Monetization

function Stats.Init(deps)
	Monetization = deps.Monetization
end

function Stats.FindPet(data, uid)
	for i, pet in ipairs(data.Pets) do
		if pet.U == uid then
			return pet, i
		end
	end
	return nil
end

function Stats.Capacity(player, data)
	local cap = Config.Upgrades.Backpack.Value(data.Upgrades.Backpack)
	if Monetization.Owns(player, "BigBackpack") then
		cap *= 3
	end
	return cap
end

-- Suma de los bonus de rareza (imán / velocidad) de las mascotas equipadas
function Stats.PetPerk(data, key)
	local total = 0
	for _, uid in ipairs(data.Equipped) do
		local pet = Stats.FindPet(data, uid)
		local def = pet and Config.Pets[pet.I]
		local perk = def and Config.RarityPerks[def.Rarity]
		if perk and perk[key] then
			total += perk[key]
		end
	end
	return total
end

function Stats.Magnet(data)
	return Config.Upgrades.Magnet.Value(data.Upgrades.Magnet) + Stats.PetPerk(data, "Magnet")
end

function Stats.WalkSpeed(data)
	return Config.Upgrades.Speed.Value(data.Upgrades.Speed) + Stats.PetPerk(data, "Speed")
end

function Stats.MaxEquipped(player)
	return Config.MaxEquipped + (Monetization.Owns(player, "VIP") and 2 or 0)
end

function Stats.MaxPets(player)
	return Config.MaxPets + (Monetization.Owns(player, "VIP") and 40 or 0)
end

function Stats.PetBoost(data)
	local boost = 1
	for _, uid in ipairs(data.Equipped) do
		local pet = Stats.FindPet(data, uid)
		if pet and Config.Pets[pet.I] then
			boost += Config.Pets[pet.I].Boost
		end
	end
	return boost
end

function Stats.BoostLeft(data)
	return math.max(0, data.BoostUntil - os.time())
end

function Stats.AddBoost(data, seconds)
	data.BoostUntil = math.max(data.BoostUntil, os.time()) + seconds
end

function Stats.Multiplier(player, data)
	local m = Stats.PetBoost(data) * Config.Rebirth.Mult(data.Rebirths)
	if Monetization.Owns(player, "DoubleOrbs") then
		m *= 2
	end
	if Monetization.Owns(player, "VIP") then
		m *= 1.2
	end
	if Stats.BoostLeft(data) > 0 then
		m *= 2
	end
	m *= 1 + (Stats.FriendBoost[player] or 0)
	return m
end

function Stats.MaxHealth(data)
	return Config.Upgrades.Health.Value(data.Upgrades.Health)
end

-- full = true al reaparecer (vida al máximo)
function Stats.ApplyCharacter(player, data, full)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = Stats.WalkSpeed(data)
		local max = Stats.MaxHealth(data)
		local gained = max - humanoid.MaxHealth
		humanoid.MaxHealth = max
		if full then
			humanoid.Health = max
		elseif gained > 0 and humanoid.Health > 0 then
			humanoid.Health = math.min(max, humanoid.Health + gained)
		end
	end
end

-- Atributo que leen TODOS los clientes para dibujar las mascotas de cada jugador
function Stats.UpdatePetAttribute(player, data)
	local ids = {}
	for _, uid in ipairs(data.Equipped) do
		local pet = Stats.FindPet(data, uid)
		if pet then
			table.insert(ids, pet.I)
		end
	end
	player:SetAttribute("Pets", table.concat(ids, ","))
	Stats.ApplyCharacter(player, data) -- las mascotas raras cambian la velocidad
end

function Stats.Snapshot(player, data)
	local session = Stats.Session[player] or { Start = os.time(), Claimed = {} }
	local claimed = {}
	for i = 1, #Config.PlaytimeGifts do
		claimed[i] = session.Claimed[i] == true
	end
	local dailyReadyIn = 0
	if data.Daily.Last > 0 then
		dailyReadyIn = math.max(0, data.Daily.Last + Config.DailyCooldown - os.time())
	end
	return {
		Coins = data.Coins,
		Orbs = data.Orbs,
		Capacity = Stats.Capacity(player, data),
		Rebirths = data.Rebirths,
		Zone = data.Zone,
		Upgrades = data.Upgrades,
		Pets = data.Pets,
		Equipped = data.Equipped,
		MaxEquipped = Stats.MaxEquipped(player),
		MaxPets = Stats.MaxPets(player),
		Multiplier = Stats.Multiplier(player, data),
		PetBoost = Stats.PetBoost(data),
		PetMagnet = Stats.PetPerk(data, "Magnet"),
		PetSpeed = Stats.PetPerk(data, "Speed"),
		BoostLeft = Stats.BoostLeft(data),
		FriendBoost = Stats.FriendBoost[player] or 0,
		Passes = Monetization.Passes(player),
		RandomRestricted = Monetization.IsRandomRestricted(player),
		Weapons = data.Weapons,
		Weapon = data.Weapon,
		Kills = data.Kills,
		Hatches = data.Hatches,
		Pity = data.Pity,
		DailyStreak = data.Daily.Streak,
		DailyReadyIn = dailyReadyIn,
		DailyBroken = data.Daily.Last > 0 and os.time() - data.Daily.Last > Config.DailyStreakBreak,
		SessionTime = os.time() - session.Start,
		PlaytimeClaimed = claimed,
	}
end

return Stats
