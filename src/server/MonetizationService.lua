--[[
	MonetizationService — Game Passes (compra única) y Developer Products
	(consumibles). ProcessReceipt es idempotente: nunca da dos veces lo mismo.
	También respeta PolicyService: en regiones donde los ítems aleatorios
	pagados están restringidos, se bloquean las compras que alimentan huevos.
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local M = {}
local owned = {} -- [player] = { [passKey] = true }
local restricted = {} -- [player] = bool
local Deps

function M.Owns(player, key)
	if key == "Lucky" and restricted[player] then
		return false
	end
	return owned[player] ~= nil and owned[player][key] == true
end

function M.Passes(player)
	return owned[player] or {}
end

function M.IsRandomRestricted(player)
	return restricted[player] == true
end

local function onPassesChanged(player)
	player:SetAttribute("VIP", M.Owns(player, "VIP"))
	Deps.MarkDirty(player)
end

function M.LoadPlayer(player)
	owned[player] = {}
	local ok, policy = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	restricted[player] = ok and policy and policy.ArePaidRandomItemsRestricted == true or false

	for key, pass in pairs(Config.GamePasses) do
		if RunService:IsStudio() and Config.StudioGrantAllPasses then
			owned[player][key] = true
		elseif pass.Id ~= 0 then
			local success, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
			if success and has then
				owned[player][key] = true
			end
		end
	end
	onPassesChanged(player)
end

function M.Unload(player)
	owned[player] = nil
	restricted[player] = nil
end

function M.Product(key)
	for _, product in ipairs(Config.DevProducts) do
		if product.Key == key then
			return product
		end
	end
	return nil
end

local function findProduct(id)
	for _, product in ipairs(Config.DevProducts) do
		if product.Id == id then
			return product
		end
	end
	return nil
end

function M.Init(deps)
	Deps = deps

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for key, pass in pairs(Config.GamePasses) do
			if pass.Id == passId then
				owned[player] = owned[player] or {}
				owned[player][key] = true
				Deps.Notify(player, "¡Gracias por tu apoyo! " .. pass.Icon .. " " .. pass.Name .. " activado", "gold")
				Deps.Effect(player, "Confetti")
				onPassesChanged(player)
			end
		end
	end)

	MarketplaceService.ProcessReceipt = function(info)
		local player = Players:GetPlayerByUserId(info.PlayerId)
		local data = player and Deps.DataService.Get(player)
		if not data then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if table.find(data.Receipts, info.PurchaseId) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		local product = findProduct(info.ProductId)
		if not product then
			warn("[Monetization] Producto desconocido:", info.ProductId)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		if product.Coins then
			local amount = Config.ScaleReward(data, product.Coins)
			data.Coins += amount
			data.TotalCoins += amount
			Deps.Effect(player, "Reward", amount)
		end
		if product.Slots then
			local before = data.ExtraSlots
			data.ExtraSlots = math.min(Config.MaxExtraSlots, data.ExtraSlots + product.Slots)
			local got = data.ExtraSlots - before
			if got > 0 then
				Deps.Notify(player, "➕ ¡+" .. got .. " casilla(s) de mascota! Ahora equipas " .. Deps.Stats.MaxEquipped(player), "gold")
			end
			if got < product.Slots then
				-- ya estaba en el máximo: lo compensamos con boost para no perder la compra
				Deps.Stats.AddBoost(data, (product.Slots - got) * 1800)
				Deps.Notify(player, "Ya tenías el máximo de casillas: te dimos ⚡ Boost x2", "gold")
			end
		end
		if product.Stars then
			data.Stars = (data.Stars or 0) + product.Stars
			Deps.Notify(player, "⭐ ¡+" .. product.Stars .. " estrellas!", "gold")
		end
		if product.Skin then
			data.SkinInv[product.Skin] = (data.SkinInv[product.Skin] or 0) + 1
			local sk = Config.Skins[product.Skin]
			Deps.Notify(player, "🎨 ¡Skin " .. sk.Icon .. " " .. sk.Name .. " agregada! Póntela en 🐾 Mascotas", "gold")
		end
		if product.WeaponSkin then
			data.WeaponSkins[product.WeaponSkin] = true
			data.WeaponSkin = product.WeaponSkin
			local wk = Config.WeaponSkinById[product.WeaponSkin]
			Deps.Notify(player, "⚔️ ¡Skin de arma " .. wk.Icon .. " " .. wk.Name .. " puesta!", "gold")
			Deps.Combat.GiveWeapon(player)
		end
		if product.Teleport then
			Deps.World.OnTeleportPaid(player, data)
		end
		if product.BoostSeconds then
			Deps.Stats.AddBoost(data, product.BoostSeconds)
			Deps.Notify(player, "⚡ ¡Boost x2 activado!", "gold")
		end
		if not product.Teleport then
			Deps.Effect(player, "Confetti")
		end

		table.insert(data.Receipts, info.PurchaseId)
		if #data.Receipts > 100 then
			table.remove(data.Receipts, 1)
		end
		Deps.MarkDirty(player)

		if not Deps.DataService.Save(player) then
			-- El recibo ya quedó anotado: si Roblox reintenta, no se duplica.
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

return M
