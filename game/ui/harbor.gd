extends RefCounted

# Painted in layers so the sunset and archipelago remain readable at small sizes.
const PENINSULA := """
<svg xmlns="http://www.w3.org/2000/svg" width="352" height="116" stroke-linecap="round" stroke-linejoin="round">
<defs>
 <linearGradient id="sky" x1="0" x2="0" y1="0" y2="1">
 <stop offset="0" stop-color="#123852"/><stop offset="0.74" stop-color="#ff9465"/><stop offset="1" stop-color="#ffce94"/>
 </linearGradient>
 <linearGradient id="water" x1="0" x2="0" y1="0" y2="1">
 <stop offset="0" stop-color="#2c9aa2"/><stop offset="1" stop-color="#0b4257"/>
 </linearGradient>
 <linearGradient id="fade"><stop offset="0" stop-color="#092937" stop-opacity="0"/><stop offset="1" stop-color="#092937" stop-opacity="1"/></linearGradient>
 <clipPath id="edge"><rect width="352" height="116" rx="14"/></clipPath>
</defs>
<g clip-path="url(#edge)">
<rect width="352" height="116" fill="url(#sky)"/>
<circle cx="170" cy="66" r="43" fill="#ffdf93"/>
<path d="M0 70L29 51L46 56L75 41L120 64L137 54L174 81L208 59L234 68L280 55L302 68V96H0" fill="#506679"/>
<path d="M0 55L24 67L58 61L104 77H146L177 91L209 68L232 74L282 66L301 70V89H0" fill="#264e66"/>
<rect y="79" width="352" height="37" fill="url(#water)"/>
<path d="M144 82H193M153 85H176M162 87H204M97 86H126M137 92H159M150 94H215M145 96H173M178 101H201M148 104H156M128 110H184" fill="none" stroke="#ffce8a" stroke-width="2"/>
<path d="M4 92L71 92M13 99H36M20 103H89M78 98H111M19 109H34M188 112H227M222 89H299M245 100H314" fill="none" stroke="#85dacc" stroke-width="2"/>
<path d="M0 63L31 67L53 78L67 86H0" fill="#113448"/>
<path d="M11 73L19 50H29L36 73" fill="#c9b8a1"/>
<path d="M15 63L33 63L31 57L18 57Z" fill="#a24b3a"/>
<rect x="17" y="42" width="14" height="9" fill="#ffe297"/>
<path d="M12 42L24 32L36 42ZM13 51H35V54H13Z" fill="#153047"/>
<path d="M175 27Q182 22 188 29Q191 21 202 22M197 40Q202 36 206 40Q210 35 216 36M78 26Q86 23 90 30Q93 24 102 25" fill="none" stroke="#123047" stroke-width="2.2"/>
<path d="M40 38H59M56 34H88M214 48H261M237 45H292" fill="none" stroke="#ffdfb5" stroke-opacity=".76" stroke-width="2"/>
<path d="M228 97L304 93L297 100H222M239 76H322L301 82H238Z" fill="#143247"/>
<path d="M250 99V73M263 101V73M280 97V73M241 100V73" fill="none" stroke="#18374e" stroke-width="5"/>
<path d="M236 72V54L251 39L266 55V72Z" fill="#a2573d"/>
<path d="M265 72V54L284 41L304 57V72Z" fill="#12384a"/>
<path d="M231 56L252 35L270 56H265L251 44L238 57ZM261 56L285 34L308 56Z" fill="#573b48"/>
<path d="M242 58H249V65H242ZM254 58H260V65H254ZM278 56H288V64H278Z" fill="#ffdc7a"/>
<g stroke="#112637" fill="none"><path d="M121 18V88M94 38V87" stroke-width="3"/><path d="M70 77L121 25L165 79M70 77L94 39L117 77" stroke-width="1"/></g>
<path d="M88 72L89 50L68 69Z" fill="#fd9166"/>
<path d="M116 35L116 70L88 75Q102 64 116 35" fill="#ec9763"/>
<path d="M127 31Q139 52 158 74L125 70Q131 50 127 31" fill="#fff3ca"/>
<path d="M124 20L145 24L124 29Z" fill="#ef7346"/>
<path d="M64 76L101 80L184 75L169 93L92 93L78 85Z" fill="#092937"/>
<path d="M77 81L121 85L177 80" fill="none" stroke="#e4b366" stroke-width="2.3"/>
<path d="M161 90L174 89L183 95L205 87M174 92L202 96L211 91M68 95L80 90L98 94L138 97L160 93L173 96L148 97" fill="none" stroke="#b7edda" stroke-width="1.7"/>
<path d="M106 100L142 100M86 105H124" fill="none" stroke="#092937" stroke-width="3"/>
<rect x="241" width="111" height="116" fill="url(#fade)"/>
</g>
</svg>"""

static func paint() -> Texture2D:
	var art := Image.new()
	art.load_svg_from_string(PENINSULA,2.0)
	art.generate_mipmaps()
	return ImageTexture.create_from_image(art)
