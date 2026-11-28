-- Frame data at 60Hz. Hitbox x/y are studs from the feet (x = forward), angle is degrees (0 = forward,
-- 90 = up, negative = spike). bkb/kbg are Smash-style base/growth knockback. Light moves get low growth
-- and an early cancel (`iasa`) so they chain into each other.
-- A hitbox entry hits a target at most once per use; separate entries with separate windows = multi-hit.
-- pose: the strike pose, Motor6D name -> {x, y, z} degrees (x swings a limb forward, z outward), drop = body sink
-- in studs; joints left out keep the stance. spin: radians per frame of twirl during active frames.
return {
	-- Ground lights (Attack)
	jab = {
		frames = 16, iasa = 9,
		pose = { drop = 0.2, Waist = { -5, 35, 0 }, RightShoulder = { 95, 0, 0 }, RightElbow = { 5, 0, 0 }, LeftShoulder = { 40, 0, -10 }, LeftElbow = { 90, 0, 0 }, RightHip = { -10, 0, 0 }, LeftHip = { 30, 0, 0 }, LeftKnee = { -30, 0, 0 } },
		hitboxes = { { start = 3, stop = 4, x = 2.4, y = 3.2, r = 1.5, dmg = 3, angle = 70, bkb = 14, kbg = 30 } },
	},
	ftilt = {
		frames = 26, iasa = 22,
		pose = { Root = { 10, 0, 0 }, Waist = { 15, 0, 0 }, RightHip = { 95, 0, 0 }, RightKnee = { 0, 0, 0 }, LeftHip = { -10, 0, 0 }, LeftKnee = { -25, 0, 0 }, RightShoulder = { -30, 0, 15 }, LeftShoulder = { 40, 0, -30 } },
		hitboxes = { { start = 6, stop = 8, x = 3, y = 2.4, r = 1.6, dmg = 8, angle = 38, bkb = 22, kbg = 70 } },
	},
	utilt = {
		frames = 24, iasa = 20,
		pose = { Waist = { 25, -20, 0 }, RightShoulder = { 175, 0, 10 }, RightElbow = { 10, 0, 0 }, LeftShoulder = { -30, 0, -10 }, RightHip = { 10, 0, 0 }, LeftHip = { -10, 0, 0 } },
		hitboxes = { { start = 5, stop = 10, x = 0.8, y = 5.2, r = 2, dmg = 7, angle = 90, bkb = 30, kbg = 60 } },
	},
	dtilt = {
		frames = 20, iasa = 15,
		pose = { drop = 1, Waist = { -30, 0, 0 }, RightHip = { 85, 0, 0 }, RightKnee = { -10, 0, 0 }, LeftHip = { 40, 0, 0 }, LeftKnee = { -110, 0, 0 }, RightShoulder = { 40, 0, 15 }, LeftShoulder = { 30, 0, -15 } },
		hitboxes = { { start = 5, stop = 7, x = 2.8, y = 0.6, r = 1.5, dmg = 6, angle = 80, bkb = 25, kbg = 45 } },
	},

	-- Smash attacks (Heavy)
	fsmash = {
		frames = 44,
		pose = { drop = 0.6, Root = { -15, 0, 0 }, Waist = { -30, 25, 0 }, RightShoulder = { 95, 0, 0 }, LeftShoulder = { 90, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 }, LeftHip = { 60, 0, 0 }, LeftKnee = { -60, 0, 0 }, RightHip = { -35, 0, 0 }, RightKnee = { 0, 0, 0 } },
		hitboxes = { { start = 14, stop = 17, x = 3.4, y = 2.6, r = 2.2, dmg = 16, angle = 38, bkb = 32, kbg = 95 } },
	},
	usmash = {
		frames = 42,
		pose = { drop = -0.4, Root = { 15, 0, 0 }, Waist = { 25, 0, 0 }, RightShoulder = { 180, 0, 15 }, LeftShoulder = { 180, 0, -15 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 }, RightHip = { 10, 0, 0 }, LeftHip = { -10, 0, 0 }, RightKnee = { 0, 0, 0 }, LeftKnee = { 0, 0, 0 } },
		hitboxes = { { start = 11, stop = 16, x = 0.4, y = 6, r = 2.6, dmg = 15, angle = 88, bkb = 32, kbg = 92 } },
	},
	dsmash = {
		frames = 40,
		pose = { drop = 1.2, Waist = { 0, 0, 0 }, RightHip = { 90, 0, 0 }, LeftHip = { -80, 0, 0 }, RightKnee = { 0, 0, 0 }, LeftKnee = { 0, 0, 0 }, RightShoulder = { 0, 0, 80 }, LeftShoulder = { 0, 0, -80 } },
		hitboxes = {
			{ start = 9, stop = 11, x = 3, y = 0.8, r = 2, dmg = 14, angle = 25, bkb = 30, kbg = 90 },
			{ start = 15, stop = 17, x = -3, y = 0.8, r = 2, dmg = 14, angle = 155, bkb = 30, kbg = 90 },
		},
	},

	-- Aerials (Attack or Heavy in the air)
	nair = {
		frames = 36, landingLag = 8,
		pose = { RightHip = { 70, 0, 0 }, RightKnee = { 0, 0, 0 }, LeftHip = { -50, 0, 0 }, LeftKnee = { -20, 0, 0 }, RightShoulder = { 0, 0, 80 }, LeftShoulder = { 0, 0, -80 } },
		hitboxes = { { start = 4, stop = 20, x = 0, y = 2.5, r = 2.5, dmg = 8, angle = 45, bkb = 20, kbg = 65 } },
	},
	fair = {
		frames = 34, landingLag = 12,
		pose = { Root = { -20, 0, 0 }, Waist = { -30, 0, 0 }, RightShoulder = { 150, 0, 0 }, LeftShoulder = { 150, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 }, RightHip = { 20, 0, 0 }, RightKnee = { -60, 0, 0 } },
		hitboxes = { { start = 8, stop = 11, x = 2.8, y = 2.8, r = 1.8, dmg = 10, angle = 40, bkb = 22, kbg = 78 } },
	},
	bair = {
		frames = 30, landingLag = 10,
		pose = { Root = { -20, 0, 0 }, Waist = { -25, 0, 0 }, LeftHip = { -100, 0, 0 }, LeftKnee = { 0, 0, 0 }, RightHip = { 40, 0, 0 }, RightKnee = { -80, 0, 0 }, RightShoulder = { 20, 0, 40 }, LeftShoulder = { 20, 0, -40 } },
		hitboxes = { { start = 6, stop = 9, x = -2.9, y = 2.4, r = 1.8, dmg = 11, angle = 140, bkb = 25, kbg = 90 } },
	},
	uair = {
		frames = 28, landingLag = 8,
		pose = { Root = { 40, 0, 0 }, RightHip = { 170, 0, 0 }, RightKnee = { 0, 0, 0 }, LeftHip = { -20, 0, 0 }, RightShoulder = { -30, 0, 40 }, LeftShoulder = { -30, 0, -40 } },
		hitboxes = { { start = 5, stop = 9, x = 0.3, y = 5.6, r = 2, dmg = 7, angle = 85, bkb = 30, kbg = 55 } },
	},
	dair = {
		frames = 40, landingLag = 16,
		pose = { Waist = { -20, 0, 0 }, RightHip = { -10, 0, 0 }, RightKnee = { 0, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -90, 0, 0 }, RightShoulder = { 0, 0, 60 }, LeftShoulder = { 0, 0, -60 } },
		hitboxes = { { start = 14, stop = 17, x = 0.2, y = -0.4, r = 1.8, dmg = 12, angle = -80, bkb = 20, kbg = 70 } },
	},

	-- Grab (shield + attack on the ground). A grab hitbox holds the target instead of hitting it.
	grab = {
		frames = 30,
		pose = { drop = 0.4, Waist = { -20, 0, 0 }, RightShoulder = { 90, 0, 10 }, LeftShoulder = { 90, 0, -10 }, RightElbow = { 20, 0, 0 }, LeftElbow = { 20, 0, 0 }, LeftHip = { 40, 0, 0 }, LeftKnee = { -40, 0, 0 } },
		hitboxes = { { start = 6, stop = 8, x = 2.2, y = 2.6, r = 1.6, dmg = 0, grab = true } },
	},
	-- Throws (direction or attack while holding). `throw` moves only hit the held fighter; the big hitbox
	-- sits on them at Fighter.C.GRAB_DIST. Up/down throws are low-growth combo starters.
	fthrow = {
		frames = 24, throw = true,
		pose = { Root = { -10, 0, 0 }, Waist = { -25, 40, 0 }, RightShoulder = { 100, 0, 0 }, LeftShoulder = { 100, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 } },
		hitboxes = { { start = 8, stop = 9, x = 2.4, y = 2.5, r = 3, dmg = 8, angle = 40, bkb = 50, kbg = 55 } },
	},
	bthrow = {
		frames = 30, throw = true,
		pose = { Root = { 0, 180, 0 }, Waist = { -15, 0, 0 }, RightShoulder = { 100, 0, 0 }, LeftShoulder = { 100, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 } },
		hitboxes = { { start = 12, stop = 13, x = 2.4, y = 2.5, r = 3, dmg = 10, angle = 140, bkb = 55, kbg = 65 } },
	},
	uthrow = {
		frames = 28, throw = true,
		pose = { drop = -0.2, Waist = { 25, 0, 0 }, RightShoulder = { 180, 0, 10 }, LeftShoulder = { 180, 0, -10 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 } },
		hitboxes = { { start = 10, stop = 11, x = 2.4, y = 2.5, r = 3, dmg = 6, angle = 90, bkb = 55, kbg = 40 } },
	},
	dthrow = {
		frames = 26, throw = true,
		pose = { drop = 0.6, Waist = { -50, 0, 0 }, RightShoulder = { 70, 0, 0 }, LeftShoulder = { 70, 0, 0 }, LeftHip = { 40, 0, 0 }, LeftKnee = { -60, 0, 0 } },
		hitboxes = { { start = 10, stop = 11, x = 2.4, y = 1, r = 3, dmg = 5, angle = 75, bkb = 40, kbg = 35 } },
	},

	-- Specials. impulse: velocity set on `frame` (steer = x follows the stick, lift = also leaves the ground,
	-- once = only once per airtime).
	nspecial = {
		frames = 40,
		pose = { drop = 0.5, Waist = { -20, 0, 0 }, RightShoulder = { 90, 0, 10 }, LeftShoulder = { 90, 0, -10 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -50, 0, 0 }, RightHip = { -30, 0, 0 } },
		hitboxes = { { start = 14, stop = 17, x = 3.6, y = 2.8, r = 2.4, dmg = 13, angle = 40, bkb = 40, kbg = 82 } },
	},
	sspecial = {
		frames = 40,
		impulse = { frame = 6, vx = 1.1, vy = 0.2, once = true },
		pose = { Root = { -75, 0, 0 }, RightShoulder = { 175, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { -20, 0, -10 }, RightHip = { -20, 0, 0 }, LeftHip = { 20, 0, 0 }, RightKnee = { 0, 0, 0 } },
		hitboxes = { { start = 7, stop = 14, x = 1.8, y = 2.6, r = 1.8, dmg = 9, angle = 30, bkb = 30, kbg = 60 } },
	},
	uspecial = {
		frames = 34, landingLag = 14, helpless = true, spin = 0.7,
		impulse = { frame = 3, vx = 0.35, vy = 1.45, steer = true, lift = true },
		pose = { RightShoulder = { 180, 0, 10 }, LeftShoulder = { 180, 0, -10 }, RightElbow = { 0, 0, 0 }, LeftElbow = { 0, 0, 0 }, RightHip = { 40, 0, 0 }, RightKnee = { -60, 0, 0 }, LeftHip = { -10, 0, 0 } },
		hitboxes = { { start = 3, stop = 12, x = 0.5, y = 4, r = 2.2, dmg = 8, angle = 85, bkb = 40, kbg = 55 } },
	},
	dspecial = {
		frames = 34, landingLag = 14,
		impulse = { frame = 8, vx = 0, vy = -1.4 },
		pose = { Waist = { 10, 0, 0 }, RightShoulder = { 170, 0, 10 }, LeftShoulder = { 170, 0, -10 }, RightHip = { 0, 0, 0 }, LeftHip = { 0, 0, 0 }, RightKnee = { 0, 0, 0 }, LeftKnee = { 0, 0, 0 } },
		hitboxes = { { start = 8, stop = 20, x = 0.3, y = 0, r = 1.8, dmg = 10, angle = -75, bkb = 35, kbg = 60 } },
	},
}
