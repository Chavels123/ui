-- MacUI | https://github.com/Ngducok/MacUI-luau
local nodes = { [""] = { Name = "MacUI" } }
for _, path in { "Components", "Core", "Data", "Overlays", "Window", "Components/AnimatedImage", "Components/AutoPlayFeature", "Components/Button", "Components/ButtonRow", "Components/Card", "Components/ColorPicker", "Components/Control", "Components/Display", "Components/Dropdown", "Components/Input", "Components/Keybind", "Components/Primitives", "Components/PrioritySelector", "Components/Segmented", "Components/Slider", "Components/Stepper", "Components/Toggle", "Components/UpdateLog", "Core/Animations", "Core/Blur", "Core/Cleanup", "Core/Factory", "Core/Icons", "Core/Input", "Core/Interact", "Core/Registry", "Core/Shadow", "Core/Store", "Core/Theme", "Core/Util", "Data/UpdateLogs", "Overlays/CommandPalette", "Overlays/Dialog", "Overlays/DynamicIsland", "Overlays/Notifications", "Overlays/Tasks", "Overlays/LayoutEditor", "Overlays/PopupManager", "Window/Account", "Window/DragResize", "Components/ConfigManager", "Components/Log", "Components/Table", "Components/ThemeManager", "Core/Sound", "Overlays/Backdrop", "Overlays/Gate", "Overlays/Intro", "Window/Home", "Window/MobileLauncher", "Window/Page", "Window/Section", "Window/Sidebar", "Window/Window", "Components/AutoPlayFeature/StepStore", "Components/AutoPlayFeature/UnitCatalogStore" } do
    local parent, name = string.match(path, "^(.*)/([^/]+)$")
    if not name then parent, name = "", path end
    local node = { Name = name, Parent = nodes[parent] }
    nodes[path] = node
    node.Parent[name] = node
end
local loaders, cache, loading = {}, {}, {}

-- Components/AnimatedImage
loaders[nodes["Components/AnimatedImage"]] = function(script, require)
local RunService = game:GetService("RunService")

local Factory = require(script.Parent.Parent.Core.Factory)
local Animations = require(script.Parent.Parent.Core.Animations)

local AnimatedImage = {}
AnimatedImage.__index = AnimatedImage

local active = {}
local heartbeat
local clock = 0

local function onScreen(inst: GuiObject): boolean
	local node: Instance? = inst
	while node and not node:IsA("LayerCollector") do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		end
		node = node.Parent
	end
	return node ~= nil and (node :: any).Enabled ~= false
end

local function step(dt: number)
	clock += dt
	for anim in active do
		if clock < anim.nextCheck then
			continue
		end
		anim.nextCheck = clock + 1 / anim.fps
		if anim.paused or Animations.reducedMotion or not onScreen(anim.Instance) then
			continue
		end
		anim:_advance()
	end
end

local function track(anim)
	active[anim] = true
	if not heartbeat then
		heartbeat = RunService.Heartbeat:Connect(step)
	end
end

local function untrack(anim)
	active[anim] = nil
	if heartbeat and next(active) == nil then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

export type Options = {
	Image: string,
	FrameSize: Vector2,
	Columns: number,
	Frames: number,
	FPS: number?,
	Loop: boolean?,
	Autoplay: boolean?,
	Speed: number?,
	Size: UDim2?,
}

function AnimatedImage.new(options: Options)
	assert(options.Image, "AnimatedImage needs Image")
	assert(options.FrameSize and options.Columns and options.Frames, "AnimatedImage needs FrameSize, Columns and Frames")

	local self = setmetatable({
		frame = 0,
		frames = options.Frames,
		columns = options.Columns,
		frameSize = options.FrameSize,
		baseFps = options.FPS or 12,
		speed = options.Speed or 1,
		loop = options.Loop ~= false,
		paused = options.Autoplay == false,
		nextCheck = 0,
	}, AnimatedImage)
	self.fps = math.max(1, self.baseFps * self.speed)

	self.Instance = Factory.new("ImageLabel", {
		Size = options.Size or UDim2.fromOffset(options.FrameSize.X, options.FrameSize.Y),
		BackgroundTransparency = 1,
		Image = options.Image,
		ImageRectSize = options.FrameSize,
		ScaleType = Enum.ScaleType.Fit,
	})
	self:_render()
	track(self)
	return self
end

function AnimatedImage:_render()
	local col = self.frame % self.columns
	local row = self.frame // self.columns
	self.Instance.ImageRectOffset = Vector2.new(col * self.frameSize.X, row * self.frameSize.Y)
end

function AnimatedImage:_advance()
	local nextFrame = self.frame + 1
	if nextFrame >= self.frames then
		if not self.loop then
			self.paused = true
			return
		end
		nextFrame = 0
	end
	self.frame = nextFrame
	self:_render()
end

function AnimatedImage:Play()
	if not self.loop and self.frame >= self.frames - 1 then
		self.frame = 0
		self:_render()
	end
	self.paused = false
end

function AnimatedImage:Pause()
	self.paused = true
end

function AnimatedImage:SetFrame(index: number)
	self.frame = math.clamp(index, 0, self.frames - 1)
	self:_render()
end

function AnimatedImage:SetSpeed(speed: number)
	self.speed = speed
	self.fps = math.max(1, self.baseFps * speed)
end

function AnimatedImage:IsPlaying(): boolean
	return not self.paused
end

function AnimatedImage:Destroy()
	untrack(self)
	self.Instance:Destroy()
end

function AnimatedImage.activeCount(): number
	local count = 0
	for _ in active do
		count += 1
	end
	return count
end

return AnimatedImage

end

-- Components/AutoPlayFeature/StepStore
loaders[nodes["Components/AutoPlayFeature/StepStore"]] = function(script, require)
local Steps = {}
Steps.__index = Steps

local function text(value, name)
	assert(type(value) == "string" and value:match("%S"), `{name} must be a non-empty string`)
	return value
end

local function number(value, name, minimum, integer)
	assert(type(value) == "number" and value >= minimum and value < math.huge and (not integer or value % 1 == 0), `{name} is invalid`)
	return value
end

local function normalize(step)
	assert(type(step) == "table", "Step must be a table")
	assert(step.Action == "Place" or step.Action == "Upgrade", "Action must be Place or Upgrade")
	assert(step.Enabled == nil or type(step.Enabled) == "boolean", "Enabled must be a boolean")
	local result = { StepId = text(step.StepId, "StepId"), UnitId = text(step.UnitId, "UnitId"),
		Action = step.Action, Enabled = step.Enabled ~= false,
		Delay = number(step.Delay or 0, "Delay", 0, false) }
	if step.Action == "Place" then result.Count = number(step.Count or 1, "Count", 1, true)
	else result.TargetLevel = number(step.TargetLevel or 1, "TargetLevel", 1, true) end
	for _, key in { "VariantId", "Condition", "TargetSlot" } do
		if step[key] ~= nil and step[key] ~= "" then result[key] = text(step[key], key) end
	end
	return result
end

function Steps.normalize(records)
	assert(type(records) == "table", "Steps must be an array")
	local result, seen = {}, {}
	for _, step in ipairs(records) do
		local copy = normalize(step)
		assert(not seen[copy.StepId], `Duplicate StepId: {copy.StepId}`)
		seen[copy.StepId] = true
		table.insert(result, copy)
	end
	for key in records do
		assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= #result, "Steps must be a dense array")
	end
	return result
end

function Steps.new(records)
	local self = setmetatable({ sequence = 0, used = {} }, Steps)
	self:SetSteps(records or {})
	return self
end

function Steps:GetSteps()
	local result = {}
	for _, step in self.records do table.insert(result, table.clone(step)) end
	return result
end

function Steps:Find(id)
	for i, step in self.records do
		if step.StepId == id then return table.clone(step), i end
	end
	return nil
end

function Steps:SetSteps(records)
	self.records = Steps.normalize(records)
	for _, step in self.records do self.used[step.StepId] = true end
	self.removed = nil
end

function Steps:Add(fields)
	assert(type(fields) == "table", "Step fields must be a table")
	local step = table.clone(fields)
	local id
	repeat self.sequence += 1; id = `step_{self.sequence}` until not self.used[id]
	step.StepId = id
	step = normalize(step)
	self.used[id] = true
	table.insert(self.records, step)
	return id
end

function Steps:Update(id, fields)
	local step, index = self:Find(id)
	assert(step, `Unknown StepId: {id}`)
	assert(type(fields) == "table", "Step fields must be a table")
	for key, value in fields do step[key] = value end
	step.StepId = id
	self.records[index] = normalize(step)
end

function Steps:Move(id, target)
	local step, index = self:Find(id)
	assert(step, `Unknown StepId: {id}`)
	number(target, "Target position", 1, true)
	assert(target <= #self.records, "Target position is outside queue")
	table.remove(self.records, index)
	table.insert(self.records, target, step)
end

function Steps:Remove(id)
	local step, index = self:Find(id)
	assert(step, `Unknown StepId: {id}`)
	table.remove(self.records, index)
	self.removed = { step = step, index = index }
end

function Steps:Undo()
	local removed = self.removed
	if not removed or self:Find(removed.step.StepId) then return false end
	table.insert(self.records, math.min(removed.index, #self.records + 1), removed.step)
	self.removed = nil
	return true
end

function Steps.normalizeState(value)
	assert(type(value) == "table" and type(value.Presets) == "table", "Auto Play state needs Steps and Presets")
	local result = { Steps = Steps.normalize(value.Steps), Presets = {} }
	for name, records in value.Presets do result.Presets[text(name, "Preset name")] = Steps.normalize(records) end
	return result
end

return Steps

end

-- Components/AutoPlayFeature/UnitCatalogStore
loaders[nodes["Components/AutoPlayFeature/UnitCatalogStore"]] = function(script, require)
local Catalog = {}
Catalog.__index = Catalog

local function text(value, name)
	assert(type(value) == "string" and value:match("%S"), `{name} must be a non-empty string`)
	return value
end

function Catalog.toImageUri(value)
	if type(value) == "number" then
		if value <= 0 or value % 1 ~= 0 or value > 9007199254740991 then return nil end
		value = string.format("%.0f", value)
	end
	if type(value) ~= "string" then return nil end
	local digits = value:match("^rbxassetid://(%d+)$") or value:match("^(%d+)$")
	return if digits and digits:match("[1-9]") then "rbxassetid://" .. digits else nil
end

function Catalog.new(records)
	assert(type(records) == "table", "UnitCatalog must be an array")
	local self = setmetatable({ units = {}, byId = {} }, Catalog)
	for i, record in ipairs(records) do
		assert(type(record) == "table", "Unit record must be a table")
		local id = text(record.UnitId, "UnitId")
		assert(not self.byId[id], `Duplicate UnitId: {id}`)
		local image = Catalog.toImageUri(record.ImageAssetId)
		if not image then warn(`[MacUI Auto Play] {id}: missing or invalid ImageAssetId`) end
		assert(record.Rarity == nil or type(record.Rarity) == "string", "Rarity must be a string")
		assert(record.MaxPlace == nil or type(record.MaxPlace) == "number" and record.MaxPlace > 0 and record.MaxPlace < math.huge and record.MaxPlace % 1 == 0, "MaxPlace must be a positive integer")
		assert(record.Variants == nil or type(record.Variants) == "table", "Variants must be an array")
		local unit = { UnitId = id, Name = text(record.Name, "Name"), ImageAssetId = image,
			Rarity = record.Rarity, MaxPlace = record.MaxPlace, Variants = {} }
		local seen = {}
		for _, variant in ipairs(record.Variants or {}) do
			assert(type(variant) == "table", "Variant must be a table")
			local variantId = text(variant.VariantId, "VariantId")
			assert(not seen[variantId], `Duplicate VariantId: {variantId}`)
			seen[variantId] = true
			local uri = Catalog.toImageUri(variant.ImageAssetId)
			if variant.ImageAssetId ~= nil and not uri then
				warn(`[MacUI Auto Play] {id}/{variantId}: invalid ImageAssetId; using base image`)
			end
			table.insert(unit.Variants, table.freeze({ VariantId = variantId,
				Name = text(variant.Name or variantId, "Variant name"), ImageAssetId = uri }))
		end
		table.freeze(unit.Variants)
		self.units[i], self.byId[id] = table.freeze(unit), unit
	end
	for key in records do
		assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= #self.units, "UnitCatalog must be a dense array")
	end
	return self
end

function Catalog:Get(id)
	return self.byId[id]
end

function Catalog:Search(query)
	query = string.lower(query or "")
	local result = {}
	for _, unit in self.units do
		if string.find(string.lower(`{unit.Name} {unit.Rarity or ""} {unit.UnitId}`), query, 1, true) then
			table.insert(result, unit)
		end
	end
	return result
end

function Catalog:Image(id, variantId)
	local unit = self:Get(id)
	if not unit then return nil end
	for _, variant in unit.Variants do
		if variant.VariantId == variantId then return variant.ImageAssetId or unit.ImageAssetId end
	end
	return unit.ImageAssetId
end

return Catalog

end

-- Components/AutoPlayFeature
loaders[nodes["Components/AutoPlayFeature"]] = function(script, require)
local Components = script.Parent
local Core = Components.Parent.Core
local Factory = require(Core.Factory)
local Theme = require(Core.Theme)
local Icons = require(Core.Icons)
local Animations = require(Core.Animations)
local Interact = require(Core.Interact)
local Cleanup = require(Core.Cleanup)
local Store = require(Core.Store)
local Util = require(Core.Util)
local PopupManager = require(Components.Parent.Overlays.PopupManager)
local Control = require(Components.Control)
local Dropdown = require(Components.Dropdown)
local Button = require(Components.Button)
local Display = require(Components.Display)
local Primitives = require(Components.Primitives)
local Catalog = require(script.UnitCatalogStore)
local Steps = require(script.StepStore)
local UserInputService = game:GetService("UserInputService")

local AutoPlay = Control.extend("AutoPlay")

local PAD = 12
local GAP = 12
local HEAD = 24
local LINE = 28
local ROW_GAP = 6
local TOOLBAR = 30
local NOTICE = 20
local UNIT_ROW = 40
local STEP_ROW = 48
local STEPPER = 88
local OPTIONS = LINE * 2 + ROW_GAP
local LIST_TOP = PAD + HEAD + 8 + LINE + 8
local QUEUE_TOP = PAD + HEAD + 6
local HINT = 44
-- Around the composer's fields: top padding, then the gap, pinned Add row and bottom padding under them.
local DOCK_CHROME = PAD + 8 + LINE + PAD
-- The composer's field scroller is this much larger than its content, so focus outlines are not clipped,
-- and reaches this far into the pane's right padding, so its scroll bar stays off the fields.
local INSET = 2
local GUTTER = 6
-- The composer never takes the unit list below three rows.
local LIST_MIN = 3 * (UNIT_ROW + 2)
local EMPTY = 112
-- Queue row: where its text starts, and what the ↑ ↓ ⋯ cluster keeps free on the right.
local TEXT_X = 76
local ROW_RESERVE = 94
-- Tall enough for three unit rows above a composer with a variant picker.
local MIN_PANE = 372
local STACK_BELOW = 540
local STACK_DISPLAYED = 420
local MAX_AMOUNT = 99
local UNDO_AT = UDim2.new(1, -PAD + 4, 0, PAD - 2)
-- Queue node: its centre column, and the breathing room the rail leaves above and below each node.
local NODE_X = 6 + 8 + 11
local RAIL_GAP = 11 + 3

-- Rarity names games commonly use, to their theme colour. Unknown rarities stay neutral.
local RARITY = {
	common = "RarityCommon", uncommon = "RarityUncommon", rare = "RarityRare", epic = "RarityEpic",
	legendary = "RarityLegendary", mythic = "RarityMythic", mythical = "RarityMythic", secret = "RaritySecret",
}

local function rarityToken(rarity: string?): string?
	return if type(rarity) == "string" then RARITY[string.lower((string.gsub(rarity, "%s", "")))] else nil
end

-- Stepper ends sit on a filled control, so they only show a fill of their own while engaged.
local STEP_LOOKS = {
	Idle = { "ControlHover", 1 },
	Hover = { "ControlHover", 0 },
	Press = { "ControlPress", 0 },
	Disabled = { "ControlHover", 1 },
}

local function motion(animate, name)
	return if animate then Theme.Motion[name] or 0.2 else nil
end

local function text(parent, props)
	props.Parent = parent
	return Factory.text(props)
end

local function plural(count, noun)
	return if count == 1 then `1 {noun}` else `{count} {noun}s`
end

local function glyphTone(state, lit)
	return if state == "Disabled" then "TextDisabled" elseif lit or state ~= "Idle" then "TextPrimary" else "TextSecondary"
end

local function line(parent, name, order, height)
	return Factory.new("Frame", { Name = name, Size = UDim2.new(1, 0, 0, height or LINE),
		BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
end

-- One renderer for every unit surface: the supplied asset, or a neutral silhouette while missing or loading.
-- SetRarity(token) washes the plate in the rarity colour and rings it, the way games frame unit art.
local function thumbnail(parent, size, cleanup)
	local root = Factory.new("Frame", { Name = "Thumbnail", Size = UDim2.fromOffset(size, size),
		Parent = parent, Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("SM") })
	local wash = Factory.new("Frame", { Name = "RarityWash", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Parent = root, Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("SM") })
	-- Opaque: a translucent stroke doubles up where its rounded corners meet the edges and the corners glow.
	local ring = Factory.stroke("SurfaceActive")
	ring.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	ring.Enabled = false
	ring.Parent = root
	local fallback = Icons.create({ Icon = "person", Color = "TextMuted" }, math.round(size * 0.5), {
		Name = "Fallback", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = root })
	local image = Factory.new("ImageLabel", { Name = "UnitImage", Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Crop, Parent = root,
	}, { Factory.corner("SM") })
	local function loaded() fallback.Visible = image.Image == "" or not image.IsLoaded end
	cleanup:connect(image:GetPropertyChangedSignal("IsLoaded"), loaded)
	return {
		Instance = root,
		Set = function(_, uri) image.Image = uri or ""; loaded() end,
		SetRarity = function(_, token)
			ring.Enabled = token ~= nil
			wash.BackgroundTransparency = if token then 0.84 else 1
			if token then
				Theme.bind(ring, { Color = token })
				Theme.bind(wash, { BackgroundColor3 = token })
			end
		end,
		-- A step that is turned off: the art recedes along with its text.
		SetDimmed = function(_, dimmed)
			image.ImageTransparency = if dimmed then 0.55 else 0
		end,
	}
end

-- One line of unit metadata: the rarity in its own colour, then the placement limit, quiet.
local function metaLine(parent, position, size)
	return Factory.new("Frame", { Name = "Meta", Position = position, Size = size, BackgroundTransparency = 1,
		ClipsDescendants = true, Parent = parent }, { Factory.list(4, true) })
end

-- Refills a metaLine for this unit; returns whether the unit has anything to show there.
local function fillMeta(frame, unit)
	for _, child in frame:GetChildren() do
		if child:IsA("TextLabel") then child:Destroy() end
	end
	if unit.Rarity then
		text(frame, { Name = "Rarity", Text = unit.Rarity, Typography = "Description", Size = UDim2.fromOffset(0, 14),
			AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1,
			Theme = { TextColor3 = rarityToken(unit.Rarity) or "TextMuted" } })
	end
	if unit.MaxPlace then
		text(frame, { Name = "Limit", Text = if unit.Rarity then `· max {unit.MaxPlace}` else `max {unit.MaxPlace}`,
			Typography = "Description", Size = UDim2.fromOffset(0, 14), AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2, Theme = { TextColor3 = "TextMuted" } })
	end
	return unit.Rarity ~= nil or unit.MaxPlace ~= nil
end

local function summary(step)
	local parts = { if step.Action == "Place" then `Place ×{step.Count}` else `Upgrade → Lv {step.TargetLevel}` }
	if step.TargetSlot then table.insert(parts, `slot {step.TargetSlot}`) end
	if step.Delay > 0 then table.insert(parts, `after {step.Delay}s`) end
	if step.Condition then table.insert(parts, step.Condition) end
	return table.concat(parts, ", ")
end

-- The Input control's outline for the editor's own text fields: faint on hover, accent while typing, red while
-- the value is rejected. Returns a setter for that last state; focusing the field clears it.
local function outlined(box, field, cleanup)
	local stroke = Factory.stroke("Border", 1)
	stroke.Parent = box
	local hovered, focused, rejected = false, false, false
	local function paint()
		Theme.bind(stroke, { Color = if rejected then "Danger" elseif focused then "Accent" else "Border" })
		Animations.tween(stroke, { Transparency = if rejected or focused then 0.15 elseif hovered then 0.2 else 1 },
			Theme.Motion.Hover)
	end
	cleanup:connect(box.MouseEnter, function() hovered = true; paint() end)
	cleanup:connect(box.MouseLeave, function() hovered = false; paint() end)
	cleanup:connect(field.Focused, function() focused, rejected = true, false; paint() end)
	cleanup:connect(field.FocusLost, function() focused = false; paint() end)
	return function(invalid)
		rejected = invalid == true
		paint()
	end
end

-- Place / Upgrade on the shared segmented control, behind the methods the editors already call.
local function segmented(parent, onChange)
	local control = { value = "Place" }
	local inner = Primitives.segmented({ Name = "ActionChoice", Height = LINE, Value = "Place",
		Options = { { Id = "Place", Label = "Place" }, { Id = "Upgrade", Label = "Upgrade" } },
		OnChanged = function(value)
			control.value = value
			onChange(value)
		end })
	local track = inner.Instance
	track.Size, track.Parent = UDim2.new(1, -STEPPER - ROW_GAP, 0, LINE), parent
	Factory.new("UISizeConstraint", { MaxSize = Vector2.new(220, math.huge), Parent = track })
	-- A narrow pane leaves each segment about 55px; the shared 8px insets would truncate "Upgrade" there.
	for _, child in track:GetChildren() do
		local padding = child:FindFirstChildOfClass("UIPadding")
		if padding then padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 2), UDim.new(0, 2) end
	end
	control.Instance = track
	-- Shows a step's action without reporting a change.
	function control:Set(value)
		self.value = if value == "Upgrade" then "Upgrade" else "Place"
		inner.Set(self.value, true)
	end
	function control:SetValue(value)
		inner.Set(if value == "Upgrade" then "Upgrade" else "Place")
	end
	function control:GetValue() return self.value end
	return control
end

-- − value + ; shows ×n for Place and Lv n for Upgrade, accepts typed digits. The shared stepper only shows a
-- bare number, so this one stays local and copies its look: each end fades when the range runs out.
local function stepper(parent, cleanup, onChange)
	local root = Factory.new("Frame", { Name = "Amount", Size = UDim2.fromOffset(STEPPER, LINE), Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("MD") })
	local control = { Instance = root, value = 1, max = MAX_AMOUNT, prefix = "×", ends = {} }
	control.field = Factory.text({ ClassName = "TextBox", Name = "Value", Text = "×1", ClearTextOnFocus = false,
		Typography = "Section", TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None,
		Position = UDim2.fromOffset(LINE, 0), Size = UDim2.new(1, -LINE * 2, 1, 0), Parent = root })
	outlined(root, control.field, cleanup)
	function control:Set(value)
		local number = tonumber(value) or tonumber(string.match(tostring(value), "%d+")) or self.value
		self.value = math.clamp(math.floor(number), 1, self.max)
		self.field.Text = if self.prefix == "Lv" then `Lv {self.value}` else `×{self.value}`
		self.ends.Decrease.Interactable, self.ends.Increase.Interactable = self.value > 1, self.value < self.max
	end
	function control:SetPrefix(prefix)
		self.prefix = prefix
		self:Set(self.value)
	end
	local function change(value)
		local before = control.value
		control:Set(value)
		if control.value ~= before and onChange then onChange(control.value) end
	end
	for _, spec in { { "Decrease", "minus", -1, 0 }, { "Increase", "plus-small", 1, 1 } } do
		local button = Factory.button({ Name = spec[1], AnchorPoint = Vector2.new(spec[4], 0), Position = UDim2.fromScale(spec[4], 0),
			Size = UDim2.fromOffset(LINE, LINE), Parent = root, Theme = { BackgroundColor3 = "ControlHover" } }, { Factory.corner("MD") })
		local glyph = Icons.create({ Icon = spec[2], Color = "TextSecondary" }, 14, { AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Parent = button })
		Interact.fill(button, STEP_LOOKS, cleanup)
		Interact.watch(button, function(state, animate)
			Interact.recolor(glyph, { TextColor3 = glyphTone(state) }, if animate then Interact.duration(state) else nil)
		end, cleanup)
		control.ends[spec[1]] = button
		cleanup:connect(button.Activated, function() change(control.value + spec[3]) end)
	end
	cleanup:connect(control.field.FocusLost, function() change(control.field.Text) end)
	control:Set(1)
	return control
end

-- Inline labelled text field. Returns the TextBox and the setter for its rejected outline.
local function chip(parent, cleanup, name, prefix, placeholder, position, size)
	local box = Factory.new("Frame", { Name = name, Position = position, Size = size, Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("MD") })
	local inset = 10
	if prefix then
		text(box, { Text = prefix, Typography = "Hint", Position = UDim2.fromOffset(10, 0),
			Size = UDim2.fromOffset(#prefix * 7, LINE), Theme = { TextColor3 = "TextMuted" } })
		inset = 14 + #prefix * 7
	end
	local field = text(box, { ClassName = "TextBox", Name = "Field", Text = "", PlaceholderText = placeholder or "",
		ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.None, ClipsDescendants = true,
		Position = UDim2.fromOffset(inset, 0), Size = UDim2.new(1, -inset - 8, 1, 0),
		Theme = { PlaceholderColor3 = "TextMuted" } })
	return field, outlined(box, field, cleanup)
end

-- Delay and Slot share a line; Condition gets the full width under them so what is typed is never clipped.
local function optionFields(parent, cleanup, order)
	local block = Factory.new("Frame", { Name = "Options", Size = UDim2.new(1, 0, 0, OPTIONS),
		BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
	local fields = { Instance = block }
	local half = UDim2.new(0.5, -ROW_GAP / 2, 0, LINE)
	fields.delay, fields.rejectDelay = chip(block, cleanup, "Delay", "Delay", "0", UDim2.new(), half)
	fields.slot = chip(block, cleanup, "Slot", "Slot", "–", UDim2.new(0.5, ROW_GAP / 2, 0, 0), half)
	fields.condition = chip(block, cleanup, "Condition", "Condition", "Optional",
		UDim2.fromOffset(0, LINE + ROW_GAP), UDim2.new(1, 0, 0, LINE))
	return fields
end

-- Icon button that stays filled while the panel it opens is showing.
local function toggleButton(icon, size, cleanup)
	local button = Factory.button({ Name = icon, Size = UDim2.fromOffset(size, size),
		Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("MD") })
	local glyph = Icons.create({ Icon = icon, Color = "TextSecondary" }, 16, { AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Parent = button })
	local control = { Instance = button, on = false }
	local current = "Idle"
	local function paint(animate)
		local looks = if control.on then Interact.Looks.Control else Interact.Looks.Quiet
		local look = looks[current] or looks.Idle
		local duration = if animate then Interact.duration(current) else nil
		Interact.recolor(button, { BackgroundColor3 = look[1] }, duration)
		Animations.tween(button, { BackgroundTransparency = look[2] }, duration)
		Interact.recolor(glyph, { TextColor3 = glyphTone(current, control.on) }, duration)
	end
	Interact.watch(button, function(state, animate)
		current = state
		paint(animate)
	end, cleanup)
	Interact.press(button, 0.94, cleanup)
	function control:Set(on)
		self.on = on == true
		paint(true)
	end
	return control
end

local function readDelay(field)
	local raw = Util.trim(field.Text)
	local delay = if raw == "" then 0 else tonumber(raw)
	assert(delay and delay >= 0 and delay < math.huge, "Delay must be 0 or more seconds")
	return delay
end

-- The wrapped action reports whether it ran through, so callers can put things back when it did not.
function AutoPlay:_action(fn)
	return function(...)
		if self.disabled or self.destroyed then return false end
		self:_notice("")
		local ok, err = pcall(fn, ...)
		if not ok then self:_notice(string.gsub(tostring(err), "^.-:%d+: ", ""), "Danger") end
		return ok
	end
end

-- tone: the theme token the message is coloured with ("Danger", "Warning", "Success"); neutral when omitted.
function AutoPlay:_notice(message, tone)
	local label = self.message
	label.Text = message
	label.Visible = message ~= ""
	Theme.bind(label, { TextColor3 = tone or "TextSecondary" })
	self:_placeNotice()
	if label.Visible and self.ready then
		label.TextTransparency = 1
		Animations.tween(label, { TextTransparency = 0 }, Theme.Motion.Fade)
	end
end

-- Side by side, the notice shares the toolbar line with the preset controls most notices are about. A stacked
-- layout is too narrow for that, so there it gets a line of its own under them.
function AutoPlay:_placeNotice()
	local message, actions, badge = self.message, self.presetButtons, self.previewBadge
	local below = self.stacked == true and message.Visible
	local lift = if below then -NOTICE / 2 else 0
	self.toolbar.Size = UDim2.new(1, 0, 0, if below then TOOLBAR + NOTICE else TOOLBAR)
	actions.Position = UDim2.new(1, 0, 0.5, lift)
	if badge then badge.Position = UDim2.new(0, 0, 0.5, lift) end
	if below then
		message.Position, message.Size = UDim2.fromOffset(0, TOOLBAR), UDim2.new(1, 0, 0, NOTICE)
	else
		local scale = self.ctx.scale()
		local left = if badge then math.ceil(badge.AbsoluteSize.X / scale) + 8 else 0
		local right = math.ceil(actions.AbsoluteSize.X / scale) + 10
		message.Position, message.Size = UDim2.fromOffset(left, 0), UDim2.new(1, -left - right, 0, TOOLBAR)
	end
end

function AutoPlay:_control(class, parent, options, cleanup)
	options.Searchable = false
	local control = class.new(self.editCtx, parent, options)
	;(cleanup or self.cleanup):add(control)
	return control
end

function AutoPlay:_variantPicker(parent, order, onChange, cleanup)
	local picker = self:_control(Dropdown, parent, { Options = {}, Default = "", Width = 160, LayoutOrder = order,
		Callback = onChange }, cleanup)
	picker.Instance.AutomaticSize, picker.Instance.Size = Enum.AutomaticSize.None, UDim2.new(1, 0, 0, LINE)
	picker.widget.AutomaticSize, picker.widget.Size = Enum.AutomaticSize.None, UDim2.fromScale(1, 1)
	picker.field.Size = UDim2.fromScale(1, 1)
	return picker
end

-- When Auto Play is alone in its section, the group surface would wrap both panes; the panes draw their own.
function AutoPlay:_flattenHost(parent)
	local node = parent
	for _ = 1, 4 do
		node = node and node.Parent
		if node and node.Name == "Group" and node:IsA("Frame") then
			local cards = 0
			for _, child in node:GetChildren() do
				if child:IsA("GuiObject") then cards += 1 end
			end
			if cards ~= 1 then return end
			local group, alpha = node, node.BackgroundTransparency
			group.BackgroundTransparency = 1
			local padding = parent:FindFirstChildOfClass("UIPadding")
			local saved = if padding then { padding.PaddingTop, padding.PaddingRight, padding.PaddingBottom, padding.PaddingLeft } else nil
			if padding then
				padding.PaddingTop, padding.PaddingRight, padding.PaddingBottom, padding.PaddingLeft = UDim.new(), UDim.new(), UDim.new(), UDim.new()
			end
			self.cleanup:add(function()
				group.BackgroundTransparency = alpha
				if padding then padding.PaddingTop, padding.PaddingRight, padding.PaddingBottom, padding.PaddingLeft = table.unpack(saved) end
			end)
			return
		end
	end
end

function AutoPlay.new(ctx, parent, options)
	options = table.clone(options or {})
	assert(options.UnitCatalog == nil or type(options.UnitCatalog) == "table", "UnitCatalog must be an array")
	assert(options.CatalogProvider == nil or type(options.CatalogProvider) == "function", "CatalogProvider must be a function")
	assert(options.Callback == nil or type(options.Callback) == "function", "Callback must be a function")
	local catalog = Catalog.new(options.UnitCatalog or {})
	local default = Steps.normalizeState({ Steps = options.Default or {}, Presets = {} })
	local self = setmetatable(Control.new(ctx, parent, { LayoutOrder = options.LayoutOrder }, true), AutoPlay)
	self.options, self.catalog = options, catalog
	self.rows, self.unitRows = {}, {}
	self.Instance.Name = options.Id or "AutoPlay"
	self.Instance:SetAttribute("NoWindowDrag", true)
	self.widget:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 10)
	self.editCtx = setmetatable({ store = Store.new() }, { __index = ctx })
	self.catalogCleanup = self.cleanup:add(Cleanup.new())
	self.queueCleanup = self.cleanup:add(Cleanup.new())
	self.id = ctx.store:define(options.Id, default, Steps.normalizeState)
	local value = ctx.store:get(self.id)
	self.steps, self.presets = Steps.new(value.Steps), value.Presets
	self.cleanup:add(function() ctx.store:remove(self.id) end)
	self.cleanup:add(function()
		if self.menu then self.menu.close() end
		if self.savePopup then self.savePopup.close() end
		if self.confirmPopup then self.confirmPopup.close() end
		if self.stopSpin then self.stopSpin() end
	end)
	self:_flattenHost(parent)
	self:_buildToolbar()

	-- Touch screens have no hover, so the per-row reorder buttons stay on show there.
	self.touchOnly = UserInputService.TouchEnabled == true and UserInputService.MouseEnabled ~= true
	-- The open step's fill: frosted on glass panes, solid otherwise.
	self.activeAlpha = if ctx.glass == true then Theme.Glass.Selection else 0
	self.panels = Factory.new("Frame", { Name = "Panels", Size = UDim2.new(1, 0, 0, MIN_PANE),
		BackgroundTransparency = 1, LayoutOrder = 2, Parent = self.widget })
	for _, name in { "UnitLibrary", "ExecutionQueue" } do
		self[if name == "UnitLibrary" then "left" else "right"] = Primitives.panel({ Name = name,
			Size = UDim2.fromOffset(200, MIN_PANE), ClipsDescendants = true, Parent = self.panels }, ctx.glass == true)
	end
	self:_buildLibrary()
	self:_buildDock()
	self:_buildQueue()

	local node = self.Instance.Parent
	while node and not node:IsA("ScrollingFrame") do node = node.Parent end
	self.viewport = node
	if node then
		self.cleanup:connect(node:GetPropertyChangedSignal("AbsoluteWindowSize"), function() self:_fit(false) end)
	end
	self.cleanup:connect(self.panels:GetPropertyChangedSignal("AbsoluteSize"), function()
		if self.panels.AbsoluteSize.X ~= self.lastWidth then self:_fit(false) end
	end)
	self.cleanup:add(ctx.store:observe(self.id, function(state)
		self.presets = state.Presets
		if not self.publishing then self.steps:SetSteps(state.Steps) end
		self:_renderQueue()
		self:_renderPresets()
		if not self.publishing then self:_selectStep(self.selectedStep) end
	end))
	if options.CatalogProvider then self:_setLoading(true) end
	self:_renderCatalog()
	self:_renderQueue()
	self:_renderPresets()
	self:_fit(false)
	self.ready = true
	self:register("auto play unit placement queue")
	if options.CatalogProvider then
		local function loadCatalog(work)
			if self.destroyed then return "Catalog view closed." end
			local previous = self.catalog
			self:_setLoading(true)
			self:_filterCatalog()
			if work then work:Update("Waiting for catalog data…") end
			local ok, records = pcall(options.CatalogProvider)
			if self.destroyed or (work and work:IsCancelled()) then return "Catalog view closed." end
			if self.catalog ~= previous then return "Catalog was updated separately." end
			if work then work:Update("Updating the unit list…") end
			if ok then ok, records = pcall(self.SetCatalog, self, records) end
			if not ok then
				warn(`[MacUI Auto Play] catalog provider failed: {records}`)
				self:_setLoading(false, true)
				self:_filterCatalog()
				self:_notice("Units could not be loaded.", "Danger")
				if work then error("Units could not be loaded.", 0) end
			end
			return `{#self.catalog.units} units loaded.`
		end
		if ctx.runTask then
			ctx.runTask({ Title = "Load unit catalog", Retry = true }, loadCatalog)
		else
			task.spawn(loadCatalog)
		end
	end
	return self
end

function AutoPlay:_buildToolbar()
	local bar = Factory.new("Frame", { Name = "Presets", Size = UDim2.new(1, 0, 0, TOOLBAR),
		BackgroundTransparency = 1, LayoutOrder = 1, Parent = self.widget })
	self.toolbar = bar
	if self.options.Preview then
		local badge = Display.badge("Preview", "Accent")
		badge.AnchorPoint, badge.Position, badge.Parent = Vector2.new(0, 0.5), UDim2.fromScale(0, 0.5), bar
		self.previewBadge = badge
		self.cleanup:add(Display.tooltip(self.ctx.popups, badge, "Sample units and steps. Nothing runs in game."))
	end
	local actions = Factory.new("Frame", { Name = "Actions", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Parent = bar,
	}, { Factory.list(6, true) })
	self.presetButtons = actions
	self.preset = self:_control(Dropdown, actions, { Options = {}, Default = "", Width = 150, LayoutOrder = 1,
		Callback = function(name) self:_presetChosen(name) end })
	self.preset.Instance.AutomaticSize, self.preset.Instance.Size = Enum.AutomaticSize.None, UDim2.fromOffset(150, LINE)
	self.save = Button.make({ Text = "Save", LayoutOrder = 2 })
	self.save.Parent = actions
	self.cleanup:connect(self.save.Activated, self:_action(function() self:_save() end))
	self.presetMenu = Display.iconButton("three-dots-horizontal", LINE)
	self.presetMenu.Name, self.presetMenu.LayoutOrder, self.presetMenu.Parent = "PresetMenu", 3, actions
	self.cleanup:connect(self.presetMenu.Activated, function()
		local name = self.preset:GetValue()
		self:_menu(self.presetMenu, {
			-- Choosing a preset already loads it; this puts the saved version back after edits.
			{ Name = "Load", Text = "Reload preset", Disabled = not self.presets[name], Callback = function() self:_loadPreset(name) end },
			{ Name = "SaveAs", Text = "Save as new preset", Callback = function() self:_saveAs() end },
			{ Divider = true },
			{ Name = "Reset", Text = "Clear queue", Danger = true, Callback = function() self:_clearQueue() end },
		})
	end)
	self.message = text(bar, { Name = "Notice", Typography = "Description", TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, 0, 0, TOOLBAR), Visible = false, Theme = { TextColor3 = "TextSecondary" } })
end

function AutoPlay:_buildLibrary()
	local left = self.left
	-- Title and count read as one heading, the same way the queue's does.
	local titles = Factory.new("Frame", { Position = UDim2.fromOffset(PAD, PAD), Size = UDim2.new(1, -PAD * 2, 0, HEAD),
		BackgroundTransparency = 1, Parent = left }, { Factory.list(8, true) })
	text(titles, { Text = "Units", Typography = "Feature", Size = UDim2.fromOffset(0, HEAD), AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1 })
	self.libraryCount = text(titles, { Typography = "Description", Size = UDim2.fromOffset(0, HEAD),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2,
		Theme = { TextColor3 = "TextMuted" } })
	local search = Primitives.search({ Name = "Search", Placeholder = "Search units", Height = LINE })
	search.Instance.Position, search.Instance.Size = UDim2.fromOffset(PAD, PAD + HEAD + 8), UDim2.new(1, -PAD * 2, 0, LINE)
	search.Instance.Parent = left
	self.search = search.Box
	self.cleanup:connect(self.search:GetPropertyChangedSignal("Text"), function() self:_filterCatalog() end)
	self.cleanup:connect(self.search.FocusLost, self:_action(function(enter)
		local first = self.visibleList and self.visibleList[1]
		if enter and first then self:_selectUnit(first.UnitId) end
	end))
	self.library = Factory.new("ScrollingFrame", { Name = "Units", Position = UDim2.fromOffset(6, LIST_TOP),
		Size = UDim2.new(1, -12, 0, UNIT_ROW), BackgroundTransparency = 1, CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, Parent = left,
		Theme = { ScrollBarImageColor3 = "Border" } })
	local glass = self.ctx.glass == true
	self.pill = Factory.new("Frame", { Name = "Selection", Size = UDim2.new(1, -6, 0, UNIT_ROW), Visible = false,
		BackgroundTransparency = if glass then Theme.Glass.Selection else 0,
		Parent = self.library, Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("MD") })
	if glass then
		-- The sidebar's selection look: a frosted pill and its rim, kept inside since the scrolling list clips.
		local rim = Factory.rim()
		rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		rim.Parent = self.pill
	else
		-- A solid pill has no rim, so an accent marker says which unit is chosen.
		Factory.new("Frame", { Name = "Marker", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(3, 16), Parent = self.pill, Theme = { BackgroundColor3 = "Accent" } }, { Factory.round() })
	end
	-- One placeholder for "nothing to list": its title and hint say whether that is an empty inventory, a search
	-- with no hits or a failed load. catalogEmpty stays the title label.
	local empty = Display.empty({ Icon = "person", Title = "No units available.",
		Hint = "Units you own in the game will show up here.", Height = EMPTY })
	empty.Name, empty.Size, empty.Visible, empty.Parent = "CatalogEmpty", UDim2.new(1, -6, 0, EMPTY), false, self.library
	self.catalogState = empty
	self.catalogEmpty, self.catalogHint = empty:FindFirstChild("Title"), empty:FindFirstChild("Hint")
	self.catalogBusy = Factory.new("Frame", { Name = "CatalogLoading", Size = UDim2.new(1, -6, 0, EMPTY),
		BackgroundTransparency = 1, Visible = false, Parent = self.library,
	}, { Factory.list(8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	self.spinner = Icons.create({ Icon = "arrow-spin-clockwise", Color = "TextMuted" }, 16, { LayoutOrder = 1, Parent = self.catalogBusy })
	text(self.catalogBusy, { Text = "Loading units…", Typography = "Description", Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2,
		Theme = { TextColor3 = "TextMuted" } })
end

-- A catalog that is still on its way is not an empty one: the list shows a spinner until it lands or fails.
function AutoPlay:_setLoading(loading, failed)
	self.loading, self.catalogFailed = loading, failed == true
	if self.stopSpin then
		self.stopSpin()
		self.stopSpin = nil
	end
	if loading and not Animations.reducedMotion then self.stopSpin = Animations.spin(self.spinner) end
end

-- Docked add-step editor pinned to the bottom of the library pane.
function AutoPlay:_buildDock()
	local dock = Factory.new("Frame", { Name = "UnitEditor", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, HINT), BackgroundTransparency = 1, ClipsDescendants = true, Parent = self.left })
	Factory.new("Frame", { Name = "Divider", Position = UDim2.fromOffset(PAD, 0), Size = UDim2.new(1, -PAD * 2, 0, 1),
		BackgroundTransparency = 0.45, Parent = dock, Theme = { BackgroundColor3 = "Border" } })
	self.editorHint = text(dock, { Text = "Pick a unit to add it to the queue.", Typography = "Description",
		Position = UDim2.fromOffset(PAD, 0), Size = UDim2.new(1, -PAD * 2, 0, HINT), Theme = { TextColor3 = "TextMuted" } })
	-- The fields scroll when the pane is too short for all of them; the Add row stays pinned under them.
	local body = Factory.new("ScrollingFrame", { Name = "Body", Position = UDim2.fromOffset(PAD - INSET, PAD - INSET),
		Size = UDim2.new(1, -PAD * 2 + INSET + GUTTER, 1, -DOCK_CHROME + INSET * 2), BackgroundTransparency = 1,
		CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3,
		Visible = false, Parent = dock, Theme = { ScrollBarImageColor3 = "Border" },
	}, { Factory.list(ROW_GAP), Factory.padding(INSET, GUTTER, INSET, INSET) })
	local submit = Factory.new("Frame", { Name = "StepActions", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, PAD, 1, -PAD),
		Size = UDim2.new(1, -PAD * 2, 0, LINE), BackgroundTransparency = 1, Visible = false, Parent = dock })
	local composer = { root = dock, body = body, actions = submit, overflow = 0 }

	local head = line(body, "Selected", 1)
	composer.icon = thumbnail(head, LINE, self.cleanup)
	composer.name = text(head, { Typography = "Section", Position = UDim2.fromOffset(38, -1), Size = UDim2.new(1, -38, 0, 16) })
	-- Same rarity line as the list, so the unit reads the same in both places.
	composer.metadata = metaLine(head, UDim2.fromOffset(38, 15), UDim2.new(1, -38, 0, 14))

	local controls = line(body, "ActionRow", 2)
	composer.action = segmented(controls, function(action)
		composer.amount:SetPrefix(if action == "Place" then "×" else "Lv")
	end)
	composer.amount = stepper(controls, self.cleanup)
	composer.amount.Instance.AnchorPoint, composer.amount.Instance.Position = Vector2.new(1, 0), UDim2.fromScale(1, 0)

	composer.variantRow = line(body, "VariantRow", 3)
	composer.variant = self:_variantPicker(composer.variantRow, 1, function(variant)
		if composer.unitId then composer.icon:Set(self.catalog:Image(composer.unitId, variant)) end
	end)

	local options = optionFields(body, self.cleanup, 4)
	options.Instance.Visible = false
	composer.optionsRow = options.Instance
	composer.delay, composer.slot, composer.condition = options.delay, options.slot, options.condition
	composer.rejectDelay = options.rejectDelay

	local more = toggleButton("three-sliders-horizontal", LINE, self.cleanup)
	more.Instance.Name, more.Instance.Parent = "MoreOptions", submit
	composer.more, composer.moreToggle = more.Instance, more
	composer.pending = Factory.new("Frame", { Name = "Pending", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(6, 6), Visible = false, Parent = more.Instance, Theme = { BackgroundColor3 = "Accent" } },
		{ Factory.round() })
	self.cleanup:add(Display.tooltip(self.ctx.popups, composer.more, "Delay, slot and condition"))
	self.cleanup:connect(composer.more.Activated, function()
		self:_showOptions(not composer.optionsRow.Visible)
	end)
	local add, addLabel = Button.make({ Text = "Add to queue", Variant = "Primary" })
	add.AutomaticSize, add.Position, add.Size, add.Parent = Enum.AutomaticSize.None, UDim2.fromOffset(LINE + ROW_GAP, 0),
		UDim2.new(1, -LINE - ROW_GAP, 0, LINE), submit
	composer.add = add
	self.cleanup:connect(add.Activated, self:_action(function()
		if not pcall(readDelay, composer.delay) then
			-- Point at the field that is about to be rejected, even when the options are folded away.
			if not composer.optionsRow.Visible then self:_showOptions(true) end
			composer.rejectDelay(true)
		end
		self:AddStep(self:_composerFields(composer))
		addLabel.Text = "Added"
		task.delay(0.9, function() if addLabel.Parent then addLabel.Text = "Add to queue" end end)
	end))
	self.addComposer = composer
end

function AutoPlay:_showOptions(visible)
	local composer = self.addComposer
	composer.optionsRow.Visible = visible
	composer.moreToggle:Set(visible)
	-- Folded options still apply to the next step, so the toggle says when they hold something.
	composer.pending.Visible = not visible
		and (composer.delay.Text ~= "" or composer.slot.Text ~= "" or composer.condition.Text ~= "")
	self:_fit(true)
	if visible then
		-- A capped composer scrolls: bring the fields that just appeared into view.
		Animations.tween(composer.body, { CanvasPosition = Vector2.new(0, composer.overflow) }, Theme.Motion.Expand)
	end
end

function AutoPlay:_composerFields(composer)
	composer.amount:Set(composer.amount.field.Text)
	local place = composer.action.value == "Place"
	return { UnitId = composer.unitId, VariantId = composer.variant:GetValue(), Action = composer.action.value,
		Count = if place then composer.amount.value else nil, TargetLevel = if place then nil else composer.amount.value,
		Delay = readDelay(composer.delay), TargetSlot = Util.trim(composer.slot.Text),
		Condition = Util.trim(composer.condition.Text), Enabled = true }
end

function AutoPlay:_buildQueue()
	local right = self.right
	local titles = Factory.new("Frame", { Position = UDim2.fromOffset(PAD, PAD), Size = UDim2.new(1, -PAD * 2 - 70, 0, HEAD),
		BackgroundTransparency = 1, Parent = right }, { Factory.list(8, true) })
	self.queueTitle = text(titles, { Text = "Queue", Typography = "Feature", Size = UDim2.fromOffset(0, HEAD),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1 })
	self.queueCount = text(titles, { Typography = "Description", Size = UDim2.fromOffset(0, HEAD),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2,
		Theme = { TextColor3 = "TextMuted" } })
	self.undo, self.undoLabel = Button.make({ Text = "Undo", Variant = "Ghost" })
	self.undo.AnchorPoint, self.undo.Position, self.undo.Visible, self.undo.Parent = Vector2.new(1, 0), UNDO_AT, false, right
	self.undoShown = false
	self.cleanup:connect(self.undo.Activated, self:_action(function() self:Undo() end))
	self.queue = Factory.new("ScrollingFrame", { Name = "Steps", Position = UDim2.fromOffset(0, QUEUE_TOP),
		Size = UDim2.new(1, 0, 0, STEP_ROW), BackgroundTransparency = 1, CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, Parent = right,
		Theme = { ScrollBarImageColor3 = "Border" } })
	-- The timeline is drawn between nodes, one segment per gap, so translucent nodes never show a line through them.
	self.rail = Factory.new("Frame", { Name = "Rail", Size = UDim2.fromScale(1, 0), BackgroundTransparency = 1,
		ZIndex = 0, Parent = self.queue })
	self.railSegments = {}
	self.queueEmpty = Display.empty({ Icon = "list-bulleted", Title = "No steps yet",
		Hint = "Pick a unit, then add it to the queue." })
	self.queueEmpty.Name, self.queueEmpty.Position = "QueueEmpty", UDim2.fromOffset(0, QUEUE_TOP)
	self.queueEmpty.Size, self.queueEmpty.Parent = UDim2.new(1, 0, 1, -QUEUE_TOP - PAD), right
end

-- Undo exists only after a removal, so it eases in and out instead of popping.
function AutoPlay:_showUndo(visible, animate)
	if visible == self.undoShown then return end
	self.undoShown = visible
	local duration = motion(animate, "Fade")
	if visible then
		self.undo.Visible = true
		if animate then
			self.undo.Position = UDim2.new(1, -PAD + 12, 0, PAD - 2)
			self.undoLabel.TextTransparency = 1
		end
		Animations.tween(self.undo, { Position = UNDO_AT }, duration)
		Animations.tween(self.undoLabel, { TextTransparency = 0 }, duration)
	else
		local tween = Animations.tween(self.undoLabel, { TextTransparency = 1 }, duration)
		local function hide()
			if not self.undoShown then self.undo.Visible = false end
		end
		if tween then tween.Completed:Once(hide) else hide() end
	end
end

function AutoPlay:_fieldsHeight(): number
	local composer = self.addComposer
	local height = LINE + ROW_GAP + LINE
	if composer.variantRow.Visible then height += ROW_GAP + LINE end
	if composer.optionsRow.Visible then height += ROW_GAP + OPTIONS end
	return height
end

-- What the composer wants; _fit caps it so the unit list keeps its rows.
function AutoPlay:_dockHeight(): number
	return if self.addComposer.unitId then self:_fieldsHeight() + DOCK_CHROME else HINT
end

-- Add mode keeps the chosen action and amount between units; edit mode loads the step.
function AutoPlay:_showComposer(composer, unitId)
	local unit = self.catalog:Get(unitId)
	local changed = composer.unitId ~= (if unit then unitId else nil)
	composer.unitId = if unit then unitId else nil
	composer.body.Visible = unit ~= nil
	composer.actions.Visible = unit ~= nil
	self.editorHint.Visible = unit == nil
	if unit then
		composer.name.Text = unit.Name
		composer.metadata.Visible = fillMeta(composer.metadata, unit)
		composer.name.Position = UDim2.fromOffset(38, if composer.metadata.Visible then -1 else 6)
		local variants = { { Value = "", Label = "Base" } }
		for _, variant in unit.Variants do table.insert(variants, { Value = variant.VariantId, Label = variant.Name }) end
		composer.variant:SetOptions(variants)
		composer.variant:SetValue("")
		composer.variantRow.Visible = #unit.Variants > 0
		composer.icon:Set(self.catalog:Image(unitId, ""))
		composer.icon:SetRarity(rarityToken(unit.Rarity))
		if changed and self.ready then
			local labels = { composer.name }
			for _, child in composer.metadata:GetChildren() do
				if child:IsA("TextLabel") then table.insert(labels, child) end
			end
			for _, label in labels do
				label.TextTransparency = 1
				Animations.tween(label, { TextTransparency = 0 }, Theme.Motion.Page)
			end
		end
	end
	self:_fit(self.ready and changed)
end

function AutoPlay:_selectUnit(unitId)
	self.selectedUnit = unitId
	self:_showComposer(self.addComposer, unitId)
	self:_paintSelection(true)
end

-- A queue row is filled while its editor is open, and answers the pointer otherwise.
function AutoPlay:_paintRow(row, animate)
	local active = row.id == self.selectedStep
	if not row.flashing then
		Theme.bind(row.root, { BackgroundColor3 = "SurfaceHover" })
		Animations.tween(row.root, {
			BackgroundTransparency = if active then self.activeAlpha or 0 elseif row.state == "Press" then 0.15
				elseif row.state == "Hover" then 0.45 else 1,
		}, motion(animate, if row.state == "Press" then "Press" else "Hover"))
	end
	if row.active ~= active then
		row.active = active
		local duration = motion(animate, "Select")
		Interact.recolor(row.tint, { BackgroundColor3 = if active then "Accent" else "TextPrimary" }, duration)
		Animations.tween(row.tint, { BackgroundTransparency = if active then 0 else 0.9 }, duration)
		Interact.recolor(row.order, { TextColor3 = if active then "OnAccent" else "TextSecondary" }, duration)
	end
	self:_paintReorder(row)
end

-- Only one row counts as hovered: rows move under a still pointer while reordering, and a missed MouseLeave
-- must not leave controls on show elsewhere.
function AutoPlay:_hoverRow(row)
	local previous = self.hoveredRow
	self.hoveredRow = row
	if previous and previous ~= row and self.rows[previous.id] == previous then self:_paintReorder(previous) end
	if row then self:_paintReorder(row) end
end

-- ↑ ↓ appear on the row under the pointer or open in the editor, so the list is not a column of arrows.
function AutoPlay:_paintReorder(row)
	-- The row's first paint runs while it is being built, before its buttons exist.
	if not row.up then return end
	local show = self.touchOnly or row.id == self.selectedStep or self.hoveredRow == row
	row.up.Visible, row.down.Visible = show, show
end

-- The sliding pill marks the selected unit, so only the other rows answer the pointer with a fill.
function AutoPlay:_paintUnit(tile, animate)
	local alpha = 1
	if tile.id ~= self.selectedUnit then
		alpha = if tile.state == "Press" then 0.1 elseif tile.state == "Hover" then 0.45 else 1
	end
	Animations.tween(tile.select, { BackgroundTransparency = alpha }, motion(animate, if tile.state == "Press" then "Press" else "Hover"))
end

function AutoPlay:_paintSelection(animate)
	for _, row in self.rows do self:_paintRow(row, animate) end
	for _, tile in self.unitRows do self:_paintUnit(tile, animate) end
	self:_placePill(animate)
end

function AutoPlay:_placePill(animate)
	local tile = self.unitRows[self.selectedUnit]
	local visible = tile ~= nil and tile.select.Visible
	if visible then
		local goal = UDim2.fromOffset(0, tile.y)
		Animations.tween(self.pill, { Position = goal }, if self.pill.Visible then motion(animate, "Select") else nil)
	end
	self.pill.Visible = visible
end

-- items: Primitives.menu rows. Their callbacks run as actions, so a failure shows up as a notice.
function AutoPlay:_menu(anchor, items)
	if self.menu then self.menu.close() return end
	for _, item in items do
		if item.Callback then item.Callback = self:_action(item.Callback) end
	end
	self.menu = Primitives.menu(self.ctx.popups, anchor, items, { Name = "AutoPlayMenu", Width = 184,
		OnClose = function() self.menu = nil end })
end

-- The hub window when there is one, so a confirmation dims it the way the window's own dialogs do.
function AutoPlay:_host()
	local window, outermost
	local node = self.Instance.Parent
	while node do
		if node:IsA("GuiObject") then
			outermost = node
			if node.Name == "Window" then window = node end
		end
		node = node.Parent
	end
	return window or outermost, window ~= nil
end

-- Loading a preset or clearing replaces every step and drops Undo, so a queue with steps in it asks first.
-- declined runs when the user backs out or the replacement fails.
function AutoPlay:_replaceQueue(title, detail, confirmText, apply, declined)
	local run = self:_action(apply)
	local function decline()
		if declined and not self.destroyed then declined() end
	end
	local function confirm()
		if not run() then decline() end
	end
	if #self.steps.records == 0 then
		confirm()
		return
	end
	local within, isWindow = self:_host()
	-- Loaded on first use: nothing else here needs a dialog.
	local Dialog = require(Components.Parent.Overlays.Dialog)
	self.confirmPopup = Dialog.confirm(self.ctx.popups, within, { Title = title, Content = detail, ConfirmText = confirmText,
		Destructive = true, WindowLocal = isWindow, OnConfirm = confirm, OnCancel = decline })
end

function AutoPlay:_loadPreset(name, declined)
	assert(self.presets[name], "Choose a saved preset")
	self:_replaceQueue(`Load "{name}"?`,
		`This replaces the {plural(#self.steps.records, "step")} in the queue and can't be undone.`, "Load preset", function()
			self:LoadPreset(name)
			self:_notice(`Loaded "{name}".`, "Success")
		end, declined)
end

function AutoPlay:_clearQueue()
	self:_replaceQueue("Clear the queue?",
		`This removes {plural(#self.steps.records, "step")} from the queue and can't be undone.`, "Clear queue", function()
			self:SetSteps({})
		end)
end

-- Picking a preset loads it. The dropdown already shows the pick, so backing out puts the previous one back.
function AutoPlay:_presetChosen(name)
	if self.presetSync then return end
	self.preset:Close()
	local previous = self.activePreset
	local function restore() self:_showPreset(previous) end
	if type(name) ~= "string" or not self.presets[name] then
		restore()
		return
	end
	self:_loadPreset(name, restore)
end

-- Shows the preset in use without that counting as a pick in the dropdown.
function AutoPlay:_showPreset(name)
	self.activePreset = if name ~= nil and self.presets[name] then name else nil
	self.presetSync = true
	self.preset:SetValue(self.activePreset or "")
	self.presetSync = false
	self:_presetLabel()
end

function AutoPlay:_save()
	local name = self.preset:GetValue()
	if name == nil or name == "" then
		self:_saveAs()
		return
	end
	self:SavePreset(name)
	self:_savedNotice(name)
end

-- Without a store that persists, a saved preset only lasts until the hub closes: say so, as a caution.
function AutoPlay:_savedNotice(name)
	local adapter = self.ctx.store.adapter
	if adapter and adapter.Save then
		self:_notice(`Saved "{name}".`, "Success")
	else
		self:_notice(`Saved "{name}" for this session.`, "Warning")
	end
end

function AutoPlay:_saveAs()
	if self.savePopup then self.savePopup.close() end
	local cleanup = Cleanup.new()
	local box = PopupManager.surface(240, { Name = "SavePreset" })
	Factory.padding(10).Parent = box
	Factory.list(8).Parent = box
	text(box, { Text = "Preset name", Typography = "Hint", Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1,
		Theme = { TextColor3 = "TextMuted" } })
	local count = 0
	for _ in self.presets do count += 1 end
	local input = text(box, { ClassName = "TextBox", Name = "Name", Text = if count == 0 then "Default" else `Preset {count + 1}`,
		ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.None, Size = UDim2.new(1, 0, 0, LINE), LayoutOrder = 2,
		BackgroundTransparency = 0, Theme = { BackgroundColor3 = "SurfaceActive" } })
	Factory.corner("MD").Parent = input
	Factory.padding(0, 10).Parent = input
	local reject = outlined(input, input, cleanup)
	-- Said under the field it is about: the toolbar notice would sit behind this popup.
	local problem = text(box, { Text = "Enter a preset name", Typography = "Description", Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 3, Visible = false, Theme = { TextColor3 = "Danger" } })
	local actions = Factory.new("Frame", { Size = UDim2.new(1, 0, 0, LINE), BackgroundTransparency = 1, LayoutOrder = 4, Parent = box },
		{ Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
	local save = Button.make({ Text = "Save preset", Variant = "Primary" })
	save.Parent = actions
	local function submit()
		local name = Util.trim(input.Text)
		problem.Visible = name == ""
		reject(name == "")
		if name == "" then return end
		self:_action(function()
			self:SavePreset(name)
			if self.savePopup then self.savePopup.close() end
			self:_savedNotice(name)
		end)()
	end
	cleanup:connect(save.Activated, submit)
	cleanup:connect(input.FocusLost, function(enter) if enter then submit() end end)
	self.savePopup = self.ctx.popups:open({ content = box, anchor = self.presetButtons, align = "right",
		onClose = function()
			self.savePopup = nil
			cleanup:clean()
		end })
	task.defer(function() if input.Parent and input.CaptureFocus then input:CaptureFocus() end end)
end

function AutoPlay:_presetLabel()
	local value = self.preset:GetValue()
	if value == nil or value == "" then
		self.preset.valueLabel.Text = if next(self.presets) then "Choose preset" else "No presets"
		Theme.bind(self.preset.valueLabel, { TextColor3 = "TextMuted" })
	end
end

function AutoPlay:_renderCatalog()
	self.catalogCleanup:clean()
	table.clear(self.unitRows)
	for _, unit in self.catalog.units do
		local cleanup = self.catalogCleanup:add(Cleanup.new())
		local select = cleanup:add(Factory.button({ Name = unit.UnitId, Size = UDim2.new(1, -6, 0, UNIT_ROW),
			Parent = self.library, Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("MD") }))
		local icon = thumbnail(select, LINE, cleanup)
		icon.Instance.Position = UDim2.fromOffset(10, (UNIT_ROW - LINE) // 2)
		icon:Set(self.catalog:Image(unit.UnitId))
		icon:SetRarity(rarityToken(unit.Rarity))
		local meta = metaLine(select, UDim2.fromOffset(48, 21), UDim2.new(1, -56, 0, 14))
		local hasMeta = fillMeta(meta, unit)
		meta.Visible = hasMeta
		text(select, { Text = unit.Name, Typography = "Section", Position = UDim2.fromOffset(48, if hasMeta then 4 else 11),
			Size = UDim2.new(1, -56, 0, 17) })
		local tile = { id = unit.UnitId, select = select, icon = icon, y = 0, state = "Idle" }
		cleanup:connect(select.Activated, self:_action(function() self:_selectUnit(unit.UnitId) end))
		Interact.watch(select, function(state, animate)
			tile.state = state
			self:_paintUnit(tile, animate)
		end, cleanup)
		self.unitRows[unit.UnitId] = tile
	end
	self:_filterCatalog()
end

function AutoPlay:_filterCatalog()
	if not self.search then return end
	local matches = self.catalog:Search(self.search.Text)
	self.visibleList = matches
	for _, tile in self.unitRows do tile.select.Visible = false end
	for index, unit in matches do
		local tile = self.unitRows[unit.UnitId]
		tile.y = (index - 1) * (UNIT_ROW + 2)
		tile.select.Visible = true
		Animations.tween(tile.select, { Position = UDim2.fromOffset(0, tile.y) }, motion(self.ready, "Select"))
	end
	self.visibleUnits = #matches
	self.library.CanvasSize = UDim2.fromOffset(0, if #matches == 0 then EMPTY else #matches * (UNIT_ROW + 2) - 2)
	local total = #self.catalog.units
	local busy = self.loading == true and total == 0
	local failed = self.catalogFailed == true and total == 0
	self.libraryCount.Text = if busy then "" else plural(total, "unit")
	self.catalogBusy.Visible = busy
	self.catalogState.Visible = #matches == 0 and not busy
	self.catalogEmpty.Text = if failed then "Units could not be loaded." elseif total == 0 then "No units available." else "No matching units."
	self.catalogHint.Text = if failed then (if self.ctx.runTask then "Open Tasks to retry." else "Restart the hub to try again.")
		elseif total == 0 then "Units you own in the game will show up here."
		else "Try another name or rarity."
	Theme.bind(self.catalogEmpty, { TextColor3 = if failed then "Danger" else "TextSecondary" })
	self:_paintSelection(self.ready)
	self:_fit(false)
end

function AutoPlay:_queueRow(id)
	local cleanup = self.queueCleanup:add(Cleanup.new())
	local root = cleanup:add(Factory.new("Frame", { Name = id, Size = UDim2.new(1, -12, 0, STEP_ROW), Position = UDim2.fromOffset(6, 0),
		BackgroundTransparency = 1, ClipsDescendants = true, Parent = self.queue,
		Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("MD") }))
	local select = Factory.button({ Name = "SelectStep", Size = UDim2.new(1, 0, 0, STEP_ROW), Parent = root })
	-- Same rank bead as PrioritySelector: a faint tint of the text colour, solid accent while its editor is open.
	-- The rail stops short of it (see _layoutRail), so the bead can stay translucent on glass.
	local node = Factory.new("Frame", { Name = "Node", Position = UDim2.fromOffset(8, (STEP_ROW - 22) // 2),
		Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Parent = select })
	local tint = Factory.new("Frame", { Name = "Tint", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.9,
		Parent = node, Theme = { BackgroundColor3 = "TextPrimary" } }, { Factory.round() })
	local order = text(node, { Typography = "SectionHeader", TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1),
		TextTruncate = Enum.TextTruncate.None, Theme = { TextColor3 = "TextSecondary" } })
	local icon = thumbnail(select, 30, cleanup)
	icon.Instance.Position = UDim2.fromOffset(38, (STEP_ROW - 30) // 2)
	-- The name and its Off / Missing unit tag share one line, so the tag reads as part of the step it marks.
	local title = Factory.new("Frame", { Name = "Title", Position = UDim2.fromOffset(TEXT_X, 7),
		Size = UDim2.new(1, -TEXT_X - ROW_RESERVE, 0, 18), BackgroundTransparency = 1, Parent = select },
		{ Factory.list(6, true) })
	local name = Factory.text({ Typography = "Section", Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1, Parent = title }, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	local detail = text(select, { Typography = "Description", Position = UDim2.fromOffset(TEXT_X, 25),
		Size = UDim2.new(1, -TEXT_X - ROW_RESERVE, 0, 16), Theme = { TextColor3 = "TextSecondary" } })
	local controls = Factory.new("Frame", { Name = "Controls", AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0, STEP_ROW // 2), Size = UDim2.fromOffset(0, LINE), AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1, Parent = root }, { Factory.list(0, true) })
	local row = { id = id, root = root, cleanup = cleanup, select = select, node = node, tint = tint, order = order, icon = icon,
		title = title, name = name, detail = detail, controls = controls, state = "Idle", y = 0 }
	cleanup:connect(select.Activated, self:_action(function()
		self:_selectStep(if self.selectedStep == id then nil else id)
	end))
	Interact.watch(select, function(state, animate)
		row.state = state
		self:_paintRow(row, animate)
	end, cleanup)
	-- The row frame spans the reorder buttons too, so the pointer reaching them keeps the row hovered.
	cleanup:connect(root.MouseEnter, function() self:_hoverRow(row) end)
	cleanup:connect(root.MouseLeave, function()
		if self.hoveredRow == row then self:_hoverRow(nil) end
	end)
	local function move(delta)
		return self:_action(function()
			local _, index = self.steps:Find(id)
			self:MoveStep(id, math.clamp(index + delta, 1, #self.steps.records))
		end)
	end
	-- Shown on the hovered or open row (always by touch, see _paintReorder); _renderQueue fades the one that has
	-- nowhere to go. The ⋯ menu stays on every row.
	row.up = Display.iconButton("chevron-small-up", LINE)
	row.down = Display.iconButton("chevron-small-down", LINE)
	row.more = Display.iconButton("three-dots-horizontal", LINE)
	for i, spec in { { row.up, "MoveUp", move(-1) }, { row.down, "MoveDown", move(1) } } do
		spec[1].Name, spec[1].LayoutOrder, spec[1].Parent = spec[2], i, controls
		cleanup:connect(spec[1].Activated, spec[3])
	end
	row.more.Name, row.more.LayoutOrder, row.more.Parent = "More", 3, controls
	cleanup:connect(row.more.Activated, function()
		local step = self.steps:Find(id)
		if not step then return end
		self:_menu(row.more, {
			{ Name = "Edit", Text = if self.selectedStep == id then "Close editor" else "Edit step",
				Callback = function() self:_selectStep(if self.selectedStep == id then nil else id) end },
			{ Name = "Enable", Text = if step.Enabled then "Turn off" else "Turn on",
				Callback = function() self:UpdateStep(id, { Enabled = not step.Enabled }) end },
			{ Divider = true },
			{ Name = "Remove", Text = "Remove step", Danger = true, Callback = function() self:RemoveStep(id) end },
		})
	end)
	return row
end

-- Inline step editor; every change applies to the step immediately.
function AutoPlay:_rowEditor(row)
	if row.editor then return row.editor end
	local id = row.id
	local body = Factory.new("Frame", { Name = "StepEditor", Position = UDim2.fromOffset(38, STEP_ROW),
		Size = UDim2.new(1, -46, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Parent = row.root }, { Factory.list(8), Factory.padding(0, 0, 10, 0) })
	local editor = { body = body }
	local function update(fields) self:_action(function() self:UpdateStep(id, fields) end)() end
	local first = line(body, "ActionRow", 1)
	editor.action = segmented(first, function(action)
		editor.amount:SetPrefix(if action == "Place" then "×" else "Lv")
		update({ Action = action, Count = editor.amount.value, TargetLevel = editor.amount.value })
	end)
	editor.amount = stepper(first, row.cleanup, function(value)
		update(if editor.action.value == "Place" then { Count = value } else { TargetLevel = value })
	end)
	editor.amount.Instance.AnchorPoint, editor.amount.Instance.Position = Vector2.new(1, 0), UDim2.fromScale(1, 0)
	local options = optionFields(body, row.cleanup, 2)
	editor.delay, editor.slot, editor.condition = options.delay, options.slot, options.condition
	row.cleanup:connect(editor.delay.FocusLost, function()
		local ok, delay = pcall(readDelay, editor.delay)
		if ok then
			update({ Delay = delay })
		else
			-- The stored delay goes back in the field; the red outline marks where the entry was refused.
			self:_notice("Delay must be 0 or more seconds", "Danger")
			self:_syncRowEditor(row)
			options.rejectDelay(true)
		end
	end)
	row.cleanup:connect(editor.slot.FocusLost, function() update({ TargetSlot = Util.trim(editor.slot.Text) }) end)
	row.cleanup:connect(editor.condition.FocusLost, function() update({ Condition = Util.trim(editor.condition.Text) }) end)
	editor.variantRow = line(body, "VariantRow", 3)
	editor.variant = self:_variantPicker(editor.variantRow, 1, function(variant)
		if editor.syncing then return end
		update({ VariantId = variant })
	end, row.cleanup)
	row.editor = editor
	return editor
end

function AutoPlay:_syncRowEditor(row)
	local editor, step = row.editor, self.steps:Find(row.id)
	if not editor or not step then return end
	local unit = self.catalog:Get(step.UnitId)
	editor.syncing = true
	editor.action:Set(step.Action)
	editor.amount.max = math.max(MAX_AMOUNT, step.Count or 1, step.TargetLevel or 1)
	editor.amount.prefix = if step.Action == "Place" then "×" else "Lv"
	editor.amount:Set(if step.Action == "Place" then step.Count else step.TargetLevel)
	if not editor.delay:IsFocused() then editor.delay.Text = if step.Delay > 0 then tostring(step.Delay) else "" end
	if not editor.slot:IsFocused() then editor.slot.Text = step.TargetSlot or "" end
	if not editor.condition:IsFocused() then editor.condition.Text = step.Condition or "" end
	local variants = { { Value = "", Label = "Base" } }
	for _, variant in if unit then unit.Variants else {} do table.insert(variants, { Value = variant.VariantId, Label = variant.Name }) end
	editor.variant:SetOptions(variants, true)
	editor.variant:SetValue(step.VariantId or "")
	editor.variantRow.Visible = #variants > 1
	editor.syncing = false
	row.editorHeight = LINE + 8 + OPTIONS + (if editor.variantRow.Visible then 8 + LINE else 0) + 10
end

function AutoPlay:_selectStep(id)
	local step = self.steps:Find(id)
	self.selectedStep = if step then id else nil
	local row = self.rows[self.selectedStep]
	if row then
		self:_rowEditor(row)
		self:_syncRowEditor(row)
	end
	self:_layoutQueue(self.ready)
	self:_paintSelection(self.ready)
	-- An open step editor makes the queue taller; the panes grow with it while there is room.
	self:_fit(self.ready)
end

-- moved: the step that was just reordered. Every row then eases to its new place and the moved one is marked.
function AutoPlay:_layoutQueue(animate, moved)
	local y, centres = 4, {}
	local duration = motion(animate, if moved then "Reorder" else "Expand")
	for _, step in self.steps.records do
		local row = self.rows[step.StepId]
		if not row then continue end
		local open = step.StepId == self.selectedStep
		local height = STEP_ROW + (if open then row.editorHeight or 0 else 0)
		if row.fresh and animate then
			row.root.Position = UDim2.fromOffset(30, y)
			row.root.Size = UDim2.new(1, -12, 0, height)
		end
		local tween = Animations.tween(row.root, { Position = UDim2.fromOffset(6, y), Size = UDim2.new(1, -12, 0, height) }, duration)
		row.y = y
		local travelling = step.StepId == moved
		if travelling and tween then
			-- The moved row passes over the ones it trades places with. A later move cancels this tween, and
			-- only the newest trip may drop the row back.
			local trip = (row.trip or 0) + 1
			row.trip = trip
			row.root.ZIndex = 2
			tween.Completed:Once(function()
				if row.trip == trip then row.root.ZIndex = 1 end
			end)
		end
		if row.fresh or travelling then
			row.fresh = nil
			self:_flash(row, animate)
		end
		table.insert(centres, y + STEP_ROW // 2)
		y += height + 4
	end
	self.queueHeight = y
	self.queue.CanvasSize = UDim2.fromOffset(0, y)
	self:_layoutRail(centres, duration)
end

-- One segment per gap between consecutive nodes, stopping short of each node. They travel with the rows.
function AutoPlay:_layoutRail(centres, duration)
	local segments = self.railSegments
	for i = 1, #centres - 1 do
		local top = centres[i] + RAIL_GAP
		local goal = { Position = UDim2.fromOffset(NODE_X, top), Size = UDim2.fromOffset(1, math.max(0, centres[i + 1] - RAIL_GAP - top)) }
		local segment = segments[i]
		if not segment then
			segment = Factory.new("Frame", { Name = `Segment{i}`, Position = goal.Position, Size = goal.Size,
				BackgroundTransparency = 0.3, Parent = self.rail, Theme = { BackgroundColor3 = "Border" } })
			segments[i] = segment
		elseif not segment.Visible then
			segment.Position, segment.Size = goal.Position, goal.Size
		end
		segment.Visible = true
		Animations.tween(segment, goal, duration)
	end
	for i = math.max(1, #centres), #segments do
		segments[i].Visible = false
	end
end

-- New and moved steps get a brief accent wash so the eye finds them, and the list scrolls to keep them in view.
function AutoPlay:_flash(row, animate)
	if not animate or Animations.reducedMotion then return end
	-- A second wash cancels the first one's tween; only the newest hands the row back to its usual paint.
	local wash = (row.flashing or 0) + 1
	row.flashing = wash
	Theme.bind(row.root, { BackgroundColor3 = "Accent" })
	row.root.BackgroundTransparency = 0.8
	local tween = Animations.tween(row.root, { BackgroundTransparency = 1 }, motion(true, "Reorder") * 2, Enum.EasingStyle.Quad)
	local function done()
		if row.flashing ~= wash then return end
		row.flashing = nil
		if self.rows[row.id] == row then self:_paintRow(row, true) end
	end
	if tween then tween.Completed:Once(done) else done() end
	local canvas = self.queue
	local window = canvas.AbsoluteWindowSize.Y / self.ctx.scale()
	local top = canvas.CanvasPosition.Y
	if row.y + STEP_ROW > top + window then
		Animations.tween(canvas, { CanvasPosition = Vector2.new(0, row.y + STEP_ROW - window + 8) }, Theme.Motion.Expand)
	elseif row.y < top then
		Animations.tween(canvas, { CanvasPosition = Vector2.new(0, math.max(0, row.y - 8)) }, Theme.Motion.Expand)
	end
end

function AutoPlay:_dropRow(row, animate)
	if self.hoveredRow == row then self.hoveredRow = nil end
	local index = table.find(self.queueCleanup.tasks, row.cleanup)
	if index then table.remove(self.queueCleanup.tasks, index) end
	local tween = Animations.tween(row.root, { Position = UDim2.fromOffset(40, row.y), Size = UDim2.new(1, -12, 0, 0) },
		motion(animate, "Expand"))
	if tween then
		tween.Completed:Once(function() row.cleanup:clean() end)
	else
		row.cleanup:clean()
	end
end

function AutoPlay:_renderQueue()
	local live = {}
	local total = #self.steps.records
	for index, step in self.steps.records do
		local id = step.StepId
		live[id] = true
		local row = self.rows[id]
		if not row then
			row = self:_queueRow(id)
			row.fresh = id == self.freshStep
			self.rows[id] = row
		end
		local unit = self.catalog:Get(step.UnitId)
		row.order.Text = tostring(index)
		row.name.Text = if unit then unit.Name else step.UnitId
		Theme.bind(row.name, { TextColor3 = if step.Enabled then "TextPrimary" else "TextMuted" })
		row.icon:Set(self.catalog:Image(step.UnitId, step.VariantId))
		-- A step that is off recedes as a whole: neutral frame, faded art and quiet text, not just a tag.
		row.icon:SetRarity(if unit and step.Enabled then rarityToken(unit.Rarity) else nil)
		row.icon:SetDimmed(not step.Enabled)
		row.detail.Text = summary(step)
		Theme.bind(row.detail, { TextColor3 = if step.Enabled then "TextSecondary" else "TextMuted" })
		local status = if not unit then "Missing unit" elseif not step.Enabled then "Off" else nil
		if row.statusText ~= status then
			if row.badge then row.badge:Destroy(); row.badge = nil end
			if status then
				row.badge = Display.badge(status, if unit then nil else "Warning")
				row.badge.Size = UDim2.fromOffset(0, 18)
				row.badge.LayoutOrder = 2
				row.badge.Parent = row.title
			end
			row.statusText = status
		end
		row.up.Interactable, row.down.Interactable = index > 1, index < total
		if id == self.selectedStep then self:_syncRowEditor(row) end
	end
	for id, row in self.rows do
		if not live[id] then
			self.rows[id] = nil
			self:_dropRow(row, self.ready)
		end
	end
	local moved = self.movedStep
	self.freshStep, self.movedStep = nil, nil
	self.queueCount.Text = plural(total, "step")
	self.queueEmpty.Visible = total == 0
	self:_showUndo(self.steps.removed ~= nil, self.ready)
	if self.selectedStep and not self.steps:Find(self.selectedStep) then self.selectedStep = nil end
	self:_layoutQueue(self.ready, moved)
	self:_paintSelection(false)
	-- Pane heights follow the content in both layouts.
	self:_fit(self.ready)
end

function AutoPlay:_renderPresets()
	local names = {}
	for name in self.presets do table.insert(names, name) end
	table.sort(names)
	self.preset:SetOptions(names, true)
	self:_presetLabel()
end

-- Side by side (44/56) fills the visible page height; stacked below STACK_BELOW. Real sizes only, no nested UIScale.
function AutoPlay:_fit(animate)
	if not self.queue or not self.addComposer then return end
	local scale = self.ctx.scale()
	local displayed = self.panels.AbsoluteSize.X
	local width = math.floor(displayed / scale)
	if width <= 0 then return end
	self.lastWidth = displayed
	local stacked = width < STACK_BELOW or displayed < STACK_DISPLAYED
	self.stacked = stacked
	self:_placeNotice()
	local leftWidth = if stacked then width else math.floor((width - GAP) * 0.44)
	local rightWidth = if stacked then width else width - leftWidth - GAP
	local composer = self.addComposer
	local dock = self:_dockHeight()
	local leftHeight, rightHeight
	if stacked then
		local shown = self.visibleUnits or 0
		local list = if shown == 0 then EMPTY else math.min(shown, 4) * (UNIT_ROW + 2)
		leftHeight = LIST_TOP + list + 4 + dock
		rightHeight = QUEUE_TOP + math.clamp(self.queueHeight or 0, 120, 6 * (STEP_ROW + 4)) + PAD
	else
		local available = 0
		if self.viewport then
			available = math.floor(self.viewport.AbsoluteWindowSize.Y / scale) - TOOLBAR - 10 - 20 - 4
		end
		-- As tall as the taller pane's content, up to the visible page height; past that the lists scroll.
		-- Short lists then end with their content instead of leaving an empty slab under it.
		local shown = self.visibleUnits or 0
		local list = if shown == 0 then EMPTY else shown * (UNIT_ROW + 2) - 2
		local need = math.max(LIST_TOP + list + 4 + dock, QUEUE_TOP + (self.queueHeight or 0) + PAD)
		leftHeight = math.max(MIN_PANE, math.min(need, available))
		rightHeight = leftHeight
		-- Past this the composer's fields scroll instead of squeezing the unit list.
		dock = math.min(dock, leftHeight - LIST_TOP - 4 - LIST_MIN)
	end
	local fields = self:_fieldsHeight()
	composer.body.CanvasSize = UDim2.fromOffset(0, fields + INSET * 2)
	composer.overflow = if composer.unitId then math.max(0, fields - (dock - DOCK_CHROME)) else 0
	local duration = motion(animate, "Expand")
	Animations.tween(self.left, { Size = UDim2.fromOffset(leftWidth, leftHeight) }, duration)
	Animations.tween(self.right, { Size = UDim2.fromOffset(rightWidth, rightHeight),
		Position = if stacked then UDim2.fromOffset(0, leftHeight + GAP) else UDim2.fromOffset(leftWidth + GAP, 0) }, duration)
	self.panels.Size = UDim2.new(1, 0, 0, if stacked then leftHeight + GAP + rightHeight else leftHeight)
	Animations.tween(composer.root, { Size = UDim2.new(1, 0, 0, dock) }, duration)
	Animations.tween(self.library, { Size = UDim2.new(1, -12, 0, math.max(UNIT_ROW, leftHeight - LIST_TOP - dock - 4)) }, duration)
	self.queue.Size = UDim2.new(1, 0, 0, math.max(STEP_ROW, rightHeight - QUEUE_TOP - 4))
end

function AutoPlay:_publish(reason)
	self.publishing = true
	self.ctx.store:set(self.id, { Steps = self.steps:GetSteps(), Presets = self.presets })
	self.publishing = false
	Util.safeCall(self.options.Callback, self:GetSteps(), reason)
end

function AutoPlay:GetValue()
	return Steps.normalizeState(self.ctx.store:get(self.id))
end

function AutoPlay:SetValue(value)
	self.ctx.store:set(self.id, value)
	Util.safeCall(self.options.Callback, self:GetSteps(), "Import")
end

function AutoPlay:GetSteps() return self.steps:GetSteps() end
function AutoPlay:SetSteps(records) self.steps:SetSteps(records); self:_publish("Reset") end

function AutoPlay:AddStep(fields)
	assert(type(fields) == "table" and self.catalog:Get(fields.UnitId), "Select an available unit")
	local id = self.steps:Add(fields)
	self.freshStep = id
	self:_publish("Add")
	return id
end

function AutoPlay:UpdateStep(id, fields)
	self.steps:Update(id, fields)
	self:_publish("Update")
end

function AutoPlay:MoveStep(id, target)
	self.steps:Move(id, target)
	self.movedStep = id
	self:_publish("Move")
end
function AutoPlay:RemoveStep(id) self.steps:Remove(id); self:_publish("Remove") end
function AutoPlay:Undo()
	if not self.steps:Undo() then return false end
	self:_publish("Undo")
	return true
end

function AutoPlay:SavePreset(name)
	assert(type(name) == "string" and name:match("%S"), "Enter a preset name")
	self.presets = table.clone(self.presets)
	self.presets[name] = self:GetSteps()
	self:_publish("SavePreset")
	self:_showPreset(name)
end

function AutoPlay:LoadPreset(name)
	assert(self.presets[name], "Choose a saved preset")
	self.steps:SetSteps(self.presets[name])
	self:_publish("LoadPreset")
	self:_selectStep(nil)
	self:_showPreset(name)
end

function AutoPlay:SetCatalog(records)
	self.catalog = Catalog.new(records)
	self:_setLoading(false)
	self:_renderCatalog()
	self:_showComposer(self.addComposer, self.selectedUnit)
	self:_selectStep(self.selectedStep)
	self:_renderQueue()
end

return AutoPlay

end

-- Components/Button
loaders[nodes["Components/Button"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local HEIGHT = 28

-- Primary: the one action a screen is for. Secondary: everything else. Ghost: low-emphasis (Cancel).
-- Destructive: a quiet in-list warning. Danger: a filled, final confirmation.
local VARIANTS = {
	Primary = { looks = Interact.Looks.Accent, text = "OnAccent" },
	Secondary = { looks = Interact.Looks.Control, text = "TextPrimary" },
	Ghost = { looks = Interact.Looks.Quiet, text = "TextPrimary" },
	Destructive = { looks = Interact.Looks.Control, text = "Danger" },
	Danger = { looks = Interact.Looks.Danger, text = "OnDanger" },
}

local Button = Control.extend("Button")
Button.dimsWhenDisabled = true
Button.Variants = VARIANTS

-- Plain styled button, usable anywhere (dialogs, headers, inputs).
-- Set button.Interactable = false to disable it; the fill and label fade on their own.
function Button.make(options: { [string]: any }): (TextButton, TextLabel?)
	local variant = VARIANTS[options.Variant or "Secondary"] or VARIANTS.Secondary
	local height = options.Height or HEIGHT

	local button = Factory.button({
		Name = options.Text or "Button",
		Size = UDim2.fromOffset(options.Width or 0, height),
		AutomaticSize = if options.Width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		BackgroundTransparency = variant.looks.Idle[2] or 0,
		LayoutOrder = options.LayoutOrder or 0,
		Theme = { BackgroundColor3 = variant.looks.Idle[1] },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, if options.Text then 12 else 6),
		Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})

	local icon
	if options.Icon then
		icon = Icons.create({ Icon = options.Icon, Color = variant.text }, 16, { LayoutOrder = 1, Parent = button })
	end
	local label
	if options.Text then
		label = Factory.text({
			Name = "Label",
			Text = options.Text,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, height),
			TextTruncate = if options.Width then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = button,
			Theme = { TextColor3 = variant.text },
		}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	end

	Interact.fill(button, variant.looks)
	Interact.press(button, 0.97)
	Interact.watch(button, function(state, animate)
		local token = if state == "Disabled" then "TextDisabled" else variant.text
		if label then
			Interact.recolor(label, { TextColor3 = token }, if animate then Interact.duration(state) else nil)
		end
		if icon and animate then
			Icons.tint(icon, token)
		end
	end)

	if options.Callback then
		button.Activated:Connect(function()
			Util.safeCall(options.Callback)
		end)
	end
	return button, label
end

function Button.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, {
		Id = options.Id,
		Title = options.Label,
		Description = options.Description,
		LayoutOrder = options.LayoutOrder,
	}), Button)
	self.options = options
	self.Instance:SetAttribute("NoWindowDrag", true)

	local button, label = Button.make({
		Text = options.Title or "Button",
		Icon = options.Icon,
		Variant = options.Variant,
	})
	button.Parent = self.widget
	self.button, self.label = button, label

	if options.Label == nil then
		self.widget.Size = UDim2.fromScale(1, 0)
		self.widget:FindFirstChildOfClass("UIListLayout").HorizontalAlignment =
			if options.Align == "Right" then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
	end

	self.cleanup:connect(button.Activated, function()
		if not self.disabled then
			Util.safeCall(options.Callback)
		end
	end)

	self:register("button")
	return self
end

function Button:searchTitle(): string
	local options, ctx = self.options, self.ctx
	local title = options.Label or options.Title or "Action"
	return options.SearchTitle or (if ctx.cardTitle then `{ctx.cardTitle}: {title}` else title)
end

function Button:register()
	local options = self.options
	if options.Searchable == false then
		return
	end
	local title = options.Label or options.Title
	if (title == nil or string.lower(title) == "open" or string.lower(title) == "button") and not options.SearchTitle and options.Searchable ~= true then
		return
	end
	local ctx = self.ctx
	self.registryKey = options._SearchId or `{ctx.searchId}/control:{options.Id or options.LayoutOrder or title}`
	self.cleanup:add(ctx.registry:add({
		id = self.registryKey,
		kind = "control",
		title = self:searchTitle(),
		subtitle = ctx.searchPath,
		keywords = `button {options.Keywords or ""}`,
		aliases = options.Aliases,
		icon = options.Icon or "cursor",
		activate = function()
			if ctx.locate then
				ctx.locate(self.Instance)
			end
		end,
		visible = function()
			return self.visible
		end,
	}))
end

function Button:SetText(text: string)
	self.options.Label = text
	if self.registryKey then
		self.ctx.registry:update(self.registryKey, { title = self:searchTitle() })
	end
	if self.label then
		self.label.Text = text
	end
end

function Button:GetValue()
	return nil
end

function Button:SetValue() end

return Button

end

-- Components/ButtonRow
loaders[nodes["Components/ButtonRow"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local Button = require(script.Parent.Button)
local Display = require(script.Parent.Display)

local LINE_GAP = 6

-- Several related actions on one line instead of one row each. Buttons wrap when the card gets narrow.
local ButtonRow = Control.extend("ButtonRow")
ButtonRow.dimsWhenDisabled = true

export type Options = {
	Id: string?,
	Label: string?,
	Description: string?,
	Align: ("Left" | "Right")?,
	Buttons: { { Title: string, Icon: string?, Variant: string?, Tooltip: string?, Callback: (() -> ())? } },
}

function ButtonRow.new(ctx, parent, options)
	assert(type(options.Buttons) == "table", "ButtonRow needs a Buttons list")
	local self = setmetatable(Control.new(ctx, parent, {
		Id = options.Id,
		Title = options.Label,
		Description = options.Description,
		LayoutOrder = options.LayoutOrder,
	}, true), ButtonRow)
	self.options = options
	self.buttons = {}
	self.Instance:SetAttribute("NoWindowDrag", true)

	local layout = self.widget:FindFirstChildOfClass("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = if options.Align == "Right" then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Padding = UDim.new(0, 8)
	layout.Wraps = true

	for index, spec in options.Buttons do
		-- The slot is taller than its button so wrapped lines keep a gap between them.
		local slot = Factory.new("Frame", {
			Name = spec.Title or "Button",
			Size = UDim2.fromOffset(0, 28 + LINE_GAP),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Parent = self.widget,
		})
		local button = Button.make({ Text = spec.Title, Icon = spec.Icon, Variant = spec.Variant })
		button.Parent = slot
		self.cleanup:connect(button.Activated, function()
			if not self.disabled then
				Util.safeCall(spec.Callback)
			end
		end)
		if spec.Tooltip then
			self.cleanup:add(Display.tooltip(ctx.popups, button, spec.Tooltip))
		end
		self.buttons[index] = button
	end

	return self
end

function ButtonRow:GetButton(index: number): TextButton?
	return self.buttons[index]
end

function ButtonRow:GetValue()
	return nil
end

function ButtonRow:SetValue() end

return ButtonRow

end

-- Components/Card
loaders[nodes["Components/Card"]] = function(script, require)
local UserInputService = game:GetService("UserInputService")
local Core = script.Parent.Parent.Core
local Overlays = script.Parent.Parent.Overlays
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Sound = require(Core.Sound)
local Util = require(Core.Util)
local PopupManager = require(Overlays.PopupManager)
local Components = script.Parent
local Toggle = require(Components.Toggle)
local Display = require(Components.Display)
local AnimatedImage = require(Components.AnimatedImage)

local CONTROLS = {
	Toggle = require(Components.Toggle),
	Slider = require(Components.Slider),
	Stepper = require(Components.Stepper),
	Segmented = require(Components.Segmented),
	Dropdown = require(Components.Dropdown),
	PrioritySelector = require(Components.PrioritySelector),
	UpdateLog = require(Components.UpdateLog),
	AutoPlay = require(Components.AutoPlayFeature),
	Button = require(Components.Button),
	Input = require(Components.Input),
	Keybind = require(Components.Keybind),
	ColorPicker = require(Components.ColorPicker),
	Label = Display.Label,
	Paragraph = Display.Paragraph,
	Divider = Display.Divider,
	Status = Display.Status,
	Progress = Display.Progress,
	Image = Display.Image,
}

local PAD_X = 14
local ICON = 20
local TOUCH_PIN_SIZE = 48

local Card = {}
Card.__index = Card

export type Options = {
	Id: string?,
	Title: string,
	Description: string?,
	Icon: any?,
	AnimatedIcon: { [string]: any }?,
	Badge: string?,
	BadgeKind: string?,
	Collapsible: boolean?,
	LayoutEditable: boolean?,
	DefaultExpanded: boolean?,
	Toggle: boolean?,
	Default: boolean?,
	Callback: ((boolean) -> ())?,
	Keywords: string?,
	Aliases: (string | { string })?,
	Searchable: boolean?,
	NavigateTo: string?,
	Popover: PopupManager.Policy?,
	Layout: "CompactGrid"?,
	Columns: ("Auto" | number)?,
	UniqueChoices: boolean?,
	Responsive: boolean?,
}

function Card.new(section, options: Options)
	assert(options.NavigateTo == nil or type(options.NavigateTo) == "string", "NavigateTo must be a page ID")
	assert(options.Popover == nil or type(options.Popover) == "table", "Popover must be a table")
	assert(options.Layout == nil or options.Layout == "CompactGrid", "Card.Layout must be CompactGrid")
	assert(options.Columns == nil or options.Columns == "Auto" or options.Columns == 1 or options.Columns == 2 or options.Columns == 3, "Columns must be Auto, 1, 2 or 3")
	assert(options.UniqueChoices == nil or type(options.UniqueChoices) == "boolean", "UniqueChoices must be a boolean")
	assert(options.Responsive == nil or type(options.Responsive) == "boolean", "Responsive must be a boolean")
	local ctx = section.ctx
	if options.Id then
		for _, existing in section.cards or {} do
			assert(existing.options.Id ~= options.Id, `Card id "{options.Id}" already exists in this section`)
		end
	end
	local grid = section.grid
	local glass = grid and ctx.glass == true
	local self = setmetatable({
		section = section,
		options = options,
		cleanup = Cleanup.new(),
		controls = {},
		count = 0,
		visible = true,
		disabled = false,
		grid = grid,
		-- A grid tile is its own surface: frosted glass on an Acrylic window, otherwise solid.
		tileAlpha = if glass then Theme.Glass.Tile else 0.04,
		compactDropdowns = options.Layout == "CompactGrid",
		collapsible = options.Collapsible == true or grid,
	}, Card)
	self.expanded = self.collapsible and not grid and options.DefaultExpanded == true or not self.collapsible

	-- Search hits on a control expand its card before scrolling to it.
	self.ctx = setmetatable({
		searchId = `{ctx.searchId}/card:{options.Id or section.order + 1}`,
		searchPath = `{ctx.searchPath} › {options.Title}`,
		cardTitle = options.Title,
		locate = function(target: GuiObject, after: (() -> ())?)
			if grid then
				ctx.locate(self.Instance, function()
					self:SetExpanded(true)
					if after then
						after()
					end
				end)
				return
			end
			if self.collapsible and not self.expanded then
				self:SetExpanded(true, true)
			end
			ctx.locate(target, after)
		end,
	}, { __index = ctx })

	section.order += 1
	self.Instance = self.cleanup:add(Factory.new("Frame", {
		Name = options.Id or options.Title,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = if grid then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
		BackgroundTransparency = if grid then self.tileAlpha else 1,
		LayoutOrder = section.order,
		ClipsDescendants = grid,
		Parent = section.container,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.list(0, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		if grid then Factory.corner(Theme.get("RadiusCard") - 2) else nil,
		if glass then Factory.rim() elseif grid then Factory.stroke("Border", 0.5) else nil,
	}))
	self.Instance:SetAttribute("NoWindowDrag", self.collapsible or options.NavigateTo ~= nil or options.Toggle == true)

	self:_buildHeader()
	self:_buildBody()

	if options.Toggle then
		self:_buildSwitch()
	end

	self.registryKey = self.ctx.searchId
	if options.Searchable ~= false then
		self.cleanup:add(ctx.registry:add({
			id = self.registryKey,
			kind = "card",
			flagId = self.enabledId,
			title = options.Title,
			subtitle = ctx.searchPath,
			keywords = `{options.Description or ""} {options.Keywords or ""}`,
			aliases = options.Aliases,
			icon = options.Icon or "three-sliders-horizontal",
			state = function()
				return if self.enabledId then (if ctx.store:get(self.enabledId) then "On" else "Off") else nil
			end,
			activate = function()
				self:Focus()
			end,
			visible = function()
				return self.Instance.Visible
			end,
		}))
	end

	section:_refresh()
	return self
end

function Card.newDropdownGroup(section, options)
	options = table.clone(options or {})
	assert(options.DefaultEnabled == nil or type(options.DefaultEnabled) == "boolean", "DefaultEnabled must be a boolean")
	options.Layout = options.Layout or "CompactGrid"
	options.Toggle, options.Collapsible = true, true
	if options.DefaultEnabled ~= nil then options.Default = options.DefaultEnabled end
	local group = Card.new(section, options)
	group.ClassName = "ToggleDropdownGroup"
	return group
end

function Card:_buildHeader()
	local options = self.options
	local grid = self.grid

	local basePadY = if options.Description then 9 else 12
	local headerPad = Factory.padding(math.max(5, math.round(basePadY * Theme.densityFactor())), PAD_X)
	local headerMin = Factory.new("UISizeConstraint", {
		MinSize = Vector2.new(0, math.max(18, math.round(44 * Theme.densityFactor()) - math.round(basePadY * Theme.densityFactor()) * 2)),
	})
	self.cleanup:add(Theme.onDensityChanged(function(_, f)
		local py = math.max(5, math.round(basePadY * f))
		headerPad.PaddingTop = UDim.new(0, py)
		headerPad.PaddingBottom = UDim.new(0, py)
		headerMin.MinSize = Vector2.new(0, math.max(18, math.round(44 * f) - py * 2))
	end))

	local header = Factory.button({
		Name = "Header",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		-- A plain toggle row is one big switch: pressing anywhere on it flips the feature.
		Active = self.collapsible or options.NavigateTo ~= nil or options.Toggle == true,
		Parent = self.Instance,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, {
		headerPad,
		headerMin,
		Factory.list(10, not grid, {
			VerticalAlignment = Enum.VerticalAlignment.Center,
			HorizontalFlex = if grid then nil else Enum.UIFlexAlignment.None,
		}),
		-- Rounds the hover highlight so it follows the group's corners.
		if grid then nil else Factory.corner("LG"),
	})
	self.header = header
	header:SetAttribute("NoWindowDrag", self.collapsible or options.NavigateTo ~= nil or options.Toggle == true)

	if options.AnimatedIcon then
		local anim = AnimatedImage.new(Util.merge(options.AnimatedIcon, { Size = UDim2.fromOffset(ICON + 4, ICON + 4) }))
		anim.Instance.LayoutOrder = 1
		anim.Instance.Parent = header
		self.animation = anim
		self.cleanup:add(anim)
	elseif options.Icon then
		self.icon = Icons.create(options.Icon, ICON - 4, { LayoutOrder = 1, Parent = header })
	end

	local text = Factory.new("Frame", {
		Name = "Text",
		Size = UDim2.fromScale(if grid then 1 else 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = header,
	}, {
		Factory.list(2),
		if grid then nil else Factory.fill(),
	})

	local titleRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = text,
	}, { Factory.list(8, true) })

	self.titleLabel = Factory.text({
		Text = options.Title,
		Typography = "Feature",
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = titleRow,
	}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })

	self.spinner = Icons.create({ Icon = "arrow-spin-clockwise", Color = "TextMuted" }, 14, {
		LayoutOrder = 3,
		Visible = false,
		Parent = titleRow,
	})

	self.descriptionLabel = Factory.text({
		Text = options.Description or "",
		Typography = "Description",
		TextWrapped = true,
		TextTruncate = if grid then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
		Size = UDim2.new(1, 0, 0, if grid then 26 else 0),
		AutomaticSize = if grid then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
		TextYAlignment = Enum.TextYAlignment.Top,
		Visible = options.Description ~= nil,
		LayoutOrder = 2,
		Parent = text,
		Theme = { TextColor3 = "TextSecondary" },
	})

	self.actions = Factory.new("Frame", {
		Name = "Actions",
		Size = UDim2.fromScale(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = header,
	}, { Factory.list(6, true) })

	if grid then
		self.actions.AnchorPoint = Vector2.new(1, 0)
		self.actions.Position = UDim2.new(1, 0, 0, 0)
		local layout = header:FindFirstChildOfClass("UIListLayout")
		layout.Padding = UDim.new(0, 6)
		local top = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, if UserInputService.TouchEnabled then TOUCH_PIN_SIZE else ICON + 4),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = header,
		})
		local icon = self.icon or (self.animation and self.animation.Instance)
		if icon then
			icon.Parent = top
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.fromScale(0, 0.5)
		end
		self.actions.Parent = top
		self.actions.AnchorPoint = Vector2.new(1, 0.5)
		self.actions.Position = UDim2.fromScale(1, 0.5)
	end

	if options.Badge then
		self:SetBadge(options.Badge, options.BadgeKind)
	end

	-- Touch uses the same glyph with a larger independent hit target.
	local winRef = self.section and self.section.page and self.section.page.window
	if options.Pinnable ~= false and options.Searchable ~= false and winRef and winRef.TogglePinCard then
		local touch = UserInputService.TouchEnabled
		local hitSize = if touch then TOUCH_PIN_SIZE else 22
		local pinBtn = Factory.button({
			Name = "PinFavorite",
			Size = UDim2.fromOffset(hitSize, hitSize),
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = self.actions,
			Theme = { BackgroundColor3 = "Accent" },
		}, { Factory.corner("SM") })
		pinBtn:SetAttribute("NoWindowDrag", true)
		local pinIcon = Icons.create({ Icon = "star", Color = "TextMuted" }, 13, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			TextTransparency = 0,
			Parent = pinBtn,
		})
		self.pinButton = pinBtn
		self.pinIcon = pinIcon
		local hoveringHeader = false

		local function paintPin(animate: boolean?)
			local pinned = self.pinned == true
			local dur = if animate then Theme.Motion.Hover else nil
			local show = pinned or hoveringHeader
			Icons.tint(pinIcon, if pinned then "Accent" elseif touch then "TextSecondary" else "TextMuted")
			Animations.tween(pinIcon, { TextTransparency = if pinned or touch then 0 elseif show then 0.25 else 0.78 }, dur)
			Animations.tween(pinBtn, { BackgroundTransparency = if pinned then 0.85 elseif touch then 0.94 else 1 }, dur)
		end
		self._paintPin = paintPin
		paintPin(false)

		self.cleanup:connect(header.MouseEnter, function()
			hoveringHeader = true
			paintPin(true)
		end)
		self.cleanup:connect(header.MouseLeave, function()
			hoveringHeader = false
			paintPin(true)
		end)
		Interact.press(pinBtn, 0.88, self.cleanup)
		self.cleanup:connect(pinBtn.Activated, function()
			Sound.play("pin")
			winRef:TogglePinCard(self)
		end)
	end

	if self.collapsible or options.NavigateTo then
		local chevron = Icons.create(if options.NavigateTo then { Icon = "chevron-small-right", Color = Color3.fromRGB(165, 165, 170) }
			else if grid then "chevron-small-right" else "chevron-small-down", if options.NavigateTo then 16 else 18, {
			Name = "Chevron",
			LayoutOrder = 10,
			Rotation = if options.NavigateTo or self.expanded or grid then 0 else -90,
			Parent = self.actions,
		})
		self.chevron = chevron
	end

	if self.collapsible or options.NavigateTo or options.Toggle then
		if grid then
			-- A tile lights up as a whole; its header only covers the top of it. Glass frosts denser under the pointer.
			local alpha = self.tileAlpha
			Interact.fill(header, {
				Idle = { "Surface", alpha },
				Hover = { "SurfaceHover", math.max(0.04, alpha - 0.12) },
				Press = { "SurfaceActive", math.max(0.04, alpha - 0.2) },
				Disabled = { "Surface", alpha },
			}, self.cleanup, self.Instance)
		else
			Interact.fill(header, Interact.Looks.Row, self.cleanup)
		end
		self.cleanup:connect(header.Activated, function()
			if self.disabled then
				return
			end
			if options.NavigateTo then
				self.section.page.window:SelectPage(options.NavigateTo)
			elseif self.collapsible then
				self:SetExpanded(not self:IsExpanded())
			elseif self.enabledId then
				self.ctx.store:set(self.enabledId, not self.ctx.store:get(self.enabledId))
			end
		end)
	end
end

function Card:_buildBody()
	local holder = Factory.new("Frame", {
		Name = "Body",
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
		Visible = false,
		Parent = self.Instance,
	})
	self.cleanup:add(holder)

	local inner = Factory.new("Frame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = holder,
	}, {
		Factory.list(10),
		Factory.padding(2, PAD_X, 12, if self.icon or self.animation then PAD_X + ICON + 8 else PAD_X),
	})

	self.body, self.content = holder, inner
	if self.compactDropdowns then
		inner:FindFirstChildOfClass("UIListLayout"):Destroy()
		inner:FindFirstChildOfClass("UIPadding"):Destroy()
		inner.Name = "DropdownGridContainer"
		inner.AutomaticSize = Enum.AutomaticSize.None
		Factory.padding(12, PAD_X).Parent = inner
		self.dropdownLayout = Factory.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(10, 12),
			CellSize = UDim2.fromOffset(180, 54),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = inner,
		})
		self.cleanup:connect(inner:GetPropertyChangedSignal("AbsoluteSize"), function() self:_fitDropdownGrid() end)
		-- Fires when a field is shown or hidden; the height itself never depends on rendered measurements.
		self.cleanup:connect(self.dropdownLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
			self:_fitDropdownHeight()
		end)
		self:_fitDropdownGrid()
	end
end

-- Height from columns and visible fields. Reading AbsoluteContentSize instead left a collapsed group (whose
-- layout reports nothing while hidden) at the height of an earlier, narrower layout, with empty rows.
function Card:_fitDropdownHeight()
	local shown = 0
	for _, control in self.controls do
		if control.Instance.Visible then
			shown += 1
		end
	end
	local rows = math.ceil(shown / (self.dropdownColumns or 1))
	local height, gap = math.max(54, self.layoutTileHeight or 0), self.layoutGap or 12
	self.content.Size = UDim2.new(1, 0, 0, if rows > 0 then rows * height + (rows - 1) * gap + 24 else 0)
end

function Card:_fitDropdownGrid()
	local width = math.floor(self.content.AbsoluteSize.X / self.ctx.scale() + 0.001) - PAD_X * 2
	if width <= 0 then return end
	local columns = if width >= 590 then 3 elseif width >= 370 then 2 else 1
	-- Two pixels of hysteresis keep a boundary from oscillating during resize/scale rounding.
	if self.dropdownColumns == 3 and width >= 588 then columns = 3
	elseif self.dropdownColumns == 2 and width >= 368 and width < 590 then columns = 2 end
	if type(self.options.Columns) == "number" then columns = math.min(columns, self.options.Columns) end
	if self.options.Responsive == false and type(self.options.Columns) == "number" then
		columns = math.min(self.options.Columns, math.max(1, math.floor((width + 10) / 180)))
	end
	if self.layoutColumns then columns = math.min(self.layoutColumns, columns) end
	self.dropdownColumns = columns
	local gap, height = self.layoutGap or 10, math.max(54, self.layoutTileHeight or 0)
	local cell = math.max(1, math.floor((width - gap * (columns - 1)) / columns))
	if self.dropdownCell ~= cell or self.dropdownCellHeight ~= height or self.dropdownGap ~= self.layoutGap then
		self.dropdownCell, self.dropdownCellHeight, self.dropdownGap = cell, height, self.layoutGap
		self.dropdownLayout.CellPadding = UDim2.fromOffset(gap, self.layoutGap or 12)
		self.dropdownLayout.CellSize = UDim2.fromOffset(cell, height)
	end
	self.dropdownLayout.FillDirectionMaxCells = columns
	self:_fitDropdownHeight()
end

function Card:_applyLayoutSettings(columns, tileHeight, gap)
	self.layoutColumns, self.layoutTileHeight, self.layoutGap = columns, tileHeight, gap
	self:_fitDropdownGrid()
end

function Card:_buildSwitch()
	local options, store = self.options, self.ctx.store
	local track, render = Toggle.switch()
	track.LayoutOrder = 5
	track.Parent = self.actions
	self.switch = track

	local id, value = store:define(if options.Id then `{options.Id}.enabled` else nil, options.Default == true)
	self.enabledId = id
	render(value)
	self.cleanup:add(store:observe(id, function(on)
		render(on)
		Util.safeCall(options.Callback, on)
	end))
	self.cleanup:add(function()
		store:remove(id)
	end)
	self.cleanup:connect(track.Activated, function()
		if not self.disabled then
			local nextVal = not store:get(id)
			Sound.play(if nextVal then "toggleOn" else "toggleOff")
			store:set(id, nextVal)
		end
	end)
end

function Card:_naturalHeight(): number
	return self.content.AbsoluteSize.Y / self.ctx.scale()
end

function Card:_hasBody(): boolean
	return self.count > 0
end

-- Open bodies auto-size to their content; only the transition uses a measured, fixed height.
function Card:_layoutBody(animate: boolean)
	local holder = self.body
	if self.grid then
		return
	end
	local open = self.expanded and self:_hasBody()
	local token = {}
	self.animToken = token

	local function settle()
		if self.animToken ~= token then
			return
		end
		holder.AutomaticSize = if open then Enum.AutomaticSize.Y else Enum.AutomaticSize.None
		holder.Size = UDim2.new(1, 0, 0, 0)
		holder.Visible = open
	end

	if not animate or Animations.reducedMotion then
		settle()
		return
	end

	local from = holder.AbsoluteSize.Y / self.ctx.scale()
	holder.Visible = true
	holder.AutomaticSize = Enum.AutomaticSize.None
	holder.Size = UDim2.new(1, 0, 0, from)
	local target = if open then self:_naturalHeight() else 0
	local tween = Animations.tween(holder, { Size = UDim2.new(1, 0, 0, target) }, Theme.Motion.Expand, Enum.EasingStyle.Quint)
	if tween then
		tween.Completed:Once(settle)
	else
		settle()
	end
end

function Card:SetExpanded(expanded: boolean, instant: boolean?)
	if not self.collapsible then
		return
	end
	if self.grid then
		if expanded then
			self:_openInspector()
		elseif self.inspector then
			self.inspector.close()
		end
		return
	end
	self.expanded = expanded
	if self.chevron then
		Animations.tween(self.chevron, { Rotation = if expanded then 0 else -90 }, if instant then 0 else Theme.Motion.Expand)
	end
	self:_layoutBody(not instant)
end

function Card:IsExpanded(): boolean
	return if self.grid then self.inspector ~= nil else self.expanded
end

function Card:_openInspector()
	if self.inspector then
		return
	end
	local surface = PopupManager.surface(340, { Name = "CardInspector" })
	Factory.list(0).Parent = surface

	local head = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = surface,
	}, { Factory.padding(14, PAD_X, 10, PAD_X), Factory.list(3) })
	Factory.text({
		Text = self.options.Title,
		Typography = "Feature",
		Size = UDim2.new(1, 0, 0, 20),
		Parent = head,
	})
	if self.options.Description then
		Factory.text({
			Text = self.options.Description,
			Typography = "Description",
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = head,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local content = self.content
	content.Parent = surface
	content.LayoutOrder = 2
	local padding = content:FindFirstChildOfClass("UIPadding")
	local oldLeft = padding.PaddingLeft
	padding.PaddingLeft = UDim.new(0, PAD_X)

	if self.count == 0 then
		Factory.text({
			Name = "Empty",
			Text = "No settings for this feature yet.",
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = -1,
			Parent = content,
			Theme = { TextColor3 = "TextMuted" },
		})
	end

	self.inspector = self.ctx.popups:open({
		content = surface,
		anchor = self.Instance,
		gap = 8,
		group = "feature",
		policy = self.options.Popover,
		onClose = function()
			for _, control in self.controls do
				if control.stopDrag then control.stopDrag() end
			end
			local empty = content:FindFirstChild("Empty")
			if empty then
				empty:Destroy()
			end
			padding.PaddingLeft = oldLeft
			content.Parent = self.body
			self.inspector = nil
		end,
	})
end

function Card:_add(kind: string, options: { [string]: any })
	local class = CONTROLS[kind]
	options = table.clone(options or {})
	local usedChoices
	if options.Id then
		for _, existing in self.controls do
			assert(existing.options.Id ~= options.Id, `Element id "{options.Id}" already exists in this card`)
		end
	end
	if self.compactDropdowns then
		assert(kind == "Dropdown", "CompactGrid groups accept dropdowns only")
		options._CompactGrid = true
	end
	if self.options.UniqueChoices and kind == "Dropdown" then
		assert(options.Multi ~= true, "UniqueChoices requires single-select dropdowns")
		local used = {}
		usedChoices = used
		for _, field in self.controls do used[field:GetValue()] = true end
		if options.Default == nil or used[options.Default] then
			options.Default = nil
			for _, item in options.Options or {} do
				local value = if type(item) == "table" then item.Value else item
				if value ~= nil and not used[value] then options.Default = value break end
			end
			assert(options.Default ~= nil, "UniqueChoices requires an unused option for each slot")
		end
	end
	self.controlOrder = (self.controlOrder or 0) + 1
	options._SearchId = `{self.ctx.searchId}/control:{options.Id or self.controlOrder}`
	options.LayoutOrder = options.LayoutOrder or self.count + 1
	local control
	if kind == "ToggleDropdownGroup" then
		local host = setmetatable({
			ctx = self.ctx, container = self.content, grid = false, order = 0, cards = {},
			_refresh = function() end, _forget = function() end,
		}, { __index = self.section })
		control = Card.newDropdownGroup(host, options)
		control.Instance.LayoutOrder = options.LayoutOrder
	else
		control = class.new(self.ctx, self.content, options)
	end
	self.count += 1
	if self.options.UniqueChoices and kind == "Dropdown" then
		if usedChoices[control:GetValue()] then control:SetValue(options.Default) end
		local setValue = control.SetValue
		control.SetValue = function(field, value)
			local previous = field:GetValue()
			if previous == value then return end
			local valid = false
			for _, item in field.items do
				if (if type(item) == "table" then item.Value else item) == value then valid = true break end
			end
			assert(valid, "UniqueChoices value must be in Options")
			for _, other in self.controls do
				if other ~= field and other:GetValue() == value then
					local canSwap = false
					for _, item in other.items do
						if (if type(item) == "table" then item.Value else item) == previous then canSwap = true break end
					end
					assert(canSwap, "UniqueChoices slots must support the swapped value")
					setValue(other, previous)
					break
				end
			end
			setValue(field, value)
		end
	end
	control.kind = kind
	control.onDestroy = function(c)
		local index = table.find(self.controls, c)
		if index then
			table.remove(self.controls, index)
			self.count -= 1
			if self.compactDropdowns then self:_fitDropdownHeight() end
			self:_layoutBody(false)
		end
	end
	table.insert(self.controls, control)
	local editor = self.ctx.layoutEditor
	if editor and self.layoutKey then
		local gridItem = self.compactDropdowns
		control.layoutKey = editor:register(self.ctx, self.layoutKey .. "/controls",
			`control:{options.Id or self.controlOrder}`, control, {
				Kind = kind, Parent = self.layoutKey, Editable = options.LayoutEditable,
				Width = not gridItem, GridItem = gridItem,
				HeightTarget = if gridItem then nil else (if kind == "Button" then control.button else control.header or control.Instance),
				Button = kind == "Button" and not gridItem,
				GridOwner = if control.compactDropdowns then control else nil,
				OnVisibility = if gridItem then function() self:_fitDropdownHeight() end else nil,
			})
	end
	if self.disabled then
		control:SetDisabled(true)
	end
	if self.compactDropdowns then self:_fitDropdownHeight() end
	self:_layoutBody(false)
	return control
end

function Card:AddToggleDropdownGroup(options)
	return self:_add("ToggleDropdownGroup", options)
end

for kind in CONTROLS do
	Card["Add" .. kind] = function(self, options)
		return self:_add(kind, options)
	end
end

-- Several actions on one wrapping line. Loaded on first use.
function Card:AddButtonRow(options)
	CONTROLS.ButtonRow = CONTROLS.ButtonRow or require(Components.ButtonRow)
	return self:_add("ButtonRow", options)
end

function Card:AddAnimatedImage(options)
	return self:_add("Image", options)
end

function Card:AddAction(options: { Icon: string?, Text: string?, Tooltip: string?, Callback: (() -> ())? })
	local button
	if options.Text then
		button = require(Components.Button).make({ Text = options.Text, Icon = options.Icon, Variant = options.Variant, Callback = options.Callback })
	else
		button = Display.iconButton(options.Icon or "three-dots-horizontal", 26, options.Callback)
	end
	button.LayoutOrder = 4
	button.Parent = self.actions
	if options.Tooltip then
		self.cleanup:add(Display.tooltip(self.ctx.popups, button, options.Tooltip))
	end
	self.cleanup:add(button)
	return button
end

function Card:SetBadge(text: string?, kind: string?)
	if self.badge then
		self.badge:Destroy()
		self.badge = nil
	end
	if text then
		self.badge = Display.badge(text, kind)
		self.badge.LayoutOrder = 2
		self.badge.Parent = self.titleLabel.Parent
	end
end

function Card:SetLoading(loading: boolean)
	self.spinner.Visible = loading
	if self.stopSpin then
		self.stopSpin()
		self.stopSpin = nil
	end
	if loading and self.section.page.window.visible then
		self.stopSpin = Animations.spin(self.spinner)
	end
end

function Card:SetTitle(title: string)
	self.options.Title = title
	self.titleLabel.Text = title
	self.ctx.searchPath = `{self.section.ctx.searchPath} › {title}`
	self.ctx.cardTitle = title
	self.ctx.registry:update(self.registryKey, { title = title })
	for _, control in self.controls do
		if control.ClassName == "ToggleDropdownGroup" then control:SetTitle(control.options.Title) end
		if control.registryKey then
			self.ctx.registry:update(control.registryKey, {
				subtitle = self.ctx.searchPath,
				title = if control.searchTitle then control:searchTitle() else control.options.Title,
			})
		end
	end
end

function Card:SetDescription(description: string?)
	self.options.Description = description
	self.descriptionLabel.Text = description or ""
	self.descriptionLabel.Visible = description ~= nil
	self.ctx.registry:update(self.registryKey, { keywords = `{description or ""} {self.options.Keywords or ""}` })
end

function Card:GetEnabled(): boolean?
	return if self.enabledId then self.ctx.store:get(self.enabledId) else nil
end

function Card:SetEnabled(on: boolean)
	if self.enabledId then
		self.ctx.store:set(self.enabledId, on == true)
	end
end

function Card:IsPinned(): boolean
	return self.pinned == true
end

function Card:SetPinned(pinned: boolean)
	local winRef = self.section and self.section.page and self.section.page.window
	if winRef and winRef.SetCardPinned then
		winRef:SetCardPinned(self, pinned == true)
	else
		self.pinned = pinned == true
		if self._paintPin then self._paintPin(true) end
	end
end

function Card:SetDisabled(disabled: boolean)
	self.disabled = disabled
	self.header.Interactable = not disabled
	if self.switch then
		self.switch.Interactable = not disabled
	end
	Theme.setTextDisabled(self.titleLabel, disabled)
	Theme.setTextDisabled(self.descriptionLabel, disabled)
	if self.icon and self.icon:IsA("TextLabel") then
		Theme.setTextDisabled(self.icon, disabled)
	end
	for _, control in self.controls do
		control:SetDisabled(disabled)
	end
end

function Card:SetVisible(visible: boolean)
	self.visible = visible
	self.Instance.Visible = visible and not self.layoutHidden
	self.section:_refresh()
end

function Card:Focus()
	self.ctx.locate(self.Instance, function()
		if self.collapsible and not self:IsExpanded() then
			self:SetExpanded(true)
		end
	end)
	self:Flash()
end

function Card:Flash()
	local target = if self.grid then self.Instance else self.header
	local rest = if self.grid then self.tileAlpha else 1
	Theme.bind(target, { BackgroundColor3 = "SurfaceActive" })
	target.BackgroundTransparency = 0
	task.delay(0.35, function()
		Animations.tween(target, { BackgroundTransparency = rest }, 0.6)
		task.delay(0.6, function()
			Theme.bind(target, { BackgroundColor3 = if self.grid then "Surface" else "SurfaceHover" })
		end)
	end)
end

function Card:GetControls()
	return table.clone(self.controls)
end

function Card:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	if self.inspector then
		self.inspector.close()
	end
	for i = #self.controls, 1, -1 do
		self.controls[i].onDestroy = nil
		self.controls[i]:Destroy()
	end
	if self.stopSpin then
		self.stopSpin()
	end
	self.cleanup:clean()
	self.section:_forget(self)
	if self.onDestroy then self.onDestroy(self) end
end

return Card

end

-- Components/ColorPicker
loaders[nodes["Components/ColorPicker"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Overlays = script.Parent.Parent.Overlays
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Input = require(Core.Input)
local Util = require(Core.Util)
local PopupManager = require(Overlays.PopupManager)
local Control = require(script.Parent.Control)

local WIDTH = 240
local MAX_RECENT = 8

local recent: { Color3 } = {}

local ColorPicker = Control.extend("ColorPicker")

local function remember(color: Color3)
	for i = #recent, 1, -1 do
		if recent[i]:ToHex() == color:ToHex() then
			table.remove(recent, i)
		end
	end
	table.insert(recent, 1, color)
	recent[MAX_RECENT + 1] = nil
end

local function bar(height: number, order: number, parent: Instance)
	return Factory.button({
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		LayoutOrder = order,
		Parent = parent,
	}, { Factory.corner(height // 2) })
end

local function cursor(parent: Instance, size: number)
	return Factory.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = parent,
	}, {
		Factory.corner(size // 2),
		Factory.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }),
	})
end

local function field(width: number, order: number, parent: Instance)
	local box = Factory.new("Frame", {
		Size = UDim2.fromOffset(width, 26),
		LayoutOrder = order,
		Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("SM"), Factory.padding(0, 8) })
	return Factory.text({
		ClassName = "TextBox",
		Size = UDim2.fromScale(1, 1),
		ClearTextOnFocus = false,
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		Parent = box,
	})
end

function ColorPicker.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), ColorPicker)
	self.hasAlpha = options.Transparency ~= nil

	local swatch = Factory.button({
		Name = "Swatch",
		Size = UDim2.fromOffset(44, 24),
		BackgroundTransparency = 0,
		LayoutOrder = 2,
		Parent = self.widget,
	}, { Factory.corner("SM"), Factory.stroke("Border") })
	self.swatch = swatch

	self.hexLabel = Factory.text({
		Size = UDim2.fromOffset(62, 24),
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Right,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local store = ctx.store
	if self.hasAlpha then
		self.alphaId = store:define(if options.Id then `{options.Id}.transparency` else nil, math.clamp(options.Transparency, 0, 1))
		self.cleanup:add(store:observe(self.alphaId, function(alpha)
			swatch.BackgroundTransparency = alpha
			Util.safeCall(options.Callback, self:GetValue(), alpha)
			if self.renderInspector then
				self.renderInspector()
			end
		end))
		swatch.BackgroundTransparency = store:get(self.alphaId)
		self.cleanup:add(function()
			store:remove(self.alphaId)
		end)
	end

	local callback = options.Callback
	self.options = Util.merge(options, {
		Callback = function(color)
			if callback then
				callback(color, self:GetTransparency())
			end
		end,
	})
	self:bind(options.Default or Color3.new(1, 1, 1), function(color)
		swatch.BackgroundColor3 = color
		self.hexLabel.Text = "#" .. string.upper(color:ToHex())
		if self.renderInspector then
			self.renderInspector()
		end
	end)

	self.cleanup:connect(swatch.Activated, function()
		if self.popup then
			self:Close()
		elseif not self.disabled then
			self:Open()
		end
	end)
	self.cleanup:add(function()
		self:Close()
	end)

	self:register("color picker hex rgb")
	return self
end

function ColorPicker:GetTransparency(): number
	return if self.alphaId then self.ctx.store:get(self.alphaId) else 0
end

function ColorPicker:SetTransparency(alpha: number)
	if self.alphaId then
		self.ctx.store:set(self.alphaId, math.clamp(alpha, 0, 1))
	end
end

function ColorPicker:normalize(value)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "string" then
		local ok, color = pcall(Color3.fromHex, value)
		if ok then
			return color
		end
	end
	return self:GetValue()
end

function ColorPicker:stateText()
	return "#" .. string.upper(self:GetValue():ToHex())
end

function ColorPicker:Open()
	if self.popup then
		return
	end
	local h, s, v = self:GetValue():ToHSV()

	local surface = PopupManager.surface(WIDTH, { Name = "ColorInspector" })
	Factory.list(10).Parent = surface
	Factory.padding(12).Parent = surface

	local sv = Factory.button({
		Size = UDim2.new(1, 0, 0, 140),
		BackgroundTransparency = 0,
		LayoutOrder = 1,
		ClipsDescendants = false,
		Parent = surface,
	}, { Factory.corner("MD") })
	local white = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = sv,
	}, {
		Factory.corner("MD"),
		Factory.new("UIGradient", { Transparency = NumberSequence.new(0, 1) }),
	})
	Factory.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 2,
		Parent = sv,
	}, {
		Factory.corner("MD"),
		Factory.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }),
	})
	white.ZIndex = 1
	local svCursor = cursor(sv, 12)

	local hueBar = bar(14, 2, surface)
	local stops = {}
	for i = 0, 6 do
		table.insert(stops, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6 % 1, 1, 1)))
	end
	Factory.new("UIGradient", { Color = ColorSequence.new(stops), Parent = hueBar })
	local hueCursor = cursor(hueBar, 16)

	local alphaBar, alphaCursor, alphaGradient
	if self.hasAlpha then
		alphaBar = bar(14, 3, surface)
		alphaGradient = Factory.new("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = alphaBar })
		alphaCursor = cursor(alphaBar, 16)
	end

	local inputs = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = surface,
	}, { Factory.list(6, true) })
	local hexBox = field(78, 1, inputs)
	local rgbBoxes = { field(40, 2, inputs), field(40, 3, inputs), field(40, 4, inputs) }
	local alphaBox = if self.hasAlpha then field(40, 5, inputs) else nil

	local recentRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Visible = #recent > 0,
		Parent = surface,
	}, { Factory.list(6, true) })

	local function commit()
		self:SetValue(Color3.fromHSV(h, s, v))
	end

	local function render()
		local color = Color3.fromHSV(h, s, v)
		sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svCursor.Position = UDim2.fromScale(s, 1 - v)
		hueCursor.Position = UDim2.fromScale(h, 0.5)
		if alphaBar then
			alphaBar.BackgroundColor3 = color
			alphaCursor.Position = UDim2.fromScale(self:GetTransparency(), 0.5)
			alphaGradient.Transparency = NumberSequence.new(0, 0.9)
			if not alphaBox:IsFocused() then
				alphaBox.Text = `{math.round((1 - self:GetTransparency()) * 100)}%`
			end
		end
		if not hexBox:IsFocused() then
			hexBox.Text = "#" .. string.upper(color:ToHex())
		end
		local rgb = { color.R, color.G, color.B }
		for i, box in rgbBoxes do
			if not box:IsFocused() then
				box.Text = tostring(math.round(rgb[i] * 255))
			end
		end
	end

	self.renderInspector = function()
		local color = self:GetValue()
		if Color3.fromHSV(h, s, v):ToHex() ~= color:ToHex() then
			h, s, v = color:ToHSV()
		end
		render()
	end

	local function dragArea(area: GuiButton, onPoint: (Vector2) -> ())
		area.InputBegan:Connect(function(input)
			if Input.isPointer(input) then
				self.stopDrag = Input.drag(input, function(point)
					local rel = (point - area.AbsolutePosition) / area.AbsoluteSize
					onPoint(Vector2.new(math.clamp(rel.X, 0, 1), math.clamp(rel.Y, 0, 1)))
				end)
			end
		end)
	end
	dragArea(sv, function(rel)
		s, v = rel.X, 1 - rel.Y
		commit()
		render()
	end)
	dragArea(hueBar, function(rel)
		h = rel.X
		commit()
		render()
	end)
	if alphaBar then
		dragArea(alphaBar, function(rel)
			self:SetTransparency(rel.X)
		end)
	end

	hexBox.FocusLost:Connect(function()
		local text = string.gsub(hexBox.Text, "#", "")
		local ok, color = pcall(Color3.fromHex, text)
		if ok and #text == 6 then
			h, s, v = color:ToHSV()
			commit()
		end
		hexBox.Text = ""
		render()
	end)
	for i, box in rgbBoxes do
		box.FocusLost:Connect(function()
			local color = Color3.fromHSV(h, s, v)
			local rgb = { color.R * 255, color.G * 255, color.B * 255 }
			local n = tonumber(box.Text)
			if n then
				rgb[i] = math.clamp(math.round(n), 0, 255)
				h, s, v = Color3.fromRGB(rgb[1], rgb[2], rgb[3]):ToHSV()
				commit()
			end
			box.Text = ""
			render()
		end)
	end
	if alphaBox then
		alphaBox.FocusLost:Connect(function()
			local n = tonumber((string.gsub(alphaBox.Text, "%%", "")))
			if n then
				self:SetTransparency(1 - math.clamp(n, 0, 100) / 100)
			end
			alphaBox.Text = ""
			render()
		end)
	end

	for i, color in recent do
		local chip = Factory.button({
			Size = UDim2.fromOffset(20, 20),
			BackgroundTransparency = 0,
			BackgroundColor3 = color,
			LayoutOrder = i,
			Parent = recentRow,
		}, { Factory.corner("SM"), Factory.stroke("Border") })
		chip.Activated:Connect(function()
			h, s, v = color:ToHSV()
			commit()
			render()
		end)
	end

	render()
	self.popup = self.ctx.popups:open({
		content = surface,
		anchor = self.swatch,
		align = "right",
		onClose = function()
			if self.stopDrag then
				self.stopDrag()
			end
			remember(self:GetValue())
			self.popup = nil
			self.renderInspector = nil
		end,
	})
end

function ColorPicker:Close()
	if self.popup then
		self.popup.close()
	end
end

return ColorPicker

end

-- Components/Control
loaders[nodes["Components/Control"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Interact = require(Core.Interact)
local Cleanup = require(Core.Cleanup)
local Util = require(Core.Util)

-- How much of a fill survives while its control is disabled.
local DISABLED_OPACITY = 0.45
-- Fill transparency a control had before it was disabled, restored when it is enabled again.
local enabledAlpha = setmetatable({}, { __mode = "k" })

-- Shared base for every control: a row with title/description on the left and a widget on the right.
local Control = {}
Control.__index = Control

export type Context = {
	store: any,
	registry: any,
	popups: any,
	notify: (any) -> (),
	locate: (() -> ())?,
	pageTitle: string?,
	cardTitle: string?,
}

-- clickable: the row itself is a button, so a small widget (a switch) can be operated from anywhere on its row.
function Control.new(ctx: Context, parent: GuiObject, options: { [string]: any }, stacked: boolean?, clickable: boolean?)
	local self = setmetatable({
		ctx = ctx,
		options = options,
		cleanup = Cleanup.new(),
		disabled = false,
		visible = true,
	}, Control)

	local hasText = options.Title ~= nil or options.Description ~= nil
	local row = {
		Name = options.Id or options.Title or "Control",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = options.LayoutOrder or 0,
	}
	if clickable then
		row.AutoButtonColor, row.Text = false, ""
	end
	self.Instance = self.cleanup:add(Factory.new(if clickable then "TextButton" else "Frame", row, {
		Factory.list(if stacked then 8 else 12, not stacked, {
			VerticalAlignment = Enum.VerticalAlignment.Center,
			HorizontalFlex = if stacked then nil else Enum.UIFlexAlignment.None,
		}),
	}))

	if hasText then
		local text = Factory.new("Frame", {
			Name = "Text",
			Size = UDim2.fromScale(if stacked then 1 else 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = self.Instance,
		}, {
			Factory.list(2),
			if stacked then nil else Factory.fill(),
		})

		self.titleLabel = Factory.text({
			Text = options.Title or "",
			Size = UDim2.new(1, 0, 0, 18),
			Visible = options.Title ~= nil,
			LayoutOrder = 1,
			Parent = text,
		})

		self.descriptionLabel = Factory.text({
			Text = options.Description or "",
			Typography = "Description",
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Visible = options.Description ~= nil,
			LayoutOrder = 2,
			Parent = text,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	self.widget = Factory.new("Frame", {
		Name = "Widget",
		Size = if stacked then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 0),
		AutomaticSize = if stacked then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = self.Instance,
	}, {
		Factory.list(8, not stacked, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})

	self.Instance.Parent = parent
	return self
end

-- Binds this control to a store flag. apply(value) renders, called now and on every change.
function Control:bind(default: any, apply: (any) -> ())
	self.Instance:SetAttribute("NoWindowDrag", true)
	local options, store = self.options, self.ctx.store
	local id, value = store:define(options.Id, default)
	self.id = id
	self.cleanup:add(store:observe(id, function(new)
		apply(new)
		Util.safeCall(options.Callback, new)
	end))
	self.cleanup:add(function()
		store:remove(id)
	end)
	apply(value)
	return id
end

function Control:register(kind: string?)
	local options = self.options
	if not options.Title or options.Searchable == false then
		return
	end
	local ctx = self.ctx
	local key = options._SearchId or `{ctx.searchId}/control:{options.Id or options.LayoutOrder or options.Title}`
	self.registryKey = key
	self.cleanup:add(ctx.registry:add({
		id = key,
		kind = "control",
		flagId = self.id,
		title = options.Title,
		subtitle = ctx.searchPath,
		keywords = `{kind or ""} {options.Keywords or ""} {options.Description or ""}`,
		aliases = options.Aliases,
		icon = options.Icon or "three-sliders-horizontal",
		state = function()
			return self:stateText()
		end,
		activate = function()
			if ctx.locate then
				ctx.locate(self.Instance)
			end
		end,
		visible = function()
				return self.Instance.Visible
		end,
	}))
end

function Control:stateText(): string?
	return nil
end

function Control:GetValue(): any
	return if self.id then self.ctx.store:get(self.id) else nil
end

function Control:SetValue(value: any)
	if self.id then
		self.ctx.store:set(self.id, self:normalize(value))
	end
end

function Control:normalize(value: any): any
	return value
end

-- Simple controls set this so their fills fade with their text. Composite workspaces manage their own states.
Control.dimsWhenDisabled = false

local function dimFill(inst: GuiObject, disabled: boolean)
	if disabled then
		local alpha = inst.BackgroundTransparency
		if enabledAlpha[inst] == nil and type(alpha) == "number" and alpha < 1 then
			enabledAlpha[inst] = alpha
			Animations.tween(inst, { BackgroundTransparency = 1 - (1 - alpha) * DISABLED_OPACITY })
		end
	elseif enabledAlpha[inst] ~= nil then
		Animations.tween(inst, { BackgroundTransparency = enabledAlpha[inst] })
		enabledAlpha[inst] = nil
	end
end

function Control:SetDisabled(disabled: boolean)
	self.disabled = disabled
	self.Instance.Interactable = not disabled
	local alpha = if disabled then 0.55 else 0
	local dims = self.dimsWhenDisabled
	for _, inst in self.Instance:GetDescendants() do
		if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
			Theme.setTextDisabled(inst, disabled)
		elseif inst:IsA("ImageLabel") then
			inst.ImageTransparency = alpha
		end
		if dims and inst:IsA("GuiObject") then
			if Interact.painted[inst] then
				-- Painted surfaces show their own Disabled look as soon as they stop being interactable.
				if inst:IsA("GuiButton") then
					inst.Interactable = not disabled
				end
			else
				dimFill(inst, disabled)
			end
		end
	end
end

function Control:SetVisible(visible: boolean)
	self.visible = visible
	self.Instance.Visible = visible and not self.layoutHidden
end

function Control:SetTitle(title: string)
	self.options.Title = title
	if self.registryKey then
		self.ctx.registry:update(self.registryKey, { title = title })
	end
	if self.titleLabel then
		self.titleLabel.Text = title
		self.titleLabel.Visible = true
	end
end

function Control:SetDescription(description: string?)
	self.options.Description = description
	if self.descriptionLabel then
		self.descriptionLabel.Text = description or ""
		self.descriptionLabel.Visible = description ~= nil
	end
end

function Control:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	self.cleanup:clean()
	if self.onDestroy then
		self.onDestroy(self)
	end
end

function Control.extend(name: string)
	local class = setmetatable({}, { __index = Control })
	class.__index = class
	class.ClassName = name
	return class
end

return Control

end

-- Components/Display
loaders[nodes["Components/Display"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local AnimatedImage = require(script.Parent.AnimatedImage)

local Display = {}

local BADGE_TOKENS = {
	Neutral = { "SurfaceActive", "TextSecondary" },
	Success = { "Success", "Success" },
	Warning = { "Warning", "Warning" },
	Danger = { "Danger", "Danger" },
	Accent = { "Accent", "Accent" },
}

function Display.badge(text: string, kind: string?): Frame
	local tokens = BADGE_TOKENS[kind or "Neutral"] or BADGE_TOKENS.Neutral
	local tinted = kind ~= nil and kind ~= "Neutral"
	local badge = Factory.new("Frame", {
		Name = "Badge",
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = if tinted then 0.84 else 0,
		Theme = { BackgroundColor3 = tokens[1] },
	}, {
		Factory.corner("SM"),
		Factory.padding(0, 7),
	})
	Factory.text({
		Name = "Label",
		Text = text,
		Typography = "Badge",
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Parent = badge,
		Theme = { TextColor3 = tokens[2] },
	})
	return badge
end

-- Centred placeholder for a list, page or search with nothing to show: an icon, a line, and what to do next.
function Display.empty(options: { Icon: string?, Title: string, Hint: string?, Height: number? }): Frame
	local frame = Factory.new("Frame", {
		Name = "Empty",
		Size = UDim2.new(1, 0, 0, options.Height or 120),
		BackgroundTransparency = 1,
	}, {
		Factory.list(6, false, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
		Factory.padding(8, 16),
	})
	if options.Icon then
		Icons.create({ Icon = options.Icon, Color = "TextMuted" }, 22, { LayoutOrder = 1, Parent = frame })
	end
	Factory.text({
		Name = "Title",
		Text = options.Title,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 2,
		Parent = frame,
		Theme = { TextColor3 = "TextSecondary" },
	})
	if options.Hint then
		Factory.text({
			Name = "Hint",
			Text = options.Hint,
			Typography = "Description",
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 3,
			Parent = frame,
			Theme = { TextColor3 = "TextMuted" },
		})
	end
	return frame
end

-- Label: title + optional value on the right.
local Label = Control.extend("Label")
Label.dimsWhenDisabled = true
Display.Label = Label

function Label.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Label)
	self.valueLabel = Factory.text({
		Text = options.Value or "",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Visible = options.Value ~= nil,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	})
	return self
end

function Label:SetValue(value: any)
	self.valueLabel.Text = tostring(value)
	self.valueLabel.Visible = value ~= nil
end

function Label:GetValue()
	return self.valueLabel.Text
end

-- Paragraph: wrapped body copy.
local Paragraph = Control.extend("Paragraph")
Display.Paragraph = Paragraph

function Paragraph.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, {
		Title = options.Title,
		LayoutOrder = options.LayoutOrder,
		Description = options.Content or options.Text or "",
	}, true), Paragraph)
	self.options = options
	self.widget.Visible = false
	return self
end

function Paragraph:SetValue(text: string)
	self:SetDescription(text)
end

function Paragraph:GetValue()
	return self.options.Description or self.options.Content or self.options.Text
end

-- Divider
local Divider = Control.extend("Divider")
Display.Divider = Divider

function Divider.new(_ctx, parent, options)
	local self = setmetatable({ options = options, visible = true, cleanup = require(Core.Cleanup).new() }, Divider)
	self.Instance = self.cleanup:add(Factory.new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, 1),
		LayoutOrder = options.LayoutOrder or 0,
		Parent = parent,
		Theme = { BackgroundColor3 = "Border" },
	}))
	self.Instance.BackgroundTransparency = 0.4
	return self
end

function Divider:GetValue()
	return nil
end

-- Status badge row
local Status = Control.extend("Status")
Status.dimsWhenDisabled = true
Display.Status = Status

function Status.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Status)
	self:SetValue(options.Value or "Idle", options.Kind)
	if options.Pin and ctx and ctx.pinStatus then
		local handle = ctx.pinStatus({
			Id = options.Id,
			Title = options.Title or "Status",
			Value = self.text,
			Kind = self.kind,
			Color = options.Color,
			PinToPill = options.PinToPill,
			ShowInCompact = options.ShowInCompact,
		})
		if handle then
			self._islandHandle = handle
			self.cleanup:add(function()
				handle:Remove()
			end)
		end
	end
	return self
end

function Status:SetValue(text: string, kind: string?)
	if self.badge then
		self.badge:Destroy()
	end
	self.text, self.kind = text, kind or self.kind
	self.badge = Display.badge(text, self.kind)
	self.badge.Parent = self.widget
	if self._islandHandle then
		self._islandHandle:SetValue(self.text, self.kind)
	end
end

function Status:GetValue()
	return self.text
end

function Status:stateText()
	return self.text
end

-- Progress bar: Value 0..1 or nil for an indeterminate shimmer.
local Progress = Control.extend("Progress")
Progress.dimsWhenDisabled = true
Display.Progress = Progress

function Progress.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Progress)

	self.percent = Factory.text({
		Size = UDim2.fromOffset(40, 18),
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Right,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	})
	local rail = Factory.new("Frame", {
		Size = UDim2.fromOffset(options.Width or 150, 4),
		LayoutOrder = 2,
		ClipsDescendants = true,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner(2) })
	self.fill = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		Parent = rail,
		Theme = { BackgroundColor3 = options.Color or "Accent" },
	}, { Factory.corner(2) })
	self.cleanup:add(function()
		if self.stopShimmer then self.stopShimmer() end
	end)
	self:SetValue(options.Value)
	return self
end

function Progress:SetValue(value: number?)
	if self.stopShimmer then
		self.stopShimmer()
		self.stopShimmer = nil
	end
	self.value = value
	if value == nil then
		self.percent.Text = ""
		self.fill.Size = UDim2.fromScale(0.3, 1)
		self.fill.Position = UDim2.fromScale(-0.3, 0)
		local tween = game:GetService("TweenService"):Create(
			self.fill,
			TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1),
			{ Position = UDim2.fromScale(1, 0) }
		)
		if not Animations.reducedMotion then
			tween:Play()
		end
		self.stopShimmer = function()
			tween:Cancel()
			self.fill.Position = UDim2.new()
		end
		return
	end
	local alpha = math.clamp(value, 0, 1)
	self.percent.Text = `{math.round(alpha * 100)}%`
	self.fill.Position = UDim2.new()
	Animations.tween(self.fill, { Size = UDim2.fromScale(alpha, 1) }, Theme.Motion.Toggle)
end

function Progress:GetValue()
	return self.value
end

function Progress:stateText()
	return if self.value then `{math.round(self.value * 100)}%` else nil
end

-- Image preview or animated sprite sheet.
local Image = Control.extend("Image")
Display.Image = Image

function Image.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options, true), Image)
	local height = options.Height or 140

	local frame = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		ClipsDescendants = true,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.corner("MD") })

	if options.Columns and options.Frames then
		self.animation = AnimatedImage.new({
			Image = options.Image,
			FrameSize = options.FrameSize,
			Columns = options.Columns,
			Frames = options.Frames,
			FPS = options.FPS,
			Loop = options.Loop,
			Autoplay = options.Autoplay,
			Speed = options.Speed,
			Size = UDim2.fromScale(1, 1),
		})
		self.animation.Instance.Parent = frame
		self.cleanup:add(self.animation)
	else
		Factory.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = options.Image or "",
			ScaleType = options.ScaleType or Enum.ScaleType.Fit,
			Parent = frame,
		})
	end
	return self
end

function Image:Play()
	if self.animation then
		self.animation:Play()
	end
end

function Image:Pause()
	if self.animation then
		self.animation:Pause()
	end
end

function Image:GetValue()
	return self.options.Image
end

-- Tooltip: hover a GuiObject to show text in the overlay layer.
function Display.tooltip(popups, target: GuiObject, text: string): () -> ()
	local open
	local token = 0
	local enter = target.MouseEnter:Connect(function()
		token += 1
		local mine = token
		task.delay(0.45, function()
			if mine ~= token or open or not target:IsDescendantOf(game) then
				return
			end
			local tip = Factory.new("Frame", {
				Size = UDim2.fromOffset(0, 24),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = Theme.Glass.Overlay,
				Theme = { BackgroundColor3 = "SurfaceActive" },
			}, {
				Factory.corner("SM"),
				Factory.stroke("PaletteBorder"),
				Factory.padding(0, 8),
				Factory.new("UISizeConstraint", { MaxSize = Vector2.new(260, 24) }),
			})
			Factory.text({
				Text = text,
				Typography = "Hint",
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				Parent = tip,
			})
			open = popups:open({
				content = tip,
				anchor = target,
				gap = 6,
				shadow = "Small",
				radius = 6,
				onClose = function()
					open = nil
				end,
			})
		end)
	end)
	local leave = target.MouseLeave:Connect(function()
		token += 1
		if open then
			open.close()
		end
	end)
	return function()
		enter:Disconnect()
		leave:Disconnect()
		if open then
			open.close()
		end
	end
end

-- Icon button used in headers and toolbars. Disable it with button.Interactable = false.
function Display.iconButton(icon: any, size: number?, callback: (() -> ())?): TextButton
	local box = size or 26
	local button = Factory.button({
		Name = if type(icon) == "string" then icon else "IconButton",
		Size = UDim2.fromOffset(box, box),
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("SM") })
	local glyph = Icons.create(icon, math.round(box * 0.62), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = button,
	})
	Interact.fill(button, Interact.Looks.Quiet)
	if type(icon) == "string" then
		-- The glyph is created in its resting tint, so only later state changes repaint it.
		Interact.watch(button, function(state, changed)
			if changed then
				Icons.tint(glyph, if state == "Disabled" then "TextDisabled" elseif state == "Idle" then "TextSecondary" else "TextPrimary")
			end
		end)
	end
	if callback then
		button.Activated:Connect(function()
			Util.safeCall(callback)
		end)
	end
	return button
end

return Display

end

-- Components/Dropdown
loaders[nodes["Components/Dropdown"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Overlays = script.Parent.Parent.Overlays
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local PopupManager = require(Overlays.PopupManager)
local Control = require(script.Parent.Control)

local ROW = 30
local MAX_ROWS = 8
-- A multi-select field names up to this many choices, then switches to a count.
local MAX_NAMED = 2

local Dropdown = Control.extend("Dropdown")
Dropdown.dimsWhenDisabled = true

local function label(option: any): string
	return if type(option) == "table" then option.Label or tostring(option.Value) else tostring(option)
end

local function valueOf(option: any): any
	return if type(option) == "table" then option.Value else option
end

function Dropdown.new(ctx, parent, options)
	local compact = options._CompactGrid == true
	local self = setmetatable(Control.new(ctx, parent, options, compact), Dropdown)
	self.items = options.Options or {}
	self.multi = options.Multi == true
	if compact then
		self.Instance.AutomaticSize = Enum.AutomaticSize.None
		self.Instance.Size = UDim2.new(1, 0, 0, 54)
		self.Instance:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 6)
		self.widget.AutomaticSize = Enum.AutomaticSize.None
		self.widget.Size = UDim2.new(1, 0, 0, 32)
		if self.titleLabel then
			self.titleLabel.Size = UDim2.new(1, 0, 0, 16)
			self.titleLabel.FontFace = Theme.Typography.Label.FontFace
			self.titleLabel.TextSize = Theme.Typography.Label.TextSize
			Theme.bind(self.titleLabel, { TextColor3 = "TextSecondary" })
			self.descriptionLabel.Visible = false
		end
	end

	local field = Factory.button({
		Name = "Field",
		Size = if compact then UDim2.new(1, 0, 0, 32) else UDim2.fromOffset(options.Width or 160, 28),
		BackgroundTransparency = 0,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, 8, 0, 10),
	})
	self.field = field

	self.valueLabel = Factory.text({
		Size = UDim2.new(1, -20, 1, 0),
		Parent = field,
	})

	-- Turns over while the menu is open.
	self.chevron = Icons.create("down", 16, {
		Name = "Chevron",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Parent = field,
	})

	Interact.fill(field, Interact.Looks.Control, self.cleanup)

	local default = options.Default
	if self.multi then
		default = if type(default) == "table" then table.clone(default) else {}
	elseif default == nil and self.items[1] ~= nil then
		default = valueOf(self.items[1])
	end
	self:bind(default, function()
		self:_renderValue()
		if self.renderList then
			self.renderList()
		end
	end)

	self.cleanup:connect(field.Activated, function()
		if self.popup then
			self:Close()
		elseif not self.disabled then
			self:Open()
		end
	end)
	self.cleanup:add(function()
		self:Close()
	end)

	self:register("dropdown select")
	return self
end

function Dropdown:_isSelected(value: any): boolean
	local current = self:GetValue()
	if self.multi then
		return table.find(current, value) ~= nil
	end
	return current == value
end

function Dropdown:_renderValue()
	local text = self:stateText()
	-- A long comma list would be cut off mid-word, so the field counts instead.
	if text and self.multi and #self:GetValue() > MAX_NAMED then
		text = `{#self:GetValue()} selected`
	end
	self.valueLabel.Text = text or self.options.Placeholder or "Select"
	Theme.bind(self.valueLabel, { TextColor3 = if text then "TextPrimary" else "TextMuted" })
end

function Dropdown:stateText(): string?
	local current = self:GetValue()
	if self.multi then
		if #current == 0 then
			return nil
		end
		local names = {}
		for _, item in self.items do
			if table.find(current, valueOf(item)) then
				table.insert(names, label(item))
			end
		end
		return table.concat(names, ", ")
	end
	for _, item in self.items do
		if valueOf(item) == current then
			return label(item)
		end
	end
	return if current ~= nil then tostring(current) else nil
end

function Dropdown:normalize(value)
	if self.multi then
		local out = {}
		for _, v in if type(value) == "table" then value else { value } do
			if not table.find(out, v) then
				table.insert(out, v)
			end
		end
		return out
	end
	return value
end

function Dropdown:_choose(item: any)
	local value = valueOf(item)
	if self.multi then
		local current = table.clone(self:GetValue())
		local index = table.find(current, value)
		if index then
			table.remove(current, index)
		else
			table.insert(current, value)
		end
		self:SetValue(current)
	else
		self:SetValue(value)
		self:Close()
	end
end

function Dropdown:Open()
	if self.popup then
		return
	end
	local options = self.options
	local searchable = options.Searchable == true or #self.items > 10
	local width = math.max(self.field.AbsoluteSize.X / self.ctx.popups.scale, if options._CompactGrid then 1 else 200)
	local surface = PopupManager.surface(width, { Name = "DropdownMenu" })
	Factory.list(0).Parent = surface

	local query
	if searchable then
		local bar = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 38),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = surface,
		}, { Factory.padding(0, 12) })
		query = Factory.text({
			ClassName = "TextBox",
			Size = UDim2.fromScale(1, 1),
			Text = "",
			PlaceholderText = "Search options...",
			ClearTextOnFocus = false,
			TextTruncate = Enum.TextTruncate.None,
			Parent = bar,
			Theme = { PlaceholderColor3 = "TextMuted" },
		})
		Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			LayoutOrder = 2,
			Parent = surface,
			Theme = { BackgroundColor3 = "Border" },
		})
	end

	local list = Factory.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 0, ROW),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		LayoutOrder = 3,
		Parent = surface,
		Theme = { ScrollBarImageColor3 = "Border" },
	}, {
		Factory.list(2),
		Factory.padding(6),
	})

	local rows, shown = {}, {}
	local selected = 1

	local function highlight(index: number)
		selected = index
		for i, row in rows do
			if row:IsA("TextButton") then
				Animations.tween(row, { BackgroundTransparency = if i == index then 0 else 1 }, Theme.Motion.Hover)
			end
		end
		-- Keep the highlighted row visible. Absolute values are on-screen pixels; CanvasPosition is unscaled.
		local row = rows[index]
		if row then
			local ratio = self.ctx.popups.scale
			local rowTop = (row.AbsolutePosition.Y - list.AbsolutePosition.Y) / ratio
			local rowBottom = rowTop + row.AbsoluteSize.Y / ratio
			local view = list.AbsoluteWindowSize.Y / ratio
			if rowTop < 0 then
				list.CanvasPosition -= Vector2.new(0, -rowTop + 6)
			elseif rowBottom > view then
				list.CanvasPosition += Vector2.new(0, rowBottom - view + 6)
			end
		end
	end

	local function render()
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		table.clear(shown)

		local text = if query then string.lower(query.Text) else ""
		for _, item in self.items do
			if text == "" or string.find(string.lower(label(item)), text, 1, true) then
				table.insert(shown, item)
			end
		end

		for i, item in shown do
			local row = Factory.button({
				Size = UDim2.new(1, 0, 0, ROW),
				BackgroundTransparency = 1,
				LayoutOrder = i,
				Parent = list,
				Theme = { BackgroundColor3 = "PaletteSelected" },
			}, {
				Factory.corner("SM"),
				Factory.padding(0, 10),
			})
			Factory.text({
				Text = label(item),
				Size = UDim2.new(1, -22, 1, 0),
				Parent = row,
			})
			if self:_isSelected(valueOf(item)) then
				Icons.create({ Icon = "check", Color = "Accent" }, 16, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Parent = row,
				})
			end
			row.MouseEnter:Connect(function()
				highlight(i)
			end)
			row.Activated:Connect(function()
				self:_choose(item)
			end)
			rows[i] = row
		end

		if #shown == 0 then
			rows[1] = Factory.text({
				Text = "No matching options",
				Size = UDim2.new(1, 0, 0, ROW),
				Parent = list,
				Theme = { TextColor3 = "TextMuted" },
			}, { Factory.padding(0, 10) })
		end

		list.Size = UDim2.new(1, 0, 0, math.min(math.max(#shown, 1), MAX_ROWS) * (ROW + 2) + 10)
		highlight(math.clamp(selected, 1, math.max(#shown, 1)))
	end
	self.renderList = render

	for i, item in self.items do
		if self:_isSelected(valueOf(item)) then
			selected = i
			break
		end
	end
	render()

	local stopKeys = Input.listen(function(input)
		if input.KeyCode == Enum.KeyCode.Down then
			highlight(math.min(selected + 1, #shown))
			return true
		elseif input.KeyCode == Enum.KeyCode.Up then
			highlight(math.max(selected - 1, 1))
			return true
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			if shown[selected] then
				self:_choose(shown[selected])
			end
			if self.multi and query then
				task.defer(function()
					if query.Parent then
						query:CaptureFocus()
					end
				end)
			end
			return true
		end
		return false
	end)

	if query then
		query:GetPropertyChangedSignal("Text"):Connect(function()
			selected = 1
			render()
		end)
		task.defer(function()
			if query.Parent then
				query:CaptureFocus()
			end
		end)
	end

	local followWidth
	if options._CompactGrid then
		followWidth = self.field:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			surface.Size = UDim2.fromOffset(math.max(1, math.round(self.field.AbsoluteSize.X / self.ctx.popups.scale)), 0)
		end)
	end
	Animations.tween(self.chevron, { Rotation = 180 }, Theme.Motion.Dropdown)
	self.popup = self.ctx.popups:open({
		content = surface,
		anchor = self.field,
		align = "right",
		onClose = function()
			if followWidth then followWidth:Disconnect() end
			stopKeys()
			self.popup = nil
			self.renderList = nil
			Animations.tween(self.chevron, { Rotation = 0 }, Theme.Motion.Dropdown)
		end,
	})
end

function Dropdown:Close()
	if self.popup then
		self.popup.close()
	end
end

function Dropdown:SetOptions(items: { any }, keepValue: boolean?)
	self.items = items
	if not keepValue then
		if self.multi then
			local kept = {}
			for _, value in self:GetValue() do
				for _, item in items do
					if valueOf(item) == value then
						table.insert(kept, value)
					end
				end
			end
			self:SetValue(kept)
		else
			local found = false
			for _, item in items do
				if valueOf(item) == self:GetValue() then
					found = true
				end
			end
			if not found then
				self:SetValue(if items[1] ~= nil then valueOf(items[1]) else nil)
			end
		end
	end
	self:_renderValue()
	if self.renderList then
		self.renderList()
	end
end

function Dropdown:GetOptions()
	return self.items
end

return Dropdown

end

-- Components/Input
loaders[nodes["Components/Input"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local TextInput = Control.extend("Input")
TextInput.dimsWhenDisabled = true

function TextInput.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), TextInput)

	local box = Factory.new("Frame", {
		Name = "Box",
		Size = UDim2.fromOffset(options.Width or 190, 28),
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, 6, 0, 10),
	})
	-- One outline tells the whole story: faint on hover, accent while typing, red while the value is rejected.
	local stroke = Factory.stroke("Border", 1)
	stroke.Parent = box
	local hovered, focused = false, false
	local function outline()
		local invalid = self.error ~= nil and self.error.Visible
		Theme.bind(stroke, { Color = if invalid then "Danger" elseif focused then "Accent" else "Border" })
		Animations.tween(stroke, {
			Transparency = if invalid or focused then 0.15 elseif hovered then 0.2 else 1,
		}, Theme.Motion.Hover)
	end
	self.outline = outline
	self.cleanup:connect(box.MouseEnter, function()
		hovered = true
		outline()
	end)
	self.cleanup:connect(box.MouseLeave, function()
		hovered = false
		outline()
	end)

	local field = Factory.text({
		ClassName = "TextBox",
		Size = UDim2.new(1, if options.Clearable == false then 0 else -22, 1, 0),
		Text = "",
		PlaceholderText = options.Placeholder or "",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = box,
		Theme = { PlaceholderColor3 = "TextMuted" },
	})
	self.field = field

	local clear
	if options.Clearable ~= false then
		clear = Factory.button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(18, 18),
			Visible = false,
			Parent = box,
		})
		Icons.create({ Icon = "x", Color = "TextMuted" }, 14, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = clear,
		})
		self.cleanup:connect(clear.Activated, function()
			field.Text = ""
			self:_commit("")
		end)
	end

	self.error = Factory.text({
		Typography = "Description",
		Size = UDim2.fromOffset(190, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Visible = false,
		LayoutOrder = 2,
		Parent = self.widget,
		Theme = { TextColor3 = "Danger" },
	})
	self.widget:FindFirstChildOfClass("UIListLayout").FillDirection = Enum.FillDirection.Vertical
	self.widget:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 4)

	self:bind(options.Default or "", function(value)
		if not field:IsFocused() then
			field.Text = value
		end
		if clear then
			clear.Visible = value ~= ""
		end
	end)

	self.cleanup:connect(field.Focused, function()
		focused = true
		outline()
	end)
	self.cleanup:connect(field:GetPropertyChangedSignal("Text"), function()
		if clear then
			clear.Visible = field.Text ~= ""
		end
		if options.Live then
			self:_commit(field.Text)
		end
	end)
	self.cleanup:connect(field.FocusLost, function(enter)
		focused = false
		if enter or not options.SubmitOnEnter then
			self:_commit(field.Text)
		else
			field.Text = self:GetValue()
		end
		if enter then
			Util.safeCall(options.OnSubmit, self:GetValue())
		end
		outline()
	end)

	self:register("input text")
	return self
end

function TextInput:_commit(text: string)
	local validate = self.options.Validate
	if validate then
		local ok, result = pcall(validate, text)
		local message = if ok then (if result == true or result == nil then nil else (if type(result) == "string" then result else "Invalid value")) else "Invalid value"
		self.error.Text = message or ""
		self.error.Visible = message ~= nil
		self.outline()
		if message then
			return
		end
	end
	self:SetValue(text)
end

function TextInput:normalize(value)
	return tostring(value or "")
end

function TextInput:stateText()
	local value = self:GetValue()
	return if value ~= "" then value else nil
end

function TextInput:Focus()
	self.field:CaptureFocus()
end

return TextInput

end

-- Components/Keybind
loaders[nodes["Components/Keybind"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local IGNORED = {
	[Enum.KeyCode.Unknown] = true,
	[Enum.KeyCode.Escape] = true,
	[Enum.KeyCode.Backspace] = true,
	[Enum.KeyCode.Delete] = true,
}

local Keybind = Control.extend("Keybind")
Keybind.dimsWhenDisabled = true

function Keybind.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Keybind)
	self.listening = false

	local chip = Factory.button({
		Name = "Key",
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, 10),
		Factory.new("UISizeConstraint", { MinSize = Vector2.new(54, 26) }),
	})
	self.chip = chip
	Interact.fill(chip, Interact.Looks.Control, self.cleanup)
	-- Lit and breathing while the control waits for a key.
	self.ring = Factory.stroke("Accent", 1)
	self.ring.Parent = chip
	self.cleanup:add(function()
		if self.stopPulse then
			self.stopPulse()
		end
	end)

	self.chipLabel = Factory.text({
		Size = UDim2.fromScale(1, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		Parent = chip,
	})

	local default = options.Default
	if typeof(default) ~= "EnumItem" then
		default = Enum.KeyCode.Unknown
	end
	self:bind(default, function()
		self:_render()
	end)

	self.cleanup:connect(chip.Activated, function()
		if not self.disabled then
			self:_listen(not self.listening)
		end
	end)

	self.cleanup:add(Input.listen(function(input, processed)
		if self.listening then
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				if Input.isPointer(input) and not Input.inside(self.chip, Input.position(input)) then
					self:_listen(false)
				end
				return false
			end
			local key = input.KeyCode
			if key == Enum.KeyCode.Escape then
				self:_listen(false)
			elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.Delete then
				self:_listen(false)
				self:SetValue(Enum.KeyCode.Unknown)
			elseif not IGNORED[key] then
				local reserved = ctx.isReserved and ctx.isReserved(key, self)
				if reserved then
					ctx.notify({ Title = "Key unavailable", Content = `{Input.keyName(key)} is used by {reserved}.`, Kind = "warning" })
				else
					self:_listen(false)
					self:SetValue(key)
				end
			end
			return true
		end

		local key = self:GetValue()
		if not processed and key ~= Enum.KeyCode.Unknown and input.KeyCode == key and options.OnPress then
			Util.safeCall(options.OnPress, key)
		end
		return false
	end))

	self:register("keybind key shortcut")
	return self
end

function Keybind:_listen(on: boolean)
	self.listening = on
	if self.stopPulse then
		self.stopPulse()
		self.stopPulse = nil
	end
	if on then
		-- The loop breathes away from the value it starts at, so settle on the lit ring first.
		Animations.tween(self.ring, { Transparency = 0.1 })
		self.stopPulse = Animations.loop(self.ring, { Transparency = 0.65 }, 0.7)
	else
		Animations.tween(self.ring, { Transparency = 1 }, Theme.Motion.Hover)
	end
	self:_render()
end

function Keybind:_render()
	local key = self:GetValue()
	if self.listening then
		self.chipLabel.Text = "Press a key"
		Theme.bind(self.chipLabel, { TextColor3 = "Accent" })
	else
		self.chipLabel.Text = if key == Enum.KeyCode.Unknown then "None" else Input.keyName(key)
		Theme.bind(self.chipLabel, { TextColor3 = if key == Enum.KeyCode.Unknown then "TextMuted" else "TextPrimary" })
	end
end

function Keybind:normalize(value)
	if typeof(value) == "EnumItem" then
		return value
	end
	if type(value) == "string" then
		local ok, item = pcall(function()
			return Enum.KeyCode[value]
		end)
		if ok then
			return item
		end
	end
	return Enum.KeyCode.Unknown
end

function Keybind:stateText()
	local key = self:GetValue()
	return if key == Enum.KeyCode.Unknown then nil else Input.keyName(key)
end

return Keybind

end

-- Components/Primitives
loaders[nodes["Components/Primitives"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local PopupManager = require(script.Parent.Parent.Overlays.PopupManager)

-- Building blocks shared by the feature workspaces (Auto Play and the like), so a segmented control,
-- stepper, search field, menu or panel looks and behaves the same on every page.
local Primitives = {}

Primitives.HEIGHT = 28

local QUIET_ON_FILL = {
	Idle = { "ControlHover", 1 },
	Hover = { "ControlHover", 0 },
	Press = { "ControlPress", 0 },
	Disabled = { "ControlHover", 1 },
}

local MENU_ROW = {
	Idle = { "PaletteSelected", 1 },
	Hover = { "PaletteSelected", 0 },
	Press = { "SurfaceActive", 0 },
	Disabled = { "PaletteSelected", 1 },
}

local function glyphTint(state: string): string
	return if state == "Disabled" then "TextDisabled" elseif state == "Idle" then "TextSecondary" else "TextPrimary"
end

-- A bordered content panel. glass: frosted over an Acrylic window and edged by the glass rim, like section groups.
function Primitives.panel(props: { [string]: any }?, glass: boolean?): Frame
	local merged = { BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04, Theme = { BackgroundColor3 = "Surface" } }
	for key, value in props or {} do
		merged[key] = value
	end
	return Factory.new("Frame", merged, { Factory.corner("LG"), if glass then Factory.rim() else Factory.stroke("Border", 0.55) })
end

export type SegmentedOptions = {
	Options: { { Id: any, Label: string, Icon: string? } },
	Value: any?,
	Height: number?,
	Name: string?,
	Fill: any?, -- token of the sliding selection
	OnChanged: ((any) -> ())?,
}

-- Mutually exclusive choices with a selection that slides between equal-width segments.
-- Returns { Instance, Set(id, silent?), Get(), SetEnabled(id, enabled) }.
function Primitives.segmented(options: SegmentedOptions)
	local items = options.Options
	local count = math.max(1, #items)
	local height = options.Height or 32

	local root = Factory.new("Frame", {
		Name = options.Name or "Segmented",
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 0.35,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	root:SetAttribute("NoWindowDrag", true)

	local pill = Factory.new("Frame", {
		Name = "Selection",
		Position = UDim2.new(0, 2, 0, 2),
		Size = UDim2.new(1 / count, -4, 1, -4),
		Visible = false,
		Parent = root,
		Theme = { BackgroundColor3 = options.Fill or "ControlHover" },
	}, { Factory.corner("SM") })

	local api = { Instance = root }
	local segments = {}
	local value

	local function paint(animate: boolean)
		local index
		for i, item in items do
			if item.Id == value then
				index = i
			end
		end
		if index then
			local goal = { Position = UDim2.new((index - 1) / count, 2, 0, 2) }
			-- The first placement snaps; after that the selection glides.
			Animations.tween(pill, goal, if animate and pill.Visible then Theme.Motion.Select else nil)
		end
		pill.Visible = index ~= nil
		for i, segment in segments do
			segment.active = i == index
			segment.paint(animate)
		end
	end

	for i, item in items do
		local button = Factory.button({
			Name = tostring(item.Id),
			Position = UDim2.new((i - 1) / count, 0, 0, 0),
			Size = UDim2.new(1 / count, 0, 1, 0),
			ZIndex = 2,
			Parent = root,
		}, {
			Factory.padding(0, 8),
			Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		})
		local icon
		if item.Icon then
			icon = Icons.create({ Icon = item.Icon, Color = "TextSecondary" }, 15, { LayoutOrder = 1, Parent = button })
		end
		local label = Factory.text({
			Name = "Label",
			Text = item.Label,
			Size = UDim2.fromOffset(0, height),
			AutomaticSize = Enum.AutomaticSize.X,
			TextXAlignment = Enum.TextXAlignment.Center,
			LayoutOrder = 2,
			Parent = button,
			Theme = { TextColor3 = "TextSecondary" },
		}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })

		local segment = { button = button, active = false, state = "Idle" }
		function segment.paint(animate: boolean)
			local token = if segment.state == "Disabled" then "TextDisabled"
				elseif segment.active or segment.state ~= "Idle" then "TextPrimary"
				else "TextSecondary"
			Interact.recolor(label, { TextColor3 = token }, if animate then Theme.Motion.Hover else nil)
			if icon and animate then
				Icons.tint(icon, token)
			end
		end
		Interact.watch(button, function(state, animate)
			segment.state = state
			segment.paint(animate)
		end)
		button.Activated:Connect(function()
			api.Set(item.Id)
		end)
		segments[i] = segment
	end

	function api.Set(id: any, silent: boolean?)
		if value == id then
			return
		end
		value = id
		paint(true)
		if not silent then
			Util.safeCall(options.OnChanged, id)
		end
	end

	function api.Get(): any
		return value
	end

	function api.SetEnabled(id: any, enabled: boolean)
		for i, item in items do
			if item.Id == id then
				segments[i].button.Interactable = enabled
			end
		end
	end

	value = if options.Value ~= nil then options.Value else (items[1] and items[1].Id)
	paint(false)
	return api
end

export type StepperOptions = {
	Value: number?,
	Min: number?,
	Max: number?,
	Step: number?,
	Width: number?,
	Height: number?,
	OnChanged: ((number) -> ())?,
}

-- Number field with - and + buttons. The buttons fade at the ends of the range.
-- Returns { Instance, Field, Minus, Plus, Set(value, silent?), Get(), SetRange(min, max), SetDisabled(disabled) }.
function Primitives.stepper(options: StepperOptions)
	local min, max = options.Min or 1, options.Max or 99
	local step = options.Step or 1
	local height = options.Height or Primitives.HEIGHT

	local root = Factory.new("Frame", {
		Name = "Stepper",
		Size = UDim2.fromOffset(options.Width or 104, height),
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	root:SetAttribute("NoWindowDrag", true)

	local function side(name: string, icon: string, alignment: number): TextButton
		local button = Factory.button({
			Name = name,
			AnchorPoint = Vector2.new(alignment, 0),
			Position = UDim2.fromScale(alignment, 0),
			Size = UDim2.fromOffset(height, height),
			Parent = root,
			Theme = { BackgroundColor3 = "ControlHover" },
		}, { Factory.corner("MD") })
		local glyph = Icons.create({ Icon = icon, Color = "TextSecondary" }, 14, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = button,
		})
		Interact.fill(button, QUIET_ON_FILL)
		Interact.watch(button, function(state, changed)
			if changed then
				Icons.tint(glyph, glyphTint(state))
			end
		end)
		return button
	end
	local minus = side("Minus", "minus", 0)
	local plus = side("Plus", "plus-small", 1)

	local field = Factory.text({
		ClassName = "TextBox",
		Name = "Value",
		Position = UDim2.fromOffset(height, 0),
		Size = UDim2.new(1, -height * 2, 1, 0),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Center,
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		Parent = root,
	})

	local api = { Instance = root, Field = field, Minus = minus, Plus = plus, disabled = false }
	local value = min

	local function render()
		-- Formatted to the step's decimals, so 0.1 steps never show float noise like 0.30000000000000004.
		field.Text = Util.format(value, step)
		minus.Interactable = not api.disabled and value > min
		plus.Interactable = not api.disabled and value < max
	end

	local function snap(number: number): number
		return Util.snap(number, min, max, step)
	end

	function api.Set(new: any, silent: boolean?)
		local snapped = snap(tonumber(new) or value)
		if snapped == value then
			render()
			return
		end
		value = snapped
		render()
		if not silent then
			Util.safeCall(options.OnChanged, value)
		end
	end

	function api.Get(): number
		return value
	end

	function api.SetRange(newMin: number, newMax: number, silent: boolean?)
		min, max = newMin, math.max(newMin, newMax)
		local snapped = snap(value)
		if snapped ~= value then
			api.Set(snapped, silent)
		else
			render()
		end
	end

	function api.SetDisabled(disabled: boolean)
		api.disabled = disabled
		field.TextEditable = not disabled
		Theme.setTextDisabled(field, disabled)
		render()
	end

	minus.Activated:Connect(function()
		api.Set(value - step)
	end)
	plus.Activated:Connect(function()
		api.Set(value + step)
	end)
	field.FocusLost:Connect(function()
		api.Set(tonumber(field.Text) or value)
	end)

	value = snap(options.Value or min)
	render()
	return api
end

export type SearchOptions = {
	Placeholder: string?,
	Height: number?,
	Name: string?,
	OnChanged: ((string) -> ())?,
	OnSubmit: ((string) -> ())?,
}

-- Search field with a clear button and a focus ring.
-- Returns { Instance, Box, Set(text), Get(), Focus() }.
function Primitives.search(options: SearchOptions?)
	local config = options or {}
	local height = config.Height or Primitives.HEIGHT

	local root = Factory.new("Frame", {
		Name = config.Name or "Search",
		Size = UDim2.new(1, 0, 0, height),
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	root:SetAttribute("NoWindowDrag", true)
	local ring = Factory.stroke("Accent", 1)
	ring.Parent = root

	Icons.create({ Icon = "magnifying-glass", Color = "TextMuted" }, 14, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 9, 0.5, 0),
		Parent = root,
	})
	local box = Factory.text({
		ClassName = "TextBox",
		Name = "Query",
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.new(1, -58, 1, 0),
		Text = "",
		PlaceholderText = config.Placeholder or "Search",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = root,
		Theme = { PlaceholderColor3 = "TextMuted" },
	})
	local clear = Factory.button({
		Name = "Clear",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
		Visible = false,
		Parent = root,
		Theme = { BackgroundColor3 = "ControlHover" },
	}, { Factory.round() })
	Icons.create({ Icon = "x", Color = "TextMuted" }, 13, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = clear,
	})
	Interact.fill(clear, QUIET_ON_FILL)

	local api = { Instance = root, Box = box }

	box.Focused:Connect(function()
		Animations.tween(ring, { Transparency = 0.2 }, Theme.Motion.Hover)
	end)
	box.FocusLost:Connect(function(enter)
		Animations.tween(ring, { Transparency = 1 }, Theme.Motion.Hover)
		if enter and config.OnSubmit then
			config.OnSubmit(box.Text)
		end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		clear.Visible = box.Text ~= ""
		if config.OnChanged then
			config.OnChanged(box.Text)
		end
	end)
	clear.Activated:Connect(function()
		box.Text = ""
	end)

	function api.Set(text: string)
		box.Text = text
	end

	function api.Get(): string
		return box.Text
	end

	function api.Focus()
		box:CaptureFocus()
	end

	return api
end

export type MenuItem = {
	Text: string?,
	Name: string?,
	Icon: string?,
	Danger: boolean?,
	Disabled: boolean?,
	Checked: boolean?, -- shows a tick column; false keeps the column but hides the tick
	Divider: boolean?,
	Callback: (() -> ())?,
}

-- Small action menu anchored to a button. Choosing a row closes the menu, then runs its callback.
-- Returns the popup handle ({ close }).
function Primitives.menu(popups: any, anchor: GuiObject, items: { MenuItem }, options: { [string]: any }?)
	local config = options or {}
	local surface = PopupManager.surface(config.Width or 188, { Name = config.Name or "Menu" })
	Factory.list(2).Parent = surface
	Factory.padding(4).Parent = surface

	local popup
	for i, item in items do
		if item.Divider then
			Factory.new("Frame", {
				Name = "Divider",
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundTransparency = 0.4,
				LayoutOrder = i,
				Parent = surface,
				Theme = { BackgroundColor3 = "PaletteDivider" },
			})
			continue
		end
		local row = Factory.button({
			Name = item.Name or item.Text or "Item",
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = i,
			Interactable = item.Disabled ~= true,
			Parent = surface,
			Theme = { BackgroundColor3 = "PaletteSelected" },
		}, { Factory.corner("SM") })
		local tone = if item.Disabled then "TextDisabled" elseif item.Danger then "Danger" else "TextPrimary"
		local inset = 10
		if item.Icon or item.Checked ~= nil then
			local glyph = Icons.create({
				Icon = if item.Checked ~= nil then "check" else item.Icon,
				Color = if item.Danger then "Danger" else "TextSecondary",
			}, 15, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 9, 0.5, 0),
				Parent = row,
			})
			if item.Checked == false then
				glyph.Visible = false
			end
			inset = 32
		end
		Factory.text({
			Name = "Label",
			Text = item.Text or "",
			Position = UDim2.fromOffset(inset, 0),
			Size = UDim2.new(1, -inset - 8, 1, 0),
			Parent = row,
			Theme = { TextColor3 = tone },
		})
		Interact.fill(row, MENU_ROW)
		row.Activated:Connect(function()
			if popup then
				popup.close()
			end
			Util.safeCall(item.Callback)
		end)
	end

	popup = popups:open({
		content = surface,
		anchor = anchor,
		align = config.Align or "right",
		gap = config.Gap or 6,
		onClose = config.OnClose,
	})
	return popup
end

return Primitives

end

-- Components/PrioritySelector
loaders[nodes["Components/PrioritySelector"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local PopupManager = require(script.Parent.Parent.Overlays.PopupManager)
local GuiService = game:GetService("GuiService")

local PrioritySelector = Control.extend("PrioritySelector")

-- Shown under the title when the caller gives no description: nothing else says that position means priority.
local HINT = "Highest priority first. Select an item to move it."
-- The position picker lists one row per rank, and scrolls past MAX_ROWS of them.
local PICKER_WIDTH, ROW, ROW_GAP, MAX_ROWS = 240, 30, 4, 8
-- Fills get lighter as the pointer engages them. A picker row starts one step up when it is the current rank.
local RAMP = { "SurfaceHover", "SurfaceActive", "ControlHover", "ControlPress" }
-- Rank beads: a faint tint of the text colour, so they read lighter on dark fills and darker on light ones.
local BEAD, BEAD_TINT, BEAD_ACCENT = 20, 0.9, 0.82

-- A round bead holding a rank number; it widens into a pill when the ranks need two digits.
local function rankBead(parent: Instance, count: number, x: number)
	local width = math.max(BEAD, #tostring(count) * 7 + 10)
	local bead = Factory.new("Frame", {
		Name = "RankBadge", Size = UDim2.fromOffset(width, BEAD), BackgroundTransparency = BEAD_TINT,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, x, 0.5, 0), Parent = parent,
		Theme = { BackgroundColor3 = "TextPrimary" },
	}, { Factory.round() })
	local label = Factory.text({
		Name = "Rank", Size = UDim2.fromScale(1, 1), Typography = "SectionHeader", Parent = bead,
		TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None,
		Theme = { TextColor3 = "TextSecondary" },
	})
	return bead, label, width
end

-- Accent marks the item being moved (its chip, and its current row in the picker).
local function paintBead(bead: Frame, label: TextLabel, accent: boolean, duration: number?)
	Interact.recolor(bead, { BackgroundColor3 = if accent then "Accent" else "TextPrimary" }, duration)
	Animations.tween(bead, { BackgroundTransparency = if accent then BEAD_ACCENT else BEAD_TINT }, duration)
	Interact.recolor(label, { TextColor3 = if accent then "Accent" else "TextSecondary" }, duration)
end

export type Item = { Id: string, Label: string }
export type Options = {
	Id: string?, Title: string?, Description: string?, Items: { Item | string },
	Default: { string }?, Columns: ("Auto" | number)?,
	OnChanged: (({ string }) -> ())?, Callback: (({ string }) -> ())?,
	LayoutOrder: number?, Searchable: boolean?, Keywords: string?, Aliases: (string | { string })?,
}

local function same(a, b)
	if #a ~= #b then return false end
	for i, id in a do if b[i] ~= id then return false end end
	return true
end

local function array(value)
	assert(type(value) == "table", "Expected an array")
	for key in value do
		assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= #value, "Expected a dense array")
	end
	for i = 1, #value do assert(value[i] ~= nil, "Expected a dense array") end
end

local function itemsOf(items)
	array(items)
	local list, byId = {}, {}
	for _, item in items do
		local id = if type(item) == "string" then item else type(item) == "table" and item.Id
		local label = if type(item) == "string" then item else type(item) == "table" and item.Label
		assert(type(id) == "string" and id ~= "" and type(label) == "string", "Items need a non-empty Id and string Label")
		assert(not byId[id], `Duplicate item id "{id}"`)
		local entry = { Id = id, Label = label }
		byId[id] = entry
		table.insert(list, entry)
	end
	return list, byId
end

function PrioritySelector:_reconcile(order, strict)
	if strict then array(order) end
	local result, seen = {}, {}
	for _, id in if type(order) == "table" then order else {} do
		local valid = type(id) == "string" and self.byId[id] ~= nil and not seen[id]
		assert(not strict or valid, `Unknown or duplicate item id "{tostring(id)}"`)
		if valid then seen[id] = true; table.insert(result, id) end
	end
	for _, item in self.items do
		if not seen[item.Id] then table.insert(result, item.Id) end
	end
	return result
end

function PrioritySelector.new(ctx, parent, options: Options)
	options = table.clone(options or {})
	assert(options.Columns == nil or options.Columns == "Auto" or options.Columns == 1 or options.Columns == 2 or options.Columns == 3, "Columns must be Auto, 1, 2 or 3")
	options.Columns = options.Columns or 2
	for _, key in { "Callback", "OnChanged" } do
		assert(options[key] == nil or type(options[key]) == "function", `{key} must be a function`)
	end
	local items, byId = itemsOf(if options.Items == nil then {} else options.Items)
	local default = PrioritySelector._reconcile({ items = items, byId = byId }, if options.Default == nil then {} else options.Default, true)
	assert(options.Id == nil or (type(options.Id) == "string" and options.Id ~= ""), "Id must be a non-empty string")
	assert(not (ctx.store.defined and ctx.store.defined[options.Id]), "PrioritySelector Id already exists in this window")
	local self = setmetatable(Control.new(ctx, parent, options, true), PrioritySelector)
	self.items, self.byId, self.order = items, byId, {}
	self.itemCleanup = self.cleanup:add(Cleanup.new())
	self.pickerCleanup = self.cleanup:add(Cleanup.new())
	self.cleanup:add(function() if self.stopGesture then self.stopGesture() end end)
	self.Instance:SetAttribute("NoWindowDrag", true)
	self.widget:FindFirstChildOfClass("UIListLayout").HorizontalAlignment = Enum.HorizontalAlignment.Left
	if self.titleLabel then
		self.titleLabel.FontFace = Theme.Typography.Section.FontFace
		self.titleLabel.TextSize = Theme.Typography.Section.TextSize
	end
	if options.Title ~= nil and options.Description == nil then
		self.descriptionLabel.Text, self.descriptionLabel.Visible = HINT, true
	end
	self.grid = Factory.new("Frame", {
		Name = "RankChips", Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1,
		LayoutOrder = 1, Parent = self.widget,
	})
	self.gridLayout = Factory.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(180, 38), CellPadding = UDim2.fromOffset(Theme.get("SpacingSmall"), Theme.get("SpacingSmall")),
		SortOrder = Enum.SortOrder.LayoutOrder, Parent = self.grid,
	})
	self.gridLayout.FillDirectionMaxCells = if type(options.Columns) == "number" then options.Columns else 2
	self.cleanup:connect(self.grid:GetPropertyChangedSignal("AbsoluteSize"), function() self:_fit() end)
	local id, loaded = ctx.store:define(options.Id, default, function(value) return self:_reconcile(value, false) end)
	self.id, self.order = id, table.clone(loaded)
	self.cleanup:add(function() ctx.store:remove(id) end)
	self.cleanup:add(ctx.store:observe(id, function(value)
		if same(value, self.order) then return end
		local before = self.order
		self.order = table.clone(value)
		self:_render()
		self:_flashMove(before)
		if not self.silent then Util.safeCall(options.OnChanged or options.Callback, self:GetOrder()) end
	end))
	self:_buildItems()
	self:register("priority order rank")
	return self
end

function PrioritySelector:_dismiss(restoreFocus)
	if self.destroyed then return end
	self.restoreFocus = restoreFocus
	if self.popup then self.popup.close() end
end

function PrioritySelector:_select(itemId)
	if self.selectedItemId == itemId then self:_dismiss(true); return end
	self:_dismiss(false)
	self.selectedItemId = itemId
	self:_buildPicker()
	self:_render(Theme.Motion.Select)
	self.restoreFocus = nil
	self.popup = self.ctx.popups:open({
		content = self.panel, anchor = self.chips[itemId].button, regions = { self.Instance },
		onClose = function()
			local focused = GuiService.SelectedObject
			local hadFocus = focused and (focused:IsDescendantOf(self.panel) or focused:IsDescendantOf(self.Instance))
			local restore = self.restoreFocus ~= false and hadFocus
			self.popup, self.selectedItemId = nil, nil
			self.panel, self.positions, self.positionLayout = nil, nil, nil
			self.positionButtons, self.panelTitle, self.dismissButton = nil, nil, nil
			self.pickerCleanup:clean()
			if self.stopGesture then self.stopGesture() end
			self.gestureScrolls = nil
			self:_render(Theme.Motion.Select)
			if restore and self.chips[itemId] and self.chips[itemId].button.Parent then
				GuiService.SelectedObject = self.chips[itemId].button
			end
		end,
	})
	self.pickerCleanup:connect(self.popup.uiScale:GetPropertyChangedSignal("Scale"), function() self:_fitPicker() end)
end

function PrioritySelector:_trackPress(button, cleanup)
	(cleanup or self.itemCleanup):connect(button.InputBegan, function(input)
		if self.disabled or not Input.isPointer(input) then return end
		if self.stopGesture then self.stopGesture() end
		self.gestureBlocked = false
		self.gestureScrolls = {}
		local ancestor = button.Parent
		while ancestor do
			if ancestor:IsA("ScrollingFrame") then
				table.insert(self.gestureScrolls, { frame = ancestor, position = ancestor.CanvasPosition })
			end
			ancestor = ancestor.Parent
		end
		local origin = Input.position(input)
		self.stopGesture = Input.drag(input, function(point)
			if (point - origin).Magnitude >= 8 then self.gestureBlocked = true end
		end, function() self.stopGesture = nil end)
	end)
end

function PrioritySelector:_canActivate(input)
	if self.disabled then return false end
	if input and Input.isPointer(input) then
		if self.gestureBlocked then return false end
		for _, scroll in self.gestureScrolls or {} do
			if not scroll.frame.Parent or scroll.frame.CanvasPosition ~= scroll.position then return false end
		end
	end
	return true
end

function PrioritySelector:_buildPicker()
	local padding, gap = Theme.get("SpacingMedium"), Theme.get("SpacingSmall")
	self.panel = PopupManager.surface(PICKER_WIDTH, { Name = "PriorityPositionPicker" })
	self.panel:SetAttribute("ItemId", self.selectedItemId)
	self.panel:SetAttribute("NoWindowDrag", true)
	Factory.padding(padding).Parent = self.panel
	Factory.list(gap).Parent = self.panel
	local header = Factory.new("Frame", {
		Name = "Header", Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1,
		LayoutOrder = 1, Parent = self.panel,
	})
	self.panelTitle = Factory.text({
		Text = `Move {self.byId[self.selectedItemId].Label} to…`, Typography = "Section",
		Size = UDim2.new(1, -34, 1, 0), Parent = header,
	})
	self.dismissButton = Factory.button({
		Name = "DismissPositionPicker", Size = UDim2.fromOffset(28, 28), Selectable = true,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = header,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("SM") })
	Icons.create({ Icon = "x", Color = "TextSecondary" }, 14, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = self.dismissButton,
	})
	Interact.fill(self.dismissButton, Interact.Looks.Quiet, self.pickerCleanup)
	self:_trackPress(self.dismissButton, self.pickerCleanup)
	self.pickerCleanup:connect(self.dismissButton.Activated, function(input)
		if self:_canActivate(input) then self:_dismiss(true) end
	end)
	self.positions = Factory.new("ScrollingFrame", {
		Name = "Positions", Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3, ScrollingDirection = Enum.ScrollingDirection.Y,
		ClipsDescendants = true, LayoutOrder = 2, Parent = self.panel,
		Theme = { ScrollBarImageColor3 = "TextMuted" },
	})
	-- One row per rank, each naming the item that holds it now, so the result of a move is clear before it is made.
	self.positionLayout = Factory.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(PICKER_WIDTH - padding * 2, ROW), CellPadding = UDim2.fromOffset(0, ROW_GAP),
		FillDirectionMaxCells = 1, SortOrder = Enum.SortOrder.LayoutOrder, Parent = self.positions,
	})
	self.positionButtons = {}
	for index = 1, #self.order do
		local position = Factory.button({
			Name = `Position{index}`, LayoutOrder = index, Selectable = true, Parent = self.positions,
			BackgroundTransparency = 0, Theme = { BackgroundColor3 = RAMP[1] },
		}, { Factory.corner("SM") })
		local bead, label, rankWidth = rankBead(position, #self.order, 6)
		label.Text = tostring(index)
		local occupant = Factory.text({
			Name = "Occupant", Position = UDim2.fromOffset(rankWidth + 14, 0),
			Size = UDim2.new(1, -rankWidth - 22, 1, 0), Parent = position, Theme = { TextColor3 = "TextSecondary" },
		})
		self:_trackPress(position, self.pickerCleanup)
		self.pickerCleanup:connect(position.Activated, function(input)
			if self:_canActivate(input) and self.selectedItemId then
				self:Move(self.selectedItemId, index)
				self:_dismiss(true)
			end
		end)
		self.pickerCleanup:connect(position:GetPropertyChangedSignal("GuiState"), function()
			self:_paintPosition(index, Interact.duration(Interact.state(position)))
		end)
		self.positionButtons[index] = { button = position, bead = bead, label = label, occupant = occupant }
	end
	self.pickerCleanup:connect(self.ctx.popups.layer:GetPropertyChangedSignal("AbsoluteSize"), function() self:_fitPicker() end)
	self:_fitPicker()
end

function PrioritySelector:_fitPicker()
	if not self.panel then return end
	local padding, gap = Theme.get("SpacingMedium"), Theme.get("SpacingSmall")
	local count, scale = #self.order, self.ctx.popups.scale
	local bounds = self.ctx.popups.layer.AbsoluteSize
	local width = math.max(1, math.floor(math.min(PICKER_WIDTH, (bounds.X - 16) / scale)))
	local shown = math.min(count, MAX_ROWS)
	local available = math.max(0, (bounds.Y - 16) / scale - padding * 2 - 28 - gap)
	local height = math.min(shown * ROW + math.max(0, shown - 1) * ROW_GAP, available)
	self.positions.ScrollingEnabled = height < count * ROW + math.max(0, count - 1) * ROW_GAP
	local reserve = if self.positions.ScrollingEnabled then 6 else 0
	self.panel.Size = UDim2.fromOffset(width, 0)
	self.positionLayout.CellSize = UDim2.fromOffset(math.max(1, width - padding * 2 - reserve), ROW)
	self.positions.Size = UDim2.new(1, 0, 0, math.floor(height))
end

function PrioritySelector:_fit()
	local width = math.floor(self.grid.AbsoluteSize.X / self.ctx.scale() + 0.001)
	if width > 0 then
		local columns = if width >= 590 then 3 elseif width >= 370 then 2 else 1
		if self.columns == 3 and width >= 588 then columns = 3
		elseif self.columns == 2 and width >= 368 and width < 590 then columns = 2 end
		if type(self.options.Columns) == "number" then columns = math.min(columns, self.options.Columns) end
		self.columns = columns
		self.gridLayout.FillDirectionMaxCells = columns
		local gap = Theme.get("SpacingSmall")
		local cell = math.max(1, math.floor((width - gap * (columns - 1)) / columns))
		if self.cell ~= cell then self.cell = cell; self.gridLayout.CellSize = UDim2.fromOffset(cell, 38) end
	end
	self:_syncHeight()
	if self.panel then self:_fitPicker() end
end

-- Height derives from the item count and columns (rows * 38 + gaps) so it is exact
-- even when the card is collapsed (width 0) or during a UIScale tween.
function PrioritySelector:_syncHeight()
	local columns = math.max(1, self.columns or (if type(self.options.Columns) == "number" then self.options.Columns else 2))
	local rows = math.ceil(#self.items / columns)
	self.grid.Size = UDim2.new(1, 0, 0, rows * 38 + math.max(0, rows - 1) * Theme.get("SpacingSmall"))
end

function PrioritySelector:_buildItems()
	self.itemCleanup:clean()
	self.chips = {}
	for _, item in self.items do
		local chip = self.itemCleanup:add(Factory.button({
			Name = item.Id, Selectable = true, Parent = self.grid,
			BackgroundTransparency = 0, Theme = { BackgroundColor3 = RAMP[2] },
		}, { Factory.corner("MD"), Factory.padding(0, Theme.get("SpacingMedium")) }))
		-- Opaque, and states only change its colour: a translucent stroke doubles up at the rounded corners.
		local border = Factory.stroke("Border")
		border.Parent = chip
		-- The rank bead tints whatever fill the chip has, so it stays legible on every state of it.
		local badge, rank, rankWidth = rankBead(chip, #self.items, 0)
		Factory.text({
			Text = item.Label, Typography = "Control", Position = UDim2.fromOffset(rankWidth + 10, 0),
			Size = UDim2.new(1, -rankWidth - 30, 1, 0), Parent = chip,
		})
		-- Up and down together read as "reorder", where a single down chevron read as a plain dropdown.
		local chevron = Factory.new("Frame", {
			Name = "Reorder", Size = UDim2.fromOffset(12, 18), BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = chip,
		})
		local arrows = {}
		for half, icon in { "chevron-small-up", "chevron-small-down" } do
			arrows[half] = Icons.create({ Icon = icon, Color = "TextMuted" }, 12, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, if half == 1 then -3 else 3),
				Parent = chevron,
			})
		end
		self:_trackPress(chip)
		self.itemCleanup:connect(chip.Activated, function(input)
			if self:_canActivate(input) then self:_select(item.Id) end
		end)
		self.itemCleanup:connect(chip:GetPropertyChangedSignal("GuiState"), function()
			self:_paintChip(item.Id, Interact.duration(Interact.state(chip)))
		end)
		self.chips[item.Id] = { button = chip, badge = badge, rank = rank, border = border, chevron = chevron, arrows = arrows }
	end
	self:_fit()
	self:_render()
	if self.disabled then Control.SetDisabled(self, true) end
end

-- Idle, hover and press each get their own fill; the chip whose picker is open wears an accent outline.
function PrioritySelector:_paintChip(id, duration)
	local chip = self.chips[id]
	local open = id == self.selectedItemId
	local state = chip.button.GuiState
	local level = 2
	if not self.disabled then
		if state == Enum.GuiState.Press then level = 4
		elseif state == Enum.GuiState.Hover then level = 3 end
	end
	Interact.recolor(chip.button, { BackgroundColor3 = RAMP[level] }, duration)
	Animations.tween(chip.button, {
		BackgroundTransparency = if self.disabled then Interact.Looks.Control.Disabled[2] else 0,
	}, duration)
	Interact.recolor(chip.border, { Color = if open then "Accent" else "Border" }, duration)
	paintBead(chip.badge, chip.rank, open, duration)
	local tone = if open then "Accent" else "TextMuted"
	for _, arrow in chip.arrows do
		Interact.recolor(arrow, { TextColor3 = tone }, duration)
	end
end

function PrioritySelector:_paintPosition(index, duration)
	local position = self.positionButtons[index]
	local current = self.selectedItemId ~= nil and self.order[index] == self.selectedItemId
	local state = position.button.GuiState
	local level = if current then 2 else 1
	if not self.disabled then
		if state == Enum.GuiState.Press then level += 2
		elseif state == Enum.GuiState.Hover then level += 1 end
	end
	local occupant = self.byId[self.order[index]]
	position.occupant.Text = if occupant then occupant.Label else ""
	Interact.recolor(position.button, { BackgroundColor3 = RAMP[level] }, duration)
	paintBead(position.bead, position.label, current, duration)
	Interact.recolor(position.occupant, { TextColor3 = if current then "TextPrimary" else "TextSecondary" }, duration)
end

-- A reorder is instant in the grid, so the chip that moved and the chip it displaced light up and ease back.
function PrioritySelector:_flashMove(before)
	if Animations.reducedMotion then return end
	local was = {}
	for index, id in before do was[id] = index end
	local mover, distance = nil, 0
	for index, id in self.order do
		local delta = math.abs(index - (was[id] or index))
		if delta > distance then mover, distance = id, delta end
	end
	if not mover then return end
	local displaced = before[table.find(self.order, mover)]
	-- Deferred so the picker's own dismissal, which repaints every chip, cannot cut the flash short.
	task.defer(function()
		if self.destroyed or self.disabled then return end
		self:_flash(mover, true)
		if displaced ~= mover then self:_flash(displaced, false) end
	end)
end

function PrioritySelector:_flash(id, strong)
	local chip = id and self.chips[id]
	if not chip then return end
	Theme.bind(chip.button, { BackgroundColor3 = RAMP[if strong then 4 else 3] })
	Theme.bind(chip.border, { Color = "Accent" })
	if strong then
		Theme.bind(chip.rank, { TextColor3 = "Accent" })
		Theme.bind(chip.badge, { BackgroundColor3 = "Accent" })
		chip.badge.BackgroundTransparency = BEAD_ACCENT
	end
	self:_paintChip(id, Theme.Motion.Reorder)
end

function PrioritySelector:_render(duration)
	self:_fit()
	for index, id in self.order do
		local chip = self.chips and self.chips[id]
		if chip then
			chip.button.LayoutOrder = index
			chip.rank.Text = tostring(index)
			self:_paintChip(id, duration)
		end
	end
	for index in self.positionButtons or {} do self:_paintPosition(index, duration) end
end

function PrioritySelector:GetOrder(): { string }
	return table.clone(self.order)
end

function PrioritySelector:SetOrder(order: { string }, options: { Silent: boolean }?)
	assert(options == nil or (type(options) == "table" and (options.Silent == nil or type(options.Silent) == "boolean")), "SetOrder options need a boolean Silent")
	local nextOrder = self:_reconcile(order, true)
	if same(nextOrder, self.order) then return end
	self.silent = options and options.Silent == true
	self.ctx.store:set(self.id, nextOrder)
	self.silent = false
end

function PrioritySelector:Move(itemId: string, targetIndex: number)
	assert(self.byId[itemId], "Unknown item Id")
	assert(type(targetIndex) == "number" and targetIndex % 1 == 0 and targetIndex >= 1 and targetIndex <= #self.order, "Target position is out of range")
	local order = self:GetOrder()
	local from = table.find(order, itemId)
	if from == targetIndex then return end
	table.remove(order, from)
	table.insert(order, targetIndex, itemId)
	self:SetOrder(order)
end

function PrioritySelector:SetItems(items: { Item | string })
	local list, byId = itemsOf(items)
	local selected = self.selectedItemId
	self:_dismiss(false)
	self.items, self.byId = list, byId
	local order = self:_reconcile(self.order, false)
	self:_buildItems()
	self:SetOrder(order)
	if selected and byId[selected] and not self.destroyed then self:_select(selected) end
end

function PrioritySelector:SetVisible(visible)
	if not visible then self:_dismiss(false) end
	Control.SetVisible(self, visible)
end

function PrioritySelector:SetDisabled(disabled)
	if disabled then self:_dismiss(false) end
	Control.SetDisabled(self, disabled)
	self:_render()
end

function PrioritySelector:Destroy()
	if self.destroyed then return end
	self:_dismiss(false)
	Control.Destroy(self)
end

function PrioritySelector:stateText(): string
	local labels = {}
	for _, id in self.order do if self.byId[id] then table.insert(labels, self.byId[id].Label) end end
	return table.concat(labels, ", ")
end

PrioritySelector.GetValue = PrioritySelector.GetOrder
PrioritySelector.SetValue = PrioritySelector.SetOrder

return PrioritySelector

end

-- Components/Segmented
loaders[nodes["Components/Segmented"]] = function(script, require)
local Control = require(script.Parent.Control)
local Primitives = require(script.Parent.Primitives)

-- Two to five short, mutually exclusive choices, all visible at once (a Dropdown hides them behind a click).
local Segmented = Control.extend("Segmented")
Segmented.dimsWhenDisabled = true

local HEIGHT = 28
-- Default width per segment; fits about eight characters. Width overrides the whole control.
local SEGMENT = 72

-- Options: { "A", "B" } or { { Value = any, Label = string?, Icon = string? } }.
local function entries(options: { any }): { { Id: any, Label: string, Icon: string? } }
	local list = {}
	for _, item in options do
		local value = if type(item) == "table" then item.Value else item
		assert(value ~= nil, "Segmented options need a Value")
		local label = if type(item) == "table" and item.Label ~= nil then item.Label else tostring(value)
		table.insert(list, { Id = value, Label = label, Icon = if type(item) == "table" then item.Icon else nil })
	end
	return list
end

function Segmented.new(ctx, parent, options)
	local items = entries(options.Options or {})
	assert(#items >= 2 and #items <= 5, "Segmented needs two to five Options")
	assert(options.Width == nil or (type(options.Width) == "number" and options.Width > 0), "Width must be a positive number")
	local self = setmetatable(Control.new(ctx, parent, options), Segmented)
	self.items = items

	-- The flag is read first so the selection starts where it belongs instead of gliding there on creation.
	local choices
	self:bind(self:normalize(options.Default), function(value)
		if choices then
			choices.Set(value, true)
		end
	end)
	choices = Primitives.segmented({
		Name = "Choices",
		Options = items,
		Value = self:GetValue(),
		Height = HEIGHT,
		OnChanged = function(value)
			self:SetValue(value)
		end,
	})
	choices.Instance.Size = UDim2.fromOffset(options.Width or #items * SEGMENT, HEIGHT)
	choices.Instance.LayoutOrder = 1
	choices.Instance.Parent = self.widget
	self.choices = choices

	local labels = {}
	for _, item in items do
		table.insert(labels, item.Label)
	end
	self:register(`segmented choice option {table.concat(labels, " ")}`)
	return self
end

function Segmented:normalize(value)
	for _, item in self.items do
		if item.Id == value then
			return value
		end
	end
	return self.items[1].Id
end

function Segmented:stateText(): string?
	local value = self:GetValue()
	for _, item in self.items do
		if item.Id == value then
			return item.Label
		end
	end
	return nil
end

return Segmented

end

-- Components/Slider
loaders[nodes["Components/Slider"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local TRACK_WIDTH = 150
-- The rail is 4px, but the whole 28px band is draggable.
local HIT_HEIGHT = 28
local THUMB, THUMB_HOVER, THUMB_ACTIVE = 16, 18, 20

local Slider = Control.extend("Slider")
Slider.dimsWhenDisabled = true

function Slider.new(ctx, parent, options)
	local min, max = options.Min or 0, options.Max or 100
	assert(max > min, "Slider Max must be greater than Min")
	local step = options.Step or 1
	local suffix = options.Suffix or ""

	local self = setmetatable(Control.new(ctx, parent, options), Slider)
	self.min, self.max, self.step = min, max, step

	-- Grows to fit long suffixes ("100 studs") instead of truncating them.
	local value = Factory.text({
		Name = "Value",
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	}, { Factory.new("UISizeConstraint", { MinSize = Vector2.new(36, 20) }) })

	local hit = Factory.button({
		Name = "Track",
		Size = UDim2.fromOffset(options.Width or TRACK_WIDTH, HIT_HEIGHT),
		LayoutOrder = 2,
		Parent = self.widget,
	})

	local rail = Factory.new("Frame", {
		Name = "Rail",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 4),
		Parent = hit,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner(2) })

	local fill = Factory.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		Parent = rail,
		Theme = { BackgroundColor3 = options.Color or "Accent" },
	}, { Factory.corner(2) })

	local thumb = Factory.new("Frame", {
		Name = "Thumb",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(THUMB, THUMB),
		Parent = hit,
		Theme = { BackgroundColor3 = "Knob" },
	}, { Factory.round(), Factory.stroke("Shadow", 0.8) })
	self.thumb = thumb
	-- The thumb stays opaque when disabled (see SetDisabled); a see-through thumb would show the rail behind it.
	Interact.own(thumb)

	local dragging = false
	local function render(v: number)
		local alpha = (v - min) / (max - min)
		local duration = if dragging then nil else Theme.Motion.Toggle
		Animations.tween(fill, { Size = UDim2.fromScale(alpha, 1) }, duration)
		Animations.tween(thumb, { Position = UDim2.fromScale(alpha, 0.5) }, duration)
		value.Text = Util.format(v, step) .. suffix
	end

	local pointer = "Idle"
	local function sizeThumb(animate: boolean)
		local size = if dragging then THUMB_ACTIVE elseif pointer == "Hover" or pointer == "Press" then THUMB_HOVER else THUMB
		Animations.tween(thumb, { Size = UDim2.fromOffset(size, size) }, if animate then Theme.Motion.Hover else nil)
		Interact.recolor(value, { TextColor3 = if dragging then "TextPrimary" else "TextSecondary" }, if animate then Theme.Motion.Hover else nil)
	end

	self:bind(Util.snap(options.Default or min, min, max, step), render)

	local function fromPoint(point: Vector2)
		local alpha = math.clamp((point.X - hit.AbsolutePosition.X) / hit.AbsoluteSize.X, 0, 1)
		self:SetValue(min + alpha * (max - min))
	end

	Interact.watch(hit, function(state, animate)
		pointer = state
		sizeThumb(animate)
	end, self.cleanup)

	self.cleanup:connect(hit.InputBegan, function(input)
		if self.disabled or not Input.isPointer(input) then
			return
		end
		if self.stopDrag then self.stopDrag() end
		dragging = true
		sizeThumb(true)
		self.stopDrag = Input.drag(input, fromPoint, function()
			dragging = false
			self.stopDrag = nil
			sizeThumb(true)
		end)
	end)
	self.cleanup:add(function()
		if self.stopDrag then
			self.stopDrag()
		end
	end)

	self:register("slider number")
	return self
end

function Slider:SetDisabled(disabled: boolean)
	Control.SetDisabled(self, disabled)
	Theme.bind(self.thumb, { BackgroundColor3 = if disabled then "TextDisabled" else "Knob" })
end

function Slider:normalize(value)
	return Util.snap(tonumber(value) or self.min, self.min, self.max, self.step)
end

function Slider:stateText()
	return Util.format(self:GetValue(), self.step) .. (self.options.Suffix or "")
end

return Slider

end

-- Components/Stepper
loaders[nodes["Components/Stepper"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local Primitives = require(script.Parent.Primitives)

-- An exact number with - and + buttons, for counts where a slider is too coarse. The field also accepts typing.
local Stepper = Control.extend("Stepper")
Stepper.dimsWhenDisabled = true

function Stepper.new(ctx, parent, options)
	local min, max = options.Min or 0, options.Max or 10
	assert(type(min) == "number" and type(max) == "number" and max > min, "Stepper Max must be greater than Min")
	local step = options.Step or 1
	assert(type(step) == "number" and step > 0, "Stepper Step must be a positive number")
	local self = setmetatable(Control.new(ctx, parent, options), Stepper)
	self.min, self.max, self.step = min, max, step

	-- The flag is read first so the field starts at the saved value.
	local stepper
	self:bind(self:normalize(options.Default or min), function(value)
		if stepper then
			stepper.Set(value, true)
		end
	end)
	stepper = Primitives.stepper({
		Value = self:GetValue(),
		Min = min,
		Max = max,
		Step = step,
		Width = options.Width,
		OnChanged = function(value)
			self:SetValue(value)
		end,
	})
	stepper.Instance.LayoutOrder = 1
	stepper.Instance.Parent = self.widget
	self.stepper = stepper

	if options.Suffix then
		Factory.text({
			Name = "Suffix",
			Text = options.Suffix,
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = self.widget,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	self:register("stepper number count")
	return self
end

function Stepper:normalize(value)
	return Util.snap(tonumber(value) or self.min, self.min, self.max, self.step)
end

-- Control dims the row; the stepper also locks its buttons and field, and frees them by range when enabled.
function Stepper:SetDisabled(disabled: boolean)
	Control.SetDisabled(self, disabled)
	self.stepper.SetDisabled(disabled)
end

function Stepper:stateText(): string
	local suffix = if self.options.Suffix then ` {self.options.Suffix}` else ""
	return Util.format(self:GetValue(), self.step) .. suffix
end

return Stepper

end

-- Components/Toggle
loaders[nodes["Components/Toggle"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Interact = require(Core.Interact)
local Control = require(script.Parent.Control)

local WIDTH, HEIGHT, KNOB = 34, 20, 16
-- While held, the knob stretches toward the side it is about to travel to.
local STRETCH = 5

local Toggle = Control.extend("Toggle")

-- Bare switch, reused by card headers. Returns the button and a render(on) function.
function Toggle.switch(colors: { On: any?, Off: any? }?)
	local onToken = colors and colors.On or "Accent"
	local offToken = colors and colors.Off or "SwitchOff"

	local track = Factory.button({
		Name = "Switch",
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 0,
		Theme = { BackgroundColor3 = offToken },
	}, { Factory.round() })

	local knob = Factory.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(KNOB, KNOB),
		Parent = track,
		Theme = { BackgroundColor3 = "Knob" },
	}, {
		Factory.round(),
		-- A hairline keeps the white knob readable on a light track.
		Factory.stroke("Shadow", 0.86),
	})

	Interact.own(knob)

	local value = false
	local first = true
	local state = "Idle"

	local function layout(duration: number?)
		local width = if state == "Press" then KNOB + STRETCH else KNOB
		Animations.tween(knob, {
			Size = UDim2.fromOffset(width, KNOB),
			Position = if value then UDim2.new(1, -width - 2, 0.5, 0) else UDim2.new(0, 2, 0.5, 0),
		}, duration, Enum.EasingStyle.Quart)
	end

	local function render(on: boolean)
		local duration = if first then nil else Theme.Motion.Toggle
		first = false
		value = on == true
		Interact.recolor(track, { BackgroundColor3 = if value then onToken else offToken }, duration)
		layout(duration)
	end

	Interact.watch(track, function(current, animate)
		state = current
		local duration = if animate then Interact.duration(current) else nil
		Animations.tween(track, {
			BackgroundTransparency = if current == "Disabled" then 0.55 elseif current == "Hover" then 0.12 else 0,
		}, duration)
		Animations.tween(knob, { BackgroundTransparency = if current == "Disabled" then 0.4 else 0 }, duration)
		if animate then
			layout(duration)
		end
	end)

	return track, render
end

function Toggle.new(ctx, parent, options)
	-- The whole row is the hit target; the switch itself is only 34x20.
	local self = setmetatable(Control.new(ctx, parent, options, false, true), Toggle)

	local track, render = Toggle.switch({ On = options.OnColor, Off = options.OffColor })
	track.Parent = self.widget
	self.track = track

	self:bind(options.Default == true, render)
	local function flip()
		if not self.disabled then
			self:SetValue(not self:GetValue())
		end
	end
	self.cleanup:connect(track.Activated, flip)
	self.cleanup:connect(self.Instance.Activated, flip)

	self:register("toggle switch")
	return self
end

function Toggle:normalize(value)
	return value == true
end

function Toggle:stateText()
	return if self:GetValue() then "On" else "Off"
end

return Toggle

end

-- Components/UpdateLog
loaders[nodes["Components/UpdateLog"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Control = require(script.Parent.Control)
local Button = require(script.Parent.Button)
local Display = require(script.Parent.Display)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)

local UpdateLog = Control.extend("UpdateLog")
-- { label, colour token }. The label is written out, so the colour never carries the meaning alone.
local STATUS = {
	added = { "Added", "UpdateAdded" },
	new = { "New", "UpdateAdded" },
	improved = { "Improved", "Accent" },
	changed = { "Changed", "Accent" },
	fixed = { "Fixed", "UpdateFixed" },
	removed = { "Removed", "UpdateRemoved" },
}
-- Every type badge is as wide as the longest label, so entry text lines up in one column.
local MARKER_WIDTH = 66

export type EntryMeta = {
	Feature: string?,
	Target: any?,
	Page: string?,
	Flag: string?,
	ActionText: string?,
	BadgeText: (string | boolean)?,
	Color: any?,
	Callback: (() -> ())?,
}
export type Entry = { Id: number, Type: string, Text: string, Meta: EntryMeta? }
export type Options = {
	Id: string?, Title: string?, Version: string?, Date: string?,
	InitialVisibleCount: number?, Expandable: boolean?, LayoutOrder: number?,
}

local function optionalText(value, name)
	assert(value == nil or type(value) == "string", `{name} must be a string`)
end

function UpdateLog.new(ctx, parent, options: Options)
	options = table.clone(options or {})
	optionalText(options.Title, "Title")
	optionalText(options.Version, "Version")
	optionalText(options.Date, "Date")
	optionalText(options.Id, "Id")
	local limit = if options.InitialVisibleCount == nil then 5 else options.InitialVisibleCount
	assert(type(limit) == "number" and limit % 1 == 0 and limit >= 1 and limit < math.huge, "InitialVisibleCount must be a positive integer")
	assert(options.Expandable == nil or type(options.Expandable) == "boolean", "Expandable must be a boolean")
	local self = setmetatable(Control.new(ctx, parent, { LayoutOrder = options.LayoutOrder }, true), UpdateLog)
	self.options, self.limit = options, limit
	self.entries, self.rows, self.sequence = {}, {}, 0
	-- revealAll trails expanded while the list eases shut: the extra rows stay until they are clipped away.
	self.expanded, self.revealAll = false, false
	self.rowCleanup = self.cleanup:add(Cleanup.new())
	self.Instance.Name = options.Id or "UpdateLog"
	self.Instance:SetAttribute("NoWindowDrag", true)
	local gap = Theme.get("SpacingSmall")
	self.widget:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, gap)
	local header = Factory.new("Frame", {
		Name = "Header", Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1,
		LayoutOrder = 1, Parent = self.widget,
	}, { Factory.list(gap, true) })
	self.titleLabel = Factory.text({
		Text = options.Title or "Update Logs", Typography = "Section", Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1, Parent = header,
	}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	self.countBadge = Display.badge("0")
	self.countBadge.Name, self.countBadge.LayoutOrder, self.countBadge.Parent = "Count", 2, header
	self.countLabel = self.countBadge:FindFirstChild("Label")
	Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1), BackgroundTransparency = 1, LayoutOrder = 3, Parent = header,
	}, { Factory.fill() })
	self.metadata = Factory.text({
		Name = "Metadata", Typography = "Hint", Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 4, Parent = header,
		Theme = { TextColor3 = "TextMuted" },
	}, { Factory.new("UISizeConstraint", { MaxSize = Vector2.new(150, math.huge) }) })
	self.expandButton, self.expandLabel = Button.make({ Text = "View all", Variant = "Ghost", LayoutOrder = 5 })
	self.expandButton.Name, self.expandButton.Selectable, self.expandButton.Parent = "ExpandUpdates", true, header
	-- Points right while collapsed and down while open, like a card's disclosure chevron.
	self.chevron = Icons.create({ Icon = "chevron-small-down", Color = "TextSecondary" }, 14, {
		Name = "Chevron", Rotation = -90, LayoutOrder = 3, Parent = self.expandButton,
	})
	self.cleanup:connect(self.expandButton.Activated, function()
		if not self.disabled then self:SetExpanded(not self.expanded) end
	end)
	Factory.new("Frame", {
		Name = "HeaderDivider", Size = UDim2.new(1, 0, 0, 1), BackgroundTransparency = 0.6,
		LayoutOrder = 2, Parent = self.widget, Theme = { BackgroundColor3 = "Border" },
	})
	self.list = Factory.new("Frame", {
		Name = "Entries", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, ClipsDescendants = true, LayoutOrder = 3, Parent = self.widget,
	})
	self.listLayout = Factory.list(0)
	self.listLayout.Parent = self.list
	self.cleanup:connect(self.listLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
		if self.measured then self.measured(self.listLayout.AbsoluteContentSize.Y / self.ctx.scale()) end
	end)
	self.empty = Factory.text({
		Text = "No updates yet.", Typography = "Description", Size = UDim2.new(1, 0, 0, 34),
		Parent = self.list, Theme = { TextColor3 = "TextMuted" },
	})
	self:_refresh()
	return self
end

function UpdateLog:_showRows()
	for index, row in self.rows do
		row.Visible = self.revealAll or index <= self.limit
	end
end

function UpdateLog:_refresh()
	local count = #self.entries
	self:_showRows()
	self.empty.Visible = count == 0
	self.expandButton.Visible = self.options.Expandable ~= false and count > self.limit
	self.expandLabel.Text = if self.expanded then "Show less" else "View all"
	self.countLabel.Text = tostring(count)
	self.countBadge.Visible, self.countLabel.Visible = count > 0, count > 0
	local metadata = {}
	for _, key in { "Version", "Date" } do
		if self.options[key] and self.options[key] ~= "" then table.insert(metadata, self.options[key]) end
	end
	self.metadata.Text = table.concat(metadata, " · ")
	self.metadata.Visible = #metadata > 0
end

-- Eases the list to a height. `settle` runs when this ease finishes, unless a newer one replaced it.
function UpdateLog:_ease(height: number, settle: () -> ())
	local step = {}
	self.easeStep = step
	local function done()
		if self.easeStep == step then settle() end
	end
	local tween = Animations.tween(self.list, { Size = UDim2.new(1, 0, 0, height) }, Theme.Motion.Expand)
	if tween then
		tween.Completed:Once(done)
	else
		done()
	end
end

-- Entries wrap, so heights are measured rather than computed: the list eases between its laid-out heights
-- and goes back to sizing itself once it gets there.
function UpdateLog:_layoutList(animate: boolean)
	local list = self.list
	local token = {}
	self.layoutToken = token
	self.measured = nil
	local function settle()
		if self.layoutToken ~= token or self.destroyed then return end
		self.measured = nil
		self.revealAll = self.expanded
		self:_showRows()
		list.AutomaticSize = Enum.AutomaticSize.Y
		list.Size = UDim2.fromScale(1, 0)
	end
	-- With nothing beyond the preview there is no height to travel.
	if not animate or Animations.reducedMotion or #self.rows <= self.limit then
		settle()
		return
	end
	local scale = self.ctx.scale()
	list.AutomaticSize = Enum.AutomaticSize.None
	list.Size = UDim2.new(1, 0, 0, list.AbsoluteSize.Y / scale)
	if self.expanded then
		-- The rows being revealed have no height until the layout runs again, so the ease starts when it reports them.
		local started = false
		self.revealAll = true
		self.measured = function(height)
			started = true
			self:_ease(height, settle)
		end
		task.delay(Theme.Motion.Expand, function()
			if not started then settle() end
		end)
	else
		-- Closing ends flush with the last previewed row; the rows below it are hidden once they are clipped away.
		local last = self.rows[self.limit]
		self:_ease((last.AbsolutePosition.Y + last.AbsoluteSize.Y - list.AbsolutePosition.Y) / scale, settle)
	end
end

function UpdateLog:_row(parent, entry, cleanup)
	local status = STATUS[entry.Type]
	local meta = entry.Meta
	local hasAction = type(meta) == "table" and (meta.Feature ~= nil or meta.Target ~= nil or meta.Page ~= nil or meta.Flag ~= nil or type(meta.Callback) == "function")
	local row = cleanup:add(Factory.new("Frame", {
		Name = `Entry{entry.Id}`, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, LayoutOrder = entry.Id, Parent = parent,
	}, {
		Factory.padding(7, 0),
		Factory.list(10, true, { VerticalAlignment = Enum.VerticalAlignment.Center }),
	}))
	row:SetAttribute("EntryId", entry.Id)
	row:SetAttribute("Status", status[1])
	local marker = Factory.new("Frame", {
		Name = "Marker", Size = UDim2.fromOffset(MARKER_WIDTH, 20), BackgroundTransparency = 0.84,
		LayoutOrder = 1, Parent = row, Theme = { BackgroundColor3 = status[2] },
	}, { Factory.corner("SM") })
	Factory.text({
		Name = "Symbol", Text = status[1], Typography = "Hint", Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = marker,
		Theme = { TextColor3 = status[2] },
	})
	local body = Factory.new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = row,
	}, { Factory.fill(), Factory.list(6) })
	Factory.text({
		Name = "Description", Text = entry.Text, Typography = "Control",
		Size = UDim2.new(1, 0, 0, 20), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, RichText = false,
		TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1, Parent = body, Theme = { TextColor3 = "UpdateText" },
	})
	if hasAction and meta then
		local actionLabel = meta.ActionText or (if entry.Type == "added" or entry.Type == "new" then "Check out this new feature" else "Check out this feature")
		local cta = Factory.button({
			Name = "FeatureJump",
			Size = UDim2.fromOffset(0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.85,
			LayoutOrder = 2,
			Parent = body,
			Theme = { BackgroundColor3 = "Accent" },
		}, {
			Factory.corner("SM"),
			Factory.stroke("Accent", 0.56),
			Factory.padding(0, 9),
			Factory.list(5, true),
		})
		Icons.create({ Icon = "tag-sparkle", Color = "Accent" }, 12, { LayoutOrder = 1, Parent = cta })
		Factory.text({
			Text = actionLabel,
			Typography = "Badge",
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = cta,
			Theme = { TextColor3 = "Accent" },
		})
		local arrow = Icons.create({ Icon = "arrow-up-right-from-square", Color = "Accent" }, 11, { LayoutOrder = 3, Parent = cta })
		Interact.press(cta, 0.96, cleanup)
		Interact.watch(cta, function(st, anim)
			local d = if anim then Interact.duration(st) else nil
			Animations.tween(cta, { BackgroundTransparency = if st == "Press" then 0.68 elseif st == "Hover" then 0.75 else 0.85 }, d)
			Icons.tint(arrow, "Accent")
		end, cleanup)
		cleanup:connect(cta.Activated, function()
			if self.ctx and self.ctx.navigateFeature then
				self.ctx.navigateFeature({
					Feature = meta.Feature,
					Target = meta.Target,
					Page = meta.Page,
					Flag = meta.Flag,
					BadgeText = if meta.BadgeText ~= nil then meta.BadgeText else (if entry.Type == "added" or entry.Type == "new" then "NEW" else "UPDATED"),
					Color = meta.Color,
					Callback = meta.Callback,
				})
			else
				Util.safeCall(meta.Callback)
			end
		end)
	end
	return row
end

function UpdateLog:AddEntry(kind: string, text: string, meta: EntryMeta?): number
	assert(not self.destroyed, "UpdateLog is destroyed")
	local norm = string.lower(tostring(kind or "added"))
	assert(STATUS[norm], "Entry type must be added, new, improved, changed, fixed or removed")
	assert(type(text) == "string" and string.find(text, "%S"), "Entry text must be a non-empty string")
	self.sequence += 1
	local entry = { Id = self.sequence, Type = norm, Text = text, Meta = meta }
	table.insert(self.entries, entry)
	table.insert(self.rows, self:_row(self.list, entry, self.rowCleanup))
	self:_refresh()
	if self.disabled then Control.SetDisabled(self, true) end
	return self.sequence
end

function UpdateLog:GetWriters()
	return function(text, meta) return self:AddEntry("added", text, meta) end,
		function(text, meta) return self:AddEntry("fixed", text, meta) end,
		function(text, meta) return self:AddEntry("removed", text, meta) end,
		function(text, meta) return self:AddEntry("improved", text, meta) end
end

function UpdateLog:GetEntries(): { Entry }
	local result = {}
	for _, entry in self.entries do table.insert(result, table.clone(entry)) end
	return result
end

function UpdateLog:Clear()
	assert(not self.destroyed, "UpdateLog is destroyed")
	self.expanded = false
	Animations.tween(self.chevron, { Rotation = -90 })
	self.rowCleanup:clean()
	table.clear(self.entries)
	table.clear(self.rows)
	self:_layoutList(false)
	self:_refresh()
end

function UpdateLog:SetVersion(version: string?)
	assert(not self.destroyed, "UpdateLog is destroyed")
	optionalText(version, "Version")
	self.options.Version = version
	self:_refresh()
end

function UpdateLog:SetExpanded(expanded: boolean)
	assert(not self.destroyed, "UpdateLog is destroyed")
	assert(type(expanded) == "boolean", "Expanded must be a boolean")
	if expanded and self.disabled then return end
	if self.expanded ~= expanded then
		self.expanded = expanded
		Animations.tween(self.chevron, { Rotation = if expanded then 0 else -90 }, Theme.Motion.Expand)
		self:_layoutList(true)
	end
	self:_refresh()
end

function UpdateLog:IsExpanded(): boolean
	return self.expanded
end

function UpdateLog:SetDisabled(disabled: boolean)
	Control.SetDisabled(self, disabled)
	-- The button fades through its own disabled look instead of only greying its label.
	self.expandButton.Interactable = not disabled
end

function UpdateLog:SetTitle(title: string)
	assert(type(title) == "string", "Title must be a string")
	Control.SetTitle(self, title)
	self:_refresh()
end

return UpdateLog

end

-- Core/Animations
loaders[nodes["Core/Animations"]] = function(script, require)
local TweenService = game:GetService("TweenService")

local Animations = { reducedMotion = false }

local running = setmetatable({}, { __mode = "k" })

local function cancel(inst: Instance, goal: { [string]: any })
	local props = running[inst]
	if not props then
		return
	end
	for prop in goal do
		local tween = props[prop]
		if tween then
			tween:Cancel()
			props[prop] = nil
		end
	end
end

-- A newer tween on the same property always wins; no duration (or reduced motion) applies the goal at once.
function Animations.tween(
	inst: Instance,
	goal: { [string]: any },
	duration: number?,
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween?
	cancel(inst, goal)
	if Animations.reducedMotion or not duration or duration <= 0 then
		for prop, value in goal do
			inst[prop] = value
		end
		return nil
	end

	local tween = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
		goal
	)
	local props = running[inst] or {}
	running[inst] = props
	for prop in goal do
		props[prop] = tween
	end
	tween:Play()
	return tween
end

function Animations.spin(inst: GuiObject): () -> ()
	if Animations.reducedMotion then
		return function() end
	end
	inst.Rotation = 0
	local tween = TweenService:Create(inst, TweenInfo.new(0.9, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
	tween:Play()
	return function()
		tween:Cancel()
		inst.Rotation = 0
	end
end

-- Breathes between the current values and `goal` until the returned function is called, which restores the start.
function Animations.loop(inst: Instance, goal: { [string]: any }, period: number?): () -> ()
	if Animations.reducedMotion then
		return function() end
	end
	cancel(inst, goal)
	local start = {}
	for prop in goal do
		start[prop] = inst[prop]
	end
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(period or 0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		goal
	)
	tween:Play()
	local stopped = false
	return function()
		if stopped then
			return
		end
		stopped = true
		tween:Cancel()
		for prop, value in start do
			inst[prop] = value
		end
	end
end

return Animations

end

-- Core/Blur
loaders[nodes["Core/Blur"]] = function(script, require)
local Lighting = game:GetService("Lighting")

local Animations = require(script.Parent.Animations)

-- One shared BlurEffect for every window; each owner asks for a size and the largest wins.
local NAME = "UILibraryBlur"

local Blur = {}

local owners = {}
local effect: BlurEffect?
local created = false
local originalSize = 0
local originalEnabled = false

local function target(): number
	local size = if originalEnabled then originalSize else 0
	for _, s in owners do
		size = math.max(size, s)
	end
	return size
end

local function ensure(): BlurEffect
	if effect and effect.Parent then
		return effect
	end
	local found = Lighting:FindFirstChild(NAME)
	if found and found:IsA("BlurEffect") then
		effect = found
		created = false
		originalSize, originalEnabled = found.Size, found.Enabled
	else
		effect = Instance.new("BlurEffect")
		effect.Name = NAME
		effect.Size = 0
		effect.Parent = Lighting
		created = true
		originalSize, originalEnabled = 0, false
	end
	return effect :: BlurEffect
end

function Blur.set(owner: any, size: number, duration: number?)
	assert(type(size) == "number" and size == size and math.abs(size) < math.huge, "BlurSize must be a finite number")
	local current = ensure()
	owners[owner] = math.clamp(size, 0, 56)
	current.Enabled = true
	Animations.tween(current, { Size = target() }, duration, Enum.EasingStyle.Quad)
end

function Blur.release(owner: any, duration: number?)
	if owners[owner] == nil and next(owners) ~= nil then
		return
	end
	owners[owner] = nil
	local current = effect
	if not current or not current.Parent then
		return
	end
	if next(owners) ~= nil then
		Animations.tween(current, { Size = target() }, duration, Enum.EasingStyle.Quad)
		return
	end
	local function done()
		if next(owners) == nil and effect == current then
			effect = nil
			if created then
				current:Destroy()
			else
				current.Size, current.Enabled = originalSize, originalEnabled
			end
		end
	end
	local tween = Animations.tween(current, { Size = if originalEnabled then originalSize else 0 }, duration, Enum.EasingStyle.Quad)
	if tween then
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				done()
			end
		end)
	else
		done()
	end
end

function Blur.instanceCount(): number
	local count = 0
	for _, child in Lighting:GetChildren() do
		if child.Name == NAME then
			count += 1
		end
	end
	return count
end

return Blur

end

-- Core/Cleanup
loaders[nodes["Core/Cleanup"]] = function(script, require)
local Cleanup = {}
Cleanup.__index = Cleanup

export type Task = RBXScriptConnection | Instance | (() -> ()) | { Destroy: (any) -> () }

function Cleanup.new()
	return setmetatable({ tasks = {} }, Cleanup)
end

function Cleanup:add<T>(task: T): T
	table.insert(self.tasks, task)
	return task
end

function Cleanup:connect(signal: RBXScriptSignal, fn: (...any) -> ()): RBXScriptConnection
	return self:add(signal:Connect(fn))
end

function Cleanup:count(): number
	return #self.tasks
end

function Cleanup:clean()
	local tasks = self.tasks
	for i = #tasks, 1, -1 do
		local task = tasks[i]
		tasks[i] = nil
		local kind = typeof(task)
		if kind == "RBXScriptConnection" then
			task:Disconnect()
		elseif kind == "Instance" then
			task:Destroy()
		elseif kind == "function" then
			task()
		elseif kind == "table" and task.Destroy then
			task:Destroy()
		end
	end
end

Cleanup.Destroy = Cleanup.clean

return Cleanup

end

-- Core/Factory
loaders[nodes["Core/Factory"]] = function(script, require)
local Theme = require(script.Parent.Theme)

local Factory = {}

function Factory.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end

	local parent
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		elseif key == "Theme" then
			Theme.bind(inst, value)
		else
			inst[key] = value
		end
	end

	for _, child in children or {} do
		child.Parent = inst
	end
	inst.Parent = parent
	return inst
end

function Factory.text(props: { [string]: any }, children: { Instance }?): any
	local typography = Theme.Typography[props.Typography or "Control"]
	assert(typography, `Unknown typography "{props.Typography}"`)
	local theme = { TextColor3 = "TextPrimary" }
	for key, value in props.Theme or {} do
		theme[key] = value
	end

	local merged = {
		BackgroundTransparency = 1,
		FontFace = typography.FontFace,
		TextSize = typography.TextSize,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		TextTransparency = 0,
	}
	for key, value in props do
		if key ~= "ClassName" and key ~= "Typography" then
			merged[key] = value
		end
	end
	merged.Theme = theme
	merged.TextScaled = false
	merged.TextSize = math.max(1, math.round(merged.TextSize))

	return Factory.new(props.ClassName or "TextLabel", merged, children)
end

function Factory.button(props: { [string]: any }?, children: { Instance }?): TextButton
	local merged = { AutoButtonColor = false, Text = "", BackgroundTransparency = 1 }
	for key, value in props or {} do
		merged[key] = value
	end
	return Factory.new("TextButton", merged, children)
end

-- radius: pixels, or a corner-scale name ("XS" | "SM" | "MD" | "LG" | "XL" | "Card" | "Control" | "Window").
function Factory.corner(radius: number | string): UICorner
	local corner = Factory.new("UICorner", { CornerRadius = UDim.new(0, 0) })
	Theme.registerCorner(corner, radius)
	return corner
end

function Factory.round(): UICorner
	return Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

function Factory.stroke(token: any?, transparency: number?): UIStroke
	return Factory.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1,
		Transparency = transparency or 0,
		Theme = { Color = token or "Border" },
	})
end

-- Glass edge: a hairline that catches light along the top and dims down the sides (theme token GlassRim, a
-- ColorSequence from top to bottom). Opaque on purpose: Roblox draws a stroke's rounded corners over the ends
-- of its straight edges, so a translucent stroke doubles up at every corner and the corners glow.
function Factory.rim(): UIStroke
	local stroke = Factory.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1,
		-- White, so the gradient's colours show as they are.
		Color = Color3.fromRGB(255, 255, 255),
	})
	Factory.new("UIGradient", { Rotation = 90, Parent = stroke, Theme = { Color = "GlassRim" } })
	return stroke
end

function Factory.padding(top: number, right: number?, bottom: number?, left: number?): UIPadding
	right = right or top
	return Factory.new("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom or top),
		PaddingLeft = UDim.new(0, left or right),
	})
end

function Factory.list(gap: number?, horizontal: boolean?, props: { [string]: any }?): UIListLayout
	local merged = {
		Padding = UDim.new(0, gap or 0),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = if horizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
	}
	for key, value in props or {} do
		merged[key] = value
	end
	return Factory.new("UIListLayout", merged)
end

function Factory.fill(): UIFlexItem
	return Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill })
end

return Factory

end

-- Core/Icons
loaders[nodes["Core/Icons"]] = function(script, require)
local Theme = require(script.Parent.Theme)
local Factory = require(script.Parent.Factory)

-- Builder Icons ships with every Roblox client; icons render as font ligatures.
local FAMILY = "rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json"

local Icons = {}

Icons.Font = {
	Regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	Filled = Font.new(FAMILY, Enum.FontWeight.Bold),
}

Icons.Aliases = {
	settings = "gear",
	general = "gear",
	search = "magnifying-glass",
	home = "house",
	dashboard = "four-squares-grid",
	automation = "two-arrows-loop-clockwise",
	combat = "sword",
	movement = "person-running",
	visuals = "eye",
	misc = "three-dots-horizontal",
	back = "chevron-large-left",
	forward = "chevron-large-right",
	down = "chevron-small-down",
	right = "chevron-small-right",
	close = "x",
	add = "plus-small",
	remove = "minus",
	info = "circle-i",
	success = "circle-check",
	warning = "triangle-exclamation",
	error = "circle-x",
	reset = "arrow-rotate-right",
	delete = "trash-can",
	edit = "pencil",
	color = "paint-brush",
	keybind = "keyboard",
	sidebar = "sidebar",
	maximize = "dual-arrows-to-corners",
	minimize = "minus",
	check = "check-small",
	clear = "circle-x",
	workspace = "three-stacked-squares-tilted",
	-- Builder Icons has no bare "play"; without this the glyph renders empty.
	play = "play-large",
	copy = "two-stacked-squares",
	clipboard = "two-stacked-squares",
	shuffle = "two-arrows-switch-right",
	hop = "two-arrows-switch-right",
	rejoin = "arrow-rotate-right",
	["refresh-cw"] = "arrow-rotate-right",
	refresh = "arrow-rotate-right",
	users = "three-people",
	people = "three-people",
	friends = "two-people",
	["eye-off"] = "eye-slash",
	["user-x"] = "person-circle-slash",
	globe = "globe-simplified",
	link = "chain-link",
	["external-link"] = "arrow-up-right-from-square",
	["arrow-up-right"] = "arrow-up-right-from-square",
	zap = "lightning-bolt",
	bolt = "lightning-bolt",
	sparkles = "tag-sparkle",
	sparkle = "tag-sparkle",
	server = "computer-monitor",
	terminal = "square-code",
	["list-checks"] = "rectangle-list",
	["message-circle"] = "speech-bubble-round",
	stop = "stop-small",
	power = "stop-small",
	theme = "moon",
	teleport = "person-teleport",
	save = "floppy-disk",
	memory = "memory-card",
	fps = "speedometer",
	ping = "wifi-signal-good",
	shield = "shield-check",
	verified = "verified-check",
	star = "star",
	favorite = "star",
	pin = "pin",
	unpin = "pin-slash",
	bookmark = "bookmark",
	sound = "speaker",
	volume = "speaker",
	mute = "speaker-slash",
	folder = "folder",
	config = "folder",
	configs = "folder-tabs",
	palette = "paint-brush",
	wallpaper = "image",
	image = "image",
	weather = "cloud",
	snow = "cloud",
	rain = "cloud",
	stars = "moon-with-stars",
	dust = "tag-sparkle",
	key = "key",
	lock = "lock-closed",
	table = "grid",
	log = "rectangle-list",
	logs = "rectangle-list",
	console = "square-code",
	download = "arrow-down-to-line",
	upload = "arrow-up-from-line",
	export = "arrow-up-from-line",
	import = "arrow-down-to-line",
	density = "three-sliders-horizontal",
	sliders = "two-sliders-horizontal",
}

function Icons.name(icon: string): string
	local alias = Icons.Aliases[string.lower(icon)]
	if alias then
		return alias
	end
	if string.find(icon, "%u") then
		local kebab = string.gsub(icon, "(%l)(%u)", "%1-%2")
		kebab = string.gsub(kebab, "(%d)(%u)", "%1-%2")
		kebab = string.gsub(kebab, "_", "-")
		return string.lower(kebab)
	end
	return icon
end

function Icons.spec(icon: any): { [string]: any }
	if type(icon) == "table" then
		return icon
	end
	return { Icon = icon or "circle", Color = "TextSecondary" }
end

-- Sets an icon's tint whether it rendered as a font glyph or an image.
function Icons.tint(inst: GuiObject, token: any)
	if inst:IsA("TextLabel") then
		Theme.bind(inst, { TextColor3 = token })
	elseif inst:IsA("ImageLabel") then
		Theme.bind(inst, { ImageColor3 = token })
	end
end

function Icons.isImage(icon: any): boolean
	return type(icon) == "string" and (string.find(icon, "^rbxasset") ~= nil or string.find(icon, "^rbxthumb") ~= nil or string.find(icon, "^http") ~= nil)
end

-- spec: "gear" | "rbxassetid://..." | { Icon = "gear", Color = Color3|token, Tile = Color3|token, Filled = bool }
function Icons.create(spec: any, size: number, props: { [string]: any }?): GuiObject
	local options = if type(spec) == "table" then spec else { Icon = spec }
	local icon = options.Icon or options.Image
	local color = options.Color or "TextSecondary"

	local inst
	if Icons.isImage(icon) then
		inst = Factory.new("ImageLabel", {
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = icon,
			ScaleType = Enum.ScaleType.Fit,
			Theme = if options.Tint then { ImageColor3 = color } else nil,
		})
	else
		inst = Factory.new("TextLabel", {
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			FontFace = if options.Filled then Icons.Font.Filled else Icons.Font.Regular,
			Text = Icons.name(icon or "circle"),
			TextSize = size,
			TextScaled = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			Theme = { TextColor3 = color },
		})
	end

	if options.Tile then
		local tile = Factory.new("Frame", {
			Size = UDim2.fromOffset(size + 8, size + 8),
			Theme = { BackgroundColor3 = options.Tile },
		}, { Factory.corner(math.round((size + 8) * 0.26)) })
		inst.AnchorPoint = Vector2.new(0.5, 0.5)
		inst.Position = UDim2.fromScale(0.5, 0.5)
		if not options.Color then
			Theme.bind(inst, { [if inst:IsA("TextLabel") then "TextColor3" else "ImageColor3"] = Color3.new(1, 1, 1) })
		end
		inst.Parent = tile
		inst = tile
	end

	for key, value in props or {} do
		if key == "Parent" then
			continue
		end
		inst[key] = value
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

return Icons

end

-- Core/Input
loaders[nodes["Core/Input"]] = function(script, require)
local UserInputService = game:GetService("UserInputService")

local Input = {}

local NAMES = {
	LeftShift = "Left Shift",
	RightShift = "Right Shift",
	LeftControl = "Left Ctrl",
	RightControl = "Right Ctrl",
	LeftAlt = "Left Alt",
	RightAlt = "Right Alt",
	Return = "Enter",
	Backspace = "Backspace",
	Space = "Space",
	Escape = "Esc",
	Comma = ",",
	Period = ".",
	Slash = "/",
	Semicolon = ";",
	Quote = "'",
	LeftBracket = "[",
	RightBracket = "]",
	BackSlash = "\\",
	Minus = "-",
	Equals = "=",
	Backquote = "`",
	Up = "↑",
	Down = "↓",
	Left = "←",
	Right = "→",
	MouseButton1 = "Mouse 1",
	MouseButton2 = "Mouse 2",
	MouseButton3 = "Mouse 3",
}

for i = 0, 9 do
	local names = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
	NAMES[names[i + 1]] = tostring(i)
end

function Input.keyName(key: EnumItem?): string
	if not key then
		return "None"
	end
	return NAMES[key.Name] or key.Name
end

function Input.ctrlDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.LeftSuper)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightSuper)
end

function Input.isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Input.isMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

-- InputObject.Position and AbsolutePosition already use screen pixels; do not add the inset twice.
function Input.position(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

function Input.inside(gui: GuiObject, point: Vector2): boolean
	local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
	return point.X >= pos.X and point.X <= pos.X + size.X and point.Y >= pos.Y and point.Y <= pos.Y + size.Y
end

-- Calls onMove(position) until the pointer is released. Returns a stop function.
function Input.drag(start: InputObject, onMove: (Vector2) -> (), onEnd: (() -> ())?): () -> ()
	local moved, ended, unfocused
	local function stop()
		if moved then
			moved:Disconnect()
			ended:Disconnect()
			unfocused:Disconnect()
			moved = nil
			if onEnd then
				onEnd()
			end
		end
	end

	moved = UserInputService.InputChanged:Connect(function(input)
		if (start.UserInputType == Enum.UserInputType.Touch and input == start)
			or (start.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
			if input.UserInputState == Enum.UserInputState.Cancel then stop() return end
			onMove(Input.position(input))
		end
	end)
	ended = UserInputService.InputEnded:Connect(function(input)
		if input == start or (start.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType == Enum.UserInputType.MouseButton1) then
			stop()
		end
	end)
	unfocused = UserInputService.WindowFocusReleased:Connect(stop)
	onMove(Input.position(start))
	return stop
end

-- One shared InputBegan connection; handlers run newest-first and may return true to consume.
local handlers = {}
local connection

function Input.listen(fn: (InputObject, boolean) -> boolean?): () -> ()
	table.insert(handlers, fn)
	if not connection then
		connection = UserInputService.InputBegan:Connect(function(input, processed)
			for i = #handlers, 1, -1 do
				local handler = handlers[i]
				if handler and handler(input, processed) then
					return
				end
			end
		end)
	end
	return function()
		local index = table.find(handlers, fn)
		if index then
			table.remove(handlers, index)
		end
		if #handlers == 0 and connection then
			connection:Disconnect()
			connection = nil
		end
	end
end

function Input.handlerCount(): number
	return #handlers
end

return Input

end

-- Core/Interact
loaders[nodes["Core/Interact"]] = function(script, require)
local Theme = require(script.Parent.Theme)
local Factory = require(script.Parent.Factory)
local Animations = require(script.Parent.Animations)

-- One vocabulary for pointer feedback: every interactive surface is Idle, Hover, Press or Disabled.
-- GuiState covers mouse and touch alike, so controls never wire MouseEnter/MouseLeave by hand.
local Interact = {}

export type State = "Idle" | "Hover" | "Press" | "Disabled"
export type Look = { any } -- { colorToken, backgroundTransparency? }

-- Instances whose look is driven by a painter. Generic "dim when disabled" passes leave these alone.
Interact.painted = setmetatable({}, { __mode = "k" })

function Interact.own(inst: Instance)
	Interact.painted[inst] = true
end

function Interact.state(button: GuiObject): State
	if button.Interactable == false then
		return "Disabled"
	end
	local state = button.GuiState
	if state == Enum.GuiState.Press then
		return "Press"
	elseif state == Enum.GuiState.Hover then
		return "Hover"
	elseif state == Enum.GuiState.NonInteractable then
		return "Disabled"
	end
	return "Idle"
end

function Interact.duration(state: State): number?
	return if state == "Press" then Theme.Motion.Press else Theme.Motion.Hover
end

-- Rebinds theme tokens and eases from the colour on screen to the new one, so theme switches stay correct.
function Interact.recolor(inst: Instance, map: { [string]: any }, duration: number?)
	local from = {}
	for prop in map do
		from[prop] = inst[prop]
	end
	Theme.bind(inst, map)
	local goal = {}
	for prop in map do
		goal[prop] = inst[prop]
	end
	if duration and duration > 0 and not Animations.reducedMotion then
		for prop in map do
			inst[prop] = from[prop]
		end
	end
	-- Always routed through tween so an older colour tween on the same property is cancelled.
	Animations.tween(inst, goal, duration)
end

-- paint(state, animate) runs now and on every state change. Returns a disconnect function.
function Interact.watch(button: GuiObject, paint: (State, boolean) -> (), cleanup: any?): () -> ()
	Interact.painted[button] = true
	local function update()
		paint(Interact.state(button), true)
	end
	local stateChanged = button:GetPropertyChangedSignal("GuiState"):Connect(update)
	local interactableChanged = button:GetPropertyChangedSignal("Interactable"):Connect(update)
	paint(Interact.state(button), false)
	local function stop()
		stateChanged:Disconnect()
		interactableChanged:Disconnect()
	end
	if cleanup then
		cleanup:add(stop)
	end
	return stop
end

-- looks: { Idle = { "Token", alpha }, Hover = ..., Press = ..., Disabled = ... }; missing states fall back to Idle.
-- `target` paints another instance than the one being watched (a row painting its highlight, say).
function Interact.fill(button: GuiObject, looks: { [string]: Look }, cleanup: any?, target: GuiObject?): () -> ()
	local surface = target or button
	Interact.painted[surface] = true
	return Interact.watch(button, function(state, animate)
		local look = looks[state] or looks.Idle
		local duration = if animate then Interact.duration(state) else nil
		Interact.recolor(surface, { BackgroundColor3 = look[1] }, duration)
		Animations.tween(surface, { BackgroundTransparency = look[2] or 0 }, duration)
	end, cleanup)
end

-- Dips the button while it is held. The UIScale is returned so callers can parent or reuse it.
function Interact.press(button: GuiObject, amount: number?, cleanup: any?): UIScale
	local scale = Factory.new("UIScale", { Parent = button })
	Interact.watch(button, function(state, animate)
		Animations.tween(
			scale,
			{ Scale = if state == "Press" then amount or 0.97 else 1 },
			if animate then Interact.duration(state) else nil,
			Enum.EasingStyle.Quad
		)
	end, cleanup)
	return scale
end

-- Standard looks, so every filled control and every quiet row reacts the same way.
Interact.Looks = {
	Control = {
		Idle = { "SurfaceActive", 0 },
		Hover = { "ControlHover", 0 },
		Press = { "ControlPress", 0 },
		Disabled = { "SurfaceActive", 0.55 },
	},
	Quiet = {
		Idle = { "SurfaceHover", 1 },
		Hover = { "SurfaceHover", 0 },
		Press = { "SurfaceActive", 0 },
		Disabled = { "SurfaceHover", 1 },
	},
	Row = {
		Idle = { "SurfaceHover", 1 },
		Hover = { "SurfaceHover", 0.45 },
		Press = { "SurfaceHover", 0.1 },
		Disabled = { "SurfaceHover", 1 },
	},
	Accent = {
		Idle = { "Accent", 0 },
		Hover = { "AccentHover", 0 },
		Press = { "AccentPress", 0 },
		Disabled = { "Accent", 0.6 },
	},
	Danger = {
		Idle = { "Danger", 0 },
		Hover = { "DangerHover", 0 },
		Press = { "DangerPress", 0 },
		Disabled = { "Danger", 0.6 },
	},
}

return Interact

end

-- Core/Registry
loaders[nodes["Core/Registry"]] = function(script, require)
local Registry = {}
Registry.__index = Registry

export type Entry = {
	id: string,
	kind: "page" | "card" | "control",
	flagId: string?,
	title: string,
	subtitle: string?,
	keywords: string?,
	aliases: (string | { string })?,
	icon: any?,
	state: (() -> string?)?,
	shortcut: string?,
	activate: () -> (),
	visible: (() -> boolean)?,
}

function Registry.new()
	return setmetatable({ entries = {}, order = {}, counter = 0 }, Registry)
end

function Registry:add(entry: Entry): () -> ()
	assert(type(entry.id) == "string" and entry.id ~= "" and type(entry.title) == "string" and type(entry.activate) == "function", "Search entries need an id, title and activate callback")
	self:remove(entry.id)
	self.counter += 1
	local record = {
		entry = entry,
		index = self.counter,
		title = string.lower(entry.title),
		haystack = "",
	}
	self.entries[entry.id] = record
	table.insert(self.order, record)
	self:update(entry.id, {})
	return function()
		if self.entries[entry.id] == record then
			self:remove(entry.id)
		end
	end
end

function Registry:remove(id: string)
	local record = self.entries[id]
	if record then
		self.entries[id] = nil
		local index = table.find(self.order, record)
		if index then
			table.remove(self.order, index)
		end
	end
end

function Registry:update(id: string, fields: { [string]: any })
	local record = self.entries[id]
	if not record then
		return
	end
	for key, value in fields do
		record.entry[key] = value
	end
	local entry = record.entry
	record.title = string.lower(entry.title)
	local aliases = if type(entry.aliases) == "table" then table.concat(entry.aliases, " ") else entry.aliases or ""
	record.haystack = string.lower(`{entry.title} {entry.subtitle or ""} {entry.keywords or ""} {aliases}`)
end

function Registry:get(id: string): Entry?
	local record = self.entries[id]
	return record and record.entry
end

function Registry:count(): number
	return #self.order
end

local KIND_BONUS = { page = 30, card = 20, control = 0 }

local function score(record, terms: { string }): number?
	local total = KIND_BONUS[record.entry.kind] or 0
	local phrase = table.concat(terms, " ")
	if record.title == phrase then
		total += 1000
	elseif string.sub(record.title, 1, #phrase) == phrase then
		total += 500
	end
	for i, term in terms do
		local at = string.find(record.haystack, term, 1, true)
		if not at then
			return nil
		end
		if i == 1 and string.sub(record.title, 1, #term) == term then
			total += 100
		elseif string.find(record.title, " " .. term, 1, true) then
			total += 60
		elseif string.find(record.title, term, 1, true) then
			total += 40
		else
			total += 10
		end
	end
	return total - #record.title * 0.1
end

function Registry:search(query: string, limit: number?): { Entry }
	local terms = string.split(string.lower(query), " ")
	for i = #terms, 1, -1 do
		if terms[i] == "" then
			table.remove(terms, i)
		end
	end

	local hits = {}
	for _, record in self.order do
		local visible = record.entry.visible
		if visible and not visible() then
			continue
		end
		local value = if #terms == 0 then 0 else score(record, terms)
		if value then
			table.insert(hits, { record = record, score = value })
		end
	end

	table.sort(hits, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.record.index < b.record.index
	end)

	local out = {}
	for i = 1, math.min(#hits, limit or 50) do
		out[i] = hits[i].record.entry
	end
	return out
end

return Registry

end

-- Core/Shadow
loaders[nodes["Core/Shadow"]] = function(script, require)
local Theme = require(script.Parent.Theme)
local Factory = require(script.Parent.Factory)
local Animations = require(script.Parent.Animations)

-- Soft drop shadow built from stacked translucent frames, so it needs no image asset.
-- The layers live in a host that covers exactly the surface they belong to; the surface draws over
-- their centre, leaving a halo that is densest at the edge and falls off towards `Spread`.
local Shadow = {}
Shadow.__index = Shadow

export type Options = {
	Radius: number?, -- corner radius of the surface casting the shadow
	Spread: number?, -- how far the halo reaches, in pixels
	Layers: number?,
	OffsetY: number?, -- pushes the shadow down so the surface reads as lifted
	Strength: number?, -- multiplier on the theme's ShadowAlpha
	-- Halo only outside the surface's edge, for glass: a filled shadow would show through it and dull it.
	-- An outline halo cannot be offset without a gap at the lifted edge, so OffsetY is ignored.
	Outline: boolean?,
}

Shadow.Presets = {
	Small = { Spread = 10, Layers = 4, OffsetY = 3, Strength = 0.75 },
	Medium = { Spread = 22, Layers = 6, OffsetY = 7, Strength = 1 },
	Large = { Spread = 34, Layers = 7, OffsetY = 12, Strength = 1.1 },
}

-- host: a frame laid over the surface's bounds. It must not clip its descendants.
function Shadow.new(host: GuiObject, options: Options?)
	local config = options or {}
	local spread = config.Spread or 22
	local count = math.max(1, config.Layers or 6)
	local radius = config.Radius or 12
	-- All layers overlap at the surface edge, where their opacities compound to the peak. Layer i (outermost
	-- first) carries a share of it: filled layers share it equally; outline layers carry more the closer they
	-- sit to the edge, so the halo fades to nothing in steps too small to read as rings.
	local total = count * (count + 1) / 2
	local function layerOpacities(): { number }
		local peak = math.clamp((Theme.get("ShadowAlpha") or 0.4) * (config.Strength or 1), 0, 0.9)
		local out = {}
		for i = 1, count do
			out[i] = 1 - (1 - peak) ^ (if config.Outline then i / total else 1 / count)
		end
		return out
	end
	local opacities = layerOpacities()

	-- paints[i] is the instance and property that carry layer i's opacity.
	local self = setmetatable({ layers = {}, paints = {}, opacities = opacities, visible = true }, Shadow)
	-- Light and dark themes cast shadows of different weight.
	self.unsubscribe = Theme.onChanged(function()
		self.opacities = layerOpacities()
		if self.visible then
			self:setVisible(true)
		end
	end)
	for i = 1, count do
		local opacity = opacities[i]
		if config.Outline then
			-- Evenly spaced bands, one per layer; the weighting above shapes the falloff.
			local reach = spread * (count - i + 1) / count
			-- Strokes sit outside the layer's border, so the surface's own area stays clear.
			local stroke = Factory.new("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Thickness = math.max(1, math.round(reach)),
				Transparency = 1 - opacity,
				Theme = { Color = "Shadow" },
			})
			self.layers[i] = Factory.new("Frame", {
				Name = "ShadowLayer",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Interactable = false,
				Parent = host,
			}, { Factory.corner(radius), stroke })
			self.paints[i] = { stroke, "Transparency" }
		else
			-- Squaring the step packs the layers near the edge, which gives a natural, fast falloff.
			local reach = spread * ((count - i + 1) / count) ^ 2
			local grow = math.round(reach * 2)
			self.layers[i] = Factory.new("Frame", {
				Name = "ShadowLayer",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, config.OffsetY or math.round(spread * 0.3)),
				Size = UDim2.new(1, grow, 1, grow),
				BackgroundTransparency = 1 - opacity,
				Interactable = false,
				Parent = host,
				Theme = { BackgroundColor3 = "Shadow" },
			}, { Factory.corner(radius + math.round(reach)) })
			self.paints[i] = { self.layers[i], "BackgroundTransparency" }
		end
	end
	return self
end

-- Fades the whole shadow in or out. Returns the tween of the last layer, if one is running.
function Shadow:setVisible(visible: boolean, duration: number?): Tween?
	self.visible = visible
	local tween
	for i, paint in self.paints do
		tween = Animations.tween(paint[1], { [paint[2]] = if visible then 1 - self.opacities[i] else 1 }, duration, Enum.EasingStyle.Quad)
	end
	return tween
end

function Shadow:Destroy()
	if self.unsubscribe then
		self.unsubscribe()
		self.unsubscribe = nil
	end
	for _, layer in self.layers do
		layer:Destroy()
	end
	table.clear(self.layers)
	table.clear(self.paints)
end

return Shadow

end

-- Core/Store
loaders[nodes["Core/Store"]] = function(script, require)
local Store = {}
Store.__index = Store

export type Adapter = {
	Load: (() -> { [string]: any }?)?,
	Save: (({ [string]: any }) -> ())?,
	Delay: number?,
}

local function encode(value: any): any
	local kind = typeof(value)
	if kind == "Color3" then
		return { __color = value:ToHex() }
	elseif kind == "EnumItem" then
		return { __enum = tostring(value.EnumType), name = value.Name }
	elseif kind == "table" then
		local out = {}
		for key, item in value do
			out[key] = encode(item)
		end
		return out
	end
	return value
end

local function decode(value: any): any
	if type(value) ~= "table" then
		return value
	end
	if value.__color then
		local ok, color = pcall(Color3.fromHex, value.__color)
		return if ok then color else nil
	end
	if value.__enum then
		local ok, item = pcall(function()
			local enumType = string.gsub(value.__enum, "^Enum%.", "")
			return Enum[enumType][value.name]
		end)
		return if ok then item else nil
	end
	local out = {}
	for key, item in value do
		out[key] = decode(item)
	end
	return out
end

Store.encode = encode
Store.decode = decode

function Store.new(adapter: Adapter?)
	local self = setmetatable({ values = {}, defaults = {}, listeners = {}, anyListeners = {}, saved = {}, defined = {}, normalizers = {}, adapter = adapter, auto = 0 }, Store)
	if adapter and adapter.Load then
		local ok, data = pcall(adapter.Load)
		if ok and type(data) == "table" then
			self.saved = data
		elseif not ok then
			warn(`[MacUI] settings failed to load: {data}`)
		end
	end
	return self
end

function Store:define(id: string?, default: any, normalize: ((any) -> any)?): (string, any)
	if id == nil then
		repeat self.auto += 1; id = `_auto{self.auto}` until not self.defined[id]
	end
	assert(type(id) == "string" and id ~= "", "Flag Id must be a non-empty string")
	assert(not self.defined[id], `Flag id "{id}" already exists in this window`)

	local value = default
	local raw = self.saved[id]
	if raw ~= nil then
		local decoded = decode(raw)
		if decoded ~= nil and typeof(decoded) == typeof(default) then
			value = decoded
		end
	end
	if normalize then value = normalize(value) end
	self.defined[id] = true
	self.defaults[id] = if type(default) == "table" then table.clone(default) else default
	self.normalizers[id] = normalize
	self.values[id] = value
	return id, value
end

function Store:get(id: string): any
	return self.values[id]
end

function Store:set(id: string, value: any): boolean
	if self.normalizers[id] then value = self.normalizers[id](value) end
	local old = self.values[id]
	if old == value and type(value) ~= "table" then
		return false
	end
	self.values[id] = value
	local list = self.listeners[id]
	if list then
		for _, fn in table.clone(list) do
			fn(value, old)
		end
	end
	if #self.anyListeners > 0 then
		for _, fn in table.clone(self.anyListeners) do
			fn(id, value, old)
		end
	end
	self:_queueSave()
	return true
end

function Store:observeAny(fn: (string, any, any) -> ()): () -> ()
	table.insert(self.anyListeners, fn)
	return function()
		local index = table.find(self.anyListeners, fn)
		if index then
			table.remove(self.anyListeners, index)
		end
	end
end

function Store:observe(id: string, fn: (any, any) -> ()): () -> ()
	local list = self.listeners[id]
	if not list then
		list = {}
		self.listeners[id] = list
	end
	table.insert(list, fn)
	return function()
		local index = table.find(list, fn)
		if index then
			table.remove(list, index)
		end
	end
end

-- Drops the value only; other subscribers (e.g. Window:OnFlagChanged) keep their listeners.
function Store:remove(id: string)
	self.values[id] = nil
	self.defined[id] = nil
	self.defaults[id] = nil
	self.normalizers[id] = nil
end

function Store:resetAll()
	for id, def in pairs(self.defaults) do
		if string.sub(id, 1, 1) ~= "_" then
			local val = if type(def) == "table" then table.clone(def) else def
			self:set(id, val)
		end
	end
end

function Store:snapshot(): { [string]: any }
	local out = {}
	for id, value in self.values do
		if string.sub(id, 1, 1) ~= "_" then
			out[id] = encode(value)
		end
	end
	return out
end

function Store:_queueSave()
	local adapter = self.adapter
	if not (adapter and adapter.Save) or self.pending then
		return
	end
	self.pending = true
	task.delay(adapter.Delay or 2, function()
		self.pending = false
		local ok, err = pcall(adapter.Save, self:snapshot())
		if not ok then
			warn(`[MacUI] settings failed to save: {err}`)
		end
	end)
end

return Store

end

-- Core/Theme
loaders[nodes["Core/Theme"]] = function(script, require)
local FAMILY = "rbxasset://fonts/families/Roboto.json"

local Theme = {}

Theme.Fonts = {
	Regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	Medium = Font.new(FAMILY, Enum.FontWeight.Medium),
	-- ponytail: bundled Roboto resolves 600 to a nearby face; upload a family for exact SemiBold.
	SemiBold = Font.new(FAMILY, Enum.FontWeight.SemiBold),
}

Theme.TextSize = { Body = 13, Small = 12, Title = 18, Section = 13 }

Theme.Typography = {
	WindowTitle = { FontFace = Theme.Fonts.SemiBold, TextSize = 18 },
	Navigation = { FontFace = Theme.Fonts.Medium, TextSize = 14 },
	Feature = { FontFace = Theme.Fonts.Medium, TextSize = 14 },
	Section = { FontFace = Theme.Fonts.Medium, TextSize = 13 },
	-- Group captions sit above their rows, so they are smaller and quieter than a row title.
	SectionHeader = { FontFace = Theme.Fonts.SemiBold, TextSize = 12 },
	Control = { FontFace = Theme.Fonts.Regular, TextSize = 13 },
	Description = { FontFace = Theme.Fonts.Regular, TextSize = 12 },
	Hint = { FontFace = Theme.Fonts.Medium, TextSize = 11 },
	-- Status pills and counts: tinted text at 11px Medium renders thin and soft, so badges sit a step heavier.
	Badge = { FontFace = Theme.Fonts.SemiBold, TextSize = 12 },
	-- Captions above a field (compact dropdown grids); 12px keeps them crisp where 11px blurred.
	Label = { FontFace = Theme.Fonts.Medium, TextSize = 12 },
	Search = { FontFace = Theme.Fonts.Regular, TextSize = 14 },
}

Theme.Motion = {
	Hover = 0.12,
	Select = 0.15,
	Page = 0.22,
	Toggle = 0.18,
	Expand = 0.2,
	Dropdown = 0.15,
	Popup = 0.18,
	Notify = 0.22,
	Minimize = 0.25,
	Press = 0.09,
	Fade = 0.14,
	Reorder = 0.24,
}

-- Glass: BackgroundTransparency of each frosted layer while a window is Acrylic. Window and Sidebar are
-- relative to the window's BackgroundTransparency at its default; panes sit on the window; overlays float
-- over content that the blur cannot reach, so they stay nearly solid to keep text behind them out of the way.
Theme.Glass = {
	Window = 0.2,
	Sidebar = 0.42,
	Pane = 0.36,
	Tile = 0.3,
	Selection = 0.3,
	Overlay = 0.06,
	-- The narrow layout slides the sidebar over the page, where see-through glass would show page text.
	Drawer = 0.04,
	Sheen = 0.93,
}

local Dark = {
	Background = Color3.fromRGB(16, 16, 18),
	Sidebar = Color3.fromRGB(29, 29, 31),
	Surface = Color3.fromRGB(25, 25, 27),
	SurfaceHover = Color3.fromRGB(39, 39, 41),
	SurfaceActive = Color3.fromRGB(51, 51, 53),
	Border = Color3.fromRGB(60, 60, 64),
	Shadow = Color3.fromRGB(0, 0, 0),
	Sheen = Color3.fromRGB(255, 255, 255),
	-- Light-catching edge of glass surfaces, top to bottom (see Factory.rim). Solid colours: a translucent
	-- stroke shows bright spots at its rounded corners.
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(116, 116, 122)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(56, 56, 61)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 70, 75)),
	}),

	-- Filled controls rest on SurfaceActive and get lighter as the pointer engages them.
	ControlHover = Color3.fromRGB(62, 62, 66),
	ControlPress = Color3.fromRGB(74, 74, 79),
	SwitchOff = Color3.fromRGB(58, 58, 62),

	TextPrimary = Color3.fromRGB(245, 245, 247),
	TextSecondary = Color3.fromRGB(178, 178, 184),
	TextMuted = Color3.fromRGB(143, 143, 151),
	TextDisabled = Color3.fromRGB(111, 111, 119),

	Accent = Color3.fromRGB(110, 168, 255),
	AccentHover = Color3.fromRGB(136, 185, 255),
	AccentPress = Color3.fromRGB(90, 146, 232),
	Success = Color3.fromRGB(48, 209, 88),
	Warning = Color3.fromRGB(255, 159, 10),
	Danger = Color3.fromRGB(255, 69, 58),
	DangerHover = Color3.fromRGB(255, 98, 88),
	DangerPress = Color3.fromRGB(222, 56, 46),
	UpdateAdded = Color3.fromRGB(96, 202, 139),
	UpdateFixed = Color3.fromRGB(239, 164, 94),
	UpdateRemoved = Color3.fromRGB(240, 120, 121),
	UpdateText = Color3.fromRGB(219, 219, 224),
	-- Item rarity, as games conventionally colour it (Auto Play unit lists and thumbnails).
	RarityCommon = Color3.fromRGB(160, 160, 168),
	RarityUncommon = Color3.fromRGB(96, 202, 139),
	RarityRare = Color3.fromRGB(96, 160, 255),
	RarityEpic = Color3.fromRGB(176, 124, 255),
	RarityLegendary = Color3.fromRGB(255, 184, 64),
	RarityMythic = Color3.fromRGB(255, 92, 128),
	RaritySecret = Color3.fromRGB(90, 226, 216),

	Palette = Color3.fromRGB(27, 27, 29),
	PaletteBorder = Color3.fromRGB(69, 69, 72),
	PaletteSelected = Color3.fromRGB(50, 50, 53),
	PaletteDivider = Color3.fromRGB(54, 54, 56),
	PalettePlaceholder = Color3.fromRGB(146, 146, 151),
	Knob = Color3.fromRGB(255, 255, 255),
	-- Text on an Accent fill. The dark theme's accent is a light blue that white text reads poorly on (about
	-- 2.4:1), so it carries deep navy instead (about 7:1). Danger fills stay saturated and keep white text.
	OnAccent = Color3.fromRGB(6, 28, 66),
	OnDanger = Color3.fromRGB(255, 255, 255),
	Scrim = Color3.fromRGB(0, 0, 0),

	RadiusWindow = 22,
	RadiusCard = 12,
	RadiusControl = 9,
	-- Corner scale: XS chips and markers, SM menu rows and badges, MD controls, LG panels, XL dialogs.
	RadiusXS = 4,
	RadiusSM = 6,
	RadiusMD = 8,
	RadiusLG = 12,
	RadiusXL = 16,

	SpacingSmall = 6,
	SpacingMedium = 12,
	SpacingLarge = 18,

	ControlHeight = 28,
	-- Peak opacity of a floating surface's drop shadow.
	ShadowAlpha = 0.46,
}

local Light = setmetatable({
	Background = Color3.fromRGB(246, 246, 247),
	Sidebar = Color3.fromRGB(236, 236, 238),
	Surface = Color3.fromRGB(255, 255, 255),
	SurfaceHover = Color3.fromRGB(240, 240, 242),
	SurfaceActive = Color3.fromRGB(226, 226, 229),
	Border = Color3.fromRGB(212, 212, 216),
	-- White along the top, settling to the light border grey down the sides.
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(214, 214, 220)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(226, 226, 231)),
	}),

	ControlHover = Color3.fromRGB(216, 216, 220),
	ControlPress = Color3.fromRGB(203, 203, 208),
	SwitchOff = Color3.fromRGB(198, 198, 204),

	-- Muted text stays readable on white (about 5:1); disabled text is deliberately fainter than it.
	TextPrimary = Color3.fromRGB(28, 28, 30),
	TextSecondary = Color3.fromRGB(99, 99, 104),
	TextMuted = Color3.fromRGB(110, 110, 116),
	TextDisabled = Color3.fromRGB(174, 174, 180),

	Accent = Color3.fromRGB(0, 122, 255),
	AccentHover = Color3.fromRGB(36, 142, 255),
	AccentPress = Color3.fromRGB(0, 104, 222),
	Success = Color3.fromRGB(40, 167, 69),
	Warning = Color3.fromRGB(230, 140, 0),
	Danger = Color3.fromRGB(230, 57, 47),
	DangerHover = Color3.fromRGB(240, 82, 72),
	DangerPress = Color3.fromRGB(204, 44, 35),
	UpdateAdded = Color3.fromRGB(28, 121, 72),
	UpdateFixed = Color3.fromRGB(155, 79, 24),
	UpdateRemoved = Color3.fromRGB(183, 45, 45),
	UpdateText = Color3.fromRGB(28, 28, 30),
	-- Darker rarity shades keep the labels readable on white.
	RarityCommon = Color3.fromRGB(110, 110, 118),
	RarityUncommon = Color3.fromRGB(28, 140, 72),
	RarityRare = Color3.fromRGB(0, 104, 220),
	RarityEpic = Color3.fromRGB(124, 60, 214),
	RarityLegendary = Color3.fromRGB(176, 112, 0),
	RarityMythic = Color3.fromRGB(206, 36, 76),
	RaritySecret = Color3.fromRGB(0, 138, 132),

	Palette = Color3.fromRGB(252, 252, 253),
	PaletteBorder = Color3.fromRGB(208, 208, 212),
	PaletteSelected = Color3.fromRGB(230, 230, 233),
	PaletteDivider = Color3.fromRGB(212, 212, 216),
	PalettePlaceholder = Color3.fromRGB(115, 115, 122),
	-- The light theme's accent is a saturated blue, where white text reads best.
	OnAccent = Color3.fromRGB(255, 255, 255),

	ShadowAlpha = 0.24,
}, { __index = Dark })

local Midnight = setmetatable({
	Background = Color3.fromRGB(12, 15, 26),
	Sidebar = Color3.fromRGB(19, 23, 38),
	Surface = Color3.fromRGB(22, 27, 44),
	SurfaceHover = Color3.fromRGB(32, 39, 62),
	SurfaceActive = Color3.fromRGB(43, 52, 82),
	Border = Color3.fromRGB(58, 69, 102),
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(115, 134, 192)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(54, 65, 98)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(72, 85, 125)),
	}),
	ControlHover = Color3.fromRGB(53, 64, 98),
	ControlPress = Color3.fromRGB(64, 77, 118),
	SwitchOff = Color3.fromRGB(52, 62, 92),
	TextPrimary = Color3.fromRGB(240, 244, 255),
	TextSecondary = Color3.fromRGB(172, 184, 214),
	TextMuted = Color3.fromRGB(128, 142, 176),
	Accent = Color3.fromRGB(139, 124, 255),
	AccentHover = Color3.fromRGB(160, 148, 255),
	AccentPress = Color3.fromRGB(115, 99, 236),
	OnAccent = Color3.fromRGB(255, 255, 255),
	Palette = Color3.fromRGB(20, 25, 42),
	PaletteBorder = Color3.fromRGB(62, 74, 110),
	PaletteSelected = Color3.fromRGB(42, 51, 80),
	PaletteDivider = Color3.fromRGB(48, 58, 88),
}, { __index = Dark })

local Nord = setmetatable({
	Background = Color3.fromRGB(34, 40, 50),
	Sidebar = Color3.fromRGB(43, 50, 62),
	Surface = Color3.fromRGB(46, 52, 64),
	SurfaceHover = Color3.fromRGB(59, 66, 82),
	SurfaceActive = Color3.fromRGB(67, 76, 94),
	Border = Color3.fromRGB(76, 86, 106),
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(136, 152, 180)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(76, 86, 106)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(92, 105, 130)),
	}),
	ControlHover = Color3.fromRGB(76, 86, 106),
	ControlPress = Color3.fromRGB(88, 100, 122),
	SwitchOff = Color3.fromRGB(76, 86, 106),
	TextPrimary = Color3.fromRGB(236, 239, 244),
	TextSecondary = Color3.fromRGB(216, 222, 233),
	TextMuted = Color3.fromRGB(154, 165, 184),
	Accent = Color3.fromRGB(136, 192, 208),
	AccentHover = Color3.fromRGB(158, 208, 222),
	AccentPress = Color3.fromRGB(110, 170, 190),
	OnAccent = Color3.fromRGB(24, 34, 46),
	Palette = Color3.fromRGB(42, 48, 60),
	PaletteBorder = Color3.fromRGB(80, 90, 110),
	PaletteSelected = Color3.fromRGB(64, 73, 91),
	PaletteDivider = Color3.fromRGB(68, 78, 96),
}, { __index = Dark })

local Sakura = setmetatable({
	Background = Color3.fromRGB(23, 17, 24),
	Sidebar = Color3.fromRGB(34, 24, 35),
	Surface = Color3.fromRGB(36, 26, 38),
	SurfaceHover = Color3.fromRGB(51, 37, 54),
	SurfaceActive = Color3.fromRGB(64, 46, 68),
	Border = Color3.fromRGB(86, 62, 90),
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(178, 128, 168)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(82, 58, 86)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(108, 74, 112)),
	}),
	ControlHover = Color3.fromRGB(76, 54, 80),
	ControlPress = Color3.fromRGB(90, 64, 95),
	SwitchOff = Color3.fromRGB(78, 56, 82),
	TextPrimary = Color3.fromRGB(252, 243, 248),
	TextSecondary = Color3.fromRGB(212, 184, 202),
	TextMuted = Color3.fromRGB(165, 134, 155),
	Accent = Color3.fromRGB(255, 126, 182),
	AccentHover = Color3.fromRGB(255, 154, 198),
	AccentPress = Color3.fromRGB(230, 96, 156),
	OnAccent = Color3.fromRGB(48, 12, 30),
	Palette = Color3.fromRGB(33, 24, 35),
	PaletteBorder = Color3.fromRGB(92, 66, 96),
	PaletteSelected = Color3.fromRGB(62, 44, 66),
	PaletteDivider = Color3.fromRGB(70, 50, 74),
}, { __index = Dark })

local Emerald = setmetatable({
	Background = Color3.fromRGB(12, 22, 19),
	Sidebar = Color3.fromRGB(18, 32, 28),
	Surface = Color3.fromRGB(21, 36, 31),
	SurfaceHover = Color3.fromRGB(30, 50, 44),
	SurfaceActive = Color3.fromRGB(39, 64, 56),
	Border = Color3.fromRGB(54, 86, 75),
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(108, 174, 148)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(52, 84, 72)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(68, 108, 94)),
	}),
	ControlHover = Color3.fromRGB(48, 78, 68),
	ControlPress = Color3.fromRGB(58, 92, 80),
	SwitchOff = Color3.fromRGB(48, 74, 65),
	TextPrimary = Color3.fromRGB(240, 252, 247),
	TextSecondary = Color3.fromRGB(174, 210, 196),
	TextMuted = Color3.fromRGB(126, 166, 152),
	Accent = Color3.fromRGB(52, 211, 153),
	AccentHover = Color3.fromRGB(84, 226, 174),
	AccentPress = Color3.fromRGB(34, 184, 130),
	OnAccent = Color3.fromRGB(8, 40, 28),
	Palette = Color3.fromRGB(19, 34, 29),
	PaletteBorder = Color3.fromRGB(58, 92, 80),
	PaletteSelected = Color3.fromRGB(38, 62, 54),
	PaletteDivider = Color3.fromRGB(46, 74, 64),
}, { __index = Dark })

local AMOLED = setmetatable({
	Background = Color3.fromRGB(4, 4, 6),
	Sidebar = Color3.fromRGB(9, 9, 12),
	Surface = Color3.fromRGB(12, 12, 16),
	SurfaceHover = Color3.fromRGB(22, 22, 28),
	SurfaceActive = Color3.fromRGB(32, 32, 40),
	Border = Color3.fromRGB(44, 44, 52),
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(96, 96, 108)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(38, 38, 44)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(54, 54, 62)),
	}),
	ControlHover = Color3.fromRGB(40, 40, 48),
	ControlPress = Color3.fromRGB(52, 52, 62),
	SwitchOff = Color3.fromRGB(42, 42, 50),
	TextPrimary = Color3.fromRGB(250, 250, 252),
	TextSecondary = Color3.fromRGB(176, 176, 186),
	TextMuted = Color3.fromRGB(128, 128, 138),
	Accent = Color3.fromRGB(124, 188, 255),
	AccentHover = Color3.fromRGB(154, 206, 255),
	AccentPress = Color3.fromRGB(94, 162, 238),
	OnAccent = Color3.fromRGB(6, 22, 52),
	Palette = Color3.fromRGB(10, 10, 14),
	PaletteBorder = Color3.fromRGB(48, 48, 58),
	PaletteSelected = Color3.fromRGB(30, 30, 38),
	PaletteDivider = Color3.fromRGB(36, 36, 44),
}, { __index = Dark })

Theme.Presets = {
	Dark = Dark,
	Light = Light,
	Midnight = Midnight,
	Nord = Nord,
	Sakura = Sakura,
	Emerald = Emerald,
	AMOLED = AMOLED,
}
Theme.PresetOrder = { "Dark", "Light", "Midnight", "Nord", "Sakura", "Emerald", "AMOLED" }
Theme.name = "Dark"
Theme.cornerPreset = "Default"
Theme.cornerScale = 1
Theme.density = "Default"

local current = Dark
-- Session-wide tokens laid over whichever preset is active (Theme.setAccent); they survive theme switches.
local overrides = {}
local bindings = {}
local listeners = {}
local disabledText = setmetatable({}, { __mode = "k" })

local function lookup(token)
	local value = overrides[token]
	if value ~= nil then
		return value
	end
	return current[token]
end

local function resolve(token)
	if type(token) == "function" then
		token = token()
	end
	if typeof(token) == "Color3" then
		return token
	end
	return lookup(token)
end

local function apply(inst, prop, token)
	inst[prop] = if prop == "TextColor3" and disabledText[inst] then lookup("TextDisabled") else resolve(token)
end

-- Re-applies every binding and tells listeners, after the preset or an override changes.
local function refresh()
	for inst, map in bindings do
		for prop, token in map do
			apply(inst, prop, token)
		end
	end
	for _, fn in table.clone(listeners) do
		fn()
	end
end

function Theme.get(token: string): any
	return lookup(token)
end

-- map: { Property = "Token" | () -> "Token" | Color3 }
function Theme.bind(inst: Instance, map: { [string]: any })
	local existing = bindings[inst]
	if not existing then
		existing = {}
		bindings[inst] = existing
		inst.Destroying:Once(function()
			bindings[inst] = nil
		end)
	end
	for prop, token in map do
		existing[prop] = token
		apply(inst, prop, token)
	end
end

-- Keep the original color binding so enabling restores semantic/custom colors.
function Theme.setTextDisabled(inst: TextLabel | TextButton | TextBox, disabled: boolean)
	if not bindings[inst] or bindings[inst].TextColor3 == nil then
		Theme.bind(inst, { TextColor3 = inst.TextColor3 })
	end
	disabledText[inst] = disabled or nil
	inst.TextTransparency = 0
	apply(inst, "TextColor3", bindings[inst].TextColor3)
end

function Theme.resolve(inst: Instance, prop: string): any
	local map = bindings[inst]
	return map and map[prop] and resolve(map[prop])
end

function Theme.bindingCount(): number
	local count = 0
	for _ in bindings do
		count += 1
	end
	return count
end

function Theme.onChanged(fn: () -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local index = table.find(listeners, fn)
		if index then
			table.remove(listeners, index)
		end
	end
end

function Theme.register(name: string, tokens: { [string]: any })
	Theme.Presets[name] = setmetatable(tokens, { __index = Dark })
end

function Theme.set(name: string)
	local preset = Theme.Presets[name]
	assert(preset, `Unknown theme "{name}"`)
	current = preset
	Theme.name = name
	refresh()
end

-- One accent for every theme this session, with hover and press shades derived from it; nil restores each
-- theme's own accent.
-- WCAG relative luminance, to pick the text colour that stays readable on an accent fill.
local function luminance(color: Color3): number
	local function channel(value: number): number
		return if value <= 0.03928 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(color.R) + 0.7152 * channel(color.G) + 0.0722 * channel(color.B)
end

function Theme.setAccent(color: Color3?)
	if color == nil then
		overrides.Accent, overrides.AccentHover, overrides.AccentPress, overrides.OnAccent = nil, nil, nil, nil
	else
		assert(typeof(color) == "Color3", "Accent must be a Color3")
		overrides.Accent = color
		overrides.AccentHover = color:Lerp(Color3.new(1, 1, 1), 0.16)
		overrides.AccentPress = color:Lerp(Color3.new(0, 0, 0), 0.14)
		-- Navy on light accents, white on dark ones: whichever contrasts more with this fill.
		local navy = Color3.fromRGB(6, 28, 66)
		local onNavy = (luminance(color) + 0.05) / (luminance(navy) + 0.05)
		local onWhite = 1.05 / (luminance(color) + 0.05)
		overrides.OnAccent = if onNavy >= onWhite then navy else Color3.new(1, 1, 1)
	end
	refresh()
end

function Theme.getPresetNames(): { string }
	local out = {}
	local seen = {}
	for _, name in ipairs(Theme.PresetOrder) do
		if Theme.Presets[name] then
			seen[name] = true
			table.insert(out, name)
		end
	end
	for name in pairs(Theme.Presets) do
		if not seen[name] then
			table.insert(out, name)
		end
	end
	return out
end

function Theme.setToken(token: string, value: any)
	overrides[token] = value
	refresh()
end

function Theme.getOverrides(): { [string]: any }
	return table.clone(overrides)
end

function Theme.clearOverrides()
	table.clear(overrides)
	refresh()
end

-- Live Corner Radius scaling across all Factory.corner instances
local CORNER_PRESETS = {
	Sharp = 0.35,
	Default = 1.0,
	Rounded = 1.35,
	Pill = 1.65,
}
local trackedCorners = setmetatable({}, { __mode = "k" })

local function computeCornerPx(base: number | string): number
	local px = if type(base) == "string" then (lookup("Radius" .. base) or 8) else base
	return math.max(0, math.round(px * Theme.cornerScale))
end

function Theme.registerCorner(corner: UICorner, base: number | string)
	trackedCorners[corner] = base
	corner.CornerRadius = UDim.new(0, computeCornerPx(base))
end

function Theme.setCornerRadius(presetOrScale: string | number)
	if type(presetOrScale) == "string" and CORNER_PRESETS[presetOrScale] then
		Theme.cornerPreset = presetOrScale
		Theme.cornerScale = CORNER_PRESETS[presetOrScale]
	elseif type(presetOrScale) == "number" then
		Theme.cornerScale = math.clamp(presetOrScale, 0, 2)
		Theme.cornerPreset = if Theme.cornerScale <= 0.5 then "Sharp"
			elseif Theme.cornerScale >= 1.5 then "Pill"
			elseif Theme.cornerScale >= 1.2 then "Rounded"
			else "Default"
	end
	for corner, base in pairs(trackedCorners) do
		if corner and corner.Parent then
			corner.CornerRadius = UDim.new(0, computeCornerPx(base))
		end
	end
end

function Theme.getCornerRadius(): string
	return Theme.cornerPreset
end

function Theme.getCornerScale(): number
	return Theme.cornerScale
end

-- Live UI Density scaling (Compact / Default / Comfortable)
local DENSITY_FACTORS = {
	Compact = 0.78,
	Default = 1.0,
	Comfortable = 1.24,
}
local densityListeners = {}

function Theme.getDensity(): string
	return Theme.density
end

function Theme.densityFactor(): number
	return DENSITY_FACTORS[Theme.density] or 1.0
end

function Theme.onDensityChanged(fn: (string, number) -> ()): () -> ()
	table.insert(densityListeners, fn)
	return function()
		local idx = table.find(densityListeners, fn)
		if idx then table.remove(densityListeners, idx) end
	end
end

function Theme.setDensity(mode: string)
	if not DENSITY_FACTORS[mode] then return end
	if Theme.density == mode then return end
	Theme.density = mode
	local f = DENSITY_FACTORS[mode]
	for _, fn in ipairs(table.clone(densityListeners)) do
		pcall(fn, mode, f)
	end
end

return Theme

end

-- Core/Util
loaders[nodes["Core/Util"]] = function(script, require)
local Util = {}

function Util.safeCall(fn: ((...any) -> ())?, ...: any)
	if not fn then
		return
	end
	task.spawn(function(...)
		local ok, err = xpcall(fn, debug.traceback, ...)
		if not ok then
			warn(`[MacUI] callback error: {err}`)
		end
	end, ...)
end

function Util.decimals(step: number): number
	local text = tostring(step)
	local dot = string.find(text, ".", 1, true)
	return if dot then #text - dot else 0
end

function Util.snap(value: number, min: number, max: number, step: number?): number
	local size = if step and step > 0 then step else 1
	local snapped = math.clamp(min + math.round((value - min) / size) * size, min, max)
	local factor = 10 ^ Util.decimals(size)
	return math.round(snapped * factor) / factor
end

function Util.format(value: number, step: number?): string
	return string.format(`%.{Util.decimals(step or 1)}f`, value)
end

function Util.merge(base: { [any]: any }, extra: { [any]: any }?): { [any]: any }
	local out = table.clone(base)
	for key, value in extra or {} do
		out[key] = value
	end
	return out
end

function Util.trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

return Util

end

-- Data/UpdateLogs
loaders[nodes["Data/UpdateLogs"]] = function(script, require)
-- Current MacUI changes. Register once per log, when constructing its page.
return function(add, fix, remove)
	add("Reusable PrioritySelector with insert-and-shift ordering")
	add("Compact dropdown groups")
	add("Draggable mobile show/hide button")
	fix("Priority position popovers anchor to the selected chip without page reflow")
	fix("Feature popovers stay open while adjusting controls")
	remove("Legacy room-priority dropdown editor")
end

end

-- Overlays/CommandPalette
loaders[nodes["Overlays/CommandPalette"]] = function(script, require)
local UserInputService = game:GetService("UserInputService")
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Cleanup = require(Core.Cleanup)
local Shadow = require(Core.Shadow)

local HEADER, FOOTER, ROW, GAP, PAD = 52, 30, 42, 2, 6
local RADIUS = 16
local MOTION = 0.16

local CommandPalette = {}
CommandPalette.__index = CommandPalette

-- All geometry uses the foreground's safe viewport, at native pixel scale.
function CommandPalette.layout(area: Vector2, count: number)
	local width = math.min(560, math.floor(area.X * 0.9))
	local rows = math.clamp(count, 1, 7)
	local margin = math.min(12, math.floor(area.Y / 2))
	local height = math.min(420, area.Y - margin * 2, HEADER + FOOTER + 2 + PAD * 2 + rows * ROW + (rows - 1) * GAP)
	return {
		width = width,
		height = height,
		listHeight = math.max(0, height - HEADER - FOOTER - 2),
		x = math.round((area.X - width) / 2),
		y = math.clamp(math.round(area.Y * 0.18), margin, math.max(margin, area.Y - height - margin)),
	}
end

function CommandPalette.new(window)
	return setmetatable({ window = window, lastQuery = "" }, CommandPalette)
end

function CommandPalette:isOpen(): boolean
	return self.popup ~= nil
end

function CommandPalette:refresh()
	if self.closing then self.closing.finish() end
	if self.session then self.session.refresh() end
end

function CommandPalette:toggle()
	if self.popup then
		self.popup.close()
	else
		self:open()
	end
end

-- Window's existing shared listener handles keys; opening adds no global listener.
function CommandPalette:handleInput(input): boolean
	local session = self.session
	if not self.popup or not session then
		return false
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.Escape then
		self.popup.close()
	elseif key == Enum.KeyCode.Down or (key == Enum.KeyCode.Tab and not Input.ctrlDown()) then
		session.highlight(math.min(session.selected + 1, #session.results), true)
	elseif key == Enum.KeyCode.Up then
		session.highlight(math.max(session.selected - 1, 1), true)
	elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
		session.activate(session.selected)
	else
		return false
	end
	return true
end

function CommandPalette:open(initial: string?)
	if self.destroyed then
		return
	end
	if self.popup then
		if initial ~= nil then
			self.session.query.Text = initial
		end
		self.session.query:CaptureFocus()
		return
	end
	if self.closing then
		self.closing.finish()
	end
	local window = self.window
	window:_buildAll()
	window.ctx.popups:closeAll()
	local registry = window.ctx.registry
	local cleanup = Cleanup.new()
	local session = { cleanup = cleanup, rows = {}, results = {}, selected = 0, open = true }
	self.session = session

	-- Dimming covers the visual viewport; controls respect CoreGui/device safe insets.
	local backdropGui = cleanup:add(Factory.new("ScreenGui", {
		Name = "CommandPaletteBackdrop",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
		ClipToDeviceSafeArea = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = window.gui.DisplayOrder + 1,
		Parent = window.gui.Parent,
	}))
	local dim = Factory.new("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = false,
		Interactable = false,
		Parent = backdropGui,
		Theme = { BackgroundColor3 = "Scrim" },
	})
	local foregroundGui = cleanup:add(Factory.new("ScreenGui", {
		Name = "CommandPaletteOverlay",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = window.gui.DisplayOrder + 2,
		Parent = window.gui.Parent,
	}))
	local layer = Factory.new("Frame", {
		Name = "SafeArea",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = foregroundGui,
	})
	session.layer, session.backdrop = layer, dim
	local position = Factory.new("Frame", {
		Name = "PalettePosition",
		BackgroundTransparency = 1,
		Active = true,
	})
	-- Sits behind the surface in the same wrapper, so it tracks the palette as its height changes.
	local shadow = cleanup:add(Shadow.new(position, {
		Radius = RADIUS, Spread = 40, Layers = 7, OffsetY = 16, Strength = 1.15,
	}))
	local surface = Factory.new("Frame", {
		Name = "CommandPalette",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = Theme.Glass.Overlay,
		ClipsDescendants = true,
		Active = true,
		ZIndex = 2,
		Parent = position,
		Theme = { BackgroundColor3 = "Palette" },
	}, { Factory.corner(RADIUS), Factory.stroke("PaletteBorder") })
	session.surface = surface

	Icons.create({ Icon = "magnifying-glass", Color = "TextSecondary" }, 18, {
		Position = UDim2.fromOffset(16, 17),
		Parent = surface,
	})
	local query = Factory.text({
		Name = "Query",
		ClassName = "TextBox",
		Position = UDim2.fromOffset(44, 0),
		Size = UDim2.new(1, -128, 0, HEADER),
		Text = initial or (if window.options.PalettePreserveQuery then self.lastQuery else ""),
		Typography = "Search",
		PlaceholderText = "Search features, settings and pages...",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = surface,
		Theme = { PlaceholderColor3 = "PalettePlaceholder" },
	})
	session.query = query
	local closeButton = Factory.button({
		Name = "CloseSearch",
		Position = UDim2.new(1, -76, 0, 4),
		Size = UDim2.fromOffset(68, 44),
		BackgroundTransparency = 0.35,
		Parent = surface,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("SM") })
	Factory.text({
		Text = "Close", Typography = "Hint", TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1), Parent = closeButton,
	})
	cleanup:connect(closeButton.Activated, function()
		if self.session == session and self.popup then self.popup.close() end
	end)
	Factory.new("Frame", {
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = surface,
		Theme = { BackgroundColor3 = "PaletteDivider" },
	})
	local list = Factory.new("ScrollingFrame", {
		Name = "Results",
		Position = UDim2.fromOffset(0, HEADER + 1),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		VerticalScrollBarInset = Enum.ScrollBarInset.None,
		ClipsDescendants = true,
		Parent = surface,
		Theme = { ScrollBarImageColor3 = "Border" },
	})
	session.list = list
	Factory.new("Frame", {
		Position = UDim2.new(0, 0, 1, -FOOTER - 1),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = surface,
		Theme = { BackgroundColor3 = "PaletteDivider" },
	})
	Factory.text({
		Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
			then "Tap a result to open it" else "↑↓  Navigate     ↵  Open     Esc  Close",
		Typography = "Hint",
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.new(0, 8, 1, -FOOTER),
		Size = UDim2.new(1, -16, 0, FOOTER),
		Parent = surface,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local function place()
		local geometry = CommandPalette.layout(layer.AbsoluteSize, #session.results)
		position.Size = UDim2.fromOffset(geometry.width, geometry.height)
		position.Position = UDim2.fromOffset(geometry.x, geometry.y)
		list.Size = UDim2.new(1, 0, 0, geometry.listHeight)
		for _, row in session.rows do
			if row:IsA("TextButton") then
				local available = math.max(0, geometry.width - PAD * 2 - 54 - row:GetAttribute("StatusWidth"))
				local titleWidth = math.floor(available * 0.55)
				row.Title.Size = UDim2.fromOffset(titleWidth, ROW)
				row.Path.Position = UDim2.fromOffset(42 + titleWidth + 8, 0)
				row.Path.Size = UDim2.fromOffset(math.max(0, available - titleWidth - 8), ROW)
			end
		end
	end
	session.highlight = function(index: number, scroll: boolean?)
		session.selected = if #session.results == 0 then 0 else math.clamp(index, 1, #session.results)
		for i, row in session.rows do
			if row:IsA("TextButton") then
				Animations.tween(row, { BackgroundTransparency = if i == session.selected then 0 else 1 }, 0.08)
			end
		end
		if scroll and session.selected > 0 then
			local top = PAD + (session.selected - 1) * (ROW + GAP)
			local y, view = list.CanvasPosition.Y, list.AbsoluteWindowSize.Y
			if top < y then
				list.CanvasPosition = Vector2.new(0, top)
			elseif top + ROW > y + view then
				list.CanvasPosition = Vector2.new(0, math.max(0, top + ROW - view))
			end
		end
	end
	session.activate = function(index: number)
		local entry = session.results[index]
		if entry and self.popup then
			self.popup.close()
			entry.activate()
		end
	end
	local function render()
		for _, row in session.rows do
			row:Destroy()
		end
		table.clear(session.rows)
		session.results = registry:search(query.Text, registry:count())
		for i, entry in session.results do
			local row = Factory.button({
				Name = "Result",
				Position = UDim2.fromOffset(PAD, PAD + (i - 1) * (ROW + GAP)),
				Size = UDim2.new(1, -PAD * 2, 0, ROW),
				Parent = list,
				Theme = { BackgroundColor3 = "PaletteSelected" },
			}, { Factory.corner("MD") })
			Icons.create(Icons.spec(entry.icon), 18, { Position = UDim2.fromOffset(12, 12), Parent = row })
			Factory.text({
				Name = "Title",
				Text = entry.title,
				Typography = "Feature",
				Position = UDim2.fromOffset(42, 0),
				Parent = row,
			})
			Factory.text({
				Name = "Path",
				Text = entry.subtitle or "",
				Typography = "Description",
				Parent = row,
				Theme = { TextColor3 = "TextSecondary" },
			})
			local state = entry.state and entry.state()
			local status = state or entry.shortcut
			row:SetAttribute("StatusWidth", if status then 64 else 0)
			if status then
				Factory.text({
					Text = status,
					Typography = "Description",
					TextXAlignment = Enum.TextXAlignment.Right,
					Position = UDim2.new(1, -72, 0, 0),
					Size = UDim2.fromOffset(60, ROW),
					Parent = row,
					Theme = { TextColor3 = "TextSecondary" },
				})
			end
			row.MouseEnter:Connect(function()
				if session.open then session.highlight(i) end
			end)
			row.Activated:Connect(function()
				session.activate(i)
			end)
			session.rows[i] = row
		end
		if #session.results == 0 then
			session.rows[1] = Factory.text({
				Text = if query.Text == "" then "Nothing to search yet" else `No results for "{query.Text}"`,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromOffset(PAD, PAD),
				Size = UDim2.new(1, -PAD * 2, 0, ROW),
				Parent = list,
				Theme = { TextColor3 = "TextSecondary" },
			})
		end
		local count = math.max(1, #session.results)
		list.CanvasSize = UDim2.fromOffset(0, PAD * 2 + count * ROW + (count - 1) * GAP)
		place()
		list.CanvasPosition = Vector2.zero
		session.highlight(1)
	end
	session.refresh = render
	local changed = cleanup:connect(query:GetPropertyChangedSignal("Text"), render)
	render()

	local group
	local function fadeGroup()
		if not group then
			group = Factory.new("CanvasGroup", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 2,
				Parent = position,
			}, { Factory.corner(RADIUS) })
			surface.Parent = group
		end
		return group
	end
	local managerFinish
	session.finish = function()
		if session.finished then return end
		session.finished = true
		if managerFinish then managerFinish() end
		cleanup:clean()
		if self.closing == session then self.closing = nil end
	end
	self.popup = window.ctx.popups:open({
		content = position,
		layer = layer,
		backdrop = dim,
		scale = 1,
		modal = true,
		place = place,
		onClose = function()
			session.open = false
			self.lastQuery = query.Text
			changed:Disconnect()
			query:ReleaseFocus()
			self.popup, self.session = nil, nil
			self.closing = session
			-- Retiring visuals must stop intercepting input before the fade ends.
			for _, inst in foregroundGui:GetDescendants() do
				if inst:IsA("GuiObject") then inst.Interactable = false end
			end
		end,
		onClosing = function(finish)
			managerFinish = finish
			if self.destroyed or window.destroyed or Animations.reducedMotion then
				session.finish()
				return
			end
			local fade = fadeGroup()
			Animations.tween(dim, { BackgroundTransparency = 1 }, MOTION)
			shadow:setVisible(false, MOTION)
			local tween = Animations.tween(fade, { GroupTransparency = 1 }, MOTION)
			cleanup:connect(tween.Completed, function(state)
				if state == Enum.PlaybackState.Completed then session.finish() end
			end)
		end,
	})
	if not Animations.reducedMotion then
		local fade = fadeGroup()
		shadow:setVisible(false)
		shadow:setVisible(true, MOTION)
		fade.GroupTransparency = 1
		fade.Position = UDim2.fromOffset(0, 8)
		Animations.tween(fade, { Position = UDim2.new() }, MOTION)
		local tween = Animations.tween(fade, { GroupTransparency = 0 }, MOTION)
		cleanup:connect(tween.Completed, function(state)
			if state == Enum.PlaybackState.Completed and session.open then
				surface.Parent = position
				group:Destroy()
				group = nil
			end
		end)
	end
	task.defer(function()
		if session.open then
			query:CaptureFocus()
			query.CursorPosition = #query.Text + 1
		end
	end)
end

function CommandPalette:Destroy()
	self.destroyed = true
	if self.popup then self.popup.close() end
	if self.closing then self.closing.finish() end
end

return CommandPalette

end

-- Overlays/Dialog
loaders[nodes["Overlays/Dialog"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Util = require(Core.Util)
local PopupManager = require(script.Parent.PopupManager)
local Button = require(script.Parent.Parent.Components.Button)

local Dialog = {}

-- Scrollable modal shared by task and config views. Use native size inside the safe area.
function Dialog.panel(popups, options)
	local surface = PopupManager.surface(options.Width, {
		Name = options.Name, AutomaticSize = Enum.AutomaticSize.None, ClipsDescendants = true,
	})
	local header = Factory.new("Frame", {
		Size = UDim2.new(1, -24, 0, 54), Position = UDim2.fromOffset(12, 4),
		BackgroundTransparency = 1, Parent = surface,
	})
	Factory.text({
		Text = options.Title, Typography = "WindowTitle", Size = UDim2.new(1, -82, 0, 26),
		Position = UDim2.fromOffset(0, 13), Parent = header,
	})
	local close = Button.make({ Text = "Close", Height = 44, Width = 72, Variant = "Ghost" })
	close.Position, close.Parent = UDim2.new(1, -72, 0, 5), header

	local footerHeight = if options.Footer then 58 else 0
	local list = Factory.new("ScrollingFrame", {
		Name = "Items", Position = UDim2.fromOffset(12, 60), Size = UDim2.new(1, -24, 1, -72 - footerHeight),
		BackgroundTransparency = 1, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 4,
		Theme = { ScrollBarImageColor3 = "Border" }, Parent = surface,
	}, { Factory.list(7), Factory.padding(2, 6, 4, 0) })
	local footer
	if options.Footer then
		footer = Factory.new("Frame", {
			Name = "Footer", Position = UDim2.new(0, 12, 1, -50), Size = UDim2.new(1, -24, 0, 44),
			BackgroundTransparency = 1, Parent = surface,
		}, { Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
	end
	local popup = popups:open({
		content = surface, modal = true, scale = 1, shadow = "Large",
		group = options.Group, onClose = options.OnClose,
		policy = { CloseOnOutsideClick = options.CloseOnOutsideClick, CloseOnEscape = options.CloseOnEscape },
		place = function(p)
			local room = p.layer.AbsoluteSize
			local width = math.max(0, math.min(options.Width, room.X - 20))
			local height = math.max(0, math.min(options.Height, room.Y - 20))
			surface.Size = UDim2.fromOffset(width, height)
			surface.Position = UDim2.fromOffset(math.floor((room.X - width) / 2), math.floor((room.Y - height) / 2))
		end,
	})
	close.Activated:Connect(function() popup.close() end)
	return popup, list, footer
end

export type Options = {
	Title: string,
	Content: string?,
	ConfirmText: string?,
	CancelText: string?,
	Destructive: boolean?,
	WindowLocal: boolean?,
	Width: number?,
	Group: string?,
	CloseOnOutsideClick: boolean?,
	CloseOnEscape: boolean?,
	OnClose: (() -> ())?,
	OnConfirm: (() -> ())?,
	OnCancel: (() -> ())?,
}

function Dialog.confirm(popups, within: GuiObject, options: Options)
	local width = math.clamp(tonumber(options.Width) or 360, 260, 600)
	local surface = PopupManager.surface(width, { Name = "Dialog" })
	local layer, dimmer, place
	local blocked = {}
	if options.WindowLocal then
		local zIndex = 1
		for _, child in within:GetChildren() do
			if child:IsA("GuiObject") then
				zIndex = math.max(zIndex, child.ZIndex + 1)
				blocked[child] = child.Interactable
				child.Interactable = false
			end
		end
		layer = Factory.new("Frame", { Name = "WindowModalLayer", Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1, ZIndex = zIndex, Parent = within })
		layer:SetAttribute("NoWindowDrag", true)
		local corner = within:FindFirstChildOfClass("UICorner")
		dimmer = Factory.new("Frame", { Name = "WindowDimmer", Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 1, Parent = layer },
			{ Factory.new("UICorner", { CornerRadius = if corner then corner.CornerRadius else UDim.new(0, Theme.get("RadiusWindow")) }) })
		-- The window already supplies UIScale; relative geometry follows movement and resizing.
		surface.Size = UDim2.new(1, -24, 0, 0)
		Factory.new("UISizeConstraint", { MaxSize = Vector2.new(width, math.huge), Parent = surface })
		place = function()
			surface.AnchorPoint = Vector2.new(0.5, 0.5)
			surface.Position = UDim2.fromScale(0.5, 0.5)
		end
	end
	surface:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 16)
	Factory.list(6).Parent = surface
	Factory.padding(18).Parent = surface

	Factory.text({
		Text = options.Title,
		Typography = "WindowTitle",
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 1,
		Parent = surface,
	})
	if options.Content then
		Factory.text({
			Text = options.Content,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = surface,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local actions = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = surface,
	}, {
		Factory.padding(12, 0, 0, 0),
		Factory.list(8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})

	local popup
	local decided = false
	local function finish(confirmed: boolean)
		if decided then
			return
		end
		decided = true
		popup.close()
		Util.safeCall(if confirmed then options.OnConfirm else options.OnCancel)
	end

	local cancel = Button.make({ Text = options.CancelText or "Cancel", Variant = "Ghost", LayoutOrder = 1 })
	cancel.Parent = actions
	cancel.Activated:Connect(function()
		finish(false)
	end)

	local confirm = Button.make({
		Text = options.ConfirmText or "Confirm",
		-- A destructive confirmation is the one place a filled red button belongs.
		Variant = if options.Destructive then "Danger" else "Primary",
		LayoutOrder = 2,
	})
	confirm.Parent = actions
	confirm.Activated:Connect(function()
		finish(true)
	end)

	popup = popups:open({
		content = surface,
		within = within,
		placement = "center",
		modal = true,
		layer = layer,
		backdrop = dimmer,
		scale = if options.WindowLocal then 1 else nil,
		place = place,
		shadow = "Large",
		radius = 16,
		group = options.Group,
		policy = { CloseOnOutsideClick = options.CloseOnOutsideClick, CloseOnEscape = options.CloseOnEscape },
		onClose = function()
			if layer then
				layer:Destroy()
				for child, interactable in blocked do
					if child.Parent == within then child.Interactable = interactable end
				end
			end
			if not decided then
				decided = true
				Util.safeCall(options.OnCancel)
			end
			Util.safeCall(options.OnClose)
		end,
	})
	return popup
end

return Dialog

end

-- Overlays/DynamicIsland
loaders[nodes["Overlays/DynamicIsland"]] = function(script, require)
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Util = require(Core.Util)

local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local METRICS = {
	Top = 8,
	Width = if TOUCH_ONLY then 186 else 178,
	Height = if TOUCH_ONLY then 36 else 32,
	Wide = 348,
	Radius = 28,
	Bars = 4,
	MaxPinned = 6,
}

local STYLES = { "Show on Hover", "Always Show" }

local KIND_TOKENS = {
	neutral = "TextPrimary",
	info = "Accent",
	accent = "Accent",
	success = "Success",
	warning = "Warning",
	danger = "Danger",
	error = "Danger",
}

local ACTIVITY_ICONS = {
	info = "circle-i",
	success = "circle-check",
	warning = "triangle-exclamation",
	error = "circle-x",
	danger = "circle-x",
}

local function escapeRich(text: any): string
	local s = tostring(text or "")
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function formatDuration(seconds: number): string
	seconds = math.max(math.floor(seconds), 0)
	local days = math.floor(seconds / 86400)
	local hours = math.floor(seconds / 3600) % 24
	local mins = math.floor(seconds / 60) % 60
	if days > 0 then
		return string.format("%dd %dh", days, hours)
	elseif hours > 0 then
		return string.format("%dh %dm", hours, mins)
	elseif mins > 0 then
		return string.format("%dm %ds", mins, seconds % 60)
	end
	return string.format("%ds", seconds)
end

local function healthColor(value: number, good: number, warn: number, invert: boolean?): Color3
	if type(value) ~= "number" then
		return Theme.get("TextPrimary")
	end
	if invert then
		if value <= good then
			return Theme.get("Success")
		elseif value <= warn then
			return Theme.get("Warning")
		end
		return Theme.get("Danger")
	end
	if value >= good then
		return Theme.get("Success")
	elseif value >= warn then
		return Theme.get("Warning")
	end
	return Theme.get("Danger")
end

local function resolveStatusColor(kind: string?, customColor: Color3?): Color3
	if typeof(customColor) == "Color3" then
		return customColor
	end
	local token = KIND_TOKENS[string.lower(tostring(kind or "neutral"))] or "TextPrimary"
	return Theme.get(token)
end

local cachedGameName: string? = nil
local function fetchGameName(callback: (string) -> ())
	if cachedGameName then
		callback(cachedGameName)
		return
	end
	task.spawn(function()
		local name = "Roblox Experience"
		if game.PlaceId > 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, game.PlaceId)
			if ok and type(info) == "table" and type(info.Name) == "string" and info.Name ~= "" then
				name = info.Name
			end
		end
		cachedGameName = name
		callback(name)
	end)
end

export type StatusOptions = {
	Id: string?,
	Title: string?,
	Name: string?,
	Label: string?,
	Value: any?,
	Text: any?,
	Content: any?,
	Kind: string?,
	Color: Color3?,
	PinToPill: boolean?,
	PinToHome: boolean?,
	ShowInCompact: boolean?,
	Visible: boolean?,
	Update: (() -> (any, any?))?,
	UpdateRate: number?,
}

export type Options = {
	Title: string?,
	Icon: any?,
	Style: string?,
	Draggable: boolean?,
	MaxPinned: number?,
}

local DynamicIsland = {}
DynamicIsland.__index = DynamicIsland
DynamicIsland.Styles = STYLES

function DynamicIsland.new(window, options: Options?)
	options = options or {}
	local self = setmetatable({
		window = window,
		cleanup = Cleanup.new(),
		title = options.Title or window.options.Title or "MacUI",
		iconSpec = options.Icon or "sparkles",
		style = if table.find(STYLES, options.Style) then options.Style else "Show on Hover",
		draggable = options.Draggable ~= false,
		maxPinned = math.max(1, math.floor(tonumber(options.MaxPinned) or METRICS.MaxPinned)),
		sessionStart = os.clock(),
		mode = "Compact",
		modeGen = 0,
		morphGen = 0,
		activityGen = 0,
		hoverGen = 0,
		hovered = false,
		pressed = false,
		dragging = false,
		wasDragged = false,
		activityActive = false,
		splitActive = false,
		runningCount = 0,
		fps = 60,
		anchor = nil :: Vector2?,
		ghost = nil :: Frame?,
		statuses = {},
		statusById = {},
		statusAuto = 0,
		statusRows = {},
		statusListeners = {},
		destroyed = false,
	}, DynamicIsland)

	self:_build()
	return self
end

function DynamicIsland:_makeGhost(pos: Vector2, size: Vector2, radius: number)
	if self.ghost then
		self.ghost:Destroy()
		self.ghost = nil
	end
	local ghost = Factory.new("Frame", {
		Name = "IslandGhost",
		Position = UDim2.fromOffset(math.round(pos.X), math.round(pos.Y)),
		Size = UDim2.fromOffset(math.round(size.X), math.round(size.Y)),
		BackgroundTransparency = 1,
		ZIndex = 29,
		Parent = self.window.safeArea,
		Theme = { BackgroundColor3 = "Background" },
	})
	local corner = Factory.new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = ghost })
	local stroke = Factory.stroke("Border", 1)
	stroke.Parent = ghost
	self.ghost = ghost
	return ghost, stroke, corner
end

function DynamicIsland:_morphGhost(ghost: Frame, corner: UICorner, pos: Vector2, size: Vector2, radius: number, duration: number)
	Animations.tween(ghost, {
		Position = UDim2.fromOffset(math.round(pos.X), math.round(pos.Y)),
		Size = UDim2.fromOffset(math.round(size.X), math.round(size.Y)),
	}, duration, Enum.EasingStyle.Quint)
	Animations.tween(corner, { CornerRadius = UDim.new(0, radius) }, duration, Enum.EasingStyle.Quint)
end

function DynamicIsland:_fadeGhost(ghost: Frame, stroke: UIStroke, duration: number)
	Animations.tween(ghost, { BackgroundTransparency = 1 }, duration, Enum.EasingStyle.Quad)
	Animations.tween(stroke, { Transparency = 1 }, duration, Enum.EasingStyle.Quad)
	task.delay(if Animations.reducedMotion then 0 else duration + 0.02, function()
		if self.ghost == ghost then
			self.ghost = nil
		end
		if ghost.Parent then
			ghost:Destroy()
		end
	end)
end

function DynamicIsland:_anchorPoint(): Vector2
	local area = self.window.safeArea.AbsoluteSize
	if not self.anchor then
		return Vector2.new(area.X / 2, METRICS.Top)
	end
	return Vector2.new(self.anchor.X * area.X, self.anchor.Y * area.Y)
end

function DynamicIsland:_clampPosition(size: Vector2, desired: Vector2?): Vector2
	local area = self.window.safeArea.AbsoluteSize
	local pt = desired or self:_anchorPoint()
	local pad = 6
	local halfW = size.X / 2
	local x = math.clamp(pt.X, halfW + pad, math.max(area.X - halfW - pad, halfW + pad))
	local y = math.clamp(pt.Y, pad, math.max(area.Y - size.Y - pad, pad))
	return Vector2.new(x, y)
end

function DynamicIsland:_place(size: Vector2, duration: number?, style: Enum.EasingStyle?)
	local pos = self:_clampPosition(size)
	Animations.tween(self.island, {
		Position = UDim2.fromOffset(math.round(pos.X), math.round(pos.Y)),
	}, duration, style or Enum.EasingStyle.Quint)
end

function DynamicIsland:_targetDimensions(mode: string): (Vector2, number)
	if mode == "Expanded" then
		local h = math.max(self.expandedBody.AbsoluteSize.Y, 132) + 28
		return Vector2.new(METRICS.Wide, math.round(h)), METRICS.Radius
	elseif mode == "Activity" then
		local h = math.max(self.activityBody.AbsoluteSize.Y, 34) + 26
		return Vector2.new(METRICS.Wide, math.round(h)), METRICS.Radius
	end
	return Vector2.new(METRICS.Width, METRICS.Height), math.floor(METRICS.Height / 2)
end

function DynamicIsland:_build()
	local parent = self.window.safeArea

	local island = self.cleanup:add(Factory.new("CanvasGroup", {
		Name = "DynamicIsland",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, METRICS.Top),
		Size = UDim2.fromOffset(METRICS.Width, METRICS.Height),
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 30,
		Parent = parent,
		Theme = { BackgroundColor3 = "Background" },
	}))
	self.island = island
	self.corner = Factory.new("UICorner", { CornerRadius = UDim.new(0, math.floor(METRICS.Height / 2)), Parent = island })
	self.stroke = Factory.stroke("Border", 0.25)
	self.stroke.Parent = island
	self.scale = Factory.new("UIScale", { Scale = 1, Parent = island })
	self.compactFactor = self.cleanup:add(Instance.new("NumberValue"))
	self.compactFactor.Value = 1

	local function makeView(name: string): CanvasGroup
		return Factory.new("CanvasGroup", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.new(0, METRICS.Wide, 0, 520),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Parent = island,
		})
	end

	-- 1. COMPACT VIEW
	local compact = Factory.new("CanvasGroup", {
		Name = "Compact",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 0,
		Parent = island,
	})
	self.compactView = compact

	local compactFill = Factory.new("Frame", {
		Name = "CompactFill",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = compact,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 205, 212)),
		}),
	})
	self.compactFill = compactFill

	local badgeSize = METRICS.Height - 10
	local iconBadge = Factory.new("Frame", {
		Name = "IconBadge",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 5, 0.5, 0),
		Size = UDim2.fromOffset(badgeSize, badgeSize),
		BackgroundTransparency = 0.82,
		ZIndex = 2,
		Parent = compact,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.round() })
	self.iconBadge = iconBadge
	self:_rebuildIcon()

	self.compactTitle = Factory.text({
		Name = "Title",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, METRICS.Height + 2, 0.5, 0),
		Size = UDim2.new(1, -(METRICS.Height + 2 + 68), 0, 18),
		Text = self.title,
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 13,
		ZIndex = 2,
		Parent = compact,
		Theme = { TextColor3 = "TextPrimary" },
	})

	self.compactRight = Factory.new("Frame", {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = compact,
	}, {
		Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})

	self.healthDot = Factory.new("Frame", {
		Name = "HealthDot",
		Size = UDim2.fromOffset(6, 6),
		LayoutOrder = -1,
		Parent = self.compactRight,
		Theme = { BackgroundColor3 = "Success" },
	}, { Factory.round() })

	self.compactTimer = Factory.text({
		Name = "Timer",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = "0s",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 0,
		Parent = self.compactRight,
		Theme = { TextColor3 = "TextMuted" },
	})

	local waveWidth = METRICS.Bars * 3 + (METRICS.Bars - 1) * 2
	self.waveform = Factory.new("Frame", {
		Name = "Waveform",
		Size = UDim2.fromOffset(waveWidth, 16),
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 1,
		Parent = self.compactRight,
	})
	self.bars = {}
	for i = 1, METRICS.Bars do
		local bar = Factory.new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, (i - 1) * 5, 0.5, 0),
			Size = UDim2.fromOffset(3, 3),
			Parent = self.waveform,
			Theme = { BackgroundColor3 = "Accent" },
		}, { Factory.round() })
		self.bars[i] = bar
	end

	self.compactCount = Factory.text({
		Name = "Count",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = "",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.None,
		Visible = false,
		LayoutOrder = 2,
		Parent = self.compactRight,
		Theme = { TextColor3 = "TextPrimary" },
	})

	self.compactPinnedLabel = Factory.text({
		Name = "PinnedText",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.new(1, -(METRICS.Height + 14), 0, 18),
		Text = "",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1,
		ZIndex = 2,
		Parent = compact,
		Theme = { TextColor3 = "TextPrimary" },
	})

	-- Satellite Bubble (pops out beside the compact pill when running + pinned status)
	self.bubble = self.cleanup:add(Factory.button({
		Name = "IslandBubble",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 0,
		Visible = false,
		ZIndex = 30,
		Parent = parent,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.round(),
		Factory.stroke("Border", 0.25),
	}))
	self.bubbleProgress = self.cleanup:add(Instance.new("NumberValue"))
	self.bubbleProgress.Value = 0

	self.cleanup:connect(self.bubble.Activated, function()
		if self.window.minimized then
			self.window:SetMinimized(false)
		end
	end)

	-- 2. EXPANDED VIEW
	local expanded = makeView("Expanded")
	self.expandedView = expanded

	local expandedBody = Factory.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(16, 14),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = expanded,
	}, { Factory.list(8, false) })
	self.expandedBody = expandedBody

	-- Header row: avatar + display name + game name + session timer
	local headerRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = expandedBody,
	})

	local lp = Players.LocalPlayer
	self.avatarImage = Factory.new("ImageLabel", {
		Size = UDim2.fromOffset(48, 48),
		Image = if lp and lp.UserId > 0 then `rbxthumb://type=AvatarHeadShot&id={lp.UserId}&w=150&h=150` else "",
		ScaleType = Enum.ScaleType.Crop,
		Parent = headerRow,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner(12) })

	self.avatarFallback = Icons.create({ Icon = "person", Color = "TextMuted" }, 22, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Visible = not (lp and lp.UserId > 0),
		Parent = self.avatarImage,
	})

	self.playerNameLabel = Factory.text({
		Position = UDim2.fromOffset(60, 4),
		Size = UDim2.new(1, -152, 0, 20),
		Text = if lp then lp.DisplayName else "Player",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 15,
		Parent = headerRow,
		Theme = { TextColor3 = "TextPrimary" },
	})

	self.gameNameLabel = Factory.text({
		Position = UDim2.fromOffset(60, 26),
		Size = UDim2.new(1, -152, 0, 16),
		Text = "Loading experience...",
		Typography = "Description",
		Parent = headerRow,
		Theme = { TextColor3 = "TextMuted" },
	})
	fetchGameName(function(name)
		if not self.destroyed and self.gameNameLabel.Parent then
			self.gameNameLabel.Text = name
		end
	end)

	self.expandedTimer = Factory.text({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Size = UDim2.fromOffset(92, 24),
		Text = "0s",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = headerRow,
		Theme = { TextColor3 = "TextPrimary" },
	})

	Factory.text({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 27),
		Size = UDim2.fromOffset(92, 14),
		Text = "session",
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = headerRow,
		Theme = { TextColor3 = "TextMuted" },
	})

	-- Keep avatar & player name synced with MacUI's AutoCensorUser setting
	if type(self.window.ObserveAccount) == "function" then
		self.cleanup:add(self.window:ObserveAccount(function(data)
			if self.destroyed then return end
			self.playerNameLabel.Text = data.displayName or (if lp then lp.DisplayName else "Player")
			if data.avatar and data.avatar ~= "" then
				self.avatarImage.Image = data.avatar
				self.avatarFallback.Visible = false
			else
				self.avatarImage.Image = ""
				self.avatarFallback.Visible = true
			end
		end))
	end

	-- Performance meters row: FRAME RATE & PING
	local metersRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = expandedBody,
	})

	local function makeMeter(pos: UDim2, labelText: string)
		local holder = Factory.new("Frame", {
			Position = pos,
			Size = UDim2.new(0.5, -10, 1, 0),
			BackgroundTransparency = 1,
			Parent = metersRow,
		})
		local valLabel = Factory.text({
			Size = UDim2.new(1, -68, 0, 24),
			Text = "-",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 18,
			RichText = true,
			Parent = holder,
			Theme = { TextColor3 = "TextPrimary" },
		})
		Factory.text({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 6),
			Size = UDim2.fromOffset(68, 14),
			Text = labelText,
			Typography = "Hint",
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = holder,
			Theme = { TextColor3 = "TextMuted" },
		})
		local rail = Factory.new("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -3),
			Size = UDim2.new(1, 0, 0, 3),
			Parent = holder,
			Theme = { BackgroundColor3 = "SurfaceActive" },
		}, { Factory.round() })
		local fill = Factory.new("Frame", {
			Size = UDim2.fromScale(0.1, 1),
			Parent = rail,
			Theme = { BackgroundColor3 = "Success" },
		}, { Factory.round() })
		return fill, valLabel
	end

	self.fpsBar, self.fpsLabel = makeMeter(UDim2.fromScale(0, 0), "FRAME RATE")
	self.pingBar, self.pingLabel = makeMeter(UDim2.new(0.5, 10, 0, 0), "PING")

	-- Stat chips row: Players, Running, Page
	local chipsRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = expandedBody,
	}, { Factory.list(8, true) })

	local function makeChip(order: number, keyText: string, valueToken: string?)
		local pill = Factory.new("Frame", {
			Size = UDim2.fromOffset(0, 28),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = order,
			Parent = chipsRow,
			Theme = { BackgroundColor3 = "Surface" },
		}, {
			Factory.round(),
			Factory.padding(0, 12),
			Factory.list(6, true),
		})
		Factory.text({
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = keyText,
			Typography = "Description",
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 1,
			Parent = pill,
			Theme = { TextColor3 = "TextMuted" },
		})
		return Factory.text({
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = "-",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = pill,
			Theme = { TextColor3 = valueToken or "TextPrimary" },
		})
	end

	self.playersChip = makeChip(1, "Players")
	self.runningChip = makeChip(2, "Running", "Accent")
	self.pageChip = makeChip(3, "Page")

	-- Active toggles line
	self.runningListLabel = Factory.text({
		Size = UDim2.new(1, 0, 0, 16),
		Text = "",
		Typography = "Description",
		RichText = true,
		Visible = false,
		LayoutOrder = 4,
		Parent = expandedBody,
		Theme = { TextColor3 = "TextPrimary" },
	})

	-- Custom statuses divider & container
	self.statusDivider = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundTransparency = 0.45,
		Visible = false,
		LayoutOrder = 5,
		Parent = expandedBody,
		Theme = { BackgroundColor3 = "Border" },
	})

	self.statusContainer = Factory.new("Frame", {
		Name = "Statuses",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 6,
		Parent = expandedBody,
	}, { Factory.list(4, false) })

	-- Footer hint
	self.hintLabel = Factory.text({
		Size = UDim2.new(1, 0, 0, 14),
		Text = "",
		Typography = "Hint",
		LayoutOrder = 7,
		Parent = expandedBody,
		Theme = { TextColor3 = "TextMuted" },
	})

	-- 3. LIVE ACTIVITY NOTIFICATION VIEW
	local activity = makeView("Activity")
	self.activityView = activity

	self.activityBody = Factory.new("Frame", {
		Position = UDim2.fromOffset(16, 13),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = activity,
	})

	self.activityIconBg = Factory.new("Frame", {
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 0.84,
		Parent = self.activityBody,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.round() })

	self.activityIcon = Icons.create({ Icon = "bell", Color = "Accent" }, 17, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = self.activityIconBg,
	})

	local activityTextCol = Factory.new("Frame", {
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -46, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.activityBody,
	}, { Factory.list(2, false) })

	self.activityTitle = Factory.text({
		Size = UDim2.new(1, 0, 0, 18),
		Text = "",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 14,
		LayoutOrder = 1,
		Parent = activityTextCol,
		Theme = { TextColor3 = "TextPrimary" },
	})

	self.activityContent = Factory.text({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = "",
		Typography = "Description",
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		MaxVisibleGraphemes = 140,
		LayoutOrder = 2,
		Parent = activityTextCol,
		Theme = { TextColor3 = "TextSecondary" },
	})

	self.views = {
		Compact = self.compactView,
		Expanded = self.expandedView,
		Activity = self.activityView,
	}

	-- Full-surface hit button for hover, drag & click-to-restore
	local hit = Factory.button({
		Name = "Hit",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = island,
	})
	self.hitButton = hit

	-- Hover expand / collapse (desktop)
	self.cleanup:connect(hit.MouseEnter, function()
		if TOUCH_ONLY or self.dragging then return end
		self.hovered = true
		self.hoverGen += 1
		local gen = self.hoverGen
		if self.mode == "Expanded" then return end
		if not self.pressed then
			Animations.tween(self.scale, { Scale = 1.04 }, 0.18, Enum.EasingStyle.Quint)
		end
		task.delay(0.12, function()
			if not self.destroyed and self.hoverGen == gen and self.hovered and self.window.minimized and not self.dragging then
				self:refresh()
				self:_updateMetrics()
				self:_setMode("Expanded", false)
			end
		end)
	end)

	self.cleanup:connect(hit.MouseLeave, function()
		self.hovered = false
		self.hoverGen += 1
		local gen = self.hoverGen
		if not self.pressed then
			Animations.tween(self.scale, { Scale = 1 }, 0.25, Enum.EasingStyle.Quint)
		end
		task.delay(if self.mode == "Expanded" then 0.28 else 0.1, function()
			if not self.destroyed and self.hoverGen == gen and not self.hovered and self.window.minimized then
				self:_settle()
			end
		end)
	end)

	-- Dragging & press bounce
	local dragOrigin: Vector2? = nil
	local startPos: Vector2? = nil

	self.cleanup:connect(hit.InputBegan, function(input)
		if not Input.isPointer(input) then return end
		self.pressed = true
		self.wasDragged = false
		Animations.tween(self.scale, { Scale = 0.95 }, 0.12, Enum.EasingStyle.Quad)
		if self.draggable then
			dragOrigin = Input.position(input)
			startPos = self:_clampPosition(Vector2.new(METRICS.Width, METRICS.Height))
		end
	end)

	self.cleanup:connect(UserInputService.InputChanged, function(input)
		if not dragOrigin or not startPos or not Input.isMove(input) or not self.window.minimized then
			return
		end
		local delta = Input.position(input) - dragOrigin
		if not self.dragging then
			if delta.Magnitude < (if TOUCH_ONLY then 10 else 6) then
				return
			end
			self.dragging = true
			self.wasDragged = true
			self.hovered = false
			self:_setMode("Compact", false)
			Animations.tween(self.scale, { Scale = 1.06 }, 0.2, Enum.EasingStyle.Quint)
		end
		local clamped = self:_clampPosition(Vector2.new(METRICS.Width, METRICS.Height), startPos + delta)
		local area = self.window.safeArea.AbsoluteSize
		self.anchor = Vector2.new(clamped.X / math.max(area.X, 1), clamped.Y / math.max(area.Y, 1))
		self.island.Position = UDim2.fromOffset(math.round(clamped.X), math.round(clamped.Y))
	end)

	self.cleanup:connect(UserInputService.InputEnded, function(input)
		if not Input.isPointer(input) then return end
		dragOrigin = nil
		startPos = nil
		if self.pressed then
			self.pressed = false
			Animations.tween(self.scale, { Scale = 1 }, 0.35, Enum.EasingStyle.Back)
		end
		if self.dragging then
			self.dragging = false
			local area = self.window.safeArea.AbsoluteSize
			local centerTop = Vector2.new(area.X / 2, METRICS.Top)
			local current = self:_clampPosition(Vector2.new(METRICS.Width, METRICS.Height))
			if (current - centerTop).Magnitude < 28 then
				self.anchor = nil
				self:_place(Vector2.new(METRICS.Width, METRICS.Height), 0.35, Enum.EasingStyle.Back)
			end
			if not TOUCH_ONLY then
				self.hovered = Input.inside(self.island, UserInputService:GetMouseLocation())
			end
			task.delay(0.1, function()
				if not self.destroyed and self.window.minimized and not self.dragging then
					self:_settle()
				end
			end)
		end
	end)

	self.cleanup:connect(hit.Activated, function()
		if self.wasDragged then
			self.wasDragged = false
			return
		end
		if self.window.minimized then
			self.window:SetMinimized(false)
		end
	end)

	self.cleanup:connect(parent:GetPropertyChangedSignal("AbsoluteSize"), function()
		if self.island.Visible and not self.dragging then
			self:_place(Vector2.new(self.island.Size.X.Offset, self.island.Size.Y.Offset), 0)
		end
	end)

	-- Render loop: FPS sampler + animated 4-bar waveform + elastic satellite bubble
	local frameCount, lastSample = 0, os.clock()
	self.cleanup:connect(RunService.RenderStepped, function()
		if self.destroyed then return end
		frameCount += 1
		local now = os.clock()
		if now - lastSample >= 0.5 then
			self.fps = math.floor(frameCount / (now - lastSample) + 0.5)
			frameCount, lastSample = 0, now
		end

		if self.island.Visible and self.runningCount > 0 and self.mode == "Compact" then
			for i, bar in ipairs(self.bars) do
				local wave = 0.5 + 0.5 * math.sin(now * (6 + i * 1.4) + i * 1.9)
				bar.Size = UDim2.fromOffset(3, math.floor(4 + wave * 11 + 0.5))
			end
		end

		-- Elastic satellite bubble positioning & squash/stretch
		local progress = self.bubbleProgress.Value * self.compactFactor.Value
		local showBubble = self.island.Visible and progress > 0.02 and self.island.GroupTransparency < 0.5
		self.bubble.Visible = showBubble
		if showBubble then
			local origin = parent.AbsolutePosition
			local pos = self.island.AbsolutePosition - origin
			local size = self.island.AbsoluteSize
			local diam = math.min(size.Y, METRICS.Height)
			local gap = 6
			local onRight = pos.X + size.X + gap + diam <= parent.AbsoluteSize.X
			local edge = if onRight then pos.X + size.X else pos.X
			local dir = if onRight then 1 else -1
			local fromX = edge - dir * diam * 0.6
			local toX = edge + dir * (gap + diam / 2)
			local x = fromX + (toX - fromX) * progress
			local sc = math.clamp(0.35 + 0.65 * progress, 0, 1.2)
			local stretch = math.sin(math.clamp(progress, 0, 1) * math.pi)
			self.bubble.Position = UDim2.fromOffset(math.round(x), math.round(pos.Y + diam / 2))
			self.bubble.Size = UDim2.fromOffset(
				math.round(diam * sc * (1 + 0.4 * stretch)),
				math.round(diam * sc * (1 - 0.18 * stretch))
			)
			self.bubble.BackgroundTransparency = self.island.GroupTransparency
		end
	end)

	-- Background 0.5s telemetry & refresh loop while minimized
	task.spawn(function()
		while not self.destroyed and self.island.Parent do
			if self.island.Visible and self.window.minimized then
				self:_updateMetrics()
				self:refresh()
			end
			task.wait(0.5)
		end
	end)
end

function DynamicIsland:_rebuildIcon()
	if self.compactIcon and self.compactIcon.Parent then
		self.compactIcon:Destroy()
	end
	local spec = if type(self.iconSpec) == "table" then self.iconSpec else { Icon = self.iconSpec, Color = "Accent" }
	self.compactIcon = Icons.create(spec, 16, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = self.iconBadge,
	})
end

function DynamicIsland:_setSplit(split: boolean)
	if split == self.splitActive then return end
	self.splitActive = split
	self.waveform.Parent = if split then self.bubble else self.compactRight
	self.waveform.AnchorPoint = if split then Vector2.new(0.5, 0.5) else Vector2.new(0, 0)
	self.waveform.Position = if split then UDim2.fromScale(0.5, 0.5) else UDim2.new()
	self.compactRight.Visible = not split
	Animations.tween(self.compactPinnedLabel, { TextTransparency = if split then 0 else 1 }, 0.2, Enum.EasingStyle.Quad)
	Animations.tween(
		self.bubbleProgress,
		{ Value = if split then 1 else 0 },
		if split then 0.52 else 0.28,
		if split then Enum.EasingStyle.Back else Enum.EasingStyle.Quint
	)
	if split then
		self.scale.Scale = 0.96
		Animations.tween(self.scale, { Scale = 1 }, 0.42, Enum.EasingStyle.Back)
	end
end

function DynamicIsland:_setMode(mode: string, instant: boolean?)
	local targetSize, targetRadius = self:_targetDimensions(mode)
	local changed = mode ~= self.mode
	self.mode = mode
	self.modeGen += 1
	local gen = self.modeGen

	local curSize = Vector2.new(self.island.Size.X.Offset, self.island.Size.Y.Offset)
	local growing = targetSize.X > curSize.X + 1 or targetSize.Y > curSize.Y + 1
	local dur = if instant or Animations.reducedMotion then 0 else (if growing then 0.46 else 0.36)

	self:_place(targetSize, dur)
	Animations.tween(self.island, {
		Size = UDim2.fromOffset(math.round(targetSize.X), math.round(targetSize.Y)),
	}, dur, if growing then Enum.EasingStyle.Back else Enum.EasingStyle.Quint)
	Animations.tween(self.corner, { CornerRadius = UDim.new(0, targetRadius) }, dur, Enum.EasingStyle.Quint)

	if changed and not instant and not self.pressed and not self.dragging and not Animations.reducedMotion then
		self.scale.Scale = if growing then 0.96 else 1.03
		Animations.tween(self.scale, { Scale = 1 }, if growing then 0.5 else 0.38, Enum.EasingStyle.Back)
	end

	if changed or instant then
		if instant or Animations.reducedMotion then
			self.compactFactor.Value = if mode == "Compact" then 1 else 0
		elseif mode == "Compact" then
			task.delay(dur * 0.55, function()
				if not self.destroyed and self.modeGen == gen then
					Animations.tween(self.compactFactor, { Value = 1 }, 0.55, Enum.EasingStyle.Back)
				end
			end)
		else
			Animations.tween(self.compactFactor, { Value = 0 }, 0.2, Enum.EasingStyle.Quint)
		end
	end

	if not changed and not instant then
		local active = self.views[mode]
		if active.GroupTransparency > 0 then
			Animations.tween(active, { GroupTransparency = 0 }, 0.2, Enum.EasingStyle.Quad)
		end
		if active ~= self.compactView and active.Position ~= UDim2.fromScale(0.5, 0) then
			Animations.tween(active, { Position = UDim2.fromScale(0.5, 0) }, 0.3, Enum.EasingStyle.Quint)
		end
		return
	end

	for name, view in pairs(self.views) do
		if name ~= mode then
			Animations.tween(view, { GroupTransparency = 1 }, if instant then 0 else 0.14, Enum.EasingStyle.Quad)
		end
	end

	local active = self.views[mode]
	if instant or Animations.reducedMotion then
		active.GroupTransparency = 0
		if active ~= self.compactView then
			active.Position = UDim2.fromScale(0.5, 0)
		end
	else
		if active ~= self.compactView then
			active.Position = UDim2.new(0.5, 0, 0, 6)
		end
		task.delay(0.09, function()
			if not self.destroyed and self.modeGen == gen then
				Animations.tween(active, { GroupTransparency = 0 }, 0.22, Enum.EasingStyle.Quad)
				if active ~= self.compactView then
					Animations.tween(active, { Position = UDim2.fromScale(0.5, 0) }, 0.3, Enum.EasingStyle.Quint)
				end
			end
		end)
	end
end

function DynamicIsland:_settle()
	if not self.window.minimized or not self.island.Visible or self.dragging then
		return
	end
	if self.hovered and not TOUCH_ONLY then
		self:_setMode("Expanded", false)
	elseif self.activityActive then
		self:_setMode("Activity", false)
	elseif self.style == "Always Show" then
		self:refresh()
		self:_updateMetrics()
		self:_setMode("Expanded", false)
	else
		self:_setMode("Compact", false)
	end
end

function DynamicIsland:_collectRunning(): (number, { string })
	local count = 0
	local names = {}
	local seen = {}
	for _, page in self.window.pageOrder do
		for _, section in page.sections do
			for _, card in section.cards do
				if card.options and card.options.Toggle and card:GetEnabled() then
					count += 1
					local t = tostring(card.options.Title or "")
					if t ~= "" and not seen[t] then
						seen[t] = true
						table.insert(names, t)
					end
				end
				for _, control in card.controls do
					if control.ClassName == "Toggle" and control:GetValue() == true then
						count += 1
						local t = tostring(control.options and control.options.Title or "")
						if t ~= "" and not seen[t] then
							seen[t] = true
							table.insert(names, t)
						end
					end
				end
			end
		end
	end
	table.sort(names)
	return count, names
end

function DynamicIsland:_updateMetrics()
	local elapsed = formatDuration(os.clock() - self.sessionStart)
	self.expandedTimer.Text = elapsed
	if not self.compactUsingStatus then
		self.compactTimer.Text = elapsed
	end

	local fpsColor = healthColor(self.fps, 50, 30)
	if not self.compactUsingStatus then
		Animations.tween(self.healthDot, { BackgroundColor3 = fpsColor }, 0.35)
	end

	local mutedHex = Theme.get("TextMuted"):ToHex()
	local unitFmt = `<font size="12" color="#{mutedHex}"> %s</font>`
	self.fpsLabel.Text = `{self.fps}{string.format(unitFmt, "fps")}`
	Animations.tween(self.fpsBar, {
		Size = UDim2.fromScale(math.clamp(self.fps / 60, 0.05, 1), 1),
		BackgroundColor3 = fpsColor,
	}, 0.35, Enum.EasingStyle.Quint)

	local lp = Players.LocalPlayer
	local ok, ping = pcall(function()
		return if lp then math.floor(lp:GetNetworkPing() * 1000) else 0
	end)
	local pingMs = if ok and type(ping) == "number" then math.max(0, ping) else 0
	local pingColor = healthColor(pingMs, 90, 180, true)
	self.pingLabel.Text = `{pingMs}{string.format(unitFmt, "ms")}`
	Animations.tween(self.pingBar, {
		Size = UDim2.fromScale(math.clamp(1 - (pingMs - 40) / 360, 0.05, 1), 1),
		BackgroundColor3 = pingColor,
	}, 0.35, Enum.EasingStyle.Quint)

	self.playersChip.Text = `{#Players:GetPlayers()}/{Players.MaxPlayers}`
	local currentPage = self.window.current
	self.pageChip.Text = if currentPage and currentPage.options then currentPage.options.Title else "-"
end

function DynamicIsland:refresh()
	if self.destroyed then return end

	local count, names = self:_collectRunning()
	if count ~= self.runningCount then
		local increased = count > self.runningCount
		self.runningCount = count
		self.compactCount.Text = tostring(count)
		local accent = Theme.get("Accent")
		local muted = Theme.get("TextMuted")
		for _, bar in ipairs(self.bars) do
			Animations.tween(bar, { BackgroundColor3 = if count > 0 then accent else muted }, 0.25)
			if count == 0 then
				Animations.tween(bar, { Size = UDim2.fromOffset(3, 3) }, 0.25)
			end
		end
		if increased and self.mode == "Compact" and self.island.Visible then
			self.scale.Scale = 1.06
			Animations.tween(self.scale, { Scale = 1 }, 0.38, Enum.EasingStyle.Back)
		end
	end

	self.runningChip.Text = tostring(count)
	local mutedHex = Theme.get("TextMuted"):ToHex()
	if #names > 0 then
		local shown = {}
		for i = 1, math.min(#names, 3) do
			shown[i] = escapeRich(names[i])
		end
		local extra = #names - #shown
		self.runningListLabel.Text = `<font color="#{mutedHex}">Running </font>`
			.. table.concat(shown, `<font color="#{mutedHex}"> · </font>`)
			.. (if extra > 0 then string.format(`<font color="#%s">  +%d</font>`, mutedHex, extra) else "")
		self.runningListLabel.Visible = true
	else
		self.runningListLabel.Visible = false
	end

	-- Collect visible custom statuses
	local visibleStatuses = {}
	local primaryPillStatus = nil
	local compactIdleStatus = nil
	for _, entry in ipairs(self.statuses) do
		if entry.visible then
			table.insert(visibleStatuses, entry)
			if not primaryPillStatus and entry.pinToPill ~= false and entry.value ~= "" then
				primaryPillStatus = entry
			end
			if not compactIdleStatus and entry.showInCompact == true and entry.value ~= "" then
				compactIdleStatus = entry
			end
		end
	end

	-- Compact pill state: split bubble (running + pinned) / active waveform / compact status / idle timer
	local useSplit = count > 0 and primaryPillStatus ~= nil
	if useSplit and primaryPillStatus then
		local col = resolveStatusColor(primaryPillStatus.kind, primaryPillStatus.color)
		local _, _, v = col:ToHSV()
		self.compactPinnedLabel.Text = primaryPillStatus.value
		self.compactPinnedLabel.TextColor3 = if v < 0.35 then Theme.get("TextPrimary") else col
	end
	self:_setSplit(useSplit)

	local showActiveInline = count > 0 and not self.splitActive
	self.compactUsingStatus = (not showActiveInline) and (not self.splitActive) and (compactIdleStatus ~= nil)
	if self.compactUsingStatus and compactIdleStatus then
		local col = resolveStatusColor(compactIdleStatus.kind, compactIdleStatus.color)
		self.compactTimer.Text = compactIdleStatus.value
		self.compactTimer.TextColor3 = col
		self.healthDot.BackgroundColor3 = col
	else
		self.compactTimer.TextColor3 = Theme.get("TextMuted")
	end

	self.healthDot.Visible = not showActiveInline
	self.compactTimer.Visible = not showActiveInline
	self.compactCount.Visible = showActiveInline
	self.waveform.Visible = count > 0
	self.compactRight.Visible = not self.splitActive
	self.compactTitle.Visible = not self.splitActive

	-- Shortcut hint
	local keyName = if self.window.toggleKey and self.window.toggleKey ~= Enum.KeyCode.Unknown
		then Input.keyName(self.window.toggleKey)
		else nil
	self.hintLabel.Text = if TOUCH_ONLY
		then "Tap to open"
		elseif keyName then `Click or press {keyName} to open`
		else "Click to open"

	-- Render custom status rows inside Expanded view (up to maxPinned)
	local shownCount = math.min(#visibleStatuses, self.maxPinned)
	local hasStatuses = shownCount > 0
	self.statusDivider.Visible = hasStatuses
	self.statusContainer.Visible = hasStatuses

	for i = 1, math.max(shownCount, #self.statusRows) do
		local entry = if i <= shownCount then visibleStatuses[i] else nil
		local row = self.statusRows[i]
		if entry then
			if not row then
				local frame = Factory.new("Frame", {
					Size = UDim2.new(1, 0, 0, 22),
					BackgroundTransparency = 0.45,
					LayoutOrder = i,
					Parent = self.statusContainer,
					Theme = { BackgroundColor3 = "Surface" },
				}, {
					Factory.corner(6),
					Factory.padding(0, 10),
				})
				local dot = Factory.new("Frame", {
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 0, 0.5, 0),
					Size = UDim2.fromOffset(6, 6),
					Parent = frame,
					Theme = { BackgroundColor3 = "Accent" },
				}, { Factory.round() })
				local keyLbl = Factory.text({
					Position = UDim2.fromOffset(12, 0),
					Size = UDim2.new(0.48, -12, 1, 0),
					Typography = "Description",
					Parent = frame,
					Theme = { TextColor3 = "TextSecondary" },
				})
				local valLbl = Factory.text({
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.fromScale(1, 0),
					Size = UDim2.new(0.52, -4, 1, 0),
					FontFace = Theme.Fonts.SemiBold,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Right,
					Parent = frame,
					Theme = { TextColor3 = "TextPrimary" },
				})
				row = { Frame = frame, Dot = dot, Key = keyLbl, Value = valLbl }
				self.statusRows[i] = row
			end
			row.Frame.Visible = true
			row.Key.Text = entry.title
			row.Value.Text = entry.value
			local col = resolveStatusColor(entry.kind, entry.color)
			if row.Value.TextColor3 ~= col then
				Animations.tween(row.Value, { TextColor3 = col }, 0.2)
			end
			if row.Dot.BackgroundColor3 ~= col then
				Animations.tween(row.Dot, { BackgroundColor3 = col }, 0.2)
			end
		elseif row then
			row.Frame.Visible = false
		end
	end

	-- Re-fit Expanded height if status rows changed height while expanded
	if self.mode == "Expanded" and self.island.Visible and self.window.minimized and not self.dragging then
		task.defer(function()
			if not self.destroyed and self.mode == "Expanded" and self.window.minimized then
				local target = self:_targetDimensions("Expanded")
				if math.abs(target.Y - self.island.Size.Y.Offset) > 1 then
					self:_setMode("Expanded", false)
				end
			end
		end)
	end
end

function DynamicIsland:_landingBounds(): (Vector2, Vector2)
	self.hovered = false
	self.activityActive = false
	self.activityGen += 1
	self.scale.Scale = 1
	self:_setMode("Compact", true)
	local size = Vector2.new(METRICS.Width, METRICS.Height)
	local center = self:_clampPosition(size)
	return Vector2.new(center.X - size.X / 2, center.Y), size
end

function DynamicIsland:minimize()
	if self.destroyed then return end
	self.morphGen += 1
	local gen = self.morphGen

	local win = self.window
	local area = win.safeArea
	local fromPos = win.root.AbsolutePosition - area.AbsolutePosition
	local fromSize = win.root.AbsoluteSize
	local startTrans = 1
	if self.ghost and self.ghost.Parent then
		fromPos = self.ghost.AbsolutePosition - area.AbsolutePosition
		fromSize = self.ghost.AbsoluteSize
		startTrans = self.ghost.BackgroundTransparency
	end

	self:refresh()
	self:_updateMetrics()
	win:_setBlur(false)

	local radius = Theme.get("RadiusWindow") or 12
	local ghost, stroke, corner = self:_makeGhost(fromPos, fromSize, radius)
	ghost.BackgroundTransparency = startTrans
	stroke.Transparency = startTrans

	self.island.Visible = true
	self.island.GroupTransparency = 1

	if Animations.reducedMotion then
		win.root.Visible = false
		self:_landingBounds()
		self.island.GroupTransparency = 0
		ghost:Destroy()
		self.ghost = nil
		if self.style == "Always Show" then
			self:_settle()
		end
		return
	end

	Animations.tween(ghost, { BackgroundTransparency = 0.08 }, 0.11, Enum.EasingStyle.Quad)
	Animations.tween(stroke, { Transparency = 0.2 }, 0.11, Enum.EasingStyle.Quad)
	Animations.tween(win.shadow, { GroupTransparency = 1 }, 0.16, Enum.EasingStyle.Quad)

	task.delay(0.11, function()
		if self.destroyed or self.morphGen ~= gen then return end
		win.root.Visible = false
		local toPos, toSize = self:_landingBounds()
		self:_morphGhost(ghost, corner, toPos, toSize, math.floor(toSize.Y / 2), 0.36)
		task.delay(0.28, function()
			if self.destroyed or self.morphGen ~= gen then return end
			self.scale.Scale = 0.9
			Animations.tween(self.scale, { Scale = 1 }, 0.3, Enum.EasingStyle.Quint)
			Animations.tween(self.island, { GroupTransparency = 0 }, 0.18, Enum.EasingStyle.Quad)
			self:_fadeGhost(ghost, stroke, 0.2)
			if self.style == "Always Show" then
				task.delay(0.22, function()
					if not self.destroyed and self.morphGen == gen then
						self:_settle()
					end
				end)
			end
		end)
	end)
end

function DynamicIsland:restore(instant: boolean?)
	if self.destroyed then return end
	self.morphGen += 1
	local gen = self.morphGen

	local win = self.window
	local area = win.safeArea
	local targetSize = win.size * win.scale
	local targetPos = win.position

	local fromPos = targetPos
	local fromSize = targetSize
	local startTrans = 1
	if self.ghost and self.ghost.Parent then
		fromPos = self.ghost.AbsolutePosition - area.AbsolutePosition
		fromSize = self.ghost.AbsoluteSize
		startTrans = self.ghost.BackgroundTransparency
	elseif self.island.Visible then
		fromPos = self.island.AbsolutePosition - area.AbsolutePosition
		fromSize = self.island.AbsoluteSize
	end

	self.hovered = false
	self.pressed = false
	self.dragging = false
	self.activityActive = false
	self.activityGen += 1
	self.bubble.Visible = false

	if instant or Animations.reducedMotion then
		self.island.Visible = false
		self.island.GroupTransparency = 1
		if self.ghost then
			self.ghost:Destroy()
			self.ghost = nil
		end
		win.root.Visible = win.visible
		win.shadow.GroupTransparency = 0
		if win.visible then
			win:_setBlur(true)
			win:_apply(false)
		end
		return
	end

	if self.island.Visible then
		Animations.tween(self.island, { GroupTransparency = 1 }, 0.12, Enum.EasingStyle.Quad)
		task.delay(0.12, function()
			if not self.destroyed and self.morphGen == gen then
				self.island.Visible = false
				self:_setMode("Compact", true)
			end
		end)
	end

	local startRadius = math.floor(math.min(fromSize.X, fromSize.Y) / 2)
	local endRadius = Theme.get("RadiusWindow") or 12
	local ghost, stroke, corner = self:_makeGhost(fromPos, fromSize, startRadius)
	ghost.BackgroundTransparency = startTrans
	stroke.Transparency = startTrans

	Animations.tween(ghost, { BackgroundTransparency = 0.08 }, 0.1, Enum.EasingStyle.Quad)
	Animations.tween(stroke, { Transparency = 0.2 }, 0.1, Enum.EasingStyle.Quad)
	self:_morphGhost(ghost, corner, targetPos, targetSize, endRadius, 0.38)
	win:_setBlur(true)

	task.delay(0.28, function()
		if self.destroyed or self.morphGen ~= gen then return end
		win.root.Visible = true
		win:_apply(false)
		Animations.tween(win.shadow, { GroupTransparency = 0 }, 0.28, Enum.EasingStyle.Quad)
	end)
	task.delay(0.38, function()
		if not self.destroyed and self.ghost == ghost and self.morphGen == gen then
			self:_fadeGhost(ghost, stroke, 0.2)
		end
	end)
end

function DynamicIsland:hideImmediate()
	self.morphGen += 1
	self.hovered = false
	self.pressed = false
	self.dragging = false
	self.activityActive = false
	self.island.Visible = false
	self.island.GroupTransparency = 1
	self.bubble.Visible = false
	if self.ghost then
		self.ghost:Destroy()
		self.ghost = nil
	end
end

function DynamicIsland:showActivity(options: { Title: string?, Content: string?, Kind: string?, Icon: any?, Duration: number? }): () -> ()
	if self.destroyed or not self.window.minimized or not self.island.Visible then
		return function() end
	end
	options = options or {}
	local kind = string.lower(tostring(options.Kind or "info"))
	local col = resolveStatusColor(kind)

	self.activityTitle.Text = tostring(options.Title or "Notification")
	self.activityTitle.TextColor3 = if kind == "info" then Theme.get("TextPrimary") else col
	self.activityContent.Text = tostring(options.Content or "")
	self.activityContent.Visible = self.activityContent.Text ~= ""

	local iconName = options.Icon or ACTIVITY_ICONS[kind] or "bell"
	if self.activityIcon and self.activityIcon.Parent then
		self.activityIcon:Destroy()
	end
	local iconSpec = if type(iconName) == "table" then iconName else { Icon = iconName, Color = col }
	self.activityIcon = Icons.create(iconSpec, 17, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = self.activityIconBg,
	})
	self.activityIconBg.BackgroundColor3 = col

	self.activityActive = true
	self.activityGen += 1
	local gen = self.activityGen

	task.defer(function()
		if not self.destroyed and self.activityGen == gen and not self.hovered and not self.dragging and self.window.minimized then
			self:_setMode("Activity", false)
			if not Animations.reducedMotion then
				self.scale.Scale = 0.96
				Animations.tween(self.scale, { Scale = 1 }, 0.38, Enum.EasingStyle.Back)
			end
		end
	end)

	local function dismiss()
		if self.destroyed or self.activityGen ~= gen then return end
		self.activityActive = false
		if self.window.minimized and not self.hovered and not self.dragging then
			self:_settle()
		end
	end

	local duration = math.clamp(tonumber(options.Duration) or 3.2, 1.5, 6)
	if (tonumber(options.Duration) or 3.2) > 0 then
		task.delay(duration, dismiss)
	end
	return dismiss
end

-- Public status management
function DynamicIsland:_emitStatusChange()
	if self.destroyed or not self.statusListeners then return end
	for _, fn in table.clone(self.statusListeners) do
		pcall(fn)
	end
end

function DynamicIsland:onStatusesChanged(fn: () -> ()): () -> ()
	table.insert(self.statusListeners, fn)
	return function()
		local index = table.find(self.statusListeners, fn)
		if index then
			table.remove(self.statusListeners, index)
		end
	end
end

function DynamicIsland:addStatus(options: StatusOptions | string)
	local opts: StatusOptions = if type(options) == "string" then { Title = options } else (options or {})
	local id = opts.Id
	if not id or id == "" then
		self.statusAuto += 1
		id = `status-{self.statusAuto}`
	end
	local existing = self.statusById[id]
	if existing then
		if opts.PinToHome ~= nil then
			existing.pinToHome = opts.PinToHome ~= false
		end
		existing:SetTitle(opts.Title or opts.Name or opts.Label or existing.title)
		existing:SetValue(opts.Value or opts.Text or opts.Content or existing.value, opts.Color or opts.Kind)
		return existing
	end

	local entry = {
		id = id,
		title = tostring(opts.Title or opts.Name or opts.Label or id),
		value = tostring(opts.Value or opts.Text or opts.Content or ""),
		kind = opts.Kind or "Neutral",
		color = opts.Color,
		pinToPill = opts.PinToPill ~= false,
		pinToHome = opts.PinToHome ~= false,
		showInCompact = opts.ShowInCompact == true,
		visible = opts.Visible ~= false,
		alive = true,
	}

	local islandSelf = self
	function entry:SetValue(val: any, kindOrColor: any?)
		if not self.alive then return end
		self.value = tostring(val ~= nil and val or "")
		if typeof(kindOrColor) == "Color3" then
			self.color = kindOrColor
		elseif type(kindOrColor) == "string" and kindOrColor ~= "" then
			self.kind = kindOrColor
			self.color = nil
		end
		islandSelf:refresh()
		islandSelf:_emitStatusChange()
	end
	entry.Set = entry.SetValue

	function entry:SetTitle(title: string)
		if not self.alive then return end
		self.title = tostring(title or "")
		islandSelf:refresh()
		islandSelf:_emitStatusChange()
	end
	entry.SetName = entry.SetTitle

	function entry:SetKind(kind: string)
		if not self.alive then return end
		self.kind = kind or "Neutral"
		self.color = nil
		islandSelf:refresh()
		islandSelf:_emitStatusChange()
	end

	function entry:SetColor(color: Color3?)
		if not self.alive then return end
		self.color = color
		islandSelf:refresh()
		islandSelf:_emitStatusChange()
	end

	function entry:SetVisible(visible: boolean)
		if not self.alive then return end
		self.visible = visible == true
		islandSelf:refresh()
		islandSelf:_emitStatusChange()
	end

	function entry:GetValue(): string
		return self.value
	end

	function entry:GetTitle(): string
		return self.title
	end

	function entry:Remove()
		if not self.alive then return end
		self.alive = false
		islandSelf.statusById[self.id] = nil
		local idx = table.find(islandSelf.statuses, self)
		if idx then
			table.remove(islandSelf.statuses, idx)
		end
		islandSelf:refresh()
		islandSelf:_emitStatusChange()
	end
	entry.Destroy = entry.Remove

	table.insert(self.statuses, entry)
	self.statusById[id] = entry

	if type(opts.Update) == "function" then
		local rate = math.max(tonumber(opts.UpdateRate) or 1, 0.1)
		local fn = opts.Update
		task.spawn(function()
			while entry.alive and not self.destroyed do
				local ok, val, extra = pcall(fn)
				if ok and val ~= nil then
					entry:SetValue(val, extra)
				end
				task.wait(rate)
			end
		end)
	end

	self:refresh()
	self:_emitStatusChange()
	return entry
end

function DynamicIsland:setStatus(id: string, value: any, kindOrColor: any?)
	local existing = self.statusById[id]
	if existing then
		existing:SetValue(value, kindOrColor)
		return existing
	end
	return self:addStatus({
		Id = id,
		Title = id,
		Value = value,
		Kind = if type(kindOrColor) == "string" then kindOrColor else "Neutral",
		Color = if typeof(kindOrColor) == "Color3" then kindOrColor else nil,
	})
end

function DynamicIsland:removeStatus(id: string)
	local existing = self.statusById[id]
	if existing then
		existing:Remove()
	end
end

function DynamicIsland:clearStatuses()
	for i = #self.statuses, 1, -1 do
		self.statuses[i].alive = false
		self.statuses[i] = nil
	end
	table.clear(self.statusById)
	self:refresh()
	self:_emitStatusChange()
end

function DynamicIsland:getStatuses()
	return table.clone(self.statuses)
end

function DynamicIsland:setStyle(style: string)
	self.style = if table.find(STYLES, style) then style else "Show on Hover"
	if self.window.minimized and self.island.Visible and not self.dragging then
		self:_settle()
	end
end

function DynamicIsland:getStyle(): string
	return self.style
end

function DynamicIsland:setDraggable(draggable: boolean)
	self.draggable = draggable ~= false
end

function DynamicIsland:resetPosition()
	self.anchor = nil
	if self.island.Visible then
		self:_place(Vector2.new(self.island.Size.X.Offset, self.island.Size.Y.Offset), 0.35, Enum.EasingStyle.Back)
	end
end

function DynamicIsland:setTitle(title: string)
	self.title = tostring(title or "MacUI")
	self.compactTitle.Text = self.title
end

function DynamicIsland:setIcon(icon: any)
	self.iconSpec = icon or "sparkles"
	self:_rebuildIcon()
end

function DynamicIsland:Destroy()
	if self.destroyed then return end
	self.destroyed = true
	for _, entry in ipairs(self.statuses) do
		entry.alive = false
	end
	table.clear(self.statuses)
	table.clear(self.statusById)
	table.clear(self.statusListeners)
	if self.ghost then
		self.ghost:Destroy()
		self.ghost = nil
	end
	self.cleanup:clean()
end

return DynamicIsland

end

-- Overlays/Notifications
loaders[nodes["Overlays/Notifications"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Cleanup = require(Core.Cleanup)
local Util = require(Core.Util)

local WIDTH = 320
local MAX_VISIBLE = 4

local KINDS = {
	info = { "circle-i", "Accent" },
	success = { "circle-check", "Success" },
	warning = { "triangle-exclamation", "Warning" },
	error = { "circle-x", "Danger" },
}

local Notifications = {}
Notifications.__index = Notifications

export type Options = {
	Title: string,
	Content: string?,
	Duration: number?,
	Kind: ("info" | "success" | "warning" | "error")?,
	Actions: { { Text: string, Callback: (() -> ())? } }?,
}

function Notifications.new(gui: ScreenGui)
	local self = setmetatable({ cleanup = Cleanup.new(), active = {} }, Notifications)
	self.holder = self.cleanup:add(Factory.new("Frame", {
		Name = "Notifications",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 100,
		Parent = gui,
	}, {
		Factory.list(8, false, { VerticalAlignment = Enum.VerticalAlignment.Bottom }),
	}))
	self.uiScale = Factory.new("UIScale", { Parent = self.holder })
	return self
end

function Notifications:setScale(scale: number)
	self.uiScale.Scale = scale
end

function Notifications:notify(options: Options)
	local kind = KINDS[string.lower(options.Kind or "info")] or KINDS.info
	local order = (self.counter or 0) + 1
	self.counter = order

	local slot = Factory.new("Frame", {
		Name = "ToastRoot",
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		LayoutOrder = order,
		Parent = self.holder,
	})

	local card = Factory.new("Frame", {
		Name = "Surface",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(WIDTH + 24, 0),
		BackgroundTransparency = Theme.Glass.Overlay,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = slot,
		Theme = { BackgroundColor3 = "Palette" },
	}, {
		Factory.corner(12),
		Factory.new("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
			Thickness = 1,
			Theme = { Color = "PaletteBorder" },
		}),
		Factory.padding(12, 14),
	})

	local glyph = Icons.create({ Icon = kind[1], Color = kind[2] }, 18, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(9, 10),
		Parent = card,
	})
	-- The icon lands a beat after the card, so the kind of message registers.
	local glyphScale = Factory.new("UIScale", { Scale = if Animations.reducedMotion then 1 else 0.6, Parent = glyph })
	local text = Factory.new("Frame", {
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(1, -52, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = card,
	}, { Factory.list(3) })
	Factory.text({
		Text = options.Title,
		Typography = "Section",
		Size = UDim2.new(1, 0, 0, 18),
		Parent = text,
	})
	if options.Content then
		Factory.text({
			Text = options.Content,
			Typography = "Description",
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = text,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local duration = options.Duration or 4
	-- Drains while the toast is on screen, so it is clear when it will leave by itself.
	local timer
	if duration > 0 and not Animations.reducedMotion then
		timer = Factory.new("Frame", {
			Name = "Timer",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, 7),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundTransparency = 0.45,
			Parent = card,
			Theme = { BackgroundColor3 = kind[2] },
		}, { Factory.corner(1) })
	end

	local closed = false
	-- Bumped whenever the countdown is paused, restarted or retired, so stale timers do nothing.
	local countdown = 0
	local function close()
		if closed then
			return
		end
		closed = true
		countdown += 1
		local index = table.find(self.active, close)
		if index then
			table.remove(self.active, index)
		end
		local height = math.round(slot.AbsoluteSize.Y / math.max(self.uiScale.Scale, 0.01))
		slot.AutomaticSize = Enum.AutomaticSize.None
		slot.Size = UDim2.new(1, 0, 0, height)
		Animations.tween(card, { Position = UDim2.fromOffset(WIDTH + 24, 0) }, Theme.Motion.Notify, Enum.EasingStyle.Quad)
		local tween = Animations.tween(slot, { Size = UDim2.new(1, 0, 0, 0) }, Theme.Motion.Notify)
		if tween then
			tween.Completed:Once(function()
				slot:Destroy()
			end)
		else
			slot:Destroy()
		end
	end

	if options.Actions then
		local row = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundTransparency = 1,
			LayoutOrder = 3,
			Parent = text,
		}, { Factory.list(6, true), Factory.padding(6, 0, 0, 0) })
		row.AutomaticSize = Enum.AutomaticSize.Y
		for i, action in options.Actions do
			local button = require(script.Parent.Parent.Components.Button).make({
				Text = action.Text,
				Variant = if i == 1 then "Primary" else "Secondary",
				Height = 24,
				LayoutOrder = i,
			})
			button.Parent = row
			button.Activated:Connect(function()
				Util.safeCall(action.Callback)
				close()
			end)
		end
	end

	local closeButton = Factory.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 3, 0, -3),
		Size = UDim2.fromOffset(24, 24),
		Parent = card,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("SM") })
	Icons.create({ Icon = "x", Color = "TextMuted" }, 14, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = closeButton,
	})
	Interact.fill(closeButton, Interact.Looks.Quiet)
	closeButton.Activated:Connect(close)

	-- The countdown waits while the pointer rests on the toast, then resumes with what was left.
	local remaining, startedAt = duration, nil
	local function resume()
		if closed or duration <= 0 or startedAt then
			return
		end
		countdown += 1
		local mine = countdown
		startedAt = os.clock()
		if timer then
			Animations.tween(timer, { Size = UDim2.new(0, 0, 0, 2) }, remaining, Enum.EasingStyle.Linear)
		end
		task.delay(remaining, function()
			if mine == countdown then
				close()
			end
		end)
	end
	local function pause()
		if closed or not startedAt then
			return
		end
		countdown += 1
		remaining = math.max(0.6, remaining - (os.clock() - startedAt))
		startedAt = nil
		if timer then
			-- Re-applying the current size cancels the running tween and holds the bar where it is.
			Animations.tween(timer, { Size = timer.Size })
		end
	end
	card.MouseEnter:Connect(pause)
	card.MouseLeave:Connect(resume)

	task.defer(function()
		if closed then
			return
		end
		local height = math.round(card.AbsoluteSize.Y / math.max(self.uiScale.Scale, 0.01))
		local tween = Animations.tween(slot, { Size = UDim2.new(1, 0, 0, height) }, Theme.Motion.Notify)
		Animations.tween(card, { Position = UDim2.fromOffset(0, 0) }, Theme.Motion.Notify, Enum.EasingStyle.Quint)
		Animations.tween(glyphScale, { Scale = 1 }, Theme.Motion.Notify + 0.12, Enum.EasingStyle.Back)
		local function fit()
			if not closed then
				slot.AutomaticSize = Enum.AutomaticSize.Y
				slot.Size = UDim2.new(1, 0, 0, 0)
			end
		end
		if tween then
			tween.Completed:Once(fit)
		else
			fit()
		end
	end)

	table.insert(self.active, close)
	while #self.active > MAX_VISIBLE do
		self.active[1]()
	end

	resume()
	return close
end

function Notifications:count(): number
	return #self.active
end

function Notifications:Destroy()
	self.cleanup:clean()
end

return Notifications

end

-- Overlays/PopupManager
loaders[nodes["Overlays/PopupManager"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Input = require(Core.Input)
local Cleanup = require(Core.Cleanup)
local Shadow = require(Core.Shadow)

local MARGIN = 8
-- While a popup fades it sits in a CanvasGroup this much larger on every side, so its 1px outline is not clipped.
local FADE_PAD = 2
-- A popup starts slightly small and grows to size; it shrinks back the same amount as it leaves.
local POP = 0.97

local PopupManager = {}
PopupManager.__index = PopupManager

export type Policy = {
	OpenOn: "Click"?,
	CloseOnOutsideClick: boolean?,
	CloseOnEscape: boolean?,
	CloseOnMouseLeave: false?,
	CloseOnInteraction: false?,
}

export type Options = {
	content: GuiObject,
	anchor: GuiObject?,
	within: GuiObject?,
	align: "left" | "right" | nil,
	placement: "below" | "center" | nil,
	gap: number?,
	modal: boolean?,
	dismissible: boolean?,
	onClose: (() -> ())?,
	layer: GuiObject?,
	backdrop: GuiObject?,
	scale: number?,
	place: ((any) -> ())?,
	onClosing: ((() -> ()) -> ())?,
	owner: any?,
	group: string?,
	regions: { GuiObject }?,
	policy: Policy?,
	shadow: ("Small" | "Medium" | "Large" | false)?, -- drop shadow preset; false for none
	radius: number?, -- corner radius of the content, so the shadow follows it
}

function PopupManager.new(gui: ScreenGui)
	local self = setmetatable({
		stack = {},
		closing = {},
		scale = 1,
		cleanup = Cleanup.new(),
	}, PopupManager)

	self.layer = self.cleanup:add(Factory.new("Frame", {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = gui,
	}))

	self.cleanup:add(Input.listen(function(input)
		return self:_input(input)
	end))
	return self
end

function PopupManager:_input(input: InputObject): boolean
	local top = self.stack[#self.stack]
	if not top then
		return false
	end

	if input.KeyCode == Enum.KeyCode.Escape then
		if top.closeOnEscape then
			top.close()
		end
		return true
	end

	if Input.isPointer(input) then
		local point = Input.position(input)
		-- Use the stack at InputBegan; callbacks may open/close overlays during this input.
		local stack = table.clone(self.stack)
		for i = #stack, 1, -1 do
			local popup = stack[i]
			if not popup.open then continue end
			local inside = Input.inside(popup.frame, point) or (popup.anchor and Input.inside(popup.anchor, point))
			for _, region in popup.regions do
				inside = inside or (region.Parent ~= nil and Input.inside(region, point))
			end
			if inside or not popup.closeOnOutsideClick then
				break
			end
			popup.close()
			if popup.modal then break end
		end
	end
	return false
end

function PopupManager:_place(popup)
	local frame, layer = popup.frame, popup.layer
	local size = frame.AbsoluteSize
	local bounds = layer.AbsoluteSize
	local x, y

	if popup.placement == "center" then
		local within = popup.within or layer
		local pos, area = within.AbsolutePosition - layer.AbsolutePosition, within.AbsoluteSize
		x = pos.X + (area.X - size.X) / 2
		y = pos.Y + math.min(area.Y * 0.16, math.max(area.Y - size.Y, 0) / 2)
	elseif popup.anchor then
		local pos, area = popup.anchor.AbsolutePosition - layer.AbsolutePosition, popup.anchor.AbsoluteSize
		local gap = (popup.gap or 6) * self.scale
		x = if popup.align == "right" then pos.X + area.X - size.X else pos.X
		y = pos.Y + area.Y + gap
		if y + size.Y > bounds.Y - MARGIN and pos.Y - gap - size.Y >= MARGIN then
			y = pos.Y - gap - size.Y
		end
	else
		x, y = (bounds.X - size.X) / 2, (bounds.Y - size.Y) / 2
	end

	x = math.clamp(x, MARGIN, math.max(MARGIN, bounds.X - size.X - MARGIN))
	y = math.clamp(y, MARGIN, math.max(MARGIN, bounds.Y - size.Y - MARGIN))
	local fade = popup.fade
	if fade then
		-- Mid-fade the popup rides inside its fade group, which is what gets positioned.
		fade.Position = UDim2.fromOffset(math.round(x) - FADE_PAD, math.round(y) - FADE_PAD)
		fade.Size = UDim2.fromOffset(size.X + FADE_PAD * 2, size.Y + FADE_PAD * 2)
	else
		frame.Position = UDim2.fromOffset(math.round(x), math.round(y))
	end
end

function PopupManager:open(options: Options)
	local policy = options.policy or {}
	-- ponytail: feature popovers are click-only; hover/interaction dismissal needs a separate policy.
	assert(policy.OpenOn == nil or policy.OpenOn == "Click", "Popover.OpenOn must be Click")
	assert(policy.CloseOnMouseLeave == nil or policy.CloseOnMouseLeave == false, "Popovers stay open on mouse leave")
	assert(policy.CloseOnInteraction == nil or policy.CloseOnInteraction == false, "Popovers stay open during interaction")
	for _, key in { "CloseOnOutsideClick", "CloseOnEscape" } do
		assert(policy[key] == nil or type(policy[key]) == "boolean", `Popover.{key} must be a boolean`)
	end
	local owner = options.owner
	if not owner and options.anchor then
		for i = #self.stack, 1, -1 do
			if options.anchor:IsDescendantOf(self.stack[i].frame) then
				owner = self.stack[i]
				break
			end
		end
	end
	if options.group then
		for _, existing in table.clone(self.stack) do
			if existing.group == options.group then existing.close() end
		end
	end
	local cleanup = Cleanup.new()
	local frame = options.content
	local popup = {
		frame = frame,
		anchor = options.anchor,
		within = options.within,
		align = options.align,
		placement = options.placement,
		gap = options.gap,
		modal = options.modal == true,
		dismissible = options.dismissible ~= false,
		closeOnOutsideClick = options.dismissible ~= false and policy.CloseOnOutsideClick ~= false,
		closeOnEscape = options.dismissible ~= false and policy.CloseOnEscape ~= false,
		owner = owner,
		group = options.group,
		regions = options.regions or {},
		open = true,
	}

	local layer = options.layer or self.layer
	popup.layer = layer
	local parent = layer
	-- Later popups (a dropdown inside an inspector) and their shadows stack above earlier ones.
	local depth = #self.stack * 2
	local scrim
	if popup.modal then
		scrim = cleanup:add(Factory.button({
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = depth + 1,
			Parent = layer,
			Theme = { BackgroundColor3 = "Scrim" },
		}))
		Animations.tween(options.backdrop or scrim, { BackgroundTransparency = 0.55 }, Theme.Motion.Popup)
		-- Dismiss only on InputBegan through the manager, never on a drag's release.
		parent = scrim
	end

	local scale = options.scale or self.scale
	local uiScale = Factory.new("UIScale", { Scale = if options.scale then scale else scale * POP, Parent = frame })
	popup.uiScale = uiScale
	popup.fixedScale = options.scale ~= nil
	frame.AnchorPoint = Vector2.zero
	frame.ZIndex = if popup.modal then 2 else depth + 2
	frame.Parent = parent
	cleanup:add(frame)

	-- Popups in a caller's own layer (window-local dialogs, the command palette) handle their own depth cues.
	local shadow, shadowHost
	if options.shadow ~= false and not options.layer then
		shadowHost = cleanup:add(Factory.new("Frame", {
			Name = "PopupShadow",
			BackgroundTransparency = 1,
			Interactable = false,
			ZIndex = frame.ZIndex - 1,
			Parent = parent,
		}))
		local config = table.clone(Shadow.Presets[options.shadow or "Medium"] or Shadow.Presets.Medium)
		config.Radius = options.radius or 12
		shadow = cleanup:add(Shadow.new(shadowHost, config))
	end
	local function syncShadow()
		if shadowHost then
			local origin, position, size = parent.AbsolutePosition, frame.AbsolutePosition, frame.AbsoluteSize
			shadowHost.Position = UDim2.fromOffset(position.X - origin.X, position.Y - origin.Y)
			shadowHost.Size = UDim2.fromOffset(size.X, size.Y)
		end
	end

	local function place()
		if popup.open then
			if options.place then
				options.place(popup)
			else
				self:_place(popup)
			end
		end
		syncShadow()
	end
	cleanup:connect(frame:GetPropertyChangedSignal("AbsoluteSize"), place)
	cleanup:connect(frame:GetPropertyChangedSignal("AbsolutePosition"), syncShadow)
	cleanup:connect(layer:GetPropertyChangedSignal("AbsoluteSize"), place)
	cleanup:connect(layer:GetPropertyChangedSignal("AbsolutePosition"), place)
	if popup.anchor then
		cleanup:connect(popup.anchor:GetPropertyChangedSignal("AbsolutePosition"), place)
		cleanup:connect(popup.anchor:GetPropertyChangedSignal("AbsoluteSize"), place)
	end
	if popup.within then
		cleanup:connect(popup.within:GetPropertyChangedSignal("AbsolutePosition"), place)
		cleanup:connect(popup.within:GetPropertyChangedSignal("AbsoluteSize"), place)
	end
	place()

	-- Popups with a fixed scale or their own closing sequence animate themselves; the rest fade here.
	local animated = not popup.fixedScale and options.onClosing == nil and options.place == nil

	-- Text inside a persistent CanvasGroup is resampled, so the popup only lives in one while it fades.
	local function wrap(transparency: number): CanvasGroup
		local fade = popup.fade
		if fade then
			return fade
		end
		local size, position = frame.AbsoluteSize, frame.Position
		fade = cleanup:add(Factory.new("CanvasGroup", {
			Name = "PopupFade",
			BackgroundTransparency = 1,
			GroupTransparency = transparency,
			Position = UDim2.fromOffset(position.X.Offset - FADE_PAD, position.Y.Offset - FADE_PAD),
			Size = UDim2.fromOffset(size.X + FADE_PAD * 2, size.Y + FADE_PAD * 2),
			ZIndex = frame.ZIndex,
			Parent = parent,
		}))
		frame.Position = UDim2.fromOffset(FADE_PAD, FADE_PAD)
		frame.Parent = fade
		popup.fade = fade
		return fade
	end
	local function unwrap()
		local fade = popup.fade
		if not fade then
			return
		end
		popup.fade = nil
		frame.Position = UDim2.fromOffset(fade.Position.X.Offset + FADE_PAD, fade.Position.Y.Offset + FADE_PAD)
		frame.Parent = parent
		fade:Destroy()
	end

	if animated and not Animations.reducedMotion then
		local fade = wrap(1)
		Animations.tween(uiScale, { Scale = scale }, Theme.Motion.Popup)
		if shadow then
			shadow:setVisible(false)
			shadow:setVisible(true, Theme.Motion.Popup)
		end
		local tween = Animations.tween(fade, { GroupTransparency = 0 }, Theme.Motion.Fade, Enum.EasingStyle.Quad)
		if tween then
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and popup.open then
					unwrap()
				end
			end)
		else
			unwrap()
		end
	elseif not popup.fixedScale then
		Animations.tween(uiScale, { Scale = scale }, Theme.Motion.Popup)
	end

	function popup.close()
		if not popup.open then
			return
		end
		popup.open = false
		for _, child in table.clone(self.stack) do
			if child.owner == popup then child.close() end
		end
		local index = table.find(self.stack, popup)
		if index then
			table.remove(self.stack, index)
		end
		if options.onClose then
			options.onClose()
		end
		local finished = false
		local function finish()
			if finished then
				return
			end
			finished = true
			self.closing[popup] = nil
			cleanup:clean()
		end
		if options.onClosing then
			self.closing[popup] = finish
			options.onClosing(finish)
		elseif animated and not Animations.reducedMotion then
			self.closing[popup] = finish
			-- A retiring popup must not take clicks meant for what is under it.
			frame.Interactable = false
			local fade = wrap(0)
			if shadow then
				shadow:setVisible(false, Theme.Motion.Fade)
			end
			if scrim then
				Animations.tween(options.backdrop or scrim, { BackgroundTransparency = 1 }, Theme.Motion.Fade)
			end
			Animations.tween(uiScale, { Scale = scale * POP }, Theme.Motion.Fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local tween = Animations.tween(fade, { GroupTransparency = 1 }, Theme.Motion.Fade, Enum.EasingStyle.Quad)
			if tween then
				tween.Completed:Once(finish)
			else
				finish()
			end
		else
			finish()
		end
	end

	table.insert(self.stack, popup)
	if popup.anchor then
		local function checkAnchor()
			local node = popup.anchor
			while node do
				if (node:IsA("GuiObject") and not node.Visible) or (node:IsA("ScreenGui") and not node.Enabled) then
					popup.close()
					return
				end
				node = node.Parent
			end
			if not popup.anchor:IsDescendantOf(game) then popup.close() end
		end
		cleanup:connect(popup.anchor.AncestryChanged, checkAnchor)
		local node = popup.anchor
		while node do
			if node:IsA("GuiObject") then
				cleanup:connect(node:GetPropertyChangedSignal("Visible"), checkAnchor)
			elseif node:IsA("ScreenGui") then
				cleanup:connect(node:GetPropertyChangedSignal("Enabled"), checkAnchor)
			end
			node = node.Parent
		end
	end
	return popup
end

function PopupManager:setScale(scale: number)
	self.scale = scale
	for _, popup in self.stack do
		if not popup.fixedScale then
			Animations.tween(popup.uiScale, { Scale = scale })
		end
	end
end

function PopupManager:closeAll()
	for i = #self.stack, 1, -1 do
		local popup = self.stack[i]
		if popup then popup.close() end
	end
end

function PopupManager:isOpen(): boolean
	return #self.stack > 0
end

-- A floating surface with the palette styling, used by dropdowns, inspectors and dialogs.
-- Glass that floats over other UI: nearly solid, since nothing blurs the controls beneath it.
function PopupManager.surface(width: number, props: { [string]: any }?): Frame
	local frame = Factory.new("Frame", {
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = Theme.Glass.Overlay,
		Active = true,
		Theme = { BackgroundColor3 = "Palette" },
	}, {
		Factory.corner(12),
		Factory.stroke("PaletteBorder"),
	})
	for key, value in props or {} do
		frame[key] = value
	end
	return frame
end

function PopupManager:Destroy()
	self:closeAll()
	for _, finish in table.clone(self.closing) do
		finish()
	end
	self.cleanup:clean()
end

return PopupManager

end

-- Window/Account
loaders[nodes["Window/Account"]] = function(script, require)
local Players = game:GetService("Players")
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Icons = require(Core.Icons)

local function readGlobalVar(name: string, capturedEnv: { [string]: any }?): any
	if capturedEnv and capturedEnv[name] ~= nil then
		return capturedEnv[name]
	end
	local okGenv, genv = pcall(function()
		local fn = rawget(_G, "getgenv") or (type(getfenv) == "function" and rawget(getfenv(0), "getgenv"))
		return if type(fn) == "function" then fn() else nil
	end)
	if okGenv and type(genv) == "table" then
		local ok, val = pcall(function() return genv[name] end)
		if ok and val ~= nil then return val end
	end
	if type(getfenv) == "function" then
		for level = 0, 5 do
			local okEnv, env = pcall(getfenv, level)
			if not okEnv or type(env) ~= "table" then break end
			local ok, val = pcall(function() return env[name] end)
			if ok and val ~= nil then return val end
		end
	end
	local val = rawget(_G, name)
	if val ~= nil then return val end
	return nil
end

local JD_KEYS = {
	"JD_IS_PREMIUM", "JD_TIER", "JD_TIER_NAME", "JD_REASON", "JD_SCRIPT_ID",
	"JD_CREATED_AT", "JD_EXPIRES_AT", "JD_KEY_SESSION_COUNT", "JD_EXECUTIONS",
}

local function captureCallerJD(): { [string]: any }
	local out = {}
	for _, k in ipairs(JD_KEYS) do
		local v = readGlobalVar(k)
		if v ~= nil then
			out[k] = v
		end
	end
	return out
end

local function normalizeUnix(ts: any): number?
	local n = tonumber(ts)
	if not n or n <= 0 or n ~= n or math.abs(n) == math.huge then
		return nil
	end
	-- Support millisecond timestamps transparently if a backend returns ms.
	if n > 100000000000 then
		n = math.floor(n / 1000)
	end
	return math.floor(n)
end

local function formatTimestamp(ts: number?): string
	if not ts then return "Unavailable" end
	local ok, formatted = pcall(os.date, "%b %d, %Y · %H:%M", ts)
	if ok and type(formatted) == "string" and formatted ~= "" then
		return formatted
	end
	return tostring(ts)
end

local function formatCountdown(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local d = math.floor(s / 86400)
	local h = math.floor((s % 86400) / 3600)
	local m = math.floor((s % 3600) / 60)
	local r = s % 60
	if d > 0 then
		return string.format("%dd %dh %dm", d, h, m)
	elseif h > 0 then
		return string.format("%dh %dm %ds", h, m, r)
	elseif m > 0 then
		return string.format("%dm %ds", m, r)
	end
	return string.format("%ds", r)
end

local function formatCommaInt(n: number?): string
	if type(n) ~= "number" or n ~= n then return "Unavailable" end
	local s = tostring(math.floor(n + 0.5))
	local rev = string.reverse(s)
	rev = string.gsub(rev, "(%d%d%d)", "%1,")
	local out = string.reverse(rev)
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return out
end

local function titleCase(str: string): string
	return (string.gsub(str, "(%a)([%w_']*)", function(a, b)
		return string.upper(a) .. string.lower(b)
	end))
end

local Account = {}

export type Options = {
	Enabled: boolean?,
	-- Legacy identity overrides are accepted; the active Roblox player stays authoritative.
	UseLocalPlayer: boolean?,
	DisplayName: string?,
	Subtitle: string?,
	AutoCensor: boolean?,
	HideName: boolean?,
	HideAvatar: boolean?,
}

function Account.resolve(options)
	assert(options.Account == nil or type(options.Account) == "table", "Account must be a table")
	local config = options.Account or {}
	for _, key in { "Enabled", "UseLocalPlayer", "AutoCensor", "HideName", "HideAvatar" } do
		assert(config[key] == nil or type(config[key]) == "boolean", `Account.{key} must be a boolean`)
	end
	for _, key in { "DisplayName", "Subtitle" } do
		assert(config[key] == nil or type(config[key]) == "string", `Account.{key} must be a string`)
	end
	assert(options.Title == nil or type(options.Title) == "string", "Title must be a string")
	assert(options.Subtitle == nil or type(options.Subtitle) == "string", "Subtitle must be a string")
	local homeCfg = if type(options.Home) == "table" then options.Home else nil
	local homeEnabled = options.Home ~= false
	local baseDefault = if options.AutoCensorUser ~= nil then options.AutoCensorUser == true
		elseif config.AutoCensor ~= nil then config.AutoCensor == true
		elseif homeEnabled then false
		else true
	local defaultHideName = if homeCfg and homeCfg.HideName ~= nil then homeCfg.HideName == true
		elseif config.HideName ~= nil then config.HideName == true
		else baseDefault
	local defaultHideAvatar = if homeCfg and homeCfg.HideAvatar ~= nil then homeCfg.HideAvatar == true
		elseif config.HideAvatar ~= nil then config.HideAvatar == true
		else baseDefault
	local player = Players.LocalPlayer
	return {
		enabled = config.Enabled ~= false,
		player = player,
		username = if player then player.Name else nil,
		displayName = if player then player.DisplayName else nil,
		userId = if player then player.UserId else nil,
		subtitle = "Account",
		defaultHideName = defaultHideName,
		defaultHideAvatar = defaultHideAvatar,
		hideName = defaultHideName,
		hideAvatar = defaultHideAvatar,
		censored = defaultHideName and defaultHideAvatar,
		avatars = {},
		listeners = {},
		licenseListeners = {},
		capturedJD = captureCallerJD(),
		licenseOverride = if type(options.License) == "table" then table.clone(options.License) else nil,
	}
end

-- Resolves Junkie/JD authentication & key metadata from global/caller environment (or optional override).
-- Note: JD_FINGERPRINT is deliberately never displayed or returned in plain text to protect device privacy.
function Account.resolveLicense(window)
	local ov = (window and window.account and window.account.licenseOverride) or {}
	local captured = window and window.account and window.account.capturedJD
	local function pick(keys: { string }, globalName: string): any
		for _, k in ipairs(keys) do
			if ov[k] ~= nil then return ov[k] end
		end
		return readGlobalVar(globalName, captured)
	end

	local rawPremium = pick({ "IsPremium", "isPremium", "JD_IS_PREMIUM" }, "JD_IS_PREMIUM")
	local rawTier = pick({ "Tier", "tier", "JD_TIER" }, "JD_TIER")
	local rawTierName = pick({ "TierName", "tierName", "JD_TIER_NAME" }, "JD_TIER_NAME")
	local rawReason = pick({ "Reason", "reason", "JD_REASON" }, "JD_REASON")
	local rawScriptId = pick({ "ScriptId", "scriptId", "JD_SCRIPT_ID" }, "JD_SCRIPT_ID")
	local rawCreated = pick({ "CreatedAt", "createdAt", "JD_CREATED_AT" }, "JD_CREATED_AT")
	local rawExpires = pick({ "ExpiresAt", "expiresAt", "JD_EXPIRES_AT" }, "JD_EXPIRES_AT")
	local rawSessions = pick({ "SessionCount", "KeySessionCount", "sessionCount", "JD_KEY_SESSION_COUNT" }, "JD_KEY_SESSION_COUNT")
	local rawExecutions = pick({ "Executions", "executions", "JD_EXECUTIONS" }, "JD_EXECUTIONS")

	local isPremium = rawPremium == true
	local tier = if type(rawTier) == "string" and rawTier ~= "" then rawTier else nil
	local tierName = if type(rawTierName) == "string" and rawTierName ~= "" then rawTierName else nil
	local reason = if type(rawReason) == "string" and rawReason ~= "" then string.upper(rawReason) else nil
	local scriptId = if type(rawScriptId) == "string" and rawScriptId ~= "" then rawScriptId else nil
	local createdAt = normalizeUnix(rawCreated)
	local expiresAt = normalizeUnix(rawExpires)
	local sessionCount = tonumber(rawSessions)
	local executions = tonumber(rawExecutions)

	local hasMetadata = (rawPremium ~= nil) or (tier ~= nil) or (tierName ~= nil)
		or (reason ~= nil) or (createdAt ~= nil) or (expiresAt ~= nil)
		or (sessionCount ~= nil) or (executions ~= nil)

	local displayTier = tierName
		or (if tier then titleCase(tier) else nil)
		or (if isPremium then "Premium" elseif hasMetadata then "Standard" else "Standard")
	local tierToken = if isPremium then "Accent" else "TextSecondary"

	-- Strictly use JD_REASON to distinguish keyless vs key-valid (JD_EXPIRES_AT == nil alone does NOT mean keyless)
	local authLabel = "Not Detected"
	local authToken = "TextMuted"
	local authIcon = "key"
	local expiresText = "Unavailable"
	local expiresToken = "TextMuted"
	local remainingSeconds: number? = nil

	if reason == "KEYLESS" then
		authLabel = "Keyless"
		authToken = "Accent"
		authIcon = "globe"
		expiresText = "Keyless access"
		expiresToken = "Accent"
	elseif expiresAt ~= nil then
		local rem = math.max(0, expiresAt - os.time())
		remainingSeconds = rem
		if rem > 0 then
			authLabel = "Key Valid"
			authToken = "Success"
			authIcon = "shield-check"
			expiresText = formatTimestamp(expiresAt) .. "  (" .. formatCountdown(rem) .. " left)"
			expiresToken = if rem <= 3600 then "Warning" else "TextPrimary"
		else
			authLabel = "Expired"
			authToken = "Danger"
			authIcon = "circle-x"
			expiresText = formatTimestamp(expiresAt) .. "  (Expired)"
			expiresToken = "Danger"
		end
	elseif reason == "KEY_VALID" then
		authLabel = "Key Valid"
		authToken = "Success"
		authIcon = "shield-check"
		expiresText = "Lifetime (No expiration)"
		expiresToken = "Success"
	elseif hasMetadata then
		authLabel = "Active"
		authToken = "Success"
		authIcon = "shield-check"
		expiresText = "No expiration set"
		expiresToken = "TextSecondary"
	end

	local createdText = if createdAt then formatTimestamp(createdAt) else "Unavailable"
	local sessionsText = if sessionCount ~= nil then (tostring(math.max(0, math.floor(sessionCount))) .. " active") else "Unavailable"
	local executionsText = formatCommaInt(executions)

	return {
		hasMetadata = hasMetadata,
		isPremium = isPremium,
		tier = tier,
		tierName = tierName,
		displayTier = displayTier,
		tierToken = tierToken,
		reason = reason,
		scriptId = scriptId,
		createdAt = createdAt,
		expiresAt = expiresAt,
		remainingSeconds = remainingSeconds,
		sessionCount = sessionCount,
		executions = executions,
		authLabel = authLabel,
		authToken = authToken,
		authIcon = authIcon,
		createdText = createdText,
		expiresText = expiresText,
		expiresToken = expiresToken,
		sessionsText = sessionsText,
		executionsText = executionsText,
	}
end

function Account.observeLicense(window, fn)
	local listeners = window.account.licenseListeners
	table.insert(listeners, fn)
	fn(Account.resolveLicense(window))
	return function()
		local idx = table.find(listeners, fn)
		if idx then table.remove(listeners, idx) end
	end
end

function Account.refreshLicense(window)
	if not window or window.destroyed or not window.account then return end
	local info = Account.resolveLicense(window)
	for _, fn in ipairs(table.clone(window.account.licenseListeners)) do
		pcall(fn, info)
	end
end

-- Only presentation values belong in profile UI or its search metadata.
function Account.presentation(window)
	local account = window.account
	local hideName = account.hideName == true
	local hideAvatar = account.hideAvatar == true
	local censored = hideName and hideAvatar
	local username = if account.username then `@{account.username}` else "Unavailable in this session"
	local image = if hideAvatar then "" else account.thumbnail or ""
	return {
		censored = censored,
		hideName = hideName,
		hideAvatar = hideAvatar,
		title = if hideName then "Hidden User" else account.username or "Account",
		displayName = if hideName then "Hidden User" else account.displayName or "Account unavailable",
		username = if hideName then "@hidden" else username,
		userId = if hideName then "Hidden" elseif account.userId then tostring(account.userId) else "Unavailable in this session",
		subtitle = "Account",
		sessionDescription = if hideName then "Account" elseif account.username then `Signed in as {username}` else "Open Play mode to view your account",
		image = image,
		avatar = image,
	}
end

function Account.observe(window, fn)
	local listeners = window.account.listeners
	table.insert(listeners, fn)
	fn(Account.presentation(window))
	return function()
		local index = table.find(listeners, fn)
		if index then table.remove(listeners, index) end
	end
end

function Account.refresh(window, refreshSearch: boolean?)
	local data = Account.presentation(window)
	for avatar in window.account.avatars do
		avatar.Image = data.image
		avatar.Fallback.Visible = data.image == ""
	end
	for _, fn in table.clone(window.account.listeners) do fn(data) end
	-- Refresh after bindings have updated the searchable profile cards.
	if refreshSearch then
		if window.sidebar then window.sidebar:_filter(window.sidebar.query.Text) end
		if window.palette then window.palette:refresh() end
	end
end

function Account.initialize(window, store)
	local account = window.account
	local _, autoCensor = store:define("AutoCensorUser", account.defaultHideName and account.defaultHideAvatar)
	local _, hideName = store:define("HideName", if store.saved["HideName"] ~= nil then account.defaultHideName elseif store.saved["AutoCensorUser"] ~= nil then autoCensor else account.defaultHideName)
	local _, hideAvatar = store:define("HideAvatar", if store.saved["HideAvatar"] ~= nil then account.defaultHideAvatar elseif store.saved["AutoCensorUser"] ~= nil then autoCensor else account.defaultHideAvatar)
	account.hideName = hideName == true
	account.hideAvatar = hideAvatar == true
	account.censored = account.hideName and account.hideAvatar

	local syncing = false
	local function syncFlags()
		account.censored = account.hideName and account.hideAvatar
		if not syncing then
			syncing = true
			store:set("AutoCensorUser", account.censored)
			syncing = false
		end
		Account.refresh(window, true)
	end

	window.cleanup:add(store:observe("AutoCensorUser", function(value)
		if syncing then return end
		syncing = true
		local on = value ~= false
		account.hideName = on
		account.hideAvatar = on
		account.censored = on
		store:set("HideName", on)
		store:set("HideAvatar", on)
		syncing = false
		Account.refresh(window, true)
	end))
	window.cleanup:add(store:observe("HideName", function(value)
		if syncing then return end
		account.hideName = value == true
		syncFlags()
	end))
	window.cleanup:add(store:observe("HideAvatar", function(value)
		if syncing then return end
		account.hideAvatar = value == true
		syncFlags()
	end))
	window.cleanup:add(function() table.clear(window.account.listeners) end)
end

-- Shared player portrait for the sidebar and account page.
function Account.avatar(window, size: number, cleanup)
	local account = window.account
	local avatar = Factory.new("ImageLabel", {
		Name = "Avatar",
		Size = UDim2.fromOffset(size, size),
		Image = Account.presentation(window).image,
		ScaleType = Enum.ScaleType.Crop,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	Icons.create({ Icon = "person", Color = "TextPrimary" }, math.floor(size / 2), {
		Name = "Fallback",
		Visible = avatar.Image == "",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = avatar,
	})
	account.avatars[avatar] = true
	cleanup:add(function() account.avatars[avatar] = nil end)
	return avatar
end

function Account.loadThumbnail(window)
	local account = window.account
	if not account.userId or account.userId <= 0 then return end
	task.spawn(function()
		local ok, content, ready = pcall(Players.GetUserThumbnailAsync, Players, account.userId,
			Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size420x420)
		if window.destroyed or not ok or not ready or type(content) ~= "string" or content == "" then return end
		account.thumbnail = content
		Account.refresh(window)
	end)
end

function Account.build(page)
	local window = page.window
	page.empty.Visible = false
	local hero = Factory.new("Frame", {
		Name = "AccountIdentity",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 0,
		Parent = page.content,
	}, { Factory.list(6, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center }), Factory.padding(10, 0, 12, 0) })
	local avatar = Account.avatar(window, 80, page.cleanup)
	avatar.LayoutOrder = 1
	avatar.Parent = hero
	local name = Factory.text({ Name = "DisplayName", Typography = "WindowTitle", TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 2, Parent = hero })
	local identifier = Factory.text({ Name = "Identifier", Typography = "Description", TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3, Parent = hero, Theme = { TextColor3 = "TextSecondary" } })

	-- Centered License Tier & Auth Status pills right below username
	local pillRow = Factory.new("Frame", {
		Name = "LicensePills",
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = hero,
	}, { Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }) })

	local function makeStatusPill(order: number, iconName: string)
		local pill = Factory.new("Frame", {
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.84,
			LayoutOrder = order,
			Parent = pillRow,
			Theme = { BackgroundColor3 = "SurfaceActive" },
		}, { Factory.corner("SM"), Factory.padding(0, 9), Factory.list(5, true) })
		local stroke = Factory.stroke("Border", 0.5)
		stroke.Parent = pill
		local ic = Icons.create({ Icon = iconName, Color = "TextSecondary" }, 12, { LayoutOrder = 1, Parent = pill })
		local lbl = Factory.text({
			Text = "",
			Typography = "Hint",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = pill,
			Theme = { TextColor3 = "TextSecondary" },
		})
		return pill, stroke, ic, lbl
	end

	local tierPill, tierPillStroke, tierPillIcon, tierPillLabel = makeStatusPill(1, "star")
	local authPill, authPillStroke, authPillIcon, authPillLabel = makeStatusPill(2, "shield-check")

	local function addKeyValueRows(container: Instance, specs: { { string } })
		local map = {}
		for i, data in ipairs(specs) do
			local row = Factory.new("Frame", {
				Name = data[1], Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1,
				LayoutOrder = i, Parent = container,
			})
			local fields = Factory.new("Frame", { Name = "Fields", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = row },
				{ Factory.padding(0, 14), Factory.list(12, true) })
			Factory.text({ Text = data[1], Size = UDim2.new(0, 0, 1, 0), Parent = fields, LayoutOrder = 1 }, { Factory.fill() })
			map[data[2]] = Factory.text({ Name = "Value", Typography = "Description", TextXAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0.64, 0, 1, 0), Parent = fields, LayoutOrder = 2, Theme = { TextColor3 = "TextSecondary" } })
			if i > 1 then
				Factory.new("Frame", { Name = "Divider", Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 0, 1),
					BackgroundTransparency = 0.45, Parent = row, Theme = { BackgroundColor3 = "Border" } })
			end
		end
		return map
	end

	local profile = page:AddSection({ Title = "Profile" })
	local values = addKeyValueRows(profile.container, {
		{ "Display name", "displayName" },
		{ "Username", "username" },
		{ "User ID", "userId" },
	})

	local licenseSection = page:AddSection({
		Title = "License",
		Description = "Authentication & key details for this session",
	})
	local licValues = addKeyValueRows(licenseSection.container, {
		{ "Tier", "tier" },
		{ "Status", "status" },
		{ "Key Created", "created" },
		{ "Key Expires", "expires" },
		{ "Active Sessions", "sessions" },
		{ "Executions", "executions" },
	})

	local function paintLicense(info)
		-- Hero Pills
		tierPillLabel.Text = info.displayTier
		Theme.bind(tierPill, { BackgroundColor3 = if info.isPremium then "Accent" else "SurfaceActive" })
		tierPill.BackgroundTransparency = if info.isPremium then 0.84 else 0.3
		Theme.bind(tierPillStroke, { Color = if info.isPremium then "Accent" else "Border" })
		Theme.bind(tierPillLabel, { TextColor3 = info.tierToken })
		Icons.tint(tierPillIcon, info.tierToken)
		tierPillIcon.Text = Icons.name(if info.isPremium then "star" else "tag-sparkle")

		authPillLabel.Text = info.authLabel
		Theme.bind(authPill, { BackgroundColor3 = if info.authToken == "TextMuted" then "SurfaceActive" else info.authToken })
		authPill.BackgroundTransparency = if info.authToken == "TextMuted" then 0.3 else 0.84
		Theme.bind(authPillStroke, { Color = if info.authToken == "TextMuted" then "Border" else info.authToken })
		Theme.bind(authPillLabel, { TextColor3 = info.authToken })
		Icons.tint(authPillIcon, info.authToken)
		authPillIcon.Text = Icons.name(info.authIcon)

		-- License Section Rows
		licValues.tier.Text = info.displayTier
		Theme.bind(licValues.tier, { TextColor3 = info.tierToken })

		licValues.status.Text = info.authLabel
		Theme.bind(licValues.status, { TextColor3 = info.authToken })

		licValues.created.Text = info.createdText
		Theme.bind(licValues.created, { TextColor3 = if info.createdAt then "TextPrimary" else "TextMuted" })

		licValues.expires.Text = info.expiresText
		Theme.bind(licValues.expires, { TextColor3 = info.expiresToken })

		licValues.sessions.Text = info.sessionsText
		Theme.bind(licValues.sessions, { TextColor3 = if info.sessionCount ~= nil then "TextPrimary" else "TextMuted" })

		licValues.executions.Text = info.executionsText
		Theme.bind(licValues.executions, { TextColor3 = if info.executions ~= nil then "TextPrimary" else "TextMuted" })
	end

	page.cleanup:add(Account.observe(window, function(data)
		name.Text, identifier.Text = data.title, data.username
		for key, label in values do label.Text = data[key] end
	end))
	page.cleanup:add(Account.observeLicense(window, paintLicense))

	-- Live 1-second ticker so Key Expires countdown ticks cleanly while viewing Account
	task.spawn(function()
		while not window.destroyed and page.scroller and page.scroller.Parent do
			task.wait(1)
			if window.destroyed or not page.scroller or not page.scroller.Parent then break end
			if window.visible and not window.minimized and window.current == page then
				paintLicense(Account.resolveLicense(window))
			end
		end
	end)
end

return Account

end

-- Window/DragResize
loaders[nodes["Window/DragResize"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Input = require(Core.Input)
local Icons = require(Core.Icons)
local UserInputService = game:GetService("UserInputService")

local DragResize = {}

-- Query the rendered stack in screen pixels, in the same space as InputObject.Position.
function DragResize.target(window, point: Vector2): GuiObject?
	local container = window.gui:FindFirstAncestorWhichIsA("BasePlayerGui")
	if not container then return nil end
	for _, hit in container:GetGuiObjectsAtPosition(math.round(point.X), math.round(point.Y)) do
		if hit == window.frame or hit:IsDescendantOf(window.frame) then return hit end
		-- Ignore inert, transparent layout wrappers, but never drag through another visible surface.
		if hit.Active or hit.BackgroundTransparency < 1 or hit:IsA("GuiButton") or hit:IsA("TextBox")
			or hit:IsA("TextLabel") or hit:IsA("ImageLabel") or hit:GetAttribute("NoWindowDrag") or hit:GetAttribute("DragBlock") then
			return nil
		end
	end
	return nil
end

function DragResize.canDrag(window, target: GuiObject?, point: Vector2, touch: boolean): boolean
	if not target or (target ~= window.frame and not target:IsDescendantOf(window.frame)) then return false end
	local node = target
	while node do
		if node:GetAttribute("NoWindowDrag") or node:GetAttribute("DragBlock") or node:IsA("TextBox")
			or (node:IsA("GuiButton") and (touch or node:GetAttribute("NoWindowDrag") ~= false)) then
			return false
		end
		if node:IsA("ScrollingFrame") and node.ScrollingEnabled then
			-- Touch pans content; mouse may drag blank content, except the scrollbar gutter.
			if touch then return false end
			local pos, size = node.AbsolutePosition, node.AbsoluteSize
			local thickness = node.ScrollBarThickness * window.scale
			local vertical = node.AbsoluteCanvasSize.Y > node.AbsoluteWindowSize.Y
			local horizontal = node.AbsoluteCanvasSize.X > node.AbsoluteWindowSize.X
			local left = node.VerticalScrollBarPosition == Enum.VerticalScrollBarPosition.Left
			if (vertical and (if left then point.X < pos.X + thickness else point.X >= pos.X + size.X - thickness))
				or (horizontal and point.Y >= pos.Y + size.Y - thickness) then return false end
		end
		if node == window.frame then return true end
		node = node.Parent
	end
	return false
end

-- One controller per window; permanent listeners are never re-created by a gesture or page change.
function DragResize.drag(window)
	local controller = {}
	local skeleton: Frame? = nil
	local skeletonCoord: TextLabel? = nil

	local function destroySkeleton()
		if skeleton then
			skeleton:Destroy()
			skeleton = nil
			skeletonCoord = nil
		end
	end

	local function ensureSkeleton(pos: Vector2)
		if not skeleton then
			local sk = Factory.new("Frame", {
				Name = "DragSkeleton",
				Position = UDim2.fromOffset(math.round(pos.X), math.round(pos.Y)),
				Size = UDim2.fromOffset(math.round(window.size.X * window.scale), math.round(window.size.Y * window.scale)),
				BackgroundTransparency = 0.88,
				ZIndex = 80,
				Parent = window.safeArea,
				Theme = { BackgroundColor3 = "Accent" },
			}, {
				Factory.corner("Window"),
				Factory.stroke("Accent", 0.2),
			})
			local pill = Factory.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(0, 26),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 0.12,
				Parent = sk,
				Theme = { BackgroundColor3 = "Surface" },
			}, { Factory.corner("SM"), Factory.stroke("Accent", 0.45), Factory.padding(0, 10) })
			skeletonCoord = Factory.text({
				Text = "",
				Typography = "Hint",
				FontFace = Theme.Fonts.SemiBold,
				TextSize = 11,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				TextTruncate = Enum.TextTruncate.None,
				Parent = pill,
				Theme = { TextColor3 = "Accent" },
			})
			skeleton = sk
		end
		if skeleton then
			skeleton.Position = UDim2.fromOffset(math.round(pos.X), math.round(pos.Y))
			if skeletonCoord then
				skeletonCoord.Text = string.format("%d, %d", math.round(pos.X), math.round(pos.Y))
			end
		end
	end

	function controller.stop()
		destroySkeleton()
		controller.candidate = nil
		if window.stopDrag == controller.stop then window.stopDrag = nil end
	end
	function controller:begin(input)
		if window.destroyed or not window.options.Draggable or not window.visible or window.maximized or window.stopDrag or not Input.isPointer(input) then return false end
		local point = Input.position(input)
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if touch and window.options.MobileTouchDrag == false then return false end
		local target = DragResize.target(window, point)
		if not DragResize.canDrag(window, target, point, touch) then return false end
		-- Root UIScale changes size; only scaled ancestors change Position units.
		local root, parentScale = window.root, Vector2.new(1, 1)
		local logical = Vector2.new(root.Size.X.Offset, root.Size.Y.Offset) * window.uiScale.Scale
		if logical.X > 0 and logical.Y > 0 and root.AbsoluteSize.X > 0 and root.AbsoluteSize.Y > 0 then
			parentScale = root.AbsoluteSize / logical
		end
		self.candidate = { input = input, point = point, position = window.position, targetPosition = window.position, parentScale = parentScale,
			threshold = if touch then 8 else 4, dragging = false, useSkeleton = window.dragSkeleton == true }
		window.stopDrag = controller.stop
		return false
	end
	function controller:move(input)
		local drag = self.candidate
		if not drag or (if drag.input.UserInputType == Enum.UserInputType.Touch then input ~= drag.input
			else input.UserInputType ~= Enum.UserInputType.MouseMovement) then return end
		if input.UserInputState == Enum.UserInputState.Cancel then controller.stop() return end
		local point = Input.position(input)
		if not drag.dragging and (point - drag.point).Magnitude < drag.threshold then return end
		drag.dragging = true
		local nextPos = drag.position + (point - drag.point) / drag.parentScale
		drag.targetPosition = nextPos
		if drag.useSkeleton then
			ensureSkeleton(nextPos)
		else
			window.position = nextPos
			window:_apply(false)
		end
	end
	function controller:finish(input)
		local drag = self.candidate
		if not drag or (input ~= drag.input and not (drag.input.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1)) then return end
		local commitPos = if drag.dragging and drag.useSkeleton then drag.targetPosition else nil
		controller.stop()
		if commitPos then
			window.position = commitPos
			window:_apply(true)
		end
	end
	window.cleanup:add(Input.listen(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then return controller:begin(input) end
		return false
	end))
	window.cleanup:connect(UserInputService.TouchStarted, function(input) controller:begin(input) end)
	window.cleanup:connect(UserInputService.InputChanged, function(input) controller:move(input) end)
	window.cleanup:connect(UserInputService.InputEnded, function(input) controller:finish(input) end)
	window.cleanup:connect(UserInputService.WindowFocusReleased, controller.stop)
	window.cleanup:add(controller.stop)
	return controller
end

function DragResize.resize(window, frame: GuiObject)
	local grip = Factory.button({
		Name = "ResizeGrip",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -1, 1, -1),
		Size = UDim2.fromOffset(24, 24),
		ZIndex = 20,
		Parent = frame,
	})
	grip:SetAttribute("NoWindowDrag", true)
	Icons.create({ Icon = "square-corner-line-small", Color = "TextMuted" }, 14, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Rotation = 90,
		TextTransparency = 0.4,
		Parent = grip,
	})

	window.cleanup:connect(grip.InputBegan, function(input)
		if window.destroyed or not window.visible or not window.options.Resizable or window.maximized or window.minimized
			or not grip.Visible or not Input.isPointer(input) then
			return
		end
		if window.stopDrag then
			local candidate = window.dragController and window.dragController.candidate
			if not candidate or candidate.input ~= input then return end
			window.stopDrag() -- The grip owns this input, even if the window listener ran first.
		end
		local startPoint = Input.position(input)
		local root = window.root
		local startSize = Vector2.new(root.Size.X.Offset, root.Size.Y.Offset)
		local actual = root.AbsoluteSize
		if startSize.X <= 0 or startSize.Y <= 0 or actual.X <= 0 or actual.Y <= 0 then return end
		local scale = actual / startSize -- Includes root UIScale and any scaled ancestors, exactly once.
		local startPos, anchor = window.position, root.AnchorPoint
		local ownScale = window.uiScale.Scale
		window.stopDrag = Input.drag(input, function(point)
			local size = startSize + (point - startPoint) / scale
			window.size = Vector2.new(math.round(math.max(window.minSize.X, size.X)), math.round(math.max(window.minSize.Y, size.Y)))
			window.position = startPos + (window.size - startSize) * anchor * ownScale
			window:_apply(false)
		end, function()
			window.stopDrag = nil
		end)
	end)
	window.cleanup:add(function()
		if window.stopDrag then window.stopDrag() end
	end)
	return grip
end

-- Resizable Sidebar divider grip along the right edge of the Sidebar (180px - 320px).
function DragResize.sidebarResize(window)
	local sidebar = window.sidebar.Instance
	local handle = Factory.button({
		Name = "SidebarResizeHandle",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 8, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 18,
		Parent = sidebar,
	})
	handle:SetAttribute("NoWindowDrag", true)

	local line = Factory.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundTransparency = 1,
		Interactable = false,
		Parent = handle,
		Theme = { BackgroundColor3 = "Accent" },
	})

	local dragging = false
	window.cleanup:connect(handle.MouseEnter, function()
		if window.narrow or window.options.SidebarResizable == false then return end
		Animations.tween(line, { BackgroundTransparency = 0.35 }, Theme.Motion.Hover)
	end)
	window.cleanup:connect(handle.MouseLeave, function()
		if not dragging then
			Animations.tween(line, { BackgroundTransparency = 1 }, Theme.Motion.Hover)
		end
	end)
	window.cleanup:connect(handle.InputBegan, function(input)
		if window.destroyed or window.narrow or window.options.SidebarResizable == false or not Input.isPointer(input) then
			return
		end
		if window.stopDrag then window.stopDrag() end
		dragging = true
		Animations.tween(line, { BackgroundTransparency = 0.05 }, Theme.Motion.Hover)
		local startX = Input.position(input).X
		local startW = window.sidebarWidth or 232
		local scale = math.max(window.scale or 1, 0.01)
		window.stopDrag = Input.drag(input, function(point)
			local dx = (point.X - startX) / scale
			local maxW = math.min(320, math.floor(window.size.X * 0.42))
			window.customSidebarWidth = math.clamp(math.round(startW + dx), 180, math.max(180, maxW))
			window:_apply(false)
		end, function()
			dragging = false
			window.stopDrag = nil
			Animations.tween(line, { BackgroundTransparency = 1 }, Theme.Motion.Hover)
		end)
	end)
	return handle
end

return DragResize

end

-- Window/MobileLauncher
loaders[nodes["Window/MobileLauncher"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Icons = require(Core.Icons)
local Theme = require(Core.Theme)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Input = require(Core.Input)

local SIZE, MARGIN = 48, 12
local MobileLauncher = {}
MobileLauncher.__index = MobileLauncher

function MobileLauncher.new(window)
	local self = setmetatable({ window = window, cleanup = Cleanup.new() }, MobileLauncher)
	self.gui = self.cleanup:add(Factory.new("ScreenGui", {
		Name = "MacUILauncher", ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = window.gui.DisplayOrder + 3, Parent = window.gui.Parent,
	}))
	self.area = Factory.new("Frame", { Name = "SafeArea", Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, Parent = self.gui })
	self.root = Factory.new("Frame", { Name = "Launcher", Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundTransparency = 1, Parent = self.area })
	for _, spread in { 4, 8 } do
		Factory.new("Frame", { Name = "Shadow", AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 3), Size = UDim2.fromOffset(SIZE + spread, SIZE + spread),
			BackgroundTransparency = 0.94, Interactable = false, Parent = self.root,
			Theme = { BackgroundColor3 = "Shadow" },
		}, { Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	local button = Factory.button({ Name = "ToggleMacUI", Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.08, ZIndex = 2, Parent = self.root,
		Theme = { BackgroundColor3 = "Palette" },
	}, { Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }), Factory.stroke("PaletteBorder", 0.2) })
	self.button = button
	self.icon = Icons.create({ Icon = "sidebar", Color = "TextPrimary" }, 22, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = button,
	})
	self.cleanup:connect(button.InputBegan, function(input)
		if self.stopDrag or not Input.isPointer(input) then return end
		self.pointer, self.suppressActivation = input, false
		local origin = Input.position(input)
		local position = Vector2.new(self.root.Position.X.Offset, self.root.Position.Y.Offset)
		self.stopDrag = Input.drag(input, function(point)
			local delta = point - origin
			if not self.suppressActivation and delta.Magnitude < 8 then return end
			self.suppressActivation = true
			self:_move(position + delta)
		end, function()
			if input.UserInputState ~= Enum.UserInputState.End then self.suppressActivation = true end
			self.stopDrag = nil
		end)
	end)
	self.cleanup:connect(button.Activated, function(input)
		if input and input.UserInputType == Enum.UserInputType.Touch and input ~= self.pointer then return end
		if self.suppressActivation and (not input or Input.isPointer(input)) then return end
		window:Toggle()
	end)
	self.cleanup:add(function() if self.stopDrag then self.stopDrag() end end)
	self.cleanup:connect(button:GetPropertyChangedSignal("GuiState"), function()
		Theme.bind(button, { BackgroundColor3 = if button.GuiState == Enum.GuiState.Press then "SurfaceActive"
			elseif button.GuiState == Enum.GuiState.Hover then "SurfaceHover" else "Palette" })
		Animations.tween(button, { BackgroundTransparency = if button.GuiState == Enum.GuiState.Idle then 0.08 else 0 }, Theme.Motion.Hover)
	end)
	local function viewportChanged()
		if self.stopDrag then self.stopDrag() end
		self:_place()
	end
	self.cleanup:connect(self.area:GetPropertyChangedSignal("AbsoluteSize"), viewportChanged)
	self.cleanup:connect(self.area:GetPropertyChangedSignal("AbsolutePosition"), viewportChanged)
	self.cleanup:connect(window.root:GetPropertyChangedSignal("AbsoluteSize"), function() self:_place() end)
	self:_place()
	self:refresh()
	return self
end

function MobileLauncher:_move(position: Vector2)
	local size = self.area.AbsoluteSize
	local x = math.round(math.clamp(position.X, 0, math.max(0, size.X - SIZE)))
	local y = math.round(math.clamp(position.Y, 0, math.max(0, size.Y - SIZE)))
	self.offset = Vector2.new(x, y)
	self.root.Position = UDim2.fromOffset(x, y)
end

function MobileLauncher:_place()
	local area, window = self.area, self.window
	local size = area.AbsoluteSize
	if size.X < SIZE or size.Y < SIZE then return end
	if self.offset then self:_move(self.offset) return end
	local marginX, marginY = math.min(MARGIN, (size.X - SIZE) / 2), math.min(MARGIN, (size.Y - SIZE) / 2)
	local left, right = marginX, size.X - SIZE - marginX
	local preferred = if window.options.MobileTogglePosition == "Left" then left else right
	local other = if preferred == left then right else left
	local pos, bounds = window.root.AbsolutePosition - area.AbsolutePosition, window.root.AbsoluteSize
	local selected
	for _, fraction in { 0.5, 0.25, 0.75 } do
		local y = math.clamp(math.round(size.Y * fraction - SIZE / 2), marginY, size.Y - SIZE - marginY)
		for _, x in { preferred, other } do
			local candidate = Vector2.new(math.round(x), math.round(y))
			selected = selected or candidate
			if x + SIZE <= pos.X or x >= pos.X + bounds.X or y + SIZE <= pos.Y or y >= pos.Y + bounds.Y then
				self.root.Position = UDim2.fromOffset(candidate.X, candidate.Y)
				return
			end
		end
	end
	-- If the window fills the viewport, the higher DisplayOrder keeps the launcher reachable.
	self.root.Position = UDim2.fromOffset(selected.X, selected.Y)
end

function MobileLauncher:refresh()
	self.button:SetAttribute("WindowVisible", self.window.visible)
	Icons.tint(self.icon, if self.window.visible then "TextPrimary" else "TextSecondary")
end

function MobileLauncher:Destroy()
	self.cleanup:clean()
end

return MobileLauncher

end

-- Window/Page
loaders[nodes["Window/Page"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Sound = require(Core.Sound)
local Section = require(script.Parent.Section)
local Components = script.Parent.Parent.Components
local Display = require(Components.Display)
local LogComponent = require(Components.Log)
local TableComponent = require(Components.Table)
local ConfigManager = require(Components.ConfigManager)
local ThemeManager = require(Components.ThemeManager)

-- How far a page rises as it settles into place.
local RISE = 10

local Page = {}
Page.__index = Page

export type Options = {
	Id: string?,
	Title: string,
	Description: string?,
	Icon: any?,
	Badge: string?,
	Group: number?,
	Keywords: string?,
	Aliases: (string | { string })?,
	Build: ((any) -> ())?,
	Sidebar: boolean?,
	Footer: boolean?, -- pinned below the scrolling list, at the bottom of the sidebar
	Parent: string?, -- nested page: the sidebar keeps this parent page highlighted
}

function Page.new(window, options: Options)
	local self = setmetatable({
		window = window,
		options = options,
		id = options.Id or string.lower(options.Title),
		sections = {},
		order = 0,
		cleanup = Cleanup.new(),
	}, Page)

	self.ctx = setmetatable({
		searchId = `page:{self.id}`,
		layoutScope = `page:{#self.id}:{self.id}`,
		searchPath = options.Title,
		pageTitle = options.Title,
		locate = function(target: GuiObject, after: (() -> ())?)
			window:SelectPage(self.id)
			task.defer(function()
				self:ScrollTo(target)
				if after then
					after()
				end
			end)
		end,
	}, { __index = window.ctx })

	self.scroller = self.cleanup:add(Factory.new("ScrollingFrame", {
		Name = self.id,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageTransparency = 0.3,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
		Visible = false,
		Parent = window.body,
		Theme = { ScrollBarImageColor3 = "Border" },
	}))

	local pageList = Factory.list(math.max(6, math.round(12 * Theme.densityFactor())))
	local pagePad = Factory.padding(4, 12, 16, 12)
	self.cleanup:add(Theme.onDensityChanged(function(_, f)
		pageList.Padding = UDim.new(0, math.max(6, math.round(12 * f)))
		pagePad.PaddingTop = UDim.new(0, math.max(2, math.round(4 * f)))
		pagePad.PaddingBottom = UDim.new(0, math.max(10, math.round(16 * f)))
	end))
	self.content = Factory.new("Frame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.scroller,
	}, {
		pageList,
		pagePad,
	})
	self.subTabs = {}
	self.activeSubTab = nil

	self.empty = Display.empty({
		Icon = "three-stacked-squares-tilted",
		Title = "Nothing here yet",
		Hint = "Sections added to this page will show up here.",
		Height = 160,
	})
	self.empty.LayoutOrder = 100000
	self.empty.Parent = self.content

	self.cleanup:add(window.ctx.registry:add({
		id = `page:{self.id}`,
		kind = "page",
		title = options.Title,
		subtitle = "Page",
		keywords = `{options.Description or ""} {options.Keywords or ""}`,
		aliases = options.Aliases,
		icon = options.Icon or "circle",
		activate = function()
			window:SelectPage(self.id)
		end,
	}))

	return self
end

function Page:_syncSidebarSubItems()
	local sb = self.window and self.window.sidebar
	if not sb or not sb.setSubItems then return end
	if #self.subTabs > 0 then
		local items = {}
		for _, st in ipairs(self.subTabs) do
			table.insert(items, {
				id = st.id,
				title = st.title,
				icon = st.iconName,
				activate = function()
					self.window:SelectPage(self.id)
					self:SelectSubTab(st.id)
				end,
			})
		end
		sb:setSubItems(self, items)
		sb:setActiveSubItem(self, if self.activeSubTab then self.activeSubTab.id else nil)
	elseif self.options.SidebarSubSections ~= false then
		local items = {}
		for idx, sec in ipairs(self.sections) do
			local title = sec.options and sec.options.Title
			if type(title) == "string" and title ~= "" then
				local secRef = sec
				table.insert(items, {
					id = "sec_" .. tostring(idx),
					title = title,
					activate = function()
						self.window:SelectPage(self.id)
						task.defer(function()
							if secRef.Instance and secRef.Instance.Parent then
								self:ScrollTo(secRef.Instance, true)
								if self.window.Highlight then
									local target = (secRef.cards and secRef.cards[1] and secRef.cards[1].Instance) or secRef.container or secRef.Instance
									self.window:Highlight(target, { Badge = false, Duration = 1.1 })
								end
							end
						end)
					end,
				})
			end
		end
		sb:setSubItems(self, items)
	end
end

function Page:AddSection(options: Section.Options?)
	self.empty.Visible = false
	local section = Section.new(self, options or {})
	table.insert(self.sections, section)
	self:_syncSidebarSubItems()
	return section
end

local function addPageComponent(owner, ctor, options, kind, passWindow)
	if owner.empty then owner.empty.Visible = false end
	owner.order += 1
	local opts = table.clone(options or {})
	opts.LayoutOrder = owner.order
	local ctx = owner.ctx
	local comp = owner.cleanup:add(ctor.new(if passWindow then owner.window else ctx, owner.content, opts))
	if ctx.layoutEditor then
		ctx.layoutEditor:register(ctx, ctx.layoutScope .. "/body", `component:{opts.Id or owner.order}`, comp, {
			Kind = kind, Title = opts.Title, Editable = opts.LayoutEditable, Width = true, HeightTarget = comp.Instance,
		})
	end
	return comp
end

function Page:AddLog(options)
	return addPageComponent(self, LogComponent, options, "Log")
end

function Page:AddTable(options)
	return addPageComponent(self, TableComponent, options, "Table")
end

function Page:AddConfigManager(options)
	return addPageComponent(self, ConfigManager, options, "Config Manager", true)
end

function Page:AddThemeManager(options)
	return addPageComponent(self, ThemeManager, options, "Theme Manager", true)
end

-- Sub-Tabs inside a Page: sleek pill switcher bar with animated sliding highlight & slide/fade content swap.
function Page:_ensureSubTabs()
	if self.subBar then return end
	local glass = self.ctx.glass == true
	local barWrap = Factory.new("Frame", {
		Name = "SubTabBar",
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
		LayoutOrder = -10,
		Parent = self.content,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.corner("MD"),
		if glass then Factory.rim() else Factory.stroke("Border", 0.35),
		Factory.padding(4, 4, 4, 4),
	})
	self.subBar = barWrap

	local track = Factory.new("Frame", {
		Name = "Track",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = barWrap,
	})
	self.subTrack = track

	self.subIndicator = Factory.new("Frame", {
		Name = "ActiveIndicator",
		Size = UDim2.fromOffset(0, 28),
		BackgroundTransparency = 0.80,
		Visible = false,
		ZIndex = 1,
		Parent = track,
		Theme = { BackgroundColor3 = "Accent" },
	}, {
		Factory.corner("SM"),
		Factory.stroke("Accent", 0.55),
	})

	self.subButtonsHost = Factory.new("Frame", {
		Name = "Buttons",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = track,
	}, {
		Factory.list(4, true),
	})

	self.subStage = Factory.new("Frame", {
		Name = "SubTabStage",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ClipsDescendants = false,
		LayoutOrder = -5,
		Parent = self.content,
	})

	self.cleanup:connect(track:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_placeSubIndicator(false)
	end)
end

function Page:_placeSubIndicator(animate: boolean)
	local active = self.activeSubTab
	if not active or not self.subIndicator or not self.subTrack then return end
	local btn = active.button
	if not btn or not btn.Parent then return end
	local scale = math.max(self.window.scale or 1, 0.01)
	local trackX = self.subTrack.AbsolutePosition.X
	local btnX = btn.AbsolutePosition.X
	local btnW = btn.AbsoluteSize.X / scale
	if btnW <= 2 then return end
	local relX = (btnX - trackX) / scale
	local goalPos = UDim2.fromOffset(math.round(relX), 0)
	local goalSize = UDim2.new(0, math.round(btnW), 1, 0)
	if not self.subIndicator.Visible or not animate or Animations.reducedMotion then
		self.subIndicator.Visible = true
		self.subIndicator.Position = goalPos
		self.subIndicator.Size = goalSize
	else
		Animations.tween(self.subIndicator, { Position = goalPos, Size = goalSize }, 0.24, Enum.EasingStyle.Quint)
	end
end

function Page:SelectSubTab(idOrIndex: string | number, skipMotion: boolean?)
	local target = nil
	local targetIdx = 0
	for i, st in ipairs(self.subTabs) do
		if i == idOrIndex or st.id == idOrIndex or string.lower(st.title) == string.lower(tostring(idOrIndex)) then
			target = st
			targetIdx = i
			break
		end
	end
	if not target then return end
	local prev = self.activeSubTab
	if prev == target then
		self:_placeSubIndicator(false)
		return
	end

	local prevIdx = 0
	for i, st in ipairs(self.subTabs) do
		if st == prev then prevIdx = i break end
	end
	local dir = if targetIdx >= prevIdx then 1 else -1

	self.activeSubTab = target
	for _, st in ipairs(self.subTabs) do
		local on = (st == target)
		st.container.Visible = on
		Theme.bind(st.label, { TextColor3 = if on then "Accent" else "TextSecondary" })
		st.label.FontFace = if on then Theme.Fonts.SemiBold else Theme.Fonts.Medium
		if st.icon then
			Icons.tint(st.icon, if on then "Accent" else "TextMuted")
		end
	end

	if not skipMotion and not Animations.reducedMotion and prev then
		Sound.play("tab")
		target.container.Position = UDim2.fromOffset(dir * 20, 0)
		Animations.tween(target.container, { Position = UDim2.new() }, 0.24, Enum.EasingStyle.Quint)
	else
		target.container.Position = UDim2.new()
	end
	if self.window and self.window.sidebar and self.window.sidebar.setActiveSubItem then
		self.window.sidebar:setActiveSubItem(self, target.id)
	end
	task.defer(function()
		self:_placeSubIndicator(not skipMotion)
	end)
end

function Page:AddSubTab(options: { Id: string?, Title: string, Icon: any?, Badge: string? })
	assert(type(options) == "table" and options.Title, "AddSubTab needs a Title")
	self.empty.Visible = false
	self:_ensureSubTabs()

	local idx = #self.subTabs + 1
	local id = options.Id or string.lower(options.Title)

	local btn = Factory.button({
		Name = "SubBtn_" .. id,
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundTransparency = 1,
		LayoutOrder = idx,
		Parent = self.subButtonsHost,
	}, {
		Factory.fill(),
		Factory.corner("SM"),
		Factory.padding(0, 10),
		Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})

	local iconObj = nil
	if options.Icon then
		iconObj = Icons.create({ Icon = options.Icon, Color = "TextMuted" }, 13, { LayoutOrder = 1, Parent = btn })
	end
	local lbl = Factory.text({
		Text = options.Title,
		Typography = "Section",
		FontFace = Theme.Fonts.Medium,
		TextSize = 12,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 2,
		Parent = btn,
		Theme = { TextColor3 = "TextSecondary" },
	})
	local badgePill = Factory.new("Frame", {
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.82,
		Visible = options.Badge ~= nil and options.Badge ~= "",
		LayoutOrder = 3,
		Parent = btn,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.corner("XS"), Factory.padding(0, 5) })
	local badgeLbl = Factory.text({
		Text = tostring(options.Badge or ""),
		Typography = "Hint",
		TextSize = 10,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Parent = badgePill,
		Theme = { TextColor3 = "Accent" },
	})

	local containerList = Factory.list(math.max(6, math.round(12 * Theme.densityFactor())))
	self.cleanup:add(Theme.onDensityChanged(function(_, f)
		containerList.Padding = UDim.new(0, math.max(6, math.round(12 * f)))
	end))
	local container = Factory.new("Frame", {
		Name = "SubContent_" .. id,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		Parent = self.subStage,
	}, { containerList })

	local pageRef = self
	local subTab = {
		id = id,
		title = options.Title,
		iconName = options.Icon,
		isSubTab = true,
		options = { Title = tostring(pageRef.options.Title) .. " › " .. tostring(options.Title) },
		page = pageRef,
		window = pageRef.window,
		button = btn,
		label = lbl,
		icon = iconObj,
		container = container,
		content = container,
		sections = {},
		order = 0,
		cleanup = pageRef.cleanup,
	}

	subTab.ctx = setmetatable({
		searchId = tostring(pageRef.ctx.searchId) .. "/subtab:" .. tostring(id),
		layoutScope = `{pageRef.ctx.layoutScope}|subtab:{#id}:{id}`,
		searchPath = tostring(pageRef.options.Title) .. " › " .. tostring(options.Title),
		pageTitle = pageRef.options.Title,
		locate = function(target: GuiObject, after: (() -> ())?)
			pageRef.window:SelectPage(pageRef.id)
			pageRef:SelectSubTab(id, true)
			task.defer(function()
				pageRef:ScrollTo(target)
				if after then after() end
			end)
		end,
	}, { __index = pageRef.ctx })

	function subTab:AddSection(secOpts: Section.Options?)
		local section = Section.new(self, secOpts or {})
		table.insert(self.sections, section)
		table.insert(pageRef.sections, section)
		return section
	end

	function subTab:AddLog(logOpts)
		return addPageComponent(self, LogComponent, logOpts, "Log")
	end

	function subTab:AddTable(tblOpts)
		return addPageComponent(self, TableComponent, tblOpts, "Table")
	end

	function subTab:AddConfigManager(cfgOpts)
		return addPageComponent(self, ConfigManager, cfgOpts, "Config Manager", true)
	end

	function subTab:AddThemeManager(thmOpts)
		return addPageComponent(self, ThemeManager, thmOpts, "Theme Manager", true)
	end

	function subTab:Select()
		pageRef:SelectSubTab(id)
	end

	function subTab:SetBadge(text: string?)
		badgeLbl.Text = tostring(text or "")
		badgePill.Visible = text ~= nil and text ~= ""
	end

	function subTab:SetTitle(title: string)
		self.title = title
		lbl.Text = title
	end

	table.insert(self.subTabs, subTab)
	self.cleanup:connect(btn.Activated, function()
		self:SelectSubTab(id)
	end)

	if #self.subTabs == 1 then
		self:SelectSubTab(id, true)
	else
		task.defer(function() self:_placeSubIndicator(false) end)
	end
	self:_syncSidebarSubItems()
	return subTab
end

function Page:GetSections()
	return table.clone(self.sections)
end

function Page:CardCount(): number
	local count = 0
	for _, section in self.sections do
		count += #section.cards
	end
	return count
end

function Page:ScrollTo(target: GuiObject, centered: boolean?)
	local scroller = self.scroller
	local scale = self.window.ctx.scale()
	local offset = (target.AbsolutePosition.Y - scroller.AbsolutePosition.Y) / scale
	local pad = 24
	if centered then
		local viewH = scroller.AbsoluteWindowSize.Y / scale
		local targetH = target.AbsoluteSize.Y / scale
		pad = math.max(28, math.floor((viewH - targetH) * 0.34))
	end
	local goal = math.max(0, scroller.CanvasPosition.Y + offset - pad)
	local maxY = math.max(0, (scroller.AbsoluteCanvasSize.Y - scroller.AbsoluteWindowSize.Y) / scale)
	Animations.tween(scroller, { CanvasPosition = Vector2.new(0, math.min(goal, maxY)) }, Theme.Motion.Expand)
end

-- Lazy pages pass Build = function(page) ... end; it runs once, on first open or first search.
function Page:EnsureBuilt()
	local build = self.options.Build
	if build and not self.built then
		self.built = true
		local ok, err = xpcall(build, debug.traceback, self)
		if not ok then
			warn(`[MacUI] page "{self.id}" failed to build: {err}`)
		end
	end
end

function Page:_show(visible: boolean, skipMotion: boolean?)
	if visible then
		self:EnsureBuilt()
	end
	self.scroller.Visible = visible
	if skipMotion or Animations.reducedMotion then
		self.scroller.Position = UDim2.new()
		return
	end
	-- The page rises into place while the window fades it in (see Window:_revealPage).
	Animations.tween(self.scroller, { Position = UDim2.fromOffset(0, if visible then RISE else 0) })
	if visible then
		Animations.tween(self.scroller, { Position = UDim2.new() }, Theme.Motion.Page)
	end
end

function Page:SetTitle(title: string)
	self.options.Title = title
	self.ctx.pageTitle = title
	self.ctx.searchPath = title
	for _, section in self.sections do
		section.ctx.searchPath = if section.options.Title then `{title} › {section.options.Title}` else title
		for _, card in section.cards do
			card:SetTitle(card.options.Title)
			self.window.ctx.registry:update(card.registryKey, { subtitle = section.ctx.searchPath })
		end
	end
	self.window.ctx.registry:update(`page:{self.id}`, { title = title })
	self.window:_pageChanged(self)
end

function Page:SetBadge(text: string?)
	self.options.Badge = text
	self.window:_pageChanged(self)
end

function Page:Destroy()
	for i = #self.sections, 1, -1 do
		self.sections[i]:Destroy()
	end
	self.cleanup:clean()
	self.window:_removePage(self)
end

return Page

end

-- Window/Section
loaders[nodes["Window/Section"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Cleanup = require(Core.Cleanup)
local Components = script.Parent.Parent.Components
local Card = require(Components.Card)
local LogComponent = require(Components.Log)
local TableComponent = require(Components.Table)
local ConfigManager = require(Components.ConfigManager)
local ThemeManager = require(Components.ThemeManager)

local GRID_GAP = 10
local MIN_TILE = 220
local TILE_HEIGHT = if game:GetService("UserInputService").TouchEnabled then 128 else 104

local Section = {}
Section.__index = Section

export type Options = {
	Id: string?,
	Title: string?,
	Description: string?,
	Layout: "List" | "Grid" | nil,
	Columns: number?,
	LayoutEditable: boolean?,
}

function Section.new(page, options: Options)
	local self = setmetatable({
		page = page,
		ctx = page.ctx,
		options = options,
		cards = {},
		order = 0,
		grid = options.Layout == "Grid",
		cleanup = Cleanup.new(),
		visible = true,
	}, Section)

	page.order += 1
	self.ctx = setmetatable({
		searchId = `{page.ctx.searchId}/section:{page.order}`,
		searchPath = if options.Title then `{page.ctx.searchPath} › {options.Title}` else page.ctx.searchPath,
	}, { __index = page.ctx })
	local secList = Factory.list(math.max(4, math.round(8 * Theme.densityFactor())))
	self.cleanup:add(Theme.onDensityChanged(function(_, f)
		secList.Padding = UDim.new(0, math.max(4, math.round(8 * f)))
	end))
	self.Instance = self.cleanup:add(Factory.new("Frame", {
		Name = options.Title or "Section",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = page.order,
		Parent = page.content,
	}, { secList }))

	if options.Title or options.Description then
		local head = Factory.new("Frame", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = self.Instance,
		}, { Factory.list(2), Factory.padding(6, 4, 0, 4) })

		if options.Title then
			-- A quiet caption: the rows it introduces carry the weight, not the label above them.
			self.titleLabel = Factory.text({
				Text = options.Title,
				Typography = "SectionHeader",
				Size = UDim2.new(1, 0, 0, 16),
				LayoutOrder = 1,
				Parent = head,
				Theme = { TextColor3 = "TextSecondary" },
			})
		end
		if options.Description then
			Factory.text({
				Text = options.Description,
				Typography = "Description",
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 2,
				Parent = head,
				Theme = { TextColor3 = "TextMuted" },
			})
		end
	end

	if self.grid then
		self.container = Factory.new("Frame", {
			Name = "Grid",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = self.Instance,
		})
		self.gridLayout = Factory.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP),
			CellSize = UDim2.fromOffset(MIN_TILE, TILE_HEIGHT),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = self.container,
		})
		self.cleanup:connect(self.container:GetPropertyChangedSignal("AbsoluteSize"), function()
			self:_fitGrid()
		end)
		self:_fitGrid()
	else
		-- On an Acrylic window the group is a frosted pane over the glass, edged by its rim.
		local glass = self.ctx.glass == true
		local rim = if glass then Factory.rim() else nil
		self.container = Factory.new("Frame", {
			Name = "Group",
			Size = UDim2.fromScale(1, 0),
			BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = self.Instance,
			Theme = { BackgroundColor3 = "Surface" },
		}, {
			Factory.corner(Theme.get("RadiusCard")),
			Factory.list(0),
			rim,
		})
		if rim then
			-- Hosts that clear the group's fill to run edge to edge (Auto Play's editor) clear its rim with it;
			-- otherwise their own panels would sit on top of the outline.
			local container = self.container
			self.cleanup:connect(container:GetPropertyChangedSignal("BackgroundTransparency"), function()
				rim.Enabled = container.BackgroundTransparency < 1
			end)
		end
	end

	if self.ctx.layoutEditor then
		self.layoutKey = self.ctx.layoutEditor:register(self.ctx, self.ctx.layoutScope .. "/body",
			`section:{options.Id or page.order}`, self, {
				Kind = "Section", Editable = options.LayoutEditable, Width = true, HeightTarget = self.Instance, Section = self,
			})
	end
	return self
end

function Section:_fitGrid()
	local scale = self.ctx.scale()
	local width = self.container.AbsoluteSize.X / scale
	if width <= 0 then
		return
	end
	local gap = self.layoutGap or GRID_GAP
	local fitting = math.clamp(math.floor((width + gap) / (MIN_TILE + gap)), 1, 3)
	local columns = if self.layoutColumns then math.min(self.layoutColumns, fitting) else (self.options.Columns or fitting)
	local cell = math.max(1, math.floor((width - gap * (columns - 1)) / columns))
	self.gridLayout.CellPadding = UDim2.fromOffset(gap, gap)
	self.gridLayout.CellSize = UDim2.fromOffset(cell, math.max(TILE_HEIGHT, self.layoutTileHeight or 0))
end

function Section:_applyLayoutSettings(columns, tileHeight, gap)
	self.layoutColumns, self.layoutTileHeight, self.layoutGap = columns, tileHeight, gap
	if self.grid then
		self:_fitGrid()
	else
		self.container:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, gap or 0)
	end
end

-- Rebuilds row dividers so only visible neighbours are separated.
function Section:_refresh()
	if self.grid then
		return
	end
	local first
	for _, card in self.cards do
		if not card.destroyed and card.Instance.Visible and (not first or card.Instance.LayoutOrder < first.Instance.LayoutOrder) then first = card end
	end
	for _, card in self.cards do
		if card.destroyed then continue end
		local line = card.Instance:FindFirstChild("RowDivider")
		if card.Instance.Visible and card ~= first then
			if not line then
				Factory.new("Frame", {
					Name = "RowDivider",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.fromScale(0.5, 0),
					-- Inset to the same 14px gutter as the row text.
					Size = UDim2.new(1, -28, 0, 1),
					BackgroundTransparency = 0.45,
					LayoutOrder = 0,
					Parent = card.Instance,
					Theme = { BackgroundColor3 = "Border" },
				})
			end
		elseif line then
			line:Destroy()
		end
	end
	self.container.Visible = first ~= nil
end

function Section:_registerCardLayout(card)
	local editor = self.ctx.layoutEditor
	if not editor or not self.layoutKey then return end
	local opts = card.options
	card.layoutKey = editor:register(self.ctx, self.layoutKey .. "/cards",
		`card:{opts.Id or self.order}`, card, {
			Kind = "Card", Parent = self.layoutKey, Editable = opts.LayoutEditable, Width = not self.grid,
			GridItem = self.grid, HeightTarget = if self.grid then nil else card.header, HeightLabel = "Header height",
			GridOwner = if card.compactDropdowns then card else nil,
			GroupRefresh = function() self:_refresh() end,
		})
end

function Section:AddCard(options): any
	local card = Card.new(self, options)
	table.insert(self.cards, card)
	self:_registerCardLayout(card)
	self:_refresh()
	return card
end

function Section:AddToggleDropdownGroup(options): any
	local group = Card.newDropdownGroup(self, options)
	table.insert(self.cards, group)
	self:_registerCardLayout(group)
	self:_refresh()
	return group
end

-- Section-level elements live in a header-less host card that follows the element's visibility and lifetime.
local function hosted(section, method: string, defaultTitle: string, options)
	options = table.clone(options or {})
	local host = section:AddCard({ Title = options.Title or defaultTitle, Searchable = false })
	host.header.Visible = false
	host.content:FindFirstChildOfClass("UIPadding").PaddingTop = UDim.new(0, Theme.get("SpacingMedium"))
	local ok, element = pcall(host[method], host, options)
	if not ok then host:Destroy(); error(element, 3) end
	local setVisible, onDestroy = element.SetVisible, element.onDestroy
	element.SetVisible = function(control, visible)
		setVisible(control, visible)
		host:SetVisible(visible)
	end
	element.onDestroy = function(control)
		onDestroy(control)
		host:Destroy()
	end
	return element
end

function Section:AddPrioritySelector(options): any
	return hosted(self, "AddPrioritySelector", "Priority", options)
end

function Section:AddUpdateLog(options): any
	return hosted(self, "AddUpdateLog", "Update Logs", options)
end

function Section:_addStandalone(ctor, options, passWindow: boolean?)
	self.order += 1
	local opts = table.clone(options or {})
	opts.LayoutOrder = self.order + 2
	if self.container and #self.cards == 0 then
		self.container.Visible = false
	end
	local firstArg = if passWindow then self.page.window else self.ctx
	local comp = self.cleanup:add(ctor.new(firstArg, self.Instance, opts))
	if self.layoutKey then
		self.ctx.layoutEditor:register(self.ctx, self.layoutKey .. "/components", `component:{opts.Id or self.order}`, comp, {
			Kind = comp.Instance.Name, Parent = self.layoutKey, Editable = opts.LayoutEditable, Width = true,
			HeightTarget = comp.Instance,
		})
	end
	return comp
end

function Section:AddLog(options): any
	return self:_addStandalone(LogComponent, options, false)
end

function Section:AddTable(options): any
	return self:_addStandalone(TableComponent, options, false)
end

function Section:AddConfigManager(options): any
	return self:_addStandalone(ConfigManager, options, true)
end

function Section:AddThemeManager(options): any
	return self:_addStandalone(ThemeManager, options, true)
end

function Section:_forget(card)
	local index = table.find(self.cards, card)
	if index then
		table.remove(self.cards, index)
	end
	self:_refresh()
end

function Section:GetCards()
	return table.clone(self.cards)
end

function Section:SetVisible(visible: boolean)
	self.visible = visible
	self.Instance.Visible = visible and not self.layoutHidden
end

function Section:Destroy()
	for i = #self.cards, 1, -1 do
		self.cards[i]:Destroy()
	end
	self.cleanup:clean()
	local index = table.find(self.page.sections, self)
	if index then
		table.remove(self.page.sections, index)
	end
end

return Section

end

-- Window/Sidebar
loaders[nodes["Window/Sidebar"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Sound = require(Core.Sound)
local Account = require(script.Parent.Account)
local Display = require(script.Parent.Parent.Components.Display)

local ROW = 36
local INSET = 8
local ROW_PADDING = 12
local ICON = 16
local GAP = 12
local PROFILE_ICON = 32
local LIGHT = 13
-- The lights keep their native 13px size; an invisible target this large sits over each one.
local LIGHT_HIT = 21
local SEARCH_Y = 46
local PROFILE_Y = 84
local NAV_Y = PROFILE_Y + 48 + 8
local BOTTOM = 6
-- Space above the pinned rows: a hairline plus breathing room.
local FOOTER_TOP = 9
local FADE = 22

local Sidebar = {}
Sidebar.__index = Sidebar

local function navigationRow(parent, name, order)
	return Factory.button({
		Name = name,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = order,
		Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner(Theme.get("RadiusControl") - 1),
		Factory.padding(0, ROW_PADDING),
		Factory.list(GAP, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})
end

function Sidebar.new(window, parent: GuiObject, options)
	local self = setmetatable({
		window = window,
		rows = {},
		groupTitles = {},
		groupHeaders = {},
		cleanup = Cleanup.new(),
		selected = nil,
		results = {},
		resultIndex = 0,
	}, Sidebar)

	local radius = Theme.get("RadiusWindow")
	self.alpha = options.Transparency or 0
	self.activeAlpha = if options.Glass then Theme.Glass.Selection else 0
	local panel = self.cleanup:add(Factory.new("Frame", {
		Name = "Sidebar",
		Size = UDim2.new(0, options.Width, 1, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	}))
	self.Instance = panel
	-- One fill, rounded on the window's corners and cut square on the right by the clip, so the corners
	-- stay rounded outside the fade CanvasGroup without a second translucent layer overlapping the glass.
	local backdrop = Factory.new("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Interactable = false,
		ZIndex = 0,
		Parent = panel,
	})
	self.fill = Factory.new("Frame", {
		Name = "Fill",
		Size = UDim2.new(1, 44, 1, 0),
		BackgroundTransparency = self.alpha,
		Parent = backdrop,
		Theme = { BackgroundColor3 = "Sidebar" },
	}, { Factory.corner(radius) })

	Factory.new("Frame", {
		Name = "Divider",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 1, 1, 0),
		BackgroundTransparency = 0.3,
		ZIndex = 2,
		Parent = panel,
		Theme = { BackgroundColor3 = "Border" },
	})

	self.dragZone = Factory.new("Frame", {
		Name = "DragZone",
		Position = UDim2.fromOffset(80, 0),
		Size = UDim2.new(1, -80, 0, SEARCH_Y - 2),
		BackgroundTransparency = 1,
		Active = true,
		Parent = panel,
	})

	local brandTitleText = if type(options.BrandTitle) == "string" then options.BrandTitle else ""
	local brandSubText = if type(options.BrandSubtitle) == "string" then options.BrandSubtitle else ""
	self.brand = Factory.new("Frame", {
		Name = "WindowBrand",
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(1, -14, 1, 0),
		BackgroundTransparency = 1,
		Interactable = false,
		Parent = self.dragZone,
	}, {
		Factory.list(1, false, { VerticalAlignment = Enum.VerticalAlignment.Center }),
	})
	self.brandTitle = Factory.text({
		Name = "BrandTitle",
		Text = brandTitleText,
		Typography = "Section",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 13,
		Size = UDim2.new(1, 0, 0, 15),
		Visible = brandTitleText ~= "",
		LayoutOrder = 1,
		Parent = self.brand,
		Theme = { TextColor3 = "TextPrimary" },
	})
	self.brandSubtitle = Factory.text({
		Name = "BrandSubtitle",
		Text = brandSubText,
		Typography = "Hint",
		FontFace = Theme.Fonts.Regular,
		TextSize = 11,
		Size = UDim2.new(1, 0, 0, 13),
		Visible = brandSubText ~= "",
		LayoutOrder = 2,
		Parent = self.brand,
		Theme = { TextColor3 = "TextMuted" },
	})

	self:_buildLights(panel)
	self:_buildSearch(panel)
	self:_buildProfile(panel, options)

	self.list = Factory.new("ScrollingFrame", {
		Name = "Navigation",
		Position = UDim2.fromOffset(0, NAV_Y),
		Size = UDim2.new(1, 0, 1, -NAV_Y - 6),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 0,
		Parent = panel,
	}, {
		Factory.list(1),
		Factory.padding(0, INSET, INSET, INSET),
	})

	-- Shared highlight that glides smoothly between all sidebar rows (account, list & footer).
	self.pillLayer = Factory.new("Frame", {
		Name = "SelectionLayer",
		Position = UDim2.fromOffset(0, PROFILE_Y),
		Size = UDim2.new(1, 0, 1, -PROFILE_Y - BOTTOM),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 1,
		Parent = panel,
	})
	self.profile.ZIndex = 2
	self.list.ZIndex = 2
	self.pill = Factory.new("Frame", {
		Name = "Selection",
		Size = UDim2.new(1, -INSET * 2, 0, ROW),
		Position = UDim2.fromOffset(INSET, 0),
		BackgroundTransparency = self.activeAlpha,
		Visible = false,
		Parent = self.pillLayer,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner(Theme.get("RadiusControl") - 1) })
	self.pillAccent = Factory.new("Frame", {
		Name = "AccentBar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(3, 16),
		BackgroundTransparency = 0,
		ZIndex = 2,
		Parent = self.pill,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.round() })
	self.pillGen = 0
	if options.Glass then
		-- Inside the pill: the selection layer clips at the bounds, so an inner rim never gets cut.
		local rim = Factory.rim()
		rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		rim.Parent = self.pill
	end
	-- Pages marked Footer stay pinned here, reachable however long the list above grows.
	self.footer = Factory.new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -BOTTOM),
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 2,
		Parent = panel,
	})
	Factory.new("Frame", {
		Name = "Rule",
		Position = UDim2.fromOffset(INSET + ROW_PADDING, 0),
		Size = UDim2.new(1, -(INSET + ROW_PADDING) * 2, 0, 1),
		BackgroundTransparency = 0.5,
		Parent = self.footer,
		Theme = { BackgroundColor3 = "Border" },
	})
	self.footerList = Factory.new("Frame", {
		Name = "Pinned",
		Position = UDim2.fromOffset(0, FOOTER_TOP),
		Size = UDim2.new(1, 0, 1, -FOOTER_TOP),
		BackgroundTransparency = 1,
		Parent = self.footer,
	}, { Factory.list(1), Factory.padding(0, INSET) })

	-- The list has no scrollbar; an edge that fades out says there is more in that direction.
	self.fadeAlpha = self.alpha
	local function fade(name: string, top: boolean)
		return Factory.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0, if top then 0 else 1),
			Size = UDim2.new(1, -1, 0, FADE),
			BackgroundTransparency = 1,
			Interactable = false,
			ZIndex = 3,
			Parent = panel,
			Theme = { BackgroundColor3 = "Sidebar" },
		}, {
			Factory.new("UIGradient", {
				Rotation = 90,
				Transparency = if top then NumberSequence.new(0, 1) else NumberSequence.new(1, 0),
			}),
		})
	end
	self.fadeTop, self.fadeBottom = fade("FadeTop", true), fade("FadeBottom", false)
	self:_layoutRegions()

	local function updateScrolling()
		local canvas, view = self.list.AbsoluteCanvasSize.Y, self.list.AbsoluteWindowSize.Y
		-- A fitted nav list is background between rows, not a touch scrolling surface.
		self.list.ScrollingEnabled = canvas > view
		local offset = self.list.CanvasPosition.Y * (self.window.scale or 1)
		local above, below = offset > 1, canvas - view - offset > 1
		Animations.tween(self.fadeTop, { BackgroundTransparency = if above then self.fadeAlpha else 1 }, Theme.Motion.Hover)
		Animations.tween(self.fadeBottom, { BackgroundTransparency = if below then self.fadeAlpha else 1 }, Theme.Motion.Hover)
	end
	self.updateScrolling = updateScrolling
	self.cleanup:connect(self.list:GetPropertyChangedSignal("CanvasPosition"), function()
		self:_placePill(false)
		updateScrolling()
	end)
	self.cleanup:connect(self.list:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_placePill(false)
	end)
	self.cleanup:connect(self.list:GetPropertyChangedSignal("AbsoluteCanvasSize"), updateScrolling)
	self.cleanup:connect(self.list:GetPropertyChangedSignal("AbsoluteWindowSize"), updateScrolling)
	updateScrolling()
	self.cleanup:connect(self.list:FindFirstChildOfClass("UIListLayout"):GetPropertyChangedSignal("AbsoluteContentSize"), function()
		self:_placePill(false)
	end)

	self.noResults = Factory.text({
		Text = "No matches",
		Size = UDim2.new(1, 0, 0, ROW),
		Visible = false,
		LayoutOrder = 1e6,
		Parent = self.list,
		Theme = { TextColor3 = "TextMuted" },
	}, { Factory.padding(0, ROW_PADDING) })

	return self
end

function Sidebar:_buildLights(panel: Frame)
	local holder = Factory.new("Frame", {
		Name = "WindowControls",
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(LIGHT * 3 + 16, LIGHT),
		BackgroundTransparency = 1,
		Active = true,
		Parent = panel,
	}, { Factory.list(8, true) })
	self.windowControls = holder
	holder:SetAttribute("Hovered", false)

	local specs = {
		{ "Close", Color3.fromRGB(255, 95, 87), Color3.fromRGB(106, 31, 25), {
			{ 0, 3, 7, 1, 45 }, { 0, 3, 7, 1, -45 },
		}, function()
			self.window:Hide()
		end },
		{ "Minimize", Color3.fromRGB(254, 188, 46), Color3.fromRGB(132, 88, 0), {
			{ 0, 3, 7, 1, 0 },
		}, function()
			self.window:SetMinimized(not self.window.minimized)
		end },
		{ "Maximize", Color3.fromRGB(40, 200, 64), Color3.fromRGB(0, 99, 19), {
			-- Mirrored arrowheads and short shafts, with a clear gap between arrows.
			{ 0, 0, 3, 1, 0 }, { 0, 0, 1, 3, 0 }, { 0, 1, 3, 1, 45 },
			{ 4, 6, 3, 1, 0 }, { 6, 4, 1, 3, 0 }, { 4, 5, 3, 1, 45 },
		}, function()
			self.window:ToggleMaximize()
		end },
	}

	local symbols = {}
	for i, spec in specs do
		local light = Factory.button({
			Name = spec[1],
			Size = UDim2.fromOffset(LIGHT, LIGHT),
			BackgroundTransparency = 0,
			BackgroundColor3 = spec[2],
			LayoutOrder = i,
			Parent = holder,
		}, {
			Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
		-- Reaches past the light on every side, so a near miss (or a fingertip) still lands.
		local hit = Factory.button({
			Name = "Hit",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(LIGHT_HIT, LIGHT_HIT),
			ZIndex = 2,
			Parent = light,
		})
		local symbol = Factory.new("Frame", {
			Name = "Symbol",
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.fromOffset(7, 7),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = light,
		})
		for _, line in spec[4] do
			Factory.new("Frame", {
				Size = UDim2.fromOffset(line[3], line[4]),
				Position = UDim2.fromOffset(line[1], line[2]),
				Rotation = line[5],
				BackgroundColor3 = spec[3],
				Parent = symbol,
			})
		end
		table.insert(symbols, symbol)
		if i == 3 then
			light.Visible = self.window.options.Maximizable == true
		end
		local function paintPress()
			local pressed = light.GuiState == Enum.GuiState.Press or hit.GuiState == Enum.GuiState.Press
			local color = if pressed then spec[2]:Lerp(Color3.new(), 0.18) else spec[2]
			Animations.tween(light, { BackgroundColor3 = color }, Theme.Motion.Press)
		end
		self.cleanup:connect(light:GetPropertyChangedSignal("GuiState"), paintPress)
		self.cleanup:connect(hit:GetPropertyChangedSignal("GuiState"), paintPress)
		self.cleanup:connect(light.Activated, spec[5])
		self.cleanup:connect(hit.Activated, spec[5])
	end

	self.cleanup:connect(holder:GetAttributeChangedSignal("Hovered"), function()
		for _, symbol in symbols do
			symbol.Visible = holder:GetAttribute("Hovered") == true
		end
	end)
	self.cleanup:connect(holder.MouseEnter, function()
		holder:SetAttribute("Hovered", true)
	end)
	self.cleanup:connect(holder.MouseLeave, function()
		holder:SetAttribute("Hovered", false)
	end)
	self.cleanup:connect(self.window.root:GetPropertyChangedSignal("Visible"), function()
		if not self.window.root.Visible then
			holder:SetAttribute("Hovered", false)
		end
	end)
end

function Sidebar:_buildSearch(panel: Frame)
	local box = Factory.new("Frame", {
		Name = "Search",
		Position = UDim2.fromOffset(10, SEARCH_Y),
		Size = UDim2.new(1, -20, 0, 32),
		Parent = panel,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	box.BackgroundTransparency = 0.35
	local stroke = Factory.stroke("Border", 1)
	stroke.Parent = box

	Icons.create({ Icon = "magnifying-glass", Color = "TextMuted" }, 15, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Parent = box,
	})

	local query = Factory.text({
		ClassName = "TextBox",
		Name = "Query",
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0),
		Text = "",
		PlaceholderText = self.window.options.SearchPlaceholder or "Search features...",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = box,
		Theme = { PlaceholderColor3 = "TextMuted" },
	})
	self.query = query

	self.cleanup:connect(query.Focused, function()
		Theme.bind(stroke, { Color = "Accent" })
		Animations.tween(stroke, { Transparency = 0.35 }, Theme.Motion.Hover)
	end)
	self.cleanup:connect(query.FocusLost, function(enter)
		Animations.tween(stroke, { Transparency = 1 }, Theme.Motion.Hover)
		if enter then
			local entry = self.results[self.resultIndex]
			if entry then
				entry.activate()
				query.Text = ""
			end
		end
	end)
	self.cleanup:connect(query:GetPropertyChangedSignal("Text"), function()
		self:_filter(query.Text)
	end)
end

function Sidebar:_buildProfile(panel: Frame, options)
	local row = Factory.button({
		Name = "AccountProfile",
		Position = UDim2.fromOffset(INSET, PROFILE_Y),
		Size = UDim2.new(1, -INSET * 2, 0, 48),
		BackgroundTransparency = 0.25,
		Interactable = self.window.account.enabled,
		Selectable = self.window.account.enabled,
		Parent = panel,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, {
		Factory.corner("MD"),
		-- Larger identity icon shares the navigation icon center and text column.
		Factory.padding(0, ROW_PADDING, 0, ROW_PADDING - (PROFILE_ICON - ICON) / 2),
		Factory.list(GAP - (PROFILE_ICON - ICON) / 2, true),
	})

	self.profile = row
	row:SetAttribute("Selected", false)
	local avatar = Account.avatar(self.window, PROFILE_ICON, self.cleanup)
	avatar.Name = "Avatar"
	avatar.LayoutOrder = 1
	avatar.Parent = row

	local text = Factory.new("Frame", {
		Name = "ProfileText",
		Size = UDim2.fromOffset(0, 32),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = row,
	}, { Factory.fill(), Factory.list(0) })
	self.titleLabel = Factory.text({
		Text = options.Title,
		Typography = "Feature",
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 1,
		Parent = text,
	})
	self.subtitleLabel = Factory.text({
		Text = options.Subtitle or "",
		Typography = "Description",
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 2,
		Parent = text,
		Theme = { TextColor3 = "TextMuted" },
	})
	self.cleanup:add(Account.observe(self.window, function(data)
		self.titleLabel.Text, self.subtitleLabel.Text = data.title, data.subtitle
	end))
	self.cleanup:connect(row.Activated, function()
		local homeCfg = if type(self.window.options.Home) == "table" then self.window.options.Home else nil
		if homeCfg and homeCfg.ProfileOpensHome and self.window.home then
			self.window:SelectPage(self.window.home.id)
		else
			self.window:SelectPage("account")
		end
	end)
	self.cleanup:connect(row:GetPropertyChangedSignal("GuiState"), function()
		self:_renderProfile()
	end)
end

function Sidebar:_renderProfile()
	local row = self.profile
	local selected = self.selected ~= nil and self.selected.id == "account"
	local pressed = row.GuiState == Enum.GuiState.Press
	row:SetAttribute("Selected", selected)
	Theme.bind(row, { BackgroundColor3 = if pressed then "Border" else "SurfaceHover" })
	local alpha = if selected then 1 elseif pressed then 0.1 elseif row.GuiState == Enum.GuiState.Hover then 0.08 else 0.28
	Animations.tween(row, { BackgroundTransparency = alpha }, Theme.Motion.Hover)
end

local SUB_ROW = 28

function Sidebar:setGroupTitle(group: number, title: string?)
	self.groupTitles[group] = title
	local header = self.groupHeaders[group]
	if header and header.label then
		local text = if title and title ~= "" then string.upper(tostring(title)) else ""
		header.label.Text = text
		header.label.Visible = text ~= ""
	end
end

function Sidebar:_makeGroupHeader(group: number, title: string?, order: number, hasPrevious: boolean)
	local text = if title and title ~= "" then string.upper(tostring(title)) else ""
	if text == "" and not hasPrevious then
		return nil
	end
	if text == "" then
		return Factory.new("Frame", {
			Name = "GroupGap",
			Size = UDim2.new(1, 0, 0, 10),
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = self.list,
		})
	end
	local h = if hasPrevious then 28 else 22
	local frame = Factory.new("Frame", {
		Name = "GroupHeader_" .. tostring(group),
		Size = UDim2.new(1, 0, 0, h),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = self.list,
	}, {
		Factory.padding(if hasPrevious then 10 else 4, 8, 2, 12),
	})
	local lbl = Factory.text({
		Name = "Caption",
		Text = text,
		Typography = "Hint",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 10,
		Size = UDim2.fromScale(1, 1),
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Parent = frame,
		Theme = { TextColor3 = "TextMuted" },
	})
	self.groupHeaders[group] = { frame = frame, label = lbl }
	return frame
end

function Sidebar:addPage(page)
	local options = page.options
	local group = options.Group or 1
	local count = #self.rows + 1
	local pinned = options.Footer == true

	local spacer
	local previous
	for i = #self.rows, 1, -1 do
		if not self.rows[i].pinned then
			previous = self.rows[i]
			break
		end
	end
	local groupTitle = options.Section or options.GroupTitle or self.groupTitles[group]
	if groupTitle and groupTitle ~= "" then
		self.groupTitles[group] = groupTitle
	end
	if not pinned and (previous == nil or previous.group ~= group) then
		spacer = self:_makeGroupHeader(group, groupTitle, count * 4 - 3, previous ~= nil)
	end

	local parentList = if pinned then self.footerList else self.list
	local button = navigationRow(parentList, page.id, count * 4 - 2)

	local iconSpec = options.Icon or "circle"
	if type(iconSpec) == "string" then
		iconSpec = { Icon = iconSpec, Color = "TextSecondary" }
	end
	local icon = Icons.create(iconSpec, ICON, {
		Size = UDim2.fromOffset(ICON, ICON), LayoutOrder = 1, Parent = button,
	})

	local label = Factory.text({
		Text = options.Title,
		Typography = "Navigation",
		Size = UDim2.new(0, 0, 1, 0),
		LayoutOrder = 2,
		Parent = button,
	}, { Factory.fill() })

	-- Expandable chevron button (>) that rotates smoothly downward (v) when expanded
	local chevronBtn = Factory.button({
		Name = "ExpandChevron",
		Size = UDim2.fromOffset(20, 20),
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 4,
		Parent = button,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("XS") })
	chevronBtn:SetAttribute("NoWindowDrag", true)
	local chevronIcon = Icons.create({ Icon = "chevron-small-right", Color = "TextMuted" }, 13, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Rotation = 0,
		Parent = chevronBtn,
	})
	Interact.fill(chevronBtn, {
		Idle = { "SurfaceHover", 1 },
		Hover = { "SurfaceHover", 0.45 },
		Press = { "SurfaceActive", 0.2 },
	}, self.cleanup)

	-- Expandable drawer sitting directly beneath this tab row for sub-tabs / sub-sections
	local subContainer = Factory.new("Frame", {
		Name = page.id .. "_SubItems",
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Visible = false,
		LayoutOrder = count * 4 - 1,
		Parent = parentList,
	})
	Factory.new("Frame", {
		Name = "GuideRail",
		Position = UDim2.fromOffset(18, 4),
		Size = UDim2.new(0, 1, 1, -8),
		BackgroundTransparency = 0.58,
		Interactable = false,
		Parent = subContainer,
		Theme = { BackgroundColor3 = "Border" },
	})
	local subList = Factory.new("Frame", {
		Name = "SubList",
		Position = UDim2.fromOffset(25, 2),
		Size = UDim2.new(1, -27, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = subContainer,
	}, { Factory.list(2) })

	local row = {
		page = page,
		group = group,
		button = button,
		label = label,
		icon = icon,
		spacer = spacer,
		pinned = pinned,
		state = "Idle",
		chevronBtn = chevronBtn,
		chevronIcon = chevronIcon,
		subContainer = subContainer,
		subList = subList,
		subItems = {},
		subRows = {},
		subHeight = 0,
		expanded = options.Expanded == true,
		activeSubId = nil,
	}
	self:_setBadge(row, options.Badge)

	Interact.watch(button, function(state, animate)
		row.state = state
		self:_paintRow(row, animate)
	end, self.cleanup)
	self.cleanup:connect(chevronBtn.Activated, function()
		if #row.subItems > 0 then
			Sound.play("click")
			self:toggleExpand(row)
		end
	end)
	self.cleanup:connect(button.Activated, function()
		-- Clicking an already-selected tab a second time (or double-clicking) expands/collapses its sub-sections!
		if self.selected == page and #row.subItems > 0 then
			Sound.play("click")
			self:toggleExpand(row)
		else
			self.window:SelectPage(page.id)
		end
	end)

	table.insert(self.rows, row)
	if pinned then
		self:_layoutRegions()
	end
	return row
end

function Sidebar:_rowForPage(page)
	for _, row in ipairs(self.rows) do
		if row.page == page then
			return row
		end
	end
	return nil
end

function Sidebar:_paintSubRows(row)
	for _, sr in ipairs(row.subRows) do
		local active = (row.activeSubId ~= nil and sr.id == row.activeSubId)
		sr.active = active
		local bgAlpha = if active then 0.84 elseif sr.hovered then 0.65 else 1
		Interact.recolor(sr.button, { BackgroundColor3 = if active then "Accent" else "SurfaceHover" }, Theme.Motion.Hover)
		Animations.tween(sr.button, { BackgroundTransparency = bgAlpha }, Theme.Motion.Hover)
		Interact.recolor(sr.label, { TextColor3 = if active then "Accent" else "TextSecondary" }, Theme.Motion.Hover)
		sr.label.FontFace = if active then Theme.Fonts.SemiBold else Theme.Fonts.Regular
		if sr.dot then
			Interact.recolor(sr.dot, { BackgroundColor3 = if active then "Accent" else "TextMuted" }, Theme.Motion.Hover)
			Animations.tween(sr.dot, { BackgroundTransparency = if active then 0 else 0.55 }, Theme.Motion.Hover)
		end
		if sr.icon then
			Icons.tint(sr.icon, if active then "Accent" else "TextMuted")
		end
	end
end

function Sidebar:setSubItems(page, items: { { id: string, title: string, icon: any?, activate: () -> () } })
	local row = self:_rowForPage(page)
	if not row then return end

	for _, sr in ipairs(row.subRows) do
		if sr.button and sr.button.Parent then sr.button:Destroy() end
	end
	table.clear(row.subRows)
	row.subItems = items or {}

	local count = #row.subItems
	row.chevronBtn.Visible = count > 0
	row.subHeight = if count > 0 then (count * (SUB_ROW + 2) + 4) else 0

	for idx, item in ipairs(row.subItems) do
		local btn = Factory.button({
			Name = "Sub_" .. tostring(item.id),
			Size = UDim2.new(1, 0, 0, SUB_ROW),
			BackgroundTransparency = 1,
			LayoutOrder = idx,
			Parent = row.subList,
			Theme = { BackgroundColor3 = "SurfaceHover" },
		}, {
			Factory.corner("SM"),
			Factory.padding(0, 8),
			Factory.list(7, true),
		})
		btn:SetAttribute("NoWindowDrag", true)

		local dot = nil
		local ic = nil
		if item.icon then
			ic = Icons.create({ Icon = item.icon, Color = "TextMuted" }, 12, { LayoutOrder = 1, Parent = btn })
		else
			dot = Factory.new("Frame", {
				Size = UDim2.fromOffset(5, 5),
				BackgroundTransparency = 0.55,
				LayoutOrder = 1,
				Parent = btn,
				Theme = { BackgroundColor3 = "TextMuted" },
			}, { Factory.round() })
		end

		local lbl = Factory.text({
			Text = tostring(item.title or item.id),
			Typography = "Description",
			FontFace = Theme.Fonts.Regular,
			TextSize = 12,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			Parent = btn,
			Theme = { TextColor3 = "TextSecondary" },
		}, { Factory.fill() })

		local sr = { id = item.id, button = btn, label = lbl, dot = dot, icon = ic, hovered = false, active = false }
		btn.MouseEnter:Connect(function()
			sr.hovered = true
			self:_paintSubRows(row)
		end)
		btn.MouseLeave:Connect(function()
			sr.hovered = false
			self:_paintSubRows(row)
		end)
		btn.Activated:Connect(function()
			row.activeSubId = item.id
			self:_paintSubRows(row)
			Sound.play("tab")
			if type(item.activate) == "function" then
				item.activate()
			end
		end)
		table.insert(row.subRows, sr)
	end

	if count == 0 then
		row.expanded = false
		row.subContainer.Visible = false
		row.subContainer.Size = UDim2.new(1, 0, 0, 0)
		row.chevronIcon.Rotation = 0
	elseif row.expanded then
		row.subContainer.Visible = true
		row.subContainer.Size = UDim2.new(1, 0, 0, row.subHeight)
		row.chevronIcon.Rotation = 90
	end

	self:_paintSubRows(row)
	if row.pinned then
		self:_layoutRegions()
	end
	task.defer(function() self:_placePill(false) end)
end

function Sidebar:setActiveSubItem(page, subId: string?)
	local row = self:_rowForPage(page)
	if not row then return end
	row.activeSubId = subId
	self:_paintSubRows(row)
end

function Sidebar:setExpanded(row, expanded: boolean, animate: boolean?)
	if not row or #row.subItems == 0 then return end
	local want = expanded == true
	if row.expanded == want then return end
	row.expanded = want
	local doAnim = (animate ~= false) and not Animations.reducedMotion
	local dur = if doAnim then 0.22 else nil

	Animations.tween(row.chevronIcon, { Rotation = if want then 90 else 0 }, dur, Enum.EasingStyle.Quint)
	Icons.tint(row.chevronIcon, if want then "Accent" else "TextMuted")

	if want then
		row.subContainer.Visible = true
		Animations.tween(row.subContainer, { Size = UDim2.new(1, 0, 0, row.subHeight) }, dur, Enum.EasingStyle.Quint)
	else
		Animations.tween(row.subContainer, { Size = UDim2.new(1, 0, 0, 0) }, dur, Enum.EasingStyle.Quint)
		if doAnim then
			task.delay(0.23, function()
				if not self.window.destroyed and not row.expanded and row.subContainer and row.subContainer.Parent then
					row.subContainer.Visible = false
				end
			end)
		else
			row.subContainer.Visible = false
		end
	end

	if row.pinned then
		self:_layoutRegions(doAnim)
	end
	task.defer(function() self:_placePill(false) end)
	if doAnim then
		task.delay(0.12, function() if not self.window.destroyed then self:_placePill(false) end end)
		task.delay(0.24, function() if not self.window.destroyed then self:_placePill(false) end end)
	end
end

function Sidebar:toggleExpand(row)
	if not row then return end
	self:setExpanded(row, not row.expanded, true)
end

function Sidebar:_isActive(row): boolean
	local page = self.selected
	if not page then
		return false
	end
	local parentId = page.options.Parent
	return row.page == page or (parentId ~= nil and row.page.id == parentId)
end

-- All sidebar rows (list + footer) share the gliding selection pill when selected.
function Sidebar:_paintRow(row, animate: boolean?)
	local active = self:_isActive(row)
	local alpha = 1
	if active then
		alpha = 1
	elseif row.state == "Press" then
		alpha = 0.45
	elseif row.state == "Hover" then
		alpha = 0.7
	end
	Animations.tween(row.button, { BackgroundTransparency = alpha }, if animate then Theme.Motion.Hover else nil)
end

-- Sizes the scrolling list around whatever is pinned beneath it (including expanded sub-items).
function Sidebar:_layoutRegions(animate: boolean?)
	local pinned = 0
	local pinnedHeight = 0
	for _, row in self.rows do
		if row.pinned then
			pinned += 1
			pinnedHeight += ROW
			if row.expanded and row.subHeight and row.subHeight > 0 then
				pinnedHeight += row.subHeight + 1
			end
		end
	end
	local footer = if pinned > 0 then FOOTER_TOP + pinnedHeight + math.max(0, pinned - 1) else 0
	local reserved = BOTTOM + footer + (if pinned > 0 then 6 else 0)
	self.footer.Visible = pinned > 0
	local dur = if animate and not Animations.reducedMotion then 0.22 else nil
	Animations.tween(self.footer, { Size = UDim2.new(1, 0, 0, footer) }, dur, Enum.EasingStyle.Quint)
	Animations.tween(self.list, { Size = UDim2.new(1, 0, 1, -NAV_Y - reserved) }, dur, Enum.EasingStyle.Quint)
	if self.pillLayer then
		self.pillLayer.Position = UDim2.fromOffset(0, PROFILE_Y)
		self.pillLayer.Size = UDim2.new(1, 0, 1, -PROFILE_Y - BOTTOM)
	end
	self.fadeTop.Position = UDim2.fromOffset(0, NAV_Y)
	Animations.tween(self.fadeBottom, { Position = UDim2.new(0, 0, 1, -reserved) }, dur, Enum.EasingStyle.Quint)
end

function Sidebar:_setBadge(row, text: string?)
	if row.badge then
		row.badge:Destroy()
		row.badge = nil
	end
	if text then
		row.badge = Display.badge(text)
		row.badge.Size = UDim2.fromOffset(0, 18)
		row.badge.BackgroundTransparency = 0.25
		Theme.bind(row.badge, { BackgroundColor3 = "SurfaceHover" })
		row.badge:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 4)
		local padding = row.badge:FindFirstChildOfClass("UIPadding")
		padding.PaddingLeft = UDim.new(0, 5)
		padding.PaddingRight = UDim.new(0, 5)
		row.badge.Label.TextXAlignment = Enum.TextXAlignment.Center
		Factory.new("UISizeConstraint", { MinSize = Vector2.new(22, 18), Parent = row.badge })
		row.badge.LayoutOrder = 3
		row.badge.Parent = row.button
	end
end

function Sidebar:updatePage(page)
	for _, row in self.rows do
		if row.page == page then
			row.label.Text = page.options.Title
			self:_setBadge(row, page.options.Badge)
		end
	end
end

function Sidebar:removePage(page)
	for i, row in self.rows do
		if row.page == page then
			row.button:Destroy()
			if row.subContainer then
				row.subContainer:Destroy()
			end
			if row.spacer then
				row.spacer:Destroy()
			end
			table.remove(self.rows, i)
			if row.pinned then
				self:_layoutRegions()
			end
			break
		end
	end
	task.defer(function()
		self:_placePill(false)
	end)
end

function Sidebar:relayout()
	self:_placePill(false)
end

-- overlay: the narrow layout's drawer, which slides over the page and so frosts almost solid.
function Sidebar:setOverlay(overlay: boolean)
	-- Tracked here, not read back: the property is stored as float32 and never equals the number set.
	if self.overlay == overlay then
		return
	end
	self.overlay = overlay
	if self.dragZone then
		if overlay then
			self.dragZone.Position = UDim2.fromOffset(14, 0)
			self.dragZone.Size = UDim2.new(1, -24, 0, SEARCH_Y - 2)
		else
			self.dragZone.Position = UDim2.fromOffset(80, 0)
			self.dragZone.Size = UDim2.new(1, -80, 0, SEARCH_Y - 2)
		end
	end
	self:_paintGlass()
end

-- alpha: the sidebar's own glass (Window:SetGlass); the drawer still frosts almost solid over the page.
function Sidebar:setGlass(alpha: number)
	self.alpha = alpha
	self:_paintGlass()
end

function Sidebar:_paintGlass()
	local alpha = if self.overlay then math.min(self.alpha, Theme.Glass.Drawer) else self.alpha
	self.fill.BackgroundTransparency = alpha
	self.fadeAlpha = alpha
	self.updateScrolling()
end

-- A nested page (options.Parent) highlights its parent's row.
function Sidebar:_selectedRow()
	local target = self.selected
	local parentId = target and target.options.Parent
	for _, row in self.rows do
		if row.page == target or (parentId and row.page.id == parentId) then
			return row
		end
	end
	return nil
end

function Sidebar:_placePill(animate: boolean)
	if self.window.destroyed or not self.Instance.Parent then
		return
	end
	local pill = self.pill
	local targetButton: GuiObject? = nil
	local targetHeight = ROW
	local isListRow = false

	if self.selected and self.selected.id == "account" and self.profile and self.profile.Visible then
		targetButton = self.profile
		targetHeight = 48
	else
		local row = self:_selectedRow()
		if row and row.button and row.button.Visible then
			targetButton = row.button
			targetHeight = ROW
			isListRow = not row.pinned
		end
	end

	if not targetButton then
		pill.Visible = false
		return
	end

	local scale = self.Instance.AbsoluteSize.X / self.Instance.Size.X.Offset
	if scale <= 0 then
		return
	end

	-- Hide pill cleanly if a scrolled list row has moved completely outside the visible list viewport.
	if isListRow then
		local listTop = self.list.AbsolutePosition.Y
		local listBottom = listTop + self.list.AbsoluteSize.Y
		local btnTop = targetButton.AbsolutePosition.Y
		local btnBottom = btnTop + targetButton.AbsoluteSize.Y
		if btnBottom <= listTop + 2 or btnTop >= listBottom - 2 then
			pill.Visible = false
			return
		end
	end

	local offset = (targetButton.AbsolutePosition - self.pillLayer.AbsolutePosition) / scale
	local goalSize = UDim2.fromOffset(math.round(targetButton.AbsoluteSize.X / scale), targetHeight)
	local goalPos = UDim2.fromOffset(math.round(offset.X), math.round(offset.Y))
	local restAccentH = if targetHeight > ROW then 22 else 16

	if animate and pill.Visible and not Animations.reducedMotion then
		local curY = pill.Position.Y.Offset
		local travel = math.abs(goalPos.Y.Offset - curY)
		local duration = math.clamp(0.28 + travel / 900, 0.30, 0.46)
		self.pillGen = (self.pillGen or 0) + 1
		local gen = self.pillGen

		Animations.tween(pill, { Position = goalPos, Size = goalSize }, duration, Enum.EasingStyle.Quint)
		if self.pillAccent then
			if travel >= 8 then
				local stretchedH = math.min(targetHeight - 6, restAccentH + math.clamp(math.floor(travel / 14), 4, 12))
				Animations.tween(self.pillAccent, { Size = UDim2.fromOffset(3, stretchedH) }, 0.12, Enum.EasingStyle.Quad)
				task.delay(0.12, function()
					if not self.window.destroyed and self.pillGen == gen and self.pillAccent then
						Animations.tween(self.pillAccent, { Size = UDim2.fromOffset(3, restAccentH) }, 0.24, Enum.EasingStyle.Back)
					end
				end)
			else
				Animations.tween(self.pillAccent, { Size = UDim2.fromOffset(3, restAccentH) }, 0.18, Enum.EasingStyle.Quint)
			end
		end
	else
		local wasHidden = not pill.Visible
		Animations.tween(pill, { Position = goalPos, Size = goalSize })
		if self.pillAccent then
			Animations.tween(self.pillAccent, { Size = UDim2.fromOffset(3, restAccentH) })
		end
		if wasHidden and not Animations.reducedMotion then
			pill.BackgroundTransparency = 1
			pill.Visible = true
			Animations.tween(pill, { BackgroundTransparency = self.activeAlpha }, 0.22, Enum.EasingStyle.Quad)
			if self.pillAccent then
				self.pillAccent.BackgroundTransparency = 1
				Animations.tween(self.pillAccent, { BackgroundTransparency = 0 }, 0.22, Enum.EasingStyle.Quad)
			end
		else
			pill.BackgroundTransparency = self.activeAlpha
			pill.Visible = true
		end
	end
end

function Sidebar:select(page)
	self.selected = page
	self:_renderProfile()
	for _, row in self.rows do
		local active = self:_isActive(row)
		self:_paintRow(row, true)
		Interact.recolor(row.label, { TextColor3 = if active then "TextPrimary" else "TextSecondary" }, Theme.Motion.Select)
		if row.icon:IsA("TextLabel") and type(row.page.options.Icon) ~= "table" then
			Interact.recolor(row.icon, { TextColor3 = if active then "TextPrimary" else "TextSecondary" }, Theme.Motion.Select)
		end
	end
	task.defer(function()
		self:_placePill(true)
	end)
end

-- Typing searches pages, cards and controls; results replace the nav list until cleared.
function Sidebar:_filter(text: string)
	for _, result in self.resultRows or {} do
		result:Destroy()
	end
	self.resultRows = {}
	self.results = {}
	self.resultIndex = 0

	local searching = string.gsub(text, "%s", "") ~= ""
	for _, row in self.rows do
		-- Pinned rows sit outside the list that search results replace.
		if not row.pinned then
			row.button.Visible = not searching
			if row.subContainer then
				row.subContainer.Visible = (not searching) and row.expanded and (#row.subItems > 0)
			end
		end
		if row.spacer then
			row.spacer.Visible = not searching
		end
	end
	self.noResults.Visible = false
	if not searching then
		task.defer(function()
			self:_placePill(false)
		end)
		return
	end
	self.pill.Visible = false

	self.window:_buildAll()
	local results = self.window.ctx.registry:search(text, 30)
	self.results = results
	self.noResults.Visible = #results == 0

	for i, entry in results do
		local button = navigationRow(self.list, "SearchResult", 1000 + i)
		Icons.create(Icons.spec(entry.icon), ICON, {
			Size = UDim2.fromOffset(ICON, ICON), LayoutOrder = 1, Parent = button,
		})
		local text = Factory.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = button,
		}, {
			Factory.fill(),
			Factory.list(0, false, { VerticalAlignment = Enum.VerticalAlignment.Center }),
		})
		Factory.text({ Text = entry.title, Size = UDim2.new(1, 0, 0, 20), Typography = "Feature", Parent = text })
		Factory.text({
			Text = entry.subtitle or "",
			Size = UDim2.new(1, 0, 0, 14),
			Typography = "Hint",
			LayoutOrder = 2,
			Parent = text,
			Theme = { TextColor3 = "TextMuted" },
		})
		button.MouseEnter:Connect(function()
			self:_highlight(i)
		end)
		button.Activated:Connect(function()
			entry.activate()
			self.query.Text = ""
		end)
		self.resultRows[i] = button
	end
	self:_highlight(1)
end

function Sidebar:_highlight(index: number)
	self.resultIndex = index
	for i, row in self.resultRows or {} do
		Animations.tween(row, { BackgroundTransparency = if i == index then 0.3 else 1 }, Theme.Motion.Hover)
	end
end

function Sidebar:moveResult(step: number): boolean
	if not self.query:IsFocused() or #self.results == 0 then
		return false
	end
	self:_highlight(math.clamp(self.resultIndex + step, 1, #self.results))
	return true
end

function Sidebar:setIdentity(title: string?, subtitle: string?)
	if self.brandTitle and title ~= nil then
		local t = tostring(title)
		self.brandTitle.Text = t
		self.brandTitle.Visible = t ~= ""
	end
	if self.brandSubtitle and subtitle ~= nil then
		local s = tostring(subtitle)
		self.brandSubtitle.Text = s
		self.brandSubtitle.Visible = s ~= ""
	end
	-- Keep the account profile row synced with Roblox account identity.
	local data = Account.presentation(self.window)
	self.titleLabel.Text, self.subtitleLabel.Text = data.title, data.subtitle
end

function Sidebar:Destroy()
	self.cleanup:clean()
end

return Sidebar

end

-- Window/Home
loaders[nodes["Window/Home"]] = function(script, require)
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StatsService = game:GetService("Stats")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")

local Library = script.Parent.Parent
local Core = Library.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Sound = require(Core.Sound)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Display = require(Library.Components.Display)
local Primitives = require(Library.Components.Primitives)
local UpdateLog = require(Library.Components.UpdateLog)
local DefaultUpdateLogs = require(Library.Data.UpdateLogs)

local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local SPARKLINE_BARS = 48

local KIND_TOKENS = {
	default = "Accent",
	neutral = "TextMuted",
	info = "Accent",
	accent = "Accent",
	success = "Success",
	warning = "Warning",
	danger = "Danger",
	error = "Danger",
}

local STAT_DEFS = {
	FPS = { Label = "FPS", Unit = "fps", BaseMax = 60 },
	Ping = { Label = "Ping", Unit = "ms", BaseMax = 100 },
	Players = { Label = "Players" },
	Session = { Label = "Session" },
	Uptime = { Label = "Session" },
	Memory = { Label = "Memory" },
	ServerAge = { Label = "Server Age" },
	Friends = { Label = "Friends" },
	Execs = { Label = "Execs" },
	Time = { Label = "Local Time" },
	Executor = { Label = "Executor" },
	Game = { Label = "Game" },
	Region = { Label = "Region" },
}

export type QuickActionOptions = {
	Id: string?,
	Title: string,
	Subtitle: string?,
	Icon: any?,
	Kind: ("Default" | "Accent" | "Success" | "Warning" | "Danger")?,
	Toggle: boolean?,
	Default: boolean?,
	Confirm: (boolean | "DoubleTap" | "Dialog")?,
	Disabled: boolean?,
	Callback: ((any?) -> ())?,
}

export type StatusOptions = {
	Id: string?,
	Title: string?,
	Name: string?,
	Label: string?,
	Value: any?,
	Text: any?,
	Content: any?,
	Kind: string?,
	Color: Color3?,
	Visible: boolean?,
	SyncIsland: boolean?,
	PinToPill: boolean?,
	ShowInCompact: boolean?,
	Update: (() -> (any, any?))?,
	UpdateRate: number?,
}

export type LinkOptions = {
	Icon: any?,
	Title: string,
	Text: string?,
	Copy: string?,
	Callback: (() -> ())?,
}

export type Options = {
	Id: string?,
	Title: string?,
	PageTitle: string?,
	Description: string?,
	Icon: any?,
	Welcome: string?,
	Tier: (string | boolean)?,
	TierIcon: any?,
	Expiry: (number | string | (() -> (number | string)?))?,
	HideName: boolean?,
	HideAvatar: boolean?,
	Stats: { string }?,
	StatColors: boolean?,
	StatsFolder: string?,
	TimeFormat: string?,
	ShowStatus: boolean?,
	ConfirmStopAll: boolean?,
	Statuses: { StatusOptions | string }?,
	QuickActions: { QuickActionOptions }?,
	ShowGame: boolean?,
	ConfirmServerActions: (boolean | "DoubleTap" | "Dialog")?,
	Discord: string?,
	DiscordTitle: string?,
	DiscordIcon: any?,
	Website: string?,
	WebsiteTitle: string?,
	WebsiteIcon: any?,
	Links: { LinkOptions }?,
	Features: (boolean | { Title: string?, Desc: string?, Icon: any?, Callback: (() -> ())? })?,
	SupportedExecutors: { string }?,
	ShowExecutorBar: boolean?,
	ShowThemeToggle: boolean?,
	UpdateLogs: (boolean | ((any, any, any) -> ()) | { { Type: string, Text: string } })?,
	UpdateLogVersion: string?,
	UpdateLogDate: string?,
	ProfileOpensHome: boolean?,
	SelectOnStart: boolean?,
}

local Home = {}

local function escapeRich(value: any): string
	local s = tostring(value or "")
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function formatDuration(seconds: number): string
	seconds = math.max(math.floor(tonumber(seconds) or 0), 0)
	local days = math.floor(seconds / 86400)
	local hours = math.floor(seconds / 3600) % 24
	local mins = math.floor(seconds / 60) % 60
	if days > 0 then
		return string.format("%dd %dh", days, hours)
	elseif hours > 0 then
		return string.format("%dh %dm", hours, mins)
	elseif mins > 0 then
		return string.format("%dm %ds", mins, seconds % 60)
	end
	return string.format("%ds", seconds)
end

local function shortJobId(jobId: string?): string
	if type(jobId) ~= "string" or jobId == "" then
		return "Studio"
	end
	if #jobId > 16 then
		return string.sub(jobId, 1, 8) .. "..." .. string.sub(jobId, -4)
	end
	return jobId
end

local function healthColor(value: number, good: number, warn: number, invert: boolean?): Color3
	if type(value) ~= "number" then
		return Theme.get("TextPrimary")
	end
	if invert then
		if value <= good then
			return Theme.get("Success")
		elseif value <= warn then
			return Theme.get("Warning")
		end
		return Theme.get("Danger")
	end
	if value >= good then
		return Theme.get("Success")
	elseif value >= warn then
		return Theme.get("Warning")
	end
	return Theme.get("Danger")
end

local function resolveKindColor(kind: string?, customColor: Color3?): Color3
	if typeof(customColor) == "Color3" then
		return customColor
	end
	local token = KIND_TOKENS[string.lower(tostring(kind or "neutral"))] or "TextMuted"
	return Theme.get(token)
end

local function resolveKindToken(kind: string?): string
	return KIND_TOKENS[string.lower(tostring(kind or "default"))] or "Accent"
end

local function detectExecutor(): string
	local name
	pcall(function()
		if type(identifyexecutor) == "function" then
			name = (identifyexecutor())
		elseif type(getexecutorname) == "function" then
			name = getexecutorname()
		end
	end)
	if type(name) == "string" and #name > 0 then
		return name
	end
	return if RunService:IsStudio() then "Studio" else "Unknown"
end

local function checkExecutor(supportedList: { string }?): (string, boolean, string)
	local name = detectExecutor()
	if type(supportedList) == "table" and #supportedList > 0 then
		local lower = string.lower(name)
		for _, item in ipairs(supportedList) do
			if string.find(lower, string.lower(tostring(item)), 1, true) then
				return name, true, "Supported and fully compatible."
			end
		end
		return name, false, "Not on the supported list. Some features may not work."
	end
	if RunService:IsStudio() then
		return name, true, "Running in Roblox Studio preview."
	end
	local reqFn = request or http_request or (type(syn) == "table" and syn.request)
	local clipFn = setclipboard or toclipboard or (type(Clipboard) == "table" and Clipboard.set)
	local checks = {
		{ "writefile", writefile },
		{ "readfile", readfile },
		{ "setclipboard", clipFn },
		{ "request", reqFn },
	}
	local missing = {}
	for _, entry in ipairs(checks) do
		if type(entry[2]) ~= "function" then
			table.insert(missing, entry[1])
		end
	end
	if #missing == 0 then
		return name, true, "Fully compatible."
	end
	return name, false, "Missing " .. table.concat(missing, ", ") .. "."
end

local function rawCopy(text: any): boolean
	local clip = setclipboard or toclipboard or (type(Clipboard) == "table" and Clipboard.set)
	if type(clip) ~= "function" then
		return false
	end
	return (pcall(clip, tostring(text)))
end

local cachedProductInfo: any = nil
local function getProductInfo(): { [string]: any }?
	if cachedProductInfo == nil then
		if game.PlaceId > 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, game.PlaceId)
			cachedProductInfo = if ok and type(info) == "table" then info else false
		else
			cachedProductInfo = false
		end
	end
	return if cachedProductInfo then cachedProductInfo else nil
end

local function fetchPublicServers(sortOrder: string): { any }?
	if game.PlaceId <= 0 then
		return nil
	end
	local url = string.format(
		"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&limit=100&excludeFullGames=true",
		game.PlaceId,
		sortOrder
	)
	local body: string? = nil
	local ok, res = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(res) == "string" and #res > 0 then
		body = res
	else
		local reqFn = request or http_request or (type(syn) == "table" and syn.request)
		if type(reqFn) == "function" then
			local rok, rres = pcall(reqFn, { Url = url, Method = "GET" })
			if rok and type(rres) == "table" and type(rres.Body) == "string" and #rres.Body > 0 then
				body = rres.Body
			end
		end
	end
	if not body then
		return nil
	end
	local dok, decoded = pcall(HttpService.JSONDecode, HttpService, body)
	if not dok or type(decoded) ~= "table" or type(decoded.data) ~= "table" then
		return nil
	end
	return decoded.data
end

local function bumpExecutionCount(folder: string?): number?
	if type(writefile) ~= "function" or type(readfile) ~= "function" or type(isfile) ~= "function" then
		return nil
	end
	local root = tostring(folder or "MacUI")
	local path = root .. "/executions.txt"
	local count = 0
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" then
			local current = ""
			for part in string.gmatch(root, "[^/\\]+") do
				current = if current == "" then part else current .. "/" .. part
				if not isfolder(current) then
					makefolder(current)
				end
			end
		end
		if isfile(path) then
			count = tonumber(readfile(path)) or 0
		end
	end)
	count += 1
	pcall(writefile, path, tostring(count))
	return count
end

function Home.copyToClipboard(window, text: any, label: string?): boolean
	local ok = rawCopy(text)
	window:Notify({
		Title = if ok then "Copied to Clipboard" else "Clipboard Unavailable",
		Content = if ok then tostring(label or text) else "Your executor does not support setclipboard.",
		Kind = if ok then "success" else "error",
		Duration = 2.5,
	})
	return ok
end

function Home.rejoin(window)
	local lp = Players.LocalPlayer
	window:Notify({
		Title = "Rejoining Server",
		Content = "Teleporting back into the current instance...",
		Kind = "info",
		Duration = 3,
	})
	task.spawn(function()
		local ok, err = pcall(function()
			if #Players:GetPlayers() <= 1 or game.JobId == "" then
				TeleportService:Teleport(game.PlaceId, lp)
			else
				TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, lp)
			end
		end)
		if not ok and not window.destroyed then
			window:Notify({
				Title = "Rejoin Failed",
				Content = tostring(err),
				Kind = "error",
				Duration = 4,
			})
		end
	end)
end

local function hopWithStrategy(window, sortOrder: string, pick: ({ any }) -> any?, title: string, onDone: (() -> ())?)
	task.spawn(function()
		local function finish()
			if onDone then
				pcall(onDone)
			end
		end
		local list = fetchPublicServers(sortOrder)
		if not list then
			if not window.destroyed then
				window:Notify({
					Title = title .. " Failed",
					Content = "Could not fetch the public server list.",
					Kind = "error",
					Duration = 4,
				})
			end
			finish()
			return
		end
		local open = {}
		for _, srv in ipairs(list) do
			if type(srv) == "table" and srv.id ~= game.JobId then
				local playing = tonumber(srv.playing)
				local maxPlayers = tonumber(srv.maxPlayers)
				if playing and maxPlayers and playing < maxPlayers then
					table.insert(open, srv)
				end
			end
		end
		local target = if #open > 0 then pick(open) else nil
		if not target then
			if not window.destroyed then
				window:Notify({
					Title = title .. " Failed",
					Content = "No other open server was found.",
					Kind = "warning",
					Duration = 4,
				})
			end
			finish()
			return
		end
		if not window.destroyed then
			window:Notify({
				Title = title,
				Content = string.format("Joining server with %d/%d players...", target.playing, target.maxPlayers),
				Kind = "info",
				Duration = 3,
			})
		end
		local ok, err = pcall(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, target.id, Players.LocalPlayer)
		end)
		if not ok and not window.destroyed then
			window:Notify({
				Title = title .. " Failed",
				Content = tostring(err),
				Kind = "error",
				Duration = 4,
			})
		end
		finish()
	end)
end

function Home.serverHop(window, onDone: (() -> ())?)
	hopWithStrategy(window, "Desc", function(list)
		return list[math.random(1, #list)]
	end, "Server Hop", onDone)
end

function Home.joinLowestServer(window, onDone: (() -> ())?)
	hopWithStrategy(window, "Asc", function(list)
		table.sort(list, function(a, b)
			return (tonumber(a.playing) or 0) < (tonumber(b.playing) or 0)
		end)
		return list[1]
	end, "Lowest Server", onDone)
end

function Home.collectActiveFeatures(window): { { Title: string, Path: string?, Target: any?, Focus: () -> (), Stop: () -> () } }
	local active = {}
	local seen = {}
	for _, page in window.pageOrder do
		if page.id ~= "account" and page ~= window.home and not (page :: any)._isHome then
			for _, section in page.sections do
				for _, card in section.cards do
					if card.options and card.options.Toggle and card:GetEnabled() then
						local title = tostring(card.options.Title or "")
						local key = `card:{card.registryKey or title}`
						if title ~= "" and not seen[key] then
							seen[key] = true
							local c = card
							table.insert(active, {
								Title = title,
								Path = c.ctx and c.ctx.searchPath or page.options.Title,
								Target = c,
								Focus = function()
									c:Focus()
								end,
								Stop = function()
									c:SetEnabled(false)
								end,
							})
						end
					end
					for _, control in card.controls do
						if control.ClassName == "Toggle" and control:GetValue() == true then
							local title = tostring(control.options and control.options.Title or "")
							local key = `ctrl:{control.registryKey or control.id or title}`
							if title ~= "" and not seen[key] then
								seen[key] = true
								local ctrl = control
								table.insert(active, {
									Title = title,
									Path = ctrl.ctx and ctrl.ctx.searchPath or page.options.Title,
									Target = ctrl,
									Focus = function()
										if ctrl.ctx and ctrl.ctx.locate then
											ctrl.ctx.locate(ctrl.Instance)
										end
									end,
									Stop = function()
										ctrl:SetValue(false)
									end,
								})
							end
						end
					end
				end
			end
		end
	end
	table.sort(active, function(a, b)
		return string.lower(a.Title) < string.lower(b.Title)
	end)
	return active
end

function Home.stopAllFeatures(window, silent: boolean?): number
	local active = Home.collectActiveFeatures(window)
	local stopped = 0
	for _, item in ipairs(active) do
		local ok = pcall(item.Stop)
		if ok then
			stopped += 1
		end
	end
	if stopped > 0 and not silent then
		window:Notify({
			Title = "All Features Stopped",
			Content = string.format("Disabled %d active %s.", stopped, if stopped == 1 then "feature" else "features"),
			Kind = "warning",
			Duration = 2.5,
		})
	end
	return stopped
end

local function featureSummary(window): (string, number, number)
	local total = 0
	local pages = 0
	for _, page in window.pageOrder do
		if page.id ~= "account" and page ~= window.home and not (page :: any)._isHome and page.options.Sidebar ~= false then
			local count = 0
			for _, section in page.sections do
				for _, card in section.cards do
					if card.options and card.options.Toggle then
						count += 1
					end
					count += #card.controls
				end
			end
			if count > 0 then
				pages += 1
				total += count
			end
		end
	end
	if total == 0 then
		return "Open Command Palette to search", 0, 0
	end
	return string.format(
		"%d %s across %d %s",
		total,
		if total == 1 then "feature" else "features",
		pages,
		if pages == 1 then "page" else "pages"
	), total, pages
end

local function setWraps(layout: UIListLayout)
	pcall(function()
		(layout :: any).Wraps = true
	end)
end

local CHANGELOG_STATUS = {
	added = { Label = "Added", Token = "UpdateAdded", Filter = "added" },
	new = { Label = "New", Token = "UpdateAdded", Filter = "added" },
	improved = { Label = "Improved", Token = "Accent", Filter = "improved" },
	changed = { Label = "Changed", Token = "Accent", Filter = "improved" },
	fixed = { Label = "Fixed", Token = "UpdateFixed", Filter = "fixed" },
	removed = { Label = "Removed", Token = "UpdateRemoved", Filter = "removed" },
}

-- Multi-layered Spotlight highlight overlay: Accent wash, outer glow bloom, 2-pass shimmer sweep, and spring beacon pill.
function Home.highlightTarget(window, target: GuiObject, opts: { BadgeText: (string | boolean)?, Color: any?, Duration: number?, Page: any? }?)
	if window.destroyed or typeof(target) ~= "Instance" or not target:IsA("GuiObject") then
		return
	end
	opts = opts or {}

	if window._activeSpotlight then
		pcall(window._activeSpotlight)
		window._activeSpotlight = nil
	end

	local body = window.body
	if not body or not body.Parent then return end

	local layer = window._spotlightLayer
	if not layer or not layer.Parent then
		layer = Factory.new("Frame", {
			Name = "SpotlightLayer",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Interactable = false,
			ZIndex = 45,
			Parent = body,
		})
		window._spotlightLayer = layer
	end

	local accentColor: Color3
	if typeof(opts.Color) == "Color3" then
		accentColor = opts.Color
	elseif type(opts.Color) == "string" and Theme.get(opts.Color) then
		accentColor = Theme.get(opts.Color)
	else
		accentColor = Theme.get("Accent")
	end

	local targetCorner = target:FindFirstChildOfClass("UICorner")
	local radius = if targetCorner then targetCorner.CornerRadius.Offset else 10
	if radius <= 0 then radius = 10 end
	local isTransparentRow = target.BackgroundTransparency >= 0.95
	local padX = if isTransparentRow then 6 else 0
	local padY = if isTransparentRow then 4 else 0

	local spotCleanup = Cleanup.new()
	local alive = true

	local outer = spotCleanup:add(Factory.new("Frame", {
		Name = "SpotlightHalo",
		BackgroundTransparency = 1,
		Interactable = false,
		ZIndex = 45,
		Parent = layer,
	}, { Factory.corner(radius + 3) }))
	local outerStroke = Factory.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 3,
		Color = accentColor,
		Transparency = 1,
		Parent = outer,
	})

	local box = spotCleanup:add(Factory.new("Frame", {
		Name = "SpotlightBox",
		BackgroundColor3 = accentColor,
		BackgroundTransparency = 1,
		Interactable = false,
		ZIndex = 46,
		Parent = layer,
	}, { Factory.corner(radius) }))
	local boxStroke = Factory.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 2,
		Color = accentColor,
		Transparency = 1,
		Parent = box,
	})

	local shimmerClip = Factory.new("Frame", {
		Name = "ShimmerClip",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Interactable = false,
		ZIndex = 47,
		Parent = box,
	}, { Factory.corner(radius) })

	local shimmerBeam = Factory.new("Frame", {
		Name = "ShimmerBeam",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(-0.5, 0.5),
		Size = UDim2.new(0.42, 0, 2.2, 0),
		Rotation = 18,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.72,
		Interactable = false,
		Visible = not Animations.reducedMotion,
		Parent = shimmerClip,
	}, {
		Factory.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.45, 0.12),
				NumberSequenceKeypoint.new(0.55, 0.12),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})

	local beacon: Frame? = nil
	local beaconScale: UIScale? = nil
	local badgeText = opts.BadgeText
	if badgeText == nil then
		badgeText = "NEW"
	end
	if type(badgeText) == "string" and badgeText ~= "" then
		beacon = spotCleanup:add(Factory.new("Frame", {
			Name = "SpotlightBeacon",
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = accentColor,
			BackgroundTransparency = 1,
			Interactable = false,
			ZIndex = 48,
			Parent = layer,
		}, {
			Factory.corner("SM"),
			Factory.padding(0, 7),
			Factory.list(4, true),
		}))
		beaconScale = Factory.new("UIScale", { Scale = if Animations.reducedMotion then 1 else 0.72, Parent = beacon })
		local onAccent = Theme.get("OnAccent") or Color3.new(1, 1, 1)
		Icons.create({ Icon = "tag-sparkle", Color = onAccent }, 11, { LayoutOrder = 1, Parent = beacon })
		Factory.text({
			Text = string.upper(badgeText),
			Typography = "Hint",
			TextSize = 10,
			FontFace = Theme.Fonts.SemiBold,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = beacon,
			Theme = { TextColor3 = onAccent },
		})
	end

	local function destroySpotlight()
		if not alive then return end
		alive = false
		if window._activeSpotlight == destroySpotlight then
			window._activeSpotlight = nil
		end
		spotCleanup:clean()
	end
	window._activeSpotlight = destroySpotlight

	local beaconLift = 0
	local function syncGeometry()
		if not alive or window.destroyed or not target:IsDescendantOf(game) then
			destroySpotlight()
			return
		end
		if opts.Page and window.current ~= opts.Page then
			destroySpotlight()
			return
		end
		local scale = math.max(window.scale or 1, 0.01)
		local rel = (target.AbsolutePosition - layer.AbsolutePosition) / scale
		local sz = target.AbsoluteSize / scale
		local x = math.round(rel.X - padX)
		local y = math.round(rel.Y - padY)
		local w = math.max(12, math.round(sz.X + padX * 2))
		local h = math.max(12, math.round(sz.Y + padY * 2))
		box.Position = UDim2.fromOffset(x, y)
		box.Size = UDim2.fromOffset(w, h)
		outer.Position = UDim2.fromOffset(x - 4, y - 4)
		outer.Size = UDim2.fromOffset(w + 8, h + 8)
		if beacon then
			local by = math.max(4, y - 10 - beaconLift)
			beacon.Position = UDim2.fromOffset(x + w - 8, by)
		end
	end

	syncGeometry()
	spotCleanup:connect(RunService.RenderStepped, syncGeometry)
	spotCleanup:connect(target.Destroying, destroySpotlight)

	local function runSweep(duration: number)
		if not alive or Animations.reducedMotion then return end
		shimmerBeam.Position = UDim2.fromScale(-0.55, 0.5)
		shimmerBeam.BackgroundTransparency = 0.68
		Animations.tween(shimmerBeam, { Position = UDim2.fromScale(1.45, 0.5) }, duration, Enum.EasingStyle.Quint)
	end

	-- Pulse 1: Ignite ring, wash, halo bloom, beacon spring, and shimmer sweep
	Animations.tween(box, { BackgroundTransparency = 0.84 }, 0.2, Enum.EasingStyle.Quint)
	Animations.tween(boxStroke, { Transparency = 0.04 }, 0.2, Enum.EasingStyle.Quint)
	Animations.tween(outerStroke, { Transparency = 0.55 }, 0.24, Enum.EasingStyle.Quint)
	if beacon and beaconScale then
		Animations.tween(beacon, { BackgroundTransparency = 0 }, 0.2, Enum.EasingStyle.Quint)
		Animations.tween(beaconScale, { Scale = 1 }, 0.34, Enum.EasingStyle.Back)
	end
	runSweep(0.76)

	local totalDuration = math.max(tonumber(opts.Duration) or 2.4, 1.2)
	task.spawn(function()
		task.wait(0.65)
		if not alive then return end
		-- Breathe down
		Animations.tween(box, { BackgroundTransparency = 0.92 }, 0.35, Enum.EasingStyle.Sine)
		Animations.tween(boxStroke, { Transparency = 0.42 }, 0.35, Enum.EasingStyle.Sine)
		Animations.tween(outerStroke, { Transparency = 0.84 }, 0.35, Enum.EasingStyle.Sine)

		task.wait(0.38)
		if not alive then return end
		-- Pulse 2 + subtle second shimmer sweep
		Animations.tween(box, { BackgroundTransparency = 0.83 }, 0.24, Enum.EasingStyle.Quint)
		Animations.tween(boxStroke, { Transparency = 0.08 }, 0.24, Enum.EasingStyle.Quint)
		Animations.tween(outerStroke, { Transparency = 0.58 }, 0.26, Enum.EasingStyle.Quint)
		runSweep(0.72)

		task.wait(math.max(0.35, totalDuration - 1.65))
		if not alive then return end
		-- Graceful fade out
		Animations.tween(box, { BackgroundTransparency = 1 }, 0.55, Enum.EasingStyle.Quad)
		Animations.tween(boxStroke, { Transparency = 1 }, 0.55, Enum.EasingStyle.Quad)
		Animations.tween(outerStroke, { Transparency = 1 }, 0.55, Enum.EasingStyle.Quad)
		if beacon and beaconScale then
			beaconLift = 6
			Animations.tween(beacon, { BackgroundTransparency = 1 }, 0.35, Enum.EasingStyle.Quad)
			Animations.tween(beaconScale, { Scale = 0.88 }, 0.35, Enum.EasingStyle.Quad)
			for _, ch in ipairs(beacon:GetChildren()) do
				if ch:IsA("TextLabel") then
					Animations.tween(ch, { TextTransparency = 1 }, 0.3, Enum.EasingStyle.Quad)
				elseif ch:IsA("ImageLabel") then
					Animations.tween(ch, { ImageTransparency = 1 }, 0.3, Enum.EasingStyle.Quad)
				end
			end
		end
		task.wait(0.58)
		destroySpotlight()
	end)
end

-- Smart navigator: resolves a Page / Section / Card / Control / Flag / Title and highlights it with Spotlight.
function Home.navigateToFeature(window, spec: any): boolean
	if window.destroyed or spec == nil then
		return false
	end
	local opts: { [string]: any } = if type(spec) == "string" then { Feature = spec } else spec
	if type(opts) ~= "table" then
		return false
	end

	if type(window._buildAll) == "function" then
		pcall(function() window:_buildAll() end)
	end

	local targetPage: any = nil
	local targetGui: GuiObject? = nil
	local parentCard: any = nil

	local function findPageOwning(inst: Instance): any
		for _, p in window.pageOrder do
			if p.scroller and inst:IsDescendantOf(p.scroller) then
				return p
			end
		end
		return nil
	end

	-- 1) Direct Target instance / component
	local direct = opts.Target
	if direct ~= nil then
		if typeof(direct) == "Instance" and direct:IsA("GuiObject") then
			targetGui = direct
			targetPage = findPageOwning(direct)
		elseif type(direct) == "table" then
			if direct.scroller and direct.id then
				targetPage = direct
				local firstSec = direct.sections and direct.sections[1]
				if firstSec then
					local firstCard = firstSec.cards and firstSec.cards[1]
					targetGui = if firstCard then firstCard.Instance else firstSec.container
				end
			elseif typeof(direct.Instance) == "Instance" and direct.Instance:IsA("GuiObject") then
				targetGui = direct.Instance
				targetPage = direct.page or (direct.section and direct.section.page) or findPageOwning(direct.Instance)
				if direct.collapsible ~= nil then
					parentCard = direct
				elseif direct.section and direct.section.cards then
					for _, c in ipairs(direct.section.cards) do
						if c.controls and table.find(c.controls, direct) then
							parentCard = c
							break
						end
					end
				end
			end
		end
	end

	-- 2) Query lookup (Page + Feature / Flag)
	if not targetPage or not targetGui then
		local pageQuery = if type(opts.Page) == "string" and opts.Page ~= "" then string.lower(opts.Page) else nil
		local featQuery = if type(opts.Feature) == "string" and opts.Feature ~= "" then string.lower(opts.Feature)
			elseif type(opts.Flag) == "string" and opts.Flag ~= "" then string.lower(opts.Flag)
			else nil

		local candidatePages = {}
		if pageQuery then
			for _, p in window.pageOrder do
				local pid = string.lower(tostring(p.id or ""))
				local ptitle = string.lower(tostring(p.options and p.options.Title or ""))
				if pid == pageQuery or ptitle == pageQuery or string.find(ptitle, pageQuery, 1, true) then
					table.insert(candidatePages, p)
				end
			end
		end
		if #candidatePages == 0 then
			for _, p in window.pageOrder do
				if p.id ~= "account" and not (p :: any)._isHome then
					table.insert(candidatePages, p)
				end
			end
		end

		local function searchInPages(pagesToScan: { any }, exactOnly: boolean): boolean
			if not featQuery then
				local p = pagesToScan[1]
				if p then
					targetPage = p
					local sec = p.sections and p.sections[1]
					if sec then
						local c = sec.cards and sec.cards[1]
						targetGui = if c then c.Instance else sec.container
					end
					return true
				end
				return false
			end
			local function matchStr(val: any): boolean
				if type(val) ~= "string" or val == "" then return false end
				local lv = string.lower(val)
				if exactOnly then
					return lv == featQuery
				end
				return string.find(lv, featQuery, 1, true) ~= nil
			end

			for _, p in ipairs(pagesToScan) do
				-- Controls first (most specific)
				for _, sec in ipairs(p.sections) do
					for _, card in ipairs(sec.cards) do
						for _, ctrl in ipairs(card.controls) do
							if matchStr(ctrl.id) or matchStr(ctrl.options and ctrl.options.Id) or matchStr(ctrl.options and ctrl.options.Title) then
								targetPage = p
								targetGui = ctrl.Instance
								parentCard = card
								return true
							end
						end
					end
				end
				-- Cards next
				for _, sec in ipairs(p.sections) do
					for _, card in ipairs(sec.cards) do
						if matchStr(card.enabledId) or matchStr(card.options and card.options.Id) or matchStr(card.options and card.options.Title) then
							targetPage = p
							targetGui = card.Instance
							parentCard = card
							return true
						end
					end
				end
				-- Sections next
				for _, sec in ipairs(p.sections) do
					if matchStr(sec.options and sec.options.Title) then
						targetPage = p
						targetGui = sec.container or sec.Instance
						return true
					end
				end
				-- Page itself
				if matchStr(p.id) or matchStr(p.options and p.options.Title) then
					targetPage = p
					local sec = p.sections and p.sections[1]
					if sec then
						local c = sec.cards and sec.cards[1]
						targetGui = if c then c.Instance else sec.container
					end
					return true
				end
			end
			return false
		end

		if not searchInPages(candidatePages, true) then
			if not searchInPages(candidatePages, false) and pageQuery then
				-- Retry across all pages if scoped page didn't contain the feature
				local allPages = {}
				for _, p in window.pageOrder do
					if p.id ~= "account" and not (p :: any)._isHome then
						table.insert(allPages, p)
					end
				end
				if not searchInPages(allPages, true) then
					searchInPages(allPages, false)
				end
			end
		end
	end

	-- 3) Navigate, switch SubTab if needed, expand if collapsed, scroll centered, and launch Spotlight highlight!
	if targetPage then
		local targetSubTab: any = nil
		if targetPage.isSubTab and targetPage.page then
			targetSubTab = targetPage
			targetPage = targetPage.page
		elseif targetGui and targetPage.subTabs then
			for _, st in ipairs(targetPage.subTabs) do
				if st.container and targetGui:IsDescendantOf(st.container) then
					targetSubTab = st
					break
				end
			end
		end
		window:SelectPage(targetPage.id)
		if targetSubTab and targetPage.SelectSubTab then
			targetPage:SelectSubTab(targetSubTab.id, true)
		end
		local didExpand = false
		if parentCard and parentCard.collapsible and type(parentCard.IsExpanded) == "function" and not parentCard:IsExpanded() then
			pcall(function() parentCard:SetExpanded(true) end)
			didExpand = true
		end
		if targetGui then
			local gui = targetGui
			local pageRef = targetPage
			task.defer(function()
				if window.destroyed then return end
				pageRef:ScrollTo(gui, true)
			end)
			if didExpand then
				task.delay(0.18, function()
					if window.destroyed or window.current ~= pageRef then return end
					pageRef:ScrollTo(gui, true)
				end)
			end
			if opts.Highlight ~= false then
				task.delay(if didExpand then 0.28 else 0.22, function()
					if window.destroyed or window.current ~= pageRef then return end
					Home.highlightTarget(window, gui, {
						Page = pageRef,
						BadgeText = if opts.BadgeText ~= nil then opts.BadgeText else "NEW",
						Color = opts.Color,
						Duration = opts.Duration,
					})
				end)
			end
		end
		Util.safeCall(opts.Callback)
		return true
	end

	if type(opts.Callback) == "function" then
		Util.safeCall(opts.Callback)
		return true
	end

	-- Fallback: open Command Palette pre-filled with the query
	local query = tostring(opts.Feature or opts.Page or opts.Flag or "")
	if query ~= "" then
		window:OpenCommandPalette(query)
		window:Notify({
			Title = "Feature Lookup",
			Content = `Searching for "{query}" in Command Palette...`,
			Kind = "info",
			Duration = 2.5,
		})
	end
	return false
end

function Home.build(window, options: Options?)
	options = options or {}
	local glass = window.options.Acrylic == true
	local pageId = options.Id or "home"

	local page = window:AddPage({
		Id = pageId,
		Title = options.Title or "Home",
		Description = options.Description or "Dashboard & quick controls",
		Icon = options.Icon or "house",
		Group = 0,
		Section = options.Section,
		SidebarSubSections = false,
		AutoSelect = options.SelectOnStart ~= false,
		Keywords = "home dashboard overview status quick actions server fps ping",
		Aliases = { "dashboard", "overview" },
	})
	if options.PageTitle and options.PageTitle ~= page.options.Title then
		page.options.Title = options.PageTitle
		if window.current == page then
			window.titleLabel.Text = options.PageTitle
		end
	end

	page.empty.Visible = false
	;(page :: any)._isHome = true
	-- Reserve low layout orders for the dashboard so user page:AddSection() calls land cleanly below it.
	page.order = 10

	local cleanup = page.cleanup
	local themeHooks = {}
	local function onTheme(fn: () -> ())
		table.insert(themeHooks, fn)
	end
	cleanup:add(Theme.onChanged(function()
		if window.destroyed then return end
		for _, fn in ipairs(themeHooks) do
			pcall(fn)
		end
	end))

	local function makeCard(parent: Instance, order: number, fixedHeight: number?): Frame
		local card = Factory.new("Frame", {
			Name = "HomeCard",
			Size = if fixedHeight then UDim2.new(1, 0, 0, fixedHeight) else UDim2.fromScale(1, 0),
			AutomaticSize = if fixedHeight then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
			BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
			LayoutOrder = order,
			Parent = parent,
			Theme = { BackgroundColor3 = "Surface" },
		}, {
			Factory.corner(Theme.get("RadiusCard")),
			if glass then Factory.rim() else Factory.stroke("Border", 0.35),
		})
		card:SetAttribute("NoWindowDrag", true)
		return card
	end

	local function makeChip(parent: Instance, order: number, iconName: any?, labelText: string, clickable: boolean?)
		local cls = if clickable then "TextButton" else "Frame"
		local props: { [string]: any } = {
			Name = "Chip",
			Size = UDim2.fromOffset(0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = if glass then 0.35 else 0.12,
			LayoutOrder = order,
			Parent = parent,
			Theme = { BackgroundColor3 = "SurfaceActive" },
		}
		if clickable then
			props.AutoButtonColor = false
			props.Text = ""
		end
		local chip = Factory.new(cls, props, {
			Factory.corner("SM"),
			Factory.padding(0, 8),
			Factory.list(5, true),
		})
		local stroke = Factory.stroke("Border", 0.45)
		stroke.Parent = chip
		local iconObj
		if iconName then
			iconObj = Icons.create({ Icon = iconName, Color = "TextSecondary" }, 12, {
				LayoutOrder = 1,
				Parent = chip,
			})
		end
		local label = Factory.text({
			Name = "Label",
			Text = labelText,
			Typography = "Badge",
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = chip,
			Theme = { TextColor3 = "TextSecondary" },
		})
		if clickable then
			Interact.press(chip, 0.96, cleanup)
		end
		return chip, label, iconObj, stroke
	end

	local viewStage = Factory.new("Frame", {
		Name = "HomeViewStage",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = page.content,
	})

	local overviewRoot = Factory.new("Frame", {
		Name = "HomeOverview",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = viewStage,
	}, { Factory.list(12) })
	;(page :: any)._revealContainer = overviewRoot

	-- Overview / Update Log segmented switcher (always enabled unless UpdateLogs == false)
	local statusCard: Frame? = nil
	local switcher: any = nil
	local updatesRoot: Frame? = nil
	local releases = {}
	local usingDefaultLogs = false
	local activeFilter = "all"
	local currentHomeView = "overview"
	local renderUpdateLogs: (boolean?) -> () = function() end
	local addUpdateLog: (any) -> () = function() end
	local clearUpdateLogs = function() end
	local selectHomeView: (string) -> () = function() end

	if options.UpdateLogs ~= false then
		local uRoot = Factory.new("Frame", {
			Name = "HomeUpdates",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Visible = false,
			Parent = viewStage,
		}, { Factory.list(12) })
		updatesRoot = uRoot

		local subOutLayer = Factory.new("CanvasGroup", {
			Name = "SubOut",
			Size = UDim2.fromScale(1, 0),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			ClipsDescendants = true,
			Visible = false,
			ZIndex = 1,
			Parent = viewStage,
		})
		local subInLayer = Factory.new("CanvasGroup", {
			Name = "SubIn",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Visible = false,
			ZIndex = 2,
			Parent = viewStage,
		})

		-- Update Log Top Header & Category Filter Card
		local logHeaderCard = makeCard(uRoot, 1)
		logHeaderCard.Name = "UpdateLogHeader"
		Factory.padding(14, 16, 14, 16).Parent = logHeaderCard
		Factory.list(10).Parent = logHeaderCard

		local topBar = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 24),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = logHeaderCard,
		}, { Factory.list(8, true) })

		local titleCluster = Factory.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = topBar,
		}, { Factory.fill(), Factory.list(8, true) })
		Icons.create({ Icon = "tag-sparkle", Color = "Accent" }, 16, { LayoutOrder = 1, Parent = titleCluster })
		Factory.text({
			Text = "What's New",
			Typography = "WindowTitle",
			TextSize = 16,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			Parent = titleCluster,
			Theme = { TextColor3 = "TextPrimary" },
		})
		local totalUpdatesBadge = Factory.new("Frame", {
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.84,
			LayoutOrder = 3,
			Parent = titleCluster,
			Theme = { BackgroundColor3 = "Accent" },
		}, { Factory.corner("SM"), Factory.padding(0, 7) })
		local totalUpdatesLabel = Factory.text({
			Text = "0 updates",
			Typography = "Badge",
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			Parent = totalUpdatesBadge,
			Theme = { TextColor3 = "Accent" },
		})

		local filterBar = Factory.new("Frame", {
			Name = "FilterPills",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = logHeaderCard,
		})
		local filterLayout = Factory.list(6, true)
		setWraps(filterLayout)
		filterLayout.Parent = filterBar

		local filterDefs = {
			{ Id = "all", Label = "All" },
			{ Id = "added", Label = "Added" },
			{ Id = "improved", Label = "Improved" },
			{ Id = "fixed", Label = "Fixed" },
			{ Id = "removed", Label = "Removed" },
		}
		local filterButtons = {}
		local function paintFilters(animate: boolean)
			local dur = if animate then Theme.Motion.Toggle else nil
			for _, fb in ipairs(filterButtons) do
				local on = fb.id == activeFilter
				Interact.recolor(fb.btn, { BackgroundColor3 = if on then "Accent" else "SurfaceActive" }, dur)
				Animations.tween(fb.btn, { BackgroundTransparency = if on then 0.84 elseif glass then 0.42 else 0.16 }, dur)
				Interact.recolor(fb.stroke, { Color = if on then "Accent" else "Border" }, dur)
				Animations.tween(fb.stroke, { Transparency = if on then 0.54 else 0.5 }, dur)
				Interact.recolor(fb.label, { TextColor3 = if on then "Accent" else "TextSecondary" }, dur)
			end
		end
		for i, def in ipairs(filterDefs) do
			local btn, lbl, _, st = makeChip(filterBar, i, nil, def.Label, true)
			table.insert(filterButtons, { id = def.Id, btn = btn, label = lbl, stroke = st })
			cleanup:connect(btn.Activated, function()
				if activeFilter ~= def.Id then
					activeFilter = def.Id
					paintFilters(true)
					renderUpdateLogs(true)
				end
			end)
		end
		paintFilters(false)

		local releasesContainer = Factory.new("Frame", {
			Name = "ReleasesContainer",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = uRoot,
		}, { Factory.list(12) })

		local updatesRenderCleanup = cleanup:add(Cleanup.new())

		local function makeFeatureJumpButton(parent: Instance, order: number, meta: { [string]: any }, defaultLabel: string, primary: boolean?, rc: any)
			local actionText = tostring(meta.ActionText or defaultLabel)
			local btn = Factory.button({
				Name = "CheckOutFeature",
				Size = UDim2.fromOffset(0, if primary then 28 else 24),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = if primary then 0 else 0.84,
				LayoutOrder = order,
				Parent = parent,
				Theme = { BackgroundColor3 = "Accent" },
			}, {
				Factory.corner("SM"),
				if primary then nil else Factory.stroke("Accent", 0.54),
				Factory.padding(0, if primary then 11 else 9),
				Factory.list(6, true),
			})
			local fgToken = if primary then "OnAccent" else "Accent"
			Icons.create({ Icon = meta.ActionIcon or "tag-sparkle", Color = fgToken }, if primary then 13 else 12, {
				LayoutOrder = 1,
				Parent = btn,
			})
			Factory.text({
				Text = actionText,
				Typography = "Badge",
				TextSize = if primary then 12 else 11,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				TextTruncate = Enum.TextTruncate.None,
				LayoutOrder = 2,
				Parent = btn,
				Theme = { TextColor3 = fgToken },
			})
			local arrow = Icons.create({ Icon = "arrow-up-right-from-square", Color = fgToken }, if primary then 12 else 11, {
				LayoutOrder = 3,
				Parent = btn,
			})
			Interact.press(btn, 0.96, rc)
			Interact.watch(btn, function(st, anim)
				local d = if anim then Interact.duration(st) else nil
				if primary then
					local bg = if st == "Press" then "AccentPress" elseif st == "Hover" then "AccentHover" else "Accent"
					Interact.recolor(btn, { BackgroundColor3 = bg }, d)
				else
					Animations.tween(btn, { BackgroundTransparency = if st == "Press" then 0.66 elseif st == "Hover" then 0.74 else 0.84 }, d)
				end
				Icons.tint(arrow, fgToken)
			end, rc)
			rc:connect(btn.Activated, function()
				Home.navigateToFeature(window, {
					Feature = meta.Feature,
					Target = meta.Target,
					Page = meta.Page,
					Flag = meta.Flag,
					BadgeText = if meta.BadgeText ~= nil then meta.BadgeText else "NEW",
					Color = meta.Color,
					Callback = meta.Callback,
				})
			end)
			return btn
		end

		local function normalizeEntry(raw: any): { [string]: any }?
			if type(raw) == "string" then
				return { Type = "added", Text = raw }
			end
			if type(raw) ~= "table" then return nil end
			local text = raw.Text or raw.Description or raw.Desc or raw.Content or raw.Title or ""
			if text == "" and not raw.Title then return nil end
			local kind = string.lower(tostring(raw.Type or raw.Kind or "added"))
			if not CHANGELOG_STATUS[kind] then
				kind = "added"
			end
			return {
				Type = kind,
				Title = if raw.Title and raw.Title ~= text then tostring(raw.Title) else nil,
				Text = tostring(text),
				Featured = raw.Featured == true,
				Feature = raw.Feature,
				Target = raw.Target,
				Page = raw.Page,
				Flag = raw.Flag,
				ActionText = raw.ActionText,
				ActionIcon = raw.ActionIcon,
				BadgeText = raw.BadgeText,
				Color = raw.Color,
				Callback = raw.Callback,
			}
		end

		local function ensureDefaultRelease(): { [string]: any }
			if #releases == 0 then
				table.insert(releases, {
					Version = options.UpdateLogVersion or (if type(options.Tier) == "string" then options.Tier else "v2.0.0"),
					Date = options.UpdateLogDate or "Current Build",
					Tag = "Latest",
					Summary = nil,
					Highlights = {},
					Entries = {},
				})
			end
			return releases[1]
		end

		local function hasJumpTarget(item: { [string]: any }): boolean
			return item.Feature ~= nil or item.Target ~= nil or item.Page ~= nil or item.Flag ~= nil or type(item.Callback) == "function"
		end

		renderUpdateLogs = function(animateCards: boolean?)
			if window.destroyed then return end
			updatesRenderCleanup:clean()
			for _, ch in ipairs(releasesContainer:GetChildren()) do
				if not ch:IsA("UIListLayout") then
					ch:Destroy()
				end
			end

			local totalCount = 0
			local shownReleases = 0

			for rIdx, rel in ipairs(releases) do
				local matchedEntries = {}
				for _, entry in ipairs(rel.Entries or {}) do
					local st = CHANGELOG_STATUS[entry.Type] or CHANGELOG_STATUS.added
					totalCount += 1
					if activeFilter == "all" or st.Filter == activeFilter then
						table.insert(matchedEntries, entry)
					end
				end

				local matchedHighlights = {}
				if activeFilter == "all" or activeFilter == "added" then
					for _, hl in ipairs(rel.Highlights or {}) do
						table.insert(matchedHighlights, hl)
					end
				end

				if #matchedEntries > 0 or #matchedHighlights > 0 then
					shownReleases += 1
					local relCard = makeCard(releasesContainer, rIdx)
					relCard.Name = "Release_" .. tostring(rIdx)
					Factory.padding(14, 16, 14, 16).Parent = relCard
					Factory.list(10).Parent = relCard

					-- Release Header
					local rHead = Factory.new("Frame", {
						Size = UDim2.new(1, 0, 0, 24),
						BackgroundTransparency = 1,
						LayoutOrder = 1,
						Parent = relCard,
					}, { Factory.list(8, true) })

					local verBadge = Factory.new("Frame", {
						Size = UDim2.fromOffset(0, 22),
						AutomaticSize = Enum.AutomaticSize.X,
						BackgroundTransparency = 0.84,
						LayoutOrder = 1,
						Parent = rHead,
						Theme = { BackgroundColor3 = "Accent" },
					}, { Factory.corner("SM"), Factory.padding(0, 8) })
					Factory.text({
						Text = tostring(rel.Version or "Update"),
						Typography = "Badge",
						TextSize = 12,
						Size = UDim2.fromScale(0, 1),
						AutomaticSize = Enum.AutomaticSize.X,
						TextTruncate = Enum.TextTruncate.None,
						Parent = verBadge,
						Theme = { TextColor3 = "Accent" },
					})

					if rel.Tag and tostring(rel.Tag) ~= "" then
						local tagBadge = Factory.new("Frame", {
							Size = UDim2.fromOffset(0, 20),
							AutomaticSize = Enum.AutomaticSize.X,
							BackgroundTransparency = 0.84,
							LayoutOrder = 2,
							Parent = rHead,
							Theme = { BackgroundColor3 = "Success" },
						}, { Factory.corner("SM"), Factory.padding(0, 7) })
						Factory.text({
							Text = tostring(rel.Tag),
							Typography = "Hint",
							TextSize = 11,
							FontFace = Theme.Fonts.SemiBold,
							Size = UDim2.fromScale(0, 1),
							AutomaticSize = Enum.AutomaticSize.X,
							TextTruncate = Enum.TextTruncate.None,
							Parent = tagBadge,
							Theme = { TextColor3 = "Success" },
						})
					end

					if rel.Date and tostring(rel.Date) ~= "" then
						Factory.text({
							Text = tostring(rel.Date),
							Typography = "Description",
							Size = UDim2.fromScale(0, 1),
							AutomaticSize = Enum.AutomaticSize.X,
							LayoutOrder = 3,
							Parent = rHead,
							Theme = { TextColor3 = "TextMuted" },
						})
					end

					Factory.new("Frame", {
						Size = UDim2.fromScale(0, 1),
						BackgroundTransparency = 1,
						LayoutOrder = 4,
						Parent = rHead,
					}, { Factory.fill() })

					Factory.text({
						Text = string.format("%d %s", #matchedEntries, if #matchedEntries == 1 then "change" else "changes"),
						Typography = "Hint",
						Size = UDim2.fromScale(0, 1),
						AutomaticSize = Enum.AutomaticSize.X,
						LayoutOrder = 5,
						Parent = rHead,
						Theme = { TextColor3 = "TextMuted" },
					})

					local orderSeq = 2
					if rel.Summary and tostring(rel.Summary) ~= "" then
						Factory.text({
							Text = tostring(rel.Summary),
							Typography = "Description",
							TextWrapped = true,
							TextTruncate = Enum.TextTruncate.None,
							Size = UDim2.fromScale(1, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							LayoutOrder = orderSeq,
							Parent = relCard,
							Theme = { TextColor3 = "TextSecondary" },
						})
						orderSeq += 1
					end

					-- Featured Spotlight Callouts
					for _, hl in ipairs(matchedHighlights) do
						local banner = Factory.new("Frame", {
							Name = "FeatureSpotlight",
							Size = UDim2.fromScale(1, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							BackgroundTransparency = 0.88,
							LayoutOrder = orderSeq,
							Parent = relCard,
							Theme = { BackgroundColor3 = "Accent" },
						}, {
							Factory.corner("MD"),
							Factory.stroke("Accent", 0.56),
							Factory.padding(12, 14, 12, 14),
							Factory.list(8),
						})
						orderSeq += 1

						local bTop = Factory.new("Frame", {
							Size = UDim2.fromScale(1, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							BackgroundTransparency = 1,
							LayoutOrder = 1,
							Parent = banner,
						}, { Factory.list(10, true, { VerticalAlignment = Enum.VerticalAlignment.Top }) })

						local bIcon = Factory.new("Frame", {
							Size = UDim2.fromOffset(30, 30),
							BackgroundTransparency = 0.8,
							LayoutOrder = 1,
							Parent = bTop,
							Theme = { BackgroundColor3 = "Accent" },
						}, { Factory.corner("SM") })
						Icons.create({ Icon = hl.Icon or "tag-sparkle", Color = "Accent" }, 16, {
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromScale(0.5, 0.5),
							Parent = bIcon,
						})

						local bText = Factory.new("Frame", {
							Size = UDim2.fromScale(0, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							BackgroundTransparency = 1,
							LayoutOrder = 2,
							Parent = bTop,
						}, { Factory.fill(), Factory.list(2) })
						Factory.text({
							Text = tostring(hl.Title or "New Feature"),
							Typography = "Feature",
							Size = UDim2.fromScale(1, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							TextWrapped = true,
							TextTruncate = Enum.TextTruncate.None,
							LayoutOrder = 1,
							Parent = bText,
							Theme = { TextColor3 = "TextPrimary" },
						})
						if hl.Description or hl.Text then
							Factory.text({
								Text = tostring(hl.Description or hl.Text),
								Typography = "Description",
								Size = UDim2.fromScale(1, 0),
								AutomaticSize = Enum.AutomaticSize.Y,
								TextWrapped = true,
								TextTruncate = Enum.TextTruncate.None,
								LayoutOrder = 2,
								Parent = bText,
								Theme = { TextColor3 = "TextSecondary" },
							})
						end

						if hasJumpTarget(hl) then
							makeFeatureJumpButton(banner, 2, hl, "Check out this new feature", true, updatesRenderCleanup)
						end
					end

					if #matchedEntries > 0 then
						Factory.new("Frame", {
							Size = UDim2.new(1, 0, 0, 1),
							BackgroundTransparency = 0.55,
							LayoutOrder = orderSeq,
							Parent = relCard,
							Theme = { BackgroundColor3 = "Border" },
						})
						orderSeq += 1

						local entriesWrap = Factory.new("Frame", {
							Name = "Entries",
							Size = UDim2.fromScale(1, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							BackgroundTransparency = 1,
							LayoutOrder = orderSeq,
							Parent = relCard,
						}, { Factory.list(8) })

						for eIdx, entry in ipairs(matchedEntries) do
							local st = CHANGELOG_STATUS[entry.Type] or CHANGELOG_STATUS.added
							local row = Factory.new("Frame", {
								Name = "Change_" .. tostring(eIdx),
								Size = UDim2.fromScale(1, 0),
								AutomaticSize = Enum.AutomaticSize.Y,
								BackgroundTransparency = 1,
								LayoutOrder = eIdx,
								Parent = entriesWrap,
							}, {
								Factory.padding(4, 0),
								Factory.list(10, true, { VerticalAlignment = Enum.VerticalAlignment.Center }),
							})

							local badge = Factory.new("Frame", {
								Size = UDim2.fromOffset(66, 20),
								BackgroundTransparency = 0.84,
								LayoutOrder = 1,
								Parent = row,
								Theme = { BackgroundColor3 = st.Token },
							}, { Factory.corner("SM") })
							Factory.text({
								Text = st.Label,
								Typography = "Hint",
								FontFace = Theme.Fonts.SemiBold,
								Size = UDim2.fromScale(1, 1),
								TextXAlignment = Enum.TextXAlignment.Center,
								TextTruncate = Enum.TextTruncate.None,
								Parent = badge,
								Theme = { TextColor3 = st.Token },
							})

							local col = Factory.new("Frame", {
								Size = UDim2.fromScale(0, 0),
								AutomaticSize = Enum.AutomaticSize.Y,
								BackgroundTransparency = 1,
								LayoutOrder = 2,
								Parent = row,
							}, { Factory.fill(), Factory.list(5) })

							if entry.Title then
								Factory.text({
									Text = entry.Title,
									Typography = "Control",
									FontFace = Theme.Fonts.SemiBold,
									Size = UDim2.fromScale(1, 0),
									AutomaticSize = Enum.AutomaticSize.Y,
									TextWrapped = true,
									TextTruncate = Enum.TextTruncate.None,
									LayoutOrder = 1,
									Parent = col,
									Theme = { TextColor3 = "TextPrimary" },
								})
							end
							Factory.text({
								Text = entry.Text,
								Typography = "Control",
								Size = UDim2.new(1, 0, 0, 20),
								AutomaticSize = Enum.AutomaticSize.Y,
								TextWrapped = true,
								TextTruncate = Enum.TextTruncate.None,
								LayoutOrder = 2,
								Parent = col,
								Theme = { TextColor3 = "UpdateText" },
							})

							if hasJumpTarget(entry) then
								local defCta = if entry.Type == "added" or entry.Type == "new" then "Check out this new feature" else "Check out this feature"
								makeFeatureJumpButton(col, 3, entry, defCta, entry.Featured == true, updatesRenderCleanup)
							end
						end
					end
				end
			end

			totalUpdatesLabel.Text = string.format("%d %s", totalCount, if totalCount == 1 then "update" else "updates")
			if shownReleases == 0 then
				local emptyCard = makeCard(releasesContainer, 1)
				Display.empty({
					Icon = "list-bulleted",
					Title = if totalCount == 0 then "No updates posted yet" else "No matching updates",
					Hint = if totalCount == 0 then "Use Home:AddUpdateLog() or Home.UpdateLogs to list new features." else "Try switching the filter back to All.",
					Height = 130,
				}).Parent = emptyCard
			elseif animateCards and not Animations.reducedMotion then
				local cards = {}
				for _, ch in ipairs(releasesContainer:GetChildren()) do
					if ch:IsA("GuiObject") and ch.Visible then
						table.insert(cards, ch)
					end
				end
				table.sort(cards, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
				for idx, cardInst in ipairs(cards) do
					local sc = Instance.new("UIScale")
					sc.Name = "_UpdateCardPop"
					sc.Scale = 0.96
					sc.Parent = cardInst
					task.delay((idx - 1) * 0.04, function()
						if sc.Parent then
							Animations.tween(sc, { Scale = 1 }, 0.30, Enum.EasingStyle.Back)
							task.delay(0.32, function()
								if sc.Parent then sc:Destroy() end
							end)
						end
					end)
				end
			end
		end

		addUpdateLog = function(item: any)
			if usingDefaultLogs then
				table.clear(releases)
				usingDefaultLogs = false
			end
			if type(item) == "table" and (type(item.Entries) == "table" or type(item.Changes) == "table" or type(item.Highlights) == "table" or item.Version ~= nil) then
				local rel = {
					Version = item.Version or item.Title or "Update",
					Date = item.Date,
					Tag = item.Tag,
					Summary = item.Summary or item.Description,
					Highlights = {},
					Entries = {},
				}
				for _, hl in ipairs(item.Highlights or {}) do
					if type(hl) == "table" then
						table.insert(rel.Highlights, hl)
					end
				end
				for _, rawEntry in ipairs(item.Entries or item.Changes or {}) do
					local norm = normalizeEntry(rawEntry)
					if norm then
						table.insert(rel.Entries, norm)
					end
				end
				table.insert(releases, rel)
			else
				local norm = normalizeEntry(item)
				if norm then
					local rel = ensureDefaultRelease()
					table.insert(rel.Entries, norm)
				end
			end
			renderUpdateLogs()
		end

		clearUpdateLogs = function()
			usingDefaultLogs = false
			table.clear(releases)
			renderUpdateLogs()
		end

		-- Seed initial UpdateLogs from options
		local rawLogs = options.UpdateLogs
		if type(rawLogs) == "function" then
			local rel = ensureDefaultRelease()
			local function addEntryWith(kind: string)
				return function(text: string, meta: { [string]: any }?)
					local entry = if type(meta) == "table" then table.clone(meta) else {}
					entry.Type = kind
					entry.Text = text
					local norm = normalizeEntry(entry)
					if norm then table.insert(rel.Entries, norm) end
				end
			end
			pcall(rawLogs, addEntryWith("added"), addEntryWith("fixed"), addEntryWith("removed"), addEntryWith("improved"))
		elseif type(rawLogs) == "table" then
			for _, item in ipairs(rawLogs) do
				addUpdateLog(item)
			end
		else
			-- Default starter changelog (auto-cleared if script calls Home:AddUpdateLog later)
			usingDefaultLogs = true
			local rel = ensureDefaultRelease()
			rel.Summary = "Latest improvements to MacUI Dashboard, Status Hub, Quick Actions, and interactive Update Logs."
			table.insert(rel.Highlights, {
				Title = "Interactive Home Dashboard",
				Description = "Live FPS & Ping sparklines, synced Status Hub, modular Quick Actions, and one-click feature spotlights.",
				ActionText = "Check out this new feature",
				Callback = function()
					selectHomeView("overview")
					task.delay(0.12, function()
						if not window.destroyed and statusCard and statusCard.Visible then
							page:ScrollTo(statusCard, true)
							task.delay(0.18, function()
								Home.highlightTarget(window, statusCard, { Page = page, BadgeText = "NEW" })
							end)
						end
					end)
				end,
			})
			local function addDef(kind: string)
				return function(text: string)
					table.insert(rel.Entries, { Type = kind, Text = text })
				end
			end
			pcall(DefaultUpdateLogs, addDef("added"), addDef("fixed"), addDef("removed"))
		end

		local viewTransitionGen = 0
		local activeSubOut: Frame? = nil
		local activeSubIn: Frame? = nil

		local function settleSubOut()
			if activeSubOut then
				local f = activeSubOut
				activeSubOut = nil
				if f.Parent == subOutLayer then
					f.Parent = viewStage
				end
				f.Position = UDim2.new()
				local isCurrent = (currentHomeView == "overview" and f == overviewRoot) or (currentHomeView == "updates" and f == uRoot)
				f.Visible = isCurrent
			end
			subOutLayer.Visible = false
		end

		local function settleSubIn()
			if activeSubIn then
				local f = activeSubIn
				activeSubIn = nil
				if f.Parent == subInLayer then
					f.Parent = viewStage
				end
				f.Position = UDim2.new()
			end
			subInLayer.Visible = false
			viewStage.ClipsDescendants = false
		end

		local function transitionHomeView(targetView: string)
			targetView = if targetView == "updates" then "updates" else "overview"
			if targetView == currentHomeView then
				return
			end
			local dir = if targetView == "updates" then 1 else -1
			local outgoing = if currentHomeView == "updates" then uRoot else overviewRoot
			local incoming = if targetView == "updates" then uRoot else overviewRoot
			currentHomeView = targetView

			settleSubOut()
			settleSubIn()
			viewTransitionGen += 1
			local gen = viewTransitionGen

			if targetView == "updates" then
				renderUpdateLogs(false)
			end

			Animations.tween(page.scroller, { CanvasPosition = Vector2.zero }, 0.22, Enum.EasingStyle.Quint)

			if Animations.reducedMotion then
				outgoing.Visible = false
				incoming.Visible = true
				return
			end

			local scale = math.max(window.scale or 1, 0.01)
			local outH = math.min(
				math.max(outgoing.AbsoluteSize.Y / scale, 80),
				math.max(page.scroller.AbsoluteWindowSize.Y / scale, 340)
			)

			viewStage.ClipsDescendants = true

			activeSubOut = outgoing
			subOutLayer.Size = UDim2.new(1, 0, 0, outH)
			subOutLayer.Position = UDim2.new()
			subOutLayer.GroupTransparency = 0
			outgoing.Parent = subOutLayer
			outgoing.Position = UDim2.new()
			outgoing.Visible = true
			subOutLayer.Visible = true
			Animations.tween(subOutLayer, { GroupTransparency = 1, Position = UDim2.fromOffset(-dir * 28, 0) }, 0.20, Enum.EasingStyle.Quint)

			activeSubIn = incoming
			subInLayer.Position = UDim2.fromOffset(dir * 28, 0)
			subInLayer.GroupTransparency = 1
			incoming.Parent = subInLayer
			incoming.Position = UDim2.new()
			incoming.Visible = true
			subInLayer.Visible = true
			Animations.tween(subInLayer, { GroupTransparency = 0, Position = UDim2.new() }, 0.34, Enum.EasingStyle.Quint)

			if targetView == "updates" then
				local cards = {}
				for _, ch in ipairs(releasesContainer:GetChildren()) do
					if ch:IsA("GuiObject") and ch.Visible then
						table.insert(cards, ch)
					end
				end
				table.sort(cards, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
				for idx, cardInst in ipairs(cards) do
					local sc = Instance.new("UIScale")
					sc.Name = "_UpdateCardPop"
					sc.Scale = 0.96
					sc.Parent = cardInst
					task.delay(0.03 + (idx - 1) * 0.045, function()
						if sc.Parent then
							Animations.tween(sc, { Scale = 1 }, 0.34, Enum.EasingStyle.Back)
							task.delay(0.36, function()
								if sc.Parent then sc:Destroy() end
							end)
						end
					end)
				end
			end

			task.delay(0.21, function()
				if viewTransitionGen == gen and not window.destroyed then
					settleSubOut()
				end
			end)
			task.delay(0.35, function()
				if viewTransitionGen == gen and not window.destroyed then
					settleSubIn()
				end
			end)
		end

		local segHolder = Factory.new("Frame", {
			Name = "HomeViewSwitcher",
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundTransparency = 1,
			LayoutOrder = 0,
			Parent = page.content,
		})
		switcher = Primitives.segmented({
			Name = "HomeSegments",
			Height = 32,
			Options = {
				{ Id = "overview", Label = "Overview", Icon = "dashboard" },
				{ Id = "updates", Label = "Update Log", Icon = "list-bulleted" },
			},
			Value = "overview",
			OnChanged = function(view)
				transitionHomeView(view)
			end,
		})
		switcher.Instance.Parent = segHolder

		selectHomeView = function(view: string)
			local targetView = if view == "updates" then "updates" else "overview"
			if switcher then
				switcher.Set(targetView, true)
			end
			transitionHomeView(targetView)
			if window.sidebar and window.sidebar.setActiveSubItem then
				window.sidebar:setActiveSubItem(page, targetView)
			end
		end

		if window.sidebar and window.sidebar.setSubItems then
			window.sidebar:setSubItems(page, {
				{
					id = "overview",
					title = "Overview",
					icon = "dashboard",
					activate = function()
						window:SelectPage(page.id)
						selectHomeView("overview")
					end,
				},
				{
					id = "updates",
					title = "Update Log",
					icon = "list-bulleted",
					activate = function()
						window:SelectPage(page.id)
						selectHomeView("updates")
					end,
				},
			})
			window.sidebar:setActiveSubItem(page, "overview")
		end

		onTheme(function()
			paintFilters(false)
			if uRoot.Visible then
				renderUpdateLogs()
			end
		end)
		renderUpdateLogs()
	end

	-- =========================================================================
	-- 1. HERO PROFILE CARD
	-- =========================================================================
	local heroHeight = if TOUCH_ONLY then 138 else 148
	local hero = makeCard(overviewRoot, 1, heroHeight)
	hero.Name = "HeroProfile"
	hero.ClipsDescendants = true

	-- Subtle right-side Accent ambient wash
	local heroGlow = Factory.new("Frame", {
		Name = "AccentGlow",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 16, 0.5, 0),
		Size = UDim2.new(0, 230, 1.35, 0),
		BackgroundTransparency = 0.9,
		Interactable = false,
		ZIndex = 1,
		Parent = hero,
		Theme = { BackgroundColor3 = "Accent" },
	}, {
		Factory.new("UIGradient", {
			Rotation = 180,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.45, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	heroGlow.Visible = true

	local lp = Players.LocalPlayer
	local userId = if lp and lp.UserId and lp.UserId > 0 then lp.UserId else nil
	local avatarBustUrl = if userId then `rbxthumb://type=AvatarBust&id={userId}&w=420&h=420` else ""

	local avatarHolder = Factory.new("Frame", {
		Name = "AvatarZone",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, 2),
		Size = UDim2.fromOffset(144, 144),
		BackgroundTransparency = 1,
		Interactable = false,
		ZIndex = 2,
		Parent = hero,
	})
	local avatarImg = Factory.new("ImageLabel", {
		Name = "AvatarBust",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = avatarBustUrl,
		ImageTransparency = if avatarBustUrl == "" then 1 else 0,
		ScaleType = Enum.ScaleType.Fit,
		Parent = avatarHolder,
	}, {
		Factory.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.36, 0),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})
	local avatarHiddenGlyph = Icons.create({ Icon = "person-circle-slash", Color = "TextMuted" }, 34, {
		Name = "HiddenAvatarGlyph",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.58, 0.52),
		TextTransparency = 1,
		Parent = avatarHolder,
	})

	local heroLeft = Factory.new("Frame", {
		Name = "IdentityStack",
		Position = UDim2.fromOffset(18, 16),
		Size = UDim2.new(1, -172, 0, 84),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = hero,
	})

	local eyebrowRow = Factory.new("Frame", {
		Name = "Eyebrow",
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		Parent = heroLeft,
	}, { Factory.list(8, true) })
	Factory.text({
		Text = string.upper(options.Welcome or "Welcome back"),
		Typography = "Hint",
		TextSize = 11,
		FontFace = Theme.Fonts.SemiBold,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = eyebrowRow,
		Theme = { TextColor3 = "TextMuted" },
	})
	local envPill = Factory.new("Frame", {
		Name = "EnvPill",
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.86,
		LayoutOrder = 2,
		Parent = eyebrowRow,
		Theme = { BackgroundColor3 = "Success" },
	}, {
		Factory.corner("XS"),
		Factory.padding(0, 6),
		Factory.list(4, true),
	})
	Factory.new("Frame", {
		Size = UDim2.fromOffset(5, 5),
		LayoutOrder = 1,
		Parent = envPill,
		Theme = { BackgroundColor3 = "Success" },
	}, { Factory.round() })
	Factory.text({
		Text = if RunService:IsStudio() then "Studio" else "Online",
		Typography = "Hint",
		TextSize = 10,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 2,
		Parent = envPill,
		Theme = { TextColor3 = "Success" },
	})

	local heroName = Factory.text({
		Name = "DisplayName",
		Position = UDim2.fromOffset(0, 19),
		Size = UDim2.new(1, 0, 0, 30),
		Text = "",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 24,
		Parent = heroLeft,
		Theme = { TextColor3 = "TextPrimary" },
	})
	local heroHandle = Factory.text({
		Name = "Username",
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "",
		Typography = "Control",
		TextSize = 13,
		Parent = heroLeft,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local chipRow = Factory.new("Frame", {
		Name = "HeroChips",
		Position = UDim2.new(0, 18, 1, -38),
		Size = UDim2.new(1, -36, 0, 24),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = hero,
	}, { Factory.list(6, true) })

	local tierValue = options.Tier
	if tierValue == nil then
		tierValue = "v2.0.0"
	end
	local tierLabel: TextLabel? = nil
	if tierValue ~= false then
		local tChip, tLabel, tIcon, tStroke = makeChip(chipRow, 1, options.TierIcon or "tag-sparkle", tostring(tierValue), false)
		tChip.BackgroundTransparency = 0.84
		Theme.bind(tChip, { BackgroundColor3 = "Accent" })
		Theme.bind(tStroke, { Color = "Accent" })
		tStroke.Transparency = 0.58
		Theme.bind(tLabel, { TextColor3 = "Accent" })
		if tIcon then Icons.tint(tIcon, "Accent") end
		tierLabel = tLabel
	end

	local expiryChip, expiryLabel = makeChip(chipRow, 2, "clock", "", false)
	expiryChip.Visible = false

	local nameChip, nameChipLabel, nameChipIcon, nameChipStroke = makeChip(chipRow, 3, "eye-slash", "Name", true)
	local avatarChip, avatarChipLabel, avatarChipIcon, avatarChipStroke = makeChip(chipRow, 4, "person-circle-slash", "Avatar", true)

	cleanup:add(Display.tooltip(window.popups, nameChip, "Toggle display name privacy"))
	cleanup:add(Display.tooltip(window.popups, avatarChip, "Toggle avatar privacy"))

	local function paintToggleChip(chip, label, icon, stroke, active: boolean, animate: boolean)
		local dur = if animate then Theme.Motion.Toggle else nil
		Interact.recolor(chip, { BackgroundColor3 = if active then "Accent" else "SurfaceActive" }, dur)
		Animations.tween(chip, { BackgroundTransparency = if active then 0.84 elseif glass then 0.35 else 0.12 }, dur)
		Interact.recolor(stroke, { Color = if active then "Accent" else "Border" }, dur)
		Animations.tween(stroke, { Transparency = if active then 0.55 else 0.45 }, dur)
		Interact.recolor(label, { TextColor3 = if active then "Accent" else "TextSecondary" }, dur)
		if icon then
			Icons.tint(icon, if active then "Accent" else "TextSecondary")
		end
	end

	local heroFirstSync = true
	cleanup:add(window:ObserveAccount(function(data)
		if window.destroyed then return end
		heroName.Text = data.displayName or "Player"
		heroHandle.Text = data.username or ""
		local hideName = data.hideName == true
		local hideAvatar = data.hideAvatar == true
		paintToggleChip(nameChip, nameChipLabel, nameChipIcon, nameChipStroke, hideName, not heroFirstSync)
		paintToggleChip(avatarChip, avatarChipLabel, avatarChipIcon, avatarChipStroke, hideAvatar, not heroFirstSync)
		local dur = if heroFirstSync then nil else Theme.Motion.Page
		local showImage = not hideAvatar and avatarBustUrl ~= ""
		Animations.tween(avatarImg, { ImageTransparency = if showImage then 0 else 1 }, dur)
		Animations.tween(avatarHiddenGlyph, { TextTransparency = if showImage then 1 else 0.35 }, dur)
		heroFirstSync = false
	end))

	cleanup:connect(nameChip.Activated, function()
		local cur = window:GetAccountPresentation()
		window:SetHideName(not (cur.hideName == true))
	end)
	cleanup:connect(avatarChip.Activated, function()
		local cur = window:GetAccountPresentation()
		window:SetHideAvatar(not (cur.hideAvatar == true))
	end)

	local function layoutHero()
		local scale = math.max(window.scale or 1, 0.01)
		local width = hero.AbsoluteSize.X / scale
		local compact = width > 0 and width < 430
		local avSize = if compact then 110 else 144
		avatarHolder.Size = UDim2.fromOffset(avSize, avSize)
		heroLeft.Size = UDim2.new(1, -(avSize + 28), 0, 84)
		heroName.TextSize = if compact then 20 else 24
	end
	cleanup:connect(hero:GetPropertyChangedSignal("AbsoluteSize"), layoutHero)
	task.defer(layoutHero)

	local function refreshExpiry()
		local exp = options.Expiry
		if type(exp) == "function" then
			local ok, res = pcall(exp)
			exp = if ok then res else nil
		end
		if type(exp) == "number" then
			local rem = exp - os.time()
			expiryLabel.Text = if rem > 0 then formatDuration(rem) .. " left" else "Expired"
		elseif exp ~= nil and tostring(exp) ~= "" then
			expiryLabel.Text = tostring(exp)
		else
			expiryLabel.Text = ""
		end
		expiryChip.Visible = expiryLabel.Text ~= ""
	end

	-- =========================================================================
	-- 2. TELEMETRY & LIVE STATS CARD (FPS & PING SPARKLINES + FIGURES)
	-- =========================================================================
	local statList = options.Stats or { "FPS", "Ping", "Players", "Session", "Memory", "ServerAge" }
	local useStatColors = options.StatColors ~= false
	local statsCard = makeCard(overviewRoot, 2)
	statsCard.Name = "TelemetryCard"
	Factory.padding(14, 16, 14, 16).Parent = statsCard
	Factory.list(12).Parent = statsCard

	local graphsFrame = Factory.new("Frame", {
		Name = "Sparklines",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = statsCard,
	})
	local graphsGrid = Factory.new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(22, 12),
		CellSize = UDim2.new(0.5, -11, 0, 78),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = graphsFrame,
	})

	local statsDivider = Factory.new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundTransparency = 0.55,
		LayoutOrder = 2,
		Parent = statsCard,
		Theme = { BackgroundColor3 = "Border" },
	})

	local figuresFrame = Factory.new("Frame", {
		Name = "Figures",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = statsCard,
	})
	local figuresGrid = Factory.new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(10, 8),
		CellSize = UDim2.new(0.25, -8, 0, 38),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = figuresFrame,
	})

	local function createSparkline(parent: Instance, order: number, title: string, baseMax: number, unit: string)
		local root = Factory.new("Frame", {
			Name = title .. "Graph",
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = parent,
		})
		Factory.text({
			Size = UDim2.new(0.35, 0, 0, 15),
			Text = title,
			Typography = "Description",
			Parent = root,
			Theme = { TextColor3 = "TextMuted" },
		})
		local summaryLabel = Factory.text({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0.68, 0, 0, 15),
			Text = "",
			Typography = "Hint",
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Right,
			RichText = true,
			Parent = root,
			Theme = { TextColor3 = "TextMuted" },
		})
		local valueLabel = Factory.text({
			Position = UDim2.fromOffset(0, 16),
			Size = UDim2.new(1, 0, 0, 26),
			Text = "\u{2026}",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 22,
			RichText = true,
			Parent = root,
			Theme = { TextColor3 = "TextPrimary" },
		})
		local chart = Factory.new("Frame", {
			Position = UDim2.fromOffset(0, 48),
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Parent = root,
		})
		Factory.new("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundTransparency = 0.5,
			Parent = chart,
			Theme = { BackgroundColor3 = "Border" },
		})
		local barsHolder = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 1, -2),
			BackgroundTransparency = 1,
			Parent = chart,
		}, {
			Factory.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 1),
			}),
		})

		local bars = {}
		local history = {}
		local lastVal: number? = nil
		local lastMin: number? = nil
		local lastAvg: number? = nil
		local lastMax: number? = nil
		local lastColorFn: (() -> Color3)? = nil

		for i = 1, SPARKLINE_BARS do
			bars[i] = Factory.new("Frame", {
				Size = UDim2.new(1 / SPARKLINE_BARS, -1, 0, 0),
				BackgroundTransparency = 1,
				LayoutOrder = i,
				Parent = barsHolder,
				Theme = { BackgroundColor3 = "Accent" },
			}, { Factory.corner(1) })
		end

		local function renderRichText()
			local mutedHex = Theme.get("TextMuted"):ToHex()
			local primaryHex = Theme.get("TextPrimary"):ToHex()
			if lastVal ~= nil then
				valueLabel.Text = string.format('%d<font size="12" color="#%s"> %s</font>', lastVal, mutedHex, escapeRich(unit))
			end
			if lastMin ~= nil and lastAvg ~= nil and lastMax ~= nil then
				summaryLabel.Text = string.format(
					'min <font color="#%s">%d</font>  avg <font color="#%s">%d</font>  max <font color="#%s">%d</font>',
					primaryHex, lastMin, primaryHex, lastAvg, primaryHex, lastMax
				)
			end
			if lastColorFn then
				local col = lastColorFn()
				for _, bar in ipairs(bars) do
					bar.BackgroundColor3 = col
				end
			end
		end
		onTheme(renderRichText)

		local function push(sample: number, colorFn: () -> Color3)
			sample = math.max(0, math.floor(sample + 0.5))
			lastVal = sample
			lastColorFn = colorFn
			table.insert(history, sample)
			if #history > SPARKLINE_BARS then
				table.remove(history, 1)
			end
			local scaleMax = baseMax
			local mn = math.huge
			local mx = 0
			local sum = 0
			for _, v in ipairs(history) do
				if v > scaleMax then scaleMax = v end
				if v < mn then mn = v end
				if v > mx then mx = v end
				sum += v
			end
			lastMin = mn
			lastAvg = math.floor(sum / #history + 0.5)
			lastMax = mx
			renderRichText()

			local barColor = colorFn()
			local offset = SPARKLINE_BARS - #history
			for i, bar in ipairs(bars) do
				local v = history[i - offset]
				local age = SPARKLINE_BARS - i
				Animations.tween(bar, {
					Size = UDim2.new(1 / SPARKLINE_BARS, -1, if v then math.clamp(v / scaleMax, 0.06, 1) else 0, 0),
					BackgroundColor3 = barColor,
					BackgroundTransparency = if v then (if age == 0 then 0 else 0.42 + 0.4 * age / SPARKLINE_BARS) else 1,
				}, 0.28, Enum.EasingStyle.Quint)
			end
		end

		return valueLabel, push
	end

	local function createFigure(parent: Instance, order: number, labelText: string): TextLabel
		local cell = Factory.new("Frame", {
			Name = labelText,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = parent,
		})
		local val = Factory.text({
			Name = "Value",
			Size = UDim2.new(1, -4, 0, 20),
			Text = "\u{2026}",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 15,
			Parent = cell,
			Theme = { TextColor3 = "TextPrimary" },
		})
		Factory.text({
			Name = "Caption",
			Position = UDim2.fromOffset(0, 21),
			Size = UDim2.new(1, -4, 0, 15),
			Text = labelText,
			Typography = "Description",
			Parent = cell,
			Theme = { TextColor3 = "TextMuted" },
		})
		return val
	end

	local statLabels: { [string]: TextLabel } = {}
	local statPushers: { [string]: (number, () -> Color3) -> () } = {}
	local graphCount = 0
	local figureCount = 0

	for i, statKey in ipairs(statList) do
		local def = STAT_DEFS[statKey]
		if def and not statLabels[statKey] then
			if statKey == "FPS" or statKey == "Ping" then
				graphCount += 1
				statLabels[statKey], statPushers[statKey] = createSparkline(graphsFrame, i, def.Label, def.BaseMax or 60, def.Unit or "")
			else
				figureCount += 1
				statLabels[statKey] = createFigure(figuresFrame, i, def.Label)
			end
		end
	end

	graphsFrame.Visible = graphCount > 0
	figuresFrame.Visible = figureCount > 0
	statsDivider.Visible = graphCount > 0 and figureCount > 0
	statsCard.Visible = graphCount > 0 or figureCount > 0

	local function layoutStats()
		local scale = math.max(window.scale or 1, 0.01)
		local width = math.floor(graphsFrame.AbsoluteSize.X / scale)
		if width <= 0 then
			width = math.floor(statsCard.AbsoluteSize.X / scale) - 32
		end
		if width <= 0 then return end
		if graphCount >= 2 and width >= 430 then
			local gap = 22
			local cellW = math.max(1, math.floor((width - gap) / 2))
			graphsGrid.CellPadding = UDim2.fromOffset(gap, 12)
			graphsGrid.CellSize = UDim2.fromOffset(cellW, 78)
		else
			graphsGrid.CellPadding = UDim2.fromOffset(0, 12)
			graphsGrid.CellSize = UDim2.fromOffset(width, 78)
		end
		if figureCount > 0 then
			local figW = math.floor(figuresFrame.AbsoluteSize.X / scale)
			if figW <= 0 then figW = width end
			local maxCols = if figW >= 460 then 4 else 2
			local cols = math.clamp(figureCount, 1, maxCols)
			local gap = 10
			local cellW = math.max(1, math.floor((figW - gap * (cols - 1)) / cols))
			figuresGrid.CellPadding = UDim2.fromOffset(gap, 8)
			figuresGrid.CellSize = UDim2.fromOffset(cellW, 38)
		end
	end
	cleanup:connect(statsCard:GetPropertyChangedSignal("AbsoluteSize"), layoutStats)
	cleanup:connect(graphsFrame:GetPropertyChangedSignal("AbsoluteSize"), layoutStats)
	task.defer(layoutStats)

	if statLabels.Executor then
		statLabels.Executor.Text = detectExecutor()
	end
	if statLabels.Game then
		statLabels.Game.Text = "Loading..."
		task.spawn(function()
			local info = getProductInfo()
			if not window.destroyed and statLabels.Game then
				statLabels.Game.Text = if info and info.Name then info.Name elseif RunService:IsStudio() then "Studio" else "Unknown"
			end
		end)
	end
	if statLabels.Region then
		statLabels.Region.Text = "Unavailable"
	end
	if statLabels.Execs then
		local execs = bumpExecutionCount(options.StatsFolder)
		statLabels.Execs.Text = if execs then tostring(execs) else "\u{2014}"
	end
	if statLabels.Friends then
		local friendCache = {}
		local function refreshFriends()
			if window.destroyed or not lp then return end
			local count = 0
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= lp then
					local cached = friendCache[other.UserId]
					if cached == nil then
						local ok, isFriend = pcall(function()
							return lp:IsFriendsWith(other.UserId)
						end)
						cached = ok and isFriend == true
						friendCache[other.UserId] = cached
					end
					if cached then
						count += 1
					end
				end
			end
			if not window.destroyed and statLabels.Friends then
				statLabels.Friends.Text = tostring(count)
			end
		end
		task.spawn(refreshFriends)
		cleanup:connect(Players.PlayerAdded, function() task.spawn(refreshFriends) end)
		cleanup:connect(Players.PlayerRemoving, function() task.defer(refreshFriends) end)
	end

	local sessionStart = os.clock()
	local frameCount = 0
	local lastFpsSampleAt = os.clock()
	local fpsPrimed = false
	local smoothedFps = 60
	cleanup:connect(RunService.RenderStepped, function(dt)
		frameCount += 1
		if dt > 0 and dt < 1 then
			smoothedFps = smoothedFps * 0.85 + (1 / dt) * 0.15
		end
	end)

	local function resetFpsWindow()
		frameCount = 0
		lastFpsSampleAt = os.clock()
		fpsPrimed = false
	end

	local function refreshStats(isInitial: boolean?)
		local now = os.clock()
		if statPushers.FPS then
			local elapsed = now - lastFpsSampleAt
			local fpsVal: number? = nil
			if isInitial then
				fpsVal = math.clamp(math.floor(smoothedFps + 0.5), 1, 999)
				frameCount = 0
				lastFpsSampleAt = now
				fpsPrimed = true
			elseif fpsPrimed and elapsed >= 0.45 and frameCount > 0 then
				fpsVal = math.floor(frameCount / elapsed + 0.5)
				frameCount = 0
				lastFpsSampleAt = now
			else
				frameCount = 0
				lastFpsSampleAt = now
				fpsPrimed = true
			end
			if fpsVal then
				local val = fpsVal
				statPushers.FPS(val, function()
					return if useStatColors then healthColor(val, 50, 30) else Theme.get("Accent")
				end)
			end
		end
		if statPushers.Ping then
			local ok, ping = pcall(function()
				return if lp then math.floor(lp:GetNetworkPing() * 1000) else 0
			end)
			local pingMs = if ok and type(ping) == "number" then math.max(0, ping) else 0
			statPushers.Ping(pingMs, function()
				return if useStatColors then healthColor(pingMs, 90, 180, true) else Theme.get("Accent")
			end)
		end
		if statLabels.Players then
			statLabels.Players.Text = `{#Players:GetPlayers()}/{Players.MaxPlayers}`
		end
		local sessionLabel = statLabels.Session or statLabels.Uptime
		if sessionLabel then
			sessionLabel.Text = formatDuration(now - sessionStart)
		end
		if statLabels.Time then
			statLabels.Time.Text = os.date(options.TimeFormat or "%H:%M")
		end
		if statLabels.ServerAge then
			statLabels.ServerAge.Text = formatDuration(workspace.DistributedGameTime)
		end
		if statLabels.Memory then
			local ok, mb = pcall(function()
				return StatsService:GetTotalMemoryUsageMb()
			end)
			if ok and type(mb) == "number" then
				statLabels.Memory.Text = string.format("%d MB", math.floor(mb + 0.5))
				local memColor = if useStatColors then healthColor(mb, 1500, 3000, true) else Theme.get("TextPrimary")
				Animations.tween(statLabels.Memory, { TextColor3 = memColor }, 0.25)
			else
				statLabels.Memory.Text = "\u{2014}"
			end
		end
	end

	-- =========================================================================
	-- 2B. PINNED FAVORITES (STARRED CARDS FROM ANY PAGE)
	-- =========================================================================
	do
		local pinCard = makeCard(overviewRoot, 3)
		pinCard.Name = "PinnedFavorites"
		pinCard.Visible = false
		Factory.padding(14, 16, 14, 16).Parent = pinCard
		Factory.list(10).Parent = pinCard

		local pHead = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = pinCard,
		}, { Factory.list(7, true) })
		Icons.create({ Icon = "star", Color = "Accent" }, 13, { LayoutOrder = 1, Parent = pHead })
		Factory.text({
			Text = "PINNED FAVORITES",
			Typography = "SectionHeader",
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			Parent = pHead,
			Theme = { TextColor3 = "TextSecondary" },
		})
		local pCountPill = Factory.new("Frame", {
			Size = UDim2.fromOffset(0, 18),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.84,
			LayoutOrder = 3,
			Parent = pHead,
			Theme = { BackgroundColor3 = "Accent" },
		}, { Factory.corner("SM"), Factory.padding(0, 6) })
		local pCountLbl = Factory.text({
			Text = "0",
			Typography = "Hint",
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			Parent = pCountPill,
			Theme = { TextColor3 = "Accent" },
		})

		local pWrap = Factory.new("Frame", {
			Name = "PinnedList",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = pinCard,
		})
		local pGrid = Factory.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(8, 8),
			CellSize = UDim2.fromOffset(180, 46),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = pWrap,
		})

		local function layoutPinned()
			local scale = math.max(window.scale or 1, 0.01)
			local w = math.floor(pWrap.AbsoluteSize.X / scale)
			if w <= 0 then w = math.floor(pinCard.AbsoluteSize.X / scale) - 32 end
			if w <= 0 then return end
			local cols = if w >= 520 then 3 elseif w >= 320 then 2 else 1
			local gap = 8
			local cellW = math.max(120, math.floor((w - gap * (cols - 1)) / cols))
			pGrid.CellSize = UDim2.fromOffset(cellW, 46)
		end
		cleanup:connect(pWrap:GetPropertyChangedSignal("AbsoluteSize"), layoutPinned)

		local pinnedTiles = {}
		local function renderPinned()
			for _, t in ipairs(pinnedTiles) do
				if t and t.Parent then t:Destroy() end
			end
			table.clear(pinnedTiles)
			local list = if window.GetPinnedFeatures then window:GetPinnedFeatures() else {}
			pinCard.Visible = #list > 0
			pCountLbl.Text = tostring(#list)
			if #list == 0 then return end

			for idx, cardRef in ipairs(list) do
				local isToggle = cardRef.enabledId ~= nil
				local isOn = isToggle and (cardRef:GetEnabled() == true)
				local tile = Factory.button({
					Name = "Pin_" .. tostring(idx),
					BackgroundTransparency = if isOn then 0.84 elseif glass then 0.32 else 0.08,
					LayoutOrder = idx,
					Parent = pWrap,
					Theme = { BackgroundColor3 = if isOn then "Accent" else "SurfaceActive" },
				}, {
					Factory.corner("MD"),
					Factory.stroke(if isOn then "Accent" else "Border", if isOn then 0.45 else 0.5),
					Factory.padding(0, 10),
					Factory.list(8, true),
				})
				Interact.press(tile, 0.97)

				if isToggle then
					Factory.new("Frame", {
						Size = UDim2.fromOffset(7, 7),
						LayoutOrder = 1,
						Parent = tile,
						Theme = { BackgroundColor3 = if isOn then "Success" else "TextMuted" },
					}, { Factory.round() })
				else
					Icons.create({ Icon = cardRef.options.Icon or "star", Color = "Accent" }, 13, { LayoutOrder = 1, Parent = tile })
				end

				local textCol = Factory.new("Frame", {
					Size = UDim2.fromScale(0, 1),
					BackgroundTransparency = 1,
					LayoutOrder = 2,
					Parent = tile,
				}, { Factory.fill(), Factory.list(1, false, { VerticalAlignment = Enum.VerticalAlignment.Center }) })
				Factory.text({
					Text = cardRef.options.Title or "Feature",
					Typography = "Section",
					FontFace = Theme.Fonts.SemiBold,
					TextSize = 12,
					Size = UDim2.new(1, 0, 0, 15),
					LayoutOrder = 1,
					Parent = textCol,
					Theme = { TextColor3 = if isOn then "Accent" else "TextPrimary" },
				})
				Factory.text({
					Text = (cardRef.section and cardRef.section.page and cardRef.section.page.options and cardRef.section.page.options.Title) or "Feature",
					Typography = "Hint",
					TextSize = 10,
					Size = UDim2.new(1, 0, 0, 13),
					LayoutOrder = 2,
					Parent = textCol,
					Theme = { TextColor3 = "TextMuted" },
				})

				local jumpBtn = Factory.button({
					Size = UDim2.fromOffset(22, 22),
					BackgroundTransparency = 0.65,
					LayoutOrder = 3,
					Parent = tile,
					Theme = { BackgroundColor3 = "Background" },
				}, { Factory.corner("XS") })
				Icons.create({ Icon = "arrow-up-right-from-square", Color = "TextSecondary" }, 11, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Parent = jumpBtn,
				})
				jumpBtn.Activated:Connect(function()
					Sound.play("click")
					Home.navigateToFeature(window, { Target = cardRef })
				end)

				tile.Activated:Connect(function()
					if isToggle then
						local nextOn = not (cardRef:GetEnabled() == true)
						Sound.play(if nextOn then "toggleOn" else "toggleOff")
						cardRef:SetEnabled(nextOn)
						renderPinned()
					else
						Sound.play("click")
						Home.navigateToFeature(window, { Target = cardRef })
					end
				end)

				table.insert(pinnedTiles, tile)
			end
			task.defer(layoutPinned)
		end

		if window.OnPinnedChanged then
			cleanup:add(window:OnPinnedChanged(renderPinned))
		end
		cleanup:add(window.ctx.store:observeAny(function()
			if pinCard.Visible then renderPinned() end
		end))
		renderPinned()
	end

	-- =========================================================================
	-- 3. LIVE STATUS HUB (CUSTOM STATUSES + AUTO-DETECTED ACTIVE FEATURES)
	-- =========================================================================
	local localStatuses = {}
	local localStatusById = {}
	local localStatusAuto = 0
	local renderStatusHub = function() end

	if options.ShowStatus ~= false then
		local card = makeCard(overviewRoot, 4)
		card.Name = "LiveStatusHub"
		statusCard = card
		Factory.padding(14, 16, 14, 16).Parent = card
		Factory.list(10).Parent = card

		local headRow = Factory.new("Frame", {
			Name = "Header",
			Size = UDim2.new(1, 0, 0, 24),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = card,
		}, { Factory.list(8, true) })

		local headLeft = Factory.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = headRow,
		}, { Factory.fill(), Factory.list(8, true) })

		local liveDot = Factory.new("Frame", {
			Name = "StatusDot",
			Size = UDim2.fromOffset(8, 8),
			LayoutOrder = 1,
			Parent = headLeft,
			Theme = { BackgroundColor3 = "TextMuted" },
		}, { Factory.round() })

		Factory.text({
			Text = "LIVE STATUS",
			Typography = "SectionHeader",
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			Parent = headLeft,
			Theme = { TextColor3 = "TextSecondary" },
		})

		local statePill = Factory.new("Frame", {
			Name = "ActiveBadge",
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.2,
			LayoutOrder = 3,
			Parent = headLeft,
			Theme = { BackgroundColor3 = "SurfaceActive" },
		}, { Factory.corner("SM"), Factory.padding(0, 7) })
		local statePillLabel = Factory.text({
			Text = "Idle",
			Typography = "Badge",
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			Parent = statePill,
			Theme = { TextColor3 = "TextSecondary" },
		})

		local stopAllBtn = Factory.button({
			Name = "StopAll",
			Size = UDim2.fromOffset(0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.84,
			Visible = false,
			LayoutOrder = 2,
			Parent = headRow,
			Theme = { BackgroundColor3 = "Danger" },
		}, {
			Factory.corner("SM"),
			Factory.stroke("Danger", 0.58),
			Factory.padding(0, 9),
			Factory.list(5, true),
		})
		Icons.create({ Icon = "stop-small", Color = "Danger" }, 12, { LayoutOrder = 1, Parent = stopAllBtn })
		Factory.text({
			Text = "Stop All",
			Typography = "Badge",
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = stopAllBtn,
			Theme = { TextColor3 = "Danger" },
		})
		Interact.press(stopAllBtn, 0.95, cleanup)
		cleanup:connect(stopAllBtn.Activated, function()
			if options.ConfirmStopAll then
				window:Confirm({
					Title = "Stop All Active Features?",
					Content = "This will turn off every currently enabled toggle across all pages.",
					ConfirmText = "Stop All",
					CancelText = "Cancel",
					Destructive = true,
					WindowLocal = true,
					OnConfirm = function()
						Home.stopAllFeatures(window)
					end,
				})
			else
				Home.stopAllFeatures(window)
			end
		end)

		local customGridFrame = Factory.new("Frame", {
			Name = "CustomStatuses",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Visible = false,
			LayoutOrder = 2,
			Parent = card,
		})
		local customGridLayout = Factory.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(8, 8),
			CellSize = UDim2.new(0.5, -4, 0, 38),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = customGridFrame,
		})

		local statusMidRule = Factory.new("Frame", {
			Name = "Divider",
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundTransparency = 0.55,
			Visible = false,
			LayoutOrder = 3,
			Parent = card,
			Theme = { BackgroundColor3 = "Border" },
		})

		local activeWrap = Factory.new("Frame", {
			Name = "ActiveFeatures",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 4,
			Parent = card,
		})
		local activeLayout = Factory.list(6, true)
		setWraps(activeLayout)
		activeLayout.Parent = activeWrap

		local activeEmpty = Factory.new("Frame", {
			Name = "NoActiveFeatures",
			Size = UDim2.new(1, 0, 0, 24),
			BackgroundTransparency = 1,
			LayoutOrder = 5,
			Parent = card,
		}, { Factory.list(8, true) })
		Factory.text({
			Text = "No active features running right now",
			Typography = "Description",
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 1,
			Parent = activeEmpty,
			Theme = { TextColor3 = "TextMuted" },
		}, { Factory.fill() })
		local quickBrowse = Factory.button({
			Name = "BrowseLink",
			Size = UDim2.fromOffset(0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = activeEmpty,
		}, { Factory.list(4, true) })
		Icons.create({ Icon = "magnifying-glass", Color = "Accent" }, 12, { LayoutOrder = 1, Parent = quickBrowse })
		Factory.text({
			Text = "Browse",
			Typography = "Badge",
			TextSize = 12,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = quickBrowse,
			Theme = { TextColor3 = "Accent" },
		})
		Interact.press(quickBrowse, 0.96, cleanup)
		cleanup:connect(quickBrowse.Activated, function()
			window:OpenCommandPalette()
		end)

		local statusRowsCleanup = cleanup:add(Cleanup.new())
		local activeChipsCleanup = cleanup:add(Cleanup.new())

		local function layoutStatusGrid()
			local scale = math.max(window.scale or 1, 0.01)
			local width = math.floor(customGridFrame.AbsoluteSize.X / scale)
			if width <= 0 then
				width = math.floor(card.AbsoluteSize.X / scale) - 32
			end
			if width <= 0 then return end
			local gap = 8
			local cols = if width >= 430 then 2 else 1
			local cellW = math.max(1, math.floor((width - gap * (cols - 1)) / cols))
			customGridLayout.CellPadding = UDim2.fromOffset(gap, gap)
			customGridLayout.CellSize = UDim2.fromOffset(cellW, 38)
		end
		cleanup:connect(card:GetPropertyChangedSignal("AbsoluteSize"), layoutStatusGrid)
		cleanup:connect(customGridFrame:GetPropertyChangedSignal("AbsoluteSize"), layoutStatusGrid)
		task.defer(layoutStatusGrid)

		local function gatherUnifiedStatuses()
			local merged = {}
			local seen = {}
			if window.island and type(window.island.getStatuses) == "function" then
				for _, entry in ipairs(window.island:getStatuses()) do
					if entry.alive and entry.visible ~= false and entry.pinToHome ~= false then
						seen[entry.id] = true
						table.insert(merged, entry)
					end
				end
			end
			for _, entry in ipairs(localStatuses) do
				if entry.alive and entry.visible ~= false and not seen[entry.id] then
					seen[entry.id] = true
					table.insert(merged, entry)
				end
			end
			return merged
		end

		local renderPending = false
		local function doRenderStatusHub()
			renderPending = false
			if window.destroyed then return end

			statusRowsCleanup:clean()
			for _, child in ipairs(customGridFrame:GetChildren()) do
				if not child:IsA("UIGridLayout") then
					child:Destroy()
				end
			end
			local unified = gatherUnifiedStatuses()
			customGridFrame.Visible = #unified > 0
			for i, entry in ipairs(unified) do
				local toneColor = resolveKindColor(entry.kind, entry.color)
				local isNeutral = string.lower(tostring(entry.kind or "neutral")) == "neutral" and entry.color == nil
				local tile = Factory.new("Frame", {
					Name = "Status_" .. tostring(entry.id),
					BackgroundTransparency = if glass then 0.5 else 0.14,
					LayoutOrder = i,
					Parent = customGridFrame,
					Theme = { BackgroundColor3 = "SurfaceHover" },
				}, {
					Factory.corner("MD"),
					Factory.stroke("Border", 0.62),
					Factory.padding(0, 10),
					Factory.list(8, true),
				})
				Factory.new("Frame", {
					Size = UDim2.fromOffset(7, 7),
					BackgroundColor3 = toneColor,
					LayoutOrder = 1,
					Parent = tile,
				}, { Factory.round() })
				Factory.text({
					Text = tostring(entry.title or entry.id),
					Typography = "Description",
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
					Parent = tile,
					Theme = { TextColor3 = "TextSecondary" },
				}, { Factory.fill() })
				local valText = tostring(entry.value or "")
				if valText ~= "" then
					local valPill = Factory.new("Frame", {
						Size = UDim2.fromOffset(0, 20),
						AutomaticSize = Enum.AutomaticSize.X,
						BackgroundColor3 = if isNeutral then Theme.get("SurfaceActive") else toneColor,
						BackgroundTransparency = if isNeutral then 0.15 else 0.84,
						LayoutOrder = 3,
						Parent = tile,
					}, { Factory.corner("SM"), Factory.padding(0, 7) })
					Factory.text({
						Text = valText,
						Typography = "Badge",
						TextSize = 11,
						Size = UDim2.fromScale(0, 1),
						AutomaticSize = Enum.AutomaticSize.X,
						TextTruncate = Enum.TextTruncate.None,
						TextColor3 = if isNeutral then Theme.get("TextPrimary") else toneColor,
						Parent = valPill,
					})
				end
			end

			activeChipsCleanup:clean()
			for _, child in ipairs(activeWrap:GetChildren()) do
				if not child:IsA("UIListLayout") then
					child:Destroy()
				end
			end
			local activeList = Home.collectActiveFeatures(window)
			local activeCount = #activeList
			activeWrap.Visible = activeCount > 0
			activeEmpty.Visible = activeCount == 0
			statusMidRule.Visible = #unified > 0
			stopAllBtn.Visible = activeCount > 0

			local hasAnything = activeCount > 0 or #unified > 0
			Theme.bind(liveDot, { BackgroundColor3 = if activeCount > 0 then "Success" elseif hasAnything then "Accent" else "TextMuted" })
			if activeCount > 0 then
				Theme.bind(statePill, { BackgroundColor3 = "Success" })
				statePill.BackgroundTransparency = 0.84
				Theme.bind(statePillLabel, { TextColor3 = "Success" })
				statePillLabel.Text = `{activeCount} Active`
			elseif #unified > 0 then
				Theme.bind(statePill, { BackgroundColor3 = "Accent" })
				statePill.BackgroundTransparency = 0.84
				Theme.bind(statePillLabel, { TextColor3 = "Accent" })
				statePillLabel.Text = `{#unified} Tracked`
			else
				Theme.bind(statePill, { BackgroundColor3 = "SurfaceActive" })
				statePill.BackgroundTransparency = 0.2
				Theme.bind(statePillLabel, { TextColor3 = "TextSecondary" })
				statePillLabel.Text = "Idle"
			end

			for i, item in ipairs(activeList) do
				local pill = Factory.button({
					Name = "ActiveFeature_" .. tostring(i),
					Size = UDim2.fromOffset(0, 26),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 0.86,
					LayoutOrder = i,
					Parent = activeWrap,
					Theme = { BackgroundColor3 = "Accent" },
				}, {
					Factory.corner("SM"),
					Factory.padding(0, 8),
					Factory.list(6, true),
				})
				local stroke = Factory.stroke("Accent", 0.62)
				stroke.Parent = pill
				Factory.new("Frame", {
					Size = UDim2.fromOffset(6, 6),
					LayoutOrder = 1,
					Parent = pill,
					Theme = { BackgroundColor3 = "Success" },
				}, { Factory.round() })
				Factory.text({
					Text = item.Title,
					Typography = "Badge",
					TextSize = 12,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					TextTruncate = Enum.TextTruncate.None,
					LayoutOrder = 2,
					Parent = pill,
					Theme = { TextColor3 = "TextPrimary" },
				})
				local chev = Icons.create({ Icon = "chevron-small-right", Color = "TextMuted" }, 12, {
					LayoutOrder = 3,
					Parent = pill,
				})
				Interact.press(pill, 0.96, activeChipsCleanup)
				Interact.watch(pill, function(st, anim)
					local d = if anim then Interact.duration(st) else nil
					Animations.tween(pill, { BackgroundTransparency = if st == "Hover" then 0.76 elseif st == "Press" then 0.68 else 0.86 }, d)
					Icons.tint(chev, if st == "Idle" then "TextMuted" else "Accent")
				end, activeChipsCleanup)
				activeChipsCleanup:connect(pill.Activated, function()
					if item.Target then
						Home.navigateToFeature(window, { Target = item.Target, BadgeText = "ACTIVE" })
					else
						pcall(item.Focus)
					end
				end)
				if item.Path then
					activeChipsCleanup:add(Display.tooltip(window.popups, pill, `Jump to {item.Path}`))
				end
			end
		end

		renderStatusHub = function()
			if renderPending or window.destroyed then return end
			renderPending = true
			task.defer(doRenderStatusHub)
		end

		onTheme(renderStatusHub)
		if window.ctx and window.ctx.store and type(window.ctx.store.observeAny) == "function" then
			cleanup:add(window.ctx.store:observeAny(function(flagId)
				if flagId ~= "AutoCensorUser" and flagId ~= "HideName" and flagId ~= "HideAvatar" then
					renderStatusHub()
				end
			end))
		end
		if window.island and type(window.island.onStatusesChanged) == "function" then
			cleanup:add(window.island:onStatusesChanged(renderStatusHub))
		end
	end

	local function addHomeStatus(opts: StatusOptions | string)
		local cfg: StatusOptions = if type(opts) == "string" then { Title = opts } else (opts or {})
		if cfg.SyncIsland ~= false and window.island then
			local islandOpts = table.clone(cfg)
			islandOpts.PinToHome = true
			return window.island:addStatus(islandOpts)
		end
		local id = cfg.Id
		if not id or id == "" then
			localStatusAuto += 1
			id = `home-status-{localStatusAuto}`
		end
		local existing = localStatusById[id]
		if existing then
			existing:SetTitle(cfg.Title or cfg.Name or cfg.Label or existing.title)
			existing:SetValue(cfg.Value or cfg.Text or cfg.Content or existing.value, cfg.Color or cfg.Kind)
			return existing
		end
		local entry = {
			id = id,
			title = tostring(cfg.Title or cfg.Name or cfg.Label or id),
			value = tostring(cfg.Value or cfg.Text or cfg.Content or ""),
			kind = cfg.Kind or "Neutral",
			color = cfg.Color,
			visible = cfg.Visible ~= false,
			alive = true,
		}
		function entry:SetValue(val: any, kindOrColor: any?)
			if not self.alive then return end
			self.value = tostring(if val ~= nil then val else "")
			if typeof(kindOrColor) == "Color3" then
				self.color = kindOrColor
			elseif type(kindOrColor) == "string" and kindOrColor ~= "" then
				self.kind = kindOrColor
				self.color = nil
			end
			renderStatusHub()
		end
		entry.Set = entry.SetValue
		function entry:SetTitle(title: string)
			if not self.alive then return end
			self.title = tostring(title or "")
			renderStatusHub()
		end
		entry.SetName = entry.SetTitle
		function entry:SetKind(kind: string)
			if not self.alive then return end
			self.kind = kind or "Neutral"
			self.color = nil
			renderStatusHub()
		end
		function entry:SetColor(color: Color3?)
			if not self.alive then return end
			self.color = color
			renderStatusHub()
		end
		function entry:SetVisible(visible: boolean)
			if not self.alive then return end
			self.visible = visible == true
			renderStatusHub()
		end
		function entry:GetValue(): string
			return self.value
		end
		function entry:GetTitle(): string
			return self.title
		end
		function entry:Remove()
			if not self.alive then return end
			self.alive = false
			localStatusById[self.id] = nil
			local idx = table.find(localStatuses, self)
			if idx then table.remove(localStatuses, idx) end
			renderStatusHub()
		end
		entry.Destroy = entry.Remove

		table.insert(localStatuses, entry)
		localStatusById[id] = entry

		if type(cfg.Update) == "function" then
			local rate = math.max(tonumber(cfg.UpdateRate) or 1, 0.1)
			local fn = cfg.Update
			task.spawn(function()
				while entry.alive and not window.destroyed do
					local ok, val, extra = pcall(fn)
					if ok and val ~= nil then
						entry:SetValue(val, extra)
					end
					task.wait(rate)
				end
			end)
		end

		renderStatusHub()
		return entry
	end

	local function setHomeStatus(id: string, value: any, kindOrColor: any?)
		if localStatusById[id] then
			localStatusById[id]:SetValue(value, kindOrColor)
			return localStatusById[id]
		end
		if window.island and window.island.statusById and window.island.statusById[id] then
			return window.island:setStatus(id, value, kindOrColor)
		end
		return addHomeStatus({
			Id = id,
			Title = id,
			Value = value,
			Kind = if type(kindOrColor) == "string" then kindOrColor else "Neutral",
			Color = if typeof(kindOrColor) == "Color3" then kindOrColor else nil,
		})
	end

	local function removeHomeStatus(id: string)
		if localStatusById[id] then
			localStatusById[id]:Remove()
		elseif window.island then
			window.island:removeStatus(id)
		end
	end

	local function clearHomeStatuses()
		for i = #localStatuses, 1, -1 do
			localStatuses[i].alive = false
			localStatuses[i] = nil
		end
		table.clear(localStatusById)
		renderStatusHub()
	end

	local function getHomeStatuses()
		return table.clone(localStatuses)
	end

	cleanup:add(function()
		for i = #localStatuses, 1, -1 do
			localStatuses[i].alive = false
		end
		table.clear(localStatuses)
		table.clear(localStatusById)
	end)

	-- =========================================================================
	-- 4. CUSTOM QUICK ACTIONS CARD
	-- =========================================================================
	local quickCard = makeCard(overviewRoot, 5)
	quickCard.Name = "QuickActionsCard"
	quickCard.Visible = false
	Factory.padding(14, 16, 14, 16).Parent = quickCard
	Factory.list(10).Parent = quickCard

	local quickHead = Factory.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = quickCard,
	}, { Factory.list(8, true) })
	Factory.text({
		Text = "QUICK ACTIONS",
		Typography = "SectionHeader",
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = quickHead,
		Theme = { TextColor3 = "TextSecondary" },
	})
	local quickCountBadge = Factory.new("Frame", {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.25,
		LayoutOrder = 2,
		Parent = quickHead,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("XS"), Factory.padding(0, 6) })
	local quickCountLabel = Factory.text({
		Text = "0",
		Typography = "Hint",
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Parent = quickCountBadge,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local quickGridFrame = Factory.new("Frame", {
		Name = "Grid",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = quickCard,
	})
	local quickGridLayout = Factory.new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(8, 8),
		CellSize = UDim2.new(0.25, -6, 0, 62),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = quickGridFrame,
	})

	local quickActions = {}
	local quickAuto = 0

	local function layoutQuickActions()
		local count = #quickActions
		quickCard.Visible = count > 0
		quickCountLabel.Text = tostring(count)
		if count == 0 then return end
		local scale = math.max(window.scale or 1, 0.01)
		local width = math.floor(quickGridFrame.AbsoluteSize.X / scale)
		if width <= 0 then
			width = math.floor(quickCard.AbsoluteSize.X / scale) - 32
		end
		if width <= 0 then return end
		local maxCols = if width >= 480 then 4 elseif width >= 330 then 3 else 2
		local cols = math.clamp(count, 1, maxCols)
		local hasSub = false
		for _, qa in ipairs(quickActions) do
			if qa.subtitle and qa.subtitle ~= "" then
				hasSub = true
				break
			end
		end
		local gap = 8
		local cellH = if hasSub then 68 else 58
		local cellW = math.max(1, math.floor((width - gap * (cols - 1)) / cols))
		quickGridLayout.CellPadding = UDim2.fromOffset(gap, gap)
		quickGridLayout.CellSize = UDim2.fromOffset(cellW, cellH)
	end
	cleanup:connect(quickCard:GetPropertyChangedSignal("AbsoluteSize"), layoutQuickActions)
	cleanup:connect(quickGridFrame:GetPropertyChangedSignal("AbsoluteSize"), layoutQuickActions)
	cleanup:connect(quickCard:GetPropertyChangedSignal("Visible"), function()
		if quickCard.Visible then
			task.defer(layoutQuickActions)
		end
	end)

	local function addQuickAction(cfg: QuickActionOptions)
		assert(type(cfg) == "table" and cfg.Title, "AddQuickAction needs a Title")
		quickAuto += 1
		local id = cfg.Id or `quick-{quickAuto}`
		local isToggle = cfg.Toggle == true
		local value = if isToggle then cfg.Default == true else false
		local disabled = cfg.Disabled == true
		local kind = cfg.Kind or "Default"
		local titleText = tostring(cfg.Title)
		local subtitleText = if cfg.Subtitle then tostring(cfg.Subtitle) else ""
		local armed = false
		local armGen = 0
		local alive = true
		local tileCleanup = cleanup:add(Cleanup.new())

		local btn = Factory.button({
			Name = "QuickAction_" .. id,
			BackgroundTransparency = if glass then 0.4 else 0.14,
			ClipsDescendants = true,
			Interactable = not disabled,
			LayoutOrder = quickAuto,
			Parent = quickGridFrame,
			Theme = { BackgroundColor3 = "SurfaceActive" },
		}, {
			Factory.corner("MD"),
		})
		local stroke = Factory.stroke("Border", 0.5)
		stroke.Parent = btn

		local activeDot = Factory.new("Frame", {
			Name = "ActiveDot",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 8),
			Size = UDim2.fromOffset(6, 6),
			Visible = isToggle and value,
			Parent = btn,
			Theme = { BackgroundColor3 = resolveKindToken(kind) },
		}, { Factory.round() })

		local inner = Factory.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = btn,
		}, {
			Factory.padding(8, 8, 8, 8),
			Factory.list(3, false, {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
		})

		local iconObj = Icons.create({ Icon = cfg.Icon or "lightning-bolt", Color = "TextPrimary" }, 17, {
			LayoutOrder = 1,
			Parent = inner,
		})
		local titleLbl = Factory.text({
			Name = "Title",
			Text = titleText,
			Typography = "Badge",
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 15),
			LayoutOrder = 2,
			Parent = inner,
			Theme = { TextColor3 = "TextPrimary" },
		})
		local subLbl = Factory.text({
			Name = "Subtitle",
			Text = subtitleText,
			Typography = "Hint",
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 13),
			Visible = subtitleText ~= "",
			LayoutOrder = 3,
			Parent = inner,
			Theme = { TextColor3 = "TextMuted" },
		})

		Interact.press(btn, 0.96, tileCleanup)

		local state: Interact.State = "Idle"
		local function paintTile(animate: boolean)
			if not alive then return end
			local dur = if animate then Interact.duration(state) else nil
			local accentTok = resolveKindToken(kind)
			local isLit = (isToggle and value) or armed
			local litToken = if armed then "Warning" else accentTok

			activeDot.Visible = isToggle and value
			Theme.bind(activeDot, { BackgroundColor3 = accentTok })

			if disabled or state == "Disabled" then
				Interact.recolor(btn, { BackgroundColor3 = "SurfaceActive" }, dur)
				Animations.tween(btn, { BackgroundTransparency = 0.65 }, dur)
				Interact.recolor(stroke, { Color = "Border" }, dur)
				Animations.tween(stroke, { Transparency = 0.72 }, dur)
				Icons.tint(iconObj, "TextDisabled")
				Theme.bind(titleLbl, { TextColor3 = "TextDisabled" })
			elseif isLit then
				Interact.recolor(btn, { BackgroundColor3 = litToken }, dur)
				Animations.tween(btn, { BackgroundTransparency = if state == "Press" then 0.7 elseif state == "Hover" then 0.76 else 0.84 }, dur)
				Interact.recolor(stroke, { Color = litToken }, dur)
				Animations.tween(stroke, { Transparency = 0.5 }, dur)
				Icons.tint(iconObj, litToken)
				Theme.bind(titleLbl, { TextColor3 = litToken })
			else
				local hoverBg = if state == "Press" then "ControlPress" elseif state == "Hover" then "ControlHover" else "SurfaceActive"
				local hoverAlpha = if state == "Press" then 0.05 elseif state == "Hover" then 0.14 elseif glass then 0.42 else 0.14
				Interact.recolor(btn, { BackgroundColor3 = hoverBg }, dur)
				Animations.tween(btn, { BackgroundTransparency = hoverAlpha }, dur)
				Interact.recolor(stroke, { Color = if state == "Hover" then accentTok else "Border" }, dur)
				Animations.tween(stroke, { Transparency = if state == "Hover" then 0.52 else 0.52 }, dur)
				Icons.tint(iconObj, if state == "Hover" or kind ~= "Default" then accentTok else "TextPrimary")
				Theme.bind(titleLbl, { TextColor3 = "TextPrimary" })
			end
		end

		Interact.watch(btn, function(st, anim)
			state = st
			paintTile(anim)
		end, tileCleanup)

		local function fireAction()
			if isToggle then
				value = not value
				paintTile(true)
				Util.safeCall(cfg.Callback, value)
			else
				Util.safeCall(cfg.Callback)
			end
		end

		tileCleanup:connect(btn.Activated, function()
			if disabled or not alive then return end
			local confirmMode = cfg.Confirm
			if confirmMode == "Dialog" then
				window:Confirm({
					Title = titleText,
					Content = if subtitleText ~= "" then subtitleText else `Run "{titleText}" now?`,
					ConfirmText = "Continue",
					CancelText = "Cancel",
					Destructive = kind == "Danger",
					WindowLocal = true,
					OnConfirm = fireAction,
				})
				return
			elseif confirmMode == true or confirmMode == "DoubleTap" then
				if not armed then
					armed = true
					armGen += 1
					local myGen = armGen
					titleLbl.Text = "Tap again"
					paintTile(true)
					task.delay(3, function()
						if alive and armed and armGen == myGen then
							armed = false
							titleLbl.Text = titleText
							paintTile(true)
						end
					end)
					return
				end
				armed = false
				armGen += 1
				titleLbl.Text = titleText
				paintTile(true)
			end
			fireAction()
		end)

		local record = { id = id, subtitle = subtitleText }
		local handle = { Id = id, Instance = btn }
		function handle:SetTitle(newTitle: string)
			titleText = tostring(newTitle or "")
			if not armed then titleLbl.Text = titleText end
		end
		function handle:SetSubtitle(newSub: string?)
			subtitleText = if newSub then tostring(newSub) else ""
			record.subtitle = subtitleText
			subLbl.Text = subtitleText
			subLbl.Visible = subtitleText ~= ""
			layoutQuickActions()
		end
		function handle:SetValue(on: boolean, silent: boolean?)
			if not isToggle or not alive then return end
			value = on == true
			paintTile(true)
			if not silent then
				Util.safeCall(cfg.Callback, value)
			end
		end
		function handle:GetValue(): boolean
			return value
		end
		function handle:SetKind(newKind: string)
			kind = newKind or "Default"
			paintTile(true)
		end
		function handle:SetDisabled(isDisabled: boolean)
			disabled = isDisabled == true
			btn.Interactable = not disabled
			paintTile(true)
		end
		function handle:Remove()
			if not alive then return end
			alive = false
			tileCleanup:clean()
			btn:Destroy()
			local idx = table.find(quickActions, record)
			if idx then table.remove(quickActions, idx) end
			layoutQuickActions()
		end
		handle.Destroy = handle.Remove

		table.insert(quickActions, record)
		layoutQuickActions()
		task.defer(layoutQuickActions)
		return handle
	end

	-- =========================================================================
	-- 5. RESPONSIVE SPLIT ROW: GAME & SERVER CARD + LINKS & EXPLORE CARD
	-- =========================================================================
	local splitRow = Factory.new("Frame", {
		Name = "GameAndLinks",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 6,
		Parent = overviewRoot,
	})
	local splitLayout = Factory.list(12, false)
	splitLayout.Parent = splitRow

	local function makeColumn(order: number): Frame
		return Factory.new("Frame", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = splitRow,
		}, { Factory.list(0) })
	end

	local gameCol = makeColumn(1)
	local linksCol = makeColumn(2)
	local hasGame = options.ShowGame ~= false
	local refreshGameInfo = function() end

	if hasGame then
		local gameCard = makeCard(gameCol, 1)
		gameCard.Name = "GameCard"
		Factory.padding(14, 16, 14, 16).Parent = gameCard
		Factory.list(12).Parent = gameCard

		local gameHead = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 46),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = gameCard,
		})
		local gameThumb = Factory.new("ImageLabel", {
			Size = UDim2.fromOffset(44, 44),
			Position = UDim2.fromOffset(0, 1),
			Image = if game.GameId > 0 then `rbxthumb://type=GameIcon&id={game.GameId}&w=150&h=150` else "",
			ScaleType = Enum.ScaleType.Crop,
			Parent = gameHead,
			Theme = { BackgroundColor3 = "SurfaceActive" },
		}, {
			Factory.corner(10),
			Factory.stroke("Border", 0.45),
		})
		if gameThumb.Image == "" then
			Icons.create({ Icon = "controller", Color = "TextMuted" }, 20, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Parent = gameThumb,
			})
		end

		local gameTitle = Factory.text({
			Position = UDim2.fromOffset(56, 3),
			Size = UDim2.new(1, -56, 0, 20),
			Text = "Loading experience...",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 15,
			Parent = gameHead,
			Theme = { TextColor3 = "TextPrimary" },
		})
		local gameMeta = Factory.text({
			Position = UDim2.fromOffset(56, 24),
			Size = UDim2.new(1, -56, 0, 16),
			Text = "",
			Typography = "Description",
			Parent = gameHead,
			Theme = { TextColor3 = "TextSecondary" },
		})

		local creatorName: string? = nil
		task.spawn(function()
			local info = getProductInfo()
			if window.destroyed then return end
			gameTitle.Text = if info and info.Name then info.Name elseif RunService:IsStudio() then "Studio Place" else "Roblox Experience"
			creatorName = if info and type(info.Creator) == "table" and info.Creator.Name then info.Creator.Name else nil
			refreshGameInfo()
		end)

		refreshGameInfo = function()
			local playersStr = `{#Players:GetPlayers()}/{Players.MaxPlayers} players`
			gameMeta.Text = if creatorName then `by {creatorName}  \u{b7}  {playersStr}` else playersStr
		end

		local serverGridFrame = Factory.new("Frame", {
			Name = "ServerActions",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = gameCard,
		})
		local serverGridLayout = Factory.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(6, 6),
			CellSize = UDim2.new(0.25, -5, 0, 54),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = serverGridFrame,
		})

		local function layoutServerGrid()
			local scale = math.max(window.scale or 1, 0.01)
			local width = math.floor(serverGridFrame.AbsoluteSize.X / scale)
			if width <= 0 then
				width = math.floor(gameCard.AbsoluteSize.X / scale) - 32
			end
			if width <= 0 then return end
			local gap = 6
			local cols = if width >= 300 then 4 else 2
			local cellW = math.max(1, math.floor((width - gap * (cols - 1)) / cols))
			serverGridLayout.CellPadding = UDim2.fromOffset(gap, gap)
			serverGridLayout.CellSize = UDim2.fromOffset(cellW, 54)
		end
		cleanup:connect(gameCard:GetPropertyChangedSignal("AbsoluteSize"), layoutServerGrid)
		cleanup:connect(serverGridFrame:GetPropertyChangedSignal("AbsoluteSize"), layoutServerGrid)
		task.defer(layoutServerGrid)

		local serverConfirmMode = options.ConfirmServerActions
		if serverConfirmMode == nil then
			serverConfirmMode = "DoubleTap"
		end

		local function makeServerTile(order: number, iconName: string, titleText: string, needsConfirm: boolean, onRun: (setBusy: (string?) -> ()) -> ())
			local btn = Factory.button({
				Name = titleText,
				BackgroundTransparency = if glass then 0.42 else 0.14,
				ClipsDescendants = true,
				LayoutOrder = order,
				Parent = serverGridFrame,
				Theme = { BackgroundColor3 = "SurfaceActive" },
			}, { Factory.corner("MD") })
			local stroke = Factory.stroke("Border", 0.5)
			stroke.Parent = btn

			local icon = Icons.create({ Icon = iconName, Color = "TextPrimary" }, 16, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 10),
				Parent = btn,
			})
			local lbl = Factory.text({
				Position = UDim2.new(0, 4, 0, 31),
				Size = UDim2.new(1, -8, 0, 15),
				Text = titleText,
				Typography = "Description",
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = btn,
				Theme = { TextColor3 = "TextSecondary" },
			})

			Interact.press(btn, 0.96, cleanup)

			local armed = false
			local armGen = 0
			local busy = false
			local flashKind: string? = nil
			local st: Interact.State = "Idle"

			local function paint(animate: boolean)
				local dur = if animate then Interact.duration(st) else nil
				if busy then
					Interact.recolor(btn, { BackgroundColor3 = "Accent" }, dur)
					Animations.tween(btn, { BackgroundTransparency = 0.82 }, dur)
					Interact.recolor(stroke, { Color = "Accent" }, dur)
					Animations.tween(stroke, { Transparency = 0.52 }, dur)
					Icons.tint(icon, "Accent")
					Theme.bind(lbl, { TextColor3 = "Accent" })
				elseif flashKind then
					Interact.recolor(btn, { BackgroundColor3 = flashKind }, dur)
					Animations.tween(btn, { BackgroundTransparency = 0.82 }, dur)
					Interact.recolor(stroke, { Color = flashKind }, dur)
					Animations.tween(stroke, { Transparency = 0.52 }, dur)
					Icons.tint(icon, flashKind)
					Theme.bind(lbl, { TextColor3 = flashKind })
				elseif armed then
					Interact.recolor(btn, { BackgroundColor3 = "Warning" }, dur)
					Animations.tween(btn, { BackgroundTransparency = 0.82 }, dur)
					Interact.recolor(stroke, { Color = "Warning" }, dur)
					Animations.tween(stroke, { Transparency = 0.5 }, dur)
					Icons.tint(icon, "Warning")
					Theme.bind(lbl, { TextColor3 = "Warning" })
				else
					local bg = if st == "Press" then "ControlPress" elseif st == "Hover" then "ControlHover" else "SurfaceActive"
					local alpha = if st == "Press" then 0.05 elseif st == "Hover" then 0.14 elseif glass then 0.42 else 0.14
					Interact.recolor(btn, { BackgroundColor3 = bg }, dur)
					Animations.tween(btn, { BackgroundTransparency = alpha }, dur)
					Interact.recolor(stroke, { Color = if st == "Hover" then "Accent" else "Border" }, dur)
					Animations.tween(stroke, { Transparency = 0.5 }, dur)
					Icons.tint(icon, if st == "Hover" then "Accent" else "TextPrimary")
					Theme.bind(lbl, { TextColor3 = if st == "Hover" then "TextPrimary" else "TextSecondary" })
				end
			end

			Interact.watch(btn, function(newState, anim)
				st = newState
				paint(anim)
			end, cleanup)

			local function setBusy(text: string?)
				if window.destroyed then return end
				busy = text ~= nil
				btn.Interactable = not busy
				lbl.Text = text or titleText
				paint(true)
			end

			local function flash(text: string, token: string)
				flashKind = token
				lbl.Text = text
				paint(true)
				task.delay(1.5, function()
					if window.destroyed then return end
					if flashKind == token then
						flashKind = nil
						lbl.Text = titleText
						paint(true)
					end
				end)
			end

			cleanup:connect(btn.Activated, function()
				if busy then return end
				if needsConfirm and serverConfirmMode == "Dialog" then
					window:Confirm({
						Title = titleText .. "?",
						Content = `Are you sure you want to leave this server via {titleText}?`,
						ConfirmText = titleText,
						CancelText = "Cancel",
						Destructive = true,
						WindowLocal = true,
						OnConfirm = function()
							onRun(setBusy)
						end,
					})
					return
				elseif needsConfirm and (serverConfirmMode == true or serverConfirmMode == "DoubleTap") then
					if not armed then
						armed = true
						armGen += 1
						local myGen = armGen
						lbl.Text = "Sure?"
						paint(true)
						task.delay(3, function()
							if not window.destroyed and armed and armGen == myGen then
								armed = false
								lbl.Text = titleText
								paint(true)
							end
						end)
						return
					end
					armed = false
					armGen += 1
					lbl.Text = titleText
					paint(true)
				end
				onRun(setBusy)
			end)

			return btn, flash
		end

		makeServerTile(1, "arrow-rotate-right", "Rejoin", true, function(setBusy)
			setBusy("Joining...")
			Home.rejoin(window)
			task.delay(3.5, function() setBusy(nil) end)
		end)
		makeServerTile(2, "two-arrows-switch-right", "Hop", true, function(setBusy)
			setBusy("Finding...")
			Home.serverHop(window, function() setBusy(nil) end)
		end)
		makeServerTile(3, "three-people", "Lowest", true, function(setBusy)
			setBusy("Finding...")
			Home.joinLowestServer(window, function() setBusy(nil) end)
		end)
		local _, flashCopy = makeServerTile(4, "two-stacked-squares", "Job ID", false, function()
			if Home.copyToClipboard(window, if game.JobId ~= "" then game.JobId else "Studio", "Job ID") then
				flashCopy("Copied!", "Success")
			end
		end)

		local metaRow = Factory.new("Frame", {
			Name = "ServerMeta",
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
			LayoutOrder = 3,
			Parent = gameCard,
		}, { Factory.list(6, true) })

		local function makeMetaLink(order: number, labelText: string, tooltipText: string, copyValue: string, copyLabel: string)
			local btn = Factory.button({
				Size = UDim2.fromOffset(0, 20),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				LayoutOrder = order,
				Parent = metaRow,
			})
			local txt = Factory.text({
				Text = labelText,
				Typography = "Hint",
				TextSize = 11,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				TextTruncate = Enum.TextTruncate.None,
				Parent = btn,
				Theme = { TextColor3 = "TextMuted" },
			})
			Interact.watch(btn, function(st)
				Theme.bind(txt, { TextColor3 = if st == "Idle" then "TextMuted" else "TextPrimary" })
			end, cleanup)
			cleanup:add(Display.tooltip(window.popups, btn, tooltipText))
			cleanup:connect(btn.Activated, function()
				if Home.copyToClipboard(window, copyValue, copyLabel) then
					txt.Text = "Copied \u{2713}"
					Theme.bind(txt, { TextColor3 = "Success" })
					task.delay(1.4, function()
						if not window.destroyed and txt.Parent then
							txt.Text = labelText
							Theme.bind(txt, { TextColor3 = "TextMuted" })
						end
					end)
				end
			end)
			return btn
		end

		makeMetaLink(1, "Job " .. shortJobId(game.JobId), "Click to copy full Job ID", if game.JobId ~= "" then game.JobId else "Studio", "Job ID")
		Factory.text({
			Text = "\u{b7}",
			Typography = "Hint",
			Size = UDim2.fromOffset(6, 20),
			TextXAlignment = Enum.TextXAlignment.Center,
			LayoutOrder = 2,
			Parent = metaRow,
			Theme = { TextColor3 = "TextMuted" },
		})
		makeMetaLink(3, "Place " .. tostring(game.PlaceId), "Click to copy Place ID", tostring(game.PlaceId), "Place ID")

		Factory.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			LayoutOrder = 4,
			Parent = metaRow,
		}, { Factory.fill() })

		local joinSnippet = string.format(
			'game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s")',
			game.PlaceId,
			tostring(game.JobId)
		)
		makeMetaLink(5, "Join Script", "Copy Lua TeleportToPlaceInstance snippet", joinSnippet, "Join Script")
	else
		gameCol:Destroy()
	end

	local linkEntries = {}
	if options.Discord then
		table.insert(linkEntries, {
			Icon = options.DiscordIcon or "discord",
			Title = options.DiscordTitle or "Discord",
			Text = tostring(options.Discord),
		})
	end
	if options.Website then
		table.insert(linkEntries, {
			Icon = options.WebsiteIcon or "globe-simplified",
			Title = options.WebsiteTitle or "Website",
			Text = tostring(options.Website),
		})
	end
	if type(options.Links) == "table" then
		for _, item in ipairs(options.Links) do
			if type(item) == "table" then
				table.insert(linkEntries, item)
			end
		end
	end

	local showFeaturesRow = options.Features ~= false
	local hasLinks = #linkEntries > 0 or showFeaturesRow
	local refreshFeatureSummary = function() end

	if hasLinks then
		local linksCard = makeCard(linksCol, 1)
		linksCard.Name = "LinksCard"
		Factory.padding(14, 16, 12, 16).Parent = linksCard
		Factory.list(2).Parent = linksCard

		Factory.text({
			Text = "LINKS & EXPLORE",
			Typography = "SectionHeader",
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = 0,
			Parent = linksCard,
			Theme = { TextColor3 = "TextSecondary" },
		})

		local linkRowCount = 0
		local function addLinkRow(iconName: any, titleText: string, subtitleText: string, actionIcon: string, onClick: () -> ()): TextLabel
			linkRowCount += 1
			local order = linkRowCount
			local rowWrap = Factory.new("Frame", {
				Size = UDim2.new(1, 0, 0, 48),
				BackgroundTransparency = 1,
				LayoutOrder = order,
				Parent = linksCard,
			})
			if order > 1 then
				Factory.new("Frame", {
					Size = UDim2.new(1, 0, 0, 1),
					BackgroundTransparency = 0.55,
					Parent = rowWrap,
					Theme = { BackgroundColor3 = "Border" },
				})
			end
			local rowBtn = Factory.button({
				Position = UDim2.fromOffset(0, 2),
				Size = UDim2.new(1, 0, 1, -4),
				BackgroundTransparency = 1,
				Parent = rowWrap,
				Theme = { BackgroundColor3 = "SurfaceHover" },
			}, { Factory.corner("MD") })

			Interact.fill(rowBtn, {
				Idle = { "SurfaceHover", 1 },
				Hover = { "SurfaceHover", 0.35 },
				Press = { "SurfaceActive", 0.15 },
				Disabled = { "SurfaceHover", 1 },
			}, cleanup)

			local iconBox = Factory.new("Frame", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 6, 0.5, 0),
				Size = UDim2.fromOffset(28, 28),
				BackgroundTransparency = 0.86,
				Parent = rowBtn,
				Theme = { BackgroundColor3 = "Accent" },
			}, { Factory.corner("SM") })
			Icons.create({ Icon = iconName or "chain-link", Color = "Accent" }, 15, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Parent = iconBox,
			})

			Factory.text({
				Position = UDim2.fromOffset(42, 6),
				Size = UDim2.new(1, -78, 0, 17),
				Text = titleText,
				Typography = "Control",
				FontFace = Theme.Fonts.Medium,
				Parent = rowBtn,
				Theme = { TextColor3 = "TextPrimary" },
			})
			local subLabel = Factory.text({
				Position = UDim2.fromOffset(42, 23),
				Size = UDim2.new(1, -78, 0, 15),
				Text = subtitleText,
				Typography = "Description",
				Parent = rowBtn,
				Theme = { TextColor3 = "TextMuted" },
			})

			local trail = Icons.create({ Icon = actionIcon, Color = "TextMuted" }, 14, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Parent = rowBtn,
			})
			Interact.watch(rowBtn, function(st)
				Icons.tint(trail, if st == "Idle" then "TextMuted" else "Accent")
			end, cleanup)
			cleanup:connect(rowBtn.Activated, onClick)
			return subLabel
		end

		for _, item in ipairs(linkEntries) do
			local hasCb = type(item.Callback) == "function"
			addLinkRow(
				item.Icon or "chain-link",
				tostring(item.Title or "Link"),
				tostring(item.Text or ""),
				if hasCb then "arrow-up-right-from-square" else "two-stacked-squares",
				function()
					if hasCb then
						Util.safeCall(item.Callback)
					else
						Home.copyToClipboard(window, item.Copy or item.Text or "", item.Title)
					end
				end
			)
		end

		if showFeaturesRow then
			local featCfg = if type(options.Features) == "table" then options.Features else {}
			local featSub = addLinkRow(
				featCfg.Icon or "rectangle-list",
				featCfg.Title or "Feature Directory",
				"Open Command Palette to search",
				"chevron-small-right",
				function()
					if type(featCfg.Callback) == "function" then
						Util.safeCall(featCfg.Callback)
					else
						window:OpenCommandPalette()
					end
				end
			)
			refreshFeatureSummary = function()
				if window.destroyed then return end
				if type(featCfg.Desc) == "string" and featCfg.Desc ~= "" then
					featSub.Text = featCfg.Desc
				else
					local summary = featureSummary(window)
					featSub.Text = summary
				end
			end
			task.defer(refreshFeatureSummary)
		end
	else
		linksCol:Destroy()
	end

	splitRow.Visible = hasGame or hasLinks

	local function layoutSplitRow()
		if not hasGame or not hasLinks then
			splitLayout.FillDirection = Enum.FillDirection.Vertical
			if hasGame then gameCol.Size = UDim2.fromScale(1, 0) end
			if hasLinks then linksCol.Size = UDim2.fromScale(1, 0) end
			return
		end
		local scale = math.max(window.scale or 1, 0.01)
		local width = splitRow.AbsoluteSize.X / scale
		local sideBySide = width >= 560
		splitLayout.FillDirection = if sideBySide then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		local colSize = if sideBySide then UDim2.new(0.5, -6, 0, 0) else UDim2.fromScale(1, 0)
		gameCol.Size = colSize
		linksCol.Size = colSize
	end
	cleanup:connect(splitRow:GetPropertyChangedSignal("AbsoluteSize"), layoutSplitRow)
	task.defer(layoutSplitRow)

	-- =========================================================================
	-- 6. EXECUTOR & UTILITY FOOTER BAR
	-- =========================================================================
	local keybindChipLabel: TextLabel? = nil
	if options.ShowExecutorBar ~= false then
		local footer = Factory.new("Frame", {
			Name = "ExecutorFooter",
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundTransparency = 1,
			LayoutOrder = 7,
			Parent = overviewRoot,
		}, { Factory.padding(0, 4), Factory.list(8, true) })

		local execName, execOk, execMsg = checkExecutor(options.SupportedExecutors)

		local execLeft = Factory.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = footer,
		}, { Factory.fill(), Factory.list(7, true) })
		Factory.new("Frame", {
			Size = UDim2.fromOffset(7, 7),
			LayoutOrder = 1,
			Parent = execLeft,
			Theme = { BackgroundColor3 = if execOk then "Success" else "Warning" },
		}, { Factory.round() })
		Factory.text({
			Text = execName,
			Typography = "Badge",
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = execLeft,
			Theme = { TextColor3 = "TextPrimary" },
		})
		Factory.text({
			Text = execMsg,
			Typography = "Description",
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 3,
			Parent = execLeft,
			Theme = { TextColor3 = if execOk then "TextMuted" else "Warning" },
		}, { Factory.fill() })
		cleanup:add(Display.tooltip(window.popups, execLeft, `{execName}: {execMsg}`))

		local utilRight = Factory.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = footer,
		}, { Factory.list(6, true) })

		local searchChip = makeChip(utilRight, 1, "magnifying-glass", "Ctrl+K", true)
		cleanup:add(Display.tooltip(window.popups, searchChip, "Open Command Palette"))
		cleanup:connect(searchChip.Activated, function()
			window:OpenCommandPalette()
		end)

		if options.ShowThemeToggle ~= false then
			local themeChip, themeChipLabel, themeChipIcon = makeChip(utilRight, 2, if Theme.name == "Light" then "sun" else "moon", Theme.name, true)
			local function syncThemeChip()
				local isLight = Theme.name == "Light"
				themeChipLabel.Text = Theme.name
				if themeChipIcon and themeChipIcon:IsA("TextLabel") then
					themeChipIcon.Text = Icons.name(if isLight then "sun" else "moon")
				end
			end
			onTheme(syncThemeChip)
			cleanup:add(Display.tooltip(window.popups, themeChip, "Switch Dark / Light theme"))
			cleanup:connect(themeChip.Activated, function()
				window:SetTheme(if Theme.name == "Light" then "Dark" else "Light")
			end)
		end

		local soundChip, soundChipLabel, soundChipIcon = makeChip(utilRight, 3, if Sound.isEnabled() then "speaker" else "speaker-slash", if Sound.isEnabled() then "SFX" else "Mute", true)
		local function syncSoundChip()
			local on = Sound.isEnabled()
			soundChipLabel.Text = if on then "SFX" else "Mute"
			if soundChipIcon and soundChipIcon:IsA("TextLabel") then
				soundChipIcon.Text = Icons.name(if on then "speaker" else "speaker-slash")
			end
		end
		cleanup:add(Sound.onChanged(syncSoundChip))
		cleanup:add(Display.tooltip(window.popups, soundChip, "Toggle UI Sound Effects"))
		cleanup:connect(soundChip.Activated, function()
			local nextOn = not Sound.isEnabled()
			window:SetSoundEnabled(nextOn)
			if nextOn then Sound.play("click") end
		end)

		local keyChip, keyLabel = makeChip(utilRight, 4, "keyboard", if window.toggleKey then window.toggleKey.Name else "None", true)
		keybindChipLabel = keyLabel
		cleanup:add(Display.tooltip(window.popups, keyChip, "Window toggle shortcut (click to minimize)"))
		cleanup:connect(keyChip.Activated, function()
			if window.island then
				window:Minimize()
			else
				window:Hide()
			end
		end)
	end

	-- =========================================================================
	-- INITIAL POPULATE + PUBLIC HOME API
	-- =========================================================================
	if type(options.Statuses) == "table" then
		for _, item in ipairs(options.Statuses) do
			addHomeStatus(item)
		end
	end
	if type(options.QuickActions) == "table" then
		for _, item in ipairs(options.QuickActions) do
			addQuickAction(item)
		end
	end

	function page:AddStatus(statusOpts: StatusOptions | string)
		return addHomeStatus(statusOpts)
	end
	function page:SetStatus(id: string, value: any, kindOrColor: any?)
		return setHomeStatus(id, value, kindOrColor)
	end
	function page:RemoveStatus(id: string)
		removeHomeStatus(id)
	end
	function page:ClearStatuses()
		clearHomeStatuses()
	end
	function page:GetStatuses()
		return getHomeStatuses()
	end
	function page:AddQuickAction(actionOpts: QuickActionOptions)
		return addQuickAction(actionOpts)
	end
	function page:AddUpdateLog(entryOrRelease: any)
		addUpdateLog(entryOrRelease)
	end
	page.AddChangelogEntry = page.AddUpdateLog
	function page:ClearUpdateLogs()
		clearUpdateLogs()
	end
	function page:SelectView(view: string)
		selectHomeView(view)
	end
	function page:OpenUpdateLog()
		window:SelectPage(page.id)
		selectHomeView("updates")
	end
	function page:SetTier(text: string)
		if tierLabel then
			tierLabel.Text = tostring(text or "")
		end
	end
	function page:_syncToggleKey(key: Enum.KeyCode?)
		if keybindChipLabel then
			keybindChipLabel.Text = if key and key ~= Enum.KeyCode.Unknown then key.Name else "None"
		end
	end
	function page:Refresh()
		refreshExpiry()
		refreshGameInfo()
		refreshFeatureSummary()
		renderStatusHub()
	end

	local function relayoutAllHomeGrids()
		layoutHero()
		layoutStats()
		layoutQuickActions()
		layoutSplitRow()
	end
	;(page :: any)._onRevealSettled = relayoutAllHomeGrids
	cleanup:connect(statsCard:GetPropertyChangedSignal("Visible"), function()
		if statsCard.Visible then task.defer(layoutStats) end
	end)
	cleanup:connect(splitRow:GetPropertyChangedSignal("Visible"), function()
		if splitRow.Visible then task.defer(layoutSplitRow) end
	end)
	cleanup:connect(overviewRoot:GetPropertyChangedSignal("Visible"), function()
		if overviewRoot.Visible then task.defer(relayoutAllHomeGrids) end
	end)

	refreshExpiry()
	refreshGameInfo()
	refreshStats(true)
	renderStatusHub()

	local wasActive = false
	task.spawn(function()
		while not window.destroyed and page.scroller and page.scroller.Parent do
			task.wait(1)
			if window.destroyed then break end
			local isActive = window.visible and not window.minimized and window.current == page
			if isActive then
				if not wasActive then
					resetFpsWindow()
					refreshStats(true)
					wasActive = true
				else
					refreshStats(false)
				end
				refreshExpiry()
				refreshGameInfo()
				refreshFeatureSummary()
				renderStatusHub()
			else
				wasActive = false
				resetFpsWindow()
			end
		end
	end)

	return page
end

return Home

end

-- Core/Sound
loaders[nodes["Core/Sound"]] = function(script, require)
local SoundService = game:GetService("SoundService")

-- Subtle macOS-style UI acoustic feedback. Uses lightweight Roblox UI sound assets
-- at low volume and tuned playback speeds so interactions feel crisp, never intrusive.
local PRESETS = {
	click     = { id = "rbxassetid://6895079853", volume = 0.22, pitch = 1.15 },
	toggleOn  = { id = "rbxassetid://6895079853", volume = 0.24, pitch = 1.32 },
	toggleOff = { id = "rbxassetid://6895079853", volume = 0.20, pitch = 0.90 },
	tab       = { id = "rbxassetid://6895079853", volume = 0.16, pitch = 1.05 },
	pin       = { id = "rbxassetid://6895079853", volume = 0.25, pitch = 1.48 },
	notify    = { id = "rbxassetid://4590657391", volume = 0.22, pitch = 1.12 },
	success   = { id = "rbxassetid://4590657391", volume = 0.24, pitch = 1.26 },
	error     = { id = "rbxassetid://4590662766", volume = 0.22, pitch = 0.88 },
	open      = { id = "rbxassetid://6895079853", volume = 0.18, pitch = 0.98 },
}

local Sound = {
	enabled = true,
	volume = 1,
}

local listeners = {}
local lastPlayed = {}
local host: Folder? = nil

local function getHost(): Folder?
	if host and host.Parent then
		return host
	end
	local ok, folder = pcall(function()
		local existing = SoundService:FindFirstChild("MacUI_SFX")
		if existing and existing:IsA("Folder") then
			return existing
		end
		local f = Instance.new("Folder")
		f.Name = "MacUI_SFX"
		f.Parent = SoundService
		return f
	end)
	if ok and folder then
		host = folder
		return host
	end
	return nil
end

function Sound.isEnabled(): boolean
	return Sound.enabled
end

function Sound.setEnabled(enabled: boolean)
	Sound.enabled = enabled == true
	for _, fn in ipairs(table.clone(listeners)) do
		fn(Sound.enabled, Sound.volume)
	end
end

function Sound.getVolume(): number
	return Sound.volume
end

function Sound.setVolume(vol: number)
	Sound.volume = math.clamp(tonumber(vol) or 1, 0, 1.5)
	for _, fn in ipairs(table.clone(listeners)) do
		fn(Sound.enabled, Sound.volume)
	end
end

function Sound.onChanged(fn: (boolean, number) -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local idx = table.find(listeners, fn)
		if idx then
			table.remove(listeners, idx)
		end
	end
end

function Sound.play(kind: string?, pitchOverride: number?, volumeScale: number?)
	if not Sound.enabled or Sound.volume <= 0.001 then
		return
	end
	local key = kind or "click"
	local preset = PRESETS[key] or PRESETS.click
	local now = os.clock()
	if lastPlayed[key] and (now - lastPlayed[key]) < 0.035 then
		return
	end
	lastPlayed[key] = now

	local parent = getHost()
	if not parent then
		return
	end
	pcall(function()
		local s = Instance.new("Sound")
		s.SoundId = preset.id
		s.Volume = math.clamp(preset.volume * Sound.volume * (volumeScale or 1), 0, 1)
		s.PlaybackSpeed = pitchOverride or preset.pitch
		s.PlayOnRemove = false
		s.Parent = parent
		s:Play()
		task.delay(1.4, function()
			if s and s.Parent then
				s:Destroy()
			end
		end)
	end)
end

return Sound

end

-- Overlays/Backdrop
loaders[nodes["Overlays/Backdrop"]] = function(script, require)
local RunService = game:GetService("RunService")

local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)

-- Full-screen backdrop dim + lightweight ambient weather particle layer (Snow, Rain, Stars, Dust).
-- Renders behind the window (DisplayOrder = window DisplayOrder - 1) and never blocks game clicks.
local Backdrop = {}
Backdrop.__index = Backdrop

local VALID_MODES = {
	Off = "Off",
	None = "Off",
	Snow = "Snow",
	Rain = "Rain",
	Stars = "Stars",
	Dust = "Dust",
}

local function normalizeMode(mode: any): string
	if type(mode) ~= "string" then
		return "Off"
	end
	local trimmed = string.gsub(mode, "^%s*(.-)%s*$", "%1")
	for k, v in pairs(VALID_MODES) do
		if string.lower(k) == string.lower(trimmed) then
			return v
		end
	end
	return "Off"
end

function Backdrop.new(window, options)
	options = options or {}
	local self = setmetatable({
		window = window,
		cleanup = Cleanup.new(),
		enabled = options.Enabled == true,
		dim = math.clamp(tonumber(options.Dim) or 0.28, 0, 0.85),
		tint = options.Tint,
		weatherMode = normalizeMode(options.Weather or "Off"),
		density = math.clamp(tonumber(options.WeatherDensity) or 0.55, 0.1, 1),
		speed = math.clamp(tonumber(options.WeatherSpeed) or 1, 0.2, 3),
		shown = false,
		particles = {},
		stepConn = nil,
	}, Backdrop)

	local parent = window.gui.Parent
	self.gui = self.cleanup:add(Factory.new("ScreenGui", {
		Name = "MacUI_Backdrop",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = math.max(1, (window.gui.DisplayOrder or 50) - 1),
		Enabled = true,
		Parent = parent,
	}))

	self.dimLayer = Factory.new("Frame", {
		Name = "DimLayer",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Interactable = false,
		Active = false,
		ZIndex = 1,
		Parent = self.gui,
	})
	self:_paintTint()

	self.weatherLayer = Factory.new("CanvasGroup", {
		Name = "WeatherLayer",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ClipsDescendants = true,
		Interactable = false,
		Active = false,
		ZIndex = 2,
		Parent = self.gui,
	})

	self.cleanup:add(Theme.onChanged(function()
		self:_paintTint()
		self:_recolorParticles()
	end))

	self:_rebuildWeather()
	return self
end

function Backdrop:_paintTint()
	if self.tint and typeof(self.tint) == "Color3" then
		self.dimLayer.BackgroundColor3 = self.tint
	else
		self.dimLayer.BackgroundColor3 = Theme.get("Scrim") or Color3.new(0, 0, 0)
	end
end

function Backdrop:_particleColor(): Color3
	if self.weatherMode == "Rain" then
		return Theme.get("Accent"):Lerp(Color3.new(1, 1, 1), 0.45)
	elseif self.weatherMode == "Dust" then
		return Theme.get("Accent"):Lerp(Color3.fromRGB(255, 240, 200), 0.5)
	elseif self.weatherMode == "Stars" then
		return Color3.fromRGB(245, 248, 255)
	end
	return Color3.fromRGB(242, 246, 255)
end

function Backdrop:_recolorParticles()
	local col = self:_particleColor()
	for _, p in ipairs(self.particles) do
		if p.frame and p.frame.Parent then
			p.frame.BackgroundColor3 = col
		end
	end
end

function Backdrop:_clearParticles()
	for _, p in ipairs(self.particles) do
		if p.frame then
			p.frame:Destroy()
		end
	end
	table.clear(self.particles)
	if self.stepConn then
		self.stepConn:Disconnect()
		self.stepConn = nil
	end
end

function Backdrop:_rebuildWeather()
	self:_clearParticles()
	local mode = self.weatherMode
	if mode == "Off" or Animations.reducedMotion then
		self:refresh()
		return
	end

	local baseCount = if mode == "Rain" then 56 elseif mode == "Stars" then 64 elseif mode == "Dust" then 36 else 48
	local count = math.max(8, math.round(baseCount * self.density))
	local color = self:_particleColor()
	local rng = Random.new()

	for i = 1, count do
		local w, h, rot, alpha
		if mode == "Rain" then
			w = rng:NextInteger(1, 2)
			h = rng:NextInteger(14, 26)
			rot = 14
			alpha = rng:NextNumber(0.45, 0.78)
		elseif mode == "Stars" then
			local s = rng:NextInteger(2, 4)
			w, h, rot = s, s, 0
			alpha = rng:NextNumber(0.25, 0.75)
		elseif mode == "Dust" then
			local s = rng:NextInteger(2, 5)
			w, h, rot = s, s, 0
			alpha = rng:NextNumber(0.45, 0.82)
		else -- Snow
			local s = rng:NextInteger(3, 6)
			w, h, rot = s, s, 0
			alpha = rng:NextNumber(0.25, 0.68)
		end

		local f = Factory.new("Frame", {
			Name = "P" .. tostring(i),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(w, h),
			Position = UDim2.fromScale(rng:NextNumber(0, 1), rng:NextNumber(0, 1)),
			Rotation = rot,
			BackgroundColor3 = color,
			BackgroundTransparency = alpha,
			Interactable = false,
			Parent = self.weatherLayer,
		}, {
			if mode == "Rain" then Factory.corner(1) else Factory.round(),
		})

		table.insert(self.particles, {
			frame = f,
			x = rng:NextNumber(0, 1),
			y = rng:NextNumber(0, 1),
			vx = if mode == "Rain" then -rng:NextNumber(0.08, 0.14)
				elseif mode == "Dust" then rng:NextNumber(-0.018, 0.018)
				elseif mode == "Stars" then 0
				else rng:NextNumber(-0.014, 0.014),
			vy = if mode == "Rain" then rng:NextNumber(0.75, 1.25)
				elseif mode == "Dust" then rng:NextNumber(-0.026, -0.008)
				elseif mode == "Stars" then 0
				else rng:NextNumber(0.045, 0.115),
			phase = rng:NextNumber(0, math.pi * 2),
			freq = rng:NextNumber(0.8, 2.2),
			baseAlpha = alpha,
		})
	end

	self:refresh()
	self:_syncTicker()
end

function Backdrop:_syncTicker()
	local shouldRun = self.shown and self.weatherMode ~= "Off" and #self.particles > 0 and not Animations.reducedMotion
	if shouldRun and not self.stepConn then
		self.stepConn = RunService.RenderStepped:Connect(function(dt)
			if not self.shown or self.weatherMode == "Off" then
				return
			end
			local step = math.min(dt, 0.05) * self.speed
			local mode = self.weatherMode
			local t = os.clock()
			for _, p in ipairs(self.particles) do
				if mode == "Stars" then
					local pulse = 0.5 + 0.5 * math.sin(t * p.freq * self.speed + p.phase)
					p.frame.BackgroundTransparency = math.clamp(p.baseAlpha + (1 - p.baseAlpha) * 0.65 * (1 - pulse), 0.08, 0.96)
				else
					local sway = if mode == "Snow" then math.sin(t * p.freq + p.phase) * 0.016 * step else 0
					p.x += p.vx * step + sway
					p.y += p.vy * step
					if p.y > 1.04 then
						p.y = -0.04
						p.x = (p.x + 0.37) % 1
					elseif p.y < -0.04 then
						p.y = 1.04
						p.x = (p.x + 0.37) % 1
					end
					if p.x < -0.04 then
						p.x = 1.04
					elseif p.x > 1.04 then
						p.x = -0.04
					end
					p.frame.Position = UDim2.fromScale(p.x, p.y)
				end
			end
		end)
	elseif not shouldRun and self.stepConn then
		self.stepConn:Disconnect()
		self.stepConn = nil
	end
end

function Backdrop:setVisible(visible: boolean)
	self.shown = visible == true
	self:refresh()
	self:_syncTicker()
end

function Backdrop:refresh()
	local showDim = self.shown and self.enabled and self.dim > 0.005
	local showWeather = self.shown and self.weatherMode ~= "Off" and not Animations.reducedMotion
	local dur = Theme.Motion.Page
	Animations.tween(self.dimLayer, { BackgroundTransparency = if showDim then (1 - self.dim) else 1 }, dur)
	Animations.tween(self.weatherLayer, { GroupTransparency = if showWeather then 0 else 1 }, dur)
end

function Backdrop:setEnabled(enabled: boolean)
	self.enabled = enabled == true
	self:refresh()
end

function Backdrop:setDim(opacity: number)
	self.dim = math.clamp(tonumber(opacity) or 0, 0, 0.85)
	if self.dim > 0 then
		self.enabled = true
	end
	self:refresh()
end

function Backdrop:setTint(color: Color3?)
	self.tint = color
	self:_paintTint()
end

function Backdrop:setWeather(mode: string)
	local nextMode = normalizeMode(mode)
	if self.weatherMode == nextMode then
		return
	end
	self.weatherMode = nextMode
	self:_rebuildWeather()
end

function Backdrop:setDensity(density: number)
	self.density = math.clamp(tonumber(density) or 0.55, 0.1, 1)
	if self.weatherMode ~= "Off" then
		self:_rebuildWeather()
	end
end

function Backdrop:setSpeed(speed: number)
	self.speed = math.clamp(tonumber(speed) or 1, 0.2, 3)
end

function Backdrop:Destroy()
	self:_clearParticles()
	self.cleanup:clean()
end

return Backdrop

end

-- Overlays/Gate
loaders[nodes["Overlays/Gate"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Sound = require(Core.Sound)

-- Startup choreography overlays:
--   1. Key System Gate (optional key verification + Get Key + Remember Key)
--   2. Disclaimer Gate (optional terms/warning confirmation + Remember)
--   3. Splash Intro Loader (branded glass card with animated progress + steps)
local Gate = {}

local function fsRead(path: string): string?
	local isfileFn = rawget(_G, "isfile") or (getfenv and rawget(getfenv(0), "isfile"))
	local readfileFn = rawget(_G, "readfile") or (getfenv and rawget(getfenv(0), "readfile"))
	if type(isfileFn) == "function" and type(readfileFn) == "function" then
		local ok, exists = pcall(isfileFn, path)
		if ok and exists then
			local ok2, data = pcall(readfileFn, path)
			if ok2 and type(data) == "string" then
				return data
			end
		end
	end
	return nil
end

local function fsWrite(path: string, content: string)
	local writefileFn = rawget(_G, "writefile") or (getfenv and rawget(getfenv(0), "writefile"))
	local isfolderFn = rawget(_G, "isfolder") or (getfenv and rawget(getfenv(0), "isfolder"))
	local makefolderFn = rawget(_G, "makefolder") or (getfenv and rawget(getfenv(0), "makefolder"))
	if type(writefileFn) ~= "function" then return end
	local folder = string.match(path, "^(.+)/[^/]+$")
	if folder and type(makefolderFn) == "function" then
		local parts = string.split(folder, "/")
		local cur = ""
		for _, part in ipairs(parts) do
			cur = if cur == "" then part else (cur .. "/" .. part)
			local ok, ex = pcall(function() return type(isfolderFn) == "function" and isfolderFn(cur) end)
			if not (ok and ex) then
				pcall(makefolderFn, cur)
			end
		end
	end
	pcall(writefileFn, path, content)
end

local function copyClip(text: string): boolean
	local fn = rawget(_G, "setclipboard") or (getfenv and rawget(getfenv(0), "setclipboard"))
		or rawget(_G, "toclipboard") or (getfenv and rawget(getfenv(0), "toclipboard"))
	if type(fn) == "function" then
		return pcall(fn, tostring(text))
	end
	return false
end

local function makeModalHost(window, name: string, width: number)
	local glass = window.options.Acrylic == true
	local scrim = Factory.new("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = true,
		ZIndex = 90,
		Parent = window.safeArea,
		Theme = { BackgroundColor3 = "Scrim" },
	})
	local card = Factory.new("CanvasGroup", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 18),
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = if glass then 0.08 else 0,
		GroupTransparency = 1,
		ZIndex = 91,
		Parent = scrim,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.corner("XL"),
		if glass then Factory.rim() else Factory.stroke("Border", 0.2),
		Factory.padding(22, 22, 20, 22),
		Factory.list(12),
	})
	local scale = Factory.new("UIScale", { Scale = 0.94, Parent = card })

	Animations.tween(scrim, { BackgroundTransparency = 0.42 }, 0.24)
	Animations.tween(card, { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) }, 0.34, Enum.EasingStyle.Quint)
	Animations.tween(scale, { Scale = 1 }, 0.36, Enum.EasingStyle.Back)

	local function close(after: (() -> ())?)
		Animations.tween(scrim, { BackgroundTransparency = 1 }, 0.20)
		Animations.tween(card, { GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, -10) }, 0.22, Enum.EasingStyle.Quint)
		Animations.tween(scale, { Scale = 0.95 }, 0.22, Enum.EasingStyle.Quint)
		task.delay(0.24, function()
			if scrim and scrim.Parent then
				scrim:Destroy()
			end
			if after then after() end
		end)
	end

	return scrim, card, scale, close
end

local function makeGateButton(parent: Instance, order: number, label: string, iconName: string?, primary: boolean?)
	local btn = Factory.button({
		Size = UDim2.new(0, 0, 0, 34),
		BackgroundTransparency = if primary then 0 else 0.15,
		LayoutOrder = order,
		Parent = parent,
		Theme = { BackgroundColor3 = if primary then "Accent" else "SurfaceActive" },
	}, {
		Factory.fill(),
		Factory.corner("MD"),
		if primary then nil else Factory.stroke("Border", 0.4),
		Factory.padding(0, 12),
		Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	if iconName then
		Icons.create({ Icon = iconName, Color = if primary then "OnAccent" else "TextPrimary" }, 14, { LayoutOrder = 1, Parent = btn })
	end
	local lbl = Factory.text({
		Text = label,
		Typography = "Section",
		FontFace = Theme.Fonts.SemiBold,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = btn,
		Theme = { TextColor3 = if primary then "OnAccent" else "TextPrimary" },
	})
	Interact.press(btn, 0.97)
	return btn, lbl
end

local function validateKey(opts, candidate: string): (boolean, string?)
	local trimmed = string.gsub(candidate or "", "^%s*(.-)%s*$", "%1")
	if trimmed == "" then
		return false, "Please enter a key first."
	end
	if type(opts.Verify) == "function" then
		local ok, res, msg = pcall(opts.Verify, trimmed)
		if not ok then
			return false, "Verification error."
		end
		return res == true, if type(msg) == "string" then msg else (if res == true then "Key accepted!" else "Invalid key.")
	end
	if type(opts.Key) == "string" and trimmed == opts.Key then
		return true, "Key verified!"
	end
	if type(opts.Keys) == "table" then
		for _, k in ipairs(opts.Keys) do
			if tostring(k) == trimmed then
				return true, "Key verified!"
			end
		end
	end
	return false, "Invalid key. Check and try again."
end

-- Runs the Key System gate. Yields until unlocked or returns false if cancelled/destroyed.
function Gate.runKeySystem(window, opts): boolean
	if type(opts) ~= "table" then
		return true
	end
	local filePath = opts.FileName or (`{(window.options.ConfigFolder or "MacUI")}/saved_key.txt`)
	if opts.RememberKey ~= false then
		local saved = fsRead(filePath)
		if saved and saved ~= "" then
			local ok = validateKey(opts, saved)
			if ok then
				if type(opts.OnSuccess) == "function" then
					pcall(opts.OnSuccess, saved, true)
				end
				return true
			end
		end
	end

	local done = false
	local passed = false
	local scrim, card, _, close = makeModalHost(window, "MacUI_KeyGate", 380)

	local topRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = card,
	}, { Factory.list(12, true) })

	local badge = Factory.new("Frame", {
		Size = UDim2.fromOffset(38, 38),
		BackgroundTransparency = 0.84,
		LayoutOrder = 1,
		Parent = topRow,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.corner("MD"), Factory.stroke("Accent", 0.55) })
	Icons.create({ Icon = opts.Icon or "key", Color = "Accent" }, 18, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = badge,
	})

	local headText = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = topRow,
	}, { Factory.fill(), Factory.list(2, false, { VerticalAlignment = Enum.VerticalAlignment.Center }) })
	Factory.text({
		Text = opts.Title or (window.brandTitle .. " · Key System"),
		Typography = "WindowTitle",
		TextSize = 16,
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = 1,
		Parent = headText,
	})
	Factory.text({
		Text = opts.Subtitle or "Enter your access key to continue",
		Typography = "Description",
		Size = UDim2.new(1, 0, 0, 15),
		LayoutOrder = 2,
		Parent = headText,
		Theme = { TextColor3 = "TextMuted" },
	})

	if opts.Description then
		Factory.text({
			Text = opts.Description,
			Typography = "Description",
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = card,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local inputWrap = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundTransparency = 0.1,
		LayoutOrder = 3,
		Parent = card,
		Theme = { BackgroundColor3 = "Background" },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, 12),
		Factory.list(8, true),
	})
	local inputStroke = Factory.stroke("Border", 0.35)
	inputStroke.Parent = inputWrap
	Icons.create({ Icon = "lock-closed", Color = "TextMuted" }, 14, { LayoutOrder = 1, Parent = inputWrap })
	local box = Factory.new("TextBox", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		Text = "",
		PlaceholderText = opts.Placeholder or "Paste your key here...",
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Medium,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
		Parent = inputWrap,
		Theme = { TextColor3 = "TextPrimary", PlaceholderColor3 = "TextMuted" },
	}, { Factory.fill() })

	local statusLabel = Factory.text({
		Text = "",
		Typography = "Hint",
		TextSize = 12,
		Size = UDim2.new(1, 0, 0, 16),
		Visible = false,
		LayoutOrder = 4,
		Parent = card,
		Theme = { TextColor3 = "Danger" },
	})

	local btnRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Parent = card,
	}, { Factory.list(8, true) })

	local verifyBtn = makeGateButton(btnRow, 1, opts.ConfirmText or "Verify Key", "shield-check", true)
	if opts.GetKeyUrl and opts.GetKeyUrl ~= "" then
		local getBtn, getLbl = makeGateButton(btnRow, 2, opts.GetKeyText or "Get Key", "link", false)
		getBtn.Activated:Connect(function()
			Sound.play("click")
			local copied = copyClip(opts.GetKeyUrl)
			getLbl.Text = if copied then "Link Copied!" else "See Console"
			if not copied then
				print("[MacUI Key Link]", opts.GetKeyUrl)
			end
			statusLabel.Visible = true
			Theme.bind(statusLabel, { TextColor3 = "Accent" })
			statusLabel.Text = if copied then "Key link copied to clipboard." else ("Key URL: " .. tostring(opts.GetKeyUrl))
			task.delay(1.8, function()
				if getLbl and getLbl.Parent then
					getLbl.Text = opts.GetKeyText or "Get Key"
				end
			end)
		end)
	end

	local function shake()
		if Animations.reducedMotion then return end
		local offsets = { -9, 8, -6, 4, -2, 0 }
		task.spawn(function()
			for _, dx in ipairs(offsets) do
				if not card or not card.Parent then break end
				Animations.tween(card, { Position = UDim2.new(0.5, dx, 0.5, 0) }, 0.045, Enum.EasingStyle.Sine)
				task.wait(0.045)
			end
		end)
	end

	local function attempt()
		if done then return end
		local ok, msg = validateKey(opts, box.Text)
		if ok then
			Sound.play("success")
			statusLabel.Visible = true
			Theme.bind(statusLabel, { TextColor3 = "Success" })
			Theme.bind(inputStroke, { Color = "Success" })
			statusLabel.Text = msg or "Key verified!"
			if opts.RememberKey ~= false then
				fsWrite(filePath, string.gsub(box.Text, "^%s*(.-)%s*$", "%1"))
			end
			if type(opts.OnSuccess) == "function" then
				pcall(opts.OnSuccess, box.Text, false)
			end
			passed = true
			done = true
			task.delay(0.32, function()
				close()
			end)
		else
			Sound.play("error")
			statusLabel.Visible = true
			Theme.bind(statusLabel, { TextColor3 = "Danger" })
			Theme.bind(inputStroke, { Color = "Danger" })
			statusLabel.Text = msg or "Invalid key."
			shake()
		end
	end

	verifyBtn.Activated:Connect(attempt)
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed then attempt() end
	end)

	while not done and not window.destroyed and scrim.Parent do
		task.wait(0.05)
	end
	if done and passed then
		task.wait(0.28)
	end
	return passed
end

-- Runs an optional Disclaimer modal gate. Yields until accepted (or returns false if declined).
function Gate.runDisclaimer(window, opts): boolean
	if type(opts) ~= "table" then
		return true
	end
	local keyId = tostring(opts.Key or opts.Title or "default")
	local filePath = (`{(window.options.ConfigFolder or "MacUI")}/disclaimer_{string.gsub(keyId, "[^%w_%-]", "_")}.txt`)
	if opts.Remember ~= false and fsRead(filePath) == "accepted" then
		return true
	end

	local done = false
	local accepted = false
	local scrim, card, _, close = makeModalHost(window, "MacUI_DisclaimerGate", 410)

	local topRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = card,
	}, { Factory.list(10, true) })
	Icons.create({ Icon = opts.Icon or "triangle-exclamation", Color = "Warning" }, 20, { LayoutOrder = 1, Parent = topRow })
	Factory.text({
		Text = opts.Title or "Disclaimer",
		Typography = "WindowTitle",
		TextSize = 16,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
		Parent = topRow,
	}, { Factory.fill() })

	Factory.text({
		Text = opts.Content or "Please review and accept before continuing.",
		Typography = "Control",
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = card,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local btnRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = card,
	}, { Factory.list(8, true) })

	local cancelBtn = makeGateButton(btnRow, 1, opts.CancelText or "Decline", "x", false)
	local acceptBtn = makeGateButton(btnRow, 2, opts.ConfirmText or "I Understand", "check-small", true)

	acceptBtn.Activated:Connect(function()
		if done then return end
		Sound.play("success")
		if opts.Remember ~= false then
			fsWrite(filePath, "accepted")
		end
		accepted = true
		done = true
		close()
	end)
	cancelBtn.Activated:Connect(function()
		if done then return end
		Sound.play("click")
		accepted = false
		done = true
		close()
	end)

	while not done and not window.destroyed and scrim.Parent do
		task.wait(0.05)
	end
	task.wait(0.24)
	return accepted
end

-- Runs the Splash Intro Loader before the window zooms in.
function Gate.runSplash(window, opts)
	local cfg = if type(opts) == "table" then opts else {}
	local steps = cfg.Steps or {
		"Initializing MacUI engine...",
		"Loading theme & glass surfaces...",
		"Synchronizing configuration...",
		"Ready!",
	}
	local duration = math.clamp(tonumber(cfg.Duration) or 1.25, 0.35, 6)
	local scrim, card, _, close = makeModalHost(window, "MacUI_SplashLoader", 330)
	scrim.BackgroundTransparency = 1
	Animations.tween(scrim, { BackgroundTransparency = 0.58 }, 0.22)

	local iconWrap = Factory.new("Frame", {
		Size = UDim2.fromOffset(48, 48),
		BackgroundTransparency = 0.84,
		LayoutOrder = 1,
		Parent = card,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.corner("LG"), Factory.stroke("Accent", 0.5) })
	Icons.create({ Icon = cfg.Icon or "tag-sparkle", Color = "Accent" }, 22, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = iconWrap,
	})

	local titleBlock = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = card,
	}, { Factory.list(2) })
	Factory.text({
		Text = cfg.Title or window.brandTitle or "MacUI",
		Typography = "WindowTitle",
		TextSize = 18,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 1,
		Parent = titleBlock,
	})
	Factory.text({
		Text = cfg.Subtitle or (if window.brandSubtitle ~= "" then window.brandSubtitle else "Preparing interface"),
		Typography = "Description",
		Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 2,
		Parent = titleBlock,
		Theme = { TextColor3 = "TextMuted" },
	})

	local track = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 6),
		ClipsDescendants = true,
		LayoutOrder = 3,
		Parent = card,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.round() })
	local fill = Factory.new("Frame", {
		Size = UDim2.fromScale(0.06, 1),
		Parent = track,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.round() })

	local stepLabel = Factory.text({
		Text = steps[1] or "Loading...",
		Typography = "Hint",
		TextSize = 11,
		Size = UDim2.new(1, 0, 0, 15),
		LayoutOrder = 4,
		Parent = card,
		Theme = { TextColor3 = "TextSecondary" },
	})

	Sound.play("open")
	local n = math.max(1, #steps)
	local perStep = duration / n
	for i, text in ipairs(steps) do
		if window.destroyed or not scrim.Parent then break end
		stepLabel.Text = tostring(text)
		Animations.tween(fill, { Size = UDim2.fromScale(i / n, 1) }, math.max(0.14, perStep * 0.85), Enum.EasingStyle.Quint)
		task.wait(perStep)
	end
	if not window.destroyed and scrim.Parent then
		close()
		task.wait(0.24)
	end
end

return Gate

end

-- Overlays/Intro
loaders[nodes["Overlays/Intro"]] = function(script, require)
local RunService = game:GetService("RunService")

local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Sound = require(Core.Sound)

-- In-window Cinematic Intro & Real Executor Function Initializer.
-- Flow:
--   1) Hides all UI content inside window.frame so only the clean glass shell enters.
--   2) Optional fade-in/out welcome Title/Slides text intro.
--   3) Real live Function Initialization stage: probes executor environment (getgenv/getfenv/_G)
--      for every configured function/category, displaying real-time pass/fail status & score.
--   4) Smoothly fades out the intro stage and fades in all window content with existing animations.
--   5) Stores the full capability report on window.capabilities (Window:GetCapabilities / HasCapability).
local Intro = {}

export type FunctionCheck = {
	Name: string,
	Category: string?,
	Aliases: { string }?,
	Required: boolean?,
	Test: (() -> boolean)?,
}

export type Slide = {
	Eyebrow: string?,
	Title: string?,
	Subtitle: string?,
	Icon: any?,
	Hold: number?,
}

export type Options = {
	Eyebrow: string?,
	Title: string?,
	Subtitle: string?,
	Icon: any?,
	Slides: { Slide | string }?,
	Initialize: boolean?,          -- default true: run real executor function check stage
	Checks: { FunctionCheck | string }?, -- custom check list (or extends defaults when ExtraChecks used)
	ExtraChecks: { FunctionCheck | string }?,
	StepDelay: number?,            -- visual pacing per check group (default 0.11s)
	SummaryHold: number?,          -- time to show final result summary before fading out (default 0.95s)
	FadeIn: number?,
	Hold: number?,
	FadeOut: number?,
	ContentFadeIn: number?,
	Skippable: boolean?,
	Sound: boolean?,
	OnInitialized: ((any) -> ())?,
}

-- Default comprehensive executor / UNC + MacUI capability checks
local DEFAULT_CHECKS: { FunctionCheck } = {
	-- Core Environment
	{ Name = "getgenv",            Category = "Environment", Aliases = { "getgenv" } },
	{ Name = "identifyexecutor",   Category = "Environment", Aliases = { "identifyexecutor", "getexecutorname" } },
	{ Name = "gethui",             Category = "Environment", Aliases = { "gethui", "get_hidden_gui" } },
	{ Name = "cloneref",           Category = "Environment", Aliases = { "cloneref" } },

	-- HTTP & Network
	{ Name = "request",            Category = "HTTP & Web",  Aliases = { "request", "http_request", "syn.request", "http.request", "fluxus.request" } },
	{ Name = "HttpGet",            Category = "HTTP & Web",  Test = function()
		return pcall(function() return type((game :: any).HttpGet) == "function" end) and type((game :: any).HttpGet) == "function"
	end },

	-- File System (Config Manager, Auto-Load & Saved Themes)
	{ Name = "writefile",          Category = "File System", Aliases = { "writefile" } },
	{ Name = "readfile",           Category = "File System", Aliases = { "readfile" } },
	{ Name = "isfile",             Category = "File System", Aliases = { "isfile" } },
	{ Name = "isfolder",           Category = "File System", Aliases = { "isfolder" } },
	{ Name = "makefolder",         Category = "File System", Aliases = { "makefolder" } },
	{ Name = "listfiles",          Category = "File System", Aliases = { "listfiles" } },
	{ Name = "delfile",            Category = "File System", Aliases = { "delfile" } },

	-- Clipboard
	{ Name = "setclipboard",       Category = "Clipboard",   Aliases = { "setclipboard", "toclipboard", "setrbxclipboard" } },

	-- Hooks & Closures
	{ Name = "hookfunction",       Category = "Hooks",       Aliases = { "hookfunction", "replaceclosure" } },
	{ Name = "hookmetamethod",     Category = "Hooks",       Aliases = { "hookmetamethod" } },
	{ Name = "newcclosure",        Category = "Hooks",       Aliases = { "newcclosure" } },
	{ Name = "getnamecallmethod",  Category = "Hooks",       Aliases = { "getnamecallmethod" } },
	{ Name = "checkcaller",        Category = "Hooks",       Aliases = { "checkcaller" } },

	-- Memory & Metatable
	{ Name = "getgc",              Category = "Memory & GC", Aliases = { "getgc" } },
	{ Name = "getrawmetatable",    Category = "Memory & GC", Aliases = { "getrawmetatable" } },
	{ Name = "setreadonly",        Category = "Memory & GC", Aliases = { "setreadonly" } },
	{ Name = "getupvalues",        Category = "Memory & GC", Aliases = { "debug.getupvalues", "getupvalues" } },

	-- Signals & World Interaction
	{ Name = "getconnections",     Category = "Signals",     Aliases = { "getconnections", "get_signal_cons" } },
	{ Name = "firesignal",         Category = "Signals",     Aliases = { "firesignal" } },
	{ Name = "fireproximityprompt",Category = "Signals",     Aliases = { "fireproximityprompt" } },
	{ Name = "firetouchinterest",  Category = "Signals",     Aliases = { "firetouchinterest" } },

	-- Visuals & Teleport
	{ Name = "Drawing.new",        Category = "Visuals",     Aliases = { "Drawing.new" } },
	{ Name = "queue_on_teleport",  Category = "Visuals",     Aliases = { "queue_on_teleport", "syn.queue_on_teleport", "queueonteleport" } },
}

local CATEGORY_ICONS = {
	["Environment"] = "shield-check",
	["HTTP & Web"]  = "globe",
	["File System"] = "folder",
	["Clipboard"]   = "clipboard",
	["Hooks"]       = "terminal",
	["Memory & GC"] = "memory",
	["Signals"]     = "zap",
	["Visuals"]     = "eye",
}

local function getRoots(): { any }
	local roots = {}
	local okGenv, genv = pcall(function()
		local fn = rawget(_G, "getgenv") or (type(getfenv) == "function" and rawget(getfenv(0), "getgenv"))
		return if type(fn) == "function" then fn() else nil
	end)
	if okGenv and type(genv) == "table" then
		table.insert(roots, genv)
	end
	if type(getfenv) == "function" then
		local okEnv, env0 = pcall(getfenv, 0)
		if okEnv and type(env0) == "table" then
			table.insert(roots, env0)
		end
		local okEnv1, env1 = pcall(getfenv, 1)
		if okEnv1 and type(env1) == "table" and env1 ~= env0 then
			table.insert(roots, env1)
		end
	end
	table.insert(roots, _G)
	return roots
end

local function resolvePath(roots: { any }, dotPath: string): any
	local parts = string.split(dotPath, ".")
	for _, root in ipairs(roots) do
		local cur: any = root
		local ok = true
		for _, part in ipairs(parts) do
			if type(cur) == "table" then
				local s, v = pcall(function() return cur[part] end)
				if s and v ~= nil then
					cur = v
				else
					ok = false
					break
				end
			else
				ok = false
				break
			end
		end
		if ok and cur ~= nil then
			return cur
		end
	end
	return nil
end

local function detectExecutorName(roots: { any }): string
	if RunService:IsStudio() then
		return "Roblox Studio"
	end
	local idFn = resolvePath(roots, "identifyexecutor") or resolvePath(roots, "getexecutorname")
	if type(idFn) == "function" then
		local ok, name, ver = pcall(idFn)
		if ok and type(name) == "string" and name ~= "" then
			if type(ver) == "string" and ver ~= "" and not string.find(name, ver, 1, true) then
				return `{name} {ver}`
			end
			return name
		end
	end
	return "Unknown Executor"
end

-- Probe a single function spec safely without crashing on restricted environments.
function Intro.probeOne(roots: { any }, spec: FunctionCheck): (boolean, string?)
	if type(spec.Test) == "function" then
		local ok, res = pcall(spec.Test)
		if ok and res == true then
			return true, spec.Name
		end
		return false, nil
	end
	local aliases = spec.Aliases or { spec.Name }
	for _, alias in ipairs(aliases) do
		local val = resolvePath(roots, alias)
		if type(val) == "function" or (type(val) == "table" and getmetatable(val) ~= nil) then
			return true, alias
		end
	end
	return false, nil
end

local function normalizeChecks(cfg: { [string]: any }): { FunctionCheck }
	local rawList = {}
	if type(cfg.Checks) == "table" and #cfg.Checks > 0 then
		for _, item in ipairs(cfg.Checks) do
			table.insert(rawList, item)
		end
	else
		for _, item in ipairs(DEFAULT_CHECKS) do
			table.insert(rawList, item)
		end
	end
	if type(cfg.ExtraChecks) == "table" then
		for _, item in ipairs(cfg.ExtraChecks) do
			table.insert(rawList, item)
		end
	end
	local out: { FunctionCheck } = {}
	for _, item in ipairs(rawList) do
		if type(item) == "string" then
			table.insert(out, { Name = item, Category = "Custom", Aliases = { item } })
		elseif type(item) == "table" and item.Name then
			table.insert(out, {
				Name = tostring(item.Name),
				Category = tostring(item.Category or "General"),
				Aliases = item.Aliases,
				Required = item.Required == true,
				Test = item.Test,
			})
		end
	end
	return out
end

local function groupByCategory(checks: { FunctionCheck })
	local order = {}
	local groups = {}
	for _, chk in ipairs(checks) do
		local cat = chk.Category or "General"
		if not groups[cat] then
			groups[cat] = {}
			table.insert(order, cat)
		end
		table.insert(groups[cat], chk)
	end
	return order, groups
end

local function normalizeSlides(window, options: any): { Slide }
	if type(options) == "string" then
		return { { Title = options, Subtitle = window.brandSubtitle ~= "" and window.brandSubtitle or nil } }
	end
	if type(options) ~= "table" then
		return {
			{
				Eyebrow = "WELCOME",
				Title = window.brandTitle or "MacUI",
				Subtitle = if window.brandSubtitle and window.brandSubtitle ~= "" then window.brandSubtitle else nil,
				Icon = "sparkles",
			},
		}
	end
	if type(options.Slides) == "table" then
		local out = {}
		for _, item in ipairs(options.Slides) do
			if type(item) == "string" then
				table.insert(out, { Title = item })
			elseif type(item) == "table" then
				table.insert(out, item)
			end
		end
		return out
	end
	if options.Title or options.Eyebrow or options.Subtitle then
		return {
			{
				Eyebrow = options.Eyebrow,
				Title = options.Title or window.brandTitle or "MacUI",
				Subtitle = if options.Subtitle ~= nil then options.Subtitle
					elseif window.brandSubtitle and window.brandSubtitle ~= "" then window.brandSubtitle
					else nil,
				Icon = options.Icon,
				Hold = options.Hold,
			},
		}
	end
	return {
		{
			Eyebrow = "WELCOME BACK",
			Title = window.brandTitle or "MacUI",
			Subtitle = if window.brandSubtitle and window.brandSubtitle ~= "" then window.brandSubtitle else nil,
			Icon = options.Icon or "sparkles",
			Hold = options.Hold or 0.9,
		},
	}
end

-- Synchronous capability scan (useful when ReducedMotion is active or before playing intro)
function Intro.scanAll(cfg: { [string]: any }?)
	local roots = getRoots()
	local executor = detectExecutorName(roots)
	local checks = normalizeChecks(cfg or {})
	local results = {}
	local byName = {}
	local unsupported = {}
	local passed = 0
	local missingRequired = {}

	for _, chk in ipairs(checks) do
		local ok, resolvedAs = Intro.probeOne(roots, chk)
		if ok then
			passed += 1
		else
			table.insert(unsupported, chk.Name)
			if chk.Required then
				table.insert(missingRequired, chk.Name)
			end
		end
		byName[chk.Name] = ok
		byName[string.lower(chk.Name)] = ok
		table.insert(results, {
			Name = chk.Name,
			Category = chk.Category,
			Supported = ok,
			ResolvedAs = resolvedAs,
			Required = chk.Required == true,
		})
	end

	local total = #checks
	return {
		executor = executor,
		passed = passed,
		total = total,
		percent = if total > 0 then math.round((passed / total) * 100) else 100,
		results = results,
		byName = byName,
		unsupported = unsupported,
		missingRequired = missingRequired,
	}
end

function Intro.hideContent(window)
	if not window or window.destroyed then return end
	if window.sidebar and window.sidebar.Instance then
		window.sidebar.Instance.Visible = false
	end
	if window.main then
		window.main.Visible = false
	end
	if window.grip then
		window.grip.Visible = false
	end
end

local function restoreDirect(window, veil: CanvasGroup?)
	if window and not window.destroyed and window.frame then
		window._introPlaying = false
		if window.sidebar and window.sidebar.Instance then
			window.sidebar.Instance.Parent = window.frame
			window.sidebar.Instance.Visible = true
		end
		if window.main then
			window.main.Parent = window.frame
			window.main.Visible = true
		end
		if window.grip then
			window.grip.Visible = window.options.Resizable and not window.minimized and not window.maximized
		end
	end
	if veil and veil.Parent then
		veil:Destroy()
	end
end

-- Plays the full in-window Intro:
--   Hide all UI -> Welcome Text Fade In/Out -> Live Executor Function Check -> Fade Out -> Reveal UI Content!
function Intro.play(window, options: (boolean | string | Options)?, onComplete: ((any) -> ())?)
	if not window or window.destroyed then
		if onComplete then onComplete(nil) end
		return
	end

	window._introRunGen = (window._introRunGen or 0) + 1
	local myGen = window._introRunGen

	local cfg: { [string]: any } = if type(options) == "table" then options else {}
	local runInit = cfg.Initialize ~= false
	local slides = normalizeSlides(window, options)
	local fadeInDur = math.clamp(tonumber(cfg.FadeIn) or 0.44, 0.12, 2.0)
	local defaultHold = math.clamp(tonumber(cfg.Hold) or 0.90, 0.15, 6.0)
	local fadeOutDur = math.clamp(tonumber(cfg.FadeOut) or 0.34, 0.12, 2.0)
	local stepDelay = math.clamp(tonumber(cfg.StepDelay) or 0.12, 0.02, 0.6)
	local summaryHold = math.clamp(tonumber(cfg.SummaryHold) or 0.95, 0.20, 5.0)
	local contentFadeDur = math.clamp(tonumber(cfg.ContentFadeIn) or 0.40, 0.15, 1.5)
	local skippable = cfg.Skippable ~= false
	local playSound = cfg.Sound ~= false

	if Animations.reducedMotion then
		local report = if runInit then Intro.scanAll(cfg) else nil
		if report then
			window.capabilities = report
			if type(cfg.OnInitialized) == "function" then pcall(cfg.OnInitialized, report) end
		end
		restoreDirect(window, nil)
		if window._revealContent then window:_revealContent() end
		if onComplete then pcall(onComplete, report) end
		return
	end

	-- 1. Hide every piece of UI content inside window.frame
	window._introPlaying = true
	Intro.hideContent(window)

	-- 2. Mount centered IntroStage inside window.frame
	local stage = Factory.new("Frame", {
		Name = "IntroStage",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Active = true,
		ZIndex = 30,
		Parent = window.frame,
	})
	stage:SetAttribute("NoWindowDrag", false)

	local glow = Factory.new("Frame", {
		Name = "IntroGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(420, 210),
		BackgroundTransparency = 1,
		Interactable = false,
		ZIndex = 1,
		Parent = stage,
		Theme = { BackgroundColor3 = "Accent" },
	}, {
		Factory.round(),
		Factory.new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.25),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})

	local skipHint = Factory.text({
		Name = "SkipHint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(200, 16),
		Text = "Click anywhere to skip",
		Typography = "Hint",
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		Visible = skippable,
		ZIndex = 3,
		Parent = stage,
		Theme = { TextColor3 = "TextMuted" },
	})

	local skipped = false
	local skipConn: RBXScriptConnection? = nil
	if skippable then
		local clickLayer = Factory.button({
			Name = "SkipHit",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 5,
			Parent = stage,
		})
		clickLayer:SetAttribute("NoWindowDrag", true)
		skipConn = clickLayer.Activated:Connect(function()
			skipped = true
		end)
	end

	local function isAlive(): boolean
		return not window.destroyed and window._introRunGen == myGen and stage.Parent ~= nil
	end

	local function waitInterruptible(seconds: number)
		local deadline = os.clock() + seconds
		while os.clock() < deadline and isAlive() and not skipped do
			task.wait(0.025)
		end
	end

	task.spawn(function()
		waitInterruptible(0.08)
		if not isAlive() then
			if skipConn then skipConn:Disconnect() end
			if stage and stage.Parent then stage:Destroy() end
			restoreDirect(window, nil)
			return
		end

		Animations.tween(glow, { BackgroundTransparency = 0.89 }, 0.50, Enum.EasingStyle.Quint)
		if skippable then
			Animations.tween(skipHint, { TextTransparency = 0.48 }, 0.50, Enum.EasingStyle.Quint)
		end

		-- =====================================================================
		-- PHASE A: Welcome Text Slide(s) (Fade In -> Hold -> Fade Out)
		-- =====================================================================
		if #slides > 0 and not skipped then
			local slideGroup = Factory.new("CanvasGroup", {
				Name = "IntroSlide",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, 14),
				Size = UDim2.new(0.84, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				GroupTransparency = 1,
				ZIndex = 2,
				Parent = stage,
			}, {
				Factory.list(8, false, {
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
				}),
			})
			local slideScale = Factory.new("UIScale", { Scale = 0.94, Parent = slideGroup })

			local iconWrap = Factory.new("Frame", {
				Size = UDim2.fromOffset(44, 44),
				BackgroundTransparency = 0.84,
				Visible = false,
				LayoutOrder = 1,
				Parent = slideGroup,
				Theme = { BackgroundColor3 = "Accent" },
			}, { Factory.corner("LG"), Factory.stroke("Accent", 0.5) })
			local iconGlyph: TextLabel? = nil

			local eyebrowLabel = Factory.text({
				Text = "",
				Typography = "Hint",
				FontFace = Theme.Fonts.SemiBold,
				TextSize = 11,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.new(1, 0, 0, 16),
				Visible = false,
				LayoutOrder = 2,
				Parent = slideGroup,
				Theme = { TextColor3 = "Accent" },
			})
			local titleLabel = Factory.text({
				Text = "",
				Typography = "WindowTitle",
				FontFace = Theme.Fonts.SemiBold,
				TextSize = 30,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 3,
				Parent = slideGroup,
				Theme = { TextColor3 = "TextPrimary" },
			})
			local subtitleLabel = Factory.text({
				Text = "",
				Typography = "Control",
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Visible = false,
				LayoutOrder = 4,
				Parent = slideGroup,
				Theme = { TextColor3 = "TextSecondary" },
			})
			local barHolder = Factory.new("Frame", {
				Size = UDim2.new(1, 0, 0, 8),
				BackgroundTransparency = 1,
				LayoutOrder = 5,
				Parent = slideGroup,
			})
			local accentBar = Factory.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(0, 3),
				BackgroundTransparency = 0.15,
				Parent = barHolder,
				Theme = { BackgroundColor3 = "Accent" },
			}, { Factory.round() })

			for idx, slide in ipairs(slides) do
				if not isAlive() or skipped then break end
				if iconGlyph then iconGlyph:Destroy(); iconGlyph = nil end
				if slide.Icon then
					iconWrap.Visible = true
					iconGlyph = Icons.create({ Icon = slide.Icon, Color = "Accent" }, 20, {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Parent = iconWrap,
					})
				else
					iconWrap.Visible = false
				end
				local eb = if slide.Eyebrow and slide.Eyebrow ~= "" then string.upper(tostring(slide.Eyebrow)) else ""
				eyebrowLabel.Text = eb
				eyebrowLabel.Visible = eb ~= ""
				titleLabel.Text = tostring(slide.Title or "")
				titleLabel.Visible = titleLabel.Text ~= ""
				local st = if slide.Subtitle and slide.Subtitle ~= "" then tostring(slide.Subtitle) else ""
				subtitleLabel.Text = st
				subtitleLabel.Visible = st ~= ""

				slideGroup.GroupTransparency = 1
				slideGroup.Position = UDim2.new(0.5, 0, 0.5, 14)
				slideScale.Scale = 0.94
				accentBar.Size = UDim2.fromOffset(0, 3)

				if idx == 1 and playSound then Sound.play("open") end
				Animations.tween(slideGroup, { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) }, fadeInDur, Enum.EasingStyle.Quint)
				Animations.tween(slideScale, { Scale = 1 }, fadeInDur + 0.04, Enum.EasingStyle.Back)
				Animations.tween(accentBar, { Size = UDim2.fromOffset(56, 3) }, fadeInDur + 0.12, Enum.EasingStyle.Quint)
				waitInterruptible(fadeInDur)

				local holdTime = math.clamp(tonumber(slide.Hold) or defaultHold, 0.15, 6.0)
				waitInterruptible(holdTime)
				if not isAlive() then break end

				local outDur = if skipped then math.min(0.18, fadeOutDur) else fadeOutDur
				Animations.tween(slideGroup, { GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, -10) }, outDur, Enum.EasingStyle.Quint)
				Animations.tween(slideScale, { Scale = 1.03 }, outDur, Enum.EasingStyle.Quint)
				Animations.tween(accentBar, { Size = UDim2.fromOffset(0, 3) }, outDur * 0.8, Enum.EasingStyle.Quint)
				local d = os.clock() + outDur
				while os.clock() < d and isAlive() do task.wait(0.02) end
			end
			if slideGroup and slideGroup.Parent then slideGroup:Destroy() end
		end

		-- =====================================================================
		-- PHASE B: Real Live Executor Function Initialization Check
		-- =====================================================================
		local report: any = nil
		if runInit and isAlive() then
			local roots = getRoots()
			local executorName = detectExecutorName(roots)
			local checks = normalizeChecks(cfg)
			local catOrder, catGroups = groupByCategory(checks)
			local totalChecks = #checks

			local results = {}
			local byName = {}
			local unsupported = {}
			local missingRequired = {}
			local passedCount = 0
			local checkedCount = 0

			if skipped then
				-- Even when skipped, run every real probe synchronously so window.capabilities is 100% accurate!
				report = Intro.scanAll(cfg)
			else
				local glass = window.options.Acrylic == true
				local winW = math.max(260, window.size.X or 860)
				local panelWidth = math.min(540, math.max(240, math.floor(winW - 40)))
				local initGroup = Factory.new("CanvasGroup", {
					Name = "InitDiagnostic",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, 0, 0.5, 14),
					Size = UDim2.fromOffset(panelWidth, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					GroupTransparency = 1,
					ZIndex = 2,
					Parent = stage,
				}, {
					Factory.list(12, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
				})
				local initScale = Factory.new("UIScale", { Scale = 0.95, Parent = initGroup })

				-- Top heading + Executor chip
				local topHead = Factory.new("Frame", {
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					LayoutOrder = 1,
					Parent = initGroup,
				}, { Factory.list(4, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center }) })

				local execPill = Factory.new("Frame", {
					Size = UDim2.fromOffset(0, 22),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 0.84,
					LayoutOrder = 1,
					Parent = topHead,
					Theme = { BackgroundColor3 = "Accent" },
				}, { Factory.corner("SM"), Factory.stroke("Accent", 0.55), Factory.padding(0, 9), Factory.list(5, true) })
				Icons.create({ Icon = "terminal", Color = "Accent" }, 12, { LayoutOrder = 1, Parent = execPill })
				Factory.text({
					Text = string.upper(executorName),
					Typography = "Hint",
					FontFace = Theme.Fonts.SemiBold,
					TextSize = 10,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					TextTruncate = Enum.TextTruncate.None,
					LayoutOrder = 2,
					Parent = execPill,
					Theme = { TextColor3 = "Accent" },
				})

				local initTitle = Factory.text({
					Text = "Initializing Executor Functions",
					Typography = "WindowTitle",
					FontFace = Theme.Fonts.SemiBold,
					TextSize = 21,
					TextXAlignment = Enum.TextXAlignment.Center,
					Size = UDim2.new(1, 0, 0, 26),
					LayoutOrder = 2,
					Parent = topHead,
					Theme = { TextColor3 = "TextPrimary" },
				})

				local initSub = Factory.text({
					Text = `Probing {totalChecks} executor APIs...`,
					Typography = "Description",
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Center,
					Size = UDim2.new(1, 0, 0, 16),
					LayoutOrder = 3,
					Parent = topHead,
					Theme = { TextColor3 = "TextSecondary" },
				})

				-- Progress Bar + Live Counter Row
				local progWrap = Factory.new("Frame", {
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					LayoutOrder = 2,
					Parent = initGroup,
				}, { Factory.list(5) })

				local progMeta = Factory.new("Frame", {
					Size = UDim2.new(1, 0, 0, 16),
					BackgroundTransparency = 1,
					LayoutOrder = 1,
					Parent = progWrap,
				}, { Factory.list(6, true) })
				local liveCheckLbl = Factory.text({
					Text = "Starting environment probe...",
					Typography = "Hint",
					TextSize = 11,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 1,
					Parent = progMeta,
					Theme = { TextColor3 = "TextMuted" },
				}, { Factory.fill() })
				local scoreLbl = Factory.text({
					Text = `0/{totalChecks}  ·  0%`,
					Typography = "Hint",
					FontFace = Theme.Fonts.SemiBold,
					TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Right,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					LayoutOrder = 2,
					Parent = progMeta,
					Theme = { TextColor3 = "Accent" },
				})

				local progTrack = Factory.new("Frame", {
					Size = UDim2.new(1, 0, 0, 5),
					ClipsDescendants = true,
					LayoutOrder = 2,
					Parent = progWrap,
					Theme = { BackgroundColor3 = "SurfaceActive" },
				}, { Factory.round() })
				local progFill = Factory.new("Frame", {
					Size = UDim2.fromScale(0.02, 1),
					Parent = progTrack,
					Theme = { BackgroundColor3 = "Accent" },
				}, { Factory.round() })

				-- 2-Column Live Category Checklist Grid
				local gridHost = Factory.new("Frame", {
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					LayoutOrder = 3,
					Parent = initGroup,
				})
				local cols = if panelWidth >= 370 then 2 else 1
				local gap = 8
				local cellW = math.floor((panelWidth - gap * (cols - 1)) / cols)
				Factory.new("UIGridLayout", {
					CellPadding = UDim2.fromOffset(gap, 7),
					CellSize = UDim2.fromOffset(cellW, 42),
					SortOrder = Enum.SortOrder.LayoutOrder,
					Parent = gridHost,
				})

				local catCards = {}
				for idx, catName in ipairs(catOrder) do
					local items = catGroups[catName]
					local cFrame = Factory.new("Frame", {
						Name = "Cat_" .. catName,
						BackgroundTransparency = if glass then 0.34 else 0.08,
						LayoutOrder = idx,
						Parent = gridHost,
						Theme = { BackgroundColor3 = "Surface" },
					}, {
						Factory.corner("MD"),
						Factory.padding(0, 10),
						Factory.list(8, true),
					})
					local cStroke = Factory.stroke("Border", 0.55)
					cStroke.Parent = cFrame
					local cIcon = Icons.create({ Icon = CATEGORY_ICONS[catName] or "terminal", Color = "TextMuted" }, 14, { LayoutOrder = 1, Parent = cFrame })
					local textCol = Factory.new("Frame", {
						Size = UDim2.fromScale(0, 1),
						BackgroundTransparency = 1,
						LayoutOrder = 2,
						Parent = cFrame,
					}, { Factory.fill(), Factory.list(1, false, { VerticalAlignment = Enum.VerticalAlignment.Center }) })
					Factory.text({
						Text = catName,
						Typography = "Section",
						FontFace = Theme.Fonts.SemiBold,
						TextSize = 12,
						Size = UDim2.new(1, 0, 0, 15),
						LayoutOrder = 1,
						Parent = textCol,
						Theme = { TextColor3 = "TextPrimary" },
					})
					local detailLbl = Factory.text({
						Text = `Waiting ({#items})`,
						Typography = "Hint",
						TextSize = 10,
						Size = UDim2.new(1, 0, 0, 13),
						LayoutOrder = 2,
						Parent = textCol,
						Theme = { TextColor3 = "TextMuted" },
					})
					local statusBadge = Icons.create({ Icon = "circle", Color = "TextMuted" }, 14, {
						TextTransparency = 0.55,
						LayoutOrder = 3,
						Parent = cFrame,
					})
					catCards[catName] = { frame = cFrame, stroke = cStroke, icon = cIcon, detail = detailLbl, badge = statusBadge }
				end

				-- Fade In Diagnostic Panel
				Animations.tween(initGroup, { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) }, 0.36, Enum.EasingStyle.Quint)
				Animations.tween(initScale, { Scale = 1 }, 0.40, Enum.EasingStyle.Back)
				waitInterruptible(0.28)

				-- Execute REAL probes category-by-category & animate each card live!
				for _, catName in ipairs(catOrder) do
					if not isAlive() then break end
					local items = catGroups[catName]
					local card = catCards[catName]
					local catPassed = 0
					local catMissing = {}

					if not skipped and card then
						Theme.bind(card.stroke, { Color = "Accent" })
						card.stroke.Transparency = 0.25
						Icons.tint(card.icon, "Accent")
						card.detail.Text = "Checking..."
					end

					for _, chk in ipairs(items) do
						local ok, resolvedAs = Intro.probeOne(roots, chk)
						checkedCount += 1
						if ok then
							passedCount += 1
							catPassed += 1
						else
							table.insert(unsupported, chk.Name)
							table.insert(catMissing, chk.Name)
							if chk.Required then
								table.insert(missingRequired, chk.Name)
							end
						end
						byName[chk.Name] = ok
						byName[string.lower(chk.Name)] = ok
						table.insert(results, {
							Name = chk.Name,
							Category = catName,
							Supported = ok,
							ResolvedAs = resolvedAs,
							Required = chk.Required == true,
						})

						if not skipped then
							liveCheckLbl.Text = if ok then `✓  {chk.Name} supported` else `✕  {chk.Name} unavailable`
							local pct = if totalChecks > 0 then math.round((checkedCount / totalChecks) * 100) else 100
							scoreLbl.Text = `{passedCount}/{totalChecks}  ·  {pct}%`
							Animations.tween(progFill, { Size = UDim2.fromScale(math.clamp(checkedCount / math.max(1, totalChecks), 0.02, 1), 1) }, 0.14, Enum.EasingStyle.Quint)
						end
					end

					if not skipped and card then
						local allOk = (catPassed == #items)
						local noneOk = (catPassed == 0)
						local stateColor = if allOk then "Success" elseif noneOk then "Danger" else "Warning"
						local badgeIcon = if allOk then "circle-check" elseif noneOk then "circle-x" else "triangle-exclamation"

						Theme.bind(card.stroke, { Color = stateColor })
						card.stroke.Transparency = 0.45
						Icons.tint(card.icon, stateColor)
						card.badge.Text = Icons.name(badgeIcon)
						Icons.tint(card.badge, stateColor)
						card.badge.TextTransparency = 0
						card.detail.Text = if allOk
							then `{catPassed}/{#items} supported`
							elseif noneOk then `0/{#items} unsupported`
							else `{catPassed}/{#items} · missing {catMissing[1]}`
						Theme.bind(card.detail, { TextColor3 = if allOk then "Success" elseif noneOk then "Danger" else "Warning" })
						waitInterruptible(stepDelay)
					end
				end

				local finalPct = if totalChecks > 0 then math.round((passedCount / totalChecks) * 100) else 100
				report = {
					executor = executorName,
					passed = passedCount,
					total = totalChecks,
					percent = finalPct,
					results = results,
					byName = byName,
					unsupported = unsupported,
					missingRequired = missingRequired,
				}

				if isAlive() and not skipped then
					local allGood = (passedCount == totalChecks)
					local finalColor = if allGood then "Success" elseif #missingRequired > 0 then "Danger" elseif passedCount > 0 then "Warning" else "Danger"
					Theme.bind(progFill, { BackgroundColor3 = finalColor })
					Theme.bind(scoreLbl, { TextColor3 = finalColor })
					initTitle.Text = if allGood then "All Functions Supported" else "Initialization Complete"
					initSub.Text = if allGood
						then `{executorName} · {passedCount}/{totalChecks} APIs ready ({finalPct}%)`
						else `{executorName} · {passedCount}/{totalChecks} supported ({#unsupported} fallback)`
					liveCheckLbl.Text = if #unsupported == 0
						then "All features unlocked!"
						else `Unavailable: {table.concat(unsupported, ", ")}`
					if playSound then
						Sound.play(if allGood or passedCount >= math.floor(totalChecks * 0.6) then "success" else "notify")
					end
					waitInterruptible(summaryHold)
				end

				-- Fade Out Diagnostic Panel
				if isAlive() then
					local outDur = if skipped then 0.16 else fadeOutDur
					Animations.tween(initGroup, { GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, -10) }, outDur, Enum.EasingStyle.Quint)
					Animations.tween(initScale, { Scale = 1.03 }, outDur, Enum.EasingStyle.Quint)
					local d = os.clock() + outDur
					while os.clock() < d and isAlive() do task.wait(0.02) end
				end
				if initGroup and initGroup.Parent then initGroup:Destroy() end
			end

			if report then
				window.capabilities = report
				if type(cfg.OnInitialized) == "function" then
					pcall(cfg.OnInitialized, report)
				end
			end
		end

		-- Clean up glow, skip hint & IntroStage
		if skipConn then skipConn:Disconnect() end
		if isAlive() then
			Animations.tween(glow, { BackgroundTransparency = 1 }, 0.22, Enum.EasingStyle.Quint)
			Animations.tween(skipHint, { TextTransparency = 1 }, 0.18, Enum.EasingStyle.Quint)
			task.wait(0.14)
		end
		if stage and stage.Parent then
			stage:Destroy()
		end

		if window.destroyed or window._introRunGen ~= myGen then
			restoreDirect(window, nil)
			return
		end

		-- =====================================================================
		-- PHASE C: Fade-In ALL Window Content + Existing Staggered Reveal!
		-- =====================================================================
		if window.frame.Parent ~= window.root then
			window.frame.Parent = window.root
			window.fade.Position = UDim2.fromScale(0.5, 0.5)
			if window.fadeScale then window.fadeScale.Scale = 1 end
		end

		local veil = Factory.new("CanvasGroup", {
			Name = "IntroContentReveal",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			ZIndex = 2,
			Parent = window.frame,
		}, { Factory.corner("Window") })

		if window.sidebar and window.sidebar.Instance then
			window.sidebar.Instance.Parent = veil
			window.sidebar.Instance.Visible = true
		end
		if window.main then
			window.main.Parent = veil
			window.main.Visible = true
		end
		window:_apply(false)

		Animations.tween(veil, { GroupTransparency = 0 }, contentFadeDur, Enum.EasingStyle.Quint)
		if window._revealContent then
			window:_revealContent()
		end

		task.delay(contentFadeDur + 0.04, function()
			if window.destroyed then
				if veil and veil.Parent then veil:Destroy() end
				return
			end
			restoreDirect(window, veil)
			if window.sidebar and window.sidebar._placePill then
				window.sidebar:_placePill(false)
			end
			if onComplete then
				pcall(onComplete, report)
			end
		end)
	end)
end

return Intro

end

-- Components/Log
loaders[nodes["Components/Log"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Sound = require(Core.Sound)

-- Live Activity Console: timestamped feed with level color pills (Info/Success/Warn/Error),
-- instant search filter, level filters, Copy to clipboard, Clear, and auto-scroll.
local Log = {}
Log.__index = Log

local LEVEL_META = {
	info    = { label = "INFO", color = "Accent" },
	success = { label = "OK",   color = "Success" },
	warn    = { label = "WARN", color = "Warning" },
	warning = { label = "WARN", color = "Warning" },
	error   = { label = "ERR",  color = "Danger" },
	err     = { label = "ERR",  color = "Danger" },
}

local function normalizeLevel(lvl: string?): string
	local k = string.lower(tostring(lvl or "info"))
	if k == "warning" then return "warn" end
	if k == "err" or k == "danger" then return "error" end
	if LEVEL_META[k] then return k end
	return "info"
end

local function copyClip(text: string): boolean
	local fn = rawget(_G, "setclipboard") or (getfenv and rawget(getfenv(0), "setclipboard"))
		or rawget(_G, "toclipboard") or (getfenv and rawget(getfenv(0), "toclipboard"))
	if type(fn) == "function" then
		return pcall(fn, text)
	end
	return false
end

function Log.new(ctx, parent: Instance, options)
	options = options or {}
	local glass = ctx and ctx.glass == true
	local self = setmetatable({
		ctx = ctx,
		options = options,
		cleanup = Cleanup.new(),
		entries = {},
		maxEntries = math.max(10, tonumber(options.MaxEntries) or 200),
		filterLevel = "all",
		searchQuery = "",
		height = math.max(120, tonumber(options.Height) or 220),
		autoScroll = options.AutoScroll ~= false,
		rows = {},
	}, Log)

	local root = self.cleanup:add(Factory.new("Frame", {
		Name = options.Name or "LogConsole",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
		LayoutOrder = options.LayoutOrder or 0,
		Parent = parent,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.corner("Card"),
		if glass then Factory.rim() else Factory.stroke("Border", 0.3),
		Factory.padding(12, 14, 12, 14),
		Factory.list(8),
	}))
	self.Instance = root

	-- Header row: icon + title + count badge + Copy / Clear buttons
	local head = Factory.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = root,
	}, { Factory.list(8, true) })

	local headLeft = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = head,
	}, { Factory.fill(), Factory.list(7, true) })

	Icons.create({ Icon = options.Icon or "terminal", Color = "Accent" }, 14, { LayoutOrder = 1, Parent = headLeft })
	self.titleLabel = Factory.text({
		Text = options.Title or "Live Console",
		Typography = "Feature",
		FontFace = Theme.Fonts.SemiBold,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = headLeft,
	})

	local countPill = Factory.new("Frame", {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.25,
		LayoutOrder = 3,
		Parent = headLeft,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("SM"), Factory.padding(0, 6) })
	self.countLabel = Factory.text({
		Text = "0",
		Typography = "Hint",
		TextSize = 11,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Parent = countPill,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local function makeMiniBtn(order: number, icon: string, text: string, danger: boolean?)
		local b = Factory.button({
			Size = UDim2.fromOffset(0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = if danger then 0.85 else 0.3,
			LayoutOrder = order,
			Parent = head,
			Theme = { BackgroundColor3 = if danger then "Danger" else "SurfaceActive" },
		}, {
			Factory.corner("SM"),
			Factory.stroke(if danger then "Danger" else "Border", 0.5),
			Factory.padding(0, 8),
			Factory.list(4, true),
		})
		Icons.create({ Icon = icon, Color = if danger then "Danger" else "TextSecondary" }, 12, { LayoutOrder = 1, Parent = b })
		local l = Factory.text({
			Text = text,
			Typography = "Hint",
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = b,
			Theme = { TextColor3 = if danger then "Danger" else "TextPrimary" },
		})
		Interact.press(b, 0.95, self.cleanup)
		return b, l
	end

	local copyBtn, copyLbl = makeMiniBtn(2, "copy", "Copy", false)
	local clearBtn = makeMiniBtn(3, "delete", "Clear", true)

	self.cleanup:connect(copyBtn.Activated, function()
		Sound.play("click")
		local out = {}
		for _, e in ipairs(self:_filtered()) do
			local meta = LEVEL_META[e.level] or LEVEL_META.info
			table.insert(out, string.format("[%s] [%s] %s", e.time, meta.label, e.message))
		end
		local joined = table.concat(out, "\n")
		local ok = copyClip(joined)
		copyLbl.Text = if ok then "Copied!" else "Printed"
		if not ok then print(joined) end
		task.delay(1.4, function()
			if copyLbl and copyLbl.Parent then copyLbl.Text = "Copy" end
		end)
	end)

	self.cleanup:connect(clearBtn.Activated, function()
		Sound.play("click")
		self:Clear()
	end)

	-- Toolbar: search box + level filter pills
	local tools = Factory.new("Frame", {
		Name = "Toolbar",
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = root,
	}, { Factory.list(6, true) })

	local searchWrap = Factory.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundTransparency = if glass then 0.3 else 0.08,
		LayoutOrder = 1,
		Parent = tools,
		Theme = { BackgroundColor3 = "Background" },
	}, {
		Factory.fill(),
		Factory.corner("SM"),
		Factory.stroke("Border", 0.45),
		Factory.padding(0, 8),
		Factory.list(6, true),
	})
	Icons.create({ Icon = "search", Color = "TextMuted" }, 12, { LayoutOrder = 1, Parent = searchWrap })
	local searchBox = Factory.new("TextBox", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		Text = "",
		PlaceholderText = "Filter logs...",
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Regular,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
		Parent = searchWrap,
		Theme = { TextColor3 = "TextPrimary", PlaceholderColor3 = "TextMuted" },
	}, { Factory.fill() })
	self.searchBox = searchBox

	local filterDefs = {
		{ key = "all",     label = "All",  color = "Accent" },
		{ key = "info",    label = "Info", color = "Accent" },
		{ key = "success", label = "OK",   color = "Success" },
		{ key = "warn",    label = "Warn", color = "Warning" },
		{ key = "error",   label = "Err",  color = "Danger" },
	}
	local filterButtons = {}
	local function paintFilters()
		for _, item in ipairs(filterButtons) do
			local active = self.filterLevel == item.key
			Interact.recolor(item.btn, { BackgroundColor3 = if active then item.color else "SurfaceActive" }, Theme.Motion.Hover)
			Animations.tween(item.btn, { BackgroundTransparency = if active then 0.80 else 0.45 }, Theme.Motion.Hover)
			Interact.recolor(item.lbl, { TextColor3 = if active then item.color else "TextSecondary" }, Theme.Motion.Hover)
			Interact.recolor(item.stroke, { Color = if active then item.color else "Border" }, Theme.Motion.Hover)
		end
	end
	for idx, def in ipairs(filterDefs) do
		local fb = Factory.button({
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.45,
			LayoutOrder = idx + 1,
			Parent = tools,
			Theme = { BackgroundColor3 = "SurfaceActive" },
		}, { Factory.corner("SM"), Factory.padding(0, 8) })
		local st = Factory.stroke("Border", 0.55)
		st.Parent = fb
		local fl = Factory.text({
			Text = def.label,
			Typography = "Hint",
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			Parent = fb,
			Theme = { TextColor3 = "TextSecondary" },
		})
		Interact.press(fb, 0.95, self.cleanup)
		table.insert(filterButtons, { key = def.key, color = def.color, btn = fb, lbl = fl, stroke = st })
		self.cleanup:connect(fb.Activated, function()
			Sound.play("click")
			self.filterLevel = def.key
			paintFilters()
			self:_render()
		end)
	end
	paintFilters()

	self.cleanup:connect(searchBox:GetPropertyChangedSignal("Text"), function()
		self.searchQuery = string.lower(searchBox.Text or "")
		self:_render()
	end)

	-- Scrollable log feed container
	local feedBox = Factory.new("Frame", {
		Name = "FeedBox",
		Size = UDim2.new(1, 0, 0, self.height),
		BackgroundTransparency = if glass then 0.28 else 0.06,
		ClipsDescendants = true,
		LayoutOrder = 3,
		Parent = root,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.corner("MD"), Factory.stroke("Border", 0.45) })

	self.scroller = Factory.new("ScrollingFrame", {
		Name = "Entries",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ScrollBarImageTransparency = 0.35,
		Parent = feedBox,
		Theme = { ScrollBarImageColor3 = "Border" },
	}, {
		Factory.padding(8, 10, 8, 10),
		Factory.list(4),
	})

	self.emptyLabel = Factory.text({
		Text = "No log entries yet.",
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 42),
		Parent = self.scroller,
		Theme = { TextColor3 = "TextMuted" },
	})

	if type(options.InitialEntries) == "table" then
		for _, item in ipairs(options.InitialEntries) do
			if type(item) == "table" then
				self:Push(item.Message or item.Text or "", item.Level)
			else
				self:Push(tostring(item), "info")
			end
		end
	end

	return self
end

function Log:_filtered()
	local out = {}
	local q = self.searchQuery
	local lvl = self.filterLevel
	for _, entry in ipairs(self.entries) do
		local okLvl = (lvl == "all") or (entry.level == lvl)
		local okQ = (q == "") or (string.find(entry.lower, q, 1, true) ~= nil)
		if okLvl and okQ then
			table.insert(out, entry)
		end
	end
	return out
end

function Log:_makeRow(entry, order: number)
	local meta = LEVEL_META[entry.level] or LEVEL_META.info
	local row = Factory.new("Frame", {
		Name = "Row" .. tostring(order),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = self.scroller,
	}, {
		Factory.list(7, true, { VerticalAlignment = Enum.VerticalAlignment.Center }),
	})

	Factory.text({
		Text = entry.time,
		Typography = "Hint",
		TextSize = 11,
		Size = UDim2.fromOffset(52, 18),
		LayoutOrder = 1,
		Parent = row,
		Theme = { TextColor3 = "TextMuted" },
	})

	local badge = Factory.new("Frame", {
		Size = UDim2.fromOffset(42, 18),
		BackgroundTransparency = 0.82,
		LayoutOrder = 2,
		Parent = row,
		Theme = { BackgroundColor3 = meta.color },
	}, { Factory.corner("XS") })
	Factory.text({
		Text = meta.label,
		Typography = "Hint",
		FontFace = Theme.Fonts.SemiBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		TextTruncate = Enum.TextTruncate.None,
		Parent = badge,
		Theme = { TextColor3 = meta.color },
	})

	Factory.text({
		Text = entry.message,
		Typography = "Control",
		TextSize = 12,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Size = UDim2.fromScale(0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Parent = row,
		Theme = { TextColor3 = "TextPrimary" },
	}, { Factory.fill() })

	return row
end

function Log:_render()
	for _, r in ipairs(self.rows) do
		if r and r.Parent then r:Destroy() end
	end
	table.clear(self.rows)

	local visible = self:_filtered()
	self.countLabel.Text = if #visible == #self.entries
		then tostring(#self.entries)
		else `{#visible}/{#self.entries}`
	self.emptyLabel.Visible = #visible == 0
	self.emptyLabel.Text = if #self.entries == 0 then "No log entries yet." else "No logs match the current filter."

	for idx, entry in ipairs(visible) do
		table.insert(self.rows, self:_makeRow(entry, idx))
	end

	if self.autoScroll and #visible > 0 then
		task.defer(function()
			if self.scroller and self.scroller.Parent then
				local maxY = math.max(0, self.scroller.AbsoluteCanvasSize.Y - self.scroller.AbsoluteWindowSize.Y)
				self.scroller.CanvasPosition = Vector2.new(0, maxY)
			end
		end)
	end
end

function Log:Push(message: string, level: string?)
	local lvl = normalizeLevel(level)
	local text = tostring(message or "")
	local entry = {
		time = os.date("%H:%M:%S"),
		level = lvl,
		message = text,
		lower = string.lower(text .. " " .. lvl),
	}
	table.insert(self.entries, entry)
	while #self.entries > self.maxEntries do
		table.remove(self.entries, 1)
	end
	self:_render()
	return entry
end

function Log:Info(msg: string) return self:Push(msg, "info") end
function Log:Success(msg: string) return self:Push(msg, "success") end
function Log:Warn(msg: string) return self:Push(msg, "warn") end
function Log:Error(msg: string) return self:Push(msg, "error") end

function Log:Clear()
	table.clear(self.entries)
	self:_render()
end

function Log:Get()
	return table.clone(self.entries)
end

function Log:SetMaxEntries(maxCount: number)
	self.maxEntries = math.max(10, math.round(tonumber(maxCount) or 200))
	while #self.entries > self.maxEntries do
		table.remove(self.entries, 1)
	end
	self:_render()
end

function Log:SetTitle(title: string)
	self.titleLabel.Text = tostring(title or "")
end

function Log:Destroy()
	self.cleanup:clean()
end

return Log

end

-- Components/Table
loaders[nodes["Components/Table"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Sound = require(Core.Sound)

-- Searchable & Sortable Data Table component.
-- Columns: { { Key = "name", Title = "Name", Width = 0.4?, Align = "Left"|"Center"|"Right"?, Sortable = true? }, ... }
local Table = {}
Table.__index = Table

local function normalizeColumns(cols)
	local out = {}
	for i, c in ipairs(cols or {}) do
		if type(c) == "string" then
			table.insert(out, { Key = c, Title = c, Sortable = true, Align = "Left" })
		elseif type(c) == "table" then
			local key = c.Key or c.Id or c.Title or tostring(i)
			table.insert(out, {
				Key = key,
				Title = c.Title or key,
				Width = c.Width,
				Align = c.Align or "Left",
				Sortable = c.Sortable ~= false,
			})
		end
	end
	return out
end

local function xAlign(name: string?): Enum.TextXAlignment
	if name == "Right" then return Enum.TextXAlignment.Right end
	if name == "Center" then return Enum.TextXAlignment.Center end
	return Enum.TextXAlignment.Left
end

function Table.new(ctx, parent: Instance, options)
	options = options or {}
	local glass = ctx and ctx.glass == true
	local self = setmetatable({
		ctx = ctx,
		options = options,
		cleanup = Cleanup.new(),
		columns = normalizeColumns(options.Columns),
		rows = {},
		sortKey = options.SortBy,
		sortAsc = options.SortAscending ~= false,
		searchQuery = "",
		maxHeight = math.max(120, tonumber(options.MaxHeight or options.Height) or 230),
		onRowClick = options.OnRowClick,
		rowFrames = {},
		headerWidgets = {},
	}, Table)

	local root = self.cleanup:add(Factory.new("Frame", {
		Name = options.Name or "DataTable",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
		LayoutOrder = options.LayoutOrder or 0,
		Parent = parent,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.corner("Card"),
		if glass then Factory.rim() else Factory.stroke("Border", 0.3),
		Factory.padding(12, 14, 12, 14),
		Factory.list(8),
	}))
	self.Instance = root

	-- Header bar: Title + count + search box
	local topBar = Factory.new("Frame", {
		Name = "TopBar",
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = root,
	}, { Factory.list(8, true) })

	local titleGroup = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = topBar,
	}, { Factory.fill(), Factory.list(7, true) })

	Icons.create({ Icon = options.Icon or "grid", Color = "Accent" }, 14, { LayoutOrder = 1, Parent = titleGroup })
	self.titleLabel = Factory.text({
		Text = options.Title or "Data Table",
		Typography = "Feature",
		FontFace = Theme.Fonts.SemiBold,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = titleGroup,
	})
	local countPill = Factory.new("Frame", {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.25,
		LayoutOrder = 3,
		Parent = titleGroup,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("SM"), Factory.padding(0, 6) })
	self.countLabel = Factory.text({
		Text = "0",
		Typography = "Hint",
		TextSize = 11,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Parent = countPill,
		Theme = { TextColor3 = "TextSecondary" },
	})

	if options.Searchable ~= false then
		local searchWrap = Factory.new("Frame", {
			Size = UDim2.fromOffset(170, 26),
			BackgroundTransparency = if glass then 0.3 else 0.08,
			LayoutOrder = 2,
			Parent = topBar,
			Theme = { BackgroundColor3 = "Background" },
		}, {
			Factory.corner("SM"),
			Factory.stroke("Border", 0.45),
			Factory.padding(0, 8),
			Factory.list(5, true),
		})
		Icons.create({ Icon = "search", Color = "TextMuted" }, 12, { LayoutOrder = 1, Parent = searchWrap })
		local box = Factory.new("TextBox", {
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			Text = "",
			PlaceholderText = options.SearchPlaceholder or "Search rows...",
			ClearTextOnFocus = false,
			FontFace = Theme.Fonts.Regular,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 2,
			Parent = searchWrap,
			Theme = { TextColor3 = "TextPrimary", PlaceholderColor3 = "TextMuted" },
		}, { Factory.fill() })
		self.searchBox = box
		self.cleanup:connect(box:GetPropertyChangedSignal("Text"), function()
			self.searchQuery = string.lower(box.Text or "")
			self:_redraw()
		end)
	end

	-- Table outer box
	local box = Factory.new("Frame", {
		Name = "TableBox",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = if glass then 0.28 else 0.06,
		ClipsDescendants = true,
		LayoutOrder = 2,
		Parent = root,
		Theme = { BackgroundColor3 = "Background" },
	}, {
		Factory.corner("MD"),
		Factory.stroke("Border", 0.45),
		Factory.list(0),
	})

	self.headerRow = Factory.new("Frame", {
		Name = "HeaderRow",
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = if glass then 0.45 else 0.15,
		LayoutOrder = 1,
		Parent = box,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.padding(0, 10),
		Factory.list(8, true),
	})

	Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundTransparency = 0.45,
		LayoutOrder = 2,
		Parent = box,
		Theme = { BackgroundColor3 = "Border" },
	})

	self.scroller = Factory.new("ScrollingFrame", {
		Name = "Rows",
		Size = UDim2.new(1, 0, 0, self.maxHeight),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ScrollBarImageTransparency = 0.35,
		LayoutOrder = 3,
		Parent = box,
		Theme = { ScrollBarImageColor3 = "Border" },
	}, {
		Factory.list(0),
	})

	self.emptyLabel = Factory.text({
		Text = "No matching rows.",
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 44),
		Parent = self.scroller,
		Theme = { TextColor3 = "TextMuted" },
	})

	self:_rebuildHeaders()
	if type(options.Rows) == "table" then
		self:SetRows(options.Rows)
	else
		self:_redraw()
	end

	return self
end

function Table:_colWeights()
	local n = math.max(1, #self.columns)
	local totalFixed = 0
	local unspecified = 0
	for _, c in ipairs(self.columns) do
		if type(c.Width) == "number" and c.Width > 0 and c.Width <= 1 then
			totalFixed += c.Width
		else
			unspecified += 1
		end
	end
	local rem = math.max(0.1, 1 - totalFixed)
	local weights = {}
	for i, c in ipairs(self.columns) do
		if type(c.Width) == "number" and c.Width > 0 and c.Width <= 1 then
			weights[i] = c.Width
		else
			weights[i] = rem / math.max(1, unspecified)
		end
	end
	return weights
end

function Table:_rebuildHeaders()
	for _, w in ipairs(self.headerWidgets) do
		if w and w.Parent then w:Destroy() end
	end
	table.clear(self.headerWidgets)

	local weights = self:_colWeights()
	for i, col in ipairs(self.columns) do
		local w = weights[i] or (1 / math.max(1, #self.columns))
		local btn = Factory.button({
			Name = "Col_" .. col.Key,
			Size = UDim2.new(w, -8, 1, 0),
			BackgroundTransparency = 1,
			LayoutOrder = i,
			Parent = self.headerRow,
		}, {
			Factory.list(4, true, {
				HorizontalAlignment = if col.Align == "Right" then Enum.HorizontalAlignment.Right
					elseif col.Align == "Center" then Enum.HorizontalAlignment.Center
					else Enum.HorizontalAlignment.Left,
			}),
		})
		local lbl = Factory.text({
			Text = col.Title,
			Typography = "Hint",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 1,
			Parent = btn,
			Theme = { TextColor3 = if self.sortKey == col.Key then "Accent" else "TextSecondary" },
		})
		local chevron = Icons.create({
			Icon = if self.sortAsc then "chevron-small-up" else "chevron-small-down",
			Color = "Accent",
		}, 12, {
			Visible = self.sortKey == col.Key,
			LayoutOrder = 2,
			Parent = btn,
		})
		if col.Sortable then
			btn.Activated:Connect(function()
				Sound.play("click")
				if self.sortKey == col.Key then
					self.sortAsc = not self.sortAsc
				else
					self.sortKey = col.Key
					self.sortAsc = true
				end
				self:_rebuildHeaders()
				self:_redraw()
			end)
		end
		table.insert(self.headerWidgets, btn)
		local _ = lbl
		local _c = chevron
	end
end

function Table:_cellValue(row, col, colIdx: number): any
	if type(row) ~= "table" then return "" end
	local v = row[col.Key]
	if v == nil then v = row[colIdx] end
	return v
end

function Table:_redraw()
	for _, r in ipairs(self.rowFrames) do
		if r and r.Parent then r:Destroy() end
	end
	table.clear(self.rowFrames)

	local q = self.searchQuery
	local list = {}
	for origIdx, row in ipairs(self.rows) do
		local keep = true
		if q ~= "" then
			keep = false
			for ci, col in ipairs(self.columns) do
				local val = self:_cellValue(row, col, ci)
				if val ~= nil and string.find(string.lower(tostring(val)), q, 1, true) then
					keep = true
					break
				end
			end
		end
		if keep then
			table.insert(list, { idx = origIdx, row = row })
		end
	end

	if self.sortKey then
		local sortCol, sortIdx
		for ci, col in ipairs(self.columns) do
			if col.Key == self.sortKey then
				sortCol, sortIdx = col, ci
				break
			end
		end
		if sortCol then
			local asc = self.sortAsc
			table.sort(list, function(a, b)
				local av = self:_cellValue(a.row, sortCol, sortIdx)
				local bv = self:_cellValue(b.row, sortCol, sortIdx)
				local an = tonumber(av)
				local bn = tonumber(bv)
				if an and bn then
					return if asc then an < bn else an > bn
				end
				local as = string.lower(tostring(av or ""))
				local bs = string.lower(tostring(bv or ""))
				return if asc then as < bs else as > bs
			end)
		end
	end

	self.countLabel.Text = if #list == #self.rows then tostring(#self.rows) else `{#list}/{#self.rows}`
	self.emptyLabel.Visible = #list == 0
	self.emptyLabel.Text = if #self.rows == 0 then "No rows yet." else "No rows match your search."

	local weights = self:_colWeights()
	for order, item in ipairs(list) do
		local even = (order % 2 == 0)
		local rowBtn = Factory.button({
			Name = "Row_" .. tostring(order),
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundTransparency = if even then 0.72 else 1,
			LayoutOrder = order,
			Parent = self.scroller,
			Theme = { BackgroundColor3 = "SurfaceHover" },
		}, {
			Factory.padding(0, 10),
			Factory.list(8, true),
		})
		Interact.fill(rowBtn, {
			Idle = { "SurfaceHover", if even then 0.72 else 1 },
			Hover = { "SurfaceHover", 0.25 },
			Press = { "SurfaceActive", 0.15 },
		})

		for ci, col in ipairs(self.columns) do
			local val = self:_cellValue(item.row, col, ci)
			local w = weights[ci] or (1 / math.max(1, #self.columns))
			local colorToken = "TextPrimary"
			if type(item.row) == "table" and type(item.row._colors) == "table" and item.row._colors[col.Key] then
				colorToken = item.row._colors[col.Key]
			end
			Factory.text({
				Text = if val == nil then "\u{2014}" else tostring(val),
				Typography = "Control",
				TextSize = 12,
				TextXAlignment = xAlign(col.Align),
				Size = UDim2.new(w, -8, 1, 0),
				LayoutOrder = ci,
				Parent = rowBtn,
				Theme = { TextColor3 = colorToken },
			})
		end

		if type(self.onRowClick) == "function" then
			rowBtn.Activated:Connect(function()
				Sound.play("click")
				pcall(self.onRowClick, item.row, item.idx)
			end)
		end

		table.insert(self.rowFrames, rowBtn)
	end

	-- Shrink height gracefully if fewer rows than maxHeight
	local desired = math.clamp(math.max(48, #list * 30 + 6), 54, self.maxHeight)
	self.scroller.Size = UDim2.new(1, 0, 0, desired)
end

function Table:SetColumns(cols)
	self.columns = normalizeColumns(cols)
	self:_rebuildHeaders()
	self:_redraw()
end

function Table:SetRows(rows)
	self.rows = {}
	for _, r in ipairs(rows or {}) do
		table.insert(self.rows, r)
	end
	self:_redraw()
end

function Table:GetRows()
	return table.clone(self.rows)
end

function Table:AddRow(row)
	table.insert(self.rows, row)
	self:_redraw()
	return #self.rows
end

function Table:UpdateRow(idx: number, row)
	if self.rows[idx] ~= nil then
		self.rows[idx] = row
		self:_redraw()
	end
end

function Table:RemoveRow(idx: number)
	if self.rows[idx] ~= nil then
		table.remove(self.rows, idx)
		self:_redraw()
	end
end

function Table:Clear()
	table.clear(self.rows)
	self:_redraw()
end

function Table:Sort(colKey: string, asc: boolean?)
	self.sortKey = colKey
	if asc ~= nil then
		self.sortAsc = asc == true
	end
	self:_rebuildHeaders()
	self:_redraw()
end

function Table:SetSearch(query: string)
	self.searchQuery = string.lower(tostring(query or ""))
	if self.searchBox then
		self.searchBox.Text = tostring(query or "")
	end
	self:_redraw()
end

function Table:SetTitle(title: string)
	self.titleLabel.Text = tostring(title or "")
end

function Table:Destroy()
	self.cleanup:clean()
end

return Table

end

-- Components/ConfigManager
loaders[nodes["Components/ConfigManager"]] = function(script, require)
local HttpService = game:GetService("HttpService")

local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Sound = require(Core.Sound)
local Store = require(Core.Store)
local Button = require(script.Parent.Button)
local Dialog = require(script.Parent.Parent.Overlays.Dialog)

local ConfigManager = {}
ConfigManager.__index = ConfigManager

-- Executor filesystem abstraction with seamless in-memory fallback (Studio / restricted executors)
local memStore: { [string]: string } = {}

local function getEnvFn(name: string): any
	local g = rawget(_G, name)
	if type(g) == "function" then return g end
	if type(getfenv) == "function" then
		local env = getfenv(0)
		if type(env) == "table" and type(env[name]) == "function" then
			return env[name]
		end
	end
	return nil
end

local function fsAvailable(): boolean
	return type(getEnvFn("writefile")) == "function" and type(getEnvFn("readfile")) == "function"
end

local function ensureFolder(folder: string)
	if not fsAvailable() then return end
	local isfolderFn = getEnvFn("isfolder")
	local makefolderFn = getEnvFn("makefolder")
	if type(makefolderFn) ~= "function" then return end
	local cur = ""
	for _, part in ipairs(string.split(folder, "/")) do
		if part ~= "" then
			cur = if cur == "" then part else (cur .. "/" .. part)
			local ok, ex = pcall(function() return type(isfolderFn) == "function" and isfolderFn(cur) end)
			if not (ok and ex) then
				pcall(makefolderFn, cur)
			end
		end
	end
end

local function fsWrite(path: string, data: string): boolean
	if fsAvailable() then
		local folder = string.match(path, "^(.+)/[^/]+$")
		if folder then ensureFolder(folder) end
		local ok = pcall(getEnvFn("writefile"), path, data)
		if ok then return true end
	end
	memStore[path] = data
	return true
end

local function fsRead(path: string): string?
	if fsAvailable() then
		local isfileFn = getEnvFn("isfile")
		local readfileFn = getEnvFn("readfile")
		local ok, ex = pcall(function() return type(isfileFn) ~= "function" or isfileFn(path) end)
		if ok and ex then
			local ok2, data = pcall(readfileFn, path)
			if ok2 and type(data) == "string" then
				return data
			end
		end
	end
	return memStore[path]
end

local function fsExists(path: string): boolean
	if fsAvailable() then
		local isfileFn = getEnvFn("isfile")
		if type(isfileFn) == "function" then
			local ok, ex = pcall(isfileFn, path)
			if ok then return ex == true end
		end
	end
	return memStore[path] ~= nil
end

local function fsDelete(path: string): boolean
	memStore[path] = nil
	if fsAvailable() then
		local delfileFn = getEnvFn("delfile")
		if type(delfileFn) == "function" and fsExists(path) then
			return pcall(delfileFn, path)
		end
	end
	return true
end

local function fsList(folder: string, ext: string): { string }
	local out = {}
	local seen = {}
	if fsAvailable() then
		ensureFolder(folder)
		local listfilesFn = getEnvFn("listfiles")
		if type(listfilesFn) == "function" then
			local ok, files = pcall(listfilesFn, folder)
			if ok and type(files) == "table" then
				for _, full in ipairs(files) do
					local norm = string.gsub(tostring(full), "\\", "/")
					local base = string.match(norm, "([^/]+)$") or norm
					if string.sub(base, -#ext) == ext then
						local name = string.sub(base, 1, #base - #ext)
						if name ~= "" and not string.match(name, "^_") and not seen[name] then
							seen[name] = true
							table.insert(out, name)
						end
					end
				end
			end
		end
	end
	local prefix = folder .. "/"
	for path in pairs(memStore) do
		if string.sub(path, 1, #prefix) == prefix then
			local base = string.sub(path, #prefix + 1)
			if not string.find(base, "/", 1, true) and string.sub(base, -#ext) == ext then
				local name = string.sub(base, 1, #base - #ext)
				if name ~= "" and not string.match(name, "^_") and not seen[name] then
					seen[name] = true
					table.insert(out, name)
				end
			end
		end
	end
	table.sort(out, function(a, b) return string.lower(a) < string.lower(b) end)
	return out
end

local function sanitizeName(name: string?): string
	local clean = string.gsub(tostring(name or ""), "^%s*(.-)%s*$", "%1")
	clean = string.gsub(clean, '[<>:"/\\|%?%*]', "_")
	clean = string.gsub(clean, "^_+", "")
	return clean
end

local function jsonEncode(tbl: any): string?
	local ok, str = pcall(HttpService.JSONEncode, HttpService, tbl)
	return if ok then str else nil
end

local function jsonDecode(str: string?): any
	if type(str) ~= "string" or str == "" then return nil end
	local ok, tbl = pcall(HttpService.JSONDecode, HttpService, str)
	return if ok then tbl else nil
end

local function equalConfigValue(left, right): boolean
	if left == right then return true end
	if type(left) ~= "table" or type(right) ~= "table" then return false end
	for key, value in left do
		if not equalConfigValue(value, right[key]) then return false end
	end
	for key in right do
		if left[key] == nil then return false end
	end
	return true
end

local function sortedPins(ids)
	local sorted = table.clone(ids)
	table.sort(sorted)
	return sorted
end

local function configValueText(change, value)
	if change.pins then
		return if #value == 0 then "None" else table.concat(value, ", ")
	end
	if type(value) == "boolean" then return if value then "On" else "Off" end
	if type(value) == "string" then return if value == "" then "(empty)" else value end
	if type(value) == "table" then
		if value.__color then return "#" .. value.__color end
		if value.__enum then return value.name end
		return jsonEncode(value) or "Unavailable"
	end
	return tostring(value)
end

-- Attach file-based Config Manager + Auto-Load backend methods onto a Window instance.
function ConfigManager.attach(window)
	local baseFolder = window.options.ConfigFolder or "MacUI/Configs"
	local metaPath = baseFolder .. "/_autoload.json"
	window._configListeners = window._configListeners or {}
	window._configFolder = baseFolder

	local function notifyChange(kind: string, name: string?)
		for _, fn in ipairs(table.clone(window._configListeners)) do
			pcall(fn, kind, name)
		end
	end

	local function configPath(name: string): string
		return `{baseFolder}/{sanitizeName(name)}.json`
	end

	local function readConfig(name)
		local clean = sanitizeName(name)
		if clean == "" then return nil, "Config name cannot be empty" end
		local raw = fsRead(configPath(clean))
		if not raw then return nil, `Config "{clean}" not found` end
		local decoded = jsonDecode(raw)
		if type(decoded) ~= "table" then return nil, "Corrupted config file" end
		return decoded, clean
	end

	local store = window.ctx.store
	local function readValue(change)
		if change.pins then return sortedPins(window:GetPinnedIds()) end
		return Store.encode(store:get(change.id))
	end

	local function writeValue(change, encoded)
		if change.pins then
			window:RestorePinnedIds(encoded)
		else
			store:set(change.id, Store.decode(encoded))
		end
	end

	local function planConfig(decoded, kind, name)
		local flagLabels = { HideName = "Hide account name", HideAvatar = "Hide account avatar" }
		for _, record in window.ctx.registry.order do
			local entry = record.entry
			if entry.flagId then
				flagLabels[entry.flagId] = if entry.subtitle and entry.subtitle ~= ""
					then `{entry.subtitle} › {entry.title}` else entry.title
			end
		end
		local flags = if type(decoded.flags) == "table" then decoded.flags else decoded
		-- The combined privacy flag controls both fields. Preview the individual effects,
		-- including for older profiles that only saved the combined flag.
		if type(flags.AutoCensorUser) == "boolean" and store:get("HideName") ~= nil and store:get("HideAvatar") ~= nil then
			flags = table.clone(flags)
			if flags.HideName == nil then flags.HideName = flags.AutoCensorUser end
			if flags.HideAvatar == nil then flags.HideAvatar = flags.AutoCensorUser end
			flags.AutoCensorUser = nil
		end
		local changes, skipped = {}, 0
		for id, raw in flags do
			local current = store:get(id)
			local value = Store.decode(raw)
			if current == nil or typeof(value) ~= typeof(current) then
				skipped += 1
				continue
			end
			local normalize = store.normalizers[id]
			if normalize then
				local ok, normalized = pcall(normalize, value)
				if not ok then
					skipped += 1
					continue
				end
				value = normalized
			end
			local before, after = Store.encode(current), Store.encode(value)
			if not equalConfigValue(before, after) then
				table.insert(changes, { id = id, title = flagLabels[id] or id, before = before, after = after })
			end
		end
		if type(decoded.pinned) == "table" then
			local ids = {}
			window:_visitPinnedConfigCards(decoded.pinned, function(card, pinned)
				if pinned then table.insert(ids, card.options.Id or card.options.Title) end
			end)
			local change = { pins = true, title = "Pinned favorites", after = sortedPins(ids) }
			change.before = readValue(change)
			if not equalConfigValue(change.before, change.after) then table.insert(changes, change) end
		end
		table.sort(changes, function(a, b)
			if a.title ~= b.title then return a.title < b.title end
			return (a.id or "") < (b.id or "")
		end)
		return { changes = changes, skipped = skipped, kind = kind, name = name }
	end

	local function applyChanges(changes, report, staleHint)
		if window.destroyed then return false, "The window was closed." end
		if window._configApplying then return false, "Another config operation is already applying settings." end
		window._configApplying = true
		local applied = {}
		local ok, failure = pcall(function()
			for _, change in changes do
				if not equalConfigValue(readValue(change), change.before) then
					error(`"{change.title}" changed. {staleHint}`, 0)
				end
			end
			for i, change in changes do
				if window.destroyed then error("The window was closed.", 0) end
				if report then report(i, #changes) end
				local entry = table.clone(change)
				entry.before = readValue(change)
				table.insert(applied, entry)
				writeValue(change, change.after)
			end
			if window.destroyed then error("The window was closed.", 0) end
			for _, entry in applied do
				entry.after = readValue(entry)
			end
		end)
		if not ok then
			local restored = not window.destroyed
			if restored then
				for i = #applied, 1, -1 do
					local change = applied[i]
					pcall(writeValue, change, change.before)
					restored = equalConfigValue(readValue(change), change.before) and restored
				end
			end
			window._configApplying = false
			return false, if restored then tostring(failure) else `{failure} Previous values could not all be restored.`
		end
		window._configApplying = false
		return true, applied
	end

	local function readMeta(): { mode: string, global: string?, games: { [string]: string } }
		local decoded = jsonDecode(fsRead(metaPath))
		if type(decoded) ~= "table" then
			return { mode = "PerGame", global = nil, games = {} }
		end
		return {
			mode = if decoded.mode == "Global" then "Global" else "PerGame",
			global = if type(decoded.global) == "string" and decoded.global ~= "" then decoded.global else nil,
			games = if type(decoded.games) == "table" then decoded.games else {},
		}
	end

	local function writeMeta(meta)
		local raw = jsonEncode(meta)
		if raw then
			fsWrite(metaPath, raw)
		end
	end

	local placeKey = tostring(game.PlaceId or 0)

	local layoutName = sanitizeName(window.options.LayoutId or window.brandTitle or "MacUI")
	local layoutPath = `{baseFolder}/_layout_{placeKey}_{layoutName}.json`
	function window:_loadLayout()
		local decoded = jsonDecode(fsRead(layoutPath))
		return if type(decoded) == "table" and decoded.version == 1 then decoded else nil
	end

	function window:_saveLayout(items, orders)
		local raw = jsonEncode({ version = 1, items = items, orders = orders })
		if raw then fsWrite(layoutPath, raw) end
	end

	function window:OnConfigChanged(fn: (string, string?) -> ()): () -> ()
		table.insert(self._configListeners, fn)
		return function()
			local idx = table.find(self._configListeners, fn)
			if idx then table.remove(self._configListeners, idx) end
		end
	end

	function window:ListConfigs(): { string }
		return fsList(baseFolder, ".json")
	end

	function window:ConfigExists(name: string): boolean
		local clean = sanitizeName(name)
		return clean ~= "" and fsExists(configPath(clean))
	end

	function window:SaveConfig(name: string): (boolean, string?)
		local clean = sanitizeName(name)
		if clean == "" then
			return false, "Config name cannot be empty"
		end
		local payload = {
			version = 2,
			savedAt = os.time(),
			placeId = game.PlaceId,
			flags = self:ExportConfig(),
			pinned = if self.GetPinnedIds then self:GetPinnedIds() else nil,
		}
		local raw = jsonEncode(payload)
		if not raw then
			return false, "Failed to encode config"
		end
		fsWrite(configPath(clean), raw)
		notifyChange("save", clean)
		return true, clean
	end

	function window:LoadConfig(name: string): (boolean, string?)
		if self._configApplying then return false, "Another config operation is already applying settings." end
		local decoded, clean = readConfig(name)
		if not decoded then return false, clean end
		local flags = if type(decoded.flags) == "table" then decoded.flags else decoded
		self:ImportConfig(flags)
		if type(decoded.pinned) == "table" and self.RestorePinnedIds then
			self:RestorePinnedIds(decoded.pinned)
		end
		notifyChange("load", clean)
		return true, clean
	end

	function window:_previewConfig(name)
		local decoded, clean = readConfig(name)
		if not decoded then return nil, clean end
		return planConfig(decoded, "load", clean)
	end

	function window:_previewConfigString(raw)
		local decoded = jsonDecode(raw)
		if type(decoded) ~= "table" then return nil, "Invalid JSON config string" end
		return planConfig(decoded, "import")
	end

	function window:_applyConfigPreview(preview, selected, report)
		local changes = {}
		for i, change in preview.changes do
			if selected[i] then table.insert(changes, change) end
		end
		if #changes == 0 then return false, "Select at least one change." end
		local ok, result = applyChanges(changes, report, "Open a new preview before applying settings.")
		if not ok then return false, result end
		local previous = {}
		for _, change in result do
			if not equalConfigValue(change.before, change.after) then
				table.insert(previous, {
					id = change.id, pins = change.pins, title = change.title,
					before = change.after, after = change.before,
				})
			end
		end
		if #previous > 0 then self._previousConfig = previous end
		notifyChange(preview.kind, preview.name)
		return true, #previous
	end

	function window:_restorePreviousConfig(report)
		local previous = self._previousConfig
		if not previous then return false, "No previous settings to restore." end
		local ok, result = applyChanges(previous, report, "Restore would overwrite a more recent edit.")
		if not ok then return false, result end
		self._previousConfig = nil
		notifyChange("restore", nil)
		return true, #result
	end

	function window:DeleteConfig(name: string): boolean
		local clean = sanitizeName(name)
		if clean == "" then return false end
		local ok = fsDelete(configPath(clean))
		local meta = readMeta()
		local metaDirty = false
		if meta.global == clean then
			meta.global = nil
			metaDirty = true
		end
		if meta.games[placeKey] == clean then
			meta.games[placeKey] = nil
			metaDirty = true
		end
		if metaDirty then writeMeta(meta) end
		notifyChange("delete", clean)
		return ok
	end

	function window:RenameConfig(oldName: string, newName: string): (boolean, string?)
		local oldClean = sanitizeName(oldName)
		local newClean = sanitizeName(newName)
		if oldClean == "" or newClean == "" then
			return false, "Invalid config name"
		end
		if oldClean == newClean then
			return true, newClean
		end
		local raw = fsRead(configPath(oldClean))
		if not raw then
			return false, `Config "{oldClean}" not found`
		end
		fsWrite(configPath(newClean), raw)
		fsDelete(configPath(oldClean))
		local meta = readMeta()
		local dirty = false
		if meta.global == oldClean then
			meta.global = newClean
			dirty = true
		end
		if meta.games[placeKey] == oldClean then
			meta.games[placeKey] = newClean
			dirty = true
		end
		if dirty then writeMeta(meta) end
		notifyChange("rename", newClean)
		return true, newClean
	end

	function window:ResetConfig()
		if self._configApplying then return false, "Another config operation is already applying settings." end
		if self.ctx and self.ctx.store and self.ctx.store.resetAll then
			self.ctx.store:resetAll()
		end
		notifyChange("reset", nil)
	end

	function window:GetAutoloadMode(): string
		return readMeta().mode
	end

	function window:SetAutoloadMode(mode: string)
		local meta = readMeta()
		meta.mode = if mode == "Global" then "Global" else "PerGame"
		writeMeta(meta)
		notifyChange("autoload", self:GetAutoload())
	end

	function window:GetAutoload(): string?
		local meta = readMeta()
		if meta.mode == "Global" then
			return meta.global
		end
		return meta.games[placeKey]
	end

	function window:SetAutoload(name: string?): boolean
		local meta = readMeta()
		local clean = if name then sanitizeName(name) else nil
		if clean == "" then clean = nil end
		if meta.mode == "Global" then
			meta.global = clean
		else
			meta.games[placeKey] = clean
		end
		writeMeta(meta)
		notifyChange("autoload", clean)
		return true
	end

	function window:ClearAutoload()
		self:SetAutoload(nil)
	end

	function window:LoadAutoload(): (boolean, string?)
		local name = self:GetAutoload()
		if name and self:ConfigExists(name) then
			return self:LoadConfig(name)
		end
		return false, nil
	end

	function window:ExportConfigString(): string
		return jsonEncode({
			version = 2,
			flags = self:ExportConfig(),
		}) or "{}"
	end

	function window:ImportConfigString(str: string): (boolean, string?)
		if self._configApplying then return false, "Another config operation is already applying settings." end
		local decoded = jsonDecode(str)
		if type(decoded) ~= "table" then
			return false, "Invalid JSON config string"
		end
		local flags = if type(decoded.flags) == "table" then decoded.flags else decoded
		self:ImportConfig(flags)
		notifyChange("import", nil)
		return true, "Imported"
	end
end

-- Built-in Config Manager Card UI
function ConfigManager:_showPreview(preview, onApplied)
	if self.destroyed then return end
	local window = self.window
	local popup, list, footer = Dialog.panel(window.popups, {
		Name = "ConfigPreview", Title = if preview.name then `Review: {preview.name}` else "Review Imported Settings",
		Width = 520, Height = 460, Footer = true, Group = "config-preview",
		OnClose = function() self.previewPopup = nil end,
	})
	self.previewPopup = popup
	local summary = if #preview.changes == 0 then "No settings would change." else "Choose the settings to apply."
	if preview.skipped > 0 then
		summary ..= ` {preview.skipped} unknown or invalid entries skipped.`
	end
	Factory.text({
		Text = summary, Typography = "Description", TextWrapped = true, TextTruncate = Enum.TextTruncate.None,
		Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = -1,
		Theme = { TextColor3 = "TextSecondary" }, Parent = list,
	})
	if #preview.changes == 0 then return end

	local selectAll, selectLabel = Button.make({ Text = "Deselect all", Height = 44, LayoutOrder = 1, Variant = "Ghost" })
	local apply, applyLabel = Button.make({ Text = "Apply", Height = 44, LayoutOrder = 2, Variant = "Primary" })
	selectAll.Parent, apply.Parent = footer, footer
	local selected, marks = {}, {}
	local function paint()
		local count = 0
		for i, mark in marks do
			mark.Visible = selected[i]
			if selected[i] then count += 1 end
		end
		apply.Interactable = count > 0
		applyLabel.Text = `Apply ({count})`
		selectLabel.Text = if count == #preview.changes then "Deselect all" else "Select all"
	end
	for i, change in preview.changes do
		selected[i] = true
		local row = Factory.button({
			Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 0, LayoutOrder = i, Parent = list,
			Theme = { BackgroundColor3 = "Surface" },
		}, { Factory.corner("MD"), Factory.padding(10), Factory.list(4) })
		local heading = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Parent = row,
		})
		local checkbox = Factory.new("Frame", {
			Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(0, 2),
			Parent = heading, Theme = { BackgroundColor3 = "SurfaceActive" },
		}, { Factory.corner("XS"), Factory.stroke("Border") })
		marks[i] = Icons.create({ Icon = "check", Color = "Accent" }, 14, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = checkbox,
		})
		Factory.text({
			Text = change.title, Typography = "Section", Position = UDim2.fromOffset(26, 0),
			Size = UDim2.new(1, -26, 1, 0), Parent = heading,
		})
		for order, field in { { "Current", change.before }, { "New", change.after } } do
			Factory.text({
				Text = `{field[1]}   {configValueText(change, field[2])}`,
				Typography = "Description", TextWrapped = true, TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order,
				Theme = { TextColor3 = if order == 1 then "TextSecondary" else "TextPrimary" }, Parent = row,
			})
		end
		row.Activated:Connect(function()
			selected[i] = not selected[i]
			paint()
		end)
	end
	selectAll.Activated:Connect(function()
		local select = false
		for _, value in selected do
			if not value then select = true break end
		end
		for i in selected do selected[i] = select end
		paint()
	end)
	apply.Activated:Connect(function()
		popup.close()
		window:RunTask({ Title = if preview.kind == "import" then "Import settings" else "Apply profile" }, function(work)
			work:Update("Preparing settings…", 0)
			local ok, count = window:_applyConfigPreview(preview, selected, function(i, total)
				work:Update(`Applying {i} of {total}…`, (i - 1) / total)
			end)
			if not ok then
				if not window.destroyed then
					window:Notify({ Title = "Settings Could Not Be Applied", Content = count, Kind = "Warning" })
				end
				error(count, 0)
			end
			local message = `{count} changes applied.`
			if not window.destroyed then
				if onApplied and not self.destroyed then onApplied() end
				window:Notify({ Title = "Settings Applied", Content = message, Kind = "Success" })
			end
			return message
		end)
	end)
	paint()
end

function ConfigManager.new(window, parent: Instance, options)
	options = options or {}
	local glass = window.options.Acrylic == true
	local self = setmetatable({
		window = window,
		cleanup = Cleanup.new(),
		selected = nil,
		rows = {},
	}, ConfigManager)

	local root = self.cleanup:add(Factory.new("Frame", {
		Name = options.Name or "ConfigManager",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
		LayoutOrder = options.LayoutOrder or 0,
		Parent = parent,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.corner("Card"),
		if glass then Factory.rim() else Factory.stroke("Border", 0.3),
		Factory.padding(14, 16, 14, 16),
		Factory.list(10),
	}))
	self.Instance = root

	-- Header + Auto-load badge
	local head = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = root,
	}, { Factory.list(8, true) })

	local headLeft = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = head,
	}, { Factory.fill(), Factory.list(8, true) })

	Icons.create({ Icon = "folder", Color = "Accent" }, 15, { LayoutOrder = 1, Parent = headLeft })
	Factory.text({
		Text = options.Title or "Config Manager",
		Typography = "Feature",
		FontFace = Theme.Fonts.SemiBold,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = headLeft,
	})

	local autoPill = Factory.new("Frame", {
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.84,
		LayoutOrder = 2,
		Parent = head,
		Theme = { BackgroundColor3 = "Accent" },
	}, { Factory.corner("SM"), Factory.stroke("Accent", 0.55), Factory.padding(0, 8), Factory.list(5, true) })
	Icons.create({ Icon = "tag-sparkle", Color = "Accent" }, 11, { LayoutOrder = 1, Parent = autoPill })
	local autoPillLabel = Factory.text({
		Text = "Auto-Load: None",
		Typography = "Hint",
		TextSize = 11,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 2,
		Parent = autoPill,
		Theme = { TextColor3 = "Accent" },
	})

	-- Name input + Create/Save button
	local inputRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = root,
	}, { Factory.list(8, true) })

	local inputWrap = Factory.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundTransparency = if glass then 0.28 else 0.08,
		LayoutOrder = 1,
		Parent = inputRow,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.fill(), Factory.corner("MD"), Factory.stroke("Border", 0.45), Factory.padding(0, 10) })

	local nameBox = Factory.new("TextBox", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		PlaceholderText = "Config name (e.g. Farming, Legit, Default)...",
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Regular,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = inputWrap,
		Theme = { TextColor3 = "TextPrimary", PlaceholderColor3 = "TextMuted" },
	})
	self.nameBox = nameBox

	local function makeActionBtn(parentRow: Instance, order: number, text: string, icon: string?, kind: string?, fill: boolean?)
		local bgToken = if kind == "primary" then "Accent" elseif kind == "danger" then "Danger" else "SurfaceActive"
		local fgToken = if kind == "primary" then "OnAccent" elseif kind == "danger" then "Danger" else "TextPrimary"
		local b = Factory.button({
			Size = if fill then UDim2.new(0, 0, 0, 30) else UDim2.fromOffset(0, 32),
			AutomaticSize = if fill then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
			BackgroundTransparency = if kind == "primary" then 0 elseif kind == "danger" then 0.84 else 0.22,
			LayoutOrder = order,
			Parent = parentRow,
			Theme = { BackgroundColor3 = bgToken },
		}, {
			if fill then Factory.fill() else nil,
			Factory.corner("MD"),
			if kind == "primary" then nil else Factory.stroke(if kind == "danger" then "Danger" else "Border", 0.5),
			Factory.padding(0, 10),
			Factory.list(5, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		})
		if icon then
			Icons.create({ Icon = icon, Color = fgToken }, 13, { LayoutOrder = 1, Parent = b })
		end
		local l = Factory.text({
			Text = text,
			Typography = "Hint",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 12,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = b,
			Theme = { TextColor3 = fgToken },
		})
		Interact.press(b, 0.96, self.cleanup)
		return b, l
	end

	local createBtn = makeActionBtn(inputRow, 2, "Save", "save", "primary", false)

	-- Saved config list box
	local listBox = Factory.new("Frame", {
		Name = "ConfigList",
		Size = UDim2.new(1, 0, 0, 128),
		BackgroundTransparency = if glass then 0.28 else 0.06,
		ClipsDescendants = true,
		LayoutOrder = 3,
		Parent = root,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.corner("MD"), Factory.stroke("Border", 0.45) })

	local listScroll = Factory.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ScrollBarImageTransparency = 0.35,
		Parent = listBox,
		Theme = { ScrollBarImageColor3 = "Border" },
	}, { Factory.padding(6, 6, 6, 6), Factory.list(4) })

	local emptyText = Factory.text({
		Text = "No saved configs yet. Enter a name above and click Save.",
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 44),
		Parent = listScroll,
		Theme = { TextColor3 = "TextMuted" },
	})

	-- Primary action row: Load | Rename | Auto-Load | Delete
	local actRow1 = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = root,
	}, { Factory.list(6, true) })
	local loadBtn = makeActionBtn(actRow1, 1, "Load", "arrow-down-to-line", "default", true)
	local renameBtn = makeActionBtn(actRow1, 2, "Rename", "edit", "default", true)
	local autoBtn, autoBtnLabel = makeActionBtn(actRow1, 3, "Auto-Load", "tag-sparkle", "default", true)
	local deleteBtn = makeActionBtn(actRow1, 4, "Delete", "delete", "danger", true)

	-- Secondary row: Auto-Load Mode (Per Game / Global) + Reset + Export + Import
	local actRow2 = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Parent = root,
	}, { Factory.list(6, true) })

	local modeBtn, modeBtnLabel = makeActionBtn(actRow2, 1, "Mode: Per Game", "globe", "default", true)
	local resetBtn = makeActionBtn(actRow2, 2, "Reset", "reset", "default", true)
	local exportBtn = makeActionBtn(actRow2, 3, "Export", "arrow-up-from-line", "default", true)
	local importBtn = makeActionBtn(actRow2, 4, "Import", "clipboard", "default", true)

	-- Collapsible inline Import JSON box (clean & works even without getclipboard)
	local importPanel = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 6,
		Parent = root,
	}, { Factory.list(6, true) })
	local importWrap = Factory.new("Frame", {
		Size = UDim2.new(0, 0, 0, 32),
		BackgroundTransparency = if glass then 0.28 else 0.08,
		LayoutOrder = 1,
		Parent = importPanel,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.fill(), Factory.corner("MD"), Factory.stroke("Accent", 0.5), Factory.padding(0, 10) })
	local importBox = Factory.new("TextBox", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		PlaceholderText = "Paste exported JSON config string here...",
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Regular,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = importWrap,
		Theme = { TextColor3 = "TextPrimary", PlaceholderColor3 = "TextMuted" },
	})
	local applyImportBtn = makeActionBtn(importPanel, 2, "Review", "check-small", "primary", false)
	local restoreBtn = makeActionBtn(root, 7, "Restore Previous Settings", "reset", "default", false)

	local function refresh()
		for _, r in ipairs(self.rows) do
			if r and r.Parent then r:Destroy() end
		end
		table.clear(self.rows)

		local list = window:ListConfigs()
		local autoName = window:GetAutoload()
		local mode = window:GetAutoloadMode()
		autoPillLabel.Text = if autoName then `Auto: {autoName} ({if mode == "Global" then "Global" else "Per Game"})` else "Auto-Load: Off"
		modeBtnLabel.Text = if mode == "Global" then "Mode: Global" else "Mode: Per Game"
		restoreBtn.Visible = window._previousConfig ~= nil

		if self.selected and not table.find(list, self.selected) then
			self.selected = list[1]
		elseif not self.selected and #list > 0 then
			self.selected = autoName and table.find(list, autoName) and autoName or list[1]
		end

		autoBtnLabel.Text = if self.selected and self.selected == autoName then "Clear Auto" else "Auto-Load"
		emptyText.Visible = #list == 0

		for idx, cfgName in ipairs(list) do
			local isSel = (cfgName == self.selected)
			local isAuto = (cfgName == autoName)
			local row = Factory.button({
				Name = "Cfg_" .. cfgName,
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundTransparency = if isSel then 0.80 else 1,
				LayoutOrder = idx,
				Parent = listScroll,
				Theme = { BackgroundColor3 = if isSel then "Accent" else "SurfaceHover" },
			}, {
				Factory.corner("SM"),
				if isSel then Factory.stroke("Accent", 0.55) else nil,
				Factory.padding(0, 10),
				Factory.list(8, true),
			})
			Icons.create({
				Icon = if isSel then "circle-check" else "page",
				Color = if isSel then "Accent" else "TextMuted",
			}, 13, { LayoutOrder = 1, Parent = row })
			Factory.text({
				Text = cfgName,
				Typography = "Control",
				FontFace = if isSel then Theme.Fonts.SemiBold else Theme.Fonts.Regular,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				Parent = row,
				Theme = { TextColor3 = if isSel then "Accent" else "TextPrimary" },
			}, { Factory.fill() })
			if isAuto then
				local pill = Factory.new("Frame", {
					Size = UDim2.fromOffset(0, 18),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 0.82,
					LayoutOrder = 3,
					Parent = row,
					Theme = { BackgroundColor3 = "Success" },
				}, { Factory.corner("XS"), Factory.padding(0, 6) })
				Factory.text({
					Text = "AUTO",
					Typography = "Hint",
					FontFace = Theme.Fonts.SemiBold,
					TextSize = 10,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					TextTruncate = Enum.TextTruncate.None,
					Parent = pill,
					Theme = { TextColor3 = "Success" },
				})
			end
			row.Activated:Connect(function()
				Sound.play("click")
				self.selected = cfgName
				nameBox.Text = cfgName
				refresh()
			end)
			table.insert(self.rows, row)
		end
	end

	self.Refresh = refresh

	self.cleanup:connect(createBtn.Activated, function()
		Sound.play("click")
		local target = sanitizeName(nameBox.Text)
		if target == "" then target = self.selected or "Default" end
		local ok, res = window:SaveConfig(target)
		if ok then
			self.selected = res
			nameBox.Text = res
			window:Notify({ Title = "Config Saved", Content = `Saved "{res}" successfully.`, Kind = "Success" })
		else
			window:Notify({ Title = "Save Failed", Content = tostring(res), Kind = "Error" })
		end
	end)

	self.cleanup:connect(loadBtn.Activated, function()
		Sound.play("click")
		local target = self.selected or sanitizeName(nameBox.Text)
		if not target or target == "" then
			window:Notify({ Title = "Config", Content = "Select a config to load first.", Kind = "Warning" })
			return
		end
		window:RunTask({ Title = `Read profile · {target}`, Retry = true, Cancelable = true }, function(work)
			work:Update("Reading profile…")
			local preview, message = window:_previewConfig(target)
			if not work:BeginCommit() then return end
			if not preview then
				window:Notify({ Title = "Load Failed", Content = message, Kind = "Error" })
				error(message, 0)
			end
			if self.destroyed or not window.visible or window.minimized then return "Profile read." end
			self:_showPreview(preview)
			return "Preview opened."
		end)
	end)

	self.cleanup:connect(renameBtn.Activated, function()
		Sound.play("click")
		local oldName = self.selected
		local newName = sanitizeName(nameBox.Text)
		if not oldName or newName == "" or newName == oldName then
			window:Notify({ Title = "Rename Config", Content = "Select a config, then type the new name in the input box.", Kind = "Info" })
			return
		end
		local ok, res = window:RenameConfig(oldName, newName)
		if ok then
			self.selected = res
			window:Notify({ Title = "Config Renamed", Content = `Renamed "{oldName}" \u{2192} "{res}".`, Kind = "Success" })
		else
			window:Notify({ Title = "Rename Failed", Content = tostring(res), Kind = "Error" })
		end
	end)

	self.cleanup:connect(autoBtn.Activated, function()
		Sound.play("pin")
		local target = self.selected or sanitizeName(nameBox.Text)
		if not target or target == "" then
			window:Notify({ Title = "Auto-Load", Content = "Select a saved config first.", Kind = "Warning" })
			return
		end
		if window:GetAutoload() == target then
			window:ClearAutoload()
			window:Notify({ Title = "Auto-Load Cleared", Content = "No config will auto-load on startup.", Kind = "Info" })
		else
			window:SetAutoload(target)
			window:Notify({ Title = "Auto-Load Set", Content = `"{target}" will auto-load ({window:GetAutoloadMode()}).`, Kind = "Success" })
		end
	end)

	self.cleanup:connect(deleteBtn.Activated, function()
		Sound.play("click")
		local target = self.selected
		if not target then
			window:Notify({ Title = "Delete Config", Content = "Select a config first.", Kind = "Warning" })
			return
		end
		window:Confirm({
			Title = `Delete "{target}"?`,
			Content = "This permanently removes the saved config file.",
			ConfirmText = "Delete",
			CancelText = "Cancel",
			Destructive = true,
			WindowLocal = true,
			OnConfirm = function()
				window:DeleteConfig(target)
				window:Notify({ Title = "Config Deleted", Content = `Removed "{target}".`, Kind = "Info" })
			end,
		})
	end)

	self.cleanup:connect(modeBtn.Activated, function()
		Sound.play("click")
		local nextMode = if window:GetAutoloadMode() == "Global" then "PerGame" else "Global"
		window:SetAutoloadMode(nextMode)
		window:Notify({
			Title = "Auto-Load Mode",
			Content = if nextMode == "Global" then "Switched to Global auto-load." else `Switched to Per-Game auto-load (Place {game.PlaceId}).`,
			Kind = "Info",
		})
	end)

	self.cleanup:connect(resetBtn.Activated, function()
		Sound.play("click")
		window:Confirm({
			Title = "Reset All Settings?",
			Content = "Restores every flag in this window back to its default value.",
			ConfirmText = "Reset Defaults",
			CancelText = "Cancel",
			Destructive = true,
			WindowLocal = true,
			OnConfirm = function()
				local ok, message = window:ResetConfig()
				if ok == false then
					window:Notify({ Title = "Reset Failed", Content = message, Kind = "Warning" })
					return
				end
				window:Notify({ Title = "Defaults Restored", Content = "All settings have been reset.", Kind = "Success" })
			end,
		})
	end)

	self.cleanup:connect(exportBtn.Activated, function()
		Sound.play("click")
		local str = window:ExportConfigString()
		local copied = window:CopyToClipboard(str)
		if copied then
			window:Notify({ Title = "Config Exported", Content = "JSON config copied to clipboard.", Kind = "Success" })
		else
			print("[MacUI Export Config]", str)
			window:Notify({ Title = "Config Exported", Content = "Printed JSON config to console.", Kind = "Info" })
		end
	end)

	self.cleanup:connect(importBtn.Activated, function()
		Sound.play("click")
		importPanel.Visible = not importPanel.Visible
	end)

	self.cleanup:connect(applyImportBtn.Activated, function()
		Sound.play("click")
		local raw = importBox.Text
		window:RunTask({ Title = "Read imported settings" }, function(work)
			work:Update("Checking JSON…")
			local preview, message = window:_previewConfigString(raw)
			if not preview then
				window:Notify({ Title = "Import Failed", Content = message, Kind = "Error" })
				error(message, 0)
			end
			if self.destroyed or not window.visible or window.minimized then return "JSON checked." end
			self:_showPreview(preview, function()
				if importBox.Text == raw then
					importBox.Text = ""
					importPanel.Visible = false
				end
			end)
			return "Preview opened."
		end)
	end)

	self.cleanup:connect(restoreBtn.Activated, function()
		window:RunTask({ Title = "Restore previous settings" }, function(work)
			local ok, count = window:_restorePreviousConfig(function(i, total)
				work:Update(`Restoring {i} of {total}…`, (i - 1) / total)
			end)
			local message = if ok then `{count} changes restored.` else count
			if not window.destroyed then
				window:Notify({
					Title = if ok then "Previous Settings Restored" else "Restore Failed",
					Content = message, Kind = if ok then "Success" else "Warning",
				})
			end
			if not ok then error(message, 0) end
			return message
		end)
	end)

	self.cleanup:add(window:OnConfigChanged(function()
		refresh()
	end))

	refresh()
	return self
end

function ConfigManager:Destroy()
	self.destroyed = true
	if self.previewPopup then self.previewPopup.close() end
	self.cleanup:clean()
end

return ConfigManager

end

-- Components/ThemeManager
loaders[nodes["Components/ThemeManager"]] = function(script, require)
local HttpService = game:GetService("HttpService")

local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Sound = require(Core.Sound)

local ThemeManager = {}
ThemeManager.__index = ThemeManager

local memThemes: { [string]: string } = {}

local function getEnvFn(name: string): any
	local g = rawget(_G, name)
	if type(g) == "function" then return g end
	if type(getfenv) == "function" then
		local env = getfenv(0)
		if type(env) == "table" and type(env[name]) == "function" then
			return env[name]
		end
	end
	return nil
end

local function fsAvailable(): boolean
	return type(getEnvFn("writefile")) == "function" and type(getEnvFn("readfile")) == "function"
end

local function ensureFolder(folder: string)
	if not fsAvailable() then return end
	local isfolderFn = getEnvFn("isfolder")
	local makefolderFn = getEnvFn("makefolder")
	if type(makefolderFn) ~= "function" then return end
	local cur = ""
	for _, part in ipairs(string.split(folder, "/")) do
		if part ~= "" then
			cur = if cur == "" then part else (cur .. "/" .. part)
			local ok, ex = pcall(function() return type(isfolderFn) == "function" and isfolderFn(cur) end)
			if not (ok and ex) then pcall(makefolderFn, cur) end
		end
	end
end

local function fsWrite(path: string, data: string)
	if fsAvailable() then
		local folder = string.match(path, "^(.+)/[^/]+$")
		if folder then ensureFolder(folder) end
		if pcall(getEnvFn("writefile"), path, data) then return end
	end
	memThemes[path] = data
end

local function fsRead(path: string): string?
	if fsAvailable() then
		local isfileFn = getEnvFn("isfile")
		local readfileFn = getEnvFn("readfile")
		local ok, ex = pcall(function() return type(isfileFn) ~= "function" or isfileFn(path) end)
		if ok and ex then
			local ok2, data = pcall(readfileFn, path)
			if ok2 and type(data) == "string" then return data end
		end
	end
	return memThemes[path]
end

local function fsDelete(path: string)
	memThemes[path] = nil
	if fsAvailable() then
		local delfileFn = getEnvFn("delfile")
		if type(delfileFn) == "function" then pcall(delfileFn, path) end
	end
end

local function fsList(folder: string): { string }
	local out, seen = {}, {}
	if fsAvailable() then
		ensureFolder(folder)
		local listfilesFn = getEnvFn("listfiles")
		if type(listfilesFn) == "function" then
			local ok, files = pcall(listfilesFn, folder)
			if ok and type(files) == "table" then
				for _, f in ipairs(files) do
					local norm = string.gsub(tostring(f), "\\", "/")
					local base = string.match(norm, "([^/]+)$") or norm
					if string.sub(base, -5) == ".json" then
						local n = string.sub(base, 1, #base - 5)
						if n ~= "" and not string.match(n, "^_") and not seen[n] then
							seen[n] = true
							table.insert(out, n)
						end
					end
				end
			end
		end
	end
	local prefix = folder .. "/"
	for p in pairs(memThemes) do
		if string.sub(p, 1, #prefix) == prefix then
			local base = string.sub(p, #prefix + 1)
			if string.sub(base, -5) == ".json" then
				local n = string.sub(base, 1, #base - 5)
				if n ~= "" and not string.match(n, "^_") and not seen[n] then
					seen[n] = true
					table.insert(out, n)
				end
			end
		end
	end
	table.sort(out)
	return out
end

local function cleanName(name: string?): string
	local s = string.gsub(tostring(name or ""), "^%s*(.-)%s*$", "%1")
	s = string.gsub(s, '[<>:"/\\|%?%*]', "_")
	return string.gsub(s, "^_+", "")
end

local EDITABLE_TOKENS = {
	{ key = "Accent",      label = "Accent" },
	{ key = "Background",  label = "Background" },
	{ key = "Surface",     label = "Surface" },
	{ key = "Sidebar",     label = "Sidebar" },
	{ key = "TextPrimary", label = "Text" },
}

local QUICK_ACCENTS = {
	{ name = "Sky",     color = Color3.fromRGB(110, 168, 255) },
	{ name = "Indigo",  color = Color3.fromRGB(139, 124, 255) },
	{ name = "Sakura",  color = Color3.fromRGB(255, 126, 182) },
	{ name = "Emerald", color = Color3.fromRGB(52, 211, 153) },
	{ name = "Amber",   color = Color3.fromRGB(251, 191, 36) },
	{ name = "Coral",   color = Color3.fromRGB(255, 107, 107) },
	{ name = "Cyan",    color = Color3.fromRGB(56, 206, 232) },
}

-- Attach custom theme persistence APIs onto Window
function ThemeManager.attach(window)
	local folder = window.options.ThemeFolder or "MacUI/Themes"
	local defaultPath = folder .. "/_default.txt"
	window._themeFolder = folder

	local function themePath(name: string): string
		return `{folder}/{cleanName(name)}.json`
	end

	function window:GetThemePresets(): { string }
		return Theme.getPresetNames()
	end

	function window:ListThemes(): { string }
		return fsList(folder)
	end

	function window:SaveTheme(name: string, overrides: { [string]: Color3 }?): (boolean, string?)
		local clean = cleanName(name)
		if clean == "" then return false, "Theme name cannot be empty" end
		local colors = {}
		local src = overrides or Theme.getOverrides()
		for _, tok in ipairs(EDITABLE_TOKENS) do
			local c = (src and src[tok.key]) or Theme.get(tok.key)
			if typeof(c) == "Color3" then
				colors[tok.key] = "#" .. c:ToHex()
			end
		end
		local payload = {
			base = Theme.name,
			colors = colors,
			background = self:GetBackground(),
			backgroundTransparency = self._bgTransparency,
		}
		local ok, raw = pcall(HttpService.JSONEncode, HttpService, payload)
		if not ok then return false, "Encode failed" end
		fsWrite(themePath(clean), raw)
		return true, clean
	end

	function window:LoadTheme(name: string): (boolean, string?)
		if Theme.Presets[name] then
			Theme.clearOverrides()
			self:SetTheme(name)
			return true, name
		end
		local clean = cleanName(name)
		local raw = fsRead(themePath(clean))
		if not raw then return false, `Theme "{clean}" not found` end
		local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if not ok or type(data) ~= "table" then return false, "Invalid theme file" end
		if type(data.base) == "string" and Theme.Presets[data.base] then
			Theme.clearOverrides()
			Theme.set(data.base)
		end
		if type(data.colors) == "table" then
			for k, hex in pairs(data.colors) do
				if type(hex) == "string" then
					local okC, c = pcall(Color3.fromHex, hex)
					if okC and typeof(c) == "Color3" then
						if k == "Accent" then
							Theme.setAccent(c)
						else
							Theme.setToken(k, c)
						end
					end
				end
			end
		end
		if type(data.background) == "string" then
			self:SetBackground(data.background, data.backgroundTransparency)
		end
		return true, clean
	end

	function window:DeleteTheme(name: string)
		local clean = cleanName(name)
		if clean ~= "" then
			fsDelete(themePath(clean))
		end
	end

	function window:SetDefaultTheme(name: string?)
		fsWrite(defaultPath, tostring(name or ""))
	end

	function window:GetDefaultTheme(): string?
		local s = fsRead(defaultPath)
		if s and s ~= "" then return s end
		return nil
	end
end

-- Built-in Theme & Appearance Manager UI Card
function ThemeManager.new(window, parent: Instance, options)
	options = options or {}
	local glass = window.options.Acrylic == true
	local self = setmetatable({
		window = window,
		cleanup = Cleanup.new(),
		swatchCards = {},
	}, ThemeManager)

	local root = self.cleanup:add(Factory.new("Frame", {
		Name = options.Name or "ThemeManager",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
		LayoutOrder = options.LayoutOrder or 0,
		Parent = parent,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.corner("Card"),
		if glass then Factory.rim() else Factory.stroke("Border", 0.3),
		Factory.padding(14, 16, 14, 16),
		Factory.list(12),
	}))
	self.Instance = root

	local function sectionCaption(text: string, order: number)
		return Factory.text({
			Text = string.upper(text),
			Typography = "SectionHeader",
			TextSize = 11,
			Size = UDim2.new(1, 0, 0, 15),
			LayoutOrder = order,
			Parent = root,
			Theme = { TextColor3 = "TextMuted" },
		})
	end

	-- Header
	local head = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = root,
	}, { Factory.list(8, true) })
	Icons.create({ Icon = "paint-brush", Color = "Accent" }, 15, { LayoutOrder = 1, Parent = head })
	Factory.text({
		Text = options.Title or "Theme & Appearance",
		Typography = "Feature",
		FontFace = Theme.Fonts.SemiBold,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
		Parent = head,
	}, { Factory.fill() })
	local activeBadge = Factory.text({
		Text = Theme.name,
		Typography = "Hint",
		TextSize = 11,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
		Parent = head,
		Theme = { TextColor3 = "Accent" },
	})

	-- 1. Preset Swatch Grid
	sectionCaption("Theme Presets", 2)
	local presetGridFrame = Factory.new("Frame", {
		Name = "PresetGrid",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = root,
	})
	local presetGrid = Factory.new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(8, 8),
		CellSize = UDim2.fromOffset(118, 52),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = presetGridFrame,
	})

	local function layoutPresets()
		local scale = math.max(window.scale or 1, 0.01)
		local w = math.floor(presetGridFrame.AbsoluteSize.X / scale)
		if w <= 0 then return end
		local cols = if w >= 520 then 4 elseif w >= 360 then 3 else 2
		local gap = 8
		local cellW = math.max(80, math.floor((w - gap * (cols - 1)) / cols))
		presetGrid.CellSize = UDim2.fromOffset(cellW, 52)
	end
	self.cleanup:connect(presetGridFrame:GetPropertyChangedSignal("AbsoluteSize"), layoutPresets)
	task.defer(layoutPresets)

	local function buildPresets()
		for _, c in ipairs(self.swatchCards) do
			if c and c.Parent then c:Destroy() end
		end
		table.clear(self.swatchCards)
		activeBadge.Text = Theme.name

		local names = Theme.getPresetNames()
		for idx, presetName in ipairs(names) do
			local pal = Theme.Presets[presetName]
			if pal then
				local isActive = (Theme.name == presetName)
				local card = Factory.button({
					Name = "Preset_" .. presetName,
					BackgroundTransparency = if glass then 0.25 else 0.06,
					LayoutOrder = idx,
					Parent = presetGridFrame,
					Theme = { BackgroundColor3 = "Background" },
				}, {
					Factory.corner("MD"),
					Factory.stroke(if isActive then "Accent" else "Border", if isActive then 0.15 else 0.55),
					Factory.padding(8, 10, 8, 10),
					Factory.list(5),
				})
				Interact.press(card, 0.96)

				local dots = Factory.new("Frame", {
					Size = UDim2.new(1, 0, 0, 12),
					BackgroundTransparency = 1,
					LayoutOrder = 1,
					Parent = card,
				}, { Factory.list(4, true) })
				for di, tok in ipairs({ "Background", "Surface", "Sidebar", "Accent" }) do
					local col = pal[tok]
					if typeof(col) == "Color3" then
						Factory.new("Frame", {
							Size = UDim2.fromOffset(12, 12),
							BackgroundColor3 = col,
							LayoutOrder = di,
							Parent = dots,
						}, { Factory.round(), Factory.stroke("Border", 0.55) })
					end
				end

				Factory.text({
					Text = presetName,
					Typography = "Hint",
					FontFace = if isActive then Theme.Fonts.SemiBold else Theme.Fonts.Medium,
					TextSize = 12,
					Size = UDim2.new(1, 0, 0, 16),
					LayoutOrder = 2,
					Parent = card,
					Theme = { TextColor3 = if isActive then "Accent" else "TextPrimary" },
				})

				card.Activated:Connect(function()
					Sound.play("click")
					Theme.clearOverrides()
					window:SetTheme(presetName)
				end)
				table.insert(self.swatchCards, card)
			end
		end
	end

	-- 2. Quick Accent Swatches + Custom Color Hex Editor
	sectionCaption("Accent & Custom Colors", 4)
	local accentRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Parent = root,
	}, { Factory.list(8, true) })

	for idx, item in ipairs(QUICK_ACCENTS) do
		local dot = Factory.button({
			Name = "Acc_" .. item.name,
			Size = UDim2.fromOffset(24, 24),
			BackgroundColor3 = item.color,
			BackgroundTransparency = 0,
			LayoutOrder = idx,
			Parent = accentRow,
		}, { Factory.round(), Factory.stroke("Border", 0.35) })
		Interact.press(dot, 0.90, self.cleanup)
		self.cleanup:connect(dot.Activated, function()
			Sound.play("click")
			window:SetAccent(item.color)
		end)
	end

	local resetAccBtn = Factory.button({
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.28,
		LayoutOrder = 99,
		Parent = accentRow,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("SM"), Factory.stroke("Border", 0.5), Factory.padding(0, 8) })
	Factory.text({
		Text = "Reset Colors",
		Typography = "Hint",
		TextSize = 11,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Parent = resetAccBtn,
		Theme = { TextColor3 = "TextSecondary" },
	})
	self.cleanup:connect(resetAccBtn.Activated, function()
		Sound.play("click")
		Theme.clearOverrides()
	end)

	-- Custom Hex color inputs + Save/Load Custom Theme
	local customColorRow = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 6,
		Parent = root,
	}, { Factory.list(6) })

	local tokenEditors = {}
	for idx, tok in ipairs(EDITABLE_TOKENS) do
		local r = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
			LayoutOrder = idx,
			Parent = customColorRow,
		}, { Factory.list(8, true) })
		local swatch = Factory.new("Frame", {
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = Theme.get(tok.key),
			LayoutOrder = 1,
			Parent = r,
		}, { Factory.corner("XS"), Factory.stroke("Border", 0.4) })
		Factory.text({
			Text = tok.label,
			Typography = "Control",
			TextSize = 12,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			Parent = r,
			Theme = { TextColor3 = "TextSecondary" },
		}, { Factory.fill() })
		local hexWrap = Factory.new("Frame", {
			Size = UDim2.fromOffset(96, 26),
			BackgroundTransparency = if glass then 0.3 else 0.08,
			LayoutOrder = 3,
			Parent = r,
			Theme = { BackgroundColor3 = "Background" },
		}, { Factory.corner("SM"), Factory.stroke("Border", 0.45), Factory.padding(0, 8) })
		local hexBox = Factory.new("TextBox", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "#" .. Theme.get(tok.key):ToHex(),
			ClearTextOnFocus = false,
			FontFace = Theme.Fonts.Medium,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = hexWrap,
			Theme = { TextColor3 = "TextPrimary" },
		})
		self.cleanup:connect(hexBox.FocusLost, function()
			local raw = string.gsub(hexBox.Text or "", "^%s*(.-)%s*$", "%1")
			local okC, col = pcall(Color3.fromHex, raw)
			if okC and typeof(col) == "Color3" then
				Sound.play("click")
				if tok.key == "Accent" then
					window:SetAccent(col)
				else
					Theme.setToken(tok.key, col)
				end
			else
				hexBox.Text = "#" .. Theme.get(tok.key):ToHex()
			end
		end)
		table.insert(tokenEditors, { key = tok.key, swatch = swatch, box = hexBox })
	end

	-- Save / Load / Delete Custom Theme row
	local saveThemeRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = 7,
		Parent = root,
	}, { Factory.list(6, true) })
	local customNameWrap = Factory.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundTransparency = if glass then 0.3 else 0.08,
		LayoutOrder = 1,
		Parent = saveThemeRow,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.fill(), Factory.corner("MD"), Factory.stroke("Border", 0.45), Factory.padding(0, 8) })
	local customNameBox = Factory.new("TextBox", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		PlaceholderText = "Custom theme name...",
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Regular,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = customNameWrap,
		Theme = { TextColor3 = "TextPrimary", PlaceholderColor3 = "TextMuted" },
	})

	local function makeSmallBtn(parentF: Instance, order: number, text: string, primary: boolean?)
		local b = Factory.button({
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = if primary then 0 else 0.25,
			LayoutOrder = order,
			Parent = parentF,
			Theme = { BackgroundColor3 = if primary then "Accent" else "SurfaceActive" },
		}, { Factory.corner("MD"), if primary then nil else Factory.stroke("Border", 0.5), Factory.padding(0, 10) })
		Factory.text({
			Text = text,
			Typography = "Hint",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			Parent = b,
			Theme = { TextColor3 = if primary then "OnAccent" else "TextPrimary" },
		})
		Interact.press(b, 0.96, self.cleanup)
		return b
	end

	local saveThemeBtn = makeSmallBtn(saveThemeRow, 2, "Save", true)
	local loadThemeBtn = makeSmallBtn(saveThemeRow, 3, "Load", false)
	local delThemeBtn = makeSmallBtn(saveThemeRow, 4, "Delete", false)

	self.cleanup:connect(saveThemeBtn.Activated, function()
		Sound.play("click")
		local ok, res = window:SaveTheme(customNameBox.Text)
		if ok then
			window:Notify({ Title = "Theme Saved", Content = `Saved custom theme "{res}".`, Kind = "Success" })
		else
			window:Notify({ Title = "Save Theme", Content = tostring(res), Kind = "Warning" })
		end
	end)
	self.cleanup:connect(loadThemeBtn.Activated, function()
		Sound.play("click")
		local ok, res = window:LoadTheme(customNameBox.Text)
		if ok then
			window:Notify({ Title = "Theme Loaded", Content = `Applied "{res}".`, Kind = "Success" })
		else
			window:Notify({ Title = "Load Theme", Content = tostring(res), Kind = "Warning" })
		end
	end)
	self.cleanup:connect(delThemeBtn.Activated, function()
		Sound.play("click")
		if customNameBox.Text ~= "" then
			window:DeleteTheme(customNameBox.Text)
			window:Notify({ Title = "Theme Deleted", Content = `Removed "{customNameBox.Text}".`, Kind = "Info" })
		end
	end)

	-- 3. Background Wallpaper
	sectionCaption("Window Background Wallpaper", 8)
	local bgRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = 9,
		Parent = root,
	}, { Factory.list(6, true) })
	local bgWrap = Factory.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundTransparency = if glass then 0.3 else 0.08,
		LayoutOrder = 1,
		Parent = bgRow,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.fill(), Factory.corner("MD"), Factory.stroke("Border", 0.45), Factory.padding(0, 8), Factory.list(6, true) })
	Icons.create({ Icon = "image", Color = "TextMuted" }, 13, { LayoutOrder = 1, Parent = bgWrap })
	local bgBox = Factory.new("TextBox", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		Text = window:GetBackground() or "",
		PlaceholderText = "rbxassetid://... or Asset ID",
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Regular,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
		Parent = bgWrap,
		Theme = { TextColor3 = "TextPrimary", PlaceholderColor3 = "TextMuted" },
	}, { Factory.fill() })
	local applyBgBtn = makeSmallBtn(bgRow, 2, "Apply", true)
	local clearBgBtn = makeSmallBtn(bgRow, 3, "Clear", false)

	self.cleanup:connect(applyBgBtn.Activated, function()
		Sound.play("click")
		local raw = string.gsub(bgBox.Text or "", "^%s*(.-)%s*$", "%1")
		if string.match(raw, "^%d+$") then
			raw = "rbxassetid://" .. raw
			bgBox.Text = raw
		end
		window:SetBackground(raw)
		window:Notify({ Title = "Wallpaper Updated", Content = if raw == "" then "Cleared background image." else "Applied custom wallpaper.", Kind = "Success" })
	end)
	self.cleanup:connect(clearBgBtn.Activated, function()
		Sound.play("click")
		bgBox.Text = ""
		window:SetBackground("")
	end)

	-- Wallpaper opacity pill selector
	local function makeOptionStrip(order: number, caption: string, items: { string }, currentFn: () -> string, onPick: (string) -> ())
		local row = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = root,
		}, { Factory.list(6, true) })
		Factory.text({
			Text = caption,
			Typography = "Control",
			TextSize = 12,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 1,
			Parent = row,
			Theme = { TextColor3 = "TextSecondary" },
		}, { Factory.fill() })

		local strip = Factory.new("Frame", {
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = if glass then 0.35 else 0.12,
			LayoutOrder = 2,
			Parent = row,
			Theme = { BackgroundColor3 = "Background" },
		}, { Factory.corner("SM"), Factory.stroke("Border", 0.45), Factory.padding(2, 2), Factory.list(2, true) })

		local btns = {}
		local function paint()
			local cur = currentFn()
			for _, it in ipairs(btns) do
				local on = (it.value == cur)
				Interact.recolor(it.btn, { BackgroundColor3 = if on then "Accent" else "SurfaceActive" }, Theme.Motion.Hover)
				Animations.tween(it.btn, { BackgroundTransparency = if on then 0.80 else 1 }, Theme.Motion.Hover)
				Interact.recolor(it.lbl, { TextColor3 = if on then "Accent" else "TextSecondary" }, Theme.Motion.Hover)
			end
		end
		for idx, val in ipairs(items) do
			local b = Factory.button({
				Size = UDim2.fromOffset(0, 22),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				LayoutOrder = idx,
				Parent = strip,
				Theme = { BackgroundColor3 = "Accent" },
			}, { Factory.corner("XS"), Factory.padding(0, 8) })
			local l = Factory.text({
				Text = val,
				Typography = "Hint",
				FontFace = Theme.Fonts.SemiBold,
				TextSize = 11,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				TextTruncate = Enum.TextTruncate.None,
				Parent = b,
				Theme = { TextColor3 = "TextSecondary" },
			})
			table.insert(btns, { value = val, btn = b, lbl = l })
			self.cleanup:connect(b.Activated, function()
				Sound.play("click")
				onPick(val)
				paint()
			end)
		end
		paint()
		return paint
	end

	makeOptionStrip(10, "Wallpaper Opacity", { "20%", "40%", "65%", "85%" }, function()
		local op = math.round((1 - (window._bgTransparency or 0.72)) * 100)
		if op >= 75 then return "85%" elseif op >= 52 then return "65%" elseif op >= 30 then return "40%" else return "20%" end
	end, function(val)
		local pct = tonumber(string.match(val, "%d+")) or 40
		window:SetBackgroundTransparency(1 - pct / 100)
	end)

	-- 4. Layout, Atmosphere & Feel controls
	if options.ShowAtmosphere ~= false then
		sectionCaption("Layout, Atmosphere & Feel", 11)
		makeOptionStrip(12, "UI Density", { "Compact", "Default", "Comfortable" }, function()
			return window:GetDensity()
		end, function(v) window:SetDensity(v) end)

		makeOptionStrip(13, "Corner Radius", { "Sharp", "Default", "Rounded", "Pill" }, function()
			return window:GetCornerRadius()
		end, function(v) window:SetCornerRadius(v) end)

		makeOptionStrip(14, "Ambient Weather", { "Off", "Snow", "Rain", "Stars", "Dust" }, function()
			return if window.backdrop then window.backdrop.weatherMode else "Off"
		end, function(v) window:SetWeather(v) end)

		makeOptionStrip(15, "Backdrop Dim", { "Off", "Soft", "Medium", "Deep" }, function()
			if not window.backdrop or not window.backdrop.enabled then return "Off" end
			local d = window.backdrop.dim
			if d >= 0.5 then return "Deep" elseif d >= 0.3 then return "Medium" else return "Soft" end
		end, function(v)
			if v == "Off" then
				window:SetBackdrop(false)
			elseif v == "Soft" then
				window:SetBackdrop(true); window:SetDim(0.20)
			elseif v == "Medium" then
				window:SetBackdrop(true); window:SetDim(0.38)
			else
				window:SetBackdrop(true); window:SetDim(0.58)
			end
		end)

		makeOptionStrip(16, "UI Sound Effects", { "On", "Muted" }, function()
			return if window:IsSoundEnabled() then "On" else "Muted"
		end, function(v) window:SetSoundEnabled(v == "On") end)

		makeOptionStrip(17, "Drag Skeleton", { "Off", "On" }, function()
			return if window:GetDragSkeleton() then "On" else "Off"
		end, function(v) window:SetDragSkeleton(v == "On") end)

		makeOptionStrip(18, "Device Preview", { "Desktop", "Phone H", "Phone V" }, function()
			local m = if window.GetPreviewMode then window:GetPreviewMode() else "Desktop"
			if m == "Phone Landscape" then return "Phone H"
			elseif m == "Phone Portrait" then return "Phone V"
			else return "Desktop" end
		end, function(v)
			if not window.SetPreviewMode then return end
			if v == "Phone H" then
				window:SetPreviewMode("Phone Landscape")
			elseif v == "Phone V" then
				window:SetPreviewMode("Phone Portrait")
			else
				window:SetPreviewMode("Desktop")
			end
		end)
	end

	local function syncThemeUI()
		buildPresets()
		for _, ed in ipairs(tokenEditors) do
			local c = Theme.get(ed.key)
			if typeof(c) == "Color3" then
				ed.swatch.BackgroundColor3 = c
				ed.box.Text = "#" .. c:ToHex()
			end
		end
	end

	self.cleanup:add(Theme.onChanged(syncThemeUI))
	syncThemeUI()

	return self
end

function ThemeManager:Destroy()
	self.cleanup:clean()
end

return ThemeManager

end

-- Overlays/LayoutEditor
loaders[nodes["Overlays/LayoutEditor"]] = function(script, require)
local Library = script.Parent.Parent
local Factory = require(Library.Core.Factory)
local Button = require(Library.Components.Button)
local Dialog = require(script.Parent.Dialog)

local LayoutEditor = {}
LayoutEditor.__index = LayoutEditor

local function bounded(value, low, high)
	if type(value) ~= "number" or value ~= value then return nil end
	return math.clamp(math.round(value), low, high)
end

function LayoutEditor.new(window)
	local saved = window:_loadLayout() or {}
	return setmetatable({
		window = window, entries = {}, groups = {}, serial = 0,
		items = if type(saved.items) == "table" then saved.items else {},
		orders = if type(saved.orders) == "table" then saved.orders else {},
	}, LayoutEditor)
end

function LayoutEditor:_save()
	self.window:_saveLayout(self.items, self.orders)
end

function LayoutEditor:_style(entry)
	local pref = self.items[entry.key]
	return if type(pref) == "table" then pref else {}
end

function LayoutEditor:_arrange(group)
	local defaults = table.clone(group.entries)
	table.sort(defaults, function(a, b)
		return if a.order == b.order then a.serial < b.serial else a.order < b.order
	end)
	local saved = self.orders[group.key]
	local ranks, ranked = {}, {}
	if type(saved) == "table" then
		for rank, id in ipairs(saved) do
			if type(id) == "string" then ranks[id] = rank end
		end
		for _, entry in defaults do
			if ranks[entry.key] then table.insert(ranked, entry) end
		end
		table.sort(ranked, function(a, b) return ranks[a.key] < ranks[b.key] end)
	end
	if #ranked < 2 then
		for _, entry in defaults do entry.root.LayoutOrder = entry.order end
		group.visibleOrder = defaults
	else
		local used, lastOrder = 0, nil
		group.visibleOrder = {}
		for _, base in defaults do
			local entry = base
			if ranks[base.key] then
				used += 1
				entry = ranked[used]
			end
			local order = if lastOrder then math.max(base.order, lastOrder + 1) else base.order
			entry.root.LayoutOrder = order
			lastOrder = order
			table.insert(group.visibleOrder, entry)
		end
	end
	if group.refresh then group.refresh() end
end

function LayoutEditor:_apply(entry)
	local pref = self:_style(entry)
	local root, spec = entry.root, entry.spec
	local hidden = pref.hidden == true
	local width = if spec.Width then bounded(pref.width, 75, 100) else nil
	if width or entry.sizedWidth then
		local x = if width then UDim.new(width / 100, 0) else entry.originalWidth
		local y = root.Size.Y
		root.Size = UDim2.new(x.Scale, x.Offset, y.Scale, y.Offset)
		entry.sizedWidth = width ~= nil
	end

	local height = if spec.HeightTarget then bounded(pref.height, 0, 220) or 0 else 0
	local buttonWidth = if spec.Button then bounded(pref.buttonWidth, 0, 180) or 0 else 0
	if height > 0 or buttonWidth > 0 then
		if not entry.constraint then
			local target = spec.HeightTarget
			entry.constraint = target:FindFirstChildOfClass("UISizeConstraint")
			if entry.constraint then
				entry.constraintMin = entry.constraint.MinSize
			else
				entry.constraint = Factory.new("UISizeConstraint", { Parent = target })
			end
		end
		local constraint = entry.constraint
		local base = entry.constraintMin or Vector2.zero
		constraint.MinSize = Vector2.new(
			math.min(constraint.MaxSize.X, math.max(base.X, buttonWidth)),
			math.min(constraint.MaxSize.Y, math.max(base.Y, height))
		)
	elseif entry.constraint then
		if entry.constraintMin then
			entry.constraint.MinSize = entry.constraintMin
		else
			entry.constraint:Destroy()
		end
		entry.constraint, entry.constraintMin = nil, nil
	end

	local container = spec.Section or spec.GridOwner
	if container then
		container:_applyLayoutSettings(
			bounded(pref.columns, 1, 3), bounded(pref.tileHeight, 0, 240), bounded(pref.spacing, 0, 24)
		)
	end
	if hidden ~= entry.hidden then
		entry.hidden = hidden
		local owner = entry.owner
		if owner.SetVisible and owner.visible ~= nil then
			owner.layoutHidden = hidden
			owner:SetVisible(owner.visible)
		else
			root.Visible = not hidden and entry.originalVisible
		end
		if spec.OnVisibility then spec.OnVisibility() end
	end
end

function LayoutEditor:register(ctx, groupId, id, owner, spec)
	if not ctx.layoutScope or spec.Editable == false then return end
	local root = owner.Instance
	local base = `{groupId}/{#id}:{id}`
	local key, suffix = base, 1
	while self.entries[key] do
		suffix += 1
		key = `{base}~{suffix}`
	end
	local group = self.groups[groupId]
	if not group then
		group = { key = groupId, scope = ctx.layoutScope, entries = {}, refresh = spec.GroupRefresh }
		self.groups[groupId] = group
	end
	self.serial += 1
	local entry = {
		key = key, owner = owner, root = root, spec = spec, group = group, serial = self.serial,
		order = root.LayoutOrder, originalWidth = root.Size.X, originalVisible = root.Visible, hidden = false,
	}
	self.entries[key] = entry
	table.insert(group.entries, entry)
	entry.destroyConnection = root.Destroying:Connect(function()
		self.entries[key] = nil
		local index = table.find(group.entries, entry)
		if index then table.remove(group.entries, index) end
		if #group.entries == 0 then
			self.groups[group.key] = nil
		elseif not self.window.destroyed then
			self:_arrange(group)
		end
	end)
	self:_apply(entry)
	self:_arrange(group)
	return key
end

function LayoutEditor:_move(entry, amount)
	if self.entries[entry.key] ~= entry then return end
	local group = entry.group
	local index = table.find(group.visibleOrder, entry)
	if not index or not group.visibleOrder[index + amount] then return end
	local ids = {}
	for i, item in group.visibleOrder do ids[i] = item.key end
	ids[index], ids[index + amount] = ids[index + amount], ids[index]
	self.orders[group.key] = ids
	self:_arrange(group)
	self:_save()
end

function LayoutEditor:_set(entry, field, value)
	if self.entries[entry.key] ~= entry then return end
	local pref = self:_style(entry)
	pref[field] = value
	self.items[entry.key] = if next(pref) then pref else nil
	self:_apply(entry)
	self:_save()
end

function LayoutEditor:_reset(scope, entry)
	if entry then
		if self.entries[entry.key] ~= entry then return end
		self.items[entry.key] = nil
		local ids = self.orders[entry.group.key]
		if type(ids) == "table" then
			local index = table.find(ids, entry.key)
			if index then table.remove(ids, index) end
			if #ids < 2 then self.orders[entry.group.key] = nil end
		end
		self:_apply(entry)
		self:_arrange(entry.group)
	else
		for key in self.items do
			for id in scope do
				if string.sub(key, 1, #id + 1) == id .. "/" then self.items[key] = nil end
			end
		end
		for key in self.orders do
			for id in scope do
				if string.sub(key, 1, #id + 1) == id .. "/" then self.orders[key] = nil end
			end
		end
		for _, item in self.entries do
			if scope[item.group.scope] then self:_apply(item) end
		end
		for _, group in self.groups do
			if scope[group.scope] then self:_arrange(group) end
		end
	end
	self:_save()
end

local function entryTitle(entry)
	local owner = entry.owner
	local options = owner.options or {}
	return options.Label or options.Title or entry.spec.Title or entry.root.Name
end

function LayoutEditor:open()
	if self.popup then return end
	local window = self.window
	local page = window.current
	if not page then
		window:Notify({ Title = "Edit Layout", Content = "Open a page to edit its layout." })
		return
	end
	local scope = { [page.ctx.layoutScope] = true }
	if page.activeSubTab then scope[page.activeSubTab.ctx.layoutScope] = true end
	local popup, list, footer = Dialog.panel(window.popups, {
		Name = "LayoutEditor", Title = "Edit Layout", Width = 470, Height = 490, Footer = true,
		Group = "layout-editor", OnClose = function() self.popup = nil end,
	})
	self.popup = popup
	local back = Button.make({ Text = "Back", Height = 44, Variant = "Ghost", LayoutOrder = 1 })
	local reset, resetLabel = Button.make({ Text = "Reset page", Height = 44, LayoutOrder = 2 })
	back.Parent, reset.Parent = footer, footer

	local selected, draw
	local rows = {}
	local function add(root)
		root.LayoutOrder, root.Parent = #rows + 1, list
		table.insert(rows, root)
		return root
	end
	local function line(text, size, secondary)
		return add(Factory.text({
			Text = text, Size = UDim2.new(1, 0, 0, size), TextWrapped = true,
			Typography = if secondary then "Description" else "Feature",
			Theme = { TextColor3 = if secondary then "TextSecondary" else "TextPrimary" },
		}))
	end
	local function stepper(label, values, current, format, onStep)
		local root = add(Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1,
		}, { Factory.list(6, true) }))
		Factory.text({
			Text = label, Size = UDim2.fromOffset(0, 44), Parent = root, LayoutOrder = 1,
		}, { Factory.fill() })
		local index = 1
		while index < #values and values[index] < current do index += 1 end
		local less = Button.make({ Text = "−", Width = 44, Height = 44, LayoutOrder = 2 })
		less.Interactable, less.Parent = index > 1, root
		Factory.text({
			Text = format(current), TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromOffset(66, 44), Parent = root, LayoutOrder = 3,
		})
		local more = Button.make({ Text = "+", Width = 44, Height = 44, LayoutOrder = 4 })
		more.Interactable, more.Parent = index < #values, root
		less.Activated:Connect(function() if index > 1 then onStep(values[index - 1]) end end)
		more.Activated:Connect(function() if index < #values then onStep(values[index + 1]) end end)
	end
	local function defaultOrPx(value)
		return if value == 0 then "Default" else `{value} px`
	end

	draw = function()
		for _, row in rows do row:Destroy() end
		table.clear(rows)
		if selected and self.entries[selected.key] ~= selected then selected = nil end
		back.Visible = selected ~= nil
		resetLabel.Text = if selected then "Reset element" else "Reset page"
		if selected then
			local entry, spec = selected, selected.spec
			local pref = self:_style(entry)
			line(entryTitle(entry), 24, false)
			local group = entry.group.visibleOrder
			local position = table.find(group, entry) or 1
			if #group > 1 then
				local orderRow = add(Factory.new("Frame", {
					Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1,
				}, { Factory.list(6, true) }))
				for i, action in { { "Move up", -1, position > 1 }, { "Move down", 1, position < #group } } do
					local button = Button.make({ Text = action[1], Height = 44, LayoutOrder = i })
					button.Interactable, button.Parent = action[3], orderRow
					button.Activated:Connect(function() self:_move(entry, action[2]); draw() end)
				end
			end
			local visible = add(Button.make({ Text = if pref.hidden then "Show element" else "Hide element", Height = 44 }))
			visible.Activated:Connect(function() self:_set(entry, "hidden", if not pref.hidden then true else nil); draw() end)
			local function change(field, default)
				return function(value)
					self:_set(entry, field, if value == default then nil else value)
					draw()
				end
			end
			if spec.Width then
				stepper("Width", { 75, 80, 85, 90, 95, 100 }, bounded(pref.width, 75, 100) or 100,
					function(value) return `{value}%` end, change("width", 100))
			end
			if spec.HeightTarget then
				stepper(spec.HeightLabel or "Minimum height", { 0, 44, 56, 72, 88, 108, 132, 160, 200 },
					bounded(pref.height, 0, 220) or 0, defaultOrPx, change("height", 0))
			end
			if spec.Button then
				stepper("Button width", { 0, 64, 88, 112, 136, 160, 180 },
					bounded(pref.buttonWidth, 0, 180) or 0, defaultOrPx, change("buttonWidth", 0))
			end
			if spec.GridItem then
				line("Set tile dimensions from the parent grid.", 36, true)
			end
			if spec.Section or spec.GridOwner then
				stepper(if spec.Section then "Card spacing" else "Control spacing", { -1, 0, 4, 8, 12, 16, 20, 24 },
					bounded(pref.spacing, 0, 24) or -1,
					function(value) return if value == -1 then "Default" else `{value} px` end, change("spacing", -1))
				if spec.GridOwner or spec.Section.grid then
					stepper("Grid columns", { 0, 1, 2, 3 }, bounded(pref.columns, 1, 3) or 0,
						function(value) return if value == 0 then "Auto" else tostring(value) end, change("columns", 0))
					local heights = if spec.GridOwner then { 0, 64, 80, 96, 112, 128, 152, 176, 200 }
						else { 0, 128, 152, 176, 200, 224, 240 }
					stepper("Tile height", heights, bounded(pref.tileHeight, 0, 240) or 0,
						defaultOrPx, change("tileHeight", 0))
				end
			end
			return
		end

		local children = {}
		for _, entry in self.entries do
			if not scope[entry.group.scope] then continue end
			local parent = entry.spec.Parent or ""
			children[parent] = children[parent] or {}
			table.insert(children[parent], entry)
		end
		local function addChildren(parent, depth)
			local entries = children[parent] or {}
			table.sort(entries, function(a, b)
				if a.group.scope ~= b.group.scope then return a.group.scope < b.group.scope end
				if a.root.LayoutOrder ~= b.root.LayoutOrder then return a.root.LayoutOrder < b.root.LayoutOrder end
				return a.serial < b.serial
			end)
			for _, entry in entries do
				local indent = math.min(depth, 3) * 12
				local row = add(Factory.button({
					Size = UDim2.new(1, 0, 0, 48), BackgroundTransparency = 0,
					Theme = { BackgroundColor3 = "Surface" },
				}, { Factory.corner("MD") }))
				Factory.text({
					Text = entryTitle(entry), Size = UDim2.new(1, -24 - indent, 0, 21),
					Position = UDim2.fromOffset(10 + indent, 4), Parent = row,
				})
				Factory.text({
					Text = entry.spec.Kind .. (if entry.hidden then " · Hidden" else ""), Typography = "Hint",
					Size = UDim2.new(1, -24 - indent, 0, 16), Position = UDim2.fromOffset(10 + indent, 25),
					Theme = { TextColor3 = "TextSecondary" }, Parent = row,
				})
				row.Activated:Connect(function()
					selected, list.CanvasPosition = entry, Vector2.zero
					draw()
				end)
				addChildren(entry.key, depth + 1)
			end
		end
		addChildren("", 0)
		reset.Interactable = #rows > 0
		if #rows == 0 then line("No editable elements on this page.", 34, true) end
	end
	back.Activated:Connect(function()
		selected, list.CanvasPosition = nil, Vector2.zero
		draw()
	end)
	reset.Activated:Connect(function()
		if selected then
			self:_reset(scope, selected)
			draw()
			return
		end
		window:Confirm({
			Title = "Reset this page's layout?", Content = "Restore the original sizes, order, and visibility.",
			ConfirmText = "Reset layout", OnConfirm = function()
				self:_reset(scope)
				if popup.open then draw() end
			end,
		})
	end)
	draw()
end

function LayoutEditor:Destroy()
	if self.popup then self.popup.close() end
	for _, entry in self.entries do entry.destroyConnection:Disconnect() end
	table.clear(self.entries)
	table.clear(self.groups)
end

return LayoutEditor

end

-- Overlays/Tasks
loaders[nodes["Overlays/Tasks"]] = function(script, require)
local Library = script.Parent.Parent
local Factory = require(Library.Core.Factory)
local Theme = require(Library.Core.Theme)
local Button = require(Library.Components.Button)
local Progress = require(Library.Components.Display).Progress
local Dialog = require(script.Parent.Dialog)

local Tasks = {}
Tasks.__index = Tasks

export type Options = { Title: string, Cancelable: boolean?, Retry: boolean? }
export type Context = {
	Update: (Context, string, number?) -> (),
	IsCancelled: (Context) -> boolean,
	BeginCommit: (Context) -> boolean,
}

local STATES = {
	Running = { Label = "Running", Color = "Accent" },
	Cancelling = { Label = "Cancelling…", Color = "Warning" },
	Succeeded = { Label = "Completed", Color = "Success" },
	Failed = { Label = "Failed", Color = "Danger" },
	Cancelled = { Label = "Cancelled", Color = "TextSecondary" },
}
local HISTORY_LIMIT = 24

local function isRunning(record)
	return record.state == "Running" or record.state == "Cancelling"
end

function Tasks.new(window)
	return setmetatable({ window = window, records = {}, rows = {} }, Tasks)
end

function Tasks:_changed()
	if self.destroyed then return end
	local active, failed, completed, current = 0, 0, 0, nil
	for i = #self.records, 1, -1 do
		local record = self.records[i]
		if isRunning(record) then
			active += 1
			current = record
		else
			completed += 1
			if completed > HISTORY_LIMIT then
				table.remove(self.records, i)
				local row = self.rows[record]
				if row then
					row.progress:Destroy()
					row.root:Destroy()
					self.rows[record] = nil
				end
			elseif record.state == "Failed" then
				failed += 1
			end
		end
	end
	if self.badge then
		self.badge.Text = if active > 9 then "9+" elseif active > 0 then tostring(active) else "!"
		self.badge.Visible = active > 0 or failed > 0
		Theme.bind(self.badge, { BackgroundColor3 = if active > 0 then "Accent" else "Danger" })
	end
	local island = self.window.island
	if island then
		local text = if active > 0 then `{active} running` elseif failed > 0 then `{failed} failed` else nil
		if active == 1 and current and current.progress ~= nil then
			text = `1 running · {math.round(current.progress * 100)}%`
		end
		if not text then
			if self.islandStatus then self.islandStatus:Remove() end
			self.islandStatus = nil
		elseif not self.islandStatus or not self.islandStatus.alive then
			self.islandStatus = island:addStatus({
				Id = "_macuiTasks", Title = "Tasks", Value = text, Kind = if active > 0 then "Accent" else "Warning",
				PinToHome = false, ShowInCompact = true,
			})
		elseif self.islandStatus:GetValue() ~= text then
			self.islandStatus:SetValue(text, if active > 0 then "Accent" else "Warning")
		end
	end
	if self.popup then self:_render() end
end

function Tasks:_start(record)
	record.state, record.stage, record.progress, record.message = "Running", "Starting…", nil, nil
	record.canCancel = record.options.Cancelable == true
	local owner = self
	local context = {}
	function context:IsCancelled()
		return owner.destroyed or record.context ~= self or record.state == "Cancelling"
	end
	function context:Update(stage, progress)
		if owner.destroyed or record.state ~= "Running" or record.context ~= self then return end
		assert(type(stage) == "string" and stage ~= "", "A task stage must be a non-empty string")
		assert(progress == nil or (type(progress) == "number" and progress == progress
			and progress >= 0 and progress <= 1), "Task progress must be between 0 and 1")
		record.stage, record.progress = stage, progress
		owner:_changed()
	end
	function context:BeginCommit()
		if record.context ~= self or record.state ~= "Running" or owner.destroyed then return false end
		record.canCancel = false
		owner:_changed()
		return true
	end
	record.context = context
	self:_changed()
	task.defer(function()
		if self.destroyed then return end
		local ok, result
		if not context:IsCancelled() then ok, result = pcall(record.work, context) end
		if self.destroyed then return end
		if context:IsCancelled() then
			record.state, record.message = "Cancelled", "The task was cancelled."
		elseif ok then
			record.state, record.message = "Succeeded", if type(result) == "string" then result else "Done."
		else
			record.state, record.message = "Failed", tostring(result)
		end
		record.context, record.canCancel = nil, false
		if record.state ~= "Failed" or not record.options.Retry then record.work = nil end
		self:_changed()
	end)
end

function Tasks:run(options: Options, work: (Context) -> string?)
	assert(type(options.Title) == "string" and options.Title ~= "", "Tasks need a title")
	assert(type(work) == "function", "Tasks need a callback")
	if self.destroyed then return end
	local record = { options = table.clone(options), work = work }
	table.insert(self.records, record)
	self:_start(record)
end

function Tasks:_row(record)
	local root = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
		Parent = self.list, Theme = { BackgroundColor3 = "Surface" },
	}, { Factory.corner("MD"), Factory.padding(10), Factory.list(5) })
	Factory.text({
		Text = record.options.Title, Typography = "Feature", Size = UDim2.new(1, 0, 0, 20), Parent = root,
	})
	local state = Factory.text({
		Typography = "Description", Size = UDim2.new(1, 0, 0, 17), LayoutOrder = 1, Parent = root,
	})
	local detail = Factory.text({
		TextWrapped = true, TextTruncate = Enum.TextTruncate.None, Typography = "Description",
		Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2,
		Theme = { TextColor3 = "TextSecondary" }, Parent = root,
	})
	local progress = Progress.new(self.window.ctx, root, { Title = "", Width = 72, LayoutOrder = 3, Value = 0 })
	local action, actionLabel = Button.make({ Text = "Cancel", Height = 36, Width = 96, Variant = "Secondary", LayoutOrder = 4 })
	action.Parent = root
	action.Activated:Connect(function()
		if record.state == "Running" and record.canCancel then
			record.state, record.canCancel = "Cancelling", false
			self:_changed()
		elseif record.state == "Failed" and record.work then
			self:_start(record)
		end
	end)
	return { root = root, state = state, detail = detail, progress = progress, progressValue = 0,
		action = action, actionLabel = actionLabel }
end

function Tasks:_render()
	self.empty.Visible = #self.records == 0
	local order = 0
	for _, running in { true, false } do
		for i = #self.records, 1, -1 do
			local record = self.records[i]
			if isRunning(record) ~= running then continue end
			order += 1
			local row = self.rows[record] or self:_row(record)
			self.rows[record] = row
			local status = STATES[record.state]
			row.root.LayoutOrder = order
			row.state.Text = status.Label
			Theme.bind(row.state, { TextColor3 = status.Color })
			row.detail.Visible = not running
			row.detail.Text = record.message or ""
			row.progress.Instance.Visible = running
			row.progress.titleLabel.Text = record.stage
			local progress = if running then record.progress else 0
			if row.progressValue ~= progress then
				row.progressValue = progress
				row.progress:SetValue(progress)
			end
			row.action.Visible = record.canCancel or (record.state == "Failed" and record.work ~= nil)
			row.actionLabel.Text = if record.state == "Failed" then "Retry" else "Cancel"
		end
	end
end

function Tasks:open()
	if self.destroyed or self.popup then return end
	self.popup, self.list = Dialog.panel(self.window.popups, {
		Name = "TasksPanel", Title = "Tasks", Width = 420, Height = 400, Group = "tasks",
		OnClose = function()
			for _, row in self.rows do
				row.progress:SetValue(0)
				row.progress:Destroy()
			end
			table.clear(self.rows)
			self.popup, self.list, self.empty = nil, nil, nil
		end,
	})
	self.empty = Factory.text({
		Text = "No tasks yet", Size = UDim2.new(1, 0, 0, 44), TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "TextSecondary" }, Parent = self.list,
	})
	self:_render()
end

function Tasks:Destroy()
	self.destroyed = true
	if self.popup then self.popup.close() end
	if self.islandStatus then self.islandStatus:Remove() end
	table.clear(self.records)
end

return Tasks

end

-- Window/Window
loaders[nodes["Window/Window"]] = function(script, require)
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Library = script.Parent.Parent
local Core = Library.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Shadow = require(Core.Shadow)
local Store = require(Core.Store)
local Registry = require(Core.Registry)
local Util = require(Core.Util)
local Blur = require(Core.Blur)
local Sound = require(Core.Sound)
local PopupManager = require(Library.Overlays.PopupManager)
local Notifications = require(Library.Overlays.Notifications)
local CommandPalette = require(Library.Overlays.CommandPalette)
local Dialog = require(Library.Overlays.Dialog)
local Tasks = require(Library.Overlays.Tasks)
local LayoutEditor = require(Library.Overlays.LayoutEditor)
local Backdrop = require(Library.Overlays.Backdrop)
local Gate = require(Library.Overlays.Gate)
local Intro = require(Library.Overlays.Intro)
local ConfigManager = require(Library.Components.ConfigManager)
local ThemeManager = require(Library.Components.ThemeManager)
local TableComponent = require(Library.Components.Table)
local Button = require(Library.Components.Button)
local DynamicIsland = require(Library.Overlays.DynamicIsland)
local Display = require(Library.Components.Display)
local Sidebar = require(script.Parent.Sidebar)
local Account = require(script.Parent.Account)
local Home = require(script.Parent.Home)
local Page = require(script.Parent.Page)
local DragResize = require(script.Parent.DragResize)
local MobileLauncher = require(script.Parent.MobileLauncher)

local HEADER = 48
local MARGIN = 12
local NARROW = 680
local MIN_SCALE = 0.95
-- Touch screens whose short side is at most this are phones: the window adapts its size, not just its scale.
local COMPACT_VIEWPORT = 600
-- Short side (px) at which a phone shows the interface at full size; smaller phones scale down from here.
local COMPACT_REFERENCE = 420
local COMPACT_MIN_SCALE = 0.72
-- Room around the window for its drop shadow; the shadow group clips at its own bounds.
local SHADOW_PAD = 48

local Window = {}
Window.__index = Window

-- The sidebar's glass follows the window's, scaled from their default pairing (Theme.Glass).
local function sidebarAlpha(alpha: number): number
	return math.clamp(Theme.Glass.Sidebar * alpha / Theme.Glass.Window, 0, 0.9)
end

export type Options = {
	Title: string?,
	Subtitle: string?,
	Icon: any?,
	AnimatedIcon: { [string]: any }?,
	Account: Account.Options?,
	AutoCensorUser: boolean?,
	Home: (boolean | Home.Options)?,
	Theme: string?,
	Size: UDim2?,
	MinSize: Vector2?,
	ToggleKey: Enum.KeyCode?,
	MaximizeKey: Enum.KeyCode?, -- Ctrl+Shift+key; Unknown disables the recovery shortcut.
	Resizable: boolean?,
	Draggable: boolean?,
	MobileTouchDrag: boolean?,
	MobileToggleButton: boolean?,
	MobileTogglePosition: "Left" | "Right"?,
	Maximizable: boolean?,
	Scale: number?,
	AutoScale: boolean?,
	BlurEnabled: boolean?,
	BlurSize: number?,
	BlurTweenTime: number?,
	Acrylic: boolean?,
	BackgroundTransparency: number?,
	ReducedMotion: boolean?,
	Persistence: Store.Adapter?,
	LayoutId: string?,
	SearchPlaceholder: string?,
	PalettePreserveQuery: boolean?,
	Parent: Instance?,
	DisplayOrder: number?,
	Island: boolean?,
	IslandTitle: string?,
	IslandIcon: any?,
	IslandStyle: ("Show on Hover" | "Always Show")?,
	IslandDraggable: boolean?,
	IslandMaxPinned: number?,
	MinimizeOnStart: boolean?,
}

function Window.new(options: Options)
	local requestedBrandTitle = options and options.Title or nil
	local requestedBrandSubtitle = options and options.Subtitle or nil
	local requestedTitle = options and (options.IslandTitle or options.Title) or nil
	local requestedIcon = options and (options.IslandIcon or options.Icon) or nil
	options = Util.merge({
		Subtitle = "Account",
		Resizable = true,
		Draggable = true,
		MobileTouchDrag = true,
		MobileToggleButton = true,
		MobileTogglePosition = "Right",
		Maximizable = true,
		ToggleKey = Enum.KeyCode.RightShift,
		AutoScale = true,
		BlurEnabled = true,
		-- The glass only frosts what the blur softens; a stronger blur keeps text over busy scenes legible.
		BlurSize = 20,
		BlurTweenTime = 0.18,
		Acrylic = true,
		BackgroundTransparency = Theme.Glass.Window,
		Island = true,
		IslandStyle = "Show on Hover",
		IslandDraggable = true,
		IslandMaxPinned = 6,
		MinimizeOnStart = false,
	}, options)
	local account = Account.resolve(options)
	for _, key in { "MobileTouchDrag", "MobileToggleButton" } do
		assert(type(options[key]) == "boolean", `{key} must be a boolean`)
	end
	assert(options.MobileTogglePosition == "Left" or options.MobileTogglePosition == "Right", "MobileTogglePosition must be Left or Right")
	options.MaximizeKey = options.MaximizeKey or (if options.ToggleKey == Enum.KeyCode.M then Enum.KeyCode.F10 else Enum.KeyCode.M)
	assert(typeof(options.MaximizeKey) == "EnumItem" and options.MaximizeKey.EnumType == Enum.KeyCode, "MaximizeKey must be a KeyCode")
	assert(options.MaximizeKey == Enum.KeyCode.Unknown or (options.MaximizeKey ~= options.ToggleKey and options.MaximizeKey ~= Enum.KeyCode.K), "MaximizeKey conflicts with an existing window shortcut")
	for _, key in { "Scale", "BlurSize", "BlurTweenTime", "BackgroundTransparency" } do
		local value = options[key]
		assert(value == nil or (type(value) == "number" and value == value and math.abs(value) < math.huge), `{key} must be a finite number`)
	end
	options.Scale = math.clamp(options.Scale or 1, 0.6, 1.5)
	options.BackgroundTransparency = math.clamp(options.BackgroundTransparency, 0, 1)

	if options.Theme then
		Theme.set(options.Theme)
	end
	if options.Density then
		Theme.setDensity(options.Density)
	end
	if options.CornerRadius ~= nil then
		Theme.setCornerRadius(options.CornerRadius)
	end
	if options.Sounds ~= nil then
		Sound.setEnabled(options.Sounds == true)
	end
	if options.SoundVolume ~= nil then
		Sound.setVolume(options.SoundVolume)
	end
	if options.ReducedMotion ~= nil then
		Animations.reducedMotion = options.ReducedMotion
	end

	local requested = options.Size or UDim2.fromOffset(860, 520)
	local self = setmetatable({
		options = options,
		brandTitle = requestedBrandTitle or "MacUI",
		brandSubtitle = requestedBrandSubtitle or "",
		account = account,
		cleanup = Cleanup.new(),
		pages = {},
		pageOrder = {},
		history = {},
		historyIndex = 0,
		size = Vector2.new(requested.X.Offset, requested.Y.Offset),
		minSize = options.MinSize or Vector2.new(720, 440),
		scale = 1,
		visible = false,
		minimized = false,
		maximized = false,
		narrow = false,
		toggleKey = options.ToggleKey,
		dragSkeleton = options.DragSkeleton == true,
		previewMode = "Desktop",
		_previewSaved = nil,
		_previewBanner = nil,
		customSidebarWidth = if type(options.SidebarWidth) == "number" then math.clamp(options.SidebarWidth, 180, 320) else nil,
		_bgImage = options.Background or "",
		_bgTransparency = math.clamp(tonumber(options.BackgroundImageTransparency) or 0.72, 0, 1),
		_pinnedCards = {},
		_pinnedListeners = {},
	}, Window)
	local store = Store.new(options.Persistence)
	Account.initialize(self, store)
	local identity = Account.presentation(self)
	options.Title, options.Subtitle = identity.title, identity.subtitle

	local parent = options.Parent
	if not parent then
		local player = Players.LocalPlayer
		assert(player, "CreateWindow must run on the client (LocalScript) or pass Parent")
		parent = player:WaitForChild("PlayerGui")
	end

	self.gui = self.cleanup:add(Factory.new("ScreenGui", {
		Name = "MacUI",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = options.DisplayOrder or 50,
		Parent = parent,
	}))
	self.safeArea = Factory.new("Frame", {
		Name = "SafeArea",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = self.gui,
	})

	local registry = Registry.new()
	self.popups = self.cleanup:add(PopupManager.new(self.gui))
	self.notifications = self.cleanup:add(Notifications.new(self.gui))
	self.ctx = {
		store = store,
		registry = registry,
		popups = self.popups,
		-- Sections and tiles frost over an Acrylic window; a solid window keeps them solid too.
		glass = options.Acrylic == true,
		scale = function()
			return self.scale
		end,
		notify = function(n)
			return self:Notify(n)
		end,
		runTask = function(taskOptions, work)
			self:RunTask(taskOptions, work)
		end,
		pinStatus = function(statusOpts)
			return self:AddIslandStatus(statusOpts)
		end,
		navigateFeature = function(spec)
			return self:NavigateToFeature(spec)
		end,
		isReserved = function(key)
			if key == self.toggleKey then
				return "the window toggle"
			end
			if key == self.options.MaximizeKey then
				return "the window maximize shortcut"
			end
			return nil
		end,
	}
	self.Flags = store.values

	ConfigManager.attach(self)
	self.layoutEditor = self.cleanup:add(LayoutEditor.new(self))
	self.ctx.layoutEditor = self.layoutEditor
	ThemeManager.attach(self)
	self.backdrop = self.cleanup:add(Backdrop.new(self, {
		Enabled = options.Backdrop == true or (options.BackdropDim ~= nil and options.BackdropDim > 0),
		Dim = options.BackdropDim or 0.28,
		Tint = options.BackdropTint,
		Weather = options.Weather or "Off",
		WeatherDensity = options.WeatherDensity,
		WeatherSpeed = options.WeatherSpeed,
	}))
	self:_buildFrame()
	if options.Island ~= false then
		self.island = self.cleanup:add(DynamicIsland.new(self, {
			Title = requestedTitle or identity.title or "MacUI",
			Icon = requestedIcon or "sparkles",
			Style = options.IslandStyle,
			Draggable = options.IslandDraggable,
			MaxPinned = options.IslandMaxPinned,
		}))
	end
	self.tasks = self.cleanup:add(Tasks.new(self))
	local tasksButton = self:AddHeaderAction({
		Icon = "list-checks", Tooltip = "Tasks", Callback = function() self:OpenTasks() end,
	})
	tasksButton.Name = "OpenTasks"
	tasksButton.LayoutOrder = 99
	self.tasks.badge = Factory.text({
		Name = "TaskCount", Size = UDim2.fromOffset(16, 14), Position = UDim2.new(1, -14, 0, -1),
		Typography = "Hint", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0, Interactable = false, Visible = false, Parent = tasksButton,
		Theme = { TextColor3 = "OnAccent", BackgroundColor3 = "Accent" },
	}, { Factory.round() })
	self.palette = self.cleanup:add(CommandPalette.new(self))
	self:_bindInput()

	self.cleanup:connect(self.safeArea:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_apply(false)
		if self.compact and not self.maximized then
			-- A rotated phone gets a window refitted to the new screen, so put it back in the middle.
			self.position = (self.safeArea.AbsoluteSize - self.size * self.scale) / 2
			self:_apply(false)
		end
	end)
	self.position = Vector2.zero
	self:_apply(false)
	local actual = self.size * self.scale
	self.position = (self.safeArea.AbsoluteSize - actual) / 2
	self:_apply(false)
	self.cleanup:add(function()
		Blur.release(self, 0)
	end)
	if options.MobileToggleButton then
		self.mobileLauncher = self.cleanup:add(MobileLauncher.new(self))
	end
	if account.enabled then
		self:AddPage({ Id = "account", Title = "Account", Icon = "person", Sidebar = false,
			Keywords = "profile username user license key tier premium expires sessions executions", Build = Account.build })
	end
	if options.Home ~= false then
		self:AddHome(if type(options.Home) == "table" then options.Home else {})
	end
	Account.loadThumbnail(self)
	-- Defer startup choreography one tick so pages/cards added right after CreateWindow cascade in cleanly.
	local hasGate = (options.KeySystem ~= nil) or (options.Disclaimer ~= nil) or (options.Splash ~= nil and options.Splash ~= false)
	task.defer(function()
		if self.destroyed or self._introCancelled then return end
		if hasGate then
			task.spawn(function()
				if options.KeySystem and not self.destroyed then
					local okKey = Gate.runKeySystem(self, options.KeySystem)
					if not okKey or self.destroyed then
						if not self.destroyed then self:Destroy() end
						return
					end
				end
				if options.Disclaimer and not self.destroyed then
					local okDisc = Gate.runDisclaimer(self, options.Disclaimer)
					if not okDisc or self.destroyed then
						if not self.destroyed then self:Destroy() end
						return
					end
				end
				if options.Splash and options.Splash ~= false and not self.destroyed then
					Gate.runSplash(self, options.Splash)
				end
				if self.destroyed or self._introCancelled then return end
				if options.AutoLoadConfig ~= false then
					self:LoadAutoload()
				end
				self:_playIntro()
			end)
		else
			if options.AutoLoadConfig ~= false then
				self:LoadAutoload()
			end
			self:_playIntro()
		end
	end)
	if options.MinimizeOnStart and self.island then
		task.delay(0.55, function()
			if not self.destroyed and self.visible and not self.minimized then
				self:SetMinimized(true)
			end
		end)
	end

	return self
end

-- The fade group is temporary; the settled window renders directly beside its bounded shadow.
function Window:_buildFrame()
	local options = self.options
	local radius = Theme.get("RadiusWindow")
	local glass = options.Acrylic == true
	local alpha = if glass then options.BackgroundTransparency else 0

	self.root = Factory.new("Frame", {
		Name = "WindowRoot",
		BackgroundTransparency = 1,
		Visible = false,
		Parent = self.safeArea,
	})
	self.uiScale = Factory.new("UIScale", { Parent = self.root })
	self.fade = Factory.new("CanvasGroup", {
		Name = "Fade",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = self.root,
	}, { Factory.corner(radius) })
	self.fadeScale = Factory.new("UIScale", { Scale = 1, Parent = self.fade })

	self.shadow = Factory.new("CanvasGroup", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, SHADOW_PAD * 2, 1, SHADOW_PAD * 2),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = self.root,
	})
	-- The layers hang off a frame matching the window, so the halo follows it through resize and minimize.
	local shadowHost = Factory.new("Frame", {
		Name = "WindowBounds",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -SHADOW_PAD * 2, 1, -SHADOW_PAD * 2),
		BackgroundTransparency = 1,
		Parent = self.shadow,
	})
	-- Glass casts an outline halo: as dense along the top edge as the bottom, so a little lighter, and one
	-- layer per pixel of spread so it fades smoothly instead of in visible rings. It stays inside SHADOW_PAD.
	self.cleanup:add(Shadow.new(shadowHost, Util.merge(Shadow.Presets.Large, if glass
		then { Radius = radius, Outline = true, Spread = 40, Layers = 40, Strength = 0.85 }
		else { Radius = radius })))

	self.frame = Factory.new("Frame", {
		Name = "Window",
		Active = true,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = alpha,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = self.fade,
		Theme = { BackgroundColor3 = "Background" },
	}, {
		Factory.corner(radius),
		if glass then Factory.rim() else Factory.stroke("Border", 0.15),
	})

	self.wallpaper = Factory.new("ImageLabel", {
		Name = "Wallpaper",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = self._bgImage or "",
		ImageTransparency = self._bgTransparency,
		ScaleType = Enum.ScaleType.Crop,
		Visible = (self._bgImage ~= nil and self._bgImage ~= ""),
		Interactable = false,
		ZIndex = 0,
		Parent = self.frame,
	}, { Factory.corner("Window") })

	if glass then
		-- Light falling on the glass from the top-left corner.
		Factory.new("Frame", {
			Name = "Sheen",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = Theme.Glass.Sheen,
			Interactable = false,
			ZIndex = 0,
			Parent = self.frame,
			Theme = { BackgroundColor3 = "Sheen" },
		}, {
			Factory.corner(radius),
			Factory.new("UIGradient", {
				Rotation = 45,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.3, 0.7),
					NumberSequenceKeypoint.new(0.6, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end

	self.sidebar = self.cleanup:add(Sidebar.new(self, self.frame, {
		Width = 232,
		-- Follows the window's own transparency, so BackgroundTransparency stays the one glass control.
		Transparency = if glass then sidebarAlpha(alpha) else 0,
		Glass = glass,
		Title = options.Title,
		Subtitle = options.Subtitle,
		BrandTitle = self.brandTitle,
		BrandSubtitle = self.brandSubtitle,
		Icon = options.Icon,
		AnimatedIcon = options.AnimatedIcon,
	}))
	self.sidebarResizeHandle = DragResize.sidebarResize(self)

	local main = Factory.new("Frame", {
		Name = "Main",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = self.frame,
	})
	self.main = main

	local header = Factory.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, HEADER),
		BackgroundTransparency = 1,
		Active = true,
		Parent = main,
	}, {
		Factory.padding(0, 12),
		Factory.list(8, true, { HorizontalFlex = Enum.UIFlexAlignment.None }),
	})
	self.header = header

	self.menuButton = Display.iconButton("sidebar", 28, function()
		self:_toggleDrawer()
	end)
	self.menuButton.LayoutOrder = 0
	self.menuButton.Visible = false
	self.menuButton.Parent = header

	local nav = Factory.new("Frame", {
		Name = "History",
		Size = UDim2.fromOffset(65, 28),
		BackgroundTransparency = if glass then Theme.Glass.Pane else 0,
		LayoutOrder = 1,
		Parent = header,
		Theme = { BackgroundColor3 = if glass then "Surface" else "Sidebar" },
	}, {
		Factory.corner(14),
		if glass then Factory.rim() else Factory.stroke("Border", 0.35),
	})
	local function navButton(icon: string, x: number)
		local button = Factory.button({
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(32, 28),
			Parent = nav,
			Theme = { BackgroundColor3 = "ControlHover" },
		}, { Factory.corner(14) })
		Interact.fill(button, {
			Idle = { "ControlHover", 1 },
			Hover = { "ControlHover", 0.35 },
			Press = { "ControlPress", 0 },
			Disabled = { "ControlHover", 1 },
		}, self.cleanup)
		local glyph = Icons.create({ Icon = icon, Color = "TextPrimary" }, 18, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = button,
		})
		return button, glyph
	end
	local back, backGlyph = navButton("chevron-large-left", 0)
	local forward, forwardGlyph = navButton("chevron-large-right", 33)
	Factory.new("Frame", {
		Position = UDim2.new(0, 32, 0.25, 0),
		Size = UDim2.new(0, 1, 0.5, 0),
		Parent = nav,
		Theme = { BackgroundColor3 = "Border" },
	})
	self.backGlyph, self.forwardGlyph = backGlyph, forwardGlyph
	self.cleanup:connect(back.Activated, function()
		self:Back()
	end)
	self.cleanup:connect(forward.Activated, function()
		self:Forward()
	end)

	local titles = Factory.new("Frame", {
		Name = "HeaderDragRegion",
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		Active = true,
		LayoutOrder = 2,
		Parent = header,
	}, {
		Factory.fill(),
		Factory.list(10, true),
	})
	self.titleLabel = Factory.text({
		Text = "",
		Typography = "WindowTitle",
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = titles,
	}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	self.descriptionLabel = Factory.text({
		Text = "",
		Typography = "Description",
		Size = UDim2.new(0, 0, 0, 20),
		LayoutOrder = 2,
		Parent = titles,
		Theme = { TextColor3 = "TextMuted" },
	}, { Factory.fill() })

	self.headerActions = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = header,
	}, { Factory.list(4, true) })

	local searchButton = Display.iconButton("magnifying-glass", 28, function()
		self.palette:open()
	end)
	searchButton.LayoutOrder = 100
	searchButton.Parent = self.headerActions
	self.cleanup:add(Display.tooltip(self.popups, searchButton, "Search everything  (Ctrl+K)"))
	self.optionsButton = Display.iconButton("three-dots-horizontal", 28, function()
		self:_toggleOptions()
	end)
	self.optionsButton.Name = "Options"
	self.optionsButton.LayoutOrder = 101
	self.optionsButton.Parent = self.headerActions

	self.body = Factory.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 1, -HEADER),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = main,
	})

	self.emptyState = Display.empty({
		Icon = "sidebar",
		Title = "No pages yet",
		Hint = "Add a page with Window:AddPage() to get started.",
	})
	self.emptyState.Size = UDim2.fromScale(1, 1)
	self.emptyState.Parent = self.body

	-- Carries outgoing and incoming pages during a cross-fade, then hands them back to body for crisp text.
	self.pageFadeOut = Factory.new("CanvasGroup", {
		Name = "PageFadeOut",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 1,
		Parent = self.body,
	})
	self.pageFade = Factory.new("CanvasGroup", {
		Name = "PageFade",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 2,
		Parent = self.body,
	})

	self.scrim = Factory.button({
		Name = "DrawerScrim",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = self.frame,
		Theme = { BackgroundColor3 = "Scrim" },
	})
	self.cleanup:connect(self.scrim.Activated, function()
		self:_toggleDrawer(false)
	end)

	self.dragController = DragResize.drag(self)
	if options.Resizable then
		self.grip = DragResize.resize(self, self.frame)
	end
	self:_updateHistoryButtons()
end

function Window:_toggleOptions()
	if self.optionsPopup then self.optionsPopup.close() return end
	local cleanup = Cleanup.new()
	local menu = PopupManager.surface(212, { Name = "WindowOptions" })
	Factory.padding(4).Parent = menu
	Factory.list(2).Parent = menu

	local function optionRow(name: string, label: string, order: number, getChecked: ((any) -> boolean)?, onToggle: () -> ())
		local row = Factory.button({ Name = name, Size = UDim2.fromOffset(204, if getChecked then 32 else 44), LayoutOrder = order, Parent = menu,
			Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("SM") })
		local icon = Icons.create(if getChecked then "check" else "three-sliders-horizontal", 16, {
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Parent = row,
		})
		Factory.text({ Text = label, Position = UDim2.fromOffset(32, 0),
			Size = UDim2.new(1, -40, 1, 0), Parent = row })
		if getChecked then
			cleanup:add(self:ObserveAccount(function(data)
				local checked = getChecked(data)
				icon.Visible = checked
				row:SetAttribute("Checked", checked)
			end))
		end
		cleanup:connect(row.MouseEnter, function()
			Animations.tween(row, { BackgroundTransparency = 0 }, Theme.Motion.Hover)
		end)
		cleanup:connect(row.MouseLeave, function()
			Animations.tween(row, { BackgroundTransparency = 1 }, Theme.Motion.Hover)
		end)
		cleanup:connect(row.Activated, onToggle)
	end

	optionRow("AutoCensorUser", "Auto Censor User", 1, function(data) return data.censored end, function()
		self:SetAutoCensorUser(not self:GetAccountPresentation().censored)
	end)
	optionRow("HideName", "Hide Name", 2, function(data) return data.hideName end, function()
		self:SetHideName(not self:GetAccountPresentation().hideName)
	end)
	optionRow("HideAvatar", "Hide Avatar", 3, function(data) return data.hideAvatar end, function()
		self:SetHideAvatar(not self:GetAccountPresentation().hideAvatar)
	end)
	optionRow("EditLayout", "Edit Layout", 4, nil, function()
		if self.optionsPopup then self.optionsPopup.close() end
		self:OpenLayoutEditor()
	end)

	self.optionsPopup = self.popups:open({ content = menu, anchor = self.optionsButton, align = "right",
		onClose = function()
			self.optionsPopup = nil
			cleanup:clean()
		end })
end

function Window:GetAccountPresentation()
	return Account.presentation(self)
end

-- Immediately delivers current presentation; returns an unsubscribe function.
function Window:ObserveAccount(fn)
	assert(type(fn) == "function", "ObserveAccount requires a callback")
	return Account.observe(self, fn)
end

function Window:SetAutoCensorUser(enabled: boolean)
	assert(type(enabled) == "boolean", "AutoCensorUser must be a boolean")
	self.ctx.store:set("AutoCensorUser", enabled)
end

function Window:SetHideName(hidden: boolean)
	assert(type(hidden) == "boolean", "HideName must be a boolean")
	self.ctx.store:set("HideName", hidden)
end

function Window:SetHideAvatar(hidden: boolean)
	assert(type(hidden) == "boolean", "HideAvatar must be a boolean")
	self.ctx.store:set("HideAvatar", hidden)
end

function Window:GetLicense()
	return Account.resolveLicense(self)
end

function Window:SetLicense(data: { [string]: any }?)
	if not self.account then return end
	self.account.licenseOverride = if type(data) == "table" then table.clone(data) else nil
	Account.refreshLicense(self)
end

function Window:RefreshLicense()
	Account.refreshLicense(self)
end

function Window:_bindInput()
	self.cleanup:add(Input.listen(function(input, processed)
		local key = input.KeyCode
		if key == self.toggleKey and not processed and self.toggleKey ~= Enum.KeyCode.Unknown then
			self:Toggle()
			return true
		end
		if not self.visible or self.minimized then
			return false
		end
		if self.options.Maximizable and key == self.options.MaximizeKey and key ~= Enum.KeyCode.Unknown
			and not processed and not UserInputService:GetFocusedTextBox() and Input.ctrlDown()
			and (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)) then
			self:ToggleMaximize()
			return true
		end
		if self.palette:handleInput(input) then
			return true
		end
		if key == Enum.KeyCode.K and Input.ctrlDown() then
			self.palette:toggle()
			return true
		end
		if key == Enum.KeyCode.Down and self.sidebar:moveResult(1) then
			return true
		end
		if key == Enum.KeyCode.Up and self.sidebar:moveResult(-1) then
			return true
		end
		return false
	end))
	self.cleanup:add(function()
		if self.stopDrag then
			self.stopDrag()
		end
	end)
end

function Window:_fitScale(vp: Vector2): number
	if self.previewMode == "Phone Landscape" then
		return math.min(self.options.Scale, 0.88)
	elseif self.previewMode == "Phone Portrait" then
		return math.min(self.options.Scale, 0.90)
	end
	if not self.options.AutoScale then
		return self.options.Scale
	end
	if UserInputService.TouchEnabled and math.min(vp.X, vp.Y) <= COMPACT_VIEWPORT then
		return math.min(self.options.Scale, math.clamp(math.min(vp.X, vp.Y) / COMPACT_REFERENCE, COMPACT_MIN_SCALE, 1))
	end
	local fit = math.min((vp.X - MARGIN * 2) / self.minSize.X, (vp.Y - MARGIN * 2) / self.minSize.Y)
	return math.min(self.options.Scale, math.max(MIN_SCALE, fit))
end

function Window:_apply(animate: boolean?)
	if self.destroyed then return end
	local vp = self.safeArea.AbsoluteSize
	if vp.X <= MARGIN * 2 or vp.Y <= MARGIN * 2 then
		return
	end
	local scale = self:_fitScale(vp)
	self.scale = scale
	local room = Vector2.new(math.floor((vp.X - MARGIN * 2) / scale), math.floor((vp.Y - MARGIN * 2) / scale))
	local inPhonePreview = (self.previewMode == "Phone Landscape" or self.previewMode == "Phone Portrait")
	self.compact = inPhonePreview or (self.options.AutoScale == true and UserInputService.TouchEnabled == true
		and math.min(vp.X, vp.Y) <= COMPACT_VIEWPORT)

	if self.maximized and not inPhonePreview then
		self.size = room
		self.position = Vector2.new(MARGIN, MARGIN)
	else
		local minW = if inPhonePreview then 340 else self.minSize.X
		local minH = if inPhonePreview then 300 else self.minSize.Y
		local width, height = math.max(self.size.X, minW), math.max(self.size.Y, minH)
		if self.compact then
			width, height = math.min(width, room.X), math.min(height, room.Y)
		end
		self.size = Vector2.new(math.round(width), math.round(height))
	end

	local height = if self.minimized then HEADER else self.size.Y
	local motion = if animate then Theme.Motion.Minimize else nil

	Animations.tween(self.uiScale, { Scale = scale })
	Animations.tween(self.root, { Position = UDim2.fromOffset(math.round(self.position.X), math.round(self.position.Y)) }, motion)
	local target = UDim2.fromOffset(math.round(self.size.X), math.round(height))
	Animations.tween(self.root, { Size = target }, motion)

	local narrow = self.size.X < NARROW
	local maxSb = math.min(320, math.floor(self.size.X * 0.42))
	local baseSb = self.customSidebarWidth or math.clamp(math.round(self.size.X * 0.27), 220, 240)
	local sidebarWidth = if narrow then math.min(232, self.size.X) else math.clamp(baseSb, 180, math.max(180, maxSb))
	self.sidebarWidth = sidebarWidth
	self.sidebar.Instance.Size = UDim2.new(0, sidebarWidth, 1, 0)
	if narrow ~= self.narrow then
		self.narrow = narrow
		self.drawerOpen = false
	end
	self:_layoutDrawer()
	self.sidebar:relayout()

	self.popups:setScale(scale)
	self.notifications:setScale(scale)
	if self.grip then
		self.grip.Visible = self.options.Resizable and not self.minimized and not self.maximized and not self._introPlaying
	end
end

function Window:_layoutDrawer()
	local sidebar = self.sidebar.Instance
	local controls = self.sidebar.windowControls
	local controlsParent = if self.narrow then self.header else sidebar
	if controls.Parent ~= controlsParent then
		controls.Parent = controlsParent
		controls.LayoutOrder = -1
		controls.Position = UDim2.fromOffset(16, 16)
	end
	self.menuButton.Visible = self.narrow
	self.sidebar:setOverlay(self.narrow)
	if self.narrow then
		self.main.Position = UDim2.new()
		self.main.Size = UDim2.fromScale(1, 1)
		sidebar.ZIndex = 6
		self.scrim.Visible = self.drawerOpen == true
		Animations.tween(self.scrim, { BackgroundTransparency = if self.drawerOpen then 0.5 else 1 }, Theme.Motion.Select)
		Animations.tween(sidebar, {
			Position = UDim2.fromOffset(if self.drawerOpen then 0 else -self.sidebarWidth - 2, 0),
		}, Theme.Motion.Expand)
	else
		self.scrim.Visible = false
		sidebar.ZIndex = 1
		sidebar.Position = UDim2.new()
		self.main.Position = UDim2.fromOffset(self.sidebarWidth, 0)
		self.main.Size = UDim2.new(1, -self.sidebarWidth, 1, 0)
	end
end

function Window:_toggleDrawer(open: boolean?)
	if not self.narrow then
		return
	end
	if open == nil then
		open = not self.drawerOpen
	end
	self.drawerOpen = open
	self:_layoutDrawer()
end

-- Pages

function Window:AddPage(options: Page.Options)
	assert(type(options) == "table" and options.Title, "AddPage needs a Title")
	local id = options.Id or string.lower(options.Title)
	assert(self.pages[id] == nil, `Page id "{id}" already exists`)
	local page = Page.new(self, options)
	self.pages[page.id] = page
	table.insert(self.pageOrder, page)
	if options.Sidebar ~= false then self.sidebar:addPage(page) end
	if not self.current and options.Sidebar ~= false and (options :: any).AutoSelect ~= false then
		self:SelectPage(page.id)
	end
	return page
end

function Window:AddHome(options: Home.Options?)
	if self.home then
		return self.home
	end
	local homePage = Home.build(self, options)
	self.home = homePage
	self.Home = homePage
	return homePage
end

function Window:GetHome()
	return self.home
end

function Window:GetPage(id: string)
	return self.pages[id]
end

function Window:_pageChanged(page)
	self.sidebar:updatePage(page)
	if self.current == page then
		self.titleLabel.Text = page.options.Title
	end
end

function Window:_removePage(page)
	self.pages[page.id] = nil
	if self.home == page then
		self.home = nil
		self.Home = nil
	end
	local index = table.find(self.pageOrder, page)
	if index then
		table.remove(self.pageOrder, index)
	end
	self.sidebar:removePage(page)
	for i = #self.history, 1, -1 do
		if self.history[i] == page.id then
			table.remove(self.history, i)
			if self.historyIndex >= i then
				self.historyIndex -= 1
			end
		end
	end
	if self.current == page then
		self.current = nil
		local first = self.pageOrder[1]
		if first then
			self:SelectPage(first.id, true)
		else
			self.titleLabel.Text = ""
			self.emptyState.Visible = true
		end
	end
	self:_updateHistoryButtons()
end

function Window:_buildAll()
	for _, page in self.pageOrder do
		page:EnsureBuilt()
	end
end

function Window:SelectPage(id: string, skipHistory: boolean?)
	local page = self.pages[id]
	if not page then
		warn(`[MacUI] no page "{id}"`)
		return
	end
	if self.current ~= page then
		if self.visible and self.current then
			Sound.play("tab")
		end
		self.emptyState.Visible = false
		local outgoing = self.current
		self.current = page
		local animated = not Animations.reducedMotion and self.visible and self.frame.Parent == self.root
		if animated then
			page:_show(true, true)
			self:_revealPage(outgoing, page)
		else
			if outgoing then
				outgoing:_show(false, true)
			end
			page:_show(true, true)
		end
		self.titleLabel.Text = page.options.Title
		self.descriptionLabel.Text = page.options.Description or ""
		for _, label in { self.titleLabel, self.descriptionLabel } do
			Animations.tween(label, { TextTransparency = if Animations.reducedMotion then 0 else 1 })
			Animations.tween(label, { TextTransparency = 0 }, Theme.Motion.Page)
		end
		self.sidebar:select(page)
		self.popups:closeAll()

		if not skipHistory then
			for i = #self.history, self.historyIndex + 1, -1 do
				self.history[i] = nil
			end
			table.insert(self.history, id)
			if #self.history > 50 then
				table.remove(self.history, 1)
			end
			self.historyIndex = #self.history
		end
		self:_updateHistoryButtons()
		if self.island then
			self.island:refresh()
		end
	end
	if self.narrow then
		self:_toggleDrawer(false)
	end
end

local function popRevealItem(gui: GuiObject, delayTime: number, onRevealed: (() -> ())?)
	if not gui or not gui.Parent or not gui.Visible then
		return
	end
	gui.Visible = false
	task.delay(delayTime, function()
		if not gui.Parent then
			return
		end
		local prevScale = gui:FindFirstChild("_MacUIPopScale")
		if prevScale then
			prevScale:Destroy()
		end
		local sc = Instance.new("UIScale")
		sc.Name = "_MacUIPopScale"
		sc.Scale = 0.94
		sc.Parent = gui
		gui.Visible = true
		Animations.tween(sc, { Scale = 1 }, 0.38, Enum.EasingStyle.Back)
		if onRevealed then
			task.defer(onRevealed)
		end
		task.delay(0.4, function()
			if sc.Parent then
				sc:Destroy()
			end
		end)
	end)
end

-- Cascades visible cards/sections on first visit to a page, mirroring ui1's staggered card reveal.
function Window:_revealItems(page, baseDelay: number?)
	if not page or page._revealed or Animations.reducedMotion or self.destroyed then
		return
	end
	page._revealed = true
	local startDelay = baseDelay or 0.04
	local targets: { GuiObject } = {}

	local function collectSorted(container: Instance)
		local list = {}
		for _, child in ipairs(container:GetChildren()) do
			if child:IsA("GuiObject") and child.Visible then
				table.insert(list, child)
			end
		end
		table.sort(list, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for _, item in ipairs(list) do
			table.insert(targets, item)
		end
	end

	if (page :: any)._revealContainer then
		collectSorted((page :: any)._revealContainer)
	elseif #page.sections == 1 and page.sections[1] and #page.sections[1].cards > 1 then
		for _, card in ipairs(page.sections[1].cards) do
			if card.Instance and card.Instance.Visible then
				table.insert(targets, card.Instance)
			end
		end
	else
		for _, section in ipairs(page.sections) do
			if section.Instance and section.Instance.Visible then
				table.insert(targets, section.Instance)
			end
		end
	end

	local onDone = (page :: any)._onRevealSettled
	for idx, item in ipairs(targets) do
		popRevealItem(item, startDelay + (idx - 1) * 0.048, if idx == #targets then onDone else nil)
	end
end

function Window:_settlePageTransition()
	if self.fadingOutPage then
		local prev = self.fadingOutPage
		self.fadingOutPage = nil
		if prev.scroller.Parent == self.pageFadeOut then
			prev.scroller.Parent = self.body
		end
		prev.scroller.Position = UDim2.new()
		if self.current ~= prev then
			prev.scroller.Visible = false
		end
	end
	if self.pageFadeOut then
		self.pageFadeOut.Visible = false
	end
	if self.fadingPage then
		local cur = self.fadingPage
		self.fadingPage = nil
		if cur.scroller.Parent == self.pageFade then
			cur.scroller.Parent = self.body
		end
		cur.scroller.Position = UDim2.new()
	end
	if self.pageFade then
		self.pageFade.Visible = false
	end
end

-- Cross-fades outgoing page out (drift up -8px) and incoming page in (rise +14px -> 0) cleanly.
function Window:_revealPage(outgoing, incoming)
	local inGroup = self.pageFade
	local outGroup = self.pageFadeOut
	if not inGroup then
		return
	end
	self:_settlePageTransition()
	self.pageTransitionGen = (self.pageTransitionGen or 0) + 1
	local gen = self.pageTransitionGen

	if Animations.reducedMotion or not self.visible or self.frame.Parent ~= self.root then
		if outgoing and outgoing ~= incoming then
			outgoing.scroller.Visible = false
		end
		return
	end

	if outgoing and outgoing ~= incoming and outGroup then
		self.fadingOutPage = outgoing
		outgoing.scroller.Position = UDim2.new()
		outgoing.scroller.Visible = true
		outgoing.scroller.Parent = outGroup
		outGroup.Position = UDim2.new()
		outGroup.GroupTransparency = 0
		outGroup.Visible = true
		Animations.tween(outGroup, { GroupTransparency = 1, Position = UDim2.fromOffset(0, -8) }, 0.18, Enum.EasingStyle.Quint)
		task.delay(0.19, function()
			if self.pageTransitionGen ~= gen or self.destroyed then return end
			if self.fadingOutPage == outgoing then
				self.fadingOutPage = nil
				if outgoing.scroller.Parent == outGroup then
					outgoing.scroller.Parent = self.body
				end
				outgoing.scroller.Position = UDim2.new()
				if self.current ~= outgoing then
					outgoing.scroller.Visible = false
				end
				outGroup.Visible = false
			end
		end)
	end

	self.fadingPage = incoming
	incoming.scroller.Position = UDim2.new()
	incoming.scroller.Visible = true
	incoming.scroller.Parent = inGroup
	inGroup.Position = UDim2.fromOffset(0, 14)
	inGroup.GroupTransparency = 1
	inGroup.Visible = true
	self:_revealItems(incoming, 0.05)

	Animations.tween(inGroup, { GroupTransparency = 0, Position = UDim2.new() }, 0.30, Enum.EasingStyle.Quint)
	task.delay(0.32, function()
		if self.pageTransitionGen ~= gen or self.destroyed then return end
		if self.fadingPage == incoming then
			self.fadingPage = nil
			if incoming.scroller.Parent == inGroup then
				incoming.scroller.Parent = self.body
			end
			incoming.scroller.Position = UDim2.new()
			inGroup.Visible = false
		end
	end)
end

function Window:_updateHistoryButtons()
	Theme.bind(self.backGlyph, { TextColor3 = if self.historyIndex > 1 then "TextPrimary" else "TextMuted" })
	Theme.bind(self.forwardGlyph, { TextColor3 = if self.historyIndex < #self.history then "TextPrimary" else "TextMuted" })
end

function Window:Back()
	if self.historyIndex > 1 then
		self.historyIndex -= 1
		self:SelectPage(self.history[self.historyIndex], true)
	end
end

function Window:Forward()
	if self.historyIndex < #self.history then
		self.historyIndex += 1
		self:SelectPage(self.history[self.historyIndex], true)
	end
end

-- Visibility

function Window:_syncLoadingAnimations()
	for _, page in self.pageOrder do
		for _, section in page.sections do
			for _, card in section.cards do
				if card.spinner.Visible then card:SetLoading(true) end
			end
		end
	end
end

function Window:_setBlur(visible: boolean)
	if visible and self.options.BlurEnabled then
		Blur.set(self, self.options.BlurSize, self.options.BlurTweenTime)
	else
		Blur.release(self, self.options.BlurTweenTime)
	end
	if self.backdrop then
		self.backdrop:setVisible(visible)
	end
end

function Window:_revealContent()
	if self.destroyed then
		return
	end
	local sb = self.sidebar
	if sb then
		if sb.pill then
			sb.pill.Visible = false
		end
		local idx = 0
		if sb.profile and sb.profile.Visible then
			idx += 1
			popRevealItem(sb.profile, 0.06)
		end
		for _, row in ipairs(sb.rows or {}) do
			if row.button and row.button.Visible then
				idx += 1
				popRevealItem(row.button, 0.06 + idx * 0.045)
			end
		end
		task.delay(0.12 + idx * 0.045, function()
			if not self.destroyed and sb and sb._placePill then
				sb:_placePill(false)
			end
		end)
	end

	if self.current then
		self:_revealItems(self.current, 0.10)
	end
end

function Window:PlayIntro(introOptions: any?, onComplete: ((any) -> ())?)
	if self.destroyed then return end
	local opts = if introOptions ~= nil then introOptions else (self.options.Intro or true)
	Intro.play(self, opts, onComplete)
end

function Window:GetCapabilities(): any
	if not self.capabilities then
		local cfg = if type(self.options.Intro) == "table" then self.options.Intro else nil
		self.capabilities = Intro.scanAll(cfg)
	end
	return self.capabilities
end

function Window:ScanCapabilities(cfg: { [string]: any }?): any
	self.capabilities = Intro.scanAll(cfg)
	return self.capabilities
end

function Window:HasCapability(name: string): boolean
	local cap = self:GetCapabilities()
	if not cap or type(cap.byName) ~= "table" then return false end
	return cap.byName[name] == true or cap.byName[string.lower(tostring(name))] == true
end

function Window:_playIntro()
	if self.destroyed or self._introDone then
		return
	end
	self._introDone = true
	self.visible = true
	self:_syncLoadingAnimations()
	if self.mobileLauncher then self.mobileLauncher:refresh() end
	self.visibilityGen = (self.visibilityGen or 0) + 1
	local gen = self.visibilityGen

	local introOpt = self.options.Intro
	local hasTextIntro = (introOpt ~= nil and introOpt ~= false) and not Animations.reducedMotion

	self.root.Visible = true
	self:_apply(false)
	self:_setBlur(true)

	if hasTextIntro then
		self._introPlaying = true
		Intro.hideContent(self)
	end

	if Animations.reducedMotion then
		self.frame.Parent = self.root
		self.fade.GroupTransparency = 0
		self.fade.Position = UDim2.fromScale(0.5, 0.5)
		if self.fadeScale then self.fadeScale.Scale = 1 end
		self.shadow.GroupTransparency = 0
		return
	end

	self.frame.Parent = self.fade
	self.fade.GroupTransparency = 1
	self.fade.Position = UDim2.new(0.5, 0, 0.5, 22)
	if self.fadeScale then self.fadeScale.Scale = 0.92 end
	self.shadow.GroupTransparency = 1

	local shellDur = if hasTextIntro then 0.40 else 0.46
	Animations.tween(self.fade, { GroupTransparency = 0 }, if hasTextIntro then 0.32 else 0.36, Enum.EasingStyle.Quint)
	Animations.tween(self.fade, { Position = UDim2.fromScale(0.5, 0.5) }, shellDur, Enum.EasingStyle.Quint)
	if self.fadeScale then
		Animations.tween(self.fadeScale, { Scale = 1 }, shellDur + 0.02, Enum.EasingStyle.Back)
	end
	Animations.tween(self.shadow, { GroupTransparency = 0 }, shellDur, Enum.EasingStyle.Quint)

	if not hasTextIntro then
		self:_revealContent()
	end

	task.delay(shellDur + 0.04, function()
		if not self.destroyed and self.visible and self.visibilityGen == gen then
			self.frame.Parent = self.root
			self.fade.Position = UDim2.fromScale(0.5, 0.5)
			if self.fadeScale then self.fadeScale.Scale = 1 end
			if hasTextIntro then
				Intro.play(self, introOpt)
			end
		end
	end)
end

function Window:Show()
	if self.destroyed then
		return
	end
	if not self._introDone then
		self._introCancelled = false
		self:_playIntro()
		return
	end
	if self.minimized and self.island then
		self:SetMinimized(false)
		return
	end
	if self.visible then
		return
	end
	self.visible = true
	self:_syncLoadingAnimations()
	if self.mobileLauncher then self.mobileLauncher:refresh() end
	self.visibilityGen = (self.visibilityGen or 0) + 1
	local gen = self.visibilityGen

	self.root.Visible = true
	self:_apply(false)
	self:_setBlur(true)

	if Animations.reducedMotion then
		self.frame.Parent = self.root
		self.fade.GroupTransparency = 0
		self.fade.Position = UDim2.fromScale(0.5, 0.5)
		if self.fadeScale then self.fadeScale.Scale = 1 end
		self.shadow.GroupTransparency = 0
		return
	end

	self.frame.Parent = self.fade
	self.fade.GroupTransparency = 1
	self.fade.Position = UDim2.new(0.5, 0, 0.5, 16)
	if self.fadeScale then self.fadeScale.Scale = 0.95 end

	Animations.tween(self.fade, { GroupTransparency = 0 }, 0.26, Enum.EasingStyle.Quint)
	Animations.tween(self.fade, { Position = UDim2.fromScale(0.5, 0.5) }, 0.34, Enum.EasingStyle.Quint)
	if self.fadeScale then
		Animations.tween(self.fadeScale, { Scale = 1 }, 0.36, Enum.EasingStyle.Back)
	end
	Animations.tween(self.shadow, { GroupTransparency = 0 }, 0.3, Enum.EasingStyle.Quint)

	task.delay(0.38, function()
		if not self.destroyed and self.visible and self.visibilityGen == gen then
			self.frame.Parent = self.root
			self.fade.Position = UDim2.fromScale(0.5, 0.5)
			if self.fadeScale then self.fadeScale.Scale = 1 end
		end
	end)
end

function Window:Hide()
	if self.destroyed then
		return
	end
	if not self._introDone then
		self._introCancelled = true
	end
	if not self.visible then
		return
	end
	if self.minimized and self.island then
		self.minimized = false
		self.island:hideImmediate()
	end
	self.visible = false
	self:_syncLoadingAnimations()
	if self.mobileLauncher then self.mobileLauncher:refresh() end
	if self.stopDrag then self.stopDrag() end
	self.popups:closeAll()
	self:_setBlur(false)
	self.visibilityGen = (self.visibilityGen or 0) + 1
	local gen = self.visibilityGen

	if Animations.reducedMotion then
		self.root.Visible = false
		return
	end

	self.frame.Parent = self.fade
	self.fade.GroupTransparency = 0
	self.fade.Position = UDim2.fromScale(0.5, 0.5)
	if self.fadeScale then self.fadeScale.Scale = 1 end

	Animations.tween(self.fade, { Position = UDim2.new(0.5, 0, 0.5, 12), GroupTransparency = 1 }, 0.22, Enum.EasingStyle.Quint)
	if self.fadeScale then
		Animations.tween(self.fadeScale, { Scale = 0.96 }, 0.22, Enum.EasingStyle.Quint)
	end
	Animations.tween(self.shadow, { GroupTransparency = 1 }, 0.2, Enum.EasingStyle.Quint)
	task.delay(0.24, function()
		if not self.destroyed and not self.visible and self.visibilityGen == gen then
			self.root.Visible = false
		end
	end)
end

function Window:Toggle()
	if self.minimized then
		self:SetMinimized(false)
		return
	end
	if self.visible then
		self:Hide()
	else
		self:Show()
	end
end

function Window:IsVisible(): boolean
	return self.visible
end

function Window:SetMinimized(minimized: boolean)
	assert(type(minimized) == "boolean", "SetMinimized needs a boolean")
	if self.destroyed or self.minimized == minimized then return end
	if self.stopDrag then self.stopDrag() end
	self.minimized = minimized
	self.popups:closeAll()
	if self.island then
		if minimized then
			self.island:minimize()
		else
			self.island:restore()
		end
	else
		self:_apply(true)
	end
end

function Window:Minimize()
	self:SetMinimized(true)
end

function Window:SetMaximized(maximized: boolean)
	assert(type(maximized) == "boolean", "SetMaximized needs a boolean")
	if self.destroyed or (self.maximized == maximized and not self.minimized) then return end
	if self.stopDrag then self.stopDrag() end
	local wasMinimized = self.minimized
	if maximized and not self.maximized then
		self.restore = { size = self.size, position = self.position }
	elseif not maximized and self.maximized and self.restore then
		self.size, self.position = self.restore.size, self.restore.position
	end
	self.maximized = maximized
	self.minimized = false
	if wasMinimized and self.island then
		self.island:restore(true)
	end
	self:_apply(true)
end

function Window:Maximize()
	self:SetMaximized(true)
end

function Window:Restore()
	if self.minimized then
		self:SetMinimized(false)
	else
		self:SetMaximized(false)
	end
end

function Window:ToggleMaximize()
	self:SetMaximized(not self.maximized)
end

function Window:SetToggleKey(key: Enum.KeyCode)
	self.toggleKey = key
	if self.island then
		self.island:refresh()
	end
	if self.home and self.home._syncToggleKey then
		self.home:_syncToggleKey(key)
	end
end

function Window:SetTitle(title: string?, subtitle: string?)
	self.sidebar:setIdentity(title, subtitle)
end

function Window:SetTheme(name: string)
	Theme.set(name)
end

function Window:SetReducedMotion(reduced: boolean)
	Animations.reducedMotion = reduced
end

function Window:SetGlass(transparency: number)
	assert(type(transparency) == "number" and transparency == transparency and math.abs(transparency) < math.huge, "Glass transparency must be a finite number")
	local alpha = math.clamp(transparency, 0, 1)
	self.options.BackgroundTransparency = alpha
	if self.destroyed or not self.options.Acrylic then
		return
	end
	self.frame.BackgroundTransparency = alpha
	self.sidebar:setGlass(sidebarAlpha(alpha))
end

function Window:SetBlurSize(size: number)
	assert(type(size) == "number" and size == size and math.abs(size) < math.huge, "BlurSize must be a finite number")
	self.options.BlurSize = math.clamp(size, 0, 56)
	if self.visible and not self.minimized and not self.destroyed then
		self:_setBlur(true)
	end
end

function Window:SetAccent(color: Color3?)
	Theme.setAccent(color)
end

function Window:SetScale(scale: number)
	assert(type(scale) == "number" and scale == scale and math.abs(scale) < math.huge, "Scale must be a finite number")
	self.options.Scale = math.clamp(scale, 0.6, 1.5)
	self:_apply(false)
end

-- Overlays

function Window:Notify(options: Notifications.Options)
	local kind = string.lower(tostring(if type(options) == "table" then (options.Kind or "info") else "info"))
	Sound.play(if kind == "success" then "success" elseif kind == "error" then "error" else "notify")
	if self.minimized and self.island then
		return self.island:showActivity(options)
	end
	return self.notifications:notify(options)
end

-- Appearance, Atmosphere, Wallpaper, Density, CornerRadius, DragSkeleton, SFX & Pinned Favorites APIs

function Window:SetBackground(image: string?, transparency: number?)
	local str = tostring(image or "")
	self._bgImage = str
	if transparency ~= nil then
		self._bgTransparency = math.clamp(tonumber(transparency) or 0.72, 0, 1)
	end
	if self.wallpaper then
		self.wallpaper.Image = str
		self.wallpaper.ImageTransparency = self._bgTransparency
		self.wallpaper.Visible = (str ~= "")
	end
end

function Window:GetBackground(): string
	return self._bgImage or ""
end

function Window:SetBackgroundTransparency(alpha: number)
	self._bgTransparency = math.clamp(tonumber(alpha) or 0.72, 0, 1)
	if self.wallpaper then
		Animations.tween(self.wallpaper, { ImageTransparency = self._bgTransparency }, Theme.Motion.Toggle)
	end
end

function Window:SetBackdrop(enabled: boolean)
	if self.backdrop then self.backdrop:setEnabled(enabled) end
end

function Window:SetDim(opacity: number)
	if self.backdrop then self.backdrop:setDim(opacity) end
end

function Window:SetBackdropTint(color: Color3?)
	if self.backdrop then self.backdrop:setTint(color) end
end

function Window:SetWeather(mode: string)
	if self.backdrop then self.backdrop:setWeather(mode) end
end

function Window:SetWeatherDensity(density: number)
	if self.backdrop then self.backdrop:setDensity(density) end
end

function Window:SetWeatherSpeed(speed: number)
	if self.backdrop then self.backdrop:setSpeed(speed) end
end

function Window:SetDensity(mode: string)
	Theme.setDensity(mode)
end

function Window:GetDensity(): string
	return Theme.getDensity()
end

function Window:SetCornerRadius(presetOrScale: string | number)
	Theme.setCornerRadius(presetOrScale)
end

function Window:GetCornerRadius(): string
	return Theme.getCornerRadius()
end

function Window:SetDragSkeleton(enabled: boolean)
	self.dragSkeleton = enabled == true
end

function Window:GetDragSkeleton(): boolean
	return self.dragSkeleton == true
end

function Window:GetPreviewMode(): string
	return self.previewMode or "Desktop"
end

-- Simulates real Mobile Phone layouts right on PC ("Desktop" | "Phone Landscape" | "Phone Portrait").
function Window:SetPreviewMode(mode: string)
	if self.destroyed then return end
	local target = if mode == "Phone Landscape" or mode == "Phone H" or mode == "Landscape" then "Phone Landscape"
		elseif mode == "Phone Portrait" or mode == "Phone V" or mode == "Portrait" then "Phone Portrait"
		else "Desktop"
	if self.previewMode == target then return end

	if self.previewMode == "Desktop" then
		self._previewSaved = { size = self.size, position = self.position, maximized = self.maximized }
	end

	self.previewMode = target
	self.maximized = false
	self.drawerOpen = false

	if target == "Phone Landscape" then
		self.size = Vector2.new(600, 340)
	elseif target == "Phone Portrait" then
		self.size = Vector2.new(375, 610)
	elseif self._previewSaved then
		self.size = self._previewSaved.size
		self.position = self._previewSaved.position
		self.maximized = self._previewSaved.maximized == true
		self._previewSaved = nil
	end

	-- Re-center phone preview nicely in viewport
	local vp = self.safeArea.AbsoluteSize
	if target ~= "Desktop" and vp.X > 0 and vp.Y > 0 then
		local sc = self:_fitScale(vp)
		local actual = self.size * sc
		self.position = Vector2.new(
			math.max(MARGIN, math.round((vp.X - actual.X) / 2)),
			math.max(MARGIN + 36, math.round((vp.Y - actual.Y) / 2))
		)
	end

	-- Show floating Mobile Preview Switcher Banner at top-center while simulating a phone
	if self._previewBanner then
		self._previewBanner:Destroy()
		self._previewBanner = nil
	end
	if target ~= "Desktop" then
		local bar = Factory.new("Frame", {
			Name = "MobilePreviewBanner",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 10),
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.08,
			ZIndex = 95,
			Parent = self.safeArea,
			Theme = { BackgroundColor3 = "Palette" },
		}, {
			Factory.round(),
			Factory.stroke("Accent", 0.35),
			Factory.padding(0, 10),
			Factory.list(6, true),
		})
		Icons.create({ Icon = "phone-volume", Color = "Accent" }, 13, { LayoutOrder = 1, Parent = bar })
		Factory.text({
			Text = if target == "Phone Landscape" then "Phone Landscape (600×340)" else "Phone Portrait (375×610)",
			Typography = "Hint",
			FontFace = Theme.Fonts.SemiBold,
			TextSize = 11,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = bar,
			Theme = { TextColor3 = "TextPrimary" },
		})

		local function makeBannerBtn(order: number, txt: string, accent: boolean?, onClick: () -> ())
			local b = Factory.button({
				Size = UDim2.fromOffset(0, 20),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = if accent then 0.15 else 0.72,
				LayoutOrder = order,
				Parent = bar,
				Theme = { BackgroundColor3 = if accent then "Accent" else "SurfaceActive" },
			}, { Factory.round(), Factory.padding(0, 8) })
			Factory.text({
				Text = txt,
				Typography = "Hint",
				FontFace = Theme.Fonts.SemiBold,
				TextSize = 10,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				TextTruncate = Enum.TextTruncate.None,
				Parent = b,
				Theme = { TextColor3 = if accent then "OnAccent" else "TextPrimary" },
			})
			b.Activated:Connect(onClick)
		end

		makeBannerBtn(3, if target == "Phone Landscape" then "Rotate Portrait" else "Rotate Landscape", false, function()
			Sound.play("click")
			self:SetPreviewMode(if target == "Phone Landscape" then "Phone Portrait" else "Phone Landscape")
		end)
		makeBannerBtn(4, "Exit to Desktop", true, function()
			Sound.play("click")
			self:SetPreviewMode("Desktop")
		end)
		self._previewBanner = bar
		self.cleanup:add(function()
			if self._previewBanner then self._previewBanner:Destroy(); self._previewBanner = nil end
		end)
	end

	self:_apply(true)
	if self.mobileLauncher then
		self.mobileLauncher:_place()
		self.mobileLauncher:refresh()
	end
end

function Window:SetGroupTitle(group: number, title: string?)
	if self.sidebar and self.sidebar.setGroupTitle then
		self.sidebar:setGroupTitle(group, title)
	end
end

function Window:ExpandSidebarPage(pageId: string, expanded: boolean?)
	local page = self.pages[pageId]
	if not page or not self.sidebar then return end
	local row = self.sidebar:_rowForPage(page)
	if not row then return end
	if expanded == nil then
		self.sidebar:toggleExpand(row)
	else
		self.sidebar:setExpanded(row, expanded, true)
	end
end

function Window:SetSidebarWidth(width: number?)
	if width == nil then
		self.customSidebarWidth = nil
	else
		self.customSidebarWidth = math.clamp(math.round(width), 180, 320)
	end
	self:_apply(false)
end

function Window:GetSidebarWidth(): number
	return self.sidebarWidth or 232
end

function Window:SetSoundEnabled(enabled: boolean)
	Sound.setEnabled(enabled)
end

function Window:IsSoundEnabled(): boolean
	return Sound.isEnabled()
end

function Window:SetSoundVolume(vol: number)
	Sound.setVolume(vol)
end

function Window:PlaySound(kind: string?)
	Sound.play(kind)
end

function Window:_emitPinnedChanged()
	for _, fn in ipairs(table.clone(self._pinnedListeners)) do
		pcall(fn, self._pinnedCards)
	end
end

function Window:OnPinnedChanged(fn: ({ any }) -> ()): () -> ()
	table.insert(self._pinnedListeners, fn)
	return function()
		local idx = table.find(self._pinnedListeners, fn)
		if idx then table.remove(self._pinnedListeners, idx) end
	end
end

function Window:SetCardPinned(card: any, pinned: boolean)
	if not card then return end
	local idx = table.find(self._pinnedCards, card)
	if pinned and not idx then
		table.insert(self._pinnedCards, card)
		card.pinned = true
		if card._paintPin then card._paintPin(true) end
		self:_emitPinnedChanged()
	elseif not pinned and idx then
		table.remove(self._pinnedCards, idx)
		card.pinned = false
		if card._paintPin then card._paintPin(true) end
		self:_emitPinnedChanged()
	end
end

function Window:TogglePinCard(card: any): boolean
	if not card then return false end
	local nextPinned = not (card.pinned == true)
	self:SetCardPinned(card, nextPinned)
	return nextPinned
end

function Window:GetPinnedFeatures()
	local alive = {}
	for _, card in ipairs(self._pinnedCards) do
		if card and card.Instance and card.Instance.Parent then
			table.insert(alive, card)
		end
	end
	return alive
end

function Window:GetPinnedIds(): { string }
	local out = {}
	for _, card in ipairs(self:GetPinnedFeatures()) do
		local id = (card.options and (card.options.Id or card.options.Title))
		if type(id) == "string" and id ~= "" then
			table.insert(out, id)
		end
	end
	return out
end

function Window:_visitPinnedConfigCards(ids: { string }, visit)
	if type(ids) ~= "table" then return end
	local want = {}
	for _, id in ipairs(ids) do want[string.lower(tostring(id))] = true end
	for _, page in ipairs(self.pageOrder) do
		for _, sec in ipairs(page.sections) do
			for _, card in ipairs(sec.cards) do
				local cid = string.lower(tostring(card.options.Id or ""))
				local ctitle = string.lower(tostring(card.options.Title or ""))
				local match = (cid ~= "" and want[cid]) or (ctitle ~= "" and want[ctitle])
				visit(card, match == true)
			end
		end
	end
end

function Window:RestorePinnedIds(ids: { string })
	self:_visitPinnedConfigCards(ids, function(card, pinned)
		self:SetCardPinned(card, pinned)
	end)
end

-- Dynamic Island & Home Status API

function Window:AddIslandStatus(options: DynamicIsland.StatusOptions | string)
	if self.island then
		return self.island:addStatus(options)
	end
	if self.home then
		return self.home:AddStatus(options)
	end
	return nil
end

Window.AddStatus = Window.AddIslandStatus

function Window:AddIslandStatuses(list: { DynamicIsland.StatusOptions | string })
	local out = {}
	if type(list) ~= "table" then return out end
	for i, item in ipairs(list) do
		out[i] = self:AddIslandStatus(item)
	end
	return out
end

function Window:SetIslandStatus(id: string, value: any, kindOrColor: any?)
	if self.island then
		return self.island:setStatus(id, value, kindOrColor)
	end
	if self.home then
		return self.home:SetStatus(id, value, kindOrColor)
	end
	return nil
end

function Window:RemoveIslandStatus(id: string)
	if self.island then
		self.island:removeStatus(id)
	end
	if self.home then
		self.home:RemoveStatus(id)
	end
end

function Window:ClearIslandStatuses()
	if self.island then
		self.island:clearStatuses()
	end
	if self.home then
		self.home:ClearStatuses()
	end
end

function Window:GetIslandStatuses()
	if self.island then
		return self.island:getStatuses()
	end
	return if self.home then self.home:GetStatuses() else {}
end

function Window:AddHomeStatus(options: Home.StatusOptions | string)
	if not self.home then
		return self:AddIslandStatus(options)
	end
	return self.home:AddStatus(options)
end

function Window:SetHomeStatus(id: string, value: any, kindOrColor: any?)
	if not self.home then
		return self:SetIslandStatus(id, value, kindOrColor)
	end
	return self.home:SetStatus(id, value, kindOrColor)
end

function Window:RemoveHomeStatus(id: string)
	if self.home then
		self.home:RemoveStatus(id)
	else
		self:RemoveIslandStatus(id)
	end
end

function Window:AddHomeQuickAction(options: Home.QuickActionOptions)
	if not self.home then
		self:AddHome()
	end
	return self.home:AddQuickAction(options)
end

function Window:AddUpdateLog(entryOrRelease: any)
	if not self.home then
		self:AddHome()
	end
	self.home:AddUpdateLog(entryOrRelease)
end

function Window:OpenUpdateLog()
	if not self.home then
		self:AddHome()
	end
	self.home:OpenUpdateLog()
end

function Window:NavigateToFeature(spec: any): boolean
	return Home.navigateToFeature(self, spec)
end

function Window:Highlight(target: GuiObject, opts: any?)
	Home.highlightTarget(self, target, opts)
end

function Window:StopAllFeatures(silent: boolean?): number
	return Home.stopAllFeatures(self, silent)
end

function Window:Rejoin()
	Home.rejoin(self)
end

function Window:ServerHop()
	Home.serverHop(self)
end

function Window:JoinLowestServer()
	Home.joinLowestServer(self)
end

function Window:CopyToClipboard(text: any, label: string?): boolean
	return Home.copyToClipboard(self, text, label)
end

function Window:SetIslandStyle(style: string)
	if self.island then
		self.island:setStyle(style)
	end
end

function Window:GetIslandStyle(): string
	return if self.island then self.island:getStyle() else "Show on Hover"
end

function Window:SetIslandDraggable(draggable: boolean)
	if self.island then
		self.island:setDraggable(draggable)
	end
end

function Window:ResetIslandPosition()
	if self.island then
		self.island:resetPosition()
	end
end

function Window:SetIslandTitle(title: string)
	if self.island then
		self.island:setTitle(title)
	end
end

function Window:SetIslandIcon(icon: any)
	if self.island then
		self.island:setIcon(icon)
	end
end

function Window:ShowIslandActivity(options: { Title: string?, Content: string?, Kind: string?, Icon: any?, Duration: number? })
	if not self.island then return function() end end
	return self.island:showActivity(options)
end

function Window:Confirm(options: Dialog.Options)
	return Dialog.confirm(self.popups, self.frame, options)
end

export type PopupOptions = {
	Kind: ("Table" | "Confirm" | "Message" | "Custom")?,
	Title: string,
	Content: string?,
	Width: number?,
	Height: number?,
	Group: string?,
	CloseOnOutsideClick: boolean?,
	CloseOnEscape: boolean?,
	Table: { [string]: any }?,
	Tables: { { [string]: any } }?,
	Buttons: { { Text: string, Variant: string?, CloseOnClick: boolean?, Callback: (() -> ())? } }?,
	Build: ((GuiObject, any) -> any)?,
	OnClose: (() -> ())?,
	ConfirmText: string?,
	CancelText: string?,
	Destructive: boolean?,
	WindowLocal: boolean?,
	OnConfirm: (() -> ())?,
	OnCancel: (() -> ())?,
}

-- Opens a reusable modal. Table controls can be updated through handle.Tables.
-- Custom builders receive the body and handle, and can return a cleanup task.
function Window:OpenPopup(options: PopupOptions)
	assert(type(options) == "table", "OpenPopup expects an options table")
	if self.destroyed then return nil end
	local kind = options.Kind or (if options.Table or options.Tables then "Table" elseif options.Build then "Custom" else "Message")
	assert(kind == "Confirm" or kind == "Message" or kind == "Table" or kind == "Custom", "Unsupported popup kind")
	if kind == "Confirm" then
		local props = table.clone(options)
		props.Title = options.Title or "Confirm"
		local popup = self:Confirm(props)
		return {
			Close = popup.close,
			IsOpen = function() return popup.open end,
		}
	end
	assert(kind ~= "Table" or options.Table or options.Tables, "Table popup requires Table or Tables")
	assert(kind ~= "Custom" or type(options.Build) == "function", "Custom popup requires Build")

	local cleanup = Cleanup.new()
	local hasTables = options.Table ~= nil or options.Tables ~= nil
	local popup, body = Dialog.panel(self.popups, {
		Name = "WindowPopup",
		Title = options.Title or "Details",
		Width = math.clamp(tonumber(options.Width) or (hasTables and 780 or 420), 260, 1200),
		Height = math.clamp(tonumber(options.Height) or (hasTables and 600 or 260), 160, 1000),
		Group = options.Group,
		CloseOnOutsideClick = options.CloseOnOutsideClick,
		CloseOnEscape = options.CloseOnEscape,
		OnClose = function()
			cleanup:clean()
			Util.safeCall(options.OnClose)
		end,
	})
	local handle = {
		Close = popup.close,
		IsOpen = function() return popup.open end,
		Body = body,
		Tables = {},
	}
	local ok, err = pcall(function()
		if options.Content and options.Content ~= "" then
			Factory.text({
				Text = options.Content, TextWrapped = true, TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = body,
				Theme = { TextColor3 = "TextSecondary" },
			})
		end
		local tables = options.Tables or (options.Table and { options.Table }) or {}
		for index, specification in ipairs(tables) do
			local config = table.clone(specification)
			config.LayoutOrder = index + 1
			table.insert(handle.Tables, cleanup:add(TableComponent.new(self.ctx, body, config)))
		end
		if options.Build then
			local dispose = options.Build(body, handle)
			if dispose ~= nil then
				cleanup:add(dispose)
				if not popup.open then cleanup:clean() end
			end
		end
		if not popup.open then return end
		for index, action in ipairs(options.Buttons or {}) do
			local button = Button.make({ Text = action.Text, Variant = action.Variant or "Ghost", Height = 40 })
			button.Size = UDim2.new(1, 0, 0, 40)
			button.LayoutOrder = #tables + index + 2
			button.Parent = body
			cleanup:connect(button.Activated, function()
				if action.CloseOnClick ~= false then popup.close() end
				Util.safeCall(action.Callback)
			end)
		end
	end)
	if not ok then
		popup.close()
		error(err, 2)
	end
	return handle
end

function Window:OpenCommandPalette(query: string?)
	self.palette:open(query)
end

-- Work reports progress through its context. Call BeginCommit before effects that cannot be cancelled.
function Window:RunTask(options: Tasks.Options, work: (Tasks.Context) -> string?)
	self.tasks:run(options, work)
end

function Window:OpenTasks()
	self.tasks:open()
end

function Window:OpenLayoutEditor()
	self.layoutEditor:open()
end

function Window:AddHeaderAction(options: { Icon: string, Tooltip: string?, Callback: () -> () })
	local button = Display.iconButton(options.Icon, 30, options.Callback)
	button.Parent = self.headerActions
	if options.Tooltip then
		self.cleanup:add(Display.tooltip(self.popups, button, options.Tooltip))
	end
	return button
end

-- State

function Window:GetFlag(id: string): any
	return self.ctx.store:get(id)
end

function Window:SetFlag(id: string, value: any)
	if id == "AutoCensorUser" or id == "HideName" or id == "HideAvatar" then
		assert(type(value) == "boolean", `{id} must be a boolean`)
	end
	self.ctx.store:set(id, value)
end

function Window:OnFlagChanged(id: string, fn: (any, any) -> ()): () -> ()
	return self.ctx.store:observe(id, fn)
end

function Window:ExportConfig(): { [string]: any }
	return self.ctx.store:snapshot()
end

function Window:ImportConfig(data: { [string]: any })
	local store = self.ctx.store
	for id, raw in data do
		local current = store:get(id)
		local value = Store.decode(raw)
		if current ~= nil and typeof(value) == typeof(current) then
			store:set(id, value)
		end
	end
end

function Window:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for i = #self.pageOrder, 1, -1 do
		local page = self.pageOrder[i]
		for j = #page.sections, 1, -1 do
			page.sections[j]:Destroy()
		end
		page.cleanup:clean()
	end
	table.clear(self.pages)
	table.clear(self.pageOrder)
	self.cleanup:clean()
end

return Window

end

-- init
loaders[nodes[""]] = function(script, require)
local Theme = require(script.Core.Theme)
local Animations = require(script.Core.Animations)
local Icons = require(script.Core.Icons)
local Window = require(script.Window.Window)
local AnimatedImage = require(script.Components.AnimatedImage)

local MacUI = {
	Name = "MacUI",
	Version = "2.0.0",
	Theme = Theme,
	Icons = Icons,
	AnimatedImage = AnimatedImage,
	UpdateLogs = require(script.Data.UpdateLogs),
	IslandStyles = { "Show on Hover", "Always Show" },
}

function MacUI:CreateWindow(options: Window.Options?)
	return Window.new(options or {})
end

function MacUI:SetTheme(name: string)
	Theme.set(name)
end

function MacUI:RegisterTheme(name: string, tokens: { [string]: any })
	Theme.register(name, tokens)
end

function MacUI:SetReducedMotion(reduced: boolean)
	Animations.reducedMotion = reduced
end

-- One accent colour across every theme this session; nil restores each theme's own.
function MacUI:SetAccent(color: Color3?)
	Theme.setAccent(color)
end

return MacUI

end
local function load(module)
    if cache[module] ~= nil then return cache[module] end
    assert(loaders[module], "MacUI: unknown module")
    assert(not loading[module], "MacUI: circular module dependency")
    loading[module] = true
    local ok, value = pcall(loaders[module], module, load)
    loading[module] = nil
    if not ok then error("MacUI / " .. module.Name .. ": " .. tostring(value), 2) end
    cache[module] = value
    return value
end
local MacUI = load(nodes[""])
local createWindow = MacUI.CreateWindow
function MacUI:CreateWindow(options)
    options = table.clone(options or {})
    if not options.Parent and type(gethui) == "function" then
        local ok, parent = pcall(gethui)
        if ok and typeof(parent) == "Instance" then options.Parent = parent end
    end
    return createWindow(self, options)
end
return MacUI
