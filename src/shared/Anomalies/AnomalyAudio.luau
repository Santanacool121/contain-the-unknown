--!strict
-- Anomaly sounds (Phase 7A). Configurable per species (keyed by Definition.Key).
--
-- Only sound files that ship with every Roblox client are used (rbxasset://sounds/…),
-- re-pitched so each species sounds different: nothing is uploaded, bought or
-- downloaded. To use a custom sound later, replace an Id with an uploaded asset id
-- ("rbxassetid://…"); nothing else changes.
--
--   Idle   a quiet sound a nearby anomaly makes now and then (every Every[1]–Every[2] s)
--   Pulse  played when the anomaly fires a pulse (attribute PulseCount changes)
--   Reveal played when a Mimic drops its disguise
--
-- Players can't mute individual anomaly sounds yet; all of them are quiet and short.

export type Sound = {
	Id: string,
	Volume: number,
	Pitch: { number }, -- random pitch between [1] and [2]
	Every: { number }?, -- Idle only: seconds between plays
}

export type Set = { Idle: Sound?, Pulse: Sound?, Reveal: Sound? }

local function snd(id: string, volume: number, pitchLo: number, pitchHi: number, every: { number }?): Sound
	return { Id = "rbxasset://sounds/" .. id, Volume = volume, Pitch = { pitchLo, pitchHi }, Every = every }
end

local AnomalyAudio = {
	-- How far an anomaly can be heard (studs). Sounds fade to silent at MaxDistance.
	MinDistance = 8,
	MaxDistance = 70,

	Species = {
		-- A wet squelch.
		Blob = { Idle = snd("impact_water.mp3", 0.25, 0.55, 0.75, { 6, 11 }) } :: Set,
		-- A mechanical lens click.
		Watcher = { Idle = snd("volume_slider.ogg", 0.35, 0.6, 0.8, { 4, 9 }) } :: Set,
		-- A low rumble when it pulses.
		Void = { Pulse = snd("impact_explosion_03.mp3", 0.45, 0.35, 0.45) } :: Set,
		-- A slow breathy rush, pitched down.
		Shade = { Idle = snd("action_swim.mp3", 0.22, 0.4, 0.55, { 7, 13 }) } :: Set,
		-- Glassy cracking; a sharp splinter burst when it pulses.
		Shard = {
			Idle = snd("volume_slider.ogg", 0.3, 1.6, 2.1, { 5, 10 }),
			Pulse = snd("impact_explosion_03.mp3", 0.4, 1.3, 1.5),
		} :: Set,
		-- Ordinary footsteps... that keep sounding when it stands still.
		Mimic = {
			Idle = snd("action_footsteps_plastic.mp3", 0.3, 0.85, 0.95, { 8, 14 }),
			Reveal = snd("action_get_up.mp3", 0.6, 0.45, 0.55),
		} :: Set,
	} :: { [string]: Set },
}

return AnomalyAudio
