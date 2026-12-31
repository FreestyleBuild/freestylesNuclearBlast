/*
	freestylesNuclearBlast_fnc_falloutExposureTick

	Performs a single exposure accumulation step for a local unit, combining
	sampled fallout dose (rad/h) with the unit's protection transmission scalar.

	Arguments:
		0: OBJECT - _unit        : (Optional) Unit to accumulate dose for (default: player)
		1: NUMBER - _dtSeconds   : (Optional) Elapsed time since last tick (auto-derived if < 0)
		2: NUMBER - _syncDeltaRad: (Optional) Broadcast threshold for JIP/Zeus visibility (default: 5)
		3: NUMBER - _now		 : (Optional) Time to compute exposure for, defaults to current mission time

	Return Value:
		ARRAY - [_effectiveDoseRadPerHour, _addedRad, _totalRad]
*/

params [
	["_unit", player],
	["_dtSeconds", -1],
	["_syncDeltaRad", 2],
	["_now", time]
];

if ((isNull _unit) || (! alive _unit)) exitWith { [0, 0, 0] };

private _lastTime = _unit getVariable ["FSNB_lastExposureTime", _now];
private _dt = if (_dtSeconds >= 0) then { _dtSeconds } else { _now - _lastTime };
_unit setVariable ["FSNB_lastExposureTime", _now];

// Guard against first-tick zero, mission pause, or extreme hitch jumps
if (_dt <= 0) exitWith {
	[
		_unit getVariable ["FSNB_currentDoseRate", 0],
		0,
		_unit getVariable ["FSNB_accumulatedRad", 0]
	]
};
_dt = _dt min 30;

private _posASL = getPosASLVisual _unit;
private _rawDose = [_posASL, _now] call freestylesNuclearBlast_fnc_sampleFalloutDose;
private _transmission = ([_unit] call freestylesNuclearBlast_fnc_getFalloutProtection) # 0;

private _effectiveDose = _rawDose * _transmission;
private _addedRad = _effectiveDose * (_dt / 3600);

private _totalRad = (_unit getVariable ["FSNB_accumulatedRad", 0]) + _addedRad;
_unit setVariable ["FSNB_accumulatedRad", _totalRad, false];
_unit setVariable ["FSNB_currentDoseRate", _effectiveDose, false];
_unit setVariable ["FSNB_rawDoseRate", _rawDose, false];
_unit setVariable ["FSNB_lastTransmission", _transmission, false];

if (hasInterface && {_unit isEqualTo player}) then {
	[_unit, (_dtSeconds min 3)] call freestylesNuclearBlast_fnc_updateFalloutDoseUI;
	[_unit] call freestylesNuclearBlast_fnc_updateFalloutDetector;
	[_unit] call freestylesNuclearBlast_fnc_updateFalloutAshRain;
};

// Throttled public sync for Zeus/admin inspection or server-side effects
private _lastSyncedRad = _unit getVariable ["FSNB_lastSyncedRad", 0];
if ((_totalRad - _lastSyncedRad) >= _syncDeltaRad) then {
	_unit setVariable ["FSNB_lastSyncedRad", _totalRad];
	_unit setVariable ["FSNB_accumulatedRad_pub", (round (_totalRad * 100)) / 100, true];
};

[_effectiveDose, _addedRad, _totalRad]