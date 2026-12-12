extends Node
## Day and night, months, seasons and weather: the browser game's clock.js and
## weather.js. 45 minutes of daylight and 2 minutes of night (the owner, 16 Nov).
## A month is 7 game days, a year 84; day 1 is the 1st of March. Weather changes
## every half day and is worked out from the game time alone, so (once online)
## every player on the server has the same rain and the same cold.
##
## Starts at 18:05 (night), or 08:00 with --day; --time=HH starts at that hour.
## N jumps to the next sunset or sunrise (the old game's test key).

const DAY_LEN := 2700.0
const NIGHT_LEN := 120.0
const FADE := 60.0
const CYCLE := DAY_LEN + NIGHT_LEN
const MONTH_DAYS := 7
const MONTHS := ["March", "April", "May", "June", "July", "August", "September", "October", "November", "December", "January", "February"]
const MEAN := [3, 8, 13, 17, 20, 19, 14, 8, 2, -4, -8, -6]
const WET := [0.35, 0.4, 0.35, 0.3, 0.25, 0.3, 0.4, 0.5, 0.5, 0.45, 0.4, 0.4]
const WX := {
	"clear": {"name": "Clear", "light": 1.0, "dt": 0.0},
	"cloudy": {"name": "Cloudy", "light": 0.78, "dt": -1.0},
	"rain": {"name": "Rain", "light": 0.62, "dt": -2.0, "wet": 0.012, "rain": 1},
	"storm": {"name": "Storm", "light": 0.45, "dt": -4.0, "wet": 0.025, "rain": 2, "wind": 1},
	"snow": {"name": "Snow", "light": 0.72, "dt": -1.0, "wet": 0.004, "snow": 1},
	"blizzard": {"name": "Blizzard", "light": 0.5, "dt": -6.0, "wet": 0.008, "snow": 2, "wind": 1},
}
const PERIOD := CYCLE / 2.0

signal nightfall
signal daybreak
signal weather_changed(kind: String)

var t := DAY_LEN + 5.0
var night := true
var kind := ""


func _ready() -> void:
	add_to_group("clock")
	var args := OS.get_cmdline_user_args()
	if "--day" in args:
		t = hour_to_t(8.0)
	for a in args:
		if a.begins_with("--time="):
			t = hour_to_t(float(a.substr(7)))
	night = darkness() > 0.5
	kind = weather().kind


func hour_to_t(h: float) -> float:
	if h >= 6.0 and h < 18.0:
		return DAY_LEN * (h - 6.0) / 12.0
	return DAY_LEN + NIGHT_LEN * fmod(h - 18.0 + 24.0, 24.0) / 12.0


func _process(dt: float) -> void:
	t += dt
	var n := darkness() > 0.5
	if n != night:
		night = n
		emit_signal("nightfall" if n else "daybreak")
	var k: String = weather().kind
	if k != kind:
		kind = k
		weather_changed.emit(k)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_N:
		skip_phase()


## Jump to the next sunset (in the day) or sunrise (at night).
func skip_phase() -> void:
	var ct := fposmod(t, CYCLE)
	if ct < DAY_LEN - FADE:
		t += DAY_LEN - FADE - ct
	else:
		t += CYCLE - ct


func day_no() -> int:
	return int(floor(t / CYCLE)) + 1


## 0 = full day, 1 = full night.
func darkness(at := -1.0) -> float:
	var ct := fposmod(t if at < 0.0 else at, CYCLE)
	if ct >= DAY_LEN:
		return 1.0
	if ct < FADE:
		return 1.0 - ct / FADE
	if ct > DAY_LEN - FADE:
		return (ct - (DAY_LEN - FADE)) / FADE
	return 0.0


## 06:00 to 18:00 over the daylight, 18:00 to 06:00 over the night.
func clock_text() -> String:
	var ct := fposmod(t, CYCLE)
	var h := 6.0 + 12.0 * ct / DAY_LEN if ct < DAY_LEN else 18.0 + 12.0 * (ct - DAY_LEN) / NIGHT_LEN
	return "%02d:%02d" % [int(h) % 24, int(fmod(h, 1.0) * 60.0)]


## A game hour in seconds (for "turns in 2d 5h").
func hour_len() -> float:
	return CYCLE / 24.0


func date() -> Dictionary:
	var d := maxi(0, int(floor(t / CYCLE)))
	return {"m": (d / MONTH_DAYS) % 12, "day": (d % MONTH_DAYS) * 4 + 1, "year": d / (MONTH_DAYS * 12) + 1}


func date_text() -> String:
	var d := date()
	return "%d %s, day %d" % [d.day, MONTHS[d.m], day_no()]


static func _hash(n: int) -> float:
	# The same mixing as weather.js hash() (32-bit, unsigned at the end).
	var x := (n ^ 0x9e3779b9) & 0xffffffff
	x = _imul(x, 0x85ebca6b)
	x ^= x >> 13
	x = _imul(x, 0xc2b2ae35)
	x ^= x >> 16
	return float(x & 0xffffffff) / 4294967296.0


static func _imul(a: int, b: int) -> int:
	return (a * b) & 0xffffffff


func _mean_at(at: float) -> float:
	var x := at / CYCLE / MONTH_DAYS - 0.5
	var i := int(floor(x))
	var f := x - i
	var a: float = MEAN[posmod(i, 12)]
	var b: float = MEAN[posmod(i + 1, 12)]
	return a + (b - a) * f


## {kind, base (°C)} for game time `at` (default: now).
func weather(at := -1.0) -> Dictionary:
	var tt := t if at < 0.0 else at
	var p := int(floor(tt / PERIOD))
	var r := _hash(p)
	var r2 := _hash(p * 7 + 3)
	var m: int = date().m if at < 0.0 else (maxi(0, int(floor(tt / CYCLE))) / MONTH_DAYS) % 12
	var base := _mean_at(tt) + (_hash(int(floor(tt / CYCLE)) * 13 + 1) - 0.5) * 7.0
	var k := "clear"
	if r < WET[m]:
		var heavy := r2 < 0.25
		k = ("blizzard" if heavy else "snow") if base < 1.0 else ("storm" if heavy else "rain")
	elif r < WET[m] + 0.25:
		k = "cloudy"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wx="):
			k = a.substr(5)
	if OS.get_cmdline_user_args().has("--rain"):
		k = "rain"
	return {"kind": k, "base": base}


func wx() -> Dictionary:
	return WX[kind]


## The air now (°C): the season, the day's warm or cold spell, warmest at noon,
## colder at night, the weather.
func air_temp() -> float:
	var w := weather()
	var ct := fposmod(t, CYCLE)
	var noon := sin(PI * ct / DAY_LEN) if ct < DAY_LEN else 0.0
	return w.base + 3.0 * noon - 6.0 * darkness() + WX[w.kind].dt
