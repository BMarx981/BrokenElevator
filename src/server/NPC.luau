--[[
	Building residents. They wander the floor, chat, and every so often walk up to
	the call button and wait for an elevator: a normal one takes them away, the
	scary one eats them. Only floors with players on them have NPCs.
]]

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local NPC = {}

local C = Color3.fromRGB

local SKIN = { C(255, 220, 180), C(234, 184, 146), C(198, 140, 100), C(141, 85, 54), C(96, 60, 40) }
local CLOTHES = { C(40, 60, 120), C(120, 30, 30), C(40, 90, 50), C(90, 90, 90), C(200, 190, 160), C(60, 40, 80), C(230, 230, 230) }

local IDLE = {
	"Is it just me, or is it cold in here?",
	"This building gives me the creeps.",
	"Did you hear that?",
	"I think the elevator is... breathing?",
	"Hello? Is anyone there?",
	"I'm SO late.",
	"Who keeps leaving crowbars around?",
}
local CALLING = {
	"Going up!",
	"Come on, come on...",
	"Ugh, sticky buttons.",
	"Elevator should be here soon.",
	"I'm not taking the stairs again.",
}

function NPC.say(model: Model, text: string)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local old = head:FindFirstChild("Bubble")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Bubble"
	gui.Size = UDim2.fromOffset(220, 60)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 45
	gui.AlwaysOnTop = false
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = Color3.new(1, 1, 1)
	t.BackgroundTransparency = 0.15
	t.TextColor3 = Color3.new(0.1, 0.1, 0.1)
	t.Font = Enum.Font.GothamMedium
	t.TextScaled = true
	t.TextWrapped = true
	t.Text = text
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = t
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = t
	t.Parent = gui
	gui.Parent = head
	Debris:AddItem(gui, 3.5)
end

local function walkTo(model: Model, target: Vector3, timeout: number?)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then
		return false
	end
	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false })
	local ok = pcall(function()
		path:ComputeAsync(root.Position, target)
	end)
	local points
	if ok and path.Status == Enum.PathStatus.Success then
		points = {}
		for _, wp in path:GetWaypoints() do
			table.insert(points, wp.Position)
		end
	else
		points = { target }
	end
	local deadline = os.clock() + (timeout or 25)
	for _, p in points do
		if not model.Parent or hum.Health <= 0 or os.clock() > deadline then
			return false
		end
		hum:MoveTo(p)
		local reached = false
		local conn = hum.MoveToFinished:Connect(function(r)
			reached = true
		end)
		local t0 = os.clock()
		while not reached and os.clock() - t0 < 4 and model.Parent do
			task.wait(0.1)
		end
		conn:Disconnect()
	end
	return true
end

-- A player who hasn't pressed this floor's button yet is close to it: leave
-- the call to them.
local function playerWantsButton(floor)
	if floor.callUsed then
		return false
	end
	local button = floor.callButton.Position
	for player, st in floor.run.players do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if st.alive and st.floor == floor.index and root
			and (root.Position - button).Magnitude < Config.NpcCall.yieldRadius then
			return true
		end
	end
	return false
end

local function brain(floor, model, Elevator)
	local run = floor.run
	local rng = Random.new()
	task.wait(rng:NextNumber(1, 4))
	while model.Parent and floor.active and not run.ended do
		local hum = model:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			break
		end
		local now = os.clock()
		local calls = Config.NpcCall
		if
			not floor.elev.busy
			and now - floor.lastNpcCall > calls.cooldown
			and not playerWantsButton(floor)
			and rng:NextNumber() < calls.chance
		then
			floor.lastNpcCall = now
			walkTo(model, floor.w(rng:NextNumber(-1.5, 1.5), 3, 6.5))
			if not model.Parent then
				break
			end
			-- a player may have walked up meanwhile
			if playerWantsButton(floor) then
				continue
			end
			NPC.say(model, CALLING[rng:NextInteger(1, #CALLING)])
			task.wait(1)
			local ok, _, slotName = Elevator.call(floor, true)
			if ok then
				local cx = slotName == "A" and -8 or 8
				walkTo(model, floor.w(cx + rng:NextNumber(-2, 2), 3, rng:NextNumber(5, 8)))
				model:SetAttribute("WaitingFor", slotName)
				local t0 = os.clock()
				while model.Parent and floor.elev.busy and os.clock() - t0 < 30 do
					task.wait(0.5)
				end
				if model.Parent then
					model:SetAttribute("WaitingFor", nil)
				end
			end
		else
			local wp = floor.waypoints[rng:NextInteger(1, #floor.waypoints)]
			walkTo(model, wp)
			if rng:NextNumber() < 0.3 and model.Parent then
				NPC.say(model, IDLE[rng:NextInteger(1, #IDLE)])
			end
			task.wait(rng:NextNumber(2, 6))
		end
	end
end

function NPC.spawn(floor, Elevator)
	local run = floor.run
	local rng = Random.new()
	local desc = Instance.new("HumanoidDescription")
	local skin = SKIN[rng:NextInteger(1, #SKIN)]
	local shirt = CLOTHES[rng:NextInteger(1, #CLOTHES)]
	local pants = CLOTHES[rng:NextInteger(1, #CLOTHES)]
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = shirt
	desc.LeftLegColor = pants
	desc.RightLegColor = pants
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("[NPC] could not create NPC: " .. tostring(model))
		return
	end
	if run.ended or not floor.active then
		model:Destroy()
		return
	end
	local names = run.cfg.npcNames
	model.Name = "NPC"
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayName = names[rng:NextInteger(1, #names)]
	hum.WalkSpeed = 9
	hum.NameDisplayDistance = 40
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	-- Humanoids climb anything with ladder-like steps in it (the broken desks and
	-- shelves are full of them), which left NPCs scaling props and pinned against
	-- the ceiling until their walk timed out. Residents never need to climb.
	hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	model:PivotTo(floor.npcSpawnCF * CFrame.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-1, 1)))
	model.Parent = floor.folder
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end
	table.insert(floor.npcs, model)
	task.spawn(brain, floor, model, Elevator)
end

function NPC.eat(model: Model, mouth: Vector3)
	local root = model:FindFirstChild("HumanoidRootPart")
	NPC.say(model, "AAAAAH!")
	if root then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
			end
		end
		local start = model:GetPivot()
		task.spawn(function()
			for i = 1, 10 do
				model:PivotTo(start:Lerp(CFrame.new(mouth), i / 10))
				task.wait(0.03)
			end
			task.wait(0.4)
			model:Destroy()
		end)
	else
		model:Destroy()
	end
end

function NPC.activate(floor, Elevator)
	if floor.active or floor.isRoof then
		return
	end
	floor.active = true
	local run = floor.run
	-- first NPC call no sooner than firstDelay seconds from now
	floor.lastNpcCall = os.clock() - Config.NpcCall.cooldown + Config.NpcCall.firstDelay
	task.spawn(function()
		for _ = 1, run.cfg.npcs do
			if not floor.active then
				return
			end
			NPC.spawn(floor, Elevator)
			task.wait(2)
		end
		-- Keep the floor populated as NPCs get eaten or ride away.
		while floor.active and not run.ended do
			task.wait(18)
			if floor.active and #floor.npcs < run.cfg.npcs then
				NPC.spawn(floor, Elevator)
			end
		end
	end)
end

function NPC.deactivate(floor)
	if not floor.active then
		return
	end
	floor.active = false
	for _, npc in floor.npcs do
		npc:Destroy()
	end
	table.clear(floor.npcs)
end

return NPC
