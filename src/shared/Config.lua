--[[
	CONFIG — Todo el balance del juego vive aquí.
	Cambia números, precios, mascotas y probabilidades SIN tocar la lógica.
	Este módulo lo leen servidor y cliente (las probabilidades que ve el
	jugador son exactamente las mismas que usa el servidor).
]]

local Config = {}

Config.GameName = "Cazadores de Orbes"
Config.DataStoreName = "OrbHunters_Data_v1"
Config.LeaderboardStoreName = "OrbHunters_TopCoins_v1"

-- Pon true para probar todos los pases dentro de Studio sin comprarlos.
Config.StudioGrantAllPasses = false

---------------------------------------------------------------------------
-- MUNDO
---------------------------------------------------------------------------
Config.IslandRadius = 150 -- radio de la isla PRINCIPAL de cada zona (studs). Cabe ~10 jugadores cómodos
Config.ZoneSpacing = 440 -- distancia entre las islas principales
Config.BarrierPad = 12 -- el muro invisible de una zona bloqueada queda a esta distancia de la orilla
Config.BarrierRadius = Config.IslandRadius + Config.BarrierPad
-- Islotes (ramificaciones GRATIS de cada zona, unidos con puentes).
-- "Gate" es el islote que lleva hacia la siguiente zona (ahí está la puerta de compra).
Config.Islets = {
	{ Id = "North", Offset = Vector3.new(15, 0, -240), Radius = 62, Role = "Village" },
	{ Id = "South", Offset = Vector3.new(-20, 0, 238), Radius = 56, Role = "Secret" },
	{ Id = "Gate", Offset = Vector3.new(215, 0, 0), Radius = 40, Role = "Gateway" },
	-- v16: más ramificaciones
	{ Id = "Arena", Offset = Vector3.new(165, 0, -190), Radius = 48, Role = "Arena" }, -- arenas de pelea 1v1 / 2v2
	{ Id = "Garden", Offset = Vector3.new(175, 0, 180), Radius = 42, Role = "Garden" }, -- jardín con estanque
	{ Id = "Treasure", Offset = Vector3.new(265, 0, 270), Radius = 26, Role = "Treasure", From = "Garden" }, -- islote escondido DETRÁS del jardín
	{ Id = "Lookout", Offset = Vector3.new(-140, 0, -215), Radius = 40, Role = "Lookout" }, -- mirador con torre
}
Config.IsletById = {}
for _, islet in ipairs(Config.Islets) do
	Config.IsletById[islet.Id] = islet
end
Config.GrassLength = 0.35 -- largo del pasto (0.1 a 1; Roblox usa 0.7 por defecto)
Config.OrbsPerZone = 140
Config.OrbSpawnInterval = 0.35 -- segundos entre reapariciones
Config.CollectTick = 0.1 -- frecuencia con la que el servidor revisa el imán

Config.OrbTypes = {
	{ Id = "Common", Name = "Común", Value = 1, Weight = 700, Color = Color3.fromRGB(110, 200, 255), Size = 1.6 },
	{ Id = "Rare", Name = "Raro", Value = 3, Weight = 220, Color = Color3.fromRGB(120, 255, 140), Size = 2.0 },
	{ Id = "Epic", Name = "Épico", Value = 10, Weight = 70, Color = Color3.fromRGB(200, 110, 255), Size = 2.4 },
	{ Id = "Legendary", Name = "Legendario", Value = 40, Weight = 10, Color = Color3.fromRGB(255, 200, 60), Size = 3.0 },
}
Config.GoldenOrb = { Id = "Golden", Name = "Dorado", Value = 120, Color = Color3.fromRGB(255, 215, 0), Size = 3.4 }

-- PRECIOS (v16): calculados con una simulación de lo que gana un jugador normal
-- (~6 monedas/s x multiplicador de la isla x mascotas, gastando ~40% en huevos).
-- Tiempo aproximado en cada isla antes de poder comprar la siguiente:
--   Pradera 2 min · Desierto 3 · Glaciar 5 · Volcán 8 · Cosmos 12 · Bosque 18 · Dulce 28 · Celestial 45+
-- Fácil al inicio, cada vez más difícil al final.
Config.Zones = {
	{ Name = "Pradera Brillante", Price = 0, Mult = 1, Color = Color3.fromRGB(96, 200, 86), Theme = "Meadow" },
	{ Name = "Desierto Dorado", Price = 500, Mult = 4, Color = Color3.fromRGB(240, 200, 110), Theme = "Desert" },
	{ Name = "Glaciar Cristal", Price = 5000, Mult = 15, Color = Color3.fromRGB(170, 225, 255), Theme = "Ice" },
	{ Name = "Volcán Rugiente", Price = 100000, Mult = 60, Color = Color3.fromRGB(255, 90, 40), Theme = "Volcano" },
	{ Name = "Cosmos Infinito", Price = 6000000, Mult = 250, Color = Color3.fromRGB(170, 110, 255), Theme = "Cosmos" },
	{ Name = "Bosque Encantado", Price = 200000000, Mult = 1200, Color = Color3.fromRGB(90, 210, 120), Theme = "Forest" },
	{ Name = "Reino Dulce", Price = 2000000000, Mult = 6000, Color = Color3.fromRGB(255, 140, 200), Theme = "Candy" },
	{ Name = "Palacio Celestial", Price = 25000000000, Mult = 30000, Color = Color3.fromRGB(255, 225, 120), Theme = "Sky" },
}

-- Geometría compartida (servidor y cliente la usan igual)
function Config.ZoneCenter(i)
	return Vector3.new((i - 1) * Config.ZoneSpacing, 0, 0)
end
function Config.SpawnPos()
	return Config.ZoneCenter(1)
end
function Config.SellPadPos(i)
	return Config.ZoneCenter(i) + Vector3.new(-46, 0, 46)
end
-- v19: plataforma de teletransporte (quédate 3 s encima y elige isla)
function Config.TeleportPadPos(i)
	return Config.ZoneCenter(i) + Vector3.new(-46, 0, 18)
end
Config.Teleport = { StandTime = 3, PadRadius = 6 }
function Config.EggPos(i, k)
	return Config.ZoneCenter(i) + Vector3.new(48, 0, -48 + k * 22)
end
-- Todas las "piezas" de tierra de una zona: isla principal + islotes
function Config.ZoneShapes(i)
	local c = Config.ZoneCenter(i)
	local list = { { Pos = c, R = Config.IslandRadius, Main = true } }
	for _, islet in ipairs(Config.Islets) do
		table.insert(list, { Pos = c + islet.Offset, R = islet.Radius, Islet = islet })
	end
	return list
end

-- ¿En qué zona está esta posición? (0 = mar o puente)
-- margin = cuántos studs fuera de la orilla todavía cuentan como "la isla"
function Config.ZoneAt(pos, margin)
	margin = margin or 10
	for i = 1, #Config.Zones do
		for _, shape in ipairs(Config.ZoneShapes(i)) do
			if Vector2.new(pos.X - shape.Pos.X, pos.Z - shape.Pos.Z).Magnitude <= shape.R + margin then
				return i
			end
		end
	end
	return 0
end
-- Zonas seguras: sin PvP (aparición y puntos de venta)
function Config.IsSafe(pos)
	local flat = Vector3.new(pos.X, 0, pos.Z)
	if (flat - Config.SpawnPos()).Magnitude <= Config.PvP.SpawnSafeRadius then
		return true
	end
	for i = 1, #Config.Zones do
		if (flat - Config.SellPadPos(i)).Magnitude <= Config.PvP.SellSafeRadius then
			return true
		end
	end
	return false
end

-- Evento global: lluvia de orbes dorados (crea "citas" para volver al juego)
-- v19: más seguida y los orbes CAEN del cielo en oleadas durante toda la lluvia
Config.Event = { Interval = 240, Duration = 40, GoldenPerZone = 24, Waves = 8, FallHeight = 70,
	StarChance = 0.10, -- v20: 10% de lo que cae es una ⭐ estrella en vez de un orbe dorado
	StarRainChance = 0.01 } -- 1% de las lluvias son LLUVIA DE ESTRELLAS (todo lo que cae son estrellas)

---------------------------------------------------------------------------
-- MEJORAS (nivel -> valor, nivel -> costo)
---------------------------------------------------------------------------
Config.Upgrades = {
	Backpack = {
		Order = 1, Name = "Mochila", Icon = "🎒", Max = 50, Unit = "",
		-- v19: capacidad en "orbes base"; se multiplica por tu isla y tus bonus
		-- (así las mascotas no te llenan la mochila con 2 orbes)
		Value = function(l) return math.floor(60 * 1.22 ^ l) end,
		Cost = function(l) return math.floor(60 * 1.9 ^ l) end,
	},
	Speed = {
		Order = 2, Name = "Velocidad", Icon = "👟", Max = 12, Unit = "",
		Value = function(l) return 16 + l * 2 end,
		Cost = function(l) return math.floor(200 * 4.5 ^ l) end,
	},
	Magnet = {
		Order = 3, Name = "Imán", Icon = "🧲", Max = 20, Unit = " studs",
		Value = function(l) return 7 + l * 1.5 end,
		Cost = function(l) return math.floor(150 * 2.8 ^ l) end,
	},
	Health = {
		Order = 4, Name = "Vida", Icon = "❤️", Max = 20, Unit = " HP",
		Value = function(l) return 100 + l * 25 end,
		Cost = function(l) return math.floor(250 * 2.67 ^ l) end,
	},
}

-- v19: el precio de una mejora depende SOLO de cuántas veces la compraste
-- (no cambia al pasar de isla ni al renacer). Cada nivel cuesta bastante más que el anterior.
function Config.PriceScale(zone, rebirths)
	return Config.Zones[zone].Mult * Config.Rebirth.Mult(rebirths)
end
function Config.UpgradeCost(key, level)
	return math.floor(Config.Upgrades[key].Cost(level))
end

---------------------------------------------------------------------------
-- COMBATE (PvP): roba los orbes de la mochila de otros jugadores
---------------------------------------------------------------------------
Config.PvP = {
	DropPercent = 0.5, -- % de los orbes de la MOCHILA que sueltas al morir (las monedas están a salvo)
	LootPieces = 8, -- en cuántos orbes rojos se reparte el botín
	LootLifetime = 40, -- segundos que dura el botín en el suelo
	SpawnSafeRadius = 26,
	SellSafeRadius = 16,
	SellPadRadius = 8, -- pisar dentro de este radio vende la mochila
	CombatTag = 8, -- segundos "en combate" tras golpear o ser golpeado
	SpawnShield = 5, -- segundos de escudo al reaparecer
	GoSellCooldown = 3, -- espera del botón "Ir a vender"
	KillCredit = 10, -- segundos durante los que el último atacante se lleva la baja
	BountyStreak = 3, -- desde esta racha el jugador tiene RECOMPENSA por su cabeza
	BountyCoins = 300, -- monedas extra por cada baja de racha (x multiplicador de su isla)
}

-- Las armas se compran con MONEDAS del juego (sin pagar Robux = justo)
Config.Weapons = {
	{ Id = "Stick", Name = "Palo de Madera", Icon = "🪵", Price = 0, Damage = 0, Cooldown = 0.7, Range = 7, Knockback = 70,
		Color = Color3.fromRGB(140, 95, 55), Style = "Stick", PushOnly = true, BossDamage = 3 }, -- solo empuja (no hace daño a jugadores)
	{ Id = "Sword", Name = "Espada de Hierro", Icon = "🗡️", Price = 800, Damage = 15, Cooldown = 0.55, Range = 8,
		Color = Color3.fromRGB(205, 210, 220), Style = "Sword" },
	-- (Zone = isla que tienes que desbloquear para poder comprarla. BossDamage = daño a jefes)
	{ Id = "Khopesh", Name = "Khopesh del Faraón", Icon = "☀️", Price = 12000, Damage = 20, Cooldown = 0.5, Range = 8.5, Zone = 2,
		Color = Color3.fromRGB(240, 190, 70), Style = "Khopesh", BossDamage = 30 },
	{ Id = "Hammer", Name = "Martillo Pesado", Icon = "🔨", Price = 40000, Damage = 32, Cooldown = 1.1, Range = 8.5,
		AoE = true, Knockback = 75, Color = Color3.fromRGB(120, 120, 135), Style = "Hammer" },
	{ Id = "IceSpear", Name = "Lanza Glacial", Icon = "❄️", Price = 250000, Damage = 30, Cooldown = 0.6, Range = 12, Zone = 3,
		Color = Color3.fromRGB(150, 220, 255), Neon = true, Style = "Spear", Fx = "Snow", BossDamage = 45 },
	{ Id = "MagmaAxe", Name = "Hacha de Magma", Icon = "🪓", Price = 1500000, Damage = 42, Cooldown = 0.9, Range = 9, Zone = 4,
		AoE = true, Knockback = 70, Color = Color3.fromRGB(255, 100, 20), Neon = true, Style = "Axe", Fx = "Fire", BossDamage = 63 },
	{ Id = "Katana", Name = "Katana Láser", Icon = "⚔️", Price = 2500000, Damage = 28, Cooldown = 0.4, Range = 9,
		Color = Color3.fromRGB(0, 220, 255), Neon = true, Style = "Katana" },
	{ Id = "StarStaff", Name = "Báculo Estelar", Icon = "🔮", Price = 40000000, Damage = 48, Cooldown = 0.75, Range = 13, Zone = 5,
		AoE = true, Knockback = 50, Color = Color3.fromRGB(190, 110, 255), Neon = true, Style = "Staff", Fx = "Sparkle", BossDamage = 72 },
	{ Id = "Scythe", Name = "Guadaña Cósmica", Icon = "🌙", Price = 150000000, Damage = 55, Cooldown = 0.7, Range = 11,
		AoE = true, Knockback = 55, Color = Color3.fromRGB(170, 80, 255), Neon = true, Style = "Scythe" },
	{ Id = "ForestBlade", Name = "Mandoble del Bosque", Icon = "🌿", Price = 1200000000, Damage = 62, Cooldown = 0.6, Range = 10, Zone = 6,
		Color = Color3.fromRGB(110, 230, 120), Neon = true, Style = "Greatsword", Fx = "Leaves", BossDamage = 95 },
	{ Id = "CandyCane", Name = "Bastón de Caramelo", Icon = "🍭", Price = 15000000000, Damage = 70, Cooldown = 0.8, Range = 10, Zone = 7,
		AoE = true, Knockback = 95, Color = Color3.fromRGB(255, 80, 120), Style = "Cane", Fx = "Sparkle", BossDamage = 105 },
	{ Id = "Celestial", Name = "Espada Celestial", Icon = "🌟", Price = 200000000000, Damage = 90, Cooldown = 0.55, Range = 12, Zone = 8,
		AoE = true, Knockback = 60, Color = Color3.fromRGB(255, 215, 90), Neon = true, Style = "Greatsword", Wings = true, Fx = "Sparkle", BossDamage = 135 },
}

-- 🎨 SKINS DE ARMAS: cambian el color/material de cualquier arma (se compran con ⭐ en el panel de Armas)
-- Tint = color de la hoja/cabeza, Accent = color de los adornos dorados, Fx = efecto en la punta
Config.WeaponSkins = {
	{ Id = "Gold", Name = "Oro Puro", Icon = "💛", Stars = 10, Tint = Color3.fromRGB(255, 200, 50), Mat = "Metal", Accent = Color3.fromRGB(255, 240, 150) },
	{ Id = "Frost", Name = "Hielo Eterno", Icon = "🧊", Stars = 15, Tint = Color3.fromRGB(170, 230, 255), Mat = "Glass", Fx = "Snow" },
	{ Id = "Lava", Name = "Lava Viva", Icon = "🔥", Stars = 20, Tint = Color3.fromRGB(255, 110, 20), Mat = "Neon", Fx = "Fire" },
	{ Id = "Shadow", Name = "Sombra", Icon = "🖤", Stars = 25, Tint = Color3.fromRGB(35, 30, 45), Mat = "Metal", Accent = Color3.fromRGB(150, 60, 220), Fx = "Smoke" },
	{ Id = "Toxic", Name = "Tóxica", Icon = "🧪", Stars = 30, Tint = Color3.fromRGB(120, 255, 60), Mat = "Neon", Fx = "Sparkle" },
	{ Id = "Galaxy", Name = "Galaxia", Icon = "🌌", Stars = 40, Tint = Color3.fromRGB(140, 70, 255), Mat = "Neon", Accent = Color3.fromRGB(255, 255, 255), Fx = "Sparkle" },
	{ Id = "Rainbow", Name = "Arcoíris", Icon = "🌈", Stars = 60, Tint = Color3.fromRGB(255, 80, 80), Mat = "Neon", Rainbow = true, Fx = "Sparkle" },
	-- exclusivas por Robux (Exclusive = no se compran con ⭐)
	{ Id = "BlueDragon", Name = "Dragón Azul", Icon = "💙", Exclusive = true, Tint = Color3.fromRGB(40, 140, 255), Mat = "Neon", Accent = Color3.fromRGB(20, 40, 120), Fx = "BlueFire" },
	{ Id = "DivineRay", Name = "Rayo Divino", Icon = "⚡", Exclusive = true, Tint = Color3.fromRGB(255, 240, 160), Mat = "Neon", Accent = Color3.fromRGB(255, 255, 255), Rainbow = true, Fx = "Sparkle" },
}
Config.WeaponSkinById = {}
for _, sk in ipairs(Config.WeaponSkins) do
	Config.WeaponSkinById[sk.Id] = sk
end
Config.WeaponById = {}
for _, w in ipairs(Config.Weapons) do
	Config.WeaponById[w.Id] = w
end

---------------------------------------------------------------------------
-- RENACIMIENTO (prestigio)
---------------------------------------------------------------------------
-- Títulos sobre la cabeza según renacimientos (para distinguir a cada jugador)
Config.Titles = {
	{ Rebirths = 0, Name = "Novato", Color = Color3.fromRGB(220, 220, 220) },
	{ Rebirths = 1, Name = "Cazador", Color = Color3.fromRGB(120, 230, 120) },
	{ Rebirths = 3, Name = "Veterano", Color = Color3.fromRGB(90, 170, 255) },
	{ Rebirths = 6, Name = "Élite", Color = Color3.fromRGB(190, 110, 255) },
	{ Rebirths = 10, Name = "Leyenda", Color = Color3.fromRGB(255, 195, 50) },
	{ Rebirths = 25, Name = "Mítico", Color = Color3.fromRGB(255, 80, 130) },
}
function Config.TitleFor(rebirths)
	local best = Config.Titles[1]
	for _, t in ipairs(Config.Titles) do
		if rebirths >= t.Rebirths then
			best = t
		end
	end
	return best
end

Config.Rebirth = {
	-- v16: renacer pide llegar lejos (Bosque Encantado) y cada vez cuesta x3
	Cost = function(r) return math.floor(500000000 * 3 ^ r) end,
	Mult = function(r) return 1 + r end, -- x2, x3, x4...
}

---------------------------------------------------------------------------
-- MASCOTAS
---------------------------------------------------------------------------
Config.MaxEquipped = 3
Config.MaxExtraSlots = 6 -- casillas extra que se pueden comprar con Robux
Config.IndexBonus = 0.02 -- +2% de orbes por cada mascota DISTINTA descubierta en el Índice
Config.HistoryMax = 40 -- cuántos eventos guarda el historial
Config.MaxPets = 60
Config.PityThreshold = 60 -- cada 60 aperturas sin suerte, garantiza lo mejor del huevo

-- Bonus EXTRA por rareza de cada mascota equipada (además de su % de orbes)
Config.RarityPerks = {
	Rare = { Magnet = 1 },
	Epic = { Magnet = 2 },
	Legendary = { Magnet = 3, Speed = 1 },
	Mythic = { Magnet = 4, Speed = 2 },
	Secret = { Magnet = 5, Speed = 3 },
}

Config.Rarities = {
	Common = { Name = "Común", Color = Color3.fromRGB(205, 205, 205), Order = 1 },
	Uncommon = { Name = "Poco común", Color = Color3.fromRGB(90, 220, 110), Order = 2 },
	Rare = { Name = "Raro", Color = Color3.fromRGB(70, 150, 255), Order = 3 },
	Epic = { Name = "Épico", Color = Color3.fromRGB(180, 90, 255), Order = 4 },
	Legendary = { Name = "Legendario", Color = Color3.fromRGB(255, 190, 40), Order = 5 },
	Mythic = { Name = "Mítico", Color = Color3.fromRGB(255, 70, 120), Order = 6 },
	Secret = { Name = "SECRETO", Color = Color3.fromRGB(0, 255, 230), Order = 7 },
}

-- Boost = bonus aditivo (0.10 = +10% de orbes).
-- BALANCE: Boost = Base del huevo x Factor de rareza, para que cada mascota
-- valga según lo difícil que es conseguirla:
--   Factor: Común 1 · Poco común 2.5 · Raro 6 · Épico 15 · Legendario 35 · Mítico 100 · Secreto 300
--   Base:   Pradera 0.1 · Arena 0.25 · Glaciar 0.6 · Magma 1.5 · Estelar 4 · Encantado 10 · Dulce 25 · Celestial 60
-- (cada huevo nuevo da ~2.5x más que el anterior; las Doradas x2.5)
Config.Pets = {
	Bunny = { Name = "Conejito", Icon = "🐰", Rarity = "Common", Boost = 0.10, Color = Color3.fromRGB(240, 240, 240) },
	Chick = { Name = "Pollito", Icon = "🐥", Rarity = "Common", Boost = 0.12, Color = Color3.fromRGB(255, 230, 90) },
	Fox = { Name = "Zorrito", Icon = "🦊", Rarity = "Uncommon", Boost = 0.25, Color = Color3.fromRGB(255, 140, 50) },
	Owl = { Name = "Búho Sabio", Icon = "🦉", Rarity = "Rare", Boost = 0.6, Color = Color3.fromRGB(150, 110, 80) },
	Unicorn = { Name = "Unicornio", Icon = "🦄", Rarity = "Legendary", Boost = 3.5, Color = Color3.fromRGB(255, 150, 230) },
	BabyDragon = { Name = "Dragoncito", Icon = "🐉", Rarity = "Mythic", Boost = 10, Color = Color3.fromRGB(90, 210, 110) },

	Beetle = { Name = "Escarabajo", Icon = "🪲", Rarity = "Common", Boost = 0.25, Color = Color3.fromRGB(60, 140, 90) },
	Camel = { Name = "Camello", Icon = "🐫", Rarity = "Uncommon", Boost = 0.6, Color = Color3.fromRGB(210, 170, 110) },
	Scorpion = { Name = "Escorpión", Icon = "🦂", Rarity = "Rare", Boost = 1.5, Color = Color3.fromRGB(200, 70, 40) },
	SunPhoenix = { Name = "Fénix Solar", Icon = "🔥", Rarity = "Epic", Boost = 3.8, Color = Color3.fromRGB(255, 120, 0) },
	Sphinx = { Name = "Esfinge", Icon = "🦁", Rarity = "Mythic", Boost = 25, Color = Color3.fromRGB(240, 200, 120) },
	GoldDragon = { Name = "Dragón Dorado", Icon = "🐲", Rarity = "Secret", Boost = 75, Color = Color3.fromRGB(255, 200, 40) },

	Penguin = { Name = "Pingüino", Icon = "🐧", Rarity = "Uncommon", Boost = 1.5, Color = Color3.fromRGB(40, 40, 60) },
	Walrus = { Name = "Morsa", Icon = "🦭", Rarity = "Rare", Boost = 3.6, Color = Color3.fromRGB(150, 120, 110) },
	Yeti = { Name = "Yeti", Icon = "🦍", Rarity = "Epic", Boost = 9, Color = Color3.fromRGB(230, 245, 255) },
	IceDragon = { Name = "Dragón de Hielo", Icon = "🐉", Rarity = "Legendary", Boost = 21, Color = Color3.fromRGB(120, 200, 255) },
	Crystal = { Name = "Cristalito", Icon = "💎", Rarity = "Secret", Boost = 180, Color = Color3.fromRGB(0, 255, 230) },

	Salamander = { Name = "Salamandra", Icon = "🦎", Rarity = "Rare", Boost = 9, Color = Color3.fromRGB(255, 90, 40) },
	Golem = { Name = "Gólem de Lava", Icon = "🗿", Rarity = "Epic", Boost = 22, Color = Color3.fromRGB(110, 60, 50) },
	MagmaDragon = { Name = "Dragón de Magma", Icon = "🐲", Rarity = "Legendary", Boost = 52, Color = Color3.fromRGB(255, 60, 20) },
	Titan = { Name = "Titán Ígneo", Icon = "🌋", Rarity = "Mythic", Boost = 150, Color = Color3.fromRGB(255, 30, 60) },

	Comet = { Name = "Cometa", Icon = "☄️", Rarity = "Epic", Boost = 60, Color = Color3.fromRGB(130, 180, 255) },
	Nebula = { Name = "Nebulosa", Icon = "🌌", Rarity = "Legendary", Boost = 140, Color = Color3.fromRGB(170, 80, 255) },
	BlackHole = { Name = "Agujero Negro", Icon = "🌀", Rarity = "Mythic", Boost = 400, Color = Color3.fromRGB(20, 10, 30) },
	CosmicGod = { Name = "Dios Cósmico", Icon = "🌟", Rarity = "Secret", Boost = 1200, Color = Color3.fromRGB(255, 255, 255) },
	StarDragon = { Name = "Dragón Estelar", Icon = "🐉", Rarity = "Secret", Boost = 1600, Color = Color3.fromRGB(80, 60, 200) },

	-- Bosque Encantado (base 10)
	Mushling = { Name = "Hongito", Icon = "🍄", Rarity = "Common", Boost = 10, Color = Color3.fromRGB(230, 60, 70) },
	Deer = { Name = "Cervatillo", Icon = "🦌", Rarity = "Uncommon", Boost = 25, Color = Color3.fromRGB(190, 120, 70) },
	Fairy = { Name = "Hada Luciérnaga", Icon = "🧚", Rarity = "Rare", Boost = 60, Color = Color3.fromRGB(150, 255, 170) },
	Treant = { Name = "Árbol Guardián", Icon = "🌳", Rarity = "Epic", Boost = 150, Color = Color3.fromRGB(120, 85, 55) },
	ForestSpirit = { Name = "Espíritu del Bosque", Icon = "🦉", Rarity = "Legendary", Boost = 350, Color = Color3.fromRGB(120, 255, 200) },
	Kitsune = { Name = "Zorro de 9 Colas", Icon = "🦊", Rarity = "Mythic", Boost = 1000, Color = Color3.fromRGB(250, 250, 255) },

	-- Reino Dulce (base 25)
	GummyBear = { Name = "Osito de Gomita", Icon = "🐻", Rarity = "Common", Boost = 25, Color = Color3.fromRGB(255, 80, 90) },
	Cupcake = { Name = "Cupcakito", Icon = "🧁", Rarity = "Uncommon", Boost = 62, Color = Color3.fromRGB(255, 160, 210) },
	CottonSheep = { Name = "Oveja de Algodón", Icon = "🐑", Rarity = "Rare", Boost = 150, Color = Color3.fromRGB(255, 190, 230) },
	Gingerbread = { Name = "Galletín", Icon = "🍪", Rarity = "Epic", Boost = 375, Color = Color3.fromRGB(200, 125, 65) },
	JellyKing = { Name = "Rey Gelatina", Icon = "👑", Rarity = "Legendary", Boost = 875, Color = Color3.fromRGB(120, 220, 255) },
	CandyDragon = { Name = "Dragón de Caramelo", Icon = "🍭", Rarity = "Mythic", Boost = 2500, Color = Color3.fromRGB(255, 110, 180) },

	-- Palacio Celestial (base 60)
	CloudPuff = { Name = "Nubecita", Icon = "☁️", Rarity = "Common", Boost = 60, Color = Color3.fromRGB(245, 248, 255) },
	Pegasus = { Name = "Pegaso", Icon = "🐴", Rarity = "Uncommon", Boost = 150, Color = Color3.fromRGB(235, 240, 255) },
	SkyWhale = { Name = "Ballena Celeste", Icon = "🐋", Rarity = "Rare", Boost = 360, Color = Color3.fromRGB(110, 170, 255) },
	Griffin = { Name = "Grifo", Icon = "🦅", Rarity = "Epic", Boost = 900, Color = Color3.fromRGB(230, 180, 90) },
	Thunderbird = { Name = "Ave del Trueno", Icon = "⚡", Rarity = "Legendary", Boost = 2100, Color = Color3.fromRGB(70, 90, 200) },
	CelestialDragon = { Name = "Dragón Celestial", Icon = "🌈", Rarity = "Secret", Boost = 18000, Color = Color3.fromRGB(255, 250, 240) },
}

-- FUSIÓN: junta 5 iguales (normales) y obtén 1 DORADA con x2.5 de bonus
Config.FuseCount = 5
Config.GoldenMult = 2.5

-- Valor real de una mascota (normal o dorada, con o sin skin)
function Config.PetValue(petId, golden, skinId)
	local def = Config.Pets[petId]
	if not def then
		return 0
	end
	local skin = skinId and Config.Skins[skinId]
	return def.Boost * (golden and Config.GoldenMult or 1) * (1 + (skin and Config.SkinBonus[skin.Rarity] or 0))
end

---------------------------------------------------------------------------
-- v21: SKINS DE MASCOTAS. Se ganan en el HUEVO DE SKINS de cada isla (se paga con ⭐
-- estrellas de los jefes y de la lluvia). Una skin se le PONE a una mascota: cambia su
-- color/material, le da un efecto y un pequeño bonus extra de orbes. Si sacas la skin o
-- borras la mascota, la skin vuelve a tu inventario. Las más exclusivas: tienda Robux.
---------------------------------------------------------------------------
Config.SkinBonus = { Common = 0.03, Uncommon = 0.05, Rare = 0.08, Epic = 0.12, Legendary = 0.2, Mythic = 0.35, Secret = 0.6 }
local rgb = Color3.fromRGB
-- Tint = color nuevo · Mat = material · Fx = efecto (Sparkle, Fire, Smoke, Snow) · FxColor · Rainbow = colores que cambian
Config.Skins = {
	-- Pradera
	Mint = { Name = "Menta", Icon = "🌿", Rarity = "Common", Tint = rgb(150, 240, 190) },
	Bubblegum = { Name = "Chicle", Icon = "💗", Rarity = "Uncommon", Tint = rgb(255, 150, 210) },
	Honey = { Name = "Miel", Icon = "🍯", Rarity = "Rare", Tint = rgb(255, 195, 60), Mat = "SmoothPlastic", Fx = "Sparkle", FxColor = rgb(255, 230, 90) },
	Lotus = { Name = "Flor de Loto", Icon = "🌸", Rarity = "Epic", Tint = rgb(255, 210, 235), Mat = "Glass", Fx = "Sparkle", FxColor = rgb(255, 140, 200) },
	-- Desierto
	Sandstone = { Name = "Arenisca", Icon = "🏜️", Rarity = "Common", Tint = rgb(225, 185, 120), Mat = "Sandstone" },
	Turquoise = { Name = "Turquesa", Icon = "🔷", Rarity = "Uncommon", Tint = rgb(60, 210, 200) },
	Pharaoh = { Name = "Faraón", Icon = "🏺", Rarity = "Rare", Tint = rgb(255, 200, 70), Mat = "Metal", Fx = "Sparkle", FxColor = rgb(80, 160, 255) },
	Mirage = { Name = "Espejismo", Icon = "🌅", Rarity = "Epic", Tint = rgb(255, 150, 80), Mat = "Glass", Fx = "Sparkle", FxColor = rgb(255, 200, 120) },
	-- Glaciar
	Snow = { Name = "Nieve", Icon = "⛄", Rarity = "Common", Tint = rgb(245, 250, 255), Fx = "Snow" },
	Frost = { Name = "Escarcha", Icon = "🧊", Rarity = "Uncommon", Tint = rgb(170, 220, 255), Mat = "Ice" },
	Aurora = { Name = "Aurora", Icon = "🌌", Rarity = "Rare", Tint = rgb(90, 230, 190), Fx = "Sparkle", FxColor = rgb(190, 120, 255) },
	CrystalSkin = { Name = "Cristal", Icon = "💎", Rarity = "Epic", Tint = rgb(130, 240, 255), Mat = "Glass", Fx = "Sparkle", FxColor = rgb(200, 255, 255) },
	-- Volcán
	Ash = { Name = "Ceniza", Icon = "🌫️", Rarity = "Common", Tint = rgb(120, 115, 115), Mat = "Slate" },
	Ember = { Name = "Brasa", Icon = "🔥", Rarity = "Uncommon", Tint = rgb(255, 120, 40), Fx = "Fire", FxColor = rgb(255, 120, 20) },
	Obsidian = { Name = "Obsidiana", Icon = "🖤", Rarity = "Rare", Tint = rgb(35, 25, 45), Mat = "Glass", Fx = "Sparkle", FxColor = rgb(255, 60, 60) },
	Inferno = { Name = "Infierno", Icon = "☄️", Rarity = "Legendary", Tint = rgb(255, 90, 20), Mat = "Neon", Fx = "Fire", FxColor = rgb(255, 160, 30) },
	-- Cosmos
	NebulaPink = { Name = "Nebulosa Rosa", Icon = "🌸", Rarity = "Uncommon", Tint = rgb(240, 120, 220) },
	Starlight = { Name = "Luz de Estrellas", Icon = "✨", Rarity = "Rare", Tint = rgb(235, 235, 255), Fx = "Sparkle", FxColor = rgb(255, 255, 200) },
	Galaxy = { Name = "Galaxia", Icon = "🌠", Rarity = "Epic", Tint = rgb(70, 40, 140), Fx = "Sparkle", FxColor = rgb(150, 200, 255) },
	VoidSkin = { Name = "Vacío", Icon = "🕳️", Rarity = "Legendary", Tint = rgb(15, 10, 25), Mat = "Neon", Fx = "Smoke", FxColor = rgb(170, 80, 255) },
	-- Bosque
	Moss = { Name = "Musgo", Icon = "🍀", Rarity = "Uncommon", Tint = rgb(90, 170, 80), Mat = "Grass" },
	Firefly = { Name = "Luciérnaga", Icon = "💫", Rarity = "Rare", Tint = rgb(60, 90, 60), Fx = "Sparkle", FxColor = rgb(230, 255, 90) },
	Spirit = { Name = "Espíritu", Icon = "👻", Rarity = "Epic", Tint = rgb(150, 255, 200), Mat = "ForceField", Fx = "Smoke", FxColor = rgb(150, 255, 200) },
	Ancient = { Name = "Ancestral", Icon = "🌳", Rarity = "Legendary", Tint = rgb(130, 90, 55), Mat = "Wood", Fx = "Sparkle", FxColor = rgb(170, 255, 90) },
	-- Dulce
	CandySkin = { Name = "Caramelo", Icon = "🍬", Rarity = "Uncommon", Tint = rgb(255, 120, 170) },
	Chocolate = { Name = "Chocolate", Icon = "🍫", Rarity = "Rare", Tint = rgb(110, 65, 40), Fx = "Sparkle", FxColor = rgb(255, 230, 200) },
	Gummy = { Name = "Gomita", Icon = "🍭", Rarity = "Epic", Tint = rgb(255, 70, 90), Mat = "Glass" },
	Sprinkles = { Name = "Chispitas", Icon = "🌈", Rarity = "Legendary", Rainbow = true, Fx = "Sparkle" },
	-- Celestial
	Cloud = { Name = "Nube", Icon = "☁️", Rarity = "Rare", Tint = rgb(250, 252, 255), Fx = "Smoke", FxColor = rgb(255, 255, 255) },
	Angel = { Name = "Ángel", Icon = "😇", Rarity = "Epic", Tint = rgb(255, 250, 235), Fx = "Sparkle", FxColor = rgb(255, 220, 90) },
	DivineGold = { Name = "Oro Divino", Icon = "👑", Rarity = "Legendary", Tint = rgb(255, 205, 60), Mat = "Metal", Fx = "Sparkle", FxColor = rgb(255, 240, 150) },
	Prism = { Name = "Prisma Celestial", Icon = "🔮", Rarity = "Mythic", Rainbow = true, Mat = "Neon", Fx = "Sparkle" },
	-- EXCLUSIVAS de la tienda (Robux): no salen en huevos
	BlueFire = { Name = "Fuego Azul", Icon = "💙", Rarity = "Mythic", Tint = rgb(60, 140, 255), Mat = "Neon", Fx = "Fire", FxColor = rgb(80, 160, 255), Exclusive = true },
	LivingGalaxy = { Name = "Galaxia Viva", Icon = "🌌", Rarity = "Mythic", Rainbow = true, Tint = rgb(60, 30, 130), Fx = "Sparkle", Exclusive = true },
	RoyalGhost = { Name = "Fantasma Real", Icon = "👑", Rarity = "Secret", Tint = rgb(190, 140, 255), Mat = "ForceField", Fx = "Smoke", FxColor = rgb(200, 150, 255), Exclusive = true },
}
-- Un huevo de skins por isla (precio en ⭐). Probabilidades siempre visibles.
Config.SkinEggs = {
	{ Id = "SkinMeadow", Zone = 1, Stars = 8, Skins = { { Skin = "Mint", Chance = 55 }, { Skin = "Bubblegum", Chance = 30 }, { Skin = "Honey", Chance = 12 }, { Skin = "Lotus", Chance = 3 } } },
	{ Id = "SkinDesert", Zone = 2, Stars = 10, Skins = { { Skin = "Sandstone", Chance = 55 }, { Skin = "Turquoise", Chance = 30 }, { Skin = "Pharaoh", Chance = 12 }, { Skin = "Mirage", Chance = 3 } } },
	{ Id = "SkinIce", Zone = 3, Stars = 12, Skins = { { Skin = "Snow", Chance = 55 }, { Skin = "Frost", Chance = 30 }, { Skin = "Aurora", Chance = 12 }, { Skin = "CrystalSkin", Chance = 3 } } },
	{ Id = "SkinVolcano", Zone = 4, Stars = 15, Skins = { { Skin = "Ash", Chance = 55 }, { Skin = "Ember", Chance = 31 }, { Skin = "Obsidian", Chance = 12 }, { Skin = "Inferno", Chance = 2 } } },
	{ Id = "SkinCosmos", Zone = 5, Stars = 20, Skins = { { Skin = "NebulaPink", Chance = 58 }, { Skin = "Starlight", Chance = 30 }, { Skin = "Galaxy", Chance = 10 }, { Skin = "VoidSkin", Chance = 2 } } },
	{ Id = "SkinForest", Zone = 6, Stars = 25, Skins = { { Skin = "Moss", Chance = 58 }, { Skin = "Firefly", Chance = 30 }, { Skin = "Spirit", Chance = 10 }, { Skin = "Ancient", Chance = 2 } } },
	{ Id = "SkinCandy", Zone = 7, Stars = 30, Skins = { { Skin = "CandySkin", Chance = 58 }, { Skin = "Chocolate", Chance = 30 }, { Skin = "Gummy", Chance = 10 }, { Skin = "Sprinkles", Chance = 2 } } },
	{ Id = "SkinSky", Zone = 8, Stars = 40, Skins = { { Skin = "Cloud", Chance = 60 }, { Skin = "Angel", Chance = 30 }, { Skin = "DivineGold", Chance = 9 }, { Skin = "Prism", Chance = 1 } } },
}
Config.SkinEggById = {}
for _, egg in ipairs(Config.SkinEggs) do
	egg.Name = "Huevo de Skins " .. Config.Zones[egg.Zone].Name
	egg.Color = Config.Zones[egg.Zone].Color
	Config.SkinEggById[egg.Id] = egg
end
function Config.SkinEggPos(i)
	return Config.ZoneCenter(i) + Vector3.new(48, 0, 48)
end

-- Los huevos se compran SOLO con monedas del juego. Las probabilidades se
-- muestran SIEMPRE antes de abrir (política de Roblox de ítems aleatorios).
Config.Eggs = {
	{ Id = "Meadow", Name = "Huevo Pradera", Zone = 1, Price = 100, Color = Color3.fromRGB(150, 230, 120), Pets = {
		{ Pet = "Bunny", Chance = 50 }, { Pet = "Chick", Chance = 30 }, { Pet = "Fox", Chance = 15 },
		{ Pet = "Owl", Chance = 4.4 }, { Pet = "Unicorn", Chance = 0.5 }, { Pet = "BabyDragon", Chance = 0.1 },
	} },
	{ Id = "Sand", Name = "Huevo Arena", Zone = 2, Price = 800, Color = Color3.fromRGB(240, 210, 130), Pets = {
		{ Pet = "Beetle", Chance = 50 }, { Pet = "Camel", Chance = 32 }, { Pet = "Scorpion", Chance = 14 },
		{ Pet = "SunPhoenix", Chance = 3.88 }, { Pet = "Sphinx", Chance = 0.1 }, { Pet = "GoldDragon", Chance = 0.02 },
	} },
	{ Id = "Ice", Name = "Huevo Glaciar", Zone = 3, Price = 8000, Color = Color3.fromRGB(180, 230, 255), Pets = {
		{ Pet = "Penguin", Chance = 55 }, { Pet = "Walrus", Chance = 33 }, { Pet = "Yeti", Chance = 11 },
		{ Pet = "IceDragon", Chance = 0.99 }, { Pet = "Crystal", Chance = 0.01 },
	} },
	{ Id = "Magma", Name = "Huevo Magma", Zone = 4, Price = 200000, Color = Color3.fromRGB(255, 100, 40), Pets = {
		{ Pet = "Salamander", Chance = 60 }, { Pet = "Golem", Chance = 32 },
		{ Pet = "MagmaDragon", Chance = 7.8 }, { Pet = "Titan", Chance = 0.2 },
	} },
	{ Id = "Star", Name = "Huevo Estelar", Zone = 5, Price = 8000000, Color = Color3.fromRGB(150, 100, 255), Pets = {
		{ Pet = "Comet", Chance = 70 }, { Pet = "Nebula", Chance = 27 },
		{ Pet = "BlackHole", Chance = 2.96 }, { Pet = "CosmicGod", Chance = 0.03 }, { Pet = "StarDragon", Chance = 0.01 },
	} },
	{ Id = "Forest", Name = "Huevo Encantado", Zone = 6, Price = 120000000, Color = Color3.fromRGB(110, 220, 130), Pets = {
		{ Pet = "Mushling", Chance = 50 }, { Pet = "Deer", Chance = 30 }, { Pet = "Fairy", Chance = 14 },
		{ Pet = "Treant", Chance = 5 }, { Pet = "ForestSpirit", Chance = 0.9 }, { Pet = "Kitsune", Chance = 0.1 },
	} },
	{ Id = "Candy", Name = "Huevo Dulce", Zone = 7, Price = 1000000000, Color = Color3.fromRGB(255, 150, 210), Pets = {
		{ Pet = "GummyBear", Chance = 52 }, { Pet = "Cupcake", Chance = 30 }, { Pet = "CottonSheep", Chance = 13 },
		{ Pet = "Gingerbread", Chance = 4.4 }, { Pet = "JellyKing", Chance = 0.55 }, { Pet = "CandyDragon", Chance = 0.05 },
	} },
	{ Id = "Sky", Name = "Huevo Celestial", Zone = 8, Price = 6000000000, Color = Color3.fromRGB(255, 235, 160), Pets = {
		{ Pet = "CloudPuff", Chance = 55 }, { Pet = "Pegasus", Chance = 28 }, { Pet = "SkyWhale", Chance = 12 },
		{ Pet = "Griffin", Chance = 4.4 }, { Pet = "Thunderbird", Chance = 0.59 }, { Pet = "CelestialDragon", Chance = 0.01 },
	} },
}
Config.EggById = {}
for _, egg in ipairs(Config.Eggs) do
	Config.EggById[egg.Id] = egg
end

-- Probabilidades reales para un jugador (Súper Suerte duplica Raro o mejor).
-- Servidor y cliente usan esta MISMA función: lo que se muestra es lo que hay.
function Config.GetEggOdds(egg, lucky)
	local list, total = {}, 0
	for _, entry in ipairs(egg.Pets) do
		local rarity = Config.Rarities[Config.Pets[entry.Pet].Rarity]
		local w = entry.Chance
		if lucky and rarity.Order >= 3 then
			w *= 2
		end
		table.insert(list, { Pet = entry.Pet, Chance = w })
		total += w
	end
	for _, e in ipairs(list) do
		e.Chance = e.Chance / total * 100
	end
	return list
end

-- Las 2 mascotas más raras de cada huevo (premio garantizado por "pity")
-- Garantía: las 2 mejores hasta Legendaria (Míticas, Secretas y dragones top solo por suerte)
function Config.GetPityPool(egg)
	local sorted = {}
	for _, entry in ipairs(egg.Pets) do
		if Config.Rarities[Config.Pets[entry.Pet].Rarity].Order <= 5 then
			table.insert(sorted, entry)
		end
	end
	table.sort(sorted, function(a, b)
		return Config.Rarities[Config.Pets[a.Pet].Rarity].Order > Config.Rarities[Config.Pets[b.Pet].Rarity].Order
	end)
	return { sorted[1], sorted[2] }
end

---------------------------------------------------------------------------
-- RECOMPENSAS (retención)
---------------------------------------------------------------------------
Config.DailyCooldown = 20 * 3600 -- se puede reclamar cada 20 h
Config.DailyStreakBreak = 48 * 3600 -- si pasan 48 h, la racha se reinicia
Config.DailyRewards = { 100, 200, 400, 700, 1200, 2000, 5000 } -- día 7 además da Boost x2 15 min

Config.PlaytimeGifts = {
	{ Minutes = 1, Type = "Coins", Amount = 50 },
	{ Minutes = 3, Type = "Boost", Seconds = 180 },
	{ Minutes = 6, Type = "Coins", Amount = 250 },
	{ Minutes = 10, Type = "Coins", Amount = 600 },
	{ Minutes = 15, Type = "Boost", Seconds = 600 },
	{ Minutes = 25, Type = "Coins", Amount = 2000 },
	{ Minutes = 40, Type = "Coins", Amount = 5000 },
	{ Minutes = 60, Type = "Boost", Seconds = 1800 },
}

Config.FriendBoostPer = 0.10 -- +10% por cada amigo en el servidor
Config.FriendBoostMax = 0.50

-- Escala recompensas para que sigan siendo emocionantes en zonas avanzadas
function Config.ScaleReward(data, amount)
	return math.floor(amount * Config.Zones[data.Zone].Mult * Config.Rebirth.Mult(data.Rebirths))
end

---------------------------------------------------------------------------
-- MONETIZACIÓN — crea los pases/productos en create.roblox.com y pega los IDs
---------------------------------------------------------------------------
Config.GamePasses = {
	-- v19: precios revisados (lo que suele cobrar un simulador popular). Ver docs/ROBUX.md
	DoubleOrbs = { Id = 2114827125, Order = 1, Icon = "💎", Name = "x2 Orbes", Desc = "Duplica TODOS los orbes para siempre.", Robux = 199 },
	VIP = { Id = 2115139148, Order = 2, Icon = "👑", Name = "VIP", Desc = "+20% orbes, +2 mascotas equipadas, +40 inventario y etiqueta VIP en el chat.", Robux = 299 },
	TripleHatch = { Id = 2114099078, Order = 3, Icon = "🥚", Name = "Abrir x3", Desc = "Abre 3 huevos de golpe.", Robux = 149 },
	Lucky = { Id = 2114839067, Order = 4, Icon = "🍀", Name = "Súper Suerte", Desc = "x2 probabilidad de mascotas Raras o mejores (las probabilidades mostradas se actualizan).", Robux = 199, AffectsRandom = true },
	AutoSell = { Id = 2114839068, Order = 5, Icon = "💰", Name = "Auto-Vender", Desc = "Vende solo cuando tu mochila se llena.", Robux = 79 },
	BigBackpack = { Id = 2115079150, Order = 6, Icon = "🎒", Name = "Mochila Gigante", Desc = "x3 capacidad de mochila.", Robux = 99 },
	Teleporter = { Id = 2113033225, Order = 7, Icon = "🌀", Name = "Teletransporte", Desc = "Viaja GRATIS entre tus islas desde cualquier plataforma 🌀, para siempre.", Robux = 99 },
}

-- Coins se escala con tu zona y renacimientos (siempre se siente valioso)
Config.DevProducts = {
	{ Key = "CoinsS", Id = 3741721400, Icon = "💰", Name = "Bolsa de monedas", Coins = 500, Robux = 19 },
	{ Key = "CoinsM", Id = 3741721622, Icon = "💰", Name = "Cofre de monedas", Coins = 3000, Robux = 69 },
	{ Key = "CoinsL", Id = 3741722361, Icon = "🏦", Name = "Bóveda de monedas", Coins = 13000, Robux = 249 },
	{ Key = "Boost30", Id = 3741722561, Icon = "⚡", Name = "Boost x2 (30 min)", BoostSeconds = 1800, Robux = 39 },
	-- Casillas de mascota (permanentes). Se muestran en el panel de Mascotas.
	{ Key = "Slot1", Id = 3741722745, Icon = "🐾", Name = "+1 casilla de mascota", Slots = 1, Robux = 49 },
	{ Key = "Slot2", Id = 3741722912, Icon = "🐾", Name = "+2 casillas de mascota", Slots = 2, Robux = 89 },
	-- ⭐ Estrellas (para el huevo de skins). Se ocultan donde los ítems aleatorios pagados están restringidos.
	{ Key = "StarsS", Id = 3741723075, Icon = "⭐", Name = "Puñado de estrellas", Stars = 15, Robux = 35, Random = true },
	{ Key = "StarsL", Id = 3741723235, Icon = "🌟", Name = "Saco de estrellas", Stars = 80, Robux = 149, Random = true },
	-- Skins EXCLUSIVAS (no salen en ningún huevo)
	{ Key = "SkinBlueFire", Id = 3741723432, Icon = "💙", Name = "Skin Fuego Azul", Skin = "BlueFire", Robux = 129 },
	{ Key = "SkinLivingGalaxy", Id = 3741723654, Icon = "🌌", Name = "Skin Galaxia Viva", Skin = "LivingGalaxy", Robux = 129 },
	{ Key = "SkinRoyalGhost", Id = 3741723849, Icon = "👑", Name = "Skin Fantasma Real", Skin = "RoyalGhost", Robux = 249 },
	-- Skins de ARMA exclusivas
	{ Key = "WSkinBlueDragon", Id = 3741724052, Icon = "💙", Name = "Skin de arma Dragón Azul", WeaponSkin = "BlueDragon", Robux = 99 },
	{ Key = "WSkinDivineRay", Id = 3741724283, Icon = "⚡", Name = "Skin de arma Rayo Divino", WeaponSkin = "DivineRay", Robux = 179 },
	-- Un viaje en la plataforma de teletransporte (si no tienes el pase)
	{ Key = "TeleportOnce", Id = 3741724431, Icon = "🌀", Name = "Viaje de teletransporte", Teleport = true, Robux = 9 },
}

---------------------------------------------------------------------------
-- MISIONES DIARIAS: 3 al día (cambian a medianoche UTC). Recompensa escala con tu progreso.
---------------------------------------------------------------------------
Config.QuestPool = {
	{ Id = "Orbs", Text = "Recoge %d orbes", Goals = { 150, 300, 500 }, Reward = 400 },
	{ Id = "Sell", Text = "Vende %d veces", Goals = { 5, 10, 15 }, Reward = 300 },
	{ Id = "Hatch", Text = "Abre %d huevos", Goals = { 3, 6, 10 }, Reward = 500 },
	{ Id = "Kill", Text = "Derrota a %d jugadores", Goals = { 1, 3, 5 }, Reward = 700 },
	{ Id = "Arena", Text = "Gana %d pelea(s) en la arena", Goals = { 1, 2, 3 }, Reward = 900 },
	{ Id = "Boss", Text = "Golpea al jefe %d veces", Goals = { 10, 25, 40 }, Reward = 800 },
	{ Id = "Golden", Text = "Recoge %d orbes dorados o de botín", Goals = { 3, 6, 10 }, Reward = 600 },
	{ Id = "Chest", Text = "Encuentra %d cofres secretos", Goals = { 1, 2, 3 }, Reward = 500 },
	{ Id = "Fuse", Text = "Fusiona %d mascota(s)", Goals = { 1, 1, 2 }, Reward = 900 },
}
Config.QuestsPerDay = 3
Config.QuestBonusAll = 2 -- completar las 3 da un premio extra (x2 la recompensa media) + 15 min de Boost

---------------------------------------------------------------------------
-- JEFE DE ISLA: aparece cada cierto tiempo en la isla con más jugadores
---------------------------------------------------------------------------
-- v20: cada isla tiene SU jefe con SUS secuaces. Aparecen solos (sin aviso largo: ¡sorpresa!)
-- cada 8-12 min en cada isla con jugadores. El SÚPER JEFE sale cada 1 hora (con cuenta
-- regresiva chiquita los últimos 10 min). Al morir sueltan orbes y ⭐ estrellas EN EL SUELO.
Config.Boss = {
	-- jefe NORMAL cada 10 min (no se enoja ni invoca) · SÚPER JEFE cada 1 hora (se enfurece e invoca secuaces)
	MinGap = 600, MaxGap = 600,
	Warning = 6, -- segundos de "¡algo se acerca!" antes de que caiga del cielo
	Duration = 240, -- si no lo vencen, se va
	SuperInterval = 3600, -- súper jefe cada 1 hora
	SuperDuration = 360,
	SuperCountdown = 600, -- la cuenta regresiva aparece solo los últimos 10 min
	SuperHP = 5, SuperScale = 1.6, SuperLoot = 6, SuperStars = 5,
	PlayerHP = 0.7, -- +70% de vida por cada jugador extra en la isla
	Speed = 10, SlamRadius = 16,
	RageAt = 0.5, -- con 50% de vida se ENFURECE (más rápido y ataca más seguido)
	SummonAt = { 0.8, 0.45, 0.2 }, -- invoca secuaces al bajar de esta vida
	MaxMinions = 8,
	LootBase = 350, -- valor base del botín (x isla x bonus de quien lo recoge, como un orbe)
	LootPieces = 22,
	MinionLoot = 18,
	StarZoneGap = 1, -- solo recogen sus ⭐ quienes no hayan pasado más de 1 isla adelante
}
function Config.BossStars(zone)
	return 2 + math.floor(zone / 2) -- ⭐ por cada jugador que lo atacó
end
Config.Bosses = {
	{ Name = "Gólem de Musgo", Icon = "🗿", Kind = "Golem", HP = 700, Damage = 20, Attack = "Rocks",
		Color = Color3.fromRGB(120, 125, 120), Accent = Color3.fromRGB(110, 255, 120),
		Minion = { Name = "Champiñoncito", Kind = "Mushroom", HP = 60, Damage = 6 } },
	{ Name = "Escorpión Faraón", Icon = "🦂", Kind = "Scorpion", HP = 1300, Damage = 25, Attack = "Sand",
		Color = Color3.fromRGB(225, 170, 70), Accent = Color3.fromRGB(80, 160, 255),
		Minion = { Name = "Escarabajo Dorado", Kind = "Beetle", HP = 110, Damage = 8 } },
	{ Name = "Yeti Glacial", Icon = "❄️", Kind = "Yeti", HP = 2200, Damage = 30, Attack = "Ice",
		Color = Color3.fromRGB(240, 248, 255), Accent = Color3.fromRGB(90, 220, 255),
		Minion = { Name = "Pingüino de Hielo", Kind = "Penguin", HP = 180, Damage = 10 } },
	{ Name = "Dragón de Magma", Icon = "🐉", Kind = "Dragon", HP = 3400, Damage = 38, Attack = "Fire",
		Color = Color3.fromRGB(60, 45, 45), Accent = Color3.fromRGB(255, 110, 20),
		Minion = { Name = "Diablillo de Lava", Kind = "Imp", HP = 280, Damage = 13 } },
	{ Name = "Ojo del Vacío", Icon = "👁️", Kind = "Eye", HP = 5000, Damage = 45, Attack = "Void",
		Color = Color3.fromRGB(70, 40, 120), Accent = Color3.fromRGB(200, 100, 255),
		Minion = { Name = "Mini OVNI", Kind = "Ufo", HP = 400, Damage = 16 } },
	{ Name = "Ent Ancestral", Icon = "🌳", Kind = "Ent", HP = 7000, Damage = 55, Attack = "Thorns",
		Color = Color3.fromRGB(110, 75, 45), Accent = Color3.fromRGB(170, 255, 90),
		Minion = { Name = "Hada Espinosa", Kind = "Wisp", HP = 550, Damage = 19 } },
	{ Name = "Rey Gomoso", Icon = "🍬", Kind = "Gummy", HP = 9000, Damage = 65, Attack = "Candy",
		Color = Color3.fromRGB(255, 90, 140), Accent = Color3.fromRGB(255, 230, 90),
		Minion = { Name = "Osito de Goma", Kind = "Bear", HP = 750, Damage = 22 } },
	{ Name = "Serafín Dorado", Icon = "👼", Kind = "Seraph", HP = 12000, Damage = 75, Attack = "Light",
		Color = Color3.fromRGB(240, 180, 60), Accent = Color3.fromRGB(255, 190, 50),
		Minion = { Name = "Querubín Guardián", Kind = "Cherub", HP = 1000, Damage = 26 } },
}

---------------------------------------------------------------------------
-- ARENAS DE PELEA: en el islote "Arena" de cada isla. Párate en el círculo
-- 1 vs 1 o 2 vs 2; cuando se llena empieza la pelea. Cada uno apuesta una
-- parte de los orbes de su mochila; el equipo ganador se lleva el bote + premio.
-- En la arena NO se pierde nada más (ni botín en el suelo).
---------------------------------------------------------------------------
Config.Arena = {
	RingRadius = 22, -- radio del ring
	PadRadius = 5, -- radio de los círculos de espera
	Countdown = 5, -- segundos parados en el círculo antes de entrar
	Duration = 90, -- duración máxima de la pelea
	StakePercent = 0.3, -- % de los orbes de la mochila que apuesta cada jugador
	BonusCoins = 300, -- premio extra en monedas para cada ganador (x isla x renacer)
	StickDamage = 10, -- en la arena el palo también hace daño
	Modes = {
		{ Id = "1v1", Name = "1 vs 1", Size = 1, Color = Color3.fromRGB(255, 170, 60) },
		{ Id = "2v2", Name = "2 vs 2", Size = 2, Color = Color3.fromRGB(90, 170, 255) },
	},
	TeamColors = { Color3.fromRGB(255, 80, 80), Color3.fromRGB(70, 140, 255) },
	TeamNames = { "🔴 Rojo", "🔵 Azul" },
}
-- Dónde va el ring y los círculos de espera en el islote "Arena" de la isla i
function Config.ArenaLayout(i)
	local c = Config.ZoneCenter(i)
	local center = c + Config.IsletById.Arena.Offset
	local toMain = ((c - center) * Vector3.new(1, 0, 1)).Unit
	local perp = Vector3.new(-toMain.Z, 0, toMain.X)
	local d = Config.Arena.RingRadius + 8
	return {
		Center = center,
		ToMain = toMain,
		Pads = {
			{ Mode = Config.Arena.Modes[1], Pos = center + toMain * d + perp * 15 },
			{ Mode = Config.Arena.Modes[2], Pos = center + toMain * d - perp * 15 },
		},
	}
end

---------------------------------------------------------------------------
-- EQUIPOS: hasta 4 jugadores; no se dañan entre sí y ganan bonus de orbes
---------------------------------------------------------------------------
Config.Team = {
	MaxSize = 4,
	BonusPerMate = 0.05, -- +5% de orbes por compañero en el servidor
	InviteTime = 30,
}

---------------------------------------------------------------------------
-- COFRES SECRETOS: escondidos en cada isla (uno por isla). Se reabren cada X minutos.
---------------------------------------------------------------------------
Config.Chest = { Cooldown = 900, Reward = 250 }

---------------------------------------------------------------------------
-- SONIDOS Y MÚSICA — los audios están en la carpeta "audio" del proyecto (hechos con ElevenLabs).
-- Ya están subidos a Roblox. Si cambias uno, súbelo y pega aquí su "rbxassetid://NUMERO".
-- Mientras estén vacíos ("") ese sonido simplemente no suena.
---------------------------------------------------------------------------
Config.Sounds = {
	Collect = "rbxassetid://120492758647168", -- audio/Collect.mp3      recoger orbe (sube de tono con el combo)
	CollectGold = "rbxassetid://73525102496724", -- audio/CollectGold.mp3  recoger orbe dorado
	Sell = "rbxassetid://130250372590539", -- audio/Sell.mp3         vender
	Click = "rbxassetid://115970616972516", -- audio/Click.mp3        botones
	Open = "rbxassetid://134805516074967", -- audio/Open.mp3         abrir un menú
	Error = "rbxassetid://105601650673359", -- audio/Error.mp3        no alcanza el dinero / acción no válida
	BagFull = "rbxassetid://135392847097294", -- audio/BagFull.mp3      mochila llena
	HatchShake = "rbxassetid://138220296567964", -- audio/HatchShake.mp3   huevo temblando
	Reveal = "rbxassetid://103176116295577", -- audio/Reveal.mp3       huevo abriéndose
	Rare = "rbxassetid://96234098174871", -- audio/Rare.mp3         mascota legendaria o mejor
	PetEquip = "rbxassetid://128279762819881", -- audio/PetEquip.mp3     equipar mascota
	Upgrade = "rbxassetid://87514086025574", -- audio/Upgrade.mp3      mejora comprada
	Unlock = "rbxassetid://88606996799925", -- audio/Unlock.mp3       zona desbloqueada
	Rebirth = "rbxassetid://130567707407682", -- audio/Rebirth.mp3      renacer
	Chest = "rbxassetid://119502985808421", -- audio/Chest.mp3        cofres, recompensas y misiones
	Swing = "rbxassetid://132926205972050", -- audio/Swing.mp3        golpe de arma
	Hit = "rbxassetid://84966119575573", -- audio/Hit.mp3          impacto
	KO = "rbxassetid://118658503269853", -- audio/KO.mp3           derrota
	Ambience = "rbxassetid://77716526117047", -- audio/Ambience.ogg     olas del mar (en bucle)
}
-- Música de fondo: una canción por isla, cambia suavemente al cruzar de isla
Config.Music = {
	Meadow = "rbxassetid://118303257905272", -- audio/MusicPradera.ogg
	Desert = "rbxassetid://109238790170146", -- audio/MusicDesierto.ogg
	Ice = "rbxassetid://129823035515662", -- audio/MusicGlaciar.ogg
	Volcano = "rbxassetid://106393303789343", -- audio/MusicVolcan.ogg
	Cosmos = "rbxassetid://91059910314950", -- audio/MusicCosmos.ogg
	-- v16: islas nuevas
	Forest = "rbxassetid://81976957611624", -- audio/MusicBosque.ogg
	Candy = "rbxassetid://135510490562969", -- audio/MusicDulce.ogg
	Sky = "rbxassetid://137770145593687", -- audio/MusicCelestial.ogg
}
Config.MusicVolume = 0.28
Config.SoundVolumes = {
	Collect = 0.22, CollectGold = 0.45, Sell = 0.55, Click = 0.3, Open = 0.3, Error = 0.35, BagFull = 0.45,
	HatchShake = 0.5, Reveal = 0.6, Rare = 0.65, PetEquip = 0.45, Upgrade = 0.5, Unlock = 0.6, Rebirth = 0.65,
	Chest = 0.55, Swing = 0.45, Hit = 0.55, KO = 0.6, Ambience = 0.22,
}

---------------------------------------------------------------------------
-- 🏆 MODO COMPETITIVO (v23): portal → lobby → arenas 1v1, 2v2, 3v3 y 4v4
-- con armas de mecánicas distintas, objeto de apoyo y mascotas que pelean.
-- Todos pelean con 100 de vida y la misma velocidad: gana la estrategia.
-- Las mascotas ayudan según su ROL, y las más raras ayudan un poco más.
---------------------------------------------------------------------------
Config.Comp = {
	LobbyPos = Vector3.new(0, 150, -1500), -- lobby flotante (lejos de las islas)
	MapOrigin = function(k) return Vector3.new(0, 150, -1950 - (k - 1) * 520) end,
	MaxArenas = 8, -- partidas al mismo tiempo
	Modes = {
		-- ArenaL x ArenaW: tamaño de la arena (más jugadores = arena más grande)
		{ Id = "1v1", Name = "1 vs 1", Size = 1, Color = Color3.fromRGB(255, 170, 60), ArenaL = 124, ArenaW = 84 },
		{ Id = "2v2", Name = "2 vs 2", Size = 2, Color = Color3.fromRGB(90, 170, 255), ArenaL = 144, ArenaW = 96 },
		{ Id = "3v3", Name = "3 vs 3", Size = 3, Color = Color3.fromRGB(120, 230, 120), ArenaL = 164, ArenaW = 108 },
		{ Id = "4v4", Name = "4 vs 4", Size = 4, Color = Color3.fromRGB(230, 110, 255), ArenaL = 184, ArenaW = 120 },
		{ Id = "5v5", Name = "5 vs 5", Size = 5, Color = Color3.fromRGB(255, 90, 120), ArenaL = 204, ArenaW = 132 },
		-- 🎲 ARSENAL: cada ronda TODOS reciben la misma arma principal y secundaria al azar
		{ Id = "Arsenal", Name = "🎲 Arsenal 2v2", Size = 2, Arsenal = true, Color = Color3.fromRGB(255, 230, 80), ArenaL = 144, ArenaW = 96 },
		-- 🎖️ ESCALERA: cada baja te sube a la siguiente arma; quien hace una baja con la última, ¡gana la partida!
		{ Id = "GunGame", Name = "🎖️ Escalera 2v2", Size = 2, GunGame = true, Color = Color3.fromRGB(90, 230, 200), ArenaL = 144, ArenaW = 96 },
	},
	PadRadius = 7,
	StartCountdown = 5, -- s parados en el círculo con el grupo completo
	BotFillAfter = 20, -- si faltan jugadores, después de 20 s se completan con bots
	PickTime = 30, -- s para elegir armas, utilidad y mascotas
	RoundTime = 90,
	RoundsToWin = 5, -- el primero en ganar 5 rondas
	HP = 100,
	Speed = 18,
	PetSlots = 2,
	TeamColors = { Color3.fromRGB(255, 80, 80), Color3.fromRGB(70, 140, 255) },
	TeamNames = { "🔴 Rojo", "🔵 Azul" },
	-- premios (las monedas se escalan con tu isla y renacimientos)
	WinCoins = 1500, LoseCoins = 400, WinStars = 2, LoseStars = 0,
	BotDamageMult = 0.7, -- los bots hacen 30% menos de daño a los jugadores
	BotCooldownMult = 1.25, -- y atacan un poco más lento
	BotReaction = 1.5, -- s que tardan en moverse al empezar la pelea
	BotMeleeDelay = 0.35, -- s antes del primer golpe cuerpo a cuerpo
	-- 🏃 correr (Shift), 🎯 apuntar (clic derecho), salto
	SprintMult = 1.4, StaminaDrain = 30, StaminaRegen = 20, StaminaDelay = 0.6,
	AimSpeedMult = 0.75, AimDamage = 1.1, AimProjectileSpeed = 1.25, AimSpread = 0.5,
	AirBonus = 1.3, -- golpe cuerpo a cuerpo saltando
	JumpPower = 50, PadLaunch = 85,
	-- 🛝 movilidad (v25): deslizarse (C o Ctrl mientras corres), salto deslizado y cancelar
	SlideTime = 0.75, SlideBoost = 1.55, SlideCooldown = 1.1, SlideImpulse = 38,
	SlideJumpBoost = 30, -- impulso extra hacia adelante si saltas mientras te deslizas
	EquipTime = 0.3, -- s para sacar un arma al cambiar (1, 2, 3)
	HeadshotMult = 1.6, -- daño extra a la cabeza (armas de fuego)
	RocketSelfKnock = 75, -- 🚀 salto explosivo con el lanzapetardos o la granada
}
-- el modo competitivo se abre desde el Volcán Rugiente (isla 4) en adelante
Config.CompMinZone = 4
function Config.CompPortalPos()
	return Config.ZoneCenter(Config.CompMinZone) + Vector3.new(-46, 0, -26)
end
Config.CompModeById = {}
for _, m in ipairs(Config.Comp.Modes) do
	Config.CompModeById[m.Id] = m
end

-- ⚔️ Armas competitivas: cada una se juega distinto
-- Slot: Primary (principal, tecla 1), Secondary (secundaria, 2), Melee (cuerpo a cuerpo, 3)
-- Kind: Gun (disparo instantáneo con cargador y recarga R), Rocket (proyectil que explota),
--       Melee (cuerpo a cuerpo), Projectile (proyectil), Boomerang
-- Gun: Damage por bala, Cooldown entre disparos, Auto (mantener clic), Mag (balas), Reload (s),
--      Spread (grados), Range, Falloff (desde ahí el daño baja hasta 60%), Pellets, Burst,
--      Heat = sin recarga: se calienta y se enfría sola
Config.CompWeapons = {
	-- 🔫 PRINCIPALES
	{ Id = "BlockRifle", Slot = "Primary", Name = "Rifle de Bloques", Icon = "🔫", Kind = "Gun", Damage = 14, Cooldown = 0.11, Auto = true, Mag = 30,
		Reload = 2.0, Spread = 1.6, Range = 260, Falloff = 90, Style = "Rifle", Color = Color3.fromRGB(255, 160, 40),
		BotRange = { 18, 60 }, Desc = "Automático. Mantén el clic: ¡ráfaga continua!" },
	{ Id = "TriRifle", Slot = "Primary", Name = "Rifle Triple", Icon = "🎯", Kind = "Gun", Damage = 13, Burst = 3, BurstGap = 0.07, Cooldown = 0.42,
		Mag = 24, Reload = 2.1, Spread = 0.8, Range = 280, Falloff = 120, Style = "Rifle", Color = Color3.fromRGB(80, 200, 255),
		BotRange = { 20, 70 }, Desc = "3 balas por clic, muy precisas" },
	{ Id = "BrickShotgun", Slot = "Primary", Name = "Escopeta Ladrillo", Icon = "🧱", Kind = "Gun", Damage = 9, Pellets = 8, Cooldown = 0.85, Mag = 5,
		Reload = 2.3, Spread = 7, Range = 70, Falloff = 18, Style = "Shotgun", Color = Color3.fromRGB(210, 80, 60),
		BotRange = { 5, 18 }, Desc = "8 perdigones: ¡destroza de cerca!" },
	{ Id = "CrystalSniper", Slot = "Primary", Name = "Francotirador Cristal", Icon = "💎", Kind = "Gun", Damage = 62, Cooldown = 1.3, Mag = 5,
		Reload = 2.6, Spread = 3.5, AimSpread = 0, Range = 450, Headshot = 2, Scope = 30, Style = "Sniper", Color = Color3.fromRGB(170, 120, 255),
		BotRange = { 40, 110 }, Desc = "Apunta (clic derecho) para no fallar. ¡Cabeza x2!" },
	{ Id = "Firecracker", Slot = "Primary", Name = "Lanzapetardos", Icon = "🚀", Kind = "Rocket", Damage = 58, Radius = 11, Cooldown = 1.0, Mag = 4,
		Reload = 2.8, Speed = 120, MaxRange = 260, Style = "Launcher", Color = Color3.fromRGB(255, 90, 60), RocketJump = true,
		BotRange = { 16, 50 }, Desc = "Explota en área. Dispara al suelo para ¡SALTO COHETE!" },
	-- 🔫 SECUNDARIAS
	{ Id = "SparkPistol", Slot = "Secondary", Name = "Pistola Chispa", Icon = "✨", Kind = "Gun", Damage = 19, Cooldown = 0.22, Mag = 12,
		Reload = 1.4, Spread = 1.2, Range = 220, Falloff = 70, Style = "Pistol", Color = Color3.fromRGB(255, 230, 80), Equip = 0.18,
		BotRange = { 12, 50 }, Desc = "Rápida de sacar. Un clic, una bala" },
	{ Id = "Revolver", Slot = "Secondary", Name = "Revólver Vaquero", Icon = "🤠", Kind = "Gun", Damage = 36, Cooldown = 0.55, Mag = 6,
		Reload = 2.0, Spread = 0.6, Range = 260, Falloff = 100, Style = "Revolver", Color = Color3.fromRGB(190, 140, 80),
		BotRange = { 14, 60 }, Desc = "Lento pero fuerte. ¡Cabeza = mucho daño!" },
	{ Id = "TwinPistols", Slot = "Secondary", Name = "Pistolas Gemelas", Icon = "🔥", Kind = "Gun", Damage = 9, Cooldown = 0.075, Auto = true, Mag = 26,
		Heat = 12, Spread = 3.2, Range = 160, Falloff = 40, Style = "Pistol", Color = Color3.fromRGB(255, 100, 180),
		BotRange = { 8, 35 }, Desc = "Sin recarga: se CALIENTAN y se enfrían solas" },
	-- ⚔️ CUERPO A CUERPO
	{ Id = "Fists", Slot = "Melee", Name = "Puños Bloque", Icon = "👊", Kind = "Melee", Damage = 14, Cooldown = 0.32, Range = 6.5, Equip = 0.1, SpeedBonus = 3,
		Style = "Fists", Color = Color3.fromRGB(255, 210, 160), Desc = "Rapidísimos y corres más con ellos" },
	{ Id = "HopDaggers", Slot = "Secondary", Name = "Dagas Saltarinas", Icon = "🦘", Kind = "Melee", Damage = 15, Cooldown = 0.3, Range = 7,
		DoubleJump = true, SpeedBonus = 3, Equip = 0.15, Style = "Khopesh", Color = Color3.fromRGB(80, 230, 200),
		Desc = "Con ellas en la mano tienes ¡DOBLE SALTO!" },
	{ Id = "MoonScythe", Slot = "Melee", Name = "Guadaña Lunar", Icon = "🌙", Kind = "Melee", Damage = 24, Cooldown = 0.8, Range = 12.5, AoE = true,
		Lunge = 22, Style = "Scythe", Color = Color3.fromRGB(170, 130, 255), Desc = "Golpe en área que te IMPULSA hacia adelante" },
	{ Id = "BattleAxe", Slot = "Melee", Name = "Hacha de Batalla", Icon = "🪓", Kind = "Melee", Damage = 38, Cooldown = 1.15, Range = 8.5,
		Knockback = 75, Style = "Axe", Color = Color3.fromRGB(200, 90, 60), Desc = "Lenta pero pega MUY fuerte y empuja lejos" },
	{ Id = "SneakKnife", Slot = "Melee", Name = "Cuchillo Sigiloso", Icon = "🗡️", Kind = "Melee", Damage = 24, Cooldown = 0.55, Range = 7, Backstab = 2.5,
		Style = "Khopesh", Color = Color3.fromRGB(70, 70, 90), Desc = "¡x2,5 de daño por la ESPALDA!" },
	{ Id = "Sword", Slot = "Melee", Name = "Espada Rival", Icon = "🗡️", Kind = "Melee", Damage = 20, Cooldown = 0.5, Range = 8.5,
		Style = "Sword", Color = Color3.fromRGB(205, 210, 220), Desc = "Equilibrada: buen daño y rapidez" },
	{ Id = "Daggers", Slot = "Melee", Name = "Dagas Sombra", Icon = "🔪", Kind = "Melee", Damage = 11, Cooldown = 0.22, Range = 6.5, Backstab = 2,
		Style = "Khopesh", Color = Color3.fromRGB(150, 90, 230), Desc = "Rapidísimas. ¡x2 de daño por la ESPALDA!" },
	{ Id = "Hammer", Slot = "Melee", Name = "Mazo Aturdidor", Icon = "🔨", Kind = "Melee", Damage = 28, Cooldown = 1.2, Range = 9.5, AoE = true, Stun = 0.6, Knockback = 80,
		Style = "Hammer", Color = Color3.fromRGB(120, 120, 135), Desc = "Lento, golpea en área y ATURDE" },
	{ Id = "Spear", Slot = "Melee", Name = "Lanza Embestida", Icon = "🔱", Kind = "Melee", Damage = 18, Cooldown = 0.75, Range = 12, Lunge = 16,
		Style = "Spear", Color = Color3.fromRGB(255, 200, 80), Desc = "Largo alcance y te LANZA hacia adelante" },
	{ Id = "Bow", Slot = "Primary", Name = "Arco Certero", Icon = "🏹", Kind = "Projectile", Damage = 22, Cooldown = 0.75, Speed = 200, MaxRange = 160, FarBonus = 1.5,
		Style = "Bow", Color = Color3.fromRGB(150, 100, 60), Desc = "A distancia. ¡+50% de daño de LEJOS!" },
	{ Id = "IceStaff", Slot = "Secondary", Name = "Bastón Helado", Icon = "❄️", Kind = "Projectile", Damage = 12, Cooldown = 0.6, Speed = 95, MaxRange = 110, Slow = 0.5, SlowTime = 2,
		Style = "Staff", Color = Color3.fromRGB(150, 220, 255), Neon = true, Desc = "Dispara hielo que te hace LENTO" },
	{ Id = "Boomerang", Slot = "Secondary", Name = "Bumerán Lunar", Icon = "🌙", Kind = "Boomerang", Damage = 16, Cooldown = 1.1, Range = 42, Speed = 75,
		Style = "Boomerang", Color = Color3.fromRGB(255, 215, 110), BotRange = { 12, 30 }, Desc = "Lo LANZAS y vuelve: pega a la ida y a la vuelta" },
	{ Id = "Blaster", Slot = "Secondary", Name = "Blaster Estelar", Icon = "💥", Kind = "Projectile", Damage = 8, Burst = 3, BurstGap = 0.09, Cooldown = 0.95, Speed = 230,
		MaxRange = 130, Style = "Blaster", Color = Color3.fromRGB(90, 230, 255), Neon = true, Desc = "RÁFAGA de 3 disparos láser muy rápidos" },
	{ Id = "LifeStaff", Slot = "Primary", Name = "Báculo de Vida", Icon = "💚", Kind = "Projectile", Damage = 11, Cooldown = 0.7, Speed = 110, MaxRange = 100,
		LifeSteal = 5, AllyHeal = 14, Style = "Staff", Color = Color3.fromRGB(110, 255, 140), Neon = true, Desc = "Te CURA al pegar y cura a tus aliados" },
	{ Id = "Confetti", Slot = "Secondary", Name = "Cañón de Confeti", Icon = "🎉", Kind = "Projectile", Damage = 7, Pellets = 6, Spread = 9, Cooldown = 1.0, Speed = 140,
		MaxRange = 45, Style = "Cannon", Color = Color3.fromRGB(255, 120, 200), BotRange = { 5, 15 }, Desc = "Escopeta de confeti: ¡MUY fuerte de cerca!" },
}
-- 🎖️ orden de armas del modo Escalera (la última es cuerpo a cuerpo)
Config.CompLadder = { "BlockRifle", "TriRifle", "BrickShotgun", "Revolver", "CrystalSniper", "Firecracker", "SparkPistol", "TwinPistols",
	"HopDaggers", "Fists" }
Config.CompWeaponById = {}
Config.CompSlots = { "Primary", "Secondary", "Melee" }
Config.CompSlotNames = { Primary = "🔫 PRINCIPAL (tecla 1)", Secondary = "🔫 SECUNDARIA (tecla 2)", Melee = "⚔️ CUERPO A CUERPO (tecla 3)",
	Utility = "🧰 UTILIDAD (tecla Q)" }
Config.CompDefaults = { Primary = "BlockRifle", Secondary = "SparkPistol", Melee = "Fists", Utility = "Medkit" }
Config.CompBySlot = { Primary = {}, Secondary = {}, Melee = {} }
for _, w in ipairs(Config.CompWeapons) do
	Config.CompWeaponById[w.Id] = w
	table.insert(Config.CompBySlot[w.Slot], w)
end

-- 🧰 Utilidades (tecla Q; se recargan solas)
Config.CompItems = {
	{ Id = "JumpPad", Name = "Plataforma de Salto", Icon = "🟩", Cooldown = 12, Duration = 10, Launch = 95, Desc = "La pones en el suelo y te lanza alto" },
	{ Id = "IceBomb", Name = "Granada de Hielo", Icon = "🧊", Cooldown = 13, Damage = 16, Radius = 13, Fuse = 1.2, MaxRange = 50, Slow = 0.45, SlowTime = 2.5,
		Desc = "Explota y deja LENTOS a los enemigos" },
	{ Id = "Smoke", Name = "Bomba de Humo", Icon = "🌫️", Cooldown = 15, Radius = 14, Duration = 7, MaxRange = 45, Desc = "Nube de humo que tapa la vista" },
	{ Id = "Wall", Name = "Muro", Icon = "🧱", Cooldown = 14, HP = 120, Duration = 8, Desc = "Pone un muro delante tuyo para cubrirte" },
	{ Id = "Medkit", Name = "Botiquín", Icon = "💊", Cooldown = 18, Heal = 40, Desc = "Te cura 40 de vida" },
	{ Id = "Bomb", Name = "Granada", Icon = "💣", Cooldown = 12, Damage = 40, Radius = 12, Fuse = 1.4, MaxRange = 50, SelfKnock = true,
		Desc = "Explota en área. ¡Úsala a tus pies para saltar!" },
	{ Id = "Dash", Name = "Impulso", Icon = "💨", Cooldown = 6, Distance = 30, Desc = "Sales disparado hacia adelante" },
	{ Id = "Bubble", Name = "Burbuja", Icon = "🛡️", Cooldown = 16, Shield = 45, Duration = 4, Desc = "Escudo que aguanta 45 de daño" },
}
Config.CompItemById = {}
for _, it in ipairs(Config.CompItems) do
	Config.CompItemById[it.Id] = it
end

-- 🐾 Roles de mascota en competitivo
Config.PetRoles = {
	Attacker = { Name = "Atacante", Icon = "⚔️", Color = Color3.fromRGB(255, 100, 80), Desc = "Dispara al enemigo más cercano" },
	Healer = { Name = "Sanadora", Icon = "💚", Color = Color3.fromRGB(110, 255, 140), Desc = "Cura a ti o al aliado más herido" },
	Guardian = { Name = "Guardiana", Icon = "🛡️", Color = Color3.fromRGB(120, 180, 255), Desc = "Te hace recibir menos daño" },
	Speedy = { Name = "Veloz", Icon = "⚡", Color = Color3.fromRGB(255, 230, 90), Desc = "Te hace más rápido" },
}
local ROLE_OF = {
	Bunny = "Healer", Chick = "Speedy", Fox = "Speedy", Owl = "Attacker", Unicorn = "Healer", BabyDragon = "Attacker",
	Beetle = "Guardian", Camel = "Guardian", Scorpion = "Attacker", SunPhoenix = "Healer", Sphinx = "Guardian", GoldDragon = "Attacker",
	Penguin = "Speedy", Walrus = "Guardian", Yeti = "Guardian", IceDragon = "Attacker", Crystal = "Guardian",
	Salamander = "Speedy", Golem = "Guardian", MagmaDragon = "Attacker", Titan = "Guardian",
	Comet = "Speedy", Nebula = "Healer", BlackHole = "Attacker", CosmicGod = "Healer", StarDragon = "Attacker",
	Mushling = "Healer", Deer = "Speedy", Fairy = "Healer", Treant = "Guardian", ForestSpirit = "Healer", Kitsune = "Attacker",
	GummyBear = "Guardian", Cupcake = "Healer", CottonSheep = "Guardian", Gingerbread = "Speedy", JellyKing = "Healer", CandyDragon = "Attacker",
	CloudPuff = "Healer", Pegasus = "Speedy", SkyWhale = "Guardian", Griffin = "Speedy", Thunderbird = "Attacker", CelestialDragon = "Attacker",
}
function Config.PetRole(petId)
	return ROLE_OF[petId] or "Attacker"
end
-- Fuerza en competitivo según rareza (las raras ayudan más, pero sin romper el juego)
Config.CompPetPower = { Common = 1, Uncommon = 1.1, Rare = 1.2, Epic = 1.32, Legendary = 1.45, Mythic = 1.6, Secret = 1.8 }
function Config.CompPower(petId, golden)
	local def = Config.Pets[petId]
	return (def and Config.CompPetPower[def.Rarity] or 1) + (golden and 0.1 or 0)
end
Config.CompPetStats = {
	Attacker = { Damage = 5, Every = 1.6, Range = 32 },
	Healer = { Heal = 4, Every = 2.5, Range = 22 },
	Guardian = { Reduce = 0.08 }, -- -8% de daño recibido x fuerza
	Speedy = { Speed = 1.3 }, -- +1.3 de velocidad x fuerza
}

-- 🗺️ Mapas de arena
-- (se construyen en CompMaps.lua: castillos, torre de vigía, plataforma central, puentes y coberturas)
Config.CompMaps = {
	-- Island: el cielo, las auroras y la música son los de esa isla
	{ Id = "Pradera", Name = "Arena Pradera", Icon = "🌿", Island = "Meadow" },
	{ Id = "Desierto", Name = "Fortaleza del Desierto", Icon = "🏜️", Island = "Desert" },
	{ Id = "Glaciar", Name = "Glaciar Helado", Icon = "❄️", Island = "Ice" },
	{ Id = "Volcan", Name = "Cráter Volcánico", Icon = "🌋", Island = "Volcano" },
	{ Id = "Cosmico", Name = "Estación Cósmica", Icon = "🌌", Island = "Cosmos" },
	{ Id = "Dulces", Name = "Reino Dulce", Icon = "🍭", Island = "Candy" },
	{ Id = "Bosque", Name = "Bosque Encantado", Icon = "🍄", Island = "Forest" },
	{ Id = "Celestial", Name = "Templo Celestial", Icon = "☁️", Island = "Sky" },
}

return Config
