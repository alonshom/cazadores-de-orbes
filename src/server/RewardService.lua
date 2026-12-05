--[[
	RewardService — retención: racha diaria (7 días), regalos por tiempo
	jugado y bonus por jugar con amigos (crecimiento viral).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local R = {}
local Deps
local friendCache = {} -- ["a:b"] = bool

local function fail(msg)
	return { ok = false, err = msg }
end

function R.ClaimDaily(player)
	local data = Deps.DataService.Get(player)
	if not data then
		return fail("Cargando...")
	end
	local now = os.time()
	local daily = data.Daily
	if daily.Last > 0 and now - daily.Last < Config.DailyCooldown then
		return fail("Vuelve en " .. Util.FormatTime(daily.Last + Config.DailyCooldown - now))
	end
	if now - daily.Last > Config.DailyStreakBreak then
		daily.Streak = 0
	end
	daily.Streak = daily.Streak % #Config.DailyRewards + 1
	daily.Last = now
	local amount = Config.ScaleReward(data, Config.DailyRewards[daily.Streak])
	data.Coins += amount
	data.TotalCoins += amount
	if daily.Streak == #Config.DailyRewards then
		Deps.Stats.AddBoost(data, 900)
		Deps.Notify(player, "🔥 ¡Racha de 7 días! Boost x2 por 15 min", "gold")
	end
	Deps.Effect(player, "Reward", amount)
	Deps.MarkDirty(player)
	return { ok = true }
end

function R.ClaimPlaytime(player, index)
	local data = Deps.DataService.Get(player)
	local session = Deps.Stats.Session[player]
	local gift = type(index) == "number" and Config.PlaytimeGifts[index]
	if not data or not session or not gift then
		return fail("Regalo inválido")
	end
	if session.Claimed[index] then
		return fail("Ya reclamado")
	end
	if os.time() - session.Start < gift.Minutes * 60 then
		return fail("Aún no está listo")
	end
	session.Claimed[index] = true
	if gift.Type == "Coins" then
		local amount = Config.ScaleReward(data, gift.Amount)
		data.Coins += amount
		data.TotalCoins += amount
		Deps.Effect(player, "Reward", amount)
	elseif gift.Type == "Boost" then
		Deps.Stats.AddBoost(data, gift.Seconds)
		Deps.Notify(player, "⚡ Boost x2 por " .. Util.FormatTime(gift.Seconds), "gold")
		Deps.Effect(player, "Confetti")
	end
	Deps.MarkDirty(player)
	return { ok = true }
end

local function areFriends(a, b)
	local key = math.min(a.UserId, b.UserId) .. ":" .. math.max(a.UserId, b.UserId)
	if friendCache[key] == nil then
		local ok, result = pcall(a.IsFriendsWith, a, b.UserId)
		friendCache[key] = ok and result or false
	end
	return friendCache[key]
end

function R.RecalcFriends()
	local list = Players:GetPlayers()
	for _, p in ipairs(list) do
		local count = 0
		for _, other in ipairs(list) do
			if other ~= p and areFriends(p, other) then
				count += 1
			end
		end
		local boost = math.min(Config.FriendBoostMax, count * Config.FriendBoostPer)
		if (Deps.Stats.FriendBoost[p] or 0) < boost then
			Deps.Notify(p, "👥 ¡Bonus de amigos: +" .. math.floor(boost * 100) .. "% orbes!", "gold")
		end
		Deps.Stats.FriendBoost[p] = boost
		Deps.MarkDirty(p)
	end
end

function R.Init(deps)
	Deps = deps
	Players.PlayerRemoving:Connect(function(player)
		Deps.Stats.FriendBoost[player] = nil
		task.defer(R.RecalcFriends)
	end)
end

return R
