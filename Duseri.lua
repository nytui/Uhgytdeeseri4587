--!strict
-- DMX Controller UI (380x400) - Pearl-Style Per-Fixture Shape Overlay + Chase (Fixed Window Drag vs Fader Slide)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
local parentGui = (gethui and gethui()) or player:WaitForChild("PlayerGui")

local MAX_CHANNELS = 512
local MIN_VALUE = 0
local MAX_VALUE = 255
local SEND_THROTTLE = 0.015
local MAX_PATCH_COUNT = 32
local PAN_MAX_DEG = 540
local TILT_MAX_DEG = 270
local DEFAULT_BASE_PAN_RATIO = 170 / 255
local DEFAULT_BASE_TILT_RATIO = 128 / 255

--// Remote Resolver (Car UDP_DMXDATA -> ReplicatedStorage -> Workspace)
local function isDmxRemote(obj: Instance): boolean
	return obj:IsA("RemoteEvent") or obj:IsA("UnreliableRemoteEvent")
end

local function getOwnCar(): Instance?
	local vehicles = Workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return nil
	end
	local lp = string.lower(player.Name)
	for _, c in ipairs(vehicles:GetChildren()) do
		if c.Name == player.Name .. "'s Car" or string.find(string.lower(c.Name), lp, 1, true) then
			return c
		end
	end
	return nil
end

local function findUdpDmxRemote(): (any, string)
	local car = getOwnCar()
	if car then
		local r = car:FindFirstChild("UDP_DMXDATA", true)
		if r and isDmxRemote(r) then
			return r, "CAR:" .. car.Name
		end
	end

	local rRs = ReplicatedStorage:FindFirstChild("UDP_DMXDATA", true)
	if rRs and isDmxRemote(rRs) then
		return rRs, "RS"
	end

	local rWs = Workspace:FindFirstChild("UDP_DMXDATA", true)
	if rWs and isDmxRemote(rWs) then
		return rWs, "WS"
	end

	return nil, "UDP_DMXDATA tidak ditemukan"
end

local udpRemote: any, remoteSrc: string = findUdpDmxRemote()

task.spawn(function()
	local vehicles = Workspace:FindFirstChild("Vehicles") or Workspace:WaitForChild("Vehicles", 30)
	if not udpRemote then
		udpRemote, remoteSrc = findUdpDmxRemote()
	end
	if vehicles then
		vehicles.ChildAdded:Connect(function()
			task.wait(0.15)
			local r, src = findUdpDmxRemote()
			if r then
				udpRemote, remoteSrc = r, src
			end
		end)
	end
end)

--// Exact Fixture Profiles (Offsets relative to Address: Address=1 -> Ch = 1 + offset)
local WallwasherProfile = {
	Group = "BarWash",
	Span = 8,
	Dimmer = 0,  -- Ch.1
	Shutter = 1, -- Ch.2
	Red = 2,     -- Ch.3
	Green = 3,   -- Ch.4
	Blue = 4,    -- Ch.5
	Effect = 5,  -- Ch.6
	Effect2 = 6, -- Ch.7
	Speed = 7,   -- Ch.8
}

local DEVICE_PROFILES: { [string]: { [string]: any } } = {
	["ClaraS14"] = {
		Group = "MovingHead",
		Span = 16,
		Pan = 0,       -- Ch.1 (X)
		Tilt = 1,      -- Ch.2 (Y)
		PanFine = 2,   -- Ch.3
		TiltFine = 3,  -- Ch.4
		Shutter = 6,   -- Ch.7
		Dimmer = 7,    -- Ch.8
		Color = 8,     -- Ch.9
		Gobo = 9,      -- Ch.10
		Prism = 11,    -- Ch.12
		Focus = 12,    -- Ch.13
		PrismRot = 14, -- Ch.15
	},
	["Wallwasher_24X3W"] = WallwasherProfile,
	["StrobeBar_192_Segment"] = WallwasherProfile,
	["STROBE_1000W"] = {
		Group = "Strobe1000W",
		Span = 8,
		Dimmer = 0, -- Ch.1
		Effect = 5, -- Ch.6
		Speed = 6,  -- Ch.7
		Color = 7,  -- Ch.8
	},
	["Parled"] = {
		Group = "Parled",
		Span = 6,
		Dimmer = 0,  -- Ch.1
		Red = 1,     -- Ch.2
		Green = 2,   -- Ch.3
		Blue = 3,    -- Ch.4
		White = 4,   -- Ch.5
		Shutter = 5, -- Ch.6
	},
	["Blinder"] = {
		Group = "Blinder",
		Span = 6,
		Dimmer = 0,  -- Ch.1
		Red = 1,     -- Ch.2
		Green = 2,   -- Ch.3
		Blue = 3,    -- Ch.4
		White = 4,   -- Ch.5
		Shutter = 5, -- Ch.6
	},
}

local DEVICE_PARAM_ORDER: { [string]: { string } } = {
	["ClaraS14"] = { "Dimmer", "Shutter", "Pan", "PanFine", "Tilt", "TiltFine", "Focus", "Color", "Gobo", "Prism", "PrismRot" },
	["Wallwasher_24X3W"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "Effect", "Effect2", "Speed" },
	["StrobeBar_192_Segment"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "Effect", "Effect2", "Speed" },
	["STROBE_1000W"] = { "Dimmer", "Effect", "Speed", "Color" },
	["Parled"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "White" },
	["Blinder"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "White" },
}

local PARAM_META: { [string]: { label: string, kind: string } } = {
	Dimmer = { label = "Dimmer", kind = "percent" },
	Shutter = { label = "Shutter", kind = "dmx" },
	Red = { label = "Warna R", kind = "dmx" },
	Green = { label = "Warna G", kind = "dmx" },
	Blue = { label = "Warna B", kind = "dmx" },
	White = { label = "Warna W", kind = "dmx" },
	Effect = { label = "Effect", kind = "dmx" },
	Effect2 = { label = "Effect2", kind = "dmx" },
	Speed = { label = "SpeedEffect", kind = "dmx" },
	Pan = { label = "Pan", kind = "pan" },
	PanFine = { label = "Pan Fine", kind = "dmx" },
	Tilt = { label = "Tilt", kind = "tilt" },
	TiltFine = { label = "Tilt Fine", kind = "dmx" },
	Color = { label = "Color", kind = "dmx" },
	Gobo = { label = "Gobo", kind = "dmx" },
	Prism = { label = "Prism", kind = "dmx" },
	PrismRot = { label = "Prisma Rot", kind = "dmx" },
	Focus = { label = "Focus", kind = "dmx" },
}

local AVAILABLE_DEVICE_TYPES = {
	"ClaraS14",
	"Wallwasher_24X3W",
	"StrobeBar_192_Segment",
	"STROBE_1000W",
	"Parled",
	"Blinder",
}

local CHASE_MODES = { "Chase", "Conv", "Counter" }
local SHAPE_TYPES = { "Circle", "Figure8", "Wave", "Sweep" }

local function getShortTag(devType: string): string
	local s = string.lower(devType)
	if string.find(s, "clara", 1, true) then return "CL" end
	if string.find(s, "wallwasher", 1, true) then return "WW" end
	if string.find(s, "strobebar", 1, true) then return "SB" end
	if string.find(s, "strobe", 1, true) then return "ST" end
	if string.find(s, "parled", 1, true) then return "PL" end
	if string.find(s, "blinder", 1, true) then return "BL" end
	return string.upper(string.sub(devType, 1, 2))
end

local function getProfile(devType: string): { [string]: any }
	return DEVICE_PROFILES[devType] or {
		Group = "Generic",
		Span = 8,
		Dimmer = 0,
	}
end

local function getParamListForDevice(devType: string): { string }
	local custom = DEVICE_PARAM_ORDER[devType]
	if custom then
		return custom
	end
	local prof = getProfile(devType)
	local out = {}
	for key, val in pairs(prof) do
		if key ~= "Group" and key ~= "Span" and type(val) == "number" then
			table.insert(out, key)
		end
	end
	table.sort(out, function(a, b)
		return prof[a] < prof[b]
	end)
	return out
end

type PatchedItem = {
	Index: number,
	Type: string,
	Address: number,
	EndAddress: number,
	Profile: { [string]: any },
}

type FixtureShapeSlot = {
	running: boolean,
	shapeName: string,
	reverse: boolean,
	size: number,
	speed: number,
	spread: number,
	phase: number,
	basePan: number,
	baseTilt: number,
}

local state = {
	universe = 1,
	addDeviceIdx = 1,
	addCount = 1,
	patchedByUniv = {} :: { [number]: { PatchedItem } },
	selectedIndices = {} :: { [number]: boolean },
	activeBoxIndex = nil :: number?,
	activeParam = "Dimmer",
	paramRatios = {
		Dimmer = 0,
		Shutter = 0,
		Red = 0,
		Green = 0,
		Blue = 0,
		White = 0,
		Effect = 0,
		Effect2 = 0,
		Speed = 0,
		Pan = DEFAULT_BASE_PAN_RATIO,
		PanFine = 0,
		Tilt = DEFAULT_BASE_TILT_RATIO,
		TiltFine = 0,
		Color = 0,
		Gobo = 0,
		Prism = 0,
		PrismRot = 0,
		Focus = 0,
	} :: { [string]: number },
	univBuffers = {} :: { [number]: buffer },
	lastSendTime = {} :: { [string]: number },
	lastSentVal = {} :: { [string]: number },
	-- Universal Dimmer Chase state
	chaseRunning = false,
	chaseSession = 0,
	chaseModeIdx = 1,
	chaseStepDelay = 0.12,
	chasePeakDimmer = 255,
	chaseThread = nil :: thread?,
	-- Shape Generator UI & Per-Fixture Slots
	shapeTypeIdx = 1,
	shapeSize = 40,
	shapeSpeed = 1.00,
	shapeSpread = 45,
	shapeReverse = false,
	shapeSlotsByUniv = {} :: { [number]: { [number]: FixtureShapeSlot } },
	shapeAccum = 0,
}

local function ensureUniverse(univ: number)
	if not state.patchedByUniv[univ] then
		state.patchedByUniv[univ] = {}
	end
	if not state.univBuffers[univ] then
		state.univBuffers[univ] = buffer.create(MAX_CHANNELS)
	end
	if not state.shapeSlotsByUniv[univ] then
		state.shapeSlotsByUniv[univ] = {}
	end
end

ensureUniverse(1)
ensureUniverse(2)

local function sendChannelValue(univ: number, channel: number, rawVal: number, bypassThrottle: boolean?)
	if channel < 1 or channel > MAX_CHANNELS then
		return
	end

	local val = math.clamp(math.floor(rawVal + 0.5), MIN_VALUE, MAX_VALUE)
	ensureUniverse(univ)
	buffer.writeu8(state.univBuffers[univ], channel - 1, val)

	local key = tostring(univ) .. ":" .. tostring(channel)
	local now = os.clock()
	local lastT = state.lastSendTime[key] or 0
	local lastV = state.lastSentVal[key]

	if not bypassThrottle then
		if lastV == val then
			return
		end
		if (now - lastT) < SEND_THROTTLE then
			return
		end
	end

	state.lastSendTime[key] = now
	state.lastSentVal[key] = val

	if not udpRemote then
		udpRemote, remoteSrc = findUdpDmxRemote()
	end

	if udpRemote then
		local buf = buffer.create(3)
		buffer.writeu16(buf, 0, channel)
		buffer.writeu8(buf, 2, val)
		pcall(function()
			udpRemote:FireServer(buf)
		end)
	end
end

local function applyCurrentRatiosToItem(univ: number, item: PatchedItem, bypassThrottle: boolean?)
	local prof = item.Profile
	for key, offset in pairs(prof) do
		if key ~= "Group" and key ~= "Span" and type(offset) == "number" then
			local ch = item.Address + offset
			if ch >= 1 and ch <= MAX_CHANNELS then
				local ratio = state.paramRatios[key] or 0
				local val = math.clamp(math.floor(ratio * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
				sendChannelValue(univ, ch, val, bypassThrottle)
			end
		end
	end
end

local function computeNextAddress(targetUniv: number, span: number): (number, number, number)
	local univ = targetUniv
	ensureUniverse(univ)
	local list = state.patchedByUniv[univ]
	local startAddr = (#list > 0) and (list[#list].EndAddress + 1) or 1
	local endAddr = startAddr + span - 1

	if endAddr > MAX_CHANNELS then
		univ = univ + 1
		ensureUniverse(univ)
		list = state.patchedByUniv[univ]
		startAddr = (#list > 0) and (list[#list].EndAddress + 1) or 1
		endAddr = startAddr + span - 1
	end

	return univ, startAddr, endAddr
end

local function getAutoPatchPreview(devType: string, count: number): string
	local prof = getProfile(devType)
	local span: number = prof.Span or 8
	local n = math.clamp(math.floor(count), 1, MAX_PATCH_COUNT)

	local simUniv = state.universe
	ensureUniverse(simUniv)
	local simList = state.patchedByUniv[simUniv]
	local curAddr = (#simList > 0) and (simList[#simList].EndAddress + 1) or 1

	local firstUniv = simUniv
	local firstStart = curAddr
	local lastUniv = simUniv
	local lastEnd = curAddr

	for i = 1, n do
		local sAddr = curAddr
		local eAddr = sAddr + span - 1
		if eAddr > MAX_CHANNELS then
			simUniv += 1
			sAddr = 1
			eAddr = span
		end
		if i == 1 then
			firstUniv = simUniv
			firstStart = sAddr
		end
		lastUniv = simUniv
		lastEnd = eAddr
		curAddr = eAddr + 1
	end

	if firstUniv == lastUniv then
		return string.format("Auto Addr: U%d Ch %d-%d (Span %d x%d)", firstUniv, firstStart, lastEnd, span, n)
	end
	return string.format("Auto Addr: U%d Ch %d -> U%d Ch %d (x%d)", firstUniv, firstStart, lastUniv, lastEnd, n)
end

local function patchDevicesBatch(devType: string, count: number)
	local prof = getProfile(devType)
	local span: number = prof.Span or 8
	local n = math.clamp(math.floor(count), 1, MAX_PATCH_COUNT)

	local newlyAdded: { PatchedItem } = {}
	local activeUniv = state.universe

	for _ = 1, n do
		local univ, startAddr, endAddr = computeNextAddress(activeUniv, span)
		activeUniv = univ
		local list = state.patchedByUniv[univ]

		local item: PatchedItem = {
			Index = #list + 1,
			Type = devType,
			Address = startAddr,
			EndAddress = endAddr,
			Profile = prof,
		}
		table.insert(list, item)
		table.insert(newlyAdded, item)
		applyCurrentRatiosToItem(univ, item, true)
	end

	state.universe = activeUniv
	state.selectedIndices = {}
	for _, item in ipairs(newlyAdded) do
		if item.Index <= #(state.patchedByUniv[state.universe] or {}) then
			state.selectedIndices[item.Index] = true
		end
	end
	if #newlyAdded > 0 then
		state.activeBoxIndex = newlyAdded[#newlyAdded].Index
	end
end

local function getTargetFixtures(): ({ PatchedItem }, boolean)
	local list = state.patchedByUniv[state.universe] or {}
	local targets: { PatchedItem } = {}
	local explicitSelected = false

	for idx, isSel in pairs(state.selectedIndices) do
		if isSel and list[idx] then
			explicitSelected = true
			table.insert(targets, list[idx])
		end
	end

	if not explicitSelected then
		for _, item in ipairs(list) do
			table.insert(targets, item)
		end
	end

	return targets, explicitSelected
end

local function getDimmerChannel(item: PatchedItem): number?
	local off = item.Profile.Dimmer
	if type(off) == "number" then
		local ch = item.Address + off
		if ch >= 1 and ch <= MAX_CHANNELS then
			return ch
		end
	end
	return nil
end

local function summarizeTargetsAndDimmers(targets: { PatchedItem }, explicitSelected: boolean): string
	local total = #targets
	if total == 0 then
		return "Target: 0 device • Dim: -"
	end

	local scopeLabel = explicitSelected and "Sel" or "All"
	local typeOrder: { string } = {}
	local typeCounts: { [string]: number } = {}
	local dimChList: { string } = {}

	for _, item in ipairs(targets) do
		if not typeCounts[item.Type] then
			typeCounts[item.Type] = 0
			table.insert(typeOrder, item.Type)
		end
		typeCounts[item.Type] += 1

		local dimCh = getDimmerChannel(item)
		if dimCh then
			table.insert(dimChList, "#" .. tostring(item.Index) .. ":Ch" .. tostring(dimCh))
		else
			table.insert(dimChList, "#" .. tostring(item.Index) .. ":NoDim")
		end
	end

	local devSummaryParts: { string } = {}
	for _, devName in ipairs(typeOrder) do
		table.insert(devSummaryParts, tostring(typeCounts[devName]) .. "x " .. getShortTag(devName))
	end

	return string.format(
		"%s(%d): %s | Dim [%s]",
		scopeLabel,
		total,
		table.concat(devSummaryParts, "+"),
		table.concat(dimChList, ",")
	)
end

local chaseToggleBtn: TextButton
local chaseModeBtn: TextButton
local chaseSpeedLabel: TextLabel
local chaseStatusLabel: TextLabel

local shapeToggleBtn: TextButton
local shapeTypeBtn: TextButton
local shapeDirBtn: TextButton
local shapeSizeLabel: TextLabel
local shapeSpeedLabel: TextLabel
local shapeSpreadLabel: TextLabel

local function bumpChaseSession(): number
	state.chaseSession += 1
	return state.chaseSession
end

local function zeroChaseDimmers(univ: number, targets: { PatchedItem }, mySession: number)
	for pass = 1, 2 do
		if state.chaseSession ~= mySession then
			return
		end
		for _, item in ipairs(targets) do
			if state.chaseSession ~= mySession then
				return
			end
			local dimCh = getDimmerChannel(item)
			if dimCh then
				sendChannelValue(univ, dimCh, 0, true)
			end
		end
		if pass == 1 then
			task.wait(0.02)
		end
	end
end

local function stopDimmerChase(zeroTargets: boolean?)
	local mySession = bumpChaseSession()
	state.chaseRunning = false
	if state.chaseThread then
		pcall(task.cancel, state.chaseThread)
		state.chaseThread = nil
	end
	if chaseToggleBtn then
		chaseToggleBtn.Text = "CHASE"
		chaseToggleBtn.BackgroundColor3 = Color3.fromRGB(42, 95, 65)
	end
	if zeroTargets then
		local univ = state.universe
		local targets = getTargetFixtures()
		state.chaseThread = task.spawn(function()
			zeroChaseDimmers(univ, targets, mySession)
		end)
	end
	if chaseStatusLabel then
		local targets, explicitSel = getTargetFixtures()
		local mode = CHASE_MODES[state.chaseModeIdx] or "Chase"
		chaseStatusLabel.Text = mode .. " OFF • " .. summarizeTargetsAndDimmers(targets, explicitSel)
	end
end

local function getActiveIndicesForStep(n: number, step: number, mode: string): ({ [number]: boolean }, string)
	local activeSet: { [number]: boolean } = {}
	if n <= 0 then
		return activeSet, "Kosong"
	end

	if mode == "Conv" then
		local pairsCount = math.ceil(n / 2)
		local p = ((step - 1) % pairsCount) + 1
		local leftIdx = p
		local rightIdx = n - p + 1
		activeSet[leftIdx] = true
		activeSet[rightIdx] = true
		if leftIdx == rightIdx then
			return activeSet, "Mid#" .. tostring(leftIdx)
		end
		return activeSet, "#" .. tostring(leftIdx) .. "&" .. tostring(rightIdx) .. "->Mid"
	elseif mode == "Counter" then
		local pairsCount = math.ceil(n / 2)
		if pairsCount == 1 then
			activeSet[1] = true
			return activeSet, "#1"
		end
		local period = (pairsCount * 2) - 2
		local pos = (step - 1) % period
		local p = (pos < pairsCount) and (pos + 1) or ((period - pos) + 1)
		local leftIdx = p
		local rightIdx = n - p + 1
		activeSet[leftIdx] = true
		activeSet[rightIdx] = true
		if leftIdx == rightIdx then
			return activeSet, "Mid#" .. tostring(leftIdx)
		end
		return activeSet, "#" .. tostring(leftIdx) .. "&" .. tostring(rightIdx)
	else
		local idx = ((step - 1) % n) + 1
		activeSet[idx] = true
		return activeSet, "#" .. tostring(idx)
	end
end

local function startDimmerChase()
	local mySession = bumpChaseSession()
	if state.chaseThread then
		pcall(task.cancel, state.chaseThread)
		state.chaseThread = nil
	end
	state.chaseRunning = true
	if chaseToggleBtn then
		chaseToggleBtn.Text = "STOP"
		chaseToggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 50)
	end

	state.chaseThread = task.spawn(function()
		local step = 1
		while state.chaseRunning and (state.chaseSession == mySession) do
			local univ = state.universe
			local targets, explicitSel = getTargetFixtures()
			local dimmerTargets: { { item: PatchedItem, ch: number } } = {}

			for _, item in ipairs(targets) do
				local dimCh = getDimmerChannel(item)
				if dimCh then
					table.insert(dimmerTargets, { item = item, ch = dimCh })
				end
			end

			local n = #dimmerTargets
			local mode = CHASE_MODES[state.chaseModeIdx] or "Chase"
			if n > 0 then
				local activeSet, labelHit = getActiveIndicesForStep(n, step, mode)
				for i, entry in ipairs(dimmerTargets) do
					if not state.chaseRunning or (state.chaseSession ~= mySession) then
						return
					end
					sendChannelValue(univ, entry.ch, activeSet[i] and state.chasePeakDimmer or 0, true)
				end
				step += 1
				if chaseStatusLabel then
					chaseStatusLabel.Text = string.format(
						"%s %s (%s/%d) • %.2fs",
						mode,
						labelHit,
						explicitSel and "Sel" or "All",
						n,
						state.chaseStepDelay
					)
				end
			elseif chaseStatusLabel then
				chaseStatusLabel.Text = "Chase: Tidak ada Dimmer di target"
			end

			local elapsed = 0
			local targetDelay = math.max(0.02, state.chaseStepDelay)
			while elapsed < targetDelay do
				if not state.chaseRunning or (state.chaseSession ~= mySession) then
					return
				end
				local dt = math.min(0.02, targetDelay - elapsed)
				task.wait(dt)
				elapsed += dt
			end
		end
	end)
end

--// Per-Fixture Shape Generator Math & Loop (Bebas Timpa Channel/Fixture Mana Saja & Balik Pas OFF)
local function evaluateShapeOffsets(shapeName: string, theta: number, sizeVal: number): (number, number)
	local halfAmpRatio = (sizeVal * 0.5) / MAX_VALUE
	local panDelta = 0
	local tiltDelta = 0

	if shapeName == "Circle" then
		panDelta = math.cos(theta) * halfAmpRatio
		tiltDelta = math.sin(theta) * halfAmpRatio
	elseif shapeName == "Figure8" then
		panDelta = math.sin(theta) * halfAmpRatio
		tiltDelta = math.sin(theta * 2) * (halfAmpRatio * 0.75)
	elseif shapeName == "Wave" then
		panDelta = math.sin(theta) * halfAmpRatio
		tiltDelta = math.cos(theta * 0.5) * (halfAmpRatio * 0.35)
	else -- "Sweep"
		panDelta = math.sin(theta) * halfAmpRatio
		tiltDelta = 0
	end

	return panDelta, tiltDelta
end

local function write16BitParam(univ: number, item: PatchedItem, coarseKey: string, fineKey: string, ratio: number, bypassThrottle: boolean?)
	local clamped = math.clamp(ratio, 0, 1)
	local scaled = clamped * MAX_VALUE
	local coarseVal = math.clamp(math.floor(scaled), MIN_VALUE, MAX_VALUE)
	local fineVal = math.clamp(math.floor((scaled - coarseVal) * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)

	local coarseOff = item.Profile[coarseKey]
	if type(coarseOff) == "number" then
		sendChannelValue(univ, item.Address + coarseOff, coarseVal, bypassThrottle)
	end

	local fineOff = item.Profile[fineKey]
	if type(fineOff) == "number" then
		sendChannelValue(univ, item.Address + fineOff, fineVal, bypassThrottle)
	end
end

local function restoreSingleFixtureShapeBase(univ: number, item: PatchedItem, slot: FixtureShapeSlot?)
	local basePan = math.clamp((slot and slot.basePan) or state.paramRatios.Pan or DEFAULT_BASE_PAN_RATIO, 0, 1)
	local baseTilt = math.clamp((slot and slot.baseTilt) or state.paramRatios.Tilt or DEFAULT_BASE_TILT_RATIO, 0, 1)

	if type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number" then
		write16BitParam(univ, item, "Pan", "PanFine", basePan, true)
	end
	if type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number" then
		write16BitParam(univ, item, "Tilt", "TiltFine", baseTilt, true)
	end
end

local function writeSlotFrameForFixture(univ: number, item: PatchedItem, slot: FixtureShapeSlot, bypassThrottle: boolean?)
	local hasPan = type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number"
	local hasTilt = type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number"
	if not (hasPan or hasTilt) then
		return
	end

	local dirSign = slot.reverse and -1 or 1
	local spreadRad = math.rad(slot.spread) * dirSign
	local fixtureTheta = slot.phase + ((item.Index - 1) * spreadRad)
	local dPan, dTilt = evaluateShapeOffsets(slot.shapeName, fixtureTheta, slot.size)

	if hasPan then
		write16BitParam(univ, item, "Pan", "PanFine", slot.basePan + dPan, bypassThrottle)
	end
	if hasTilt then
		write16BitParam(univ, item, "Tilt", "TiltFine", slot.baseTilt + dTilt, bypassThrottle)
	end
end

local function areTargetsRunningShape(univ: number, targets: { PatchedItem }): boolean
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	if #targets == 0 then
		return false
	end
	for _, item in ipairs(targets) do
		local s = slots[item.Index]
		if not (s and s.running) then
			return false
		end
	end
	return true
end

local function refreshShapeUI()
	local shapeName = SHAPE_TYPES[state.shapeTypeIdx] or "Circle"
	local targets = getTargetFixtures()
	local anyRunning = false
	local allRunning = (#targets > 0)
	local slots = state.shapeSlotsByUniv[state.universe] or {}

	for _, item in ipairs(targets) do
		local s = slots[item.Index]
		if s and s.running then
			anyRunning = true
		else
			allRunning = false
		end
	end

	if shapeToggleBtn then
		if allRunning then
			shapeToggleBtn.Text = "ON • STOP"
			shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 50)
		elseif anyRunning then
			shapeToggleBtn.Text = "+ TIMPA"
			shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(62, 118, 178)
		else
			shapeToggleBtn.Text = "OFF • SHAPE"
			shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(52, 84, 148)
		end
	end
	if shapeTypeBtn then
		shapeTypeBtn.Text = shapeName
	end
	if shapeDirBtn then
		shapeDirBtn.Text = state.shapeReverse and "REV ◀" or "FWD ▶"
		shapeDirBtn.BackgroundColor3 = state.shapeReverse and Color3.fromRGB(110, 56, 36) or Color3.fromRGB(34, 62, 52)
	end
	if shapeSizeLabel then
		shapeSizeLabel.Text = "Size:" .. tostring(state.shapeSize)
	end
	if shapeSpeedLabel then
		shapeSpeedLabel.Text = string.format("%.2fx", state.shapeSpeed)
	end
	if shapeSpreadLabel then
		shapeSpreadLabel.Text = "Spr:" .. tostring(state.shapeSpread) .. "°"
	end
end

local function applyOrToggleTargetsShape(forceTurnOff: boolean?, restoreOnStop: boolean?)
	local univ = state.universe
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	local targets = getTargetFixtures()
	local shapeName = SHAPE_TYPES[state.shapeTypeIdx] or "Circle"

	if forceTurnOff then
		for _, item in ipairs(targets) do
			local existing = slots[item.Index]
			if existing and existing.running then
				existing.running = false
				if restoreOnStop ~= false then
					restoreSingleFixtureShapeBase(univ, item, existing)
				end
			end
		end
		refreshShapeUI()
		return
	end

	if areTargetsRunningShape(univ, targets) then
		for _, item in ipairs(targets) do
			local existing = slots[item.Index]
			if existing then
				existing.running = false
				if restoreOnStop ~= false then
					restoreSingleFixtureShapeBase(univ, item, existing)
				end
			end
		end
		refreshShapeUI()
		return
	end

	for _, item in ipairs(targets) do
		local prev = slots[item.Index]
		local keepBasePan = (prev and prev.running) and prev.basePan or (state.paramRatios.Pan or DEFAULT_BASE_PAN_RATIO)
		local keepBaseTilt = (prev and prev.running) and prev.baseTilt or (state.paramRatios.Tilt or DEFAULT_BASE_TILT_RATIO)

		local newSlot: FixtureShapeSlot = {
			running = true,
			shapeName = shapeName,
			reverse = state.shapeReverse,
			size = state.shapeSize,
			speed = state.shapeSpeed,
			spread = state.shapeSpread,
			phase = 0,
			basePan = keepBasePan,
			baseTilt = keepBaseTilt,
		}
		slots[item.Index] = newSlot
		writeSlotFrameForFixture(univ, item, newSlot, true)
	end

	refreshShapeUI()
end

local function stopAllShapesInUniverse(univ: number, restoreOnStop: boolean?)
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	local list = state.patchedByUniv[univ] or {}
	for _, item in ipairs(list) do
		local s = slots[item.Index]
		if s and s.running then
			s.running = false
			if restoreOnStop ~= false then
				restoreSingleFixtureShapeBase(univ, item, s)
			end
		end
	end
	refreshShapeUI()
end

local function stepShapeFrame(dt: number)
	state.shapeAccum += dt
	if state.shapeAccum < 0.03 then
		return
	end
	local stepDt = state.shapeAccum
	state.shapeAccum = 0

	for univ, list in pairs(state.patchedByUniv) do
		local slots = state.shapeSlotsByUniv[univ]
		if slots then
			for _, item in ipairs(list) do
				local slot = slots[item.Index]
				if slot and slot.running then
					local dirSign = slot.reverse and -1 or 1
					slot.phase += stepDt * slot.speed * math.pi * 2 * dirSign
					if math.abs(slot.phase) > math.pi * 1000 then
						slot.phase %= (math.pi * 2)
					end
					writeSlotFrameForFixture(univ, item, slot, true)
				end
			end
		end
	end
end

RunService.Heartbeat:Connect(stepShapeFrame)

--// UI Construction (380x400)
local WIN_W = 380
local WIN_H = 400
local BODY_W = WIN_W - 16 -- 364
local BODY_H = WIN_H - 74 -- 326

local existingGui = parentGui:FindFirstChild("DMXController380x400")
if existingGui then
	existingGui:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "DMXController380x400"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 50
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = parentGui

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.fromOffset(WIN_W, WIN_H)
mainFrame.Position = UDim2.new(0.5, -WIN_W / 2, 0.5, -WIN_H / 2)
mainFrame.BackgroundColor3 = Color3.fromRGB(16, 19, 26)
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.ZIndex = 1
mainFrame.Parent = screenGui
Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(45, 55, 75)
mainStroke.Thickness = 1
mainStroke.Parent = mainFrame

local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 36)
header.BackgroundColor3 = Color3.fromRGB(23, 28, 38)
header.BorderSizePixel = 0
header.Active = true
header.ZIndex = 2
header.Parent = mainFrame
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(0, 124, 1, 0)
titleLabel.Position = UDim2.fromOffset(10, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Active = false
titleLabel.ZIndex = 3
titleLabel.Text = "DMX 512 • 380x400"
titleLabel.TextColor3 = Color3.fromRGB(235, 240, 250)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 11
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local addrBadge = Instance.new("TextLabel")
addrBadge.Name = "AddrBadge"
addrBadge.Size = UDim2.new(0, 180, 1, 0)
addrBadge.Position = UDim2.fromOffset(136, 0)
addrBadge.BackgroundTransparency = 1
addrBadge.Active = false
addrBadge.ZIndex = 3
addrBadge.Text = "U1 • Kosong"
addrBadge.TextColor3 = Color3.fromRGB(120, 200, 255)
addrBadge.Font = Enum.Font.GothamMedium
addrBadge.TextSize = 10
addrBadge.TextTruncate = Enum.TextTruncate.AtEnd
addrBadge.TextXAlignment = Enum.TextXAlignment.Right
addrBadge.Parent = header

local minBtn = Instance.new("TextButton")
minBtn.Name = "MinimizeBtn"
minBtn.Size = UDim2.fromOffset(24, 24)
minBtn.Position = UDim2.new(1, -58, 0.5, -12)
minBtn.BackgroundColor3 = Color3.fromRGB(40, 48, 64)
minBtn.Text = "-"
minBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
minBtn.BorderSizePixel = 0
minBtn.Active = true
minBtn.ZIndex = 4
minBtn.Parent = header
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 5)

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseBtn"
closeBtn.Size = UDim2.fromOffset(24, 24)
closeBtn.Position = UDim2.new(1, -30, 0.5, -12)
closeBtn.BackgroundColor3 = Color3.fromRGB(145, 38, 48)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 11
closeBtn.BorderSizePixel = 0
closeBtn.Active = true
closeBtn.ZIndex = 4
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, 28)
tabBar.Position = UDim2.fromOffset(8, 40)
tabBar.BackgroundColor3 = Color3.fromRGB(22, 26, 35)
tabBar.BorderSizePixel = 0
tabBar.Active = true
tabBar.ZIndex = 2
tabBar.Parent = mainFrame
Instance.new("UICorner", tabBar).CornerRadius = UDim.new(0, 6)

local function makeTabBtn(text: string, xOffset: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.5, -4, 1, -4)
	btn.Position = UDim2.fromOffset(xOffset, 2)
	btn.BackgroundColor3 = Color3.fromRGB(35, 42, 56)
	btn.Text = text
	btn.TextColor3 = Color3.fromRGB(240, 245, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.BorderSizePixel = 0
	btn.Active = true
	btn.ZIndex = 3
	btn.Parent = tabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
	return btn
end

local tabPrefBtn = makeTabBtn("Preferensi", 2)
local tabReel2Btn = makeTabBtn("Reel 2", BODY_W / 2 + 2)

local pagesViewport = Instance.new("Frame")
pagesViewport.Size = UDim2.new(1, -16, 0, BODY_H)
pagesViewport.Position = UDim2.fromOffset(8, 72)
pagesViewport.BackgroundTransparency = 1
pagesViewport.Active = false
pagesViewport.ClipsDescendants = true
pagesViewport.ZIndex = 2
pagesViewport.Parent = mainFrame

local pagesTrack = Instance.new("Frame")
pagesTrack.Size = UDim2.new(2, 0, 1, 0)
pagesTrack.Position = UDim2.fromScale(0, 0)
pagesTrack.BackgroundTransparency = 1
pagesTrack.Active = false
pagesTrack.ZIndex = 2
pagesTrack.Parent = pagesViewport

local pagePref = Instance.new("Frame")
pagePref.Size = UDim2.new(0.5, 0, 1, 0)
pagePref.Position = UDim2.fromScale(0, 0)
pagePref.BackgroundTransparency = 1
pagePref.Active = false
pagePref.ZIndex = 2
pagePref.Parent = pagesTrack

local pageReel2 = Instance.new("Frame")
pageReel2.Size = UDim2.new(0.5, 0, 1, 0)
pageReel2.Position = UDim2.fromScale(0.5, 0)
pageReel2.BackgroundTransparency = 1
pageReel2.Active = false
pageReel2.ZIndex = 2
pageReel2.Parent = pagesTrack

local prefScrollFrame = Instance.new("ScrollingFrame")
prefScrollFrame.Name = "PrefScroll"
prefScrollFrame.Size = UDim2.new(1, 0, 1, 0)
prefScrollFrame.Position = UDim2.fromOffset(0, 0)
prefScrollFrame.BackgroundTransparency = 1
prefScrollFrame.BorderSizePixel = 0
prefScrollFrame.ScrollBarThickness = 4
prefScrollFrame.ScrollingEnabled = true
prefScrollFrame.Active = true
prefScrollFrame.ZIndex = 2
prefScrollFrame.CanvasSize = UDim2.fromOffset(0, 446)
prefScrollFrame.Parent = pagePref

local prefContent = Instance.new("Frame")
prefContent.Name = "PrefContent"
prefContent.Size = UDim2.fromOffset(BODY_W - 6, 440)
prefContent.Position = UDim2.fromOffset(0, 0)
prefContent.BackgroundTransparency = 1
prefContent.Active = false
prefContent.ZIndex = 2
prefContent.Parent = prefScrollFrame

local reel2ScrollFrame = Instance.new("ScrollingFrame")
reel2ScrollFrame.Name = "Reel2Scroll"
reel2ScrollFrame.Size = UDim2.new(1, 0, 1, 0)
reel2ScrollFrame.Position = UDim2.fromOffset(0, 0)
reel2ScrollFrame.BackgroundTransparency = 1
reel2ScrollFrame.BorderSizePixel = 0
reel2ScrollFrame.ScrollBarThickness = 4
reel2ScrollFrame.ScrollingEnabled = true
reel2ScrollFrame.Active = true
reel2ScrollFrame.ZIndex = 2
reel2ScrollFrame.CanvasSize = UDim2.fromOffset(0, 326)
reel2ScrollFrame.Parent = pageReel2

local function makeActionBtn(parent: Instance, size: UDim2, pos: UDim2, bg: Color3, txt: string, fg: Color3, fontSize: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bg
	btn.Text = txt
	btn.TextColor3 = fg
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = fontSize
	btn.BorderSizePixel = 0
	btn.Active = true
	btn.ZIndex = 4
	btn.Parent = parent
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
	return btn
end

local function makeInfoBox(parent: Instance, size: UDim2, pos: UDim2, txt: string, fg: Color3, fontSize: number): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundColor3 = Color3.fromRGB(24, 29, 39)
	lbl.Active = false
	lbl.ZIndex = 3
	lbl.Text = txt
	lbl.TextColor3 = fg
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = fontSize
	lbl.BorderSizePixel = 0
	lbl.Parent = parent
	Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 5)
	return lbl
end

local currentPageIndex = 0

local function snapToPage(idx: number)
	currentPageIndex = math.clamp(idx, 0, 1)
	local targetPos = UDim2.fromScale(-currentPageIndex, 0)
	TweenService:Create(pagesTrack, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = targetPos,
	}):Play()

	if currentPageIndex == 0 then
		tabPrefBtn.BackgroundColor3 = Color3.fromRGB(48, 92, 165)
		tabReel2Btn.BackgroundColor3 = Color3.fromRGB(30, 35, 46)
	else
		tabPrefBtn.BackgroundColor3 = Color3.fromRGB(30, 35, 46)
		tabReel2Btn.BackgroundColor3 = Color3.fromRGB(48, 92, 165)
	end
end

tabPrefBtn.MouseButton1Click:Connect(function() snapToPage(0) end)
tabReel2Btn.MouseButton1Click:Connect(function() snapToPage(1) end)

local isMinimized = false
minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	tabBar.Visible = not isMinimized
	pagesViewport.Visible = not isMinimized
	mainFrame.Size = isMinimized and UDim2.fromOffset(WIN_W, 36) or UDim2.fromOffset(WIN_W, WIN_H)
	minBtn.Text = isMinimized and "+" or "-"
end)

closeBtn.MouseButton1Click:Connect(function()
	stopAllShapesInUniverse(1, false)
	stopAllShapesInUniverse(2, false)
	stopDimmerChase(false)
	screenGui:Destroy()
end)

--// Shared Drag/Slide State (Anti Bentrok Geser Window vs Fader)
local draggingWindow = false
local slidingFader = false
local windowDragInput: InputObject? = nil
local faderSlideInput: InputObject? = nil
local dragStart = Vector2.zero
local startPos = UDim2.new()

do
	header.InputBegan:Connect(function(input)
		if slidingFader then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingWindow = true
			windowDragInput = input
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = mainFrame.Position
		end
	end)

	header.InputEnded:Connect(function(input)
		if input == windowDragInput then
			draggingWindow = false
			windowDragInput = nil
		end
	end)
end

--// PAGE 1: PREFERENSI (Full Scrollable Content)
local devPrevBtn = makeActionBtn(prefContent, UDim2.fromOffset(24, 24), UDim2.fromOffset(0, 0), Color3.fromRGB(32, 38, 50), "<", Color3.fromRGB(220, 230, 245), 12)
local devTypeLabel = makeActionBtn(prefContent, UDim2.fromOffset(142, 24), UDim2.fromOffset(27, 0), Color3.fromRGB(26, 31, 41), AVAILABLE_DEVICE_TYPES[state.addDeviceIdx], Color3.fromRGB(240, 245, 255), 10)
devTypeLabel.TextTruncate = Enum.TextTruncate.AtEnd

local devNextBtn = makeActionBtn(prefContent, UDim2.fromOffset(24, 24), UDim2.fromOffset(172, 0), Color3.fromRGB(32, 38, 50), ">", Color3.fromRGB(220, 230, 245), 12)
local cntMinusBtn = makeActionBtn(prefContent, UDim2.fromOffset(20, 24), UDim2.fromOffset(199, 0), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(235, 242, 255), 12)

local cntLabel = makeInfoBox(prefContent, UDim2.fromOffset(22, 24), UDim2.fromOffset(219, 0), "1", Color3.fromRGB(130, 220, 255), 11)

local cntPlusBtn = makeActionBtn(prefContent, UDim2.fromOffset(20, 24), UDim2.fromOffset(241, 0), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(235, 242, 255), 12)
local addFixtureBtn = makeActionBtn(prefContent, UDim2.fromOffset(60, 24), UDim2.fromOffset(264, 0), Color3.fromRGB(42, 130, 88), "+ Patch", Color3.fromRGB(255, 255, 255), 10)
local univBtn = makeActionBtn(prefContent, UDim2.fromOffset(31, 24), UDim2.fromOffset(327, 0), Color3.fromRGB(45, 54, 72), "U1", Color3.fromRGB(150, 215, 255), 10)

local patchSummaryLabel = Instance.new("TextLabel")
patchSummaryLabel.Size = UDim2.new(1, 0, 0, 18)
patchSummaryLabel.Position = UDim2.fromOffset(0, 27)
patchSummaryLabel.BackgroundTransparency = 1
patchSummaryLabel.Active = false
patchSummaryLabel.ZIndex = 3
patchSummaryLabel.Text = "Auto Addr: U1 Ch 1-16 (Span 16 x1)"
patchSummaryLabel.TextColor3 = Color3.fromRGB(165, 210, 255)
patchSummaryLabel.Font = Enum.Font.GothamMedium
patchSummaryLabel.TextSize = 10
patchSummaryLabel.TextTruncate = Enum.TextTruncate.AtEnd
patchSummaryLabel.TextXAlignment = Enum.TextXAlignment.Left
patchSummaryLabel.Parent = prefContent

local gridFrame = Instance.new("ScrollingFrame")
gridFrame.Size = UDim2.new(1, 0, 0, 96)
gridFrame.Position = UDim2.fromOffset(0, 48)
gridFrame.BackgroundColor3 = Color3.fromRGB(20, 24, 33)
gridFrame.BorderSizePixel = 0
gridFrame.ScrollBarThickness = 3
gridFrame.ScrollingEnabled = true
gridFrame.Active = true
gridFrame.ZIndex = 3
gridFrame.CanvasSize = UDim2.fromOffset(0, 0)
gridFrame.Parent = prefContent
Instance.new("UICorner", gridFrame).CornerRadius = UDim.new(0, 6)

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.fromOffset(66, 40)
gridLayout.CellPadding = UDim2.fromOffset(4, 4)
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.Parent = gridFrame

local gridPadding = Instance.new("UIPadding")
gridPadding.PaddingTop = UDim.new(0, 4)
gridPadding.PaddingLeft = UDim.new(0, 4)
gridPadding.PaddingRight = UDim.new(0, 4)
gridPadding.PaddingBottom = UDim.new(0, 4)
gridPadding.Parent = gridFrame

gridLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	gridFrame.CanvasSize = UDim2.fromOffset(0, gridLayout.AbsoluteContentSize.Y + 8)
end)

-- Menu Channel / Parameter (y = 152)
local paramPrevBtn = makeActionBtn(prefContent, UDim2.fromOffset(38, 30), UDim2.fromOffset(0, 152), Color3.fromRGB(32, 38, 50), "◁", Color3.fromRGB(230, 238, 250), 12)
local paramPillBtn = makeActionBtn(prefContent, UDim2.fromOffset(278, 30), UDim2.fromOffset(42, 152), Color3.fromRGB(28, 34, 46), "Dimmer [Ch.8]", Color3.fromRGB(130, 215, 255), 11)
local paramNextBtn = makeActionBtn(prefContent, UDim2.fromOffset(34, 30), UDim2.fromOffset(324, 152), Color3.fromRGB(32, 38, 50), "▷", Color3.fromRGB(230, 238, 250), 12)

-- Fader Nilai Channel (y = 188)
local faderTrack = Instance.new("Frame")
faderTrack.Size = UDim2.new(1, 0, 0, 38)
faderTrack.Position = UDim2.fromOffset(0, 188)
faderTrack.BackgroundColor3 = Color3.fromRGB(25, 30, 41)
faderTrack.BorderSizePixel = 0
faderTrack.Active = false
faderTrack.ZIndex = 3
faderTrack.Parent = prefContent
Instance.new("UICorner", faderTrack).CornerRadius = UDim.new(0, 6)

local faderFill = Instance.new("Frame")
faderFill.Size = UDim2.new(0, 0, 1, 0)
faderFill.BackgroundColor3 = Color3.fromRGB(58, 125, 220)
faderFill.BorderSizePixel = 0
faderFill.Active = false
faderFill.ZIndex = 3
faderFill.Parent = faderTrack
Instance.new("UICorner", faderFill).CornerRadius = UDim.new(0, 6)

local faderValueLabel = Instance.new("TextLabel")
faderValueLabel.Size = UDim2.new(1, -12, 1, 0)
faderValueLabel.Position = UDim2.fromOffset(6, 0)
faderValueLabel.BackgroundTransparency = 1
faderValueLabel.Active = false
faderValueLabel.ZIndex = 4
faderValueLabel.Text = "0 (0%)"
faderValueLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
faderValueLabel.Font = Enum.Font.GothamBold
faderValueLabel.TextSize = 12
faderValueLabel.TextXAlignment = Enum.TextXAlignment.Right
faderValueLabel.Parent = faderTrack

local faderHitBtn = Instance.new("TextButton")
faderHitBtn.Size = UDim2.new(1, 0, 1, 0)
faderHitBtn.Position = UDim2.fromOffset(0, 0)
faderHitBtn.BackgroundTransparency = 1
faderHitBtn.Text = ""
faderHitBtn.Active = true
faderHitBtn.ZIndex = 5
faderHitBtn.Parent = faderTrack

-- Aksi Cepat (y = 232): Zero | Full | Odd | Even | All
local zeroBtn = makeActionBtn(prefContent, UDim2.fromOffset(68, 30), UDim2.fromOffset(0, 232), Color3.fromRGB(48, 34, 38), "Zero", Color3.fromRGB(255, 165, 175), 10)
local fullBtn = makeActionBtn(prefContent, UDim2.fromOffset(68, 30), UDim2.fromOffset(72, 232), Color3.fromRGB(32, 54, 46), "Full", Color3.fromRGB(150, 255, 195), 10)
local oddBtn = makeActionBtn(prefContent, UDim2.fromOffset(70, 30), UDim2.fromOffset(144, 232), Color3.fromRGB(36, 56, 78), "Odd", Color3.fromRGB(150, 220, 255), 10)
local evenBtn = makeActionBtn(prefContent, UDim2.fromOffset(70, 30), UDim2.fromOffset(218, 232), Color3.fromRGB(68, 46, 78), "Even", Color3.fromRGB(235, 185, 255), 10)
local selectAllBtn = makeActionBtn(prefContent, UDim2.fromOffset(66, 30), UDim2.fromOffset(292, 232), Color3.fromRGB(36, 44, 60), "All", Color3.fromRGB(210, 225, 248), 10)

-- Menu Chase (y = 268)
chaseToggleBtn = makeActionBtn(prefContent, UDim2.fromOffset(66, 32), UDim2.fromOffset(0, 268), Color3.fromRGB(42, 95, 65), "CHASE", Color3.fromRGB(255, 255, 255), 10)
chaseModeBtn = makeActionBtn(prefContent, UDim2.fromOffset(82, 32), UDim2.fromOffset(72, 268), Color3.fromRGB(34, 44, 62), "Chase", Color3.fromRGB(140, 220, 255), 10)
local chaseSlowBtn = makeActionBtn(prefContent, UDim2.fromOffset(30, 32), UDim2.fromOffset(160, 268), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
chaseSpeedLabel = makeInfoBox(prefContent, UDim2.fromOffset(126, 32), UDim2.fromOffset(196, 268), "0.12s (8.3Hz)", Color3.fromRGB(135, 220, 255), 10)
local chaseFastBtn = makeActionBtn(prefContent, UDim2.fromOffset(30, 32), UDim2.fromOffset(328, 268), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

-- Shape Baris 1 (y = 306): ON/OFF/TIMPA Shape | Tipe | FWD/REV
shapeToggleBtn = makeActionBtn(prefContent, UDim2.fromOffset(84, 32), UDim2.fromOffset(0, 306), Color3.fromRGB(52, 84, 148), "OFF • SHAPE", Color3.fromRGB(255, 255, 255), 10)
shapeTypeBtn = makeActionBtn(prefContent, UDim2.fromOffset(136, 32), UDim2.fromOffset(88, 306), Color3.fromRGB(34, 44, 62), "Circle", Color3.fromRGB(165, 225, 255), 10)
shapeDirBtn = makeActionBtn(prefContent, UDim2.fromOffset(130, 32), UDim2.fromOffset(228, 306), Color3.fromRGB(34, 62, 52), "FWD ▶", Color3.fromRGB(185, 255, 210), 10)

-- Shape Baris 2 (y = 344): Size (- / Size:40 / +) | Speed (- / 1.00x / +)
local sizeMinusBtn = makeActionBtn(prefContent, UDim2.fromOffset(26, 32), UDim2.fromOffset(0, 344), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
shapeSizeLabel = makeInfoBox(prefContent, UDim2.fromOffset(120, 32), UDim2.fromOffset(28, 344), "Size:40", Color3.fromRGB(150, 255, 195), 10)
local sizePlusBtn = makeActionBtn(prefContent, UDim2.fromOffset(26, 32), UDim2.fromOffset(150, 344), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

local spdMinusBtn = makeActionBtn(prefContent, UDim2.fromOffset(26, 32), UDim2.fromOffset(182, 344), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
shapeSpeedLabel = makeInfoBox(prefContent, UDim2.fromOffset(120, 32), UDim2.fromOffset(210, 344), "1.00x", Color3.fromRGB(150, 225, 255), 10)
local spdPlusBtn = makeActionBtn(prefContent, UDim2.fromOffset(26, 32), UDim2.fromOffset(332, 344), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

-- Shape Baris 3 (y = 382): Spread (- / Spr:45° / +) | Blackout
local sprMinusBtn = makeActionBtn(prefContent, UDim2.fromOffset(26, 32), UDim2.fromOffset(0, 382), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
shapeSpreadLabel = makeInfoBox(prefContent, UDim2.fromOffset(120, 32), UDim2.fromOffset(28, 382), "Spr:45°", Color3.fromRGB(255, 215, 130), 10)
local sprPlusBtn = makeActionBtn(prefContent, UDim2.fromOffset(26, 32), UDim2.fromOffset(150, 382), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

local prefBlackoutBtn = makeActionBtn(prefContent, UDim2.fromOffset(176, 32), UDim2.fromOffset(182, 382), Color3.fromRGB(135, 34, 42), "Blackout", Color3.fromRGB(255, 255, 255), 10)

--// PAGE 2: REEL 2 (Full Scrollable Content)
chaseStatusLabel = Instance.new("TextLabel")
chaseStatusLabel.Size = UDim2.fromOffset(BODY_W - 6, 36)
chaseStatusLabel.Position = UDim2.fromOffset(0, 0)
chaseStatusLabel.BackgroundColor3 = Color3.fromRGB(22, 27, 36)
chaseStatusLabel.Active = false
chaseStatusLabel.ZIndex = 3
chaseStatusLabel.Text = "Chase OFF • Target: 0 device • Dim: -"
chaseStatusLabel.TextColor3 = Color3.fromRGB(165, 220, 255)
chaseStatusLabel.Font = Enum.Font.GothamMedium
chaseStatusLabel.TextSize = 10
chaseStatusLabel.TextWrapped = true
chaseStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
chaseStatusLabel.BorderSizePixel = 0
chaseStatusLabel.Parent = reel2ScrollFrame
Instance.new("UICorner", chaseStatusLabel).CornerRadius = UDim.new(0, 6)

local statusPad = Instance.new("UIPadding", chaseStatusLabel)
statusPad.PaddingLeft = UDim.new(0, 8)
statusPad.PaddingRight = UDim.new(0, 8)

local blackoutBtn = makeActionBtn(reel2ScrollFrame, UDim2.fromOffset(116, 28), UDim2.fromOffset(0, 42), Color3.fromRGB(135, 34, 42), "BLACKOUT (0)", Color3.fromRGB(255, 255, 255), 10)
local masterFullBtn = makeActionBtn(reel2ScrollFrame, UDim2.fromOffset(118, 28), UDim2.fromOffset(120, 42), Color3.fromRGB(38, 92, 168), "ALL DIM 255", Color3.fromRGB(255, 255, 255), 10)
local clearAllBtn = makeActionBtn(reel2ScrollFrame, UDim2.fromOffset(116, 28), UDim2.fromOffset(242, 42), Color3.fromRGB(76, 28, 36), "CLEAR PATCH", Color3.fromRGB(255, 180, 185), 10)

local patchDetailBox = Instance.new("TextLabel")
patchDetailBox.Size = UDim2.fromOffset(BODY_W - 6, 248)
patchDetailBox.Position = UDim2.fromOffset(0, 76)
patchDetailBox.BackgroundColor3 = Color3.fromRGB(20, 24, 33)
patchDetailBox.Active = false
patchDetailBox.ZIndex = 3
patchDetailBox.Text = "Belum ada fixture di-patch."
patchDetailBox.TextColor3 = Color3.fromRGB(190, 205, 228)
patchDetailBox.Font = Enum.Font.Code
patchDetailBox.TextSize = 11
patchDetailBox.TextWrapped = true
patchDetailBox.TextYAlignment = Enum.TextYAlignment.Top
patchDetailBox.TextXAlignment = Enum.TextXAlignment.Left
patchDetailBox.BorderSizePixel = 0
patchDetailBox.Parent = reel2ScrollFrame
Instance.new("UICorner", patchDetailBox).CornerRadius = UDim.new(0, 6)

local detailPad = Instance.new("UIPadding", patchDetailBox)
detailPad.PaddingTop = UDim.new(0, 8)
detailPad.PaddingLeft = UDim.new(0, 8)
detailPad.PaddingRight = UDim.new(0, 8)
detailPad.PaddingBottom = UDim.new(0, 8)

local function syncReel2Canvas(lineCount: number)
	local boxH = math.max(248, 28 + lineCount * 16)
	patchDetailBox.Size = UDim2.fromOffset(BODY_W - 6, boxH)
	reel2ScrollFrame.CanvasSize = UDim2.fromOffset(0, 76 + boxH + 8)
end

local function getActiveParamsForSelection(): { string }
	local list = state.patchedByUniv[state.universe] or {}
	local targetItem: PatchedItem? = nil
	if state.activeBoxIndex and list[state.activeBoxIndex] then
		targetItem = list[state.activeBoxIndex]
	else
		for idx, isSel in pairs(state.selectedIndices) do
			if isSel and list[idx] then
				targetItem = list[idx]
				break
			end
		end
	end

	if targetItem then
		return getParamListForDevice(targetItem.Type)
	end
	return { "Dimmer", "Shutter", "Red", "Green", "Blue", "White", "Effect", "Effect2", "Speed" }
end

local function formatParamDisplayText(paramName: string): string
	local meta = PARAM_META[paramName] or { label = paramName, kind = "dmx" }
	local list = state.patchedByUniv[state.universe] or {}
	local targetItem: PatchedItem? = nil
	if state.activeBoxIndex and list[state.activeBoxIndex] then
		targetItem = list[state.activeBoxIndex]
	end

	if targetItem then
		local offset = targetItem.Profile[paramName]
		if type(offset) == "number" then
			local ch = targetItem.Address + offset
			return meta.label .. " [Ch." .. tostring(ch) .. "]"
		end
	end
	return meta.label
end

local function formatRatioText(paramName: string, ratio: number): string
	local r = math.clamp(ratio, 0, 1)
	local dmxVal = math.clamp(math.floor(r * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
	local meta = PARAM_META[paramName] or { label = paramName, kind = "dmx" }

	if meta.kind == "pan" then
		local deg = math.floor(r * PAN_MAX_DEG + 0.5)
		return tostring(dmxVal) .. " (" .. tostring(deg) .. "°)"
	elseif meta.kind == "tilt" then
		local deg = math.floor(r * TILT_MAX_DEG + 0.5)
		return tostring(dmxVal) .. " (" .. tostring(deg) .. "°)"
	elseif meta.kind == "percent" then
		local pct = math.floor(r * 100 + 0.5)
		return tostring(dmxVal) .. " (" .. tostring(pct) .. "%)"
	end
	return tostring(dmxVal)
end

local function syncParamAndFader()
	local params = getActiveParamsForSelection()
	local found = false
	for _, p in ipairs(params) do
		if p == state.activeParam then
			found = true
			break
		end
	end
	if not found and #params > 0 then
		state.activeParam = params[1]
	end

	paramPillBtn.Text = formatParamDisplayText(state.activeParam)

	local ratio = math.clamp(state.paramRatios[state.activeParam] or 0, 0, 1)
	faderFill.Size = UDim2.new(ratio, 0, 1, 0)
	faderValueLabel.Text = formatRatioText(state.activeParam, ratio)
end

local function applyRatioToTargets(paramName: string, ratio: number)
	local r = math.clamp(ratio, 0, 1)
	state.paramRatios[paramName] = r

	local scaled = r * MAX_VALUE
	local coarseVal = math.clamp(math.floor(scaled), MIN_VALUE, MAX_VALUE)
	local fineVal = math.clamp(math.floor((scaled - coarseVal) * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)

	local slots = state.shapeSlotsByUniv[state.universe]
	local targets = getTargetFixtures()
	for _, item in ipairs(targets) do
		local slot = slots and slots[item.Index]
		if slot and slot.running then
			if paramName == "Pan" then
				slot.basePan = r
			elseif paramName == "Tilt" then
				slot.baseTilt = r
			end
		end

		local offset = item.Profile[paramName]
		if type(offset) == "number" then
			sendChannelValue(state.universe, item.Address + offset, coarseVal, true)
		end

		if paramName == "Pan" and type(item.Profile.PanFine) == "number" then
			state.paramRatios.PanFine = fineVal / MAX_VALUE
			sendChannelValue(state.universe, item.Address + item.Profile.PanFine, fineVal, true)
		elseif paramName == "Tilt" and type(item.Profile.TiltFine) == "number" then
			state.paramRatios.TiltFine = fineVal / MAX_VALUE
			sendChannelValue(state.universe, item.Address + item.Profile.TiltFine, fineVal, true)
		end
	end

	if paramName == state.activeParam then
		faderFill.Size = UDim2.new(r, 0, 1, 0)
		faderValueLabel.Text = formatRatioText(paramName, r)
	end
end

local function refreshChaseUI()
	local mode = CHASE_MODES[state.chaseModeIdx] or "Chase"
	local hz = 1 / math.max(0.02, state.chaseStepDelay)
	chaseModeBtn.Text = mode
	chaseSpeedLabel.Text = string.format("%.2fs (%.1fHz)", state.chaseStepDelay, hz)
	if not state.chaseRunning then
		local targets, explicitSel = getTargetFixtures()
		chaseStatusLabel.Text = mode .. " OFF • " .. summarizeTargetsAndDimmers(targets, explicitSel)
	end
end

local function refreshGridAndLabels()
	local currentDev = AVAILABLE_DEVICE_TYPES[state.addDeviceIdx]
	univBtn.Text = "U" .. tostring(state.universe)
	devTypeLabel.Text = currentDev
	cntLabel.Text = tostring(state.addCount)
	addFixtureBtn.Text = (state.addCount > 1) and ("+ Patch x" .. tostring(state.addCount)) or "+ Patch"
	patchSummaryLabel.Text = getAutoPatchPreview(currentDev, state.addCount)

	for _, child in ipairs(gridFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	local list = state.patchedByUniv[state.universe] or {}
	local slots = state.shapeSlotsByUniv[state.universe] or {}
	local badgeParts: { string } = {}
	local detailLines: { string } = {}

	for idx, item in ipairs(list) do
		local tag = getShortTag(item.Type)
		local isSel = state.selectedIndices[idx] == true
		local sSlot = slots[idx]
		local shTag = (sSlot and sSlot.running) and (" [" .. (sSlot.reverse and "R" or "F") .. "]") or ""

		local box = makeActionBtn(
			gridFrame,
			UDim2.fromOffset(66, 40),
			UDim2.fromOffset(0, 0),
			isSel and Color3.fromRGB(52, 118, 212) or Color3.fromRGB(30, 36, 48),
			"#" .. tostring(idx) .. " " .. tag .. shTag .. "\n@" .. tostring(item.Address),
			Color3.fromRGB(245, 248, 255),
			10
		)
		box.LayoutOrder = idx

		local stroke = Instance.new("UIStroke")
		stroke.Color = (state.activeBoxIndex == idx) and Color3.fromRGB(140, 225, 255) or ((sSlot and sSlot.running) and Color3.fromRGB(95, 195, 145) or Color3.fromRGB(55, 65, 85))
		stroke.Thickness = (state.activeBoxIndex == idx) and 1.5 or 1
		stroke.Parent = box

		box.MouseButton1Click:Connect(function()
			state.activeBoxIndex = idx
			if state.selectedIndices[idx] then
				state.selectedIndices[idx] = nil
			else
				state.selectedIndices[idx] = true
			end
			refreshGridAndLabels()
		end)

		table.insert(badgeParts, "#" .. tostring(idx) .. "(" .. tag .. "@" .. tostring(item.Address) .. ")")
		local dimCh = getDimmerChannel(item)
		local dimText = dimCh and ("DimCh:" .. tostring(dimCh)) or "NoDim"
		local selMark = isSel and "*" or " "
		local shInfo = (sSlot and sSlot.running) and (" Sh:" .. sSlot.shapeName .. (sSlot.reverse and "-REV" or "-FWD")) or ""
		table.insert(detailLines, string.format(
			"%s#%d %-18s %d-%d %s%s",
			selMark,
			idx,
			item.Type,
			item.Address,
			item.EndAddress,
			dimText,
			shInfo
		))
	end

	local targets, explicitSel = getTargetFixtures()
	if #badgeParts == 0 then
		addrBadge.Text = "U" .. tostring(state.universe) .. " • Kosong"
		patchDetailBox.Text = "Belum ada fixture di Universe " .. tostring(state.universe) .. ".\nRemote: " .. remoteSrc .. "\nAtur count (-/+) lalu klik '+ Patch'."
		syncReel2Canvas(3)
	else
		addrBadge.Text = "U" .. tostring(state.universe) .. " • " .. table.concat(badgeParts, " ")
		patchDetailBox.Text = summarizeTargetsAndDimmers(targets, explicitSel) .. "\n" .. table.concat(detailLines, "\n")
		syncReel2Canvas(#detailLines + 1)
	end

	refreshChaseUI()
	refreshShapeUI()
	syncParamAndFader()
end

local function selectByParity(wantOdd: boolean)
	local list = state.patchedByUniv[state.universe] or {}
	if #list == 0 then return end
	state.selectedIndices = {}
	local lastIdx: number? = nil
	for i = 1, #list do
		local isOdd = (i % 2 == 1)
		if isOdd == wantOdd then
			state.selectedIndices[i] = true
			lastIdx = i
		end
	end
	if lastIdx then
		state.activeBoxIndex = lastIdx
	end
	refreshGridAndLabels()
end

local function clearCurrentUniverseFixtures()
	stopAllShapesInUniverse(state.universe, false)
	stopDimmerChase(false)
	local univ = state.universe
	ensureUniverse(univ)

	local list = state.patchedByUniv[univ] or {}
	for _, item in ipairs(list) do
		for key, offset in pairs(item.Profile) do
			if key ~= "Group" and key ~= "Span" and type(offset) == "number" then
				sendChannelValue(univ, item.Address + offset, 0, true)
			end
		end
	end

	state.patchedByUniv[univ] = {}
	state.shapeSlotsByUniv[univ] = {}
	state.selectedIndices = {}
	state.activeBoxIndex = nil
	buffer.fill(state.univBuffers[univ], 0, 0, MAX_CHANNELS)
	refreshGridAndLabels()
end

local function triggerBlackout()
	stopDimmerChase(false)
	state.paramRatios.Dimmer = 0
	local list = state.patchedByUniv[state.universe] or {}
	for _, item in ipairs(list) do
		if type(item.Profile.Dimmer) == "number" then
			sendChannelValue(state.universe, item.Address + item.Profile.Dimmer, 0, true)
		end
	end
	syncParamAndFader()
end

local function triggerAllDim255()
	stopDimmerChase(false)
	state.paramRatios.Dimmer = 1
	local list = state.patchedByUniv[state.universe] or {}
	for _, item in ipairs(list) do
		if type(item.Profile.Dimmer) == "number" then
			sendChannelValue(state.universe, item.Address + item.Profile.Dimmer, MAX_VALUE, true)
		end
	end
	syncParamAndFader()
end

do
	local function updateFromX(posX: number)
		local absPos = faderTrack.AbsolutePosition.X
		local absSize = math.max(1, faderTrack.AbsoluteSize.X)
		local ratio = math.clamp((posX - absPos) / absSize, 0, 1)
		applyRatioToTargets(state.activeParam, ratio)
	end

	local function beginFaderSlide(input: InputObject)
		if draggingWindow then
			return
		end
		slidingFader = true
		faderSlideInput = input
		prefScrollFrame.ScrollingEnabled = false
		updateFromX(input.Position.X)
	end

	local function endFaderSlide()
		if slidingFader then
			slidingFader = false
			faderSlideInput = nil
			prefScrollFrame.ScrollingEnabled = true
		end
	end

	faderHitBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			beginFaderSlide(input)
		end
	end)

	faderHitBtn.InputEnded:Connect(function(input)
		if input == faderSlideInput then
			endFaderSlide()
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if input == faderSlideInput or slidingFader then
				endFaderSlide()
			end
			if input == windowDragInput or draggingWindow then
				draggingWindow = false
				windowDragInput = nil
			end
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			if slidingFader and (not faderSlideInput or input == faderSlideInput) then
				updateFromX(input.Position.X)
			elseif draggingWindow and (not windowDragInput or input == windowDragInput) then
				local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
				mainFrame.Position = UDim2.new(
					startPos.X.Scale,
					startPos.X.Offset + delta.X,
					startPos.Y.Scale,
					startPos.Y.Offset + delta.Y
				)
			end
		end
	end)
end

devPrevBtn.MouseButton1Click:Connect(function()
	state.addDeviceIdx = ((state.addDeviceIdx - 2) % #AVAILABLE_DEVICE_TYPES) + 1
	refreshGridAndLabels()
end)

devNextBtn.MouseButton1Click:Connect(function()
	state.addDeviceIdx = (state.addDeviceIdx % #AVAILABLE_DEVICE_TYPES) + 1
	refreshGridAndLabels()
end)

cntMinusBtn.MouseButton1Click:Connect(function()
	state.addCount = math.clamp(state.addCount - 1, 1, MAX_PATCH_COUNT)
	refreshGridAndLabels()
end)

cntPlusBtn.MouseButton1Click:Connect(function()
	state.addCount = math.clamp(state.addCount + 1, 1, MAX_PATCH_COUNT)
	refreshGridAndLabels()
end)

addFixtureBtn.MouseButton1Click:Connect(function()
	patchDevicesBatch(AVAILABLE_DEVICE_TYPES[state.addDeviceIdx], state.addCount)
	refreshGridAndLabels()
end)

univBtn.MouseButton1Click:Connect(function()
	stopAllShapesInUniverse(state.universe, true)
	stopDimmerChase(true)
	state.universe = (state.universe == 1) and 2 or 1
	ensureUniverse(state.universe)
	state.selectedIndices = {}
	state.activeBoxIndex = nil
	refreshGridAndLabels()
end)

local function stepParam(delta: number)
	local params = getActiveParamsForSelection()
	if #params == 0 then return end
	local idx = 1
	for i, p in ipairs(params) do
		if p == state.activeParam then
			idx = i
			break
		end
	end
	local nextIdx = ((idx - 1 + delta) % #params) + 1
	state.activeParam = params[nextIdx]
	syncParamAndFader()
end

paramPrevBtn.MouseButton1Click:Connect(function() stepParam(-1) end)
paramNextBtn.MouseButton1Click:Connect(function() stepParam(1) end)
paramPillBtn.MouseButton1Click:Connect(function() stepParam(1) end)

zeroBtn.MouseButton1Click:Connect(function() applyRatioToTargets(state.activeParam, 0) end)
fullBtn.MouseButton1Click:Connect(function() applyRatioToTargets(state.activeParam, 1) end)
oddBtn.MouseButton1Click:Connect(function() selectByParity(true) end)
evenBtn.MouseButton1Click:Connect(function() selectByParity(false) end)

selectAllBtn.MouseButton1Click:Connect(function()
	local list = state.patchedByUniv[state.universe] or {}
	if #list == 0 then return end
	local allSelected = true
	for i = 1, #list do
		if not state.selectedIndices[i] then
			allSelected = false
			break
		end
	end
	state.selectedIndices = {}
	if not allSelected then
		for i = 1, #list do
			state.selectedIndices[i] = true
		end
	end
	refreshGridAndLabels()
end)

-- Chase Controls in Preferensi
chaseToggleBtn.MouseButton1Click:Connect(function()
	if state.chaseRunning then
		stopDimmerChase(true)
	else
		startDimmerChase()
	end
end)

chaseModeBtn.MouseButton1Click:Connect(function()
	state.chaseModeIdx = (state.chaseModeIdx % #CHASE_MODES) + 1
	refreshChaseUI()
end)

chaseSlowBtn.MouseButton1Click:Connect(function()
	state.chaseStepDelay = math.clamp(state.chaseStepDelay + 0.02, 0.02, 1.0)
	refreshChaseUI()
end)

chaseFastBtn.MouseButton1Click:Connect(function()
	state.chaseStepDelay = math.clamp(state.chaseStepDelay - 0.02, 0.02, 1.0)
	refreshChaseUI()
end)

-- Shape Controls: Pasang / Timpa / OFF Per Target Pilihan
shapeToggleBtn.MouseButton1Click:Connect(function()
	applyOrToggleTargetsShape(false, true)
	refreshGridAndLabels()
end)

shapeTypeBtn.MouseButton1Click:Connect(function()
	state.shapeTypeIdx = (state.shapeTypeIdx % #SHAPE_TYPES) + 1
	refreshShapeUI()
end)

shapeDirBtn.MouseButton1Click:Connect(function()
	state.shapeReverse = not state.shapeReverse
	refreshShapeUI()
end)

sizeMinusBtn.MouseButton1Click:Connect(function()
	state.shapeSize = math.clamp(state.shapeSize - 5, 5, 255)
	refreshShapeUI()
end)

sizePlusBtn.MouseButton1Click:Connect(function()
	state.shapeSize = math.clamp(state.shapeSize + 5, 5, 255)
	refreshShapeUI()
end)

spdMinusBtn.MouseButton1Click:Connect(function()
	state.shapeSpeed = math.clamp(state.shapeSpeed - 0.25, 0.25, 4.0)
	refreshShapeUI()
end)

spdPlusBtn.MouseButton1Click:Connect(function()
	state.shapeSpeed = math.clamp(state.shapeSpeed + 0.25, 0.25, 4.0)
	refreshShapeUI()
end)

sprMinusBtn.MouseButton1Click:Connect(function()
	state.shapeSpread = math.clamp(state.shapeSpread - 15, 0, 180)
	refreshShapeUI()
end)

sprPlusBtn.MouseButton1Click:Connect(function()
	state.shapeSpread = math.clamp(state.shapeSpread + 15, 0, 180)
	refreshShapeUI()
end)

prefBlackoutBtn.MouseButton1Click:Connect(triggerBlackout)
blackoutBtn.MouseButton1Click:Connect(triggerBlackout)
masterFullBtn.MouseButton1Click:Connect(triggerAllDim255)

clearAllBtn.MouseButton1Click:Connect(function()
	clearCurrentUniverseFixtures()
end)

snapToPage(0)
refreshGridAndLabels()
