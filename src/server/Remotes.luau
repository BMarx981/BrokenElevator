-- Creates every RemoteEvent/RemoteFunction under ReplicatedStorage.Remotes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "Remotes"

local Remotes = {}
for _, name in { "Hud", "Notify", "Jumpscare", "Zone", "ShaftWarning", "OpenKeypad", "Fade", "RunEnd", "Escaped", "Loading", "Ride", "Spectate", "Dread" } do
	local e = Instance.new("RemoteEvent")
	e.Name = name
	e.Parent = folder
	Remotes[name] = e
end

local submit = Instance.new("RemoteFunction")
submit.Name = "SubmitCode"
submit.Parent = folder
Remotes.SubmitCode = submit

folder.Parent = ReplicatedStorage

return Remotes
