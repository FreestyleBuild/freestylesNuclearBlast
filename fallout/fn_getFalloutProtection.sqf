/*
	freestylesNuclearBlast_fnc_getFalloutProtection

	Computes a single scalar fallout transmission factor (1 / totalProtectionFactor)
	combining environment shelter (open, vehicle, armored vehicle, building) and
	optional protective gear checks.
	
	Set variable FSNB_protectionPF_override on a unit to override computation (range is from 1 to inf, transmission is 1 / PF).
	
	Set varaible FSNB_isArmoredCBRN to true for a vehicle to give it protection.
	
	Created by Gemini.
	
	Arguments:
		0: OBJECT - _unit : (Optional) Unit to evaluate (default: player)

	Return Value:
		NUMBER - Scalar transmission multiplier in [0, 1] (0 = fully shielded, 1 = no protection)
		NUMBER - Scalar transmissionm multiplier only from environment effects
*/

params [["_unit", player]];


// --- 1. Environment protection factor (PF) ---
private _envPF = 1;
private _veh = objectParent _unit;

if (!isNull _veh) then {
	// Heuristic armored-vehicle check; swap/extend with your mod's config/ACE/BIS tags if desired
	private _isArmored = (_veh isKindOf "Tank") || {(_veh isKindOf "Wheeled_APC_F")} || {(_veh getVariable ["FSNB_isArmoredCBRN", false])};
	_envPF = if (_isArmored) then { 2 } else { 1.5 };
} else {
	// Simple interior/building check using ASL-to-AGL / line-of-sight upward ray
	private _posASL = getPosASLVisual _unit;
	private _aboveASL = _posASL vectorAdd [0, 0, 15];
	private _overhead = count (lineIntersectsSurfaces [_posASL, _aboveASL, _unit, objNull, true, 3, "GEOM", "NONE", false]);
	
	if ((insideBuilding _unit) > 0.3) then 
	{
		switch (true) do {
			case (_overhead > 2): { _envPF = 4; };
			case (_overhead > 1): { _envPF = 3; };
			case (_overhead > 0): { _envPF = 2.5; };
		};
	};
};

// --- 2. Protective gear PF (extensible for vanilla/modded CBRN & masks) ---
private _gearPF = 1;
private _goggles = toLower (goggles _unit);
private _uniform = toLower (uniform _unit);
private _headgear = toLower (headgear _unit);

private _hasMask = (_goggles != "") && {
	(["mask", _goggles, false] call BIS_fnc_inString) ||
	(["respirator", _goggles, false] call BIS_fnc_inString) ||
	(["cbrn", _goggles, false] call BIS_fnc_inString)
};

private _hasSuit = (_uniform != "") && {
	(["nbc", _uniform, false] call BIS_fnc_inString) ||
	(["cbrn", _uniform, false] call BIS_fnc_inString) ||
	(["hazmat", _uniform, false] call BIS_fnc_inString)
};

private _hasHood = (_headgear != "") && {
	(["cbrn", _headgear, false] call BIS_fnc_inString) ||
	(["nbc", _headgear, false] call BIS_fnc_inString)
};

if (_hasSuit && {(_hasMask || _hasHood)}) then {
	_gearPF = 1.6;
} else {
	if (_hasSuit || _hasMask) then {
		_gearPF = 1.2;
	};
};

// Optional mission/mod override hook via unit variable (e.g. custom PF >= 1)
private _overridePF = _unit getVariable ["FSNB_protectionPF_override", -1];
private _totalPF = if (_overridePF >= 1) then { _overridePF } else { (_envPF * _gearPF) max 1 };

private _transmission = 1 / _totalPF;
[(_transmission max 0) min 1, 1 / _envPF]