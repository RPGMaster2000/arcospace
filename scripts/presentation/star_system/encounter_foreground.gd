extends RefCounted
## Pixel budget for the hero model only; the captured map keeps its separate blur budget.
const SIZE := Vector2i(768, 432)


static func configure(viewport: SubViewport) -> void:
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.transparent_bg = true


static func configure_picture(picture: TextureRect) -> void:
	# Override the parent filter so scaled silhouettes don't inherit nearest sampling.
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
