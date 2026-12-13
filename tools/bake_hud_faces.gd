extends SceneTree
## godot --headless --script res://tools/bake_hud_faces.gd
## Flat character stickers in PLAYER_CHARACTERS order. 128 units per tile.
const ART := """
<svg xmlns="http://www.w3.org/2000/svg" width="512" height="128" viewBox="0 0 512 128">
<g stroke="#2a1523" stroke-width="5" stroke-linejoin="round" stroke-linecap="round">
<!-- Ponytail, two teeth and a drip -->
<g transform="rotate(-6 64 64)">
<path fill="#83361e" d="M46 33Q37 0 74 4Q94 4 107 19L119 15Q111 36 89 27L69 18L64 34Z"/>
<path fill="#f44734" d="M43 27Q49 10 68 19L74 33Z"/>
<path fill="#76311e" d="M20 74Q4 47 28 31Q48 13 70 22Q114 26 109 70L93 85Z"/>
<path fill="#ab4a20" stroke="none" d="M22 54Q24 28 58 25Q38 31 40 43Q55 27 73 29Q45 31 37 57Z"/>
<path fill="#ffc07b" d="M19 72Q28 68 35 48Q57 35 93 46L107 70Q116 86 98 98Q66 119 30 98Q13 88 19 72Z"/>
<path fill="#f48151" stroke="none" d="M20 78Q55 110 107 78Q102 106 61 105Q24 102 20 78"/>
<g fill="#fff9e4" stroke-width="4">
<ellipse cx="47" cy="66" rx="16" ry="17"/><ellipse cx="82" cy="65" rx="16" ry="17"/>
</g>
<g fill="#261523" stroke="none"><circle cx="52" cy="68" r="8"/><circle cx="86" cy="67" r="8"/></g>
<g fill="white" stroke="none"><circle cx="54" cy="65" r="3"/><circle cx="88" cy="64" r="3"/></g>
<path fill="none" d="M30 61L25 56M98 58L103 52M39 46L49 43M77 42L87 44"/>
<path stroke="#ed6653" stroke-width="7" d="M29 82L36 83M94 81L101 79"/>
<path fill="#fff9e4" stroke-width="4" d="M51 97L53 88Q65 85 76 89L75 99L53 99Z M64 89V98"/>
<path fill="#5ce1fd" stroke-width="3" d="M76 90Q84 90 81 100Q91 114 80 114Q72 113 77 101Z"/>
</g>
<!-- Gold chain and wide grin -->
<g transform="translate(128 0) rotate(6 64 64)">
<path fill="#ffbc69" d="M25 86Q26 14 63 15Q104 13 103 88Q102 107 63 107Q27 107 25 86Z"/>
<path fill="#e98143" stroke="none" d="M29 81Q51 106 93 84L92 48Q112 102 65 103Q31 104 29 81"/>
<path fill="none" stroke="#ffe69e" stroke-width="7" d="M45 35Q50 27 58 26"/>
<g fill="#fff8e7" stroke-width="4"><circle cx="49" cy="55" r="17"/><circle cx="83" cy="51" r="16"/></g>
<g fill="#251621" stroke="none"><circle cx="54" cy="56" r="8"/><circle cx="87" cy="53" r="8"/></g>
<g fill="white" stroke="none"><circle cx="56" cy="53" r="3"/><circle cx="89" cy="50" r="3"/></g>
<path fill="#4c1924" d="M40 76Q65 87 92 68Q74 111 40 76Z"/>
<path fill="#fa6165" stroke="none" d="M56 86Q64 80 77 83Q68 92 56 86"/>
<path fill="none" stroke-width="14" d="M30 92Q60 124 98 92"/>
<path fill="none" stroke="#ffb21c" stroke-width="8" d="M30 92Q60 124 98 92"/>
<path fill="none" stroke="#fff59e" stroke-width="4" d="M33 91L38 95M48 101L54 103M72 104L78 102M88 97L93 93"/>
<path fill="#ffce31" stroke-width="4" d="M64 100L74 111L64 121L54 111Z"/>
</g>
<!-- Sleepy chef -->
<g transform="translate(256 0)">
<path fill="#ffb572" d="M14 80Q22 24 57 17Q94 10 112 75Q122 106 68 108Q9 108 14 80Z"/>
<path fill="#ee8251" stroke="none" d="M16 80Q55 107 111 74Q117 104 64 105Q16 104 16 80"/>
<path fill="none" stroke="#532526" stroke-width="8" d="M32 44L53 32M75 32L96 42"/>
<g fill="#fffae7" stroke-width="4"><circle cx="45" cy="62" r="18"/><circle cx="83" cy="62" r="18"/></g>
<g fill="#271423" stroke="none"><circle cx="50" cy="61" r="8"/><circle cx="78" cy="61" r="8"/></g>
<path fill="#ef915b" stroke-width="4" d="M27 60Q30 33 54 46Q62 51 63 64Z M65 64Q68 38 91 46Q98 49 101 60Z"/>
<path fill="none" stroke-width="3" d="M26 82L24 87M34 85L32 92M43 87L42 95M91 84L94 90M101 81L103 86"/>
<ellipse cx="65" cy="72" rx="13" ry="12" fill="#e33728"/>
<path stroke="#ff8b63" stroke-width="4" d="M60 68L64 66"/>
<path fill="#ef4662" stroke-width="4" d="M53 94Q81 80 88 99L89 107Q89 120 77 115Q71 113 70 100Z"/>
<path stroke="#ac233f" stroke-width="3" d="M78 97L80 104"/>
</g>
<!-- Tongue out -->
<g transform="translate(384 0) rotate(-5 64 64)">
<path fill="#ffbd74" d="M13 76Q10 31 49 20Q99 8 114 63Q125 104 65 109Q13 109 13 76Z"/>
<path fill="#eb7c4b" stroke="none" d="M16 76Q65 115 112 66Q118 106 61 106Q20 104 16 76"/>
<g fill="#fffaea" stroke-width="4"><circle cx="33" cy="52" r="19"/><circle cx="97" cy="49" r="19"/></g>
<g fill="#241420" stroke="none"><circle cx="26" cy="46" r="8"/><circle cx="104" cy="42" r="8"/></g>
<g fill="white" stroke="none"><circle cx="28" cy="43" r="3"/><circle cx="106" cy="39" r="3"/></g>
<path fill="#42172b" d="M37 81Q38 58 67 58Q95 58 95 81Q95 100 66 100Q37 101 37 81Z"/>
<path fill="#ff4762" d="M48 89Q48 77 65 81Q84 76 84 90L81 108Q79 122 65 122Q50 121 50 107Z"/>
<path fill="none" stroke="#b82146" stroke-width="4" d="M66 83L66 99"/>
<path fill="none" stroke="#ff9a9f" stroke-width="4" d="M56 91L57 104"/>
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
