-- Client-side look: places every fighter model, poses its joints procedurally (no animation assets),
-- shows hitboxes/shields, spawns hit sparks and KO blasts, and drives the side-on camera.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fighter = require(Shared.Fighter)
local Moves = require(Shared.Moves)

local Visuals = {}

Visuals.COLORS = {
	Color3.fromRGB(255, 70, 70), Color3.fromRGB(70, 140, 255), Color3.fromRGB(255, 205, 60),
	Color3.fromRGB(80, 220, 110), Color3.fromRGB(255, 120, 220), Color3.fromRGB(120, 255, 240),
	Color3.fromRGB(255, 150, 60), Color3.fromRGB(190, 190, 190),
}

local POSES = {
	idle = { RightShoulder = { 35, 0, 10 }, RightElbow = { 80, 0, 0 }, LeftShoulder = { 50, 0, -10 }, LeftElbow = { 80, 0, 0 },
		RightHip = { -15, 0, 0 }, LeftHip = { 25, 0, 0 }, LeftKnee = { -25, 0, 0 }, RightKnee = { -10, 0, 0 } },
	air = { RightHip = { 45, 0, 0 }, RightKnee = { -70, 0, 0 }, LeftHip = { 10, 0, 0 }, LeftKnee = { -30, 0, 0 },
		RightShoulder = { 0, 0, 35 }, LeftShoulder = { 0, 0, -35 } },
	crouch = { RightHip = { 50, 0, 0 }, LeftHip = { 50, 0, 0 }, RightKnee = { -80, 0, 0 }, LeftKnee = { -80, 0, 0 },
		Waist = { -20, 0, 0 }, RightShoulder = { 30, 0, 0 }, LeftShoulder = { 30, 0, 0 } },
	hitstun = { Root = { 25, 0, 0 }, Waist = { 20, 0, 0 }, RightShoulder = { 0, 0, 120 }, LeftShoulder = { 0, 0, -120 },
		RightHip = { 30, 0, 0 }, LeftHip = { -20, 0, 0 } },
	helpless = { Root = { -15, 0, 0 }, RightShoulder = { 0, 0, 60 }, LeftShoulder = { 0, 0, -60 }, RightKnee = { -40, 0, 0 } },
	ledge = { RightShoulder = { 170, 0, 0 }, LeftShoulder = { 170, 0, 0 }, RightHip = { 20, 0, 0 }, LeftKnee = { -30, 0, 0 } },
}
POSES.holding = { RightShoulder = { 90, 0, 0 }, LeftShoulder = { 90, 0, 0 }, RightElbow = { 30, 0, 0 }, LeftElbow = { 30, 0, 0 } }
local POSE_OF = { grabbed = "hitstun", jumpsquat = "crouch", landing = "crouch", shield = "crouch", spotdodge = "crouch", roll = "crouch", airdodge = "air" }

local fx = Instance.new("Folder")
fx.Name = "Fx"
fx.Parent = workspace

local function newPart(shape, color, transparency)
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color, p.Transparency = color, transparency
	p.Parent = fx
	return p
end

local entries = {}

local function getEntry(id)
	local e = entries[id]
	if e and e.model.Parent then
		return e
	end
	local folder = workspace:FindFirstChild("Fighters")
	local model = folder and folder:FindFirstChild(id)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return nil
	end
	local color = Visuals.COLORS[model:GetAttribute("Slot") or 1] or Visuals.COLORS[1]
	e = { model = model, root = root, joints = {}, parts = {}, color = color, fade = 0, t0 = 0,
		hip = hum.HipHeight + root.Size.Y / 2 }
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			e.joints[d.Name] = d
		elseif d:IsA("BasePart") then
			table.insert(e.parts, d)
		end
	end
	e.hit = newPart(Enum.PartType.Ball, color, 1)
	e.shield = newPart(Enum.PartType.Ball, color, 1)
	e.shield.Size = Vector3.one * 6.5
	entries[id] = e
	return e
end

function Visuals.forget(id)
	local e = entries[id]
	if e then
		e.hit:Destroy()
		e.shield:Destroy()
		entries[id] = nil
	end
end

function Visuals.info(id)
	local e = getEntry(id)
	if not e then
		return id, Visuals.COLORS[8], 99
	end
	return e.model:GetAttribute("DisplayName") or id, e.color, e.model:GetAttribute("Slot") or 99
end

local function applyPose(e, pose, w, extraRoot)
	for name, joint in e.joints do
		local p = pose[name]
		local cf = p and CFrame.Angles(math.rad(p[1]) * w, math.rad(p[2]) * w, math.rad(p[3]) * w) or CFrame.identity
		if name == "Root" and extraRoot then
			cf = extraRoot * cf
		end
		joint.Transform = cf
	end
end

-- s: fighter-like table {x, y, facing, state, move, mframe, intangible}
function Visuals.render(id, s, now, dt)
	local e = getEntry(id)
	if not e then
		return
	end
	if s.state ~= e.state then
		e.state, e.t0 = s.state, now
	end
	local t = now - e.t0
	local speed = (s.x - (e.lastX or s.x)) / math.max(dt, 1e-3)
	e.lastX = s.x
	local dead = s.state == "dead"

	local pos = dead and Vector3.new(0, -400, 0) or Vector3.new(s.x, s.y + e.hip, 0)
	-- turned slightly toward the camera, like a 2.5D fighter
	e.root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(s.facing, 0, 0.35))

	local pose, w, extraRoot = nil, 1, nil
	if s.state == "attack" and s.move and Moves[s.move] then
		local m = Moves[s.move]
		local a, b = m.hitboxes[1].start, m.hitboxes[#m.hitboxes].stop
		local mf = s.mframe
		pose = m.pose
		w = mf < a and mf / a or mf <= b and 1 or math.max(0, 1 - (mf - b) / math.max(m.frames - b, 1))
	elseif s.state == "idle" and math.abs(speed) > 4 then
		local c = math.sin(now * 14) * 45
		pose = { RightHip = { c, 0, 0 }, LeftHip = { -c, 0, 0 }, RightKnee = { -math.abs(c), 0, 0 }, LeftKnee = { -math.abs(c), 0, 0 },
			RightShoulder = { -c, 0, 0 }, LeftShoulder = { c, 0, 0 }, Waist = { -15, 0, 0 } }
	else
		pose = POSES[POSE_OF[s.state] or s.state] or POSES.idle
		if s.state == "roll" or s.state == "spotdodge" then
			extraRoot = CFrame.Angles(-t * 16, 0, 0)
		end
	end
	applyPose(e, pose, w, extraRoot)

	local hb = not dead and Fighter.hitboxes(s)[1]
	if hb then
		e.hit.Size = Vector3.one * hb.r * 2
		e.hit.CFrame = CFrame.new(hb.x, hb.y, 0)
		e.hit.Transparency = 0.55
	else
		e.hit.Transparency = 1
	end
	e.shield.Transparency = s.state == "shield" and 0.6 or 1
	e.shield.Position = Vector3.new(s.x, s.y + 2.5, 0)

	local fade = 0
	if s.state == "spotdodge" or s.state == "roll" or s.state == "airdodge" then
		fade = 0.6
	elseif (s.intangible or 0) > 0 and s.state == "air" then
		fade = math.floor(now * 12) % 2 * 0.5 -- respawn blink
	end
	if fade ~= e.fade then
		e.fade = fade
		for _, p in e.parts do
			p.LocalTransparencyModifier = fade
		end
	end
end

local shake = 0

function Visuals.spark(x, y, kb, color)
	local p = newPart(Enum.PartType.Ball, color, 0.1)
	p.Size = Vector3.one
	p.Position = Vector3.new(x, y + 2.5, 2)
	TweenService:Create(p, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * (2 + kb / 20), Transparency = 1 }):Play()
	task.delay(0.3, p.Destroy, p)
	if kb > 50 then
		shake = math.max(shake, math.min((kb - 40) / 50, 2.5))
	end
end

function Visuals.koBlast(x, y, color)
	local from = Vector3.new(x, y, 0)
	local p = newPart(Enum.PartType.Block, color, 0)
	p.Size = Vector3.new(6, 6, 90)
	p.CFrame = CFrame.lookAt(from, Vector3.new(0, 10, 0)) * CFrame.new(0, 0, -45)
	TweenService:Create(p, TweenInfo.new(0.8), { Size = Vector3.new(0.5, 0.5, 90), Transparency = 1 }):Play()
	task.delay(0.9, p.Destroy, p)
	shake = 3
end

local camPos
-- points: list of {x, y} for fighters on screen
function Visuals.camera(points, stage, dt)
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 35
	local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
	for _, p in points do
		x1, x2 = math.min(x1, p.x), math.max(x2, p.x)
		y1, y2 = math.min(y1, p.y), math.max(y2, p.y + 5)
	end
	if x1 == math.huge then
		x1, y1, x2, y2 = -20, 0, 20, 10
	end
	local b = stage.camera
	local cx = math.clamp((x1 + x2) / 2, b.x1, b.x2)
	local cy = math.clamp((y1 + y2) / 2 + 2, b.y1, b.y2)
	local aspect = cam.ViewportSize.X / math.max(cam.ViewportSize.Y, 1)
	local halfH = math.clamp(math.max((x2 - x1) / 2 / aspect, (y2 - y1) / 2) + 12, 16, 55)
	local target = Vector3.new(cx, cy, halfH / math.tan(math.rad(cam.FieldOfView / 2)))
	camPos = camPos and camPos:Lerp(target, math.min(1, dt * 5)) or target
	shake *= 0.88
	local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shake
	cam.CFrame = CFrame.lookAt(camPos + offset, camPos + offset - Vector3.zAxis)
end

return Visuals
