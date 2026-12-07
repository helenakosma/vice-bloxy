-- The city's time, in one place, and the one scheduler loop for gameplay that
-- runs on a timer (offers, later shift schedules, business days, city events).
-- Services register a job here instead of starting their own timer loops, and
-- a job visits only what it needs to (never one timer per NPC, business,
-- property or opportunity).
--
-- Game time comes from the day/night cycle (World/Atmosphere drives
-- Lighting.ClockTime; Config.DayNight: 1 in-game hour = 1 real minute).
-- Real dates (seasons, holidays) are not used yet: the calendar is waiting on
-- a decision (docs/RECREATION_DESIGN.md §4).
--
--   Clock.hour()                     in-game hour of day, 0 <= h < 24
--   Clock.day()                      in-game days since this server started
--   Clock.between(from, to)          is the hour in [from, to)? (wraps past midnight)
--   Clock.every(seconds, name, fn)   run fn() every `seconds` (first run after one interval)
--   Clock.onHour(fn(hour, day))      each new in-game hour (every real minute)
--   Clock.onDay(fn(day))             each in-game midnight
local Lighting = game:GetService("Lighting")

local Clock = {}

local TICK = 1

local jobs = {} -- { name, every, due, fn, running }
local hourListeners, dayListeners = {}, {}
local started = false
local day = 0

function Clock.hour()
	return Lighting.ClockTime % 24
end

function Clock.day()
	return day
end

function Clock.between(from, to)
	local h = Clock.hour()
	if from <= to then
		return h >= from and h < to
	end
	return h >= from or h < to -- e.g. 22 → 6
end

function Clock.every(seconds, name, fn)
	assert(type(seconds) == "number" and seconds >= TICK, "Clock.every needs at least " .. TICK .. " s")
	table.insert(jobs, { name = name, every = seconds, due = os.clock() + seconds, fn = fn })
end

function Clock.onHour(fn)
	table.insert(hourListeners, fn)
end

function Clock.onDay(fn)
	table.insert(dayListeners, fn)
end

local function run(name, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[Clock] " .. name .. ": " .. tostring(err))
	end
end

function Clock.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local lastHour = math.floor(Clock.hour())
		while true do
			task.wait(TICK)
			local now = os.clock()
			for _, job in ipairs(jobs) do
				-- A job that's still running (it yielded) isn't started twice.
				if not job.running and now >= job.due then
					job.due = now + job.every
					job.running = true
					task.spawn(function()
						run(job.name, job.fn)
						job.running = false
					end)
				end
			end
			local hour = math.floor(Clock.hour())
			if hour ~= lastHour then
				if hour < lastHour then
					day += 1
					for _, fn in ipairs(dayListeners) do
						task.spawn(run, "day", fn, day)
					end
				end
				lastHour = hour
				for _, fn in ipairs(hourListeners) do
					task.spawn(run, "hour", fn, hour, day)
				end
			end
		end
	end)
end

return Clock
