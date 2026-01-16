--[[
================================================================================
  THEATRICS - MISSION EDITOR SETUP GUIDE
================================================================================

This document describes all late-activated template groups required in your
DCS Mission Editor for the THEATRICS script to function.

================================================================================
  STEP 1: CREATE TRIGGER ZONES
================================================================================

Create trigger zones in Mission Editor with names starting with "AO-":
  - AO-Alpha
  - AO-Bravo  
  - AO-MainObjective
  etc.

These zones define where theatrical effects can spawn around.

================================================================================
  STEP 2: CREATE LATE-ACTIVATED TEMPLATE GROUPS
================================================================================

For EACH template below, create a group in Mission Editor with:
  1. EXACT name as listed
  2. "LATE ACTIVATION" checkbox ENABLED
  3. Appropriate units as described

--]]

THEATRICS_TEMPLATES = {
  -- ============================================================================
  -- BLUE COALITION INFANTRY
  -- ============================================================================
  {
    name = "THEATRICS_BLUE_INF_1",
    type = "Infantry",
    coalition = "Blue",
    units = "8x Soldier M4 (USA Infantry, M4 Carbine)", -- HUMVEE
    notes = "Standard infantry squad for gunfights"
  },
  {
    name = "THEATRICS_BLUE_INF_2",
    type = "Infantry", 
    coalition = "Blue",
    units = "8x Soldier M4 (USA Infantry, M4 Carbine)", -- BRADLEY
    notes = "Second infantry squad (optional, for larger gunfights)"
  },
  {
    name = "THEATRICS_BLUE_INF_INSERT",
    type = "Infantry",
    coalition = "Blue", 
    units = "6x Soldier M4", -- STRIKER
    notes = "Infantry for helicopter insertions"
  },
  {
    name = "THEATRICS_BLUE_EVAC",
    type = "Infantry",
    coalition = "Blue",
    units = "4x Soldier M4",
    notes = "Evacuation team for siege scenarios"
  },

  -- ============================================================================
  -- RED COALITION INFANTRY
  -- ============================================================================
  {
    name = "THEATRICS_RED_INF_STATIC_1",
    type = "Infantry",
    coalition = "Red",
    units = "4-6x Infantry AK (Insurgent/Russian)", --COBRA
    notes = "Static enemy infantry group 1"
  },
  {
    name = "THEATRICS_RED_INF_STATIC_2", 
    type = "Infantry",
    coalition = "Red",
    units = "4-6x Infantry AK",-- TERMINATOR BMP
    notes = "Static enemy infantry group 2"
  },
  {
    name = "THEATRICS_RED_INF_STATIC_3",
    type = "Infantry",
    coalition = "Red", 
    units = "4-6x Infantry AK", -- BTR-82
    notes = "Static enemy infantry group 3"
  },
  {
    name = "THEATRICS_RED_TECHNICAL",
    type = "Vehicle",
    coalition = "Red",
    units = "1x BTR-80 or Technical (armed pickup)", -- TECHNICAL
    notes = "Roaming enemy vehicle"
  },
  {
    name = "THEATRICS_RED_PATROL_1",
    type = "Infantry",
    coalition = "Red",
    units = "4-6x Infantry AK", -- 
    notes = "Patrol group for aggressive stance"
  },
  {
    name = "THEATRICS_RED_ASSAULT",
    type = "Mixed",
    coalition = "Red",
    units = "6x Infantry AK + 1x Technical",
    notes = "Assault team for siege scenarios"
  },

  -- ============================================================================
  -- ARTILLERY
  -- ============================================================================
  {
    name = "THEATRICS_ARTY_M109",
    type = "Vehicle",
    coalition = "Blue",
    units = "3x M109 Paladin",
    notes = "Artillery battery for fire missions"
  },

  -- ============================================================================
  -- HELICOPTERS
  -- ============================================================================
  {
    name = "THEATRICS_BLUE_HELO_UH60",
    type = "Helicopter",
    coalition = "Blue",
    units = "1x UH-60A Blackhawk",
    notes = "Troop transport helicopter"
  },
  {
    name = "THEATRICS_CASEVAC_UH60",
    type = "Helicopter",
    coalition = "Blue",
    units = "1x UH-60A Blackhawk (or UH-1H)",
    notes = "Medical evacuation helicopter"
  },
  {
    name = "THEATRICS_OH58_ESCORT",
    type = "Helicopter",
    coalition = "Blue",
    units = "1x OH-58D Kiowa Warrior",
    notes = "Scout/escort for convoys"
  },
  {
    name = "THEATRICS_RED_HELO_MI8",
    type = "Helicopter",
    coalition = "Red",
    units = "1x Mi-8MTV2",
    notes = "Red troop transport (optional)"
  },

  -- ============================================================================
  -- AIRCRAFT (RAT - Random Air Traffic)
  -- ============================================================================
  {
    name = "THEATRICS_RAT_C130",
    type = "Aircraft",
    coalition = "Blue",
    units = "1x C-130",
    notes = "Transport aircraft for flybys"
  },
  {
    name = "THEATRICS_RAT_F16",
    type = "Aircraft",
    coalition = "Blue",
    units = "2x F-16C",
    notes = "Fighter pair for escort/patrol"
  },
  {
    name = "THEATRICS_RAT_F18",
    type = "Aircraft",
    coalition = "Blue",
    units = "2x F/A-18C",
    notes = "Fighter pair for flybys"
  },
  {
    name = "THEATRICS_RAT_UH1H",
    type = "Helicopter",
    coalition = "Blue",
    units = "4x UH-1H Huey",
    notes = "Helicopter flight for mass helo traffic"
  },
  {
    name = "THEATRICS_RAT_MI8",
    type = "Helicopter",
    coalition = "Red",
    units = "2x Mi-8MTV2",
    notes = "Red helicopter traffic (optional)"
  },

  -- ============================================================================
  -- CONVOYS
  -- ============================================================================
  {
    name = "THEATRICS_CONVOY_HEAVY",
    type = "Vehicle",
    coalition = "Blue",
    units = [[
      4x M1A2 Abrams
      4x LAV-25
      4x Humvee
      2x M6 Linebacker
      4x HEMTT Truck
      2x Fuel Truck
    ]],
    notes = "Heavy armored brigade (18-24 vehicles)"
  },
  {
    name = "THEATRICS_CONVOY_SUPPLY",
    type = "Vehicle",
    coalition = "Blue",
    units = [[
      2x Humvee (armed)
      8x HEMTT Truck
      2x Fuel Truck
    ]],
    notes = "Vulnerable supply convoy (12 vehicles)"
  },
}

--[[
================================================================================
  STEP 3: ADD SOUND FILES TO MISSION
================================================================================

Add the following .ogg files to your mission using the "Sound to Country" trigger:

    theatrics_arty_warning.ogg     - "Fire mission warning..." voice
    theatrics_arty_splash.ogg      - "Splash, rounds complete" voice
    theatrics_police_radio.ogg     - Police scanner intercept
    theatrics_panic_radio.ogg      - Panicked/garbled radio
    theatrics_casevac_report.ogg   - DUSTOFF position report
    theatrics_gunfire_ambient.ogg  - Distant gunfire loop
    theatrics_civilian_ambient.ogg - Market/crowd noise

Files should be:
  - Format: .ogg (Ogg Vorbis) or .wav
  - Sample rate: 22050 Hz recommended
  - Mono audio

================================================================================
  STEP 4: LOAD SCRIPTS IN MISSION
================================================================================

Create these triggers at MISSION START:

  1. DO SCRIPT FILE: Moose.lua
  2. DO SCRIPT FILE: theatrics.lua
  3. DO SCRIPT:
     
     THEATRICS:Init()
     THEATRICS:SetMode(2)               -- 1=Close, 2=Normal, 3=Far
     THEATRICS:SetRadioEnabled(true)
     THEATRICS:SetSoundsEnabled(true)
     THEATRICS:SetObjective("AO-Main")  -- Your zone name
     THEATRICS:Start()

================================================================================
  DEBUG COMMANDS (use in mission via DO SCRIPT trigger or radio menu)
================================================================================

THEATRICS:Debug()                    - Print status to DCS.log
THEATRICS:ForceSpawn("gunfight")     - Force spawn specific feature
THEATRICS:ForceSpawn("artillery")
THEATRICS:ForceSpawn("patrol")
THEATRICS:ForceSpawn("fires")
THEATRICS:ForceSpawn("helo")
THEATRICS:ForceSpawn("casevac")
THEATRICS:ForceSpawn("convoy")
THEATRICS:ForceSpawn("siege")
THEATRICS:ForceSpawn("ironrain")
THEATRICS:ForceSpawn("flyby")
THEATRICS:Stop()                     - Stop all theatrics
THEATRICS:Cleanup()                  - Destroy all spawned elements

--]]
