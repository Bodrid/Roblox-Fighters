-- Server: builds stages, owns percents/combos, validates hit claims, runs the training dummy and
-- relays a world snapshot. Each client simulates its own fighter (see client/main).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fighter = require(Shared.Fighter)
local Moves = require(Shared.Moves)
local Stages = require(Shared.Stages)

Players.CharacterAutoLoads = false

local REACH_SLACK = 8 -- studs of latency forgiveness on hit claims
local COMBO_GRACE = 0.1 -- seconds; a hit counts as a combo if the victim was still in hitstun
local DUMMY_SLOT = 2
local IDLE = { x = 0, y = 0 }

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local function remote(name, unreliable)
	local r = Instance.new(unreliable and "UnreliableRemoteEvent" or "RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local StateEv = remote("State", true) -- client -> server: own fighter state, 60Hz
local SnapEv = remote("Snapshot", true) -- server -> clients: every fighter, 60Hz
local HitEv = remote("Hit") -- client -> server: hit claim; server -> victim: launch
local FxEv = remote("Fx") -- server -> clients: hit / shield / ko effects
local KoEv = remote("KO") -- client -> server: I got KO'd
local StageEv = remote("Stage") -- client -> server: switch stage
local ResetEv = remote("Reset") -- client -> server: reset the training dummy
remotes.Parent = ReplicatedStorage

local fightersFolder = Instance.new("Folder")
fightersFolder.Name = "Fighters"
fightersFolder.Parent = workspace

local fighters = {} -- id -> record
local stageName, stage

-- Stage visuals. Collision is pure data in Stages; these parts are only what you see.
local function buildStage(name)
	local s = Stages[name]
	local th = s.theme
	local old = workspace:FindFirstChild("Stage")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Stage"
	local function block(size, pos, color, material)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Size, p.Position, p.Color = size, pos, color
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = folder
		return p
	end
	for _, b in s.solids do
		local w, cx = b.x2 - b.x1, (b.x1 + b.x2) / 2
		-- the main block stops under the top slab and the underside overlaps it: no shared faces, so no z-fighting
		block(Vector3.new(w, b.y2 - b.y1 - 0.4, 16), Vector3.new(cx, (b.y1 + b.y2 - 0.4) / 2, 0), th.main)
		block(Vector3.new(w, 0.4, 16.2), Vector3.new(cx, b.y2 - 0.2, 0), th.top)
		block(Vector3.new(w + 0.4, 0.35, 0.35), Vector3.new(cx, b.y2 - 0.15, 8.2), th.trim, Enum.Material.Neon)
		block(Vector3.new(w * 0.6, 10, 12), Vector3.new(cx, b.y1 - 4.8, 0), th.main)
		block(Vector3.new(w * 0.6, 0.3, 0.3), Vector3.new(cx, b.y1 - 0.4, 6.2), th.trim, Enum.Material.Neon)
	end
	for _, p in s.platforms do
		local w, cx = p.x2 - p.x1, (p.x1 + p.x2) / 2
		block(Vector3.new(w, 0.8, 10), Vector3.new(cx, p.y - 0.4, 0), th.top)
		block(Vector3.new(w, 0.25, 0.25), Vector3.new(cx, p.y - 0.12, 5.1), th.trim, Enum.Material.Neon)
	end
	-- flat backdrop hides the Roblox sky; floating specks give depth
	block(Vector3.new(900, 600, 1), Vector3.new(0, 20, -160), th.sky, Enum.Material.Neon)
	local rng = Random.new(7)
	for _ = 1, 70 do
		local size = rng:NextNumber(0.4, 1.8)
		local pos = Vector3.new(rng:NextNumber(-260, 260), rng:NextNumber(-120, 180), rng:NextNumber(-150, -50))
		block(Vector3.one * size, pos, th.accent, Enum.Material.Neon)
	end
	folder.Parent = workspace
end

local function setStage(name)
	stageName, stage = name, Stages[name]
	buildStage(name)
	for _, r in fighters do
		r.percent, r.combo, r.stunUntil = 0, 0, 0
		if r.sim then
			Fighter.respawn(r.sim, stage)
		end
	end
	ReplicatedStorage:SetAttribute("Stage", name) -- clients respawn on this
end

local function makeModel(id, desc, slot, displayName)
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = id
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
		elseif d:IsA("Animator") or ((d.Name == "Animate" or d.Name == "Health") and d:IsA("LuaSourceContainer")) then
			d:Destroy() -- poses are driven by client Visuals instead
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	model.HumanoidRootPart.Anchored = true
	model:SetAttribute("Slot", slot)
	model:SetAttribute("DisplayName", displayName)
	model:PivotTo(CFrame.new(0, 10, 0))
	model.Parent = fightersFolder
	return model
end

local function newRecord(id, slot, model)
	return {
		id = id, slot = slot, model = model,
		x = 0, y = 10, f = 1, s = "air", m = "", mf = 0, i = false, sh = false,
		percent = 0, combo = 0, comboDmg = 0, comboBy = nil, stunUntil = 0,
		hitKeys = {}, hitSeq = -1, lastKo = 0,
	}
end

local function freeSlot()
	local used = { [DUMMY_SLOT] = true }
	for _, r in fighters do
		used[r.slot] = true
	end
	local slot = 1
	while used[slot] do
		slot += 1
	end
	return slot
end

local function onPlayer(plr)
	local id = tostring(plr.UserId)
	local ok, desc = pcall(Players.GetHumanoidDescriptionFromUserId, Players, math.max(plr.UserId, 1))
	if not plr.Parent or fighters[id] then
		return
	end
	local slot = freeSlot()
	local model = makeModel(id, ok and desc or Instance.new("HumanoidDescription"), slot, plr.DisplayName)
	local r = newRecord(id, slot, model)
	r.player = plr
	fighters[id] = r
	plr.Character = model
end

Players.PlayerAdded:Connect(onPlayer)
for _, plr in Players:GetPlayers() do
	task.spawn(onPlayer, plr)
end
Players.PlayerRemoving:Connect(function(plr)
	local r = fighters[tostring(plr.UserId)]
	if r then
		r.model:Destroy()
		fighters[r.id] = nil
	end
end)

StateEv.OnServerEvent:Connect(function(plr, st)
	local r = fighters[tostring(plr.UserId)]
	if not r or type(st) ~= "table" then
		return
	end
	local x, y = st.x, st.y
	if type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then
		return
	end
	r.x, r.y = math.clamp(x, -1000, 1000), math.clamp(y, -1000, 1000)
	r.f = st.f == -1 and -1 or 1
	r.s = type(st.s) == "string" and st.s:sub(1, 12) or "air"
	r.m = (type(st.m) == "string" and Moves[st.m]) and st.m or ""
	r.mf = type(st.mf) == "number" and math.clamp(st.mf, 0, 999) or 0
	r.i = st.i == true
	r.sh = r.s == "shield"
end)

local function resolveHit(att, tgt, hb)
	if hb.grab then -- grabs go through shields
		if tgt.player then
			HitEv:FireClient(tgt.player, "grab", att.id)
		else
			Fighter.applyGrab(tgt.sim)
			tgt.grabbedBy = att.id
		end
		return
	end
	local hitlag = Fighter.hitlag(hb.dmg)
	if tgt.sh then
		if tgt.player then
			HitEv:FireClient(tgt.player, "shield", hb.dmg, att.f)
		else
			Fighter.applyShieldHit(tgt.sim, hb.dmg, att.f)
		end
		FxEv:FireAllClients("shield", tgt.id, att.id, tgt.x, tgt.y, 0, 0, 0, tgt.percent)
		return
	end
	tgt.percent = math.min(tgt.percent + hb.dmg, 999)
	local kb = Fighter.knockback(tgt.percent, hb.dmg, hb.bkb, hb.kbg)
	local angle = Fighter.launchAngle(hb.angle, att.f)
	local now = os.clock()
	local comboing = now < tgt.stunUntil and tgt.comboBy == att.id
	tgt.combo = comboing and tgt.combo + 1 or 1
	tgt.comboDmg = (comboing and tgt.comboDmg or 0) + hb.dmg
	tgt.comboBy = att.id
	tgt.stunUntil = now + (Fighter.hitstun(kb) + hitlag) / 60 + COMBO_GRACE
	if tgt.player then
		HitEv:FireClient(tgt.player, "hit", kb, angle, hitlag)
	else
		Fighter.applyHit(tgt.sim, kb, angle, hitlag, 0, 0)
	end
	FxEv:FireAllClients("hit", tgt.id, att.id, tgt.x, tgt.y, kb, tgt.combo, tgt.comboDmg, tgt.percent)
end

HitEv.OnServerEvent:Connect(function(plr, targetId, moveName, idx, seq)
	local att = fighters[tostring(plr.UserId)]
	local tgt = type(targetId) == "string" and fighters[targetId]
	if not att or not tgt or tgt == att or type(idx) ~= "number" or type(seq) ~= "number" then
		return
	end
	local m = type(moveName) == "string" and Moves[moveName]
	local hb = m and m.hitboxes[idx]
	if not hb or att.s == "dead" or tgt.s == "dead" or tgt.i then
		return
	end
	if att.hitSeq ~= seq then
		att.hitSeq, att.hitKeys = seq, {}
	end
	local key = idx .. ":" .. targetId
	if att.hitKeys[key] then
		return
	end
	-- shortcut: trusts the claimed move and only checks reach; track attacker moves server-side if exploiters appear
	local reach = math.sqrt(hb.x ^ 2 + hb.y ^ 2) + hb.r + Fighter.C.H + REACH_SLACK
	local dx, dy = tgt.x - att.x, tgt.y - att.y
	if dx * dx + dy * dy > reach * reach then
		return
	end
	att.hitKeys[key] = true
	resolveHit(att, tgt, hb)
end)

local function ko(r, x, y)
	FxEv:FireAllClients("ko", r.id, r.comboBy or "", x, y, 0, 0, 0, 0)
	r.percent, r.combo, r.comboDmg, r.comboBy, r.stunUntil = 0, 0, 0, nil, 0
end

KoEv.OnServerEvent:Connect(function(plr, x, y)
	local r = fighters[tostring(plr.UserId)]
	if not r or os.clock() - r.lastKo < 0.5 then
		return
	end
	r.lastKo = os.clock()
	if type(x) ~= "number" or type(y) ~= "number" then
		x, y = r.x, r.y
	end
	ko(r, x, y)
end)

local lastReset = 0
ResetEv.OnServerEvent:Connect(function()
	local d = fighters.dummy
	if os.clock() - lastReset < 0.5 then
		return
	end
	lastReset = os.clock()
	d.percent, d.combo, d.comboDmg, d.comboBy, d.stunUntil = 0, 0, 0, nil, 0
	Fighter.respawn(d.sim, stage)
end)

local lastSwitch = 0
StageEv.OnServerEvent:Connect(function()
	if os.clock() - lastSwitch < 2 then
		return
	end
	lastSwitch = os.clock()
	setStage(stageName == "Arena" and "Void" or "Arena")
end)

-- Training dummy: same simulation, stepped here with no input.
do
	local desc = Instance.new("HumanoidDescription")
	local tan = Color3.fromRGB(225, 165, 95)
	desc.HeadColor, desc.TorsoColor, desc.LeftArmColor, desc.RightArmColor = tan, tan, tan, tan
	desc.LeftLegColor, desc.RightLegColor = tan, tan
	local r = newRecord("dummy", DUMMY_SLOT, makeModel("dummy", desc, DUMMY_SLOT, "Training Dummy"))
	r.sim = Fighter.new(DUMMY_SLOT)
	fighters.dummy = r
end

setStage("Arena")

local function syncSim(r)
	local s = r.sim
	r.x, r.y, r.f, r.s, r.m, r.mf = s.x, s.y, s.facing, s.state, s.move or "", s.mframe
	r.i, r.sh = s.intangible > 0, s.state == "shield"
end

-- shortcut: snapshots go out unreliable and must stay under ~900 bytes, roughly 8 fighters; split it for bigger servers
local acc, frame = 0, 0
RunService.Heartbeat:Connect(function(dt)
	acc = math.min(acc + dt, 0.25)
	while acc >= 1 / 60 do
		acc -= 1 / 60
		frame += 1
		for _, r in fighters do
			if r.sim then
				local g = r.sim.state == "grabbed" and fighters[r.grabbedBy]
				if g then
					Fighter.holdAt(r.sim, g.x, g.y, g.f)
				end
				local x, y = r.sim.x, r.sim.y
				if Fighter.step(r.sim, IDLE, stage) == "ko" then
					ko(r, x, y)
				end
				syncSim(r)
			end
		end
		local list = {}
		for id, r in fighters do
			table.insert(list, { id, r.x, r.y, r.f, r.s, r.m, r.mf, r.percent, r.i })
		end
		SnapEv:FireAllClients(frame, list)
	end
end)
