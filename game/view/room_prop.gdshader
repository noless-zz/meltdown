// The large props of a room (`RoomPropMeshes`, #2366): a plain lit surface in
// one colour a material. Its ambient is the room's, baked into each vertex in
// CUSTOM0 (`AmbientBake`, GFX-5) and already darkened towards the prop's base,
// so the shape reads in the dark with no light or texture added (GFX-4).
// Ambient and fog are worked out as `level_wall.gdshader` does them, so a prop
// sits in its room's light and fades into the dark with the walls behind it.
shader_type spatial;
render_mode ambient_light_disabled;

uniform vec3 albedo : source_color = vec3(0.3, 0.3, 0.3);
uniform float roughness_value = 0.8;
uniform float metallic_value = 0.0;
uniform vec3 fog_color : source_color = vec3(0.01, 0.012, 0.016);
uniform float fog_density = 0.035;

varying vec3 ambient;

void vertex() {
	ambient = CUSTOM0.rgb;
}

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	EMISSION = albedo * (1.0 - metallic_value) * ambient;
	FOG = vec4(fog_color, 1.0 - exp(-fog_density * length(VERTEX)));
}
