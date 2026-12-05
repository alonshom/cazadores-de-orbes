--[[
	TeamService — equipos de hasta 4 jugadores dentro del servidor.
	- Los compañeros NO se pueden dañar entre sí.
	- Cada compañero da +5% de orbes a todos (máx. +15%).
	- Invitación -> el otro acepta desde el panel "Equipo".
	El equipo se guarda en el atributo "Team" (id) para que todos lo vean.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Teams = {}
local Deps
local teams = {} -- [id] = { Leader = player, Members = { player, ... } }
local teamOf = {} -- [player] = id
local invites = {} -- [target] = { [fromPlayer] = expireTime }
local nextId = 1

local function fail(msg)
	return { ok = false, err = msg }
end

local function refresh(id)
	local team = teams[id]
	if not team then
		return
	end
	local bonus = math.min(#team.Members - 1, 3) * Config.Team.BonusPerMate
	for _, member in ipairs(team.Members) do
		member:SetAttribute("Team", id)
		member:SetAttribute("TeamName", team.Leader.DisplayName)
		Deps.Stats.TeamBoost[member] = bonus
		Deps.MarkDirty(member)
	end
end

function Teams.SameTeam(a, b)
	return teamOf[a] ~= nil and teamOf[a] == teamOf[b]
end

function Teams.TeamName(player)
	local id = teamOf[player]
	return id and teams[id] and teams[id].Leader.DisplayName or nil
end

local function removeFrom(player)
	local id = teamOf[player]
	local team = id and teams[id]
	teamOf[player] = nil
	Deps.Stats.TeamBoost[player] = nil
	if player.Parent then
		player:SetAttribute("Team", nil)
		player:SetAttribute("TeamName", nil)
		Deps.MarkDirty(player)
	end
	if not team then
		return
	end
	local idx = table.find(team.Members, player)
	if idx then
		table.remove(team.Members, idx)
	end
	if #team.Members <= 1 then
		-- equipo de 1 = se disuelve
		for _, m in ipairs(team.Members) do
			teamOf[m] = nil
			Deps.Stats.TeamBoost[m] = nil
			m:SetAttribute("Team", nil)
			m:SetAttribute("TeamName", nil)
			Deps.Notify(m, "🤝 Tu equipo se disolvió", "info")
			Deps.MarkDirty(m)
		end
		teams[id] = nil
		return
	end
	if team.Leader == player then
		team.Leader = team.Members[1]
	end
	for _, m in ipairs(team.Members) do
		Deps.Notify(m, "🤝 " .. player.DisplayName .. " salió del equipo", "info")
	end
	refresh(id)
end

function Teams.Invite(player, userId)
	local target = type(userId) == "number" and Players:GetPlayerByUserId(userId)
	if not target or target == player then
		return fail("Jugador inválido")
	end
	if Teams.SameTeam(player, target) then
		return fail("Ya está en tu equipo")
	end
	local id = teamOf[player]
	if id and #teams[id].Members >= Config.Team.MaxSize then
		return fail("Tu equipo está lleno (máx. " .. Config.Team.MaxSize .. ")")
	end
	invites[target] = invites[target] or {}
	invites[target][player] = os.clock() + Config.Team.InviteTime
	Deps.Notify(target, "🤝 " .. player.DisplayName .. " te invita a su equipo. Abre 🤝 Equipo para aceptar", "gold")
	Deps.MarkDirty(target)
	return { ok = true, msg = "Invitación enviada a " .. target.DisplayName }
end

function Teams.Accept(player, userId)
	local from = type(userId) == "number" and Players:GetPlayerByUserId(userId)
	local list = invites[player]
	if not from or not list or not list[from] or list[from] < os.clock() then
		return fail("La invitación expiró")
	end
	list[from] = nil
	local id = teamOf[from]
	if not id then
		id = nextId
		nextId += 1
		teams[id] = { Leader = from, Members = { from } }
		teamOf[from] = id
	end
	if #teams[id].Members >= Config.Team.MaxSize then
		return fail("Ese equipo está lleno")
	end
	if teamOf[player] then
		removeFrom(player)
	end
	table.insert(teams[id].Members, player)
	teamOf[player] = id
	for _, m in ipairs(teams[id].Members) do
		Deps.Notify(m, "🤝 " .. player.DisplayName .. " se unió al equipo de " .. teams[id].Leader.DisplayName, "gold")
	end
	refresh(id)
	return { ok = true }
end

function Teams.Leave(player)
	if not teamOf[player] then
		return fail("No estás en un equipo")
	end
	removeFrom(player)
	return { ok = true }
end

-- Para el panel del cliente
function Teams.Snapshot(player)
	local mates = {}
	local id = teamOf[player]
	if id and teams[id] then
		for _, m in ipairs(teams[id].Members) do
			table.insert(mates, { Name = m.DisplayName, UserId = m.UserId, Leader = teams[id].Leader == m })
		end
	end
	local inv = {}
	for from, expire in pairs(invites[player] or {}) do
		if expire > os.clock() and from.Parent then
			table.insert(inv, { Name = from.DisplayName, UserId = from.UserId })
		end
	end
	return { Members = mates, Invites = inv }
end

function Teams.Init(deps)
	Deps = deps
	Players.PlayerRemoving:Connect(function(player)
		removeFrom(player)
		invites[player] = nil
		for _, list in pairs(invites) do
			list[player] = nil
		end
	end)
end

return Teams
