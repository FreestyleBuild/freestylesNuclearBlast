/*
	freestylesNuclearBlast_fnc_resetFalloutState

	Resets accumulated radiation, live dose telemetry, exposure clock, and
	client-side PP handles stored in FSNB_falloutUIState (typically on respawn).
	
	Created by Gemini.
	
	Arguments:
		0: OBJECT - _unit       : (Optional) Unit to reset (default: player)
		1: BOOL   - _syncPublic : (Optional) Broadcast zeroed public rad var (default: true)

	Return Value:
		BOOL - True if reset ran
*/

params [
	["_unit", player],
	["_syncPublic", true]
];

if (isNull _unit) exitWith { false };

_unit setVariable ["FSNB_accumulatedRad", 0, false];
_unit setVariable ["FSNB_currentDoseRate", 0, false];
_unit setVariable ["FSNB_rawDoseRate", 0, false];
_unit setVariable ["FSNB_lastTransmission", 1, false];
_unit setVariable ["FSNB_lastSyncedRad", 0, false];
_unit setVariable ["FSNB_lastExposureTime", time, false];
_unit setVariable ["FSNB_radiationTier", 0, false];

if (_syncPublic) then {
	_unit setVariable ["FSNB_accumulatedRad_pub", 0, true];
};

// Tear down client-side PP effects in FSNB_falloutUIState and invalidate pending fades
if (hasInterface && {_unit isEqualTo player}) then {
	private _uiState = missionNamespace getVariable ["FSNB_falloutUIState", nil];
	if (!isNil "_uiState") then {
		private _gen = (_uiState getOrDefault ["fadeGen", 0]) + 1;
		_uiState set ["fadeGen", _gen];

		{
			private _handle = _uiState getOrDefault [_x, -1];
			if (_handle >= 0) then {
				_handle ppEffectEnable false;
				ppEffectDestroy _handle;
			};
			_uiState set [_x, -1];
		} forEach ["color", "grain", "chrom"];
		
		private _particle = _uiState getOrDefault ["ash", objNull];
		if (! isNull _particle) then
		{
			deleteVehicle _particle;
			uiState set ["ash", objNull];
		};
	};
};

true