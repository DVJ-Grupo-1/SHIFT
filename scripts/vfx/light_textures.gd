class_name LightTextures
extends RefCounted
## Texturas de luz generadas por código y cacheadas (sin assets), con aspecto
## de pixel art: un texel por píxel del mundo y el brillo escalonado en bandas
## en lugar de un degradado continuo.

## Radio en píxeles de la textura redonda genérica.
const RADIAL_RADIUS := 128
## Escalones de brillo entre el centro y el borde de una luz.
const BANDS := 6
## Tamaño de la textura de cápsula (ancho x alto).
const CAPSULE_SIZE := Vector2i(256, 64)

static var _cones: Dictionary = {}
static var _vignette: Texture2D
static var _capsule: Texture2D


## Escala con la que la textura redonda ([method radial]) alcanza [param radius] píxeles.
static func scale_for(radius: float) -> float:
	return radius / RADIAL_RADIUS


## Luz redonda. Se escala con [method scale_for].
static func radial() -> Texture2D:
	return cone(360.0, RADIAL_RADIUS)


## Cono de [param angle_degrees] apuntando a +X (se orienta rotando la luz), con
## alcance de [param radius] píxeles. La textura mide el doble del radio, así
## que con texture_scale = 1 cada texel es un píxel del mundo.
## [param core_radius] añade un pequeño círculo de luz alrededor del origen, para
## que el cono no nazca de un punto afilado sino de una fuente con cuerpo.
static func cone(angle_degrees: float, radius: float = RADIAL_RADIUS, core_radius: float = 0.0) -> Texture2D:
	var angle := clampi(roundi(angle_degrees), 1, 360)
	var reach := maxi(roundi(radius), 8)
	var core := clampf(core_radius, 0.0, reach) / reach
	var key := Vector3i(angle, reach, roundi(core_radius))
	if _cones.has(key):
		return _cones[key]

	var size := reach * 2
	var half_angle := deg_to_rad(angle) * 0.5
	var data := PackedByteArray()
	data.resize(size * size)
	for y in size:
		var dy := y + 0.5 - reach
		for x in size:
			var dx := x + 0.5 - reach
			var dist := sqrt(dx * dx + dy * dy) / reach
			if dist >= 1.0:
				continue
			# Borde del cono en seco: se lee exactamente hasta dónde llega la visión.
			# Fuera del cono solo se ilumina el círculo que rodea a la fuente.
			if angle < 360 and dist > core and absf(atan2(dy, dx)) > half_angle:
				continue
			data[y * size + x] = _banded(0.5 + 0.5 * (1.0 - dist))

	var texture := ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_L8, data))
	_cones[key] = texture
	return texture


## Luz alargada (un segmento horizontal) para rayos: una sola fuente de luz a lo
## largo de toda su longitud. Se estira escalando el nodo.
static func capsule() -> Texture2D:
	if _capsule:
		return _capsule

	var width := CAPSULE_SIZE.x
	var height := CAPSULE_SIZE.y
	var radius := height * 0.5
	var data := PackedByteArray()
	data.resize(width * height)
	for y in height:
		for x in width:
			var point := Vector2(x + 0.5, y + 0.5)
			# Distancia al segmento central, normalizada a 0..1
			var closest := Vector2(clampf(point.x, radius, width - radius), radius)
			var dist := point.distance_to(closest) / radius
			if dist < 1.0:
				data[y * width + x] = _banded(1.0 - dist)

	_capsule = ImageTexture.create_from_image(Image.create_from_data(width, height, false, Image.FORMAT_L8, data))
	return _capsule


## Viñeta para superponer a pantalla completa: transparente en el centro, opaca en los bordes.
static func vignette() -> Texture2D:
	if _vignette:
		return _vignette

	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var dist := (Vector2(x + 0.5, y + 0.5) - center).length() / (size * 0.5)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, smoothstep(0.55, 1.25, dist)))

	_vignette = ImageTexture.create_from_image(image)
	return _vignette


## Convierte un brillo 0..1 en uno de los BANDS escalones (byte 0..255).
static func _banded(value: float) -> int:
	var step := ceilf(clampf(value, 0.0, 1.0) * BANDS) / BANDS
	return int(step * 255.0)
