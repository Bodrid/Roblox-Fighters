-- Fighting-game HUD: damage cards along the bottom, combo counter, stage switch and controls.
local Players = game:GetService("Players")

local Hud = {}

local gui = Instance.new("ScreenGui")
gui.Name = "FighterHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.2
	l.Font = Enum.Font.LuckiestGuy
	for k, v in props do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local bar = Instance.new("Frame")
bar.BackgroundTransparency = 1
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -16)
bar.Size = UDim2.new(1, -32, 0, 90)
bar.Parent = gui
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 14)
layout.Parent = bar

local combo = label(gui, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70),
	Size = UDim2.new(0, 400, 0, 60), TextSize = 52, Visible = false })
local comboSub = label(combo, { Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 30), TextSize = 28 })
local comboUntil = 0

local stageBtn = Instance.new("TextButton")
stageBtn.AnchorPoint = Vector2.new(1, 0)
stageBtn.Position = UDim2.new(1, -16, 0, 16)
stageBtn.Size = UDim2.new(0, 230, 0, 40)
stageBtn.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
stageBtn.BackgroundTransparency = 0.2
stageBtn.TextColor3 = Color3.new(1, 1, 1)
stageBtn.Font = Enum.Font.GothamBold
stageBtn.TextSize = 16
stageBtn.Parent = gui
Instance.new("UICorner").Parent = stageBtn

-- Controls panel on the left side (H toggles it)
local CONTROLS = {
	"<b>MOVEMENT</b>",
	"<b>A / D</b>  run      <b>W / S</b>  aim up / down",
	"<b>Space</b>  jump (tap = short hop, hold = full hop)",
	"<b>Space</b> in the air  double jump",
	"<b>tap S</b> in the air  fast fall",
	"<b>tap S</b> on a platform  drop through",
	"",
	"<b>ATTACKS</b>  (hold a direction while pressing)",
	"<b>J</b>  jab    <b>A/D+J</b>  forward tilt",
	"<b>W+J</b>  up tilt    <b>S+J</b>  down tilt",
	"<b>J</b> in the air  neutral / forward / back / up / down air",
	"<b>L</b> + direction  forward / up / down smash",
	"<b>K</b>  palm blast    <b>A/D+K</b>  dash punch",
	"<b>W+K</b>  rising recovery (then helpless)",
	"<b>S+K</b>  meteor stomp (spikes in the air)",
	"",
	"<b>DEFENSE</b>",
	"<b>Shift</b>  shield (ground) / air dodge + direction",
	"<b>Shift+S</b>  spot dodge    <b>Shift+A/D</b>  roll",
	"<b>Shift+J</b>  grab, then <b>A/D/W/S</b> or <b>J</b> to throw",
	"",
	"<b>LEDGE</b>  hang automatically when falling past it",
	"<b>Space</b>  ledge jump  <b>W</b> / toward  get up  <b>S</b> / away  drop",
	"",
	"<b>TECH</b>",
	"Angled air dodge into the floor  wavedash",
	"<b>Shift</b> just before landing an aerial  L-cancel",
	"Hold a direction when hit  DI (bend your launch)",
	"",
	"<b>TRAINING</b>",
	"<b>R</b>  reset dummy    <b>M</b>  switch stage    <b>H</b>  hide",
	"",
	"<b>GAMEPAD</b>  stick move, A/Y jump, X attack, B special,",
	"right stick smash/aerial, bumpers/triggers shield",
}
local controls = Instance.new("Frame")
controls.AnchorPoint = Vector2.new(0, 0.5)
controls.Position = UDim2.new(0, 16, 0.5, 0)
controls.Size = UDim2.new(0, 360, 0, #CONTROLS * 15 + 24)
controls.BackgroundColor3 = Color3.fromRGB(12, 12, 20)
controls.BackgroundTransparency = 0.3
controls.Parent = gui
Instance.new("UICorner").Parent = controls
label(controls, {
	Position = UDim2.new(0, 12, 0, 12), Size = UDim2.new(1, -24, 1, -24), Font = Enum.Font.Gotham, TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextStrokeTransparency = 1,
	RichText = true, LineHeight = 1.05, Text = table.concat(CONTROLS, "\n"),
})

function Hud.toggleControls()
	controls.Visible = not controls.Visible
end

local cards = {}

local function newCard(id)
	local f = Instance.new("Frame")
	f.Size = UDim2.new(0, 170, 0, 84)
	f.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
	Instance.new("UICorner").Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = f
	local name = label(f, { Position = UDim2.new(0, 10, 0, 4), Size = UDim2.new(1, -20, 0, 20), Font = Enum.Font.GothamBold,
		TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local pct = label(f, { Position = UDim2.new(0, 10, 0, 22), Size = UDim2.new(1, -20, 0, 58), TextSize = 50,
		TextXAlignment = Enum.TextXAlignment.Right })
	f.Parent = bar
	local c = { frame = f, stroke = stroke, name = name, pct = pct }
	cards[id] = c
	return c
end

local WHITE, RED, DARK = Color3.new(1, 1, 1), Color3.fromRGB(255, 60, 40), Color3.fromRGB(130, 0, 0)
local function pctColor(p)
	return p < 100 and WHITE:Lerp(RED, p / 100) or RED:Lerp(DARK, math.min((p - 100) / 100, 1))
end

-- list: {{id, name, percent, color, slot, dead}}
function Hud.update(list)
	local seen = {}
	for _, r in list do
		seen[r.id] = true
		local c = cards[r.id] or newCard(r.id)
		c.frame.LayoutOrder = r.slot
		c.frame.BackgroundTransparency = r.dead and 0.7 or 0.25
		c.stroke.Color = r.color
		c.name.Text = r.name
		c.pct.Text = math.floor(r.percent) .. "%"
		c.pct.TextColor3 = pctColor(r.percent)
	end
	for id, c in cards do
		if not seen[id] then
			c.frame:Destroy()
			cards[id] = nil
		end
	end
	combo.Visible = os.clock() < comboUntil
end

function Hud.combo(hits, dmg, color)
	combo.Text = hits .. " HIT COMBO!"
	combo.TextColor3 = color
	comboSub.Text = math.floor(dmg) .. "% damage"
	comboUntil = os.clock() + 1.5
end

Hud.stageButton = stageBtn

function Hud.setStage(displayName)
	stageBtn.Text = "Stage: " .. displayName .. "  [M]"
end

return Hud
