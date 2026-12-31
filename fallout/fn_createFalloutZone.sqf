/*
	freestylesNuclearBlast_fnc_createFalloutZone

	Creates a time-evolving, wind-advected fallout zone on the server and syncs it to clients/JIP.
	Call on server only (or via mission-maker wrapper that guards server execution).
	
	Created with assistance from Gemini.
	
	Arguments:
		0: ARRAY   - _origin        : ASL position [x, y, z] of the blast/ground-zero reference
		1: NUMBER  - _yield         : Blast yield in kT TNT equivalent
		2: NUMBER  - _fireballRadius: (Optional) Fireball radius in meters (compared against burst height); -1 ignores fireball and use ground coupling of 1
		3: ARRAY   - _windOverride  : (Optional) [directionDeg, speedMetersPerSec]; [] or [-1, -1] uses current mission wind
		4: NUMBER  - _duration      : (Optional) Active lifetime in seconds (-1 for yield/intensity-derived default)
		5: NUMBER  - _intensityScale: (Optional) Multiplier for base fallout strength (default 1)
		6: STRING  - _zoneId        : (Optional) Custom zone ID; "" auto-generates one

	Return Value:
		STRING - Created zone ID (or "" if not executed on server / invalid input)
*/

params [
	"_origin",
	"_yield",
	["_fireballRadius", -1],
	["_windOverride", []],
	["_duration", -1],
	["_intensityScale", 1],
	["_zoneId", ""]
];

//only execute on the server
if (!isServer or _yield <= 0 or _intensityScale <= 0 or (count _origin) < 3) exitWith {"";};


// Ensure registry exists
if (isNil "FSNB_falloutZones") then {
	FSNB_falloutZones = createHashMap;
};
if (isNil "FSNB_falloutNextId") then {
	FSNB_falloutNextId = 0;
};

// factor how close fireball is to ground, at 1 if origin within 0.5 * fireball, then linear decrease to 0 at 1.5 * fireball
private _groundCoupling = 1;

if (_fireballRadius == 0) then
{
	_groundCoupling = 0;
}
else {
	if (_fireballRadius > 0) then
	{
		private _height = (ASLtoAGL _origin) # 2;
		_groundCoupling = (((-_height / _fireballRadius) + 1.5) min 1) max 0;
	};
};


// Skip creating an inert zone if fireball has no ground contact
if (_groundCoupling <= 0) exitWith { "" };


// --- 2. Wind snapshot or override: [dirDeg, speedMps] ---
private _windSnapshot = [];
if ((count _windOverride isEqualTo 2) && {(_windOverride # 0) >= 0 && {(_windOverride # 1) >= 0}}) then
{
	_windSnapshot = [(_windOverride # 0) mod 360, _windOverride # 1];
} else {
	private _speed = vectorMagnitude wind ;
	private _dirTo = windDir;
	_windSnapshot = [_dirTo, _speed];
};


// --- 3. Derived defaults (yield-scaled, tune constants to taste) ---
// Duration: e.g. ~20 min at 1 kT, scaling sub-linearly with yield
if (_duration < 0) then 
{
	_duration = 1200 * (_yield ^ 0.33);
};

// Initial semi-major (a0) and semi-minor (b0) axes in meters at t = 0
private _baseRadius = (_yield ^ 0.4) * 240;
private _a0 = _baseRadius;
private _b0 = _baseRadius;

// Initial peak dose rate (roughly equivalent to rad/h) at groudn zero
// Pre-multiplied by groundCoupling and intensityScale so sampler doesn't repeat it
// Should fall-off to 1/10-th at _baseRadius (initially)
private _initialIntensity = 10000 * _groundCoupling * _intensityScale;


// --- 4. Precomputed plume-shaping invariants for fast sampling ---
private _cutoffDose = 10;
private _maxWidthMult = 3.5;
private _upwindRatio = 0.24;
private _lobeAmplitude = 0.40;
private _lobePowerUp = 0.55;
private _lobePowerDown = 1.25;
private _windSpeed = _windSnapshot # 1;

private _peakS = _lobePowerUp / (_lobePowerUp + _lobePowerDown);
private _lobeNorm = ((_peakS ^ _lobePowerUp) * ((1 - _peakS) ^ _lobePowerDown)) max 1e-6;

private _windShear = ((1 / (1 + 0.025 * (_windSpeed max 0))) max 0.58) min 1;
private _decayTau = 600;
private _decayExp = 0.8;

// --- 5. Zone ID ---
if (_zoneId isEqualTo "") then {
	FSNB_falloutNextId = FSNB_falloutNextId + 1;
	_zoneId = format ["fsnb_fo_%1", FSNB_falloutNextId];
};

// --- 6. Build HashMap entry ---
private _zone = createHashMapFromArray [
	["id", _zoneId],
	["origin", _origin],
	["timestamp", time],
	["wind", _windSnapshot],
	["groundCoupling", _groundCoupling],
	["maxDuration", _duration],
	["initialIntensity", _initialIntensity],
	["baseRadius", _baseRadius],
	["a0", _a0],
	["b0", _b0],
	["cutoffDose", _cutoffDose],
	["maxWidthMult", _maxWidthMult],
	["upwindRatio", _upwindRatio],
	["lobeAmplitude", _lobeAmplitude],
	["lobePowerUp", _lobePowerUp],
	["lobePowerDown", _lobePowerDown],
	["lobeNorm", _lobeNorm],
	["windShear", _windShear],
	["decayTau", _decayTau],
	["decayExp", _decayExp]
];

// --- 7. Register & Sync (Server + Clients + JIP) ---
FSNB_falloutZones set [_zoneId, _zone];
publicVariable "FSNB_falloutZones";

if (isNil "FSNB_falloutControllerRunning" || {!FSNB_falloutControllerRunning}) then {
	[5, 2] call freestylesNuclearBlast_fnc_falloutController;
};

_zoneId