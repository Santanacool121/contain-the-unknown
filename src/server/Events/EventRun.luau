--!strict
-- Phase 7D: one running world event's objectives, participation and rewards.
-- Pure (no engine calls), unit-tested.
--
-- Guarantees:
--   * progress only comes from Contribute, which the server calls after its own
--     checks (a generator restored, a tear sealed, a maintenance done ...)
--   * a token (one generator, one tear, one recapture) is counted at most once
--   * nothing counts once its objective is complete, or after the event ended
--   * participants are keyed by UserId, so a player who disconnects and rejoins
--     the same server keeps their score
--   * rewards go only to players with Score >= MinScore() (no reward for
--     standing around), are capped (MaxContributions) and are paid once per run
--     (MarkPaid); a player not in the server when it ends gets nothing

local EventDefinitions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Events.EventDefinitions)

type Definition = EventDefinitions.Definition

export type Objective = {
	Id: string,
	Label: string,
	Target: number,
	Progress: number,
	Spec: EventDefinitions.Scaled?, -- how Target scales with players (Rescale)
}

export type Participant = {
	Score: number,
	Contributions: number,
	FirstAt: number,
	LastAt: number,
}

export type Outcome = "Success" | "Failed" | "Cancelled"

export type Payout = { Credits: number, Xp: number, Score: number }

local EventRun = {}
EventRun.__index = EventRun

export type Run = typeof(setmetatable(
	{} :: {
		Def: Definition,
		RunId: string,
		Objectives: { Objective },
		Participants: { [number]: Participant },
		Outcome: Outcome?,
		Zone: string?,
		_tokens: { [string]: boolean },
		_paid: { [number]: boolean },
	},
	EventRun
))

export type ObjectiveSpec = { Id: string, Label: string, Target: number?, Spec: EventDefinitions.Scaled? }

-- `players`: how many players the targets are scaled for (Spec objectives).
function EventRun.new(def: Definition, runId: string, objectives: { ObjectiveSpec }, players: number): Run
	local list: { Objective } = {}
	for _, o in objectives do
		local target = if o.Spec then EventDefinitions.scaled(o.Spec, players) else o.Target
		assert(target and target >= 1, `objective {o.Id} needs a target`)
		table.insert(list, { Id = o.Id, Label = o.Label, Target = target, Progress = 0, Spec = o.Spec })
	end
	return setmetatable({
		Def = def,
		RunId = runId,
		Objectives = list,
		Participants = {},
		Outcome = nil,
		Zone = nil,
		_tokens = {},
		_paid = {},
	}, EventRun)
end

function EventRun.Objective(self: Run, id: string): Objective?
	for _, o in self.Objectives do
		if o.Id == id then
			return o
		end
	end
	return nil
end

-- True when every objective is complete.
function EventRun.IsComplete(self: Run): boolean
	for _, o in self.Objectives do
		if o.Progress < o.Target then
			return false
		end
	end
	return true
end

-- Records that player `userId` advanced objective `objectiveId` by `points`.
-- `token` names the thing done (e.g. "Tear3"); the same token never counts twice.
-- Refusals: Ended, UnknownObjective, ObjectiveDone, Duplicate, BadUser, BadPoints.
function EventRun.Contribute(
	self: Run,
	userId: any,
	objectiveId: string,
	points: number,
	token: string?,
	now: number
): (boolean, string?)
	if self.Outcome ~= nil then
		return false, "Ended"
	end
	if typeof(userId) ~= "number" or userId ~= userId then
		return false, "BadUser"
	end
	if typeof(points) ~= "number" or points <= 0 or points ~= points or points == math.huge then
		return false, "BadPoints"
	end
	local objective = self:Objective(objectiveId)
	if objective == nil then
		return false, "UnknownObjective"
	end
	if objective.Progress >= objective.Target then
		return false, "ObjectiveDone"
	end
	if token then
		local full = objectiveId .. ":" .. token
		if self._tokens[full] then
			return false, "Duplicate"
		end
		self._tokens[full] = true
	end
	objective.Progress = math.min(objective.Target, objective.Progress + points)
	local p = self.Participants[userId]
	if p == nil then
		p = { Score = 0, Contributions = 0, FirstAt = now, LastAt = now }
		self.Participants[userId] = p
	end
	p.Score += points
	p.Contributions += 1
	p.LastAt = now
	return true
end

function EventRun.ScoreOf(self: Run, userId: number): number
	local p = self.Participants[userId]
	return if p then p.Score else 0
end

-- Lowers scaled targets when fewer players remain (disconnects), never below the
-- progress already made, never above the target set at the start.
function EventRun.Rescale(self: Run, players: number)
	for _, o in self.Objectives do
		if o.Spec then
			local target = EventDefinitions.scaled(o.Spec, players)
			o.Target = math.max(o.Progress, math.min(o.Target, target), 1)
		end
	end
end

function EventRun.Finish(self: Run, outcome: Outcome)
	if self.Outcome == nil then
		self.Outcome = outcome
	end
end

-- The score that counts as meaningful participation: Reward.MinScore, but never more
-- than the whole event asks for (a solo crisis with one chamber needs one action).
function EventRun.MinScore(self: Run): number
	local total = 0
	for _, o in self.Objectives do
		total += o.Target
	end
	return math.max(1, math.min(self.Def.Reward.MinScore, total))
end

-- What each eligible participant is owed (excluding anyone already paid).
-- Success: Credits + PerContribution x min(Score, MaxContributions), and Xp.
-- Failed: FailureShare of that. Cancelled or still running: nothing.
function EventRun.Payouts(self: Run): { [number]: Payout }
	local out: { [number]: Payout } = {}
	local r = self.Def.Reward
	local share = if self.Outcome == "Success" then 1 elseif self.Outcome == "Failed" then r.FailureShare else 0
	if share <= 0 then
		return out
	end
	local minScore = self:MinScore()
	for userId, p in self.Participants do
		if p.Score >= minScore and not self._paid[userId] then
			local bonus = r.PerContribution * math.min(p.Score, r.MaxContributions)
			out[userId] = {
				Credits = math.floor((r.Credits + bonus) * share),
				Xp = math.floor(r.Xp * share),
				Score = p.Score,
			}
		end
	end
	return out
end

-- Marks a participant paid. Returns false if they already were (no double rewards).
function EventRun.MarkPaid(self: Run, userId: number): boolean
	if self._paid[userId] then
		return false
	end
	self._paid[userId] = true
	return true
end

-- The most one player can earn from one run of `def` (for balance checks).
function EventRun.maxPayout(def: Definition): number
	local r = def.Reward
	return r.Credits + r.PerContribution * r.MaxContributions
end

return EventRun
