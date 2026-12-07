// Engine_Atom -- the light of hydrogen atoms, as sound.
//
// Every photon the script decides on is a voice: a line is a pure tone at
// its spectral line's frequency (transposed so H alpha sits where the
// script says), glassy at the attack, ringing as long as the line's own
// natural width allows. When a field splits the line, the voice sounds its
// components together (up to six: the Zeeman triplet, the Stark
// components), each at its own frequency and weight, so they beat or make
// a chord. A line too low to be heard as a tone (between high levels,
// under 30 Hz) is played as ticks at its own frequency.
//
// The metastable 2s ends in two photons whose energies add up to Lyman
// alpha's, shared out along a broad hump: a cloud of grain pairs, each
// pair at y f and (1 - y) f. Recombination of a free electron is a band of
// noise above a series limit, falling away with the electrons' kT.
//
// The script sends every event at its moment from its own clock: nothing
// here waits or schedules.
//
//   line(f1..f6, a1..a6, amp, ring, pan, att)   a photon: components and
//                                               their weights, the 60 dB ring
//   tick(rate, amp, ring, pan, pitch)            a line under 30 Hz
//   pair(flya, amp, dur, pan)                    two-photon continuum of 2s
//   recomb(edge, width, amp, dur, pan)           recombination continuum
//   hump(y1..y17)     the two-photon spectrum as an inverse distribution
//   space(x), level(x)

Engine_Atom : CroneEngine {
	var grp, bus, master, hump;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	*defs {
		var d = List.new;

		// a photon, one component: a sine with a faint glassy partial that
		// fades fast, an exponential ring (a Lorentzian line)
		d.add(SynthDef(\at_line1, {
			var freq = \freq.kr(440).clip(10, 16000), amp = \amp.kr(0.1), ring = \ring.kr(1).max(0.05);
			var att = \att.kr(0.003).max(0.001);
			var env = EnvGen.ar(Env([0, 1, 0.001], [att, ring], [2, \exp]), doneAction: 2);
			var glint = EnvGen.ar(Env.perc(0.0005, (ring * 0.06).clip(0.02, 0.2), 1, -4));
			var sig = SinOsc.ar(freq, Rand(0, 2pi))
				+ (SinOsc.ar((freq * 2.756).min(18000), 0, 0.07) * glint)
				+ (SinOsc.ar((freq * 5.404).min(18000), 0, 0.03) * glint);
			Out.ar(\out.kr(0), Pan2.ar(sig * env * amp, \pan.kr(0)));
		}));

		// a photon split by the fields: up to six components
		d.add(SynthDef(\at_line6, {
			var freqs = \freqs.kr(Array.fill(6, 440)).clip(10, 16000), amps = \amps.kr([1, 0, 0, 0, 0, 0]);
			var amp = \amp.kr(0.1), ring = \ring.kr(1).max(0.05), att = \att.kr(0.003).max(0.001);
			var env = EnvGen.ar(Env([0, 1, 0.001], [att, ring], [2, \exp]), doneAction: 2);
			var glint = EnvGen.ar(Env.perc(0.0005, (ring * 0.06).clip(0.02, 0.2), 1, -4));
			var sig = Mix(SinOsc.ar(freqs, Array.fill(6, { Rand(0, 2pi) }), amps))
				+ (SinOsc.ar((freqs[0] * 2.756).min(18000), 0, 0.07) * glint);
			Out.ar(\out.kr(0), Pan2.ar(sig * env * amp, \pan.kr(0)));
		}));

		// a line below hearing: a tick per period, each a short glassy burst
		d.add(SynthDef(\at_tick, {
			var rate = \rate.kr(5).clip(0.2, 40), amp = \amp.kr(0.1), ring = \ring.kr(1).max(0.05);
			var pitch = \pitch.kr(900).clip(100, 8000);
			var env = EnvGen.ar(Env([0, 1, 0.001], [0.002, ring], [2, \exp]), doneAction: 2);
			var trig = Impulse.ar(rate);
			var click = SinOsc.ar(pitch) * Decay2.ar(trig, 0.0004, 0.012)
				+ (SinOsc.ar(pitch * 2.4) * Decay2.ar(trig, 0.0002, 0.004) * 0.4);
			Out.ar(\out.kr(0), Pan2.ar(click * env * amp, \pan.kr(0)));
		}));

		// 2s -> 1s by two photons: pairs of grains at y f and (1 - y) f, y
		// drawn from the spectrum's inverse distribution (17 points)
		d.add(SynthDef(\at_pair, {
			var f = \flya.kr(2376).clip(20, 16000), amp = \amp.kr(0.1), dur = \dur.kr(2.5).max(0.1);
			var icdf = \icdf.kr(Array.series(17, 0, 1 / 16));
			var env = EnvGen.kr(Env([0, 1, 0.6, 0], [0.03, dur * 0.3, dur * 0.7], [2, -2, -4]), doneAction: 2);
			var trig = Dust.kr(180 * env + 2);
			var u = TRand.kr(0, 15.999, trig);
			var i = u.floor, fr = u - i;
			var y = Select.kr(i, icdf) + (fr * (Select.kr(i + 1, icdf) - Select.kr(i, icdf)));
			var gd = TRand.kr(0.015, 0.045, trig);
			var p = TRand.kr(-0.5, 0.5, trig) + \pan.kr(0);
			var g1 = GrainSin.ar(2, trig, gd, (y * f).max(20), p.clip(-1, 1));
			var g2 = GrainSin.ar(2, trig, gd, ((1 - y) * f).max(20), (p * -1).clip(-1, 1));
			var sig = (g1 + g2) * (env * amp * 0.5);
			Out.ar(\out.kr(0), sig);
		}));

		// recombination: noise from a series limit upward, falling as
		// e^(-(f - edge) / width); four resonant bands, each scaled for its
		// bandwidth so the band's power follows that shape
		d.add(SynthDef(\at_recomb, {
			var edge = \edge.kr(800).clip(20, 15000), width = \width.kr(100).max(4), amp = \amp.kr(0.1);
			var dur = \dur.kr(0.8).max(0.05);
			var env = EnvGen.ar(Env([0, 1, 0.001], [0.008, dur], [2, \exp]), doneAction: 2);
			var n = WhiteNoise.ar(1);
			var offs = [0.25, 1, 2, 3.5];
			var fs = (edge + (width * offs)).min(17000);
			var bw = (width * 0.9).max(4);
			var gains = offs.neg.exp * (2000 / bw).sqrt.min(25);
			var sig = Mix(Resonz.ar(n, fs, (bw / fs).clip(0.0005, 1), gains));
			sig = HPF.ar(HPF.ar(sig, edge * 0.97), edge * 0.97);
			Out.ar(\out.kr(0), Pan2.ar(sig * env * amp, \pan.kr(0)));
		}));

		// the room (a little air around the glass) and a limiter
		d.add(SynthDef(\at_master, {
			var sig = In.ar(\in.kr(0), 2);
			var verb = FreeVerb2.ar(sig[0], sig[1], 1, 0.82, 0.35);
			sig = sig + (verb * \space.kr(0.3).lag(0.2));
			sig = Limiter.ar(LeakDC.ar(sig) * \level.kr(1).lag(0.1), 0.95, 0.01);
			Out.ar(\out.kr(0), sig);
		}));

		^d
	}

	alloc {
		var s = context.server;
		Engine_Atom.defs.do(_.add);
		hump = Array.series(17, 0, 1 / 16);
		bus = Bus.audio(s, 2);
		s.sync;
		grp = Group.head(context.xg);
		master = Synth.tail(context.xg, \at_master, [\in, bus, \out, context.out_b]);
		s.sync;

		this.addCommand("line", "ffffffffffffffff", { arg msg;
			var fs = msg[1..6], as = msg[7..12];
			if (as[1..5].abs.sum > 0.0001) {
				Synth.head(grp, \at_line6, [\out, bus, \freqs, fs, \amps, as,
					\amp, msg[13], \ring, msg[14], \pan, msg[15], \att, msg[16]]);
			} {
				Synth.head(grp, \at_line1, [\out, bus, \freq, fs[0], \amp, msg[13] * as[0],
					\ring, msg[14], \pan, msg[15], \att, msg[16]]);
			};
		});

		this.addCommand("tick", "fffff", { arg msg;
			Synth.head(grp, \at_tick, [\out, bus, \rate, msg[1], \amp, msg[2], \ring, msg[3],
				\pan, msg[4], \pitch, msg[5]]);
		});

		this.addCommand("pair", "ffff", { arg msg;
			Synth.head(grp, \at_pair, [\out, bus, \flya, msg[1], \amp, msg[2], \dur, msg[3],
				\pan, msg[4], \icdf, hump]);
		});

		this.addCommand("recomb", "fffff", { arg msg;
			Synth.head(grp, \at_recomb, [\out, bus, \edge, msg[1], \width, msg[2], \amp, msg[3],
				\dur, msg[4], \pan, msg[5]]);
		});

		this.addCommand("hump", "fffffffffffffffff", { arg msg; hump = msg[1..17] });
		this.addCommand("space", "f", { arg msg; master.set(\space, msg[1]) });
		this.addCommand("level", "f", { arg msg; master.set(\level, msg[1]) });
	}

	free {
		if (master.notNil) { master.free; master = nil };
		if (grp.notNil) { grp.free; grp = nil };
		if (bus.notNil) { bus.free; bus = nil };
	}
}
