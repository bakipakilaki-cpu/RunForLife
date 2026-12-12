class_name ProcAnim
extends RefCounted
## Procedural skeletal animation. Poses are dictionaries of bone -> Vector3 rotation in degrees about the
## model's rest axes (+X = character's left, +Y = up, +Z = forward). For a bone pointing up, +X bends it
## forward; for a limb hanging down, +X swings it backward. Left arm: +Z raises it sideways, right arm: -Z.

var sk: Skeleton3D
var idx := {}
var rest_local := {}
var grest := {}
var rest_pos := {}
var cur := {}            # bone -> current euler (deg), smoothed
var hips_cur := Vector3.ZERO
var kind := "human"

func _init(s: Skeleton3D, p_kind := "human") -> void:
	sk = s
	kind = p_kind
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		idx[n] = i
		rest_local[n] = sk.get_bone_rest(i).basis.get_rotation_quaternion()
		grest[n] = sk.get_bone_global_rest(i).basis.get_rotation_quaternion()
		rest_pos[n] = sk.get_bone_rest(i).origin

static func add(a: Dictionary, b: Dictionary, w := 1.0) -> Dictionary:
	var out := a.duplicate()
	for k in b:
		out[k] = out.get(k, Vector3.ZERO) + b[k] * w
	return out

static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a:
		out[k] = a[k].lerp(b.get(k, Vector3.ZERO), t)
	for k in b:
		if not out.has(k):
			out[k] = Vector3.ZERO.lerp(b[k], t)
	return out

static func masked(a: Dictionary, bones: Array) -> Dictionary:
	var out := {}
	for k in a:
		if bones.has(k):
			out[k] = a[k]
	return out

func apply(target: Dictionary, hips_offset: Vector3, delta: float, rate := 16.0) -> void:
	var k := 1.0 - exp(-rate * delta)
	for n in idx:
		var t: Vector3 = target.get(n, Vector3.ZERO)
		var c: Vector3 = cur.get(n, Vector3.ZERO)
		c = c.lerp(t, k)
		cur[n] = c
		var qr := Quaternion.from_euler(c * (PI / 180.0))
		var g: Quaternion = grest[n]
		var q: Quaternion = rest_local[n] * (g.inverse() * qr * g)
		sk.set_bone_pose_rotation(idx[n], q)
	hips_cur = hips_cur.lerp(hips_offset, k)
	if idx.has("hips"):
		sk.set_bone_pose_position(idx["hips"], rest_pos["hips"] + hips_cur)

# ------------------------------------------------------------------ base poses
static func stance_human(weapon: String) -> Dictionary:
	var p := {
		"upperarm_L": Vector3(4, 0, -30), "upperarm_R": Vector3(4, 0, 30),
		"forearm_L": Vector3(-14, 0, 0), "forearm_R": Vector3(-14, 0, 0),
		"hand_L": Vector3(-4, 0, 0), "hand_R": Vector3(-4, 0, 0),
		"fingers_L": Vector3(-20, 0, 0), "fingers_R": Vector3(-20, 0, 0),
		"clavicle_L": Vector3(0, 0, -3), "clavicle_R": Vector3(0, 0, 3),
	}
	match weapon:
		"mace":
			p["upperarm_R"] = Vector3(-6, 0, 24)
			p["forearm_R"] = Vector3(-62, 0, 0)
			p["hand_R"] = Vector3(-8, 0, 0)
			p["fingers_R"] = Vector3(-75, 0, 0)
		"sword":
			p["upperarm_R"] = Vector3(-10, 0, 26)
			p["forearm_R"] = Vector3(-58, 0, 0)
			p["hand_R"] = Vector3(-10, 0, 0)
			p["fingers_R"] = Vector3(-75, 0, 0)
		"sling":
			p["fingers_R"] = Vector3(-60, 0, 0)
	return p

static func breathe(t: float, amount := 1.0) -> Dictionary:
	var b := sin(t * 1.6)
	return {"chest": Vector3(-1.6 * b * amount, 0, 0), "spine": Vector3(0.8 * b * amount, 0, 0),
		"neck": Vector3(0.6 * b, 0, 0), "clavicle_L": Vector3(0, 0, 1.2 * b), "clavicle_R": Vector3(0, 0, -1.2 * b)}

static func locomotion(phase: float, speed01: float, run01: float) -> Dictionary:
	var s := sin(phase)
	var c := cos(phase)
	var leg := (24.0 + 20.0 * run01) * speed01
	var knee := (40.0 + 45.0 * run01) * speed01
	var arm := (16.0 + 30.0 * run01) * speed01
	var p := {}
	p["thigh_L"] = Vector3(-leg * s - 4.0 * speed01, 0, 0)
	p["thigh_R"] = Vector3(leg * s - 4.0 * speed01, 0, 0)
	p["shin_L"] = Vector3(knee * maxf(0.0, c) + 6.0 * speed01, 0, 0)
	p["shin_R"] = Vector3(knee * maxf(0.0, -c) + 6.0 * speed01, 0, 0)
	p["foot_L"] = Vector3(-0.35 * knee * maxf(0.0, c) + 6.0 * s * speed01, 0, 0)
	p["foot_R"] = Vector3(-0.35 * knee * maxf(0.0, -c) - 6.0 * s * speed01, 0, 0)
	p["upperarm_L"] = Vector3(arm * s, 0, 0)
	p["upperarm_R"] = Vector3(-arm * s, 0, 0)
	p["forearm_L"] = Vector3(-(8.0 + 30.0 * run01) * speed01, 0, 0)
	p["forearm_R"] = Vector3(-(8.0 + 30.0 * run01) * speed01, 0, 0)
	p["spine"] = Vector3(3.0 * speed01 + 9.0 * run01, 5.0 * s * speed01, 0)
	p["chest"] = Vector3(2.0 * run01, -7.0 * s * speed01, 0)
	p["hips"] = Vector3(0, 4.0 * s * speed01, 3.0 * s * speed01)
	p["neck"] = Vector3(-2.0 * run01, 0, 0)
	p["head"] = Vector3(-3.0 * run01, -2.0 * s * speed01, 0)
	return p

static func locomotion_bob(phase: float, speed01: float, run01: float) -> Vector3:
	return Vector3(0, -absf(cos(phase)) * (0.025 + 0.03 * run01) * speed01 - 0.02 * run01, 0)

static func crawl(phase: float, speed01: float) -> Dictionary:
	# on all fours: the whole body pitched forward, limbs brought back under it
	var s := sin(phase)
	var c := cos(phase)
	var a := 22.0 * speed01
	return {
		"hips": Vector3(78, 0, 4 * s * speed01),
		"spine": Vector3(6, 6 * s * speed01, 0), "chest": Vector3(4, -6 * s * speed01, 0),
		"neck": Vector3(-38, 0, 0), "head": Vector3(-42, 8 * s * speed01, 0),
		"thigh_L": Vector3(-88 - a * s, 0, 8), "thigh_R": Vector3(-88 + a * s, 0, -8),
		"shin_L": Vector3(95 + 25 * maxf(0.0, c) * speed01, 0, 0), "shin_R": Vector3(95 + 25 * maxf(0.0, -c) * speed01, 0, 0),
		"foot_L": Vector3(-30, 0, 0), "foot_R": Vector3(-30, 0, 0),
		"upperarm_L": Vector3(-82 + a * s, 0, -22), "upperarm_R": Vector3(-82 - a * s, 0, 22),
		"forearm_L": Vector3(-8 - 20 * maxf(0.0, -c) * speed01, 0, 0), "forearm_R": Vector3(-8 - 20 * maxf(0.0, c) * speed01, 0, 0),
		"hand_L": Vector3(60, 0, 0), "hand_R": Vector3(60, 0, 0),
		"fingers_L": Vector3(20, 0, 0), "fingers_R": Vector3(20, 0, 0),
	}

static func climb(phase: float, moving: float) -> Dictionary:
	## Real climbing: one hand reaches high while the other pulls, the opposite knee steps up.
	## phase only advances while the body actually moves up or down, so a still climber holds his grip.
	var s := sin(phase)
	var lift := absf(cos(phase)) * moving        # the short heave between two holds
	return {
		"hips": Vector3(-6, 0, 5 * s), "spine": Vector3(10 + 6 * lift, 7 * s, 0), "chest": Vector3(4, 5 * s, 0),
		"neck": Vector3(-18, -6 * s, 0), "head": Vector3(-20, -10 * s, 0),
		"upperarm_L": Vector3(-132 - 34 * s, 0, -14), "forearm_L": Vector3(-62 + 46 * s, 0, 0),
		"upperarm_R": Vector3(-132 + 34 * s, 0, 14), "forearm_R": Vector3(-62 - 46 * s, 0, 0),
		"hand_L": Vector3(-20, 0, 0), "hand_R": Vector3(-20, 0, 0),
		"fingers_L": Vector3(-55 - 20 * maxf(0.0, -s), 0, 0), "fingers_R": Vector3(-55 - 20 * maxf(0.0, s), 0, 0),
		"thigh_L": Vector3(-42 + 32 * s, 0, 8), "shin_L": Vector3(62 - 42 * s, 0, 0), "foot_L": Vector3(-22 + 10 * s, 0, 0),
		"thigh_R": Vector3(-42 - 32 * s, 0, -8), "shin_R": Vector3(62 + 42 * s, 0, 0), "foot_R": Vector3(-22 - 10 * s, 0, 0),
	}

static func airborne(vy: float) -> Dictionary:
	var up := clampf(vy / 6.0, -1.0, 1.0)
	return {
		"thigh_L": Vector3(-35 + 20 * up, 0, 4), "thigh_R": Vector3(-10 - 15 * up, 0, -4),
		"shin_L": Vector3(55, 0, 0), "shin_R": Vector3(35 + 20 * up, 0, 0),
		"upperarm_L": Vector3(-10, 0, 25 - 20 * up), "upperarm_R": Vector3(-10, 0, -25 + 20 * up),
		"spine": Vector3(6, 0, 0),
	}

static func float_drift(t: float) -> Dictionary:
	return {
		"spine": Vector3(8 + 3 * sin(t * 0.9), 0, 2 * sin(t * 0.6)), "chest": Vector3(6, 4 * sin(t * 0.7), 0),
		"neck": Vector3(10, 0, 0), "head": Vector3(14 + 4 * sin(t * 1.3), 10 * sin(t * 0.4), 8 * sin(t * 0.5)),
		"upperarm_L": Vector3(-30 + 6 * sin(t * 1.1), 0, -4), "upperarm_R": Vector3(-34 + 6 * sin(t * 1.0 + 1.0), 0, 4),
		"forearm_L": Vector3(-20, 0, 0), "forearm_R": Vector3(-24, 0, 0),
		"fingers_L": Vector3(10 * sin(t * 2.0), 0, 0), "fingers_R": Vector3(10 * sin(t * 2.2), 0, 0),
		"thigh_L": Vector3(-12, 0, 0), "thigh_R": Vector3(-6, 0, 0), "shin_L": Vector3(30, 0, 0), "shin_R": Vector3(24, 0, 0),
		"foot_L": Vector3(30, 0, 0), "foot_R": Vector3(30, 0, 0),
	}

static func twitch(t: float, amount: float) -> Dictionary:
	# horror jerks: sudden head snaps and finger spasms
	var j := pow(maxf(0.0, sin(t * 3.7) * sin(t * 1.9 + 1.0)), 8.0) * amount
	return {"head": Vector3(-12 * j, 28 * j * sign(sin(t * 0.7)), 18 * j), "neck": Vector3(0, 10 * j, 0),
		"fingers_L": Vector3(-30 * j, 0, 0), "fingers_R": Vector3(-30 * j, 0, 0)}

# ------------------------------------------------------------------ actions (keyframed)
## Each action: dur (s), keys: [[t01, pose]], hit: [t0, t1] (normalized), body: "upper" or "full"
const UPPER := ["spine", "chest", "neck", "head", "clavicle_L", "clavicle_R", "upperarm_L", "upperarm_R", "forearm_L",
	"forearm_R", "hand_L", "hand_R", "fingers_L", "fingers_R"]

static func action(name: String) -> Dictionary:
	match name:
		# ---- mace (heavy, wide, overhead)
		"mace_1": return {"dur": 0.72, "hit": [0.34, 0.5], "body": "full", "keys": [
			[0.0, {}],
			[0.3, {"spine": Vector3(-4, 38, 0), "chest": Vector3(-6, 30, 0), "upperarm_R": Vector3(-40, -10, -95), "forearm_R": Vector3(-80, 0, 0), "upperarm_L": Vector3(-30, 0, -20), "forearm_L": Vector3(-50, 0, 0), "thigh_R": Vector3(10, 0, 0), "thigh_L": Vector3(-14, 0, 0), "shin_L": Vector3(18, 0, 0)}],
			[0.48, {"spine": Vector3(12, -34, 0), "chest": Vector3(8, -34, 0), "upperarm_R": Vector3(-78, 30, -10), "forearm_R": Vector3(-14, 0, 0), "hand_R": Vector3(20, 0, 0), "upperarm_L": Vector3(10, 0, -35), "forearm_L": Vector3(-30, 0, 0), "thigh_L": Vector3(-26, 0, 0), "shin_L": Vector3(30, 0, 0), "thigh_R": Vector3(16, 0, 0)}],
			[1.0, {}]]}
		"mace_2": return {"dur": 0.7, "hit": [0.32, 0.5], "body": "full", "keys": [
			[0.0, {}],
			[0.28, {"spine": Vector3(-2, -30, 0), "chest": Vector3(-4, -32, 0), "upperarm_R": Vector3(-60, 0, 30), "forearm_R": Vector3(-95, 0, 0), "upperarm_L": Vector3(-20, 0, -40), "forearm_L": Vector3(-40, 0, 0)}],
			[0.48, {"spine": Vector3(10, 36, 0), "chest": Vector3(6, 32, 0), "upperarm_R": Vector3(-82, -20, -60), "forearm_R": Vector3(-10, 0, 0), "hand_R": Vector3(10, 0, 0), "upperarm_L": Vector3(14, 0, -30), "thigh_L": Vector3(-22, 0, 0), "shin_L": Vector3(26, 0, 0)}],
			[1.0, {}]]}
		"mace_3": return {"dur": 0.95, "hit": [0.46, 0.62], "body": "full", "keys": [
			[0.0, {}],
			[0.38, {"spine": Vector3(-14, 0, 0), "chest": Vector3(-12, 0, 0), "neck": Vector3(-8, 0, 0), "upperarm_R": Vector3(-170, 0, 10), "forearm_R": Vector3(-60, 0, 0), "upperarm_L": Vector3(-160, 0, -10), "forearm_L": Vector3(-60, 0, 0), "thigh_L": Vector3(-10, 0, 0)}],
			[0.58, {"spine": Vector3(32, 0, 0), "chest": Vector3(14, 0, 0), "upperarm_R": Vector3(-70, 0, 12), "forearm_R": Vector3(-6, 0, 0), "upperarm_L": Vector3(-62, 0, -12), "forearm_L": Vector3(-10, 0, 0), "thigh_L": Vector3(-38, 0, 0), "shin_L": Vector3(48, 0, 0), "thigh_R": Vector3(22, 0, 0), "shin_R": Vector3(30, 0, 0)}],
			[1.0, {}]]}
		"mace_heavy": return {"dur": 1.25, "hit": [0.55, 0.68], "body": "full", "keys": [
			[0.0, {}],
			[0.45, {"spine": Vector3(-18, 50, 0), "chest": Vector3(-14, 30, 0), "upperarm_R": Vector3(-175, 0, -20), "forearm_R": Vector3(-70, 0, 0), "upperarm_L": Vector3(-165, 0, 10), "forearm_L": Vector3(-70, 0, 0), "thigh_R": Vector3(18, 0, 0), "shin_R": Vector3(20, 0, 0), "thigh_L": Vector3(-20, 0, 0)}],
			[0.62, {"spine": Vector3(40, -10, 0), "chest": Vector3(18, -10, 0), "upperarm_R": Vector3(-60, 0, 10), "forearm_R": Vector3(0, 0, 0), "upperarm_L": Vector3(-55, 0, -10), "forearm_L": Vector3(-6, 0, 0), "thigh_L": Vector3(-48, 0, 0), "shin_L": Vector3(62, 0, 0), "thigh_R": Vector3(30, 0, 0), "shin_R": Vector3(40, 0, 0)}],
			[0.85, {"spine": Vector3(36, -10, 0), "upperarm_R": Vector3(-58, 0, 10), "upperarm_L": Vector3(-52, 0, -10), "thigh_L": Vector3(-44, 0, 0), "shin_L": Vector3(58, 0, 0)}],
			[1.0, {}]]}
		"plunge_air": return {"dur": 0.3, "hit": [], "body": "full", "keys": [
			[0.0, {}],
			[1.0, {"spine": Vector3(-10, 0, 0), "upperarm_R": Vector3(-175, 0, 5), "forearm_R": Vector3(-50, 0, 0), "upperarm_L": Vector3(-170, 0, -5), "forearm_L": Vector3(-50, 0, 0), "thigh_L": Vector3(-60, 0, 0), "shin_L": Vector3(80, 0, 0), "thigh_R": Vector3(-30, 0, 0), "shin_R": Vector3(60, 0, 0)}]]}
		"plunge_land": return {"dur": 0.75, "hit": [0.0, 0.25], "body": "full", "keys": [
			[0.0, {"spine": Vector3(40, 0, 0), "upperarm_R": Vector3(-50, 0, 10), "upperarm_L": Vector3(-45, 0, -10), "thigh_L": Vector3(-70, 0, 0), "shin_L": Vector3(110, 0, 0), "thigh_R": Vector3(10, 0, 0), "shin_R": Vector3(100, 0, 0), "foot_R": Vector3(-40, 0, 0)}],
			[0.45, {"spine": Vector3(34, 0, 0), "upperarm_R": Vector3(-48, 0, 10), "upperarm_L": Vector3(-42, 0, -10), "thigh_L": Vector3(-60, 0, 0), "shin_L": Vector3(95, 0, 0), "thigh_R": Vector3(6, 0, 0), "shin_R": Vector3(90, 0, 0)}],
			[1.0, {}]]}
		# ---- sword of light (fast slashes)
		"sword_1": return {"dur": 0.48, "hit": [0.3, 0.52], "body": "full", "keys": [
			[0.0, {}],
			[0.25, {"spine": Vector3(-2, 30, 0), "chest": Vector3(0, 26, 0), "upperarm_R": Vector3(-60, 0, -80), "forearm_R": Vector3(-70, 0, 0), "upperarm_L": Vector3(-20, 0, -24)}],
			[0.5, {"spine": Vector3(8, -30, 0), "chest": Vector3(4, -28, 0), "upperarm_R": Vector3(-80, 40, 0), "forearm_R": Vector3(-8, 0, 0), "upperarm_L": Vector3(10, 0, -40), "thigh_L": Vector3(-18, 0, 0), "shin_L": Vector3(20, 0, 0)}],
			[1.0, {}]]}
		"sword_2": return {"dur": 0.46, "hit": [0.28, 0.5], "body": "full", "keys": [
			[0.0, {}],
			[0.25, {"spine": Vector3(0, -28, 0), "chest": Vector3(0, -24, 0), "upperarm_R": Vector3(-70, 0, 40), "forearm_R": Vector3(-100, 0, 0)}],
			[0.5, {"spine": Vector3(6, 30, 0), "chest": Vector3(4, 28, 0), "upperarm_R": Vector3(-85, -30, -70), "forearm_R": Vector3(-6, 0, 0), "thigh_R": Vector3(-14, 0, 0)}],
			[1.0, {}]]}
		"sword_3": return {"dur": 0.6, "hit": [0.35, 0.55], "body": "full", "keys": [
			[0.0, {}],
			[0.3, {"spine": Vector3(-6, 20, 0), "upperarm_R": Vector3(-30, 0, 20), "forearm_R": Vector3(-120, 0, 0), "thigh_R": Vector3(12, 0, 0)}],
			[0.5, {"spine": Vector3(16, -14, 0), "chest": Vector3(6, -10, 0), "upperarm_R": Vector3(-92, 0, 10), "forearm_R": Vector3(-4, 0, 0), "hand_R": Vector3(-60, 0, 0), "thigh_L": Vector3(-40, 0, 0), "shin_L": Vector3(46, 0, 0), "thigh_R": Vector3(26, 0, 0)}],
			[1.0, {}]]}
		"sword_heavy": return {"dur": 0.95, "hit": [0.42, 0.7], "body": "full", "keys": [
			[0.0, {}],
			[0.35, {"spine": Vector3(-8, 70, 0), "chest": Vector3(-6, 40, 0), "upperarm_R": Vector3(-90, 0, -100), "forearm_R": Vector3(-40, 0, 0), "thigh_L": Vector3(-20, 0, 0), "shin_L": Vector3(30, 0, 0), "thigh_R": Vector3(10, 0, 0), "shin_R": Vector3(30, 0, 0)}],
			[0.7, {"spine": Vector3(10, -70, 0), "chest": Vector3(6, -40, 0), "upperarm_R": Vector3(-88, 0, 10), "forearm_R": Vector3(-4, 0, 0), "upperarm_L": Vector3(-30, 0, -70), "thigh_L": Vector3(-30, 0, 0), "shin_L": Vector3(40, 0, 0)}],
			[1.0, {}]]}
		# ---- shared human
		"block": return {"dur": 0.25, "hit": [], "body": "upper", "keys": [
			[0.0, {}],
			[1.0, {"upperarm_R": Vector3(-70, 0, -20), "forearm_R": Vector3(-95, 0, 0), "hand_R": Vector3(0, 0, 0), "upperarm_L": Vector3(-60, 0, 10), "forearm_L": Vector3(-100, 0, 0), "spine": Vector3(8, 0, 0), "head": Vector3(10, 0, 0)}]]}
		"hit": return {"dur": 0.4, "hit": [], "body": "upper", "keys": [
			[0.0, {}],
			[0.25, {"spine": Vector3(-18, 8, 0), "chest": Vector3(-10, 0, 0), "head": Vector3(-20, 10, 0), "upperarm_L": Vector3(-30, 0, -20), "upperarm_R": Vector3(-20, 0, 20)}],
			[1.0, {}]]}
		"interact": return {"dur": 0.8, "hit": [], "body": "upper", "keys": [
			[0.0, {}],
			[0.4, {"spine": Vector3(22, 0, 0), "upperarm_L": Vector3(-60, 0, 10), "forearm_L": Vector3(-30, 0, 0), "upperarm_R": Vector3(-55, 0, -10), "forearm_R": Vector3(-30, 0, 0)}],
			[1.0, {}]]}
		"boost": return {"dur": 1.6, "hit": [], "body": "full", "keys": [
			[0.0, {}],
			[0.3, {"spine": Vector3(26, 0, 0), "thigh_L": Vector3(-80, 0, 0), "shin_L": Vector3(95, 0, 0), "thigh_R": Vector3(-20, 0, 0), "shin_R": Vector3(120, 0, 0), "foot_R": Vector3(-30, 0, 0), "upperarm_L": Vector3(-50, 0, 20), "forearm_L": Vector3(-60, 0, 0), "upperarm_R": Vector3(-50, 0, -20), "forearm_R": Vector3(-60, 0, 0)}],
			[0.7, {"spine": Vector3(10, 0, 0), "thigh_L": Vector3(-30, 0, 0), "shin_L": Vector3(40, 0, 0), "upperarm_L": Vector3(-160, 0, 10), "forearm_L": Vector3(-20, 0, 0), "upperarm_R": Vector3(-160, 0, -10), "forearm_R": Vector3(-20, 0, 0)}],
			[1.0, {}]]}
		"mantle": return {"dur": 0.9, "hit": [], "body": "full", "keys": [
			[0.0, {"upperarm_L": Vector3(-150, 0, -14), "forearm_L": Vector3(-40, 0, 0), "upperarm_R": Vector3(-150, 0, 14), "forearm_R": Vector3(-40, 0, 0), "spine": Vector3(12, 0, 0), "head": Vector3(-20, 0, 0), "thigh_L": Vector3(-30, 0, 0), "shin_L": Vector3(50, 0, 0), "thigh_R": Vector3(-10, 0, 0), "shin_R": Vector3(30, 0, 0)}],
			[0.35, {"upperarm_L": Vector3(-40, 0, -20), "forearm_L": Vector3(-20, 0, 0), "upperarm_R": Vector3(-40, 0, 20), "forearm_R": Vector3(-20, 0, 0), "spine": Vector3(40, 0, 0), "head": Vector3(-10, 0, 0), "thigh_L": Vector3(-20, 0, 0), "shin_L": Vector3(40, 0, 0), "thigh_R": Vector3(-95, 0, 0), "shin_R": Vector3(120, 0, 0)}],
			[0.65, {"upperarm_L": Vector3(-10, 0, -15), "upperarm_R": Vector3(-10, 0, 15), "spine": Vector3(28, 0, 0), "thigh_L": Vector3(-60, 0, 0), "shin_L": Vector3(90, 0, 0), "thigh_R": Vector3(-50, 0, 0), "shin_R": Vector3(70, 0, 0)}],
			[1.0, {}]]}
		"throw": return {"dur": 0.7, "hit": [0.5, 0.56], "body": "upper", "keys": [
			[0.0, {}],
			[0.2, {"upperarm_R": Vector3(-120, 0, -60), "forearm_R": Vector3(-40, 0, 0), "spine": Vector3(-6, 30, 0), "upperarm_L": Vector3(-60, 0, 10)}],
			[0.35, {"upperarm_R": Vector3(-170, 0, -20), "forearm_R": Vector3(-30, 0, 0), "spine": Vector3(-6, 20, 0)}],
			[0.55, {"upperarm_R": Vector3(-80, 0, 0), "forearm_R": Vector3(-5, 0, 0), "spine": Vector3(14, -24, 0), "upperarm_L": Vector3(10, 0, -30)}],
			[1.0, {}]]}
		"point": return {"dur": 1.4, "hit": [], "body": "upper", "keys": [
			[0.0, {}],
			[0.25, {"upperarm_L": Vector3(-90, -20, 0), "forearm_L": Vector3(-5, 0, 0), "fingers_L": Vector3(0, 0, 0), "head": Vector3(-6, 0, 0)}],
			[0.8, {"upperarm_L": Vector3(-90, -20, 0), "forearm_L": Vector3(-5, 0, 0), "fingers_L": Vector3(0, 0, 0)}],
			[1.0, {}]]}
		"death": return {"dur": 1.2, "hit": [], "body": "full", "keys": [
			[0.0, {}],
			[0.35, {"spine": Vector3(30, 0, 10), "head": Vector3(30, 0, 0), "thigh_L": Vector3(-60, 0, 0), "shin_L": Vector3(100, 0, 0), "thigh_R": Vector3(-50, 0, 0), "shin_R": Vector3(110, 0, 0), "upperarm_L": Vector3(-10, 0, -10), "upperarm_R": Vector3(-10, 0, 10)}],
			[1.0, {"spine": Vector3(10, 0, 15), "head": Vector3(10, 30, 0), "thigh_L": Vector3(-10, 0, 10), "shin_L": Vector3(20, 0, 0), "thigh_R": Vector3(-30, 0, -5), "shin_R": Vector3(50, 0, 0), "upperarm_L": Vector3(-40, 0, 40), "upperarm_R": Vector3(20, 0, -10), "forearm_L": Vector3(-30, 0, 0)}]]}
		# ---- monsters
		"claw": return {"dur": 0.85, "hit": [0.45, 0.62], "body": "upper", "keys": [
			[0.0, {}],
			[0.38, {"spine": Vector3(-10, 25, 0), "chest": Vector3(-8, 15, 0), "upperarm_R": Vector3(-130, 0, -60), "forearm_R": Vector3(-40, 0, 0), "upperarm_L": Vector3(-60, 0, 30), "head": Vector3(-20, 0, 0)}],
			[0.58, {"spine": Vector3(26, -25, 0), "chest": Vector3(14, -18, 0), "upperarm_R": Vector3(-60, 40, 10), "forearm_R": Vector3(-10, 0, 0), "head": Vector3(10, 0, 0)}],
			[1.0, {}]]}
		"claw2": return {"dur": 0.95, "hit": [0.5, 0.66], "body": "upper", "keys": [
			[0.0, {}],
			[0.42, {"spine": Vector3(-14, 0, 0), "upperarm_R": Vector3(-150, 0, -30), "upperarm_L": Vector3(-150, 0, 30), "forearm_R": Vector3(-50, 0, 0), "forearm_L": Vector3(-50, 0, 0), "head": Vector3(-30, 0, 0)}],
			[0.62, {"spine": Vector3(34, 0, 0), "upperarm_R": Vector3(-50, 0, 0), "upperarm_L": Vector3(-50, 0, 0), "forearm_R": Vector3(-5, 0, 0), "forearm_L": Vector3(-5, 0, 0), "head": Vector3(20, 0, 0)}],
			[1.0, {}]]}
		"lunge": return {"dur": 0.9, "hit": [0.35, 0.6], "body": "full", "keys": [
			[0.0, {}],
			[0.3, {"spine": Vector3(30, 0, 0), "thigh_L": Vector3(-30, 0, 0), "shin_L": Vector3(70, 0, 0), "thigh_R": Vector3(10, 0, 0), "shin_R": Vector3(70, 0, 0), "upperarm_L": Vector3(-100, 0, 20), "upperarm_R": Vector3(-100, 0, -20), "head": Vector3(-40, 0, 0)}],
			[0.55, {"spine": Vector3(40, 0, 0), "thigh_L": Vector3(-60, 0, 0), "shin_L": Vector3(20, 0, 0), "thigh_R": Vector3(40, 0, 0), "shin_R": Vector3(10, 0, 0), "upperarm_L": Vector3(-150, 0, 20), "upperarm_R": Vector3(-150, 0, -20), "forearm_L": Vector3(-5, 0, 0), "forearm_R": Vector3(-5, 0, 0), "head": Vector3(-50, 0, 0)}],
			[1.0, {}]]}
		"scream": return {"dur": 1.6, "hit": [], "body": "upper", "keys": [
			[0.0, {}],
			[0.2, {"spine": Vector3(-20, 0, 0), "chest": Vector3(-14, 0, 0), "neck": Vector3(-20, 0, 0), "head": Vector3(-35, 0, 0), "upperarm_L": Vector3(-30, 0, 60), "upperarm_R": Vector3(-30, 0, -60), "forearm_L": Vector3(-30, 0, 0), "forearm_R": Vector3(-30, 0, 0), "fingers_L": Vector3(30, 0, 0), "fingers_R": Vector3(30, 0, 0)}],
			[0.8, {"spine": Vector3(-24, 0, 0), "chest": Vector3(-16, 0, 0), "neck": Vector3(-22, 0, 0), "head": Vector3(-40, 8, 0), "upperarm_L": Vector3(-34, 0, 66), "upperarm_R": Vector3(-34, 0, -66), "forearm_L": Vector3(-34, 0, 0), "forearm_R": Vector3(-34, 0, 0)}],
			[1.0, {}]]}
		"slam": return {"dur": 1.6, "hit": [0.55, 0.66], "body": "full", "keys": [
			[0.0, {}],
			[0.45, {"spine": Vector3(-20, 0, 0), "chest": Vector3(-14, 0, 0), "upperarm_R": Vector3(-175, 0, 10), "upperarm_L": Vector3(-170, 0, -10), "forearm_R": Vector3(-50, 0, 0), "forearm_L": Vector3(-50, 0, 0), "thigh_R": Vector3(10, 0, 0)}],
			[0.6, {"spine": Vector3(45, 0, 0), "chest": Vector3(15, 0, 0), "upperarm_R": Vector3(-50, 0, 10), "upperarm_L": Vector3(-45, 0, -10), "forearm_R": Vector3(-5, 0, 0), "forearm_L": Vector3(-5, 0, 0), "thigh_L": Vector3(-40, 0, 0), "shin_L": Vector3(50, 0, 0), "thigh_R": Vector3(25, 0, 0), "shin_R": Vector3(40, 0, 0)}],
			[0.85, {"spine": Vector3(42, 0, 0), "upperarm_R": Vector3(-48, 0, 10), "upperarm_L": Vector3(-44, 0, -10)}],
			[1.0, {}]]}
		"sweep": return {"dur": 1.3, "hit": [0.45, 0.65], "body": "full", "keys": [
			[0.0, {}],
			[0.4, {"spine": Vector3(-6, 60, 0), "chest": Vector3(-4, 30, 0), "upperarm_R": Vector3(-80, 0, -100), "forearm_R": Vector3(-30, 0, 0), "upperarm_L": Vector3(-80, 0, -40), "forearm_L": Vector3(-40, 0, 0)}],
			[0.65, {"spine": Vector3(12, -60, 0), "chest": Vector3(6, -30, 0), "upperarm_R": Vector3(-80, 0, 30), "upperarm_L": Vector3(-80, 0, 60)}],
			[1.0, {}]]}
		"grab": return {"dur": 1.4, "hit": [0.4, 0.55], "body": "upper", "keys": [
			[0.0, {}],
			[0.3, {"spine": Vector3(-8, 0, 0), "upperarm_R": Vector3(-130, 0, -30), "forearm_R": Vector3(-40, 0, 0), "head": Vector3(-20, 0, 0)}],
			[0.5, {"spine": Vector3(30, 0, 0), "upperarm_R": Vector3(-95, 0, 0), "forearm_R": Vector3(0, 0, 0), "fingers_R": Vector3(-20, 0, 0), "head": Vector3(20, 0, 0)}],
			[0.75, {"spine": Vector3(10, 0, 0), "upperarm_R": Vector3(-60, 0, 0), "forearm_R": Vector3(-60, 0, 0), "fingers_R": Vector3(-70, 0, 0)}],
			[1.0, {}]]}
		"summon": return {"dur": 1.8, "hit": [], "body": "upper", "keys": [
			[0.0, {}],
			[0.3, {"spine": Vector3(-12, 0, 0), "upperarm_L": Vector3(-160, 0, 40), "upperarm_R": Vector3(-160, 0, -40), "forearm_L": Vector3(-10, 0, 0), "forearm_R": Vector3(-10, 0, 0), "head": Vector3(-30, 0, 0), "fingers_L": Vector3(30, 0, 0), "fingers_R": Vector3(30, 0, 0)}],
			[0.8, {"spine": Vector3(-14, 0, 0), "upperarm_L": Vector3(-165, 0, 45), "upperarm_R": Vector3(-165, 0, -45), "head": Vector3(-34, 0, 0)}],
			[1.0, {}]]}
		"stagger": return {"dur": 0.9, "hit": [], "body": "full", "keys": [
			[0.0, {}],
			[0.3, {"spine": Vector3(-24, 10, 0), "chest": Vector3(-10, 0, 0), "head": Vector3(-30, 14, 0), "thigh_L": Vector3(20, 0, 0), "shin_L": Vector3(30, 0, 0), "upperarm_L": Vector3(-40, 0, 50), "upperarm_R": Vector3(-40, 0, -50)}],
			[1.0, {}]]}
		"leap": return {"dur": 0.8, "hit": [0.3, 0.75], "body": "full", "keys": [
			[0.0, {}],
			[0.25, {"hips": Vector3(30, 0, 0), "thigh_L": Vector3(-80, 0, 0), "thigh_R": Vector3(-80, 0, 0), "shin_L": Vector3(120, 0, 0), "shin_R": Vector3(120, 0, 0), "upperarm_L": Vector3(-150, 0, 30), "upperarm_R": Vector3(-150, 0, -30)}],
			[0.6, {"hips": Vector3(50, 0, 0), "thigh_L": Vector3(-20, 0, 0), "thigh_R": Vector3(-20, 0, 0), "shin_L": Vector3(20, 0, 0), "shin_R": Vector3(20, 0, 0), "upperarm_L": Vector3(-170, 0, 20), "upperarm_R": Vector3(-170, 0, -20), "head": Vector3(-50, 0, 0)}],
			[1.0, {}]]}
	return {}

static func sample(act: Dictionary, t01: float) -> Dictionary:
	var keys: Array = act.keys
	if keys.is_empty():
		return {}
	if t01 <= keys[0][0]:
		return keys[0][1]
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t01 <= b[0]:
			var u: float = (t01 - a[0]) / maxf(0.0001, b[0] - a[0])
			u = u * u * (3.0 - 2.0 * u)
			return mix(a[1], b[1], u)
	return keys[keys.size() - 1][1]
