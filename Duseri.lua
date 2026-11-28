--!strict
-- DMX Controller UI (380x400) - Full Scrollable Tabs + Chase + Shape Generator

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
local SEND_THROTTLE = 0.02
local MAX_PATCH_COUNT = 32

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
	["ClaraS14"] = { "Dimmer", "Shutter", "Pan", "PanFine", "Tilt", "TiltFine", "Color", "Gobo", "Prism", "PrismRot", "Focus" },
	["Wallwasher_24X3W"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "Effect", "Effect2", "Speed" },
	["StrobeBar_192_Segment"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "Effect", "Effect2", "Speed" },
	["STROBE_1000W"] = { "Dimmer", "Effect", "Speed", "Color" },
	["Parled"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "White" },
	["Blinder"] = { "Dimmer", "Shutter", "Red", "Green", "Blue", "White" },
}

local PARAM_META: { [string]: { label: string, kind: string } } = {
	Dimmer = { label = "Dimmer", kind = "percent" },
	Shutter = { label = "Strobe", kind = "dmx" },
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
local SHAPE_AMPS = {
	{ label = "Small", ratio = 0.14 },
	{ label = "Med", ratio = 0.28 },
	{ label = "Wide", ratio = 0.44 },
}
local SHAPE_SPREADS_DEG = { 0, 45, 90 }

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
		Pan = 0.5,
		PanFine = 0,
		Tilt = 43 / 255,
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
	chaseModeIdx = 1, -- 1: Chase, 2: Conv, 3: Counter
	chaseStepDelay = 0.12,
	chasePeakDimmer = 255,
	chaseThread = nil :: thread?,
	-- Shape Generator state (Pan / Tilt)
	shapeRunning = false,
	shapeTypeIdx = 1,   -- 1: Circle, 2: Figure8, 3: Wave, 4: Sweep
	shapeSpeed = 1.25,  -- cycles/rad speed multiplier
	shapeAmpIdx = 2,    -- 1: Small, 2: Med, 3: Wide
	shapeSpreadIdx = 2, -- 1: 0°, 2: 45°, 3: 90°
	shapePhase = 0,
}

local function ensureUniverse(univ: number)
	if not state.patchedByUniv[univ] then
		state.patchedByUniv[univ] = {}
	end
	if not state.univBuffers[univ] then
		state.univBuffers[univ] = buffer.create(MAX_CHANNELS)
	end
end

ensureUniverse(1)
ensureUniverse(2)

local function rebuildAllUniverses()
	for univ, buf in pairs(state.univBuffers) do
		buffer.fill(buf, 0, 0, MAX_CHANNELS)
		local list = state.patchedByUniv[univ] or {}
		for _, item in ipairs(list) do
			local prof = item.Profile
			for key, offset in pairs(prof) do
				if key ~= "Group" and key ~= "Span" and type(offset) == "number" then
					local ch = item.Address + offset
					if ch >= 1 and ch <= MAX_CHANNELS then
						local ratio = state.paramRatios[key] or 0
						local val = math.clamp(math.floor(ratio * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
						buffer.writeu8(buf, ch - 1, val)
					end
				end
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

	rebuildAllUniverses()
end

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
local chasePeakBtn: TextButton
local chaseStatusLabel: TextLabel

local shapeToggleBtn: TextButton
local shapeTypeBtn: TextButton
local shapeSpeedLabel: TextLabel
local shapeAmpBtn: TextButton
local shapeSpreadBtn: TextButton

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

--// Shape Generator Math & Loop (Pan & Tilt)
local function evaluateShapeOffsets(shapeName: string, theta: number, ampRatio: number): (number, number)
	local panDelta = 0
	local tiltDelta = 0

	if shapeName == "Circle" then
		panDelta = math.cos(theta) * ampRatio
		tiltDelta = math.sin(theta) * (ampRatio * 0.75)
	elseif shapeName == "Figure8" then
		panDelta = math.sin(theta) * ampRatio
		tiltDelta = math.sin(theta * 2) * (ampRatio * 0.65)
	elseif shapeName == "Wave" then
		panDelta = math.sin(theta) * ampRatio
		tiltDelta = math.cos(theta * 0.5) * (ampRatio * 0.25)
	else -- "Sweep"
		panDelta = math.sin(theta) * ampRatio
		tiltDelta = 0
	end

	return panDelta, tiltDelta
end

local function write16BitParam(univ: number, item: PatchedItem, coarseKey: string, fineKey: string, ratio: number)
	local clamped = math.clamp(ratio, 0, 1)
	local scaled = clamped * MAX_VALUE
	local coarseVal = math.clamp(math.floor(scaled), MIN_VALUE, MAX_VALUE)
	local fineVal = math.clamp(math.floor((scaled - coarseVal) * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)

	local coarseOff = item.Profile[coarseKey]
	if type(coarseOff) == "number" then
		sendChannelValue(univ, item.Address + coarseOff, coarseVal, false)
	end

	local fineOff = item.Profile[fineKey]
	if type(fineOff) == "number" then
		sendChannelValue(univ, item.Address + fineOff, fineVal, false)
	end
end

local function stepShapeFrame(dt: number)
	if not state.shapeRunning then
		return
	end

	state.shapePhase += dt * state.shapeSpeed * math.pi * 2
	if state.shapePhase > math.pi * 1000 then
		state.shapePhase %= (math.pi * 2)
	end

	local shapeName = SHAPE_TYPES[state.shapeTypeIdx] or "Circle"
	local ampCfg = SHAPE_AMPS[state.shapeAmpIdx] or SHAPE_AMPS[2]
	local spreadDeg = SHAPE_SPREADS_DEG[state.shapeSpreadIdx] or 0
	local spreadRad = math.rad(spreadDeg)

	local basePan = state.paramRatios.Pan or 0.5
	local baseTilt = state.paramRatios.Tilt or (43 / 255)
	local univ = state.universe
	local targets = getTargetFixtures()

	for i, item in ipairs(targets) do
		local hasPan = type(item.Profile.Pan) == "number"
		local hasTilt = type(item.Profile.Tilt) == "number"
		if hasPan or hasTilt then
			local theta = state.shapePhase + ((i - 1) * spreadRad)
			local dPan, dTilt = evaluateShapeOffsets(shapeName, theta, ampCfg.ratio)
			if hasPan then
				write16BitParam(univ, item, "Pan", "PanFine", basePan + dPan)
			end
			if hasTilt then
				write16BitParam(univ, item, "Tilt", "TiltFine", baseTilt + dTilt)
			end
		end
	end
end

local function refreshShapeUI()
	local shapeName = SHAPE_TYPES[state.shapeTypeIdx] or "Circle"
	local ampCfg = SHAPE_AMPS[state.shapeAmpIdx] or SHAPE_AMPS[2]
	local spreadDeg = SHAPE_SPREADS_DEG[state.shapeSpreadIdx] or 0

	if shapeToggleBtn then
		shapeToggleBtn.Text = state.shapeRunning and "STOP" or "SHAPE"
		shapeToggleBtn.BackgroundColor3 = state.shapeRunning and Color3.fromRGB(185, 55, 50) or Color3.fromRGB(52, 84, 148)
	end
	if shapeTypeBtn then
		shapeTypeBtn.Text = shapeName
	end
	if shapeSpeedLabel then
		shapeSpeedLabel.Text = string.format("%.2fx", state.shapeSpeed)
	end
	if shapeAmpBtn then
		shapeAmpBtn.Text = "Amp:" .. ampCfg.label
	end
	if shapeSpreadBtn then
		shapeSpreadBtn.Text = "Ph:" .. tostring(spreadDeg) .. "°"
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
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = parentGui

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.fromOffset(WIN_W, WIN_H)
mainFrame.Position = UDim2.new(0.5, -WIN_W / 2, 0.5, -WIN_H / 2)
mainFrame.BackgroundColor3 = Color3.fromRGB(16, 19, 26)
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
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
header.Parent = mainFrame
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(0, 128, 1, 0)
titleLabel.Position = UDim2.fromOffset(10, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "DMX 512 • 380x400"
titleLabel.TextColor3 = Color3.fromRGB(235, 240, 250)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 11
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local addrBadge = Instance.new("TextLabel")
addrBadge.Name = "AddrBadge"
addrBadge.Size = UDim2.new(0, 180, 1, 0)
addrBadge.Position = UDim2.fromOffset(138, 0)
addrBadge.BackgroundTransparency = 1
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
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, 28)
tabBar.Position = UDim2.fromOffset(8, 40)
tabBar.BackgroundColor3 = Color3.fromRGB(22, 26, 35)
tabBar.BorderSizePixel = 0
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
pagesViewport.ClipsDescendants = true
pagesViewport.Parent = mainFrame

local pagesTrack = Instance.new("Frame")
pagesTrack.Size = UDim2.new(2, 0, 1, 0)
pagesTrack.Position = UDim2.fromScale(0, 0)
pagesTrack.BackgroundTransparency = 1
pagesTrack.Parent = pagesViewport

local pagePref = Instance.new("Frame")
pagePref.Size = UDim2.new(0.5, 0, 1, 0)
pagePref.Position = UDim2.fromScale(0, 0)
pagePref.BackgroundTransparency = 1
pagePref.Parent = pagesTrack

local pageReel2 = Instance.new("Frame")
pageReel2.Size = UDim2.new(0.5, 0, 1, 0)
pageReel2.Position = UDim2.fromScale(0.5, 0)
pageReel2.BackgroundTransparency = 1
pageReel2.Parent = pagesTrack

--// Seluruh isi tab Preferensi bisa di-scroll ke bawah
local prefScrollFrame = Instance.new("ScrollingFrame")
prefScrollFrame.Name = "PrefScroll"
prefScrollFrame.Size = UDim2.new(1, 0, 1, 0)
prefScrollFrame.Position = UDim2.fromOffset(0, 0)
prefScrollFrame.BackgroundTransparency = 1
prefScrollFrame.BorderSizePixel = 0
prefScrollFrame.ScrollBarThickness = 4
prefScrollFrame.CanvasSize = UDim2.fromOffset(0, 434)
prefScrollFrame.Parent = pagePref

local prefContent = Instance.new("Frame")
prefContent.Name = "PrefContent"
prefContent.Size = UDim2.fromOffset(BODY_W - 6, 430)
prefContent.Position = UDim2.fromOffset(0, 0)
prefContent.BackgroundTransparency = 1
prefContent.Parent = prefScrollFrame

--// Seluruh isi tab Reel 2 juga bisa di-scroll ke bawah
local reel2ScrollFrame = Instance.new("ScrollingFrame")
reel2ScrollFrame.Name = "Reel2Scroll"
reel2ScrollFrame.Size = UDim2.new(1, 0, 1, 0)
reel2ScrollFrame.Position = UDim2.fromOffset(0, 0)
reel2ScrollFrame.BackgroundTransparency = 1
reel2ScrollFrame.BorderSizePixel = 0
reel2ScrollFrame.ScrollBarThickness = 4
reel2ScrollFrame.CanvasSize = UDim2.fromOffset(0, 326)
reel2ScrollFrame.Parent = pageReel2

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
	state.shapeRunning = false
	stopDimmerChase(false)
	screenGui:Destroy()
end)

do
	local dragging = false
	local dragStart = Vector2.zero
	local startPos = UDim2.new()

	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = mainFrame.Position
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
			mainFrame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
end

--// PAGE 1: PREFERENSI (Full Scrollable Content)
local devPrevBtn = Instance.new("TextButton")
devPrevBtn.Size = UDim2.fromOffset(24, 24)
devPrevBtn.Position = UDim2.fromOffset(0, 0)
devPrevBtn.BackgroundColor3 = Color3.fromRGB(32, 38, 50)
devPrevBtn.Text = "<"
devPrevBtn.TextColor3 = Color3.fromRGB(220, 230, 245)
devPrevBtn.Font = Enum.Font.GothamBold
devPrevBtn.TextSize = 12
devPrevBtn.BorderSizePixel = 0
devPrevBtn.Parent = prefContent
Instance.new("UICorner", devPrevBtn).CornerRadius = UDim.new(0, 5)

local devTypeLabel = Instance.new("TextButton")
devTypeLabel.Size = UDim2.fromOffset(142, 24)
devTypeLabel.Position = UDim2.fromOffset(27, 0)
devTypeLabel.BackgroundColor3 = Color3.fromRGB(26, 31, 41)
devTypeLabel.Text = AVAILABLE_DEVICE_TYPES[state.addDeviceIdx]
devTypeLabel.TextColor3 = Color3.fromRGB(240, 245, 255)
devTypeLabel.Font = Enum.Font.GothamBold
devTypeLabel.TextSize = 10
devTypeLabel.TextTruncate = Enum.TextTruncate.AtEnd
devTypeLabel.BorderSizePixel = 0
devTypeLabel.Parent = prefContent
Instance.new("UICorner", devTypeLabel).CornerRadius = UDim.new(0, 5)

local devNextBtn = Instance.new("TextButton")
devNextBtn.Size = UDim2.fromOffset(24, 24)
devNextBtn.Position = UDim2.fromOffset(172, 0)
devNextBtn.BackgroundColor3 = Color3.fromRGB(32, 38, 50)
devNextBtn.Text = ">"
devNextBtn.TextColor3 = Color3.fromRGB(220, 230, 245)
devNextBtn.Font = Enum.Font.GothamBold
devNextBtn.TextSize = 12
devNextBtn.BorderSizePixel = 0
devNextBtn.Parent = prefContent
Instance.new("UICorner", devNextBtn).CornerRadius = UDim.new(0, 5)

local cntMinusBtn = Instance.new("TextButton")
cntMinusBtn.Size = UDim2.fromOffset(20, 24)
cntMinusBtn.Position = UDim2.fromOffset(199, 0)
cntMinusBtn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
cntMinusBtn.Text = "-"
cntMinusBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
cntMinusBtn.Font = Enum.Font.GothamBold
cntMinusBtn.TextSize = 12
cntMinusBtn.BorderSizePixel = 0
cntMinusBtn.Parent = prefContent
Instance.new("UICorner", cntMinusBtn).CornerRadius = UDim.new(0, 5)

local cntLabel = Instance.new("TextLabel")
cntLabel.Size = UDim2.fromOffset(22, 24)
cntLabel.Position = UDim2.fromOffset(219, 0)
cntLabel.BackgroundColor3 = Color3.fromRGB(22, 27, 36)
cntLabel.Text = "1"
cntLabel.TextColor3 = Color3.fromRGB(130, 220, 255)
cntLabel.Font = Enum.Font.GothamBold
cntLabel.TextSize = 11
cntLabel.BorderSizePixel = 0
cntLabel.Parent = prefContent
Instance.new("UICorner", cntLabel).CornerRadius = UDim.new(0, 5)

local cntPlusBtn = Instance.new("TextButton")
cntPlusBtn.Size = UDim2.fromOffset(20, 24)
cntPlusBtn.Position = UDim2.fromOffset(241, 0)
cntPlusBtn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
cntPlusBtn.Text = "+"
cntPlusBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
cntPlusBtn.Font = Enum.Font.GothamBold
cntPlusBtn.TextSize = 12
cntPlusBtn.BorderSizePixel = 0
cntPlusBtn.Parent = prefContent
Instance.new("UICorner", cntPlusBtn).CornerRadius = UDim.new(0, 5)

local addFixtureBtn = Instance.new("TextButton")
addFixtureBtn.Size = UDim2.fromOffset(60, 24)
addFixtureBtn.Position = UDim2.fromOffset(264, 0)
addFixtureBtn.BackgroundColor3 = Color3.fromRGB(42, 130, 88)
addFixtureBtn.Text = "+ Patch"
addFixtureBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
addFixtureBtn.Font = Enum.Font.GothamBold
addFixtureBtn.TextSize = 10
addFixtureBtn.BorderSizePixel = 0
addFixtureBtn.Parent = prefContent
Instance.new("UICorner", addFixtureBtn).CornerRadius = UDim.new(0, 5)

local univBtn = Instance.new("TextButton")
univBtn.Size = UDim2.fromOffset(31, 24)
univBtn.Position = UDim2.fromOffset(327, 0)
univBtn.BackgroundColor3 = Color3.fromRGB(45, 54, 72)
univBtn.Text = "U1"
univBtn.TextColor3 = Color3.fromRGB(150, 215, 255)
univBtn.Font = Enum.Font.GothamBold
univBtn.TextSize = 10
univBtn.BorderSizePixel = 0
univBtn.Parent = prefContent
Instance.new("UICorner", univBtn).CornerRadius = UDim.new(0, 5)

local patchSummaryLabel = Instance.new("TextLabel")
patchSummaryLabel.Size = UDim2.new(1, 0, 0, 18)
patchSummaryLabel.Position = UDim2.fromOffset(0, 27)
patchSummaryLabel.BackgroundTransparency = 1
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
local paramPrevBtn = Instance.new("TextButton")
paramPrevBtn.Size = UDim2.fromOffset(38, 30)
paramPrevBtn.Position = UDim2.fromOffset(0, 152)
paramPrevBtn.BackgroundColor3 = Color3.fromRGB(32, 38, 50)
paramPrevBtn.Text = "◁"
paramPrevBtn.TextColor3 = Color3.fromRGB(230, 238, 250)
paramPrevBtn.Font = Enum.Font.GothamBold
paramPrevBtn.TextSize = 12
paramPrevBtn.BorderSizePixel = 0
paramPrevBtn.Parent = prefContent
Instance.new("UICorner", paramPrevBtn).CornerRadius = UDim.new(0, 5)

local paramPillBtn = Instance.new("TextButton")
paramPillBtn.Size = UDim2.fromOffset(278, 30)
paramPillBtn.Position = UDim2.fromOffset(42, 152)
paramPillBtn.BackgroundColor3 = Color3.fromRGB(28, 34, 46)
paramPillBtn.Text = "Dimmer [Ch.8]"
paramPillBtn.TextColor3 = Color3.fromRGB(130, 215, 255)
paramPillBtn.Font = Enum.Font.GothamBold
paramPillBtn.TextSize = 11
paramPillBtn.BorderSizePixel = 0
paramPillBtn.Parent = prefContent
Instance.new("UICorner", paramPillBtn).CornerRadius = UDim.new(0, 5)

local paramNextBtn = Instance.new("TextButton")
paramNextBtn.Size = UDim2.fromOffset(34, 30)
paramNextBtn.Position = UDim2.fromOffset(324, 152)
paramNextBtn.BackgroundColor3 = Color3.fromRGB(32, 38, 50)
paramNextBtn.Text = "▷"
paramNextBtn.TextColor3 = Color3.fromRGB(230, 238, 250)
paramNextBtn.Font = Enum.Font.GothamBold
paramNextBtn.TextSize = 12
paramNextBtn.BorderSizePixel = 0
paramNextBtn.Parent = prefContent
Instance.new("UICorner", paramNextBtn).CornerRadius = UDim.new(0, 5)

-- Fader Nilai Channel (y = 188)
local faderTrack = Instance.new("Frame")
faderTrack.Size = UDim2.new(1, 0, 0, 40)
faderTrack.Position = UDim2.fromOffset(0, 188)
faderTrack.BackgroundColor3 = Color3.fromRGB(25, 30, 41)
faderTrack.BorderSizePixel = 0
faderTrack.Active = true
faderTrack.Parent = prefContent
Instance.new("UICorner", faderTrack).CornerRadius = UDim.new(0, 6)

local faderFill = Instance.new("Frame")
faderFill.Size = UDim2.new(0, 0, 1, 0)
faderFill.BackgroundColor3 = Color3.fromRGB(58, 125, 220)
faderFill.BorderSizePixel = 0
faderFill.Parent = faderTrack
Instance.new("UICorner", faderFill).CornerRadius = UDim.new(0, 6)

local faderValueLabel = Instance.new("TextLabel")
faderValueLabel.Size = UDim2.new(1, -12, 1, 0)
faderValueLabel.Position = UDim2.fromOffset(6, 0)
faderValueLabel.BackgroundTransparency = 1
faderValueLabel.Text = "0 (0%)"
faderValueLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
faderValueLabel.Font = Enum.Font.GothamBold
faderValueLabel.TextSize = 12
faderValueLabel.TextXAlignment = Enum.TextXAlignment.Right
faderValueLabel.Parent = faderTrack

-- Aksi Cepat (y = 235)
local zeroBtn = Instance.new("TextButton")
zeroBtn.Size = UDim2.fromOffset(115, 34)
zeroBtn.Position = UDim2.fromOffset(0, 235)
zeroBtn.BackgroundColor3 = Color3.fromRGB(48, 34, 38)
zeroBtn.Text = "Zero Param"
zeroBtn.TextColor3 = Color3.fromRGB(255, 165, 175)
zeroBtn.Font = Enum.Font.GothamBold
zeroBtn.TextSize = 10
zeroBtn.BorderSizePixel = 0
zeroBtn.Parent = prefContent
Instance.new("UICorner", zeroBtn).CornerRadius = UDim.new(0, 5)

local fullBtn = Instance.new("TextButton")
fullBtn.Size = UDim2.fromOffset(115, 34)
fullBtn.Position = UDim2.fromOffset(121, 235)
fullBtn.BackgroundColor3 = Color3.fromRGB(32, 54, 46)
fullBtn.Text = "Full (255)"
fullBtn.TextColor3 = Color3.fromRGB(150, 255, 195)
fullBtn.Font = Enum.Font.GothamBold
fullBtn.TextSize = 10
fullBtn.BorderSizePixel = 0
fullBtn.Parent = prefContent
Instance.new("UICorner", fullBtn).CornerRadius = UDim.new(0, 5)

local selectAllBtn = Instance.new("TextButton")
selectAllBtn.Size = UDim2.fromOffset(116, 34)
selectAllBtn.Position = UDim2.fromOffset(242, 235)
selectAllBtn.BackgroundColor3 = Color3.fromRGB(36, 44, 60)
selectAllBtn.Text = "Select All"
selectAllBtn.TextColor3 = Color3.fromRGB(210, 225, 248)
selectAllBtn.Font = Enum.Font.GothamBold
selectAllBtn.TextSize = 10
selectAllBtn.BorderSizePixel = 0
selectAllBtn.Parent = prefContent
Instance.new("UICorner", selectAllBtn).CornerRadius = UDim.new(0, 5)

-- Menu Chase (y = 276): CHASE | Mode | - | Speed | +
chaseToggleBtn = Instance.new("TextButton")
chaseToggleBtn.Size = UDim2.fromOffset(66, 34)
chaseToggleBtn.Position = UDim2.fromOffset(0, 276)
chaseToggleBtn.BackgroundColor3 = Color3.fromRGB(42, 95, 65)
chaseToggleBtn.Text = "CHASE"
chaseToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
chaseToggleBtn.Font = Enum.Font.GothamBold
chaseToggleBtn.TextSize = 10
chaseToggleBtn.BorderSizePixel = 0
chaseToggleBtn.Parent = prefContent
Instance.new("UICorner", chaseToggleBtn).CornerRadius = UDim.new(0, 5)

chaseModeBtn = Instance.new("TextButton")
chaseModeBtn.Size = UDim2.fromOffset(82, 34)
chaseModeBtn.Position = UDim2.fromOffset(72, 276)
chaseModeBtn.BackgroundColor3 = Color3.fromRGB(34, 44, 62)
chaseModeBtn.Text = "Chase"
chaseModeBtn.TextColor3 = Color3.fromRGB(140, 220, 255)
chaseModeBtn.Font = Enum.Font.GothamBold
chaseModeBtn.TextSize = 10
chaseModeBtn.BorderSizePixel = 0
chaseModeBtn.Parent = prefContent
Instance.new("UICorner", chaseModeBtn).CornerRadius = UDim.new(0, 5)

local chaseSlowBtn = Instance.new("TextButton")
chaseSlowBtn.Size = UDim2.fromOffset(30, 34)
chaseSlowBtn.Position = UDim2.fromOffset(160, 276)
chaseSlowBtn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
chaseSlowBtn.Text = "-"
chaseSlowBtn.TextColor3 = Color3.fromRGB(240, 245, 255)
chaseSlowBtn.Font = Enum.Font.GothamBold
chaseSlowBtn.TextSize = 14
chaseSlowBtn.BorderSizePixel = 0
chaseSlowBtn.Parent = prefContent
Instance.new("UICorner", chaseSlowBtn).CornerRadius = UDim.new(0, 5)

chaseSpeedLabel = Instance.new("TextLabel")
chaseSpeedLabel.Size = UDim2.fromOffset(126, 34)
chaseSpeedLabel.Position = UDim2.fromOffset(196, 276)
chaseSpeedLabel.BackgroundColor3 = Color3.fromRGB(24, 29, 39)
chaseSpeedLabel.Text = "0.12s (8.3Hz)"
chaseSpeedLabel.TextColor3 = Color3.fromRGB(135, 220, 255)
chaseSpeedLabel.Font = Enum.Font.GothamBold
chaseSpeedLabel.TextSize = 10
chaseSpeedLabel.BorderSizePixel = 0
chaseSpeedLabel.Parent = prefContent
Instance.new("UICorner", chaseSpeedLabel).CornerRadius = UDim.new(0, 5)

local chaseFastBtn = Instance.new("TextButton")
chaseFastBtn.Size = UDim2.fromOffset(30, 34)
chaseFastBtn.Position = UDim2.fromOffset(328, 276)
chaseFastBtn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
chaseFastBtn.Text = "+"
chaseFastBtn.TextColor3 = Color3.fromRGB(240, 245, 255)
chaseFastBtn.Font = Enum.Font.GothamBold
chaseFastBtn.TextSize = 14
chaseFastBtn.BorderSizePixel = 0
chaseFastBtn.Parent = prefContent
Instance.new("UICorner", chaseFastBtn).CornerRadius = UDim.new(0, 5)

-- Menu Shape (y = 317): SHAPE | Tipe | - | Speed | +
shapeToggleBtn = Instance.new("TextButton")
shapeToggleBtn.Size = UDim2.fromOffset(66, 34)
shapeToggleBtn.Position = UDim2.fromOffset(0, 317)
shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(52, 84, 148)
shapeToggleBtn.Text = "SHAPE"
shapeToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
shapeToggleBtn.Font = Enum.Font.GothamBold
shapeToggleBtn.TextSize = 10
shapeToggleBtn.BorderSizePixel = 0
shapeToggleBtn.Parent = prefContent
Instance.new("UICorner", shapeToggleBtn).CornerRadius = UDim.new(0, 5)

shapeTypeBtn = Instance.new("TextButton")
shapeTypeBtn.Size = UDim2.fromOffset(82, 34)
shapeTypeBtn.Position = UDim2.fromOffset(72, 317)
shapeTypeBtn.BackgroundColor3 = Color3.fromRGB(34, 44, 62)
shapeTypeBtn.Text = "Circle"
shapeTypeBtn.TextColor3 = Color3.fromRGB(165, 225, 255)
shapeTypeBtn.Font = Enum.Font.GothamBold
shapeTypeBtn.TextSize = 10
shapeTypeBtn.BorderSizePixel = 0
shapeTypeBtn.Parent = prefContent
Instance.new("UICorner", shapeTypeBtn).CornerRadius = UDim.new(0, 5)

local shapeSlowBtn = Instance.new("TextButton")
shapeSlowBtn.Size = UDim2.fromOffset(30, 34)
shapeSlowBtn.Position = UDim2.fromOffset(160, 317)
shapeSlowBtn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
shapeSlowBtn.Text = "-"
shapeSlowBtn.TextColor3 = Color3.fromRGB(240, 245, 255)
shapeSlowBtn.Font = Enum.Font.GothamBold
shapeSlowBtn.TextSize = 14
shapeSlowBtn.BorderSizePixel = 0
shapeSlowBtn.Parent = prefContent
Instance.new("UICorner", shapeSlowBtn).CornerRadius = UDim.new(0, 5)

shapeSpeedLabel = Instance.new("TextLabel")
shapeSpeedLabel.Size = UDim2.fromOffset(126, 34)
shapeSpeedLabel.Position = UDim2.fromOffset(196, 317)
shapeSpeedLabel.BackgroundColor3 = Color3.fromRGB(24, 29, 39)
shapeSpeedLabel.Text = "1.25x"
shapeSpeedLabel.TextColor3 = Color3.fromRGB(150, 225, 255)
shapeSpeedLabel.Font = Enum.Font.GothamBold
shapeSpeedLabel.TextSize = 10
shapeSpeedLabel.BorderSizePixel = 0
shapeSpeedLabel.Parent = prefContent
Instance.new("UICorner", shapeSpeedLabel).CornerRadius = UDim.new(0, 5)

local shapeFastBtn = Instance.new("TextButton")
shapeFastBtn.Size = UDim2.fromOffset(30, 34)
shapeFastBtn.Position = UDim2.fromOffset(328, 317)
shapeFastBtn.BackgroundColor3 = Color3.fromOffset(36, 42, 56)
shapeFastBtn.Text = "+"
shapeFastBtn.TextColor3 = Color3.fromRGB(240, 245, 255)
shapeFastBtn.Font = Enum.Font.GothamBold
shapeFastBtn.TextSize = 14
shapeFastBtn.BorderSizePixel = 0
shapeFastBtn.Parent = prefContent
Instance.new("UICorner", shapeFastBtn).CornerRadius = UDim.new(0, 5)

-- Kontrol Shape Tambahan + Master (y = 358): Amp | Spread | Blackout
shapeAmpBtn = Instance.new("TextButton")
shapeAmpBtn.Size = UDim2.fromOffset(115, 34)
shapeAmpBtn.Position = UDim2.fromOffset(0, 358)
shapeAmpBtn.BackgroundColor3 = Color3.fromRGB(34, 44, 62)
shapeAmpBtn.Text = "Amp:Med"
shapeAmpBtn.TextColor3 = Color3.fromRGB(150, 255, 195)
shapeAmpBtn.Font = Enum.Font.GothamBold
shapeAmpBtn.TextSize = 10
shapeAmpBtn.BorderSizePixel = 0
shapeAmpBtn.Parent = prefContent
Instance.new("UICorner", shapeAmpBtn).CornerRadius = UDim.new(0, 5)

shapeSpreadBtn = Instance.new("TextButton")
shapeSpreadBtn.Size = UDim2.fromOffset(115, 34)
shapeSpreadBtn.Position = UDim2.fromOffset(121, 358)
shapeSpreadBtn.BackgroundColor3 = Color3.fromRGB(34, 44, 62)
shapeSpreadBtn.Text = "Ph:45°"
shapeSpreadBtn.TextColor3 = Color3.fromRGB(255, 215, 130)
shapeSpreadBtn.Font = Enum.Font.GothamBold
shapeSpreadBtn.TextSize = 10
shapeSpreadBtn.BorderSizePixel = 0
shapeSpreadBtn.Parent = prefContent
Instance.new("UICorner", shapeSpreadBtn).CornerRadius = UDim.new(0, 5)

local prefBlackoutBtn = Instance.new("TextButton")
prefBlackoutBtn.Size = UDim2.fromOffset(116, 34)
prefBlackoutBtn.Position = UDim2.fromOffset(242, 358)
prefBlackoutBtn.BackgroundColor3 = Color3.fromRGB(135, 34, 42)
prefBlackoutBtn.Text = "Blackout"
prefBlackoutBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
prefBlackoutBtn.Font = Enum.Font.GothamBold
prefBlackoutBtn.TextSize = 10
prefBlackoutBtn.BorderSizePixel = 0
prefBlackoutBtn.Parent = prefContent
Instance.new("UICorner", prefBlackoutBtn).CornerRadius = UDim.new(0, 5)

--// PAGE 2: REEL 2 (Full Scrollable Content)
chaseStatusLabel = Instance.new("TextLabel")
chaseStatusLabel.Size = UDim2.fromOffset(BODY_W - 6, 36)
chaseStatusLabel.Position = UDim2.fromOffset(0, 0)
chaseStatusLabel.BackgroundColor3 = Color3.fromRGB(22, 27, 36)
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

local blackoutBtn = Instance.new("TextButton")
blackoutBtn.Size = UDim2.fromOffset(116, 28)
blackoutBtn.Position = UDim2.fromOffset(0, 42)
blackoutBtn.BackgroundColor3 = Color3.fromRGB(135, 34, 42)
blackoutBtn.Text = "BLACKOUT (0)"
blackoutBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
blackoutBtn.Font = Enum.Font.GothamBold
blackoutBtn.TextSize = 10
blackoutBtn.BorderSizePixel = 0
blackoutBtn.Parent = reel2ScrollFrame
Instance.new("UICorner", blackoutBtn).CornerRadius = UDim.new(0, 6)

local masterFullBtn = Instance.new("TextButton")
masterFullBtn.Size = UDim2.fromOffset(118, 28)
masterFullBtn.Position = UDim2.fromOffset(120, 42)
masterFullBtn.BackgroundColor3 = Color3.fromRGB(38, 92, 168)
masterFullBtn.Text = "ALL DIM 255"
masterFullBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
masterFullBtn.Font = Enum.Font.GothamBold
masterFullBtn.TextSize = 10
masterFullBtn.BorderSizePixel = 0
masterFullBtn.Parent = reel2ScrollFrame
Instance.new("UICorner", masterFullBtn).CornerRadius = UDim.new(0, 6)

local clearAllBtn = Instance.new("TextButton")
clearAllBtn.Size = UDim2.fromOffset(116, 28)
clearAllBtn.Position = UDim2.fromOffset(242, 42)
clearAllBtn.BackgroundColor3 = Color3.fromRGB(76, 28, 36)
clearAllBtn.Text = "CLEAR PATCH"
clearAllBtn.TextColor3 = Color3.fromRGB(255, 180, 185)
clearAllBtn.Font = Enum.Font.GothamBold
clearAllBtn.TextSize = 10
clearAllBtn.BorderSizePixel = 0
clearAllBtn.Parent = reel2ScrollFrame
Instance.new("UICorner", clearAllBtn).CornerRadius = UDim.new(0, 6)

local patchDetailBox = Instance.new("TextLabel")
patchDetailBox.Size = UDim2.fromOffset(BODY_W - 6, 248)
patchDetailBox.Position = UDim2.fromOffset(0, 76)
patchDetailBox.BackgroundColor3 = Color3.fromRGB(20, 24, 33)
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
		local deg = math.floor(r * 540 + 0.5)
		return tostring(dmxVal) .. " (" .. tostring(deg) .. "°)"
	elseif meta.kind == "tilt" then
		local deg = math.floor(r * 270 + 0.5)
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

	local targets = getTargetFixtures()
	for _, item in ipairs(targets) do
		local offset = item.Profile[paramName]
		if type(offset) == "number" then
			sendChannelValue(state.universe, item.Address + offset, coarseVal, false)
		end

		if paramName == "Pan" and type(item.Profile.PanFine) == "number" then
			state.paramRatios.PanFine = fineVal / MAX_VALUE
			sendChannelValue(state.universe, item.Address + item.Profile.PanFine, fineVal, false)
		elseif paramName == "Tilt" and type(item.Profile.TiltFine) == "number" then
			state.paramRatios.TiltFine = fineVal / MAX_VALUE
			sendChannelValue(state.universe, item.Address + item.Profile.TiltFine, fineVal, false)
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
	local badgeParts: { string } = {}
	local detailLines: { string } = {}

	for idx, item in ipairs(list) do
		local tag = getShortTag(item.Type)
		local isSel = state.selectedIndices[idx] == true

		local box = Instance.new("TextButton")
		box.Name = "Box_" .. tostring(idx)
		box.LayoutOrder = idx
		box.BackgroundColor3 = isSel and Color3.fromRGB(52, 118, 212) or Color3.fromRGB(30, 36, 48)
		box.Text = "#" .. tostring(idx) .. " " .. tag .. "\n@" .. tostring(item.Address)
		box.TextColor3 = Color3.fromRGB(245, 248, 255)
		box.Font = Enum.Font.GothamBold
		box.TextSize = 10
		box.BorderSizePixel = 0
		box.Parent = gridFrame
		Instance.new("UICorner", box).CornerRadius = UDim.new(0, 5)

		local stroke = Instance.new("UIStroke")
		stroke.Color = (state.activeBoxIndex == idx) and Color3.fromRGB(140, 225, 255) or Color3.fromRGB(55, 65, 85)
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
		table.insert(detailLines, string.format(
			"%s#%d %-18s %d-%d %s",
			selMark,
			idx,
			item.Type,
			item.Address,
			item.EndAddress,
			dimText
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

local function clearCurrentUniverseFixtures()
	state.shapeRunning = false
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
	state.selectedIndices = {}
	state.activeBoxIndex = nil
	buffer.fill(state.univBuffers[univ], 0, 0, MAX_CHANNELS)
	refreshGridAndLabels()
end

local function triggerBlackout()
	stopDimmerChase(false)
	state.paramRatios.Dimmer = 0
	state.paramRatios.Shutter = 0
	local list = state.patchedByUniv[state.universe] or {}
	for _, item in ipairs(list) do
		if type(item.Profile.Dimmer) == "number" then
			sendChannelValue(state.universe, item.Address + item.Profile.Dimmer, 0, true)
		end
		if type(item.Profile.Shutter) == "number" then
			sendChannelValue(state.universe, item.Address + item.Profile.Shutter, 0, true)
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
	local sliding = false

	local function updateFromX(posX: number)
		local absPos = faderTrack.AbsolutePosition.X
		local absSize = math.max(1, faderTrack.AbsoluteSize.X)
		local ratio = math.clamp((posX - absPos) / absSize, 0, 1)
		applyRatioToTargets(state.activeParam, ratio)
	end

	faderTrack.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			updateFromX(input.Position.X)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			updateFromX(input.Position.X)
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
	state.shapeRunning = false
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

-- Shape Controls in Preferensi
shapeToggleBtn.MouseButton1Click:Connect(function()
	state.shapeRunning = not state.shapeRunning
	refreshShapeUI()
end)

shapeTypeBtn.MouseButton1Click:Connect(function()
	state.shapeTypeIdx = (state.shapeTypeIdx % #SHAPE_TYPES) + 1
	refreshShapeUI()
end)

shapeSlowBtn.MouseButton1Click:Connect(function()
	state.shapeSpeed = math.clamp(state.shapeSpeed - 0.25, 0.25, 4.0)
	refreshShapeUI()
end)

shapeFastBtn.MouseButton1Click:Connect(function()
	state.shapeSpeed = math.clamp(state.shapeSpeed + 0.25, 0.25, 4.0)
	refreshShapeUI()
end)

shapeAmpBtn.MouseButton1Click:Connect(function()
	state.shapeAmpIdx = (state.shapeAmpIdx % #SHAPE_AMPS) + 1
	refreshShapeUI()
end)

shapeSpreadBtn.MouseButton1Click:Connect(function()
	state.shapeSpreadIdx = (state.shapeSpreadIdx % #SHAPE_SPREADS_DEG) + 1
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
