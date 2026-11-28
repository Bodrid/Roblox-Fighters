-- Stage geometry in studs (y = 0 is the main floor). Solids block from every side and have grabbable
-- ledges on their top corners; platforms are one-way and can be dropped through.
local Stages = {
	-- Flat, no platforms (Final Destination-style)
	Void = {
		displayName = "The Void",
		solids = { { x1 = -45, y1 = -12, x2 = 45, y2 = 0 } },
		platforms = {},
		blast = { x1 = -115, y1 = -65, x2 = 115, y2 = 95 },
		camera = { x1 = -70, y1 = -15, x2 = 70, y2 = 45 },
		spawns = { { x = -18, y = 12 }, { x = 18, y = 12 }, { x = -6, y = 12 }, { x = 6, y = 12 } },
		theme = {
			main = Color3.fromRGB(28, 24, 48),
			top = Color3.fromRGB(72, 62, 125),
			trim = Color3.fromRGB(170, 90, 255),
			sky = Color3.fromRGB(12, 8, 28),
			accent = Color3.fromRGB(140, 110, 255),
		},
	},
	-- Main stage plus three soft platforms (Battlefield-style)
	Arena = {
		displayName = "Sky Arena",
		solids = { { x1 = -36, y1 = -9, x2 = 36, y2 = 0 } },
		platforms = {
			{ x1 = -27, x2 = -11, y = 9 },
			{ x1 = 11, x2 = 27, y = 9 },
			{ x1 = -8, x2 = 8, y = 18 },
		},
		blast = { x1 = -105, y1 = -60, x2 = 105, y2 = 90 },
		camera = { x1 = -60, y1 = -15, x2 = 60, y2 = 45 },
		spawns = { { x = -19, y = 14 }, { x = 19, y = 14 }, { x = 0, y = 24 }, { x = -4, y = 6 } },
		theme = {
			main = Color3.fromRGB(70, 72, 84),
			top = Color3.fromRGB(150, 158, 170),
			trim = Color3.fromRGB(60, 220, 255),
			sky = Color3.fromRGB(70, 40, 75),
			accent = Color3.fromRGB(255, 190, 140),
		},
	},
}

for _, stage in Stages do
	stage.ledges = {}
	for _, s in stage.solids do
		-- side = which way the hanging fighter sits relative to the corner
		table.insert(stage.ledges, { x = s.x1, y = s.y2, side = -1 })
		table.insert(stage.ledges, { x = s.x2, y = s.y2, side = 1 })
	end
end

return Stages
