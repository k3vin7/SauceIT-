@tool
extends RefCounted
## Attraction icons for the tracker and briefing sheet follow Waterworks.STATIONS.
## Only the five district emblems are also printed on physical wayfinding signs.
const DISTRICT := 5
const ENAMEL := """<svg xmlns="http://www.w3.org/2000/svg" width="120" height="120" viewBox="0 0 120 120">
<circle cx="60" cy="60" r="59" fill="#ffdb75"/>
<circle cx="60" cy="60" r="54" fill="#112e43"/>
<circle cx="60" cy="60" r="50" fill="#1a7587"/>
<path d="M15 76Q52 97 104 71Q95 105 60 110Q27 110 15 76" fill="#185474"/>
<g stroke-linecap="round" stroke-linejoin="round">%s</g></svg>"""
const DESIGNS := [
	# Water blaster. A yellow pump barrel and a white jet read at a distance.
	"""<g transform="rotate(-20 60 60)">
	<path fill="#153345" stroke="#153345" stroke-width="9" d="M24 48H80V69H62L54 79H44L40 90H26L32 67H24Z"/>
	<path fill="#ffbe46" d="M37 65H65L54 77H39V72H51L55 65Z"/>
	<path fill="#fc6848" d="M26 49H76V68H44L39 89H27L32 67H26Z"/>
	<rect x="27" y="32" width="39" height="17" rx="8" fill="#ffe264" stroke="#153345" stroke-width="4"/>
	<path d="M39 37H53M33 56H56" stroke="#fff4c5" stroke-width="5"/>
	<path d="M66 46H83V68H66Z" fill="#ffcf49"/>
	<path d="M89 54H105M91 46L98 42M91 62L98 65" stroke="#b8ffff" stroke-width="5"/></g>""",
	# Dunk tank bull's-eye, just hitting the water.
	"""<circle cx="60" cy="51" r="34" fill="#fa5942" stroke="#143445" stroke-width="6"/>
	<circle cx="60" cy="51" r="22" fill="#fff2cd"/>
	<circle cx="60" cy="51" r="11" fill="#ed5035"/>
	<path d="M23 62L40 75L43 64L60 79L77 63L79 76L98 61L89 86H32Z" fill="#72ecf4"/>
	<path d="M28 83Q36 90 48 83T72 83T92 82M45 96Q60 91 75 96" stroke="#fffae4" stroke-width="6" fill="none"/>""",
	# Tipping bucket and falling cascade.
	"""<path d="M54 36C74 4 113 59 78 69" stroke="#f8edbc" stroke-width="6" fill="none"/>
	<path d="M45 26L90 46L74 79L27 68Z" fill="#ff7051" stroke="#132f45" stroke-width="6"/>
	<path d="M61 37L79 45L66 74L45 71Z" fill="#ffbd45"/>
	<path d="M29 65L43 82L74 77L60 69Z" fill="#142f42"/>
	<path d="M29 68Q28 50 44 42L62 31Q56 50 61 55Q41 65 29 68" fill="#a4f7f6"/>
	<path d="M37 19L97 48M23 62L75 81" stroke="#ffedbd" stroke-width="7"/>
	<path d="M34 67Q36 48 59 64Q48 72 48 92H24Q34 81 34 67" fill="#7dedf7"/>
	<path d="M34 84Q35 74 42 68M55 96L62 89M24 89L21 82" stroke="#f0ffff" stroke-width="5" fill="none"/>""",
	# The scarlet mushroom and the water falling from its brim.
	"""<path d="M60 47V87" stroke="#133c50" stroke-width="23"/>
	<path d="M60 49V86" stroke="#ffedc7" stroke-width="13"/>
	<path d="M33 51L22 81M43 54L36 76M77 54L84 76M87 51L98 81" stroke="#97f8ff" stroke-width="7"/>
	<path d="M25 53C29 9 91 9 95 53Z" fill="#f04e35" stroke="#143445" stroke-width="5"/>
	<path d="M26 53H94" stroke="#fff0bf" stroke-width="7"/>
	<circle cx="42" cy="41" r="5" fill="#fff6ce"/><circle cx="61" cy="32" r="6" fill="#fff6ce"/>
	<circle cx="79" cy="40" r="5" fill="#fff6ce"/>
	<path d="M29 86Q39 93 49 86T71 86T91 86M49 99H71" stroke="#bdffff" stroke-width="6" fill="none"/>""",
	# Coloured spray hoops over the indoor splash pad.
	"""<path d="M25 79V58A35 35 0 0 1 95 58V79" stroke="#113245" stroke-width="19" fill="none"/>
	<path d="M25 79V58A35 35 0 0 1 95 58V79" stroke="#ff674c" stroke-width="11" fill="none"/>
	<path d="M25 58A35 35 0 0 1 95 58" stroke="#ffda5b" stroke-width="11" fill="none"/>
	<path d="M39 76V61A21 21 0 0 1 81 61V76" stroke="#ffefd0" stroke-width="7" fill="none"/>
	<path d="M60 47C56 54 48 63 48 69A12 12 0 1 0 72 69C72 63 64 54 60 47" fill="#73efff"/>
	<path d="M55 67V70M29 88H92M47 98H74" stroke="#c9ffff" stroke-width="5"/>""",
	# Central shelter, roof and heart.
	"""<path d="M27 51L60 26L93 51V89H27Z" fill="#fff3d0" stroke="#143445" stroke-width="5"/>
	<path d="M20 54L60 20L100 54" stroke="#ffae40" stroke-width="10" fill="none"/>
	<path d="M60 80L42 63C35 48 51 43 60 54C69 43 85 48 78 63Z" fill="#ec4939"/>""",
	# Splash park.
	"""<path d="M60 17C56 30 34 49 34 64A26 25 0 0 0 86 64C86 49 64 30 60 17Z" stroke="#fff3d0" stroke-width="5" fill="#49ddeb"/>
	<path d="M55 41Q45 53 45 60M28 84Q37 93 49 85T72 85T92 84" stroke="#fbfff4" stroke-width="6" fill="none"/>
	<path d="M23 51L18 42M91 39L96 29" stroke="#ffd759" stroke-width="6"/>""",
	# Longhorn.
	"""<path d="M43 56Q14 54 13 25Q26 39 47 35H73Q94 39 107 25Q106 54 77 56Z" fill="#fff4d2"/>
	<path d="M38 38Q60 26 82 38L76 84H44Z" fill="#db6639" stroke="#202f3f" stroke-width="5"/>
	<path d="M54 35H66L60 54Z" fill="#ffe59e"/>
	<rect x="36" y="66" width="48" height="26" rx="12" fill="#ffca83" stroke="#263343" stroke-width="4"/>
	<path d="M50 78V81M70 78V81M49 55V58M71 55V58" stroke="#1d2e40" stroke-width="6"/>""",
	# Midway wheel.
	"""<path d="M42 94L60 54L78 94M32 94H88" stroke="#ffe7a4" stroke-width="8" fill="none"/>
	<circle cx="60" cy="52" r="32" fill="none" stroke="#ffefce" stroke-width="6"/>
	<path d="M60 21V52M30 43L90 43M34 72L86 37M86 72L34 37" stroke="#b5f6ff" stroke-width="4"/>
	<g fill="#ff7546" stroke="#162e42" stroke-width="3"><circle cx="60" cy="21" r="10"/><circle cx="30" cy="42" r="10"/><circle cx="90" cy="42" r="10"/><circle cx="36" cy="73" r="10"/><circle cx="84" cy="73" r="10"/></g>
	<circle cx="60" cy="52" r="10" fill="#ffdd4c"/>""",
	# Cotton Bowl.
	"""<g transform="rotate(-34 60 60)">
	<path d="M12 60Q33 29 60 29Q87 29 108 60Q87 91 60 91Q33 91 12 60Z" fill="#c65a36" stroke="#132e41" stroke-width="5"/>
	<path d="M30 43V77M90 43V77" stroke="#fff2c7" stroke-width="7"/>
	<path d="M42 57H78M49 50V64M60 50V64M71 50V64" stroke="#fff2c7" stroke-width="5"/></g>""",
]
const HEADER := """<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="240" viewBox="0 0 1200 240">
<path d="M32 2H1168L1198 32V208L1168 238H32L2 208V32Z" fill="#102d37"/>
<path d="M39 15H1161L1184 38V202L1161 225H39L16 202V38Z" fill="#154350" stroke="#f4bf53" stroke-width="7"/>
<path d="M47 27H1153M47 213H1153" fill="none" stroke="#237684" stroke-width="4"/></svg>"""
static var _header: Texture2D
static var _medallions: Dictionary[int, Texture2D] = {}


static func icon(index: int) -> Texture2D:
	if not _medallions.has(index):
		var image := Image.new()
		var err := image.load_svg_from_string(ENAMEL % DESIGNS[index], 2.)
		if err != OK:
			push_error("Invalid fair sign %d" % index)
			return null
		image.fix_alpha_edges()
		image.generate_mipmaps()
		_medallions[index] = ImageTexture.create_from_image(image)
	return _medallions[index]


## Show one step per coat of oil, using a light paper
## version for the check list. The percentage remains readable without colour.
static func meter(canvas: CanvasItem, strip: Rect2, coats: int, total: int, paper := false) -> void:
	var gap := 6. if paper else 4.
	var width := floorf((strip.size.x - gap * (total - 1)) / total)
	var ink := Color("966e42") if paper else Color("0c2225")
	var empty := Color("ecd7a9") if paper else Color("54452a")
	var filled := Color("237e73") if paper else Color("fffad5")
	if coats == total and not paper:
		filled = Color("89f5bc")
	for i in total:
		var cell := Rect2(strip.position + Vector2(i * (width + gap), 0.), Vector2(width, strip.size.y))
		canvas.draw_rect(cell.grow(1.75 if paper else 1.), ink)
		canvas.draw_rect(cell, filled if i < coats else empty)
		if not paper and i >= coats:
			canvas.draw_rect(cell, Color("ffcf4f"), false, 1.)


static func mount(sign: Label3D, index: int, offset: float, diameter: float) -> void:
	var badge := Sprite3D.new()
	badge.name = "FairMedallion"
	badge.texture = icon(index)
	badge.pixel_size = diameter / badge.texture.get_width()
	badge.position.x = offset
	badge.double_sided = false
	badge.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	badge.visibility_range_end = sign.visibility_range_end
	sign.add_child(badge)


## The stadium has two stripes behind the title. Inset the new nameplate
## just in front of them. This is printed decoration with no collision.
static func landmark(sign: Label3D, sector: int, size: Vector2) -> void:
	if not _header:
		var img := Image.new()
		if img.load_svg_from_string(HEADER) != OK:
			push_error("Invalid landmark plaque")
			return
		img.fix_alpha_edges()
		img.generate_mipmaps()
		_header = ImageTexture.create_from_image(img)
	sign.double_sided = false
	var shift := size.y * .45
	sign.position += sign.basis.x * shift
	var plate := Sprite3D.new()
	plate.name = "EnamelBacking"
	plate.texture = _header
	plate.double_sided = false
	plate.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	plate.pixel_size = size.y / _header.get_height()
	plate.scale.x = size.x / (plate.pixel_size * _header.get_width())
	plate.position = Vector3(-shift, 0, -.027)
	plate.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sign.add_child(plate)
	mount(sign, DISTRICT + sector, -shift - size.x * .5 + size.y * .57, size.y * .72)
