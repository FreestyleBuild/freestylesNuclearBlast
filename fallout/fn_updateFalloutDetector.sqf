/*
	freestylesNuclearBlast_fnc_updateFalloutDetector

	Updates the Contact DLC chemical detector stand-in readout with the current
	ambient fallout dose rate (raw rad/h from FSNB_rawDoseRate / fn_sampleFalloutDose).
	Safe to call from the client exposure tick; no-ops if player lacks a detector.
	
	Created by Gemini.
	
	Arguments:
		0: OBJECT - _unit : (Optional) Unit to check (default: player)

	Return Value:
		NUMBER - Ambient dose rate displayed (rad/h)
*/

params [["_unit", player]];

if (!hasInterface || {isNull _unit} || {!(_unit isEqualTo player)}) exitWith { 0 };

private _assigned = assignedItems _unit;
private _hasDetector = (
	"ChemicalDetector_01_watch_F" in _assigned ||
	{"ChemicalDetector_01_F" in _assigned} ||
	{"ChemicalDetector_01_watch_F" in (items _unit)}
);

if (!_hasDetector) exitWith { 0 };

private _ambientDose = _unit getVariable ["FSNB_currentDoseRate", -1];

// Format cleanly for quick reading (e.g. 0.0, 12.4, 840 rad/h)
private _label = switch (true) do {
	case (_ambientDose < 0.05): { "0.0 rad/h" };
	case (_ambientDose < 10):   { format ["%1 rad/h", (round (_ambientDose * 10)) / 10] };
	case (_ambientDose < 100):  { format ["%1 rad/h", (round _ambientDose)] };
	default                     { format ["%1 rad/h", (round (_ambientDose / 10)) * 10] };
};

private _tier = switch (true) do {
	case (_ambientDose >= 500): { "EXTREME" };
	case (_ambientDose >= 100): { "HIGH" };
	case (_ambientDose >= 10):  { "MODERATE" };
	case (_ambientDose >= 1):   { "LOW" };
	default                     { "CLEAR" };
};

// If the Contact chemical detector IGUI is currently open, attach/update a lightweight readout control
private _ui = uiNamespace getVariable ["RscWeaponChemicalDetector", displayNull];
if (!isNull _ui) then {
	private _ctrl = _ui getVariable ["FSNB_geigerCtrl", controlNull];
	if (isNull _ctrl) then {
		_ctrl = _ui ctrlCreate ["RscStructuredText", -1];
		_ctrl ctrlSetPosition [safeZoneX + safeZoneW - 0.24, safeZoneY + safeZoneH - 0.22, 0.22, 0.08];
		_ctrl ctrlCommit 0;
		_ui setVariable ["FSNB_geigerCtrl", _ctrl];
	};

	private _color = switch (_tier) do {
		case "EXTREME": { "#ff4d4d" };
		case "HIGH":    { "#ff9933" };
		case "MODERATE":{ "#ffd633" };
		case "LOW":     { "#99e699" };
		default        { "#b8c4b8" };
	};

	_ctrl ctrlSetStructuredText parseText format [
		"<t size='0.85' align='right' color='%1'>GM: %2<br/>[%3]</t>",
		_color,
		_label,
		_tier
	];
	
	"Test" cutRsc ["RscWeaponChemicalDetector", "PLAIN", 1, false]; // IGUI display on 

	private _ui = uiNamespace getVariable "RscWeaponChemicalDetector";
	private _obj = _ui displayCtrl 101;

	_obj ctrlAnimateModel ["Threat_Level_Source", _ambientDose / 1000, true];		
};

_unit setVariable ["FSNB_detectorReadout", _label, false];
_ambientDose