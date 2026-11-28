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

-- Poses: Motor6D name -> {x, y, z} degrees (x swings a limb forward, knees bend at negative x) plus `drop`,
-- studs the body sinks so bent legs stay on the floor. Joints a pose leaves out keep the base pose.
local POSES = {
	idle = { drop = 0.3, Waist = { -5, 15, 0 }, RightShoulder = { 40, 0, 15 }, RightElbow = { 85, 0, 0 },
		LeftShoulder = { 55, 0, -10 }, LeftElbow = { 90, 0, 0 }, RightHip = { -15, 0, 0 }, RightKnee = { -20, 0, 0 },
		LeftHip = { 30, 0, 0 }, LeftKnee = { -35, 0, 0 } },
	crouch = { drop = 1, Waist = { -25, 0, 0 }, RightShoulder = { 30, 0, 15 }, LeftShoulder = { 30, 0, -15 },
		RightElbow = { 40, 0, 0 }, LeftElbow = { 40, 0, 0 }, RightHip = { 55, 0, 0 }, LeftHip = { 55, 0, 0 },
		RightKnee = { -90, 0, 0 }, LeftKnee = { -90, 0, 0 } },
	shield = { drop = 0.6, Waist = { -15, 0, 0 }, RightShoulder = { 60, 0, 20 }, LeftShoulder = { 60, 0, -20 },
		RightElbow = { 100, 0, 0 }, LeftElbow = { 100, 0, 0 }, RightHip = { 35, 0, 0 }, LeftHip = { 35, 0, 0 },
		RightKnee = { -60, 0, 0 }, LeftKnee = { -60, 0, 0 } },
	rise = { Waist = { -10, 0, 0 }, RightShoulder = { 20, 0, 40 }, LeftShoulder = { 20, 0, -40 },
		RightHip = { 60, 0, 0 }, RightKnee = { -90, 0, 0 }, LeftHip = { 30, 0, 0 }, LeftKnee = { -60, 0, 0 } },
	fall = { RightShoulder = { 30, 0, 60 }, LeftShoulder = { 30, 0, -60 }, RightElbow = { 30, 0, 0 }, LeftElbow = { 30, 0, 0 },
		RightHip = { 20, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftHip = { -10, 0, 0 }, LeftKnee = { -15, 0, 0 } },
	tuck = { Waist = { -40, 0, 0 }, RightShoulder = { 60, 0, 0 }, LeftShoulder = { 60, 0, 0 }, RightElbow = { 90, 0, 0 },
		LeftElbow = { 90, 0, 0 }, RightHip = { 100, 0, 0 }, LeftHip = { 100, 0, 0 }, RightKnee = { -130, 0, 0 },
		LeftKnee = { -130, 0, 0 } },
	spotdodge = { drop = 0.3, Root = { 20, 0, 0 }, Waist = { 20, 0, 0 }, RightShoulder = { -30, 0, 20 },
		LeftShoulder = { -30, 0, -20 }, RightHip = { -10, 0, 0 }, LeftKnee = { -30, 0, 0 } },
	hitstun = { Root = { 25, 0, 0 }, Waist = { 25, 0, 0 }, Neck = { 20, 0, 0 }, RightShoulder = { -20, 0, 130 },
		LeftShoulder = { -20, 0, -130 }, RightHip = { 40, 0, 0 }, LeftHip = { -30, 0, 0 }, RightKnee = { -40, 0, 0 },
		LeftKnee = { -40, 0, 0 } },
	helpless = { Root = { -10, 0, 0 }, Neck = { -15, 0, 0 }, RightShoulder = { 0, 0, 50 }, LeftShoulder = { 0, 0, -50 },
		RightKnee = { -50, 0, 0 }, LeftKnee = { -50, 0, 0 } },
	ledge = { Waist = { -10, 0, 0 }, RightShoulder = { 175, 0, 5 }, LeftShoulder = { 175, 0, -5 }, RightElbow = { 10, 0, 0 },
		LeftElbow = { 10, 0, 0 }, RightHip = { 15, 0, 0 }, RightKnee = { -40, 0, 0 }, LeftKnee = { -20, 0, 0 } },
	holding = { drop = 0.3, Waist = { -10, 0, 0 }, RightShoulder = { 85, 0, 10 }, LeftShoulder = { 85, 0, -10 },
		RightElbow = { 25, 0, 0 }, LeftElbow = { 25, 0, 0 }, LeftHip = { 30, 0, 0 }, LeftKnee = { -30, 0, 0 } },
}
local POSE_OF = { jumpsquat = "crouch", landing = "crouch", roll = "tuck", airdodge = "tuck" }

local function ease(t) -- ease-out cubic, clamped
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

-- `base` with `over`'s joints blended in by k; k < 0 pulls the opposite way (anticipation)
local function overlay(base, over, k)
	local out = table.clone(base)
	for j, o in over do
		local b = base[j]
		if type(o) == "number" then
			out[j] = (b or 0) + (o - (b or 0)) * k
		else
			b = b or { 0, 0, 0 }
			out[j] = { b[1] + (o[1] - b[1]) * k, b[2] + (o[2] - b[2]) * k, b[3] + (o[3] - b[3]) * k }
		end
	end
	return out
end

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

-- Joints ease toward the target pose every frame, so every state change blends instead of snapping.
local function applyPose(e, pose, extraRoot, rate, dt)
	local alpha = 1 - math.exp(-rate * dt)
	for name, joint in e.joints do
		local p = pose[name]
		local cf = p and CFrame.Angles(math.rad(p[1]), math.rad(p[2]), math.rad(p[3])) or CFrame.identity
		if name == "Root" then
			cf = CFrame.new(0, -(pose.drop or 0), 0) * (extraRoot or CFrame.identity) * cf
		end
		joint.Transform = joint.Transform:Lerp(cf, alpha)
	end
end

local function choosePose(e, s, t, now, vx, vy, dt)
	local m = s.state == "attack" and s.move and Moves[s.move]
	if m then
		-- wind up opposite the strike, snap into it on the first active frame, ease back out
		local a, b, mf = m.hitboxes[1].start, m.hitboxes[#m.hitboxes].stop, s.mframe
		local k
		if mf < a then
			local u = mf / a
			k = u < 0.6 and -0.4 * ease(u / 0.6) or -0.4 + 1.4 * ease((u - 0.6) / 0.4)
		elseif mf <= b then
			k = 1
		else
			k = 1 - ease((mf - b) / math.max(m.frames - b, 1))
		end
		local spin = m.spin and mf >= a and mf <= b and CFrame.Angles(0, (mf - a) * m.spin, 0)
		return overlay(m.landingLag and POSES.fall or POSES.idle, m.pose, k), spin or nil, 45
	elseif s.state == "idle" and math.abs(vx) > 4 then
		-- run cycle tied to distance travelled, with body bob and arm pump
		e.phase = (e.phase or 0) + math.abs(vx) * dt * 0.6
		local c, sn = math.sin(e.phase), math.cos(e.phase)
		return {
			drop = 0.1 + 0.3 * math.abs(c), Root = { -12, 0, 0 }, Waist = { -8, c * 12, 0 },
			RightHip = { c * 55, 0, 0 }, LeftHip = { -c * 55, 0, 0 },
			RightKnee = { -10 - 75 * math.max(0, sn), 0, 0 }, LeftKnee = { -10 - 75 * math.max(0, -sn), 0, 0 },
			RightShoulder = { -c * 50, 0, 10 }, LeftShoulder = { c * 50, 0, -10 },
			RightElbow = { 70, 0, 0 }, LeftElbow = { 70, 0, 0 },
		}, nil, 30
	elseif s.state == "idle" then
		local b = math.sin(now * 2.5) -- breathing
		return overlay(POSES.idle, { drop = 0.3 + 0.05 * b, Waist = { -5 + b * 3, 15, 0 },
			RightShoulder = { 40 + b * 4, 0, 15 }, LeftShoulder = { 55 + b * 4, 0, -10 } }, 1), nil, 18
	elseif s.state == "air" then
		return overlay(POSES.fall, POSES.rise, ease((vy + 10) / 40)), nil, 14
	elseif s.state == "hitstun" then
		local speed = math.sqrt(vx * vx + vy * vy)
		if speed > 35 then -- tumble on strong launches
			e.spin = (e.spin or 0) + speed * dt * 0.12
			return POSES.hitstun, CFrame.Angles(-e.spin, 0, 0), 30
		end
		return POSES.hitstun, nil, 30
	elseif s.state == "grabbed" then
		local w = math.sin(now * 20) * 25 -- struggle
		return overlay(POSES.hitstun, { RightShoulder = { -20, 0, 130 + w }, LeftShoulder = { -20, 0, -130 + w } }, 1), nil, 30
	elseif s.state == "roll" then
		return POSES.tuck, CFrame.Angles(-t * 16, 0, 0), 30
	end
	return POSES[POSE_OF[s.state] or s.state] or POSES.idle, nil, 20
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
	local vx = (s.x - (e.lastX or s.x)) / math.max(dt, 1e-3)
	local vy = (s.y - (e.lastY or s.y)) / math.max(dt, 1e-3)
	e.lastX, e.lastY = s.x, s.y
	if math.abs(vx) + math.abs(vy) > 300 then
		vx, vy = 0, 0 -- teleports (respawn, ledge getup)
	end
	local dead = s.state == "dead"

	-- turn through the camera instead of snapping; the slight +z keeps a 2.5D three-quarter view
	e.face = (e.face or s.facing) + (s.facing - (e.face or s.facing)) * math.min(1, dt * 18)
	local pos = dead and Vector3.new(0, -400, 0) or Vector3.new(s.x, s.y + e.hip, 0)
	e.root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(e.face, 0, 0.35))

	local pose, extraRoot, rate = choosePose(e, s, now - e.t0, now, vx, vy, dt)
	applyPose(e, pose, extraRoot, rate, dt)

	local hb = not dead and Fighter.hitboxes(s)[1]
	if hb then
		e.hit.Size = Vector3.one * hb.r * 2
		e.hit.CFrame = CFrame.new(hb.x, hb.y, 0)
		e.hit.Transparency = 0.65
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

function Visuals.flash(id) -- white hit flash
	local e = getEntry(id)
	if not e then
		return
	end
	local h = Instance.new("Highlight")
	h.FillColor, h.FillTransparency, h.OutlineTransparency = Color3.new(1, 1, 1), 0.1, 1
	h.Parent = e.model
	TweenService:Create(h, TweenInfo.new(0.2), { FillTransparency = 1 }):Play()
	task.delay(0.25, h.Destroy, h)
end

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
