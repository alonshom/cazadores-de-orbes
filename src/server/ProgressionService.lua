--[[
	ProgressionService — mejoras, desbloqueo de zonas y renacimientos.
	Todas las validaciones de precio ocurren en el servidor.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local P = {}
local Deps

local function fail(msg)
	return { ok = false, err = msg }
end

function P.Upgrade(player, key)
	local data = Deps.DataService.Get(player)
	local up = type(key) == "string" and Config.Upgrades[key]
	if not data or not up then
		return fail("Mejora inválida")
	end
	local level = data.Upgrades[key]
	if level >= up.Max then
		return fail("¡Nivel máximo!")
	end
	local cost = Config.UpgradeCost(key, level, data.Zone, data.Rebirths)
	if data.Coins < cost then
		return fail("Te faltan 🪙 " .. Util.Format(cost - data.Coins))
	end
	data.Coins -= cost
	data.Upgrades[key] = level + 1
	if key == "Speed" or key == "Health" then
		Deps.Stats.ApplyCharacter(player, data)
	end
	Deps.Effect(player, "Upgrade", key)
	Deps.MarkDirty(player)
	return { ok = true }
end

function P.BuyZone(player, index)
	local data = Deps.DataService.Get(player)
	local zone = type(index) == "number" and Config.Zones[index]
	if not data or not zone then
		return fail("Zona inválida")
	end
	if index <= data.Zone then
		return fail("Ya tienes esta zona")
	end
	if index ~= data.Zone + 1 then
		Deps.Notify(player, "Primero desbloquea " .. Config.Zones[data.Zone + 1].Name, "warn")
		return fail("Zona anterior bloqueada")
	end
	if data.Coins < zone.Price then
		Deps.Notify(player, "Te faltan 🪙 " .. Util.Format(zone.Price - data.Coins) .. " para " .. zone.Name, "warn")
		return fail("Monedas insuficientes")
	end
	data.Coins -= zone.Price
	data.Zone = index
	Deps.Effect(player, "Confetti")
	Deps.Notify(player, "🔓 ¡Desbloqueaste " .. zone.Name .. "! Orbes x" .. Util.Format(zone.Mult), "gold")
	if index >= 3 then
		Deps.Announce("🔓 " .. player.DisplayName .. " llegó a " .. zone.Name .. "!", zone.Color)
	end
	Deps.MarkDirty(player)
	return { ok = true }
end

function P.Rebirth(player)
	local data = Deps.DataService.Get(player)
	if not data then
		return fail("Cargando...")
	end
	local cost = Config.Rebirth.Cost(data.Rebirths)
	if data.Coins < cost then
		return fail("Necesitas 🪙 " .. Util.Format(cost))
	end
	data.Coins = 0
	data.Orbs = 0
	data.Zone = 1
	data.Rebirths += 1
	-- se conservan mascotas y mejoras: renacer se siente como ganar, no perder
	if player.Character then
		player.Character:PivotTo(Deps.World.HomeCFrame(1))
	end
	Deps.Effect(player, "Confetti")
	Deps.Announce("♻️ " .. player.DisplayName .. " renació! Ahora tiene x" .. Config.Rebirth.Mult(data.Rebirths) .. " orbes", Color3.fromRGB(180, 120, 255))
	Deps.MarkDirty(player)
	return { ok = true }
end

function P.Init(deps)
	Deps = deps
end

return P
