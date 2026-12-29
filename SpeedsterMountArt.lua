local _, ns = ...
local T = ns.HammerCore.Theme

-- What the mount wheel and the Stable page draw with: the gold emblems, the
-- round icons and the turning mount.
local Art = { PATH = "Interface\\AddOns\\Speedster\\textures\\", STAR = 12, DICE = 13, LUCK = 14 }
ns.MountArt = Art
local ART, STAR, FULL = Art.PATH, Art.STAR, math.pi * 2

-- A cell of the emblem sheet, 4 x 4. Retail's extra families carry on from 17
-- in a second sheet of 4 x 2.
local function emblem(texture, cell)
	local rows = 4
	if cell > 16 then cell, rows = cell - 16, 2 end
	texture:SetTexture(ART .. (rows == 2 and "MountEmblems2" or "MountEmblems"))
	local column, row = (cell - 1) % 4, math.floor((cell - 1) / 4)
	texture:SetTexCoord(column / 4, (column + 1) / 4, row / rows, (row + 1) / rows)
end
Art.Emblem = emblem

-- The leather and gold of the wheel as a panel of any size: nine pieces of one
-- texture, so the trim and corner studs never stretch.
function Art.Plaque(parent)
	local corner, u, v = 24, 48 / 512, 48 / 256
	local across = { { 0, u }, { u, 1 - u }, { 1 - u, 1 } }
	local down = { { 0, v }, { v, 1 - v }, { 1 - v, 1 } }
	for column, x in ipairs(across) do
		for row, y in ipairs(down) do
			local piece = parent:CreateTexture(nil, "BACKGROUND")
			piece:SetTexture(Art.PATH .. "MountPlaque")
			piece:SetTexCoord(x[1], x[2], y[1], y[2])
			local left, right = column == 3 and "RIGHT" or "LEFT", column == 1 and "LEFT" or "RIGHT"
			local top, bottom = row == 3 and "BOTTOM" or "TOP", row == 1 and "TOP" or "BOTTOM"
			piece:SetPoint("TOPLEFT", parent, top .. left,
				column == 1 and 0 or column == 2 and corner or -corner, row == 1 and 0 or row == 2 and -corner or corner)
			piece:SetPoint("BOTTOMRIGHT", parent, bottom .. right,
				column == 1 and corner or column == 2 and -corner or 0, row == 1 and -corner or row == 2 and corner or 0)
		end
	end
end

function Art.Node(parent, size, level)
	local node = CreateFrame("Frame", nil, parent)
	node:SetSize(size, size)
	node:SetFrameLevel(level)
	node.size, node.grow = size, 0
	node.glow = node:CreateTexture(nil, "BACKGROUND")
	node.glow:SetTexture(ART .. "MountGlow")
	node.glow:SetBlendMode("ADD")
	node.glow:SetPoint("CENTER")
	node.glow:SetSize(size * 2, size * 2)
	node.icon = node:CreateTexture(nil, "ARTWORK")
	node.icon:SetPoint("TOPLEFT", 3, -3)
	node.icon:SetPoint("BOTTOMRIGHT", -3, 3)
	node.mask = node:CreateMaskTexture()
	node.mask:SetTexture(T.Media("Circle"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	node.mask:SetAllPoints(node.icon)
	node.border = node:CreateTexture(nil, "OVERLAY")
	node.border:SetTexture(ART .. "MountIconRing")
	node.border:SetAllPoints(node)
	node.emblem = node:CreateTexture(nil, "ARTWORK")
	node.emblem:SetPoint("CENTER")
	node.emblem:SetSize(size * 1.25, size * 1.25)
	node.star = node:CreateTexture(nil, "OVERLAY", nil, 2)
	emblem(node.star, STAR)
	node.star:SetSize(16, 16)
	node.star:SetPoint("TOPRIGHT", 3, 3)
	return node
end

-- Turn the mount about its middle. Models stand on their origin, so without
-- the shift the feet sit in the centre and the head leaves the wheel.
local function turnModel(model)
	local actor, yaw = model.actor, model.yaw + model.spin
	local x, y = model.midX, model.midY
	local cos, sin = math.cos(yaw), math.sin(yaw)
	actor:SetYaw(yaw)
	actor:SetPosition(y * sin - x * cos, -x * sin - y * cos, model.lift)
end

-- A still mount faces right and a little towards you: this far round from
-- looking straight into the camera, whichever way the scene points it.
local POSE = math.rad(55)
local function poseModel(model)
	local camera = model:GetActiveCamera()
	if camera then model.spin = ((camera:GetYaw() or 0) + math.pi + POSE - model.yaw) % FULL end
end

-- Fit the camera to the mount. Blizzard's scene is set up for the journal's
-- much bigger window, where small mounts look small and big ones get cropped.
local function frameModel(model)
	local actor = model.actor
	local x1, y1, z1, x2, y2, z2 = actor:GetActiveBoundingBox()
	local camera = model:GetActiveCamera()
	if not (x1 and y1 and z1 and x2 and y2 and z2 and camera) then return end
	local long, high = math.max(x2 - x1, y2 - y1), z2 - z1
	model.midX, model.midY = (x1 + x2) / 2, (y1 + y2) / 2
	-- The field of view runs corner to corner, and the frame is square. The
	-- extra length leaves room for the head as it turns towards the camera.
	local side = math.max(long, high) * 1.08
	-- On the ground every mount stands at the same height; otherwise its middle
	-- is the middle.
	model.lift = model.grounded and -z1 - side * 0.46 or -(z1 + z2) / 2
	if model.still then poseModel(model) end
	turnModel(model)
	local distance = side / (math.sqrt(2) * math.tan(model:GetCameraFieldOfView() / 2)) + long * 0.25
	camera:SetTarget(0, 0, 0)
	-- The journal's camera also dips and turns as it zooms in, which would
	-- leave every mount too high in the hub.
	camera:SetTargetSpline(nil)
	camera:SetOrientationSpline(nil)
	camera:SetMinZoomDistance(distance)
	camera:SetMaxZoomDistance(distance)
	camera:SetZoomDistance(distance)
	camera:SnapAllInterpolatedValues()
	model.ready = true
	actor:Show()
end

-- The mount itself, drawn the way Blizzard's mount journal draws it, in a
-- square. `grounded` stands it on the floor of the square.
function Art.Model(parent, size, grounded)
	local model = CreateFrame("ModelScene", nil, parent, "NonInteractableModelSceneMixinTemplate")
	model:SetSize(size, size)
	model:EnableMouse(false)
	model.grounded, model.spin = grounded, 0
	return model
end

function Art.Turn(model, by)
	model.spin = (model.spin + by) % FULL
	if model.ready then turnModel(model) end
end

-- Stand the mount still in its pose, or let it be turned again.
function Art.Still(model, still)
	model.still = still
	if still and model.ready then poseModel(model); turnModel(model) end
end

function Art.Show(model, mount)
	mount = mount and mount.display and mount.scene and mount or nil
	model:SetShown(mount ~= nil)
	if mount == model.mount then return end
	model.mount, model.spin, model.ready, model.actor = mount, 0, false, nil
	if not mount then return end
	model:TransitionToModelSceneID(mount.scene, CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD, true)
	local actor = model:GetActorByTag("unwrapped")
	if not actor then return end
	model.actor, model.yaw = actor, actor:GetYaw() or 0
	actor:Hide()
	-- The client only centres a model while loading it, so turnModel does it.
	actor:SetUseCenterForOrigin(false, false, false)
	actor:SetNormalizedScaleAggressiveness(0)
	actor:SetRequestedScale(1)
	actor:SetOnModelLoadedCallback(function()
		if model.mount == mount then frameModel(model) end
	end)
	actor:SetModelByCreatureDisplayID(mount.display, true)
	actor:SetAnimationBlendOperation(Enum.ModelBlendOperation.None)
	actor:SetAnimation(0)
	if not model.ready and actor:IsLoaded() then frameModel(model) end
end
