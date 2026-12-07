--[[
	QuestService — misiones diarias. Cada día (UTC) cada jugador recibe 3
	misiones distintas elegidas de Config.QuestPool. Al completarlas se
	reclaman en el panel "Misiones". Completar las 3 da un premio extra.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Quests = {}
local Deps

local function today()
	return math.floor(os.time() / 86400)
end

local function fail(msg)
	return { ok = false, err = msg }
end

-- Genera las misiones del día (mismas para el jugador aunque cambie de servidor)
local function roll(player, day)
	local rng = Random.new(day * 7919 + player.UserId % 100000)
	local pool = {}
	for i = 1, #Config.QuestPool do
		pool[i] = i
	end
	local list = {}
	for _ = 1, Config.QuestsPerDay do
		local idx = table.remove(pool, rng:NextInteger(1, #pool))
		local q = Config.QuestPool[idx]
		local tier = rng:NextInteger(1, #q.Goals)
		table.insert(list, { Id = q.Id, Goal = q.Goals[tier], Tier = tier, P = 0, Claimed = false })
	end
	return list
end

-- Asegura que el jugador tenga las misiones de HOY
function Quests.Ensure(player, data)
	local day = today()
	if not data.Quests or data.Quests.Day ~= day then
		data.Quests = { Day = day, List = roll(player, day), Bonus = false }
	end
	return data.Quests
end

-- Suma progreso a todas las misiones de ese tipo
function Quests.Add(player, kind, amount)
	local data = Deps.DataService.Get(player)
	if not data then
		return
	end
	local q = Quests.Ensure(player, data)
	for _, quest in ipairs(q.List) do
		if quest.Id == kind and quest.P < quest.Goal then
			quest.P = math.min(quest.Goal, quest.P + amount)
			if quest.P >= quest.Goal then
				Deps.Notify(player, "📋 ¡Misión completada! Reclámala en 📋 Misiones", "gold")
			end
			Deps.MarkDirty(player)
		end
	end
end

local function defOf(id)
	for _, q in ipairs(Config.QuestPool) do
		if q.Id == id then
			return q
		end
	end
	return nil
end

function Quests.RewardOf(data, quest)
	local def = defOf(quest.Id)
	return Config.ScaleReward(data, (def and def.Reward or 300) * quest.Tier)
end

function Quests.Claim(player, index)
	local data = Deps.DataService.Get(player)
	if not data or type(index) ~= "number" then
		return fail("Misión inválida")
	end
	local q = Quests.Ensure(player, data)
	local quest = q.List[index]
	if not quest then
		return fail("Misión inválida")
	end
	if quest.Claimed then
		return fail("Ya la reclamaste")
	end
	if quest.P < quest.Goal then
		return fail("Aún no la completas")
	end
	quest.Claimed = true
	local amount = Quests.RewardOf(data, quest)
	data.Coins += amount
	data.TotalCoins += amount
	Deps.Effect(player, "Reward", amount)
	Deps.Stats.AddHistory(data, "📋 Misión cumplida: +" .. Util.Format(amount) .. " 💰")

	-- ¿las 3 listas? premio extra
	local all = true
	for _, other in ipairs(q.List) do
		if not other.Claimed then
			all = false
		end
	end
	if all and not q.Bonus then
		q.Bonus = true
		local bonus = Config.ScaleReward(data, 600 * Config.QuestBonusAll)
		data.Coins += bonus
		data.TotalCoins += bonus
		Deps.Stats.AddBoost(data, 900)
		Deps.Effect(player, "Confetti")
		Deps.Notify(player, "🏆 ¡Todas las misiones de hoy! +" .. Util.Format(bonus) .. " 💰 y ⚡ Boost x2 15 min", "gold")
	end
	Deps.MarkDirty(player)
	return { ok = true }
end

-- Lo que ve el cliente
function Quests.Snapshot(player, data)
	local q = Quests.Ensure(player, data)
	local list = {}
	for _, quest in ipairs(q.List) do
		local def = defOf(quest.Id)
		table.insert(list, {
			Text = string.format(def and def.Text or "%d", quest.Goal),
			P = quest.P,
			Goal = quest.Goal,
			Claimed = quest.Claimed,
			Reward = Quests.RewardOf(data, quest),
		})
	end
	return { List = list, Bonus = q.Bonus, ResetIn = (today() + 1) * 86400 - os.time() }
end

function Quests.Init(deps)
	Deps = deps
end

return Quests
