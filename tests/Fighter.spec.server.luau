-- Assert-based self-check of the shared simulation. Runs on Play in Studio only; watch the Output window.
if not game:GetService("RunService"):IsStudio() then
	return
end

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Fighter = require(Shared.Fighter)
local Stages = require(Shared.Stages)

local IDLE = { x = 0, y = 0 }

local function settled(stageName)
	local f = Fighter.new(1)
	local stage = Stages[stageName or "Void"]
	Fighter.respawn(f, stage)
	for _ = 1, 120 do
		Fighter.step(f, IDLE, stage)
	end
	return f, stage
end

local function run(f, stage, n, inp)
	for _ = 1, n do
		Fighter.step(f, inp or IDLE, stage)
	end
end

-- respawn falls onto the stage
local f, stage = settled()
assert(f.grounded and f.y == 0 and f.state == "idle", "fighter should land on the stage")

-- holding jump through jumpsquat gives a higher jump than tapping it
local function peak(holdFrames)
	local g, s = settled()
	local top = 0
	for i = 1, 60 do
		Fighter.step(g, { x = 0, y = 0, jump = i <= holdFrames, jumpPressed = i == 1 }, s)
		top = math.max(top, g.y)
	end
	return top
end
assert(peak(10) > peak(1) + 3, "full hop should be clearly higher than short hop")

-- knockback grows with percent
assert(Fighter.knockback(100, 10, 30, 90) > Fighter.knockback(10, 10, 30, 90), "knockback should scale with percent")

-- a hit launches, hitstun ends on time
local v = settled()
Fighter.applyHit(v, 80, math.rad(45), 0, 0, 0)
assert(v.state == "hitstun" and not v.grounded, "hit should launch into hitstun")
run(v, stage, Fighter.hitstun(80))
assert(v.state ~= "hitstun", "hitstun should end after Fighter.hitstun(kb) frames")

-- utilt is a combo starter: attacker can act before a 0% victim leaves hitstun
local m = require(Shared.Moves).utilt
local hb = m.hitboxes[1]
local kb = Fighter.knockback(hb.dmg, hb.dmg, hb.bkb, hb.kbg)
assert(hb.start + Fighter.hitstun(kb) > m.iasa, "utilt should be + on hit at 0%")

-- huge knockback KOs off the blast zone
local k = settled()
Fighter.applyHit(k, 400, math.rad(45), 0, 0, 0)
local koed = false
for _ = 1, 300 do
	if Fighter.step(k, IDLE, stage) == "ko" then
		koed = true
		break
	end
end
assert(koed, "400 knockback should KO")

-- running right walks off the edge
local w = settled()
for _ = 1, 400 do
	Fighter.step(w, { x = 1, y = 0 }, stage)
	if not w.grounded then
		break
	end
end
assert(not w.grounded and w.state == "air", "running right should walk off the edge")

-- falling just outside the right ledge grabs it
local l = settled()
l.x, l.y, l.grounded, l.state = stage.solids[1].x2 + Fighter.C.W + 1, 3, false, "air"
run(l, stage, 30)
assert(l.state == "ledge", "falling past the ledge should grab it, got " .. l.state)

-- drop through a soft platform with a down tap
local p, arena = settled("Arena") -- slot 1 spawns above the left platform
assert(p.onPlatform, "slot 1 should land on the left platform")
Fighter.step(p, { x = 0, y = -1, downPressed = true }, arena)
run(p, arena, 30)
assert(p.y < 9, "down tap should drop through the platform")

-- shield + attack grabs; holding up throws upward; the held fighter is released after GRAB_HOLD
local a = settled()
Fighter.step(a, { x = 0, y = 0, shield = true, attackPressed = true }, stage)
assert(a.move == "grab", "shield + attack should grab")
Fighter.hold(a)
Fighter.step(a, { x = 0, y = 1 }, stage)
assert(a.move == "uthrow", "up while holding should up throw, got " .. tostring(a.move))
local held = settled()
Fighter.applyGrab(held)
Fighter.holdAt(held, a.x, a.y, a.facing)
assert(held.x == a.x + a.facing * Fighter.C.GRAB_DIST and held.facing == -a.facing, "held fighter sits in front, facing the grabber")
run(held, stage, Fighter.C.GRAB_HOLD)
assert(held.state ~= "grabbed", "grab should release after GRAB_HOLD frames")

print("[Fighter tests] all passed")
