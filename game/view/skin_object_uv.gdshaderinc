// Where a skin pack's picture lies on an object seen from outside: a robot,
// and the later asset groups of #1945 (SKN-1, proposed SKN-6, GFX-2).
// `SkinObjectUV` (skin_object_uv.gd) holds the same rule in GDScript for the
// tests; change both together.
//
// The rule is `skin_face_uv.gdshaderinc`'s, laid in the object's own space in
// metres, where a face's normal points out of the object, the side a pilot
// sees it from:
//
// - A side face (a normal that is mostly level in the object's frame): the
//   picture's top is the object's up and it reads unmirrored from outside.
// - The top (normal up) or the bottom (normal down): the picture's top points
//   to the object's forward, -Z, so an arrow drawn up the picture points the
//   way the object faces.
//
// A rounded object takes the face its normal leans most towards, as a box
// around it would, so the picture lies square on its front, back, sides, top
// and bottom and meets itself at an angle where two of them join.

// The picture's right and top on a face of outward normal `n`, as unit axes.
void skin_object_axes(vec3 n, out vec3 right, out vec3 up) {
	vec3 a = abs(n);
	vec3 face;
	if (a.y >= a.x && a.y >= a.z) {
		face = vec3(0.0, sign(n.y), 0.0);
		up = vec3(0.0, 0.0, -1.0);
	} else {
		face = a.x >= a.z ? vec3(sign(n.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(n.z));
		up = vec3(0.0, 1.0, 0.0);
	}
	// Looking at the face, against its normal, with `up` up: right is up x normal.
	right = cross(up, face);
}

// `p` is the point on the object in metres from its centre, `n` the outward
// normal there, both in the object's own frame; the result is in metres, `u`
// to the viewer's right and `v` down the picture.
vec2 skin_object_uv(vec3 p, vec3 n) {
	vec3 right;
	vec3 up;
	skin_object_axes(n, right, up);
	return vec2(dot(p, right), -dot(p, up));
}
