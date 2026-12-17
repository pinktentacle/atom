# atom

![the opening](screenshots/opening.png)

Eight hydrogen atoms on the grid. Press a key and a photon lifts an
atom's electron from the ground state to a higher level; then it comes
back down the real levels of hydrogen, one jump at a time, and every jump
is a note at the frequency of its spectral line, moved down into hearing
with H alpha (the red line of hydrogen) at 440 Hz. Lyman alpha then sounds
5.4 times higher, Paschen alpha 0.35 times; the Balmer series plays H
alpha, then 1.35, 1.512, exactly 8/5, and crowds up towards 9/5. Which way
the electron goes and how long it stays on each level is hydrogen's own
business: the branching ratios and lifetimes are worked out when the
script starts, from the atom's wavefunctions. Turn on an electric field
and the lines split and the high levels are torn off; a magnetic field
and every line becomes a triplet that beats, then a chord; heat the gas
and the atoms' motion detunes them. Or light the lamp: a hydrogen tube,
its sustained chord, as a spectroscope would show it.

The screen draws the same physics: the orbital of the atom you last heard
(its probability density, from the same wavefunctions), the ladder of
levels with the eight electrons falling down it, and a spectrograph plate
on which every line emitted leaves its mark.

## Install

- **norns-js**: open the scripts store (the bag button, top right), find it on the *made for
  norns-js* shelf, press **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/atom`,
  then SYSTEM > RESTART once so its engine is loaded.

## Play

| | |
|---|---|
| grid | each row is an atom; column n fires the photon that takes it from 1s to np |
| grid, column 1 | two photons at once take it from 1s to the metastable 2s |
| grid, last column | a photon above the limit: the electron is set free |
| K2 | a photon for the next atom at rest (to the level last chosen) |
| K1 + K2 | ionise the next atom |
| K3 | the lamp, on or off |
| K1 + K3 | a fresh plate |
| E1 | the gas's temperature |
| E2 | the electric field |
| E3 | the magnetic field |

Nothing sounds until you play. A press on an atom that is still falling
starts it again from the new level.

**MIDI**: C4 is n = 1 (the two-photon key), C#4 n = 2 and so on up to D5,
n = 15; D#5 ionises; the pattern repeats every sixteen keys. Each note
goes to the next atom at rest; velocity is loudness.

**The grid** shows each atom's electron as the bright cell on its row, at
its level; when it falls it streaks left down the row and leaves a fading
trail. Column 1 glows faintly for an atom at rest, the last column blinks
while its electron is free; levels a field has ionised go dark. On a 64 the
columns are the levels 1 to 7 and the limit: an electron higher than 7 shows
on the seventh, and MIDI or K2 still reach those levels. On a 256 each atom
has two rows, and the lower one plays it softer.

**The screen.** On the left the orbital, |psi|^2 for the state (n, l, m)
the atom is in, cut through the fields' axis (vertical); its size in bohr
radii at the bottom, the state and its true lifetime under it, and the
name of the line just emitted at the top (H alpha, Ly beta, H8, H11
alpha...). On the right the levels, from n = 1 at the bottom up to the
ionisation limit (heights follow the binding energy to the power 0.35, so
the high levels, which crowd together towards the limit, can still be
told apart), each atom's electron in its own lane, the jumps as arrows.
On the left of the ladder the Zeeman splitting of each level, on the right
a little Stark map: each level against the field from none to the knob's,
fanning out, and ending where the field tears it off, on the dotted
saddle-point curve. At the bottom the plate: frequency on a log scale,
from the lines between high levels at the left to the Lyman lines and the
Lyman limit at the right, the series limits marked above it; it fogs over
in about a minute.

Here eight electrons are falling at once. The orbital on the left is the 2s state, which waits 122 ms before it jumps.

![eight electrons coming down the levels of hydrogen; the orbital is the metastable 2s, which waits 122 ms for its two photons](screenshots/cascade.png)

## How it plays

**The atom.** States (n, l, m) up to n = 15 (the grid's keys go up to
the *highest level* parameter, 12 at first), energies -1/2n² hartree.
The radial wavefunctions are the textbook ones, built on Laguerre
polynomials; the dipole matrix elements between them are integrated by
Gauss-Laguerre quadrature, which is exact for them, and give the Einstein
A coefficients of every allowed jump (l changing by one), so every
lifetime and every branching ratio. Against NIST:

| | here | NIST |
|---|---|---|
| A(2p → 1s) | 6.2649e8 /s | 6.2649e8 |
| A(3p → 1s) | 1.6725e8 | 1.6725e8 |
| A(3p → 2s) | 2.2448e7 | 2.2448e7 |
| A(3s → 2p) | 6.3136e6 | 6.3143e6 |
| A(3d → 2p) | 6.4651e7 | 6.4651e7 |
| lifetime of 2p | 1.596 ns | 1.596 ns |

**Time.** Real lifetimes run from 1.6 ns (2p) to tens of microseconds
(the round orbits of high levels), so the time the electron spends on a
level is drawn as the atom draws it (an exponential, with the state's
true lifetime) and then mapped into music: t0 (t / 1.6 ns)^0.343, with t0
= 0.1 s (*slow motion*). A 2p jump takes about a tenth of a second, 3s
half a second, a 10 microsecond Rydberg state two seconds. A note rings
as long as its line's natural width says, through the same map (*lines
ring*): Lyman alpha is a short ping, lines between long-lived levels hang
in the air.

**2s** cannot go down by one photon. It goes by two, at 8.2 per second
(Nussbaumer and Schmutz's fit of the two-photon spectrum), which here is
a fermata of about five seconds (past 10 microseconds the time map
flattens to the power 0.1, or it would be minutes), ending in the
two-photon continuum: a cloud of grain pairs, each pair two tones whose
frequencies add up to Lyman alpha's, shared out along the broad hump the
spectrum has. An electric field mixes 2s with 2p across the Lamb shift
and quenches it: a stray volt per centimetre brings its life down to
0.4 ms, a hundred volts to 41 ns, and it gives Lyman alpha at once instead.

**Lyman light caught again.** From n = 3 and up most atoms jump straight
back to 1s, a Lyman line, so a single press is often a single high note.
In a gas, Lyman photons are absorbed again by the other atoms in 1s and
the electron ends up taking another way down; *Lyman light caught again*
is that chance (50% at first). At 0% each atom is alone in a vacuum; at
100% (what astronomers call case B) every cascade goes through the
Balmer lines and most end on the 2s fermata.

**A magnetic field** (E3, up to 4000 T, a magnetic white dwarf's) shifts
each sublevel by m Bohr magnetons times B (the normal Zeeman effect: the
electron's spin and the fine structure are left out). The populations of
the m sublevels go through every jump with the dipole's angular factors
(Clebsch-Gordan coefficients); the light that lifts the atom comes in
across the field, unpolarised, which puts a quarter in m = -1, half in
m = 0, a quarter in m = +1. Each line then sounds its three components,
dm = -1, 0, +1, weighted by those populations, separated by the same
number of hertz for every line (the frequency map is linear in energy):
at a few tens of tesla a slow beating, at a thousand tesla a cluster, at
4000 T 54 Hz apart. At such fields the real atom would also feel the
quadratic Zeeman effect, which is not here.

**An electric field** (E2, up to 550 kV/cm) splits each level n into its
Stark sublevels, shifted by 3/2 n k F (k from -(n-1) to n-1), so the high
lines split most. The state the atom is in is spread over those
sublevels (its weights are Clebsch-Gordan coefficients again), and the
line sounds its strongest six components. A field tears off every level
above the saddle point of the Coulomb potential tilted by the field, at
F = 1/16n⁴: the top of the ladder disappears as you turn the knob, down
to n = 5 at the end. A freed electron is caught again a little later,
below the edge. The branching ratios stay those of the field-free atom,
a simplification. Between high levels the fans of neighbouring levels
overlap and a line can split by more than its own frequency: what falls
under 20 Hz is left out.

**Temperature** (E1, 1 K to 30000 K): every atom moves, along the line
of sight, at a speed drawn from Maxwell's distribution, and all its lines
are shifted by v/c. A cold gas is pure, a hot one beats. The true shift
is five parts in a million at room temperature, far too small to hear,
so it is heard 300 times wider (*Doppler shifts, heard*; at x1 it is the
truth).

**Below hearing.** The lines between neighbouring high levels fall under
30 Hz (7 → 6 is 23 Hz, 12 → 11 four); these are the radio recombination
lines astronomers observe in nebulae, and they are named the radio way
(H11 alpha is 12 → 11). They are played as ticks, one per period of the
line, and sit at the far left of the plate.

**Ionisation and recombination.** A photon above the limit (column 16)
sets the electron free. A while later an electron of the gas is caught:
into level n with Kramers' cross-section, so a cold gas catches into high
levels nearly as readily as into low ones and a hot gas mostly into the
lowest (the l it lands in favours small values, as slow electrons do).
The capture sounds the recombination continuum: noise starting at that
level's series limit and falling away above it over kT, a narrow edge in
a cold gas, a wide band in a hot one. Then the electron cascades down
from where it was caught, often through high orbits and their slow,
low lines.

**The lamp** is a discharge tube. Electrons in it keep exciting atoms
from 1s, to np in proportion to the oscillator strength over the energy
(Bethe's law; the strengths come from the same integrals), to ns and nd
less. The tube is thick to the Lyman lines (case B), and its glass stops
the ultraviolet, Lyman alpha and the two-photon light; what comes out is
the chord a spectroscope shows: H alpha about 60% of the lines, H beta
14%, Paschen alpha 6%, H gamma 5%, and the rest, each photon from its own
atom with its own Doppler shift, and a faint recombination continuum.

Here the lamp is lit with an electric and a magnetic field on, and the word lamp stands where a line's name would be. Every level of the ladder is split: the Zeeman steps are on its left, the Stark map on its right. The orbital is 3p, m = -1.

![the lamp lit in an electric and a magnetic field: every level splits, the Zeeman steps on the left of the ladder, the Stark map on the right; the orbital is 3p, m = -1](screenshots/lamp.png)

## Parameters

- **the gas**: temperature, electric field, magnetic field, Lyman light
  caught again, Doppler shifts heard (x)
- **the playing**: highest level, the level K2 fires to, grid loudness,
  H alpha's pitch, slow motion (how long 2p lasts), how long lines ring,
  the lamp's level, space, level
- **midi**: device, channel

The settings are kept in `data/atom/`; the lamp always starts off.

## Licence

MIT. The engine and the physics are this script's own.
