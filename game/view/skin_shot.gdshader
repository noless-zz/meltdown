// A shot's glowing core (#1309, CMB-1, GFX-2) and the skin pack's pattern
// along it (`Skins`, target `weapons`, #1986, part 3c of #1945; SKN-1, SKN-2,
// proposed SKN-6). `ShotSkin` builds the material, one per weapon, shared by
// all its shots; the trail, the muzzle flash and the shot's light are other
// materials and never read the pack.
//
// Unshaded, as the plain glowing material before skins was: the mine is lit
// by what glows (LGT-1). Without a pack, as under `default`, the core is its
// weapon's colour. With a pack, the pack's colour picture is read along the
// core's length (the mesh's Y, the flight direction, in metres over the
// slot's tile, along the picture's middle row) and only its brightness is
// used: it scales the weapon's colour between `skin_floor` and 1, so the core
// never changes hue and never goes darker than the floor, and each gun's shot
// is still known by its colour under any pack (SKN-2).
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 core_color : source_color = vec3(1.0, 0.6, 0.2);
// How dark the pack may make the core at the picture's black.
uniform float skin_floor : hint_range(0.0, 1.0) = 0.6;
uniform bool skin_use_albedo = false;
uniform bool skin_use_normal = false;
uniform bool skin_use_roughness = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 0.25;

varying float along_m;

void vertex() {
	// +Y leads; the picture runs from the shot's nose back along it.
	along_m = -VERTEX.y;
}

void fragment() {
	float brightness = 1.0;
	if (skin_use_albedo) {
		vec3 seen = texture(skin_albedo, vec2(along_m / skin_tile, 0.5)).rgb;
		float luma = dot(seen, vec3(0.2126, 0.7152, 0.0722));
		brightness = mix(skin_floor, 1.0, clamp(luma, 0.0, 1.0));
	}
	ALBEDO = core_color * brightness;
}
