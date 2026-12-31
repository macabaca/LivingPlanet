## Small flat-shaded geometry builder. Each finished miniature has a single surface.
extends RefCounted

var points := PackedVector3Array()
var normals := PackedVector3Array()
var pigments := PackedColorArray()
var triangles := PackedInt32Array()

func finish(mat: Material) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_COLOR] = pigments
	a[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, mat)
	return mesh

func face(corners: Array, color: Color) -> void:
	var a: Vector3 = corners[0]
	var b: Vector3 = corners[1]
	var c: Vector3 = corners[2]
	var n := (c - a).cross(b - a).normalized()
	var base := points.size()
	if n == Vector3.ZERO:
		return
	for p in corners:
		points.push_back(p)
		normals.push_back(n)
		pigments.push_back(color)
	for i in range(2, corners.size()):
		triangles.push_back(base)
		triangles.push_back(base + i - 1)
		triangles.push_back(base + i)

func box(pos: Vector3, size: Vector3, color: Color, rot := Basis.IDENTITY) -> void:
	var u := rot.x * size.x * 0.5
	var v := rot.y * size.y * 0.5
	var w := rot.z * size.z * 0.5
	var a := pos - u - v - w
	var b := pos + u - v - w
	var c := pos + u - v + w
	var d := pos - u - v + w
	var t := v * 2
	face([a, b, b+t, a+t], color)
	face([b, c, c+t, b+t], color)
	face([c, d, d+t, c+t], color)
	face([d, a, a+t, d+t], color)
	face([a+t, b+t, c+t, d+t], color)
	face([d, c, b, a], color)

func beam(a: Vector3, b: Vector3, width: float, color: Color, depth := 0.0) -> void:
	if depth <= 0:
		depth = width
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z)<0.98 else Vector3.UP).normalized()
	box((b+a)*0.5, Vector3(width, a.distance_to(b), depth), color, Basis(x,y,x.cross(y)))

## The profile is a stack of [radius, elevation] pairs in bottom-to-top order.
func rings(pos: Vector3, profile: Array, colors: Array, sides := 7, rot := Basis.IDENTITY, taper := 0.0) -> void:
	var prev := []
	for i in profile.size():
		var r: float = profile[i][0]
		var h: float = profile[i][1]
		var row := []
		for j in sides:
			var angle := TAU * j / sides + i * taper
			row.push_back(pos + rot * Vector3(cos(angle)*r, h, sin(angle)*r))
		if i == 0:
			var bottom := row.duplicate()
			bottom.reverse()
			face(bottom, colors[0])
		else:
			var col: Color = colors[mini(i-1, colors.size()-1)]
			for j in sides:
				var k := (j+1)%sides
				if r == 0:
					face([prev[j],prev[k],row[j]], col)
				elif taper:
					face([prev[j],prev[k],row[j]], col)
					face([prev[k],row[k],row[j]], col)
				else:
					face([prev[j],prev[k],row[k],row[j]], col)
		prev = row
	if profile[-1][0] != 0:
		face(prev, colors[-1])
