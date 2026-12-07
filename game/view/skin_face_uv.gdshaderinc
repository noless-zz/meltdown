// Where a skin pack's picture lies on a flat face of a box (#1945, SKN-1,
// GFX-2). `SkinFaceUV` (skin_face_uv.gd) holds the same rule in GDScript for
// the tests; change both together.
//
// The picture reads the right way up and unmirrored from the side the face's
// normal points to, which on a room's wall or floor is the inside of the room.
// Before #1945 opposite faces shared one layout, so one of each pair showed
// the picture mirrored, and `v` grew upward while an image's rows run down, so
// every picture stood on its head.
//
// - A wall (a face whose normal is mostly level): the picture's top is up.
// - A floor (normal up) or a ceiling (normal down): the picture's top points
//   to +Z, the home base's back wall with the hangar door in it. Standing on
//   the floor facing the door, the picture reads the right way up.
//
// `p` is the point on the part in metres, `n` the face's normal on the part;
// the result is in metres, `u` to the viewer's right and `v` down the picture.
vec2 skin_face_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	vec3 face;
	vec3 up;
	if (a.y >= a.x && a.y >= a.z) {
		face = vec3(0.0, sign(n.y), 0.0);
		up = vec3(0.0, 0.0, 1.0);
	} else {
		face = a.x >= a.z ? vec3(sign(n.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(n.z));
		up = vec3(0.0, 1.0, 0.0);
	}
	// Looking at the face, against its normal, with `up` up: right is up x normal.
	return vec2(dot(p, cross(up, face)), -dot(p, up));
}
