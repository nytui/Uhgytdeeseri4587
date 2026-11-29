--!strict
-- DMX Controller UI (380x400) - Maain + Preferensi + Reel 2 + Save Modal

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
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

-- Durasi efek (detik) - bisa lu ubah sesuai selera
local SHAPE_STOP_DURATION = 1.5 -- beberapa detik melambat sebelum diem
local CUE_TRANSITION_DURATION = 1.5 -- beberapa detik transisi pindah Cue

local CUE_SLOT_COUNT = 6
local CHASE_SLOT_COUNT = 5
local STANDBY_SLOT_COUNT = 4

local SAVE_TARGET_OPTIONS = {
	{ kind = "CUE", slot = 1, code = "C1", fallback = "Cue 1" },
	{ kind = "CUE", slot = 2, code = "C2", fallback = "Cue 2" },
	{ kind = "CUE", slot = 3, code = "C3", fallback = "Cue 3" },
	{ kind = "CUE", slot = 4, code = "C4", fallback = "Cue 4" },
	{ kind = "CUE", slot = 5, code = "C5", fallback = "Cue 5" },
	{ kind = "CUE", slot = 6, code = "C6", fallback = "Cue 6" },
	{ kind = "CHASE", slot = 1, code = "CS1", fallback = "CS1" },
	{ kind = "CHASE", slot = 2, code = "CS2", fallback = "CS2" },
	{ kind = "CHASE", slot = 3, code = "CS3", fallback = "CS3" },
	{ kind = "CHASE", slot = 4, code = "CS4", fallback = "CS4" },
	{ kind = "CHASE", slot = 5, code = "CS5", fallback = "CS5" },
	{ kind = "STANDBY", slot = 1, code = "SBY 1", fallback = "SBY 1" },
	{ kind = "STANDBY", slot = 2, code = "SBY 2", fallback = "SBY 2" },
	{ kind = "STANDBY", slot = 3, code = "SBY 3", fallback = "SBY 3" },
	{ kind = "STANDBY", slot = 4, code = "SBY 4", fallback = "SBY 4" },
}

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
	local ok, res, src = pcall(function()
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
	end)
	if ok then
		return res, src
	end
	return nil, "Remote check skip"
end

local udpRemote: any, remoteSrc: string = findUdpDmxRemote()

task.spawn(function()
	local vehicles = Workspace:FindFirstChild("Vehicles")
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

local WallwasherProfile = {
	Group = "BarWash",
	Span = 8,
	Dimmer = 0,
	Shutter = 1,
	Red = 2,
	Green = 3,
	Blue = 4,
	Effect = 5,
	Effect2 = 6,
	Speed = 7,
}

local DEVICE_PROFILES: { [string]: { [string]: any } } = {
	["ClaraS14"] = {
		Group = "MovingHead",
		Span = 16,
		Pan = 0,
		Tilt = 1,
		PanFine = 2,
		TiltFine = 3,
		Shutter = 6,
		Dimmer = 7,
		Color = 8,
		Gobo = 9,
		Prism = 11,
		Focus = 12,
		PrismRot = 14,
	},
	["Wallwasher_24X3W"] = WallwasherProfile,
	["StrobeBar_192_Segment"] = WallwasherProfile,
	["STROBE_1000W"] = {
		Group = "Strobe1000W",
		Span = 8,
		Dimmer = 0,
		Effect = 5,
		Speed = 6,
		Color = 7,
	},
	["Parled"] = {
		Group = "Parled",
		Span = 6,
		Dimmer = 0,
		Red = 1,
		Green = 2,
		Blue = 3,
		White = 4,
		Shutter = 5,
	},
	["Blinder"] = {
		Group = "Blinder",
		Span = 6,
		Dimmer = 0,
		Red = 1,
		Green = 2,
		Blue = 3,
		White = 4,
		Shutter = 5,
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

local CHASE_MODES = { "Chase", "Conv", "Counter", "Blink" }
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
	return DEVICE_PROFILES[devType] or { Group = "Generic", Span = 8, Dimmer = 0 }
end

local function getParamListForDevice(devType: string): { string }
	local custom = DEVICE_PARAM_ORDER[devType]
	if custom then return custom end
	local prof = getProfile(devType)
	local out = {}
	for key, val in pairs(prof) do
		if key ~= "Group" and key ~= "Span" and type(val) == "number" then
			table.insert(out, key)
		end
	end
	table.sort(out, function(a, b) return prof[a] < prof[b] end)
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
	stopping: boolean,
	stopElapsed: number,
	stopDuration: number,
	restoreOnStop: boolean,
	shapeName: string,
	reverse: boolean,
	size: number,
	speed: number,
	spread: number,
	phase: number,
	basePan: number,
	baseTilt: number,
}

type ChasePresetSlot = {
	name: string,
	modeIdx: number,
	stepDelay: number,
	peakDimmer: number,
	pulseMode: boolean,
	explicitSelected: boolean,
	selectedIndices: { [number]: boolean },
}

type SceneSnapshotSlot = {
	name: string,
	kind: string,
	channelValues: { [number]: number },
	shapeSnapshots: { [number]: FixtureShapeSlot },
	chaseRunning: boolean,
	chaseModeIdx: number,
	chaseStepDelay: number,
	chasePeakDimmer: number,
}

type CueTransitionState = {
	active: boolean,
	univ: number,
	elapsed: number,
	duration: number,
	startVals: { [number]: number },
	targetVals: { [number]: number },
	pendingSnap: SceneSnapshotSlot?,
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
		Dimmer = 0, Shutter = 0, Red = 0, Green = 0, Blue = 0, White = 0,
		Effect = 0, Effect2 = 0, Speed = 0,
		Pan = DEFAULT_BASE_PAN_RATIO, PanFine = 0,
		Tilt = DEFAULT_BASE_TILT_RATIO, TiltFine = 0,
		Color = 0, Gobo = 0, Prism = 0, PrismRot = 0, Focus = 0,
	} :: { [string]: number },
	univBuffers = {} :: { [number]: buffer },
	lastSendTime = {} :: { [string]: number },
	lastSentVal = {} :: { [string]: number },
	chaseRunning = false,
	chaseSession = 0,
	chaseModeIdx = 1,
	chaseStepDelay = 0.12,
	chasePeakDimmer = 255,
	chasePulseMode = false,
	chaseThread = nil :: thread?,
	bruteActive = false,
	bruteSession = 0,
	bruteSavedChannels = {} :: { [number]: number },
	shapeTypeIdx = 1,
	shapeSize = 40,
	shapeSpeed = 1.00,
	shapeSpread = 45,
	shapeReverse = false,
	shapeSlotsByUniv = {} :: { [number]: { [number]: FixtureShapeSlot } },
	shapeAccum = 0,
	cueTransition = {
		active = false,
		univ = 1,
		elapsed = 0,
		duration = CUE_TRANSITION_DURATION,
		startVals = {},
		targetVals = {},
		pendingSnap = nil,
	} :: CueTransitionState,
	saveModalOpen = false,
	saveOptionIdx = 1,
	saveNameDraft = "",
	lastActionLabel = "Ready",
	activeCueSlot = nil :: number?,
	activeChaseSlot = nil :: number?,
	activeStandbySlot = nil :: number?,
	cueSlotsByUniv = {} :: { [number]: { [number]: SceneSnapshotSlot } },
	chaseSlotsByUniv = {} :: { [number]: { [number]: ChasePresetSlot } },
	standbySlotsByUniv = {} :: { [number]: { [number]: SceneSnapshotSlot } },
}

local function ensureUniverse(univ: number)
	if not state.patchedByUniv[univ] then state.patchedByUniv[univ] = {} end
	if not state.univBuffers[univ] then state.univBuffers[univ] = buffer.create(MAX_CHANNELS) end
	if not state.shapeSlotsByUniv[univ] then state.shapeSlotsByUniv[univ] = {} end
	if not state.cueSlotsByUniv[univ] then state.cueSlotsByUniv[univ] = {} end
	if not state.chaseSlotsByUniv[univ] then state.chaseSlotsByUniv[univ] = {} end
	if not state.standbySlotsByUniv[univ] then state.standbySlotsByUniv[univ] = {} end
end

ensureUniverse(1)
ensureUniverse(2)

local function sendChannelValue(univ: number, channel: number, rawVal: number, bypassThrottle: boolean?)
	if channel < 1 or channel > MAX_CHANNELS then return end
	local val = math.clamp(math.floor(rawVal + 0.5), MIN_VALUE, MAX_VALUE)
	ensureUniverse(univ)
	buffer.writeu8(state.univBuffers[univ], channel - 1, val)

	local key = tostring(univ) .. ":" .. tostring(channel)
	local now = os.clock()
	local lastT = state.lastSendTime[key] or 0
	local lastV = state.lastSentVal[key]

	if not bypassThrottle then
		if lastV == val then return end
		if (now - lastT) < SEND_THROTTLE then return end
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
		if ch >= 1 and ch <= MAX_CHANNELS then return ch end
	end
	return nil
end

local function summarizeTargetsAndDimmers(targets: { PatchedItem }, explicitSelected: boolean): string
	local total = #targets
	if total == 0 then return "Target: 0 device • Dim: -" end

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

-- Forward UI refs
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

local mainStatusLabel: TextLabel
local saveOpenBtn: TextButton
local saveNameBox: TextBox
local bruteBtn: TextButton

local saveModalOverlay: Frame
local saveKindCycleBtn: TextButton
local saveModalNameBox: TextBox
local saveModalConfirmBtn: TextButton
local saveModalCancelBtn: TextButton

local cueSlotBtns: { [number]: TextButton } = {}
local chaseSlotBtns: { [number]: TextButton } = {}
local standbySlotBtns: { [number]: TextButton } = {}
local modeBtnMap: { [string]: TextButton } = {}

local function setLiveStatus(msg: string)
	state.lastActionLabel = msg
	if mainStatusLabel then
		mainStatusLabel.Text = msg
	end
end

local function cancelCueTransition()
	state.cueTransition.active = false
	state.cueTransition.pendingSnap = nil
end

local function bumpChaseSession(): number
	state.chaseSession += 1
	return state.chaseSession
end

local function zeroChaseDimmersNow(univ: number, targets: { PatchedItem })
	for _, item in ipairs(targets) do
		local dimCh = getDimmerChannel(item)
		if dimCh then
			sendChannelValue(univ, dimCh, 0, true)
		end
	end
end

local function zeroChaseDimmers(univ: number, targets: { PatchedItem }, mySession: number)
	zeroChaseDimmersNow(univ, targets)
	task.delay(0.02, function()
		if state.chaseSession == mySession and not state.chaseRunning then
			zeroChaseDimmersNow(univ, targets)
		end
	end)
end

local function stopDimmerChase(zeroTargets: boolean?, immediate: boolean?)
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
		if immediate then
			zeroChaseDimmersNow(univ, targets)
		else
			state.chaseThread = task.spawn(function()
				zeroChaseDimmers(univ, targets, mySession)
			end)
		end
	end
	if chaseStatusLabel then
		local targets, explicitSel = getTargetFixtures()
		local mode = CHASE_MODES[state.chaseModeIdx] or "Chase"
		chaseStatusLabel.Text = mode .. " OFF • " .. summarizeTargetsAndDimmers(targets, explicitSel)
	end
end

local function getActiveIndicesForStep(n: number, step: number, mode: string): ({ [number]: boolean }, string)
	local activeSet: { [number]: boolean } = {}
	if n <= 0 then return activeSet, "Kosong" end

	if mode == "Blink" then
		for i = 1, n do activeSet[i] = true end
		return activeSet, "ALL-PULSE"
	elseif mode == "Conv" then
		local pairsCount = math.ceil(n / 2)
		local p = ((step - 1) % pairsCount) + 1
		local leftIdx = p
		local rightIdx = n - p + 1
		activeSet[leftIdx] = true
		activeSet[rightIdx] = true
		if leftIdx == rightIdx then return activeSet, "Mid#" .. tostring(leftIdx) end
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
		if leftIdx == rightIdx then return activeSet, "Mid#" .. tostring(leftIdx) end
		return activeSet, "#" .. tostring(leftIdx) .. "&" .. tostring(rightIdx)
	else
		local idx = ((step - 1) % n) + 1
		activeSet[idx] = true
		return activeSet, "#" .. tostring(idx)
	end
end

local function startDimmerChase(forcePulse: boolean?)
	local mySession = bumpChaseSession()
	if state.chaseThread then
		pcall(task.cancel, state.chaseThread)
		state.chaseThread = nil
	end
	state.chaseRunning = true
	if forcePulse ~= nil then state.chasePulseMode = forcePulse end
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
				if dimCh then table.insert(dimmerTargets, { item = item, ch = dimCh }) end
			end

			local n = #dimmerTargets
			local mode = CHASE_MODES[state.chaseModeIdx] or "Chase"
			if n > 0 then
				local activeSet, labelHit = getActiveIndicesForStep(n, step, mode)
				for i, entry in ipairs(dimmerTargets) do
					if not state.chaseRunning or (state.chaseSession ~= mySession) then return end
					sendChannelValue(univ, entry.ch, activeSet[i] and state.chasePeakDimmer or 0, false)
				end

				if state.chasePulseMode or mode == "Blink" then
					local pulseOffDelay = math.max(0.015, math.min(0.05, state.chaseStepDelay * 0.35))
					task.wait(pulseOffDelay)
					for _, entry in ipairs(dimmerTargets) do
						if not state.chaseRunning or (state.chaseSession ~= mySession) then return end
						sendChannelValue(univ, entry.ch, 0, false)
					end
				end

				step += 1
				if chaseStatusLabel then
					chaseStatusLabel.Text = string.format(
						"%s %s (%s/%d) • %.2fs",
						mode, labelHit, explicitSel and "Sel" or "All", n, state.chaseStepDelay
					)
				end
			elseif chaseStatusLabel then
				chaseStatusLabel.Text = "Chase: Tidak ada Dimmer di target"
			end

			local elapsed = 0
			local targetDelay = math.max(0.02, state.chaseStepDelay)
			while elapsed < targetDelay do
				if not state.chaseRunning or (state.chaseSession ~= mySession) then return end
				local dt = math.min(0.02, targetDelay - elapsed)
				task.wait(dt)
				elapsed += dt
			end
		end
	end)
end

local function evaluateShapeOffsets(shapeName: string, theta: number, sizeVal: number): (number, number)
	local halfAmpRatio = (sizeVal * 0.5) / MAX_VALUE
	if shapeName == "Circle" then
		return math.cos(theta) * halfAmpRatio, math.sin(theta) * halfAmpRatio
	elseif shapeName == "Figure8" then
		return math.sin(theta) * halfAmpRatio, math.sin(theta * 2) * (halfAmpRatio * 0.75)
	elseif shapeName == "Wave" then
		return math.sin(theta) * halfAmpRatio, math.cos(theta * 0.5) * (halfAmpRatio * 0.35)
	end
	return math.sin(theta) * halfAmpRatio, 0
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

local function restoreSingleFixtureShapeBase(univ: number, item: PatchedItem, slot: FixtureShapeSlot?, bypassThrottle: boolean?)
	local basePan = math.clamp((slot and slot.basePan) or state.paramRatios.Pan or DEFAULT_BASE_PAN_RATIO, 0, 1)
	local baseTilt = math.clamp((slot and slot.baseTilt) or state.paramRatios.Tilt or DEFAULT_BASE_TILT_RATIO, 0, 1)

	if type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number" then
		write16BitParam(univ, item, "Pan", "PanFine", basePan, bypassThrottle)
	end
	if type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number" then
		write16BitParam(univ, item, "Tilt", "TiltFine", baseTilt, bypassThrottle)
	end
end

local function writeSlotFrameForFixture(univ: number, item: PatchedItem, slot: FixtureShapeSlot, scaleFactor: number, bypassThrottle: boolean?)
	local hasPan = type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number"
	local hasTilt = type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number"
	if not (hasPan or hasTilt) then return end

	local k = math.clamp(scaleFactor, 0, 1)
	local dirSign = slot.reverse and -1 or 1
	local spreadRad = math.rad(slot.spread) * dirSign
	local fixtureTheta = slot.phase + ((item.Index - 1) * spreadRad)
	local dPan, dTilt = evaluateShapeOffsets(slot.shapeName, fixtureTheta, slot.size * k)

	if hasPan then write16BitParam(univ, item, "Pan", "PanFine", slot.basePan + dPan, bypassThrottle) end
	if hasTilt then write16BitParam(univ, item, "Tilt", "TiltFine", slot.baseTilt + dTilt, bypassThrottle) end
end

local function areTargetsRunningShape(univ: number, targets: { PatchedItem }): boolean
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	if #targets == 0 then return false end
	for _, item in ipairs(targets) do
		local s = slots[item.Index]
		if not (s and s.running and not s.stopping) then return false end
	end
	return true
end

local function areTargetsStoppingShape(univ: number, targets: { PatchedItem }): boolean
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	if #targets == 0 then return false end
	for _, item in ipairs(targets) do
		local s = slots[item.Index]
		if s and s.running and s.stopping then return true end
	end
	return false
end

local function refreshShapeUI()
	local shapeName = SHAPE_TYPES[state.shapeTypeIdx] or "Circle"
	local targets = getTargetFixtures()
	local anyRunning = false
	local anyStopping = false
	local allRunning = (#targets > 0)
	local slots = state.shapeSlotsByUniv[state.universe] or {}

	for _, item in ipairs(targets) do
		local s = slots[item.Index]
		if s and s.running then
			anyRunning = true
			if s.stopping then anyStopping = true end
		else
			allRunning = false
		end
	end

	if shapeToggleBtn then
		if anyStopping then
			shapeToggleBtn.Text = "STOPPING..."
			shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 115, 38)
		elseif allRunning then
			shapeToggleBtn.Text = "ON • STOP"
			shapeToggleBtn.BackgroundColor3 = Color3.
