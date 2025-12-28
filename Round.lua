-- 🌋 Lava Survival Main Script
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Folders
local LobbySpawns = workspace:WaitForChild("LobbySpawns")
local StageFolder = ReplicatedStorage:WaitForChild("Stage")

-- Stage holder in workspace
local WorkspaceStage = workspace:FindFirstChild("Stage")
if not WorkspaceStage then
	WorkspaceStage = Instance.new("Folder")
	WorkspaceStage.Name = "Stage"
	WorkspaceStage.Parent = workspace
end

-- RemoteEvents
local LavaCountdownEvent = ReplicatedStorage:FindFirstChild("LavaCountdownEvent") or Instance.new("RemoteEvent")
LavaCountdownEvent.Name = "LavaCountdownEvent"
LavaCountdownEvent.Parent = ReplicatedStorage

local IntermissionEvent = ReplicatedStorage:FindFirstChild("IntermissionEvent") or Instance.new("RemoteEvent")
IntermissionEvent.Name = "IntermissionEvent"
IntermissionEvent.Parent = ReplicatedStorage

local UnplayableEvent = ReplicatedStorage:FindFirstChild("UnplayableEvent") or Instance.new("RemoteEvent")
UnplayableEvent.Name = "UnplayableEvent"
UnplayableEvent.Parent = ReplicatedStorage

-- Settings
local IntermissionTime = 15
local LavaDelay = 10
local LavaSpeed = 0.05
local RoundOngoing = false
local LavaActive = false -- ✅ controls if lava kills or not

----------------------------------------------------------------
-- Teleport utilities
----------------------------------------------------------------
local function teleportToSpawn(player, spawnPart)
	if not player.Character then
		player.CharacterAdded:Wait()
	end
	local hrp = player.Character:WaitForChild("HumanoidRootPart", 5)
	if hrp and spawnPart then
		hrp.CFrame = spawnPart.CFrame + Vector3.new(0, 3, 0)
	else
		warn("⚠️ Could not teleport", player.Name)
	end
end

local function teleportAllToLobby()
	local spawns = LobbySpawns:GetChildren()
	for _, player in ipairs(Players:GetPlayers()) do
		if #spawns > 0 then
			local spawn = spawns[math.random(1, #spawns)]
			teleportToSpawn(player, spawn)
		end
	end
end

local function teleportAllToStage(stage)
	local spawnsFolder = stage:FindFirstChild("Spawns")
	if not spawnsFolder then
		warn("⚠️ Stage has no Spawns folder:", stage.Name)
		return
	end

	local spawns = spawnsFolder:GetChildren()
	if #spawns == 0 then
		warn("⚠️ No SpawnLocations inside", stage.Name .. ".Spawns")
		return
	end

	local players = Players:GetPlayers()
	for i, player in ipairs(players) do
		local spawnLocation = spawns[((i - 1) % #spawns) + 1]
		teleportToSpawn(player, spawnLocation)
		print("✅ Teleported", player.Name, "to", spawnLocation.Name)
	end
end

----------------------------------------------------------------
-- Alive system
----------------------------------------------------------------
local AlivePlayers = {}
local eliminationOrder = {}

local function resetAliveList()
	AlivePlayers = {}
	eliminationOrder = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		table.insert(AlivePlayers, plr)
	end
end

local function markDead(player)
	if not table.find(eliminationOrder, player) then
		table.insert(eliminationOrder, player)
	end
	for i, p in ipairs(AlivePlayers) do
		if p == player then
			table.remove(AlivePlayers, i)
			break
		end
	end
end

local function hookDeath(player)
	if player.Character then
		local hum = player.Character:FindFirstChild("Humanoid")
		if hum then
			hum.Died:Connect(function()
				markDead(player)
			end)
		end
	end
end

local function getAlivePlayers()
	return AlivePlayers
end

----------------------------------------------------------------
-- Placement rewards
----------------------------------------------------------------
local function awardPlacements()
	for _, surv in ipairs(AlivePlayers) do
		if not table.find(eliminationOrder, surv) then
			table.insert(eliminationOrder, surv)
		end
	end

	local placements = {}
	for i = #eliminationOrder, 1, -1 do
		table.insert(placements, eliminationOrder[i])
	end

	if placements[1] and placements[1]:FindFirstChild("leaderstats") then
		placements[1].leaderstats.Coins.Value += 10
		placements[1].leaderstats.Wins.Value += 1
	end
	if placements[2] and placements[2]:FindFirstChild("leaderstats") then
		placements[2].leaderstats.Coins.Value += 7
	end
	if placements[3] and placements[3]:FindFirstChild("leaderstats") then
		placements[3].leaderstats.Coins.Value += 4
	end
end

----------------------------------------------------------------
-- Lava kill setup
----------------------------------------------------------------
local function setupLavaKill(lava)
	lava.Touched:Connect(function(hit)
		if not LavaActive then return end -- ❌ Lava disabled until timer ends
		local character = hit.Parent
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum:TakeDamage(hum.MaxHealth) -- 💀 instant kill
		end
	end)
end

----------------------------------------------------------------
-- Stage utility
----------------------------------------------------------------
local function pickRandomStage()
	local stages = StageFolder:GetChildren()
	if #stages == 0 then return nil end
	return stages[math.random(1, #stages)]:Clone()
end

----------------------------------------------------------------
-- Main game loop
----------------------------------------------------------------
task.spawn(function()
	while true do
		-- Wait until enough players
		while #Players:GetPlayers() < 2 do
			print("⚠️ Not enough players, waiting...")
			UnplayableEvent:FireAllClients(true)
			task.wait(2)
		end
		UnplayableEvent:FireAllClients(false)

		-- Intermission
		print("⌛ Intermission for", IntermissionTime, "seconds")
		RoundOngoing = false
		teleportAllToLobby()
		WorkspaceStage:ClearAllChildren()

		for i = IntermissionTime, 1, -1 do
			IntermissionEvent:FireAllClients(i)
			task.wait(1)
		end
		IntermissionEvent:FireAllClients(0)

		-- Pick stage
		local stage = pickRandomStage()
		if not stage then
			warn("⚠️ No stages available!")
			task.wait(5)
			continue
		end
		stage.Parent = WorkspaceStage

		local spawnsFolder = stage:FindFirstChild("Spawns")
		local Lava = stage:FindFirstChild("Lava")
		if not spawnsFolder or not Lava then
			warn("⚠️ Stage missing Spawns or Lava:", stage.Name)
			stage:Destroy()
			task.wait(10)
			continue
		end

		local LavaOriginalSize = Lava.Size
		local LavaOriginalPos = Lava.Position
		local LavaMaxY = Lava.Position.Y + 40

		-- Set up lava kill detection
		setupLavaKill(Lava)

		-- Start round
		print("▶️ Round started on stage:", stage.Name)
		RoundOngoing = true
		resetAliveList()
		for _, plr in ipairs(Players:GetPlayers()) do
			hookDeath(plr)
		end
		teleportAllToStage(stage)

		-- Lava rising
		task.spawn(function()
			Lava.Size = LavaOriginalSize
			Lava.Position = LavaOriginalPos

			-- Disable lava until countdown ends
			LavaActive = false

			for i = LavaDelay, 1, -1 do
				LavaCountdownEvent:FireAllClients(i)
				task.wait(1)
			end
			LavaCountdownEvent:FireAllClients(0)

			-- ✅ Enable lava now
			LavaActive = true

			while RoundOngoing and #getAlivePlayers() > 1 and Lava.Position.Y < LavaMaxY do
				Lava.Size = Lava.Size + Vector3.new(0, LavaSpeed, 0)
				Lava.Position = Lava.Position + Vector3.new(0, LavaSpeed / 2, 0)
				task.wait(0.1)
			end
		end)

		-- Wait until 1 or fewer alive
		repeat
			task.wait(1)
		until not RoundOngoing or #getAlivePlayers() <= 1

		print("⏹️ Round ended!")
		RoundOngoing = false

		awardPlacements()
		teleportAllToLobby()
		stage:Destroy()
	end
end)
