// ER99: the drum voices of ER-99 (Extralife / Matthew Cieplak's browser TR-909,
// GPL-3.0), as pseudo-UGens: its WebAudio graph, node for node, with its
// parameters calibrated to a real TR-909 (AudioRealism's recordings of one,
// over the whole grid of its knobs). See README.md for what was measured.
//
//   ER99.bd(trig, tune, attack, decay, level, accent)
//   ER99.sd(trig, tune, tone, snappy, level, accent)
//   ER99.lt(trig, tune, decay, level, accent)   also ER99.mt, ER99.ht
//   ER99.rs(trig, level, accent)
//   ER99.hc(trig, level, accent)
//   ER99.hats(trigClosed, trigOpen, buf, chDecay, ohDecay, level, accent)
//   ER99.cr(trig, buf, tune, level, accent)   also ER99.rd
//
// trig     a trigger (kr or ar): a hit; a new hit restarts the voice, as the
//          909's own voices do
// knobs    0..1, as the 909's panel
// level    a gain, 1 the level ER-99 plays at with its volume knobs at half
// accent   0..1: the hit louder by up to ER-99's global accent (2.5x)
// buf      the hats and cymbals play samples: nil for those ER99.load
//          loaded (ER-99's crash; Rob Roy's hats and ride if given their
//          folder, else ER-99's), or buffers: ER-99's (hh.wav for both hats,
//          which choke each other; crash.wav; ride.wav, in ../samples), or
//          Rob Roy's takes of a 909 (ER99.loadTakes; then [takes[\ch],
//          takes[\oh]] for the hats, takes[\cr], takes[\rd]; not part of
//          this, see README.md)
//
//   ER99.load(server, takesDir)   before building the SynthDefs; s.sync
//
// Mono out. Plain SuperCollider, no plugin. The filters are WebAudio's
// BiquadFilterNode (the Audio EQ Cookbook, with its Q in dB for low- and
// high-pass) as SOS with the coefficients computed in the graph, so that
// tools/model.mjs computes the same signal.

ER99 {
	classvar <cal, <rimNoise;
	// a function making the voices' noise, for tests (tools/page-check.mjs);
	// nil: WhiteNoise
	classvar <>noiseFunc;
	// the samples the hats and cymbals play when their buf is nil (load)
	classvar <kit;
	const <globalAccent = 2.5;

	*initClass {
		// --- calibration: written by tools/write-sc.mjs from calibration/*.json ---
		cal = (
			bd: (f0: 3.365803269, f1: -1.209368324, ea0: 0.6413728491, ea1: 2.162133319, eu0: 4.888682212, eu1: 0.6653711014, n0: -3.909896189, n1: 4.331102992, td: 0.4478789573, d0: 6.327782676, d1: 0.79260888, sat: -0.09004064721, lp: 8.125219789),
			sd: (f0: 4.818848951, f1: 0.6422509857, ea: 1.669698571, eu: 2.13540433, dec: 5.563576915, n0: -4.396101007, n1: 2.422964392, td0: 6.091817492, td1: 0.6059685399, notch: 5.99251003),
			lt: (f0: 3.197007181, f1: 0.6581357006, d0: 6.786340921, d1: 0.5067937256, ea: 0.9699156915, eu: 5.831786336, tone: -5.493648685, td: 2.134983911, off: 3.079107701),
			mt: (f0: 3.864892564, f1: 0.6223874944, d0: 6.261422809, d1: 0.4798904974, ea: 0.5959784135, eu: 4.975046791, tone: -6.395182849, td: 2.832717792),
			ht: (f0: 3.716802965, f1: 0.6725822112, d0: 6.202390505, d1: 0.4578234075, ea: 0.7329688543, eu: 5.604307223, tone: -5.983756209, td: 2.418999957),
			rs: (f1: 4.182138934, f2: 6.205573204, f3: 5.46689249, q: 1.610462771, g2: -0.416011218, g3: -0.7885803647, sat: 2.579132451, curve: 4.198273111, hp: 5.168918486, dec: 4.442390654),
			hc: (spread: 1.638187006, decay: 3.812449322, tone: 6.485985171, toneQ: 0.6567233774, toneDecay: 6.62354513, toneLevel: -2.233419483, mod: 7.162065374, depth: 0.04795063034, hp1: 6.40813962, band: 7.045140964, bandQ: -0.2569088082, hp: 4.723805211),
			ch: (p: 0.2145186058, d0: 5.553527371, d1: 1.459041567),
			oh: (p: -0.00867319325, d0: 7.32338663, d1: 5.687049953),
			cr: (p0: -0.121972517, p1: 0.6731643945, dec: 10.13277437),
			rd: (p0: -0.07931493846, p1: 0.7723036386, dec: 10.23890845),
			chrr: (p: 0.05941966731, w: 0.1375492474, lp: 9.931606918),
			ohrr: (p: 0.002484497565, w: 0.02431904088, lp: 10.15244869),
			crrr: (a: 0.1041723945, s: 0.8553765618, w: -0.5052359551, lp: 9.495330595),
			rdrr: (a: 0.05285785723, s: 0.97489226, w: -0.03490957515, lp: 10.08308795),
			gain: (bd: 1.30766418, sd: 2.382892763, lt: 1.096462388, mt: 1.015661039, ht: 1.042784779, rs: 0.08845248142, hc: 1.73351119),
			takes: (
				ch: (file: "HHCD", knobs: [0, 0.2, 0.4, 0.6, 0.8, 1], steps: ["0", "2", "4", "6", "8", "A"], t20: [25.94, 47.89, 65.85, 85.8, 89.8, 89.8], fade: 10),
				oh: (file: "HHOD", knobs: [0, 0.2, 0.4, 0.6, 0.8, 1], steps: ["0", "2", "4", "6", "8", "A"], t20: [125.71, 157.64, 193.56, 205.53, 213.51, 213.51], fade: 10),
				cr: (file: "CSHD", knobs: [0, 0.2, 0.4, 0.6, 0.8, 1], steps: ["0", "2", "4", "6", "8", "A"], t20: [790.2, 688.44, 654.51, 556.73, 460.95, 437.01], clock: [0, 0.0672, 0.1978, 0.4021, 0.5629, 0.7029], fade: 50),
				rd: (file: "RIDED", knobs: [0, 0.2, 0.6, 0.8, 1], steps: ["0", "2", "6", "8", "A"], t20: [618.59, 582.68, 480.91, 399.09, 335.24], clock: [0, 0.0669, 0.3677, 0.559, 0.7301], fade: 50)
			)
		);
		// --- end of calibration ---
		rimNoise = [-0.0938141867518425,0.7102846503257751,-0.685766339302063,0.4907262921333313,-0.3911896049976349,-0.3124760091304779,0.6563512682914734,0.928503155708313,-0.6719098091125488,0.946106493473053,0.702319860458374,0.3403726816177368,-0.7190880179405212,0.2917483150959015,-0.7644904851913452,0.9628100991249084,0.4206474721431732,-0.44558143615722656,-0.9672186374664307,0.6598025560379028,0.47643211483955383,0.5561770796775818,0.3712882697582245,-0.36183351278305054,-0.7939896583557129,0.39301514625549316,-0.9791231751441956,-0.7119218111038208,0.17154400050640106,0.49292445182800293,-0.044391319155693054,-0.5022702217102051,0.42775845527648926,-0.7908858060836792,0.15842849016189575,-0.3464527428150177,-0.06815345585346222,-0.6528737545013428,-0.8457662463188171,0.2706998884677887,-0.4698350429534912,0.6159835457801819,0.579700767993927,-0.08275951445102692,-0.5312353372573853,0.6295946836471558,-0.7151079773902893,-0.4602707028388977,0.3251723647117615,0.5111592411994934,0.8249071836471558,0.33816373348236084,0.16297145187854767,0.20368638634681702,-0.6493934988975525,-0.7581902146339417,0.7735790610313416,0.47196561098098755,-0.10748262703418732,0.7939162850379944,0.1509392261505127,0.5842358469963074,-0.05638119578361511,0.8583419919013977,0.6294043660163879,0.22440209984779358,-0.8036736845970154,0.4246376156806946,0.6533545255661011,-0.6216084361076355,0.1065131276845932,0.7721655964851379,-0.8856338262557983,-0.9257946014404297,-0.22200027108192444,0.000844220572616905,0.099571093916893,0.6854760050773621,-0.7621583342552185,-0.38532841205596924,-0.6560276746749878,-0.11282013356685638,0.3745887279510498,-0.8450918793678284,-0.6507189869880676,0.7628042101860046,-0.28953537344932556,-0.3797481060028076,0.8847131729125977,0.7058473825454712,0.47311416268348694,-0.10166404396295547,0.6752808094024658,0.8873506188392639,0.6834714412689209,0.8259801268577576,0.7404413223266602,0.6065666675567627,0.48070207238197327,0.3736712634563446,-0.253595769405365,-0.9127187728881836,0.8663365244865417,0.882439374923706,-0.09889926016330719,0.9645036458969116,-0.8030155897140503,0.7513594627380371,-0.19000419974327087,0.6537664532661438,0.9187515377998352,0.6098461151123047,-0.800383985042572,0.5615882873535156,-0.07559498399496078,0.14509990811347961,0.6961334347724915,-0.32785388827323914,0.36420372128486633,-0.057758450508117676,0.48798951506614685,-0.031131094321608543,-0.08771521598100662,-0.8598763942718506,0.4171707332134247,0.1086604967713356,0.03149956092238426,0.641241729259491,-0.6776508092880249,0.8478045463562012,0.515723705291748,-0.3923241198062897,-0.9096614122390747,0.07917828857898712,-0.2778809368610382,-0.8534830212593079,-0.0927843526005745,-0.1977241039276123,0.16568148136138916,-0.9512038230895996,0.03670766204595566,0.9108136892318726,0.1477319896221161,0.30539363622665405,-0.7050888538360596,0.9099668264389038,-0.49326977133750916,0.6052023768424988,0.004538396373391151,-0.7342783212661743,0.047306571155786514,0.3396494388580322,-0.24110381305217743,-0.6909115314483643,-0.15850205719470978,0.6355003118515015,0.1780438870191574,0.7516891360282898,-0.7339579463005066,0.7635491490364075,-0.08038980513811111,0.7032962441444397,-0.270632266998291,-0.47390109300613403,0.6037904620170593,0.07386089116334915,0.19045040011405945,0.24417270720005035,-0.6874961256980896,-0.1794464886188507,0.5320767164230347,-0.0663330927491188,-0.06958585232496262,-0.9505257606506348,0.8732248544692993,-0.9755458831787109,-0.9906177520751953,-0.7038559317588806,-0.8764607310295105,-0.5446853637695312,-0.25804081559181213,-0.846868634223938,-0.19499368965625763,-0.593953549861908,0.9608613848686218,-0.20571835339069366,-0.7908936738967896,-0.6336819529533386,-0.3839634656906128,0.9093872308731079,0.8396366238594055,-0.7636103630065918,0.6916990876197815,0.315847247838974,0.8680893182754517,0.12821145355701447,0.30398818850517273,0.9621102213859558,0.9373974204063416,-0.71066778898239];
	}

	// --- the voices ----------------------------------------------------------

	*bd { |trig, tune = 0.5, attack = 0.5, decay = 0.5, level = 1, accent = 0|
		var t = cal[\bd], k = this.knobs([tune, attack, decay]);
		^this.drum(trig, (
			frequency: exp(t[\f0] + (t[\f1] * k[0])), offset: 0,
			envAmount: 1 + exp(t[\ea0] + (t[\ea1] * k[0])), envDuration: exp(t[\eu0] + (t[\eu1] * k[0])) / 1000,
			tone: exp(t[\n0] + (t[\n1] * k[1])), toneDecay: exp(t[\td]) / 1000,
			decay: exp(t[\d0] + (t[\d1] * k[2])) / 1000, saturation: exp(t[\sat]),
			filter: [\lowpass, exp(t[\lp]), 1]
		)) * this.gain(\bd, level, accent);
	}

	*sd { |trig, tune = 0.5, tone = 0.5, snappy = 0.5, level = 1, accent = 0|
		var t = cal[\sd], k = this.knobs([tune, tone, snappy]);
		^this.drum(trig, (
			frequency: exp(t[\f0] + (t[\f1] * k[0])), offset: 0,
			envAmount: 1 + exp(t[\ea]), envDuration: exp(t[\eu]) / 1000,
			tone: exp(t[\n0] + (t[\n1] * k[2])), toneDecay: exp(t[\td0] + (t[\td1] * k[1])) / 1000,
			decay: exp(t[\dec]) / 1000, saturation: 0,
			filter: [\notch, exp(t[\notch]), 1]
		)) * this.gain(\sd, level, accent);
	}

	*lt { |trig, tune = 0.5, decay = 0.5, level = 1, accent = 0| ^this.tom(\lt, trig, tune, decay, level, accent) }
	*mt { |trig, tune = 0.5, decay = 0.5, level = 1, accent = 0| ^this.tom(\mt, trig, tune, decay, level, accent) }
	*ht { |trig, tune = 0.5, decay = 0.5, level = 1, accent = 0| ^this.tom(\ht, trig, tune, decay, level, accent) }

	*tom { |name, trig, tune, decay, level, accent|
		var t = cal[name], k = this.knobs([tune, decay]);
		^this.drum(trig, (
			frequency: exp(t[\f0] + (t[\f1] * k[0])), offset: if(t[\off].notNil) { exp(t[\off]) } { 0 },
			envAmount: 1 + exp(t[\ea]), envDuration: exp(t[\eu]) / 1000,
			tone: exp(t[\tone]), toneDecay: exp(t[\td]) / 1000,
			decay: exp(t[\d0] + (t[\d1] * k[1])) / 1000, saturation: 0, filter: nil
		)) * this.gain(name, level, accent);
	}

	// ER-99's rim shot: a fixed 200-sample burst (at 48 kHz) rings three
	// band-passes, then a saturation and a high-pass
	*rs { |trig, level = 1, accent = 0|
		var t = cal[\rs], sr = SampleRate.ir, hit = this.hit(trig), src, x;
		src = Duty.ar(1 / 48000, hit[0], Dseq(rimNoise ++ [0], 1)) * this.expRamp(hit[1], 1, 1e-5, exp(t[\dec]) / 1000) * hit[2];
		x = [[t[\f1], 0], [t[\f2], t[\g2]], [t[\f3], t[\g3]]].collect { |b|
			this.biquad(src, \bandpass, exp(b[0]), exp(t[\q]), sr) * exp(b[1])
		}.sum;
		x = this.shape(x * exp(t[\sat]), exp(t[\curve]));
		^this.biquad(x, \highpass, exp(t[\hp]), 1, sr) * 3 * this.gain(\rs, level, accent); // its volume, 3
	}

	// ER-99's clap: noise in five bursts (a sawtooth wobbling their level)
	// through a high-pass and a band-pass, and a band of the same noise with
	// its own decay
	*hc { |trig, level = 1, accent = 0|
		var t = cal[\hc], sr = SampleRate.ir, hit = this.hit(trig), noise = this.noise, levels = [0.1, 0.8, 0.5, 0.3, 0.2];
		var dc = exp(t[\spread]) / 1000, dv = exp(t[\decay]) / 250 * dc, tl = exp(t[\toneLevel]);
		var tcs = [dc / 3 + dv, dc / 2 + dv, dc / 2 + dv, dc / 2 + dv, dc / 2 + (exp(t[\decay]) / 2500)];
		var k = (hit[1] / dc).floor.min(4), burst, tone;
		// burst k at k * dc: straight to its level, then setTargetAtTime
		// towards 1e-6
		burst = Select.ar(k, levels.collect { |l| DC.ar(l - 1e-6) })
			* exp((hit[1] - (k * dc)).neg / Select.ar(k, tcs.collect { |c| DC.ar(c) })) + 1e-6;
		// the sawtooth from -1 at each hit (ER-99's runs free)
		burst = noise * (1 + (exp(t[\depth]).min(1) * ((this.phase(hit[0], exp(t[\mod]) * SampleDur.ir) * 2) - 1))) * burst * hit[2];
		burst = this.biquad(this.biquad(burst, \highpass, exp(t[\hp1]), 1.2, sr), \bandpass, exp(t[\band]), exp(t[\bandQ]), sr);
		tone = this.biquad(noise, \bandpass, exp(t[\tone]), exp(t[\toneQ]), sr)
			* this.expRamp(hit[1], tl, tl / 500, exp(t[\toneDecay]) / 1000) * hit[2];
		^this.biquad(burst + tone, \highpass, exp(t[\hp]), 1, sr) * 1.5 * this.gain(\hc, level, accent); // its volume, 1.5
	}

	// ER-99's hats: one sample (hh.wav) and one sampler for both, so that
	// they choke each other; each its own decay (its 909 knob) and rate.
	// buf an Array, [closed, open]: Rob Roy's takes (loadTakes), as one voice.
	*hats { |trigClosed, trigOpen, buf, chDecay = 0.5, ohDecay = 0.5, level = 1, accent = 0|
		var c = cal[\ch], o = cal[\oh], tc = this.toAr(trigClosed), to = this.toAr(trigOpen), open = SetResetFF.ar(to, tc);
		var pc = exp(c[\p]), po = exp(o[\p]);
		var cd = exp(c[\d0] + (c[\d1] * chDecay.clip(0, 1))) / 1000, od = exp(o[\d0] + (o[\d1] * ohDecay.clip(0, 1))) / 1000;
		buf = buf ?? { this.kitBuf(\hats) };
		if(buf.isArray) { ^this.hatTakes(tc + to, open, buf, chDecay, ohDecay) * 0.5 * this.accentGain(level, accent) };
		^this.sampled(tc + to, buf, cd + ((od - cd) * open), pc + ((po - pc) * open)) * 0.5 * this.accentGain(level, accent);
	}

	// the cymbals: crash.wav and ride.wav, TUNE their rate. buf an Array:
	// Rob Roy's takes (loadTakes)
	*cr { |trig, buf, tune = 0.5, level = 1, accent = 0| ^this.cymbal(\cr, trig, buf, tune, level, accent) }
	*rd { |trig, buf, tune = 0.5, level = 1, accent = 0| ^this.cymbal(\rd, trig, buf, tune, level, accent) }

	*cymbal { |name, trig, buf, tune, level, accent|
		var t = cal[name];
		buf = buf ?? { this.kitBuf(name) };
		if(buf.isArray) { ^this.cymbalTakes(name, trig, buf, tune) * 0.5 * this.accentGain(level, accent) };
		^this.sampled(trig, buf, exp(t[\dec]) / 1000, exp(t[\p0] + (t[\p1] * tune.clip(0, 1)))) * 0.5 * this.accentGain(level, accent);
	}

	// --- Rob Roy's takes -------------------------------------------------------
	// Jason Baker's (Rob Roy Recordings, 1995) TR-909 set: TR909all.zip from
	// machines.hyperreal.org, unzipped in `dir`; not part of this. Returns
	// (ch: [6 buffers], oh: [6], cr: [6], rd: [5]); s.sync before use.
	*loadTakes { |server, dir, names = #[\ch, \oh, \cr, \rd]|
		var out = ();
		names.do { |name| var r = cal[\takes][name]; out[name] = r[\steps].collect { |s| Buffer.read(server, dir +/+ r[\file] ++ s ++ ".WAV") } };
		^out
	}

	// The samples played when buf is nil: ER-99's crash (closer to the 909
	// than Rob Roy's); Rob Roy's hats and ride if `takesDir` is given (closer
	// than ER-99's), else ER-99's. ER-99's are read from `samplesDir`, by
	// default ../samples next to this file. Returns the kit; s.sync before use.
	*load { |server, takesDir, samplesDir|
		var dir = samplesDir ?? { this.filenameSymbol.asString.dirname.dirname +/+ "samples" };
		var read = { |f| Buffer.read(server, dir +/+ f) }, t;
		kit = (cr: read.("crash.wav"));
		if(takesDir.notNil) {
			t = this.loadTakes(server, takesDir, [\ch, \oh, \rd]);
			kit[\hats] = [t[\ch], t[\oh]]; kit[\rd] = t[\rd];
		} {
			kit[\hats] = read.("hh.wav"); kit[\rd] = read.("ride.wav");
		};
		^kit
	}
	*kitBuf { |name|
		if(kit.isNil) { Error("ER99: no samples; call ER99.load first, or pass buf").throw };
		^kit[name]
	}

	// The hats: at each hit, the take at or above the (latched) decay knob,
	// shortened to a -20 dB time between its neighbours'. Closed and open are
	// one voice, as on the 909; each set through its own low-pass.
	*hatTakes { |trig, open, bufs, chDecay, ohDecay|
		var hit = this.hit(trig);
		^[[\ch, bufs[0], chDecay, 1 - open], [\oh, bufs[1], ohDecay, open]].collect { |s|
			var c = cal[(s[0] ++ "rr").asSymbol], r = cal[\takes][s[0]];
			var k = this.warp(Latch.ar(this.arOf(s[2]), hit[0]).clip(0, 1), c[\w]);
			var h = this.hatTake(r, k);
			this.biquad(this.takes(hit, s[1], h[0], exp(c[\p]), h[1], r[\fade] / 1000, s[3]), \lowpass, exp(c[\lp]), -3.0103, SampleRate.ir);
		}.sum;
	}
	// [the take, the extra decay in seconds] for a hat at knob k (voices.mjs's hatTake)
	*hatTake { |r, k|
		var knobs = r[\knobs], t20 = r[\t20], lnT20 = t20.log;
		var take = knobs.drop(-1).sum { |kj| (k - 1e-4) > kj }, lower = (take - 1).max(0);
		var kl = this.pick(knobs, lower), kt = this.pick(knobs, take);
		var f = ((k - kl) / (kt - kl).max(1e-9)).clip(0, 1) * (take > 0);
		var lnT = ((1 - f) * this.pick(lnT20, lower)) + (f * this.pick(lnT20, take));
		var beta = (20 / exp(lnT)) - (20 / this.pick(t20, take));
		^[take, (0.1 / beta.max(1e-12)).min(1e6)]
	}
	// The cymbals: at each hit, the clock for the (latched) tune knob, the take
	// whose clock is nearest, replayed at the ratio; then a low-pass
	*cymbalTakes { |name, trig, bufs, tune|
		var c = cal[(name ++ "rr").asSymbol], r = cal[\takes][name], clock = r[\clock], hit = this.hit(trig);
		var k = this.warp(Latch.ar(this.arOf(tune), hit[0]).clip(0, 1), c[\w]);
		var lnR = c[\a] + (c[\s] * this.pwl(r[\knobs], clock, k));
		var take = clock.drop(-1).collect { |v, j| (v + clock[j + 1]) / 2 }.sum { |m| lnR > m };
		var rate = exp(lnR - this.pick(clock, take));
		^this.biquad(this.takes(hit, bufs, take, rate, 1e6, r[\fade] / 1000, 1), \lowpass, exp(c[\lp]), -3.0103, SampleRate.ir);
	}
	// One PlayBuf a take; only the chosen one is restarted and heard. Silent
	// past the take's end, faded out over its last `fade` seconds.
	*takes { |hit, bufs, take, rate, decay, fade, on|
		var t = hit[1];
		^bufs.collect { |b, j|
			var sel = ((take - j).abs < 0.5) * on;
			var left = BufFrames.kr(b) - (t * BufSampleRate.kr(b) * rate);
			PlayBuf.ar(1, b, BufRateScale.kr(b) * rate, hit[0] * sel, 0, 0) * sel * (left / (fade * BufSampleRate.kr(b) * rate)).clip(0, 1);
		}.sum * this.expRamp(t, 1, 1e-5, decay) * hit[2];
	}
	// the knob bent (voices.mjs's warp); piecewise linear through (xs, ys);
	// a[i] for a signal i; a control as audio
	*warp { |k, w| ^(k + (w * k * (1 - k))).clip(0, 1) }
	*pwl { |xs, ys, x| ^xs.drop(-1).collect { |x0, j| ((ys[j + 1] - ys[j]) / (xs[j + 1] - x0)) * (x - x0).clip(0, xs[j + 1] - x0) }.sum + ys[0] }
	*pick { |a, i| ^a.sum { |v, j| v * ((i - j).abs < 0.5) } }
	*arOf { |x| ^if(x.rate == \audio) { x } { K2A.ar(x) } }

	// --- ER-99's parts ---------------------------------------------------------

	// A hit: [the trigger at audio rate, the time since the last hit (0 at
	// its sample), 1 from the first hit on]. ER-99 schedules its ramps at
	// each hit; here they are computed from that time, as the model does (an
	// EnvGen jumps a sample late).
	*hit { |trig| var t = this.toAr(trig); ^[t, Sweep.ar(t, 1), SetResetFF.ar(t)] }
	*toAr { |t| ^if(t.rate == \audio) { t } { T2A.ar(t) } }
	*noise { ^if(noiseFunc.notNil) { noiseFunc.value } { WhiteNoise.ar } }

	// exponentialRampToValueAtTime: v0 at the hit, v1 at dur, then held
	*expRamp { |t, v0, v1, dur| ^v0 * ((v1 / v0) ** (t / dur.max(1e-6)).min(1)) }

	// a phase 0..1 from 0 at the hit, at `rate` cycles a sample: Phasor gives
	// resetPos plus the rate at its reset sample
	*phase { |trig, rate| ^(Phasor.ar(trig, rate, 0, 1) - Latch.ar(rate, trig)).frac }

	*knobs { |ks| ^ks.collect { |v| v.clip(0, 1) } }
	*accentGain { |level, accent| ^level * (1 + ((globalAccent - 1) * accent.clip(0, 1))) }
	*gain { |name, level, accent| ^cal[\gain][name] * this.accentGain(level, accent) }

	// a triangle from a phase 0..1, rising through 0 at phase 0 (WebAudio's)
	*tri { |ph| ^1 - ((4 * (ph + 0.25).frac) - 2).abs }

	// makeDistortionCurve(amount), WebAudio's WaveShaper without its table
	*shape { |x, amount| var v = x.clip2(1); ^((pi + amount) * v) / (pi + (amount * v.abs)) }

	// instrument.ts: a triangle swept down to its pitch, into a gain that
	// rises in 5 ms and decays; white noise (and a second, offset triangle)
	// into a gain that decays; both through the output gain and a filter.
	// The oscillators restart at each hit (ER-99's run free).
	*drum { |trig, p|
		var sr = SampleRate.ir, hit = this.hit(trig), t = hit[1], f = p[\frequency], amt = p[\envAmount], dur = p[\envDuration];
		var vol = 0.5, osc, noise, amp, x;
		var sweep = { |from| this.tri(this.phase(hit[0], this.expRamp(t, from, f, dur) * SampleDur.ir)) };
		osc = sweep.(f * amt);
		if(p[\saturation] != 0) { osc = this.shape(osc * p[\saturation], 2) };
		// the input gain: up to `vol` in 5 ms, then down to 1e-5 at `decay`
		amp = vol * (t / 0.005).min(this.expRamp((t - 0.005).max(0), 1, 1e-5 / vol, (p[\decay] - 0.005).max(0.001))) * hit[2];
		noise = this.noise;
		if(p[\offset].isNumber.not or: { p[\offset] > 0 }) { noise = noise + sweep.((f + p[\offset]) * amt) };
		noise = noise * this.expRamp(t, p[\tone], 1e-5, p[\toneDecay]) * hit[2];
		x = ((osc * amp) + noise) * vol;
		^if(p[\filter].isNil) { x } { this.biquad(x, p[\filter][0], p[\filter][1], p[\filter][2], sr) };
	}

	// the sampler: the sample from its start at `pitch`, its gain decaying to
	// 1e-5 over `decay`; silent past the sample's end, as ER-99's buffer
	// source stops (PlayBuf would hold the last value)
	*sampled { |trig, buf, decay, pitch|
		var hit = this.hit(trig);
		var playing = (hit[1] * BufSampleRate.kr(buf) * pitch) < BufFrames.kr(buf);
		^PlayBuf.ar(1, buf, BufRateScale.kr(buf) * pitch, hit[0], 0, 0) * this.expRamp(hit[1], 1, 1e-5, decay) * hit[2] * playing;
	}

	// BiquadFilterNode: the Audio EQ Cookbook; Q in dB for lowpass and
	// highpass, as is for bandpass and notch
	*biquad { |in, type, f0, q, sr|
		var w = 2pi * f0.min(sr * 0.49) / sr, c = cos(w), s = sin(w), al, b, a0;
		al = if(type == \lowpass or: { type == \highpass }) { s / (2 * (10 ** (q / 20))) } { s / (2 * q) };
		b = switch(type,
			\lowpass, { [(1 - c) / 2, 1 - c, (1 - c) / 2] },
			\highpass, { [(1 + c) / 2, (1 + c).neg, (1 + c) / 2] },
			\bandpass, { [al, 0, al.neg] },
			\notch, { [1, -2 * c, 1] });
		a0 = 1 + al;
		^SOS.ar(in, b[0] / a0, b[1] / a0, b[2] / a0, 2 * c / a0, (al - 1) / a0);
	}
}
