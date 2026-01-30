# DCS Theatrics
Still in development and may have some issues and bugs

A MOOSE-based Lua script that creates dynamic warzone ambiance around designated Areas of Operation (AO) in DCS World missions.

## Features

- Dynamic infantry encounters and gunfights
- Random air traffic (RAT) with varied flight patterns
- Convoy escorts and supply missions
- Artillery effects and ambient warfare sounds
- F10 menu integration for in-mission control
- Configurable intensity modes

## Requirements

- DCS World
- MOOSE framework loaded in your mission

## Installation

1. Load MOOSE in your mission first
2. Add `theatrics.lua` to your mission triggers (DO SCRIPT FILE)
3. Create the required template units (see `theatrics_setup_guide.lua`)
4. Define AO zones in the mission editor

## Usage

Use the F10 menu in-game to:
- Select active AO
- Spawn theatrics (gunfights, convoys, air traffic)
- Adjust intensity levels

## Files

- `theatrics.lua` - Main script (1600+ lines)
- `theatrics_setup_guide.lua` - Setup and configuration guide

## License

[Your license here]
