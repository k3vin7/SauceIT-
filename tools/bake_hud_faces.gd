extends SceneTree
## godot --headless --script res://tools/bake_hud_faces.gd
## Flat character stickers in PLAYER_CHARACTERS order. 128 units per tile.
const ART := """
<svg xmlns="http://www.w3.org/2000/svg" width="512" height="128" viewBox="0 0 512 128">
<g stroke="#2a1523" stroke-width="5" stroke-linejoin="round" stroke-linecap="round">
<!-- Ponytail, two teeth and a drip -->
<g transform="rotate(-6 64 64)">
<path fill="#7d321b" d="M48 26C49 3 76 0 89 10Q107 24 119 15Q111 39 86 27Q72 18 65 28Z"/>
<path stroke="#ca6133" stroke-width="4" fill="none" d="M66 13Q77 8 88 17"/>
<path fill="#ff3d36" stroke-width="4" d="M42 25Q47 11 65 15Q70 16 71 25L58 32Z"/>
<path fill="#76311e" d="M20 74Q4 47 28 31Q48 18 70 24Q114 26 109 70L93 85Z"/>
<path fill="#b95127" stroke="none" d="M21 53Q23 32 54 26Q37 34 36 46Q53 26 74 29Q53 34 43 47Z"/>
<path fill="#ffb979" d="M18 71Q31 68 38 45Q63 51 87 38L109 69Q117 90 98 99Q67 117 30 99Q11 90 18 71Z"/>
<path fill="#ee8056" stroke="none" d="M20 81Q56 109 108 77Q103 106 62 106Q28 103 20 81"/>
<path fill="#8f391e" stroke-width="4" d="M41 38Q54 45 74 33Q67 49 48 49Z"/>
<g fill="#fff9e4" stroke-width="4">
<ellipse cx="46" cy="68" rx="16" ry="16"/><ellipse cx="83" cy="63" rx="17" ry="18"/>
</g>
<g fill="#301627" stroke="none"><ellipse cx="51" cy="69" rx="8" ry="10"/><ellipse cx="87" cy="65" rx="9" ry="11"/></g>
<g fill="white" stroke="none"><circle cx="53" cy="65" r="3.5"/><circle cx="89" cy="60" r="4"/></g>
<path fill="none" stroke-width="4" d="M30 64L23 59M33 59L29 53M99 58L105 51M96 53L100 46"/>
<path stroke="#ef6556" stroke-width="8" d="M28 84L36 86M95 82L103 79"/>
<path fill="#341521" stroke-width="3" d="M46 91Q65 81 86 88Q79 103 64 103Q50 104 46 91Z"/>
<path fill="#fffbe5" stroke-width="3.5" d="M52 89Q65 85 76 88L75 99L53 99Z M64 89V98"/>
<path fill="#66e9ff" stroke-width="3" d="M76 89Q85 89 83 100Q94 115 82 115Q73 114 79 101Z"/>
<circle cx="81" cy="109" r="2" fill="white" stroke="none"/>
</g>
<!-- Gold chain and vacant stare -->
<g transform="translate(128 0) rotate(10 64 64)">
<path fill="#ffbc69" d="M25 86Q26 14 63 15Q104 13 103 88Q102 107 63 107Q27 107 25 86Z"/>
<path fill="#e98143" stroke="none" d="M29 81Q51 106 93 84L92 48Q112 102 65 103Q31 104 29 81"/>
<path fill="none" stroke="#ffe69e" stroke-width="7" d="M45 35Q50 27 58 26"/>
<g fill="#fffbea" stroke-width="4">
<ellipse cx="45" cy="56" rx="19" ry="18"/>
<ellipse cx="81" cy="49" rx="17" ry="20"/>
</g>
<g fill="#261421" stroke="none">
<circle cx="38" cy="62" r="5.8"/><circle cx="87" cy="41" r="5.5"/>
</g>
<path fill="#48182b" stroke-width="4" d="M42 78Q49 81 61 76C72 71 84 70 86 75Q88 82 77 91Q64 101 50 90Q44 86 42 78Z"/>
<path fill="#fffbea" stroke="none" d="M54 80L64 77L64 84L57 86Z"/>
<path fill="#ff6e7e" stroke="none" d="M56 91Q61 84 68 87Q75 84 78 87Q69 97 56 91Z"/>
<path fill="none" stroke-width="14" d="M30 92Q60 124 98 92"/>
<path fill="none" stroke="#ffb21c" stroke-width="8" d="M30 92Q60 124 98 92"/>
<path fill="none" stroke="#fff59e" stroke-width="4" d="M33 91L38 95M48 101L54 103M72 104L78 102M88 97L93 93"/>
<path fill="#ffce31" stroke-width="4" d="M64 100L74 111L64 121L54 111Z"/>
<path fill="#71e8ff" stroke-width="3" d="M84 76Q91 76 90 86L94 96Q94 104 87 103Q80 102 84 93L85 85L81 82Z"/>
<path stroke="#ecffff" stroke-width="2.5" d="M88 95L89 98"/>
</g>
<!-- Sleepy chef -->
<g transform="translate(256 0)">
<path fill="#ffb572" d="M14 80Q22 24 57 17Q94 10 112 75Q122 106 68 108Q9 108 14 80Z"/>
<path fill="#ee8251" stroke="none" d="M16 80Q55 107 111 74Q117 104 64 105Q16 104 16 80"/>
<path fill="none" stroke="#532526" stroke-width="8" d="M31 40Q44 38 52 29M76 31Q88 41 97 41"/>
<g fill="#fffae7" stroke-width="4"><circle cx="45" cy="62" r="18"/><circle cx="83" cy="62" r="18"/></g>
<g fill="#271423" stroke="none"><circle cx="50" cy="64" r="8"/><circle cx="80" cy="64" r="8"/></g>
<path fill="#ef915b" stroke-width="4" d="M27 56Q33 39 52 46Q61 50 63 61Z M65 62Q67 42 87 45Q96 46 101 56Z"/>
<path fill="none" stroke-width="3" d="M26 82L24 87M34 85L32 92M43 87L42 95M91 84L94 90M101 81L103 86"/>
<path stroke="#ca6742" stroke-width="4" d="M35 80L42 82M86 82L94 79"/>
<ellipse cx="65" cy="73" rx="14" ry="12" fill="#ec3928"/>
<path stroke="#ff8b63" stroke-width="4" d="M60 68L64 66"/>
<path fill="#ef4662" stroke-width="4" d="M47 94Q62 85 76 90Q88 91 90 102L90 109Q88 120 77 115Q72 113 71 100Z"/>
<path stroke="#ac233f" stroke-width="3" d="M78 97L81 106"/>
</g>
<!-- Tongue out -->
<g transform="translate(384 0) rotate(-5 64 64)">
<path fill="#ffbd74" d="M13 76Q10 31 49 20Q99 8 114 63Q125 104 65 109Q13 109 13 76Z"/>
<path fill="#eb7c4b" stroke="none" d="M16 76Q65 115 112 66Q118 106 61 106Q20 104 16 76"/>
<g fill="#fffaea" stroke-width="4"><circle cx="33" cy="52" r="19"/><circle cx="97" cy="49" r="19"/></g>
<g fill="#241420" stroke="none"><circle cx="26" cy="46" r="8"/><circle cx="104" cy="42" r="8"/></g>
<g fill="white" stroke="none"><circle cx="28" cy="43" r="3"/><circle cx="106" cy="39" r="3"/></g>
<path fill="#42172b" d="M34 80Q36 59 69 58Q101 58 97 81Q94 105 66 103Q32 103 34 80Z"/>
<path stroke="#ee7154" stroke-width="7" d="M21 76L27 78M104 73L110 70"/>
<path fill="#ff4a69" d="M47 93Q44 76 64 82Q81 77 84 91Q87 107 101 107Q93 124 70 121Q52 119 47 93Z"/>
<path fill="#d12554" stroke="none" d="M53 99Q70 118 94 109Q70 133 53 99Z"/>
<path fill="none" stroke="#a71b46" stroke-width="4" d="M65 84Q66 96 73 100"/>
<path fill="none" stroke="#ffb8bb" stroke-width="5" d="M54 90L57 99"/>
</g></g></svg>
"""


func _initialize() -> void:
	var image := Image.new()
	var err := image.load_svg_from_string(ART, 3.0)
	if err == OK:
		image.resize(512, 128, Image.INTERPOLATE_LANCZOS)
		image.fix_alpha_edges()
		image.generate_mipmaps()
		err = ResourceSaver.save(ImageTexture.create_from_image(image),
			"res://assets/players/SquadRig/hud_faces.res", ResourceSaver.FLAG_COMPRESS)
	quit(err)
