shader_type canvas_item;

uniform vec4 flash_color : source_color = vec4(1.0);
uniform float opacity : hint_range(0.0,1.0) = 0.0;

void vertex() {
	// Called for every vertex the material is visible on.
}

void fragment() {
	// Called for every pixel the material is visible on.
	// COLOR contient déjà la texture multipliée par modulate / self_modulate du nœud
	// (rougeur du joueur à sa mort...) : la remultiplier assombrirait le sprite
	vec4 current_color = COLOR;
	if (current_color.a == 0.0){
		discard;
	}
	// Le flash ne change que la couleur, pas la transparence
	COLOR = vec4(mix(current_color.rgb, flash_color.rgb, opacity), current_color.a);
}

//void light() {
//	// Called for every pixel for every light affecting the CanvasItem.
//	// Uncomment to replace the default light processing function with this one.
//}
