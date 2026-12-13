class_name LightTextures
extends RefCounted
## Texturas de luz generadas por código y cacheadas (sin assets).
##
## Todas miden SIZE x SIZE con la fuente en el centro; para que una luz alcance
## [code]r[/code] píxeles hay que usar [code]texture_scale = scale_for(r)[/code].

const SIZE := 128

static var _cones: Dictionary = {}
static var _vignette: Texture2D
static var _capsule: Texture2D

## Tamaño de la textura de cápsula (ancho x alto).
const CAPSULE_SIZE := Vector2i(256, 64)


## Escala de textura con la que la luz llega exactamente a [param radius] píxeles.
static func scale_for(radius: float) -> float:
	return radius / (SIZE * 0.5)


## Luz redonda con caída suave.
static func radial() -> Texture2D:
	return cone(360.0)


## Cono de [param angle_degrees] apuntando a +X (se orienta rotando la luz).
## El borde exterior cae en seco para que se lea hasta dónde llega la visión.
static func cone(angle_degrees: float) -> Texture2D:
	var key := clampi(roundi(angle_degrees), 1, 360)
	if _cones.has(key):
		return _cones[key]

	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2(SIZE, SIZE) * 0.5
	var half_angle := deg_to_rad(key) * 0.5
	var soft_edge := deg_to_rad(5.0)

	for y in SIZE:
		for x in SIZE:
			var offset := Vector2(x + 0.5, y + 0.5) - center
			var dist := offset.length() / (SIZE * 0.5)
			# Brillo casi plano que se corta cerca del borde del rango
			var value := (0.55 + 0.45 * (1.0 - dist)) * smoothstep(1.0, 0.82, dist)
			if key < 360:
				value *= clampf((half_angle - absf(offset.angle())) / soft_edge, 0.0, 1.0)
			image.set_pixel(x, y, Color(value, value, value, 1.0))

	var texture := ImageTexture.create_from_image(image)
	_cones[key] = texture
	return texture


## Luz alargada (un segmento horizontal con caída suave) para rayos: una sola
## fuente de luz a lo largo de toda su longitud. Se estira escalando el nodo.
static func capsule() -> Texture2D:
	if _capsule:
		return _capsule

	var image := Image.create(CAPSULE_SIZE.x, CAPSULE_SIZE.y, false, Image.FORMAT_RGBA8)
	var radius := CAPSULE_SIZE.y * 0.5
	var start := Vector2(radius, radius)
	var end := Vector2(CAPSULE_SIZE.x - radius, radius)
	for y in CAPSULE_SIZE.y:
		for x in CAPSULE_SIZE.x:
			var point := Vector2(x + 0.5, y + 0.5)
			# Distancia al segmento central, normalizada a 0..1
			var closest := Vector2(clampf(point.x, start.x, end.x), radius)
			var dist := point.distance_to(closest) / radius
			var value := pow(clampf(1.0 - dist, 0.0, 1.0), 1.4)
			image.set_pixel(x, y, Color(value, value, value, 1.0))

	_capsule = ImageTexture.create_from_image(image)
	return _capsule


## Viñeta para superponer a pantalla completa: transparente en el centro, opaca en los bordes.
static func vignette() -> Texture2D:
	if _vignette:
		return _vignette

	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2(SIZE, SIZE) * 0.5
	for y in SIZE:
		for x in SIZE:
			var dist := (Vector2(x + 0.5, y + 0.5) - center).length() / (SIZE * 0.5)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, smoothstep(0.55, 1.25, dist)))

	_vignette = ImageTexture.create_from_image(image)
	return _vignette
