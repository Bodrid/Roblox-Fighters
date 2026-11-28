-- Client: reads input, simulates the local fighter at 60Hz, claims hits on others, reports state,
-- and renders everyone from the server snapshot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UIS = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fighter = require(Shared.Fighter)
local Stages = require(Shared.Stages)
local Moves = require(Shared.Moves)
local Visuals = require(script.Parent.Visuals)
local Hud = require(script.Parent.Hud)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local R = {}
for _, name in { "State", "Snapshot", "Hit", "Fx", "KO", "Stage", "Reset" } do
	R[name] = remotes:WaitForChild(name)
end

-- No Roblox UI or default movement: this is a platform fighter
pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)
pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", false)
task.spawn(function()
	local playerModule = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
	playerModule:GetControls():Disable()
end)

local myId = tostring(player.UserId)
local char = player.Character or player.CharacterAdded:Wait()
local me = Fighter.new(char:GetAttribute("Slot") or 1)

while not ReplicatedStorage:GetAttribute("Stage") do
	ReplicatedStorage:GetAttributeChangedSignal("Stage"):Wait()
end
local stage = Stages[ReplicatedStorage:GetAttribute("Stage")]
Fighter.respawn(me, stage)
Hud.setStage(stage.displayName)
ReplicatedStorage:GetAttributeChangedSignal("Stage"):Connect(function()
	stage = Stages[ReplicatedStorage:GetAttribute("Stage")]
	Fighter.respawn(me, stage)
	Hud.setStage(stage.displayName)
end)

local function switchStage()
	R.Stage:FireServer()
end
Hud.stageButton.Activated:Connect(switchStage)
UIS.InputBegan:Connect(function(input, processed)
	if processed then
		return
	elseif input.KeyCode == Enum.KeyCode.M then
		switchStage()
	elseif input.KeyCode == Enum.KeyCode.R then
		R.Reset:FireServer()
	elseif input.KeyCode == Enum.KeyCode.H then
		Hud.toggleControls()
	end
end)

-- Input --------------------------------------------------------------------------------------------
local K = Enum.KeyCode
local BUTTONS = {
	jump = { K.Space, K.ButtonA, K.ButtonY },
	attack = { K.J, K.ButtonX },
	special = { K.K, K.ButtonB },
	heavy = { K.L },
	shield = { K.LeftShift, K.RightShift, K.ButtonR1, K.ButtonR2, K.ButtonL1, K.ButtonL2 },
}
local BUFFER = 6 -- frames a press stays queued, so inputs during endlag/hitlag still come out
local buffer = { jump = 0, attack = 0, special = 0, heavy = 0, shield = 0 }
local prevHeld, prevX, prevY, prevC = {}, 0, 0, false
local lastInput = { x = 0, y = 0 }

local function isDown(code)
	if code.Name:sub(1, 6) == "Button" then
		return UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, code)
	end
	return UIS:IsKeyDown(code)
end

local function sticks()
	local l, r = Vector2.zero, Vector2.zero
	if UIS:GetGamepadConnected(Enum.UserInputType.Gamepad1) then
		for _, o in UIS:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if o.KeyCode == K.Thumbstick1 then
				l = Vector2.new(o.Position.X, o.Position.Y)
			elseif o.KeyCode == K.Thumbstick2 then
				r = Vector2.new(o.Position.X, o.Position.Y)
			end
		end
	end
	return l, r
end

local function readInput()
	local function axis(pos, neg)
		return ((isDown(pos[1]) or isDown(pos[2])) and 1 or 0) - ((isDown(neg[1]) or isDown(neg[2])) and 1 or 0)
	end
	local x, y = axis({ K.D, K.Right }, { K.A, K.Left }), axis({ K.W, K.Up }, { K.S, K.Down })
	local ls, rs = sticks()
	if ls.Magnitude > 0.25 then
		x, y = ls.X, ls.Y
	end
	local inp = { x = x, y = y }
	for name, codes in BUTTONS do
		local held = false
		for _, c in codes do
			held = held or isDown(c)
		end
		if held and not prevHeld[name] then
			buffer[name] = BUFFER
		end
		prevHeld[name], inp[name] = held, held
		inp[name .. "Pressed"] = buffer[name] > 0
	end
	-- right stick = smash attack (ground) or aerial (air) in its direction, like a C-stick
	local c = rs.Magnitude > 0.6
	if c and not prevC then
		inp.x, inp.y, inp.heavyPressed = rs.X, rs.Y, true
	end
	prevC = c
	inp.downPressed = y < -0.6 and prevY >= -0.6
	inp.sidePressed = (x > 0.6 and prevX <= 0.6) and 1 or ((x < -0.6 and prevX >= -0.6) and -1 or 0)
	prevX, prevY = x, y
	lastInput = inp
	return inp
end

-- Fighter.step clears the *Pressed flags it used; drop those presses, age the rest (not during hitlag)
local function consumeBuffer(inp)
	for name, frames in buffer do
		if frames > 0 then
			if not inp[name .. "Pressed"] then
				buffer[name] = 0
			elseif me.hitlag == 0 then
				buffer[name] = frames - 1
			end
		end
	end
end

-- Others (from server snapshots) ---------------------------------------------------------------------
local others = {} -- id -> {x, y, rx, ry (rendered), facing, state, move, mframe, intangible, recv}
local percents = {}
local lastSnap = 0
local grabbedBy -- id of whoever is holding me

R.Snapshot.OnClientEvent:Connect(function(frame, list)
	if frame <= lastSnap then
		return -- unreliable: drop out-of-order packets
	end
	lastSnap = frame
	local seen = {}
	for _, e in list do
		local id = e[1]
		seen[id] = true
		percents[id] = e[8]
		if id ~= myId then
			local o = others[id] or { rx = e[2], ry = e[3] }
			others[id] = o
			o.x, o.y, o.facing, o.state = e[2], e[3], e[4], e[5]
			o.move, o.mframe, o.intangible, o.recv = e[6] ~= "" and e[6] or nil, e[7], e[9] and 1 or 0, os.clock()
		end
	end
	for id in others do
		if not seen[id] then
			others[id] = nil
			Visuals.forget(id)
		end
	end
end)

R.Hit.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "hit" then
		Fighter.applyHit(me, a, b, c, lastInput.x, lastInput.y)
	elseif kind == "shield" then
		Fighter.applyShieldHit(me, a, b)
	elseif kind == "grab" then
		Fighter.applyGrab(me)
		grabbedBy = a
	end
end)

R.Fx.OnClientEvent:Connect(function(kind, victimId, attackerId, x, y, kb, hits, comboDmg, percent)
	local _, color = Visuals.info(attackerId)
	if kind == "hit" then
		percents[victimId] = percent
		Visuals.spark(x, y, kb, color)
		Visuals.flash(victimId)
		if hits >= 2 then
			Hud.combo(hits, comboDmg, color)
		end
	elseif kind == "shield" then
		Visuals.spark(x, y, 10, Color3.new(1, 1, 1))
	elseif kind == "ko" then
		percents[victimId] = 0
		local _, victimColor = Visuals.info(victimId)
		Visuals.koBlast(x, y, victimColor)
	end
end)

local holding -- id of the fighter I grabbed (throws only hit them)

-- Claim hits from my active hitboxes against what I see on screen; the server validates and resolves.
local function detectHits()
	local boxes = Fighter.hitboxes(me)
	if #boxes == 0 then
		return
	end
	local throw = Moves[me.move].throw
	for id, o in others do
		if o.state ~= "dead" and o.intangible == 0 and (not throw or id == holding) then
			for _, hb in boxes do
				local key = id .. ":" .. hb.idx
				if not me.hits[key] and Fighter.overlaps(hb.x, hb.y, hb.r, o.rx, o.ry) then
					me.hits[key] = true
					R.Hit:FireServer(id, me.move, hb.idx, me.seq)
					if hb.grab then
						Fighter.hold(me)
						holding = id
						return -- one fighter per grab
					end
					me.hitlag = Fighter.hitlag(hb.dmg)
					break
				end
			end
		end
	end
end

-- Main loop --------------------------------------------------------------------------------------------
local STEP = 1 / 60
local acc, frame = 0, 0

RunService:BindToRenderStep("Fighter", Enum.RenderPriority.Camera.Value + 1, function(dt)
	acc = math.min(acc + dt, 0.1)
	while acc >= STEP do
		acc -= STEP
		frame += 1
		local inp = readInput()
		local grabber = me.state == "grabbed" and others[grabbedBy]
		if grabber then
			Fighter.holdAt(me, grabber.x, grabber.y, grabber.facing)
		end
		if Fighter.step(me, inp, stage) == "ko" then
			R.KO:FireServer(me.x, me.y)
		end
		consumeBuffer(inp)
		detectHits()
		R.State:FireServer({ x = me.x, y = me.y, f = me.facing, s = me.state, m = me.move or "",
			mf = me.mframe, i = me.intangible > 0 })
	end

	local now = os.clock()
	local points, hud = {}, {}
	local function show(id, s)
		Visuals.render(id, s, now, dt)
		if s.state ~= "dead" then
			table.insert(points, { x = s.x, y = s.y })
		end
		local name, color, slot = Visuals.info(id)
		table.insert(hud, { id = id, name = name, color = color, slot = slot, percent = percents[id] or 0, dead = s.state == "dead" })
	end

	show(myId, me)
	-- shortcut: exponential smoothing toward the latest snapshot; add an interpolation buffer if remote motion looks jittery
	local k = math.min(1, dt * 18)
	for id, o in others do
		if math.abs(o.x - o.rx) + math.abs(o.y - o.ry) > 12 then
			o.rx, o.ry = o.x, o.y
		else
			o.rx += (o.x - o.rx) * k
			o.ry += (o.y - o.ry) * k
		end
		local mf = o.state == "attack" and math.floor(o.mframe + (now - o.recv) * 60) or o.mframe
		show(id, { x = o.rx, y = o.ry, facing = o.facing, state = o.state, move = o.move, mframe = mf, intangible = o.intangible })
	end

	Visuals.camera(points, stage, dt)
	Hud.update(hud)
end)
