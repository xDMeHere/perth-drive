class_name Career
extends Node
## Money, licence, cars, records and places found. Saved as you go. With `on` false (free drive) everything is free and nothing is saved.

signal changed
signal earned(amount: int, why: String)
signal promoted(rank: int)

const FILE := "user://career.json"
const RANKS := [["L plates", 0], ["Red P plates", 500], ["Green P plates", 1700], ["Full licence", 4200], ["Perth legend", 9000]]
const FRESH := {version = 1, money = 250, points = 0, car = "hatch", cars = {hatch = {paint = 1, health = 100.0}}, found = [], records = {}, jobs = 0, parcels = 0, fares = 0, wins = 0, escapes = 0, busted = 0, metres = 0.0, seconds = 0.0, lesson = 0, place = []}

var on := false
var data: Dictionary = FRESH.duplicate(true)
var file := FILE
var _dirty := false
var _wait := 0.0


static func saved(at := FILE) -> bool:
	return FileAccess.file_exists(at)


func start(fresh: bool) -> void:
	on = true
	data = FRESH.duplicate(true)
	if not fresh:
		_read()
	save()
	changed.emit()


## Anything missing or nonsensical in the file falls back to a fresh start for that item.
func _read() -> void:
	for f in [file, file + ".bak"]:
		if not FileAccess.file_exists(f):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(f))
		if not d is Dictionary or int(d.get("version", 0)) != 1:
			continue
		for k in FRESH:
			var v: Variant = d.get(k)
			if FRESH[k] is int or FRESH[k] is float:
				if (v is float or v is int) and is_finite(v):
					data[k] = int(clampf(v, 0.0, 1.0e9)) if FRESH[k] is int else clampf(v, 0.0, 1.0e12)
			elif typeof(v) == typeof(FRESH[k]):
				data[k] = v
		for id in data.cars.keys():
			if not GarageCars.CARS.has(id) or not data.cars[id] is Dictionary:
				data.cars.erase(id)
		if data.cars.is_empty():
			data.cars = FRESH.cars.duplicate(true)
		if not data.cars.has(data.car):
			data.car = data.cars.keys()[0]
		return


func save() -> void:
	if not on:
		return
	_dirty = false
	# Write a new file first, so that a crash half way cannot lose the career.
	var f := FileAccess.open(file + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	if FileAccess.file_exists(file):
		DirAccess.rename_absolute(file, file + ".bak")
	DirAccess.rename_absolute(file + ".new", file)


func touch() -> void:
	_dirty = true
	changed.emit()


func _process(delta: float) -> void:
	_wait += delta
	if _wait > 4.0:
		_wait = 0.0
		if _dirty:
			save()


func rank() -> int:
	var r := 0
	for i in RANKS.size():
		if data.points >= RANKS[i][1]:
			r = i
	return r


## 0 to 1 towards the next licence.
func progress() -> float:
	var r := rank()
	if r == RANKS.size() - 1:
		return 1.0
	return float(data.points - RANKS[r][1]) / (RANKS[r + 1][1] - RANKS[r][1])


func earn(money: int, points: int, why: String) -> void:
	if not on:
		return
	var was := rank()
	data.money += money
	data.points += points
	earned.emit(money, why)
	if rank() > was:
		promoted.emit(rank())
	touch()


func lose(money: int) -> int:
	if not on:
		return 0
	var take := mini(money, data.money)
	data.money -= take
	touch()
	return take


func pay(money: int) -> bool:
	if not on:
		return true
	if data.money < money:
		return false
	data.money -= money
	touch()
	return true


func mine() -> Dictionary:
	return data.cars[data.car]


## True the first time you get somewhere.
func find(what: String) -> bool:
	if not on or what in data.found:
		return false
	data.found.append(what)
	touch()
	return true


## Remembers a time if it is the best so far.
func record(what: String, seconds: float) -> bool:
	if not on or seconds >= float(data.records.get(what, INF)):
		return false
	data.records[what] = seconds
	touch()
	return true
