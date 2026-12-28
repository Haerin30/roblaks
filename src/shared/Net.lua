--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

local FOLDER_NAME = "Remotes"
local EVENT_NAMES = {
	"ClientReady",
	"StateUpdated",
	"Notification",
	"JobReport",
	"ShowTicketModal",
	"RequestAction",
	"StartWorkZoom",
	"CompleteWorkZoom",
	"WorkZoomResult",
	"OpenDialogue",
	"DialogueAction",
}

local function getFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if RunService:IsServer() then
		local folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
		for _, name in ipairs(EVENT_NAMES) do
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
		end
		return folder
	else
		return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	end
end

function Net.getEvent(name: string): RemoteEvent
	local folder = getFolder()
	if RunService:IsServer() then
		local ev = folder:FindFirstChild(name)
		if ev and ev:IsA("RemoteEvent") then
			return ev
		end
		local created = Instance.new("RemoteEvent")
		created.Name = name
		created.Parent = folder
		return created
	else
		return folder:WaitForChild(name) :: RemoteEvent
	end
end

return Net
