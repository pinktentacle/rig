// IO808: the drum voices of iO-808 (Vincent Riemer's browser TR-808, MIT), as
// pseudo-UGens: its WebAudio graph, node for node, with its parameters
// calibrated to Lemus's TR-808 (../tr808, the circuit fitted to a real unit),
// over a grid of each voice's knobs and accents. See README.md for what was
// measured.
//
//   IO808.bd(trig, tone, decay, level, accent)
//   IO808.sd(trig, tone, snappy, level, accent)
//   IO808.lt(trig, tuning, level, accent, conga)   also IO808.mt, IO808.ht
//   IO808.rs(trig, level, accent, claves)
//   IO808.cp(trig, level, accent, maracas)
//   IO808.cb(trig, level, accent)
//   IO808.cy(trig, tone, decay, level, accent)
//   IO808.hats(trigClosed, trigOpen, ohDecay, chLevel, ohLevel, accent)
//
// trig     a trigger (kr or ar; at audio rate, at its sample): a hit; a new
//          hit restarts the voice
// knobs    the panel's, as dial marks 0..1 (its 0..10 / 10), as TR808.ar's
// level    the voice's LEVEL knob, 0..1 (0.8 by default, as TR808.ar's),
//          with the 808's law (Lemus's)
// accent   0 an unaccented hit; on an accented hit, the ACCENT knob's mark
//          (0..1). Latched at each hit: give a constant, or an audio-rate
//          signal (a control-rate one is read at the block's first sample
//          only through K2A's ramp)
// conga claves maracas   the switches: 0 the tom, the rim shot, the clap; 1
//          the conga, the claves, the maracas. A number builds that voice
//          alone; a signal builds both and mixes them by it
// hats     the closed and the open hat share their oscillators; a closed hat
//          chokes the open one, as the 808's does
//
// Mono out, scaled as TR808.ar's master out at MASTER VOLUME 0.7 (volts /
// 10): IO808.bd(trig) is within 2 dB of TR808.ar(trig, TR808.bits([\bd])),
// and so is each voice at its defaults.
// Plain SuperCollider, no plugin. The filters are WebAudio's BiquadFilterNode
// (the Audio EQ Cookbook, with its Q in dB for low- and high-pass) as SOS
// with the coefficients computed in the graph, so that tools/model.mjs
// computes the same signal.
//
// MIT, as iO-808: see LICENSE.

IO808 {
	classvar <cal;
	// a function making the voices' white noise, for tests
	// (tools/page-check.mjs); nil: WhiteNoise
	classvar <>noiseFunc;
	// the accents the level tables hold
	const <accents = #[0, 0.25, 0.5, 0.75, 1];
	// the six metal oscillators and the cowbell's two (of those six), as
	// Lemus's fitted unit has them
	const <metalHz = #[198.83, 287.82, 378.58, 486.39, 558.3, 823.6];
	const <cowbellHz = #[823.6, 558.3];

	*initClass {
		// --- calibration: written by tools/write-sc.mjs from calibration/*.json ---
		cal = (
			bd: (f0: 3.962037415, fu: 0.1351352585, fa: 4.913563857, fau: 0.9489258239, fd: 2.298610753, at: -2.123253664, d0: 4.241495417, d1: 0.9789265624, du: -0.2096921473, c0: 0.4416078004, cu: -0.2031663792, l0: 6.334452318, l1: 2.663322711, dr: -0.4874567841,
				gain0: -2.786698452, gainK: [0.1160872652, 1.035063733], accentDb: [0, 2.890597444, 5.310141573, 7.180245166, 8.801947063], accentU: [0, 0.3211, 0.5911, 0.8128, 1],
				levelDb: [-200, -31.861, -25.91, -22.455, -20.021, -18.145, -16.62, -15.338, -14.233, -13.262, -12.397, -8.738, -6.228, -4.289, -2.68, -1.275, 0, 1.192, 2.337, 3.46, 4.585]),
			sd: (f1: 5.221848437, f2: 5.277082411, o1: 0.3570433083, o2: -0.6366228586, ou: -0.3062120439, od: 4.201013274, n0: -1.577947819, n1: 1.038559799, n2: 0.4169813876, nu: -0.1715953142, nd: 4.836939855, p0: 6.880631232, p1: 0.6183645952,
				gain0: -4.303837896, gainK: [-0.4642264941, 1.164878713], accentDb: [0, 5.322022844, 8.848571799, 11.43759006, 13.42947524], accentU: [0, 0.4113, 0.6771, 0.8735, 1],
				levelDb: [-200, -31.148, -25.202, -21.713, -19.38, -17.426, -15.871, -14.735, -13.325, -12.495, -11.369, -7.797, -5.331, -3.901, -2.231, -0.932, 0, 0.79, 1.44, 2.06, 2.963]),
			lt: (f0: 4.372461457, f1: 0.2568769296, fu: 0.003695839857, d0: 5.082514946, du: 0.3587625074, n0: -2.124353668, nu: 0.3226580675, nd: 6.451673379, lp: 8.625427342, c0: -2.934602266,
				gain0: -3.579377741, gainK: [0.6112779233], accentDb: [0, 4.934631463, 8.271241805, 10.70027422, 12.15264583], accentU: [0, 0.3888, 0.6555, 0.8463, 1],
				levelDb: [-200, -31.768, -25.778, -22.244, -19.745, -17.866, -16.358, -15.04, -13.887, -12.919, -12.022, -8.234, -5.691, -3.797, -2.285, -1.057, 0, 0.917, 1.696, 2.376, 3.046]),
			mt: (f0: 4.810748694, f1: 0.2225109836, fu: -0.004078545207, d0: 5.179601928, du: 0.01090178846, n0: -1.172138804, nu: -0.3528849129, nd: 5.797742122, lp: 9.234877712, c0: -1.370803504,
				gain0: -3.732425082, gainK: [0.596815841], accentDb: [0, 5.237840563, 8.676494205, 11.27571488, 13.05322377], accentU: [0, 0.3921, 0.6491, 0.8414, 1],
				levelDb: [-200, -31.784, -25.75, -22.319, -19.827, -17.912, -16.379, -14.998, -13.893, -12.878, -11.991, -8.261, -5.801, -3.846, -2.331, -1.088, 0, 0.898, 1.687, 2.316, 3.032]),
			ht: (f0: 5.130337707, f1: 0.2342631203, fu: 0.008466666561, d0: 4.732837737, du: 0.2270283334, n0: -2.931177051, nu: 0.346186121, nd: 7.687145902, lp: 6.300843136, c0: 0.2625638983,
				gain0: -3.607370662, gainK: [0.6067000346], accentDb: [0, 4.888823172, 8.117666847, 10.51450972, 11.95680465], accentU: [0, 0.3922, 0.6548, 0.8435, 1],
				levelDb: [-200, -31.775, -25.82, -22.255, -19.765, -17.93, -16.335, -14.982, -13.848, -12.867, -11.949, -8.318, -5.686, -3.801, -2.324, -1.115, 0, 0.879, 1.725, 2.388, 3.001]),
			lc: (f0: 5.219584308, f1: 0.1891547667, fu: 0.0003329497855, d0: 5.411521571, du: 0.03846736114, c0: -1.14642238,
				gain0: -3.612484053, gainK: [0.5664249613], accentDb: [0, 4.48900056, 7.940821923, 10.71273001, 12.89349431], accentU: [0, 0.3442, 0.6107, 0.8245, 1],
				levelDb: [-200, -31.731, -25.738, -22.243, -19.772, -17.861, -16.305, -14.993, -13.861, -12.865, -11.977, -8.231, -5.7, -3.804, -2.297, -1.053, 0, 0.91, 1.707, 2.415, 3.05]),
			mc: (f0: 5.522808075, f1: 0.2443905871, fu: 0.001369520216, d0: 4.971047675, du: 0.2351304403, c0: -1.467795577,
				gain0: -4.141944685, gainK: [0.6196053802], accentDb: [0, 4.309994722, 7.578074544, 10.12542538, 12.17910354], accentU: [0, 0.3535, 0.6224, 0.8315, 1],
				levelDb: [-200, -31.704, -25.711, -22.217, -19.746, -17.835, -16.279, -14.968, -13.836, -12.84, -11.953, -8.208, -5.681, -3.789, -2.286, -1.048, 0, 0.904, 1.695, 2.397, 3.024]),
			hc: (f0: 5.911238039, f1: 0.2326482064, fu: 0.006006892707, d0: 4.94242576, du: 0.1601286907, c0: -0.9087401681,
				gain0: -3.796539867, gainK: [0.570609715], accentDb: [0, 3.782845725, 6.778444363, 9.229176277, 11.27063034], accentU: [0, 0.3334, 0.5999, 0.8183, 1],
				levelDb: [-200, -31.651, -25.66, -22.166, -19.695, -17.785, -16.23, -14.919, -13.787, -12.792, -11.905, -8.166, -5.645, -3.759, -2.266, -1.037, 0, 0.892, 1.671, 2.36, 2.974]),
			rs: (fr: 6.111268544, q: -0.6342370654, ft: 7.435017887, hp1: 7.416887732, ca: 0.4110121605, cu: 0.3460773532, cd: 4.326853816, sd: 2.256094237, su: 0.6013449988, dr: 0.8401509369, hp2: 6.284145782,
				gain0: -3.04937855, gainK: [], accentDb: [0, 4.621712205, 7.420010885, 9.265677737, 10.75774737], accentU: [0, 0.4229, 0.6863, 0.8599, 1],
				levelDb: [-200, -31.751, -25.76, -22.266, -19.794, -17.884, -16.327, -15.016, -13.883, -12.887, -11.999, -8.25, -5.717, -3.817, -2.306, -1.058, 0, 0.915, 1.719, 2.432, 3.073]),
			cl: (ft: 7.799976363, bp: 6.399963291, q: -2.999699743, cd: 4.436943524, cu: -0.008785108808,
				gain0: -2.538612172, gainK: [], accentDb: [0, 4.448121941, 7.318020116, 9.323954533, 9.988799449], accentU: [0, 0.4453, 0.7326, 0.9335, 1],
				levelDb: [-200, -31.743, -25.756, -22.264, -19.793, -17.883, -16.327, -15.016, -13.883, -12.887, -11.999, -8.251, -5.718, -3.818, -2.307, -1.058, 0, 0.915, 1.719, 2.433, 3.073]),
			cp: (bp: 7.383043755, q: 0.1653599911, saw: 1.14862132, ra: -1.444510251, ru: 0.1200275157, rd: 5.191141034, rdu: 0.2520069676, rat: -2.004450712,
				gain0: -0.3913807332, gainK: [], accentDb: [0, 0.323900161, 1.498972067, 2.162899553, 2.861014993], accentU: [0, 0.3095, 0.5375, 0.8105, 1],
				levelDb: [-200, -31.657, -25.625, -21.976, -19.904, -17.698, -16.162, -14.813, -13.772, -12.759, -12.063, -8.202, -5.72, -3.81, -2.35, -1.132, 0, 0.597, 1.422, 1.928, 2.854]),
			ma: (hp: 8.840390243, at: 0.1718214319, d: 2.483616658, du: 0.3614250119,
				gain0: -1.938326563, gainK: [], accentDb: [0, 1.169509957, 1.633996252, 2.09847412, 2.181553075], accentU: [0, 0.4629, 0.7054, 0.8652, 1],
				levelDb: [-200, -28.959, -22.906, -19.473, -17.11, -15.342, -13.617, -12.521, -11.351, -10.414, -9.728, -6.128, -3.909, -2.61, -1.449, -0.549, 0, 0.732, 0.863, 1.103, 1.493]),
			cb: (bp: 7.048628153, q: 0.5903900483, sa: 1.563016209, su: 0.00317571734, sd: 3.065099421, lat: 2.559328976, ld: 6.641941354, ldu: 0.0578430306,
				gain0: -2.965785718, gainK: [], accentDb: [0, 2.981831751, 5.183461177, 5.473540774, 5.473814149], accentU: [0, 0.5447, 0.947, 0.9998, 1],
				levelDb: [-200, -32.085, -26.087, -22.589, -20.114, -18.2, -16.64, -15.324, -14.187, -13.187, -12.294, -8.515, -5.944, -3.998, -2.434, -1.126, 0, 0.989, 1.874, 2.675, 3.41]),
			cy: (bp1: 7.679844748, q1: -0.2615009061, hp1: 8.87578237, bp2: 8.328721164, q2: -0.8300187974, hp2: 9.169277827, hp3: 8.933123578, la0: -0.3060635709, la1: -1.498354137, lau: 0.03167962677, ha0: -1.579101724, ha1: 0.5885703879, hau: -0.3665813416, ld0: 7.481621138, ld1: 1.385968399, ldu: 0.200742853, md: 6.418425764, hd: 6.205775836,
				gain0: -1.919353459, gainK: [0.4617854469, -0.08958454771], accentDb: [0, 3.961232336, 6.592428387, 6.933609253, 6.930888699], accentU: [0, 0.5723, 0.9518, 1, 1],
				levelDb: [-200, -30.167, -24.126, -20.741, -18.22, -16.307, -14.711, -13.486, -12.45, -11.476, -10.542, -6.927, -4.599, -3.021, -1.775, -0.788, 0, 0.656, 1.201, 1.68, 2.078]),
			oh: (bp: 8.913312319, q: 0.7413990881, hp: 8.817965774, at: -1.752042721, d0: 4.893142435, d1: 1.763137538, du: 0.0764983587,
				gain0: -2.072566665, gainK: [-0.196474817], accentDb: [0, 2.667047206, 4.528735043, 4.768026312, 4.768076734], accentU: [0, 0.5518, 0.9493, 1, 1],
				levelDb: [-200, -30.183, -24.194, -20.706, -18.244, -16.345, -14.803, -13.508, -12.395, -11.42, -10.555, -6.973, -4.653, -2.997, -1.75, -0.778, 0, 0.635, 1.16, 1.601, 1.974]),
			ch: (bp: 9.334632241, q: -0.5037920587, hp: 8.93633219, at: -2.022198174, d0: 3.9548161, du: 0.333322066,
				gain0: -2.907732549, gainK: [], accentDb: [0, 1.587012266, 2.694757676, 2.841791598, 2.841845935], accentU: [0, 0.5537, 0.9489, 1, 1],
				levelDb: [-200, -29.191, -23.207, -19.726, -17.273, -15.385, -13.856, -12.576, -11.48, -10.524, -9.679, -6.234, -4.071, -2.576, -1.482, -0.651, 0, 0.52, 0.945, 1.297, 1.593]),
			choke: 54.61
		);
		// --- end of calibration ---
	}

	// --- the voices ----------------------------------------------------------

	// a sine swept down from f0 + famt to f0 and the click into a VCA, then
	// a low-pass, the soft clipper and the output level
	*bd { |trig, tone = 0.5, decay = 0.5, level = 0.8, accent = 0|
		var t = cal[\bd], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var k = this.knobs([tone, decay]), acc = this.held(accent, hit[0]), u = this.u(\bd, acc);
		var f = this.expoFrom(time, 0.00011, exp(t[\fd]) / 1000, exp(t[\f0] + (t[\fu] * u)), exp(t[\fa] + (t[\fau] * u)));
		var osc = sin(2pi * this.phase(hit[0], f * SampleDur.ir));
		var click = this.biquad(this.pulse(time, on), \lowpass, 5000, 1, sr) * exp(t[\c0] + (t[\cu] * u));
		var amp = this.lin(time, exp(t[\at]) / 1000, exp(t[\d0] + (t[\d1] * k[1]) + (t[\du] * u)) / 1000, 1);
		var x = this.biquad((osc + click) * amp * on, \lowpass, exp(t[\l0] + (t[\l1] * k[0])), 1, sr);
		^this.softClip(x, exp(t[\dr])) * this.gain(\bd, k, level, acc);
	}

	// two sines into one VCA, a high-passed white noise into another
	*sd { |trig, tone = 0.5, snappy = 0.5, level = 0.8, accent = 0|
		var t = cal[\sd], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var k = this.knobs([tone, snappy]), acc = this.held(accent, hit[0]), u = this.u(\sd, acc);
		var osc = sin(2pi * this.phase(hit[0], exp(t[\f1]) * SampleDur.ir)) + sin(2pi * this.phase(hit[0], exp(t[\f2]) * SampleDur.ir));
		var oamt = exp((t[\o1] * k[0]) + (t[\o2] * k[1]) + (t[\ou] * u));
		var namt = exp(t[\n0] + (t[\n1] * k[1]) + (t[\n2] * k[0]) + (t[\nu] * u));
		var nz = this.biquad(this.noise, \highpass, exp(t[\p0] + (t[\p1] * k[0])), 1, sr);
		var x = (osc * this.lin(time, 0.0001, exp(t[\od]) / 1000, oamt)) + (nz * this.lin(time, 0.0001, exp(t[\nd]) / 1000, namt));
		^x * on * this.gain(\sd, k, level, acc);
	}

	*lt { |trig, tuning = 0.5, level = 0.8, accent = 0, conga = 0| ^this.switched(conga, { this.tom(\lt, trig, tuning, level, accent) }, { this.tom(\lc, trig, tuning, level, accent) }) }
	*mt { |trig, tuning = 0.5, level = 0.8, accent = 0, conga = 0| ^this.switched(conga, { this.tom(\mt, trig, tuning, level, accent) }, { this.tom(\mc, trig, tuning, level, accent) }) }
	*ht { |trig, tuning = 0.5, level = 0.8, accent = 0, conga = 0| ^this.switched(conga, { this.tom(\ht, trig, tuning, level, accent) }, { this.tom(\hc, trig, tuning, level, accent) }) }

	// a sine into a VCA; the toms add a low-passed pink noise in their own
	// VCA (the congas have none); the click straight to the output
	*tom { |name, trig, tuning, level, accent|
		var t = cal[name], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var k = this.knobs([tuning]), acc = this.held(accent, hit[0]), u = this.u(name, acc);
		var f = exp(t[\f0] + (t[\f1] * k[0]) + (t[\fu] * u));
		var x = sin(2pi * this.phase(hit[0], f * SampleDur.ir)) * this.lin(time, 0.0001, exp(t[\d0] + (t[\du] * u)) / 1000, 1);
		var click = this.biquad(this.pulse(time, on), \lowpass, 5000, 1, sr) * exp(t[\c0]);
		if(t[\n0].notNil) {
			x = x + (this.biquad(this.pink, \lowpass, exp(t[\lp]), 1, sr) * this.lin(time, 0.0001, exp(t[\nd]) / 1000, exp(t[\n0] + (t[\nu] * u))));
		};
		^((x * on) + click) * this.gain(name, k, level, acc);
	}

	*rs { |trig, level = 0.8, accent = 0, claves = 0| ^this.switched(claves, { this.rim(trig, level, accent) }, { this.clave(trig, level, accent) }) }

	// a band-passed sine and a high-passed triangle (in its VCA) into the
	// swing VCA (a half-wave rectifier, the soft clipper, its envelope), then
	// a high-pass
	*rim { |trig, level, accent|
		var t = cal[\rs], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var acc = this.held(accent, hit[0]), u = this.u(\rs, acc), fr = exp(t[\fr]);
		var x = this.biquad(sin(2pi * this.phase(hit[0], fr * SampleDur.ir)), \bandpass, fr, exp(t[\q]), sr);
		var cl = this.biquad(this.tri(this.phase(hit[0], exp(t[\ft]) * SampleDur.ir)), \highpass, exp(t[\hp1]), 1, sr);
		x = x + (cl * this.expo(time, 0.00011, exp(t[\cd]) / 1000, t[\ca] + (t[\cu] * u)) * on);
		x = this.softClip(x.clip(0, 1), exp(t[\dr])) * this.lin(time, 0.00011, exp(t[\sd] + (t[\su] * u)) / 1000, 1.7) * on;
		^this.biquad(x, \highpass, exp(t[\hp2]), 1, sr) * this.gain(\rs, [], level, acc);
	}

	// the triangle band-passed into its VCA
	*clave { |trig, level, accent|
		var t = cal[\cl], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var acc = this.held(accent, hit[0]), u = this.u(\cl, acc);
		var x = this.biquad(this.tri(this.phase(hit[0], exp(t[\ft]) * SampleDur.ir)), \bandpass, exp(t[\bp]), exp(t[\q]), sr);
		^x * this.expo(time, 0.00011, exp(t[\cd] + (t[\cu] * u)) / 1000, 0.7.log) * on * this.gain(\cl, [], level, acc);
	}

	*cp { |trig, level = 0.8, accent = 0, maracas = 0| ^this.switched(maracas, { this.clap(trig, level, accent) }, { this.maracas(trig, level, accent) }) }

	// a band-passed white noise into the sawtooth's VCA (four ramps down from
	// 1, 0.5, 0 and -0.5) and the "reverb"'s
	*clap { |trig, level, accent|
		var t = cal[\cp], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var acc = this.held(accent, hit[0]), u = this.u(\cp, acc), s = exp(t[\saw]) / 1000;
		var k = [1, 2, 3, 4].collect { |j| time >= (j * s) }.sum;
		var saw = ((1 - (k * 0.5)) * (k < 4)) * ((k + 1) - (time / s));
		var x = this.biquad(this.noise, \bandpass, exp(t[\bp]), exp(t[\q]), sr);
		var rev = this.lin(time, exp(t[\rat]) / 1000, exp(t[\rd] + (t[\rdu] * u)) / 1000, exp(t[\ra] + (t[\ru] * u)));
		^x * (saw + rev) * on * this.gain(\cp, [], level, acc);
	}

	// a high-passed white noise into its VCA
	*maracas { |trig, level, accent|
		var t = cal[\ma], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var acc = this.held(accent, hit[0]), u = this.u(\ma, acc);
		var x = this.biquad(this.noise, \highpass, exp(t[\hp]), 1, sr);
		^x * this.lin(time, exp(t[\at]) / 1000, exp(t[\d] + (t[\du] * u)) / 1000, 0.5) * on * this.gain(\ma, [], level, acc);
	}

	// two squares into a short and a long VCA, then a band-pass
	*cb { |trig, level = 0.8, accent = 0|
		var t = cal[\cb], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var acc = this.held(accent, hit[0]), u = this.u(\cb, acc);
		var env = this.lin(time, 0.00011, exp(t[\sd]) / 1000, 0.125 * exp(t[\sa] + (t[\su] * u)))
			+ this.expo(time, exp(t[\lat]) / 1000, exp(t[\ld] + (t[\ldu] * u)) / 1000, 0.125.log);
		^this.biquad(this.squares(cowbellHz, 1) * env * on, \bandpass, exp(t[\bp]), exp(t[\q]), sr) * this.gain(\cb, [], level, acc);
	}

	// the six squares into two band-passes; the low band and two VCAs on the
	// high one, each through its high-pass
	*cy { |trig, tone = 0.5, decay = 0.5, level = 0.8, accent = 0|
		var t = cal[\cy], sr = SampleRate.ir, hit = this.hit(trig), time = hit[1], on = hit[2];
		var k = this.knobs([tone, decay]), acc = this.held(accent, hit[0]), u = this.u(\cy, acc);
		var s = this.squares(metalHz, 0.3);
		var lo = this.biquad(s, \bandpass, exp(t[\bp1]), exp(t[\q1]), sr), hi = this.biquad(s, \bandpass, exp(t[\bp2]), exp(t[\q2]), sr);
		var low = lo * this.expo(time, 0.0001, exp(t[\ld0] + (t[\ld1] * k[1]) + (t[\ldu] * u)) / 1000, t[\la0] + (t[\la1] * k[0]) + (t[\lau] * u));
		var mid = hi * this.expo(time, 0.0001, exp(t[\md]) / 1000, 0.333.log);
		var high = hi * this.expo(time, 0.0001, exp(t[\hd]) / 1000, t[\ha0] + (t[\ha1] * k[0]) + (t[\hau] * u));
		^(this.biquad(low * on, \highpass, exp(t[\hp1]), 1, sr) + this.biquad(mid * on, \highpass, exp(t[\hp2]), 1, sr)
			+ this.biquad(high * on, \highpass, exp(t[\hp3]), 1, sr)) * this.gain(\cy, k, level, acc);
	}

	// the six squares (one bank for both), then for each hat a band-pass,
	// its VCA, a high-pass and its level. A closed hat chokes the open one:
	// a linear ramp to 0, as iO-808 silences a voice hit again
	*hats { |trigClosed, trigOpen, ohDecay = 0.5, chLevel = 0.8, ohLevel = 0.8, accent = 0|
		var tc = this.toAr(trigClosed), to = this.toAr(trigOpen), sr = SampleRate.ir, s = this.squares(metalHz, 0.3);
		var choke = max(SetResetFF.ar(to, tc), (1 - (Sweep.ar(tc, 1) / (cal[\choke] / 1000))).max(0));
		^[[\ch, tc, [], chLevel, 1], [\oh, to, [ohDecay], ohLevel, choke]].collect { |h|
			var t = cal[h[0]], hit = this.hit(h[1]), time = hit[1], on = hit[2];
			var k = this.knobs(h[2]), acc = this.held(accent, hit[0]), u = this.u(h[0], acc);
			var dec = exp(t[\d0] + (if(k.size > 0) { t[\d1] * k[0] } { 0 }) + (t[\du] * u)) / 1000;
			var x = this.biquad(s, \bandpass, exp(t[\bp]), exp(t[\q]), sr) * this.lin(time, exp(t[\at]) / 1000, dec, 1) * on;
			this.biquad(x, \highpass, exp(t[\hp]), 1, sr) * h[4] * this.gain(h[0], k, h[3], acc);
		}.sum;
	}

	// --- the level ---------------------------------------------------------------

	// exp(g0 + sum of g_i knob_i), the LEVEL knob's law and the accent's
	*gain { |name, k, level, acc|
		var c = cal[name], lv = level.clip(0, 1);
		var law = this.pwl((0..20) / 20, c[\levelDb], lv).dbamp;
		var g = exp(c[\gainK].collect { |gi, i| gi * k[i] }.inject(c[\gain0], { |a, b| a + b }));
		law = if(lv.isNumber) { if(lv > 0) { law } { 0 } } { law * (lv > 0) };
		^g * law * this.pwl(accents, c[\accentDb], acc).dbamp;
	}
	// the accent as the voice's level answers it: 0 unaccented, 1 at ACCENT 10
	*u { |name, acc| ^this.pwl(accents, cal[name][\accentU], acc) }

	// --- iO-808's parts ----------------------------------------------------------

	// A hit: [the trigger at audio rate, the time since the last hit (0 at
	// its sample), 1 from the first hit on]. iO-808 schedules its ramps at
	// each hit; here they are computed from that time, as the model does.
	*hit { |trig| var t = this.toAr(trig); ^[t, Sweep.ar(t, 1), SetResetFF.ar(t)] }
	*toAr { |t| ^if(t.rate == \audio) { t } { T2A.ar(t) } }
	*arOf { |x| ^if(x.rate == \audio) { x } { K2A.ar(x) } }
	*held { |x, trig| ^if(x.isNumber) { x } { Latch.ar(this.arOf(x), trig) } }
	*knobs { |ks| ^ks.collect { |v| v.clip(0, 1) } }
	*switched { |sw, a, b| ^if(sw.isNumber) { if(sw > 0.5, b, a) } { (a.value * (1 - sw)) + (b.value * sw) } }
	*noise { ^if(noiseFunc.notNil) { noiseFunc.value } { WhiteNoise.ar } }

	// Paul Kellet's refined pink filter on a white noise, x 0.11
	*pink {
		var w = this.noise;
		^[[0.99886, 0.0555179], [0.99332, 0.0750759], [0.969, 0.153852], [0.8665, 0.3104856], [0.55, 0.5329522], [-0.7616, -0.016898]]
			.collect { |c| FOS.ar(w, c[1] * 0.11, 0, c[0]) }.sum + (Delay1.ar(w) * (0.115926 * 0.11)) + (w * (0.5362 * 0.11));
	}

	// the squares, each +-amp, free from the synth's start (naive, as LFPulse)
	*squares { |freqs, amp| ^(freqs.collect { |f| LFPulse.ar(f) }.sum * (2 * amp)) - (freqs.size * amp) }

	// a phase 0..1 from 0 at the hit, at `rate` cycles a sample: Phasor gives
	// resetPos plus the rate at its reset sample
	*phase { |trig, rate|
		^if(rate.rate == \audio) { (Phasor.ar(trig, rate, 0, 1) - Latch.ar(rate, trig)).frac } { (Phasor.ar(trig, rate, 0, 1) - rate).frac }
	}
	// a triangle from a phase 0..1, rising through 0 at phase 0 (WebAudio's)
	*tri { |ph| ^1 - ((4 * (ph + 0.25).frac) - 2).abs }

	// PulseTrigger's 1 ms of ones (floor(sr / 1000) samples) from the hit
	*pulse { |time, on| ^(time < (((SampleRate.ir * 0.001).floor - 0.5) * SampleDur.ir)) * on }

	// ADGenerator, from the time since the hit (s). LINEAR from 0: up to amt
	// over a, down to 0 over d
	*lin { |t, a, d, amt| ^amt * min(t / a, ((a + d) - t) / d).max(0) }
	// EXPONENTIAL from 0, its amount as a log: up to it over a, down to 1e-4
	// over d, then 0
	*expo { |t, a, d, lnAmt|
		var x = (t - a) / d;
		^exp(lnAmt) * (((t < a) * (t / a)) + ((t >= a) * (x < 1) * exp(x * (1e-4.log - lnAmt))))
	}
	// EXPONENTIAL from v (a frequency): up to v + amt over a, down to
	// v + 1e-4 over d, then held
	*expoFrom { |t, a, d, v, amt|
		var x = (t - a) / d;
		^((t < a) * (v + (amt * (t / a)))) + ((t >= a) * (x < 1) * (v + amt) * exp(x * log((v + 1e-4) / (v + amt)))) + ((x >= 1) * (v + 1e-4))
	}

	// the soft clipper: tanh of the input times the drive, clamped first
	*softClip { |x, drive| ^(x * drive).clip2(1).tanh }

	// piecewise linear through (xs, ys), held past the ends
	*pwl { |xs, ys, x| ^xs.drop(-1).collect { |x0, j| ((ys[j + 1] - ys[j]) / (xs[j + 1] - x0)) * (x - x0).clip(0, xs[j + 1] - x0) }.sum + ys[0] }

	// BiquadFilterNode: the Audio EQ Cookbook; Q in dB for lowpass and
	// highpass, as is for bandpass
	*biquad { |in, type, f0, q, sr|
		var w = 2pi * f0.min(sr * 0.49) / sr, c = cos(w), s = sin(w), al, b, a0;
		al = if(type == \bandpass) { s / (2 * q) } { s / (2 * (10 ** (q / 20))) };
		b = switch(type,
			\lowpass, { [(1 - c) / 2, 1 - c, (1 - c) / 2] },
			\highpass, { [(1 + c) / 2, (1 + c).neg, (1 + c) / 2] },
			\bandpass, { [al, 0, al.neg] });
		a0 = 1 + al;
		^SOS.ar(in, b[0] / a0, b[1] / a0, b[2] / a0, 2 * c / a0, (al - 1) / a0);
	}
}
