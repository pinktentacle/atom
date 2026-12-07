-- cascade: an electron going down hydrogen's levels, one photon at a time
--
-- An atom is (n, l) and its populations over m. From a state the next
-- photon's line is drawn by branching ratio (the Einstein A's), and the
-- time it takes by the state's true lifetime. The m populations go through
-- each decay with the dipole's angular factors, and they say how much of
-- the light is in each Zeeman component (dm = -1, 0, +1). In an electric
-- field each level splits into its Stark sublevels k, and the state's
-- weight on each (a projection) says how much of the line lands on each.

local C = {}
local H

function C.init(h)
  H = h
  C.TAU2P = H.tau(2, 1)
end

-- the world the atoms are in; the script keeps it up to date
C.env = {
  F = 0,        -- electric field, atomic units
  zb = 0,       -- mu_B B, hartree per unit of m (the normal Zeeman effect)
  T = 300,      -- temperature, K
  zoom = 300,   -- how many times the Doppler shifts are widened to be heard
  trap = 0.5,   -- the chance a Lyman photon is caught again by the gas
}

local function gauss()
  local u = math.max(1e-12, math.random())
  return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * math.random())
end

function C.new()
  return { n = 1, l = 0, pm = { [0] = 1 }, state = "ground", dop = 1, gen = 0 }
end

-- the atom's velocity along the line of sight, from Maxwell's
-- distribution at the gas's temperature: the factor its lines shift by
function C.doppler(env)
  return 1 + gauss() * H.DOPPLER * math.sqrt(env.T) * env.zoom
end

function C.set(a, n, l, pm)
  a.n, a.l, a.pm = n, l, pm
  if n == 1 then a.state = "ground"
  elseif n == 2 and l == 0 then a.state = "meta"
  else a.state = "excited" end
end

-- unpolarised light coming in across the fields' axis: half pi, half sigma
function C.pm_photon() return { [-1] = 0.25, [0] = 0.5, [1] = 0.25 } end

function C.pm_iso(l)
  local t = {}
  for m = -l, l do t[m] = 1 / (2 * l + 1) end
  return t
end

-- the |m| that carries most of the population (for the picture)
function C.main_m(a)
  local best, bw = 0, -1
  for m = 0, a.l do
    local w = (a.pm[m] or 0) + (m > 0 and (a.pm[-m] or 0) or 0)
    if w > bw + 1e-9 then best, bw = m, w end
  end
  return best
end

-- ------------------------------------------------------------------------
-- the channels a state decays by, with their rates as the gas lets them:
-- a Lyman photon from n >= 3 is caught again by the atoms in 1s with the
-- chance trap, which takes the atom back to the same state, so that line
-- is thinned by (1 - trap) and the other branches win (at trap = 1 this is
-- Baker & Menzel's case B). Lyman alpha has nowhere else to go.

local function eff(c, n, trap)
  if c.n == 1 and n >= 3 then return c.A * (1 - trap) end
  return c.A
end

function C.rate(n, l, env, trap)
  if n == 1 then return 0 end
  if n == 2 and l == 0 then return H.A2S + H.quench(env.F) end
  if trap <= 0 or n < 3 then return H.Atot[n][l] end
  local s = 0
  for _, c in ipairs(H.chan[n][l]) do s = s + eff(c, n, trap) end
  return s
end

-- how long until the next photon, in the atom's own time (s); nil in 1s
function C.dwell(a, env, trap)
  local r = C.rate(a.n, a.l, env, trap)
  if r <= 0 then return nil end
  return -math.log(math.max(1e-12, math.random())) / r
end

-- ------------------------------------------------------------------------
-- a line's components: shifts from the Zeeman and Stark effects, in units
-- of H alpha's energy, merged when closer than RES (0.13 Hz at 440 Hz)

local RES = 3e-4

local function stark_mix(n, l, pm)
  local w = {}
  for m, p in pairs(pm) do
    if p > 1e-9 then
      for _, kw in ipairs(H.stark(n, l, m)) do
        w[kw[1]] = (w[kw[1]] or 0) + p * kw[2]
      end
    end
  end
  local list = {}
  for k, x in pairs(w) do list[#list + 1] = { k, x } end
  return list
end

local ONE = { { 0, 1 } }

local function components(n, l, pm, n2, l2, pm2, wz, env)
  local F, zb = env.F, env.zb
  local up = F > 0 and stark_mix(n, l, pm) or ONE
  local lo = F > 0 and stark_mix(n2, l2, pm2) or ONE
  local bins = {}
  for dm = -1, 1 do
    local wd = wz[dm] or 0
    if wd > 1e-9 then
      for _, ku in ipairs(up) do
        for _, kl in ipairs(lo) do
          local w = wd * ku[2] * kl[2]
          if w > 1e-7 then
            local d = (dm * zb + 1.5 * F * (n * ku[1] - n2 * kl[1])) / H.HALPHA
            local key = math.floor(d / RES + 0.5)
            local b = bins[key]
            if b then
              b[1] = b[1] + d * w
              b[2] = b[2] + w
            else
              bins[key] = { d * w, w }
            end
          end
        end
      end
    end
  end
  local list = {}
  for _, b in pairs(bins) do list[#list + 1] = { b[1] / b[2], b[2] } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  while #list > 6 do table.remove(list) end
  local s = 0
  for _, c in ipairs(list) do s = s + c[2] end
  for _, c in ipairs(list) do c[2] = c[2] / s end
  return list
end

-- a line from (n, l, pm) to (n2, l2, pm2): its ratio to H alpha, its
-- components, and its coherence time 1/(Gamma_upper + Gamma_lower), the
-- time its natural width corresponds to
local function line_event(n, l, pm, n2, l2, pm2, wz, env)
  local up = H.rate(n, l, env.F)
  local lo = H.rate(n2, l2, env.F)
  return {
    kind = "line", n1 = n, l1 = l, n2 = n2, l2 = l2,
    r0 = (H.E(n) - H.E(n2)) / H.HALPHA,
    comps = components(n, l, pm, n2, l2, pm2, wz, env),
    tau_c = 1 / (up + lo),
  }
end

-- the jump itself: returns the event and moves the atom. In the lamp
-- (lamp = true) Lyman alpha never leaves the tube's glass and collisions
-- mix 2s with 2p: those jumps come back as "lost".
function C.jump(a, env, trap, lamp)
  local n, l = a.n, a.l
  if n == 1 then return nil end
  if n == 2 and l == 0 then
    local A2, Q = H.A2S, H.quench(env.F)
    if lamp then
      C.set(a, 1, 0, { [0] = 1 })
      return { kind = "lost", n1 = 2, l1 = 0, n2 = 1, l2 = 0 }
    end
    if math.random() * (A2 + Q) >= Q then
      C.set(a, 1, 0, { [0] = 1 })
      return { kind = "pair", n1 = 2, l1 = 0, n2 = 1, l2 = 0 }
    end
    -- quenched: the field has mixed it with 2p0, which gives Lyman alpha
    -- (pi light, m stays 0)
    local ev = line_event(2, 0, a.pm, 1, 0, { [0] = 1 }, { [0] = 1 }, env)
    ev.quench = true
    C.set(a, 1, 0, { [0] = 1 })
    return ev
  end
  local list = H.chan[n][l]
  local tot = 0
  for _, c in ipairs(list) do tot = tot + eff(c, n, trap) end
  local u = math.random() * tot
  local ch = list[#list]
  for _, c in ipairs(list) do
    u = u - eff(c, n, trap)
    if u <= 0 then ch = c break end
  end
  -- m through the decay: the new populations, and the light in each
  -- Zeeman component (dm = m_upper - m_lower = -q)
  local pm2, wz = {}, { [-1] = 0, [0] = 0, [1] = 0 }
  for m2 = -ch.l, ch.l do pm2[m2] = 0 end
  for m, p in pairs(a.pm) do
    if p > 1e-12 then
      local br = H.mbranch(l, ch.l, m)
      for q = -1, 1 do
        local w = p * br[q]
        if w > 0 then
          pm2[m + q] = pm2[m + q] + w
          wz[-q] = wz[-q] + w
        end
      end
    end
  end
  local ev = line_event(n, l, a.pm, ch.n, ch.l, pm2, wz, env)
  ev.A = ch.A
  if lamp and ch.n == 1 then ev.kind = "lost" end
  C.set(a, ch.n, ch.l, pm2)
  return ev
end

-- ------------------------------------------------------------------------
-- recombination: a free electron of the gas, of energy E about 3/2 kT, is
-- caught into level n with Kramers' cross-section, 1 / (n^3 E (E + 1/2n^2)):
-- a cold gas catches into high levels as readily as low, a hot one mostly
-- into the lowest. The l it lands in is weighted (2l+1) e^(-l/2): slow
-- electrons are caught with little angular momentum.
function C.capture(env, nmax, nion)
  local E = 1.5 * H.KB * env.T
  local top = math.min(nmax, nion - 1)
  local w, tot = {}, 0
  for n = 1, top do
    w[n] = 1 / (n ^ 3 * (E + 0.5 / (n * n)))
    tot = tot + w[n]
  end
  local u = math.random() * tot
  local n = top
  for k = 1, top do
    u = u - w[k]
    if u <= 0 then n = k break end
  end
  local wl, tl = {}, 0
  for l = 0, n - 1 do
    wl[l] = (2 * l + 1) * math.exp(-l / 2)
    tl = tl + wl[l]
  end
  u = math.random() * tl
  local l = n - 1
  for k = 0, n - 1 do
    u = u - wl[k]
    if u <= 0 then l = k break end
  end
  return n, l
end

-- the free electron's energy (hartree): Maxwell's distribution at T
function C.electron_energy(env)
  local s = 0
  for _ = 1, 3 do
    local x = gauss()
    s = s + x * x
  end
  return 0.5 * s * H.KB * env.T
end

-- the lamp: electrons of the discharge hit atoms in 1s. To np in
-- proportion to the oscillator strength over the energy (Bethe's law for
-- fast electrons); to ns and nd at a quarter and a sixth of that, the
-- optically forbidden excitations being weaker. Most of them go to n = 2,
-- whose only light is Lyman alpha (and the two-photon continuum), which
-- the tube's glass stops: those atoms are not simulated, the pick starts
-- at n = 3.
function C.lamp_pick(nmax, nion)
  local top = math.min(nmax, nion - 1)
  if top < 3 then return nil end
  local list, tot = {}, 0
  for n = 3, top do
    local wp = H.f1s[n] / (H.E(n) - H.E(1))
    list[#list + 1] = { n, 1, wp }
    list[#list + 1] = { n, 0, wp / 4 }
    list[#list + 1] = { n, 2, wp / 6 }
    tot = tot + wp * (1 + 1 / 4 + 1 / 6)
  end
  local u = math.random() * tot
  for _, e in ipairs(list) do
    u = u - e[3]
    if u <= 0 then return e[1], e[2] end
  end
  return list[#list][1], list[#list][2]
end

-- ------------------------------------------------------------------------
-- the atom's time to the music's: t0 (t / tau_2p)^0.343 up to 10 us, so a
-- 2p jump takes about t0 and a 10 us Rydberg state lingers 20 t0; past
-- that much gentler, (t / 10 us)^0.1, so the metastable 2s (0.12 s) is a
-- fermata of about 50 t0 and not of minutes. Monotonic all the way.
C.TC, C.P1, C.P2 = 1e-5, 0.343, 0.1

function C.music(t, t0)
  if t <= C.TC then return t0 * (t / C.TAU2P) ^ C.P1 end
  return t0 * (C.TC / C.TAU2P) ^ C.P1 * (t / C.TC) ^ C.P2
end

return C
