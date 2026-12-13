-- DMX Controller UI (380x400) - Bladex F9 & Delta Safe Fix Version

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
local parentGui: Instance = player:WaitForChild("PlayerGui")

local AUTOSAVE_FILE = "DMXController_380x400_autosave.json"
local PROJECT_SLOT_PREFIX = "DMXController_380x400_proj_slot_"
local PROJECT_SLOT_COUNT = 20
local AUTOSAVE_DEBOUNCE = 0.35

local MAX_CHANNELS = 512
local MIN_VALUE = 0
local MAX_VALUE = 255
local SEND_THROTTLE = 0.035
local MAX_PACKETS_PER_FRAME = 32
local MAX_PATCH_COUNT = 32
local PAN_MAX_DEG = 540
local TILT_MAX_DEG = 270
local SPREAD_MAX_DEG = 360
local DEFAULT_BASE_PAN_RATIO = 170 / 255
local DEFAULT_BASE_TILT_RATIO = 128 / 255
local BRAKE_DURATION = 0.14
local CUE_TRANSITION_DURATION = 1.5
local CUE_SLOT_COUNT = 6
local CHASE_SLOT_COUNT = 5
local STANDBY_SLOT_COUNT = 4

local PRISM_STD_FOCUS = 100
local PRISM_STD_PRISM = 100
local PRISM_STD_ROT = 189

local PRISM_LIN_FOCUS = 125
local PRISM_LIN_PRISM = 29
local PRISM_LIN_ROT = 189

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

local WallwasherProfile = {
	Group = "BarWash", Span = 8, Dimmer = 0, Shutter = 1,
	Red = 2, Green = 3, Blue = 4, Effect = 5, Effect2 = 6, Speed = 7,
}

local DEVICE_PROFILES: { [string]: { [string]: any } } = {
	["ClaraS14"] = {
		Group = "MovingHead", Span = 16, Pan = 0, Tilt = 1, PanFine = 2, TiltFine = 3,
		Shutter = 6, Dimmer = 7, Color = 8, Gobo = 9, Prism = 11, Focus = 12, PrismRot = 14,
	},
	["Wallwasher_24X3W"] = WallwasherProfile,
	["StrobeBar_192_Segment"] = WallwasherProfile,
	["STROBE_1000W"] = { Group = "Strobe1000W", Span = 8, Dimmer = 0, Effect = 5, Speed = 6, Color = 7 },
	["Parled"] = { Group = "Parled", Span = 6, Dimmer = 0, Red = 1, Green = 2, Blue = 3, White = 4, Shutter = 5 },
	["Blinder"] = { Group = "Blinder", Span = 6, Dimmer = 0, Red = 1, Green = 2, Blue = 3, White = 4, Shutter = 5 },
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
	"ClaraS14", "Wallwasher_24X3W", "StrobeBar_192_Segment", "STROBE_1000W", "Parled", "Blinder",
}
local CHASE_MODES = { "Chase", "Conv", "Counter", "Blink", "Flow", "Alt" }
local SHAPE_TYPES = { "Circle", "Figure8", "Wave", "Sweep", "Scissor", "TiltSine" }

local state = {
	universe = 1,
	addDeviceIdx = 1,
	addCount = 1,
	patchedByUniv = {} :: { [number]: { any } },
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
	prismMode = "NONE",
	prismRotateActive = false,
	dimmerHome = {} :: { [string]: number },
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
	chaseReverse = false,
		chaseTurn = false,
	chaseThread = nil :: thread?,
	dimmerBrakeToken = 0,
	shapeTypeIdx = 1,
	shapeSize = 40,
	shapeSpeed = 1.00,
	shapeSpread = 360,
	shapeReverse = false,
	shapeSlotsByUniv = {} :: { [number]: { [number]: any } },
	shapeAccum = 0,
	shapeFrame = 0,
	cueTransition = {
		active = false, univ = 1, elapsed = 0, duration = CUE_TRANSITION_DURATION,
		startVals = {}, targetVals = {}, skipChannels = {}, pendingSnap = nil,
	},
	saveOptionIdx = 1,
	lastActionLabel = "Ready",
	projectSlot = 1,
	projectName = "Slot 1",
	projectSlotMeta = {} :: { [number]: string },
	activeCueSlot = nil :: number?,
	activeChaseSlot = nil :: number?,
	activeStandbySlot = nil :: number?,
	cueSlotsByUniv = {} :: { [number]: { [number]: any } },
	chaseSlotsByUniv = {} :: { [number]: { [number]: any } },
	standbySlotsByUniv = {} :: { [number]: { [number]: any } },
	winPosOffset = nil :: { x: number, y: number }?,
	autosaveDirty = false,
	autosaveTimer = 0,
	remote = nil :: any,
	remoteSrc = "Mencari...",
	ui = {} :: { [string]: any },
}

local fn = {} :: { [string]: (...any) -> any }

local function resolveChaseModeIdx(rawIdx: any, fallbackIdx: number?): number
	local fb = math.clamp(math.floor(fallbackIdx or 1), 1, #CHASE_MODES)
	if type(rawIdx) ~= "number" then return fb end
	local n = math.floor(rawIdx)
	if n < 1 or n > #CHASE_MODES then return fb end
	return n
end

local function normalizeNumberKeyMap(raw: any): { [number]: any }
	local out: { [number]: any } = {}
	if type(raw) ~= "table" then return out end
	for k, v in pairs(raw) do
		local numKey = (type(k) == "number") and k or tonumber(k)
		if numKey then out[numKey] = v end
	end
	return out
end

local function serializeChannelValues(chMap: { [number]: number }): { { ch: number, val: number } }
	local out = {}
	for ch, val in pairs(chMap) do
		if type(ch) == "number" and type(val) == "number" then
			table.insert(out, { ch = math.floor(ch), val = math.floor(val) })
		end
	end
	return out
end

local function deserializeChannelValues(raw: any): { [number]: number }
	local out: { [number]: number } = {}
	if type(raw) ~= "table" then return out end
	for k, v in pairs(raw) do
		if type(v) == "table" and type(v.ch) == "number" and type(v.val) == "number" then
			out[math.floor(v.ch)] = math.floor(v.val)
		elseif type(k) ~= "number" and tonumber(k) and type(v) == "number" then
			out[math.floor(tonumber(k))] = math.floor(v)
		elseif type(k) == "number" and type(v) == "number" then
			out[math.floor(k)] = math.floor(v)
		end
	end
	return out
end

local function normalizeSceneSlot(rawSlot: any): any
	if type(rawSlot) ~= "table" then return nil end
	local normShapes: { [number]: any } = {}
	if type(rawSlot.shapeSnapshots) == "table" then
		for idxKey, shVal in pairs(rawSlot.shapeSnapshots) do
			local idxNum = (type(idxKey) == "number") and idxKey or tonumber(idxKey)
			if idxNum and type(shVal) == "table" then
				normShapes[math.floor(idxNum)] = shVal
			end
		end
	end
	local safeModeIdx = resolveChaseModeIdx(rawSlot.modeIdx or rawSlot.chaseModeIdx, state.chaseModeIdx)
	return {
		name = rawSlot.name or "Slot",
		channelValues = deserializeChannelValues(rawSlot.channelValues),
		shapeSnapshots = normShapes,
		chaseRunning = rawSlot.chaseRunning == true,
		chaseModeIdx = safeModeIdx,
		chaseStepDelay = rawSlot.chaseStepDelay,
		chasePeakDimmer = rawSlot.chasePeakDimmer,
		modeIdx = safeModeIdx,
		stepDelay = rawSlot.stepDelay,
		peakDimmer = rawSlot.peakDimmer,
		pulseMode = rawSlot.pulseMode,
	}
end

do
	local function canFileIo(): boolean
		local ok = pcall(function()
			return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
		end)
		return ok == true and type(writefile) == "function"
	end

	local function getProjectSlotFilePath(slotIdx: number): string
		local clamped = math.clamp(math.floor(slotIdx), 1, PROJECT_SLOT_COUNT)
		return PROJECT_SLOT_PREFIX .. string.format("%02d", clamped) .. ".json"
	end

	local function cleanLabel(rawLabel: string?, slotIdx: number): string
		local trimmed = string.gsub(rawLabel or "", "^%s*(.-)%s*$", "%1")
		if #trimmed == 0 then return "Slot " .. tostring(slotIdx) end
		return string.sub(trimmed, 1, 18)
	end

	local function serializeUnivMap(mapByUniv: { [number]: { [number]: any } }): { [string]: { [string]: any } }
		local out: { [string]: { [string]: any } } = {}
		for u, slots in pairs(mapByUniv) do
			local uKey = tostring(u)
			out[uKey] = {}
			for sIdx, sData in pairs(slots) do out[uKey][tostring(sIdx)] = sData end
		end
		return out
	end

	local function serializeSlotMap(mapByUniv: { [number]: { [number]: any } })
		local out = {}
		for u, slots in pairs(mapByUniv) do
			out[tostring(u)] = {}
			for sIdx, sData in pairs(slots) do
				local copy = {}
				for k, v in pairs(sData) do copy[k] = v end
				if type(copy.channelValues) == "table" then
					copy.channelValues = serializeChannelValues(copy.channelValues)
				end
				out[tostring(u)][tostring(sIdx)] = copy
			end
		end
		return out
	end

	-- rapiin step dari autosave (key attrs dari JSON jadi string, dan step lama = array idx)
	local function normalizeSeq(rawSeq: any): { any }
		local out = {}
		if type(rawSeq) ~= "table" then return out end
		for _, st in ipairs(rawSeq) do
			if type(st) == "table" then
				if type(st.idxs) == "table" then
					local attrs = {}
					if type(st.attrs) == "table" then
						for k, av in pairs(st.attrs) do
							local ik = tonumber(k)
							if ik and type(av) == "table" then attrs[ik] = av end
						end
					end
					local idxs = {}
					for _, v in ipairs(st.idxs) do table.insert(idxs, tonumber(v) or v) end
					table.insert(out, { idxs = idxs, attrs = attrs })
				else
					local idxs = {}
					for _, v in ipairs(st) do table.insert(idxs, tonumber(v) or v) end
					table.insert(out, { idxs = idxs, attrs = {} })
				end
			end
		end
		return out
	end

	local function deserializeUnivMap(rawMap: any): { [number]: { [number]: any } }
		local out: { [number]: { [number]: any } } = {}
		if type(rawMap) ~= "table" then return out end
		for uKey, slots in pairs(rawMap) do
			local u = tonumber(uKey)
			if u and type(slots) == "table" then
				out[u] = {}
				for sKey, sData in pairs(slots) do
					local sIdx = tonumber(sKey)
					if sIdx and type(sData) == "table" then
						out[u][sIdx] = normalizeSceneSlot(sData)
					end
				end
			end
		end
		return out
	end

	local function buildSnapshotPayload(): { [string]: any }
		local serializedPatch: { [string]: { any } } = {}
		for u, list in pairs(state.patchedByUniv) do
			local arr = {}
			for _, item in ipairs(list) do
				table.insert(arr, { Index = item.Index, Type = item.Type, Address = item.Address, EndAddress = item.EndAddress })
			end
			serializedPatch[tostring(u)] = arr
		end

		local selArr: { string } = {}
		for idx, isSel in pairs(state.selectedIndices) do
			if isSel then table.insert(selArr, tostring(idx)) end
		end

		return {
			projectSlot = state.projectSlot,
			projectName = state.projectName,
			universe = state.universe,
			addDeviceIdx = state.addDeviceIdx,
			addCount = state.addCount,
			activeParam = state.activeParam,
			paramRatios = state.paramRatios,
			prismMode = state.prismMode,
			prismRotateActive = state.prismRotateActive,
			chaseModeIdx = resolveChaseModeIdx(state.chaseModeIdx, 1),
			chaseStepDelay = state.chaseStepDelay,
			chasePeakDimmer = state.chasePeakDimmer,
			chasePulseMode = state.chasePulseMode,
			chaseReverse = state.chaseReverse,
			shapeTypeIdx = state.shapeTypeIdx,
			shapeSize = state.shapeSize,
			shapeSpeed = state.shapeSpeed,
			shapeSpread = state.shapeSpread,
			shapeReverse = state.shapeReverse,
			saveOptionIdx = state.saveOptionIdx,
			patchedByUniv = serializedPatch,
			selectedIndices = selArr,
			cueSlotsByUniv = serializeSlotMap(state.cueSlotsByUniv),
			chaseSlotsByUniv = serializeUnivMap(state.chaseSlotsByUniv),
			standbySlotsByUniv = serializeSlotMap(state.standbySlotsByUniv),
			winPosOffset = state.winPosOffset,
		}
	end

	local function writePayloadToFile(filePath: string, payload: { [string]: any }): boolean
		if not canFileIo() then return false end
		local ok, encoded = pcall(function() return HttpService:JSONEncode(payload) end)
		if not ok or type(encoded) ~= "string" then return false end
		local okWrite = pcall(function() writefile(filePath, encoded) end)
		return okWrite == true
	end

	local function readPayloadFromFile(filePath: string): (boolean, { [string]: any }?)
		if not canFileIo() then return false, nil end
		local okExists, exists = pcall(function() return isfile(filePath) end)
		if not okExists or not exists then return false, nil end
		local okRead, raw = pcall(function() return readfile(filePath) end)
		if not okRead or type(raw) ~= "string" or #raw == 0 then return false, nil end
		local okDecode, data = pcall(function() return HttpService:JSONDecode(raw) end)
		if not okDecode or type(data) ~= "table" then return false, nil end
		return true, data
	end

	fn.refreshProjectSlotCatalog = function()
		state.projectSlotMeta = {}
		for s = 1, PROJECT_SLOT_COUNT do
			local ok, data = readPayloadFromFile(getProjectSlotFilePath(s))
			if ok and data then
				state.projectSlotMeta[s] = cleanLabel(data.projectName, s)
			end
		end
	end

	fn.getProjectSlotSummary = function(slotIdx: number): string
		local clamped = math.clamp(math.floor(slotIdx), 1, PROJECT_SLOT_COUNT)
		local name = state.projectSlotMeta[clamped]
		if name then return string.format("P%02d • %s", clamped, name) end
		return string.format("P%02d • EMPTY", clamped)
	end

	local function applyDecodedPayload(data: { [string]: any }, overrideSlot: number?, overrideName: string?)
		if type(overrideSlot) == "number" then
			state.projectSlot = math.clamp(math.floor(overrideSlot), 1, PROJECT_SLOT_COUNT)
		elseif type(data.projectSlot) == "number" then
			state.projectSlot = math.clamp(math.floor(data.projectSlot), 1, PROJECT_SLOT_COUNT)
		end

		if type(overrideName) == "string" and #string.gsub(overrideName, "%s+", "") > 0 then
			state.projectName = cleanLabel(overrideName, state.projectSlot)
		elseif type(data.projectName) == "string" and #string.gsub(data.projectName, "%s+", "") > 0 then
			state.projectName = cleanLabel(data.projectName, state.projectSlot)
		else
			state.projectName = "Slot " .. tostring(state.projectSlot)
		end

		if type(data.universe) == "number" then state.universe = (data.universe == 2) and 2 or 1 end
		if type(data.addDeviceIdx) == "number" then state.addDeviceIdx = math.clamp(data.addDeviceIdx, 1, #AVAILABLE_DEVICE_TYPES) end
		if type(data.addCount) == "number" then state.addCount = math.clamp(data.addCount, 1, MAX_PATCH_COUNT) end
		if type(data.activeParam) == "string" then state.activeParam = data.activeParam end
		if type(data.paramRatios) == "table" then
			for k, v in pairs(data.paramRatios) do
				if type(k) == "string" and type(v) == "number" then state.paramRatios[k] = math.clamp(v, 0, 1) end
			end
		end
		if data.prismMode == "PRISM" or data.prismMode == "LINEAR" then
			state.prismMode = data.prismMode
		else
			state.prismMode = "NONE"
		end
		state.prismRotateActive = data.prismRotateActive == true

		state.chaseModeIdx = resolveChaseModeIdx(data.chaseModeIdx, 1)
		if type(data.chaseStepDelay) == "number" then state.chaseStepDelay = math.clamp(data.chaseStepDelay, 0.02, 1.0) end
		if type(data.chasePeakDimmer) == "number" then state.chasePeakDimmer = math.clamp(data.chasePeakDimmer, 0, 255) end
		if type(data.chasePulseMode) == "boolean" then state.chasePulseMode = data.chasePulseMode end
		if type(data.chaseReverse) == "boolean" then state.chaseReverse = data.chaseReverse end

		if type(data.shapeTypeIdx) == "number" then state.shapeTypeIdx = math.clamp(data.shapeTypeIdx, 1, #SHAPE_TYPES) end
		if type(data.shapeSize) == "number" then state.shapeSize = math.clamp(data.shapeSize, 5, 255) end
		if type(data.shapeSpeed) == "number" then state.shapeSpeed = math.clamp(data.shapeSpeed, 0.25, 4.0) end
		if type(data.shapeSpread) == "number" then state.shapeSpread = math.clamp(data.shapeSpread, 0, SPREAD_MAX_DEG) end
		if type(data.shapeReverse) == "boolean" then state.shapeReverse = data.shapeReverse end
		if type(data.saveOptionIdx) == "number" then state.saveOptionIdx = math.clamp(data.saveOptionIdx, 1, #SAVE_TARGET_OPTIONS) end

		if type(data.winPosOffset) == "table" and type(data.winPosOffset.x) == "number" and type(data.winPosOffset.y) == "number" then
			state.winPosOffset = { x = data.winPosOffset.x, y = data.winPosOffset.y }
		end

		state.patchedByUniv = {}
		fn.ensureUniverse(1)
		fn.ensureUniverse(2)

		if type(data.patchedByUniv) == "table" then
			for uKey, arr in pairs(data.patchedByUniv) do
				local u = tonumber(uKey)
				if u and type(arr) == "table" then
					fn.ensureUniverse(u)
					local rebuilt = {}
					for i, rawItem in ipairs(arr) do
						if type(rawItem) == "table" and type(rawItem.Type) == "string" and type(rawItem.Address) == "number" then
							local prof = fn.getProfile(rawItem.Type)
							local sp = prof.Span or 8
							local addr = math.clamp(math.floor(rawItem.Address), 1, MAX_CHANNELS)
							local endAddr = type(rawItem.EndAddress) == "number" and rawItem.EndAddress or (addr + sp - 1)
							local idxVal = (type(rawItem.Index) == "number") and math.floor(rawItem.Index) or i
							rebuilt[idxVal] = { Index = idxVal, Type = rawItem.Type, Address = addr, EndAddress = endAddr, Profile = prof }
						end
					end
					state.patchedByUniv[u] = rebuilt
				end
			end
		end

		state.selectedIndices = {}
		if type(data.selectedIndices) == "table" then
			for _, idxStr in ipairs(data.selectedIndices) do
				local idxNum = tonumber(idxStr)
				if idxNum then state.selectedIndices[idxNum] = true end
			end
		end

		state.cueSlotsByUniv = deserializeUnivMap(data.cueSlotsByUniv)
		state.chaseSlotsByUniv = deserializeUnivMap(data.chaseSlotsByUniv)
		-- balikin steps CS (seq) yang di-skip normalizeSceneSlot
		for u, slots in pairs(state.chaseSlotsByUniv) do
			for sIdx, sl in pairs(slots) do
				local raw = data.chaseSlotsByUniv and data.chaseSlotsByUniv[tostring(u)] and data.chaseSlotsByUniv[tostring(u)][tostring(sIdx)]
				if type(raw) == "table" then
					if type(raw.seq) == "table" then sl.seq = normalizeSeq(raw.seq) end
					if type(raw.filter) == "table" then sl.filter = { dim = raw.filter.dim == true, color = raw.filter.color == true, effect = raw.filter.effect == true, gobo = raw.filter.gobo == true, prism = raw.filter.prism == true } end
					if type(raw.seqDur) == "number" then sl.seqDur = raw.seqDur end
					if type(raw.seqLoop) == "boolean" then sl.seqLoop = raw.seqLoop end
				end
			end
		end
		state.standbySlotsByUniv = deserializeUnivMap(data.standbySlotsByUniv)
		fn.ensureUniverse(1)
		fn.ensureUniverse(2)
	end

	fn.saveNowToDisk = function(): boolean
		local ok, res = pcall(function() return writePayloadToFile(AUTOSAVE_FILE, buildSnapshotPayload()) end)
		return ok and res == true
	end

	fn.markAutosaveDirty = function()
		state.autosaveDirty = true
		state.autosaveTimer = 0
	end

	fn.loadFromDisk = function(): boolean
		local okLoad, success = pcall(function()
			fn.refreshProjectSlotCatalog()
			local ok, data = readPayloadFromFile(AUTOSAVE_FILE)
			if not ok or not data then return false end
			applyDecodedPayload(data, nil, nil)
			return true
		end)
		return okLoad and success == true
	end

	fn.saveProjectSlot = function(slotIdx: number, rawLabel: string?): (boolean, string)
		local s = math.clamp(math.floor(slotIdx), 1, PROJECT_SLOT_COUNT)
		state.projectSlot = s
		state.projectName = cleanLabel(rawLabel, s)
		local payload = buildSnapshotPayload()
		local okSlot = writePayloadToFile(getProjectSlotFilePath(s), payload)
		writePayloadToFile(AUTOSAVE_FILE, payload)
		if okSlot then
			state.projectSlotMeta[s] = state.projectName
			return true, string.format("Saved P%02d (%s)", s, state.projectName)
		end
		return false, "Gagal save slot (File I/O dibatasi executor)"
	end

	fn.loadProjectSlot = function(slotIdx: number): (boolean, string)
		local s = math.clamp(math.floor(slotIdx), 1, PROJECT_SLOT_COUNT)
		local ok, data = readPayloadFromFile(getProjectSlotFilePath(s))
		if not ok or not data then
			return false, string.format("Slot P%02d kosong", s)
		end

		if fn.stopAllShapesInUniverse then
			fn.stopAllShapesInUniverse(1, false, true)
			fn.stopAllShapesInUniverse(2, false, true)
		end
		if fn.stopDimmerChase then
			fn.stopDimmerChase(false, true, true)
		end

		applyDecodedPayload(data, s, data.projectName)
		state.projectSlotMeta[s] = state.projectName
		writePayloadToFile(AUTOSAVE_FILE, buildSnapshotPayload())

		for u, list in pairs(state.patchedByUniv) do
			for _, item in ipairs(list) do
				if fn.applyCurrentRatiosToItem then
					fn.applyCurrentRatiosToItem(u, item, true)
				end
			end
		end
		if fn.flushAllDmxQueue then fn.flushAllDmxQueue() end
		if fn.refreshGridAndLabels then fn.refreshGridAndLabels() end
		return true, string.format("Loaded P%02d (%s)", s, state.projectName)
	end
end

do
	local function ensureUniverse(univ: number)
		if not state.patchedByUniv[univ] then state.patchedByUniv[univ] = {} end
		if not state.univBuffers[univ] then state.univBuffers[univ] = buffer.create(MAX_CHANNELS) end
		if not state.shapeSlotsByUniv[univ] then state.shapeSlotsByUniv[univ] = {} end
		if not state.cueSlotsByUniv[univ] then state.cueSlotsByUniv[univ] = {} end
		if not state.chaseSlotsByUniv[univ] then state.chaseSlotsByUniv[univ] = {} end
		if not state.standbySlotsByUniv[univ] then state.standbySlotsByUniv[univ] = {} end
	end
	fn.ensureUniverse = ensureUniverse
	ensureUniverse(1)
	ensureUniverse(2)

	local function isDmxRemote(obj: Instance): boolean
		return obj:IsA("RemoteEvent") or obj:IsA("UnreliableRemoteEvent")
	end

	local function getOwnCar(): Instance?
		local vehicles = Workspace:FindFirstChild("Vehicles")
		if not vehicles then return nil end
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
				if r and isDmxRemote(r) then return r, "CAR:" .. car.Name end
			end
			local rRs = ReplicatedStorage:FindFirstChild("UDP_DMXDATA", true)
			if rRs and isDmxRemote(rRs) then return rRs, "RS" end
			local rWs = Workspace:FindFirstChild("UDP_DMXDATA", true)
			if rWs and isDmxRemote(rWs) then return rWs, "WS" end
			return nil, "UDP_DMXDATA tidak ditemukan"
		end)
		if ok then return res, src end
		return nil, "Remote check skip"
	end
	fn.findUdpDmxRemote = findUdpDmxRemote

	state.remote, state.remoteSrc = findUdpDmxRemote()
	task.spawn(function()
		local vehicles = Workspace:FindFirstChild("Vehicles")
		if not state.remote then state.remote, state.remoteSrc = findUdpDmxRemote() end
		if vehicles then
			vehicles.ChildAdded:Connect(function()
				task.wait(0.15)
				local r, src = findUdpDmxRemote()
				if r then state.remote, state.remoteSrc = r, src end
			end)
		end
	end)

	fn.getShortTag = function(devType: string): string
		local s = string.lower(devType)
		if string.find(s, "clara", 1, true) then return "BM" end
		if string.find(s, "wallwasher", 1, true) then return "WW" end
		if string.find(s, "strobebar", 1, true) then return "SB" end
		if string.find(s, "strobe", 1, true) then return "ST" end
		if string.find(s, "parled", 1, true) then return "PL" end
		if string.find(s, "blinder", 1, true) then return "BL" end
		return string.upper(string.sub(devType, 1, 2))
	end

	fn.getProfile = function(devType: string): { [string]: any }
		return DEVICE_PROFILES[devType] or { Group = "Generic", Span = 8, Dimmer = 0 }
	end

	fn.isBeamFixture = function(item: any): boolean
		if not item or type(item.Profile) ~= "table" then return false end
		return item.Profile.Group == "MovingHead"
	end

	fn.getParamListForDevice = function(devType: string): { string }
		if DEVICE_PARAM_ORDER[devType] then return DEVICE_PARAM_ORDER[devType] end
		local prof = fn.getProfile(devType)
		local out = {}
		for key, val in pairs(prof) do
			if key ~= "Group" and key ~= "Span" and type(val) == "number" then table.insert(out, key) end
		end
		table.sort(out, function(a, b) return prof[a] < prof[b] end)
		return out
	end

	fn.getDimmerChannel = function(item: any): number?
		local off = item.Profile.Dimmer
		if type(off) == "number" then
			local ch = item.Address + off
			if ch >= 1 and ch <= MAX_CHANNELS then return ch end
		end
		return nil
	end

	fn.getFixtureCurrentRatio = function(univ: number, item: any, paramKey: string, fallbackRatio: number): number
		ensureUniverse(univ)
		local off = item.Profile[paramKey]
		if type(off) == "number" then
			local ch = item.Address + off
			if ch >= 1 and ch <= MAX_CHANNELS then return buffer.readu8(state.univBuffers[univ], ch - 1) / MAX_VALUE end
		end
		return fallbackRatio
	end
end

do
	local function fireDmxPacket(channel: number, val: number)
		if not state.remote then state.remote, state.remoteSrc = fn.findUdpDmxRemote() end
		if state.remote then
			local buf = buffer.create(3)
			buffer.writeu16(buf, 0, channel)
			buffer.writeu8(buf, 2, val)
			pcall(function() state.remote:FireServer(buf) end)
		end
	end

	local function enqueueDmxPacket(key: string, channel: number, val: number)
		if not state.txQueueData[key] then table.insert(state.txQueueOrder, key) end
		state.txQueueData[key] = { ch = channel, val = val }
	end

	fn.flushDmxQueue = function(maxCount: number)
		local sent = 0
		while state.txCursor <= #state.txQueueOrder and sent < maxCount do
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

	fn.flushAllDmxQueue = function()
		while #state.txQueueOrder >= state.txCursor do
			fn.flushDmxQueue(24)
			if #state.txQueueOrder >= state.txCursor then RunService.Heartbeat:Wait() end
		end
	end

	fn.sendChannelValue = function(univ: number, channel: number, rawVal: number, bypassThrottle: boolean?)
		local chNum = (type(channel) == "number") and channel or tonumber(channel)
		local vNum = (type(rawVal) == "number") and rawVal or tonumber(rawVal)
		if not chNum or not vNum then return end
		chNum = math.floor(chNum)
		if chNum < 1 or chNum > MAX_CHANNELS then return end
		local val = math.clamp(math.floor(vNum + 0.5), MIN_VALUE, MAX_VALUE)
		fn.ensureUniverse(univ)
		buffer.writeu8(state.univBuffers[univ], chNum - 1, val)

		local key = tostring(univ) .. ":" .. tostring(chNum)
		local now = os.clock()
		if bypassThrottle then enqueueDmxPacket(key, chNum, val); return end
		if state.lastSentVal[key] == val then return end
		if (now - (state.lastSendTime[key] or 0)) < SEND_THROTTLE then enqueueDmxPacket(key, chNum, val); return end
		state.lastSendTime[key] = now
		state.lastSentVal[key] = val
		state.txQueueData[key] = nil
		fireDmxPacket(chNum, val)
	end

	fn.ensureShutterOpenIfNeeded = function(_univ: number, _item: any, _dimmerVal: number, _bypassThrottle: boolean?) end

	fn.applyCurrentRatiosToItem = function(univ: number, item: any, bypassThrottle: boolean?)
		for key, offset in pairs(item.Profile) do
			if key ~= "Group" and key ~= "Span" and type(offset) == "number" then
				local ch = item.Address + offset
				if ch >= 1 and ch <= MAX_CHANNELS then
					local val = math.clamp(math.floor((state.paramRatios[key] or 0) * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
					fn.sendChannelValue(univ, ch, val, bypassThrottle)
				end
			end
		end
	end

	fn.getTargetFixtures = function(): ({ any }, boolean)
		local list = state.patchedByUniv[state.universe] or {}
		local targets = {}
		local explicitSelected = false
		for idx, isSel in pairs(state.selectedIndices) do
			if isSel and list[idx] then explicitSelected = true; table.insert(targets, list[idx]) end
		end
		if not explicitSelected then
			for _, item in ipairs(list) do table.insert(targets, item) end
		end
		return targets, explicitSelected
	end

	fn.summarizeTargetsAndDimmers = function(targets: { any }, explicitSelected: boolean): string
		local total = #targets
		if total == 0 then return "Target: 0 device • Dim: -" end
		local typeOrder, typeCounts, dimChList = {}, {}, {}
		for _, item in ipairs(targets) do
			if not typeCounts[item.Type] then typeCounts[item.Type] = 0; table.insert(typeOrder, item.Type) end
			typeCounts[item.Type] += 1
			local dimCh = fn.getDimmerChannel(item)
			table.insert(dimChList, dimCh and ("#" .. tostring(item.Index) .. ":Ch" .. tostring(dimCh)) or ("#" .. tostring(item.Index) .. ":NoDim"))
		end
		local devParts = {}
		for _, devName in ipairs(typeOrder) do table.insert(devParts, tostring(typeCounts[devName]) .. "x " .. fn.getShortTag(devName)) end
		return string.format("%s(%d): %s | Dim [%s]", explicitSelected and "Sel" or "All", total, table.concat(devParts, "+"), table.concat(dimChList, ","))
	end
end

-- Chase Jobs Engine
do
	fn.setLiveStatus = function(msg: string)
		state.lastActionLabel = msg
		if state.ui.mainStatusLabel then state.ui.mainStatusLabel.Text = msg end
	end
	fn.cancelCueTransition = function()
		state.cueTransition.active = false
		state.cueTransition.pendingSnap = nil
		state.cueTransition.skipChannels = {}
	end
	fn.cancelDimmerBrake = function() state.dimmerBrakeToken += 1 end
	fn.bumpChaseSession = function(): number state.chaseSession += 1; return state.chaseSession end

	local chaseJobs: { [number]: any } = {}
	local nextChaseJobId = 0
	local fixtureChaseOwner: { [number]: number } = {}

	fn.hasActiveChaseJobs = function(): boolean
		for _, job in pairs(chaseJobs) do
			if job and job.running then return true end
		end
		return false
	end

	fn.syncChaseUiState = function()
		local anyActive = fn.hasActiveChaseJobs()
		state.chaseRunning = anyActive
		if not anyActive then state.activeChaseSlot = nil end
		if state.ui.chaseToggleBtn then
			if anyActive then
				state.ui.chaseToggleBtn.Text = "STOP"
				state.ui.chaseToggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 50)
			else
				state.ui.chaseToggleBtn.Text = "CHASE"
				state.ui.chaseToggleBtn.BackgroundColor3 = Color3.fromRGB(42, 95, 65)
			end
		end
	end

	local function clearDimmerQueueForTargets(univ: number, targets: { any })
		local dropKeys: { [string]: boolean } = {}
		for _, item in ipairs(targets) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh then dropKeys[tostring(univ) .. ":" .. tostring(dimCh)] = true end
		end
		if next(dropKeys) == nil then return end

		local newOrder: { string } = {}
		for i = state.txCursor, #state.txQueueOrder do
			local key = state.txQueueOrder[i]
			if dropKeys[key] then state.txQueueData[key] = nil
			elseif state.txQueueData[key] then table.insert(newOrder, key) end
		end
		state.txQueueOrder = newOrder
		state.txCursor = 1
	end

	fn.brakeDimmerPakem = function(univ: number, targets: { any }, duration: number?, toHome: boolean?)
		fn.cancelDimmerBrake()
		state.dimmerBrakeToken += 1
		local myToken = state.dimmerBrakeToken
		local dur = math.max(0.05, duration or BRAKE_DURATION)
		fn.ensureUniverse(univ)
		clearDimmerQueueForTargets(univ, targets)

		local buf = state.univBuffers[univ]
		local startMap, targetMap = {}, {}
		for _, item in ipairs(targets) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh then
				startMap[dimCh] = buffer.readu8(buf, dimCh - 1)
				if toHome then
					targetMap[dimCh] = (state.dimmerHome and state.dimmerHome[tostring(univ) .. ":" .. tostring(dimCh)]) or MAX_VALUE
				else
					targetMap[dimCh] = 0
				end
			end
		end
		task.spawn(function()
			local elapsed = 0
			while elapsed < dur do
				if state.dimmerBrakeToken ~= myToken then return end
				elapsed += RunService.Heartbeat:Wait()
				local t = math.clamp(elapsed / dur, 0, 1)
				local eased = 1 - (1 - t) ^ 2.2
				for ch, s in pairs(startMap) do
					fn.sendChannelValue(univ, ch, s + (targetMap[ch] - s) * eased, true)
				end
			end
			if state.dimmerBrakeToken ~= myToken then return end
			clearDimmerQueueForTargets(univ, targets)
			local lastVal = 0
			for _, item in ipairs(targets) do
				local dimCh = fn.getDimmerChannel(item)
				if dimCh then
					state.lastSentVal[tostring(univ) .. ":" .. tostring(dimCh)] = nil
					lastVal = targetMap[dimCh]
					fn.sendChannelValue(univ, dimCh, targetMap[dimCh], true)
				end
			end
			fn.flushAllDmxQueue()
			state.paramRatios.Dimmer = lastVal / MAX_VALUE
			if fn.syncParamAndFader then fn.syncParamAndFader() end
		end)
	end

	local function brakeDetachedFixture(univ: number, item: any)
		if not item then return end
		local dimCh = fn.getDimmerChannel(item)
		if not dimCh then return end
		fn.ensureUniverse(univ)
		local key = tostring(univ) .. ":" .. tostring(dimCh)
		state.txQueueData[key] = nil
		state.lastSentVal[key] = nil
		fn.sendChannelValue(univ, dimCh, 0, true)
	end

	local function detachFixtureFromOldJob(fixtureIdx: number, brakeDetached: boolean?)
		local oldJobId = fixtureChaseOwner[fixtureIdx]
		if not oldJobId then return end
		local oldJob = chaseJobs[oldJobId]
		fixtureChaseOwner[fixtureIdx] = nil
		if oldJob and oldJob.targets then
			for i = #oldJob.targets, 1, -1 do
				local entry = oldJob.targets[i]
				if entry and entry.item and entry.item.Index == fixtureIdx then
					local detachedItem = entry.item
					local detachedUniv = oldJob.univ or state.universe
					table.remove(oldJob.targets, i)
					if brakeDetached then brakeDetachedFixture(detachedUniv, detachedItem) end
				end
			end
			if #oldJob.targets == 0 then
				oldJob.running = false
				if oldJob.thread then
					pcall(task.cancel, oldJob.thread)
					oldJob.thread = nil
				end
				chaseJobs[oldJobId] = nil
			end
		end
	end

	local function mapReverse(n: number, idx: number, rev: boolean?): number
		if rev and n > 0 then return n - idx + 1 end
		return idx
	end

	local function getStepDimmerMap(n: number, step: number, mode: string, peak: number, reverse: boolean?): ({ [number]: number }, string)
		local dimMap: { [number]: number } = {}
		if n <= 0 then return dimMap, "Kosong" end
		if mode == "Blink" then
			for i = 1, n do dimMap[i] = peak end
			return dimMap, "ALL-PULSE"
		elseif mode == "Conv" then
			local pairsCount = math.ceil(n / 2)
			local p = ((step - 1) % pairsCount) + 1
			local lIdx, rIdx = p, n - p + 1
			dimMap[lIdx], dimMap[rIdx] = peak, peak
			return dimMap, (lIdx == rIdx) and ("Mid#" .. tostring(lIdx)) or ("#" .. tostring(lIdx) .. "&" .. tostring(rIdx) .. "->Mid")
		elseif mode == "Counter" then
			local pairsCount = math.ceil(n / 2)
			if pairsCount == 1 then dimMap[1] = peak; return dimMap, "#1" end
			local period = (pairsCount * 2) - 2
			local pos = (step - 1) % period
			local p = (pos < pairsCount) and (pos + 1) or ((period - pos) + 1)
			local lIdx, rIdx = p, n - p + 1
			dimMap[lIdx], dimMap[rIdx] = peak, peak
			return dimMap, (lIdx == rIdx) and ("Mid#" .. tostring(lIdx)) or ("#" .. tostring(lIdx) .. "&" .. tostring(rIdx))
		elseif mode == "Flow" then
			local rawHead = ((step - 1) % n) + 1
			local head = mapReverse(n, rawHead, reverse)
			local tail1 = mapReverse(n, ((rawHead - 2) % n) + 1, reverse)
			local tail2 = mapReverse(n, ((rawHead - 3) % n) + 1, reverse)
			dimMap[head] = peak
			if n >= 2 then dimMap[tail1] = peak end
			if n >= 3 then dimMap[tail2] = peak end
			return dimMap, "FLOW#" .. tostring(head)
		elseif mode == "Alt" then
			local oddTurn = (step % 2 == 1)
			if reverse then oddTurn = not oddTurn end
			for i = 1, n do
				if ((i % 2 == 1) == oddTurn) then dimMap[i] = peak end
			end
			return dimMap, oddTurn and "ODD" or "EVEN"
		end
		local rawIdx = ((step - 1) % n) + 1
		local idx = mapReverse(n, rawIdx, reverse)
		dimMap[idx] = peak
		return dimMap, (reverse and "REV#" or "FWD#") .. tostring(idx)
	end

	-- Chase jalan paralel per jenis device (beam, wallwasher, strobo, dst).
	-- Tiap grup punya urutan step sendiri, jadi tidak nunggu grup sebelumnya.
	local function getStepDimmerMapPerDevice(targets: { any }, step: number, mode: string, peak: number, reverse: boolean?, turn: boolean?): ({ [number]: number }, string)
		if turn then
			local tgroups: { [string]: { number } } = {}
			local torder: { string } = {}
			for i, entry in ipairs(targets) do
				local grp = (entry.item and entry.item.Profile and entry.item.Profile.Group) or "?"
				if not tgroups[grp] then
					tgroups[grp] = {}
					table.insert(torder, grp)
				end
				table.insert(tgroups[grp], i)
			end
			local out: { [number]: number } = {}
			if #torder == 0 then return out, "Kosong" end
			local active = ((step - 1) % #torder) + 1
			local inner = math.floor((step - 1) / #torder) + 1
			local idxs = tgroups[torder[active]]
			local sub, lab = getStepDimmerMap(#idxs, inner, mode, peak, reverse)
			for k, gi in ipairs(idxs) do
				if sub[k] then out[gi] = sub[k] end
			end
			return out, "GILIR " .. torder[active] .. " " .. lab
		end
		local groups: { [string]: { number } } = {}
		local order: { string } = {}
		for i, entry in ipairs(targets) do
			local grp = (entry.item and entry.item.Profile and entry.item.Profile.Group) or "?"
			if not groups[grp] then
				groups[grp] = {}
				table.insert(order, grp)
			end
			table.insert(groups[grp], i)
		end
		local out: { [number]: number } = {}
		local label = "Kosong"
		for _, grp in ipairs(order) do
			local idxs = groups[grp]
			local sub, lab = getStepDimmerMap(#idxs, step, mode, peak, reverse)
			label = lab
			for k, gi in ipairs(idxs) do
				if sub[k] then out[gi] = sub[k] end
			end
		end
		return out, label
	end

	fn.startDimmerChase = function(forcePulse: boolean?)
		fn.cancelDimmerBrake()
		fn.bumpChaseSession()
		if forcePulse ~= nil then state.chasePulseMode = forcePulse end
		state.chaseModeIdx = resolveChaseModeIdx(state.chaseModeIdx, 1)

		local univ = state.universe
		local targets, explicitSel = fn.getTargetFixtures()
		local dimmerTargets = {}
		for _, item in ipairs(targets) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh then table.insert(dimmerTargets, { item = item, ch = dimCh }) end
		end

		if #dimmerTargets == 0 then
			if state.ui.chaseStatusLabel then state.ui.chaseStatusLabel.Text = "Chase: Tidak ada Dimmer di target" end
			fn.syncChaseUiState()
			return
		end

		fn.ensureUniverse(univ)
		state.dimmerHome = state.dimmerHome or {}
		local buf = state.univBuffers[univ]
		for _, entry in ipairs(dimmerTargets) do
			local key = tostring(univ) .. ":" .. tostring(entry.ch)
			if state.dimmerHome[key] == nil then
				local cur = buffer.readu8(buf, entry.ch - 1)
				state.dimmerHome[key] = (cur > 0) and cur or MAX_VALUE
			end
		end

		for _, entry in ipairs(dimmerTargets) do detachFixtureFromOldJob(entry.item.Index, true) end

		nextChaseJobId += 1
		local jobId = nextChaseJobId
		local job = {
			id = jobId, univ = univ, running = true, modeIdx = state.chaseModeIdx,
			stepDelay = state.chaseStepDelay, peakDimmer = state.chasePeakDimmer,
			pulseMode = state.chasePulseMode, reverse = state.chaseReverse, turn = state.chaseTurn,
			targets = dimmerTargets, thread = nil,
		}
		chaseJobs[jobId] = job
		for _, entry in ipairs(job.targets) do fixtureChaseOwner[entry.item.Index] = jobId end
		fn.syncChaseUiState()

		job.thread = task.spawn(function()
			local step = 1
			while job.running and chaseJobs[job.id] == job do
				local n = #job.targets
				local mode = CHASE_MODES[job.modeIdx] or "Chase"
				if n > 0 then
					local dimMap, labelHit = getStepDimmerMapPerDevice(job.targets, step, mode, job.peakDimmer, job.reverse, job.turn)
					for i, entry in ipairs(job.targets) do
						if not job.running or chaseJobs[job.id] ~= job then return end
						local targetDim = dimMap[i] or 0
						if targetDim > 0 then fn.ensureShutterOpenIfNeeded(job.univ, entry.item, targetDim, false) end
						fn.sendChannelValue(job.univ, entry.ch, targetDim, false)
					end
					if job.pulseMode or mode == "Blink" then
						task.wait(math.max(0.015, math.min(0.04, job.stepDelay * 0.3)))
						for _, entry in ipairs(job.targets) do
							if not job.running or chaseJobs[job.id] ~= job then return end
							fn.sendChannelValue(job.univ, entry.ch, 0, false)
						end
					end
					step += 1
					if state.ui.chaseStatusLabel then
						state.ui.chaseStatusLabel.Text = string.format("%s %s (%s/%d) • %.2fs", mode, labelHit, explicitSel and "Sel" or "All", n, job.stepDelay)
					end
				else
					break
				end
				local elapsed, targetDelay = 0, math.max(0.02, job.stepDelay)
				while elapsed < targetDelay do
					if not job.running or chaseJobs[job.id] ~= job then return end
					local dt = math.min(0.02, targetDelay - elapsed)
					task.wait(dt)
					elapsed += dt
				end
			end
			job.running = false
			chaseJobs[job.id] = nil
			fn.syncChaseUiState()
		end)
	end

	fn.syncRunningChaseSpeed = function()
		for _, job in pairs(chaseJobs) do
			if job and job.running then
				job.stepDelay = state.chaseStepDelay
			end
		end
	end

	fn.stopDimmerChase = function(zeroTargets: boolean?, immediateCut: boolean?, stopAllJobs: boolean?)
		fn.bumpChaseSession()
		local targets, explicitSel = fn.getTargetFixtures()
		local stoppedItems, seenIdx = {}, {}

		if explicitSel and not stopAllJobs then
			for _, item in ipairs(targets) do
				if fixtureChaseOwner[item.Index] then
					detachFixtureFromOldJob(item.Index, false)
					if not seenIdx[item.Index] then
						seenIdx[item.Index] = true
						table.insert(stoppedItems, item)
					end
				end
			end
		else
			for jobId, job in pairs(chaseJobs) do
				if job then
					job.running = false
					if job.thread then
						pcall(task.cancel, job.thread)
						job.thread = nil
					end
					for _, entry in ipairs(job.targets or {}) do
						if entry and entry.item and not seenIdx[entry.item.Index] then
							seenIdx[entry.item.Index] = true
							table.insert(stoppedItems, entry.item)
						end
					end
				end
				chaseJobs[jobId] = nil
			end
			table.clear(fixtureChaseOwner)
		end

		fn.syncChaseUiState()

		if #stoppedItems > 0 then
			if zeroTargets then
				if immediateCut then
					fn.cancelDimmerBrake()
					clearDimmerQueueForTargets(state.universe, stoppedItems)
					for _, item in ipairs(stoppedItems) do
						local dimCh = fn.getDimmerChannel(item)
						if dimCh then
							state.lastSentVal[tostring(state.universe) .. ":" .. tostring(dimCh)] = nil
							fn.sendChannelValue(state.universe, dimCh, 0, true)
						end
					end
					fn.flushAllDmxQueue()
				else
					fn.brakeDimmerPakem(state.universe, stoppedItems, BRAKE_DURATION, true)
				end
			else
				clearDimmerQueueForTargets(state.universe, stoppedItems)
			end
		end

		if state.ui.chaseStatusLabel then
			local tList, eSel = fn.getTargetFixtures()
			local modeLabel = CHASE_MODES[resolveChaseModeIdx(state.chaseModeIdx, 1)] or "Chase"
			state.ui.chaseStatusLabel.Text = modeLabel .. " OFF • " .. fn.summarizeTargetsAndDimmers(tList, eSel)
		end
	end
end

-- Shape Engine
do
	local function evalShape(shapeName: string, theta: number, sizeVal: number): (number, number)
		local amp = (sizeVal * 0.5) / MAX_VALUE
		if shapeName == "Circle" then return math.cos(theta) * amp, math.sin(theta) * amp end
		if shapeName == "Figure8" then return math.sin(theta) * amp, math.sin(theta * 2) * (amp * 0.75) end
		if shapeName == "Wave" then return math.sin(theta) * amp, math.cos(theta * 0.5) * (amp * 0.35) end
		if shapeName == "Scissor" then return math.sin(theta) * amp, 0 end
		if shapeName == "TiltSine" then return 0, math.sin(theta) * amp end
			return math.sin(theta) * amp, 0
	end

	local function write16(univ: number, item: any, cKey: string, fKey: string, ratio: number, bypass: boolean?, skipFine: boolean?)
		local scaled = math.clamp(ratio, 0, 1) * MAX_VALUE
		local coarse = math.clamp(math.floor(scaled), MIN_VALUE, MAX_VALUE)
		if type(item.Profile[cKey]) == "number" then
			fn.sendChannelValue(univ, item.Address + item.Profile[cKey], coarse, bypass)
		end
		if not skipFine and type(item.Profile[fKey]) == "number" then
			local frac = math.clamp(scaled - coarse, 0, 0.9999)
			local fine = math.clamp(math.floor(frac * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
			fn.sendChannelValue(univ, item.Address + item.Profile[fKey], fine, bypass)
		end
	end

	fn.restoreShapeBase = function(univ: number, item: any, slot: any, bypass: boolean?)
		local bPan = math.clamp((slot and slot.basePan) or DEFAULT_BASE_PAN_RATIO, 0, 1)
		local bTilt = math.clamp((slot and slot.baseTilt) or DEFAULT_BASE_TILT_RATIO, 0, 1)
		if type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number" then write16(univ, item, "Pan", "PanFine", bPan, bypass, false) end
		if type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number" then write16(univ, item, "Tilt", "TiltFine", bTilt, bypass, false) end
	end

	local function getSpreadOffsetRad(univ: number, item: any, slot: any): number
		local slots = state.shapeSlotsByUniv[univ] or {}
		local activeOrder = {}
		for _, fItem in ipairs(state.patchedByUniv[univ] or {}) do
			local fSlot = slots[fItem.Index]
			if fSlot and fSlot.running and fSlot.shapeName == slot.shapeName then
				table.insert(activeOrder, fItem.Index)
			end
		end

		local count = #activeOrder
		if count <= 1 then return 0 end

		local posIdx = 0
		for i, fIdx in ipairs(activeOrder) do
			if fIdx == item.Index then posIdx = i - 1; break end
		end

		local totalSpreadRad = math.rad(math.clamp(slot.spread, 0, SPREAD_MAX_DEG))
		local stepRad = totalSpreadRad / count
		local dir = slot.reverse and -1 or 1
		return posIdx * stepRad * dir
	end

	fn.writeSlotFrame = function(univ: number, item: any, slot: any, scale: number, bypass: boolean?, skipFine: boolean?)
		local hasPan = type(item.Profile.Pan) == "number" or type(item.Profile.PanFine) == "number"
		local hasTilt = type(item.Profile.Tilt) == "number" or type(item.Profile.TiltFine) == "number"
		if not (hasPan or hasTilt) then return end

		local theta = slot.phase + getSpreadOffsetRad(univ, item, slot)
		local dPan, dTilt = evalShape(slot.shapeName, theta, slot.size * math.clamp(scale, 0, 1))
		if slot.shapeName == "Scissor" and item.Index % 2 == 0 then dPan = -dPan end
		if hasPan then write16(univ, item, "Pan", "PanFine", slot.basePan + dPan, bypass, skipFine) end
		if hasTilt then write16(univ, item, "Tilt", "TiltFine", slot.baseTilt + dTilt, bypass, skipFine) end
	end

	fn.refreshSpreadUI = function()
		local sp = math.clamp(math.floor(state.shapeSpread + 0.5), 0, SPREAD_MAX_DEG)
		state.shapeSpread = sp
		if state.ui.shapeSpreadLabel then state.ui.shapeSpreadLabel.Text = "Spr:" .. tostring(sp) .. "°" end
		if state.ui.spreadFill then state.ui.spreadFill.Size = UDim2.new(sp / SPREAD_MAX_DEG, 0, 1, 0) end
		if state.ui.spreadVal then state.ui.spreadVal.Text = tostring(sp) .. "°" end
	end

	fn.refreshShapeUI = function()
		local targets = fn.getTargetFixtures()
		local anyRun, anyStop, allRun = false, false, (#targets > 0)
		local slots = state.shapeSlotsByUniv[state.universe] or {}
		for _, item in ipairs(targets) do
			local s = slots[item.Index]
			if s and s.running then anyRun = true; if s.stopping then anyStop = true end else allRun = false end
		end
		if state.ui.shapeToggleBtn then
			if anyStop then state.ui.shapeToggleBtn.Text = "REM PAKEM..."; state.ui.shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(190, 115, 35)
			elseif allRun then state.ui.shapeToggleBtn.Text = "ON • STOP"; state.ui.shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 50)
			elseif anyRun then state.ui.shapeToggleBtn.Text = "+ TIMPA"; state.ui.shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(62, 118, 178)
			else state.ui.shapeToggleBtn.Text = "OFF • SHAPE"; state.ui.shapeToggleBtn.BackgroundColor3 = Color3.fromRGB(52, 84, 148) end
		end
		if state.ui.shapeTypeBtn then state.ui.shapeTypeBtn.Text = SHAPE_TYPES[state.shapeTypeIdx] or "Circle" end
		if state.ui.shapeDirBtn then
			state.ui.shapeDirBtn.Text = state.shapeReverse and "REV ◀" or "FWD ▶"
			state.ui.shapeDirBtn.BackgroundColor3 = state.shapeReverse and Color3.fromRGB(110, 56, 36) or Color3.fromRGB(34, 62, 52)
		end
		if state.ui.shapeSizeLabel then state.ui.shapeSizeLabel.Text = "Size:" .. tostring(state.shapeSize) end
		if state.ui.shapeSpeedLabel then state.ui.shapeSpeedLabel.Text = string.format("%.2fx", state.shapeSpeed) end
		fn.refreshSpreadUI()
	end

	fn.stopAllShapesInUniverse = function(univ: number, restoreOnStop: boolean?, immediateCut: boolean?)
		fn.ensureUniverse(univ)
		local slots = state.shapeSlotsByUniv[univ]
		local wantRestore = (restoreOnStop ~= false)
		for _, item in ipairs(state.patchedByUniv[univ] or {}) do
			local s = slots[item.Index]
			if s and s.running then
				if immediateCut then
					s.running, s.stopping = false, false
					if wantRestore then fn.restoreShapeBase(univ, item, s, true) end
				else
					s.stopping, s.stopElapsed, s.stopDuration, s.restoreOnStop = true, 0, BRAKE_DURATION, wantRestore
				end
			end
		end
		fn.refreshShapeUI()
	end

	fn.applyOrToggleTargetsShape = function(forceTurnOff: boolean?, restoreOnStop: boolean?)
		local univ = state.universe
		fn.ensureUniverse(univ)
		local slots = state.shapeSlotsByUniv[univ]
		local targets = fn.getTargetFixtures()
		local wantRestore = (restoreOnStop ~= false)
		local activeRun, activeStop = (#targets > 0), false
		for _, item in ipairs(targets) do
			local s = slots[item.Index]
			if not (s and s.running and not s.stopping) then activeRun = false end
			if s and s.running and s.stopping then activeStop = true end
		end
		if activeStop then fn.setLiveStatus("Tunggu rem pakem selesai..."); return end
		if forceTurnOff or activeRun then
			for _, item in ipairs(targets) do
				local s = slots[item.Index]
				if s and s.running then s.stopping, s.stopElapsed, s.stopDuration, s.restoreOnStop = true, 0, BRAKE_DURATION, wantRestore end
			end
			fn.refreshShapeUI()
			fn.setLiveStatus("Shape Rem Pakem...")
			return
		end
		local sName = SHAPE_TYPES[state.shapeTypeIdx] or "Circle"
		for _, item in ipairs(targets) do
			local prev = slots[item.Index]
			local aPan = fn.getFixtureCurrentRatio(univ, item, "Pan", state.paramRatios.Pan or DEFAULT_BASE_PAN_RATIO)
			local aTilt = fn.getFixtureCurrentRatio(univ, item, "Tilt", state.paramRatios.Tilt or DEFAULT_BASE_TILT_RATIO)
			local slot = {
				running = true, stopping = false, stopElapsed = 0, stopDuration = BRAKE_DURATION, restoreOnStop = wantRestore,
				shapeName = sName, reverse = state.shapeReverse, size = state.shapeSize, speed = state.shapeSpeed,
				spread = state.shapeSpread, phase = 0,
				basePan = (prev and prev.running) and prev.basePan or aPan,
				baseTilt = (prev and prev.running) and prev.baseTilt or aTilt,
			}
			slots[item.Index] = slot
		end
		for _, item in ipairs(targets) do
			local slot = slots[item.Index]
			if slot and slot.running then fn.writeSlotFrame(univ, item, slot, 1, true, true) end
		end
		fn.flushDmxQueue(64)
		fn.setLiveStatus("Shape ON • " .. sName)
		fn.refreshShapeUI()
	end
end

do
	local function buildShapeSlotsFromSnapshot(univ: number, snap: any): { [number]: any }
		local rebuilt = {}
		local normMap = normalizeNumberKeyMap(snap and snap.shapeSnapshots)
		for numIdx, sSnap in pairs(normMap) do
			if type(numIdx) == "number" and type(sSnap) == "table" and sSnap.running then
				rebuilt[numIdx] = {
					running = true, stopping = false, stopElapsed = 0, stopDuration = BRAKE_DURATION, restoreOnStop = true,
					shapeName = sSnap.shapeName or SHAPE_TYPES[state.shapeTypeIdx] or "Circle",
					reverse = sSnap.reverse == true, size = sSnap.size or state.shapeSize,
					speed = sSnap.speed or state.shapeSpeed, spread = sSnap.spread or state.shapeSpread,
					phase = sSnap.phase or 0, basePan = sSnap.basePan or DEFAULT_BASE_PAN_RATIO,
					baseTilt = sSnap.baseTilt or DEFAULT_BASE_TILT_RATIO,
				}
			end
		end
		return rebuilt
	end

	local function collectPanTiltSkipChannels(univ: number, shapeMap: { [number]: any }): { [number]: boolean }
		local skip = {}
		local list = state.patchedByUniv[univ] or {}
		for idx, slot in pairs(shapeMap) do
			local item = list[idx]
			if item and slot and slot.running then
				for _, axisKey in ipairs({ "Pan", "PanFine", "Tilt", "TiltFine" }) do
					local off = item.Profile[axisKey]
					if type(off) == "number" then skip[item.Address + off] = true end
				end
			end
		end
		return skip
	end

	local function finalizeCue(univ: number, snap: any)
		fn.ensureUniverse(univ)
		fn.stopDimmerChase(false, true, true)
		local rebuiltShapes = buildShapeSlotsFromSnapshot(univ, snap)
		local skipCh = collectPanTiltSkipChannels(univ, rebuiltShapes)
		local chMap = normalizeNumberKeyMap(snap and snap.channelValues)
		local list = state.patchedByUniv[univ] or {}

		local priorityCh = {}
		for _, item in ipairs(list) do
			if type(item.Profile.Dimmer) == "number" then
				local dCh = item.Address + item.Profile.Dimmer
				priorityCh[dCh] = true
				if chMap[dCh] ~= nil and not skipCh[dCh] then fn.sendChannelValue(univ, dCh, chMap[dCh], true) end
			end
			if type(item.Profile.Shutter) == "number" then
				local sCh = item.Address + item.Profile.Shutter
				priorityCh[sCh] = true
				if chMap[sCh] ~= nil and not skipCh[sCh] then fn.sendChannelValue(univ, sCh, chMap[sCh], true) end
			end
		end

		for ch, val in pairs(chMap) do
			if type(ch) == "number" and ch >= 1 and ch <= MAX_CHANNELS then
				if not skipCh[ch] and not priorityCh[ch] then fn.sendChannelValue(univ, ch, val, true) end
			end
		end

		state.shapeSlotsByUniv[univ] = rebuiltShapes
		for idx, copySlot in pairs(state.shapeSlotsByUniv[univ]) do
			if copySlot and copySlot.running and list[idx] then fn.writeSlotFrame(univ, list[idx], copySlot, 1, true, false) end
		end

		state.chaseModeIdx = resolveChaseModeIdx(snap and snap.chaseModeIdx, state.chaseModeIdx)
		state.chaseStepDelay = (snap and snap.chaseStepDelay) or state.chaseStepDelay
		state.chasePeakDimmer = (snap and snap.chasePeakDimmer) or state.chasePeakDimmer
		if snap and snap.chaseRunning == true then fn.startDimmerChase(false) end

		task.spawn(function()
			fn.flushAllDmxQueue()
			if fn.refreshShapeUI then fn.refreshShapeUI() end
		end)
	end

	local function stepCue(dt: number)
		local tr = state.cueTransition
		if not tr or not tr.active then return end
		tr.elapsed += dt
		local t = math.clamp(tr.elapsed / math.max(0.05, tr.duration), 0, 1)
		local eased = t * t * (3 - 2 * t)
		for ch, targetVal in pairs(tr.targetVals) do
			if not (tr.skipChannels and tr.skipChannels[ch]) then
				local sVal = tr.startVals[ch]
				if type(sVal) ~= "number" then sVal = targetVal end
				fn.sendChannelValue(tr.univ, ch, sVal + ((targetVal - sVal) * eased), false)
			end
		end
		if t >= 1 then
			local pending, tUniv = tr.pendingSnap, tr.univ
			tr.active, tr.pendingSnap, tr.skipChannels = false, nil, {}
			if pending then finalizeCue(tUniv, pending) end
		end
	end

	RunService.Heartbeat:Connect(function(dt: number)
		fn.flushDmxQueue(MAX_PACKETS_PER_FRAME)
		stepCue(dt)

		if state.autosaveDirty then
			state.autosaveTimer += dt
			if state.autosaveTimer >= AUTOSAVE_DEBOUNCE then
				state.autosaveDirty = false
				state.autosaveTimer = 0
				fn.saveNowToDisk()
			end
		end

		state.shapeAccum += dt
		if state.shapeAccum < 0.033 then return end
		local stepDt = state.shapeAccum
		state.shapeAccum = 0

		local useSplitGroups = (state.shapeSpread or 0) > 0
		state.shapeFrame = (state.shapeFrame or 0) + 1
		local GROUP_SIZE = 12
		local groupIdx = state.shapeFrame % 2
		local dtMul = useSplitGroups and 2 or 1

		for univ, list in pairs(state.patchedByUniv) do
			local slots = state.shapeSlotsByUniv[univ]
			if slots then
				for _, item in ipairs(list) do
					local slot = slots[item.Index]
					if slot and slot.running then
						local allowThisTick = true
						if useSplitGroups and (slot.spread or 0) > 0 then
							local inGroupB = item.Index > GROUP_SIZE
							allowThisTick = ((groupIdx == 0) ~= inGroupB)
						end
						if allowThisTick then
							local dir = slot.reverse and -1 or 1
							if slot.stopping then
								slot.stopElapsed += stepDt * dtMul
								local t = math.clamp(slot.stopElapsed / math.max(0.05, slot.stopDuration), 0, 1)
								if t >= 1 then
									slot.running, slot.stopping = false, false
									if slot.restoreOnStop then fn.restoreShapeBase(univ, item, slot, true) end
								else
									slot.phase = (slot.phase + stepDt * dtMul * slot.speed * ((1 - t) ^ 2) * math.pi * 2 * dir) % (math.pi * 2)
									fn.writeSlotFrame(univ, item, slot, (1 - t) ^ 3, false, true)
								end
							else
								slot.phase = (slot.phase + stepDt * dtMul * slot.speed * math.pi * 2 * dir) % (math.pi * 2)
								fn.writeSlotFrame(univ, item, slot, 1, false, true)
							end
						end
					end
				end
			end
		end
	end)

	fn.applySceneSnapshot = function(univ: number, snap: any, durSec: number?)
		fn.ensureUniverse(univ)
		local cleanSnap = normalizeSceneSlot(snap)
		if not cleanSnap then return end

		local dur = (type(durSec) == "number") and durSec or CUE_TRANSITION_DURATION
		if dur <= 0 then
			fn.cancelCueTransition()
			fn.stopAllShapesInUniverse(univ, false, true)
			finalizeCue(univ, cleanSnap)
			return
		end

		fn.stopAllShapesInUniverse(univ, false, true)
		local rebuiltShapes = buildShapeSlotsFromSnapshot(univ, cleanSnap)
		local skipCh = collectPanTiltSkipChannels(univ, rebuiltShapes)
		state.shapeSlotsByUniv[univ] = rebuiltShapes

		local list = state.patchedByUniv[univ] or {}
		for idx, copySlot in pairs(state.shapeSlotsByUniv[univ]) do
			if copySlot and copySlot.running and list[idx] then fn.writeSlotFrame(univ, list[idx], copySlot, 1, true, false) end
		end

		local INSTANT_KEYS = { "Color", "Effect", "Effect2", "Speed", "Shutter", "Gobo", "Prism", "PrismRot" }
		local instantCh = {}
		for _, item in ipairs(list) do
			for _, key in ipairs(INSTANT_KEYS) do
				local off = item.Profile[key]
				if type(off) == "number" then instantCh[item.Address + off] = true end
			end
		end

		local buf = state.univBuffers[univ]
		local sVals, tVals = {}, {}
		for ch, tVal in pairs(cleanSnap.channelValues or {}) do
			if type(ch) == "number" and ch >= 1 and ch <= MAX_CHANNELS and not skipCh[ch] then
				if instantCh[ch] then
					fn.sendChannelValue(univ, ch, tVal, true)
				else
					sVals[ch] = buffer.readu8(buf, ch - 1)
					tVals[ch] = tVal
				end
			end
		end
		fn.flushDmxQueue(64)

		state.cueTransition = {
			active = true, univ = univ, elapsed = 0, duration = dur,
			startVals = sVals, targetVals = tVals, skipChannels = skipCh, pendingSnap = cleanSnap,
		}
		if fn.refreshShapeUI then fn.refreshShapeUI() end
	end

	fn.stopActiveCue = function(univ: number, snap: any)
		fn.ensureUniverse(univ)
		fn.cancelCueTransition()
		fn.stopDimmerChase(false, true, true)
		fn.stopAllShapesInUniverse(univ, true, false)
		local list = state.patchedByUniv[univ] or {}
		if #list > 0 then fn.brakeDimmerPakem(univ, list, BRAKE_DURATION) end
		state.paramRatios.Dimmer, state.paramRatios.Shutter = 0, 0
		state.paramRatios.Pan, state.paramRatios.Tilt = DEFAULT_BASE_PAN_RATIO, DEFAULT_BASE_TILT_RATIO
		local dPan = math.clamp(math.floor(DEFAULT_BASE_PAN_RATIO * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
		local dTilt = math.clamp(math.floor(DEFAULT_BASE_TILT_RATIO * MAX_VALUE + 0.5), MIN_VALUE, MAX_VALUE)
		for _, item in ipairs(list) do
			if type(item.Profile.Shutter) == "number" then fn.sendChannelValue(univ, item.Address + item.Profile.Shutter, 0, true) end
			if type(item.Profile.Pan) == "number" then fn.sendChannelValue(univ, item.Address + item.Profile.Pan, dPan, true) end
			if type(item.Profile.Tilt) == "number" then fn.sendChannelValue(univ, item.Address + item.Profile.Tilt, dTilt, true) end
		end
		local chMap = normalizeNumberKeyMap(snap and snap.channelValues)
		for ch, val in pairs(chMap) do
			if type(ch) == "number" and ch >= 1 and ch <= MAX_CHANNELS and val ~= 0 then
				fn.sendChannelValue(univ, ch, 0, true)
			end
		end
		fn.flushAllDmxQueue()
		state.activeCueSlot = nil
		if fn.syncParamAndFader then fn.syncParamAndFader() end
	end
end

local loadedAutosave = fn.loadFromDisk()

-- Build UI + Controllers
do
	local WIN_W, WIN_H = 380, 400
	local BODY_W, BODY_H = WIN_W - 16, WIN_H - 74
	local existing = parentGui:FindFirstChild("DMXController380x400")
	if existing then existing:Destroy() end

	local sg = Instance.new("ScreenGui")
	sg.Name = "DMXController380x400"; sg.ResetOnSpawn = false; sg.DisplayOrder = 50
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; sg.Parent = parentGui

	local mf = Instance.new("Frame")
	mf.Size = UDim2.fromOffset(WIN_W, WIN_H)
	if state.winPosOffset then
		mf.Position = UDim2.new(0.5, state.winPosOffset.x, 0.5, state.winPosOffset.y)
	else
		mf.Position = UDim2.new(0.5, -WIN_W / 2, 0.5, -WIN_H / 2)
	end
	mf.BackgroundColor3 = Color3.fromRGB(16, 19, 26); mf.BorderSizePixel = 0; mf.Active = true; mf.ZIndex = 1; mf.Parent = sg
	Instance.new("UICorner", mf).CornerRadius = UDim.new(0, 10)
	local mStroke = Instance.new("UIStroke", mf); mStroke.Color = Color3.fromRGB(45, 55, 75); mStroke.Thickness = 1

	local hdr = Instance.new("Frame")
	hdr.Size = UDim2.new(1, 0, 0, 36); hdr.BackgroundColor3 = Color3.fromRGB(23, 28, 38)
	hdr.BorderSizePixel = 0; hdr.Active = true; hdr.ZIndex = 3; hdr.Parent = mf
	Instance.new("UICorner", hdr).CornerRadius = UDim.new(0, 10)

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(0, 124, 1, 0); tLbl.Position = UDim2.fromOffset(10, 0); tLbl.BackgroundTransparency = 1
	tLbl.Active = false; tLbl.ZIndex = 4; tLbl.Text = "DMX 512 • 380x400"; tLbl.TextColor3 = Color3.fromRGB(235, 240, 250)
	tLbl.Font = Enum.Font.GothamBold; tLbl.TextSize = 11; tLbl.TextXAlignment = Enum.TextXAlignment.Left; tLbl.Parent = hdr

	local aBadge = Instance.new("TextLabel")
	aBadge.Size = UDim2.new(0, 180, 1, 0); aBadge.Position = UDim2.fromOffset(136, 0); aBadge.BackgroundTransparency = 1
	aBadge.Active = false; aBadge.ZIndex = 4; aBadge.Text = "U1 • Kosong"; aBadge.TextColor3 = Color3.fromRGB(120, 200, 255)
	aBadge.Font = Enum.Font.GothamMedium; aBadge.TextSize = 10; aBadge.TextTruncate = Enum.TextTruncate.AtEnd
	aBadge.TextXAlignment = Enum.TextXAlignment.Right; aBadge.Parent = hdr
	state.ui.addrBadge = aBadge

	local function mBtn(p: Instance, sz: UDim2, ps: UDim2, bg: Color3, tx: string, fg: Color3, fsz: number, zi: number?): TextButton
		local b = Instance.new("TextButton")
		b.Size, b.Position, b.BackgroundColor3, b.Text, b.TextColor3 = sz, ps, bg, tx, fg
		b.Font, b.TextSize, b.BorderSizePixel, b.Active, b.ZIndex = Enum.Font.GothamBold, fsz, 0, true, zi or 7
		b.Parent = p; Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
		return b
	end

	local function mInfo(p: Instance, sz: UDim2, ps: UDim2, tx: string, fg: Color3, fsz: number): TextLabel
		local l = Instance.new("TextLabel")
		l.Size, l.Position, l.BackgroundColor3, l.Text, l.TextColor3 = sz, ps, Color3.fromRGB(24, 29, 39), tx, fg
		l.Font, l.TextSize, l.BorderSizePixel, l.Active, l.ZIndex = Enum.Font.GothamBold, fsz, 0, false, 6
		l.Parent = p; Instance.new("UICorner", l).CornerRadius = UDim.new(0, 5)
		return l
	end

	local minB = mBtn(hdr, UDim2.fromOffset(24, 24), UDim2.new(1, -58, 0.5, -12), Color3.fromRGB(40, 48, 64), "-", Color3.fromRGB(235, 242, 255), 14, 5)
	local clsB = mBtn(hdr, UDim2.fromOffset(24, 24), UDim2.new(1, -30, 0.5, -12), Color3.fromRGB(145, 38, 48), "X", Color3.fromRGB(255, 255, 255), 11, 5)

	local tBar = Instance.new("Frame")
	tBar.Size = UDim2.new(1, -16, 0, 28); tBar.Position = UDim2.fromOffset(8, 40)
	tBar.BackgroundColor3 = Color3.fromRGB(22, 26, 35); tBar.BorderSizePixel = 0; tBar.Active = true; tBar.ZIndex = 3; tBar.Parent = mf
	Instance.new("UICorner", tBar).CornerRadius = UDim.new(0, 6)

	local tabW = BODY_W / 4
	local tabMain = mBtn(tBar, UDim2.new(0, tabW - 4, 1, -4), UDim2.fromOffset(2, 2), Color3.fromRGB(48, 92, 165), "Main", Color3.fromRGB(240, 245, 255), 11, 5)
	local tabPref = mBtn(tBar, UDim2.new(0, tabW - 4, 1, -4), UDim2.fromOffset(tabW + 2, 2), Color3.fromRGB(30, 35, 46), "Preferensi", Color3.fromRGB(240, 245, 255), 11, 5)
	local tabReel = mBtn(tBar, UDim2.new(0, tabW - 4, 1, -4), UDim2.fromOffset(tabW * 2 + 2, 2), Color3.fromRGB(30, 35, 46), "Reel 2", Color3.fromRGB(240, 245, 255), 11, 5)
	local tabCs = mBtn(tBar, UDim2.new(0, tabW - 4, 1, -4), UDim2.fromOffset(tabW * 3 + 2, 2), Color3.fromRGB(30, 35, 46), "cs", Color3.fromRGB(240, 245, 255), 11, 5)

	local vp = Instance.new("Frame")
	vp.Size = UDim2.new(1, -16, 0, BODY_H); vp.Position = UDim2.fromOffset(8, 72)
	vp.BackgroundTransparency = 1; vp.Active = false; vp.ClipsDescendants = true; vp.ZIndex = 3; vp.Parent = mf

	local pMain = Instance.new("ScrollingFrame"); pMain.Size = UDim2.fromScale(1, 1); pMain.BackgroundTransparency = 1; pMain.BorderSizePixel = 0; pMain.ScrollBarThickness = 4; pMain.ScrollingEnabled = true; pMain.Active = true; pMain.Visible = true; pMain.ZIndex = 4; pMain.CanvasSize = UDim2.fromOffset(0, 460); pMain.Parent = vp
	local pPref = Instance.new("ScrollingFrame")
	pPref.Size = UDim2.fromScale(1, 1); pPref.BackgroundColor3 = Color3.fromRGB(16, 19, 26); pPref.BorderSizePixel = 0
	pPref.ScrollBarThickness = 4; pPref.ScrollingEnabled = true; pPref.Active = true; pPref.Visible = false; pPref.ZIndex = 5; pPref.CanvasSize = UDim2.fromOffset(0, 572); pPref.Parent = vp
	local pReel = Instance.new("ScrollingFrame")
	pReel.Size = UDim2.fromScale(1, 1); pReel.BackgroundColor3 = Color3.fromRGB(16, 19, 26); pReel.BorderSizePixel = 0
	pReel.ScrollBarThickness = 4; pReel.ScrollingEnabled = true; pReel.Active = true; pReel.Visible = false; pReel.ZIndex = 5; pReel.CanvasSize = UDim2.fromOffset(0, 398); pReel.Parent = vp

	local pCs = Instance.new("ScrollingFrame")
	pCs.Size = UDim2.fromScale(1, 1); pCs.BackgroundColor3 = Color3.fromRGB(16, 19, 26); pCs.BorderSizePixel = 0
	pCs.ScrollBarThickness = 4; pCs.ScrollingEnabled = true; pCs.Active = true; pCs.Visible = false; pCs.ZIndex = 5; pCs.CanvasSize = UDim2.fromOffset(0, 400); pCs.Parent = vp
	local csTitle = Instance.new("TextLabel")
	csTitle.Size = UDim2.new(1, -10, 0, 24); csTitle.Position = UDim2.fromOffset(5, 4); csTitle.BackgroundTransparency = 1
	csTitle.Font = Enum.Font.Code; csTitle.TextSize = 12; csTitle.TextColor3 = Color3.fromRGB(205, 220, 255)
	csTitle.TextXAlignment = Enum.TextXAlignment.Left; csTitle.Text = "CS Sequencer (dimmer)"; csTitle.ZIndex = 6; csTitle.Parent = pCs

	local seqSteps: { any } = {}
	local seqDur = 0.2
	local seqLoop = false
	local seqTask = nil
	local seqHome: { [number]: number } = {}
	local seqAttrHome: { [number]: number } = {}
	local DEFAULT_FILTER = { dim = true, color = true, effect = true, gobo = false, prism = false }
	local function copyFilter(f: any)
		return { dim = f.dim == true, color = f.color == true, effect = f.effect == true, gobo = f.gobo == true, prism = f.prism == true }
	end
	local seqFilter = copyFilter(DEFAULT_FILTER)
	local FILTER_KEYS = {
		color = { "Color", "Red", "Green", "Blue" },
		effect = { "Effect", "Effect2", "Speed" },
		gobo = { "Gobo" },
		prism = { "Prism", "PrismRot", "Focus" },
	}
	local GROUP_OF = { Color = "color", Red = "color", Green = "color", Blue = "color", Effect = "effect", Effect2 = "effect", Speed = "effect", Gobo = "gobo", Prism = "prism", PrismRot = "prism", Focus = "prism" }

	local seqLabel = Instance.new("TextLabel")
	seqLabel.Size = UDim2.new(1, -10, 0, 20); seqLabel.Position = UDim2.fromOffset(5, 30); seqLabel.BackgroundTransparency = 1
	seqLabel.Font = Enum.Font.Code; seqLabel.TextSize = 11; seqLabel.TextColor3 = Color3.fromRGB(160, 175, 200)
	seqLabel.TextXAlignment = Enum.TextXAlignment.Left; seqLabel.ZIndex = 6; seqLabel.Parent = pCs

	local function csSetDimmer(on: boolean)
		local targets, explicit = fn.getTargetFixtures()
		if not explicit then
			fn.setLiveStatus("Pilih fixture dulu")
			return
		end
		for _, item in ipairs(targets) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh then fn.sendChannelValue(state.universe, dimCh, on and 255 or 0, true) end
		end
		fn.flushAllDmxQueue()
		fn.setLiveStatus(on and "NYALAKAN: fixture terpilih" or "MATIKAN: fixture terpilih")
	end

	local seqRefresh
	local loopB
	local mkSeqBtn
	local seqChipRefresh

	local function buildSeqSlots()
		-- Slot CS1–CS5 = slot yang SAMA dengan chase slot di tab Main (chase config + steps)
		local seqSel = 1
		local seqChips = {}

		local function getSlot(i)
			fn.ensureUniverse(state.universe)
			return state.chaseSlotsByUniv[state.universe][i]
		end

		-- nyimpen steps aktif ke slot i (bikin slot kalau belum ada)
		fn.stashSeq = function(i)
			local sl = getSlot(i)
			if not sl then
				sl = { name = "CS" .. i, modeIdx = state.chaseModeIdx, stepDelay = state.chaseStepDelay, peakDimmer = state.chasePeakDimmer, pulseMode = state.chasePulseMode }
				state.chaseSlotsByUniv[state.universe][i] = sl
			end
			sl.seq = seqSteps
			sl.seqDur = seqDur
			sl.seqLoop = seqLoop
			sl.filter = copyFilter(seqFilter)
			fn.markAutosaveDirty()
		end

		fn.getSeqSel = function() return seqSel end

		fn.selectSeqTarget = function(i)
			if i == seqSel then
				fn.setLiveStatus("Target CS" .. i .. " • " .. #seqSteps .. " step")
				return
			end
			fn.stashSeq(seqSel)
			seqSel = i
			local sl = getSlot(i)
			seqSteps = (sl and sl.seq) or {}
			if sl and sl.seqDur then seqDur = sl.seqDur end
			if sl and sl.seqLoop ~= nil then seqLoop = sl.seqLoop end
			seqFilter = copyFilter((sl and sl.filter) or DEFAULT_FILTER)
			if fn.filterRefresh then fn.filterRefresh() end
			loopB.Text = seqLoop and "LOOP ON" or "LOOP OFF"
			fn.setLiveStatus("Target CS" .. i .. " • " .. #seqSteps .. " step")
			seqChipRefresh()
			seqRefresh()
		end

		seqChipRefresh = function()
			for i, c in ipairs(seqChips) do
				local sl = getSlot(i)
				local n
				if i == seqSel then
					n = #seqSteps
				else
					n = (sl and sl.seq) and #sl.seq or 0
				end
				c.Text = "CS" .. i .. " · " .. (n > 0 and tostring(n) or "–")
				if i == seqSel then
					c.BackgroundColor3 = Color3.fromRGB(48, 92, 165)
				elseif n > 0 then
					c.BackgroundColor3 = Color3.fromRGB(44, 62, 88)
				else
					c.BackgroundColor3 = Color3.fromRGB(34, 42, 56)
				end
			end
			if fn.refreshMainSlotsUI then fn.refreshMainSlotsUI() end
		end

		for i = 1, 5 do
			local c = mkSeqBtn(5 + (i - 1) * 70, 214, 66, "CS" .. i, function() fn.selectSeqTarget(i) end)
			table.insert(seqChips, c)
		end
		-- chip filter: dimmer / warna / effect / gobo / prisma (per slot)
		local FILTER_DEFS = { { "dim", "dimmer" }, { "color", "Colour" }, { "effect", "Effect" }, { "gobo", "Gobo" }, { "prism", "Prisma" } }
		local filterChips = {}
		fn.filterRefresh = function()
			for _, fc in ipairs(filterChips) do
				local on = seqFilter[fc.key] == true
				fc.btn.BackgroundColor3 = on and Color3.fromRGB(0, 125, 143) or Color3.fromRGB(58, 58, 58)
				fc.btn.TextColor3 = on and Color3.fromRGB(240, 250, 255) or Color3.fromRGB(170, 170, 170)
			end
		end
		for i, def in ipairs(FILTER_DEFS) do
			local b = mBtn(pMain, UDim2.fromOffset(72, 26), UDim2.fromOffset(5 + (i - 1) * 74, 420), Color3.fromRGB(58, 58, 58), def[2], Color3.fromRGB(170, 170, 170), 9)
			local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 13); corner.Parent = b
			b.MouseButton1Click:Connect(function()
				seqFilter[def[1]] = not seqFilter[def[1]]
				fn.stashSeq(seqSel)
				fn.filterRefresh()
				fn.setLiveStatus("Filter " .. def[2] .. (seqFilter[def[1]] and " ON" or " OFF"))
			end)
			table.insert(filterChips, { key = def[1], btn = b })
		end

		local sl1 = getSlot(1)
		if sl1 and sl1.seq then seqSteps = sl1.seq end
		if sl1 and sl1.seqDur then seqDur = sl1.seqDur end
		if sl1 and sl1.seqLoop ~= nil then seqLoop = sl1.seqLoop end
		if sl1 and sl1.filter then seqFilter = copyFilter(sl1.filter) end
		fn.filterRefresh()
		loopB.Text = seqLoop and "LOOP ON" or "LOOP OFF"
		seqChipRefresh()

	end

	local csPickTiles = {}
	local function csRebuildPicker()
		for _, t in ipairs(csPickTiles) do t:Destroy() end
		csPickTiles = {}
		local list = state.patchedByUniv[state.universe] or {}
		local col, row = 0, 0
		for _, item in ipairs(list) do
			local sel = state.selectedIndices[item.Index] == true
			local b = mBtn(pCs, UDim2.fromOffset(56, 28), UDim2.fromOffset(5 + col * 60, 286 + row * 31),
				sel and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(34, 42, 56),
				fn.getShortTag(item.Type) .. item.Index, Color3.fromRGB(225, 235, 250), 10)
			local idx = item.Index
			b.MouseButton1Click:Connect(function()
				state.selectedIndices[idx] = not state.selectedIndices[idx]
				fn.markAutosaveDirty()
				fn.refreshGridAndLabels()
				csRebuildPicker()
			end)
			table.insert(csPickTiles, b)
			col += 1
			if col >= 6 then
				col = 0
				row += 1
			end
		end
		pCs.CanvasSize = UDim2.fromOffset(0, 294 + (row + 1) * 31)
	end

	seqRefresh = function()
		seqLabel.Text = string.format("Step: %d • DUR %dms • %s", #seqSteps, math.floor(seqDur * 1000 + 0.5), seqLoop and "LOOP" or "1x")
		if seqChipRefresh then seqChipRefresh() end
	end

	local function seqApply(step: any?)
		local univ = state.universe
		local idxs = nil
		if step then idxs = step.idxs or step end
		for _, item in ipairs(state.patchedByUniv[univ] or {}) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh and seqFilter.dim then
				local val
				if idxs then
					val = 0
					for _, idx in ipairs(idxs) do
						if idx == item.Index then val = 255; break end
					end
				else
					-- selesai/STOP: balik ke nilai dimmer sebelum CS jalan (0 jadi 255), kayak chase home
					val = seqHome[dimCh] or 255
				end
				fn.sendChannelValue(univ, dimCh, val, true)
			end
			-- atribut per step (warna, effect, gobo, prisma) sesuai filter
			if idxs and step.attrs then
				local av = step.attrs[item.Index]
				if av then
					for key, val in pairs(av) do
						local off = item.Profile[key]
						if type(off) == "number" and seqFilter[GROUP_OF[key]] == true then
							fn.sendChannelValue(univ, item.Address + off, val, true)
						end
					end
				end
			end
		end
		if not idxs then
			for ch, v in pairs(seqAttrHome) do fn.sendChannelValue(univ, ch, v, true) end
		end
		fn.flushAllDmxQueue()
	end

	local function seqStop()
		if seqTask then
			task.cancel(seqTask)
			seqTask = nil
		end
		seqApply(nil)
		fn.setLiveStatus("Sequencer STOP")
	end

	mkSeqBtn = function(x: number, y: number, w: number, text: string, onClick: () -> ())
		local b = mBtn(pCs, UDim2.fromOffset(w, 28), UDim2.fromOffset(x, y), Color3.fromRGB(34, 42, 56), text, Color3.fromRGB(225, 235, 250), 10)
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	mkSeqBtn(5, 56, 96, "CAPTURE", function()
		local idxs = {}
		local attrs = {}
		local univ = state.universe
		local buf = state.univBuffers[univ]
		for _, item in ipairs(state.patchedByUniv[univ] or {}) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh and buf and buffer.readu8(buf, dimCh - 1) > 0 then
				table.insert(idxs, item.Index)
				-- simpan atribut yang filter-nya nyala
				local av = {}
				for group, keys in pairs(FILTER_KEYS) do
					if seqFilter[group] then
						for _, key in ipairs(keys) do
							local off = item.Profile[key]
							if type(off) == "number" then
								av[key] = buffer.readu8(buf, item.Address + off - 1)
							end
						end
					end
				end
				attrs[item.Index] = av
			end
		end
		if #idxs == 0 then
			fn.setLiveStatus("Tidak ada fixture yang nyala")
			return
		end
		table.insert(seqSteps, { idxs = idxs, attrs = attrs })
		fn.stashSeq(seqSel)
		seqRefresh()
		fn.setLiveStatus("Step " .. #seqSteps .. " • " .. #idxs .. " fixture")
	end)

	fn.seqStop = seqStop
	fn.seqIsRunning = function() return seqTask ~= nil end

	local function seqPlay()
		if #seqSteps == 0 then
			fn.setLiveStatus("Belum ada step di target")
			return
		end
		if seqTask then seqStop() end
		-- catat dimmer sebelum CS jalan (0 jadi 255) buat dikembalikan pas STOP
		seqHome = {}
		for _, item in ipairs(state.patchedByUniv[state.universe] or {}) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh then
				local v = buffer.readu8(state.univBuffers[state.universe], dimCh - 1)
				seqHome[dimCh] = v > 0 and v or 255
			end
		end
		-- catat nilai atribut (warna, effect, gobo, prisma) sebelum CS jalan, buat dibalikin pas STOP
		seqAttrHome = {}
		for _, item in ipairs(state.patchedByUniv[state.universe] or {}) do
			for _, keys in pairs(FILTER_KEYS) do
				for _, key in ipairs(keys) do
					local off = item.Profile[key]
					if type(off) == "number" then
						local ch = item.Address + off
						seqAttrHome[ch] = buffer.readu8(state.univBuffers[state.universe], ch - 1)
					end
				end
			end
		end
		seqTask = task.spawn(function()
			repeat
				-- jadwal berdasarkan waktu (bukan task.wait per step) biar tempo nggak molor/nyendat
				local t0 = os.clock()
				for k, step in ipairs(seqSteps) do
					seqApply(step)
					local rest = (t0 + k * seqDur) - os.clock()
					if rest > 0 then task.wait(rest) end
				end
			until not seqLoop
			seqApply(nil)
			seqTask = nil
		end)
	end
	fn.seqPlay = seqPlay
	mkSeqBtn(105, 56, 60, "PLAY", seqPlay)

	mkSeqBtn(170, 56, 60, "STOP", seqStop)

	loopB = mkSeqBtn(235, 56, 60, "LOOP OFF", function()
		seqLoop = not seqLoop
		loopB.Text = seqLoop and "LOOP ON" or "LOOP OFF"
		seqRefresh()
	end)

	mkSeqBtn(300, 56, 59, "CLEAR", function()
		seqStop()
		seqSteps = {}
		fn.stashSeq(seqSel)
		seqRefresh()
	end)

	mkSeqBtn(5, 90, 84, "DUR -", function()
		seqDur = math.clamp(seqDur - 0.05, 0.05, 2)
		seqRefresh()
	end)

	mkSeqBtn(93, 90, 84, "DUR +", function()
		seqDur = math.clamp(seqDur + 0.05, 0.05, 2)
		seqRefresh()
	end)

	buildSeqSlots()
	mkSeqBtn(5, 122, 175, "NYALAKAN", function() csSetDimmer(true) end)
	mkSeqBtn(184, 122, 175, "MATIKAN", function() csSetDimmer(false) end)

	mkSeqBtn(181, 90, 178, "HAPUS STEP TERAKHIR", function()
		table.remove(seqSteps)
		fn.stashSeq(seqSel)
		seqRefresh()
	end)

	seqRefresh()

	local function snapPage(idx: number)
		pMain.Visible = (idx == 0); pPref.Visible = (idx == 1); pReel.Visible = (idx == 2); pCs.Visible = (idx == 3)
		if idx == 3 then csRebuildPicker() end
		tabCs.BackgroundColor3 = (idx == 3) and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(30, 35, 46)
		tabMain.BackgroundColor3 = (idx == 0) and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(30, 35, 46)
		tabPref.BackgroundColor3 = (idx == 1) and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(30, 35, 46)
		tabReel.BackgroundColor3 = (idx == 2) and Color3.fromRGB(48, 92, 165) or Color3.fromRGB(30, 35, 46)
	end
	tabMain.MouseButton1Click:Connect(function() snapPage(0) end)
	tabPref.MouseButton1Click:Connect(function() snapPage(1) end)
	tabReel.MouseButton1Click:Connect(function() snapPage(2) end)
	tabCs.MouseButton1Click:Connect(function() snapPage(3) end)

	local mini = false
	minB.MouseButton1Click:Connect(function()
		mini = not mini
		tBar.Visible, vp.Visible = not mini, not mini
		mf.Size = mini and UDim2.fromOffset(WIN_W, 36) or UDim2.fromOffset(WIN_W, WIN_H)
		minB.Text = mini and "+" or "-"
	end)
	clsB.MouseButton1Click:Connect(function()
		fn.saveNowToDisk()
		fn.cancelCueTransition(); fn.cancelDimmerBrake(); fn.stopAllShapesInUniverse(1, false, true); fn.stopDimmerChase(false, true, true)
		sg:Destroy()
	end)

	-- Main Tab
	local stLbl = mInfo(pMain, UDim2.new(1, -2, 0, 21), UDim2.fromOffset(0, 0), loadedAutosave and "Autosave loaded • Ready" or "MAIN • Ready", Color3.fromRGB(160, 220, 255), 10)
	stLbl.TextXAlignment = Enum.TextXAlignment.Left; stLbl.TextTruncate = Enum.TextTruncate.AtEnd
	local sPad = Instance.new("UIPadding", stLbl); sPad.PaddingLeft = UDim.new(0, 8); sPad.PaddingRight = UDim.new(0, 8)
	state.ui.mainStatusLabel = stLbl

	local cueBtns, chsBtns, sbyBtns, modeBtns = {}, {}, {}, {}
	for i = 1, CUE_SLOT_COUNT do
		local b = mBtn(pMain, UDim2.fromOffset(118, 27), UDim2.fromOffset(((i - 1) % 3) * 121, 26 + math.floor((i - 1) / 3) * 30), Color3.fromRGB(28, 34, 46), "C" .. i .. "\nEMPTY", Color3.fromRGB(175, 190, 210), 9)
		b.MouseButton1Click:Connect(function()
			fn.ensureUniverse(state.universe)
			local ex = state.cueSlotsByUniv[state.universe][i]
			if not ex then fn.setLiveStatus("C" .. i .. " kosong"); return end
			if state.activeCueSlot == i then
				fn.stopActiveCue(state.universe, ex)
				fn.setLiveStatus("Cue C" .. i .. " REM PAKEM")
			else
				fn.applySceneSnapshot(state.universe, ex, CUE_TRANSITION_DURATION)
				state.activeCueSlot = i
				fn.setLiveStatus("Pindah ke C" .. i)
			end
			fn.refreshMainSlotsUI()
		end)
		cueBtns[i] = b
	end

	local mNames = { "OFF", "CHASE", "CONV", "COUNTER", "BLINK", "FLOW", "ALT" }
	local mBtnW = (BODY_W - ((#mNames - 1) * 3)) / #mNames
	for idx, mn in ipairs(mNames) do
		local b = mBtn(pMain, UDim2.fromOffset(mBtnW, 23), UDim2.fromOffset((idx - 1) * (mBtnW + 3), 92), Color3.fromRGB(34, 42, 56), mn, Color3.fromRGB(225, 235, 250), 8)
		modeBtns[mn] = b
		b.MouseButton1Click:Connect(function()
			if mn == "OFF" then
				fn.stopDimmerChase(true, false, false)
				if fn.seqIsRunning() then fn.seqStop() end
				fn.refreshMainSlotsUI()
			elseif mn == "CHASE" then
				state.chaseModeIdx = 1; state.chasePulseMode = false; fn.startDimmerChase(false)
			elseif mn == "CONV" then
				state.chaseModeIdx = 2; state.chasePulseMode = false; fn.startDimmerChase(false)
			elseif mn == "COUNTER" then
				state.chaseModeIdx = 3; state.chasePulseMode = false; fn.startDimmerChase(false)
			elseif mn == "BLINK" then
				state.chaseModeIdx = 4; state.chasePulseMode = true; fn.startDimmerChase(true)
			elseif mn == "FLOW" then
				state.chaseModeIdx = 5; state.chasePulseMode = false; fn.startDimmerChase(false)
			elseif mn == "ALT" then
				state.chaseModeIdx = 6; state.chasePulseMode = false; fn.startDimmerChase(false)
			end
			fn.markAutosaveDirty()
			fn.refreshMainSlotsUI()
		end)
	end

	for i = 1, CHASE_SLOT_COUNT do
		local b = mBtn(pMain, UDim2.fromOffset(118, 26), UDim2.fromOffset(((i - 1) % 3) * 121, 119 + math.floor((i - 1) / 3) * 29), Color3.fromRGB(32, 37, 48), "CS" .. i .. "\nEMPTY", Color3.fromRGB(185, 200, 220), 9)
		b.MouseButton1Click:Connect(function()
			-- klik CS di Main = pilih target + play step-nya
			-- klik CS yang lagi main = STOP, klik lainnya = pilih + play
			if fn.seqIsRunning() and fn.getSeqSel() == i then
				fn.seqStop()
			else
				fn.selectSeqTarget(i)
				fn.seqPlay()
			end
			fn.refreshMainSlotsUI()
		end)
		chsBtns[i] = b
	end

	for i = 1, STANDBY_SLOT_COUNT do
		local b = mBtn(pMain, UDim2.fromOffset(178, 24), UDim2.fromOffset(((i - 1) % 2) * 181, 183 + math.floor((i - 1) / 2) * 27), Color3.fromRGB(28, 38, 36), "SBY " .. i .. " • EMPTY", Color3.fromRGB(180, 225, 205), 9)
		b.MouseButton1Click:Connect(function()
			fn.ensureUniverse(state.universe)
			local ex = state.standbySlotsByUniv[state.universe][i]
			if not ex then fn.setLiveStatus("SBY" .. i .. " kosong"); return end
			fn.applySceneSnapshot(state.universe, ex, 0)
			state.activeStandbySlot = i
			fn.setLiveStatus("Aktif SBY " .. i)
			fn.refreshMainSlotsUI()
		end)
		sbyBtns[i] = b
	end

	local function holdBeam(on: boolean)
		fn.cancelCueTransition(); fn.cancelDimmerBrake(); fn.stopDimmerChase(false, true, true)
		state.paramRatios.Dimmer = on and 1 or 0
		for _, item in ipairs(state.patchedByUniv[state.universe] or {}) do
			if on then fn.ensureShutterOpenIfNeeded(state.universe, item, MAX_VALUE, true) end
			if type(item.Profile.Dimmer) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.Dimmer, on and MAX_VALUE or 0, true) end
			if not on and type(item.Profile.Shutter) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.Shutter, 0, true) end
		end
		fn.flushAllDmxQueue()
		fn.markAutosaveDirty()
		fn.setLiveStatus(on and "Standby HOLD+" or "Standby HOLD")
	end

	mBtn(pMain, UDim2.fromOffset(118, 25), UDim2.fromOffset(0, 242), Color3.fromRGB(58, 36, 40), "HOLD (Mati)", Color3.fromRGB(255, 180, 185), 9).MouseButton1Click:Connect(function() holdBeam(false) end)
	mBtn(pMain, UDim2.fromOffset(118, 25), UDim2.fromOffset(121, 242), Color3.fromRGB(32, 68, 48), "HOLD+ (Hidup)", Color3.fromRGB(175, 255, 205), 9).MouseButton1Click:Connect(function() holdBeam(true) end)
	mBtn(pMain, UDim2.fromOffset(121, 25), UDim2.fromOffset(242, 242), Color3.fromRGB(92, 54, 28), "MINI BRUTE", Color3.fromRGB(255, 225, 150), 9).MouseButton1Click:Connect(function()
		for _, item in ipairs(fn.getTargetFixtures()) do
			fn.ensureShutterOpenIfNeeded(state.universe, item, MAX_VALUE, true)
			if type(item.Profile.Dimmer) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.Dimmer, MAX_VALUE, true) end
		end
		fn.flushAllDmxQueue()
		fn.setLiveStatus("Mini Brute Flash")
	end)

	-- Prism / Lineer / Rotate Buttons
	local function applyBeamPrismPreset(nextMode: string)
		local targetMode = (state.prismMode == nextMode) and "NONE" or nextMode
		local fVal, pVal, rVal = 0, 0, 0
		if targetMode == "PRISM" then
			fVal, pVal, rVal = PRISM_STD_FOCUS, PRISM_STD_PRISM, state.prismRotateActive and PRISM_STD_ROT or 0
		elseif targetMode == "LINEAR" then
			fVal, pVal, rVal = PRISM_LIN_FOCUS, PRISM_LIN_PRISM, state.prismRotateActive and PRISM_LIN_ROT or 0
		end

		local beamCount = 0
		for _, item in ipairs(fn.getTargetFixtures()) do
			if fn.isBeamFixture(item) then
				beamCount += 1
				if type(item.Profile.Focus) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.Focus, fVal, true) end
				if type(item.Profile.Prism) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.Prism, pVal, true) end
				if type(item.Profile.PrismRot) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.PrismRot, rVal, true) end
			end
		end

		if beamCount == 0 then fn.setLiveStatus("Tidak ada Beam di target"); return end

		state.prismMode = targetMode
		state.paramRatios.Focus = fVal / MAX_VALUE
		state.paramRatios.Prism = pVal / MAX_VALUE
		state.paramRatios.PrismRot = rVal / MAX_VALUE
		fn.flushAllDmxQueue()
		fn.markAutosaveDirty()
		if fn.syncParamAndFader then fn.syncParamAndFader() end
		fn.refreshMainSlotsUI()
		fn.setLiveStatus("Beam Prism Mode: " .. targetMode)
	end

	local function togglePrismRotate()
		state.prismRotateActive = not state.prismRotateActive
		local rVal = state.prismRotateActive and PRISM_STD_ROT or 0
		local beamCount = 0
		for _, item in ipairs(fn.getTargetFixtures()) do
			if fn.isBeamFixture(item) then
				beamCount += 1
				if type(item.Profile.PrismRot) == "number" then
					fn.sendChannelValue(state.universe, item.Address + item.Profile.PrismRot, rVal, true)
				end
			end
		end
		state.paramRatios.PrismRot = rVal / MAX_VALUE
		fn.flushAllDmxQueue()
		fn.markAutosaveDirty()
		if fn.syncParamAndFader then fn.syncParamAndFader() end
		fn.refreshMainSlotsUI()
		fn.setLiveStatus("Prism Rotate: " .. (state.prismRotateActive and "ON (189)" or "OFF (0)"))
	end

	local prismStdBtn = mBtn(pMain, UDim2.fromOffset(122, 28), UDim2.fromOffset(0, 273), Color3.fromRGB(36, 48, 72), "PRISMA", Color3.fromRGB(185, 220, 255), 9)
	local prismLinBtn = mBtn(pMain, UDim2.fromOffset(122, 28), UDim2.fromOffset(125, 273), Color3.fromRGB(36, 48, 72), "LIN", Color3.fromRGB(185, 220, 255), 9)
	local prismRotBtn = mBtn(pMain, UDim2.fromOffset(125, 28), UDim2.fromOffset(250, 273), Color3.fromRGB(48, 72, 54), "ROTATE ON", Color3.fromRGB(185, 255, 210), 9)
	state.ui.prismStdBtn = prismStdBtn
	state.ui.prismLinBtn = prismLinBtn
	state.ui.prismRotBtn = prismRotBtn

	prismStdBtn.MouseButton1Click:Connect(function() applyBeamPrismPreset("PRISM") end)
	prismLinBtn.MouseButton1Click:Connect(function() applyBeamPrismPreset("LINEAR") end)
	prismRotBtn.MouseButton1Click:Connect(togglePrismRotate)

	-- Warna color wheel beam (nilai DMX dari manual)
	local BEAM_COLORS = {
		{ name = "Putih", val = 0, col = Color3.fromRGB(235, 235, 235) },
		{ name = "Merah", val = 35, col = Color3.fromRGB(220, 40, 40) },
		{ name = "Pink", val = 67, col = Color3.fromRGB(240, 110, 180) },
		{ name = "Hijau", val = 100, col = Color3.fromRGB(40, 200, 80) },
		{ name = "Biru", val = 132, col = Color3.fromRGB(50, 100, 230) },
		{ name = "Kuning", val = 163, col = Color3.fromRGB(240, 210, 50) },
		{ name = "Cyan", val = 195, col = Color3.fromRGB(50, 220, 230) },
		{ name = "Ungu", val = 226, col = Color3.fromRGB(150, 70, 220) },
	}

	local function setBeamWheelColor(val: number, label: string)
		local any = false
		for _, item in ipairs((fn.getTargetFixtures())) do
			if item.Profile.Group == "MovingHead" and type(item.Profile.Color) == "number" then
				fn.sendChannelValue(state.universe, item.Address + item.Profile.Color, val, true)
				any = true
			end
		end
		fn.flushAllDmxQueue()
		fn.setLiveStatus(any and ("Warna beam: " .. label) or "Tidak ada beam di target")
	end

	
	-- Rainbow: muter 8 warna wheel beam tiap 0.6 detik
	local rainbowTask = nil
	local rainbowB = mBtn(pMain, UDim2.fromOffset(354, 26), UDim2.fromOffset(5, 358), Color3.fromRGB(60, 60, 80), "RAINBOW OFF", Color3.fromRGB(230, 230, 240), 9)
	rainbowB.MouseButton1Click:Connect(function()
		if rainbowTask then
			task.cancel(rainbowTask)
			rainbowTask = nil
			rainbowB.Text = "RAINBOW OFF"
			fn.setLiveStatus("Rainbow OFF")
			return
		end
		rainbowB.Text = "RAINBOW ON"
		rainbowTask = task.spawn(function()
			local step = 0
			while true do
				local beams = {}; for _, item in ipairs((fn.getTargetFixtures())) do if item.Profile.Group == "MovingHead" and type(item.Profile.Color) == "number" then table.insert(beams, item) end end
				for k, item in ipairs(beams) do local c = BEAM_COLORS[((step + k - 1) % #BEAM_COLORS) + 1]; fn.sendChannelValue(state.universe, item.Address + item.Profile.Color, c.val, true) end
				fn.flushAllDmxQueue()
				step += 1
				task.wait(0.6)
			end
		end)
	end)

	local turnB = mBtn(pMain, UDim2.fromOffset(354, 26), UDim2.fromOffset(5, 388), Color3.fromRGB(40, 50, 70), "DEVICE GILIR OFF", Color3.fromRGB(205, 220, 255), 9)
	turnB.MouseButton1Click:Connect(function()
		state.chaseTurn = not state.chaseTurn
		turnB.Text = state.chaseTurn and "DEVICE GILIR ON" or "DEVICE GILIR OFF"
		fn.markAutosaveDirty()
		if fn.hasActiveChaseJobs() then fn.startDimmerChase(state.chasePulseMode) end
		fn.setLiveStatus(state.chaseTurn and "Chase gilir per device ON" or "Chase gilir per device OFF")
	end)

	-- NYALAKAN / MATIKAN: hanya fixture yang dipilih (dimmer penuh / nol)
	local function setSelectedDimmer(on: boolean)
		local targets, explicit = fn.getTargetFixtures()
		if not explicit then
			fn.setLiveStatus("Pilih fixture dulu")
			return
		end
		for _, item in ipairs(targets) do
			local dimCh = fn.getDimmerChannel(item)
			if dimCh then fn.sendChannelValue(state.universe, dimCh, on and 255 or 0, true) end
		end
		fn.flushAllDmxQueue()
		fn.setLiveStatus(on and "NYALAKAN: fixture terpilih" or "MATIKAN: fixture terpilih")
	end

		
	-- Preferensi Tab
	local devPrev = mBtn(pPref, UDim2.fromOffset(24, 24), UDim2.fromOffset(0, 0), Color3.fromRGB(32, 38, 50), "<", Color3.fromRGB(220, 230, 245), 12)
	local devLbl = mBtn(pPref, UDim2.fromOffset(140, 24), UDim2.fromOffset(27, 0), Color3.fromRGB(26, 31, 41), fn.getShortTag(AVAILABLE_DEVICE_TYPES[1]), Color3.fromRGB(240, 245, 255), 10)
	local devNext = mBtn(pPref, UDim2.fromOffset(24, 24), UDim2.fromOffset(170, 0), Color3.fromRGB(32, 38, 50), ">", Color3.fromRGB(220, 230, 245), 12)
	local cntMin = mBtn(pPref, UDim2.fromOffset(20, 24), UDim2.fromOffset(197, 0), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(235, 242, 255), 12)
	local cntLbl = mInfo(pPref, UDim2.fromOffset(22, 24), UDim2.fromOffset(217, 0), "1", Color3.fromRGB(130, 220, 255), 11)
	local cntPls = mBtn(pPref, UDim2.fromOffset(20, 24), UDim2.fromOffset(239, 0), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(235, 242, 255), 12)
	local addBtn = mBtn(pPref, UDim2.fromOffset(58, 24), UDim2.fromOffset(262, 0), Color3.fromRGB(42, 130, 88), "+ Patch", Color3.fromRGB(255, 255, 255), 10)
	local univB = mBtn(pPref, UDim2.fromOffset(31, 24), UDim2.fromOffset(323, 0), Color3.fromRGB(45, 54, 72), "U1", Color3.fromRGB(150, 215, 255), 10)

	local pSum = Instance.new("TextLabel")
	pSum.Size = UDim2.fromOffset(BODY_W - 6, 18); pSum.Position = UDim2.fromOffset(0, 27); pSum.BackgroundTransparency = 1
	pSum.Active = false; pSum.ZIndex = 6; pSum.TextColor3 = Color3.fromRGB(165, 210, 255); pSum.Font = Enum.Font.GothamMedium; pSum.TextSize = 10
	pSum.TextXAlignment = Enum.TextXAlignment.Left; pSum.Parent = pPref

	local gFrame = Instance.new("ScrollingFrame")
	gFrame.Size = UDim2.fromOffset(BODY_W - 6, 96); gFrame.Position = UDim2.fromOffset(0, 48)
	gFrame.BackgroundColor3 = Color3.fromRGB(20, 24, 33); gFrame.BorderSizePixel = 0; gFrame.ScrollBarThickness = 3; gFrame.Active = true; gFrame.ZIndex = 6; gFrame.Parent = pPref
	Instance.new("UICorner", gFrame).CornerRadius = UDim.new(0, 6)
	local gLay = Instance.new("UIGridLayout", gFrame); gLay.CellSize = UDim2.fromOffset(66, 40); gLay.CellPadding = UDim2.fromOffset(4, 4)
	gLay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function() gFrame.CanvasSize = UDim2.fromOffset(0, gLay.AbsoluteContentSize.Y + 8) end)

	local pPrev = mBtn(pPref, UDim2.fromOffset(38, 30), UDim2.fromOffset(0, 152), Color3.fromRGB(32, 38, 50), "◁", Color3.fromRGB(230, 238, 250), 12)
	local pPill = mBtn(pPref, UDim2.fromOffset(274, 30), UDim2.fromOffset(42, 152), Color3.fromRGB(28, 34, 46), "Dimmer", Color3.fromRGB(130, 215, 255), 11)
	local pNext = mBtn(pPref, UDim2.fromOffset(34, 30), UDim2.fromOffset(320, 152), Color3.fromRGB(32, 38, 50), "▷", Color3.fromRGB(230, 238, 250), 12)

	local fTrack = Instance.new("Frame")
	fTrack.Size = UDim2.fromOffset(BODY_W - 6, 38); fTrack.Position = UDim2.fromOffset(0, 188)
	fTrack.BackgroundColor3 = Color3.fromRGB(25, 30, 41); fTrack.BorderSizePixel = 0; fTrack.Active = true; fTrack.ZIndex = 6; fTrack.Parent = pPref
	Instance.new("UICorner", fTrack).CornerRadius = UDim.new(0, 6)

	local fFill = Instance.new("Frame")
	fFill.Size = UDim2.new(0, 0, 1, 0); fFill.BackgroundColor3 = Color3.fromRGB(58, 125, 220)
	fFill.BorderSizePixel = 0; fFill.Active = false; fFill.ZIndex = 7; fFill.Parent = fTrack
	Instance.new("UICorner", fFill).CornerRadius = UDim.new(0, 6)

	local fVal = Instance.new("TextLabel")
	fVal.Size = UDim2.new(1, -12, 1, 0); fVal.Position = UDim2.fromOffset(6, 0); fVal.BackgroundTransparency = 1
	fVal.Active = false; fVal.ZIndex = 8; fVal.Text = "0 (0%)"; fVal.TextColor3 = Color3.fromRGB(245, 248, 255)
	fVal.Font = Enum.Font.GothamBold; fVal.TextSize = 12; fVal.TextXAlignment = Enum.TextXAlignment.Right; fVal.Parent = fTrack

	-- Save Modal
	local mOv = Instance.new("Frame"); mOv.Size = UDim2.fromScale(1, 1); mOv.BackgroundColor3 = Color3.fromRGB(8, 10, 15); mOv.BackgroundTransparency = 0.35; mOv.Visible = false; mOv.Active = true; mOv.ZIndex = 20; mOv.Parent = mf
	local mCard = Instance.new("Frame"); mCard.Size = UDim2.fromOffset(316, 138); mCard.Position = UDim2.new(0.5, -158, 0.5, -69); mCard.BackgroundColor3 = Color3.fromRGB(20, 25, 35); mCard.Active = true; mCard.ZIndex = 21; mCard.Parent = mOv
	Instance.new("UICorner", mCard).CornerRadius = UDim.new(0, 10)
	local kBtn = mBtn(mCard, UDim2.fromOffset(146, 28), UDim2.fromOffset(156, 14), Color3.fromRGB(32, 41, 56), (SAVE_TARGET_OPTIONS[state.saveOptionIdx].code) .. "  ▾", Color3.fromRGB(145, 220, 255), 11, 22)
	local nBox = Instance.new("TextBox"); nBox.Size = UDim2.fromOffset(224, 28); nBox.Position = UDim2.fromOffset(78, 50); nBox.BackgroundColor3 = Color3.fromRGB(28, 34, 46); nBox.PlaceholderText = "nama"; nBox.TextColor3 = Color3.fromRGB(245, 249, 255); nBox.Font = Enum.Font.GothamMedium; nBox.TextSize = 11; nBox.ZIndex = 22; nBox.Parent = mCard
	local cBtl = mBtn(mCard, UDim2.fromOffset(72, 28), UDim2.fromOffset(146, 94), Color3.fromRGB(48, 55, 70), "Batal", Color3.fromRGB(220, 228, 242), 10, 22)
	local cSav = mBtn(mCard, UDim2.fromOffset(76, 28), UDim2.fromOffset(226, 94), Color3.fromRGB(42, 130, 88), "Save", Color3.fromRGB(255, 255, 255), 11, 22)

	local sOpen = mBtn(pPref, UDim2.fromOffset(72, 30), UDim2.fromOffset(0, 232), Color3.fromRGB(42, 120, 82), "SAVE", Color3.fromRGB(255, 255, 255), 10)
	local sBox = Instance.new("TextBox"); sBox.Size = UDim2.fromOffset(278, 30); sBox.Position = UDim2.fromOffset(76, 232); sBox.BackgroundColor3 = Color3.fromRGB(24, 29, 39); sBox.PlaceholderText = "Nama Cue / Strobo / Standby..."; sBox.TextColor3 = Color3.fromRGB(240, 246, 255); sBox.Font = Enum.Font.GothamMedium; sBox.TextSize = 10; sBox.ZIndex = 7; sBox.Parent = pPref
	Instance.new("UICorner", sBox).CornerRadius = UDim.new(0, 5)

	local function getSelectedItemsForSave(u: number): { any }
		local out = {}
		local list = state.patchedByUniv[u] or {}
		for idx, isSel in pairs(state.selectedIndices) do
			if isSel and list[idx] then table.insert(out, list[idx]) end
		end
		return out
	end

	sOpen.MouseButton1Click:Connect(function()
		kBtn.Text = (SAVE_TARGET_OPTIONS[state.saveOptionIdx].code) .. "  ▾"
		nBox.Text = sBox.Text
		mOv.Visible = true
	end)
	cBtl.MouseButton1Click:Connect(function() mOv.Visible = false end)
	kBtn.MouseButton1Click:Connect(function()
		state.saveOptionIdx = (state.saveOptionIdx % #SAVE_TARGET_OPTIONS) + 1
		kBtn.Text = (SAVE_TARGET_OPTIONS[state.saveOptionIdx].code) .. "  ▾"
		fn.markAutosaveDirty()
	end)
	cSav.MouseButton1Click:Connect(function()
		local opt = SAVE_TARGET_OPTIONS[state.saveOptionIdx]
		local trimmed = string.gsub(nBox.Text, "^%s*(.-)%s*$", "%1")
		local lbl = (#trimmed > 0) and string.sub(trimmed, 1, 14) or opt.fallback
		local u = state.universe
		fn.ensureUniverse(u)

		local selItems = getSelectedItemsForSave(u)
		if #selItems == 0 then
			fn.setLiveStatus("Pilih fixture dulu")
			mOv.Visible = false
			return
		end
		local selSet = {}
		for _, it in ipairs(selItems) do selSet[it.Index] = true end

		local shSnaps = {}
		for idx, sSlot in pairs(state.shapeSlotsByUniv[u] or {}) do
			if sSlot and sSlot.running and selSet[idx] then
				shSnaps[idx] = {
					running = true, shapeName = sSlot.shapeName, reverse = sSlot.reverse == true,
					size = sSlot.size, speed = sSlot.speed, spread = sSlot.spread,
					phase = sSlot.phase or 0, basePan = sSlot.basePan, baseTilt = sSlot.baseTilt,
				}
			end
		end

		local safeModeIdx = resolveChaseModeIdx(state.chaseModeIdx, 1)

		if opt.kind == "CUE" then
			local chVals = {}
			for _, it in ipairs(selItems) do
				for k, off in pairs(it.Profile) do
					if k ~= "Group" and k ~= "Span" and type(off) == "number" then
						chVals[it.Address + off] = buffer.readu8(state.univBuffers[u], it.Address + off - 1)
					end
				end
			end
			state.cueSlotsByUniv[u][opt.slot] = { name = lbl, channelValues = chVals, shapeSnapshots = shSnaps, chaseRunning = fn.hasActiveChaseJobs(), chaseModeIdx = safeModeIdx, chaseStepDelay = state.chaseStepDelay, chasePeakDimmer = state.chasePeakDimmer }
			state.activeCueSlot = opt.slot
		elseif opt.kind == "CHASE" then
			local oldSl = state.chaseSlotsByUniv[u][opt.slot]
			state.chaseSlotsByUniv[u][opt.slot] = { name = lbl, modeIdx = safeModeIdx, stepDelay = state.chaseStepDelay, peakDimmer = state.chasePeakDimmer, pulseMode = state.chasePulseMode, seq = oldSl and oldSl.seq, seqDur = oldSl and oldSl.seqDur, seqLoop = oldSl and oldSl.seqLoop }
			state.activeChaseSlot = opt.slot
		elseif opt.kind == "STANDBY" then
			local chVals = {}
			for _, it in ipairs(selItems) do
				for k, off in pairs(it.Profile) do
					if k ~= "Group" and k ~= "Span" and type(off) == "number" then
						chVals[it.Address + off] = buffer.readu8(state.univBuffers[u], it.Address + off - 1)
					end
				end
			end
			state.standbySlotsByUniv[u][opt.slot] = { name = lbl, channelValues = chVals, shapeSnapshots = shSnaps, chaseRunning = false, chaseModeIdx = safeModeIdx, chaseStepDelay = state.chaseStepDelay, chasePeakDimmer = state.chasePeakDimmer }
			state.activeStandbySlot = opt.slot
		end

		sBox.Text, nBox.Text, mOv.Visible = "", "", false
		fn.saveNowToDisk()
		fn.refreshMainSlotsUI()
		fn.setLiveStatus("Saved " .. opt.code)
		snapPage(0)
	end)

	local zBtn = mBtn(pPref, UDim2.fromOffset(66, 30), UDim2.fromOffset(0, 268), Color3.fromRGB(48, 34, 38), "Zero", Color3.fromRGB(255, 165, 175), 10)
	local fBtn = mBtn(pPref, UDim2.fromOffset(66, 30), UDim2.fromOffset(70, 268), Color3.fromRGB(32, 54, 46), "Full", Color3.fromRGB(150, 255, 195), 10)
	local oBtn = mBtn(pPref, UDim2.fromOffset(68, 30), UDim2.fromOffset(140, 268), Color3.fromRGB(36, 56, 78), "Odd", Color3.fromRGB(150, 220, 255), 10)
	local eBtn = mBtn(pPref, UDim2.fromOffset(68, 30), UDim2.fromOffset(212, 268), Color3.fromRGB(68, 46, 78), "Even", Color3.fromRGB(235, 185, 255), 10)
	local aBtn = mBtn(pPref, UDim2.fromOffset(64, 30), UDim2.fromOffset(284, 268), Color3.fromRGB(36, 44, 60), "All", Color3.fromRGB(210, 225, 248), 10)

	state.ui.chaseToggleBtn = mBtn(pPref, UDim2.fromOffset(56, 32), UDim2.fromOffset(0, 304), Color3.fromRGB(42, 95, 65), "CHASE", Color3.fromRGB(255, 255, 255), 10)
	local chModeB = mBtn(pPref, UDim2.fromOffset(66, 32), UDim2.fromOffset(59, 304), Color3.fromRGB(34, 44, 62), "Chase", Color3.fromRGB(140, 220, 255), 10)
	local chSlowB = mBtn(pPref, UDim2.fromOffset(24, 32), UDim2.fromOffset(128, 304), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
	local chSpdL = mInfo(pPref, UDim2.fromOffset(92, 32), UDim2.fromOffset(155, 304), "0.12s", Color3.fromRGB(135, 220, 255), 9)
	local chFastB = mBtn(pPref, UDim2.fromOffset(24, 32), UDim2.fromOffset(250, 304), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)
	local chDirB = mBtn(pPref, UDim2.fromOffset(77, 32), UDim2.fromOffset(277, 304), Color3.fromRGB(34, 62, 52), "FWD ▶", Color3.fromRGB(185, 255, 210), 10)

	state.ui.shapeToggleBtn = mBtn(pPref, UDim2.fromOffset(82, 32), UDim2.fromOffset(0, 342), Color3.fromRGB(52, 84, 148), "OFF • SHAPE", Color3.fromRGB(255, 255, 255), 10)
	state.ui.shapeTypeBtn = mBtn(pPref, UDim2.fromOffset(132, 32), UDim2.fromOffset(86, 342), Color3.fromRGB(34, 44, 62), "Circle", Color3.fromRGB(165, 225, 255), 10)
	state.ui.shapeDirBtn = mBtn(pPref, UDim2.fromOffset(126, 32), UDim2.fromOffset(222, 342), Color3.fromRGB(34, 62, 52), "FWD ▶", Color3.fromRGB(185, 255, 210), 10)

	local szMin = mBtn(pPref, UDim2.fromOffset(26, 32), UDim2.fromOffset(0, 380), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
	state.ui.shapeSizeLabel = mInfo(pPref, UDim2.fromOffset(116, 32), UDim2.fromOffset(28, 380), "Size:40", Color3.fromRGB(150, 255, 195), 10)
	local szPls = mBtn(pPref, UDim2.fromOffset(26, 32), UDim2.fromOffset(146, 380), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

	local spMin = mBtn(pPref, UDim2.fromOffset(26, 32), UDim2.fromOffset(178, 380), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
	state.ui.shapeSpeedLabel = mInfo(pPref, UDim2.fromOffset(116, 32), UDim2.fromOffset(206, 380), "1.00x", Color3.fromRGB(150, 225, 255), 10)
	local spPls = mBtn(pPref, UDim2.fromOffset(26, 32), UDim2.fromOffset(324, 380), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)

	local srMin = mBtn(pPref, UDim2.fromOffset(26, 32), UDim2.fromOffset(0, 418), Color3.fromRGB(36, 42, 56), "-", Color3.fromRGB(240, 245, 255), 14)
	state.ui.shapeSpreadLabel = mInfo(pPref, UDim2.fromOffset(116, 32), UDim2.fromOffset(28, 418), "Spr:360°", Color3.fromRGB(255, 215, 130), 10)
	local srPls = mBtn(pPref, UDim2.fromOffset(26, 32), UDim2.fromOffset(146, 418), Color3.fromRGB(36, 42, 56), "+", Color3.fromRGB(240, 245, 255), 14)
	local boPref = mBtn(pPref, UDim2.fromOffset(172, 32), UDim2.fromOffset(178, 418), Color3.fromRGB(135, 34, 42), "Blackout", Color3.fromRGB(255, 255, 255), 10)

	local sprTrack = Instance.new("Frame")
	sprTrack.Size = UDim2.fromOffset(BODY_W - 6, 32); sprTrack.Position = UDim2.fromOffset(0, 456)
	sprTrack.BackgroundColor3 = Color3.fromRGB(25, 30, 41); sprTrack.BorderSizePixel = 0; sprTrack.Active = true; sprTrack.ZIndex = 6; sprTrack.Parent = pPref
	Instance.new("UICorner", sprTrack).CornerRadius = UDim.new(0, 6)

	local sprFill = Instance.new("Frame")
	sprFill.Size = UDim2.new(1, 0, 1, 0); sprFill.BackgroundColor3 = Color3.fromRGB(165, 108, 36)
	sprFill.BorderSizePixel = 0; sprFill.Active = false; sprFill.ZIndex = 7; sprFill.Parent = sprTrack
	Instance.new("UICorner", sprFill).CornerRadius = UDim.new(0, 6)
	state.ui.spreadFill = sprFill

	local sprTitle = Instance.new("TextLabel")
	sprTitle.Size = UDim2.new(0.55, 0, 1, 0); sprTitle.Position = UDim2.fromOffset(8, 0); sprTitle.BackgroundTransparency = 1
	sprTitle.Active = false; sprTitle.ZIndex = 8; sprTitle.Text = "Spread (0°-360°)"
	sprTitle.TextColor3 = Color3.fromRGB(255, 240, 200); sprTitle.Font = Enum.Font.GothamBold; sprTitle.TextSize = 11
	sprTitle.TextXAlignment = Enum.TextXAlignment.Left; sprTitle.Parent = sprTrack

	local sprVal = Instance.new("TextLabel")
	sprVal.Size = UDim2.new(0.45, -10, 1, 0); sprVal.Position = UDim2.new(0.55, 0, 0, 0); sprVal.BackgroundTransparency = 1
	sprVal.Active = false; sprVal.ZIndex = 8; sprVal.Text = "360°"
	sprVal.TextColor3 = Color3.fromRGB(255, 245, 215); sprVal.Font = Enum.Font.GothamBold; sprVal.TextSize = 12
	sprVal.TextXAlignment = Enum.TextXAlignment.Right; sprVal.Parent = sprTrack
	state.ui.spreadVal = sprVal

	pPref.CanvasSize = UDim2.fromOffset(0, 496)

	-- Reel 2 Tab
	state.ui.chaseStatusLabel = mInfo(pReel, UDim2.fromOffset(BODY_W - 6, 32), UDim2.fromOffset(0, 0), "REEL 2 • Ready", Color3.fromRGB(165, 220, 255), 10)
	local boReel = mBtn(pReel, UDim2.fromOffset(114, 28), UDim2.fromOffset(0, 38), Color3.fromRGB(135, 34, 42), "BLACKOUT (0)", Color3.fromRGB(255, 255, 255), 10)
	local mFull = mBtn(pReel, UDim2.fromOffset(116, 28), UDim2.fromOffset(118, 38), Color3.fromRGB(38, 92, 168), "ALL DIM 255", Color3.fromRGB(255, 255, 255), 10)
	local cPat = mBtn(pReel, UDim2.fromOffset(114, 28), UDim2.fromOffset(238, 38), Color3.fromRGB(76, 28, 36), "CLEAR PATCH", Color3.fromRGB(255, 180, 185), 10)

	local slotPrevBtn = mBtn(pReel, UDim2.fromOffset(26, 28), UDim2.fromOffset(0, 72), Color3.fromRGB(32, 38, 50), "<", Color3.fromRGB(230, 238, 250), 12)
	local slotPillLbl = mInfo(pReel, UDim2.fromOffset(132, 28), UDim2.fromOffset(29, 72), fn.getProjectSlotSummary(state.projectSlot), Color3.fromRGB(255, 225, 140), 10)
	local slotNextBtn = mBtn(pReel, UDim2.fromOffset(26, 28), UDim2.fromOffset(164, 72), Color3.fromRGB(32, 38, 50), ">", Color3.fromRGB(230, 238, 250), 12)
	local saveSlotBtn = mBtn(pReel, UDim2.fromOffset(78, 28), UDim2.fromOffset(194, 72), Color3.fromRGB(42, 120, 82), "SAVE P", Color3.fromRGB(255, 255, 255), 10)
	local loadSlotBtn = mBtn(pReel, UDim2.fromOffset(76, 28), UDim2.fromOffset(276, 72), Color3.fromRGB(48, 92, 165), "LOAD P", Color3.fromRGB(255, 255, 255), 10)

	local projNameBox = Instance.new("TextBox")
	projNameBox.Size = UDim2.fromOffset(BODY_W - 6, 26); projNameBox.Position = UDim2.fromOffset(0, 104)
	projNameBox.BackgroundColor3 = Color3.fromRGB(24, 29, 39); projNameBox.PlaceholderText = "Label slot..."
	projNameBox.Text = state.projectName; projNameBox.TextColor3 = Color3.fromRGB(240, 246, 255)
	projNameBox.Font = Enum.Font.GothamMedium; projNameBox.TextSize = 10; projNameBox.ClearTextOnFocus = false; projNameBox.ZIndex = 7; projNameBox.Parent = pReel
	Instance.new("UICorner", projNameBox).CornerRadius = UDim.new(0, 5)

	local function syncProjectSlotUI()
		local s = math.clamp(state.projectSlot, 1, PROJECT_SLOT_COUNT)
		state.projectSlot = s
		slotPillLbl.Text = fn.getProjectSlotSummary(s)
		saveSlotBtn.Text = string.format("SAVE P%02d", s)
		loadSlotBtn.Text = string.format("LOAD P%02d", s)
		if state.projectSlotMeta[s] then projNameBox.Text = state.projectSlotMeta[s]
		else projNameBox.Text = "Slot " .. tostring(s) end
	end

	slotPrevBtn.MouseButton1Click:Connect(function()
		state.projectSlot = ((state.projectSlot - 2) % PROJECT_SLOT_COUNT) + 1
		syncProjectSlotUI()
		fn.markAutosaveDirty()
	end)
	slotNextBtn.MouseButton1Click:Connect(function()
		state.projectSlot = (state.projectSlot % PROJECT_SLOT_COUNT) + 1
		syncProjectSlotUI()
		fn.markAutosaveDirty()
	end)
	saveSlotBtn.MouseButton1Click:Connect(function()
		local ok, msg = fn.saveProjectSlot(state.projectSlot, projNameBox.Text)
		syncProjectSlotUI()
		fn.setLiveStatus(msg)
	end)
	loadSlotBtn.MouseButton1Click:Connect(function()
		local ok, msg = fn.loadProjectSlot(state.projectSlot)
		syncProjectSlotUI()
		fn.setLiveStatus(msg)
	end)

	local dBox = mInfo(pReel, UDim2.fromOffset(BODY_W - 6, 256), UDim2.fromOffset(0, 136), "Belum ada fixture.", Color3.fromRGB(190, 205, 228), 11)
	-- sembunyikan / munculkan panel PLAY (pill bawah)
	local hidePanelBtn = mBtn(pReel, UDim2.fromOffset(183, 28), UDim2.fromOffset(0, 400), Color3.fromRGB(58, 58, 58), "SEMBUNYIKAN PANEL", Color3.fromRGB(230, 238, 250), 10)
	hidePanelBtn.MouseButton1Click:Connect(function()
		if fn.setPlayPanelVisible then fn.setPlayPanelVisible(false) end
	end)
	local showPanelBtn = mBtn(pReel, UDim2.fromOffset(183, 28), UDim2.fromOffset(191, 400), Color3.fromRGB(0, 125, 143), "MUNCULKAN PANEL", Color3.fromRGB(240, 250, 255), 10)
	showPanelBtn.MouseButton1Click:Connect(function()
		if fn.setPlayPanelVisible then fn.setPlayPanelVisible(true) end
	end)
	pReel.CanvasSize = UDim2.fromOffset(0, 436)
	dBox.Font = Enum.Font.Code; dBox.TextXAlignment = Enum.TextXAlignment.Left; dBox.TextYAlignment = Enum.TextYAlignment.Top; dBox.TextWrapped = true

	fn.syncParamAndFader = function()
		local r = math.clamp(state.paramRatios[state.activeParam] or 0, 0, 1)
		local meta = PARAM_META[state.activeParam] or { label = state.activeParam, kind = "dmx" }
		pPill.Text = meta.label
		fFill.Size = UDim2.new(r, 0, 1, 0)
		local v = math.clamp(math.floor(r * MAX_VALUE + 0.5), 0, 255)
		if meta.kind == "pan" then fVal.Text = v .. " (" .. math.floor(r * PAN_MAX_DEG + 0.5) .. "°)"
		elseif meta.kind == "tilt" then fVal.Text = v .. " (" .. math.floor(r * TILT_MAX_DEG + 0.5) .. "°)"
		elseif meta.kind == "percent" then fVal.Text = v .. " (" .. math.floor(r * 100 + 0.5) .. "%)"
		else fVal.Text = tostring(v) end
	end

	fn.refreshMainSlotsUI = function()
		local u = state.universe; fn.ensureUniverse(u)
		local activeChase = fn.hasActiveChaseJobs()
		for i = 1, CUE_SLOT_COUNT do
			local s = state.cueSlotsByUniv[u][i]
			cueBtns[i].Text = s and ("C" .. i .. "\n" .. s.name) or ("C" .. i .. "\nEMPTY")
			cueBtns[i].BackgroundColor3 = s and ((state.activeCueSlot == i) and Color3.fromRGB(52, 118, 212) or Color3.fromRGB(32, 46, 68)) or Color3.fromRGB(26, 31, 42)
		end
		for i = 1, CHASE_SLOT_COUNT do
			local s = state.chaseSlotsByUniv[u][i]
			local nSt = (s and s.seq) and #s.seq or 0
			chsBtns[i].Text = s and ("CS" .. i .. "\n" .. (s.name or ("CS" .. i)) .. (nSt > 0 and (" · " .. nSt) or "")) or ("CS" .. i .. "\nEMPTY")
			chsBtns[i].BackgroundColor3 = s and ((state.activeChaseSlot == i and activeChase) and Color3.fromRGB(180, 95, 32) or Color3.fromRGB(46, 40, 28)) or Color3.fromRGB(26, 30, 39)
			if fn.getSeqSel and fn.getSeqSel() == i and fn.seqIsRunning and fn.seqIsRunning() then chsBtns[i].BackgroundColor3 = Color3.fromRGB(42, 115, 78) elseif fn.getSeqSel and fn.getSeqSel() == i then chsBtns[i].BackgroundColor3 = Color3.fromRGB(48, 92, 165) end
		end
		for i = 1, STANDBY_SLOT_COUNT do
			local s = state.standbySlotsByUniv[u][i]
			sbyBtns[i].Text = s and ("SBY" .. i .. " • " .. s.name) or ("SBY" .. i .. " • EMPTY")
			sbyBtns[i].BackgroundColor3 = s and ((state.activeStandbySlot == i) and Color3.fromRGB(42, 115, 78) or Color3.fromRGB(28, 46, 40)) or Color3.fromRGB(26, 34, 33)
		end
		if state.ui.prismStdBtn then
			if state.prismMode == "PRISM" then
				state.ui.prismStdBtn.Text = "PRISMA • ON"
				state.ui.prismStdBtn.BackgroundColor3 = Color3.fromRGB(58, 118, 195)
			else
				state.ui.prismStdBtn.Text = "PRISMA"
				state.ui.prismStdBtn.BackgroundColor3 = Color3.fromRGB(36, 48, 72)
			end
		end
		if state.ui.prismLinBtn then
			if state.prismMode == "LINEAR" then
				state.ui.prismLinBtn.Text = "LIN • ON"
				state.ui.prismLinBtn.BackgroundColor3 = Color3.fromRGB(58, 118, 195)
			else
				state.ui.prismLinBtn.Text = "LIN"
				state.ui.prismLinBtn.BackgroundColor3 = Color3.fromRGB(36, 48, 72)
			end
		end
		if state.ui.prismRotBtn then
			if state.prismRotateActive then
				state.ui.prismRotBtn.Text = "ROTATE ON"
				state.ui.prismRotBtn.BackgroundColor3 = Color3.fromRGB(48, 130, 84)
			else
				state.ui.prismRotBtn.Text = "ROTATE OFF"
				state.ui.prismRotBtn.BackgroundColor3 = Color3.fromRGB(72, 48, 48)
			end
		end
	end

	fn.refreshGridAndLabels = function()
		local dev = AVAILABLE_DEVICE_TYPES[state.addDeviceIdx]
		univB.Text = "U" .. state.universe; devLbl.Text = fn.getShortTag(dev); cntLbl.Text = tostring(state.addCount)
		addBtn.Text = (state.addCount > 1) and ("+ Patch x" .. state.addCount) or "+ Patch"
		local prof = fn.getProfile(dev); local sp = prof.Span or 8
		local list = state.patchedByUniv[state.universe] or {}
		local nextStart = (#list > 0) and (list[#list].EndAddress + 1) or 1
		pSum.Text = string.format("Auto Addr: U%d Ch %d-%d", state.universe, nextStart, nextStart + (sp * state.addCount) - 1)

		for _, ch in ipairs(gFrame:GetChildren()) do if ch:IsA("TextButton") then ch:Destroy() end end
		local slots = state.shapeSlotsByUniv[state.universe] or {}
		local badges, lines = {}, {}
		for idx, item in ipairs(list) do
			local tag = fn.getShortTag(item.Type); local sel = state.selectedIndices[idx] == true
			local b = mBtn(gFrame, UDim2.fromOffset(66, 40), UDim2.fromOffset(0, 0), sel and Color3.fromRGB(52, 118, 212) or Color3.fromRGB(30, 36, 48), "#" .. idx .. " " .. tag .. "\n@" .. item.Address, Color3.fromRGB(245, 248, 255), 10)
			b.LayoutOrder = idx
			b.MouseButton1Click:Connect(function()
				state.activeBoxIndex = idx
				state.selectedIndices[idx] = (not sel) and true or nil
				fn.markAutosaveDirty()
				fn.refreshGridAndLabels()
			end)
			table.insert(badges, "#" .. idx .. "(" .. tag .. "@" .. item.Address .. ")")
			table.insert(lines, string.format("%s#%d %-18s %d-%d", sel and "*" or " ", idx, item.Type, item.Address, item.EndAddress))
		end
		local targets, expSel = fn.getTargetFixtures()
		if #badges == 0 then
			aBadge.Text = "U" .. state.universe .. " • Kosong"
			dBox.Text = "Kosong • Remote: " .. state.remoteSrc
		else
			aBadge.Text = "U" .. state.universe .. " • " .. table.concat(badges, " ")
			dBox.Text = fn.summarizeTargetsAndDimmers(targets, expSel) .. "\n" .. table.concat(lines, "\n")
		end
		chModeB.Text = CHASE_MODES[resolveChaseModeIdx(state.chaseModeIdx, 1)] or "Chase"
		syncProjectSlotUI()
		fn.refreshShapeUI(); fn.refreshMainSlotsUI(); fn.syncParamAndFader()
	end

	local function applyRatio(pName: string, ratio: number)
		fn.cancelCueTransition()
		if pName == "Dimmer" and ratio > 0 then fn.cancelDimmerBrake() end
		local r = math.clamp(ratio, 0, 1)
		state.paramRatios[pName] = r
		local scaled = r * MAX_VALUE
		local cVal = math.clamp(math.floor(scaled), 0, 255)
		local fValNum = math.clamp(math.floor((scaled - cVal) * MAX_VALUE + 0.5), 0, 255)
		local slots = state.shapeSlotsByUniv[state.universe]
		for _, item in ipairs(fn.getTargetFixtures()) do
			local sl = slots and slots[item.Index]
			local shapeDrivingAxis = (sl and sl.running) and (pName == "Pan" or pName == "Tilt")
			if shapeDrivingAxis then
				if pName == "Pan" then sl.basePan = r elseif pName == "Tilt" then sl.baseTilt = r end
			else
				if pName == "Dimmer" and cVal > 0 then fn.ensureShutterOpenIfNeeded(state.universe, item, cVal, false) end
				if type(item.Profile[pName]) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile[pName], cVal, false) end
				if pName == "Pan" and type(item.Profile.PanFine) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.PanFine, fValNum, false)
				elseif pName == "Tilt" and type(item.Profile.TiltFine) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.TiltFine, fValNum, false) end
			end
		end
		fn.markAutosaveDirty()
		fn.syncParamAndFader()
	end

	local function setSpreadDeg(deg: number)
		local clamped = math.clamp(math.floor(deg + 0.5), 0, SPREAD_MAX_DEG)
		state.shapeSpread = clamped
		local slots = state.shapeSlotsByUniv[state.universe] or {}
		for _, item in ipairs(fn.getTargetFixtures()) do
			local sl = slots[item.Index]
			if sl and sl.running then sl.spread = clamped end
		end
		fn.markAutosaveDirty()
		fn.refreshSpreadUI()
	end

	local activeDragKind, activeInputObj = nil, nil
	local dStart, sPos = Vector2.zero, UDim2.new()

	local function isPointerBegin(inp: InputObject): boolean
		return inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch
	end
	local function updFaderX(px: number)
		applyRatio(state.activeParam, math.clamp((px - fTrack.AbsolutePosition.X) / math.max(1, fTrack.AbsoluteSize.X), 0, 1))
	end
	local function updSpreadX(px: number)
		local r = math.clamp((px - sprTrack.AbsolutePosition.X) / math.max(1, sprTrack.AbsoluteSize.X), 0, 1)
		setSpreadDeg(r * SPREAD_MAX_DEG)
	end
	local function releaseDrag(inp: InputObject)
		if activeInputObj == inp or inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			if activeDragKind == "WIN" then
				state.winPosOffset = { x = mf.Position.X.Offset, y = mf.Position.Y.Offset }
				fn.markAutosaveDirty()
			end
			activeDragKind, activeInputObj = nil, nil
			pPref.ScrollingEnabled = true
		end
	end

	hdr.InputBegan:Connect(function(inp)
		if not activeDragKind and isPointerBegin(inp) then
			activeDragKind, activeInputObj = "WIN", inp
			dStart = Vector2.new(inp.Position.X, inp.Position.Y)
			sPos = mf.Position
		end
	end)
	hdr.InputChanged:Connect(function(inp)
		if activeDragKind == "WIN" and (inp == activeInputObj or inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local d = Vector2.new(inp.Position.X, inp.Position.Y) - dStart
			mf.Position = UDim2.new(sPos.X.Scale, sPos.X.Offset + d.X, sPos.Y.Scale, sPos.Y.Offset + d.Y)
		end
	end)
	hdr.InputEnded:Connect(releaseDrag)

	fTrack.InputBegan:Connect(function(inp)
		if not activeDragKind and isPointerBegin(inp) then
			activeDragKind, activeInputObj = "FADER", inp
			pPref.ScrollingEnabled = false
			updFaderX(inp.Position.X)
		end
	end)
	fTrack.InputChanged:Connect(function(inp)
		if activeDragKind == "FADER" and (inp == activeInputObj or inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			updFaderX(inp.Position.X)
		end
	end)
	fTrack.InputEnded:Connect(releaseDrag)

	sprTrack.InputBegan:Connect(function(inp)
		if not activeDragKind and isPointerBegin(inp) then
			activeDragKind, activeInputObj = "SPREAD", inp
			pPref.ScrollingEnabled = false
			updSpreadX(inp.Position.X)
		end
	end)
	sprTrack.InputChanged:Connect(function(inp)
		if activeDragKind == "SPREAD" and (inp == activeInputObj or inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			updSpreadX(inp.Position.X)
		end
	end)
	sprTrack.InputEnded:Connect(releaseDrag)

	devPrev.MouseButton1Click:Connect(function() state.addDeviceIdx = ((state.addDeviceIdx - 2) % #AVAILABLE_DEVICE_TYPES) + 1; fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)
	devNext.MouseButton1Click:Connect(function() state.addDeviceIdx = (state.addDeviceIdx % #AVAILABLE_DEVICE_TYPES) + 1; fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)
	cntMin.MouseButton1Click:Connect(function() state.addCount = math.clamp(state.addCount - 1, 1, MAX_PATCH_COUNT); fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)
	cntPls.MouseButton1Click:Connect(function() state.addCount = math.clamp(state.addCount + 1, 1, MAX_PATCH_COUNT); fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)
	addBtn.MouseButton1Click:Connect(function()
		local prof = fn.getProfile(AVAILABLE_DEVICE_TYPES[state.addDeviceIdx]); local sp = prof.Span or 8
		local list = state.patchedByUniv[state.universe]; local added = {}
		for _ = 1, state.addCount do
			local st = (#list > 0) and (list[#list].EndAddress + 1) or 1
			local it = { Index = #list + 1, Type = AVAILABLE_DEVICE_TYPES[state.addDeviceIdx], Address = st, EndAddress = st + sp - 1, Profile = prof }
			table.insert(list, it); table.insert(added, it); fn.applyCurrentRatiosToItem(state.universe, it, true)
		end
		fn.flushAllDmxQueue()
		state.selectedIndices = {}; for _, it in ipairs(added) do state.selectedIndices[it.Index] = true end
		state.activeBoxIndex = added[#added] and added[#added].Index or nil
		fn.markAutosaveDirty()
		fn.refreshGridAndLabels()
	end)
	univB.MouseButton1Click:Connect(function()
		fn.stopAllShapesInUniverse(state.universe, true, true); fn.stopDimmerChase(true, true, true)
		state.universe = (state.universe == 1) and 2 or 1; state.selectedIndices = {}; state.activeBoxIndex = nil
		fn.markAutosaveDirty()
		fn.refreshGridAndLabels()
	end)

	local function stepP(d: number)
		local list = state.patchedByUniv[state.universe] or {}
		local it = state.activeBoxIndex and list[state.activeBoxIndex]
		local ps = it and fn.getParamListForDevice(it.Type) or { "Dimmer", "Shutter", "Red", "Green", "Blue", "White" }
		local idx = 1; for i, p in ipairs(ps) do if p == state.activeParam then idx = i; break end end
		state.activeParam = ps[((idx - 1 + d) % #ps) + 1]
		fn.markAutosaveDirty()
		fn.syncParamAndFader()
	end
	pPrev.MouseButton1Click:Connect(function() stepP(-1) end); pNext.MouseButton1Click:Connect(function() stepP(1) end); pPill.MouseButton1Click:Connect(function() stepP(1) end)
	zBtn.MouseButton1Click:Connect(function() applyRatio(state.activeParam, 0) end)
	fBtn.MouseButton1Click:Connect(function() applyRatio(state.activeParam, 1) end)

	state.ui.chaseToggleBtn.MouseButton1Click:Connect(function()
		if fn.hasActiveChaseJobs() then fn.stopDimmerChase(true, false, false); fn.setLiveStatus("Chase STOP")
		else fn.startDimmerChase(false); fn.setLiveStatus("Chase ON") end
		fn.refreshMainSlotsUI()
	end)
	chModeB.MouseButton1Click:Connect(function() state.chaseModeIdx = (resolveChaseModeIdx(state.chaseModeIdx, 1) % #CHASE_MODES) + 1; state.chasePulseMode = (CHASE_MODES[state.chaseModeIdx] == "Blink"); fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)
	chSlowB.MouseButton1Click:Connect(function() state.chaseStepDelay = math.clamp(state.chaseStepDelay + 0.02, 0.02, 1.0); chSpdL.Text = string.format("%.2fs", state.chaseStepDelay); fn.syncRunningChaseSpeed(); fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)
	chFastB.MouseButton1Click:Connect(function() state.chaseStepDelay = math.clamp(state.chaseStepDelay - 0.02, 0.02, 1.0); chSpdL.Text = string.format("%.2fs", state.chaseStepDelay); fn.syncRunningChaseSpeed(); fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)
	chDirB.MouseButton1Click:Connect(function() state.chaseReverse = not state.chaseReverse; fn.markAutosaveDirty(); fn.refreshGridAndLabels() end)

	state.ui.shapeToggleBtn.MouseButton1Click:Connect(function() fn.applyOrToggleTargetsShape(false, true); fn.refreshGridAndLabels() end)
	state.ui.shapeTypeBtn.MouseButton1Click:Connect(function() state.shapeTypeIdx = (state.shapeTypeIdx % #SHAPE_TYPES) + 1; fn.markAutosaveDirty(); fn.refreshShapeUI() end)
	state.ui.shapeDirBtn.MouseButton1Click:Connect(function() state.shapeReverse = not state.shapeReverse; fn.markAutosaveDirty(); fn.refreshShapeUI() end)
	szMin.MouseButton1Click:Connect(function() state.shapeSize = math.clamp(state.shapeSize - 5, 5, 255); fn.markAutosaveDirty(); fn.refreshShapeUI() end)
	szPls.MouseButton1Click:Connect(function() state.shapeSize = math.clamp(state.shapeSize + 5, 5, 255); fn.markAutosaveDirty(); fn.refreshShapeUI() end)
	spMin.MouseButton1Click:Connect(function() state.shapeSpeed = math.clamp(state.shapeSpeed - 0.25, 0.25, 4.0); fn.markAutosaveDirty(); fn.refreshShapeUI() end)
	spPls.MouseButton1Click:Connect(function() state.shapeSpeed = math.clamp(state.shapeSpeed + 0.25, 0.25, 4.0); fn.markAutosaveDirty(); fn.refreshShapeUI() end)
	srMin.MouseButton1Click:Connect(function() setSpreadDeg(state.shapeSpread - 15) end)
	srPls.MouseButton1Click:Connect(function() setSpreadDeg(state.shapeSpread + 15) end)

	local function doBO()
		fn.cancelCueTransition(); fn.stopDimmerChase(false, true, true); state.activeCueSlot = nil; state.paramRatios.Dimmer = 0
		fn.brakeDimmerPakem(state.universe, state.patchedByUniv[state.universe] or {}, BRAKE_DURATION)
		fn.markAutosaveDirty()
		fn.setLiveStatus("BLACKOUT"); fn.syncParamAndFader(); fn.refreshMainSlotsUI()
	end
	boPref.MouseButton1Click:Connect(doBO); boReel.MouseButton1Click:Connect(doBO)
	mFull.MouseButton1Click:Connect(function()
		state.paramRatios.Dimmer = 1
		for _, item in ipairs(state.patchedByUniv[state.universe] or {}) do
			fn.ensureShutterOpenIfNeeded(state.universe, item, MAX_VALUE, true)
			if type(item.Profile.Dimmer) == "number" then fn.sendChannelValue(state.universe, item.Address + item.Profile.Dimmer, MAX_VALUE, true) end
		end
		fn.flushAllDmxQueue(); fn.markAutosaveDirty(); fn.setLiveStatus("ALL DIM 255"); fn.syncParamAndFader()
	end)
	cPat.MouseButton1Click:Connect(function()
		fn.stopAllShapesInUniverse(state.universe, false, true); fn.stopDimmerChase(false, true, true)
		state.patchedByUniv[state.universe], state.shapeSlotsByUniv[state.universe], state.selectedIndices, state.activeBoxIndex = {}, {}, {}, nil
		buffer.fill(state.univBuffers[state.universe], 0, 0, MAX_CHANNELS)
		fn.markAutosaveDirty()
		fn.refreshGridAndLabels()
	end)

	-- ===== Floating PLAY panel (pill bawah: CS1–CS5, C1–C6, OFF) =====
	do
		local Players = game:GetService("Players")
		local UIS = game:GetService("UserInputService")
		local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
		local old = pg:FindFirstChild("DMXPlayPanel")
		if old then old:Destroy() end

		local psg = Instance.new("ScreenGui")
		psg.Name = "DMXPlayPanel"; psg.ResetOnSpawn = false; psg.DisplayOrder = 60
		psg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; psg.Parent = pg
		fn.setPlayPanelVisible = function(v: boolean) psg.Enabled = v end

		local PANEL_W, PANEL_H = 380, 44
		local pf = Instance.new("Frame")
		pf.Size = UDim2.fromOffset(PANEL_W, PANEL_H)
		pf.AnchorPoint = Vector2.new(0.5, 1)
		pf.Position = UDim2.new(0.5, 0, 1, -16)
		pf.BackgroundColor3 = Color3.fromRGB(16, 19, 26); pf.BackgroundTransparency = 0.1; pf.BorderSizePixel = 0
		pf.Active = true; pf.Parent = psg
		local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, PANEL_H / 2); corner.Parent = pf
		local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(60, 80, 110); stroke.Thickness = 1; stroke.Parent = pf

		-- gagang geser (≡)
		local handle = Instance.new("TextButton")
		handle.Size = UDim2.fromOffset(28, 34); handle.Position = UDim2.fromOffset(6, 5)
		handle.BackgroundTransparency = 1; handle.Text = "≡"; handle.Font = Enum.Font.Code; handle.TextSize = 18
		handle.TextColor3 = Color3.fromRGB(165, 225, 255); handle.AutoButtonColor = false; handle.Parent = pf

		local dragging, dragStart, startPos = false, nil, nil
		handle.InputBegan:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				dragging = true; dragStart = inp.Position; startPos = pf.Position
			end
		end)
		UIS.InputChanged:Connect(function(inp)
			if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
				local d = inp.Position - dragStart
				pf.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end)
		UIS.InputEnded:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then dragging = false end
		end)

		-- area tombol bisa digeser ke samping
		local scroll = Instance.new("ScrollingFrame")
		scroll.Position = UDim2.fromOffset(38, 4); scroll.Size = UDim2.fromOffset(PANEL_W - 44, PANEL_H - 8)
		scroll.BackgroundTransparency = 1; scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 3; scroll.ScrollingDirection = Enum.ScrollingDirection.X
		scroll.CanvasSize = UDim2.fromOffset(660, 0); scroll.Parent = pf

		local function pbtn(x, w, text, color, onClick)
			local b = Instance.new("TextButton")
			b.Position = UDim2.fromOffset(x, 0); b.Size = UDim2.fromOffset(w, PANEL_H - 8)
			b.BackgroundColor3 = color; b.BorderSizePixel = 0; b.AutoButtonColor = true
			b.Text = text; b.Font = Enum.Font.Code; b.TextSize = 11; b.TextColor3 = Color3.fromRGB(225, 235, 250)
			local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 12); c.Parent = b
			b.Parent = scroll
			b.MouseButton1Click:Connect(onClick)
			return b
		end

		local x = 0
		-- CS1–CS5: klik = pilih target + play, klik lagi yang lagi main = STOP
		for i = 1, 5 do
			pbtn(x, 52, "CS" .. i, Color3.fromRGB(34, 42, 56), function()
				if fn.seqIsRunning() and fn.getSeqSel() == i then
					fn.seqStop()
				else
					fn.selectSeqTarget(i)
					fn.seqPlay()
				end
				fn.refreshMainSlotsUI()
			end)
			x = x + 56
		end
		-- C1–C6: recall cue, sama kayak tombol C di Main
		for i = 1, 6 do
			pbtn(x, 46, "C" .. i, Color3.fromRGB(28, 34, 46), function()
				fn.ensureUniverse(state.universe)
				local ex = state.cueSlotsByUniv[state.universe][i]
				if not ex then fn.setLiveStatus("C" .. i .. " kosong"); return end
				if state.activeCueSlot == i then
					fn.stopActiveCue(state.universe, ex)
				else
					fn.applySceneSnapshot(state.universe, ex, CUE_TRANSITION_DURATION)
					state.activeCueSlot = i
				end
				fn.refreshMainSlotsUI()
			end)
			x = x + 50
		end
		-- OFF: matiin chase + CS yang lagi main
		pbtn(x, 52, "OFF", Color3.fromRGB(92, 36, 40), function()
			fn.stopDimmerChase(true, false, false)
			if fn.seqIsRunning() then fn.seqStop() end
			fn.refreshMainSlotsUI()
		end)
	end

	if loadedAutosave then
		for u, list in pairs(state.patchedByUniv) do
			for _, item in ipairs(list) do fn.applyCurrentRatiosToItem(u, item, true) end
		end
		task.spawn(function() fn.flushAllDmxQueue() end)
	end

	snapPage(0)
	fn.refreshGridAndLabels()
end
