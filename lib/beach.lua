-- the beach's physics: the waves, the water running up the face and
-- back down it, and the pebbles it moves.
--
-- A wave breaks at the shoreline and its bore runs up the face as a thin
-- sheet, slowed by gravity along the slope (and a little by friction):
-- the run-up, from Hunt's formula, is the wave's height times the surf
-- similarity number (the slope over the wave's steepness), capped as
-- steep gravel beaches cap it. Then the water comes back down, faster
-- and faster, but less of it: on a beach of pebbles much of it drains
-- into the beach, the more the coarser the pebbles. Where the water
-- moves fast enough to lift a pebble of a given size (Shields: the shear
-- on the bed against the pebble's weight in water) pebbles of that size
-- roll, and every pebble rolling knocks into another about once a
-- diameter. The coarser the beach, the steeper it stands.

local B = {}

local G = 9.81
local REL = 1.65            -- stone's density over water's, less one
local THETA_C = 0.045       -- Shields' threshold for gravel
local CF = 0.015            -- the sheet's friction on the bed
B.Z_TOE = -2.0              -- the foot of the face below mean sea level (m)
B.Z_CREST = 3.0             -- the berm's crest
B.ALONG = { -24, 0, 24 }    -- the stretches heard, along the shore from you (m)
B.WIDTH = 10                -- the shore each stretch stands for (m)
B.N = 24                    -- points down the face
B.CLASSES = { 0.5, 0.75, 1, 1.4, 2 }   -- pebble sizes, times the median

B.p = { hs = 0.5, period = 7, dir = 0.3, tide = 0, d50 = 0.03, sorting = 0.5, stand = 0, sets = true }
B.tanb = 0.12
B.y = 0                     -- where you stand along the shore (m)

local waves = {}            -- { t0 (it breaks where you are), h, T, n, big }
local next_t, wave_n = 0, 0
local events = { {}, {}, {} }
B.events = events
local breaks = {}           -- waves breaking since last asked: { strip, h }

local function gauss()
  return math.sqrt(-2 * math.log(math.random() + 1e-9)) * math.cos(2 * math.pi * math.random())
end

function B.target_slope(d) return math.max(0.07, math.min(0.3, 0.07 + 1.6 * d)) end
local function trig_of(t) local c = 1 / math.sqrt(1 + t * t); return t * c, c end

function B.celerity(h) return math.sqrt(G * math.max(h, 0.05) / 0.78) end

-- when a wave that breaks where you stand at t0 breaks at along-shore y
function B.arrival(w, y)
  return w.t0 + y * math.sin(B.p.dir) / B.celerity(w.h)
end

function B.reset(now)
  waves, events[1], events[2], events[3] = {}, {}, {}, {}
  B.events = events
  next_t, wave_n = now + 2, 0
  B.tanb = B.target_slope(B.p.d50)
end

local function new_wave(t0, big)
  wave_n = wave_n + 1
  local p = B.p
  local grp = 1
  if p.sets then grp = 0.6 + 0.6 * (0.5 + 0.5 * math.sin(2 * math.pi * wave_n / 7 + 1)) end
  local h = p.hs * grp * math.exp(0.2 * gauss())
  if big then h = math.max(2.6 * p.hs, 1.3) end
  local w = { t0 = t0, h = h, T = p.period * (0.85 + 0.3 * math.random()), n = wave_n, big = big, started = {} }
  waves[#waves + 1] = w
  return w
end

-- a big wave: it breaks a few seconds from now
function B.big(now)
  local w = new_wave(now + 3, true)
  next_t = math.max(next_t, w.t0 + w.T)
end

-- the swash a wave makes on a stretch, from the moment it breaks there
local function swash(w, t)
  local p = B.p
  local sinb, cosb = trig_of(B.tanb)
  local L0 = G * w.T * w.T / (2 * math.pi)
  local xi = B.tanb / math.sqrt(w.h / L0)
  local R = w.h * math.min(xi, 2.2) * 0.8 * (0.9 + 0.2 * math.random())
  local a = G * (sinb + 0.04 * cosb)
  local ab = math.max(0.3, G * (sinb - 0.04 * cosb))
  local S = R / sinb
  local smax = (B.Z_CREST - p.tide) / sinb + 4
  S = math.min(S, smax)
  local u0 = math.sqrt(2 * a * S)
  local tup = u0 / a
  local tinf = math.max(0.6, math.min(4, 1.3 * math.sqrt(0.03 / p.d50)))
  return { t0 = t, h = w.h, R = R, S = S, u0 = u0, a = a, ab = ab, tup = tup,
           tend = tup + math.sqrt(2 * S / ab), tinf = tinf, over = S >= smax - 0.01 }
end

-- the water at s (m up the face from the shoreline) from one swash at time t:
-- nil where it is dry, else depth (m), velocity (m/s, up the face positive)
-- and whether this is its uprush front
local function water(e, s, t)
  local tau = t - e.t0
  if tau < 0 or tau > e.tend + 0.5 then return nil end
  local hmax = 0.12 * math.sqrt(e.R) + 0.02
  if tau < e.tup then
    local sf = e.u0 * tau - 0.5 * e.a * tau * tau
    if s > sf then return nil end
    local u = math.sqrt(math.max(0, e.u0 * e.u0 - 2 * e.a * s))
    local h = hmax * (1 - s / (sf + 1e-6)) ^ 0.6 * (1 - 0.4 * tau / e.tup) + 0.01
    return h, u, sf
  end
  local sb = tau - e.tup
  local sf = e.S - 0.5 * e.ab * sb * sb
  if s > sf or sf < 0 then return nil end
  -- the water drains into the beach: there is less and less of it, but
  -- what is left still runs down the slope as fast as it falls
  local fade = math.exp(-sb / e.tinf)
  local u = -0.9 * math.sqrt(2 * e.ab * math.max(0, e.S - s))
  local h = 0.6 * hmax * fade * (0.3 + 0.7 * (1 - s / (e.S + 1e-6))) + 0.004
  return h, u, nil
end

-- the newest swash wet at s; and the front of the one that came over it
local function water_at(list, s, t)
  for i = #list, 1, -1 do
    local h, u, sf = water(list[i], s, t)
    if h then return h, u, sf, i end
  end
  return nil
end
B.water_at = water_at

-- one step: new waves, waves breaking, the sound of each stretch
-- (returned), and for the stretch you stand by, what to draw
function B.step(now)
  local p = B.p
  -- the slope comes slowly to what its pebbles make
  B.tanb = B.tanb + (B.target_slope(p.d50) - B.tanb) * 0.004
  while next_t < now + 12 do
    local w = new_wave(next_t, false)
    next_t = next_t + w.T
  end
  -- waves breaking on each stretch
  for _, w in ipairs(waves) do
    for k, y in ipairs(B.ALONG) do
      if not w.started[k] then
        local ta = B.arrival(w, B.y + y)
        if now >= ta then
          w.started[k] = true
          local e = swash(w, ta)
          local list = events[k]
          list[#list + 1] = e
          if #list > 4 then table.remove(list, 1) end
          breaks[#breaks + 1] = { k, w.h, w.big }
        end
      end
    end
  end
  for i = #waves, 1, -1 do
    local w = waves[i]
    if w.started[1] and w.started[2] and w.started[3] then table.remove(waves, i) end
  end

  local sinb = trig_of(B.tanb)
  local s_crest = (B.Z_CREST - p.tide) / sinb
  local s_you = s_crest + p.stand * (2 - s_crest)
  local smax = s_crest + 4
  local ds = smax / B.N
  local sizes, weights = {}, {}
  local spread = 0.15 + 0.5 * (1 - p.sorting)
  local wsum = 0
  for c, f in ipairs(B.CLASSES) do
    sizes[c] = p.d50 * f
    weights[c] = math.exp(-0.5 * (math.log(f) / spread) ^ 2)
    wsum = wsum + weights[c]
  end
  for c = 1, #weights do weights[c] = weights[c] / wsum end

  local out = {}
  for k, y in ipairs(B.ALONG) do
    local list = events[k]
    local rate, power, dlo, dhi = 0, 0, nil, nil
    local foam, gurgle, wsd = 0, 0, 0
    local draw = (k == 2) and { h = {}, u = {}, mob = {}, front = nil } or nil
    for j = 1, B.N do
      local s = (j - 0.5) * ds
      local h, u, sf, idx = water_at(list, s, now)
      local mob = 0
      if h then
        local dist2 = (s - s_you) ^ 2 + y * y + 2.25
        local speed = math.abs(u)
        -- on a slope gravity helps a stone down and holds it back going
        -- up (the angle of repose of gravel, about 37 degrees)
        local sinb, cosb = trig_of(B.tanb)
        local slope = (u < 0) and (cosb - sinb / 0.75) or (cosb + sinb / 0.75)
        for c, d in ipairs(sizes) do
          local uc = math.sqrt(THETA_C * REL * G * d / CF * slope)
          -- and the water has to cover a stone to move it
          if speed > uc and h > 0.4 * d then
            local ex = (speed - uc) / uc
            local m = math.min(1, 0.5 * ex)
            local ug = 0.4 * (speed - uc)
            local r = weights[c] / (d * d) * m * ug / d * ds * B.WIDTH * 0.05
            rate = rate + r
            local A = (d / 0.04) ^ 1.5 * (ug / 0.3)
            power = power + r * A * A / dist2
            dlo = math.min(dlo or d, d)
            dhi = math.max(dhi or d, d)
            mob = mob + m * weights[c]
          end
        end
        -- the front of an uprush running over older backwash: turbulence
        if sf and idx and idx > 1 and math.abs(s - sf) < ds then
          local older = water(list[idx - 1], s, now)
          if older then foam = foam + 0.5 end
        end
        if u > 0 then
          foam = foam + math.min(1, u / 4) * ds / 3 * 8 / (8 + math.sqrt(dist2))
        else
          gurgle = gurgle + h * 12 * ds / 3 * (p.d50 / 0.03) ^ 0.5
        end
        wsd = wsd + math.sqrt(dist2)
      end
      if draw then
        draw.h[j], draw.u[j], draw.mob[j] = h or 0, u or 0, mob
        if sf and (not draw.front or sf > draw.front) then draw.front = sf end
      end
    end
    local g = 0
    if rate > 0 then g = math.sqrt(power / rate) end
    out[k] = { rate = rate, dlo = dlo or p.d50, dhi = dhi or p.d50, g = g,
               foam = math.min(1.5, foam), gurgle = math.min(1, gurgle), draw = draw }
  end
  B.ds, B.s_crest, B.s_you, B.smax = ds, s_crest, s_you, smax
  return out
end

-- the waves that broke since the last call
function B.take_breaks()
  local b = breaks
  breaks = {}
  return b
end

-- the incoming waves, for drawing: their distance offshore from the
-- shoreline (m) at time t, where you stand along the shore (or at y)
function B.incoming(now, y)
  local list = {}
  for _, w in ipairs(waves) do
    local ta = B.arrival(w, y or B.y)
    if ta > now then
      list[#list + 1] = { x = (ta - now) * B.celerity(w.h), h = w.h, big = w.big }
    end
  end
  return list
end

function B.all_waves() return waves end

-- the front of the newest swash at y along the shore (for the bay seen
-- from above): how far up the face (m), and whether it is going up
function B.front_at(y, now)
  local best, up = nil, false
  -- the nearest stretch's swashes, shifted by the time the wave takes
  -- to break along the shore from there
  local k = 1
  local dy = math.huge
  for i, yy in ipairs(B.ALONG) do
    if math.abs(B.y + yy - y) < dy then k, dy = i, math.abs(B.y + yy - y) end
  end
  local list = events[k]
  local shift = (y - (B.y + B.ALONG[k])) * math.sin(B.p.dir) / B.celerity(B.p.hs)
  for i = #list, 1, -1 do
    local e = list[i]
    local tau = now - shift - e.t0
    if tau >= 0 and tau <= e.tend then
      if tau < e.tup then
        best, up = e.u0 * tau - 0.5 * e.a * tau * tau, true
      else
        local sb = tau - e.tup
        best, up = math.max(0, e.S - 0.5 * e.ab * sb * sb), false
      end
      break
    end
  end
  return best, up
end

return B
