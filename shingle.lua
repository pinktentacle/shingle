-- shingle
-- the sea on a beach
-- of pebbles
--
-- E1 the tide
-- E2 the waves
-- E3 the pebbles
-- K2 throw a stone
-- K1+K2 skim a stone
-- K3 a big wave
-- K1+K3 where you stand
-- K1+E1 page: beach, bay
--
-- the bay: E2 the swell's
--   direction, E3 its period,
--   hold K2 / K3 to walk
--
-- grid: the beach in section
-- midi: stones into the sea

engine.name = "Shingle"

local Lay = include("lib/layout")
local B = include("lib/beach")
-- the opening screen (splash() further down is a stone's, in the sea)
local Opening = include("lib/splash")
local opening_t0 = nil     -- the opening plays until opening_t0 + Opening.DUR, or a key

local function opening()
  return opening_t0 ~= nil and util.time() < opening_t0 + Opening.DUR
end
local function skip_opening()
  if opening() then opening_t0 = nil; return true end
  return false
end

local g = grid.connect()
-- the grid's keys across and down: 8 x 8, 16 x 8 or 16 x 16
local function grid_size()
  local c, r = g.cols or 0, g.rows or 0
  return c > 0 and math.min(c, 16) or 16, r > 0 and math.min(r, 16) or 8
end
local m_in

local DATA = _path.data .. "shingle/"
local PAGES = { "beach", "bay" }
local page = 1
local k1 = false
local ready = false
local msg, msg_until, msg_at = nil, 0, 0
local gauge, gauge_until, gauge_at = nil, 0, 0
local frame = 0
local last_t = 0
local sound = nil           -- the stretches' sound from the last step
local walking = 0           -- -1, 0, 1
local next_step = 0
local foot = 1
local pose, pose_until = 1, 0
local stones = {}           -- in flight or skimming
local drops = {}            -- spray
local rolling = {}          -- pebbles the backwash carries
local flashes = {}          -- collisions seen
local place_t = 0

local function say(s, dur)
  msg = s
  msg_at = util.time()
  msg_until = msg_at + (dur or 1.6)
end

local function show_gauge(left, right, v)
  gauge = { left, right, util.clamp(v, 0, 1) }
  gauge_at = util.time()
  gauge_until = gauge_at + 1.4
end

-- ------------------------------------------------------------------------
-- the section: metres to pixels. X across the beach from the foot of the
-- face (landward positive), z up from mean sea level

-- the crest of the berm stays at x = 104: the foot of the face is the
-- further off to the left the gentler the slope, and a steep beach leaves
-- more of the screen to the sea
local CREST_X, KX, Y0, KZ = 104, 2.2, 44, 5
local X0 = 30
local function place_toe() X0 = CREST_X - (B.Z_CREST - B.Z_TOE) / B.tanb * KX end
local function sx(X) return X0 + X * KX end
local function sy(z) return Y0 - z * KZ end
local function Xof(x) return (x - X0) / KX end

local function trig(t)
  local c = 1 / math.sqrt(1 + t * t)
  return t * c, c
end

local function bed_z(X)
  if X < 0 then return math.max(-4.5, B.Z_TOE + 0.08 * X) end
  local Xc = (B.Z_CREST - B.Z_TOE) / B.tanb
  if X <= Xc then return B.Z_TOE + X * B.tanb end
  return B.Z_CREST + 0.05 * (X - Xc)
end

local function shore_X() return (B.p.tide - B.Z_TOE) / B.tanb end

-- a point s metres up the face from the shoreline
local function face_point(s)
  local sinb, cosb = trig(B.tanb)
  return shore_X() + s * cosb, B.p.tide + s * sinb
end

local function you_X()
  local X = face_point(B.s_you or 2)
  return X
end

-- ------------------------------------------------------------------------
-- stones: thrown, and skimmed

local function pebble_class()
  local d = B.p.d50
  if d < 0.008 then return 1 elseif d < 0.018 then return 2 elseif d < 0.035 then return 3
  elseif d < 0.07 then return 4 end
  return 5
end

local function splash(X, z, n, v)
  for _ = 1, n do
    drops[#drops + 1] = { X = X, z = z, vx = (math.random() - 0.5) * v, vz = v * (0.5 + math.random()), t = 0 }
  end
end

-- a stone of size (m) thrown at speed v (m/s) and angle (rad) seaward;
-- to skim one you go down to the water's edge
local function throw(size, v, angle, skim)
  local Xl = skim and (shore_X() + 1.5) or you_X()
  local zl = bed_z(Xl) + (skim and 0.9 or 1.6)
  stones[#stones + 1] = { X = Xl - 0.3, z = zl, vx = -v * math.cos(angle), vz = v * math.sin(angle),
                          size = size, skim = skim, skips = 0, from = Xl }
  pose = skim and 3 or 2
  pose_until = util.time() + (skim and 1.5 or 0.4)
end

local function throw_to(X, size)
  -- the speed that lands it at X, thrown at 40 degrees
  local Xl = you_X()
  local dx = math.max(1, Xl - X)
  local dz = B.p.tide - (bed_z(Xl) + 1.6)
  local th = math.rad(40)
  local den = 2 * math.cos(th) ^ 2 * (dx * math.tan(th) - dz)
  local v = (den > 0) and math.sqrt(9.81 * dx * dx / den) or 10
  throw(size, v, th, false)
end

local function stone_hits_water(st)
  local dist = math.abs(st.from - st.X) + 1
  if st.skim and math.abs(st.vx) > 3.2 and st.skips < 14 then
    st.skips = st.skips + 1
    st.vx = st.vx * 0.8
    st.vz = 0.13 * math.abs(st.vx) + math.random() * 0.2
    st.z = B.p.tide + 0.01
    engine.plip(1700 + math.random() * 900, dist, (math.random() - 0.5) * 0.2)
    splash(st.X, B.p.tide, 3, 1.5)
    return false
  end
  -- it goes in: the cavity it opens pinches off a bubble about a third
  -- of its size, which rings at Minnaert's frequency (3.26 kHz over its
  -- radius in mm)
  local r_mm = math.max(1.5, st.size * 1000 * 0.5 * 0.3)
  engine.plunk(util.clamp(3260 / r_mm, 120, 3000), dist, (math.random() - 0.5) * 0.15)
  splash(st.X, B.p.tide, st.skim and 4 or 7, st.skim and 2 or 3)
  return true
end

local function move_stones(dt)
  for i = #stones, 1, -1 do
    local st = stones[i]
    local gone = false
    for _ = 1, 4 do
      local h = dt / 4
      st.vz = st.vz - 9.81 * h
      st.X = st.X + st.vx * h
      st.z = st.z + st.vz * h
      if st.X < shore_X() and st.z <= B.p.tide then
        if stone_hits_water(st) then gone = true break end
      elseif st.X >= shore_X() and st.z <= bed_z(st.X) then
        -- it lands on the stones
        engine.step(st.size, 0, 0.25)
        gone = true
        break
      end
    end
    if gone then table.remove(stones, i) end
  end
  for i = #drops, 1, -1 do
    local d = drops[i]
    d.t = d.t + dt
    d.vz = d.vz - 9.81 * dt
    d.X = d.X + d.vx * dt
    d.z = d.z + d.vz * dt
    if d.z < B.p.tide - 0.1 or d.t > 1.5 then table.remove(drops, i) end
  end
end

-- ------------------------------------------------------------------------
-- the sound of each stretch, from the beach's physics

local GAIN = 0.35
local PAN = { -0.75, 0, 0.75 }

-- in theory a beach of any size of stone is as loud (fewer collisions,
-- each louder), but cobbles are all heard one by one and their knocks
-- stand out: measured, gravel came out at 0.10, pebbles at 0.14,
-- cobbles at 0.26 on the meter; this brings them together
local function send_sound(out)
  local comp = (0.03 / B.p.d50) ^ 0.35
  for k = 1, 3 do
    local o = out[k]
    engine.strip(k, o.rate, o.dlo, o.dhi, o.g * GAIN * comp, o.foam * 0.6, o.gurgle)
  end
end

local function send_places()
  for k, y in ipairs(B.ALONG) do
    local dist = math.sqrt(y * y + ((B.s_you or 0) - 4) ^ 2) + 2
    engine.place(k, PAN[k], 16000 / (1 + dist / 60))
  end
end

local function send_breaks()
  for _, b in ipairs(B.take_breaks()) do
    local k, h = b[1], b[2]
    local y = B.ALONG[k]
    local dist = math.sqrt(((B.s_you or 0) + 3) ^ 2 + y * y) + 2
    engine.breaker(k, h, 3 * math.sqrt(h) * 10 / (10 + dist))
  end
end

-- ------------------------------------------------------------------------
-- the bed's pebbles that move, for the eye

local function animate_pebbles(now, dt)
  if not sound then return end
  local dr = sound[2].draw
  if not dr then return end
  local n = B.N
  for j = 1, n do
    local m = dr.mob[j] or 0
    if m > 0.02 and math.random() < m * 1.5 and #rolling < 60 then
      rolling[#rolling + 1] = { s = (j - 0.5 + math.random() - 0.5) * B.ds, t = 0, l = 6 + math.random() * 7 }
    end
    if m > 0.02 and #flashes < 30 then
      local k = math.min(4, math.floor(m * 6 + math.random()))
      for _ = 1, k do
        flashes[#flashes + 1] = { s = (j - 0.5 + math.random() - 0.5) * B.ds, t = 0 }
      end
    end
  end
  for i = #rolling, 1, -1 do
    local p = rolling[i]
    local j = util.clamp(math.floor(p.s / B.ds) + 1, 1, n)
    local u = dr.u[j] or 0
    local m = dr.mob[j] or 0
    p.s = p.s + 0.35 * u * dt
    p.t = p.t + dt
    if m < 0.01 or p.t > 2 or p.s < -1 then table.remove(rolling, i) end
  end
  for i = #flashes, 1, -1 do
    flashes[i].t = flashes[i].t + dt
    if flashes[i].t > 0.06 then table.remove(flashes, i) end
  end
end

-- ------------------------------------------------------------------------
-- drawing

local IMG = {}
local function img(name)
  if IMG[name] == nil then
    local ok, im = pcall(screen.load_png, norns.state.path .. "img/" .. name .. ".png")
    IMG[name] = ok and im or false
  end
  return IMG[name] or nil
end

local function lv(v) return util.clamp(math.floor(v + 0.5), 0, 15) end

-- the sea's surface at X: the tide, and the waves coming in
local function sea_z(X, incoming)
  local z = B.p.tide
  local Xs = shore_X()
  for _, w in ipairs(incoming) do
    local Xc = Xs - w.x
    local grow = 1 + 0.8 * math.exp(-w.x / 5)
    z = z + w.h * 0.9 * grow * math.exp(-((X - Xc) / (1.3 + 0.1 * w.x)) ^ 2)
  end
  return z
end

local function draw_section(now)
  place_toe()
  local sk = img("sky")
  if sk then screen.display_image(sk, 0, 0) end
  local incoming = B.incoming(now)
  local Xs = shore_X()
  -- the stones, in slices laid on the surface
  local tex = img("pebbles" .. pebble_class())
  if tex then
    for col = 0, 124, 4 do
      local y = math.floor(sy(bed_z(Xof(col + 2))) + 0.5)
      local h = 64 - y
      if h > 0 then screen.display_image_region(tex, col, 0, 4, math.min(40, h), col, y) end
    end
  end
  -- the sea over them, and its surface
  local wat = img("water")
  for col = 0, 126, 2 do
    local X = Xof(col + 1)
    if X < Xs + 0.5 then
      local zt = sea_z(X, incoming)
      local yt = math.floor(sy(zt) + 0.5)
      local yb = math.floor(sy(bed_z(X)) + 0.5)
      if yb > yt and wat then
        screen.display_image_region(wat, col, 0, 2, math.min(40, yb - yt), col, yt)
      end
      if yb > yt then
        screen.level(8)
        screen.rect(col, yt, 2, 1)
        screen.fill()
      end
    end
  end
  -- the crests about to break: their lip curling forward, spray
  for _, w in ipairs(incoming) do
    if w.x < 4 then
      local Xc = Xs - w.x
      local zt = sea_z(Xc, incoming)
      local x, y = math.floor(sx(Xc)), math.floor(sy(zt))
      local curl = util.clamp(math.floor((4 - w.x) * 1.2), 0, 4)
      screen.level(14)
      for c = 0, curl do screen.pixel(x + c, y + math.floor(c * c / 3)) end
      screen.fill()
      if w.x < 1.5 then
        screen.level(10)
        for _ = 1, 4 do screen.pixel(x + math.random(-1, 3), y - math.random(1, 3)) end
        screen.fill()
      end
    end
  end
  -- the swash on the face: the sheet, its foaming front
  if sound and sound[2].draw then
    local dr = sound[2].draw
    for j = 1, B.N do
      local h = dr.h[j]
      if h and h > 0.003 then
        local X1, z1 = face_point((j - 1) * B.ds)
        local X2, z2 = face_point(j * B.ds)
        local x1, x2 = math.floor(sx(X1)), math.floor(sx(X2))
        local up = dr.u[j] > 0
        for x = x1, x2 do
          local f = (x2 > x1) and (x - x1) / (x2 - x1) or 0
          local y = math.floor(sy(z1 + (z2 - z1) * f) + 0.5)
          screen.level(up and 11 or lv(5 + h * 30))
          screen.rect(x, y - 1, 1, (h > 0.08) and 2 or 1)
          screen.fill()
        end
      end
    end
    if dr.front then
      local X, z = face_point(dr.front)
      local x, y = math.floor(sx(X)), math.floor(sy(z))
      screen.level(15)
      screen.rect(x - 1, y - 2, 3, 2)
      screen.fill()
      screen.level(12)
      for _ = 1, 3 do screen.pixel(x - math.random(1, 5), y - math.random(1, 3)) end
      screen.fill()
    end
  end
  -- the pebbles rolling down with the backwash, the collisions
  for _, p in ipairs(rolling) do
    local X, z = face_point(p.s)
    local x, y = math.floor(sx(X)), math.floor(sy(z))
    screen.level(lv(p.l))
    screen.rect(x, y - 1, 2, 1)
    screen.fill()
  end
  for _, f in ipairs(flashes) do
    local X, z = face_point(f.s)
    screen.level(15)
    screen.pixel(math.floor(sx(X)), math.floor(sy(z)) - 1)
    screen.fill()
  end
  -- you
  local wk = img("walker")
  if wk then
    local fr = (util.time() < pose_until) and pose or 1
    local X = (fr == 3) and (shore_X() + 1.5) or you_X()
    screen.display_image_region(wk, (fr - 1) * Lay.walker.w, 0, Lay.walker.w, Lay.walker.h,
      math.floor(sx(X)) - 3, math.floor(sy(bed_z(X))) - Lay.walker.h)
  end
  -- stones, spray
  screen.level(15)
  for _, st in ipairs(stones) do
    local x, y = math.floor(sx(st.X)), math.floor(sy(st.z))
    if x >= -2 then screen.rect(x, y - 1, 2, 2) end
  end
  screen.fill()
  screen.level(11)
  for _, d in ipairs(drops) do
    local x, y = math.floor(sx(d.X)), math.floor(sy(d.z))
    if x >= 0 then screen.pixel(x, y) end
  end
  screen.fill()
end

-- the bay from above. Along the shore, 2 pixels a metre in the image
local BAYK = 2
local function bay_left()
  local c = Lay.bay.w / 2 + B.y * BAYK
  return util.clamp(math.floor(c - 64), 0, Lay.bay.w - 128)
end

local function draw_bay(now)
  local left = bay_left()
  local im = img("bay")
  if im then screen.display_image_region(im, left, 0, 128, 64, 0, 0) end
  local shore = Lay.bay.shore
  local crest = Lay.bay.crest
  local ysh = math.floor(shore + B.p.tide * 3 + 0.5)
  -- the tide: the sea over the beach, or the wet stones it leaves
  if ysh > shore then
    screen.level(3)
    screen.rect(0, shore, 128, ysh - shore)
    screen.fill()
  elseif ysh < shore then
    screen.level(5)
    screen.rect(0, ysh, 128, shore - ysh)
    screen.fill()
  end
  local function Y_of(x) return (left + x - Lay.bay.w / 2) / BAYK end
  -- the crests coming in, slanting with the swell's direction
  for _, w in ipairs(B.all_waves()) do
    local c = B.celerity(w.h)
    for x = 0, 127, 2 do
      local ta = B.arrival(w, Y_of(x))
      if ta > now then
        local y = math.floor(ysh - (ta - now) * c * 0.9)
        if y >= 0 and y < ysh then
          screen.level(w.big and 15 or 10)
          screen.rect(x, y, 2, 1)
          screen.fill()
          screen.level(4)
          screen.rect(x, y - 1, 2, 1)
          screen.fill()
        end
      end
    end
  end
  -- the swash up the shingle, all along
  local scale = (crest - ysh) / math.max(1, B.s_crest or 20)
  for x = 0, 127, 2 do
    local f, up = B.front_at(Y_of(x), now)
    if f and f > 0 then
      local Y = Y_of(x)
      local rag = math.floor(1.5 * math.sin(Y * 1.7 + now * 3) + math.sin(Y * 4.1) + 0.5)
      local y2 = math.floor(ysh + f * scale) + rag
      for y = ysh, y2 - 1 do
        if (x + y) % 2 == 0 then
          screen.level(up and 8 or 4)
          screen.rect(x, y, 1, 1)
          screen.rect(x + 1, y + 1, 1, 1)
          screen.fill()
        end
      end
      if up then
        screen.level(15)
        screen.rect(x, y2, 2, 1)
        screen.fill()
        screen.level(10)
        screen.rect(x + (math.floor(Y * 3) % 2), y2 - 1, 1, 1)
        screen.fill()
      else
        screen.level(7)
        screen.rect(x, y2, 2, 1)
        screen.fill()
      end
    end
  end
  -- you
  local wt = img("walker_top")
  if wt then
    local wx = math.floor(Lay.bay.w / 2 + B.y * BAYK - left)
    local wy = math.floor(crest - 3 + B.p.stand * (ysh + 3 - crest))
    local fr = (walking ~= 0 and math.floor(now * 4) % 2 == 1) and 2 or 1
    screen.display_image_region(wt, (fr - 1) * Lay.walker.tw, 0, Lay.walker.tw, Lay.walker.th, wx - 2, wy - 2)
  end
  -- the swell's direction, and its period
  local a = B.p.dir
  local cx, cy = 118, 8
  screen.level(6)
  screen.move(cx - 5 * math.sin(a), cy - 5 * math.cos(a))
  screen.line(cx + 5 * math.sin(a), cy + 5 * math.cos(a))
  screen.stroke()
  screen.level(12)
  screen.pixel(math.floor(cx + 5 * math.sin(a)), math.floor(cy + 5 * math.cos(a)))
  screen.fill()
end

local function draw_gauge(now)
  if not gauge or now > gauge_until then return end
  -- one place for the two: the last to speak
  if msg and now <= msg_until and msg_at >= gauge_at then return end
  screen.level(0)
  screen.rect(4, 1, 120, 11)
  screen.fill()
  screen.level(8)
  screen.rect(4.5, 1.5, 119, 10)
  screen.stroke()
  screen.level(15)
  screen.move(8, 9)
  screen.text(gauge[1])
  screen.move(120, 9)
  screen.text_right(gauge[2])
  local wl = screen.text_extents(gauge[1])
  local wr = screen.text_extents(gauge[2])
  local a, b = 8 + wl + 5, 120 - wr - 5
  screen.level(4)
  screen.rect(a, 6, b - a, 1)
  screen.fill()
  screen.level(15)
  screen.rect(a + math.floor((b - a - 3) * gauge[3]), 4, 3, 5)
  screen.fill()
end

local function draw_msg(now)
  if not msg or now > msg_until then return end
  if gauge and now <= gauge_until and gauge_at > msg_at then return end
  local w = screen.text_extents(msg)
  local x = 64 - w // 2
  local y = 9
  screen.level(0)
  screen.rect(x - 3, y - 7, w + 6, 9)
  screen.fill()
  screen.level(15)
  screen.rect(x - 3, y - 7, w + 6, 9)
  screen.stroke()
  screen.move(x, y)
  screen.text(msg)
end

function redraw()
  if opening() then
    Opening.draw(util.time() - opening_t0)
    screen.update()
    return
  end
  screen.clear()
  screen.aa(0)
  screen.font_face(1)
  screen.font_size(8)
  local now = util.time()
  if page == 1 then draw_section(now) else draw_bay(now) end
  draw_gauge(now)
  draw_msg(now)
  for i = 1, #PAGES do
    screen.level(i == page and 15 or 3)
    screen.rect(127 - (#PAGES - i) * 3, 0, 2, 1)
    screen.fill()
  end
  screen.update()
end

-- ------------------------------------------------------------------------
-- the grid: the beach in section on all its rows but two (press the sea: a
-- stone lands there; press the shingle: a step there); under it the pebbles,
-- then the waves; skim and a big wave, the tide down and up, at the right

local HS = controlspec.new(0.1, 2.5, "exp", 0, 0.5, "m")
local D50 = controlspec.new(0.004, 0.15, "exp", 0, 0.03, "m")

-- the beach's rows, and how many keys the pebbles and the waves have: the
-- last two columns are buttons, a dark one before them if there is room
local function grid_parts(cols, rows) return rows - 2, cols - (cols > 8 and 3 or 2) end

local function grid_redraw()
  if not g or not g.device then return end
  local cols, rows = grid_size()
  if opening() then
    -- the opening: the swell rolling in towards a bank of stones on the
    -- right, fading out with it
    local t = util.time() - opening_t0
    local fade = util.clamp(Opening.DUR - t, 0, 1)
    g:all(0)
    for x = 1, cols do
      -- drawn on sixteen by eight, whatever the grid's size
      local gx = (x - 0.5) * 16 / cols + 0.5
      local bank = 9 - math.max(0, gx - 9)    -- the stones' first row
      for y = 1, rows do
        local gy = (y - 0.5) * 8 / rows + 0.5
        local l = 0
        if gy >= bank then
          l = 2
        elseif gy >= 5 then
          local w = math.sin(gx * 0.8 - t * 6) * 0.5 + 0.5
          l = 1 + w * w * 6
        end
        g:led(x, y, math.floor(l * fade + 0.5))
      end
    end
    g:refresh()
    return
  end
  place_toe()
  g:all(0)
  local now = util.time()
  local incoming = B.incoming(now)
  local Xs = shore_X()
  local dr = sound and sound[2].draw
  local beach, keys = grid_parts(cols, rows)
  for gx = 1, cols do
    local X = Xof((gx - 0.5) * 128 / cols)
    local yb = sy(bed_z(X))
    local yw = nil
    local foam, mob = false, 0
    if X < Xs then
      yw = sy(sea_z(X, incoming))
    elseif dr then
      local sinb, cosb = trig(B.tanb)
      local s = (X - Xs) / cosb
      local j = math.floor(s / B.ds) + 1
      if j >= 1 and j <= B.N and (dr.h[j] or 0) > 0.003 then
        yw = yb - 3
        foam = (dr.u[j] or 0) > 0
        mob = dr.mob[j] or 0
      end
    end
    for r = 1, beach do
      local y = 20 + (r - 0.5) * 42 / beach
      local l = 0
      if y >= yb then
        l = (mob > 0.02 and math.random() < 0.6) and 9 or 2
      elseif yw and y >= yw then
        l = foam and 11 or 5
      end
      g:led(gx, r, l)
    end
  end
  local dn = util.round(D50:unmap(B.p.d50) * (keys - 1)) + 1
  local hn = util.round(HS:unmap(B.p.hs) * (keys - 1)) + 1
  for x = 1, keys do
    g:led(x, rows - 1, (x == dn) and 12 or ((x < dn) and 3 or 1))
    g:led(x, rows, (x == hn) and 12 or ((x < hn) and 3 or 1))
  end
  g:led(cols - 1, rows - 1, #stones > 0 and 12 or 5)
  g:led(cols, rows - 1, 8)
  g:led(cols - 1, rows, 4)
  g:led(cols, rows, 4)
  g:refresh()
end

local function grid_key(x, y, z)
  if z == 1 and skip_opening() then return end
  if z == 0 then return end
  local cols, rows = grid_size()
  local beach, keys = grid_parts(cols, rows)
  if y <= beach then
    local X = Xof((x - 0.5) * 128 / cols)
    if X < shore_X() then
      throw_to(X, 0.02 + math.random() * 0.04)
    else
      local dist = math.abs(X - you_X()) + 1
      engine.step(B.p.d50, 0, 4 / (4 + dist))
    end
  elseif y == rows - 1 then
    if x <= keys then params:set("pebbles", D50:map((x - 1) / (keys - 1)))
    elseif x == cols - 1 then throw(0.04, 12, math.rad(-4), true)
    elseif x == cols then B.big(util.time()) end
  elseif y == rows then
    if x <= keys then params:set("waves", HS:map((x - 1) / (keys - 1)))
    elseif x == cols - 1 then params:delta("tide", -2)
    elseif x == cols then params:delta("tide", 2) end
  end
end

-- ------------------------------------------------------------------------
-- MIDI: a key throws a stone into the sea, the lower the bigger (its
-- bubble rings lower), the harder the further; CC 1 the waves, CC 2 the
-- pebbles, CC 3 the tide, the sustain pedal a big wave

local function midi_event(data)
  local m = midi.to_msg(data)
  if params:get("midi_ch") > 1 and m.ch and m.ch ~= params:get("midi_ch") - 1 then return end
  if m.type == "note_on" and m.vel > 0 then
    local size = util.clamp(0.04 * 2 ^ (-(m.note - 60) / 24), 0.008, 0.15)
    throw(size, 6 + m.vel / 127 * 10, math.rad(35 + math.random() * 10), false)
  elseif m.type == "cc" then
    if m.cc == 1 then params:set("waves", HS:map(m.val / 127))
    elseif m.cc == 2 then params:set("pebbles", D50:map(m.val / 127))
    elseif m.cc == 3 then params:set("tide", -1.5 + 3 * m.val / 127)
    elseif m.cc == 64 and m.val >= 64 then B.big(util.time()) end
  end
end

-- ------------------------------------------------------------------------
-- controls

function enc(n, d)
  if skip_opening() then return end
  if k1 and n == 1 then
    page = util.clamp(page + d, 1, #PAGES)
    return
  end
  if n == 1 then
    params:delta("tide", d)
    show_gauge("low tide", "high", (B.p.tide + 1.5) / 3)
  elseif page == 1 then
    if n == 2 then
      params:delta("waves", d)
      show_gauge("calm", "storm", HS:unmap(B.p.hs))
    else
      params:delta("pebbles", d)
      show_gauge("gravel", "cobbles", D50:unmap(B.p.d50))
    end
  else
    if n == 2 then
      params:delta("direction", d)
      show_gauge("from the left", "the right", (params:get("direction") + 40) / 80)
    else
      params:delta("period", d)
      show_gauge("short swell", "long", (params:get("period") - 4) / 10)
    end
  end
end

function key(n, z)
  if n == 1 then
    k1 = z == 1
    return
  end
  if z == 1 and skip_opening() then return end
  if page == 2 then
    if n == 2 then walking = (z == 1) and -1 or ((walking == -1) and 0 or walking)
    else walking = (z == 1) and 1 or ((walking == 1) and 0 or walking) end
    if z == 1 then next_step = util.time() end
    return
  end
  if z == 0 then return end
  if n == 2 then
    if k1 then
      throw(0.03 + math.random() * 0.03, 11 + math.random() * 2, math.rad(-3), true)
    else
      throw_to(shore_X() - 3 - math.random() * 12, 0.02 + math.random() * 0.05)
    end
  else
    if k1 then
      params:set("stand", (B.p.stand < 0.5) and 1 or 0)
      say(B.p.stand > 0.5 and "at the water's edge" or "on the crest")
    else
      B.big(util.time())
      say("a big wave")
    end
  end
end

-- ------------------------------------------------------------------------
-- params, the clock, init

local function add_params()
  params:add_separator("shingle_sea", "the sea")
  params:add_control("waves", "the waves", HS)
  params:set_action("waves", function(v)
    B.p.hs = v
    engine.far(0.15 + 0.85 * math.min(1, v / 1.5))
  end)
  params:add_number("period", "their period (s)", 4, 14, 7)
  params:set_action("period", function(v) B.p.period = v end)
  params:add_number("direction", "the swell's direction", -40, 40, 15, function(p) return p:get() .. " deg" end)
  params:set_action("direction", function(v) B.p.dir = math.rad(v) end)
  params:add_control("tide", "the tide", controlspec.new(-1.5, 1.5, "lin", 0.05, 0, "m"))
  params:set_action("tide", function(v)
    B.p.tide = v
    place_t = 0
  end)
  params:add_option("sets", "they come in sets", { "no", "yes" }, 2)
  params:set_action("sets", function(v) B.p.sets = v == 2 end)

  params:add_separator("shingle_beach", "the beach")
  params:add_control("pebbles", "the pebbles", D50)
  params:set_action("pebbles", function(v) B.p.d50 = v end)
  params:add_control("sorting", "mixed / sorted", controlspec.new(0, 1, "lin", 0.01, 0.5))
  params:set_action("sorting", function(v) B.p.sorting = v end)
  params:add_option("stones", "the stones", { "granite: they clack", "flint: they ring" }, 1)
  params:set_action("stones", function(v) engine.ring(v == 2 and 0.22 or 0.04) end)
  params:add_control("stand", "where you stand", controlspec.new(0, 1, "lin", 0.01, 0))
  params:set_action("stand", function(v)
    B.p.stand = v
    place_t = 0
  end)

  params:add_separator("shingle_sound", "the sound")
  params:add_control("pebbles_lvl", "the pebbles", controlspec.new(0, 2, "lin", 0.01, 1))
  params:set_action("pebbles_lvl", function(v) engine.pebbles(v) end)
  params:add_control("surf_lvl", "the waves breaking", controlspec.new(0, 2, "lin", 0.01, 1))
  params:set_action("surf_lvl", function(v) engine.surf(v) end)
  params:add_control("foam_lvl", "the foam", controlspec.new(0, 2, "lin", 0.01, 1))
  params:set_action("foam_lvl", function(v) engine.foam(v) end)
  params:add_control("level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:set_action("level", function(v) engine.level(v) end)

  params:add_separator("shingle_midi", "midi")
  params:add_number("midi_in", "midi in", 1, 16, 1)
  params:set_action("midi_in", function(v)
    m_in = midi.connect(v)
    m_in.event = midi_event
  end)
  params:add_option("midi_ch", "channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }, 1)
end

local function tick()
    local now = util.time()
    local dt = math.min(0.2, now - last_t)
    last_t = now
    frame = frame + 1
    sound = B.step(now)
    send_sound(sound)
    send_breaks()
    if now > place_t then
      send_places()
      place_t = now + 2
    end
    if walking ~= 0 then
      B.y = util.clamp(B.y + walking * 1.3 * dt, -110, 110)
      if now >= next_step then
        engine.step(B.p.d50, foot * 0.12, 0.9)
        foot = -foot
        next_step = now + 0.55
      end
    end
    move_stones(dt)
    animate_pebbles(now, dt)
    redraw()
    if frame % 2 == 0 then grid_redraw() end
end

-- the clock: a step of the beach, the sound, the screen; a mistake is
-- said, not left to stop the sea
local function life()
  while true do
    clock.sleep(1 / 20)
    local ok, err = pcall(tick)
    if not ok then print("shingle: " .. tostring(err)) end
  end
end

function init()
  opening_t0 = util.time()
  add_params()
  util.make_dir(DATA)
  if util.file_exists(DATA .. "state.pset") then params:read(DATA .. "state.pset") end
  params:bang()
  B.reset(util.time())
  m_in = midi.connect(params:get("midi_in"))
  m_in.event = midi_event
  g.key = grid_key
  last_t = util.time()
  ready = true
  clock.run(life)
  say("the sea on the shingle", Opening.DUR + 2.5)
end

function cleanup()
  util.make_dir(DATA)
  params:write(DATA .. "state.pset")
end
