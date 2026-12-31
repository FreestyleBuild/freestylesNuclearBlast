/*
	freestylesNuclearBlast_fnc_sampleFalloutDose

	Evaluates the combined fallout dose rate (rad/h) at a world position across all active zones
	in FSNB_falloutZones using the smoothed, wind-sheared rational plume model.
	
	Created by Gemini.
	
	Arguments:
		0: ARRAY  - _pos     : Position (ASL, AGL, or [x, y] / [x, y, z]); only 2D X/Y is used
		1: NUMBER - _timeNow : (Optional) Reference mission time in seconds (default: time)

	Return Value:
		NUMBER - Total fallout dose rate in rad/h (0 if none / below cutoff)
*/

params [
	"_pos",
	["_timeNow", time]
];

if (isNil "FSNB_falloutZones" || {count _pos < 2}) exitWith { 0 };

private _px = _pos # 0;
private _py = _pos # 1;

// Inline smoothstep helper (returns 0..1)
private _fnc_smoothstep = {
	params ["_e0", "_e1", "_x"];
	private _denom = (_e1 - _e0) max 1e-6;
	private _t = (((_x - _e0) / _denom) max 0) min 1;
	_t * _t * (3 - 2 * _t)
};

private _totalDose = 0;
private _maxCutoff = 0;

{
	private _zone = _y;

	private _timestamp = _zone getOrDefault ["timestamp", 0];
	private _maxDuration = _zone getOrDefault ["maxDuration", 0];
	private _elapsed = _timeNow - _timestamp;

	if (_elapsed >= 0 && {_elapsed <= _maxDuration}) then {
		private _origin = _zone get "origin";
		private _ox = _origin # 0;
		private _oy = _origin # 1;

		private _wind = _zone get "wind";
		private _dirDeg = _wind # 0;
		private _windSpeed = _wind # 1;

		private _baseRadius = _zone get "baseRadius";
		private _a0 = _zone getOrDefault ["a0", _baseRadius];
		private _peak0 = _zone get "initialIntensity";
		private _cutoffDose = _zone getOrDefault ["cutoffDose", 10];
		private _maxWidthMult = _zone getOrDefault ["maxWidthMult", 3.5];
		private _upwindRatio = _zone getOrDefault ["upwindRatio", 0.24];
		private _lobeAmp = _zone getOrDefault ["lobeAmplitude", 0.40];
		private _pUp = _zone getOrDefault ["lobePowerUp", 0.55];
		private _pDown = _zone getOrDefault ["lobePowerDown", 1.25];
		private _lobeNorm = _zone getOrDefault ["lobeNorm", 1];
		private _windShear = _zone getOrDefault ["windShear", 1];
		private _decayTau = _zone getOrDefault ["decayTau", 600];
		private _decayExp = _zone getOrDefault ["decayExp", 0.8];

		if (_cutoffDose > _maxCutoff) then { _maxCutoff = _cutoffDose; };

		// Time decay + downwind growth (mirrors Python slider calibration)
		private _decay = (1 + (_elapsed / (_decayTau max 1e-3))) ^ (-_decayExp);
		private _peakDose = _peak0 * _decay;

		private _lengthDown = ((_a0 * (1.2 + 0.0012 * _elapsed)) + (_windSpeed * _elapsed * 0.75)) min (_baseRadius * 9.5);
		_lengthDown = _lengthDown max 1;

		// Fast bounding check before trig/powers
		private _dx = _px - _ox;
		private _dy = _py - _oy;
		private _bound = (_lengthDown * 1.6) max (_baseRadius * _maxWidthMult * 1.5);
		if ((_dx * _dx + _dy * _dy) <= (_bound * _bound)) then {
			private _sinR = sin _dirDeg;
			private _cosR = cos _dirDeg;

			// Downwind unit vector (0 = North/+Y, 90 = East/+X) & CW crosswind unit vector
			private _ux = _sinR;
			private _uy = _cosR;
			private _vx = _cosR;
			private _vy = -_sinR;

			private _u = _dx * _ux + _dy * _uy;
			private _v = _dx * _vx + _dy * _vy;

			private _lengthUp = (_baseRadius * _upwindRatio * (0.65 + 0.35 * _windShear)) max 1;
			private _blendScale = (_baseRadius * 0.35) max 1;

			// Smooth tanh sign blend across u = 0
			private _uClamped = (((_u / _blendScale) max -5) min 5);
			private _e2x = exp (2 * _uClamped);
			private _tanhU = (_e2x - 1) / ((_e2x + 1) max 1e-6);
			private _wDown = 0.5 * (1 + _tanhU);
			private _aSide = (1 - _wDown) * _lengthUp + _wDown * _lengthDown;

			// Downwind lobe
			private _sRaw = _u / _lengthDown;
			private _lobe = 0;
			if (_u > 0) then {
				private _sClamped = (_sRaw max 0) min 1;
				private _rawLobe = (_sClamped ^ _pUp) * ((1 - _sClamped) ^ _pDown);
				_lobe = _rawLobe / _lobeNorm;
			};

			// Tempered crosswind envelope with wind-shear narrowing & gentle tail taper
			private _tailTaper = 1 - 0.35 * ([0.75, 1.35, _sRaw] call _fnc_smoothstep);
			private _shapeV = (0.30 + _lobeAmp * _lobe) * _tailTaper;
			private _effWidthMult = _maxWidthMult * (0.55 + 0.45 * _windShear);
			private _widthScale = (_baseRadius * _effWidthMult) / ((0.30 + _lobeAmp) max 1e-6);
			private _bLocal = (_shapeV * _widthScale) max 1;

			private _rEffSq = ((_u / _aSide) ^ 2) + ((_v / _bLocal) ^ 2);

			private _ratio = (_peakDose / (_cutoffDose max 1e-6)) max 1;
			private _k = (_ratio - 1) max 0;
			private _rawDose = _peakDose / (1 + _k * _rEffSq);

			if (_rawDose > _cutoffDose) then {
				private _fade = [_cutoffDose * 0.5, _cutoffDose * 1.25, _rawDose] call _fnc_smoothstep;
				private _downFade = 1 - ([1.05, 1.55, _sRaw] call _fnc_smoothstep);
				private _upFade = [-_lengthUp * 3.0, -_lengthUp * 0.65, _u] call _fnc_smoothstep;

				_totalDose = _totalDose + (_rawDose * _fade * _downFade * _upFade);
			};
		};
	};
} forEach FSNB_falloutZones;

if (_totalDose <= _maxCutoff) exitWith { 0 };

_totalDose