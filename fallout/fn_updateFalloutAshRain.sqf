/*
	freestylesNuclearBlast_fnc_updateFalloutAshRain

	Creates or updates a client-side ash-rain particle emitter scaled by ambient
	fallout dose rate and gated by shelter/vehicle protection. Stores the source
	handle in FSNB_falloutUIState under "ash".

	Arguments:
		0: OBJECT - _unit : (Optional) Unit to evaluate (default: player)

	Return Value:
		NUMBER - Active ash intensity in [0, 1] (0 when paused/destroyed)
*/

params [["_unit", player]];

if (!hasInterface || {isNull _unit} || {!(_unit isEqualTo player)} || {!alive _unit}) exitWith { 0 };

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

private _fnc_destroyAsh = {
	private _src = _uiState getOrDefault ["ash", objNull];
	if (!isNull _src) then {
		deleteVehicle _src;
	};
	_uiState set ["ash", objNull];
};

private _rawDose =  _unit getVariable ["FSNB_rawDoseRate", 0];
if (_rawDose < 1) exitWith {
	call _fnc_destroyAsh;
	0
};

// Shelter gate: suppress ash inside buildings or enclosed vehicles
private _underRoof = (([_unit] call freestylesNuclearBlast_fnc_getFalloutProtection) # 1) < 0.9;

if (_underRoof) exitWith {
	call _fnc_destroyAsh;
	0
};

// Log scaling: ~1 rad/h -> 0, 10 -> 0.25, 100 -> 0.5, 1000+ -> ~0.75-1.0
private _intensity = (((log (_rawDose max 1)) / 4) max 0) min 1;
if (_intensity <= 0.02) exitWith {
	call _fnc_destroyAsh;
	0
};

private _src = _uiState getOrDefault ["ash", objNull];
if (isNull _src) then {
	_src = "#particlesource" createVehicleLocal (getPosATL _unit);
	_src attachTo [_unit, [0, 0, 4]];
	_uiState set ["ash", _src];
};

private _spawnInterval = (0.1 * (1 - _intensity)) max 0.01; // ~0.1s down to ~0.01s

// Subtle dark/charred ash flakes; low alpha to stay readable in optics & NVG
private _alpha = 0.50 + (0.26 * _intensity);

_src setParticleParams [
	["\A3\data_f\ParticleEffects\Universal\Universal", 16, 12, 8, 0],
	"",
	"Billboard",
	1,
	4.5,
	[0, 0, 0],
	[0,0,0],
	0.6,
	11.5,//9.996,
	7.84,
	0.2,
	[0.2, 0.2, 0.2],
	[
		[0.2, 0.2, 0.2, 0],
		[0.5, 0.5, 0.5, _alpha],
		[0.3, 0.3, 0.3, _alpha * 0.5]
	],
	[0.8, 0.4],
	0.2,
	0.1,
	"",
	"",
	_src,
	0,
	false,
	0,
	[[0, 0, 0, 0]]
];

_src setParticleRandom [
	1.2,
	[14, 14, 2.5],
	[0.35, 0.35, 0.25],
	1.5,
	0.03,
	[0.05, 0.05, 0.05, 0.06],
	0.3,
	0.2
];

_src setDropInterval _spawnInterval;

_intensity