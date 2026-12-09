// The worn surface on the home base room's merged hangar details (#1397,
// `HubRoomDetails`, GFX-2, PRF-4). Pieces that share a material are one mesh,
// so an instance uniform cannot hold each piece's size; each vertex carries
// its piece's values instead: CUSTOM0 is the position on the piece and 1 on a
// box, CUSTOM1 the piece's size and its skin rule (`HubRoomSkin`, #1991),
// CUSTOM2 the normal on the piece, CUSTOM3 the piece's turn as a quaternion.
shader_type spatial;

#include "res://view/hub_room_wear.gdshaderinc"

// The rotation matrix of unit quaternion `q` (x, y, z, w): its columns are
// the piece's axes in the mesh's space.
mat3 piece_turn(vec4 q) {
	return mat3(
		vec3(1.0 - 2.0 * (q.y * q.y + q.z * q.z), 2.0 * (q.x * q.y + q.z * q.w), 2.0 * (q.x * q.z - q.y * q.w)),
		vec3(2.0 * (q.x * q.y - q.z * q.w), 1.0 - 2.0 * (q.x * q.x + q.z * q.z), 2.0 * (q.y * q.z + q.x * q.w)),
		vec3(2.0 * (q.x * q.z + q.y * q.w), 2.0 * (q.y * q.z - q.x * q.w), 1.0 - 2.0 * (q.x * q.x + q.y * q.y)));
}

void vertex() {
	local_position = CUSTOM0.xyz;
	piece_box = CUSTOM0.w;
	piece_size = CUSTOM1.xyz;
	piece_skin = CUSTOM1.w;
	local_normal = CUSTOM2.xyz;
	mat3 turn = piece_turn(CUSTOM3);
	piece_view_x = (MODELVIEW_MATRIX * vec4(turn[0], 0.0)).xyz;
	piece_view_y = (MODELVIEW_MATRIX * vec4(turn[1], 0.0)).xyz;
	piece_view_z = (MODELVIEW_MATRIX * vec4(turn[2], 0.0)).xyz;
}
