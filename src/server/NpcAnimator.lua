--!strict
-- Procedural skeletal Motor6D animator + smooth waypoint walker for R15, R6, and Fallback NPCs!
-- Works 100% reliably online & offline with zero external animation asset permission issues.

local RunService = game:GetService("RunService")

export type AnimMode = "IDLE" | "WALK" | "WAVE" | "TALK"

type RigEntry = {
	Rig: Model,
	Root: BasePart,
	IsR6: boolean,
	FootOffset: number,
	Mode: AnimMode,
	ModeUntil: number?,
	AfterMode: AnimMode?,
	Phase: number,
	Paused: boolean,
	CurrentFloorPos: Vector3,
	FacingYaw: number,
	TargetYaw: number,
	-- Motor6D references + rest C0
	Motors: { [string]: Motor6D },
	BaseC0: { [string]: CFrame },
	-- Active waypoint path
	Waypoints: { Vector3 }?,
	WpIndex: number,
	MoveSpeed: number,
	OnArrived: (() -> ())?,
}

local NpcAnimator = {}

local entries: { [Model]: RigEntry } = {}

local function shortestAngleDelta(fromYaw: number, toYaw: number): number
	local diff = (toYaw - fromYaw) % (math.pi * 2)
	if diff > math.pi then
		diff -= math.pi * 2
	end
	return diff
end

local function yawToward(fromPos: Vector3, toPos: Vector3, fallbackYaw: number): number
	local dx = toPos.X - fromPos.X
	local dz = toPos.Z - fromPos.Z
	if dx * dx + dz * dz < 1e-4 then
		return fallbackYaw
	end
	-- Roblox CFrame.Angles(0, yaw, 0) has LookVector = (-sin(yaw), 0, -cos(yaw))
	return math.atan2(-dx, -dz)
end

function NpcAnimator.register(rig: Model, floorPos: Vector3, lookAtPos: Vector3, initialMode: AnimMode?)
	local root = (rig:FindFirstChild("HumanoidRootPart") or rig.PrimaryPart) :: BasePart?
	if not root then
		return
	end

	local motors: { [string]: Motor6D } = {}
	local baseC0: { [string]: CFrame } = {}
	local isR6 = false

	local function grab(key: string, motorName: string)
		local m = rig:FindFirstChild(motorName, true)
		if m and m:IsA("Motor6D") then
			motors[key] = m
			baseC0[key] = m.C0
		end
	end

	-- Try R15 / articulated fallback joint names first
	grab("RShoulder", "RightShoulder")
	grab("LShoulder", "LeftShoulder")
	grab("RHip", "RightHip")
	grab("LHip", "LeftHip")
	grab("RElbow", "RightElbow")
	grab("LElbow", "LeftElbow")
	grab("Neck", "Neck")
	grab("Waist", "Waist")

	-- Check R6 joint names if R15 shoulders weren't found
	if not motors.RShoulder then
		grab("RShoulder", "Right Shoulder")
		grab("LShoulder", "Left Shoulder")
		grab("RHip", "Right Hip")
		grab("LHip", "Left Hip")
		if motors.RShoulder then
			isR6 = true
		end
	end

	local footAttr = rig:GetAttribute("FootOffset")
	local footOffset = if type(footAttr) == "number" then footAttr else 3.0
	local initYaw = yawToward(floorPos, lookAtPos, 0)

	entries[rig] = {
		Rig = rig,
		Root = root,
		IsR6 = isR6,
		FootOffset = footOffset,
		Mode = initialMode or "IDLE",
		ModeUntil = nil,
		AfterMode = nil,
		Phase = math.random() * math.pi * 2,
		Paused = false,
		CurrentFloorPos = floorPos,
		FacingYaw = initYaw,
		TargetYaw = initYaw,
		Motors = motors,
		BaseC0 = baseC0,
		Waypoints = nil,
		WpIndex = 1,
		MoveSpeed = 9.5,
		OnArrived = nil,
	}
end

function NpcAnimator.unregister(rig: Model?)
	if rig then
		entries[rig] = nil
	end
end

function NpcAnimator.setMode(rig: Model?, mode: AnimMode, duration: number?, afterMode: AnimMode?)
	if not rig then
		return
	end
	local e = entries[rig]
	if not e then
		return
	end
	e.Mode = mode
	if duration and duration > 0 then
		e.ModeUntil = os.clock() + duration
		e.AfterMode = afterMode or "IDLE"
	else
		e.ModeUntil = nil
		e.AfterMode = nil
	end
end

function NpcAnimator.facePosition(rig: Model?, targetPos: Vector3)
	if not rig then
		return
	end
	local e = entries[rig]
	if not e then
		return
	end
	e.TargetYaw = yawToward(e.CurrentFloorPos, targetPos, e.FacingYaw)
end

function NpcAnimator.setPaused(rig: Model?, paused: boolean, faceTarget: Vector3?)
	if not rig then
		return
	end
	local e = entries[rig]
	if not e then
		return
	end
	e.Paused = paused
	if faceTarget then
		e.TargetYaw = yawToward(e.CurrentFloorPos, faceTarget, e.FacingYaw)
	elseif not paused and e.Waypoints and e.Waypoints[e.WpIndex] then
		e.TargetYaw = yawToward(e.CurrentFloorPos, e.Waypoints[e.WpIndex], e.FacingYaw)
	end
end

function NpcAnimator.walkPath(rig: Model?, waypoints: { Vector3 }, speed: number?, onArrived: (() -> ())?)
	if not rig or #waypoints == 0 then
		if onArrived then
			task.spawn(onArrived)
		end
		return
	end
	local e = entries[rig]
	if not e then
		return
	end
	e.Waypoints = waypoints
	e.WpIndex = 1
	e.MoveSpeed = speed or 9.5
	e.OnArrived = onArrived
	e.Mode = "WALK"
	e.ModeUntil = nil
	e.TargetYaw = yawToward(e.CurrentFloorPos, waypoints[1], e.FacingYaw)
end

local function applyPose(e: RigEntry, t: number): number
	local m = e.Motors
	local b = e.BaseC0
	local mode: AnimMode = if e.Paused then e.Mode elseif e.Waypoints ~= nil then "WALK" else e.Mode
	local bobY = 0

	local function setM(key: string, delta: CFrame)
		local motor = m[key]
		local base = b[key]
		if motor and base then
			motor.C0 = base * delta
		end
	end

	if mode == "WALK" then
		local w = t * 7.8
		local legSwing = math.sin(w) * math.rad(34)
		local armSwing = -math.sin(w) * math.rad(26)
		bobY = math.abs(math.cos(w)) * 0.11

		if e.IsR6 then
			setM("RHip", CFrame.Angles(0, 0, legSwing))
			setM("LHip", CFrame.Angles(0, 0, legSwing))
			setM("RShoulder", CFrame.Angles(0, 0, armSwing))
			setM("LShoulder", CFrame.Angles(0, 0, armSwing))
		else
			setM("RHip", CFrame.Angles(legSwing, 0, 0))
			setM("LHip", CFrame.Angles(-legSwing, 0, 0))
			setM("RShoulder", CFrame.Angles(armSwing, 0, math.rad(4)))
			setM("LShoulder", CFrame.Angles(-armSwing, 0, -math.rad(4)))
			setM("RElbow", CFrame.Angles(math.rad(16) + math.max(0, armSwing * 0.35), 0, 0))
			setM("LElbow", CFrame.Angles(math.rad(16) + math.max(0, -armSwing * 0.35), 0, 0))
			setM("Waist", CFrame.Angles(math.rad(-2), math.sin(w) * math.rad(4), 0))
		end
		setM("Neck", CFrame.Angles(0, math.sin(w * 0.5) * math.rad(4), 0))
	elseif mode == "WAVE" then
		local wave = math.sin(t * 9.5) * math.rad(20)
		local breath = math.sin(t * 2.2) * math.rad(3)
		if e.IsR6 then
			setM("RHip", CFrame.new())
			setM("LHip", CFrame.new())
			setM("RShoulder", CFrame.Angles(wave, 0, math.rad(145)))
			setM("LShoulder", CFrame.Angles(0, 0, -breath))
		else
			setM("RHip", CFrame.new())
			setM("LHip", CFrame.new())
			setM("RShoulder", CFrame.Angles(math.rad(142), 0, math.rad(14) + wave))
			setM("RElbow", CFrame.Angles(math.rad(24) + wave * 0.4, 0, 0))
			setM("LShoulder", CFrame.Angles(breath, 0, -math.rad(5)))
			setM("LElbow", CFrame.Angles(math.rad(8), 0, 0))
			setM("Waist", CFrame.Angles(0, math.rad(-5), 0))
		end
		setM("Neck", CFrame.Angles(math.rad(4), math.sin(t * 3) * math.rad(5), 0))
	elseif mode == "TALK" then
		local g1 = math.sin(t * 4.4) * math.rad(14)
		local g2 = math.cos(t * 3.7) * math.rad(11)
		if e.IsR6 then
			setM("RHip", CFrame.new())
			setM("LHip", CFrame.new())
			setM("RShoulder", CFrame.Angles(0, 0, math.rad(28) + g1))
			setM("LShoulder", CFrame.Angles(0, 0, -(math.rad(18) + g2)))
		else
			setM("RHip", CFrame.new())
			setM("LHip", CFrame.new())
			setM("RShoulder", CFrame.Angles(math.rad(32) + g1, 0, math.rad(8)))
			setM("RElbow", CFrame.Angles(math.rad(42) + g1 * 0.5, 0, 0))
			setM("LShoulder", CFrame.Angles(math.rad(22) + g2, 0, -math.rad(8)))
			setM("LElbow", CFrame.Angles(math.rad(34) + g2 * 0.5, 0, 0))
			setM("Waist", CFrame.Angles(0, math.sin(t * 1.8) * math.rad(4), 0))
		end
		setM("Neck", CFrame.Angles(math.sin(t * 4.0) * math.rad(5), math.sin(t * 1.6) * math.rad(7), 0))
	else
		-- IDLE: subtle breathing & relaxed look-around
		local breath = math.sin(t * 2.0) * math.rad(3.2)
		local glance = math.sin(t * 0.65) * math.rad(8)
		if e.IsR6 then
			setM("RHip", CFrame.new())
			setM("LHip", CFrame.new())
			setM("RShoulder", CFrame.Angles(0, 0, breath))
			setM("LShoulder", CFrame.Angles(0, 0, -breath))
		else
			setM("RHip", CFrame.new())
			setM("LHip", CFrame.new())
			setM("RShoulder", CFrame.Angles(breath, 0, math.rad(4)))
			setM("LShoulder", CFrame.Angles(-breath, 0, -math.rad(4)))
			setM("RElbow", CFrame.Angles(math.rad(8), 0, 0))
			setM("LElbow", CFrame.Angles(math.rad(8), 0, 0))
			setM("Waist", CFrame.Angles(breath * 0.4, 0, 0))
		end
		setM("Neck", CFrame.Angles(breath * 0.5, glance, 0))
	end

	return bobY
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for rig, e in pairs(entries) do
		if not rig.Parent or not e.Root.Parent then
			entries[rig] = nil
			continue
		end

		if e.ModeUntil and now >= e.ModeUntil then
			e.Mode = e.AfterMode or "IDLE"
			e.ModeUntil = nil
			e.AfterMode = nil
		end

		-- Step waypoint locomotion unless paused in conversation!
		if e.Waypoints and not e.Paused then
			local target = e.Waypoints[e.WpIndex]
			if target then
				local delta = target - e.CurrentFloorPos
				local horizDist = Vector3.new(delta.X, 0, delta.Z).Magnitude
				local step = e.MoveSpeed * dt
				e.TargetYaw = yawToward(e.CurrentFloorPos, target, e.TargetYaw)

				if horizDist <= step + 0.05 then
					e.CurrentFloorPos = target
					e.WpIndex += 1
					if e.WpIndex > #e.Waypoints then
						local cb = e.OnArrived
						e.Waypoints = nil
						e.OnArrived = nil
						if e.Mode == "WALK" then
							e.Mode = "IDLE"
						end
						if cb then
							task.spawn(cb)
						end
					end
				else
					local alpha = step / math.max(0.001, delta.Magnitude)
					e.CurrentFloorPos = e.CurrentFloorPos:Lerp(target, math.clamp(alpha, 0, 1))
				end
			end
		end

		-- Smoothly rotate toward TargetYaw
		local yawDiff = shortestAngleDelta(e.FacingYaw, e.TargetYaw)
		e.FacingYaw += yawDiff * math.min(1, dt * 10)

		e.Phase += dt
		local bobY = applyPose(e, e.Phase)
		local rootPos = Vector3.new(
			e.CurrentFloorPos.X,
			e.CurrentFloorPos.Y + e.FootOffset + bobY,
			e.CurrentFloorPos.Z
		)
		rig:PivotTo(CFrame.new(rootPos) * CFrame.Angles(0, e.FacingYaw, 0))
	end
end)

return NpcAnimator
