-- hydrogen: the atom's numbers, worked out when the script starts
--
-- States (n, l, m), energies -1/(2 n^2) hartree. The radial functions are
-- the textbook ones (associated Laguerre polynomials). The dipole radial
-- integrals between them are done by Gauss-Laguerre quadrature, which is
-- exact here (the integrand is a polynomial times an exponential); they
-- give the Einstein A coefficients, the lifetimes and the branching
-- ratios. Clebsch-Gordan coefficients carry m through a decay and split a
-- level into its Stark sublevels. Everything in atomic units unless said.

local H = {}

H.NTOP = 15                                   -- the most the grid can ask for
H.ALPHA = 7.2973525693e-3                     -- fine-structure constant
H.T_AU = 2.4188843265857e-17                  -- atomic unit of time, s
H.MU = 1 / (1 + 1 / 1836.15267343)            -- reduced mass, electron masses
H.B_AU = 2.35051756758e5                      -- atomic unit of magnetic field, T
H.F_AU = 5.14220674763e6                      -- atomic unit of electric field, kV/cm
H.KB = 3.166811563e-6                         -- Boltzmann, hartree per kelvin
H.LAMB = 2 * math.pi * 1057.8e6 * H.T_AU      -- 2s-2p Lamb shift, hartree
H.DOPPLER = math.sqrt(8.617333262e-5 / 938.783e6)  -- sigma(v)/c per sqrt(kelvin)
H.LETTER = { [0] = "s", "p", "d", "f", "g", "h", "i", "k", "l", "m", "n", "o", "q", "r", "t" }

function H.E(n) return -0.5 / (n * n) end
H.HALPHA = H.E(3) - H.E(2)                    -- the reference line, 5/72 hartree

local fact = { [0] = 1.0 }   -- floats: 21! would wrap as a Lua 5.3 integer
for i = 1, 80 do fact[i] = fact[i - 1] * i end
local function fh(x) return fact[math.floor(x + 0.5)] end

-- ------------------------------------------------------------------------
-- radial functions

-- generalised Laguerre polynomial L_k^(a)(x), by its three-term recurrence
local function laguerre(k, a, x)
  if k == 0 then return 1 end
  local p0, p1 = 1, 1 + a - x
  for j = 1, k - 1 do
    p0, p1 = p1, ((2 * j + 1 + a - x) * p1 - (j + a) * p0) / (j + 1)
  end
  return p1
end

local NORM = {}
for n = 1, H.NTOP do
  NORM[n] = {}
  for l = 0, n - 1 do
    NORM[n][l] = math.sqrt((2 / n) ^ 3 * fact[n - l - 1] / (2 * n * fact[n + l]))
  end
end

-- R_nl(r) without its exponential e^(-r/n): a polynomial in r
local function rpoly(n, l, r)
  local rho = 2 * r / n
  return NORM[n][l] * rho ^ l * laguerre(n - l - 1, 2 * l + 1, rho)
end

function H.R(n, l, r) return rpoly(n, l, r) * math.exp(-r / n) end

-- Gauss-Laguerre nodes and weights (weight e^-x), Newton on L_K from the
-- usual first guesses. K = 24 is exact for polynomials up to degree 47; a
-- radial integral between levels up to 15 needs at most 31.
local GX, GW = {}, {}
local function gauss_laguerre(K)
  local z = 0
  for i = 1, K do
    if i == 1 then z = 3 / (1 + 2.4 * K)
    elseif i == 2 then z = z + 15 / (1 + 2.5 * K)
    else
      local ai = i - 2
      z = z + ((1 + 2.55 * ai) / (1.9 * ai)) * (z - GX[i - 2])
    end
    local p1, p2, pp
    for _ = 1, 200 do
      p1, p2 = 1, 0
      for j = 1, K do
        local p3 = p2
        p2 = p1
        p1 = ((2 * j - 1 - z) * p2 - (j - 1) * p3) / j
      end
      pp = K * (p1 - p2) / z
      local z1 = z
      z = z1 - p1 / pp
      if math.abs(z - z1) <= 1e-13 * math.max(1, z) then break end
    end
    GX[i] = z
    GW[i] = -1 / (pp * K * p2)
  end
end
H.GX, H.GW = GX, GW

-- integral of R(n1,l1) R(n2,l2) r^pw dr from 0 to infinity: with
-- a = 1/n1 + 1/n2 and x = a r it is the integral of e^-x times a polynomial
function H.radial(n1, l1, n2, l2, pw)
  local a = 1 / n1 + 1 / n2
  local s = 0
  for i = 1, #GX do
    local r = GX[i] / a
    s = s + GW[i] * rpoly(n1, l1, r) * rpoly(n2, l2, r) * r ^ pw
  end
  return s / a
end

-- ------------------------------------------------------------------------
-- decays

-- A(nl -> n'l') = 4/3 alpha^3 w^3 max(l,l')/(2l+1) |<n'l'|r|nl>|^2, in
-- atomic units; times the reduced mass (w scales as mu, r as 1/mu)
function H.einstein(n, l, n2, l2)
  local I = H.radial(n, l, n2, l2, 3)
  local w = H.E(n) - H.E(n2)
  return 4 / 3 * H.ALPHA ^ 3 * w ^ 3 * math.max(l, l2) / (2 * l + 1) * I * I * H.MU / H.T_AU
end

-- the two-photon decay of 2s: Nussbaumer & Schmutz's fit of the photon
-- spectrum, y the share of the 2s-1s energy one photon takes. Each decay
-- gives two photons, so A(2s) is half its integral.
function H.two_photon(y)
  local w = y * (1 - y)
  local f = (4 * w) ^ 0.8
  return 202.0 * (w * (1 - f) + 0.88 * w ^ 1.53 * f)
end

H.built = false

function H.build()
  local t0 = os.clock()
  gauss_laguerre(24)
  H.chan, H.Atot = {}, {}
  for n = 1, H.NTOP do
    H.chan[n], H.Atot[n] = {}, {}
    for l = 0, n - 1 do
      local list, tot = {}, 0
      for n2 = 1, n - 1 do
        for l2 = l - 1, l + 1, 2 do
          if l2 >= 0 and l2 < n2 then
            local A = H.einstein(n, l, n2, l2)
            list[#list + 1] = { n = n2, l = l2, A = A }
            tot = tot + A
          end
        end
      end
      H.chan[n][l] = list
      H.Atot[n][l] = tot
    end
  end
  -- 2s: no one-photon decay; the two-photon rate, and the photon spectrum
  -- as an inverse distribution the engine draws its pairs from
  local N, cum = 400, { [0] = 0 }
  for i = 1, N do
    local y0, y1 = (i - 1) / N, i / N
    cum[i] = cum[i - 1] + (H.two_photon(y0) + 4 * H.two_photon((y0 + y1) / 2) + H.two_photon(y1)) / (6 * N)
  end
  H.A2S = cum[N] / 2
  H.hump = {}
  local j = 0
  for k = 0, 16 do
    local u = k / 16 * cum[N]
    while j < N and cum[j + 1] < u do j = j + 1 end
    if k == 0 then H.hump[1] = 0
    elseif k == 16 then H.hump[17] = 1
    else
      local c0, c1 = cum[j], cum[math.min(N, j + 1)]
      H.hump[k + 1] = (j + (c1 > c0 and (u - c0) / (c1 - c0) or 0)) / N
    end
  end
  -- oscillator strengths from 1s, for the lamp's excitation
  H.f1s = {}
  for n = 2, H.NTOP do
    local I = H.radial(1, 0, n, 1, 3)
    H.f1s[n] = 2 / 3 * (H.E(n) - H.E(1)) * I * I
  end
  H.built = true
  H.build_time = os.clock() - t0
end

-- total decay rate of a state (s^-1); the 2s's includes its quench in a
-- field F (atomic units): Stark mixing with 2p across the Lamb shift
function H.quench(F)
  if F <= 0 then return 0 end
  local V = math.sqrt(3) * F
  local d = H.LAMB
  return 0.5 * H.Atot[2][1] * (1 - d / math.sqrt(d * d + 4 * V * V))
end

function H.rate(n, l, F)
  if n == 1 then return 0 end
  if n == 2 and l == 0 then return H.A2S + H.quench(F or 0) end
  return H.Atot[n][l]
end

function H.tau(n, l, F)
  local r = H.rate(n, l, F)
  return r > 0 and 1 / r or math.huge
end

-- the field that ionises level n (saddle point of the Coulomb + field
-- potential at the level's energy), and the lowest level a field F ionises
function H.F_ion(n) return 1 / (16 * n ^ 4) end
function H.n_ion(F)
  if F <= 0 then return math.huge end
  return math.floor((1 / (16 * F)) ^ 0.25) + 1
end

-- ------------------------------------------------------------------------
-- angular momentum

-- Clebsch-Gordan <j1 m1 j2 m2 | J M>, Racah's formula (half-integers too)
function H.cg(j1, m1, j2, m2, J, M)
  local e = 1e-9
  if math.abs(m1 + m2 - M) > e then return 0 end
  if math.abs(m1) > j1 + e or math.abs(m2) > j2 + e or math.abs(M) > J + e then return 0 end
  if J < math.abs(j1 - j2) - e or J > j1 + j2 + e then return 0 end
  local pre = math.sqrt((2 * J + 1) * fh(J + j1 - j2) * fh(J - j1 + j2) * fh(j1 + j2 - J) / fh(j1 + j2 + J + 1))
    * math.sqrt(fh(J + M) * fh(J - M)) * math.sqrt(fh(j1 - m1) * fh(j1 + m1)) * math.sqrt(fh(j2 - m2) * fh(j2 + m2))
  local s, k = 0, 0
  while true do
    local a, b, c = j1 + j2 - J - k, j1 - m1 - k, j2 + m2 - k
    if a < -0.5 or b < -0.5 or c < -0.5 then break end
    local d, f = J - j2 + m1 + k, J - j1 - m2 + k
    if d > -0.5 and f > -0.5 then
      s = s + ((k % 2 == 0) and 1 or -1) / (fh(k) * fh(a) * fh(b) * fh(c) * fh(d) * fh(f))
    end
    k = k + 1
  end
  return pre * s
end

-- a dipole decay from (l, m) to l2: the chance it lands in m + q, q = -1..1
local MB = {}
function H.mbranch(l, l2, m)
  local key = (l * 64 + l2) * 64 + m + 32
  local t = MB[key]
  if t then return t end
  t = {}
  for q = -1, 1 do
    local c = H.cg(l, m, 1, q, l2, m + q)
    t[q] = c * c * (2 * l + 1) / (2 * l2 + 1)
  end
  MB[key] = t
  return t
end

-- the weight of each Stark (parabolic) sublevel k = n1 - n2 in the state
-- (n, l, m): |<n k m | n l m>|^2 = <j (m+k)/2 j (m-k)/2 | l m>^2, j = (n-1)/2
local SK = {}
function H.stark(n, l, m)
  local key = (n * 32 + l) * 64 + m + 32
  local t = SK[key]
  if t then return t end
  t = {}
  local j = (n - 1) / 2
  local kmax = n - math.abs(m) - 1
  for k = -kmax, kmax, 2 do
    local c = H.cg(j, (m + k) / 2, j, (m - k) / 2, l, m)
    if c * c > 1e-12 then t[#t + 1] = { k, c * c } end
  end
  SK[key] = t
  return t
end

-- ------------------------------------------------------------------------
-- orbitals: |psi_nlm|^2 in the xz plane (z up, the fields' axis), as grey
-- levels 0..15, S x S pixels, each its own size (the frame holds it whole)

local function legendre(l, m, x)
  local pmm = 1
  if m > 0 then
    local s = math.sqrt(math.max(0, (1 - x) * (1 + x)))
    local f = 1
    for _ = 1, m do
      pmm = pmm * f * s
      f = f + 2
    end
  end
  if l == m then return pmm end
  local p1 = x * (2 * m + 1) * pmm
  if l == m + 1 then return p1 end
  local p0 = pmm
  for ll = m + 2, l do
    p0, p1 = p1, (x * (2 * ll - 1) * p1 - (ll + m - 1) * p0) / (ll - m)
  end
  return p1
end

-- half the frame, in bohr: an s state reaches out to about 2 n^2, a
-- circular one (l = n - 1) to about n^2 + 2 n^1.5
function H.extent(n, l)
  return n * n * (2 - 0.9 * l / n) + 3 * n + 1.5
end

-- tone: a power law on the density, referred to a high quantile rather
-- than the peak (an s state's spike at the nucleus would leave the rest dark)
local function tone(q, count, gamma, quant)
  local sorted = {}
  for i = 0, count - 1 do sorted[#sorted + 1] = q[i] end
  table.sort(sorted)
  local ref = sorted[math.max(1, math.floor(#sorted * quant))]
  if ref <= 0 then ref = sorted[#sorted] end
  if ref <= 0 then ref = 1 end
  local out = {}
  for i = 0, count - 1 do
    local v = math.min(1, q[i] / ref)
    out[i] = math.floor(15 * v ^ gamma + 0.5)
  end
  return out
end

function H.orbital(n, l, m, S)
  local half = S // 2
  local L = H.extent(n, l)
  local am = math.abs(m)
  local q = {}
  for j = 0, half - 1 do
    for i = 0, half - 1 do
      local acc = 0
      for sj = 0, 2 do
        for si = 0, 2 do
          local x = (i + (si + 0.5) / 3) / half * L
          local z = (j + (sj + 0.5) / 3) / half * L
          local r = math.sqrt(x * x + z * z)
          local R = H.R(n, l, r)
          local P = legendre(l, am, z / r)
          acc = acc + R * R * P * P
        end
      end
      q[j * half + i] = acc
    end
  end
  local lv = tone(q, half * half, 0.42, 0.985)
  local img = {}
  for py = 0, S - 1 do
    local j = (py < half) and (half - 1 - py) or (py - half)
    for px = 0, S - 1 do
      local i = (px < half) and (half - 1 - px) or (px - half)
      img[py * S + px + 1] = lv[j * half + i]
    end
  end
  return img, L
end

-- a free electron: an outgoing wave from the ion, frame f of FR
function H.free_wave(S, f, FR)
  local img = {}
  local c = (S - 1) / 2
  for py = 0, S - 1 do
    for px = 0, S - 1 do
      local dx, dz = px - c, py - c
      local r = math.sqrt(dx * dx + dz * dz)
      local ph = r * 0.75 - 2 * math.pi * f / FR
      local v = (0.5 + 0.5 * math.cos(ph)) ^ 2 * math.exp(-r / 26) * (1 - math.exp(-r / 2.5))
      img[py * S + px + 1] = math.floor(13 * v + 0.5)
    end
  end
  return img
end

-- ------------------------------------------------------------------------
-- naming lines: series by the lower level, Greek letter by the jump

H.SERIES = { "Ly", "H", "Pa", "Br", "Pf", "Hu" }
H.SERIES_FULL = { "Lyman", "Balmer", "Paschen", "Brackett", "Pfund", "Humphreys" }

function H.state_name(n, l) return math.floor(n) .. (H.LETTER[l] or "?") end

return H
