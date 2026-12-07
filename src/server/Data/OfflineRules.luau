--!strict
-- What happens to contained anomalies while their owner is offline. Pure, tested.
--
-- Saving a chamber (when the player leaves, and on every autosave):
--   Empty      -> nothing saved
--   Contained  -> { State = "Contained", Stability, NeedActive }
--   Breached   -> { State = "Breached" } (the escaped anomaly is removed from the
--                 world when its owner leaves; it is never released to the wild,
--                 so the uid stays unique to this profile)
--
-- Restoring on return (deterministic; no time-based effects):
--   * no deterioration while offline and no offline income
--   * Contained: exactly the saved stability and need; Critical timers restart and
--     the usual ReturnGrace applies before any breach can happen
--   * Breached: the anomaly is back in its chamber in a recovery state:
--     stability = BreachRecoveryStability (below the 70 % an emergency recapture
--     gives) with its maintenance need active, no XP, no contract progress, no
--     credits. Leaving during a breach is therefore never better than recapturing.

local OfflineRules = {}

OfflineRules.BreachRecoveryStability = 35

export type Saved = {
	Uid: string,
	AnomalyId: string,
	State: "Contained" | "Breached",
	Stability: number,
	NeedActive: boolean,
}

export type Restored = {
	Stability: number,
	NeedActive: boolean,
	Recovered: boolean, -- true: was breached when saved
}

-- The saved form of a chamber, or nil when there is nothing to keep.
function OfflineRules.save(chamber: any): Saved?
	if chamber == nil or chamber.Uid == nil or chamber.AnomalyId == nil then
		return nil
	end
	if chamber.State == "Breached" then
		return {
			Uid = chamber.Uid,
			AnomalyId = chamber.AnomalyId,
			State = "Breached",
			Stability = 0,
			NeedActive = true,
		}
	end
	if chamber.State ~= "Contained" then
		return nil
	end
	return {
		Uid = chamber.Uid,
		AnomalyId = chamber.AnomalyId,
		State = "Contained",
		Stability = math.floor(math.clamp(chamber.Stability, 0, 100) * 10 + 0.5) / 10,
		NeedActive = chamber.NeedActive == true,
	}
end

-- Stability and need for a chamber restored from `saved`.
function OfflineRules.restore(saved: Saved, maxStability: number?): Restored
	local max = maxStability or 100
	if saved.State == "Breached" then
		return { Stability = OfflineRules.BreachRecoveryStability, NeedActive = true, Recovered = true }
	end
	return {
		Stability = math.clamp(saved.Stability, 0, max),
		NeedActive = saved.NeedActive,
		Recovered = false,
	}
end

return OfflineRules
