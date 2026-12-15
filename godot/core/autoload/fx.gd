extends Node
## Autoload `Fx`: shared visual helpers (Bayer matrix, glow stamps, screen flash).

const BAYER: Array[Array] = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

## Capture mode: no particles, flicker frozen at phase 0, fixed RNG seed.
var capture_mode: bool = false
var rng := RandomNumberGenerator.new()
var _flash_layer: CanvasLayer
var _flash: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SymbolFont.install()  # pixel arrows, triangles and squares the UI fonts lack; no `liga`
	_flash_layer = CanvasLayer.new()
	_flash_layer.layer = 45
	add_child(_flash_layer)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_layer.add_child(_flash)


static func bayer(x: int, y: int) -> float:
	return BAYER[posmod(y, 4)][posmod(x, 4)] / 16.0


## Whether a stage pixel with intensity v (0..1) is lit under ordered dithering.
static func dither(x: int, y: int, v: float) -> bool:
	return v > bayer(x, y)


## A dithered glow stamp: an Image of a radial/elliptic falloff, quantised with Bayer.
static func glow_image(rx: int, ry: int, color: Color, strength: float, steps: int = 4) -> Image:
	var img := Image.create(rx * 2 + 1, ry * 2 + 1, false, Image.FORMAT_RGBA8)
	for y: int in range(-ry, ry + 1):
		for x: int in range(-rx, rx + 1):
			var d: float = sqrt(pow(float(x) / rx, 2.0) + pow(float(y) / ry, 2.0))
			if d >= 1.0:
				continue
			var v: float = (1.0 - d) * (1.0 - d)
			var q: float = floor(v * steps + bayer(x, y)) / steps
			if q > 0.0:
				img.set_pixel(x + rx, y + ry, Color(color, clampf(q * strength, 0.0, 1.0)))
	return img


func seed_rng(s: int) -> void:
	rng.seed = s
	seed(s)


## A full-screen flash that fades out (over everything but the fade layer).
func screen_flash(color: Color = Color.WHITE, duration: float = 0.12) -> void:
	_flash.color = Color(color, color.a)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, duration)
