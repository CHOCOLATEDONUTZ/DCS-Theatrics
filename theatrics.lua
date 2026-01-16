--[[
================================================================================
  DCS MOOSE THEATRICS SCRIPT - v3.0
  Author: Eagle Dynamics Scripting Team
  
  Creates dynamic warzone ambiance around designated Areas of Operation (AO).
  Supports multiple simultaneous AOs, F10 radio menus, and failure tracking.
  Requires MOOSE framework loaded before this script.
  
  FEATURES v3.0:
  - Multi-instance support (run theatrics on multiple zones simultaneously)
  - Comprehensive F10 radio menu for testing and control
  - Zone filtering (excludes airbases/FARPs/parking circles)
  - Mission failure tracking with dramatic messages
  - Hot-swap active AO via menu
  - Points/Actions system for win/loss tracking
  - Safety buffer from airbases and friendly units
  - 3D positional audio from lfs sounds folder
  - Convoy escort follows convoy, units move after spawn
  - Theatrics duration limits (5-10 min, max concurrent)
================================================================================
--]]

--- @type THEATRICS_MANAGER
THEATRICS_MANAGER = {
  ClassName = "THEATRICS_MANAGER",
  version = "3.0",
  instances = {},           -- All active THEATRICS instances
  active_ao = nil,          -- Currently selected AO for menu commands
  menu_root = nil,          -- F10 menu root
  neutral_airbases = {},    -- Airbases to potentially "light up"
  points = {                -- Points/Actions system
    blue = 0,
    red = 0,
  },
  actions_mode = false,     -- When true, theatrics become mini-missions
}

--------------------------------------------------------------------------------
-- GLOBAL CONFIG (shared across instances)
--------------------------------------------------------------------------------

THEATRICS_GLOBAL = {
  -- Sounds directory (lfs path)
  sounds_path = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/",
  
  -- Safety buffer from airbases (meters) - 1.5 nautical miles = 2778m
  airbase_buffer = 2778,
  
  -- Safety buffer from friendly/enemy groups (meters)
  group_buffer = 500,
  
  -- Minimum spacing between effects (smoke, fire, explosions)
  effect_spacing = 50,
  
  -- Theatrics duration limits (seconds)
  min_duration = 300,    -- 5 minutes
  max_duration = 600,    -- 10 minutes
  
  -- Max concurrent theatrics
  max_concurrent = 3,
  
  -- Current active theatrics count
  active_theatrics = 0,
  
  -- Menu config
  max_airbase_menu_items = 4,
  
  -- Track placed effects to avoid stacking
  placed_effects = {},
}

--------------------------------------------------------------------------------
-- THEATRICS CLASS (Instance-based)
--------------------------------------------------------------------------------

--- @type THEATRICS
THEATRICS = {}
THEATRICS.__index = THEATRICS

-- Class method to create new instance
function THEATRICS:New(instanceName)
  local self = setmetatable({}, THEATRICS)
  
  self.name = instanceName or ("THEATRICS_" .. math.random(1000, 9999))
  self.version = "3.0"
  
  -- Configuration (per-instance)
  self.Config = {
    intensity_mode = 2,
    radio_enabled = true,
    sounds_enabled = true,
    distance = {
      [1] = { min = 300, max = 1500 },      -- Close (user-modified)
      [2] = { min = 1609, max = 8045 },     -- Normal: 1-5 miles
      [3] = { min = 4827, max = 8045 }      -- Far: 3-5 miles
    },
    main_interval = 180,
    main_variance = 0.3,
    flyby_interval = 1200,
    atc_interval = 300,
    max_active_gunfights = 2,
    max_active_fires = 8,
    max_active_convoys = 2,
    max_active_air = 6,
    blue_country = country.id.CJTF_BLUE,
    red_country = country.id.CJTF_RED,
  }
  
  -- State (per-instance)
  self.State = {
    initialized = false,
    running = false,
    current_obj = nil,
    current_obj_name = nil,
    ao_zones = nil,
    active = {
      gunfights = 0,
      fires = 0,
      convoys = 0,
      air_traffic = 0,
      artillery = 0,
    },
    spawned_groups = {},
    spawned_markers = {},
    tracked_missions = {},  -- For failure tracking
    main_scheduler = nil,
    feature_schedulers = {},
    rat_objects = {},
  }
  
  -- Templates
  self.Templates = {
    BLUE_INF_1 = "THEATRICS_BLUE_INF_1",
    BLUE_INF_2 = "THEATRICS_BLUE_INF_2",
    BLUE_INF_INSERT = "THEATRICS_BLUE_INF_INSERT",
    BLUE_EVAC = "THEATRICS_BLUE_EVAC",
    RED_INF_STATIC_1 = "THEATRICS_RED_INF_STATIC_1",
    RED_INF_STATIC_2 = "THEATRICS_RED_INF_STATIC_2",
    RED_INF_STATIC_3 = "THEATRICS_RED_INF_STATIC_3",
    RED_TECHNICAL = "THEATRICS_RED_TECHNICAL",
    RED_PATROL_1 = "THEATRICS_RED_PATROL_1",
    RED_ASSAULT = "THEATRICS_RED_ASSAULT",
    ARTY_M109 = "THEATRICS_ARTY_M109",
    BLUE_HELO_UH60 = "THEATRICS_BLUE_HELO_UH60",
    CASEVAC_UH60 = "THEATRICS_CASEVAC_UH60",
    OH58_ESCORT = "THEATRICS_OH58_ESCORT",
    RED_HELO_MI8 = "THEATRICS_RED_HELO_MI8",
    RAT_C130 = "THEATRICS_RAT_C130",
    RAT_F16 = "THEATRICS_RAT_F16",
    RAT_F18 = "THEATRICS_RAT_F18",
    RAT_UH1H = "THEATRICS_RAT_UH1H",
    RAT_MI8 = "THEATRICS_RAT_MI8",
    CONVOY_HEAVY = "THEATRICS_CONVOY_HEAVY",
    CONVOY_SUPPLY = "THEATRICS_CONVOY_SUPPLY",
  }
  
  -- Sounds
  self.sounds={
    arty_warning = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_arty_warning.ogg",
    arty_splash = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_arty_splash.ogg",
    police_radio = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_police_radio.wav",
    panic_radio = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_panic_radio.wav",
    casevac_report = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_casevac_report.wav",
    gunfire_ambient = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_gunfire_ambient.wav",
    civilian_ambient = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_civilian_ambient.ogg",
    mission_failed = "C:/Users/theod/Saved Games/DCS.openbeta/Scripts/Sounds/theatrics_mission_failed.ogg",
  }
  
  env.info("[THEATRICS:" .. self.name .. "] Instance created")
  return self
end

--------------------------------------------------------------------------------
-- ZONE FILTERING (Excludes Airbases and FARPs)
--------------------------------------------------------------------------------

function THEATRICS:IsValidZone(zoneName)
  -- Exclude zones with FARP in name
  if string.find(string.upper(zoneName), "FARP") then
    return false
  end
  
  -- Exclude airbase zones
  local airbases = AIRBASE.GetAllAirbases()
  if airbases then
    for _, ab in pairs(airbases) do
      local abName = ab:GetName()
      if string.find(string.upper(zoneName), string.upper(abName)) then
        return false
      end
    end
  end
  
  return true
end

function THEATRICS:CatalogueZones()
  self.State.ao_zones = SET_ZONE:New()
    :FilterPrefixes("AO-")
    :FilterOnce()
  
  local count = 0
  local validZones = {}
  
  self.State.ao_zones:ForEachZone(function(zone)
    local zoneName = zone:GetName()
    if self:IsValidZone(zoneName) then
      count = count + 1
      table.insert(validZones, zone)
      env.info("[THEATRICS:" .. self.name .. "] Valid AO zone: " .. zoneName)
    else
      env.info("[THEATRICS:" .. self.name .. "] Excluded zone (airbase/FARP): " .. zoneName)
    end
  end)
  
  self.State.valid_ao_zones = validZones
  env.info("[THEATRICS:" .. self.name .. "] Total valid AO zones: " .. count)
  return count
end

--------------------------------------------------------------------------------
-- INITIALIZATION & CONFIGURATION
--------------------------------------------------------------------------------

function THEATRICS:Init()
  env.info("[THEATRICS:" .. self.name .. "] Initializing v" .. self.version)
  self:CatalogueZones()
  self.State.initialized = true
  env.info("[THEATRICS:" .. self.name .. "] Initialization complete")
  return self
end

function THEATRICS:SetMode(mode)
  if mode >= 1 and mode <= 3 then
    self.Config.intensity_mode = mode
    local names = {"Close & Personal", "Normal", "Far Out"}
    env.info("[THEATRICS:" .. self.name .. "] Mode: " .. names[mode])
  end
  return self
end

function THEATRICS:SetRadioEnabled(enabled)
  self.Config.radio_enabled = enabled
  return self
end

function THEATRICS:SetSoundsEnabled(enabled)
  self.Config.sounds_enabled = enabled
  return self
end

function THEATRICS:SetObjective(zoneName)
  local zone = ZONE:FindByName(zoneName)
  if zone then
    self.State.current_obj = zone
    self.State.current_obj_name = zoneName
    env.info("[THEATRICS:" .. self.name .. "] Objective: " .. zoneName)
  else
    env.warning("[THEATRICS:" .. self.name .. "] Zone not found: " .. zoneName)
  end
  return self
end

--------------------------------------------------------------------------------
-- UTILITY FUNCTIONS
--------------------------------------------------------------------------------

function THEATRICS:GetDistanceRange()
  return self.Config.distance[self.Config.intensity_mode]
end

function THEATRICS:GetRandomPointAtDistance(centerCoord)
  local range = self:GetDistanceRange()
  local distance = math.random(range.min, range.max)
  local angle = math.random() * 2 * math.pi
  local offsetX = distance * math.cos(angle)
  local offsetY = distance * math.sin(angle)
  return COORDINATE:New(centerCoord.x + offsetX, centerCoord.y, centerCoord.z + offsetY), distance
end

function THEATRICS:GetZoneCenter()
  if self.State.current_obj then
    return self.State.current_obj:GetCoordinate()
  end
  return nil
end

function THEATRICS:ThrowBlueSmoke(group)
  if group and group:IsAlive() then
    local coord = group:GetCoordinate()
    if coord then coord:SmokeBlue() end
  end
end

function THEATRICS:SendRadioMessage(text, duration, coal)
  if not self.Config.radio_enabled then return end
  local msg = MESSAGE:New("[" .. self.name .. "] " .. text, duration or 10)
  if coal then msg:ToCoalition(coal) else msg:ToAll() end
end

function THEATRICS:PlaySound(soundName)
  if not self.Config.sounds_enabled then return end
  local filename = self.sounds[soundName]
  if filename then USERSOUND:New(filename):ToAll() end
end

function THEATRICS:CreateMarker(coord, text, coal)
  local marker = MARKER:New(coord, text)
  if coal then marker:ToCoalition(coal) else marker:ToAll() end
  table.insert(self.State.spawned_markers, marker)
  return marker
end

function THEATRICS:TrackGroup(group, missionType)
  if group then
    table.insert(self.State.spawned_groups, {group = group, missionType = missionType or "general"})
    
    -- Track for failure detection
    if missionType == "casevac" or missionType == "convoy" then
      table.insert(self.State.tracked_missions, {
        group = group,
        missionType = missionType,
        alive = true,
        reported = false,
      })
    end
  end
end

function THEATRICS:TemplateExists(templateName)
  return GROUP:FindByName(templateName) ~= nil
end

--------------------------------------------------------------------------------
-- v3.0: SPAWN SAFETY & VALIDATION
--------------------------------------------------------------------------------

-- Check if a coordinate is safe to spawn (not near airbases or groups)
function THEATRICS:IsSpawnSafe(coord)
  if not coord then return false end
  
  -- Check distance from all airbases
  local airbases = AIRBASE.GetAllAirbases()
  if airbases then
    for _, ab in pairs(airbases) do
      local abCoord = ab:GetCoordinate()
      if abCoord then
        local dist = coord:Get2DDistance(abCoord)
        if dist < THEATRICS_GLOBAL.airbase_buffer then
          env.info("[THEATRICS:" .. self.name .. "] Spawn rejected: too close to airbase " .. ab:GetName())
          return false
        end
      end
    end
  end
  
  -- Check distance from blue groups
  local blueGroups = SET_GROUP:New():FilterCoalitions("blue"):FilterOnce()
  blueGroups:ForEachGroupAlive(function(grp)
    local grpCoord = grp:GetCoordinate()
    if grpCoord and coord:Get2DDistance(grpCoord) < THEATRICS_GLOBAL.group_buffer then
      return false
    end
  end)
  
  return true
end

-- Get a safe spawn point, retrying if needed
-- Returns nil if no safe location found (caller must handle this!)
function THEATRICS:GetSafeSpawnPoint(centerCoord, maxAttempts)
  maxAttempts = maxAttempts or 10  -- Increased attempts
  
  for attempt = 1, maxAttempts do
    local spawnCoord = self:GetRandomPointAtDistance(centerCoord)
    if self:IsSpawnSafe(spawnCoord) then
      env.info("[THEATRICS:" .. self.name .. "] Safe spawn found on attempt " .. attempt)
      return spawnCoord
    end
    env.info("[THEATRICS:" .. self.name .. "] Spawn attempt " .. attempt .. " rejected (inside buffer zone)")
  end
  
  -- IMPORTANT: Return NIL if no safe location found - DO NOT spawn in unsafe location
  env.warning("[THEATRICS:" .. self.name .. "] CANCELLED: Could not find safe spawn after " .. maxAttempts .. " attempts - all locations inside buffer zones")
  return nil
end

-- Move unit to ground level after spawn (avoid rooftops)
function THEATRICS:MoveToGround(group)
  if not group or not group:IsAlive() then return end
  
  SCHEDULER:New(nil, function()
    if group and group:IsAlive() then
      local coord = group:GetCoordinate()
      if coord then
        -- Move 50-100m in random direction to get off any structure
        local safeCoord = coord:Translate(math.random(50, 100), math.random(0, 360))
        group:RouteGroundTo(safeCoord, 5, "Off Road")
        env.info("[THEATRICS:" .. self.name .. "] Moving group " .. group:GetName() .. " to ground level")
      end
    end
  end, {}, 3)  -- Short delay after spawn
end

-- Reposition vehicles immediately after spawn
function THEATRICS:RepositionVehicle(group)
  if not group or not group:IsAlive() then return end
  
  SCHEDULER:New(nil, function()
    if group and group:IsAlive() then
      local coord = group:GetCoordinate()
      if coord then
        -- Move to a road if possible, or just move away from spawn point
        local targetCoord = coord:Translate(math.random(100, 200), math.random(0, 360))
        group:RouteGroundTo(targetCoord, 20, "On Road")
        env.info("[THEATRICS:" .. self.name .. "] Repositioning vehicle " .. group:GetName())
      end
    end
  end, {}, 2)
end

--------------------------------------------------------------------------------
-- AUDIO NOTE: DCS scripting does NOT support 3D positional audio.
-- outSoundForCoalition/outSoundForGroup cannot be assigned a location.
-- Only use radio-style sounds via MESSAGE and USERSOUND for immersion.
-- Ambient sounds (gunfire, etc) are NOT possible via scripting at this time.
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- v3.0: EFFECT SPACING (prevent smoke/fire stacking)
--------------------------------------------------------------------------------

-- Get a coordinate that is spaced away from existing effects
function THEATRICS:GetSpacedEffectCoord(centerCoord, minDist, maxDist)
  local maxAttempts = 10
  local spacing = THEATRICS_GLOBAL.effect_spacing
  
  for attempt = 1, maxAttempts do
    local angle = math.random(0, 360)
    local distance = math.random(minDist, maxDist)
    local newCoord = centerCoord:Translate(distance, angle)
    
    -- Check if this location is far enough from all placed effects
    local tooClose = false
    for _, effectCoord in ipairs(THEATRICS_GLOBAL.placed_effects) do
      if newCoord:Get2DDistance(effectCoord) < spacing then
        tooClose = true
        break
      end
    end
    
    if not tooClose then
      -- Record this effect location
      table.insert(THEATRICS_GLOBAL.placed_effects, newCoord)
      
      -- Clear old effects after they expire (clean up after 10 minutes)
      if #THEATRICS_GLOBAL.placed_effects > 100 then
        table.remove(THEATRICS_GLOBAL.placed_effects, 1)
      end
      
      return newCoord
    end
  end
  
  -- Fallback: return a random coord anyway
  local angle = math.random(0, 360)
  local distance = math.random(minDist, maxDist)
  return centerCoord:Translate(distance, angle)
end

--------------------------------------------------------------------------------
-- v3.0: POINTS SYSTEM
--------------------------------------------------------------------------------

-- Award points to a coalition
function THEATRICS_MANAGER:AwardPoints(coal, points, reason)
  if coal == coalition.side.BLUE or coal == "blue" then
    self.points.blue = self.points.blue + points
    MESSAGE:New("BLUE +" .. points .. " pts: " .. reason .. " (Total: " .. self.points.blue .. ")", 10):ToAll()
  else
    self.points.red = self.points.red + points
    MESSAGE:New("RED +" .. points .. " pts: " .. reason .. " (Total: " .. self.points.red .. ")", 10):ToAll()
  end
  env.info("[THEATRICS_MANAGER] Points awarded: " .. coal .. " +" .. points .. " for " .. reason)
end

-- Deduct points (for failures)
function THEATRICS_MANAGER:DeductPoints(coal, points, reason)
  if coal == coalition.side.BLUE or coal == "blue" then
    self.points.blue = math.max(0, self.points.blue - points)
    MESSAGE:New("BLUE -" .. points .. " pts: " .. reason .. " (Total: " .. self.points.blue .. ")", 10):ToAll()
  else
    self.points.red = math.max(0, self.points.red - points)
    MESSAGE:New("RED -" .. points .. " pts: " .. reason .. " (Total: " .. self.points.red .. ")", 10):ToAll()
  end
end

-- Get current score
function THEATRICS_MANAGER:GetScore()
  return self.points.blue, self.points.red
end

--------------------------------------------------------------------------------
-- v3.0: ENEMY MOVEMENT (make groups move toward each other)
--------------------------------------------------------------------------------

function THEATRICS:MakeEnemiesEngage(blueGroup, redGroup)
  if not blueGroup or not redGroup then return end
  if not blueGroup:IsAlive() or not redGroup:IsAlive() then return end
  
  -- Schedule periodic movement toward each other
  SCHEDULER:New(nil, function()
    if blueGroup:IsAlive() and redGroup:IsAlive() then
      local redCoord = redGroup:GetCoordinate()
      if redCoord then
        -- Move blue toward red
        local approachCoord = redCoord:Translate(math.random(20, 50), math.random(0, 360))
        blueGroup:RouteGroundTo(approachCoord, 3, "Off Road")
      end
    end
  end, {}, 30, 60)  -- Every 60 seconds
  
  SCHEDULER:New(nil, function()
    if redGroup:IsAlive() and blueGroup:IsAlive() then
      local blueCoord = blueGroup:GetCoordinate()
      if blueCoord then
        -- Move red toward blue
        local approachCoord = blueCoord:Translate(math.random(20, 50), math.random(0, 360))
        redGroup:RouteGroundTo(approachCoord, 3, "Off Road")
      end
    end
  end, {}, 45, 60)  -- Offset timing
end


--------------------------------------------------------------------------------
-- FAILURE TRACKING & DRAMATIC MESSAGES
--------------------------------------------------------------------------------

function THEATRICS:CheckMissionFailures()
  for _, mission in ipairs(self.State.tracked_missions) do
    if mission.alive and not mission.reported then
      if not mission.group:IsAlive() then
        mission.alive = false
        mission.reported = true
        self:ReportMissionFailure(mission.missionType)
      end
    end
  end
end

function THEATRICS:ReportMissionFailure(missionType)
  local messages = {
    casevac = {
      "DUSTOFF IS DOWN! Repeat, DUSTOFF IS DOWN! They needed your help out there!",
      "We just lost our CASEVAC bird. Those wounded didn't make it. This one's on us.",
      "MEDEVAC destroyed. All souls lost. If only someone had been watching their six...",
    },
    convoy = {
      "AMBUSH! AMBUSH! Convoy is gone! We needed air cover out there!",
      "Supply convoy wiped out. Command is NOT happy. Where was our protection?",
      "Friendly convoy destroyed! Those supplies won't make it to the front now.",
    },
  }
  
  local msgList = messages[missionType]
  if msgList then
    local msg = msgList[math.random(1, #msgList)]
    self:SendRadioMessage("*** " .. msg .. " ***", 20, coalition.side.BLUE)
    self:PlaySound("mission_failed")
    
    -- Screen message for extra drama
    MESSAGE:New("MISSION FAILED: " .. string.upper(missionType) .. " LOST!", 15):ToAll()
  end
end

function THEATRICS:StartFailureMonitor()
  self.State.feature_schedulers.failure_monitor = SCHEDULER:New(nil, function()
    self:CheckMissionFailures()
  end, {}, 10, 30)  -- Check every 30 seconds
end

--------------------------------------------------------------------------------
-- FEATURE 1: MECHANIZED INFANTRY GUNFIGHT
--------------------------------------------------------------------------------

function THEATRICS:SpawnGunfight()
  if self.State.active.gunfights >= self.Config.max_active_gunfights then return end
  if THEATRICS_GLOBAL.active_theatrics >= THEATRICS_GLOBAL.max_concurrent then return end
  
  local center = self:GetZoneCenter()
  if not center then return end
  
  -- Use safe spawn point (will reject if inside airbase buffer)
  local spawnCoord = self:GetSafeSpawnPoint(center)
  if not spawnCoord then
    env.warning("[THEATRICS:" .. self.name .. "] Could not find safe spawn point for gunfight")
    return
  end
  env.info("[THEATRICS:" .. self.name .. "] Spawning BALANCED gunfight at safe location")
  
  -- Track first blue and red for engagement
  local mainBlue = nil
  local mainRed = nil
  local blueCount = 0
  local redCount = 0
  
  -- BALANCED FORCES: Match blue and red counts
  -- Decide how many units per side (1-2 each for fairness)
  local unitsPerSide = math.random(1, 2)
  
  -- Spawn blue infantry
  local blueSpawn1 = SPAWN:New(self.Templates.BLUE_INF_1):InitLimit(1, 1)
  local blueGroup1 = blueSpawn1:SpawnFromCoordinate(spawnCoord)
  if blueGroup1 then
    self:TrackGroup(blueGroup1, "gunfight_blue")
    self:MoveToGround(blueGroup1)
    mainBlue = blueGroup1
    blueCount = blueCount + 1
  end
  
  -- Second blue unit only if we're doing 2v2
  if unitsPerSide >= 2 and self:TemplateExists(self.Templates.BLUE_INF_2) then
    local offset = spawnCoord:Translate(50, math.random(0, 360))
    local blueGroup2 = SPAWN:New(self.Templates.BLUE_INF_2):InitLimit(1, 1):SpawnFromCoordinate(offset)
    if blueGroup2 then
      self:TrackGroup(blueGroup2, "gunfight_blue")
      self:MoveToGround(blueGroup2)
      blueCount = blueCount + 1
    end
  end
  
  -- Spawn MATCHING number of red infantry
  for i = 1, unitsPerSide do
    local templateName = self.Templates["RED_INF_STATIC_" .. math.min(i, 3)]
    if self:TemplateExists(templateName) then
      local redOffset = spawnCoord:Translate(math.random(80, 150), math.random(0, 360))
      local redGroup = SPAWN:New(templateName):InitLimit(1, 1):SpawnFromCoordinate(redOffset)
      if redGroup then
        self:TrackGroup(redGroup, "gunfight_red")
        self:MoveToGround(redGroup)
        if not mainRed then mainRed = redGroup end
        redCount = redCount + 1
      end
    end
  end
  
  -- Only add technical if blue has advantage (rare, 20% chance)
  if math.random() > 0.8 and blueCount > redCount and self:TemplateExists(self.Templates.RED_TECHNICAL) then
    local techOffset = spawnCoord:Translate(math.random(150, 250), math.random(0, 360))
    local techGroup = SPAWN:New(self.Templates.RED_TECHNICAL):InitLimit(1, 1):SpawnFromCoordinate(techOffset)
    if techGroup then
      self:TrackGroup(techGroup, "gunfight_red")
      self:RepositionVehicle(techGroup)
      redCount = redCount + 1
    end
  end
  
  -- Make enemies engage each other
  if mainBlue and mainRed then
    self:MakeEnemiesEngage(mainBlue, mainRed)
  end
  
  -- Blue smoke for friendlies
  SCHEDULER:New(nil, function()
    if blueGroup1 and blueGroup1:IsAlive() then self:ThrowBlueSmoke(blueGroup1) end
  end, {}, 5)
  
  -- Radio message about engagement (no ambient sounds - not possible in DCS scripting)
  self:SendRadioMessage("Troops in contact at grid " .. spawnCoord:ToStringLLDMS(), 10, coalition.side.BLUE)
  
  self.State.active.gunfights = self.State.active.gunfights + 1
  THEATRICS_GLOBAL.active_theatrics = THEATRICS_GLOBAL.active_theatrics + 1
  
  -- Check outcome after duration (5-10 min)
  local duration = math.random(THEATRICS_GLOBAL.min_duration, THEATRICS_GLOBAL.max_duration)
  SCHEDULER:New(nil, function()
    self.State.active.gunfights = math.max(0, self.State.active.gunfights - 1)
    THEATRICS_GLOBAL.active_theatrics = math.max(0, THEATRICS_GLOBAL.active_theatrics - 1)
    
    -- Check who won
    local blueAlive = mainBlue and mainBlue:IsAlive()
    local redAlive = mainRed and mainRed:IsAlive()
    
    if blueAlive and not redAlive then
      THEATRICS_MANAGER:AwardPoints("blue", 10, "Gunfight Won")
    elseif redAlive and not blueAlive then
      THEATRICS_MANAGER:AwardPoints("red", 10, "Gunfight Won")
      THEATRICS_MANAGER:DeductPoints("blue", 5, "Gunfight Lost")
    end
  end, {}, duration)
  
  env.info("[THEATRICS:" .. self.name .. "] BALANCED gunfight: " .. blueCount .. " blue vs " .. redCount .. " red, duration: " .. duration .. "s")
end

--------------------------------------------------------------------------------
-- FEATURE 2: BLUE ARTILLERY BARRAGE
--------------------------------------------------------------------------------

function THEATRICS:SpawnArtilleryBarrage()
  local center = self:GetZoneCenter()
  if not center then return end
  
  local targetCoord = self:GetRandomPointAtDistance(center)
  local gridRef = targetCoord:ToStringLLDMS()
  
  self:SendRadioMessage("FIREMISSION WARNING: Grid " .. gridRef .. ". Clear the area! Fire for effect in 30 seconds.", 15, coalition.side.BLUE)
  trigger.action.outSoun("theatrics_arty_warning.ogg")
  
  local marker = self:CreateMarker(targetCoord, "DANGER: Artillery Impact Zone", coalition.side.BLUE)
  
  local bombardmentDuration = 180
  local impactInterval = 5
  
  SCHEDULER:New(nil, function()
    self:SendRadioMessage("SPLASH! Rounds impacting!", 5, coalition.side.BLUE)
    self:PlaySound("arty_splash")
  end, {}, 30)
  
  for i = 1, bombardmentDuration / impactInterval do
    SCHEDULER:New(nil, function()
      local impactCoord = targetCoord:Translate(math.random(0, 150), math.random(0, 360))
      impactCoord:Explosion(math.random(50, 150))
      if math.random() > 0.7 then impactCoord:Smoke(SMOKECOLOR.White) end
    end, {}, 30 + (i * impactInterval))
  end
  
  SCHEDULER:New(nil, function()
    if marker then marker:Remove() end
    self:SendRadioMessage("Firemission complete. Area clear.", 10, coalition.side.BLUE)
  end, {}, 30 + bombardmentDuration + 10)
end

--------------------------------------------------------------------------------
-- FEATURE 3: AGGRESSIVE STANCE (ROAMING PATROLS)
--------------------------------------------------------------------------------

function THEATRICS:SpawnAggressivePatrol()
  local center = self:GetZoneCenter()
  if not center then return end
  
  local spawnCoord = self:GetRandomPointAtDistance(center)
  
  if self:TemplateExists(self.Templates.RED_PATROL_1) then
    local patrolGroup = SPAWN:New(self.Templates.RED_PATROL_1):InitLimit(1, 1):SpawnFromCoordinate(spawnCoord)
    self:TrackGroup(patrolGroup, "patrol")
    
    local patrolZone = ZONE_RADIUS:New("PatrolZone_" .. math.random(1000, 9999), spawnCoord:GetVec2(), 500)
    if patrolGroup and patrolGroup:IsAlive() then
      patrolGroup:PatrolZones({patrolZone}, 5, "Wedge")
    end
  end
  
  SCHEDULER:New(nil, function()
    self:SendRadioMessage("[POLICE INTERCEPT] Armed individuals near " .. spawnCoord:ToStringLLDMS() .. ". Shots fired!", 15)
    self:PlaySound(self.sounds.police_radio)
  end, {}, 10)
  
  self:CreateMarker(spawnCoord, "Hostile Activity Reported")
end

--------------------------------------------------------------------------------
-- FEATURE 4: RANDOM FIRES
--------------------------------------------------------------------------------

function THEATRICS:SpawnFires(fireType)
  local center = self:GetZoneCenter()
  if not center then return end
  
  fireType = fireType or (math.random() > 0.5 and "civil" or "massive")
  local numFires = fireType == "civil" and math.random(5, 10) or math.random(1, 3)
  
  if self.State.active.fires + numFires > self.Config.max_active_fires then
    numFires = self.Config.max_active_fires - self.State.active.fires
    if numFires <= 0 then return end
  end
  
  for i = 1, numFires do
    local fireCoord = self:GetRandomPointAtDistance(center)
    local effectPreset = fireType == "massive" and math.random(6, 7) or math.random(1, 2)
    trigger.action.effectSmokeBig(fireCoord:GetVec3(), effectPreset, 0.8)
    self.State.active.fires = self.State.active.fires + 1
  end
  
  if math.random() > 0.6 then
    self:SendRadioMessage("Multiple fires reported in the area. Watch for smoke.", 10)
  end
  
  SCHEDULER:New(nil, function()
    self.State.active.fires = math.max(0, self.State.active.fires - numFires)
  end, {}, 600)
end

--------------------------------------------------------------------------------
-- FEATURE 5: HELICOPTER TROOP INSERTION
--------------------------------------------------------------------------------

function THEATRICS:SpawnHeloInsertion(side)
  local center = self:GetZoneCenter()
  if not center then return end
  
  side = side or "blue"
  local templateHelo = side == "blue" and self.Templates.BLUE_HELO_UH60 or self.Templates.RED_HELO_MI8
  local templateInf = side == "blue" and self.Templates.BLUE_INF_INSERT or self.Templates.RED_PATROL_1
  
  if not self:TemplateExists(templateHelo) then return end
  
  local lzCoord = self:GetRandomPointAtDistance(center)
  local approachCoord = lzCoord:Translate(5000, math.random(0, 360))
  approachCoord.y = approachCoord.y + 100
  
  local heloGroup = SPAWN:New(templateHelo):InitLimit(1, 1):SpawnFromCoordinate(approachCoord)
  self:TrackGroup(heloGroup, "helo_insertion")
  
  if heloGroup and heloGroup:IsAlive() then
    heloGroup:RouteGroundTo(lzCoord, 50, "Off Road")
    
    SCHEDULER:New(nil, function()
      if self:TemplateExists(templateInf) then
        local infGroup = SPAWN:New(templateInf):InitLimit(1, 1):SpawnFromCoordinate(lzCoord)
        self:TrackGroup(infGroup, "infantry")
        if side == "blue" then self:ThrowBlueSmoke(infGroup) end
      end
    end, {}, 30)
  end
end

--------------------------------------------------------------------------------
-- FEATURE 6: CASEVAC OPERATIONS (with failure tracking)
--------------------------------------------------------------------------------

function THEATRICS:SpawnCasevac()
  local center = self:GetZoneCenter()
  if not center then return end
  if not self:TemplateExists(self.Templates.CASEVAC_UH60) then return end
  
  local range = self:GetDistanceRange()
  local orbitRadius = range.max + 2000
  local startCoord = center:Translate(orbitRadius, 0)
  startCoord.y = startCoord.y + 150
  
  local casevacGroup = SPAWN:New(self.Templates.CASEVAC_UH60):InitLimit(1, 1):SpawnFromCoordinate(startCoord)
  self:TrackGroup(casevacGroup, "casevac")  -- Tracked for failure!
  
  self:SendRadioMessage("CASEVAC 1-1, feet wet at " .. startCoord:ToStringBULLS(coalition.side.BLUE) .. ". Request overwatch!", 15, coalition.side.BLUE)
  
  
  self:CreateMarker(startCoord, "CASEVAC: CASEVAC 1-1", coalition.side.BLUE)
  
  SCHEDULER:New(nil, function()
    if casevacGroup and casevacGroup:IsAlive() then
      casevacGroup:Destroy()
      self:SendRadioMessage("CASEVAC 1-1, RTB. Thanks for the cover.", 10, coalition.side.BLUE)
      self:PlaySound(self.sounds.casevac_report)
    end
  end, {}, 600)
end

--------------------------------------------------------------------------------
-- FEATURE 7: GENERAL AIR TRAFFIC (RAT)
--------------------------------------------------------------------------------

function THEATRICS:InitAirTraffic()
  -- RAT objects will be configured with AO zone when spawned
  env.info("[THEATRICS:" .. self.name .. "] Air traffic system initialized (will spawn near AO)")
end

function THEATRICS:SpawnFlyby()
  if self.State.active.air_traffic >= self.Config.max_active_air then return end
  
  local center = self:GetZoneCenter()
  if not center then return end
  
  -- Pick a random aircraft template
  local templates = {
    self.Templates.RAT_C130,
    self.Templates.RAT_F16,
    self.Templates.RAT_F18,
    self.Templates.RAT_UH1H,
  }
  
  local validTemplates = {}
  for _, t in ipairs(templates) do
    if self:TemplateExists(t) then
      table.insert(validTemplates, t)
    end
  end
  
  if #validTemplates == 0 then
    env.warning("[THEATRICS:" .. self.name .. "] No air traffic templates found")
    return
  end
  
  local selectedTemplate = validTemplates[math.random(1, #validTemplates)]
  env.info("[THEATRICS:" .. self.name .. "] Spawning flyby with template: " .. selectedTemplate)
  
  -- 10 nautical miles = 18520 meters max distance from AO
  local maxRange = 18520  -- 10nm
  
  -- Set altitude and speed based on aircraft type (VARIED)
  local altitude, speed
  if string.find(selectedTemplate, "C130") then
    altitude = math.random(300, 600)  -- C-130: 300-600m
    speed = math.random(200, 280)
  elseif string.find(selectedTemplate, "F16") or string.find(selectedTemplate, "F18") then
    altitude = math.random(150, 500)  -- Fast jets: 150-500m
    speed = math.random(280, 400)
  else  -- Helicopters
    altitude = math.random(50, 150)  -- Helos: 50-150m
    speed = math.random(80, 120)
  end
  
  -- Random spawn location within 10nm
  local spawnDist = math.random(5000, maxRange)
  local spawnAngle = math.random(0, 360)
  local spawnCoord = center:Translate(spawnDist, spawnAngle)
  spawnCoord.y = spawnCoord.y + altitude
  
  -- Create the aircraft using SPAWN
  local flybyGroup = SPAWN:New(selectedTemplate):InitLimit(1, 1):SpawnFromCoordinate(spawnCoord)
  
  if flybyGroup and flybyGroup:IsAlive() then
    self:TrackGroup(flybyGroup, "flyby")
    
    -- Create RANDOM PATTERN with 3-5 waypoints within 10nm
    local numWaypoints = math.random(3, 5)
    local wp = {}
    
    -- First waypoint: current position
    wp[1] = spawnCoord:WaypointAir("BARO", POINT_VEC3.RoutePointType.TurningPoint, POINT_VEC3.RoutePointAction.TurningPoint, speed, true)
    
    -- Random waypoints around and through the AO
    for i = 2, numWaypoints do
      local wpDist = math.random(3000, maxRange)
      local wpAngle = math.random(0, 360)
      local wpCoord = center:Translate(wpDist, wpAngle)
      wpCoord.y = wpCoord.y + altitude + math.random(-50, 50)  -- Slight altitude variation
      wp[i] = wpCoord:WaypointAir("BARO", POINT_VEC3.RoutePointType.TurningPoint, POINT_VEC3.RoutePointAction.TurningPoint, speed, true)
    end
    
    flybyGroup:Route(wp)
    
    env.info("[THEATRICS:" .. self.name .. "] Flyby spawned: " .. numWaypoints .. " waypoints, alt=" .. altitude .. "m, speed=" .. speed .. "kts")
  end
  
  self.State.active.air_traffic = self.State.active.air_traffic + 1
  
  -- Cleanup after 10 MINUTES (not 5)
  SCHEDULER:New(nil, function()
    self.State.active.air_traffic = math.max(0, self.State.active.air_traffic - 1)
    if flybyGroup and flybyGroup:IsAlive() then
      flybyGroup:Destroy()
      env.info("[THEATRICS:" .. self.name .. "] Flyby aircraft despawned after 10 minutes")
    end
  end, {}, 600)  -- 10 minutes
end

--------------------------------------------------------------------------------
-- FEATURE 8: ATC BROADCASTING
--------------------------------------------------------------------------------

function THEATRICS:StartATCBroadcasts()
  self.State.feature_schedulers.atc = SCHEDULER:New(nil, function()
    if self.Config.radio_enabled then
      local messages = {
        "[ATC] Approach, winds 270 at 12, cleared visual runway 24.",
        "[ATC] Traffic, C-130 inbound from north, FL200.",
        "[ATC] All aircraft hold short runway 06, maintenance.",
        "[ATC] Military ops in progress to the east, caution advised.",
      }
      self:SendRadioMessage(messages[math.random(1, #messages)], 8)
    end
  end, {}, self.Config.atc_interval, self.Config.atc_interval)
end

--------------------------------------------------------------------------------
-- FEATURE 9: ROLLING THUNDER CONVOYS (with failure tracking)
--------------------------------------------------------------------------------

function THEATRICS:SpawnConvoy(convoyType)
  local center = self:GetZoneCenter()
  if not center then return end
  if self.State.active.convoys >= self.Config.max_active_convoys then return end
  if THEATRICS_GLOBAL.active_theatrics >= THEATRICS_GLOBAL.max_concurrent then return end
  
  convoyType = convoyType or (math.random() > 0.5 and "heavy" or "supply")
  local templateName = convoyType == "heavy" and self.Templates.CONVOY_HEAVY or self.Templates.CONVOY_SUPPLY
  
  if not self:TemplateExists(templateName) then return end
  
  -- Use safe spawn point
  local range = self:GetDistanceRange()
  local startCoord = self:GetSafeSpawnPoint(center)
  local endCoord = center:Translate(range.max, math.random(0, 360))
  
  local convoyGroup = SPAWN:New(templateName):InitLimit(1, 1):SpawnFromCoordinate(startCoord)
  self:TrackGroup(convoyGroup, "convoy")
  self:RepositionVehicle(convoyGroup)
  
  if convoyGroup and convoyGroup:IsAlive() then
    convoyGroup:RouteGroundTo(endCoord, 40, "On Road")
    local marker = self:CreateMarker(startCoord, "CONVOY: " .. string.upper(convoyType), coalition.side.BLUE)
    
    self:SendRadioMessage("Friendly " .. convoyType .. " convoy en route. Provide overwatch if able.", 12, coalition.side.BLUE)
    
    -- Spawn escort helicopter that FOLLOWS the convoy CLOSELY
    local escortGroup = nil
    if self:TemplateExists(self.Templates.OH58_ESCORT) then
      -- Spawn very close to convoy
      local escortCoord = startCoord:Translate(100, 90)
      escortCoord.y = escortCoord.y + 40  -- Low altitude for engagement
      escortGroup = SPAWN:New(self.Templates.OH58_ESCORT):InitLimit(1, 1):SpawnFromCoordinate(escortCoord)
      self:TrackGroup(escortGroup, "escort")
      
      -- Set escort to engage any enemies aggressively
      if escortGroup:IsAlive() then
        escortGroup:OptionROEWeaponFree()        -- Engage all detected targets
        escortGroup:OptionROTEvadeFire()         -- Evade if under fire
        escortGroup:OptionAlarmStateRed()        -- Combat ready
        env.info("[THEATRICS:" .. self.name .. "] Escort set to weapons free and combat ready")
      end
      
      -- Make escort follow convoy CLOSELY (stay within 500m max)
      local escortScheduler = SCHEDULER:New(nil, function()
        if escortGroup and escortGroup:IsAlive() and convoyGroup and convoyGroup:IsAlive() then
          local convoyCoord = convoyGroup:GetCoordinate()
          local currentEscortCoord = escortGroup:GetCoordinate()
          
          if convoyCoord and currentEscortCoord then
            local distToConvoy = convoyCoord:Get2DDistance(currentEscortCoord)
            
            -- If MORE than 500m away, immediately return to convoy
            if distToConvoy > 500 then
              -- Orbit VERY close to convoy (within 150-250m)
              local orbitCoord = convoyCoord:Translate(math.random(150, 250), math.random(0, 360))
              orbitCoord.y = orbitCoord.y + 40  -- Stay 40m above ground for line of sight
              
              -- Create orbit waypoint
              local wp = {}
              wp[1] = orbitCoord:WaypointAir("BARO", POINT_VEC3.RoutePointType.TurningPoint, POINT_VEC3.RoutePointAction.TurningPoint, 80, true)
              
              escortGroup:Route(wp)
              env.info("[THEATRICS:" .. self.name .. "] Escort returning to convoy (was " .. math.floor(distToConvoy) .. "m away)")
            end
          end
        end
      end, {}, 10, 15)  -- Check every 15 seconds for tighter following
      
      table.insert(self.State.feature_schedulers, escortScheduler)
    end
    
    self.State.active.convoys = self.State.active.convoys + 1
    THEATRICS_GLOBAL.active_theatrics = THEATRICS_GLOBAL.active_theatrics + 1
    
    -- Track convoy completion/destruction
    local duration = math.random(THEATRICS_GLOBAL.min_duration, THEATRICS_GLOBAL.max_duration)
    local convoyStartUnits = convoyGroup:GetSize()
    
    SCHEDULER:New(nil, function()
      self.State.active.convoys = math.max(0, self.State.active.convoys - 1)
      THEATRICS_GLOBAL.active_theatrics = math.max(0, THEATRICS_GLOBAL.active_theatrics - 1)
      
      if marker then marker:Remove() end
      
      -- Check convoy outcome
      if convoyGroup and convoyGroup:IsAlive() then
        local survivingUnits = convoyGroup:GetSize()
        local survivalRate = survivingUnits / convoyStartUnits
        
        if survivalRate >= 0.5 then
          THEATRICS_MANAGER:AwardPoints("blue", 15, "Convoy Arrived Safely")
          self:SendRadioMessage("Convoy reached destination. Good work on overwatch.", 10, coalition.side.BLUE)
        else
          THEATRICS_MANAGER:DeductPoints("blue", 10, "Convoy Heavily Damaged")
          self:SendRadioMessage("Convoy arrived but took heavy losses. Not good.", 10, coalition.side.BLUE)
        end
      else
        THEATRICS_MANAGER:AwardPoints("red", 20, "Convoy Destroyed")
        THEATRICS_MANAGER:DeductPoints("blue", 15, "Convoy Lost")
      end
      
      -- Cleanup escort
      if escortGroup and escortGroup:IsAlive() then
        escortGroup:Destroy()
      end
    end, {}, duration)
    
    env.info("[THEATRICS:" .. self.name .. "] Convoy spawned with escort, duration: " .. duration .. "s")
  end
end

--------------------------------------------------------------------------------
-- FEATURE 10: BUILDING SIEGE/EVACUATION
--------------------------------------------------------------------------------

function THEATRICS:SpawnBuildingSiege()
  local center = self:GetZoneCenter()
  if not center then return end
  
  local siegeCoord = self:GetRandomPointAtDistance(center)
  
  if self:TemplateExists(self.Templates.BLUE_EVAC) then
    local evacGroup = SPAWN:New(self.Templates.BLUE_EVAC):InitLimit(1, 1):SpawnFromCoordinate(siegeCoord)
    self:TrackGroup(evacGroup, "siege_evac")
    self:ThrowBlueSmoke(evacGroup)
  end
  
  if self:TemplateExists(self.Templates.RED_ASSAULT) then
    for i = 1, 3 do
      local assaultCoord = siegeCoord:Translate(math.random(50, 100), i * 120)
      local assaultGroup = SPAWN:New(self.Templates.RED_ASSAULT):InitLimit(1, 1):SpawnFromCoordinate(assaultCoord)
      self:TrackGroup(assaultGroup, "siege_assault")
    end
  end
  
  SCHEDULER:New(nil, function()
    self:SendRadioMessage("[GARBLED] ...taking fire!... position compromised... HELP!", 12)
    self:PlaySound(self.sounds.panic_radio)
  end, {}, 5)
  
  self:CreateMarker(siegeCoord, "FRIENDLY FORCES NEED ASSISTANCE")
  self:PlaySound(self.sounds.gunfire_ambient)
end

--------------------------------------------------------------------------------
-- FEATURE 11: IRON RAIN (ENEMY ARTILLERY/AIRSTRIKES)
--------------------------------------------------------------------------------

function THEATRICS:SpawnIronRain()
  local center = self:GetZoneCenter()
  if not center then return end
  
  local targetCoord = self:GetRandomPointAtDistance(center)
  local isFriendly = math.random() > 0.7
  
  if isFriendly then
    self:SendRadioMessage("Fast movers inbound. Cleared hot on grid " .. targetCoord:ToStringLLDMS(), 8, coalition.side.BLUE)
  end
  
  local duration = math.random(30, 60)
  local startDelay = isFriendly and 10 or 0
  
  for i = 1, duration, 2 do
    SCHEDULER:New(nil, function()
      for j = 1, math.random(2, 5) do
        local impactCoord = targetCoord:Translate(math.random(0, 200), math.random(0, 360))
        impactCoord:Explosion(math.random(100, 300))
      end
      if i % 10 == 0 then
        local fireCoord = targetCoord:Translate(math.random(0, 150), math.random(0, 360))
        trigger.action.effectSmokeBig(fireCoord:GetVec3(), 7, 1.0)
      end
      if i % 20 == 0 then
        local illumCoord = targetCoord:Translate(math.random(0, 100), math.random(0, 360))
        illumCoord.y = illumCoord.y + 300
        trigger.action.illuminationBomb(illumCoord:GetVec3(), 100000)
      end
      if math.random() > 0.8 then
        targetCoord:Translate(math.random(0, 100), math.random(0, 360)):FlareRed()
      end
    end, {}, startDelay + i)
  end
  
  SCHEDULER:New(nil, function()
    for i = 1, 5 do
      local wpCoord = targetCoord:Translate(math.random(0, 100), math.random(0, 360))
      wpCoord:SmokeWhite()
      trigger.action.effectSmokeBig(wpCoord:GetVec3(), 5, 0.9)
    end
  end, {}, startDelay + duration/2)
end

--------------------------------------------------------------------------------
-- MAIN SCHEDULER & CONTROL
--------------------------------------------------------------------------------

function THEATRICS:Start()
  if not self.State.initialized then self:Init() end
  if not self.State.current_obj then
    env.warning("[THEATRICS:" .. self.name .. "] No objective set!")
    return self
  end
  
  env.info("[THEATRICS:" .. self.name .. "] Starting on " .. self.State.current_obj_name)
  self.State.running = true
  
  self:InitAirTraffic()
  self:StartATCBroadcasts()
  self:StartFailureMonitor()
  
  self.State.main_scheduler = SCHEDULER:New(nil, function()
    if self.State.running then self:SpawnRandomTheatric() end
  end, {}, 30, self.Config.main_interval, self.Config.main_variance)
  
  self.State.feature_schedulers.flyby = SCHEDULER:New(nil, function()
    self:SpawnFlyby()
  end, {}, 120, self.Config.flyby_interval, 0.2)
  
  -- Register with manager
  THEATRICS_MANAGER:RegisterInstance(self)
  
  return self
end

function THEATRICS:SpawnRandomTheatric()
  local features = {
    {weight = 20, fn = function() self:SpawnGunfight() end},
    {weight = 10, fn = function() self:SpawnArtilleryBarrage() end},
    {weight = 15, fn = function() self:SpawnAggressivePatrol() end},
    {weight = 20, fn = function() self:SpawnFires() end},
    {weight = 10, fn = function() self:SpawnHeloInsertion() end},
    {weight = 8, fn = function() self:SpawnCasevac() end},
    {weight = 8, fn = function() self:SpawnConvoy() end},
    {weight = 5, fn = function() self:SpawnBuildingSiege() end},
    {weight = 4, fn = function() self:SpawnIronRain() end},
  }
  
  local totalWeight = 0
  for _, f in ipairs(features) do totalWeight = totalWeight + f.weight end
  
  local roll = math.random(1, totalWeight)
  local cumulative = 0
  for _, f in ipairs(features) do
    cumulative = cumulative + f.weight
    if roll <= cumulative then f.fn() break end
  end
end

function THEATRICS:Stop()
  env.info("[THEATRICS:" .. self.name .. "] Stopping")
  self.State.running = false
  if self.State.main_scheduler then self.State.main_scheduler:Stop() end
  for _, sched in pairs(self.State.feature_schedulers) do
    if sched and sched.Stop then sched:Stop() end
  end
  return self
end

function THEATRICS:Cleanup()
  for _, entry in ipairs(self.State.spawned_groups) do
    if entry.group and entry.group:IsAlive() then entry.group:Destroy() end
  end
  self.State.spawned_groups = {}
  for _, marker in ipairs(self.State.spawned_markers) do
    if marker then marker:Remove() end
  end
  self.State.spawned_markers = {}
  self.State.tracked_missions = {}
  self.State.active = {gunfights = 0, fires = 0, convoys = 0, air_traffic = 0, artillery = 0}
  return self
end

function THEATRICS:Debug()
  env.info("=== THEATRICS:" .. self.name .. " DEBUG ===")
  env.info("Running: " .. tostring(self.State.running))
  env.info("Objective: " .. (self.State.current_obj_name or "none"))
  env.info("Active: GF=" .. self.State.active.gunfights .. " F=" .. self.State.active.fires .. " C=" .. self.State.active.convoys)
  env.info("Tracked: " .. #self.State.spawned_groups .. " groups, " .. #self.State.tracked_missions .. " missions")
  MESSAGE:New("DEBUG logged to DCS.log", 5):ToAll()
end

function THEATRICS:ForceSpawn(featureName)
  local features = {
    gunfight = function() self:SpawnGunfight() end,
    artillery = function() self:SpawnArtilleryBarrage() end,
    patrol = function() self:SpawnAggressivePatrol() end,
    fires_civil = function() self:SpawnFires("civil") end,
    fires_massive = function() self:SpawnFires("massive") end,
    helo_blue = function() self:SpawnHeloInsertion("blue") end,
    helo_red = function() self:SpawnHeloInsertion("red") end,
    casevac = function() self:SpawnCasevac() end,
    convoy_heavy = function() self:SpawnConvoy("heavy") end,
    convoy_supply = function() self:SpawnConvoy("supply") end,
    siege = function() self:SpawnBuildingSiege() end,
    ironrain = function() self:SpawnIronRain() end,
    flyby = function() self:SpawnFlyby() end,
  }
  if features[featureName] then
    env.info("[THEATRICS:" .. self.name .. "] Force spawn: " .. featureName)
    features[featureName]()
  end
end

--------------------------------------------------------------------------------
-- THEATRICS MANAGER - Multi-Instance & Menu System
--------------------------------------------------------------------------------

function THEATRICS_MANAGER:RegisterInstance(instance)
  self.instances[instance.name] = instance
  env.info("[THEATRICS_MANAGER] Registered: " .. instance.name)
end

function THEATRICS_MANAGER:GetInstance(name)
  return self.instances[name]
end

function THEATRICS_MANAGER:SetActiveAO(aoName)
  self.active_ao = aoName
  -- Auto-create and start instance when AO is selected!
  local existingInst = nil
  for _, inst in pairs(self.instances) do
    if inst.State.current_obj_name == aoName then
      existingInst = inst
      break
    end
  end
  
  if not existingInst then
    -- Create new instance automatically
    existingInst = self:SpawnTheatricsOn(aoName, 1)
    MESSAGE:New("Active AO: " .. aoName .. " (Instance CREATED & STARTED)", 8):ToAll()
  else
    MESSAGE:New("Active AO: " .. aoName .. " (Instance already running)", 5):ToAll()
  end
end

function THEATRICS_MANAGER:GetActiveInstance()
  if self.active_ao then
    for _, inst in pairs(self.instances) do
      if inst.State.current_obj_name == self.active_ao then
        return inst
      end
    end
  end
  -- Return first running instance
  for _, inst in pairs(self.instances) do
    if inst.State.running then return inst end
  end
  return nil
end

-- Safe wrapper for menu commands
function THEATRICS_MANAGER:SafeCall(func, errMsg)
  local inst = self:GetActiveInstance()
  if inst then
    local success, err = pcall(func, inst)
    if not success then
      env.error("[THEATRICS] Error: " .. tostring(err))
      MESSAGE:New("ERROR: " .. tostring(err), 10):ToAll()
    end
  else
    MESSAGE:New(errMsg or "No active AO! Select one from the menu first.", 8):ToAll()
  end
end

-- Create new THEATRICS instance on demand
function THEATRICS_MANAGER:SpawnTheatricsOn(zoneName, mode)
  local instance = THEATRICS:New("AO_" .. zoneName)
  instance:Init()
  instance:SetMode(mode or 2)
  instance:SetObjective(zoneName)
  instance:Start()
  return instance
end

-- Light up neutral airbases!
function THEATRICS_MANAGER:LightUpNeutralAirbases()
  local airbases = AIRBASE.GetAllAirbases()
  if not airbases then return end
  
  for _, ab in pairs(airbases) do
    local coal = ab:GetCoalition()
    if coal == coalition.side.NEUTRAL then
      local abName = ab:GetName()
      local abCoord = ab:GetCoordinate()
      env.info("[THEATRICS_MANAGER] Lighting up neutral airbase: " .. abName)
      
      -- Create bombardment around the neutral airbase
      for i = 1, 20 do
        SCHEDULER:New(nil, function()
          local impactCoord = abCoord:Translate(math.random(100, 500), math.random(0, 360))
          impactCoord:Explosion(math.random(50, 200))
          if math.random() > 0.5 then
            trigger.action.effectSmokeBig(impactCoord:GetVec3(), math.random(5, 7), 1.0)
          end
        end, {}, i * 3)
      end
    end
  end
  
  MESSAGE:New("All neutral airbases are being HEAVILY BOMBARDED!", 10):ToAll()
end

--------------------------------------------------------------------------------
-- F10 RADIO MENU SYSTEM (Flat structure to avoid DCS nesting bugs)
--------------------------------------------------------------------------------

function THEATRICS_MANAGER:BuildMenus()
  env.info("[THEATRICS_MANAGER] Building F10 menus v3.0")
  
  -- Root menu
  self.menu_root = missionCommands.addSubMenuForCoalition(coalition.side.BLUE, "THEATRICS")
  
  -- === AO Selection Submenu ===
  local aoMenu = missionCommands.addSubMenuForCoalition(coalition.side.BLUE, "Select AO", self.menu_root)
  
  -- Add ONLY zones that START with "AO-" (strict filtering)
  local aoZones = SET_ZONE:New():FilterPrefixes("AO-"):FilterOnce()
  local aoZoneCount = 0
  aoZones:ForEachZone(function(zone)
    local zoneName = zone:GetName()
    -- Double-check it starts with "AO-" (not just contains it)
    if string.sub(zoneName, 1, 3) == "AO-" then
      -- Show just the zone name without any prefix
      missionCommands.addCommandForCoalition(coalition.side.BLUE, zoneName, aoMenu, function()
        THEATRICS_MANAGER:SetActiveAO(zoneName)
      end)
      aoZoneCount = aoZoneCount + 1
      env.info("[THEATRICS_MANAGER] Added AO menu: " .. zoneName)
    else
      env.info("[THEATRICS_MANAGER] Skipped non-AO zone: " .. zoneName)
    end
  end)
  env.info("[THEATRICS_MANAGER] Added " .. aoZoneCount .. " AO- zones to menu (only zones starting with 'AO-')")
  
  -- Add 4 CLOSEST airbases to the Base-HQ zone (for demo/light up testing)
  -- Get reference point from "Base-HQ" zone
  local referenceCoord = nil
  local baseHQZone = ZONE:FindByName("Base-HQ")
  if baseHQZone then
    referenceCoord = baseHQZone:GetCoordinate()
    env.info("[THEATRICS_MANAGER] Using Base-HQ zone as reference for closest airbases")
  else
    -- Fallback to first AO zone if Base-HQ not found
    aoZones:ForEachZone(function(zone)
      if not referenceCoord then
        referenceCoord = zone:GetCoordinate()
      end
    end)
    env.warning("[THEATRICS_MANAGER] Base-HQ zone not found, using first AO zone as reference")
  end
  
  if referenceCoord then
    local airbases = AIRBASE.GetAllAirbases()
    if airbases then
      -- Build list with distances
      local airbaseList = {}
      for _, ab in pairs(airbases) do
        local abCoord = ab:GetCoordinate()
        if abCoord then
          local dist = referenceCoord:Get2DDistance(abCoord)
          table.insert(airbaseList, {airbase = ab, distance = dist, name = ab:GetName()})
        end
      end
      
      -- Sort by distance (closest first)
      table.sort(airbaseList, function(a, b) return a.distance < b.distance end)
      
      -- Add only the 4 closest
      local addedCount = 0
      for i, entry in ipairs(airbaseList) do
        if addedCount >= THEATRICS_GLOBAL.max_airbase_menu_items then break end
        
        local abName = entry.name
        local distNM = math.floor(entry.distance / 1852)  -- Convert to nautical miles
        
        missionCommands.addCommandForCoalition(coalition.side.BLUE, "[AB] " .. abName .. " (" .. distNM .. "nm)", aoMenu, function()
          -- Create a temp zone around the airbase for theatrics demo
          local abCoord = entry.airbase:GetCoordinate()
          if abCoord then
            local abZone = ZONE_RADIUS:New("TEMP_AB_" .. abName, abCoord:GetVec2(), 2000)
            THEATRICS_MANAGER:SetActiveAO("TEMP_AB_" .. abName)
            MESSAGE:New("Selected airbase: " .. abName .. " (demo only - not a real AO)", 8):ToAll()
          end
        end)
        addedCount = addedCount + 1
      end
      env.info("[THEATRICS_MANAGER] Added " .. addedCount .. " closest airbases to menu")
    end
  else
    env.info("[THEATRICS_MANAGER] No AO zones found - skipping airbase menu")
  end
  
  -- === Spawn Events Submenu ===
  local spawnMenu = missionCommands.addSubMenuForCoalition(coalition.side.BLUE, "Spawn Events", self.menu_root)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Gunfight", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnGunfight() MESSAGE:New("Gunfight spawned!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Artillery Barrage", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnArtilleryBarrage() MESSAGE:New("Artillery incoming!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Fires (Massive)", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnFires("massive") MESSAGE:New("Fires started!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Fires (Civil)", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnFires("civil") MESSAGE:New("Civil fires started!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Iron Rain", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnIronRain() MESSAGE:New("IRON RAIN!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "CASEVAC", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnCasevac() MESSAGE:New("CASEVAC deployed!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Convoy", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnConvoy("heavy") MESSAGE:New("Convoy spawned!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Building Siege", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnBuildingSiege() MESSAGE:New("Siege started!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Aggressive Patrol", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnAggressivePatrol() MESSAGE:New("Patrol spawned!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Helo Insertion (Blue)", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnHeloInsertion("blue") MESSAGE:New("Blue helo incoming!", 5):ToAll() end)
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Flyby", spawnMenu, function()
    THEATRICS_MANAGER:SafeCall(function(inst) inst:SpawnFlyby() MESSAGE:New("Flyby incoming!", 5):ToAll() end)
  end)
  
  -- === CHAOS MODE (top level for quick access) ===
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "CHAOS MODE!", self.menu_root, function()
    THEATRICS_MANAGER:SafeCall(function(inst)
      MESSAGE:New("*** CHAOS MODE ACTIVATED! ***", 15):ToAll()
      inst:SpawnGunfight()
      inst:SpawnGunfight()
      inst:SpawnAggressivePatrol()
      inst:SpawnFires("massive")
      inst:SpawnBuildingSiege()
      SCHEDULER:New(nil, function() inst:SpawnArtilleryBarrage() end, {}, 5)
      SCHEDULER:New(nil, function() inst:SpawnHeloInsertion("blue") end, {}, 10)
      SCHEDULER:New(nil, function() inst:SpawnCasevac() end, {}, 15)
      SCHEDULER:New(nil, function() inst:SpawnConvoy("heavy") end, {}, 20)
      SCHEDULER:New(nil, function() inst:SpawnIronRain() end, {}, 30)
    end)
  end)
  
  -- === Control Submenu ===
  local ctrlMenu = missionCommands.addSubMenuForCoalition(coalition.side.BLUE, "Control", self.menu_root)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Show Score", ctrlMenu, function()
    local blueScore, redScore = THEATRICS_MANAGER:GetScore()
    MESSAGE:New("=== THEATRICS SCORE ===\nBLUE: " .. blueScore .. " pts\nRED: " .. redScore .. " pts", 15):ToAll()
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Stop Active", ctrlMenu, function()
    local inst = THEATRICS_MANAGER:GetActiveInstance()
    if inst then inst:Stop() MESSAGE:New("Stopped: " .. inst.name, 5):ToAll() end
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Cleanup Active", ctrlMenu, function()
    local inst = THEATRICS_MANAGER:GetActiveInstance()
    if inst then inst:Cleanup() MESSAGE:New("Cleaned up: " .. inst.name, 5):ToAll() end
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Debug Log", ctrlMenu, function()
    local inst = THEATRICS_MANAGER:GetActiveInstance()
    if inst then inst:Debug() end
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Light Up Neutral Bases!", ctrlMenu, function()
    THEATRICS_MANAGER:LightUpNeutralAirbases()
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Stop ALL", ctrlMenu, function()
    for _, inst in pairs(THEATRICS_MANAGER.instances) do inst:Stop() end
    MESSAGE:New("All THEATRICS stopped", 5):ToAll()
  end)
  
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Cleanup ALL", ctrlMenu, function()
    for _, inst in pairs(THEATRICS_MANAGER.instances) do inst:Cleanup() end
    MESSAGE:New("All THEATRICS cleaned up", 5):ToAll()
  end)
  
  -- Mode submenu
  local modeMenu = missionCommands.addSubMenuForCoalition(coalition.side.BLUE, "Set Mode", ctrlMenu)
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Close (10-200m)", modeMenu, function()
    local inst = THEATRICS_MANAGER:GetActiveInstance()
    if inst then inst:SetMode(1) MESSAGE:New("Mode: Close", 5):ToAll() end
  end)
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Normal (1-5mi)", modeMenu, function()
    local inst = THEATRICS_MANAGER:GetActiveInstance()
    if inst then inst:SetMode(2) MESSAGE:New("Mode: Normal", 5):ToAll() end
  end)
  missionCommands.addCommandForCoalition(coalition.side.BLUE, "Far (3-5mi)", modeMenu, function()
    local inst = THEATRICS_MANAGER:GetActiveInstance()
    if inst then inst:SetMode(3) MESSAGE:New("Mode: Far", 5):ToAll() end
  end)
  
  env.info("[THEATRICS_MANAGER] Menu build complete")
end

--------------------------------------------------------------------------------
-- AUTO-INITIALIZE
--------------------------------------------------------------------------------

env.info("================================================================================")
env.info("  THEATRICS SCRIPT v5.0 LOADED")
env.info("  Multi-Instance | F10 Menus | Failure Tracking")
env.info("================================================================================")

-- Build menus on load
THEATRICS_MANAGER:BuildMenus()

-- User's test menu preserved
local dubMenu = missionCommands.addSubMenuForCoalition(coalition.side.BLUE, "-> DUBAIOUS: TESTS")
missionCommands.addCommandForCoalition(coalition.side.BLUE, " - Test Script",           
  dubMenu, function() assert(loadfile("C:/Users/theod/Saved Games/DCS.openbeta/Scripts/test_space.lua"))() end)
