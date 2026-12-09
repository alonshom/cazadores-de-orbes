--[[
	LeaderboardService — leaderstats (lista de jugadores) + tablero GLOBAL
	físico en el mapa con el top 10 histórico (estatus social = motivación).
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local L = {}
local Deps
local ods
local rows = {} -- [tablero][puesto] = TextLabel
local names = {}

function L.CreateLeaderstats(player)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local coins = Instance.new("StringValue")
	coins.Name = "💰 Monedas"
	coins.Parent = folder
	local rebirths = Instance.new("IntValue")
	rebirths.Name = "♻️ Renacer"
	rebirths.Parent = folder
	local kills = Instance.new("IntValue")
	kills.Name = "🏆 Victorias"
	kills.Parent = folder
	folder.Parent = player
end

function L.UpdateLeaderstats(player, data)
	local folder = player:FindFirstChild("leaderstats")
	if folder then
		folder["💰 Monedas"].Value = Util.Format(data.Coins)
		folder["♻️ Renacer"].Value = data.Rebirths
		folder["🏆 Victorias"].Value = data.Kills
	end
end

local function buildBoard(part)
	local myRows = {}
	table.insert(rows, myRows)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 25
	gui.LightInfluence = 0
	gui.Parent = part
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Parent = gui
	local function label(text, height, color)
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(0.94, 0, 0, height)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextColor3 = color
		l.Text = text
		l.Parent = gui
		return l
	end
	label("🏆 TOP GLOBAL — MONEDAS 🏆", 70, Color3.fromRGB(255, 215, 0))
	local colors = { Color3.fromRGB(255, 215, 0), Color3.fromRGB(210, 210, 230), Color3.fromRGB(220, 150, 90) }
	for i = 1, 10 do
		myRows[i] = label("#" .. i .. "  —", 46, colors[i] or Color3.new(1, 1, 1))
	end
end

local function nameOf(userId)
	if not names[userId] then
		local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		names[userId] = ok and name or "???"
	end
	return names[userId]
end

local function refresh()
	if not ods then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local data = Deps.DataService.Get(player)
		if data then
			pcall(ods.SetAsync, ods, tostring(player.UserId), math.floor(math.min(data.TotalCoins, 2 ^ 53)))
		end
	end
	local ok, pages = pcall(ods.GetSortedAsync, ods, false, 10)
	if not ok then
		return
	end
	for rank, entry in ipairs(pages:GetCurrentPage()) do
		local text = "#" .. rank .. "  " .. nameOf(tonumber(entry.key)) .. "  —  " .. Util.Format(entry.value)
		for _, board in ipairs(rows) do
			board[rank].Text = text
		end
	end
end

function L.Init(deps)
	Deps = deps
	for _, board in ipairs(Deps.World.Boards or { Deps.World.Board }) do
		buildBoard(board)
	end
	local ok, result = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, Config.LeaderboardStoreName)
	ods = ok and result or nil
	task.spawn(function()
		task.wait(10)
		while true do
			refresh()
			task.wait(60)
		end
	end)
end

return L
