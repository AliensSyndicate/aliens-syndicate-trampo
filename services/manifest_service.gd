extends RefCounted

static func matches(value: Variant, pattern: String) -> bool:
	if not value is String or value.length() > 256:
		return false
	var re := RegEx.new()
	re.compile("\\A(?:" + pattern + ")\\z")
	return re.search(value) != null

static func positive(n: Variant) -> bool:
	return (n is int or n is float) and n >= 1 and n <= 2147483647 and int(n) == n

static func validate(m: Variant) -> bool:
	if not m is Dictionary or m.get("schema_version") != 1 or not positive(m.get("manifest_version")):
		return false
	const ID := "[a-zA-Z0-9_-][a-zA-Z0-9_.-]*"
	if not matches(m.get("season_id"), ID) or not m.get("platforms") is Dictionary:
		return false
	for platform in ["android", "ios"]:
		var p: Variant = m.platforms.get(platform)
		if not p is Dictionary or not positive(p.get("min_build")) or not positive(p.get("max_build")) or p.min_build > p.max_build:
			return false
		var pattern := "https://play[.]google[.]com/store/apps/details[?]id=[A-Za-z0-9_.]+" if platform == "android" else "https://apps[.]apple[.]com/app/id[0-9]+"
		if not matches(p.get("store"), pattern) and p.get("store") != "":
			return false
	if not m.get("items") is Array or not m.get("removals") is Array:
		return false
	var seen := {}
	for item in m.items:
		if not item is Dictionary or not matches(item.get("id"), ID) or seen.has(item.id):
			return false
		seen[item.id] = true
		if not positive(item.get("version")) or not positive(item.get("size")) or item.size > 8388608:
			return false
		if not matches(item.get("sha256"), "[a-f0-9]{64}") or not matches(item.get("path"), "(text/(en|pt-BR|es)/[a-z0-9_-]+[.]txt|ui/[a-z0-9_-]+[.]png|catalog/[a-z0-9_-]+[.]json)"):
			return false
	for id in m.removals:
		if not matches(id, ID) or seen.has(id):
			return false
		seen[id] = true
	return true

static func compatible(p: Dictionary, build: int) -> bool:
	return build >= p.min_build and build <= p.max_build
