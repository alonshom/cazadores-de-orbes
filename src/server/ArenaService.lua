--[[
	ArenaService — arenas de pelea 1 vs 1 y 2 vs 2 por ORBES.

	En cada isla hay un islote "Arena" con un ring redondo y dos círculos de
	espera (1 vs 1 y 2 vs 2). Cuando un círculo se llena y todos se quedan
	parados la cuenta regresiva, entran al ring:
	  • cada uno apuesta el 30% de los orbes de su MOCHILA (se juntan en un bote)
	  • solo se pueden golpear con el equipo contrario (sin fuego amigo)
	  • nadie de afuera puede entrar ni pegar
	  • quien llega a 0 de vida queda fuera (no muere ni suelta botín)
	  • gana el equipo que deja al otro fuera; si se acaba el tiempo, gana el
	    que tenga más jugadores en pie (y si empatan, más vida). Empate total =
	    se devuelven las apuestas.
	  • el equipo ganador se reparte el bote + un premio en monedas.
	Todo se decide en el SERVIDOR.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Arena = {}
local Deps
local A = Config.Arena
local M = Enum.Material

local arenas = {} -- [zone] = { ... }
local inMatch = {} -- [player] = { arena = a, side = 1|2, out = bool, stake = n }

local function make(class, props)
	local inst = Instance.new(class)
	local parent = props.Parent
	props.Parent = nil
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function block(props)
	props.Anchored = true
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	props.CanQuery = props.CanQuery == true
	return make("Part", props)
end

local function label(parent, text, color, size, offset, maxDist)
	local gui = make("BillboardGui", {
		Size = UDim2.new(size.X * 0.6, 110, size.Y * 0.6, 40), StudsOffset = offset, MaxDistance = maxDist or 180, LightInfluence = 0, Parent = parent,
	})
	local l = make("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = text, TextScaled = true,
		Font = Enum.Font.FredokaOne, TextColor3 = color, Parent = gui,
	})
	make("UIStroke", { Thickness = 2, Parent = l })
	return l
end

---------------------------------------------------------------------------
-- Construcción (ring redondo hecho de cuadraditos + círculos de espera)
---------------------------------------------------------------------------
local function buildArena(i, folder)
	local layout = Config.ArenaLayout(i)
	local center = layout.Center
	local gy = Deps.World.GroundAt(center.X, center.Z) or 0
	center = Vector3.new(center.X, gy, center.Z)
	local zone = Config.Zones[i]
	local RR = A.RingRadius
	local model = make("Folder", { Name = "Arena_" .. i, Parent = folder })

	-- piso redondo: filas de bloques en dos tonos (de lejos se ve un círculo)
	local step = 3
	local rows = math.floor(RR * 2 / step)
	for n = 0, rows - 1 do
		local z = -RR + (n + 0.5) * step
		local half = math.floor(math.sqrt(math.max(0, RR * RR - z * z)) / step + 0.5) * step
		if half > 0 then
			local p = block({ Size = Vector3.new(half * 2, 1, step), Position = center + Vector3.new(0, 0.5, z),
				Color = n % 2 == 0 and Color3.fromRGB(235, 225, 205) or Color3.fromRGB(220, 208, 186), Material = M.Plastic, Parent = model })
			p.TopSurface = Enum.SurfaceType.Studs
		end
	end
	-- línea central y círculo del medio
	block({ Size = Vector3.new(0.4, 0.15, RR * 2 - 4), CFrame = CFrame.lookAt(center + Vector3.new(0, 1.05, 0), center + Vector3.new(0, 1.05, 0) + layout.ToMain),
		Color = Color3.fromRGB(255, 255, 255), Material = M.SmoothPlastic, CanCollide = false, Parent = model })
	for n = 0, 15 do
		local a = n / 16 * math.pi * 2
		block({ Size = Vector3.new(1.2, 0.15, 1.2), Position = center + Vector3.new(math.cos(a) * 5, 1.05, math.sin(a) * 5),
			Color = zone.Color, Material = M.Neon, CanCollide = false, Parent = model })
	end
	-- borde: aro de cubos alternando los colores de los equipos
	local count = 40
	for n = 0, count - 1 do
		local a = n / count * math.pi * 2
		block({ Size = Vector3.new(2.2, 2, 3.6), CFrame = CFrame.new(center + Vector3.new(math.cos(a) * (RR + 1), 1.5, math.sin(a) * (RR + 1))) * CFrame.Angles(0, -a, 0),
			Color = A.TeamColors[(n % 2) + 1], Material = M.Plastic, Parent = model })
	end
	-- pared de energía (se ve un poco) + pared invisible alta (no se puede entrar ni salir saltando)
	local segs = 28
	for n = 0, segs - 1 do
		local a = (n + 0.5) / segs * math.pi * 2
		local len = 2 * math.pi * (RR + 2) / segs + 0.6
		local cf = CFrame.new(center + Vector3.new(math.cos(a) * (RR + 2), 0, math.sin(a) * (RR + 2))) * CFrame.Angles(0, -a, 0)
		block({ Size = Vector3.new(0.4, 10, len), CFrame = cf * CFrame.new(0, 7, 0), Color = zone.Color, Material = M.ForceField,
			Transparency = 0.55, CanCollide = false, CastShadow = false, Parent = model })
		block({ Size = Vector3.new(2, 80, len), CFrame = cf * CFrame.new(0, 40, 0), Transparency = 1, CanCollide = true,
			CanTouch = false, CastShadow = false, Parent = model })
	end
	-- cartel de estado
	local signPart = block({ Size = Vector3.one, Position = center + Vector3.new(0, 18, 0), Transparency = 1, CanCollide = false,
		CanTouch = false, Parent = model })
	local status = label(signPart, "⚔️ ARENA\nPárate en un círculo para pelear", Color3.fromRGB(255, 240, 200), Vector2.new(14, 4), Vector3.zero)

	local arena = { zone = i, center = center, toMain = layout.ToMain, status = status, pads = {}, match = nil }
	-- círculos de espera
	for padIndex, padDef in ipairs(layout.Pads) do
		local pos = padDef.Pos
		local py = Deps.World.GroundAt(pos.X, pos.Z) or gy
		pos = Vector3.new(pos.X, py, pos.Z)
		local mode = padDef.Mode
		local disk = block({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, A.PadRadius * 2, A.PadRadius * 2),
			CFrame = CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = mode.Color, Material = M.Neon,
			Transparency = 0.25, CanCollide = false, CastShadow = false, Parent = model })
		for n = 0, 11 do
			local a = n / 12 * math.pi * 2
			block({ Size = Vector3.new(1.4, 0.8, 1.4), Position = pos + Vector3.new(math.cos(a) * (A.PadRadius + 0.6), 0.4, math.sin(a) * (A.PadRadius + 0.6)),
				Color = Color3.fromRGB(255, 255, 255), Material = M.Plastic, Parent = model })
		end
		local anchor = block({ Size = Vector3.one, Position = pos + Vector3.new(0, padIndex == 1 and 6.5 or 12, 0), Transparency = 1, CanCollide = false,
			CanTouch = false, Parent = model })
		local l = label(anchor, "", Color3.new(1, 1, 1), Vector2.new(9, 3.4), Vector3.zero, 110) -- de lejos solo se ve el cartel grande
		table.insert(arena.pads, { mode = mode, pos = pos, label = l, since = {}, countdown = nil })
	end
	arenas[i] = arena
end

---------------------------------------------------------------------------
-- Utilidades
---------------------------------------------------------------------------
local function rootOf(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then
		return root, hum
	end
	return nil
end

local function flatDist(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function setHighlight(player, color)
	local char = player.Character
	if not char then
		return
	end
	local old = char:FindFirstChild("ArenaHighlight")
	if old then
		old:Destroy()
	end
	if color then
		make("Highlight", { Name = "ArenaHighlight", FillTransparency = 0.85, FillColor = color, OutlineColor = color,
			DepthMode = Enum.HighlightDepthMode.Occluded, Parent = char })
	end
end

-- Lugar fuera del ring (al lado de los círculos), mirando al ring
local function outsideCFrame(arena)
	local p = arena.center + arena.toMain * (A.RingRadius + 6) + Vector3.new(0, 4, 0)
	return CFrame.lookAt(p, Vector3.new(arena.center.X, p.Y, arena.center.Z))
end

local function clearPlayer(player)
	inMatch[player] = nil
	player:SetAttribute("ArenaSide", nil)
	player:SetAttribute("ArenaEnd", nil)
	setHighlight(player, nil)
end

---------------------------------------------------------------------------
-- Pelea
---------------------------------------------------------------------------
local function sideAlive(match, side)
	local n, hp = 0, 0
	for _, p in ipairs(match.sides[side]) do
		local rec = inMatch[p]
		if rec and not rec.out and p.Parent then
			n += 1
			local _, hum = rootOf(p)
			if hum then
				hp += hum.Health / math.max(1, hum.MaxHealth)
			end
		end
	end
	return n, hp
end

local function endMatch(arena, winner)
	local match = arena.match
	if not match or match.ended then
		return
	end
	match.ended = true
	local everyone = {}
	for side = 1, 2 do
		for _, p in ipairs(match.sides[side]) do
			table.insert(everyone, p)
		end
	end
	local zoneName = Config.Zones[arena.zone].Name
	if winner then
		local winners = {}
		for _, p in ipairs(match.sides[winner]) do
			if p.Parent and Deps.DataService.Get(p) then
				table.insert(winners, p)
			end
		end
		local share = #winners > 0 and math.floor(match.pot / #winners) or 0
		local names = {}
		for _, p in ipairs(winners) do
			local data = Deps.DataService.Get(p)
			local bonus = Config.ScaleReward(data, A.BonusCoins)
			data.Orbs += share -- el bote va a la mochila (se puede pasar del límite)
			data.Coins += bonus
			data.TotalCoins += bonus
			Deps.Quests.Add(p, "Arena", 1)
			Deps.Stats.AddHistory(data, "🏆 Ganaste en la arena: +" .. Util.Format(share) .. " orbes y 💰 " .. Util.Format(bonus))
			Deps.Effect(p, "Confetti")
			Deps.Effect(p, "Reward", bonus)
			Deps.Notify(p, "🏆 ¡GANASTE! +" .. Util.Format(share) .. " orbes ✨ y 💰 " .. Util.Format(bonus), "gold")
			Deps.MarkDirty(p)
			table.insert(names, p.DisplayName)
		end
		for _, p in ipairs(match.sides[3 - winner]) do
			if p.Parent then
				Deps.Notify(p, "💫 Perdiste esta vez… ¡la revancha te espera!", "warn")
				local data = Deps.DataService.Get(p)
				if data then
					Deps.Stats.AddHistory(data, "💫 Perdiste en la arena (" .. Util.Format(inMatch[p] and inMatch[p].stake or 0) .. " orbes)")
				end
			end
		end
		if #names > 0 then
			Deps.Announce("⚔️ " .. table.concat(names, " y ") .. " ganó en la arena " .. match.mode.Name .. " de " .. zoneName
				.. " (bote: " .. Util.Format(match.pot) .. " orbes)", A.TeamColors[winner])
		end
	else
		-- empate: se devuelve lo apostado
		for _, p in ipairs(everyone) do
			local rec = inMatch[p]
			local data = Deps.DataService.Get(p)
			if rec and data then
				data.Orbs += rec.stake
				Deps.Notify(p, "🤝 ¡Empate! Recuperas tu apuesta", "info")
				Deps.MarkDirty(p)
			end
		end
	end
	-- todos afuera del ring
	for _, p in ipairs(everyone) do
		local root, hum = rootOf(p)
		if root and flatDist(root.Position, arena.center) <= A.RingRadius + 6 then
			p.Character:PivotTo(outsideCFrame(arena))
			hum.Health = hum.MaxHealth
		end
		clearPlayer(p)
	end
	arena.match = nil
end

local function checkEnd(arena)
	local match = arena.match
	if not match or match.ended then
		return
	end
	local n1, hp1 = sideAlive(match, 1)
	local n2, hp2 = sideAlive(match, 2)
	if n1 == 0 and n2 == 0 then
		endMatch(arena, nil)
	elseif n1 == 0 then
		endMatch(arena, 2)
	elseif n2 == 0 then
		endMatch(arena, 1)
	elseif os.clock() >= match.endsAt then
		if n1 ~= n2 then
			endMatch(arena, n1 > n2 and 1 or 2)
		elseif math.abs(hp1 - hp2) > 0.05 then
			endMatch(arena, hp1 > hp2 and 1 or 2)
		else
			endMatch(arena, nil)
		end
	end
end

-- Queda fuera de la pelea (por llegar a 0 de vida, salir del ring o irse)
function Arena.Eliminate(player, by)
	local rec = inMatch[player]
	if not rec or rec.out then
		return
	end
	rec.out = true
	setHighlight(player, nil)
	player:SetAttribute("ArenaSide", nil)
	player:SetAttribute("ArenaEnd", nil)
	local arena = rec.arena
	local root, hum = rootOf(player)
	if root and player.Parent then
		player.Character:PivotTo(outsideCFrame(arena))
		hum.Health = hum.MaxHealth
		Deps.Effect(player, "Died", by and by.DisplayName or nil, 0)
	end
	if by and by.Parent then
		Deps.Effect(by, "Killed", player.DisplayName, 0)
		Deps.Notify(by, "⚔️ ¡Sacaste a " .. player.DisplayName .. " del ring!", "gold")
	end
	checkEnd(arena)
end

local function startMatch(arena, pad, players)
	local mode = pad.mode
	-- equipos: si dos jugadores ya son compañeros de equipo, van juntos
	local sides = { {}, {} }
	if mode.Size == 1 then
		sides = { { players[1] }, { players[2] } }
	else
		local pairIdx
		for a = 2, #players do
			if Deps.Teams.SameTeam(players[1], players[a]) then
				pairIdx = a
				break
			end
		end
		pairIdx = pairIdx or 2
		table.insert(sides[1], players[1])
		table.insert(sides[1], players[pairIdx])
		for k = 2, #players do
			if k ~= pairIdx then
				table.insert(sides[2], players[k])
			end
		end
	end

	local match = { mode = mode, sides = sides, pot = 0, endsAt = os.clock() + A.Duration }
	arena.match = match
	local perp = Vector3.new(-arena.toMain.Z, 0, arena.toMain.X)
	for side = 1, 2 do
		for k, p in ipairs(sides[side]) do
			local data = Deps.DataService.Get(p)
			local stake = data and math.floor(data.Orbs * A.StakePercent) or 0
			if data then
				data.Orbs -= stake
				Deps.MarkDirty(p)
			end
			match.pot += stake
			inMatch[p] = { arena = arena, side = side, out = false, stake = stake }
			local dir = side == 1 and perp or -perp
			local spot = arena.center + dir * (A.RingRadius - 6) + arena.toMain * ((k - 1.5) * 8 * (mode.Size > 1 and 1 or 0))
			spot = Vector3.new(spot.X, arena.center.Y + 4, spot.Z)
			local root, hum = rootOf(p)
			if root then
				root.AssemblyLinearVelocity = Vector3.zero
				p.Character:PivotTo(CFrame.lookAt(spot, Vector3.new(arena.center.X, spot.Y, arena.center.Z)))
				hum.Health = hum.MaxHealth
				local ff = p.Character:FindFirstChildOfClass("ForceField")
				if ff then
					ff:Destroy()
				end
			end
			setHighlight(p, A.TeamColors[side])
			p:SetAttribute("ArenaSide", side)
			p:SetAttribute("ArenaEnd", os.time() + A.Duration)
			Deps.Notify(p, "⚔️ ¡A PELEAR! Equipo " .. A.TeamNames[side] .. " · apostaste " .. Util.Format(stake) .. " orbes", "gold")
		end
	end
	Deps.Announce("⚔️ ¡Pelea " .. mode.Name .. " en la arena de " .. Config.Zones[arena.zone].Name .. "! Bote: "
		.. Util.Format(match.pot) .. " orbes", Color3.fromRGB(255, 200, 90))
end

---------------------------------------------------------------------------
-- Ciclo (4 veces por segundo)
---------------------------------------------------------------------------
local function tickArena(arena)
	local now = os.clock()
	if arena.match then
		local match = arena.match
		-- quien salió del ring, murió o se desconectó queda fuera
		for side = 1, 2 do
			for _, p in ipairs(match.sides[side]) do
				local rec = inMatch[p]
				if rec and not rec.out then
					local root = rootOf(p)
					if not p.Parent or not root or flatDist(root.Position, arena.center) > A.RingRadius + 4 then
						Arena.Eliminate(p, nil)
					end
				end
			end
		end
		checkEnd(arena)
		if arena.match then
			local left = math.max(0, math.ceil(arena.match.endsAt - now))
			local n1 = sideAlive(arena.match, 1)
			local n2 = sideAlive(arena.match, 2)
			arena.status.Text = string.format("⚔️ %s  ·  🔴 %d vs %d 🔵\n⏱️ %d:%02d  ·  Bote %s ✨", arena.match.mode.Name, n1, n2,
				left // 60, left % 60, Util.Format(arena.match.pot))
		end
		for _, pad in ipairs(arena.pads) do
			pad.label.Text = pad.mode.Name .. "\n🔒 Ring ocupado"
			pad.countdown = nil
		end
		-- los de afuera no pueden meterse al ring
		for _, p in ipairs(Players:GetPlayers()) do
			if not inMatch[p] or inMatch[p].arena ~= arena or inMatch[p].out then
				local root = rootOf(p)
				if root and flatDist(root.Position, arena.center) < A.RingRadius + 1 and math.abs(root.Position.Y - arena.center.Y) < 40 then
					p.Character:PivotTo(outsideCFrame(arena))
				end
			end
		end
		return
	end

	arena.status.Text = "⚔️ ARENA\nPárate en un círculo para pelear"
	for _, pad in ipairs(arena.pads) do
		local need = pad.mode.Size * 2
		local present = {}
		for _, p in ipairs(Players:GetPlayers()) do
			local root = rootOf(p)
			local data = Deps.DataService.Get(p)
			if root and data and not inMatch[p] and flatDist(root.Position, pad.pos) <= A.PadRadius + 0.5
				and math.abs(root.Position.Y - pad.pos.Y) < 9 then
				pad.since[p] = pad.since[p] or now
				table.insert(present, p)
			else
				pad.since[p] = nil
			end
		end
		for p in pairs(pad.since) do
			if not table.find(present, p) then
				pad.since[p] = nil
			end
		end
		table.sort(present, function(a, b)
			return pad.since[a] < pad.since[b]
		end)
		if #present >= need then
			local group = { table.unpack(present, 1, need) }
			pad.countdown = pad.countdown or now
			local left = A.Countdown - (now - pad.countdown)
			pad.label.Text = pad.mode.Name .. "\n⏳ ¡Empieza en " .. math.max(1, math.ceil(left)) .. "!"
			if left <= 0 and not arena.match then
				pad.countdown = nil
				pad.since = {}
				startMatch(arena, pad, group)
				return
			end
		else
			pad.countdown = nil
			pad.label.Text = pad.mode.Name .. "\n👥 " .. #present .. "/" .. need .. " · Apuesta 30% de tu mochila"
		end
	end
end

---------------------------------------------------------------------------
-- Reglas de daño (las usa CombatService)
---------------------------------------------------------------------------
-- nil  = ninguno está peleando en la arena (reglas normales)
-- true = rivales en la MISMA pelea (se pueden golpear aunque sean de un equipo)
-- false = no se pueden golpear (compañeros de arena, o uno adentro y otro afuera)
function Arena.CanHit(attacker, victim)
	local a, b = inMatch[attacker], inMatch[victim]
	if not a and not b then
		return nil
	end
	if a and b and not a.out and not b.out and a.arena == b.arena and a.side ~= b.side then
		return true
	end
	return false
end

function Arena.InMatch(player)
	local rec = inMatch[player]
	return rec ~= nil and not rec.out
end

function Arena.Init(deps)
	Deps = deps
	local map = workspace:WaitForChild("Map")
	local folder = make("Folder", { Name = "Arenas", Parent = map })
	for i = 1, #Config.Zones do
		local ok, err = pcall(buildArena, i, folder)
		if not ok then
			warn("[Arena] No se pudo construir la arena " .. i .. ":", err)
		end
	end
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, arena in pairs(arenas) do
				local ok, err = pcall(tickArena, arena)
				if not ok then
					warn("[Arena]", err)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		if inMatch[player] then
			Arena.Eliminate(player, nil)
			inMatch[player] = nil
		end
	end)
end

return Arena
