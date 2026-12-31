extends RefCounted

# Hand-drawn 64 unit pictograms. Rasterize once at startup, at 3x scale for large screens.
const SIGNS = {
	"fleet": """
	<path d="M6 42L32 46L59 42L50 54H15Z" fill="#ffbd61"/>
	<path d="M33 4V46" stroke="#ffc572" stroke-width="4"/>
	<path d="M29 7L8 37L29 40Z" fill="#85e4df"/>
	<path d="M37 10Q53 21 56 37L37 40Z" fill="#fff3d4"/>
	<path d="M34 3L47 7L34 12" fill="#ff855d"/>
	<path d="M4 57Q12 53 22 57T42 57T61 57" fill="none" stroke="#5dd9d9" stroke-width="4"/>
	""",
	"anchor": """
	<circle cx="32" cy="11" r="7" fill="none" stroke="#ffd684" stroke-width="5"/>
	<path d="M32 18V57M17 26H47M9 38Q12 52 32 57Q52 52 55 38" fill="none" stroke="#fff2d4" stroke-width="6"/>
	<path d="M2 44L7 32L20 42ZM44 42L57 32L62 44Z" fill="#ffd684"/>
	""",
	"compass": """
	<circle cx="32" cy="32" r="27" fill="#103746" stroke="#ffda89" stroke-width="5"/>
	<path d="M18 20L46 44M19 46L46 19" fill="none" stroke="#3e6c79" stroke-width="3"/>
	<path d="M48 10L40 39L24 27Z" fill="#ff8465"/>
	<path d="M16 54L24 27L40 39Z" fill="#fcf2d6"/>
	<circle cx="32" cy="33" r="4.5" fill="#183e4c"/>
	""",
	"cargo": """
	<path d="M6 16L31 4L58 15V48L31 61L6 49Z" fill="#e5934f"/>
	<path d="M6 16L31 4L58 15L31 28Z" fill="#ffda92"/>
	<path d="M31 28L58 15V48L31 61Z" fill="#bc6843"/>
	<path d="M9 22L28 54M9 45L27 30M36 32L54 45M36 53L54 24" fill="none" stroke="#ffd490" stroke-width="4"/>
	""",
	"nations": """<path d="M8 16L22 23L32 7L42 23L56 16L50 45H14Z" fill="#ffce6e"/><path d="M15 52H49" stroke="#ffe8a5" stroke-width="6"/><path d="M32 24L39 32L32 40L25 32Z" fill="#dd6c49"/>""",
	"borders": """<path d="M5 14L24 6V49L5 57Z" fill="#74d5c1"/><path d="M27 6L43 15V57L27 49Z" fill="#ffe59a"/><path d="M46 15L60 8V50L46 57Z" fill="#8bcfef"/>""",
	"routes": """<path d="M14 49C13 16 52 48 51 15" fill="none" stroke="#b8dfcc" stroke-width="6"/><circle cx="14" cy="49" r="10" fill="#fda266"/><circle cx="51" cy="15" r="10" fill="#75dcff"/>""",
	"pin": """<path d="M32 60Q11 38 11 25A21 21 0 0 1 53 25Q53 38 32 60" fill="#ffcd6d"/><circle cx="32" cy="25" r="10" fill="#123345"/>""",
	"war": """<path d="M9 56L25 39M39 39L55 56" stroke="#ffc368" stroke-width="7"/><path d="M7 5L21 10L48 39L40 47L10 20ZM57 5L43 10L16 39L24 47L54 20Z" fill="#ffe5b0"/><path d="M11 32L31 52M33 52L53 32" stroke="#e48353" stroke-width="7"/>""",
	"inspect": """
	<g stroke="#113d46" stroke-width="4">
	<path d="M38 39L44 35L60 51Q63 60 53 61L36 45Z" fill="#d18141"/>
	<path d="M43 40L48 45L43 50L38 45Z" fill="#fff2b9" stroke-width="2"/>
	<circle cx="26" cy="26" r="21" fill="#ffdb85"/>
	<circle cx="26" cy="26" r="15" fill="#58cdc9" stroke-width="2.5"/>
	</g>
	<path d="M13 31Q28 32 38 20Q41 30 33 37Q21 44 13 31" fill="#278ba8"/>
	<path d="M16 26Q18 17 26 16" stroke="#fffcee" stroke-width="4" fill="none"/>
	""",
	"raise": """
	<path d="M4 45L20 22L30 30L40 15L61 45L60 51L32 61L5 52Z" stroke="#133943" stroke-width="4" fill="#db8349"/>
	<path d="M5 45L21 24L32 34L40 17L60 45L32 54Z" fill="#99d761"/>
	<path d="M21 24L31 33L23 43L17 45ZM40 17L60 45L34 52L46 40Z" fill="#419269"/>
	<path d="M29 33L40 17L49 31L40 27L36 33L35 29ZM13 34L21 24L27 31L23 30L19 33L17 31Z" fill="#fff9da"/>
	<path d="M32 53L59 45L59 50L32 59Z" fill="#995241"/>
	<path d="M12 17L25 4L38 17L30 17L30 25L20 25L20 17Z" fill="#fff3ba" stroke="#163b40" stroke-width="3"/>
	""",
	"lower": """
	<path d="M4 31L30 21L60 31L60 47L31 59L4 48Z" stroke="#113e47" stroke-width="4" fill="#ab5e3b"/>
	<path d="M5 32L31 40L31 57L5 47Z" fill="#eb9c51"/>
	<path d="M4 31L30 21L60 31L60 37L31 48L4 38Z" fill="#2298b6" stroke="#113e47" stroke-width="2"/>
	<path d="M4 31L30 21L60 31L31 41Z" fill="#6ee3da"/>
	<path d="M14 30L30 25L50 31L31 37Z" fill="#3397bb"/>
	<path d="M15 23L23 23L23 6L37 6L37 23L46 23L31 36Z" stroke="#123d47" stroke-width="3.5" fill="#fff1ba"/>
	""",
	"forest": """
	<path d="M40 12L55 32L51 32L61 46L48 49L48 56L39 56L39 49L26 45L34 34L29 34Z" stroke="#153d42" stroke-width="3.5" fill="#48b882"/>
	<path d="M41 17L53 32L48 32L58 45L43 47Z" fill="#248578"/>
	<path d="M24 4L40 25L35 25L46 40L41 40L48 51L30 54L30 60L18 60L18 54L3 50L10 39L5 39L15 25L10 25Z" stroke="#123840" stroke-width="3.5" fill="#83ce59"/>
	<path d="M24 7L38 24L33 24L42 38L37 38L45 50L24 52Z" fill="#469855"/>
	<path d="M10 27L25 5L20 21ZM7 39L16 26L21 25L16 32Z" fill="#cdea65"/>
	<path d="M12 25L24 25L34 22L24 29ZM9 40L24 41L40 37L24 46Z" fill="#2a704c"/>
	<path d="M20 54H28V59H20Z" fill="#be7648"/>
	""",
	"rain": """
	<path d="M15 39C1 38 0 20 14 19C14 1 42 -2 45 18C61 15 67 36 51 39Z" fill="#fffbe3" stroke="#143c4a" stroke-width="4"/>
	<path d="M7 31Q17 27 19 24Q25 34 38 26Q45 32 58 26Q58 36 49 37H15Q9 37 7 31" fill="#a0dae4"/>
	<path d="M17 45L11 54M33 46L26 58M48 45L42 54" fill="none" stroke="#123d4a" stroke-width="10"/>
	<path d="M17 45L11 54M33 46L26 58M48 45L42 54" fill="none" stroke="#62e5f9" stroke-width="5"/>
	""",
	"lightning": """
	<path d="M31 4H53L38 24L56 24L14 61L25 35L9 35Z" stroke="#123746" stroke-width="4" fill="#ffcc4c"/>
	<path d="M51 26L19 54L34 31Z" fill="#f48336"/>
	<path d="M32 6H43L20 29L13 32Z" fill="#fff5bd"/>
	""",
	"person": """
	<path d="M9 53Q10 35 30 35Q54 36 55 54L32 61Z" fill="#f08857" stroke="#133b44" stroke-width="4"/>
	<path d="M15 47L32 54L47 43L53 53L32 59L11 52Z" fill="#cf5447"/>
	<path d="M24 40L33 51L42 40Z" fill="#ffdfa3"/>
	<path d="M15 19L33 8L50 16L48 33L39 42H25L15 31Z" fill="#ffd796" stroke="#143940" stroke-width="3.5"/>
	<path d="M13 27L11 15L21 7L26 8L28 3L44 6L53 15L50 29L42 23L40 17L32 22L20 22L19 27Z" fill="#965637" stroke="#143940" stroke-width="3.5"/>
	<path d="M16 15L23 10L28 11L30 7L41 9L31 15L23 17Z" fill="#e58a42"/>
	<path d="M26 28V31M40 28V31" stroke="#213643" stroke-width="4"/>
	""",
	"food": """
	<path d="M11 59L48 16" stroke="#f9b54d" stroke-width="6"/>
	<path d="M34 26Q29 6 57 3Q57 23 34 26M28 32Q11 26 23 6Q38 17 28 32M34 35Q46 19 61 33Q52 49 34 35M19 46Q-1 46 8 22Q24 31 19 46M21 50Q37 35 49 50Q42 63 21 50" fill="#ffda78"/>
	""",
	"wood": """
	<path d="M4 35L34 7L49 8L59 21L59 34L31 59L14 57Z" fill="#dc844b"/>
	<path d="M5 34L32 7L47 9L22 35Z" fill="#ffbb69"/>
	<path d="M24 38L48 14M28 52L55 29" stroke="#9d5134" stroke-width="5"/>
	<circle cx="19" cy="44" r="15" fill="#ffe5a4"/>
	<circle cx="19" cy="44" r="8" fill="none" stroke="#b27545" stroke-width="4"/>
	""",
	"pop": """
	<circle cx="25" cy="19" r="13" fill="#fff6d9"/>
	<path d="M2 56V51C2 30 46 30 46 51V56Z" fill="#fff6d9"/>
	<path d="M41 13A10 10 0 1 1 41 29Q46 21 41 13M45 37Q62 36 62 53H50Q50 42 45 37" fill="#bce0d6"/>
	""",
	"sun": """
	<path d="M32 3V9M32 55V61M3 32H9M55 32H61M11 11L16 16M48 48L53 53M11 53L16 48M48 16L53 11" stroke="#ffd46b" stroke-width="5"/>
	<circle cx="32" cy="32" r="17" fill="#ffd46b"/>
	<path d="M16 34Q35 42 46 23Q51 47 31 49Q17 47 16 34Z" fill="#ff9c4b"/>
	""",
	"spring": """
	<path d="M3 13Q35 11 31 34Q5 36 3 13" fill="#9acf72"/>
	<path d="M61 5Q31 6 33 34Q59 34 61 5" fill="#c8eb6d"/>
	<path d="M33 55C33 35 28 31 18 25M33 46Q33 30 45 21" stroke="#98db93" stroke-width="5" fill="none"/>
	<path d="M15 55Q34 50 49 55" stroke="#e3eeb4" stroke-width="5" fill="none"/>
	""",
	"autumn": """
	<path d="M9 49Q-1 9 45 12L58 4C56 45 46 61 9 49" fill="#ffa653"/>
	<path d="M19 50Q46 35 58 4Q57 61 19 50" fill="#ef6e45"/>
	<path d="M4 58L42 24M25 39L24 26M19 44L37 44" stroke="#ffeabf" stroke-width="4" fill="none"/>
	""",
	"winter": """
	<g stroke="#cdefff" stroke-width="4.5" fill="none">
	<path d="M32 3V61M23 8L32 16L41 8M23 56L32 48L41 56"/>
	<path d="M32 3V61M23 8L32 16L41 8M23 56L32 48L41 56" transform="rotate(60 32 32)"/>
	<path d="M32 3V61M23 8L32 16L41 8M23 56L32 48L41 56" transform="rotate(-60 32 32)"/>
	</g>
	""",
	"house": """
	<path d="M11 28L32 9L54 28V56H11Z" fill="#ffe8bc"/>
	<path d="M3 29L32 4L61 29L56 36L32 16L8 36Z" fill="#ff936b"/>
	<path d="M26 38H39V57H26Z" fill="#9c6051"/>
	""",
	"home": """<g fill="none" stroke="#fff9e1" stroke-width="5"><circle cx="32" cy="32" r="20"/><path d="M32 4V18M32 46V60M4 32H18M46 32H60"/><circle cx="32" cy="32" r="2"/></g>""",
	"save": """<path d="M11 9H44L55 20V55H9V9H11M22 10V24H42V10M20 54V36H44V54" fill="none" stroke="#fff9e1" stroke-width="5"/>""",
	"history": """<path d="M5 12Q17 7 32 15Q45 7 59 12V51Q46 46 32 55Q18 46 5 51V12M32 16V54M13 23L23 25M13 32L23 34" fill="none" stroke="#fff9e1" stroke-width="5"/>""",
	"sound": """<path d="M6 24H15L32 10V54L15 40H6Z" stroke="#fff9e1" stroke-width="4" fill="#fff9e1"/><path d="M42 21Q52 32 42 43M50 12Q67 32 50 52" stroke="#fff9e1" stroke-width="5" fill="none"/>""",
	"muted": """<path d="M6 24H15L32 10V54L15 40H6Z" stroke="#fff9e1" stroke-width="4" fill="#fff9e1"/><path d="M42 24L58 40M42 40L58 24" stroke="#ffbe79" stroke-width="5" fill="none"/>""",
	"help": """<g stroke="#fff9e1" stroke-width="5" fill="none"><circle cx="32" cy="32" r="24"/><path d="M24 25Q24 17 32 17C45 17 39 30 34 31L32 36M32 45V46"/></g>""",
	"menu": """<path d="M10 16H54M10 32H54M10 48H54" fill="none" stroke="#fff9e1" stroke-width="6"/>""",
}

static func render() -> Dictionary:
	var result := {}
	for key in SIGNS:
		var img := Image.new()
		var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" stroke-linecap="round" stroke-linejoin="round">' + SIGNS[key] + '</svg>'
		if img.load_svg_from_string(svg, 3.0) == OK:
			img.generate_mipmaps()
			result[key] = ImageTexture.create_from_image(img)
	return result


