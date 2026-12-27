shader_type canvas_item;

uniform vec4 flash_color : source_color = vec4(1.0);
uniform float opacity : hint_range(0.0,1.0) = 0.0;

// Ombrage dans le style du squelette (lumière en haut à gauche, ombres froides).
// Désactivé par défaut (joueur, squelette), activé dans Enemies/EnemyShader.tres
uniform float shading : hint_range(0.0,1.0) = 0.0;
uniform float desaturation : hint_range(0.0,1.0) = 0.22;
uniform float light_strength : hint_range(0.0,1.0) = 0.38;
uniform float shadow_strength : hint_range(0.0,1.0) = 0.6;
uniform vec4 light_color : source_color = vec4(0.851, 0.831, 0.769, 1.0);   // Os du squelette
uniform vec4 shadow_color : source_color = vec4(0.6, 0.56, 0.78, 1.0);      // Multiplie la couleur
uniform vec4 dark_color : source_color = vec4(0.322, 0.0, 0.176, 1.0);      // Remplace les noirs
uniform vec4 outline_color : source_color = vec4(0.325, 0.212, 0.337, 1.0); // Contour des sprites

void vertex() {
	// Called for every vertex the material is visible on.
}

// 1.0 si le pixel est vide ou fait partie du contour, sinon 0.0
float is_border(vec4 pixel) {
	if (pixel.a < 0.5 || distance(pixel.rgb, outline_color.rgb) < 0.04) {
		return 1.0;
	}
	return 0.0;
}

void fragment() {
	// Called for every pixel the material is visible on.
	// COLOR contient déjà la texture multipliée par modulate / self_modulate du nœud
	// (rougeur du joueur à sa mort...) : la remultiplier assombrirait le sprite
	vec4 current_color = COLOR;
	if (current_color.a == 0.0){
		discard;
	}

	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 uv = (floor(UV / px) + 0.5) * px;  // Centre du pixel du sprite
	if (shading > 0.0 && is_border(texture(TEXTURE, uv)) == 0.0) {
		vec3 color = current_color.rgb;
		float luminance = dot(color, vec3(0.299, 0.587, 0.114));

		// Couleurs moins vives, et noirs tirés vers le bordeaux
		color = mix(color, vec3(luminance), desaturation);
		color = mix(color, dark_color.rgb, 0.45 * (1.0 - smoothstep(0.1, 0.2, luminance)));

		// Bords en bas à droite (ombre) et en haut à gauche (lumière), sur 2 pixels
		float shadow = max(is_border(texture(TEXTURE, uv + vec2(px.x, 0.0))), is_border(texture(TEXTURE, uv + vec2(0.0, px.y))));
		float shadow_far = max(is_border(texture(TEXTURE, uv + vec2(px.x * 2.0, 0.0))), is_border(texture(TEXTURE, uv + vec2(0.0, px.y * 2.0))));
		shadow = max(shadow, shadow_far * 0.5);
		float light = max(is_border(texture(TEXTURE, uv - vec2(px.x, 0.0))), is_border(texture(TEXTURE, uv - vec2(0.0, px.y))));
		float light_far = max(is_border(texture(TEXTURE, uv - vec2(px.x * 2.0, 0.0))), is_border(texture(TEXTURE, uv - vec2(0.0, px.y * 2.0))));
		light = max(light, light_far * 0.45);
		if (shadow > 0.0) {
			light = 0.0;
		}
		light *= smoothstep(0.15, 0.35, luminance);  // Les zones sombres ne brillent pas

		color *= mix(vec3(1.0), shadow_color.rgb, shadow * shadow_strength);
		color = mix(color, light_color.rgb, light * light_strength);
		current_color.rgb = mix(current_color.rgb, color, shading);
	}

	// Le flash ne change que la couleur, pas la transparence
	COLOR = vec4(mix(current_color.rgb, flash_color.rgb, opacity), current_color.a);
}

//void light() {
//	// Called for every pixel for every light affecting the CanvasItem.
//	// Uncomment to replace the default light processing function with this one.
//}
