/*
	freestylesNuclearBlast_fnc_debugFalloutMarkers

	Draws local-only map contour markers by sampling freestylesNuclearBlast_fnc_sampleFalloutDose.
	Pass [] or ["CLEAR"] to remove existing debug markers.
	
	Created by Gemini.
	
	Arguments:
		0: ARRAY  - _thresholds : (Optional) Dose contours in rad/h (default: [1000, 100, 10])
		1: NUMBER - _rays       : (Optional) Angular resolution around origin (default: 36)
		2: NUMBER - _timeNow    : (Optional) Mission time to sample at (default: time)

	Return Value:
		ARRAY - Created local marker names
*/

params [
	["_thresholds", [1000, 100, 10]],
	["_rays", 36],
	["_timeNow", time]
];

if (!hasInterface) exitWith { [] };

// Clear previous debug markers
if (!isNil "FSNB_dbg_falloutMarkers") then {
	{ deleteMarkerLocal _x; } forEach FSNB_dbg_falloutMarkers;
};
FSNB_dbg_falloutMarkers = [];

if (_thresholds isEqualTo [] || {_thresholds isEqualTo ["CLEAR"]}) exitWith { [] };
if (isNil "FSNB_falloutZones" || {count FSNB_falloutZones isEqualTo 0}) exitWith { [] };

private _palette = [
	["ColorRed", "Solid"],
	["ColorOrange", "Solid"],
	["ColorYellow", "Dash"]
];

private _idx = 0;

{
	private _zone = _y;
	private _origin = _zone get "origin";
	private _ox = _origin # 0;
	private _oy = _origin # 1;

	private _baseRadius = _zone get "baseRadius";
	private _windSpeed = (_zone get "wind") # 1;
	private _elapsed = (_timeNow - (_zone getOrDefault ["timestamp", 0])) max 0;
	private _maxReach = (((_baseRadius * (1.2 + 0.0012 * _elapsed)) + (_windSpeed * _elapsed * 0.75)) min (_baseRadius * 9.5)) * 1.6;
	_maxReach = _maxReach max (_baseRadius * 4.5);

	// Origin pin for reference
	private _pin = createMarkerLocal [format ["FSNB_dbg_fo_pin_%1", _idx], [_ox, _oy]];
	_pin setMarkerShapeLocal "ICON";
	_pin setMarkerTypeLocal "mil_dot";
	_pin setMarkerColorLocal "ColorWhite";
	_pin setMarkerTextLocal format ["GZ (%1)", _zone get "id"];
	FSNB_dbg_falloutMarkers pushBack _pin;

	{
		private _targetDose = _x;
		private _stylePair = _palette # (_forEachIndex min ((count _palette) - 1));
		private _poly = [];

		for "_r" from 0 to (_rays - 1) do {
			private _ang = (_r / _rays) * 360;
			private _dx = sin _ang;
			private _dy = cos _ang;

			// Coarse outward march to bracket the contour
			private _low = 0;
			private _high = _maxReach;
			private _step = _maxReach / 24;
			private _found = false;
			private _dist = _step;

			while {_dist <= _maxReach} do {
				private _dose = [[_ox + _dx * _dist, _oy + _dy * _dist], _timeNow] call freestylesNuclearBlast_fnc_sampleFalloutDose;
				if (_dose >= _targetDose) then {
					_low = _dist;
				} else {
					_high = _dist;
					_found = true;
					_dist = _maxReach + 1; // break
				};
				_dist = _dist + _step;
			};

			if (_found) then {
				// 7-step binary refinement (~1/128th bracket precision)
				for "_b" from 1 to 7 do {
					private _mid = 0.5 * (_low + _high);
					private _dose = [[_ox + _dx * _mid, _oy + _dy * _mid], _timeNow] call freestylesNuclearBlast_fnc_sampleFalloutDose;
					if (_dose >= _targetDose) then {
						_low = _mid;
					} else {
						_high = _mid;
					};
				};
				private _edge = 0.5 * (_low + _high);
				_poly pushBack (_ox + _dx * _edge);
				_poly pushBack (_oy + _dy * _edge);
			};
		};

		if (count _poly >= 6) then {
			// Close loop
			_poly pushBack (_poly # 0);
			_poly pushBack (_poly # 1);

			private _m = createMarkerLocal [format ["FSNB_dbg_fo_c_%1_%2", _idx, _forEachIndex], [_ox, _oy]];
			_m setMarkerShapeLocal "POLYLINE";
			_m setMarkerPolylineLocal _poly;
			_m setMarkerColorLocal (_stylePair # 0);
			FSNB_dbg_falloutMarkers pushBack _m;
		};
	} forEach _thresholds;

	_idx = _idx + 1;
} forEach FSNB_falloutZones;

FSNB_dbg_falloutMarkers