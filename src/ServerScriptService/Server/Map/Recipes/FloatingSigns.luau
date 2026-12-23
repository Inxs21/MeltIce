--!strict
-- Recipes.FloatingSigns
-- Replaces clunky wooden place/shop/zone signboards across the map with
-- sleek, icy-themed floating BillboardGui text hovering cleanly above each
-- destination. Preserves dynamic Gate barriers, Portal status boards, and
-- per-player Sanctuary owner NameSigns.

local FloatingSigns = {}

-- Subtitle mapping so every place label tells players what it is at a glance
local SUBTITLES: { [string]: { title: string, sub: string, heightOffset: number, size: Vector2, maxDist: number, skip: boolean? } } = {
	["Equipment Shop"]   = { title = "EQUIPMENT SHOP",   sub = "Upgrade Your Melter",      heightOffset = 14, size = Vector2.new(17, 5.6), maxDist = 115 },
	["Sell Animals"]     = { title = "SELL ANIMALS",     sub = "Cash In Extra Pets",       heightOffset = 14, size = Vector2.new(16, 5.4), maxDist = 115 },
	["Frost Token Shop"] = { title = "FROST TOKEN SHOP", sub = "Rare Boosts & Perks",      heightOffset = 14, size = Vector2.new(18, 5.6), maxDist = 115 },
	["Sanctuary"]        = { title = "SANCTUARY",        sub = "Display Pets & Earn Coins", heightOffset = 11, size = Vector2.new(17, 5.6), maxDist = 115 },
	["Shops & Meadow"]   = { title = "SHOPS & MEADOW",   sub = "Upgrade & Start Melting",  heightOffset = 16, size = Vector2.new(16, 5.2), maxDist = 100 },
	["Event Arena"]      = { title = "EVENT ARENA",      sub = "Seasonal Challenges",      heightOffset = 11, size = Vector2.new(16, 5.4), maxDist = 110 },
	["Snowy Meadow"]     = { title = "SNOWY MEADOW",     sub = "Zone 1 · Start Here",      heightOffset = 18, size = Vector2.new(20, 6.4), maxDist = 135 },
	-- Monumental carved stone arches already display Frosty's Den & Frozen Lake titles cleanly
	["Frosty's Den"]     = { title = "FROSTY'S DEN",     sub = "Guardian of the Meadow",   heightOffset = 14, size = Vector2.new(22, 6.8), maxDist = 130, skip = true },
	["Frozen Lake"]      = { title = "FROZEN LAKE",      sub = "Zone 2 · Icy Waters",      heightOffset = 14, size = Vector2.new(20, 6.4), maxDist = 130, skip = true },
	["Glacier Golem"]    = { title = "GLACIER GOLEM",    sub = "Sentinel of the Frozen Peaks", heightOffset = 18, size = Vector2.new(21, 6.6), maxDist = 135 },
	["Glacier Caves"]    = { title = "GLACIER CAVES",    sub = "Zone 3 · Crystal Depths",  heightOffset = 20, size = Vector2.new(20, 6.4), maxDist = 140 },
	["The Deep Hollow"]  = { title = "THE DEEP HOLLOW",  sub = "Portal Realm",             heightOffset = 14, size = Vector2.new(21, 6.6), maxDist = 140 },
}

local function cleanTitle(raw: string): string
	local s = raw:gsub("\n", " "):gsub("🔥", ""):gsub("❄", ""):gsub("🐾", ""):gsub("%s+", " ")
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function createFloatingLabel(parent: Instance, pos: Vector3, titleText: string, subText: string, sizeStuds: Vector2, maxDist: number)
	local anchor = Instance.new("Part")
	anchor.Name = "FloatingSign_" .. titleText:gsub("[^%w]", "")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = pos
	anchor.Parent = parent

	local bb = Instance.new("BillboardGui")
	bb.Name = "IcyPlaceLabel"
	bb.Adornee = anchor
	bb.Size = UDim2.fromScale(sizeStuds.X, sizeStuds.Y)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 0, 0)
	bb.MaxDistance = maxDist
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.ClipsDescendants = false
	bb.Parent = anchor

	-- Crisp icy-white bold floating title with icy gradient & deep-frost outline
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, if subText ~= "" then 0.56 else 1)
	title.Position = UDim2.fromScale(0, 0)
	title.Font = Enum.Font.FredokaOne
	title.Text = titleText
	title.TextColor3 = Color3.fromRGB(244, 252, 255)
	title.TextScaled = true
	title.TextStrokeTransparency = 1
	title.Parent = bb

	local tGrad = Instance.new("UIGradient")
	tGrad.Rotation = 90
	tGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(220, 246, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(132, 224, 255)),
	})
	tGrad.Parent = title

	local tStroke = Instance.new("UIStroke")
	tStroke.Color = Color3.fromRGB(14, 42, 92)
	tStroke.Thickness = 3.6
	tStroke.LineJoinMode = Enum.LineJoinMode.Round
	tStroke.Parent = title

	if subText ~= "" then
		-- Sleek glowing cyan crystalline divider bar
		local bar = Instance.new("Frame")
		bar.Name = "IceDivider"
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, 0.60)
		bar.Size = UDim2.fromScale(0.58, 0.065)
		bar.BackgroundColor3 = Color3.fromRGB(115, 234, 255)
		bar.BorderSizePixel = 0
		bar.Parent = bb

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = bar

		local bGrad = Instance.new("UIGradient")
		bGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.22, 0.08),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.78, 0.08),
			NumberSequenceKeypoint.new(1, 1),
		})
		bGrad.Parent = bar

		-- Crisp icy-cyan subtitle
		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.BackgroundTransparency = 1
		sub.Size = UDim2.fromScale(1, 0.32)
		sub.Position = UDim2.fromScale(0, 0.66)
		sub.Font = Enum.Font.FredokaOne
		sub.Text = subText
		sub.TextColor3 = Color3.fromRGB(165, 238, 255)
		sub.TextScaled = true
		sub.TextStrokeTransparency = 1
		sub.Parent = bb

		local sStroke = Instance.new("UIStroke")
		sStroke.Color = Color3.fromRGB(12, 36, 78)
		sStroke.Thickness = 2.6
		sStroke.LineJoinMode = Enum.LineJoinMode.Round
		sStroke.Parent = sub
	end
end

local function worldCenterOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		local cf = inst:GetBoundingBox()
		return cf.Position
	end
	return nil
end

local function extractTexts(inst: Instance): (string, string)
	local lines: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("TextLabel") then
			local txt = cleanTitle(d.Text)
			if txt ~= "" and not seen[txt] then
				seen[txt] = true
				table.insert(lines, txt)
			end
		end
	end
	return lines[1] or "", lines[2] or ""
end

function FloatingSigns.build(map: Folder): Folder
	local existing = map:FindFirstChild("FloatingSigns")
	if existing then
		existing:Destroy()
	end
	local layer = Instance.new("Folder")
	layer.Name = "FloatingSigns"
	layer.Parent = map

	-- Deduplicate nearby labels with the same title (e.g. a shop having both Sign_Equipment Shop + HangingSign)
	local placed: { { title: string, pos: Vector3 } } = {}
	local function alreadyNear(titleKey: string, pos: Vector3): boolean
		for _, item in ipairs(placed) do
			if item.title == titleKey and (item.pos - pos).Magnitude < 45 then
				return true
			end
		end
		return false
	end

	local function convertSign(target: Instance, fallbackYOffset: number?)
		local pos = worldCenterOf(target)
		local mainTxt, subTxt = extractTexts(target)
		if not pos or mainTxt == "" then
			target:Destroy()
			return
		end

		local spec = SUBTITLES[mainTxt]
		if spec and spec.skip then
			target:Destroy()
			return
		end
		local finalTitle = if spec then spec.title else string.upper(mainTxt)
		local finalSub = if spec then spec.sub else subTxt
		local sizeStuds = if spec then spec.size else Vector2.new(18, 6.2)
		local maxDist = if spec then spec.maxDist else 200
		local yOff = if spec then spec.heightOffset else (fallbackYOffset or 10)

		-- Place cleanly above the sign's base (if it's a low signpost, hover above the spot; if high gate board, hover right where it was)
		local hoverY = if pos.Y > 18 then pos.Y + 4 else (pos.Y + yOff)
		local hoverPos = Vector3.new(pos.X, hoverY, pos.Z)

		target:Destroy()

		if not alreadyNear(finalTitle, hoverPos) then
			table.insert(placed, { title = finalTitle, pos = hoverPos })
			createFloatingLabel(layer, hoverPos, finalTitle, finalSub, sizeStuds, maxDist)
		end
	end

	-- 1. Village directional signposts & shop building signs
	local village = map:FindFirstChild("Village")
	if village then
		for _, signName in ipairs({ "Sign_Shops & Meadow", "Sign_Sanctuary", "Sign_Event Arena", "Sign_Snowy Meadow" }) do
			local s = village:FindFirstChild(signName)
			if s then
				convertSign(s, 10)
			end
		end

		-- Building signs (hover cleanly centered above each shop roof!)
		local shops = {
			{ model = "EquipmentShop", sign = "Sign_Equipment Shop" },
			{ model = "SellStation",   sign = "Sign_Sell Animals" },
			{ model = "TokenShop",     sign = "Sign_Frost Token Shop" },
		}
		for _, sh in ipairs(shops) do
			local bldg = village:FindFirstChild(sh.model)
			if bldg and bldg:IsA("Model") then
				local s = bldg:FindFirstChild(sh.sign)
				local bcf, bsz = bldg:GetBoundingBox()
				local roofPos = Vector3.new(bcf.Position.X, bcf.Position.Y + bsz.Y * 0.5 + 5.5, bcf.Position.Z)
				local mainTxt = if s then select(1, extractTexts(s)) else sh.sign:gsub("^Sign_", "")
				if s then
					s:Destroy()
				end
				local spec = SUBTITLES[mainTxt]
				if spec and not alreadyNear(spec.title, roofPos) then
					table.insert(placed, { title = spec.title, pos = roofPos })
					createFloatingLabel(layer, roofPos, spec.title, spec.sub, spec.size, spec.maxDist)
				end
			end
		end

		-- HubPolish hanging shop signs, blank frames & MeadowBoard wooden arch sign
		local polish = village:FindFirstChild("HubPolish")
		if polish then
			local ORPHAN_SIGN_PARTS = {
				HangingSignFrame = true, HangingSignSnow = true,
				SignChain = true, SignBrace = true, SignArm = true,
				MeadowBoardFrame = true, MeadowBoardSnow = true,
			}
			for _, c in ipairs(polish:GetChildren()) do
				if c.Name == "HangingSign" or c.Name == "MeadowBoard" then
					convertSign(c, 10)
				elseif ORPHAN_SIGN_PARTS[c.Name] then
					c:Destroy()
				end
			end
		end
	end

	-- 2. ZoneSigns folder (all 4 zone wooden signposts)
	local zoneSigns = map:FindFirstChild("ZoneSigns")
	if zoneSigns then
		for _, c in ipairs(zoneSigns:GetChildren()) do
			convertSign(c, 12)
		end
	end

	-- 3. Ascent / DenArt / CavesArt landmark & gate boards
	local boardPaths = {
		{ "Ascent", "GlacierCaves", "LandmarkBoard" },
		{ "DenArt", "gate", "GateBoard" },
		{ "DenArt", "stairs", "GateBoard" },
		{ "CavesArt", "cave", "CaveBoard" },
		{ "CavesArt", "golem", "CaveBoard" },
	}
	for _, path in ipairs(boardPaths) do
		local cur: Instance? = map
		for _, seg in ipairs(path) do
			cur = if cur then cur:FindFirstChild(seg) else nil
		end
		if cur then
			convertSign(cur, 8)
		end
	end

	return layer
end

return FloatingSigns
