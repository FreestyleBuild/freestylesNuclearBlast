/*
	freestylesNuclearBlast_fnc_falloutController

	Server-authoritative singleton controller for active fallout zones.
	Garbage-collects expired zones, dispatches exposure ticks to connected players
	via remoteExec, and ticks local simulation-enabled AI units. Exits automatically
	when no active zones remain.

	Created by Gemini.
	
	Arguments:
		0: NUMBER - _tickInterval : (Optional) Seconds between ticks (default: 4)
		1: NUMBER - _syncDeltaRad : (Optional) Broadcast delta for accumulated rad (default: 2)

	Return Value:
		BOOL - True if started, false if already running or not on server
*/

params [
	["_tickInterval", 5],
	["_syncDeltaRad", 2]
];

if (!isServer) exitWith { false };
if (!isNil "FSNB_falloutControllerRunning" && {FSNB_falloutControllerRunning}) exitWith { false };
if (isNil "FSNB_falloutZones" || {count FSNB_falloutZones isEqualTo 0}) exitWith { false };

FSNB_falloutControllerRunning = true;
private _epoch = (missionNamespace getVariable ["FSNB_falloutControllerEpoch", 0]) + 1;
FSNB_falloutControllerEpoch = _epoch;

[_tickInterval, _syncDeltaRad, _epoch] spawn {
	params ["_interval", "_syncDelta", "_epoch"];

	private _cleanup = {
		FSNB_falloutControllerRunning = false;
	};
	
	private _irradiatedUnits = true;
	
	while {FSNB_falloutControllerRunning && {FSNB_falloutControllerEpoch isEqualTo _epoch}} do {
		
		if ((isNil "FSNB_falloutZones" || {count FSNB_falloutZones isEqualTo 0}) && ! _irradiatedUnits) exitWith {};

		private _now = time;
		private _pruned = false;
		private _expiredIds = [];

		{
			private _zoneId = _x;
			private _zone = _y;
			private _timestamp = _zone getOrDefault ["timestamp", 0];
			private _maxDuration = _zone getOrDefault ["maxDuration", 0];
			if ((_now - _timestamp) > _maxDuration) then {
				_expiredIds pushBack _zoneId;
			};
		} forEach FSNB_falloutZones;

		if (count _expiredIds > 0) then {
			{ FSNB_falloutZones deleteAt _x; } forEach _expiredIds;
			_pruned = true;
		};

		if ((count FSNB_falloutZones isEqualTo 0) && (! _irradiatedUnits)) exitWith {
			if (_pruned) then {
				publicVariable "FSNB_falloutZones";
			};
		};

		if (_pruned) then {
			publicVariable "FSNB_falloutZones";
		};
		
		
		// assume no irradiated usnit and update only if otherwise
		_irradiatedUnits = false;
		
		// 1. Dispatch exposure tick to active players on their owning clients
		private _seenOwners = [];
		{
			if (!isNull _x && (alive _x)) then {
				private _owner = owner _x;
				if (_owner >= 0 && (!(_owner in _seenOwners))) then {
					_seenOwners pushBack _owner;
					[_x, -1, _syncDelta, _now] remoteExec [
						"freestylesNuclearBlast_fnc_falloutExposureTick",
						_owner,
						false
					];
					_irradiatedUnits = _irradiatedUnits || (_x getVariable ["FSNB_accumulatedRad_pub", 0] >= 50);
				};
			};
		} forEach allPlayers;

		// 2. Tick simulation-enabled AI units local to this machine (server or HC)
		{
			if (!isNull _x && (alive _x) && (!isPlayer _x) && (local _x) && (simulationEnabled _x)) then {
				[_x, -1, _syncDelta, _now] call freestylesNuclearBlast_fnc_falloutExposureTick;
				_irradiatedUnits = _irradiatedUnits || (_x getVariable ["FSNB_accumulatedRad_pub", 0] >= 50);
			};
		} forEach allUnits;

		sleep (_interval max 1);
	};

	call _cleanup;
};

true