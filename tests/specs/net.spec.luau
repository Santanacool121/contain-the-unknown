--!nonstrict
-- Remote argument validation (shared/Net/Validate) and the rate limiter.

local roblox = require("@lune/roblox")
local task = require("@lune/task")
local Vector3 = roblox.Vector3

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Validate = rt:require("ReplicatedStorage.Shared.Net.Validate")
	local RateLimiter = rt:require("ServerScriptService.Server.Util.RateLimiter")

	Test.describe("Validate", function()
		Test.it("rejects NaN, infinity and out-of-range numbers", function()
			local check = Validate.Number(0, 10)
			Test.eq(check(5), true)
			Test.eq((check(0 / 0)), false, "NaN")
			Test.eq((check(math.huge)), false, "inf")
			Test.eq((check(-1)), false, "below")
			Test.eq((check(11)), false, "above")
			Test.eq((check("5")), false, "string")
		end)

		Test.it("requires whole numbers for Integer", function()
			local check = Validate.Integer(1, 8)
			Test.eq(check(3), true)
			Test.eq((check(3.5)), false)
		end)

		Test.it("limits string length and requires valid UTF-8", function()
			local check = Validate.String(4)
			Test.eq(check("abcd"), true)
			Test.eq((check("abcde")), false, "too long")
			Test.eq((check("\255")), false, "invalid UTF-8")
			Test.eq((check(42)), false, "not a string")
		end)

		Test.it("checks Vector3 type, finiteness and magnitude", function()
			local check = Validate.Vector3(100)
			Test.eq(check(Vector3.new(1, 2, 3)), true)
			Test.eq((check(Vector3.new(0 / 0, 0, 0))), false, "NaN component")
			Test.eq((check(Vector3.new(1000, 0, 0))), false, "too far")
			Test.eq((check({ X = 1, Y = 2, Z = 3 })), false, "table pretending to be a Vector3")
		end)

		Test.it("enforces the exact argument count", function()
			local validator = Validate.Args(Validate.Integer(), Validate.Boolean())
			Test.eq(validator(1, true), true)
			Test.eq((validator(1)), false, "missing")
			Test.eq((validator(1, true, "extra")), false, "extra")
			Test.eq((validator(1, nil)), false, "nil argument")
			Test.eq(Validate.NoArgs(), true)
			Test.eq((Validate.NoArgs(1)), false)
		end)

		Test.it("accepts only listed values in OneOf", function()
			local check = Validate.OneOf({ "Open", "Locked" })
			Test.eq(check("Open"), true)
			Test.eq((check("Admin")), false)
		end)
	end)

	Test.describe("RateLimiter", function()
		Test.it("allows max calls per window per player and key", function()
			local limiter = RateLimiter.new(3, 0.2)
			local a, b = {}, {}
			Test.eq(limiter:Allow(a, "x"), true)
			Test.eq(limiter:Allow(a, "x"), true)
			Test.eq(limiter:Allow(a, "x"), true)
			Test.eq(limiter:Allow(a, "x"), false, "4th call blocked")
			Test.eq(limiter:Allow(b, "x"), true, "other player unaffected")
			Test.eq(limiter:Allow(a, "y"), true, "other key unaffected")
		end)

		Test.it("allows calls again after the window passes, and after Clear", function()
			local limiter = RateLimiter.new(1, 0.1)
			local a = {}
			Test.eq(limiter:Allow(a, "x"), true)
			Test.eq(limiter:Allow(a, "x"), false)
			task.wait(0.15)
			Test.eq(limiter:Allow(a, "x"), true, "after window")
			limiter:Clear(a)
			Test.eq(limiter:Allow(a, "x"), true, "after Clear")
		end)
	end)
end
