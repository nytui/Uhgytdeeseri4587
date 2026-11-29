-- DMX Controller UI (380x400) - Maain + Preferensi + Reel 2 + Save Modal

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
local parentGui: Instance = player:WaitForChild("PlayerGui")
do
	local gh = (gethui :: any)
	if type(gh) == "function" then
		local ok, res = pcall(gh)
		if ok and typeof(res) == "Instance" then
			parentGui = res
		end
	end
end

local MAX_CHANNELS = 512
local MIN_VALUE = 0
local MAX_VALUE = 255
local SEND_THROTTLE = 0.035
local MAX_PACKETS_PER_FRAME = 45
local MAX_PATCH_COUNT = 32
local PAN_MAX_DEG = 540
local TILT_MAX_DEG = 270
local DEFAULT_BASE_PAN_RATIO = 170 / 255
local DEFAULT_BASE_TILT_RATIO = 128 / 255

-- Durasi rem pakem & transisi merata semua fixture (detik)
local BRAKE_DURATION = 0.45
local CUE_TRANSITION_DURATION = 1.5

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
	txQueueOrder = {} :: { string },
	txQueueData = {} :: { [string]: { ch: number, val: number } },
	txCursor = 1,
	chaseRunning = false,
	chaseSession = 0,
	chaseModeIdx = 1,
	chaseStepDelay = 0.12,
	chasePeakDimmer = 255,
	chasePulseMode = false,
	chaseThread = nil :: thread?,
	dimmerBrakeToken = 0,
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

local function fireDmxPacket(channel: number, val: number)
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

local function enqueueDmxPacket(key: string, channel: number, val: number)
	if not state.txQueueData[key] then
		table.insert(state.txQueueOrder, key)
	end
	state.txQueueData[key] = { ch = channel, val = val }
end

local function flushDmxQueue(maxCount: number)
	local sent = 0
	local total = #state.txQueueOrder
	while state.txCursor <= total and sent < maxCount do
		local key = state.txQueueOrder[state.txCursor]
		state.txCursor += 1
		local pkt = state.txQueueData[key]
		if pkt then
			state.txQueueData[key] = nil
			state.lastSendTime[key] = os.clock()
			state.lastSentVal[key] = pkt.val
			fireDmxPacket(pkt.ch, pkt.val)
			sent += 1
		end
	end

	if state.txCursor > #state.txQueueOrder then
		table.clear(state.txQueueOrder)
		state.txCursor = 1
	end
end

local function sendChannelValue(univ: number, channel: number, rawVal: number, bypassThrottle: boolean?)
	if channel < 1 or channel > MAX_CHANNELS then return end
	local val = math.clamp(math.floor(rawVal + 0.5), MIN_VALUE, MAX_VALUE)
	ensureUniverse(univ)
	buffer.writeu8(state.univBuffers[univ], channel - 1, val)

	local key = tostring(univ) .. ":" .. tostring(channel)
	local now = os.clock()
	local lastT = state.lastSendTime[key] or 0
	local lastV = state.lastSentVal[key]

	if bypassThrottle then
		enqueueDmxPacket(key, channel, val)
		return
	end

	if lastV == val then return end
	if (now - lastT) < SEND_THROTTLE then
		enqueueDmxPacket(key, channel, val)
		return
	end

	state.lastSendTime[key] = now
	state.lastSentVal[key] = val
	state.txQueueData[key] = nil
	fireDmxPacket(channel, val)
end

local function ensureShutterOpenIfNeeded(univ: number, item: PatchedItem, dimmerVal: number, bypassThrottle: boolean?)
	if dimmerVal <= 0 then return end
	local shOff = item.Profile.Shutter
	if type(shOff) == "number" then
		local shCh = item.Address + shOff
		if shCh >= 1 and shCh <= MAX_CHANNELS then
			ensureUniverse(univ)
			local curShutter = buffer.readu8(state.univBuffers[univ], shCh - 1)
			if curShutter == 0 then
				state.paramRatios.Shutter = 1
				sendChannelValue(univ, shCh, MAX_VALUE, bypassThrottle)
			end
		end
	end
end

local function applyCurrentRatiosToItem(univ: number, item: PatchedItem, bypassThrottle: boolean?)
	local prof = item.Profile
	local priorityKeys = { "Dimmer", "Shutter", "Pan", "Tilt" }
	local sentMap: { [string]: boolean } = {}

	for _, key in ipairs(priorityKeys) do
		local offset = prof[key]
		if type(offset) == "number" then
			sentMap[key] = true
			local ch = item.Address + offset
			if ch >= 1 and ch <= MAX_CHANNELS then
				local ratio = state.paramRatios[key] or 0
				local val = math.clamp(math.floor(ratio * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
				sendChannelValue(univ, ch, val, bypassThrottle)
			end
		end
	end

	for key, offset in pairs(prof) do
		if not sentMap[key] and key ~= "Group" and key ~= "Span" and type(offset) == "number" then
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

	flushDmxQueue(MAX_PACKETS_PER_FRAME)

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

local function getFixtureCurrentRatio(univ: number, item: PatchedItem, paramKey: string, fallbackRatio: number): number
	ensureUniverse(univ)
	local off = item.Profile[paramKey]
	if type(off) == "number" then
		local ch = item.Address + off
		if ch >= 1 and ch <= MAX_CHANNELS then
			local rawVal = buffer.readu8(state.univBuffers[univ], ch - 1)
			return rawVal / MAX_VALUE
		end
	end
	return fallbackRatio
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

local syncParamAndFader: () -> () = function() end
local refreshMainSlotsUI: () -> () = function() end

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

local function cancelDimmerBrake()
	state.dimmerBrakeToken += 1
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

local function brakeDimmerPakem(univ: number, targets: { PatchedItem }, duration: number?)
	cancelDimmerBrake()
	state.dimmerBrakeToken += 1
	local myToken = state.dimmerBrakeToken
	local dur = math.max(0.08, duration or BRAKE_DURATION)

	ensureUniverse(univ)
	local buf = state.univBuffers[univ]
	local startMap: { [number]: number } = {}

	for _, item in ipairs(targets) do
		local dimCh = getDimmerChannel(item)
		if dimCh then
			local v = buffer.readu8(buf, dimCh - 1)
			if v > 0 then
				startMap[dimCh] = v
			end
		end
	end

	task.spawn(function()
		local elapsed = 0
		while elapsed < dur do
			if state.dimmerBrakeToken ~= myToken then return end
			local dt = RunService.Heartbeat:Wait()
			elapsed += dt
			local t = math.clamp(elapsed / dur, 0, 1)
			local pakem = (1 - t) ^ 3

			for ch, startVal in pairs(startMap) do
				sendChannelValue(univ, ch, startVal * pakem, false)
			end
		end

		if state.dimmerBrakeToken ~= myToken then return end
		for ch, _ in pairs(startMap) do
			sendChannelValue(univ, ch, 0, true)
		end
		state.paramRatios.Dimmer = 0
		syncParamAndFader()
	end)
end

local function stopDimmerChase(zeroTargets: boolean?, immediateCut: boolean?)
	bumpChaseSession()
	state.chaseRunning = false
	state.activeChaseSlot = nil
	if state.chaseThread then
		pcall(task.cancel, state.chaseThread)
		state.chaseThread = nil
	end
	if chaseToggleBtn then
		chaseToggleBtn.Text = "CHASE"
		chaseToggleBtn.BackgroundColor3 = Color3.fromRGB(42, 95, 65)
	end
	if zeroTargets then
		local targets = getTargetFixtures()
		if immediateCut then
			cancelDimmerBrake()
			zeroChaseDimmersNow(state.universe, targets)
		else
			brakeDimmerPakem(state.universe, targets, BRAKE_DURATION)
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
	cancelDimmerBrake()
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
				if dimCh then table.insert(dimTargets, { item = item, ch = dimCh }) end
			end

			local n = #dimmerTargets
			local mode = CHASE_MODES[state.chaseModeIdx] or "Chase"
			if n > 0 then
				local activeSet, labelHit = getActiveIndicesForStep(n, step, mode)
				for i, entry in ipairs(dimmerTargets) do
					if not state.chaseRunning or (state.chaseSession ~= mySession) then return end
					if activeSet[i] then
						ensureShutterOpenIfNeeded(univ, entry.item, state.chasePeakDimmer, false)
						sendChannelValue(univ, entry.ch, state.chasePeakDimmer, false)
					else
						sendChannelValue(univ, entry.ch, 0, false)
					end
				end

				if state.chasePulseMode or mode == "Blink" then
					local pulseOffDelay = math.max(0.015, math.min(0.04, state.chaseStepDelay * 0.3))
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

local function write16BitParam(univ: number, item: PatchedItem, coarseKey: string, fineKey: string, ratio: number, bypassThrottle: boolean?, skipFine: boolean?)
	local clamped = math.clamp(ratio, 0, 1)
	local scaled = clamped * MAX_VALUE
	local coarseVal = math.clamp(math.floor(scaled), MIN_VALUE, MAX_VALUE)

	local coarseOff = item.Profile[coarseKey]
	if type(coarseOff) == "number" then
		sendChannelValue(univ, item.Address + coarseOff, coarseVal, bypassThrottle)
	end

	if not skipFine then
		local fineVal = math.clamp(math.floor((scaled - coarseVal) * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
		local fineOff = item.Profile[fineKey]
		if type(fineOff) == "number" then
			sendChannelValue(univ, item.Address + fineOff, fineVal, bypassThrottle)
		end
	end
end

local function restoreSingleFixtureShapeBase(univ: number, item: PatchedItem, slot: FixtureShapeSlot?, bypassThrottle: boolean?)
	local basePan = math.clamp((slot and slot.basePan) or DEFAULT_BASE_PAN_RATIO, 0, 1)
	local baseTilt = math.clamp((slot and slot.baseTilt) or DEFAULT_BASE_TILT_RATIO, 0, 1)

	if type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number" then
		write16BitParam(univ, item, "Pan", "PanFine", basePan, bypassThrottle, false)
	end
	if type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number" then
		write16BitParam(univ, item, "Tilt", "TiltFine", baseTilt, bypassThrottle, false)
	end
end

local function writeSlotFrameForFixture(univ: number, item: PatchedItem, slot: FixtureShapeSlot, scaleFactor: number, bypassThrottle: boolean?, skipFine: boolean?)
	local hasPan = type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number"
	local hasTilt = type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number"
	if not (hasPan or hasTilt) then return end

	local k = math.clamp(scaleFactor, 0, 1)
	local dirSign = slot.reverse and -1 or 1
	local spreadRad = math.rad(slot.spread) * dirSign
	local fixtureTheta = slot.phase + ((item.Index - 1) * spreadRad)
	local dPan, dTilt = evaluateShapeOffsets(slot.shapeName, fixtureTheta, slot.size * k)

	if hasPan then write16BitParam(univ, item, "Pan", "PanFine", slot.basePan + dPan, bypassThrottle, skipFine) end
	if hasTilt then write16BitParam(univ, item, "Tilt", "TiltFine", slot.baseTilt + dTilt, bypassThrottle, skipFine) end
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
			shapeToggleBtn.Text = "REM PAKEM..."
			shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(190, 115, 35)
		elseif allRunning then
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
	if shapeTypeBtn then shapeTypeBtn.Text = shapeName end
	if shapeDirBtn then
		shapeDirBtn.Text = state.shapeReverse and "REV ◀" or "FWD ▶"
		shapeDirBtn.BackgroundColor3 = state.shapeReverse and Color3.fromRGB(110, 56, 36) or Color3.fromRGB(34, 62, 52)
	end
	if shapeSizeLabel then shapeSizeLabel.Text = "Size:" .. tostring(state.shapeSize) end
	if shapeSpeedLabel then shapeSpeedLabel.Text = string.format("%.2fx", state.shapeSpeed) end
	if shapeSpreadLabel then shapeSpreadLabel.Text = "Spr:" .. tostring(state.shapeSpread) .. "°" end
end

local function brakeTargetShapesPakem(univ: number, targets: { PatchedItem }, restoreBase: boolean, immediateCut: boolean?)
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	local startedAnyBrake = false

	for _, item in ipairs(targets) do
		local s = slots[item.Index]
		if s and s.running then
			if immediateCut then
				s.running = false
				s.stopping = false
				if restoreBase then
					restoreSingleFixtureShapeBase(univ, item, s, true)
				end
			else
				s.stopping = true
				s.stopElapsed = 0
				s.stopDuration = BRAKE_DURATION
				s.restoreOnStop = restoreBase
				startedAnyBrake = true
			end
		end
	end
	refreshShapeUI()
	return startedAnyBrake
end

local function applyOrToggleTargetsShape(forceTurnOff: boolean?, restoreOnStop: boolean?)
	local univ = state.universe
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	local targets = getTargetFixtures()
	local shapeName = SHAPE_TYPES[state.shapeTypeIdx] or "Circle"
	local wantRestore = (restoreOnStop ~= false)

	if forceTurnOff or areTargetsRunningShape(univ, targets) or areTargetsStoppingShape(univ, targets) then
		local brakingStarted = brakeTargetShapesPakem(univ, targets, wantRestore, false)
		setLiveStatus(brakingStarted and "Shape Rem Pakem..." or "Shape OFF")
		return
	end

	for _, item in ipairs(targets) do
		local prev = slots[item.Index]
		local actualPan = getFixtureCurrentRatio(univ, item, "Pan", state.paramRatios.Pan or DEFAULT_BASE_PAN_RATIO)
		local actualTilt = getFixtureCurrentRatio(univ, item, "Tilt", state.paramRatios.Tilt or DEFAULT_BASE_TILT_RATIO)

		local keepBasePan = (prev and prev.running) and prev.basePan or actualPan
		local keepBaseTilt = (prev and prev.running) and prev.baseTilt or actualTilt

		local newSlot: FixtureShapeSlot = {
			running = true,
			stopping = false,
			stopElapsed = 0,
			stopDuration = BRAKE_DURATION,
			restoreOnStop = wantRestore,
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
		writeSlotFrameForFixture(univ, item, newSlot, 1, false, false)
	end

	setLiveStatus("Shape ON • " .. shapeName)
	refreshShapeUI()
end

local function stopAllShapesInUniverse(univ: number, restoreOnStop: boolean?, immediateCut: boolean?)
	ensureUniverse(univ)
	local slots = state.shapeSlotsByUniv[univ]
	local list = state.patchedByUniv[univ] or {}
	local wantRestore = (restoreOnStop ~= false)

	for _, item in ipairs(list) do
		local s = slots[item.Index]
		if s and s.running then
			if immediateCut then
				s.running = false
				s.stopping = false
				if wantRestore then
					restoreSingleFixtureShapeBase(univ, item, s, true)
				end
			else
				s.stopping = true
				s.stopElapsed = 0
				s.stopDuration = BRAKE_DURATION
				s.restoreOnStop = wantRestore
			end
		end
	end
	refreshShapeUI()
end

local function finalizeCueSnapshot(univ: number, snap: SceneSnapshotSlot)
	ensureUniverse(univ)
	stopDimmerChase(false, true)

	for ch, val in pairs(snap.channelValues) do
		sendChannelValue(univ, ch, val, false)
	end

	state.shapeSlotsByUniv[univ] = {}
	local list = state.patchedByUniv[univ] or {}
	for idx, sSnap in pairs(snap.shapeSnapshots) do
		local copySlot: FixtureShapeSlot = {
			running = sSnap.running,
			stopping = false,
			stopElapsed = 0,
			stopDuration = BRAKE_DURATION,
			restoreOnStop = true,
			shapeName = sSnap.shapeName,
			reverse = sSnap.reverse,
			size = sSnap.size,
			speed = sSnap.speed,
			spread = sSnap.spread,
			phase = 0,
			basePan = sSnap.basePan,
			baseTilt = sSnap.baseTilt,
		}
		state.shapeSlotsByUniv[univ][idx] = copySlot
		if copySlot.running and list[idx] then
			writeSlotFrameForFixture(univ, list[idx], copySlot, 1, false, false)
		end
	end

	state.chaseModeIdx = snap.chaseModeIdx or state.chaseModeIdx
	state.chaseStepDelay = snap.chaseStepDelay or state.chaseStepDelay
	state.chasePeakDimmer = snap.chasePeakDimmer or state.chasePeakDimmer
	if snap.chaseRunning then startDimmerChase(false) end
	refreshShapeUI()
end

local function stepCueTransition(dt: number)
	local tr = state.cueTransition
	if not tr.active then return end

	tr.elapsed += dt
	local t = math.clamp(tr.elapsed / math.max(0.05, tr.duration), 0, 1)
	local eased = t * t * (3 - 2 * t)

	for ch, targetVal in pairs(tr.targetVals) do
		local startVal = tr.startVals[ch] or targetVal
		local blended = startVal + ((targetVal - startVal) * eased)
		sendChannelValue(tr.univ, ch, blended, false)
	end

	if t >= 1 then
		local pending = tr.pendingSnap
		local targetUniv = tr.univ
		tr.active = false
		tr.pendingSnap = nil
		if pending then
			finalizeCueSnapshot(targetUniv, pending)
		end
	end
end

local function stepShapeFrame(dt: number)
	flushDmxQueue(MAX_PACKETS_PER_FRAME)
	stepCueTransition(dt)

	state.shapeAccum += dt
	if state.shapeAccum < 0.033 then return end
	local stepDt = state.shapeAccum
	state.shapeAccum = 0

	local anyFinishedStopping = false

	for univ, list in pairs(state.patchedByUniv) do
		local slots = state.shapeSlotsByUniv[univ]
		if slots then
			for _, item in ipairs(list) do
				local slot = slots[item.Index]
				if slot and slot.running then
					if slot.stopping then
						slot.stopElapsed += stepDt
						local dur = math.max(0.08, slot.stopDuration)
						local t = math.clamp(slot.stopElapsed / dur, 0, 1)
						local pakem = (1 - t) ^ 3
						local scaleFactor = pakem
						local speedScale = (1 - t) ^ 2

						if t >= 1 then
							slot.running = false
							slot.stopping = false
							anyFinishedStopping = true
							if slot.restoreOnStop then
								restoreSingleFixtureShapeBase(univ, item, slot, true)
							end
						else
							local dirSign = slot.reverse and -1 or 1
							slot.phase += stepDt * slot.speed * speedScale * math.pi * 2 * dirSign
							if math.abs(slot.phase) > math.pi * 1000 then
								slot.phase %= (math.pi * 2)
							end
							writeSlotFrameForFixture(univ, item, slot, scaleFactor, false, true)
						end
					else
						local dirSign = slot.reverse and -1 or 1
						slot.phase += stepDt * slot.speed * math.pi * 2 * dirSign
						if math.abs(slot.phase) > math.pi * 1000 then
							slot.phase %= (math.pi * 2)
						end
						writeSlotFrameForFixture(univ, item, slot, 1, false, false)
					end
				end
			end
		end
	end

	if anyFinishedStopping then
		refreshShapeUI()
		setLiveStatus("Shape rem pakem selesai")
	end
end

RunService.Heartbeat:Connect(stepShapeFrame)

--// Save / Recall Engine (Khusus lewat Popup Save)
local function resolveSaveLabel(customName: string, fallback: string): string
	local trimmed = string.gsub(customName, "^%s*(.-)%s*$", "%1")
	if #trimmed > 0 then return string.sub(trimmed, 1, 14) end
	return fallback
end

local function captureSceneSnapshot(univ: number, kind: string, slotName: string): SceneSnapshotSlot
	ensureUniverse(univ)
	local buf = state.univBuffers[univ]
	local list = state.patchedByUniv[univ] or {}
	local chVals: { [number]: number } = {}

	for _, item in ipairs(list) do
		for key, offset in pairs(item.Profile) do
			if key ~= "Group" and key ~= "Span" and type(offset) == "number" then
				local ch = item.Address + offset
				if ch >= 1 and ch <= MAX_CHANNELS then
					chVals[ch] = buffer.readu8(buf, ch - 1)
				end
			end
		end
	end

	local shSnaps: { [number]: FixtureShapeSlot } = {}
	local curSlots = state.shapeSlotsByUniv[univ] or {}
	for idx, s in pairs(curSlots) do
		shSnaps[idx] = {
			running = s.running,
			stopping = false,
			stopElapsed = 0,
			stopDuration = BRAKE_DURATION,
			restoreOnStop = true,
			shapeName = s.shapeName,
			reverse = s.reverse,
			size = s.size,
			speed = s.speed,
			spread = s.spread,
			phase = 0,
			basePan = s.basePan,
			baseTilt = s.baseTilt,
		}
	end

	return {
		name = slotName, kind = kind, channelValues = chVals, shapeSnapshots = shSnaps,
		chaseRunning = state.chaseRunning, chaseModeIdx = state.chaseModeIdx,
		chaseStepDelay = state.chaseStepDelay, chasePeakDimmer = state.chasePeakDimmer,
	}
end

local function stopActiveCue(univ: number, snap: SceneSnapshotSlot?)
	ensureUniverse(univ)
	cancelCueTransition()
	stopDimmerChase(false, true)
	stopAllShapesInUniverse(univ, true, false)

	local list = state.patchedByUniv[univ] or {}
	if #list > 0 then
		brakeDimmerPakem(univ, list, BRAKE_DURATION)
	end

	state.paramRatios.Dimmer = 0
	state.paramRatios.Shutter = 0
	state.paramRatios.Red = 0
	state.paramRatios.Green = 0
	state.paramRatios.Blue = 0
	state.paramRatios.White = 0
	state.paramRatios.Effect = 0
	state.paramRatios.Effect2 = 0
	state.paramRatios.Pan = DEFAULT_BASE_PAN_RATIO
	state.paramRatios.Tilt = DEFAULT_BASE_TILT_RATIO
	state.paramRatios.PanFine = 0
	state.paramRatios.TiltFine = 0

	local defaultPanCoarse = math.clamp(math.floor(DEFAULT_BASE_PAN_RATIO * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
	local defaultTiltCoarse = math.clamp(math.floor(DEFAULT_BASE_TILT_RATIO * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)

	local panTiltChannels: { [number]: number } = {}
	local priorityZeroChannels: { number } = {}
	local otherZeroChannels: { number } = {}

	for _, item in ipairs(list) do
		if type(item.Profile.Shutter) == "number" then
			table.insert(priorityZeroChannels, item.Address + item.Profile.Shutter)
		end
		if type(item.Profile.Pan) == "number" then
			local ch = item.Address + item.Profile.Pan
			panTiltChannels[ch] = defaultPanCoarse
		end
		if type(item.Profile.PanFine) == "number" then
			local ch = item.Address + item.Profile.PanFine
			panTiltChannels[ch] = 0
		end
		if type(item.Profile.Tilt) == "number" then
			local ch = item.Address + item.Profile.Tilt
			panTiltChannels[ch] = defaultTiltCoarse
		end
		if type(item.Profile.TiltFine) == "number" then
			local ch = item.Address + item.Profile.TiltFine
			panTiltChannels[ch] = 0
		end
	end

	for _, ch in ipairs(priorityZeroChannels) do
		sendChannelValue(univ, ch, 0, true)
	end

	for ch, val in pairs(panTiltChannels) do
		sendChannelValue(univ, ch, val, true)
	end

	if snap then
		for ch, val in pairs(snap.channelValues) do
			if ch >= 1 and ch <= MAX_CHANNELS and panTiltChannels[ch] == nil and val ~= 0 then
				table.insert(otherZeroChannels, ch)
			end
		end
		for _, ch in ipairs(otherZeroChannels) do
			sendChannelValue(univ, ch, 0, true)
		end
	end

	state.activeCueSlot = nil
	syncParamAndFader()
end

local function applySceneSnapshot(univ: number, snap: SceneSnapshotSlot, durationSec: number?)
	ensureUniverse(univ)
	local dur = durationSec or CUE_TRANSITION_DURATION

	if dur <= 0 then
		cancelCueTransition()
		stopAllShapesInUniverse(univ, false, true)
		finalizeCueSnapshot(univ, snap)
		return
	end

	stopAllShapesInUniverse(univ, false, true)

	local buf = state.univBuffers[univ]
	local startVals: { [number]: number } = {}
	local targetVals: { [number]: number } = {}

	for ch, targetVal in pairs(snap.channelValues) do
		if ch >= 1 and ch <= MAX_CHANNELS then
			startVals[ch] = buffer.readu8(buf, ch - 1)
			targetVals[ch] = targetVal
		end
	end

	state.cueTransition = {
		active = true,
		univ = univ,
		elapsed = 0,
		duration = dur,
		startVals = startVals,
		targetVals = targetVals,
		pendingSnap = snap,
	}
end

local function captureChasePreset(slotName: string): ChasePresetSlot
	local _, explicitSel = getTargetFixtures()
	local selCopy: { [number]: boolean } = {}
	for k, v in pairs(state.selectedIndices) do
		if v then selCopy[k] = true end
	end
	return {
		name = slotName, modeIdx = state.chaseModeIdx, stepDelay = state.chaseStepDelay,
		peakDimmer = state.chasePeakDimmer, pulseMode = state.chasePulseMode,
		explicitSelected = explicitSel, selectedIndices = selCopy,
	}
end

local function applyChasePreset(preset: ChasePresetSlot, activateNow: boolean)
	state.chaseModeIdx = math.clamp(preset.modeIdx, 1, #CHASE_MODES)
	state.chaseStepDelay = math.clamp(preset.stepDelay, 0.02, 1.0)
	state.chasePeakDimmer = math.clamp(preset.peakDimmer, 0, 255)
	state.chasePulseMode = preset.pulseMode

	if preset.explicitSelected then
		local list = state.patchedByUniv[state.universe] or {}
		local nextSel: { [number]: boolean } = {}
		for idx, isSel in pairs(preset.selectedIndices) do
			if isSel and list[idx] then nextSel[idx] = true end
		end
		state.selectedIndices = nextSel
	end

	if activateNow then startDimmerChase(preset.pulseMode) end
end

local function syncSaveNameBoxes(text: string)
	state.saveNameDraft = text
	if saveNameBox and saveNameBox.Text ~= text then
		saveNameBox.Text = text
	end
	if saveModalNameBox and saveModalNameBox.Text ~= text then
		saveModalNameBox.Text = text
	end
end

local function refreshSaveModalUI()
	local opt = SAVE_TARGET_OPTIONS[state.saveOptionIdx] or SAVE_TARGET_OPTIONS[1]
	if saveKindCycleBtn then
		saveKindCycleBtn.Text = opt.code .. "  ▾"
	end
	if saveModalOverlay then
		saveModalOverlay.Visible = state.saveModalOpen
	end
end

local function setSaveModalOpen(open: boolean)
	state.saveModalOpen = open
	if open then
		syncSaveNameBoxes(state.saveNameDraft)
	end
	refreshSaveModalUI()
end

local function saveToSpecificOption(optIdx: number, rawName: string)
	local opt = SAVE_TARGET_OPTIONS[optIdx] or SAVE_TARGET_OPTIONS[1]
	local univ = state.universe
	ensureUniverse(univ)
	local label = resolveSaveLabel(rawName, opt.fallback)

	if opt.kind == "CUE" then
		state.cueSlotsByUniv[univ][opt.slot] = captureSceneSnapshot(univ, "CUE", label)
		state.activeCueSlot = opt.slot
		setLiveStatus("Saved " .. opt.code .. " (" .. label .. ")")
	elseif opt.kind == "CHASE" then
		state.chaseSlotsByUniv[univ][opt.slot] = captureChasePreset(label)
		state.activeChaseSlot = opt.slot
		setLiveStatus("Saved " .. opt.code .. " (" .. label .. ")")
	elseif opt.kind == "STANDBY" then
		state.standbySlotsByUniv[univ][opt.slot] = captureSceneSnapshot(univ, "STANDBY", label)
		state.activeStandbySlot = opt.slot
		setLiveStatus("Saved " .. opt.code .. " (" .. label .. ")")
	end

	syncSaveNameBoxes("")
	state.saveModalOpen = false
	refreshSaveModalUI()
	refreshMainSlotsUI()
end

local function handleCueSlotTap(slotIdx: number)
	local univ = state.universe
	ensureUniverse(univ)
	local existing = state.cueSlotsByUniv[univ][slotIdx]
	if not existing then
		setLiveStatus("C" .. tostring(slotIdx) .. " kosong • Save lewat popup")
		return
	end

	if state.activeCueSlot == slotIdx then
		stopActiveCue(univ, existing)
		setLiveStatus("Cue C" .. tostring(slotIdx) .. " REM PAKEM (" .. existing.name .. ")")
		refreshShapeUI()
		refreshMainSlotsUI()
		return
	end

	applySceneSnapshot(univ, existing, CUE_TRANSITION_DURATION)
	state.activeCueSlot = slotIdx
	setLiveStatus(string.format("Pindah ke C%d (%s) dlm %.1fs...", slotIdx, existing.name, CUE_TRANSITION_DURATION))
	refreshMainSlotsUI()
end

local function handleChaseSlotTap(slotIdx: number)
	local univ = state.universe
	ensureUniverse(univ)
	local existing = state.chaseSlotsByUniv[univ][slotIdx]
	if not existing then
		setLiveStatus("CS" .. tostring(slotIdx) .. " kosong • Save lewat popup")
		return
	end

	applyChasePreset(existing, true)
	state.activeChaseSlot = slotIdx
	setLiveStatus("Strobo CS" .. tostring(slotIdx) .. ": " .. existing.name)
	refreshMainSlotsUI()
end

local function handleStandbySlotTap(slotIdx: number)
	local univ = state.universe
	ensureUniverse(univ)
	local existing = state.standbySlotsByUniv[univ][slotIdx]
	if not existing then
		setLiveStatus("SBY" .. tostring(slotIdx) .. " kosong • Save lewat popup")
		return
	end

	applySceneSnapshot(univ, existing, 0)
	state.activeStandbySlot = slotIdx
	setLiveStatus("Standby SBY" .. tostring(slotIdx) .. ": " .. existing.name)
	refreshMainSlotsUI()
end

local function triggerStandbyHold(beamOn: boolean)
	local univ = state.universe
	cancelCueTransition()
	cancelDimmerBrake()
	stopDimmerChase(false, true)
	state.paramRatios.Dimmer = beamOn and 1 or 0
	local list = state.patchedByUniv[univ] or {}
	local dimVal = beamOn and MAX_VALUE or MIN_VALUE

	for _, item in ipairs(list) do
		if type(item.Profile.Dimmer) == "number" then
			if beamOn then
				ensureShutterOpenIfNeeded(univ, item, dimVal, true)
			end
			sendChannelValue(univ, item.Address + item.Profile.Dimmer, dimVal, true)
		end
		if not beamOn then
			if type(item.Profile.Shutter) == "number" then
				sendChannelValue(univ, item.Address + item.Profile.Shutter, 0, true)
			end
			if type(item.Profile.Effect) == "number" and item.Profile.Group == "Strobe1000W" then
				sendChannelValue(univ, item.Address + item.Profile.Effect, 0, true)
			end
		end
	end

	setLiveStatus(beamOn and "Standby HOLD+ (Beam Hidup)" or "Standby HOLD (Beam Mati)")
end

local function releaseMiniBrute()
	if not state.bruteActive then return end
	state.bruteSession += 1
	state.bruteActive = false
	local univ = state.universe
	local list = state.patchedByUniv[univ] or {}

	for _, item in ipairs(list) do
		local dimOff = item.Profile.Dimmer
		if type(dimOff) == "number" then
			local ch = item.Address + dimOff
			sendChannelValue(univ, ch, state.bruteSavedChannels[ch] or 0, true)
		end
		local wOff = item.Profile.White
		if type(wOff) == "number" then
			local ch = item.Address + wOff
			sendChannelValue(univ, ch, state.bruteSavedChannels[ch] or 0, true)
		end
	end
	table.clear(state.bruteSavedChannels)

	if bruteBtn then bruteBtn.BackgroundColor3 = Color3.fromRGB(92, 54, 28) end
	setLiveStatus("Mini Brute OFF")
end

local function startMiniBrute()
	if state.bruteActive then return end
	cancelDimmerBrake()
	state.bruteSession += 1
	local mySession = state.bruteSession
	state.bruteActive = true
	table.clear(state.bruteSavedChannels)

	local univ = state.universe
	ensureUniverse(univ)
	local buf = state.univBuffers[univ]
	local targets = getTargetFixtures()

	for _, item in ipairs(targets) do
		ensureShutterOpenIfNeeded(univ, item, MAX_VALUE, true)
		local dimOff = item.Profile.Dimmer
		if type(dimOff) == "number" then
			local ch = item.Address + dimOff
			state.bruteSavedChannels[ch] = buffer.readu8(buf, ch - 1)
			sendChannelValue(univ, ch, MAX_VALUE, true)
		end
		local wOff = item.Profile.White
		if type(wOff) == "number" then
			local ch = item.Address + wOff
			state.bruteSavedChannels[ch] = buffer.readu8(buf, ch - 1)
			sendChannelValue(univ, ch, MAX_VALUE, true)
		end
	end

	if bruteBtn then bruteBtn.BackgroundColor3 = Color3.fromRGB(220, 95, 25) end
	setLiveStatus("Mini Brute FLASH")

	task.delay(0.65, function()
		if state.bruteActive and state.bruteSession == mySession then
			releaseMiniBrute()
		end
	end)
end

--// UI Construction (380x400)
local WIN_W = 380
local WIN_H = 400
local BODY_W = WIN_W - 16
local BODY_H = WIN_H - 74

local existingGui = parentGui:FindFirstChild("DMXController380x400")
if existingGui then existingGui:Destroy() end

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
header.ZIndex = 3
header.Parent = mainFrame
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(0, 124, 1, 0)
titleLabel.Position = UDim2.fromOffset(10, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Active = false
titleLabel.ZIndex = 4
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
addrBadge.ZIndex = 4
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
minBtn.ZIndex = 5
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
closeBtn.ZIndex = 5
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)

local tabBar = Instance.new("Frame")
tabBar.Name = "TabBar"
tabBar.Size = UDim2.new(1, -16, 0, 28)
tabBar.Position = UDim2.fromOffset(8, 40)
tabBar.BackgroundColor3 = Color3.fromRGB(22, 26, 35)
tabBar.BorderSizePixel = 0
tabBar.Active = true
tabBar.ZIndex = 3
tabBar.Parent = mainFrame
Instance.new("UICorner", tabBar).CornerRadius = UDim.new(0, 6)

local TAB_COUNT = 3
local TAB_W = BODY_W / TAB_COUNT

local function makeTabBtn(text: string, idx: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, TAB_W - 4, 1, -4)
	btn.Position = UDim2.fromOffset(idx * TAB_W + 2, 2)
	btn.BackgroundColor3 = Color3.fromRGB(35, 42, 56)
	btn.Text = text
	btn.TextColor3 = Color3.fromRGB(240, 245, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.BorderSizePixel = 0
	btn.Active = true
	btn.ZIndex = 5
	btn.Parent = tabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
	return btn
end

local tabMainBtn = makeTabBtn("Main", 0)
local tabPrefBtn = makeTabBtn("Preferensi", 1)
local tabReel2Btn = makeTabBtn("Reel 2", 2)

local pagesViewport = Instance.new("Frame")
pagesViewport.Name = "PagesViewport"
pagesViewport.Size = UDim2.new(1, -16, 0, BODY_H)
pagesViewport.Position = UDim2.fromOffset(8, 72)
pagesViewport.BackgroundTransparency = 1
pagesViewport.Active = true
pagesViewport.ClipsDescendants = true
pagesViewport.ZIndex = 3
pagesViewport.Parent = mainFrame

local pageMain = Instance.new("Frame")
pageMain.Name = "PageMain"
pageMain.Size = UDim2.new(1, 0, 1, 0)
pageMain.Position = UDim2.fromOffset(0, 0)
pageMain.BackgroundTransparency = 1
pageMain.Active = true
pageMain.Visible = true
pageMain.ZIndex = 4
pageMain.Parent = pagesViewport

local pagePref = Instance.new("Frame")
pagePref.Name = "PagePreferensi"
pagePref.Size = UDim2.new(1, 0, 1, 0)
pagePref.Position = UDim2.fromOffset(0, 0)
pagePref.BackgroundTransparency = 1
pagePref.Active = true
pagePref.Visible = false
pagePref.ZIndex = 4
pagePref.Parent = pagesViewport

local pageReel2 = Instance.new("Frame")
pageReel2.Name = "PageReel2"
pageReel2.Size = UDim2.new(1, 0, 1, 0)
pageReel2.Position = UDim2.fromOffset(0, 0)
pageReel2.BackgroundTransparency = 1
pageReel2.Active = true
pageReel2.Visible = false
pageReel2.ZIndex = 4
pageReel2.Parent = pagesViewport

local prefScrollFrame = Instance.new("ScrollingFrame")
prefScrollFrame.Name = "PrefScroll"
prefScrollFrame.Size = UDim2.new(1, 0, 1, 0)
prefScrollFrame.Position = UDim2.fromOffset(0, 0)
prefScrollFrame.BackgroundColor3 = Color3.fromRGB(16, 19, 26)
prefScrollFrame.BackgroundTransparency = 0
prefScrollFrame.BorderSizePixel = 0
prefScrollFrame.ScrollBarThickness = 4
prefScrollFrame.ScrollingEnabled = true
prefScrollFrame.ClipsDescendants = true
prefScrollFrame.Active = true
prefScrollFrame.ZIndex = 5
prefScrollFrame.CanvasSize = UDim2.fromOffset(0, 456)
prefScrollFrame.Parent = pagePref

local reel2ScrollFrame = Instance.new("ScrollingFrame")
reel2ScrollFrame.Name = "Reel2Scroll"
reel2ScrollFrame.Size = UDim2.new(1, 0, 1, 0)
reel2ScrollFrame.Position = UDim2.fromOffset(0, 0)
reel2ScrollFrame.BackgroundColor3 = Color3.fromRGB(16, 19, 26)
reel2ScrollFrame.BackgroundTransparency = 0
reel2ScrollFrame.BorderSizePixel = 0
reel2ScrollFrame.ScrollBarThickness = 4
reel2ScrollFrame.ScrollingEnabled = true
reel2ScrollFrame.ClipsDescendants = true
reel2ScrollFrame.Active = true
reel2ScrollFrame.ZIndex = 5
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
	btn.ZIndex = 7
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
	lbl.ZIndex = 6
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
local pageFrames = { pageMain, pagePref, pageReel2 }

local function snapToPage(idx: number)
	currentPageIndex = math.clamp(idx, 0, TAB_COUNT - 1)
	for i, pf in ipairs(pageFrames) do
		pf.Visible = ((i - 1) == currentPageIndex)
	end

	tabMainBtn.BackgroundColor3 = (currentPageIndex == 0) and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(30, 35, 46)
	tabPrefBtn.BackgroundColor3 = (currentPageIndex == 1) and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(30, 35, 46)
	tabReel2Btn.BackgroundColor3 = (currentPageIndex == 2) and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(30, 35, 46)
end

tabMainBtn.MouseButton1Click:Connect(function() snapToPage(0) end)
tabPrefBtn.MouseButton1Click:Connect(function() snapToPage(1) end)
tabReel2Btn.MouseButton1Click:Connect(function() snapToPage(2) end)

local isMinimized = false
minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	tabBar.Visible = not isMinimized
	pagesViewport.Visible = not isMinimized
	mainFrame.Size = isMinimized and UDim2.fromOffset(WIN_W, 36) or UDim2.fromOffset(WIN_W, WIN_H)
	minBtn.Text = isMinimized and "+" or "-"
end)

closeBtn.MouseButton1Click:Connect(function()
	cancelCueTransition()
	cancelDimmerBrake()
	releaseMiniBrute()
	stopAllShapesInUniverse(1, false, true)
	stopDimmerChase(false, true)
	screenGui:Destroy()
end)

--// Window Drag & Fader Slide State
local draggingWindow = false
local slidingFader = false
local activeDragInput: InputObject? = nil
local activeFaderInput: InputObject? = nil
local dragStart = Vector2.zero
local startPos = UDim2.new()

local function isPointerBegin(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function isPointerMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch
end

--// PAGE 0: MAIN
mainStatusLabel = Instance.new("TextLabel")
mainStatusLabel.Size = UDim2.new(1, -2, 0, 22)
mainStatusLabel.Position = UDim2.fromOffset(0, 0)
mainStatusLabel.BackgroundColor3 = Color3.fromRGB(22, 27, 37)
mainStatusLabel.Active = false
mainStatusLabel.ZIndex = 6
mainStatusLabel.Text = "MAIN • Tap C1-C6 (2x Stop) / CS1-CS5 / SBY1-SBY4"
mainStatusLabel.TextColor3 = Color3.fromRGB(160, 220, 255)
mainStatusLabel.Font = Enum.Font.GothamMedium
mainStatusLabel.TextSize = 10
mainStatusLabel.TextTruncate = Enum.TextTruncate.AtEnd
mainStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
mainStatusLabel.BorderSizePixel = 0
mainStatusLabel.Parent = pageMain
Instance.new("UICorner", mainStatusLabel).CornerRadius = UDim.new(0, 5)
local mainStatusPad = Instance.new("UIPadding", mainStatusLabel)
mainStatusPad.PaddingLeft = UDim.new(0, 8)
mainStatusPad.PaddingRight = UDim.new(0, 8)

local cueTitleLbl = Instance.new("TextLabel")
cueTitleLbl.Size = UDim2.fromOffset(220, 16)
cueTitleLbl.Position = UDim2.fromOffset(0, 26)
cueTitleLbl.BackgroundTransparency = 1
cueTitleLbl.Active = false
cueTitleLbl.ZIndex = 6
cueTitleLbl.Text = "CUE (Tap 2x = Stop)"
cueTitleLbl.TextColor3 = Color3.fromRGB(220, 232, 250)
cueTitleLbl.Font = Enum.Font.GothamBold
cueTitleLbl.TextSize = 10
cueTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
cueTitleLbl.Parent = pageMain

for i = 1, CUE_SLOT_COUNT do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local bx = col * 121
	local by = 43 + row * 32
	local btn = makeActionBtn(pageMain, UDim2.fromOffset(118, 29), UDim2.fromOffset(bx, by), Color3.fromRGB(28, 34, 46), "C" .. tostring(i) .. "\nEMPTY", Color3.fromRGB(175, 190, 210), 9)
	btn.MouseButton1Click:Connect(function() handleCueSlotTap(i) end)
	cueSlotBtns[i] = btn
end

local strobeTitleLbl = Instance.new("TextLabel")
strobeTitleLbl.Size = UDim2.fromOffset(240, 16)
strobeTitleLbl.Position = UDim2.fromOffset(0, 111)
strobeTitleLbl.BackgroundTransparency = 1
strobeTitleLbl.Active = false
strobeTitleLbl.ZIndex = 6
strobeTitleLbl.Text = "STROBO / CHASE (Pola & Slot CS1-CS5)"
strobeTitleLbl.TextColor3 = Color3.fromRGB(255, 215, 130)
strobeTitleLbl.Font = Enum.Font.GothamBold
strobeTitleLbl.TextSize = 10
strobeTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
strobeTitleLbl.Parent = pageMain

local stroboModes = { "OFF", "CHASE", "CONV", "COUNTER", "BLINK" }
for idx, mName in ipairs(stroboModes) do
	local bx = (idx - 1) * 72.5
	local btn = makeActionBtn(pageMain, UDim2.fromOffset(70, 24), UDim2.fromOffset(bx, 128), Color3.fromRGB(34, 42, 56), mName, Color3.fromRGB(225, 235, 250), 9)
	modeBtnMap[mName] = btn
	btn.MouseButton1Click:Connect(function()
		if mName == "OFF" then
			stopDimmerChase(true, false)
			setLiveStatus("Strobo/Chase Rem Pakem...")
		elseif mName == "CHASE" then
			state.chaseModeIdx = 1
			startDimmerChase(false)
			setLiveStatus("Chase ON")
		elseif mName == "CONV" then
			state.chaseModeIdx = 2
			startDimmerChase(false)
			setLiveStatus("Conv ON")
		elseif mName == "COUNTER" then
			state.chaseModeIdx = 3
			startDimmerChase(false)
			setLiveStatus("Counter ON")
		elseif mName == "BLINK" then
			state.chaseModeIdx = 4
			startDimmerChase(true)
			setLiveStatus("Blink Strobo ON")
		end
		refreshMainSlotsUI()
	end)
end

for i = 1, CHASE_SLOT_COUNT do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local bx = col * 121
	local by = 156 + row * 31
	local btn = makeActionBtn(pageMain, UDim2.fromOffset(118, 28), UDim2.fromOffset(bx, by), Color3.fromRGB(32, 37, 48), "CS" .. tostring(i) .. "\nEMPTY", Color3.fromRGB(185, 200, 220), 9)
	btn.MouseButton1Click:Connect(function() handleChaseSlotTap(i) end)
	chaseSlotBtns[i] = btn
end

local sbyTitleLbl = Instance.new("TextLabel")
sbyTitleLbl.Size = UDim2.fromOffset(240, 16)
sbyTitleLbl.Position = UDim2.fromOffset(0, 223)
sbyTitleLbl.BackgroundTransparency = 1
sbyTitleLbl.Active = false
sbyTitleLbl.ZIndex = 6
sbyTitleLbl.Text = "STANDBY (SBY 1-4 • HOLD • BRUTE)"
sbyTitleLbl.TextColor3 = Color3.fromRGB(150, 255, 195)
sbyTitleLbl.Font = Enum.Font.GothamBold
sbyTitleLbl.TextSize = 10
sbyTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
sbyTitleLbl.Parent = pageMain

for i = 1, STANDBY_SLOT_COUNT do
	local col = (i - 1) % 2
	local row = math.floor((i - 1) / 2)
	local bx = col * 181
	local by = 240 + row * 28
	local btn = makeActionBtn(pageMain, UDim2.fromOffset(178, 25), UDim2.fromOffset(bx, by), Color3.fromRGB(28, 38, 36), "SBY " .. tostring(i) .. " • EMPTY", Color3.fromRGB(180, 225, 205), 9)
	btn.MouseButton1Click:Connect(function() handleStandbySlotTap(i) end)
	standbySlotBtns[i] = btn
end

local holdOffBtn = makeActionBtn(pageMain, UDim2.fromOffset(118, 26), UDim2.fromOffset(0, 298), Color3.fromRGB(58, 36, 40), "HOLD (Mati)", Color3.fromRGB(255, 180, 185), 9)
local holdOnBtn = makeActionBtn(pageMain, UDim2.fromOffset(118, 26), UDim2.fromOffset(121, 298), Color3.fromRGB(32, 68, 48), "HOLD+ (Hidup)", Color3.fromRGB(175, 255, 205), 9)
bruteBtn = makeActionBtn(pageMain, UDim2.fromOffset(121, 26), UDim2.fromOffset(242, 298), Color3.fromRGB(92, 54, 28), "MINI BRUTE", Color3.fromRGB(255, 225, 150), 9)

holdOffBtn.MouseButton1Click:Connect(function() triggerStandbyHold(false) end)
holdOnBtn.MouseButton1Click:Connect(function() triggerStandbyHold(true) end)

bruteBtn.InputBegan:Connect(function(input)
	if isPointerBegin(input) then
		startMiniBrute()
	end
end)

bruteBtn.InputEnded:Connect(function(input)
	if isPointerBegin(input) then
		releaseMiniBrute()
	end
end)

--// PAGE 1: PREFERENSI
local devPrevBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(24, 24), UDim2.fromOffset(0, 0), Color3.fromRGB(32, 38, 50), "<", Color3.fromRGB(220, 230, 245), 12)
local devTypeLabel = makeActionBtn(prefScrollFrame, UDim2.fromOffset(140, 24), UDim2.fromOffset(27, 0), Color3.fromRGB(26, 31, 41), AVAILABLE_DEVICE_TYPES[state.addDeviceIdx], Color3.fromRGB(240, 245, 255), 10)
devTypeLabel.TextTruncate = Enum.TextTruncate.AtEnd

local devNextBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(24, 24), UDim2.fromOffset(170, 0), Color3.fromRGB(32, 38, 50), ">", Color3.fromRGB(220, 230, 245), 12)
local cntMinusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(20, 24), UDim2.fromOffset(197, 0), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(235, 242, 255), 12)
local cntLabel = makeInfoBox(prefScrollFrame, UDim2.fromOffset(22, 24), UDim2.fromOffset(217, 0), "1", Color3.fromRGB(130, 220, 255), 11)
local cntPlusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(20, 24), UDim2.fromOffset(239, 0), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(235, 242, 255), 12)
local addFixtureBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(58, 24), UDim2.fromOffset(262, 0), Color3.fromRGB(42, 130, 88), "+ Patch", Color3.fromRGB(255, 255, 255), 10)
local univBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(31, 24), UDim2.fromOffset(323, 0), Color3.fromRGB(45, 54, 72), "U1", Color3.fromRGB(150, 215, 255), 10)

local patchSummaryLabel = Instance.new("TextLabel")
patchSummaryLabel.Size = UDim2.fromOffset(BODY_W - 6, 18)
patchSummaryLabel.Position = UDim2.fromOffset(0, 27)
patchSummaryLabel.BackgroundTransparency = 1
patchSummaryLabel.Active = false
patchSummaryLabel.ZIndex = 6
patchSummaryLabel.Text = "Auto Addr: U1 Ch 1-16 (Span 16 x1)"
patchSummaryLabel.TextColor3 = Color3.fromRGB(165, 210, 255)
patchSummaryLabel.Font = Enum.Font.GothamMedium
patchSummaryLabel.TextSize = 10
patchSummaryLabel.TextTruncate = Enum.TextTruncate.AtEnd
patchSummaryLabel.TextXAlignment = Enum.TextXAlignment.Left
patchSummaryLabel.Parent = prefScrollFrame

local gridFrame = Instance.new("ScrollingFrame")
gridFrame.Size = UDim2.fromOffset(BODY_W - 6, 96)
gridFrame.Position = UDim2.fromOffset(0, 48)
gridFrame.BackgroundColor3 = Color3.fromRGB(20, 24, 33)
gridFrame.BorderSizePixel = 0
gridFrame.ScrollBarThickness = 3
gridFrame.ScrollingEnabled = true
gridFrame.Active = true
gridFrame.ZIndex = 6
gridFrame.CanvasSize = UDim2.fromOffset(0, 0)
gridFrame.Parent = prefScrollFrame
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

local paramPrevBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(38, 30), UDim2.fromOffset(0, 152), Color3.fromRGB(32, 38, 50), "◁", Color3.fromRGB(230, 238, 250), 12)
local paramPillBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(274, 30), UDim2.fromOffset(42, 152), Color3.fromRGB(28, 34, 46), "Dimmer [Ch.8]", Color3.fromRGB(130, 215, 255), 11)
local paramNextBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(34, 30), UDim2.fromOffset(320, 152), Color3.fromRGB(32, 38, 50), "▷", Color3.fromRGB(230, 238, 250), 12)

local faderTrack = Instance.new("Frame")
faderTrack.Size = UDim2.fromOffset(BODY_W - 6, 38)
faderTrack.Position = UDim2.fromOffset(0, 188)
faderTrack.BackgroundColor3 = Color3.fromRGB(25, 30, 41)
faderTrack.BorderSizePixel = 0
faderTrack.Active = false
faderTrack.ZIndex = 6
faderTrack.Parent = prefScrollFrame
Instance.new("UICorner", faderTrack).CornerRadius = UDim.new(0, 6)

local faderFill = Instance.new("Frame")
faderFill.Size = UDim2.new(0, 0, 1, 0)
faderFill.BackgroundColor3 = Color3.fromRGB(58, 125, 220)
faderFill.BorderSizePixel = 0
faderFill.Active = false
faderFill.ZIndex = 7
faderFill.Parent = faderTrack
Instance.new("UICorner", faderFill).CornerRadius = UDim.new(0, 6)

local faderValueLabel = Instance.new("TextLabel")
faderValueLabel.Size = UDim2.new(1, -12, 1, 0)
faderValueLabel.Position = UDim2.fromOffset(6, 0)
faderValueLabel.BackgroundTransparency = 1
faderValueLabel.Active = false
faderValueLabel.ZIndex = 8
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
faderHitBtn.ZIndex = 9
faderHitBtn.Parent = faderTrack

saveOpenBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(72, 30), UDim2.fromOffset(0, 232), Color3.fromRGB(42, 120, 82), "SAVE", Color3.fromRGB(255, 255, 255), 10)

saveNameBox = Instance.new("TextBox")
saveNameBox.Size = UDim2.fromOffset(278, 30)
saveNameBox.Position = UDim2.fromOffset(76, 232)
saveNameBox.BackgroundColor3 = Color3.fromRGB(24, 29, 39)
saveNameBox.BorderSizePixel = 0
saveNameBox.ClearTextOnFocus = false
saveNameBox.PlaceholderText = "Nama Cue / Strobo / Standby..."
saveNameBox.PlaceholderColor3 = Color3.fromRGB(125, 140, 165)
saveNameBox.Text = ""
saveNameBox.TextColor3 = Color3.fromRGB(240, 246, 255)
saveNameBox.Font = Enum.Font.GothamMedium
saveNameBox.TextSize = 10
saveNameBox.TextXAlignment = Enum.TextXAlignment.Left
saveNameBox.Active = true
saveNameBox.ZIndex = 7
saveNameBox.Parent = prefScrollFrame
Instance.new("UICorner", saveNameBox).CornerRadius = UDim.new(0, 5)
local nameBoxPad = Instance.new("UIPadding", saveNameBox)
nameBoxPad.PaddingLeft = UDim.new(0, 8)
nameBoxPad.PaddingRight = UDim.new(0, 8)

saveNameBox:GetPropertyChangedSignal("Text"):Connect(function()
	syncSaveNameBoxes(saveNameBox.Text)
end)
saveNameBox.FocusLost:Connect(function()
	syncSaveNameBoxes(saveNameBox.Text)
end)

saveOpenBtn.MouseButton1Click:Connect(function()
	syncSaveNameBoxes(saveNameBox.Text)
	setSaveModalOpen(not state.saveModalOpen)
end)

--// SAVE MODAL POPUP (Satu-satunya jalur Save)
saveModalOverlay = Instance.new("Frame")
saveModalOverlay.Name = "SaveModalOverlay"
saveModalOverlay.Size = UDim2.new(1, 0, 1, 0)
saveModalOverlay.Position = UDim2.fromOffset(0, 0)
saveModalOverlay.BackgroundColor3 = Color3.fromRGB(8, 10, 15)
saveModalOverlay.BackgroundTransparency = 0.35
saveModalOverlay.BorderSizePixel = 0
saveModalOverlay.Active = true
saveModalOverlay.Visible = false
saveModalOverlay.ZIndex = 20
saveModalOverlay.Parent = mainFrame
Instance.new("UICorner", saveModalOverlay).CornerRadius = UDim.new(0, 10)

local saveCard = Instance.new("Frame")
saveCard.Name = "SaveCard"
saveCard.Size = UDim2.fromOffset(316, 138)
saveCard.Position = UDim2.new(0.5, -158, 0.5, -69)
saveCard.BackgroundColor3 = Color3.fromRGB(20, 25, 35)
saveCard.BorderSizePixel = 0
saveCard.Active = true
saveCard.ZIndex = 21
saveCard.Parent = saveModalOverlay
Instance.new("UICorner", saveCard).CornerRadius = UDim.new(0, 10)

local saveCardStroke = Instance.new("UIStroke")
saveCardStroke.Color = Color3.fromRGB(64, 118, 198)
saveCardStroke.Thickness = 1.2
saveCardStroke.Parent = saveCard

local kindRowLbl = Instance.new("TextLabel")
kindRowLbl.Size = UDim2.fromOffset(132, 28)
kindRowLbl.Position = UDim2.fromOffset(14, 14)
kindRowLbl.BackgroundTransparency = 1
kindRowLbl.Active = false
kindRowLbl.ZIndex = 22
kindRowLbl.Text = "Jenis yang di save"
kindRowLbl.TextColor3 = Color3.fromRGB(220, 232, 250)
kindRowLbl.Font = Enum.Font.GothamBold
kindRowLbl.TextSize = 11
kindRowLbl.TextXAlignment = Enum.TextXAlignment.Left
kindRowLbl.Parent = saveCard

saveKindCycleBtn = makeActionBtn(
	saveCard,
	UDim2.fromOffset(146, 28),
	UDim2.fromOffset(156, 14),
	Color3.fromRGB(32, 41, 56),
	"C1  ▾",
	Color3.fromRGB(145, 220, 255),
	11
)
saveKindCycleBtn.ZIndex = 22
local kindBtnStroke = Instance.new("UIStroke")
kindBtnStroke.Color = Color3.fromRGB(58, 72, 98)
kindBtnStroke.Thickness = 1
kindBtnStroke.Parent = saveKindCycleBtn

local nameRowLbl = Instance.new("TextLabel")
nameRowLbl.Size = UDim2.fromOffset(58, 28)
nameRowLbl.Position = UDim2.fromOffset(14, 50)
nameRowLbl.BackgroundTransparency = 1
nameRowLbl.Active = false
nameRowLbl.ZIndex = 22
nameRowLbl.Text = "nama"
nameRowLbl.TextColor3 = Color3.fromRGB(220, 232, 250)
nameRowLbl.Font = Enum.Font.GothamBold
nameRowLbl.TextSize = 11
nameRowLbl.TextXAlignment = Enum.TextXAlignment.Left
nameRowLbl.Parent = saveCard

saveModalNameBox = Instance.new("TextBox")
saveModalNameBox.Size = UDim2.fromOffset(224, 28)
saveModalNameBox.Position = UDim2.fromOffset(78, 50)
saveModalNameBox.BackgroundColor3 = Color3.fromRGB(28, 34, 46)
saveModalNameBox.BorderSizePixel = 0
saveModalNameBox.ClearTextOnFocus = false
saveModalNameBox.PlaceholderText = "nama"
saveModalNameBox.PlaceholderColor3 = Color3.fromRGB(130, 146, 172)
saveModalNameBox.Text = ""
saveModalNameBox.TextColor3 = Color3.fromRGB(245, 249, 255)
saveModalNameBox.Font = Enum.Font.GothamMedium
saveModalNameBox.TextSize = 11
saveModalNameBox.TextXAlignment = Enum.TextXAlignment.Left
saveModalNameBox.Active = true
saveModalNameBox.ZIndex = 22
saveModalNameBox.Parent = saveCard
Instance.new("UICorner", saveModalNameBox).CornerRadius = UDim.new(0, 6)
local modalNamePad = Instance.new("UIPadding", saveModalNameBox)
modalNamePad.PaddingLeft = UDim.new(0, 8)
modalNamePad.PaddingRight = UDim.new(0, 8)

saveModalCancelBtn = makeActionBtn(
	saveCard,
	UDim2.fromOffset(72, 28),
	UDim2.fromOffset(146, 94),
	Color3.fromRGB(48, 55, 70),
	"Batal",
	Color3.fromRGB(220, 228, 242),
	10
)
saveModalCancelBtn.ZIndex = 22

saveModalConfirmBtn = makeActionBtn(
	saveCard,
	UDim2.fromOffset(76, 28),
	UDim2.fromOffset(226, 94),
	Color3.fromRGB(42, 130, 88),
	"Save",
	Color3.fromRGB(255, 255, 255),
	11
)
saveModalConfirmBtn.ZIndex = 22

saveKindCycleBtn.MouseButton1Click:Connect(function()
	state.saveOptionIdx = (state.saveOptionIdx % #SAVE_TARGET_OPTIONS) + 1
	refreshSaveModalUI()
end)

saveModalNameBox:GetPropertyChangedSignal("Text"):Connect(function()
	syncSaveNameBoxes(saveModalNameBox.Text)
end)
saveModalNameBox.FocusLost:Connect(function()
	syncSaveNameBoxes(saveModalNameBox.Text)
end)

saveModalCancelBtn.MouseButton1Click:Connect(function()
	setSaveModalOpen(false)
end)

saveModalConfirmBtn.MouseButton1Click:Connect(function()
	saveToSpecificOption(state.saveOptionIdx, saveModalNameBox.Text)
	snapToPage(0)
end)

local zeroBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(66, 30), UDim2.fromOffset(0, 268), Color3.fromRGB(48, 34, 38), "Zero", Color3.fromRGB(255, 165, 175), 10)
local fullBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(66, 30), UDim2.fromOffset(70, 268), Color3.fromRGB(32, 54, 46), "Full", Color3.fromRGB(150, 255, 195), 10)
local oddBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(68, 30), UDim2.fromOffset(140, 268), Color3.fromRGB(36, 56, 78), "Odd", Color3.fromRGB(150, 220, 255), 10)
local evenBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(68, 30), UDim2.fromOffset(212, 268), Color3.fromRGB(68, 46, 78), "Even", Color3.fromRGB(235, 185, 255), 10)
local selectAllBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(64, 30), UDim2.fromOffset(284, 268), Color3.fromRGB(36, 44, 60), "All", Color3.fromRGB(210, 225, 248), 10)

chaseToggleBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(64, 32), UDim2.fromOffset(0, 304), Color3.fromRGB(42, 95, 65), "CHASE", Color3.fromRGB(255, 255, 255), 10)
chaseModeBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(80, 32), UDim2.fromOffset(68, 304), Color3.fromRGB(34, 44, 62), "Chase", Color3.fromRGB(140, 220, 255), 10)
local chaseSlowBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(30, 32), UDim2.fromOffset(152, 304), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
chaseSpeedLabel = makeInfoBox(prefScrollFrame, UDim2.fromOffset(124, 32), UDim2.fromOffset(186, 304), "0.12s (8.3Hz)", Color3.fromRGB(135, 220, 255), 10)
local chaseFastBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(30, 32), UDim2.fromOffset(314, 304), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

shapeToggleBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(82, 32), UDim2.fromOffset(0, 342), Color3.fromRGB(52, 84, 148), "OFF • SHAPE", Color3.fromRGB(255, 255, 255), 10)
shapeTypeBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(132, 32), UDim2.fromOffset(86, 342), Color3.fromRGB(34, 44, 62), "Circle", Color3.fromRGB(165, 225, 255), 10)
shapeDirBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(126, 32), UDim2.fromOffset(222, 342), Color3.fromRGB(34, 62, 52), "FWD ▶", Color3.fromRGB(185, 255, 210), 10)

local sizeMinusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(26, 32), UDim2.fromOffset(0, 380), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
shapeSizeLabel = makeInfoBox(prefScrollFrame, UDim2.fromOffset(116, 32), UDim2.fromOffset(28, 380), "Size:40", Color3.fromRGB(150, 255, 195), 10)
local sizePlusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(26, 32), UDim2.fromOffset(146, 380), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

local spdMinusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(26, 32), UDim2.fromOffset(178, 380), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
shapeSpeedLabel = makeInfoBox(prefScrollFrame, UDim2.fromOffset(116, 32), UDim2.fromOffset(206, 380), "1.00x", Color3.fromRGB(150, 225, 255), 10)
local spdPlusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(26, 32), UDim2.fromOffset(324, 380), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

local sprMinusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(26, 32), UDim2.fromOffset(0, 418), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
shapeSpreadLabel = makeInfoBox(prefScrollFrame, UDim2.fromOffset(116, 32), UDim2.fromOffset(28, 418), "Spr:45°", Color3.fromRGB(255, 215, 130), 10)
local sprPlusBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(26, 32), UDim2.fromOffset(146, 418), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)
local prefBlackoutBtn = makeActionBtn(prefScrollFrame, UDim2.fromOffset(172, 32), UDim2.fromOffset(178, 418), Color3.fromRGB(135, 34, 42), "Blackout", Color3.fromRGB(255, 255, 255), 10)

--// PAGE 2: REEL 2
chaseStatusLabel = Instance.new("TextLabel")
chaseStatusLabel.Size = UDim2.fromOffset(BODY_W - 6, 36)
chaseStatusLabel.Position = UDim2.fromOffset(0, 0)
chaseStatusLabel.BackgroundColor3 = Color3.fromRGB(22, 27, 36)
chaseStatusLabel.Active = false
chaseStatusLabel.ZIndex = 6
chaseStatusLabel.Text = "REEL 2 • Chase OFF • Target: 0 device"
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

local blackoutBtn = makeActionBtn(reel2ScrollFrame, UDim2.fromOffset(114, 28), UDim2.fromOffset(0, 42), Color3.fromRGB(135, 34, 42), "BLACKOUT (0)", Color3.fromRGB(255, 255, 255), 10)
local masterFullBtn = makeActionBtn(reel2ScrollFrame, UDim2.fromOffset(116, 28), UDim2.fromOffset(118, 42), Color3.fromRGB(38, 92, 168), "ALL DIM 255", Color3.fromRGB(255, 255, 255), 10)
local clearAllBtn = makeActionBtn(reel2ScrollFrame, UDim2.fromOffset(114, 28), UDim2.fromOffset(238, 42), Color3.fromRGB(76, 28, 36), "CLEAR PATCH", Color3.fromRGB(255, 180, 185), 10)

local patchDetailBox = Instance.new("TextLabel")
patchDetailBox.Size = UDim2.fromOffset(BODY_W - 6, 248)
patchDetailBox.Position = UDim2.fromOffset(0, 76)
patchDetailBox.BackgroundColor3 = Color3.fromRGB(20, 24, 33)
patchDetailBox.Active = false
patchDetailBox.ZIndex = 6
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

refreshMainSlotsUI = function()
	local univ = state.universe
	ensureUniverse(univ)
	local cues = state.cueSlotsByUniv[univ]
	local chSlots = state.chaseSlotsByUniv[univ]
	local sbySlots = state.standbySlotsByUniv[univ]

	for i = 1, CUE_SLOT_COUNT do
		local btn = cueSlotBtns[i]
		if btn then
			local slot = cues[i]
			local isActive = (state.activeCueSlot == i)
			if slot then
				btn.Text = "C" .. tostring(i) .. "\n" .. slot.name
				btn.BackgroundColor3 = isActive and Color3.fromRGB(52, 118, 212) or Color3.fromRGB(32, 46, 68)
				btn.TextColor3 = Color3.fromRGB(245, 250, 255)
			else
				btn.Text = "C" .. tostring(i) .. "\nEMPTY"
				btn.BackgroundColor3 = Color3.fromRGB(26, 31, 42)
				btn.TextColor3 = Color3.fromRGB(150, 165, 188)
			end
		end
	end

	for i = 1, CHASE_SLOT_COUNT do
		local btn = chaseSlotBtns[i]
		if btn then
			local slot = chSlots[i]
			local isActive = (state.activeChaseSlot == i) and state.chaseRunning
			if slot then
				btn.Text = "CS" .. tostring(i) .. "\n" .. slot.name
				btn.BackgroundColor3 = isActive and Color3.fromRGB(180, 95, 32) or Color3.fromRGB(46, 40, 28)
				btn.TextColor3 = Color3.fromRGB(255, 238, 195)
			else
				btn.Text = "CS" .. tostring(i) .. "\nEMPTY"
				btn.BackgroundColor3 = Color3.fromRGB(26, 30, 39)
				btn.TextColor3 = Color3.fromRGB(150, 165, 188)
			end
		end
	end

	for i = 1, STANDBY_SLOT_COUNT do
		local btn = standbySlotBtns[i]
		if btn then
			local slot = sbySlots[i]
			local isActive = (state.activeStandbySlot == i)
			if slot then
				btn.Text = "SBY" .. tostring(i) .. " • " .. slot.name
				btn.BackgroundColor3 = isActive and Color3.fromRGB(42, 115, 78) or Color3.fromRGB(28, 46, 40)
				btn.TextColor3 = Color3.fromRGB(205, 255, 225)
			else
				btn.Text = "SBY" .. tostring(i) .. " • EMPTY"
				btn.BackgroundColor3 = Color3.fromRGB(26, 34, 33)
				btn.TextColor3 = Color3.fromRGB(150, 175, 165)
			end
		end
	end

	local curMode = CHASE_MODES[state.chaseModeIdx] or "Chase"
	for mName, mBtn in pairs(modeBtnMap) do
		local highlight = false
		if mName == "OFF" then
			highlight = not state.chaseRunning
		elseif mName == "BLINK" then
			highlight = state.chaseRunning and (state.chasePulseMode or curMode == "Blink")
		else
			highlight = state.chaseRunning and (curMode == mName)
		end
		mBtn.BackgroundColor3 = highlight and Color3.fromRGB(64, 118, 198) or Color3.fromRGB(34, 42, 56)
	end

	if mainStatusLabel then
		mainStatusLabel.Text = state.lastActionLabel
	end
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
	if targetItem then return getParamListForDevice(targetItem.Type) end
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
			return meta.label .. " [Ch." .. tostring(targetItem.Address + offset) .. "]"
		end
	end
	return meta.label
end

local function formatRatioText(paramName: string, ratio: number): string
	local r = math.clamp(ratio, 0, 1)
	local dmxVal = math.clamp(math.floor(r * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
	local meta = PARAM_META[paramName] or { label = paramName, kind = "dmx" }

	if meta.kind == "pan" then
		return tostring(dmxVal) .. " (" .. tostring(math.floor(r * PAN_MAX_DEG + 0.5)) .. "°)"
	elseif meta.kind == "tilt" then
		return tostring(dmxVal) .. " (" .. tostring(math.floor(r * TILT_MAX_DEG + 0.5)) .. "°)"
	elseif meta.kind == "percent" then
		return tostring(dmxVal) .. " (" .. tostring(math.floor(r * 100 + 0.5)) .. "%)"
	end
	return tostring(dmxVal)
end

syncParamAndFader = function()
	local params = getActiveParamsForSelection()
	local found = false
	for _, p in ipairs(params) do
		if p == state.activeParam then found = true; break end
	end
	if not found and #params > 0 then state.activeParam = params[1] end

	paramPillBtn.Text = formatParamDisplayText(state.activeParam)
	local ratio = math.clamp(state.paramRatios[state.activeParam] or 0, 0, 1)
	faderFill.Size = UDim2.new(ratio, 0, 1, 0)
	faderValueLabel.Text = formatRatioText(state.activeParam, ratio)
end

local function applyRatioToTargets(paramName: string, ratio: number)
	cancelCueTransition()
	if paramName == "Dimmer" and ratio > 0 then
		cancelDimmerBrake()
	end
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
			if paramName == "Pan" then slot.basePan = r
			elseif paramName == "Tilt" then slot.baseTilt = r end
		end

		if paramName == "Dimmer" and coarseVal > 0 then
			ensureShutterOpenIfNeeded(state.universe, item, coarseVal, false)
		end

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
		if child:IsA("TextButton") then child:Destroy() end
	end

	local list = state.patchedByUniv[state.universe] or {}
	local slots = state.shapeSlotsByUniv[state.universe] or {}
	local badgeParts: { string } = {}
	local detailLines: { string } = {}

	for idx, item in ipairs(list) do
		local tag = getShortTag(item.Type)
		local isSel = state.selectedIndices[idx] == true
		local sSlot = slots[idx]
		local shTag = (sSlot and sSlot.running) and (" [" .. (sSlot.stopping and "R" or (sSlot.reverse and "V" or "F")) .. "]") or ""

		local box = makeActionBtn(
			gridFrame, UDim2.fromOffset(66, 40), UDim2.fromOffset(0, 0),
			isSel and Color3.fromRGB(52, 118, 212) or Color3.fromRGB(30, 36, 48),
			"#" .. tostring(idx) .. " " .. tag .. shTag .. "\n@" .. tostring(item.Address),
			Color3.fromRGB(245, 248, 255), 10
		)
		box.LayoutOrder = idx

		local stroke = Instance.new("UIStroke")
		stroke.Color = (state.activeBoxIndex == idx) and Color3.fromRGB(140, 225, 255) or ((sSlot and sSlot.running) and Color3.fromRGB(95, 195, 145) or Color3.fromRGB(55, 65, 85))
		stroke.Thickness = (state.activeBoxIndex == idx) and 1.5 or 1
		stroke.Parent = box

		box.MouseButton1Click:Connect(function()
			state.activeBoxIndex = idx
			if state.selectedIndices[idx] then state.selectedIndices[idx] = nil
			else state.selectedIndices[idx] = true end
			refreshGridAndLabels()
		end)

		table.insert(badgeParts, "#" .. tostring(idx) .. "(" .. tag .. "@" .. tostring(item.Address) .. ")")
		local dimCh = getDimmerChannel(item)
		local dimText = dimCh and ("DimCh:" .. tostring(dimCh)) or "NoDim"
		local selMark = isSel and "*" or " "
		local shInfo = (sSlot and sSlot.running) and (" Sh:" .. sSlot.shapeName .. (sSlot.stopping and "-REM" or (sSlot.reverse and "-REV" or "-FWD"))) or ""
		table.insert(detailLines, string.format("%s#%d %-18s %d-%d %s%s", selMark, idx, item.Type, item.Address, item.EndAddress, dimText, shInfo))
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
	refreshMainSlotsUI()
	syncParamAndFader()
end

local function selectByParity(wantOdd: boolean)
	local list = state.patchedByUniv[state.universe] or {}
	if #list == 0 then return end
	state.selectedIndices = {}
	local lastIdx: number? = nil
	for i = 1, #list do
		if ((i % 2 == 1) == wantOdd) then
			state.selectedIndices[i] = true
			lastIdx = i
		end
	end
	if lastIdx then state.activeBoxIndex = lastIdx end
	refreshGridAndLabels()
end

local function clearCurrentUniverseFixtures()
	cancelCueTransition()
	cancelDimmerBrake()
	releaseMiniBrute()
	stopAllShapesInUniverse(state.universe, false, true)
	stopDimmerChase(false, true)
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
	state.activeCueSlot = nil
	buffer.fill(state.univBuffers[univ], 0, 0, MAX_CHANNELS)
	refreshGridAndLabels()
end

local function triggerBlackout()
	cancelCueTransition()
	releaseMiniBrute()
	stopDimmerChase(false, true)
	state.activeCueSlot = nil
	state.paramRatios.Dimmer = 0
	local list = state.patchedByUniv[state.universe] or {}
	brakeDimmerPakem(state.universe, list, BRAKE_DURATION)
	setLiveStatus("BLACKOUT Rem Pakem...")
	syncParamAndFader()
	refreshMainSlotsUI()
end

local function triggerAllDim255()
	cancelCueTransition()
	cancelDimmerBrake()
	stopDimmerChase(false, true)
	state.paramRatios.Dimmer = 1
	local list = state.patchedByUniv[state.universe] or {}
	for _, item in ipairs(list) do
		ensureShutterOpenIfNeeded(state.universe, item, MAX_VALUE, true)
		if type(item.Profile.Dimmer) == "number" then
			sendChannelValue(state.universe, item.Address + item.Profile.Dimmer, MAX_VALUE, true)
		end
	end
	flushDmxQueue(MAX_PACKETS_PER_FRAME)
	setLiveStatus("ALL DIM 255")
	syncParamAndFader()
end

--// Drag Window (Header) + Geser Fader (faderHitBtn)
do
	local function applyWindowDelta(pos: Vector3)
		local delta = Vector2.new(pos.X, pos.Y) - dragStart
		mainFrame.Position = UDim2.new(
			startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y
		)
	end

	local function updateFaderFromX(posX: number)
		local absPos = faderTrack.AbsolutePosition.X
		local absSize = math.max(1, faderTrack.AbsoluteSize.X)
		local ratio = math.clamp((posX - absPos) / absSize, 0, 1)
		applyRatioToTargets(state.activeParam, ratio)
	end

	local function stopWindowDrag()
		draggingWindow = false
		activeDragInput = nil
	end

	local function stopFaderSlide()
		if slidingFader then
			slidingFader = false
			activeFaderInput = nil
			prefScrollFrame.ScrollingEnabled = true
		end
	end

	header.InputBegan:Connect(function(input)
		if slidingFader or not isPointerBegin(input) then return end
		draggingWindow = true
		activeDragInput = input
		dragStart = Vector2.new(input.Position.X, input.Position.Y)
		startPos = mainFrame.Position

		input.Changed:Connect(function()
			if draggingWindow and activeDragInput == input and input.UserInputState == Enum.UserInputState.Change then
				applyWindowDelta(input.Position)
			end
		end)
	end)

	header.InputEnded:Connect(function(input)
		if activeDragInput == input then
			stopWindowDrag()
		end
	end)

	faderHitBtn.InputBegan:Connect(function(input)
		if draggingWindow or not isPointerBegin(input) then return end
		slidingFader = true
		activeFaderInput = input
		prefScrollFrame.ScrollingEnabled = false
		updateFaderFromX(input.Position.X)

		input.Changed:Connect(function()
			if slidingFader and activeFaderInput == input and input.UserInputState == Enum.UserInputState.Change then
				updateFaderFromX(input.Position.X)
			end
		end)
	end)

	faderHitBtn.InputEnded:Connect(function(input)
		if activeFaderInput == input then
			stopFaderSlide()
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not isPointerMove(input) then return end
		if slidingFader then
			updateFaderFromX(input.Position.X)
		elseif draggingWindow then
			applyWindowDelta(input.Position)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if isPointerBegin(input) then
			if activeFaderInput == input or slidingFader then
				stopFaderSlide()
			end
			if activeDragInput == input or draggingWindow then
				stopWindowDrag()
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
	cancelCueTransition()
	cancelDimmerBrake()
	releaseMiniBrute()
	setSaveModalOpen(false)
	stopAllShapesInUniverse(state.universe, true, true)
	stopDimmerChase(true, true)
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
		if p == state.activeParam then idx = i; break end
	end
	state.activeParam = params[((idx - 1 + delta) % #params) + 1]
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
		if not state.selectedIndices[i] then allSelected = false; break end
	end
	state.selectedIndices = {}
	if not allSelected then
		for i = 1, #list do state.selectedIndices[i] = true end
	end
	refreshGridAndLabels()
end)

chaseToggleBtn.MouseButton1Click:Connect(function()
	if state.chaseRunning then
		stopDimmerChase(true, false)
		setLiveStatus("Chase Rem Pakem...")
	else
		startDimmerChase(false)
		setLiveStatus("Chase ON")
	end
	refreshMainSlotsUI()
end)
chaseModeBtn.MouseButton1Click:Connect(function()
	state.chaseModeIdx = (state.chaseModeIdx % #CHASE_MODES) + 1
	state.chasePulseMode = (CHASE_MODES[state.chaseModeIdx] == "Blink")
	refreshChaseUI()
	refreshMainSlotsUI()
end)
chaseSlowBtn.MouseButton1Click:Connect(function()
	state.chaseStepDelay = math.clamp(state.chaseStepDelay + 0.02, 0.02, 1.0)
	refreshChaseUI()
end)
chaseFastBtn.MouseButton1Click:Connect(function()
	state.chaseStepDelay = math.clamp(state.chaseStepDelay - 0.02, 0.02, 1.0)
	refreshChaseUI()
end)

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
clearAllBtn.MouseButton1Click:Connect(function() clearCurrentUniverseFixtures() end)

refreshSaveModalUI()
snapToPage(0)
refreshGridAndLabels()
