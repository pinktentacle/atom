-- atom
-- hydrogen atoms you play
--
-- grid: each row an atom;
--   column n: the photon
--   1s -> np (1: two photons
--   1s -> 2s), the last
--   ionises
-- K2 a photon, next atom
-- K1+K2 ionise one
-- K3 the lamp on / off
-- K1+K3 a fresh plate
-- E1 temperature
-- E2 electric field
-- E3 magnetic field
-- midi: notes fire photons
--
-- an electron goes down the
-- real levels of hydrogen;
-- each jump sounds its
-- spectral line

engine.name = "Atom"

local H = include("lib/hydrogen")
local C = include("lib/cascade")
local Splash = include("lib/splash")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local DATA = _path.data .. "atom/"
local g = grid.connect()
-- the grid's keys across and down: 8 x 8, 16 x 8 or 16 x 16
local function grid_size()
  local c, r = g.cols or 0, g.rows or 0
  return c > 0 and math.min(c, 16) or 16, r > 0 and math.min(r, 16) or 8
end
local m_in

local NA = 8                -- atoms on the grid
local atoms = {}
local lamp_atoms = {}
local lamp = false
local k1 = false
local ready = false
local frame = 0
local last_t = 0
local msg, msg_until = nil, 0
local focus, focus_t = 1, -100   -- the atom the picture follows
local focus_lamp = nil
local next_i = 0
local nion = math.huge      -- the lowest level the field ionises
local plate = {}            -- the spectrograph plate's exposure, 128 columns
local arrows = {}           -- jumps drawn on the ladder
local heat = {}             -- the grid's fading trails
local notes = {}            -- when the sounding voices end

local F_MAX = 550 / H.F_AU  -- E2's top: ionises down to n = 5
local B_MAX = 4000          -- E3's top, tesla
local LINE_AMP = 0.2
local LAMP_AMP = 0.06
local MAX_VOICES, MAX_LAMP_VOICES = 64, 44

local function say(s, dur)
  msg = s
  msg_until = util.time() + (dur or 1.4)
end

local function fmt_time(t)
  if t == math.huge then return "stable" end
  if t < 1e-6 then return string.format("%.3gns", t * 1e9) end
  if t < 1e-3 then return string.format("%.3gus", t * 1e6) end
  if t < 1 then return string.format("%.3gms", t * 1e3) end
  return string.format("%.3gs", t)
end

local function fmt_num(x)
  if x >= 100 then return tostring(math.floor(x + 0.5)) end
  if x >= 10 then return string.format("%.1f", x) end
  return string.format("%.2g", x)
end

-- ------------------------------------------------------------------------
-- the fields, from the knobs

local function field_au() return params:get("field") ^ 3 * F_MAX end
local function field_kv() return field_au() * H.F_AU end
local function bfield_t() return params:get("bfield") ^ 3 * B_MAX end
local function href() return params:get("hpitch") end
local function zeeman_hz() return href() * C.env.zb / H.HALPHA end
local function nmax() return params:get("nmax") end

local function update_env()
  local e = C.env
  e.F = field_au()
  e.zb = 0.5 * bfield_t() / H.B_AU
  e.T = params:get("temp")
  e.zoom = params:get("doppler")
  e.trap = params:get("trap")
  nion = H.n_ion(e.F)
end

-- ------------------------------------------------------------------------
-- the events waiting for their moment, in time order; the dispatcher sends
-- each when it comes, from the script's clock (no time tags on the server)

local queue = {}

local function sched(t, f)
  local i = #queue
  while i > 0 and queue[i].t > t do i = i - 1 end
  table.insert(queue, i + 1, { t = t, f = f })
end

local function dispatcher()
  while true do
    local e = queue[1]
    local wait = 0.01
    if e then
      local w = e.t - util.time()
      if w <= 0.002 then
        table.remove(queue, 1)
        local ok, err = pcall(e.f)
        if not ok then print("atom: " .. tostring(err)) end
        wait = nil
      else
        wait = math.min(w - 0.001, 0.02)
      end
    end
    if wait then clock.sleep(wait) end
  end
end

local function music_time(t)
  return math.max(0.03, C.music(t, params:get("slow")))
end

-- ------------------------------------------------------------------------
-- the plate: a log axis in units of H alpha's frequency, from 0.01 (the
-- lines between high levels) to past the Lyman limit (7.2)

local PL_LO, PL_HI = 0.01, 7.6
local PL_K = 127 / math.log(PL_HI / PL_LO)
local function plate_x(r) return math.log(r / PL_LO) * PL_K end

local function expose(r, w)
  local x = (r <= PL_LO) and 0 or math.min(127, plate_x(r))
  local i = math.floor(x)
  local fr = x - i
  plate[i] = plate[i] + w * (1 - fr)
  if i < 127 then plate[i + 1] = plate[i + 1] + w * fr end
end

local function expose_pair(w)
  local tot, ys = 0, {}
  for k = 1, 24 do
    local y = (k - 0.5) / 24
    ys[k] = H.two_photon(y)
    tot = tot + ys[k]
  end
  local r = (H.E(2) - H.E(1)) / H.HALPHA
  for k = 1, 24 do expose(r * (k - 0.5) / 24, w * ys[k] / tot) end
end

local function expose_recomb(edge_r, width_r, w)
  local tot = 0
  for k = 0, 11 do tot = tot + math.exp(-k / 3) end
  for k = 0, 11 do expose(edge_r + width_r * k / 3, w * math.exp(-k / 3) / tot) end
end

-- ------------------------------------------------------------------------
-- sounding a photon

local function voice_ok(dur, lampy)
  local now = util.time()
  local keep = {}
  for _, t in ipairs(notes) do if t > now then keep[#keep + 1] = t end end
  notes = keep
  if #notes >= (lampy and MAX_LAMP_VOICES or MAX_VOICES) then return false end
  notes[#notes + 1] = now + dur
  return true
end

-- a little less for high lines, a little more for low ones
local function loud(f) return util.clamp((440 / f) ^ 0.25, 0.6, 1.5) end

local function ring_time(tau_c)
  return util.clamp(params:get("ring") * music_time(tau_c), 0.12, 8)
end

-- a photon absorbed (the press), short and quiet, at its own frequency
local function blip(r, dop, pan, vel)
  local f = href() * r * dop
  if f < 30 or not voice_ok(0.1, false) then return end
  engine.line(f, f, f, f, f, f, 1, 0, 0, 0, 0, 0, 0.045 * vel * loud(f), 0.07, pan, 0.002)
end

local function sound_line(ev, a, pan, vel, lampy)
  local dop = a.dop
  local f0 = href() * ev.r0 * dop
  local ring = ring_time(ev.tau_c) * (lampy and 1.5 or 1)
  local amp = (lampy and LAMP_AMP * params:get("lamp_lvl") or LINE_AMP * vel) * loud(f0)
  if amp <= 0 then return end
  if f0 < 30 then
    if voice_ok(ring, lampy) then
      engine.tick(f0, amp * 0.8, ring, pan, util.clamp(f0 * 48, 300, 1400))
    end
    return
  end
  local fs, as = {}, {}
  local s1, s2 = 0, 0
  for _, c in ipairs(ev.comps) do
    -- between high levels a strong field can split a line by more than its
    -- own frequency (the levels' Stark fans overlap): what falls under
    -- 20 Hz is not heard
    local f = href() * (ev.r0 + c[1]) * dop
    if f >= 20 then
      fs[#fs + 1] = f
      as[#as + 1] = math.sqrt(c[2])
      s1 = s1 + as[#as]
    end
  end
  if #fs == 0 or not voice_ok(ring, lampy) then return end
  -- the components' intensities add: power-normalised, but the peak of
  -- their beating kept under 1.5
  for i = 1, #as do s2 = s2 + as[i] * as[i] end
  local k = 1 / math.sqrt(s2)
  if s1 * k > 1.5 then k = 1.5 / s1 end
  for i = 1, 6 do
    fs[i] = fs[i] or fs[1]
    as[i] = (as[i] or 0) * k
  end
  engine.line(fs[1], fs[2], fs[3], fs[4], fs[5], fs[6], as[1], as[2], as[3], as[4], as[5], as[6],
    amp, ring, pan, lampy and 0.02 or 0.003)
end

local function arrow(lane, n1, n2, amp, lampy)
  if #arrows > 40 then table.remove(arrows, 1) end
  arrows[#arrows + 1] = { lane = lane, n1 = n1, n2 = n2, t = util.time(), amp = amp, lamp = lampy,
    x = lampy and (66 + math.random() * 42) or nil }
end

-- an event the cascade gave: its sound, its light on the plate
local function emit(ev, a, pan, vel, lampy)
  if ev.kind == "line" then
    sound_line(ev, a, pan, vel, lampy)
    local w = lampy and 0.12 * params:get("lamp_lvl") or 0.6 * vel
    for _, c in ipairs(ev.comps) do expose((ev.r0 + c[1]) * a.dop, w * c[2]) end
  elseif ev.kind == "pair" then
    local f = href() * (H.E(2) - H.E(1)) / H.HALPHA * a.dop
    if voice_ok(3, lampy) then engine.pair(f, 0.16 * vel, 2.6, pan) end
    expose_pair(0.8 * vel)
  end
end

-- ------------------------------------------------------------------------
-- the grid's atoms

local function lane_pan(i) return -0.6 + 1.2 * (i - 1) / (NA - 1) end

local jump, recombine

local function next_jump(i)
  local a = atoms[i]
  local t = C.dwell(a, C.env, C.env.trap)
  if not t then return end
  local g0 = a.gen
  sched(util.time() + music_time(t), function() if a.gen == g0 then jump(i) end end)
end

local function go_free(i, field)
  local a = atoms[i]
  a.gen = a.gen + 1
  a.prev_n = a.n
  a.state = "free"
  a.t_jump = util.time()
  a.field_free = field
  local g0 = a.gen
  -- a free electron of the gas comes by and is caught after a while
  local wait = 0.5 + util.clamp(-math.log(math.max(1e-6, math.random())), 0, 3)
  sched(util.time() + wait, function() if a.gen == g0 then recombine(i) end end)
end

jump = function(i)
  local a = atoms[i]
  local n1 = a.n
  local ev = C.jump(a, C.env, C.env.trap, false)
  if not ev then return end
  local now = util.time()
  a.prev_n, a.t_jump = n1, now
  emit(ev, a, lane_pan(i), a.vel, false)
  if ev.kind == "line" or ev.kind == "pair" then
    arrow(i, n1, a.n, 1, false)
    for c = a.n + 1, n1 do
      heat[i][c] = math.max(heat[i][c], 4 + 7 * (c - a.n) / math.max(1, n1 - a.n))
    end
  end
  a.last = ev
  focus, focus_t = i, now
  if a.state ~= "ground" then
    if a.n >= nion then go_free(i, true) else next_jump(i) end
  end
end

recombine = function(i)
  local a = atoms[i]
  if nion <= 1 then
    go_free(i, true)
    return
  end
  local n, l = C.capture(C.env, nmax(), nion)
  local e = C.electron_energy(C.env)
  a.dop = C.doppler(C.env)
  local now = util.time()
  local edge = 0.5 / (n * n) / H.HALPHA
  local width = math.max(H.KB * C.env.T, 1e-7) / H.HALPHA
  local fe = href() * edge * a.dop
  if voice_ok(1, false) then
    engine.recomb(fe, math.max(4, href() * width), 0.2 * a.vel, 0.9, lane_pan(i))
  end
  expose_recomb(edge, width, 0.7 * a.vel)
  a.prev_n, a.t_jump = 99, now
  C.set(a, n, l, C.pm_iso(l))
  a.last = { kind = "recomb", n2 = n, e = e }
  arrow(i, 99, n, 1, false)
  focus, focus_t = i, now
  if a.state ~= "ground" then next_jump(i) end
end

local function fire(i, n, vel)
  local a = atoms[i]
  a.gen = a.gen + 1
  a.vel = vel or 1
  a.dop = C.doppler(C.env)
  local now = util.time()
  a.t_fire = now
  a.prev_n, a.t_jump = a.n, now
  focus, focus_t = i, now
  if n >= 16 then
    -- a photon above the limit: the electron leaves, with what is left over
    local r = (0.5 + 0.03 + 0.05 * math.random()) / H.HALPHA
    blip(r, a.dop, lane_pan(i), a.vel)
    arrow(i, 1, 99, 1, false)
    go_free(i, false)
    return
  end
  if n == 1 then
    -- two photons of half Lyman alpha each take 1s to 2s (Doppler-free
    -- two-photon spectroscopy does just this)
    C.set(a, 2, 0, { [0] = 1 })
    blip((H.E(2) - H.E(1)) / 2 / H.HALPHA, a.dop, lane_pan(i), a.vel)
  else
    C.set(a, n, 1, C.pm_photon())
    blip((H.E(n) - H.E(1)) / H.HALPHA, a.dop, lane_pan(i), a.vel)
  end
  a.last = { kind = "fire", n2 = a.n }
  arrow(i, 1, a.n, 1, false)
  if a.n >= nion then go_free(i, true) else next_jump(i) end
end

local function next_free()
  for k = 1, NA do
    local i = (next_i + k - 1) % NA + 1
    if atoms[i].state == "ground" then
      next_i = i
      return i
    end
  end
  local best, bt = 1, math.huge
  for i = 1, NA do
    if atoms[i].t_fire < bt then best, bt = i, atoms[i].t_fire end
  end
  next_i = best
  return best
end

-- ------------------------------------------------------------------------
-- the lamp: a discharge tube; electrons in it keep exciting atoms, which
-- cascade down. It is thick to the Lyman lines (case B), and its glass
-- stops Lyman alpha and the two-photon light: what comes out is the
-- Balmer and Paschen lines and the rest, the chord of a hydrogen tube in
-- a spectroscope.

local lamp_next

local function lamp_jump(a)
  local n1 = a.n
  local ev = C.jump(a, C.env, 1, true)
  if not ev then a.done = true return end
  if ev.kind == "line" then
    emit(ev, a, a.pan, 1, true)
    arrow(nil, n1, a.n, 0.5, true)
    a.last, a.t_jump = ev, util.time()
  end
  -- at n = 2 what is left is Lyman alpha or the two-photon light, which
  -- the glass stops: the atom is no longer followed
  if a.n <= 2 or a.n >= nion then a.done = true
  else
    focus_lamp = a
    lamp_next(a)
  end
end

lamp_next = function(a)
  local t = C.dwell(a, C.env, 1)
  if not t then a.done = true return end
  sched(util.time() + music_time(t), function() if not a.done then lamp_jump(a) end end)
end

local function lamp_spawn()
  local live = 0
  for _, a in ipairs(lamp_atoms) do if not a.done then live = live + 1 end end
  if live >= 40 then return end
  local top = math.min(nmax(), nion - 1)
  if top < 2 then return end
  local a = C.new()
  a.dop = C.doppler(C.env)
  a.pan = math.random() * 1.6 - 0.8
  local n, l
  if math.random() < 0.1 then
    -- the discharge's plasma recombines too: a faint continuum (into 1s
    -- it is far ultraviolet, stopped by the glass)
    n, l = C.capture(C.env, nmax(), nion)
    if n < 2 then return end
    local edge = 0.5 / (n * n) / H.HALPHA
    local width = math.max(H.KB * C.env.T, 1e-7) / H.HALPHA
    local lv = params:get("lamp_lvl")
    if lv > 0 and voice_ok(0.6, true) then
      engine.recomb(href() * edge * a.dop, math.max(4, href() * width), 0.025 * lv, 0.5, a.pan)
    end
    expose_recomb(edge, width, 0.1 * lv)
    if n < 3 then return end
  else
    n, l = C.lamp_pick(nmax(), nion)
    if not n then return end
  end
  C.set(a, n, l, C.pm_iso(l))
  lamp_atoms[#lamp_atoms + 1] = a
  lamp_next(a)
end

local function lamp_loop()
  while true do
    local rate = 14
    clock.sleep(math.max(0.004, -math.log(math.max(1e-6, math.random())) / rate))
    if lamp then
      local ok, err = pcall(lamp_spawn)
      if not ok then print("atom lamp: " .. tostring(err)) end
    end
  end
end

-- ------------------------------------------------------------------------
-- the screen. Left: the orbital of the atom last heard, |psi|^2 across the
-- fields' axis. Right: the levels, binding energy to the power 0.35 so the
-- high ones can be told apart, converging on the limit; the electrons of
-- the eight atoms in their lanes; the Zeeman sublevels (left) and the
-- Stark fan with the field's ionisation edge (right). Bottom: the plate.

local OS = 48
local ORB = {}
local FREE = {}
local has_poke = false

local function orbital(n, l, m)
  local key = (n * 16 + l) * 16 + m
  local o = ORB[key]
  if not o then
    local img, L = H.orbital(n, l, m, OS)
    o = { img = img, L = L, str = {} }
    ORB[key] = o
  end
  return o
end

local function img_string(o, b)
  local s = o.str[b]
  if s then return s end
  local ch = {}
  local k = b / 4
  for i = 1, #o.img do ch[i] = string.char(math.floor(o.img[i] * k + 0.5)) end
  s = table.concat(ch)
  o.str[b] = s
  return s
end

local function draw_image(o, b, x0, y0)
  if has_poke then
    screen.poke(x0, y0, OS, OS, img_string(o, b))
    return
  end
  -- no poke: runs of one level as rectangles, one fill per level
  local k = b / 4
  if not o.runs then
    o.runs = {}
    for y = 0, OS - 1 do
      local x = 0
      while x < OS do
        local v = o.img[y * OS + x + 1]
        local x2 = x
        while x2 + 1 < OS and o.img[y * OS + x2 + 2] == v do x2 = x2 + 1 end
        if v > 0 then o.runs[#o.runs + 1] = { v, x, y, x2 - x + 1 } end
        x = x2 + 1
      end
    end
  end
  for lv = 1, 15 do
    local any = false
    for _, r in ipairs(o.runs) do
      if r[1] == lv then
        any = true
        screen.rect(x0 + r[2], y0 + r[3], r[4], 1)
      end
    end
    if any then
      screen.level(math.max(1, math.floor(lv * k + 0.5)))
      screen.fill()
    end
  end
end

local function free_frame(f)
  local o = FREE[f]
  if not o then
    o = { img = H.free_wave(OS, f, 8), str = {} }
    FREE[f] = o
  end
  return o
end

-- the levels' heights
local Y_LIM, Y_H, Y_EXP = 3, 49, 0.35
local function y_of_b(b)
  if b <= 0 then return Y_LIM end
  return Y_LIM + Y_H * (b / 0.5) ^ Y_EXP
end
local function y_of(n) return y_of_b(0.5 / (n * n)) end
local function lane_x(i) return math.floor(68 + (i - 1) * 5.5) end

local GREEK = {
  { "0110", "1001", "1001", "1001", "0111" },           -- alpha
  { "0110", "1001", "1110", "1001", "1110", "1000" },   -- beta
  { "1001", "1001", "0110", "0100", "0100" },           -- gamma
  { "0110", "1000", "0110", "1001", "0110" },           -- delta
  { "0111", "1000", "1110", "1000", "0111" },           -- epsilon
}

local function greek(i, x, y)
  local gl = GREEK[i]
  if not gl then return end
  for r, row in ipairs(gl) do
    for c = 1, 4 do
      if row:sub(c, c) == "1" then screen.rect(x + c - 1, y + r - 1, 1, 1) end
    end
  end
  screen.fill()
end

-- a line's name as spectroscopists give it: the series (the lower level)
-- and a Greek letter for the jump (H alpha, Ly beta, Pa gamma...), past
-- epsilon the upper level (H8, Ly9); between high levels the radio
-- astronomers' way, the lower level and the jump (H11 alpha is 12 -> 11)
local function line_label(ev, x, y)
  if not ev or not ev.n1 or ev.n2 == nil or ev.n1 >= 99 then return end
  local n1, n2 = math.floor(ev.n1), math.floor(ev.n2)
  local d = n1 - n2
  local pre = H.SERIES[n2]
  local s, gi
  if pre and d <= 5 then s, gi = pre, d
  elseif pre then s = pre .. n1
  elseif d <= 5 then s, gi = "H" .. n2, d
  else s = n1 .. "-" .. n2 end
  screen.move(x, y)
  screen.text(s)
  if gi then greek(gi, x + screen.text_extents(s) + 2, y - 4) end
end

local function draw_orbital(now)
  local a = atoms[focus]
  local la = focus_lamp
  if lamp and (not la or la.done) then
    la = nil
    for _, b in ipairs(lamp_atoms) do
      if not b.done then
        la = b
        break
      end
    end
    focus_lamp = la
  end
  local use_lamp = lamp and la and (now - focus_t > 3)
  local st = use_lamp and la or a
  local label, life
  local aw = 0
  if st.state == "free" then
    draw_image(free_frame(math.floor(now * 10) % 8), 4, 0, 0)
    label = "e- free"
    life = st.field_free and "field" or "ionised"
  else
    local m = C.main_m(st)
    local o = orbital(st.n, st.l, m)
    local b = (st.state == "ground") and 2 or 4
    draw_image(o, b, 0, 0)
    label = H.state_name(st.n, st.l) .. (st.l > 0 and (" m" .. m) or "")
    life = fmt_time(H.tau(st.n, st.l, C.env.F))
    -- the frame's size, in bohr radii, on a dark ground: the image's
    -- corner is its dimmest part, and text straight on it could not be read
    local a0 = math.floor(o.L * 2 + 0.5) .. "a0"
    screen.level(0)
    aw = screen.text_extents(a0)
    screen.rect(0, 41, aw + 1, 7)
    screen.fill()
    screen.level(3)
    screen.move(0, 47)
    screen.text(a0)
  end
  screen.level(13)
  screen.move(0, 54)
  screen.text(label)
  -- the lifetime on the frame's row, on a dark ground like the size: on
  -- the name's row it ran into the ladder's "Ly"
  local lw = screen.text_extents(life)
  local right = math.max(48, aw + lw + 3)
  screen.level(0)
  screen.rect(right - lw - 1, 41, lw + 1, 7)
  screen.fill()
  screen.level(4)
  screen.move(right, 47)
  screen.text_right(life)
  if use_lamp then
    screen.level(3)
    screen.move(47, 6)
    screen.text_right("lamp")
  end
  -- the last line's name, while it rings
  local ev = st.last
  if ev and now - (st.t_jump or 0) < 1.6 then
    screen.level(ev.kind == "pair" and 7 or 11)
    if ev.kind == "pair" then
      screen.move(0, 6)
      screen.text("2 photons")
    elseif ev.kind == "line" then
      line_label(ev, 0, 6)
    end
  end
end

local function draw_ladder(now)
  local top = nmax()
  local F = C.env.F
  -- the ionisation limit
  screen.level(5)
  screen.move(59, Y_LIM + 0.5)
  screen.line(127, Y_LIM + 0.5)
  screen.stroke()
  -- the levels (the low ones a little brighter); those a field ionises
  -- are left as a trace
  for _, grp in ipairs({ { 4, 1, 4 }, { 3, 5, top }, { 1, nion, top } }) do
    local any = false
    for n = grp[2], math.min(grp[3], top) do
      if grp[1] == 1 or n < nion then
        local y = math.floor(y_of(n) + 0.5) + 0.5
        screen.move(65, y)
        screen.line(110, y)
        any = true
      end
    end
    if any then
      screen.level(grp[1])
      screen.stroke()
    end
  end
  -- beyond the highest level, the rest converge on the limit
  for n = top + 1, top + 12 do
    local y = math.floor(y_of(n) + 0.5)
    if y > Y_LIM then screen.rect(65, y, 3, 1) end
  end
  screen.level(1)
  screen.fill()
  -- the series, by their lower level (Brackett's would not fit)
  screen.level(3)
  for n = 1, 3 do
    if n < nion then
      screen.move(57, math.floor(y_of(n) + 0.5) + 2)
      screen.text_right(H.SERIES[n])
    end
  end
  -- Zeeman: each level's m sublevels fan out by mu_B B m, the same
  -- spacing for every level
  local zhz = zeeman_hz()
  if zhz > 0.01 then
    local d = util.clamp(zhz / 14, 0.25, 1.6)
    screen.level(zhz > 3 and 6 or 3)
    for n = 2, math.min(top, nion - 1) do
      local y = y_of(n) + 0.5
      local mm = math.min(n - 1, 2)
      for m = -mm, mm do
        screen.move(59, y)
        screen.line(64, y - m * d)
      end
    end
    screen.stroke()
  end
  -- Stark: a map of each level against the field, from none (x = 111) to
  -- the knob's (x = 126); a level ends where the field ionises it, on the
  -- saddle-point curve E = -2 sqrt(F). Shifts drawn five times larger.
  if F > 0 then
    local X0, X1 = 111, 126
    screen.level(5)
    for x = X0, X1 do
      local Fx = F * (x - X0) / (X1 - X0)
      local y = y_of_b(2 * math.sqrt(Fx))
      if y < 53 then screen.rect(x, math.floor(y), 1, 1) end
    end
    screen.fill()
    screen.level(3)
    for n = 2, top do
      local yn = y_of(n) + 0.5
      local fe = math.min(F, H.F_ion(n))
      local xe = X0 + (X1 - X0) * fe / F
      local kk = n - 1
      for j = -2, 2 do
        local k = math.floor(j * kk / 2 + 0.5)
        local b = 0.5 / (n * n) - 5 * 1.5 * n * k * fe
        screen.move(X0, yn)
        screen.line(xe, y_of_b(math.max(0, b)) + 0.5)
      end
    end
    screen.stroke()
  else
    screen.level(2)
    for n = 1, top do
      local y = math.floor(y_of(n) + 0.5)
      screen.rect(111, y, 2, 1)
    end
    screen.fill()
  end
  -- the lamp's jumps, faint and scattered, one stroke per brightness
  local keep = {}
  local byl = {}
  for _, ar in ipairs(arrows) do
    if ar.lamp then
      local age = now - ar.t
      if age < 0.45 then
        keep[#keep + 1] = ar
        local lv = math.floor(5 * (1 - age / 0.45) + 0.5)
        if lv > 0 then
          byl[lv] = byl[lv] or {}
          table.insert(byl[lv], ar)
        end
      end
    end
  end
  for lv = 1, 5 do
    if byl[lv] then
      screen.level(lv)
      for _, ar in ipairs(byl[lv]) do
        local x = math.floor(ar.x) + 0.5
        screen.move(x, y_of(ar.n1))
        screen.line(x, y_of(ar.n2))
      end
      screen.stroke()
    end
  end
  -- the atoms' jumps: bright, fading, with a head; up (a photon taken in)
  -- dotted
  for _, ar in ipairs(arrows) do
    local age = now - ar.t
    local life = 1.1
    if not ar.lamp and age < life then
      keep[#keep + 1] = ar
      local fade = 1 - age / life
      local x = lane_x(ar.lane)
      local up = ar.n2 > ar.n1
      local y1 = (ar.n1 >= 99) and Y_LIM - 2 or y_of(ar.n1)
      local y2 = (ar.n2 >= 99) and Y_LIM - 2 or y_of(ar.n2)
      local lv = math.floor(12 * fade + 0.5)
      if lv > 0 then
        screen.level(lv)
        if up then
          -- the photon taken in: fainter, the head at the top
          screen.level(math.max(1, lv // 2))
          screen.move(x + 0.5, y1)
          screen.line(x + 0.5, y2)
          screen.stroke()
          local ya = math.floor(y2 + 0.5)
          screen.level(lv)
          screen.rect(x - 1, ya + 1, 1, 1)
          screen.rect(x + 1, ya + 1, 1, 1)
          screen.rect(x, ya, 1, 1)
          screen.fill()
        else
          screen.move(x + 0.5, y1)
          screen.line(x + 0.5, y2)
          screen.stroke()
          local yb = math.floor(y2 + 0.5)
          screen.rect(x - 1, yb - 2, 1, 1)
          screen.rect(x + 1, yb - 2, 1, 1)
          screen.fill()
        end
      end
    end
  end
  arrows = keep
  -- the electrons
  for i = 1, NA do
    local a = atoms[i]
    local x = lane_x(i)
    if a.state == "free" then
      local jx = x + math.floor(math.sin(now * 7 + i) * 1.5 + 0.5)
      screen.level((math.floor(now * 8 + i) % 2 == 0) and 15 or 7)
      screen.rect(jx, 0, 1, 2)
      screen.fill()
    elseif a.state == "ground" then
      screen.level(i == focus and 8 or 4)
      screen.rect(x - 1, math.floor(y_of(1)) - 1, 2, 2)
      screen.fill()
    else
      local y = y_of(a.n)
      local age = now - (a.t_jump or 0)
      if age < 0.07 and a.prev_n and a.prev_n ~= a.n then
        local y0 = (a.prev_n >= 99) and Y_LIM - 2 or y_of(a.prev_n)
        y = y0 + (y - y0) * age / 0.07
      end
      local lv = 15
      if a.state == "meta" then lv = 7 + math.floor(4 + 4 * math.sin(now * 3 + i)) end
      screen.level(lv)
      screen.rect(x - 1, math.floor(y + 0.5) - 1, 3, 3)
      screen.fill()
    end
  end
  -- the atom the picture follows
  screen.level(6)
  screen.rect(lane_x(focus), 54, 1, 1)
  screen.fill()
end

local PLATE_Y = 57
local function draw_plate()
  local row = {}
  for x = 0, 127 do
    local e = plate[x]
    row[x + 1] = (e > 0.004) and math.min(15, math.floor(15 * (1 - math.exp(-e / 0.9)) + 0.5)) or 0
  end
  if has_poke then
    local mid, edge = {}, {}
    for x = 1, 128 do
      mid[x] = string.char(row[x])
      edge[x] = string.char(math.floor(row[x] * 0.55 + 0.5))
    end
    local m, e = table.concat(mid), table.concat(edge)
    screen.poke(0, PLATE_Y, 128, 7, e .. m .. m .. m .. m .. m .. e)
  else
    for lv = 1, 15 do
      local any = false
      for x = 1, 128 do
        if row[x] == lv then
          any = true
          screen.rect(x - 1, PLATE_Y, 1, 7)
        end
      end
      if any then
        screen.level(lv)
        screen.fill()
      end
    end
  end
  -- the series limits, and where the lines turn to ticks (30 Hz)
  screen.level(3)
  for n = 1, 5 do
    screen.rect(math.floor(plate_x(0.5 / (n * n) / H.HALPHA)), PLATE_Y - 2, 1, 2)
  end
  screen.fill()
  local x30 = math.floor(plate_x(30 / href()))
  screen.level(2)
  screen.rect(x30, PLATE_Y - 1, 1, 1)
  screen.rect(x30 - 2, PLATE_Y - 1, 1, 1)
  screen.fill()
end

local function draw_msg(now)
  if not msg or now > msg_until then return end
  local w = screen.text_extents(msg) + 6
  local x = math.max(0, 127 - w)
  screen.level(0)
  screen.rect(x, 5, w, 10)
  screen.fill()
  screen.level(8)
  screen.rect(x + 0.5, 5.5, w - 1, 9)
  screen.stroke()
  screen.level(15)
  screen.move(x + 3, 12)
  screen.text(msg)
end

function redraw()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  screen.font_face(1)
  screen.font_size(8)
  local now = util.time()
  if not ready then
    screen.level(6)
    screen.move(64, 34)
    screen.text_center("atom")
    screen.update()
    return
  end
  if splashing() then
    Splash.draw(now - splash_t0)
    screen.update()
    return
  end
  draw_orbital(now)
  draw_ladder(now)
  draw_plate()
  if lamp then
    screen.level(10)
    screen.rect(50, 0, 2, 2)
    screen.fill()
  end
  draw_msg(now)
  screen.update()
end

-- ------------------------------------------------------------------------
-- the grid: each row an atom, columns the levels n = 1..15, the last one
-- ionises. The electron is the bright cell; when it falls it streaks down the
-- row. Eight columns: the seventh is level 7 and all those above. Sixteen
-- rows: two to an atom, the lower one plays softer.

local function grid_redraw()
  if not g or not g.device then return end
  local now = util.time()
  local top = nmax()
  local cols, rows = grid_size()
  local h = math.max(1, rows // NA)
  local function led(c, i, l)
    for y = (i - 1) * h + 1, i * h do g:led(c, y, l) end
  end
  g:all(0)
  if splashing() then
    -- the opening: an electron streaking down each row, fading out with it
    local t = now - splash_t0
    local f = util.clamp(Splash.DUR - t, 0, 1)
    for i = 1, NA do
      local head = cols - 2 - (cols - 3) * (((t + i * 0.29) / 1.2) % 1)
      for c = math.max(1, math.floor(head)), cols do
        led(c, i, math.floor(7 * math.exp(-math.max(0, c - head) / 1.5) * f))
      end
    end
    g:refresh()
    return
  end
  for i = 1, NA do
    local a = atoms[i]
    local trail = heat[i]
    for c = 1, cols do
      local l = 0
      if c <= top and c < nion then l = 1 end
      if c == cols then l = 2 end
      local w = trail[(c == cols) and 16 or c]
      if c == cols - 1 then for n = c + 1, 15 do w = math.max(w, trail[n]) end end
      if w > 0.5 then l = math.max(l, math.floor(w + 0.5)) end
      led(c, i, l)
    end
    if a.state == "free" then
      led(cols, i, (math.floor(now * 6) % 2 == 0) and 15 or 8)
    elseif a.state == "ground" then
      led(1, i, 4)
    else
      local c = a.n
      local age = now - (a.t_jump or 0)
      if a.prev_n and a.prev_n < 99 and a.prev_n > a.n and age < 0.12 then
        c = math.floor(a.prev_n - (a.prev_n - a.n) * age / 0.12 + 0.5)
      end
      local lv = 15
      if a.state == "meta" then lv = 8 + math.floor(3.5 + 3.5 * math.sin(now * 3 + i)) end
      led(util.clamp(c, 1, (cols < 16) and cols - 1 or 16), i, lv)
    end
  end
  g:refresh()
end

local function grid_key(x, y, z)
  if z == 1 and skip_splash() then return end
  if z ~= 1 then return end
  local cols, rows = grid_size()
  local h = math.max(1, rows // NA)
  local i = (y - 1) // h + 1
  if i > NA then return end
  local vel = params:get("grid_vel") * (((y - 1) % h == 0) and 1 or 0.5)
  if x == cols then
    fire(i, 16, vel)
  elseif x <= nmax() then
    params:set("k2n", x)
    fire(i, x, vel)
  end
end

-- ------------------------------------------------------------------------
-- MIDI: C4 (60) is n = 1, C#4 n = 2 ... D5 n = 15, D#5 ionises, and so on
-- every sixteen keys; velocity is loudness

local function midi_event(data)
  local m = midi.to_msg(data)
  if params:get("midi_ch") > 1 and m.ch and m.ch ~= params:get("midi_ch") - 1 then return end
  if m.type == "note_on" and m.vel > 0 then
    local n = (m.note - 60) % 16 + 1
    if n == 16 or n <= nmax() then fire(next_free(), n, 0.15 + 0.85 * m.vel / 127) end
  end
end

-- ------------------------------------------------------------------------
-- controls

function enc(n, d)
  if skip_splash() then return end
  if n == 1 then
    params:delta("temp", d)
    say(fmt_num(params:get("temp")) .. " K")
  elseif n == 2 then
    params:delta("field", d)
    local kv = field_kv()
    local s = "F " .. fmt_num(kv) .. " kV/cm"
    if kv <= 0 then s = "no electric field" end
    say(s)
  elseif n == 3 then
    params:delta("bfield", d)
    local b = bfield_t()
    if b <= 0 then say("no magnetic field")
    else say("B " .. fmt_num(b) .. " T " .. fmt_num(zeeman_hz()) .. " Hz") end
  end
end

function key(n, z)
  if n == 1 then
    k1 = z == 1
    return
  end
  if z == 1 and skip_splash() then return end
  if z == 0 then return end
  if n == 2 then
    if k1 then fire(next_free(), 16, 1)
    else fire(next_free(), math.min(params:get("k2n"), nmax()), 1) end
  elseif n == 3 then
    if k1 then
      for x = 0, 127 do plate[x] = 0 end
      say("a fresh plate")
    else
      lamp = not lamp
      say(lamp and "the lamp on" or "the lamp off")
    end
  end
end

-- ------------------------------------------------------------------------
-- params, the clocks, init

local function add_params()
  params:add_separator("atom_gas", "the gas")
  params:add_control("temp", "temperature", controlspec.new(1, 30000, "exp", 0, 300, "K"),
    function(p) return fmt_num(p:get()) .. " K" end)
  params:set_action("temp", function() update_env() end)
  params:add_control("field", "electric field", controlspec.new(0, 1, "lin", 0, 0, "", 0.005),
    function(p) return fmt_num(p:get() ^ 3 * F_MAX * H.F_AU) .. " kV/cm" end)
  params:set_action("field", function() update_env() end)
  params:add_control("bfield", "magnetic field", controlspec.new(0, 1, "lin", 0, 0, "", 0.005),
    function(p) return fmt_num(p:get() ^ 3 * B_MAX) .. " T" end)
  params:set_action("bfield", function() update_env() end)
  params:add_control("trap", "Lyman light caught again", controlspec.new(0, 1, "lin", 0.01, 0.5),
    function(p) return math.floor(p:get() * 100 + 0.5) .. "%" end)
  params:set_action("trap", function() update_env() end)
  params:add_control("doppler", "Doppler shifts, heard x", controlspec.new(1, 1000, "exp", 0, 300))
  params:set_action("doppler", function() update_env() end)

  params:add_separator("atom_play", "the playing")
  params:add_number("nmax", "highest level", 4, H.NTOP, 12)
  params:add_number("k2n", "K2 fires to n", 1, H.NTOP, 3)
  params:add_control("grid_vel", "grid loudness", controlspec.new(0.1, 1, "lin", 0.01, 0.8))
  params:add_control("hpitch", "H alpha pitch", controlspec.new(110, 880, "exp", 0, 440, "Hz"))
  params:add_control("slow", "slow motion: 2p lasts", controlspec.new(0.03, 0.4, "exp", 0, 0.1, "s"))
  params:add_control("ring", "lines ring", controlspec.new(1, 12, "lin", 0.1, 5))
  params:add_control("lamp_lvl", "the lamp", controlspec.new(0, 2, "lin", 0.01, 1))
  params:add_control("space", "space", controlspec.new(0, 1, "lin", 0.01, 0.3))
  params:set_action("space", function(v) engine.space(v) end)
  params:add_control("level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:set_action("level", function(v) engine.level(v) end)

  params:add_separator("atom_midi", "midi")
  params:add_number("midi_in", "midi in", 1, 16, 1)
  params:set_action("midi_in", function(v)
    m_in = midi.connect(v)
    m_in.event = midi_event
  end)
  params:add_option("midi_ch", "channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11",
    "12", "13", "14", "15", "16" }, 1)
end

local function tick()
  local now = util.time()
  local dt = math.min(0.2, now - last_t)
  last_t = now
  frame = frame + 1
  update_env()
  -- a field ionises what is above its edge
  if nion < math.huge then
    for i = 1, NA do
      local a = atoms[i]
      if (a.state == "excited" or a.state == "meta") and a.n >= nion then go_free(i, true) end
    end
    for _, a in ipairs(lamp_atoms) do
      if not a.done and a.n >= nion then a.done = true end
    end
  end
  if #lamp_atoms > 0 then
    local keep = {}
    for _, a in ipairs(lamp_atoms) do if not a.done then keep[#keep + 1] = a end end
    lamp_atoms = keep
  end
  -- the plate fogs slowly (a minute), the trails fast
  local fog = math.exp(-dt / 60)
  for x = 0, 127 do plate[x] = plate[x] * fog end
  local cool = math.exp(-dt / 0.18)
  for i = 1, NA do
    local h = heat[i]
    for c = 1, 16 do h[c] = h[c] * cool end
  end
  grid_redraw()
  -- the opening is drawn every frame, to move smoothly
  if frame % 2 == 0 or splashing() then redraw() end
end

local function ui_loop()
  while true do
    clock.sleep(1 / 30)
    local ok, err = pcall(tick)
    if not ok then print("atom: " .. tostring(err)) end
  end
end

function init()
  H.build()
  C.init(H)
  print(string.format("atom: hydrogen up to n = %d in %.0f ms", H.NTOP, H.build_time * 1000))
  has_poke = type(screen.poke) == "function"
  for i = 1, NA do
    atoms[i] = C.new()
    atoms[i].vel, atoms[i].t_fire = 1, -100
    heat[i] = {}
    for c = 1, 16 do heat[i][c] = 0 end
  end
  for x = 0, 127 do plate[x] = 0 end
  add_params()
  util.make_dir(DATA)
  if util.file_exists(DATA .. "state.pset") then params:read(DATA .. "state.pset") end
  params:bang()
  update_env()
  engine.hump(table.unpack(H.hump))
  m_in = midi.connect(params:get("midi_in"))
  m_in.event = midi_event
  g.key = grid_key
  last_t = util.time()
  -- the opening starts once hydrogen is built, so it plays whole
  splash_t0 = util.time()
  ready = true
  clock.run(dispatcher)
  clock.run(lamp_loop)
  clock.run(ui_loop)
  say("hydrogen", Splash.DUR + 2)
end

function cleanup()
  util.make_dir(DATA)
  params:write(DATA .. "state.pset")
end
