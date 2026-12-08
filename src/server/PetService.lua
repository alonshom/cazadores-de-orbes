--[[
	PetService — huevos (con "pity"/garantía), inventario y equipar.
	Las tiradas son 100% en el servidor con las probabilidades de Config.
]]

local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local PetService = {}
local Deps
local rng = Random.new()
local pityPools = {}
local pitySets = {}

for _, egg in ipairs(Config.Eggs) do
	local pool = Config.GetPityPool(egg)
	pityPools[egg.Id] = pool
	pitySets[egg.Id] = {}
	for _, entry in ipairs(pool) do
		pitySets[egg.Id][entry.Pet] = true
	end
end

local function fail(msg, extra)
	local r = extra or {}
	r.ok = false
	r.err = msg
	return r
end

local function pick(list)
	local total = 0
	for _, e in ipairs(list) do
		total += e.Chance
	end
	local r = rng:NextNumber(0, total)
	for _, e in ipairs(list) do
		r -= e.Chance
		if r <= 0 then
			return e.Pet
		end
	end
	return list[#list].Pet
end

local function rarityOf(petId)
	local def = Config.Pets[petId]
	return def and Config.Rarities[def.Rarity] or Config.Rarities.Common
end

-- la skin de una mascota que se va (borrada o fusionada) vuelve al inventario
local function refundSkin(data, pet)
	if pet and pet.S then
		data.SkinInv[pet.S] = (data.SkinInv[pet.S] or 0) + 1
		pet.S = nil
	end
end

local function equipNewIfFree(player, data, uid)
	if #data.Equipped < Deps.Stats.MaxEquipped(player) then
		table.insert(data.Equipped, uid)
	end
end

function PetService.Hatch(player, eggId, amount)
	local data = Deps.DataService.Get(player)
	local egg = type(eggId) == "string" and Config.EggById[eggId]
	if not data or not egg then
		return fail("Huevo inválido")
	end
	amount = amount == 3 and 3 or 1
	if amount == 3 and not Deps.Monetization.Owns(player, "TripleHatch") then
		return fail("Necesitas el pase Abrir x3", { needPass = "TripleHatch" })
	end
	if egg.Zone > data.Zone then
		return fail("Desbloquea " .. Config.Zones[egg.Zone].Name .. " primero")
	end
	local cost = egg.Price * amount
	if data.Coins < cost then
		return fail("Te faltan 💰 " .. Util.Format(cost - data.Coins))
	end
	if #data.Pets + amount > Deps.Stats.MaxPets(player) then
		return fail("Inventario lleno: borra mascotas débiles")
	end

	data.Coins -= cost
	local lucky = Deps.Monetization.Owns(player, "Lucky")
	local odds = Config.GetEggOdds(egg, lucky)
	local results = {}

	for _ = 1, amount do
		data.Hatches += 1
		data.Pity += 1
		local guaranteed = data.Pity >= Config.PityThreshold
		local petId = pick(guaranteed and pityPools[egg.Id] or odds)
		if pitySets[egg.Id][petId] then
			data.Pity = 0
		end

		local uid = data.NextUid
		data.NextUid += 1
		table.insert(data.Pets, { U = uid, I = petId })
		equipNewIfFree(player, data, uid)
		table.insert(results, { Id = petId, Uid = uid, Guaranteed = guaranteed })

		local rarity = rarityOf(petId)
		local pet = Config.Pets[petId]
		local isNew = not data.Index[petId]
		data.Index[petId] = true
		results[#results].New = isNew
		Deps.Quests.Add(player, "Hatch", 1)
		Deps.Stats.AddHistory(data, "🥚 " .. egg.Name .. ": te salió " .. pet.Icon .. " " .. pet.Name .. " (" .. rarity.Name .. ", "
			.. Util.Boost(pet.Boost) .. " orbes)" .. (isNew and "  ✨ ¡NUEVA en tu Índice!" or ""))
		if rarity.Order >= 7 then
			-- ¡SECRETO! Se anuncia en TODOS los servidores del juego
			local text = "🌈 " .. player.DisplayName .. " consiguió " .. pet.Icon .. " " .. pet.Name .. " (SECRETO)!!"
			local ok = pcall(MessagingService.PublishAsync, MessagingService, "GlobalHatch", text)
			if not ok then
				Deps.Announce(text, rarity.Color)
			end
		elseif rarity.Order >= 5 then
			Deps.Announce("🎉 " .. player.DisplayName .. " sacó " .. pet.Icon .. " " .. pet.Name .. " (" .. rarity.Name .. ")!", rarity.Color)
		end
	end

	Deps.Stats.UpdatePetAttribute(player, data)
	Deps.MarkDirty(player)
	return { ok = true, results = results }
end

function PetService.Equip(player, uid)
	local data = Deps.DataService.Get(player)
	if not data or type(uid) ~= "number" or not Deps.Stats.FindPet(data, uid) then
		return fail("Mascota inválida")
	end
	local idx = table.find(data.Equipped, uid)
	if idx then
		table.remove(data.Equipped, idx)
	else
		if #data.Equipped >= Deps.Stats.MaxEquipped(player) then
			return fail("Máximo " .. Deps.Stats.MaxEquipped(player) .. " equipadas (VIP da +2)")
		end
		table.insert(data.Equipped, uid)
		local pet = Config.Pets[Deps.Stats.FindPet(data, uid).I]
		local owned = Deps.Stats.FindPet(data, uid)
		Deps.Notify(player, pet.Icon .. " " .. pet.Name .. (owned.G and " DORADA" or "") .. " equipada: "
			.. Util.Boost(Config.PetValue(owned.I, owned.G, owned.S))
			.. " orbes  •  Total de tus mascotas: " .. Util.Boost((Deps.Stats.PetBoost(data) - 1)) .. "", "info")
	end
	Deps.Stats.UpdatePetAttribute(player, data)
	Deps.MarkDirty(player)
	return { ok = true }
end

function PetService.EquipBest(player)
	local data = Deps.DataService.Get(player)
	if not data then
		return fail("Cargando...")
	end
	local sorted = table.clone(data.Pets)
	table.sort(sorted, function(a, b)
		return Config.PetValue(a.I, a.G, a.S) > Config.PetValue(b.I, b.G, b.S)
	end)
	data.Equipped = {}
	for i = 1, math.min(#sorted, Deps.Stats.MaxEquipped(player)) do
		table.insert(data.Equipped, sorted[i].U)
	end
	Deps.Stats.UpdatePetAttribute(player, data)
	Deps.MarkDirty(player)
	return { ok = true }
end

function PetService.Delete(player, uid)
	local data = Deps.DataService.Get(player)
	if not data or type(uid) ~= "number" then
		return fail("Mascota inválida")
	end
	local _, idx = Deps.Stats.FindPet(data, uid)
	if not idx then
		return fail("Mascota inválida")
	end
	refundSkin(data, data.Pets[idx])
	table.remove(data.Pets, idx)
	local eq = table.find(data.Equipped, uid)
	if eq then
		table.remove(data.Equipped, eq)
	end
	Deps.Stats.UpdatePetAttribute(player, data)
	Deps.MarkDirty(player)
	return { ok = true }
end

-- Borra todas las Comunes y Poco comunes que NO estén equipadas
function PetService.DeleteWeak(player)
	local data = Deps.DataService.Get(player)
	if not data then
		return fail("Cargando...")
	end
	local kept, removed = {}, 0
	for _, pet in ipairs(data.Pets) do
		if Config.Pets[pet.I] and rarityOf(pet.I).Order <= 2 and not pet.G and not table.find(data.Equipped, pet.U) then
			refundSkin(data, pet)
			removed += 1
		else
			table.insert(kept, pet)
		end
	end
	data.Pets = kept
	Deps.MarkDirty(player)
	return { ok = true, removed = removed }
end

-- FUSIÓN: 5 mascotas iguales (normales) -> 1 DORADA (x2.5 de bonus)
function PetService.Fuse(player, petId)
	local data = Deps.DataService.Get(player)
	local def = type(petId) == "string" and Config.Pets[petId]
	if not data or not def then
		return fail("Mascota inválida")
	end
	local matches = {}
	for _, pet in ipairs(data.Pets) do
		if pet.I == petId and not pet.G then
			table.insert(matches, pet)
		end
	end
	if #matches < Config.FuseCount then
		return fail("Necesitas " .. Config.FuseCount .. " " .. def.Name .. " normales (tienes " .. #matches .. ")")
	end
	-- usa primero las NO equipadas
	table.sort(matches, function(a, b)
		local ea, eb = table.find(data.Equipped, a.U) ~= nil, table.find(data.Equipped, b.U) ~= nil
		return (not ea) and eb
	end)
	local wasEquipped = false
	for k = 1, Config.FuseCount do
		local pet = matches[k]
		refundSkin(data, pet)
		local _, idx = Deps.Stats.FindPet(data, pet.U)
		table.remove(data.Pets, idx)
		local eq = table.find(data.Equipped, pet.U)
		if eq then
			table.remove(data.Equipped, eq)
			wasEquipped = true
		end
	end
	local uid = data.NextUid
	data.NextUid += 1
	table.insert(data.Pets, { U = uid, I = petId, G = true })
	if wasEquipped or #data.Equipped < Deps.Stats.MaxEquipped(player) then
		equipNewIfFree(player, data, uid)
	end
	Deps.Stats.AddHistory(data, "✨ Fusionaste " .. Config.FuseCount .. " " .. def.Icon .. " " .. def.Name .. " → ¡DORADA! ("
		.. Util.Boost(Config.PetValue(petId, true)) .. " orbes)")
	Deps.Quests.Add(player, "Fuse", 1)
	Deps.Effect(player, "Confetti")
	Deps.Notify(player, "✨ ¡" .. def.Icon .. " " .. def.Name .. " DORADA! " .. Util.Boost(Config.PetValue(petId, true)) .. " orbes", "gold")
	Deps.Stats.UpdatePetAttribute(player, data)
	Deps.MarkDirty(player)
	return { ok = true }
end

---------------------------------------------------------------------------
-- v21: SKINS
---------------------------------------------------------------------------
function PetService.HatchSkin(player, eggId)
	local data = Deps.DataService.Get(player)
	local egg = type(eggId) == "string" and Config.SkinEggById[eggId]
	if not data or not egg then
		return fail("Huevo inválido")
	end
	if egg.Zone > data.Zone then
		return fail("Desbloquea " .. Config.Zones[egg.Zone].Name .. " primero")
	end
	if (data.Stars or 0) < egg.Stars then
		return fail("Te faltan ⭐ " .. (egg.Stars - (data.Stars or 0)) .. "  (las dan los JEFES y la lluvia de orbes)")
	end
	data.Stars -= egg.Stars
	local total = 0
	for _, e in ipairs(egg.Skins) do
		total += e.Chance
	end
	local r = rng:NextNumber(0, total)
	local skinId = egg.Skins[#egg.Skins].Skin
	for _, e in ipairs(egg.Skins) do
		r -= e.Chance
		if r <= 0 then
			skinId = e.Skin
			break
		end
	end
	data.SkinInv[skinId] = (data.SkinInv[skinId] or 0) + 1
	local sk = Config.Skins[skinId]
	local rarity = Config.Rarities[sk.Rarity]
	Deps.Stats.AddHistory(data, "🎨 " .. egg.Name .. ": skin " .. sk.Icon .. " " .. sk.Name .. " (" .. rarity.Name .. ")")
	if rarity.Order >= 5 then
		Deps.Announce("🎨 " .. player.DisplayName .. " sacó la skin " .. sk.Icon .. " " .. sk.Name .. " (" .. rarity.Name .. ")!", rarity.Color)
	end
	Deps.MarkDirty(player)
	return { ok = true, skin = skinId }
end

function PetService.ApplySkin(player, uid, skinId)
	local data = Deps.DataService.Get(player)
	local pet = data and type(uid) == "number" and Deps.Stats.FindPet(data, uid)
	if not pet or type(skinId) ~= "string" or not Config.Skins[skinId] then
		return fail("Skin inválida")
	end
	if (data.SkinInv[skinId] or 0) <= 0 then
		return fail("No tienes esa skin")
	end
	if pet.S == skinId then
		return fail("Ya tiene esa skin")
	end
	refundSkin(data, pet) -- la que tenía vuelve al inventario
	data.SkinInv[skinId] -= 1
	if data.SkinInv[skinId] <= 0 then
		data.SkinInv[skinId] = nil
	end
	pet.S = skinId
	local sk = Config.Skins[skinId]
	Deps.Notify(player, "🎨 ¡" .. Config.Pets[pet.I].Name .. " ahora tiene la skin " .. sk.Icon .. " " .. sk.Name .. "!", "gold")
	Deps.Stats.UpdatePetAttribute(player, data)
	Deps.MarkDirty(player)
	return { ok = true }
end

function PetService.RemoveSkin(player, uid)
	local data = Deps.DataService.Get(player)
	local pet = data and type(uid) == "number" and Deps.Stats.FindPet(data, uid)
	if not pet then
		return fail("Mascota inválida")
	end
	if not pet.S then
		return fail("Esa mascota no tiene skin")
	end
	refundSkin(data, pet)
	Deps.Stats.UpdatePetAttribute(player, data)
	Deps.MarkDirty(player)
	return { ok = true }
end

function PetService.Init(deps)
	Deps = deps
	pcall(function()
		MessagingService:SubscribeAsync("GlobalHatch", function(message)
			Deps.Announce(tostring(message.Data), Config.Rarities.Secret.Color)
		end)
	end)
end

return PetService
