// Engine_Rig - two TB-303s, a TR-808 and a TR-909, one step clock.
//
//   303 A, 303 B  the TB303 UGen (sc-gear: Lemus's model of the 303's voice)
//   808           light: IO808 (sc-gear: iO-808's voices calibrated to
//                 Lemus's 808), or circuit: the TR808 UGen (sc-gear: Lemus's
//                 model of its voicing board), far costlier
//   909           ER99 (sc-gear: ER-99's voices calibrated to a real 909;
//                 hats and cymbals ER-99's samples, in ../samples)
//
// The sequencer is in the server, exact to the sample. One clock synth
// counts sixteenths, straight and with swing, and works out each machine's
// step, as ReBirth does: a pattern asked for starts at the next bar line (at
// once when stopped: the first step played is a bar's first), from its own
// first step; a pattern shorter than 16 steps goes round with its own
// length, across the bar lines, until another one starts; a pattern follows
// the swing or not. Each machine holds 32 patterns in a buffer, and reads
// its lane of the clock bus.
//
// Machines: 1 303 A, 2 303 B, 3 808, 4 909. Patterns (1..32) and steps count
// from 1.
//
//   play(run)                  1 starts from step 1, 0 stops
//   tempo(bpm)                 the steps are sixteenths
//   swing(r)                   0.5 straight .. 0.75: the first sixteenth of
//                              each pair lasts r of the pair
//   pattern(m, p)              machine m plays pattern p from the next bar
//   meta(m, p, len, swing)     pattern p's length (1..16 steps), and 1 if it
//                              follows the swing (each pattern: 16 and 1
//                              until told)
//   s303(m, p, i, note, accent, slide, rest)
//                              a 303's step: note in semitones from its
//                              root, the others 0/1
//   sdrum(m, p, i, bits)       a drum machine's step: a bit per voice, 2048
//                              its accent. 808: bd 1 sd 2 lt 4 mt 8 ht 16
//                              rs 32 cp 64 cb 128 cy 256 oh 512 ch 1024
//                              (TR808's own); 909: bd 1 sd 2 lt 4 mt 8 ht 16
//                              rs 32 cp 64 ch 128 oh 256 cr 512 rd 1024
//   root(m, note)              a 303's root, a MIDI note
//   knob(m, name, v)           a machine's knob, by its UGen's name:
//                              303 tuning cutoff resonance envMod decay
//                              accent waveform; 808 TR808.ar's knobs; 909
//                              bdTune bdAttack bdDecay bdLevel sdTune sdTone
//                              sdSnappy sdLevel ltTune ltDecay ltLevel (mt,
//                              ht likewise) rsLevel cpLevel chDecay ohDecay
//                              hhLevel crTune crLevel rdTune rdLevel accent
//   on(m, x)                   1 heard, 0 muted (a muted machine gets no
//                              notes, so its model sleeps)
//   onbar(m, x, now)           the song's: 1 heard, 0 silent, from the next
//                              bar as a pattern (now 1: at once). A machine
//                              is heard when both are 1. An audio-rate
//                              control: K2A would glide to it over a block,
//                              and "at once" would latch the old value
//   amp(m, x)                  a machine's level
//   level(x)                   the mix's level (then a limiter)
//   model808(k)                1 light (IO808), 2 circuit (TR808); the 808's
//                              settings are kept
//
//   poll "step"                the straight sixteenths since play started,
//                              plus 1 (the bar's step: (v-1) % 16 + 1); 0
//                              when stopped
//   poll "patterns"            the patterns playing: (a-1) + 32(b-1) +
//                              1024(c-1) + 32768(d-1) for machines 1..4
//
// Every synth is made once: building a 303 settles its circuit, tens of ms.

Engine_Rig : CroneEngine {
	classvar <lanes = 6;
	var clockBus, mixBus, clock, machines, master, bufs, meta, step = 0, playing;
	var settings, model808;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	alloc {
		var s = context.server;
		var takes = "/home/we/dust/audio/tr909-rr/";
		var hasTakes = File.exists(takes ++ "HHCD0.WAV");

		// the 909's samples: ER-99's, or Rob Roy's takes of a 909 for the hats
		// and the ride when they are installed (ER99.load)
		ER99.load(s, if(hasTakes) { takes } { nil });
		s.sync;
		clockBus = Bus.audio(s, 2 + (4 * lanes));
		mixBus = Bus.audio(s, 2);
		bufs = [2048, 2048, 512, 512].collect { |n| Buffer.alloc(s, n, 1) };
		// each machine's 64: the patterns' lengths (16), then their swing (1)
		meta = Buffer.alloc(s, 256, 1);
		s.sync;
		// a 303's steps are rests until told (its 4th value: 1)
		2.do { |m| 8.do { |c| bufs[m].setn(c * 256, Array.fill(256, { |i| (i % 4 == 3).asInteger })) } };
		meta.setn(0, Array.fill(256, { |i| if((i % 64) < 32) { 16 } { 1 } }));
		playing = [0, 0, 0, 0];
		// what each machine was set to, given again to a new 808
		settings = 4.collect { () };

		// the clock. Its bus: [a tick on each bar line's first sample, running],
		// then a lane a machine: [its position in the bar's sixteenths 0..16
		// (with swing or not, as its pattern), a tick on each of its steps'
		// first sample (2 on the first after a start), its pattern's step
		// 0..15, its pattern 0..31, and the same two for the step after]. The
		// pattern asked for (p0..p3) is taken at a bar line, as ReBirth does
		// (when it is another one, from its first step); its swing at a pair's
		// start, where the swung and the straight clock meet.
		SynthDef(\rig_clock, { |bus = 0, meta = 0|
			var run = \run.kr(0), start = T2A.ar(\t_start.tr(0));
			var inc = \bpm.kr(125) / 15 * SampleDur.ir * run;
			var a = 2 * \swing.kr(0.5).clip(0.5, 0.75);
			var u = Phasor.ar(start, inc, 0, 16, 0);
			var pair = (u * 0.5).floor;
			var w = u - (pair * 2);
			var sw = (pair * 2) + Select.ar(w < a, [1 + ((w - a) / (2 - a)), w / a]);
			var tickOf = { |x| var c = x.floor; (((c - Delay1.ar(c)).abs > 0.5) * run).max(start * 2) };
			var uc = u.floor;
			var tickS = tickOf.(u), tickW = tickOf.(sw);
			var barT = tickS * (uc < 0.5);
			// bar lines since play started
			var bars = PulseCount.ar(barT, start);
			var pairT = tickS * ((uc % 2) < 0.5);
			var out = [], pats = [];
			4.do { |j|
				// an audio-rate control: asked for in the block play starts, K2A
				// would still give the old one on its first sample
				var req = NamedControl.ar(("p" ++ j).asSymbol, 0);
				var pat = Latch.ar(req, barT);
				var changed = (pat - Delay1.ar(pat)).abs > 0.5;
				// the bar line its pattern started at
				var from = Latch.ar(bars, (barT * changed) + start);
				var len = Index.ar(meta, (j * 64) + pat).max(1);
				var sh = Latch.ar(Index.ar(meta, (j * 64) + 32 + pat), pairT) > 0.5;
				var ph = Select.ar(sh, [u, sw]);
				var tk = Select.ar(sh, [tickS, tickW]);
				var k = ((bars - from) * 16) + ph.floor;
				var nxtBar = ph.floor > 14.5;
				var chg = nxtBar * ((req - pat).abs > 0.5);
				out = out ++ [ph, tk, k % len, pat, ((k + 1) % len) * (1 - chg), Select.ar(nxtBar, [pat, req])];
				pats = pats.add(pat);
			};
			SendReply.ar(tickS, '/rig/step', (bars * 16) + uc + 1);
			SendReply.ar(barT, '/rig/pattern', pats);
			Out.ar(bus, [barT, K2A.ar(run)] ++ out);
		}).add;

		// a 303: the lines its CPU drives, from the step playing. A note raises
		// GATE at the start of its step and drops it half way; a note that
		// slides keeps GATE high into the next step, which has SLIDE high to
		// its end. A rest raises nothing; pitch and accent stay latched.
		SynthDef(\rig_303, { |out = 0, clk = 0, buf = 0, id = 0|
			var gc = In.ar(clk, 2), barT = gc[0] > 0, run = gc[1];
			var c = In.ar(clk + 2 + (id * Engine_Rig.lanes), Engine_Rig.lanes);
			var pos = c[0], tick = c[1], i = c[2], pat = c[3];
			var frac = pos - pos.floor, t = tick > 0;
			var base = ((pat * 16) + i) * 4;
			var noteC = Index.ar(buf, base), accC = Index.ar(buf, base + 1);
			var slideC = Index.ar(buf, base + 2), restC = Index.ar(buf, base + 3);
			var on = \on.kr(1) * Latch.ar(\barOn.ar(1),
				barT + Impulse.ar(0) + T2A.ar(\t_barNow.tr(0)));
			var lag = { |x| Lag.kr(x, 0.03) };
			// the step before: nothing slides into the first step played
			var restP = Latch.ar(Delay1.ar(restC), t);
			var slideP = Latch.ar(Delay1.ar(slideC) * (tick < 1.5), t);
			var gate = (1 - restC) * ((slideC + (frac < 0.5)) > 0) * run * on;
			var slide = slideP * (1 - restP) * (1 - restC) * on;
			// muted, its lines stay as they are: the model sleeps
			var strobe = t * (1 - restC) * on;
			var note = \root.kr(36) + Latch.ar(noteC, strobe);
			var acc = Latch.ar(accC, strobe);
			var x;
			// at VOLUME 0.7 the 303 peaks about 0.2: x 3
			x = TB303.ar(gate, note, acc, slide, 0,
				lag.(\tuning.kr(0.5)), lag.(\cutoff.kr(0.35)), lag.(\resonance.kr(0.8)), lag.(\envMod.kr(0.6)),
				lag.(\decay.kr(0.45)), lag.(\accent.kr(0.7)), 0.7, \waveform.kr(0)) * 3;
			Out.ar(out, (x * Lag.ar(on * \amp.kr(1), 0.01)) ! 2);
		}).add;

		// the 808: TR808 reads its bits once a block, so they are those of the
		// step that triggers in this block: this step's on its first sample,
		// else the next one's (from the pattern asked for, past a bar's end)
		SynthDef(\rig_808, { |out = 0, clk = 0, buf = 0, id = 2|
			var barT = In.ar(clk, 1) > 0;
			var c = In.ar(clk + 2 + (id * Engine_Rig.lanes), Engine_Rig.lanes);
			var pos = c[0], tick = c[1], i = c[2], pat = c[3], ni = c[4], npat = c[5];
			var t = tick > 0, nxtBar = pos.floor > 14.5;
			var now = Index.ar(buf, (pat * 16) + i);
			var next = Index.ar(buf, (npat * 16) + ni);
			// the song's on, as the pattern: the next step's past a bar's end
			var onLive = \on.kr(1), onReq = \barOn.ar(1);
			var onBar = Latch.ar(onReq, barT + Impulse.ar(0) + T2A.ar(\t_barNow.tr(0)));
			var on = onLive * onBar;
			var bits = Select.ar(t, [next * onLive * Select.ar(nxtBar, [onBar, onReq]), now * on]);
			// TR808.ar's knobs, in its order: levels 0.8, volume 0.7, the rest 0.5
			var knobs = #[\accent, \bdLevel, \bdTone, \bdDecay, \sdLevel, \sdTone, \sdSnappy, \ltLevel, \ltTuning,
				\mtLevel, \mtTuning, \htLevel, \htTuning, \rsLevel, \cpLevel, \cbLevel, \cyLevel, \cyTone, \cyDecay,
				\ohLevel, \ohDecay, \chLevel, \volume].collect { |n|
				NamedControl.kr(n, if(n == \volume) { 0.7 } { if(n.asString.endsWith("Level")) { 0.8 } { 0.5 } })
			};
			// its switches: the toms as congas, the rim shot as claves, the clap as maracas
			var switches = [\lc.kr(0), \mc.kr(0), \hc.kr(0), \cl.kr(0), \ma.kr(0)];
			var trig = t * (now * on > 0), x;
			x = TR808.ar(trig, bits, *(knobs ++ switches));
			// volts / 10: x 3 brings a busy beat to about the 303's level
			Out.ar(out, (x * 3 * Lag.ar(on * \amp.kr(1), 0.01)) ! 2);
		}).add;

		// the light 808: IO808's voices, the same knobs and switches as TR808.ar
		// (its MASTER VOLUME stays at 0.7, where IO808's level is TR808.ar's)
		SynthDef(\rig_808io, { |out = 0, clk = 0, buf = 0, id = 2|
			var barT = In.ar(clk, 1) > 0;
			var c = In.ar(clk + 2 + (id * Engine_Rig.lanes), Engine_Rig.lanes);
			var t = c[1] > 0, i = c[2], pat = c[3];
			var on = \on.kr(1) * Latch.ar(\barOn.ar(1), barT + Impulse.ar(0) + T2A.ar(\t_barNow.tr(0)));
			var now = Index.ar(buf, (pat * 16) + i);
			var bit = { |b| ((now / b).floor % 2) };
			var hit = { |b| t * bit.(b) * (on > 0) };
			// an accented hit carries the ACCENT knob's mark (IO808 latches it)
			var acc = bit.(2048) * K2A.ar(\accent.kr(0.5));
			var k = { |name, v = 0.5| NamedControl.kr(name, v) };
			var x;
			x = IO808.bd(hit.(1), k.(\bdTone), k.(\bdDecay), k.(\bdLevel, 0.8), acc)
				+ IO808.sd(hit.(2), k.(\sdTone), k.(\sdSnappy), k.(\sdLevel, 0.8), acc)
				+ IO808.lt(hit.(4), k.(\ltTuning), k.(\ltLevel, 0.8), acc, \lc.kr(0))
				+ IO808.mt(hit.(8), k.(\mtTuning), k.(\mtLevel, 0.8), acc, \mc.kr(0))
				+ IO808.ht(hit.(16), k.(\htTuning), k.(\htLevel, 0.8), acc, \hc.kr(0))
				+ IO808.rs(hit.(32), k.(\rsLevel, 0.8), acc, \cl.kr(0))
				+ IO808.cp(hit.(64), k.(\cpLevel, 0.8), acc, \ma.kr(0))
				+ IO808.cb(hit.(128), k.(\cbLevel, 0.8), acc)
				+ IO808.cy(hit.(256), k.(\cyTone), k.(\cyDecay), k.(\cyLevel, 0.8), acc)
				+ IO808.hats(hit.(1024), hit.(512), k.(\ohDecay), k.(\chLevel, 0.8), k.(\ohLevel, 0.8), acc);
			// as the circuit's: x 3
			Out.ar(out, (x * 3 * Lag.ar(on * \amp.kr(1), 0.01)) ! 2);
		}).writeDefFile;
		s.sync;
		this.loadDef(s, \rig_808io);

		// the 909: ER99's voices; a hit's accent is latched for its voice
		SynthDef(\rig_909, { |out = 0, clk = 0, buf = 0, id = 3|
			var barT = In.ar(clk, 1) > 0;
			var c = In.ar(clk + 2 + (id * Engine_Rig.lanes), Engine_Rig.lanes);
			var t = c[1] > 0, i = c[2], pat = c[3];
			var on = \on.kr(1) * Latch.ar(\barOn.ar(1), barT + Impulse.ar(0) + T2A.ar(\t_barNow.tr(0)));
			var bits = Index.ar(buf, (pat * 16) + i) * on;
			var bit = { |i| ((bits / (2 ** i)).floor % 2) };
			var h = 11.collect { |i| t * bit.(i) };
			var acc = bit.(11) * \accent.kr(0.7);
			var a = h.collect { |hi| Latch.ar(acc, hi) };
			var ah = Latch.ar(acc, h[7] + h[8]);
			var k = { |name, v = 0.5| NamedControl.kr(name, v) };
			var x;
			x = ER99.bd(h[0], k.(\bdTune), k.(\bdAttack), k.(\bdDecay), k.(\bdLevel, 1), a[0])
				+ ER99.sd(h[1], k.(\sdTune), k.(\sdTone), k.(\sdSnappy), k.(\sdLevel, 1), a[1])
				+ ER99.lt(h[2], k.(\ltTune), k.(\ltDecay), k.(\ltLevel, 1), a[2])
				+ ER99.mt(h[3], k.(\mtTune), k.(\mtDecay), k.(\mtLevel, 1), a[3])
				+ ER99.ht(h[4], k.(\htTune), k.(\htDecay), k.(\htLevel, 1), a[4])
				+ ER99.rs(h[5], k.(\rsLevel, 1), a[5])
				+ ER99.hc(h[6], k.(\cpLevel, 1), a[6])
				+ ER99.hats(h[7], h[8], nil, k.(\chDecay), k.(\ohDecay), k.(\hhLevel, 1), ah)
				+ ER99.cr(h[9], nil, k.(\crTune), k.(\crLevel, 1), a[9])
				+ ER99.rd(h[10], nil, k.(\rdTune), k.(\rdLevel, 1), a[10]);
			// ER-99's level: x 0.35 brings a busy beat to about the 303's level
			Out.ar(out, (x * 0.35 * Lag.ar(on * \amp.kr(1), 0.01)) ! 2);
		}).writeDefFile;
		s.sync;
		this.loadDef(s, \rig_909);

		// the mix: its level, and a limiter so that four machines on the same
		// downbeat do not clip
		SynthDef(\rig_master, { |in = 0, out = 0|
			var x = In.ar(in, 2) * Lag.kr(\level.kr(1), 0.05);
			Out.ar(out, Limiter.ar(x, 0.95, 0.002));
		}).add;
		s.sync;

		clock = Synth(\rig_clock, [\bus, clockBus, \meta, meta], context.xg, \addToHead);
		machines = [
			Synth(\rig_303, [\out, mixBus, \clk, clockBus, \buf, bufs[0], \id, 0], context.xg, \addToTail),
			Synth(\rig_303, [\out, mixBus, \clk, clockBus, \buf, bufs[1], \id, 1], context.xg, \addToTail),
			Synth(\rig_808io, [\out, mixBus, \clk, clockBus, \buf, bufs[2], \id, 2], context.xg, \addToTail),
			Synth(\rig_909, [\out, mixBus, \clk, clockBus, \buf, bufs[3], \id, 3], context.xg, \addToTail)
		];
		master = Synth(\rig_master, [\in, mixBus, \out, context.out_b], context.xg, \addToTail);
		model808 = \rig_808io;

		OSCdef(\rigStep, { |msg| step = msg[3].asInteger }, '/rig/step');
		OSCdef(\rigPattern, { |msg| 4.do { |j| playing[j] = msg[3 + j].asInteger.clip(0, 31) } }, '/rig/pattern');
		this.addPoll("step", { step });
		this.addPoll("patterns", { playing[0] + (32 * playing[1]) + (1024 * playing[2]) + (32768 * playing[3]) });

		this.addCommand("play", "i", { arg msg;
			if(msg[1] > 0) { clock.set(\run, 1, \t_start, 1) } { clock.set(\run, 0); step = 0 };
		});
		this.addCommand("tempo", "f", { arg msg; clock.set(\bpm, msg[1]) });
		this.addCommand("swing", "f", { arg msg; clock.set(\swing, msg[1]) });
		this.addCommand("pattern", "ii", { arg msg;
			var j = (msg[1] - 1).asInteger;
			if(j >= 0 and: { j < 4 }) { clock.set(("p" ++ j).asSymbol, (msg[2] - 1).clip(0, 31)) };
		});
		this.addCommand("meta", "iiii", { arg msg;
			var j = (msg[1] - 1).asInteger, p = (msg[2] - 1).clip(0, 31).asInteger;
			if(j >= 0 and: { j < 4 }) {
				meta.set((j * 64) + p, msg[3].clip(1, 16));
				meta.set((j * 64) + 32 + p, (msg[4] > 0).asInteger);
			};
		});
		this.addCommand("s303", "iiiiiii", { arg msg;
			var m = msg[1] - 1, p = (msg[2] - 1).clip(0, 31), i = (msg[3] - 1).clip(0, 15);
			if(m == 0 or: { m == 1 }) { bufs[m].setn(((p * 16) + i) * 4, msg[4..7]) };
		});
		this.addCommand("sdrum", "iiii", { arg msg;
			var m = msg[1] - 1, p = (msg[2] - 1).clip(0, 31), i = (msg[3] - 1).clip(0, 15);
			if(m == 2 or: { m == 3 }) { bufs[m].set((p * 16) + i, msg[4]) };
		});
		this.addCommand("root", "ii", { arg msg; this.setMachine(msg[1], \root, msg[2]) });
		this.addCommand("knob", "isf", { arg msg; this.setMachine(msg[1], msg[2].asSymbol, msg[3]) });
		this.addCommand("on", "ii", { arg msg; this.setMachine(msg[1], \on, msg[2]) });
		this.addCommand("onbar", "iii", { arg msg;
			var j = (msg[1] - 1).asInteger;
			this.setMachine(msg[1], \barOn, msg[2]);
			if(msg[3] > 0 and: { j >= 0 } and: { j < 4 }) { machines[j].set(\t_barNow, 1) };
		});
		this.addCommand("amp", "if", { arg msg; this.setMachine(msg[1], \amp, msg[2]) });
		this.addCommand("level", "f", { arg msg; master.set(\level, msg[1]) });
		this.addCommand("model808", "i", { arg msg;
			var def = if(msg[1] == 2) { \rig_808 } { \rig_808io };
			if(def != model808) {
				model808 = def;
				machines[2] = Synth.replace(machines[2], def,
					[\out, mixBus, \clk, clockBus, \buf, bufs[2], \id, 2] ++ settings[2].asKeyValuePairs);
			};
		});
	}

	machine { |i| ^machines[(i - 1).asInteger] }

	// set machine i's control, and remember it
	setMachine { |i, name, v|
		var j = (i - 1).asInteger;
		if(j >= 0 and: { j < 4 }) {
			settings[j][name] = v;
			machines[j].set(name, v);
		};
	}

	// a large SynthDef (the 909's) goes to the server as a file: norns-js
	// sends a def as one /d_recv, which overflows past ~64 KB. Waits for the
	// server's /done (up to 30 s): a sync alone can time out while it loads.
	loadDef { |s, name|
		var cond = Condition.new, done;
		var path = SynthDef.synthDefDir ++ name ++ ".scsyndef";
		done = OSCFunc({ cond.test = true; cond.signal }, '/done', s.addr, argTemplate: ['/d_load']).oneShot;
		s.sendMsg("/d_load", path);
		fork { 30.wait; if(cond.test.not) { ("Engine_Rig: no /done for " ++ name).warn; cond.test = true; cond.signal } };
		cond.wait;
		done.free;
	}

	free {
		OSCdef(\rigStep).free;
		OSCdef(\rigPattern).free;
		machines.do(_.free);
		master.free;
		clock.free;
		bufs.do(_.free);
		meta.free;
		clockBus.free;
		mixBus.free;
	}
}
