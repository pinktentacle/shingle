// Engine_Shingle — the sea on a beach of pebbles.
//
// Every collision of two pebbles is a grain. A stone hitting a stone
// sounds for the time their contact lasts (Hertz: proportional to the
// radius) and radiates only above the frequency where the stone is no
// longer small beside the wavelength (also inversely as the radius): so
// its click is a short burst a couple of cycles long around a frequency
// that goes as one over its size, about 140 / d hertz for d in metres
// (2 kHz for a 7 cm pebble, 14 kHz for a centimetre of gravel). The
// script works out from the water's flow how many pebbles move and how
// fast (the beach's physics is in lib/beach.lua); the engine plays as
// many of their collisions one by one as it can, and the rest, often
// tens of thousands a second, as the noise they add up to, in the same
// band and with the same power.
//
//   strip(i, rate, dlo, dhi, amp, foam, gurgle)
//                      one stretch of the beach (1 left, 2 before you,
//                      3 right): collisions a second, the sizes of the
//                      pebbles moving (m), the loudness of one collision
//                      where you stand, the foam of the uprush, the
//                      gurgling of the water draining into the beach
//   place(i, pan, lp)  where that stretch is heard, how far (its highs)
//   breaker(i, h, amp) a wave breaks there, h metres high
//   far(x)             the waves along the rest of the shore
//   plunk(f, dist, pan)   a stone into the sea: its bubble rings at f
//   plip(f, dist, pan)    a skimmed stone touching the water
//   step(d, pan, amp)     a footstep on pebbles of size d
//   ring(x)            how often a stone rings instead of clacking (flint)
//   pebbles(x), surf(x), foam(x), level(x)

Engine_Shingle : CroneEngine {
	var grp, bus, master, far, strips, sine, decay, ring = 0.08;
	var lvPebbles = 1, lvSurf = 1, lvFoam = 1;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	alloc {
		var s = context.server;
		// a sine of a hundred cycles in 4800 samples: 1 kHz read at rate 1,
		// so a grain's rate is its frequency over a thousand
		sine = Buffer.alloc(s, 4800, 1);
		decay = Buffer.alloc(s, 512, 1);
		s.sync;
		sine.sendCollection(Array.fill(4800, { arg i; sin(2pi * i * 100 / 4800) }));
		decay.sendCollection(Env([0, 1, 0.3, 0], [0.04, 0.3, 0.66], [2, -3, -3]).discretize(512).asArray);

		// one stretch of the beach: its pebbles one by one, the rest as
		// their noise, the foam and the gurgling
		SynthDef(\sh_strip, {
			var buf = \buf.ir(0), env = \env.ir(-1);
			var rate = \rate.kr(0).lag(0.06);
			var dlo = \dlo.kr(0.02).lag(0.1), dhi = \dhi.kr(0.04).lag(0.1);
			var g = \amp.kr(0).lag(0.06);
			var pan = \pan.kr(0).lag(0.5);
			var cap = 2400;
			var r = rate.min(cap);
			var trig = Dust.ar(r);
			var u = TRand.ar(0, 1, trig);
			var d = dlo * ((dhi / dlo).max(1) ** (u ** 1.7));
			var fc = (140 / d * TRand.ar(0.8, 1.25, trig)).clip(250, 16000);
			var rings = TRand.ar(0, 1, trig) < \ring.kr(0.08);
			var cyc = Select.ar(rings, [TRand.ar(1.5, 2.8, trig), TRand.ar(6, 14, trig)]);
			var a = TExpRand.ar(0.3, 1, trig) * 1.6 * ((d / dlo) ** 1.5) / (((dhi / dlo).max(1)) ** 0.6);
			var clicks = TGrains.ar(2, trig, buf, fc / 1000, TRand.ar(0.04, 0.06, trig), cyc / fc,
				(pan + TRand.ar(-0.3, 0.3, trig)).clip(-1, 1), a * Select.ar(rings, [DC.ar(1), DC.ar(0.45)]) * g, 2);
			// what is not played one by one: the same power as noise in their band
			var fm = (140 / (dlo * dhi).sqrt).clip(250, 14000);
			var roarAmp = g * ((rate - r).max(0) * 19170).sqrt / fm;
			var roar = BPF.ar([WhiteNoise.ar, WhiteNoise.ar], fm.lag(0.1), 1.2)
				* roarAmp.lag(0.08) * (1 + (LFNoise1.ar([230, 270]) * 0.5));
			var foam = \foam.kr(0).lag(0.08);
			var ftrig = Dust.ar(foam * 700);
			var fizz = GrainSin.ar(2, ftrig, TRand.ar(0.002, 0.007, ftrig), TExpRand.ar(2500, 9000, ftrig),
				(pan + TRand.ar(-0.4, 0.4, ftrig)).clip(-1, 1), env) * 0.08;
			var hiss = HPF.ar([PinkNoise.ar, PinkNoise.ar], 1800) * foam * 0.05;
			var gtrig = Dust.ar(\gurgle.kr(0).lag(0.1) * 30);
			var glug = GrainSin.ar(2, gtrig, TRand.ar(0.02, 0.07, gtrig), TExpRand.ar(250, 1400, gtrig),
				(pan + TRand.ar(-0.3, 0.3, gtrig)).clip(-1, 1), env) * 0.12;
			var sig = ((clicks + roar) * \lvp.kr(1)) + ((fizz + hiss + glug) * \lvf.kr(1));
			sig = LPF.ar(sig, \lp.kr(16000).lag(0.3));
			Out.ar(\out.ir(0), sig);
		}).add;

		// a wave breaking: the thump of the lip, the crash, the cloud of
		// bubbles it drives under
		SynthDef(\sh_break, {
			var h = \h.ir(0.5), pan = \pan.ir(0), amp = \amp.ir(1), env = \env.ir(-1);
			var t = h.sqrt.clip(0.3, 2);
			var thump = LPF.ar(BrownNoise.ar, 140) * EnvGen.ar(Env.perc(0.01, 0.45 * t)) * 1.6;
			var crash = LPF.ar([PinkNoise.ar, PinkNoise.ar], 3200)
				* EnvGen.ar(Env([0, 1, 0.35, 0], [0.05, 0.5 * t, 1.6 * t], [2, -2, -3]));
			var btrig = Dust.ar(EnvGen.ar(Env([0, 260 * t, 0], [0.05, 1.8 * t], [0, -4])));
			var bubbles = GrainSin.ar(2, btrig, TRand.ar(0.01, 0.05, btrig), TExpRand.ar(150, 2500, btrig),
				(pan + TRand.ar(-0.4, 0.4, btrig)).clip(-1, 1), env) * 0.12;
			var sig = Pan2.ar(thump, pan) + (crash * [1 - pan, 1 + pan].clip(0.2, 1.8) * 0.25) + bubbles;
			Line.kr(0, 0, 4 * t + 0.5, doneAction: 2);
			Out.ar(\out.ir(0), sig * amp);
		}).add;

		// the rest of the shore, away on both sides
		SynthDef(\sh_far, {
			var lv = \lv.kr(0.3).lag(3);
			var swell = LFNoise2.kr([0.11, 0.09]).range(0.35, 1);
			var sig = LPF.ar([PinkNoise.ar, PinkNoise.ar], 900) * swell
				+ (BPF.ar([PinkNoise.ar, PinkNoise.ar], 2500, 2) * swell.squared * 0.3);
			Out.ar(\out.ir(0), sig * lv * 0.12);
		}).add;

		// a stone into the sea: the splash, then the bubble the cavity
		// pinches off, ringing and rising as it goes up
		SynthDef(\sh_plunk, {
			var f = \f.ir(500), dist = \dist.ir(10), pan = \pan.ir(0);
			var bub = SinOsc.ar(f * EnvGen.ar(Env([1, 1.25], [0.12], 2)))
				* EnvGen.ar(Env([0, 1, 0], [0.004, 0.16], [0, -4]));
			var splash = HPF.ar(WhiteNoise.ar, 900) * EnvGen.ar(Env.perc(0.001, 0.05)) * 0.6;
			var sig = LPF.ar((bub * 0.8) + splash, 14000 / (1 + (dist / 25)));
			Line.kr(0, 0, 0.5, doneAction: 2);
			Out.ar(\out.ir(0), Pan2.ar(sig * \amp.ir(1) * 6 / (6 + dist), pan));
		}).add;

		SynthDef(\sh_plip, {
			var f = \f.ir(2000), dist = \dist.ir(10), pan = \pan.ir(0);
			var bub = SinOsc.ar(f * EnvGen.ar(Env([1, 1.15], [0.04], 2)))
				* EnvGen.ar(Env([0, 1, 0], [0.002, 0.05], [0, -4])) * 0.5;
			var splash = HPF.ar(WhiteNoise.ar, 1500) * EnvGen.ar(Env.perc(0.001, 0.025)) * 0.7;
			var sig = LPF.ar(bub + splash, 14000 / (1 + (dist / 25)));
			Line.kr(0, 0, 0.3, doneAction: 2);
			Out.ar(\out.ir(0), Pan2.ar(sig * \amp.ir(1) * 6 / (6 + dist), pan));
		}).add;

		// a foot on the shingle: the pebbles under it pressed together
		SynthDef(\sh_step, {
			var d50 = \d.ir(0.03), pan = \pan.ir(0), buf = \buf.ir(0);
			var renv = EnvGen.ar(Env([0, 1, 0.45, 0], [0.02, 0.07, 0.14], [2, -2, -3]));
			var trig = Dust.ar(renv * 1400 * (0.03 / d50).sqrt.clip(0.3, 3));
			var d = d50 * TExpRand.ar(0.5, 2, trig);
			var fc = (140 / d * TRand.ar(0.8, 1.25, trig)).clip(250, 16000);
			var clicks = TGrains.ar(2, trig, buf, fc / 1000, TRand.ar(0.04, 0.06, trig), TRand.ar(1.5, 2.8, trig) / fc,
				(pan + TRand.ar(-0.1, 0.1, trig)).clip(-1, 1), TExpRand.ar(0.2, 1, trig) * ((d / 0.04) ** 1.2) * 0.35, 2);
			var thud = LPF.ar(BrownNoise.ar, 220) * EnvGen.ar(Env.perc(0.005, 0.09)) * 0.35;
			Line.kr(0, 0, 0.5, doneAction: 2);
			Out.ar(\out.ir(0), (clicks + Pan2.ar(thud, pan)) * \amp.ir(1));
		}).add;

		SynthDef(\sh_master, {
			var sig = In.ar(\in.ir(0), 2);
			sig = LeakDC.ar(sig) * \level.kr(1).lag(0.1);
			Out.ar(\out.ir(0), Limiter.ar(sig, 0.95, 0.01));
		}).add;

		s.sync;
		bus = Bus.audio(s, 2);
		grp = Group.tail(context.xg);
		s.sync;
		strips = Array.fill(3, { arg i;
			Synth.tail(grp, \sh_strip, [\buf, sine, \env, decay, \out, bus, \pan, (i - 1) * 0.7])
		});
		far = Synth.tail(grp, \sh_far, [\out, bus]);
		master = Synth.tail(context.xg, \sh_master, [\in, bus, \out, context.out_b]);
		s.sync;

		this.addCommand("strip", "iffffff", { arg msg;
			var st = strips[(msg[1].asInteger - 1).clip(0, 2)];
			st.set(\rate, msg[2], \dlo, msg[3], \dhi, msg[4], \amp, msg[5], \foam, msg[6] * lvFoam, \gurgle, msg[7] * lvFoam);
		});
		this.addCommand("place", "iff", { arg msg;
			strips[(msg[1].asInteger - 1).clip(0, 2)].set(\pan, msg[2], \lp, msg[3]);
		});
		this.addCommand("breaker", "iff", { arg msg;
			var i = (msg[1].asInteger - 1).clip(0, 2);
			Synth.head(grp, \sh_break, [\h, msg[2], \amp, msg[3] * lvSurf, \pan, (i - 1) * 0.6, \env, decay, \out, bus]);
		});
		this.addCommand("far", "f", { arg msg; far.set(\lv, msg[1]) });
		this.addCommand("plunk", "fff", { arg msg;
			Synth.head(grp, \sh_plunk, [\f, msg[1], \dist, msg[2], \pan, msg[3], \out, bus]);
		});
		this.addCommand("plip", "fff", { arg msg;
			Synth.head(grp, \sh_plip, [\f, msg[1], \dist, msg[2], \pan, msg[3], \out, bus]);
		});
		this.addCommand("step", "fff", { arg msg;
			Synth.head(grp, \sh_step, [\d, msg[1], \pan, msg[2], \amp, msg[3], \buf, sine, \out, bus]);
		});
		this.addCommand("ring", "f", { arg msg; strips.do({ arg st; st.set(\ring, msg[1]) }) });
		this.addCommand("pebbles", "f", { arg msg; strips.do({ arg st; st.set(\lvp, msg[1]) }) });
		this.addCommand("surf", "f", { arg msg; lvSurf = msg[1] });
		this.addCommand("foam", "f", { arg msg; lvFoam = msg[1] });
		this.addCommand("level", "f", { arg msg; master.set(\level, msg[1]) });
	}

	free {
		if (master.notNil) { master.free; master = nil };
		if (grp.notNil) { grp.free; grp = nil };
		if (bus.notNil) { bus.free; bus = nil };
		if (sine.notNil) { sine.free; sine = nil };
		if (decay.notNil) { decay.free; decay = nil };
	}
}
