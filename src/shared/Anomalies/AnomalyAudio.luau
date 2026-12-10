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
--   Reveal played when a Mimic drops its disguise (or an Echo signal is verified)
--   Call   played when an Echo throws its voice from a signal (attribute EchoCall);
--          carries further than other sounds (Sound.MaxDistance)
--   Dissolve played when an Echo false signal is exposed (attribute FalseSignal)
--   Windup played when a Colossus raises its arms for a slam (attribute SlamWarn)
--   Slam   played when the slam lands (attribute SlamCount)
--          Phase 7C: the Eclipse's flare and the Unknown's attacks use the same pair
--   Blackout played when an Eclipse's corona dims before a blackout (BlackoutWarn)
--
-- Players can't mute individual anomaly sounds yet; all of them are quiet and short.

export type Sound = {
	Id: string,
	Volume: number,
	Pitch: { number }, -- random pitch between [1] and [2]
	Every: { number }?, -- Idle only: seconds between plays
	MaxDistance: number?, -- overrides AnomalyAudio.MaxDistance for this sound
}

export type Set = {
	Idle: Sound?,
	Pulse: Sound?,
	Reveal: Sound?,
	Call: Sound?,
	Dissolve: Sound?,
	Windup: Sound?,
	Slam: Sound?,
	Blackout: Sound?,
}

local function snd(id: string, volume: number, pitchLo: number, pitchHi: number, every: { number }?): Sound
	return { Id = "rbxasset://sounds/" .. id, Volume = volume, Pitch = { pitchLo, pitchHi }, Every = every }
end

local AnomalyAudio = {
	-- Containment breach alarm (Phase 7B). The old alarm file (electronicpingshort.wav)
	-- no longer ships with Roblox, so the alarm is a two-tone beep pattern made from a
	-- bundled file: Beeps[i] is a pitch, played Interval seconds apart, the whole
	-- pattern repeating every Period seconds. Clients play it at an alarming chamber
	-- within MaxDistance; the owner also gets a flashing screen alarm, so a breach is
	-- never missed if audio fails, is muted or the player is hard of hearing.
	Alarm = {
		Id = "rbxasset://sounds/volume_slider.ogg",
		Volume = 0.9,
		Beeps = { 2.4, 1.7, 2.4, 1.7 },
		Interval = 0.22,
		Period = 1.6,
		MaxDistance = 160,
	},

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
		-- A thin airy hum; its call is a long falling tone that carries down the
		-- tunnels (from whichever signal it chose, real or not).
		Echo = {
			Idle = snd("action_swim.mp3", 0.2, 1.25, 1.45, { 6, 11 }),
			Call = {
				Id = "rbxasset://sounds/action_falling.ogg",
				Volume = 0.55,
				Pitch = { 0.55, 0.7 },
				MaxDistance = 150,
			},
			Reveal = snd("volume_slider.ogg", 0.6, 0.5, 0.6),
			Dissolve = snd("impact_water.mp3", 0.45, 1.5, 1.8),
		} :: Set,
		-- Heavy, slow footfalls; a grinding rise as it lifts its arms; a deep boom
		-- that carries through the tunnels when the slam lands.
		Colossus = {
			Idle = snd("action_footsteps_plastic.mp3", 0.45, 0.28, 0.34, { 3, 6 }),
			Windup = {
				Id = "rbxasset://sounds/action_get_up.mp3",
				Volume = 0.8,
				Pitch = { 0.3, 0.36 },
				MaxDistance = 110,
			},
			Slam = {
				Id = "rbxasset://sounds/impact_explosion_03.mp3",
				Volume = 0.9,
				Pitch = { 0.28, 0.33 },
				MaxDistance = 150,
			},
		} :: Set,
		-- Phase 7C. A deep, slow hum; a rising roar as the corona swells; a bright
		-- crack when it flares; a falling whine as the lights die.
		Eclipse = {
			Idle = snd("action_swim.mp3", 0.25, 0.22, 0.3, { 5, 9 }),
			Windup = {
				Id = "rbxasset://sounds/action_get_up.mp3",
				Volume = 0.75,
				Pitch = { 0.9, 1.05 },
				MaxDistance = 110,
			},
			Slam = {
				Id = "rbxasset://sounds/impact_explosion_03.mp3",
				Volume = 0.85,
				Pitch = { 0.75, 0.85 },
				MaxDistance = 140,
			},
			Blackout = {
				Id = "rbxasset://sounds/action_falling.ogg",
				Volume = 0.6,
				Pitch = { 0.3, 0.36 },
				MaxDistance = 120,
			},
		} :: Set,
		-- Wrong sounds: a click played far too slow, footsteps that are not there, a
		-- warped rising tone before each attack and a short dull thud when it lands.
		Unknown = {
			Idle = snd("volume_slider.ogg", 0.3, 0.2, 0.28, { 4, 8 }),
			Windup = {
				Id = "rbxasset://sounds/action_falling.ogg",
				Volume = 0.7,
				Pitch = { 1.6, 1.9 },
				MaxDistance = 120,
			},
			Slam = {
				Id = "rbxasset://sounds/impact_explosion_03.mp3",
				Volume = 0.8,
				Pitch = { 0.5, 0.58 },
				MaxDistance = 140,
			},
		} :: Set,
	} :: { [string]: Set },
}

return AnomalyAudio
