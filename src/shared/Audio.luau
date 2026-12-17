--[[
	Small helpers over the Audio API (AudioPlayer -> Wire -> AudioEmitter / AudioDeviceOutput).
	3D sounds need SoundService.DefaultListenerLocation = Character (set in default.project.json).
]]

local Debris = game:GetService("Debris")

local Audio = {}

local function wire(source, target, parent)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = parent
	return w
end

-- A 3D sound coming from `parent` (a BasePart or Attachment). Returns the AudioPlayer.
function Audio.make3D(parent: Instance, asset: string, volume: number?, looping: boolean?, range: number?)
	local player = Instance.new("AudioPlayer")
	player.Asset = asset
	player.Volume = volume or 1
	player.Looping = looping or false
	local emitter = Instance.new("AudioEmitter")
	local r = range or 140
	pcall(function()
		emitter:SetDistanceAttenuation({ [0] = 1, [r * 0.25] = 0.6, [r * 0.6] = 0.15, [r] = 0 })
	end)
	emitter.Parent = parent
	player.Parent = parent
	wire(player, emitter, player)
	player.Destroying:Connect(function()
		emitter:Destroy()
	end)
	return player
end

function Audio.oneShot3D(parent: Instance, asset: string, volume: number?, life: number?, range: number?)
	local player = Audio.make3D(parent, asset, volume, false, range)
	player:Play()
	Debris:AddItem(player, life or 8)
	return player
end

-- A flat (non-positional) sound for the local player. Client only.
function Audio.make2D(parent: Instance, asset: string, volume: number?, looping: boolean?)
	local player = Instance.new("AudioPlayer")
	player.Asset = asset
	player.Volume = volume or 1
	player.Looping = looping or false
	local out = Instance.new("AudioDeviceOutput")
	out.Parent = player
	player.Parent = parent
	wire(player, out, player)
	return player
end

function Audio.oneShot2D(parent: Instance, asset: string, volume: number?, life: number?)
	local player = Audio.make2D(parent, asset, volume, false)
	player:Play()
	Debris:AddItem(player, life or 8)
	return player
end

return Audio
