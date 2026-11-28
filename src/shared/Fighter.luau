-- Platform-fighter simulation in plain Luau: fixed 60Hz steps, studs and frames, no Roblox physics.
-- The owning client steps its own fighter; the server steps training dummies with the same code.
local Moves = require(script.Parent.Moves)

local Fighter = {}

local C = {
	W = 1.2, H = 5, -- half width / height of the collision and hurt box (feet at x, y)
	RUN = 0.5, GROUND_ACCEL = 0.08, FRICTION = 0.06,
	AIR_SPEED = 0.36, AIR_ACCEL = 0.035, AIR_FRICTION = 0.01,
	GRAVITY = 0.05, FALL = 0.8, FASTFALL = 1.2,
	JUMP = 1.15, SHORTHOP = 0.75, DOUBLEJUMP = 1.05, JUMPSQUAT = 4,
	AIRDODGE = 0.9,
	-- Smash uses 0.4 frames of hitstun per knockback unit; higher here so combos connect more easily.
	HITSTUN = 0.5,
	LAUNCH = 0.015, LAUNCH_DECAY = 0.028, DI = math.rad(18),
	LEDGE_INTANGIBLE = 30, RESPAWN_FRAMES = 60, RESPAWN_INTANGIBLE = 120,
	GRAB_HOLD = 60, GRAB_DIST = 2.4, -- frames a grab lasts before release; held fighter's distance in front
}
Fighter.C = C

local EPS = 0.01
local TIMERS = { "intangible", "shieldstun", "dropTimer", "ledgeCooldown", "lcancel" }

local GROUND = {
	attack = { neutral = "jab", side = "ftilt", up = "utilt", down = "dtilt" },
	heavy = { neutral = "fsmash", side = "fsmash", up = "usmash", down = "dsmash" },
}
local AIR = { neutral = "nair", up = "uair", down = "dair" }
local SPECIAL = { neutral = "nspecial", side = "sspecial", up = "uspecial", down = "dspecial" }

function Fighter.new(spawnIndex)
	return {
		x = 0, y = 0, vx = 0, vy = 0, lvx = 0, lvy = 0, facing = 1,
		state = "air", timer = 0, grounded = false, onPlatform = false,
		jumps = 1, airdodges = 1, fastfall = false, sideUsed = false, rollDir = 0,
		move = nil, mframe = 0, seq = 0, hits = {},
		hitlag = 0, intangible = 0, shieldstun = 0, dropTimer = 0, ledgeCooldown = 0, lcancel = 0,
		ledge = nil, spawn = spawnIndex or 1,
	}
end

function Fighter.respawn(f, stage)
	local s = stage.spawns[(f.spawn - 1) % #stage.spawns + 1]
	f.x, f.y, f.vx, f.vy, f.lvx, f.lvy = s.x, s.y, 0, 0, 0, 0
	f.state, f.timer, f.move, f.ledge, f.hitlag, f.shieldstun = "air", 0, nil, nil, 0, 0
	f.grounded, f.onPlatform, f.jumps, f.airdodges, f.fastfall, f.sideUsed = false, false, 1, 1, false, false
	f.intangible = C.RESPAWN_INTANGIBLE
	f.facing = s.x > 0 and -1 or 1
end

-- Smash knockback formula with weight 100; `percent` already includes this hit's damage.
function Fighter.knockback(percent, dmg, bkb, kbg)
	return ((percent / 10 + percent * dmg / 20) * 1.4 + 18) * kbg / 100 + bkb
end

function Fighter.hitstun(kb)
	return math.floor(kb * C.HITSTUN)
end

function Fighter.hitlag(dmg)
	return math.floor(dmg / 3 + 4)
end

function Fighter.launchAngle(deg, facing)
	local a = math.rad(deg)
	return facing >= 0 and a or math.pi - a
end

-- Active hitboxes in world space. Works on any table with fighter fields (also replicated snapshots).
function Fighter.hitboxes(f)
	local out = {}
	local m = f.state == "attack" and f.move and Moves[f.move]
	if not m then
		return out
	end
	for i, hb in m.hitboxes do
		if f.mframe >= hb.start and f.mframe <= hb.stop then
			table.insert(out, { idx = i, x = f.x + hb.x * f.facing, y = f.y + hb.y, r = hb.r, dmg = hb.dmg, grab = hb.grab })
		end
	end
	return out
end

-- Circle hitbox vs. the hurtbox of a fighter whose feet are at (tx, ty).
function Fighter.overlaps(hx, hy, r, tx, ty)
	local cx = math.clamp(hx, tx - C.W, tx + C.W)
	local cy = math.clamp(hy, ty, ty + C.H)
	return (hx - cx) ^ 2 + (hy - cy) ^ 2 <= r * r
end

function Fighter.applyHit(f, kb, angle, hitlag, sx, sy)
	if f.state == "dead" then
		return
	end
	-- DI: holding perpendicular to the launch bends the angle by up to C.DI
	angle += C.DI * (-math.sin(angle) * (sx or 0) + math.cos(angle) * (sy or 0))
	local speed = kb * C.LAUNCH
	f.lvx, f.lvy = math.cos(angle) * speed, math.sin(angle) * speed
	if f.grounded and f.lvy < 0 then
		f.lvy = -f.lvy * 0.8 -- spikes on grounded targets bounce them up
	end
	if f.lvy > 0 then
		f.grounded, f.onPlatform = false, false
	end
	f.vx, f.vy, f.fastfall = 0, 0, false
	f.state, f.timer, f.hitlag, f.move, f.ledge = "hitstun", Fighter.hitstun(kb), hitlag, nil, nil
end

function Fighter.applyShieldHit(f, dmg, dir)
	if f.state ~= "shield" then
		return
	end
	f.shieldstun = math.floor(dmg * 0.8 + 2)
	f.lvx = dir * math.min(0.1 + dmg * 0.02, 0.5)
	f.hitlag = Fighter.hitlag(dmg)
end

-- Grabber side: a grab hitbox connected. Throw by holding a direction or pressing attack.
function Fighter.hold(f)
	f.state, f.timer, f.move = "holding", C.GRAB_HOLD, nil
end

-- Held side: frozen in front of the grabber (placed each frame with holdAt) until thrown or released.
function Fighter.applyGrab(f)
	if f.state == "dead" then
		return
	end
	f.state, f.timer, f.move, f.ledge, f.hitlag = "grabbed", C.GRAB_HOLD, nil, nil, 0
	f.vx, f.vy, f.lvx, f.lvy = 0, 0, 0, 0
end

function Fighter.holdAt(f, gx, gy, gfacing)
	f.x, f.y, f.facing = gx + gfacing * C.GRAB_DIST, gy, -gfacing
end

local function approach(v, target, rate)
	if v < target then
		return math.min(v + rate, target)
	end
	return math.max(v - rate, target)
end

local function dirOf(inp)
	local ax, ay = math.abs(inp.x), math.abs(inp.y)
	if ay > 0.5 and ay >= ax then
		return inp.y > 0 and "up" or "down"
	end
	return ax > 0.5 and "side" or "neutral"
end

local function startMove(f, name)
	f.state, f.move, f.mframe = "attack", name, 0
	f.seq += 1
	f.hits = {}
end

local function tryAttack(f, inp)
	local kind = (inp.attackPressed and "attack") or (inp.heavyPressed and "heavy") or (inp.specialPressed and "special")
	if not kind then
		return false
	end
	inp.attackPressed, inp.heavyPressed, inp.specialPressed = false, false, false
	local d = dirOf(inp)
	if d == "side" and (f.grounded or kind == "special") then
		f.facing = inp.x > 0 and 1 or -1
	end
	local name
	if kind == "special" then
		name = SPECIAL[d]
	elseif f.grounded then
		name = GROUND[kind][d]
	elseif d == "side" then
		name = ((inp.x > 0) == (f.facing > 0)) and "fair" or "bair"
	else
		name = AIR[d]
	end
	startMove(f, name)
	return true
end

local function canAct(f)
	if f.state == "idle" or f.state == "air" then
		return true
	end
	local iasa = f.state == "attack" and Moves[f.move].iasa
	return iasa ~= nil and iasa ~= false and f.mframe >= iasa
end

local function groundActions(f, inp)
	if inp.jumpPressed then
		inp.jumpPressed = false
		f.state, f.timer, f.move = "jumpsquat", C.JUMPSQUAT, nil
	elseif inp.attackPressed and inp.shield then
		inp.attackPressed = false
		startMove(f, "grab")
	elseif tryAttack(f, inp) then
		return
	elseif inp.shield then
		inp.shieldPressed = false
		f.state, f.move = "shield", nil
	elseif inp.downPressed and f.onPlatform then
		f.grounded, f.onPlatform, f.dropTimer = false, false, 8
		f.state, f.move = "air", nil
	end
end

local function airActions(f, inp)
	if inp.jumpPressed and f.jumps > 0 then
		inp.jumpPressed = false
		f.jumps -= 1
		f.vy, f.vx, f.fastfall = C.DOUBLEJUMP, inp.x * C.AIR_SPEED, false
		f.state, f.move = "air", nil
	elseif tryAttack(f, inp) then
		return
	elseif inp.shieldPressed and f.airdodges > 0 then
		inp.shieldPressed = false
		f.airdodges -= 1
		local mag = math.sqrt(inp.x ^ 2 + inp.y ^ 2)
		if mag > 0.3 then
			f.vx, f.vy = inp.x / mag * C.AIRDODGE, inp.y / mag * C.AIRDODGE
		else
			f.vx, f.vy = f.vx * 0.3, 0
		end
		f.state, f.timer, f.move, f.fastfall = "airdodge", 22, nil, false
		f.intangible = math.max(f.intangible, 16)
	end
end

local function shieldStep(f, inp)
	if f.shieldstun > 0 then
		return
	end
	if inp.jumpPressed then
		inp.jumpPressed = false
		f.state, f.timer = "jumpsquat", C.JUMPSQUAT
	elseif (inp.specialPressed or inp.heavyPressed) and dirOf(inp) == "up" then
		f.state = "idle" -- out-of-shield up special / up smash
		tryAttack(f, inp)
	elseif inp.attackPressed then
		inp.attackPressed = false
		startMove(f, "grab") -- shield + attack
	elseif inp.downPressed then
		f.state, f.timer, f.intangible = "spotdodge", 22, 16
	elseif (inp.sidePressed or 0) ~= 0 then
		f.state, f.timer, f.rollDir, f.intangible = "roll", 26, inp.sidePressed, 16
	elseif not inp.shield then
		f.state, f.timer = "landing", 5
	end
end

local function attackStep(f, inp)
	local m = Moves[f.move]
	f.mframe += 1
	local imp = m.impulse
	if imp and f.mframe == imp.frame and not (imp.once and f.sideUsed) then
		if imp.once and not f.grounded then
			f.sideUsed = true
		end
		f.vx = imp.steer and inp.x * imp.vx or f.facing * imp.vx
		if imp.lift or not f.grounded then
			f.vy, f.fastfall = imp.vy, false
		end
		if imp.lift then
			f.grounded, f.onPlatform = false, false
		end
	end
	if not f.grounded and inp.shieldPressed then
		inp.shieldPressed = false
		f.lcancel = 7 -- Melee-style L-cancel: shield shortly before landing halves landing lag
	end
	if f.mframe >= m.frames then
		f.state, f.move = f.grounded and "idle" or (m.helpless and "helpless" or "air"), nil
	end
end

local function ledgeStep(f, inp)
	if f.timer > -4 then
		return -- brief hang before ledge options
	end
	local l = f.ledge
	local toward = inp.x * f.facing
	if inp.jumpPressed then
		inp.jumpPressed = false
		f.state, f.ledge, f.ledgeCooldown = "air", nil, 20
		f.vy, f.vx = C.JUMP, f.facing * 0.15
	elseif inp.y > 0.5 or toward > 0.5 then
		f.state, f.ledge, f.timer = "landing", nil, 14
		f.x, f.y, f.grounded, f.onPlatform = l.x - l.side * (C.W + 0.4), l.y, true, false
		f.intangible = math.max(f.intangible, 14)
	elseif inp.y < -0.5 or toward < -0.5 then
		f.state, f.ledge, f.ledgeCooldown = "air", nil, 30
	end
end

local function land(f)
	f.grounded, f.vy, f.lvy = true, 0, 0
	f.jumps, f.airdodges, f.fastfall, f.sideUsed = 1, 1, false, false
	local st = f.state
	local m = st == "attack" and Moves[f.move]
	if m and m.landingLag then
		f.state, f.timer, f.move = "landing", f.lcancel > 0 and math.floor(m.landingLag / 2) or m.landingLag, nil
	elseif st == "helpless" then
		f.state, f.timer = "landing", 14
	elseif st == "airdodge" then
		f.state, f.timer = "landing", 10 -- keeps vx, so angled air dodges into the floor wavedash
	elseif st == "air" then
		f.state, f.timer = "landing", 2
	end
	-- hitstun and grounded moves keep going on the floor
end

local function supported(f, stage)
	for _, s in stage.solids do
		if f.x + C.W > s.x1 and f.x - C.W < s.x2 and math.abs(f.y - s.y2) < EPS then
			return true, false
		end
	end
	if f.dropTimer <= 0 then
		for _, p in stage.platforms do
			if f.x + C.W > p.x1 and f.x - C.W < p.x2 and math.abs(f.y - p.y) < EPS then
				return true, true
			end
		end
	end
	return false, false
end

local function collide(f, dx, dy, stage)
	local W, H = C.W, C.H
	local ox = f.x
	local nx = ox + dx
	for _, s in stage.solids do
		if f.y < s.y2 - EPS and f.y + H > s.y1 then
			if dx > 0 and ox + W <= s.x1 + EPS and nx + W > s.x1 then
				nx, f.vx, f.lvx = s.x1 - W, 0, 0
			elseif dx < 0 and ox - W >= s.x2 - EPS and nx - W < s.x2 then
				nx, f.vx, f.lvx = s.x2 + W, 0, 0
			end
		end
	end
	f.x = nx

	if f.grounded then
		local ok, plat = supported(f, stage)
		if ok then
			f.onPlatform = plat
		elseif f.state == "idle" or f.state == "attack" or f.state == "hitstun" then
			f.grounded, f.onPlatform = false, false
			if f.state == "idle" then
				f.state = "air"
			end
		else
			f.x, f.vx, f.lvx = ox, 0, 0 -- shields, rolls and landings stop at the edge instead of falling off
		end
		return
	end

	local ny = f.y + dy
	local landed, plat = false, false
	for _, s in stage.solids do
		if f.x + W > s.x1 and f.x - W < s.x2 then
			if dy <= 0 and f.y >= s.y2 - EPS and ny < s.y2 then
				ny, landed = s.y2, true
			elseif dy > 0 and f.y + H <= s.y1 + EPS and ny + H > s.y1 then
				ny, f.vy, f.lvy = s.y1 - H, 0, 0
			end
		end
	end
	if dy <= 0 and f.dropTimer <= 0 then
		for _, p in stage.platforms do
			if f.x + W > p.x1 and f.x - W < p.x2 and f.y >= p.y - EPS and ny < p.y then
				ny, landed, plat = p.y, true, true
			end
		end
	end
	f.y = ny
	if landed then
		f.onPlatform = plat
		land(f)
	end
end

local function physics(f, inp, stage)
	local st = f.state
	if f.grounded then
		if st == "idle" then
			f.vx = approach(f.vx, inp.x * C.RUN, C.GROUND_ACCEL)
			if math.abs(inp.x) > 0.2 then
				f.facing = inp.x > 0 and 1 or -1
			end
		elseif st ~= "roll" and st ~= "jumpsquat" then
			f.vx = approach(f.vx, 0, C.FRICTION)
		end
		f.vy = 0
	elseif st == "airdodge" then
		f.vx *= 0.9
		f.vy *= 0.9
	else
		local drift = st == "air" or st == "helpless" or st == "attack"
		if drift and math.abs(inp.x) > 0.2 then
			f.vx = approach(f.vx, inp.x * C.AIR_SPEED, C.AIR_ACCEL)
		else
			f.vx = approach(f.vx, 0, C.AIR_FRICTION)
		end
		if drift and inp.downPressed and f.vy <= 0 then
			f.fastfall = true
		end
		f.vy = f.fastfall and -C.FASTFALL or math.max(f.vy - C.GRAVITY, -C.FALL)
	end
	-- launch velocity decays linearly and separately from gravity, like Smash
	local sp = math.sqrt(f.lvx ^ 2 + f.lvy ^ 2)
	if sp > 0 then
		local k = math.max(sp - C.LAUNCH_DECAY, 0) / sp
		f.lvx *= k
		f.lvy *= k
	end
	collide(f, f.vx + f.lvx, f.vy + f.lvy, stage)
end

local function tryLedge(f, stage)
	local st = f.state
	local recovering = st == "air" or st == "helpless" or (st == "attack" and Moves[f.move].impulse ~= nil)
	if not recovering or f.grounded or f.ledgeCooldown > 0 or f.vy + f.lvy > 0 then
		return
	end
	for _, l in stage.ledges do
		local hx = l.x + l.side * C.W
		local head = f.y + C.H
		if math.abs(f.x - hx) < 2.5 and head > l.y - 1.5 and head < l.y + 2 then
			f.state, f.ledge, f.timer, f.move = "ledge", l, 0, nil
			f.x, f.y, f.vx, f.vy, f.lvx, f.lvy = hx, l.y - C.H + 0.6, 0, 0, 0, 0
			f.facing = -l.side
			f.jumps, f.airdodges, f.fastfall, f.sideUsed = 1, 1, false, false
			f.intangible = math.max(f.intangible, C.LEDGE_INTANGIBLE)
			return
		end
	end
end

local function checkBlast(f, stage)
	local b = stage.blast
	if f.x < b.x1 or f.x > b.x2 or f.y < b.y1 or (f.y > b.y2 and f.state == "hitstun") then
		f.state, f.timer, f.move, f.ledge = "dead", C.RESPAWN_FRAMES, nil, nil
		f.vx, f.vy, f.lvx, f.lvy = 0, 0, 0, 0
		return "ko"
	end
	return nil
end

-- Advances one frame. `inp` = {x, y, jump, shield (held), jumpPressed, attackPressed, heavyPressed,
-- specialPressed, shieldPressed, downPressed, sidePressed}. Consumed *Pressed flags are set to false so
-- the caller can drop them from its input buffer. Returns "ko" on the frame the fighter is KO'd.
function Fighter.step(f, inp, stage)
	if f.state == "dead" then
		f.timer -= 1
		if f.timer <= 0 then
			Fighter.respawn(f, stage)
		end
		return nil
	end
	if f.hitlag > 0 then
		f.hitlag -= 1
		return nil
	end
	f.timer -= 1
	for _, k in TIMERS do
		if f[k] > 0 then
			f[k] -= 1
		end
	end

	local st = f.state
	if st == "ledge" then
		ledgeStep(f, inp)
		return nil
	elseif st == "grabbed" then
		if f.timer <= 0 then
			f.state, f.grounded = "air", false -- released; falls back onto the floor
		end
		return nil
	elseif st == "holding" then
		local d = dirOf(inp)
		if d ~= "neutral" or inp.attackPressed or inp.heavyPressed or inp.specialPressed then
			inp.attackPressed, inp.heavyPressed, inp.specialPressed = false, false, false
			local forward = d ~= "side" or (inp.x > 0) == (f.facing > 0)
			startMove(f, d == "up" and "uthrow" or d == "down" and "dthrow" or forward and "fthrow" or "bthrow")
		elseif f.timer <= 0 then
			f.state = "idle"
		end
	elseif st == "hitstun" then
		if f.timer <= 0 then
			f.state = f.grounded and "idle" or "air"
		end
	elseif st == "jumpsquat" then
		if f.timer <= 0 then
			f.vy = inp.jump and C.JUMP or C.SHORTHOP
			f.state, f.grounded, f.onPlatform = "air", false, false
		end
	elseif st == "landing" or st == "spotdodge" or st == "roll" or st == "airdodge" then
		if st == "roll" then
			f.vx = f.timer > 8 and f.rollDir * 0.5 or 0
		end
		if f.timer <= 0 then
			f.state = f.grounded and "idle" or "air"
		end
	elseif st == "shield" then
		shieldStep(f, inp)
	elseif st == "attack" then
		attackStep(f, inp)
	end

	if canAct(f) then
		if f.grounded then
			groundActions(f, inp)
		else
			airActions(f, inp)
		end
	end
	physics(f, inp, stage)
	tryLedge(f, stage)
	return checkBlast(f, stage)
end

return Fighter
