-- the opening: the levels of hydrogen rise, a ladder closing up on its
-- limit; a photon comes in and lifts the electron, which falls back one
-- jump at a time. Each jump marks its line on the plate below and sends
-- its light out as a letter of the title. Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "atom"
local SC = 3
local TY = 8                    -- the title's ascender line
local EX = 64                   -- the electron's lane
local LX0, LX1 = 14, 114        -- the ladder's and the plate's ends
local Y_LIM, Y_H = 3, 37        -- the limit, and how far below it n = 1 is
local TOP = 12                  -- the highest level drawn
local PLATE_Y = 46
local IN0, IN1 = 0.3, 0.6       -- the photon coming in, and taken in
local UP = 8                    -- the level it lifts the electron to
-- the way back down, a letter per jump: { from, to, when }
local JUMPS = { { 8, 5, 0.9 }, { 5, 3, 1.12 }, { 3, 2, 1.34 }, { 2, 1, 1.56 } }
local MOVE = 0.07               -- a jump, on the screen
local FLY = 0.45
local GONE0, GONE1 = 1.85, 2.3  -- the ladder fades, leaving the title
local SUB0 = 2.3

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the same scatter every time
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

-- a level's height: its binding energy to the power 0.35, as the script
-- draws them, so the high ones can still be told apart
local function y_of(n) return Y_LIM + Y_H * n ^ -0.7 end

-- where a jump's line falls on the plate: its frequency on a log axis
local function plate_x(n1, n2)
  local r = (1 / (n2 * n2) - 1 / (n1 * n1)) / (1 / 4 - 1 / 9)
  return math.floor(LX0 + (LX1 - LX0) * math.log(r / 0.12) / math.log(7.6 / 0.12) + 0.5)
end

local cells, x0, lines
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  x0 = math.floor(64 - Title.cells(WORD) * SC / 2)
  -- each letter leaves from the middle of its jump, a little after it
  for n, c in ipairs(cells) do
    local j = JUMPS[c[3]]
    c.t = j[3] + MOVE + hash(n, 1) * 0.12
    c.sy = (y_of(j[1]) + y_of(j[2])) / 2
    c.ph = hash(n, 2) * 2 * math.pi
  end
  lines = {}
  for k, j in ipairs(JUMPS) do lines[k] = plate_x(j[1], j[2]) end
end

-- the electron's height now, sliding between two levels for MOVE
local function electron_y(t)
  local a, b, t0 = 1, 1, 0
  if t >= IN1 then a, b, t0 = 1, UP, IN1 end
  for _, j in ipairs(JUMPS) do
    if t >= j[3] then a, b, t0 = j[1], j[2], j[3] end
  end
  return y_of(a) + (y_of(b) - y_of(a)) * util.clamp((t - t0) / MOVE, 0, 1)
end

-- a jump as the script draws it: up dotted (a photon taken in), down
-- solid, each with its head
local function arrow(t, n1, n2, t0, keep)
  local age = t - t0
  if age < 0 or age > 0.9 then return end
  local l = lv(12 * (1 - age / 0.9) * keep)
  if l < 1 then return end
  local x = EX
  local y1, y2 = math.floor(y_of(n1) + 0.5), math.floor(y_of(n2) + 0.5)
  if n2 > n1 then
    screen.level(math.max(1, l // 2))
    for y = y2, y1, 2 do screen.rect(x, y, 1, 1) end
    screen.fill()
    screen.level(l)
    screen.rect(x - 1, y2 + 1, 1, 1)
    screen.rect(x + 1, y2 + 1, 1, 1)
    screen.rect(x, y2, 1, 1)
    screen.fill()
  else
    screen.level(l)
    screen.move(x + 0.5, y1)
    screen.line(x + 0.5, y2)
    screen.stroke()
    screen.rect(x - 1, y2 - 2, 1, 1)
    screen.rect(x + 1, y2 - 2, 1, 1)
    screen.fill()
  end
end

function S.draw(t)
  layout()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  local fade = 1
  if t > S.DUR - 0.4 then fade = util.clamp((S.DUR - t) / 0.4, 0, 1) end
  local keep = (1 - util.clamp((t - GONE0) / (GONE1 - GONE0), 0, 1)) * fade
  local half = (LX1 - LX0) / 2
  if keep > 0 then
    -- the levels, from n = 1 up, each spreading out from the middle
    for n = 1, TOP do
      local a = ease((t - 0.03 * n) / 0.2)
      if a > 0 then
        local y = math.floor(y_of(n) + 0.5) + 0.5
        screen.level(lv((n <= 3 and 4 or 2) * keep))
        screen.move(64 - half * a, y)
        screen.line(64 + half * a, y)
        screen.stroke()
      end
    end
    -- and the limit they crowd towards
    local a = ease((t - 0.3) / 0.25)
    if a > 0 then
      screen.level(lv(5 * keep))
      screen.move(64 - half * a, Y_LIM + 0.5)
      screen.line(64 + half * a, Y_LIM + 0.5)
      screen.stroke()
    end
  end
  -- the photon coming in along the ground level, a little wave
  if t > IN0 and t < IN1 then
    local head = -4 + (EX - 2 + 4) * (t - IN0) / (IN1 - IN0)
    local y1 = y_of(1)
    screen.level(lv(12 * fade))
    for k = 0, 16 do
      local y = y1 + math.sin(k * 1.3) * 2 * math.sin(math.pi * k / 16)
      if k == 0 then screen.move(head - k, y) else screen.line(head - k, y) end
    end
    screen.stroke()
  end
  -- taken in: a ring round the electron
  local a = t - IN1
  if a > 0 and a < 0.3 then
    local r = 2 + a * 25
    screen.level(lv(8 * (1 - a / 0.3) * fade))
    screen.move(EX + r, y_of(1))
    screen.circle(EX, y_of(1), r)
    screen.stroke()
  end
  -- the jumps, then the electron on top of them
  if keep > 0 then
    arrow(t, 1, UP, IN1, keep)
    for _, j in ipairs(JUMPS) do arrow(t, j[1], j[2], j[3], keep) end
    if t > 0.1 then
      local y = math.floor(electron_y(t) + 0.5)
      screen.level(lv(15 * keep * ease((t - 0.1) / 0.2)))
      screen.rect(EX - 1, y - 1, 3, 3)
      screen.fill()
    end
  end
  -- the plate: a dim strip, and each jump's line, bright as it lands
  local pa = ease((t - 0.35) / 0.3) * fade
  if pa > 0 then
    screen.level(lv(1.4 * pa))
    screen.rect(LX0, PLATE_Y, LX1 - LX0 + 1, 4)
    screen.fill()
    for k, j in ipairs(JUMPS) do
      local age = t - j[3]
      if age >= 0 then
        screen.level(lv((8 + 7 * math.exp(-age / 0.2)) * fade))
        screen.rect(lines[k], PLATE_Y - 1, 1, 6)
        screen.fill()
      end
    end
  end
  -- the jumps' light, waving out to the title's cells
  for _, c in ipairs(cells) do
    local u = (t - c.t) / FLY
    if u > 0 then
      local e = ease(u)
      local tx, ty = x0 + c[1], TY + c[2]
      local dx, dy = tx - EX, ty - c.sy
      local d = math.sqrt(dx * dx + dy * dy) + 1e-6
      local w = math.sin(e * math.pi * 3 + c.ph) * 3 * (1 - e)
      local x = EX + dx * e - dy / d * w
      local y = c.sy + dy * e + dx / d * w
      local sz = (u >= 1) and SC or math.max(1, math.floor(SC * e + 0.5))
      screen.level(lv(((u >= 1) and 15 or 9 + 6 * e) * fade))
      screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), sz, sz)
      screen.fill()
    end
  end
  -- the line under it
  if t > SUB0 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((t - SUB0) / 0.35, 0, 1) * 10 * fade))
    screen.move(64, 61)
    screen.text_center("each jump sounds its line")
  end
end

return S
