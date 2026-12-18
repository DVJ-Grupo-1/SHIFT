class_name PixelFont
extends RefCounted
## Fuente de píxeles del juego, generada por código: cada letra es una rejilla
## de 5x7 dibujada a mano más abajo. No hay fichero de fuente que importar.
##
## Solo tiene mayúsculas; las minúsculas y las vocales con tilde usan la misma
## letra. Úsala siempre a tamaños múltiplos de [constant SIZE] y con filtro
## NEAREST para que no se emborrone.

## Alto de línea de la fuente en píxeles (las letras miden 5x7).
const SIZE := 8
const GLYPH := Vector2i(5, 7)
const COLUMNS := 16
const ALIASES := {
	"Á": "A", "É": "E", "Í": "I", "Ó": "O", "Ú": "U", "Ü": "U", "Ñ": "N",
	"á": "A", "é": "E", "í": "I", "ó": "O", "ú": "U", "ü": "U", "ñ": "N",
	"¡": "!", "¿": "?",
}
const GLYPHS := {
	"A": ".###.|#...#|#...#|#####|#...#|#...#|#...#",
	"B": "####.|#...#|#...#|####.|#...#|#...#|####.",
	"C": ".###.|#...#|#....|#....|#....|#...#|.###.",
	"D": "####.|#...#|#...#|#...#|#...#|#...#|####.",
	"E": "#####|#....|#....|####.|#....|#....|#####",
	"F": "#####|#....|#....|####.|#....|#....|#....",
	"G": ".###.|#...#|#....|#.###|#...#|#...#|.###.",
	"H": "#...#|#...#|#...#|#####|#...#|#...#|#...#",
	"I": ".###.|..#..|..#..|..#..|..#..|..#..|.###.",
	"J": "..###|...#.|...#.|...#.|...#.|#..#.|.##..",
	"K": "#...#|#..#.|#.#..|##...|#.#..|#..#.|#...#",
	"L": "#....|#....|#....|#....|#....|#....|#####",
	"M": "#...#|##.##|#.#.#|#.#.#|#...#|#...#|#...#",
	"N": "#...#|##..#|#.#.#|#..##|#...#|#...#|#...#",
	"O": ".###.|#...#|#...#|#...#|#...#|#...#|.###.",
	"P": "####.|#...#|#...#|####.|#....|#....|#....",
	"Q": ".###.|#...#|#...#|#...#|#.#.#|#..#.|.##.#",
	"R": "####.|#...#|#...#|####.|#.#..|#..#.|#...#",
	"S": ".####|#....|#....|.###.|....#|....#|####.",
	"T": "#####|..#..|..#..|..#..|..#..|..#..|..#..",
	"U": "#...#|#...#|#...#|#...#|#...#|#...#|.###.",
	"V": "#...#|#...#|#...#|#...#|#...#|.#.#.|..#..",
	"W": "#...#|#...#|#...#|#.#.#|#.#.#|##.##|#...#",
	"X": "#...#|#...#|.#.#.|..#..|.#.#.|#...#|#...#",
	"Y": "#...#|#...#|.#.#.|..#..|..#..|..#..|..#..",
	"Z": "#####|....#|...#.|..#..|.#...|#....|#####",
	"0": ".###.|#...#|#..##|#.#.#|##..#|#...#|.###.",
	"1": "..#..|.##..|..#..|..#..|..#..|..#..|.###.",
	"2": ".###.|#...#|....#|...#.|..#..|.#...|#####",
	"3": "####.|....#|....#|.###.|....#|....#|####.",
	"4": "...#.|..##.|.#.#.|#..#.|#####|...#.|...#.",
	"5": "#####|#....|####.|....#|....#|#...#|.###.",
	"6": ".###.|#....|#....|####.|#...#|#...#|.###.",
	"7": "#####|....#|...#.|..#..|..#..|..#..|..#..",
	"8": ".###.|#...#|#...#|.###.|#...#|#...#|.###.",
	"9": ".###.|#...#|#...#|.####|....#|....#|.###.",
	" ": ".....|.....|.....|.....|.....|.....|.....",
	".": ".....|.....|.....|.....|.....|.##..|.##..",
	",": ".....|.....|.....|.....|.##..|.##..|.#...",
	":": ".....|.##..|.##..|.....|.##..|.##..|.....",
	"·": ".....|.....|.....|.##..|.##..|.....|.....",
	"-": ".....|.....|.....|#####|.....|.....|.....",
	"_": ".....|.....|.....|.....|.....|.....|#####",
	"+": ".....|..#..|..#..|#####|..#..|..#..|.....",
	"=": ".....|.....|#####|.....|#####|.....|.....",
	"*": ".....|#.#.#|.###.|#####|.###.|#.#.#|.....",
	"/": "....#|....#|...#.|..#..|.#...|#....|#....",
	"\\": "#....|#....|.#...|..#..|...#.|....#|....#",
	"|": "..#..|..#..|..#..|..#..|..#..|..#..|..#..",
	"<": "...#.|..#..|.#...|#....|.#...|..#..|...#.",
	">": ".#...|..#..|...#.|....#|...#.|..#..|.#...",
	"[": ".###.|.#...|.#...|.#...|.#...|.#...|.###.",
	"]": ".###.|...#.|...#.|...#.|...#.|...#.|.###.",
	"(": "...#.|..#..|.#...|.#...|.#...|..#..|...#.",
	")": ".#...|..#..|...#.|...#.|...#.|..#..|.#...",
	"!": "..#..|..#..|..#..|..#..|..#..|.....|..#..",
	"?": ".###.|#...#|....#|...#.|..#..|.....|..#..",
	"#": ".#.#.|.#.#.|#####|.#.#.|#####|.#.#.|.#.#.",
	"$": "..#..|.####|#.#..|.###.|..#.#|####.|..#..",
	"%": "##..#|##..#|...#.|..#..|.#...|#..##|#..##",
	"&": ".##..|#..#.|#.#..|.#...|#.#.#|#..#.|.##.#",
	"'": "..#..|..#..|.....|.....|.....|.....|.....",
	"\"": ".#.#.|.#.#.|.....|.....|.....|.....|.....",
}

static var _font: FontFile


static func get_font() -> FontFile:
	if _font:
		return _font
	var keys := GLYPHS.keys()
	var cell := GLYPH + Vector2i(1, 1)
	var rows := ceili(float(keys.size()) / COLUMNS)
	var image := Image.create(COLUMNS * cell.x, rows * cell.y, false, Image.FORMAT_RGBA8)
	var slots := {}
	for index in keys.size():
		var origin := Vector2i(index % COLUMNS, index / COLUMNS) * cell
		var lines: PackedStringArray = (GLYPHS[keys[index]] as String).split("|")
		for y in GLYPH.y:
			for x in GLYPH.x:
				if lines[y][x] == "#":
					image.set_pixelv(origin + Vector2i(x, y), Color.WHITE)
		slots[keys[index]] = origin

	var font := FontFile.new()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.fixed_size = SIZE
	font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var size := Vector2i(SIZE, 0)
	font.set_cache_ascent(0, SIZE, GLYPH.y)
	font.set_cache_descent(0, SIZE, SIZE - GLYPH.y)
	font.set_texture_image(0, size, 0, image)
	for key: String in slots:
		_add(font, size, key.unicode_at(0), slots[key])
		# Las minúsculas se dibujan con su mayúscula
		var lower := key.to_lower()
		if lower != key:
			_add(font, size, lower.unicode_at(0), slots[key])
	for alias: String in ALIASES:
		_add(font, size, alias.unicode_at(0), slots[ALIASES[alias]])
	_font = font
	return font


static func _add(font: FontFile, size: Vector2i, code: int, origin: Vector2i) -> void:
	font.set_glyph_advance(0, SIZE, code, Vector2(GLYPH.x + 1, 0))
	font.set_glyph_offset(0, size, code, Vector2(0, -GLYPH.y))
	font.set_glyph_size(0, size, code, Vector2(GLYPH))
	font.set_glyph_uv_rect(0, size, code, Rect2(origin, GLYPH))
	font.set_glyph_texture_idx(0, size, code, 0)
