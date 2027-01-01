class_name GarageCars
extends RefCounted
## The cars you can own, what upgrades do, and dressing the player's car as any of them.

const ORDER := ["hatch", "van", "sedan", "ute", "interceptor", "swan"]
## body: number in RemoteCar.BODIES. rank: licence needed. force: newtons per wheel. corner: m/s2. load: bonus on parcels. ride: bonus on fares.
const CARS := {
	hatch = {name = "Banksia Hatch", body = 0, price = 0, rank = 0, top = 172.0, power = 92.0, force = 1700.0, corner = 9.6, roof = 1.45, load = 1.0, ride = 1.0, note = "Cheap, light and honest. Everyone starts somewhere."},
	van = {name = "Karri Van", body = 2, price = 4800, rank = 0, top = 158.0, power = 110.0, force = 1900.0, corner = 8.6, roof = 2.0, load = 1.4, ride = 0.8, note = "Parcels pay 40% more. Corners like a wardrobe."},
	sedan = {name = "Marri Sedan", body = 1, price = 9500, rank = 1, top = 208.0, power = 165.0, force = 2000.0, corner = 10.6, roof = 1.43, load = 1.0, ride = 1.35, note = "Passengers love it: fares pay 35% more."},
	ute = {name = "Jarrah Ute", body = 5, price = 16500, rank = 1, top = 212.0, power = 235.0, force = 2400.0, corner = 10.2, roof = 1.45, load = 1.3, ride = 1.0, note = "Rear tray, big engine, no apologies. Parcels pay 30% more."},
	interceptor = {name = "Ex-Police Interceptor", body = 1, price = 29000, rank = 2, top = 250.0, power = 345.0, force = 2500.0, corner = 12.0, roof = 1.43, load = 1.0, ride = 1.15, note = "Bought at auction. Knows all the shortcuts."},
	swan = {name = "Swan GT", body = 4, price = 62000, rank = 3, top = 300.0, power = 480.0, force = 2700.0, corner = 13.0, roof = 1.19, load = 0.8, ride = 1.2, note = "300 km/h. The freeway was never this short."},
}
const PAINTS := [Color(0.50, 0.02, 0.015), Color(0.80, 0.81, 0.82), Color(0.03, 0.03, 0.035), Color(0.02, 0.10, 0.42), Color(0.72, 0.42, 0.01), Color(0.02, 0.26, 0.12), Color(0.30, 0.32, 0.35), Color(0.62, 0.20, 0.02), Color(0.02, 0.33, 0.38), Color(0.28, 0.04, 0.34)]
const UPGRADES := {
	engine = ["Engine", "Quicker off the line and a higher top speed"],
	tyres = ["Tyres", "More grip in corners"],
	brakes = ["Brakes", "Stop sooner"],
	armour = ["Body", "Crashes hurt the car less"],
}
const MOST := 3


static func upgrade_price(id: String, level: int) -> int:
	return roundi((450.0 + CARS[id].price * 0.045) * (level + 1) / 10.0) * 10


## Gives the car the body, colour and abilities of `id`.
static func dress(car: PerthCar, id: String, paint: int, levels: Dictionary) -> void:
	var c: Dictionary = CARS[id]
	var e: int = levels.get("engine", 0)
	var t: int = levels.get("tyres", 0)
	car.kind = id
	car.top_speed_kmh = minf(c.top * (1.0 + 0.05 * e), 300.0)
	car.power_kw = c.power * (1.0 + 0.13 * e)
	car.wheel_force = c.force * (1.0 + 0.06 * e)
	car.cornering = c.corner + 0.6 * t
	car.cornering_at_top_speed = (c.corner + 0.6 * t) * 0.54
	car.brake_strength = 78.0 * (1.0 + 0.14 * levels.get("brakes", 0)) if id != "swan" else 90.0 * (1.0 + 0.1 * levels.get("brakes", 0))
	car.toughness = 1.0 + 0.35 * levels.get("armour", 0)
	car.wear(load(RemoteCar.BODIES[c.body]), PAINTS[clampi(paint, 0, PAINTS.size() - 1)], c.roof)
