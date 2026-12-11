-- the opening: a beach of pebbles in section. A wave comes in from the
-- left, breaks, and its swash runs up the stones; the pebbles it lifts
-- are thrown up into the title, and the backwash runs back down with the
-- stones knocking in it. Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "shingle"
local SC = 3
local TY = 3                          -- the title's ascender line
local SEA = 44                        -- the sea's level
local TOE_X, TOE_Y = 20, 55           -- the foot of the bank's face (and the
                                      -- section's floor: the line goes under it)
local SLOPE = 0.22                    -- the face rises this much a pixel
local CREST = 64                      -- where the wave breaks
local SHORE = TOE_X + (TOE_Y - SEA) / SLOPE -- where the sea meets the stones
local TOP = 118                       -- how far up the swash runs
local BREAK = 0.75                    -- the wave breaks
local UP0, UP1 = 0.8, 1.35            -- the swash runs up
local DOWN0, DOWN1 = 1.5, 2.15        -- and back down
local FLY = 0.5
local SUB0 = 2.35

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function smooth(x) x = util.clamp(x, 0, 1); return x * x * (3 - 2 * x) end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the same scatter every time
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

local function face(x) return TOE_Y - (x - TOE_X) * SLOPE end

-- the swash's leading edge: fast up, slowing, then back down faster and
-- faster
local function front(t)
  if t < UP0 then return SHORE end
  if t < DOWN0 then return SHORE + (TOP - SHORE) * ease((t - UP0) / (UP1 - UP0)) end
  return TOP - (TOP - SHORE) * util.clamp((t - DOWN0) / (DOWN1 - DOWN0), 0, 1) ^ 2
end

-- the sea's surface: a ripple, and the wave, steeper in front, growing as
-- it comes in, gone once it has broken
local function sea_y(x, t)
  local y = SEA + math.sin(x * 0.16 - t * 5) * 0.5
  if t < BREAK + 0.25 then
    local u = math.min(t / BREAK, 1)
    local d = x - (-12 + u * (CREST + 12))
    local a = (2 + 7 * u * u) * (1 - smooth((t - BREAK) / 0.25))
    y = y - a * math.exp(-(d / (d < 0 and 13 or 3.5)) ^ 2)
  end
  return y
end

local cells, x0
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  local W = Title.cells(WORD) * SC
  x0 = math.floor(64 - W / 2)
  -- each cell is a pebble on the bank, the title's left on the lower stones;
  -- it is lifted when the swash reaches it
  for n, c in ipairs(cells) do
    local x = SHORE + 3 + c[1] / W * (TOP + 3 - SHORE) + (hash(n, 1) - 0.5) * 5
    c.sx = math.floor(util.clamp(x, SHORE + 2, 125))
    c.sy = math.floor(face(c.sx)) - 1 + math.floor(hash(n, 2) * 3)
    local q = util.clamp((c.sx - SHORE) / (TOP - SHORE), 0, 0.98)
    c.t = UP0 + (1 - (1 - q) ^ (1 / 3)) * (UP1 - UP0) + hash(n, 3) * 0.1
  end
end

function S.draw(t)
  layout()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  local fade = util.clamp((S.DUR - t) / 0.4, 0, 1)
  -- the sea, under its surface
  screen.level(lv(1 * fade))
  screen.move(0, TOE_Y)
  for x = 0, SHORE + 2, 2 do screen.line(x, sea_y(x, t)) end
  screen.line(SHORE + 2, TOE_Y)
  screen.close()
  screen.fill()
  -- the bank of stones, its face, the pebbles in it
  screen.level(lv(2 * fade))
  screen.move(TOE_X, TOE_Y)
  screen.line(128, face(128))
  screen.line(128, TOE_Y)
  screen.close()
  screen.fill()
  for i = 1, 80 do
    local x = TOE_X + 2 + hash(i, 20) * (124 - TOE_X)
    local d = 1 + math.floor(hash(i, 21) ^ 2 * 7)
    local y = math.floor(face(x)) + d
    if y < TOE_Y then
      screen.level(lv(((x < SHORE) and 3 or (3 + 3 * (1 - d / 8))) * fade))
      screen.rect(math.floor(x), y, 2, 1)
      screen.fill()
    end
  end
  screen.level(lv(3 * fade))
  screen.move(TOE_X, TOE_Y)
  screen.line(SHORE, SEA)
  screen.stroke()
  screen.level(lv(7 * fade))
  screen.move(SHORE, SEA)
  screen.line(128, face(128))
  screen.stroke()
  for i = 1, 14 do
    local x = math.floor(SHORE + 2 + hash(i, 22) * (124 - SHORE))
    screen.level(lv(5 * fade))
    screen.rect(x, math.floor(face(x)) - 1, 2, 2)
    screen.fill()
  end
  -- the title's pebbles, waiting on the bank
  screen.level(lv(6 * fade))
  for _, c in ipairs(cells) do
    if t < c.t then screen.rect(c.sx, c.sy, 2, 2) end
  end
  screen.fill()
  -- the swash: a sheet of water up the face, foam at its edge
  if t > UP0 and t < DOWN1 then
    local xf = front(t)
    local back = t > DOWN0
    screen.level(lv((back and 6 or 9) * fade))
    screen.move(SHORE, face(SHORE) - 1)
    for x = SHORE + 2, xf, 2 do screen.line(x, face(x) - 1) end
    screen.line(xf, face(xf) - 1)
    screen.stroke()
    local fr = math.floor(t * 24)
    for k = 0, 3 do
      local x = xf - k * 1.5
      screen.level(lv((12 + 3 * hash(k, fr)) * fade))
      screen.rect(math.floor(x), math.floor(face(x)) - 2 - math.floor(hash(k, fr + 7) * 2), 1, 1)
      screen.fill()
    end
    -- the stones knocking in the moving water, more in the backwash
    for k = 1, back and 12 or 6 do
      if hash(k, fr + 13) < 0.6 then
        local x = SHORE + hash(k, fr + 40) * (xf - SHORE)
        screen.level(lv(13 * fade))
        screen.rect(math.floor(x), math.floor(face(x)) + 1 + math.floor(hash(k, fr + 80) * 2), 1, 1)
        screen.fill()
      end
    end
  end
  -- the sea's surface, and the wave on it
  screen.level(lv(9 * fade))
  screen.move(0, sea_y(0, t))
  for x = 2, SHORE, 2 do screen.line(x, sea_y(x, t)) end
  screen.stroke()
  -- the lip throwing forward as it breaks
  local a = t - (BREAK - 0.12)
  if a > 0 and a < 0.24 then
    local u = a / 0.24
    local cx = -12 + math.min(t / BREAK, 1) * (CREST + 12)
    local cy = sea_y(cx, t)
    screen.level(lv(13 * fade))
    screen.move(cx, cy)
    screen.curve(cx + 4, cy - 1, cx + 7 * (0.5 + u), cy + 2, cx + 6 * (0.5 + u), SEA - 1)
    screen.stroke()
  end
  -- spray from the break
  a = t - BREAK
  if a > 0 and a < 0.45 then
    screen.level(lv(12 * (1 - a / 0.45) * fade))
    for k = 1, 10 do
      local x = CREST + 2 + (hash(k, 30) - 0.3) * 30 * a
      local y = SEA - 4 - (20 + hash(k, 31) * 30) * a + 90 * a * a
      if y < SEA then screen.rect(math.floor(x), math.floor(y), 1, 1) end
    end
    screen.fill()
  end
  -- the pebbles thrown up by the swash land in the title
  for n, c in ipairs(cells) do
    local u = (t - c.t) / FLY
    if u >= 0 then
      local tx, ty = x0 + c[1], TY + c[2]
      local x, y, sz, l = tx, ty, SC, 15
      if u < 1 then
        local e = ease(u)
        x = c.sx + (tx - c.sx) * e
        y = c.sy + (ty - c.sy) * e - math.sin(e * math.pi) * 8
        sz = (e < 0.6) and 2 or SC
        l = 7 + 8 * e
      end
      screen.level(lv(l * fade))
      screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), sz, sz)
      screen.fill()
    end
  end
  -- the line under it
  if t > SUB0 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((t - SUB0) / 0.35, 0, 1) * 10 * fade))
    screen.move(64, 63)
    screen.text_center("the sea on a beach of pebbles")
  end
end

return S
