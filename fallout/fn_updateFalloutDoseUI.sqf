/*
	freestylesNuclearBlast_fnc_updateFalloutDoseUI

	Updates persistent client-side post-processing effects (green-gray tint + film grain)
	driven by the player's current shielded fallout dose rate (FSNB_currentDoseRate).
	Uses FSNB_falloutUIState with a fadeGen guard and leaves ChromAberration free
	for cumulative-dose sickness effects.

	Created by Gemini.
	
	Arguments:
		0: OBJECT - _unit       : (Optional) Unit to read dose from (default: player)
		1: NUMBER - _commitTime : (Optional) Commit/fade duration in seconds (default: 2.5)

	Return Value:
		NUMBER - Normalized dose-rate intensity in [0, 1]
*/

params [
	["_unit", player],
	["_commitTime", 2.5]
];

if (!hasInterface || {isNull _unit} || {!(_unit isEqualTo player)}) exitWith { 0 };

private _uiState = missionNamespace getVariable ["FSNB_falloutUIState", nil];
if (isNil "_uiState") then {
	_uiState = createHashMapFromArray [
		["color", -1],
		["grain", -1],
		["chrom", -1],
		["ash", objNull],
		["fadeGen", 0]
	];
	missionNamespace setVariable ["FSNB_falloutUIState", _uiState];
};

private _doseRate = _unit getVariable ["FSNB_currentDoseRate", 0];

private _fnc_getOrCreatePP = {
	params ["_key", "_effectType", "_startPriority"];
	private _handle = _uiState getOrDefault [_key, -1];

	if (_handle < 0) then {
		private _prio = _startPriority;
		private _created = -1;
		for "_i" from 0 to 50 do {
			_created = ppEffectCreate [_effectType, _prio];
			if (_created >= 0) exitWith {};
			_prio = _prio + 1;
		};
		_handle = _created;
		_uiState set [_key, _handle];
	};

	_handle
};

// Below threshold: bump fadeGen, fade out, and destroy only if still un-superseded
if (_doseRate < 1) exitWith {
	private _fadeGen = (_uiState getOrDefault ["fadeGen", 0]) + 1;
	_uiState set ["fadeGen", _fadeGen];

	private _fadeDur = _commitTime min 2;
	private _hColor = _uiState getOrDefault ["color", -1];
	private _hGrain = _uiState getOrDefault ["grain", -1];

	if (_hColor >= 0) then {
		_hColor ppEffectAdjust [1, 1, 0, [0, 0, 0, 0], [1, 1, 1, 1], [0.299, 0.587, 0.114, 0]];
		_hColor ppEffectCommit _fadeDur;
	};

	if (_hGrain >= 0) then {
		_hGrain ppEffectAdjust [0, 1, 1, 0, 1, 0];
		_hGrain ppEffectCommit _fadeDur;
	};

	if (_hColor >= 0 || {_hGrain >= 0}) then {
		[_uiState, _fadeGen, _fadeDur, _hColor, _hGrain] spawn {
			params ["_state", "_gen", "_wait", "_colorH", "_grainH"];
			uiSleep (_wait + 0.2);

			if ((_state getOrDefault ["fadeGen", -1]) isNotEqualTo _gen) exitWith {};
			if (!isNull player && {(player getVariable ["FSNB_currentDoseRate", 0]) >= 1}) exitWith {};

			if (_colorH >= 0 && {(_state getOrDefault ["color", -1]) isEqualTo _colorH}) then {
				_colorH ppEffectEnable false;
				ppEffectDestroy _colorH;
				_state set ["color", -1];
			};

			if (_grainH >= 0 && {(_state getOrDefault ["grain", -1]) isEqualTo _grainH}) then {
				_grainH ppEffectEnable false;
				ppEffectDestroy _grainH;
				_state set ["grain", -1];
			};
		};
	};

	0
};

// Cancel any pending fade-out when re-entering active radiation
_uiState set ["fadeGen", (_uiState getOrDefault ["fadeGen", 0]) + 1];

// Log scaling: 1 rad/h -> ~0, 10 rad/h -> 0.25, 100 rad/h -> 0.5, 1000+ rad/h -> ~0.75-1.0
private _intensity = (((log (_doseRate max 1)) - 0) / 4) max 0;
_intensity = _intensity min 1;

private _hColor = ["color", "ColorCorrections", 1500] call _fnc_getOrCreatePP;
private _hGrain = ["grain", "FilmGrain", 2000] call _fnc_getOrCreatePP;

if (_hColor >= 0) then {
	private _brightness = 1 + (0.2 * _intensity);
	private _contrast = 1 + (0.12 * _intensity);
	private _offset = 0.02 * _intensity;
	private _blend = [
		0.1 * _intensity,
		0.15 * _intensity,
		0.1 * _intensity,
		0.2 * _intensity
	];
	private _colorMask = [0.9, 0.95, 0.9, 1 - (0.55 * _intensity)];

	_hColor ppEffectEnable true;
	_hColor ppEffectAdjust [_brightness, _contrast, _offset, _blend, _colorMask, [0.299, 0.4, 0.114, 0]];
	_hColor ppEffectCommit _commitTime;
};

if (_hGrain >= 0) then {
	private _grainAmt = 0.06 + (0.1 * _intensity);
	_hGrain ppEffectEnable true;
	_hGrain ppEffectAdjust [_grainAmt, 1.15, 1, 0.2, 1.0, 1];
	_hGrain ppEffectCommit _commitTime;
};

_intensity