class_name CharacterMesh
extends RefCounted
## Greybox people. One mesh per "look" (cached). Height ~1.75 m, origin at
## the feet, facing -Z. Replace with real characters later.

static var _cache: Dictionary = {}

const LOOKS := {
	"player": {"shirt": Color("3b5a7a"), "pants": Color("2b2b30"), "skin": Color("c8956b"), "hair": Color("1c1714"), "extra": "backpack"},
	"mohammed": {"shirt": Color("e8e4da"), "pants": Color("3a3f4a"), "skin": Color("b98660"), "hair": Color("15110e"), "extra": "beard"},
	"officer": {"shirt": Color("4b5a3a"), "pants": Color("3d4a30"), "skin": Color("b07c56"), "hair": Color("15110e"), "extra": "cap"},
	"tout": {"shirt": Color("7a6a55"), "pants": Color("2f2f2f"), "skin": Color("a87450"), "hair": Color("201a15"), "extra": "moustache"},
	"elder": {"shirt": Color("d9d4c7"), "pants": Color("5a5248"), "skin": Color("b0805c"), "hair": Color("e0e0e0"), "extra": "shmagh"},
	"woman": {"shirt": Color("6a3d5a"), "pants": Color("2a2a35"), "skin": Color("c99a74"), "hair": Color("3a2a50"), "extra": "hijab"},
	"woman2": {"shirt": Color("2f5f6a"), "pants": Color("25252a"), "skin": Color("d0a07a"), "hair": Color("2a1d15"), "extra": "long_hair"},
	"kid": {"shirt": Color("d14a3a"), "pants": Color("2a3a6a"), "skin": Color("c9956b"), "hair": Color("1c1714"), "extra": "kid"},
	"traveler": {"shirt": Color("8a8a80"), "pants": Color("3a3530"), "skin": Color("c7a07c"), "hair": Color("3a2a20"), "extra": ""},
	"porter": {"shirt": Color("1f4f8a"), "pants": Color("1f2f4a"), "skin": Color("a87450"), "hair": Color("15110e"), "extra": "vest"},
}


static func get_mesh(look: String) -> ArrayMesh:
	if _cache.has(look):
		return _cache[look]
	var l: Dictionary = LOOKS.get(look, LOOKS.traveler)
	var s := 0.72 if l.extra == "kid" else 1.0
	var mb := MeshBuilder.new()
	var paint := func(c: Color) -> void: mb.color = c
	paint.call(l.pants)
	mb.box("placeholder_npc", Vector3(-0.1, 0.45, 0) * s, Vector3(0.15, 0.9, 0.18) * s)
	mb.box("placeholder_npc", Vector3(0.1, 0.45, 0) * s, Vector3(0.15, 0.9, 0.18) * s)
	paint.call(l.shirt)
	mb.box("placeholder_npc", Vector3(0, 1.2, 0) * s, Vector3(0.44, 0.62, 0.24) * s)
	mb.box("placeholder_npc", Vector3(-0.29, 1.18, 0) * s, Vector3(0.12, 0.6, 0.13) * s)
	mb.box("placeholder_npc", Vector3(0.29, 1.18, 0) * s, Vector3(0.12, 0.6, 0.13) * s)
	paint.call(l.skin)
	mb.sphere("placeholder_npc", Vector3(0, 1.64, 0) * s, Vector3(0.12, 0.14, 0.13) * s, 5, 8)
	mb.box("placeholder_npc", Vector3(-0.29, 0.84, 0) * s, Vector3(0.09, 0.1, 0.1) * s)
	mb.box("placeholder_npc", Vector3(0.29, 0.84, 0) * s, Vector3(0.09, 0.1, 0.1) * s)
	paint.call(l.hair)
	match l.extra:
		"hijab":
			paint.call(l.hair)
			mb.sphere("placeholder_npc", Vector3(0, 1.66, 0.01), Vector3(0.145, 0.16, 0.15), 5, 8)
			mb.box("placeholder_npc", Vector3(0, 1.5, 0.02), Vector3(0.3, 0.12, 0.26))
			paint.call(l.skin)
			mb.box("placeholder_npc", Vector3(0, 1.63, -0.115), Vector3(0.16, 0.18, 0.04))
		"shmagh":
			paint.call(Color("c43a3a"))
			mb.sphere("placeholder_npc", Vector3(0, 1.7, 0.01), Vector3(0.15, 0.1, 0.15), 4, 8)
			mb.box("placeholder_npc", Vector3(0, 1.48, 0.06), Vector3(0.34, 0.22, 0.22))
			paint.call(Color("1a1a1a"))
			mb.cylinder("placeholder_npc", Vector3(0, 1.74, 0), 0.13, 0.03, 10)
		"cap":
			mb.cylinder("placeholder_npc", Vector3(0, 1.72, 0), 0.14, 0.08, 10)
			mb.box("placeholder_npc", Vector3(0, 1.73, -0.15), Vector3(0.2, 0.02, 0.1))
		"long_hair":
			mb.sphere("placeholder_npc", Vector3(0, 1.68, 0.02), Vector3(0.135, 0.12, 0.14), 4, 8)
			mb.box("placeholder_npc", Vector3(0, 1.45, 0.08), Vector3(0.26, 0.35, 0.08))
		_:
			mb.sphere("placeholder_npc", Vector3(0, 1.71, 0.01) * s, Vector3(0.125, 0.07, 0.13) * s, 4, 8)
	match l.extra:
		"beard":
			paint.call(l.hair)
			mb.box("placeholder_npc", Vector3(0, 1.55, -0.08), Vector3(0.2, 0.1, 0.08))
		"moustache":
			paint.call(l.hair)
			mb.box("placeholder_npc", Vector3(0, 1.6, -0.125), Vector3(0.1, 0.02, 0.02))
		"backpack":
			paint.call(Color("5a4a3a"))
			mb.box("placeholder_npc", Vector3(0, 1.2, 0.2), Vector3(0.34, 0.45, 0.16))
		"vest":
			paint.call(Color("e6c21a"))
			mb.box("placeholder_npc", Vector3(0, 1.22, 0), Vector3(0.46, 0.5, 0.26))
	mb.color = Color.WHITE
	var mesh := mb.commit()
	_cache[look] = mesh
	return mesh
