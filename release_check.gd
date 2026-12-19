extends HTTPRequest
## One background check per normal launch. Only a validated version tag reaches the menu.
signal update_available(tag:String)

const REPOSITORY := "korhag/5com"
const LATEST := "https://api.github.com/repos/"+REPOSITORY+"/releases/latest"
const RELEASE_PAGE := "https://github.com/"+REPOSITORY+"/releases/tag/"

func check(installed:String):
	timeout = 5.0
	body_size_limit = 256 * 1024
	request_completed.connect(_completed.bind(installed))
	var headers := PackedStringArray(["Accept: application/vnd.github+json","User-Agent: Breakwater/"+installed])
	if request(LATEST,headers)!=OK:
		queue_free()

func _completed(result:int,status:int,_headers:PackedStringArray,body:PackedByteArray,installed:String):
	var json := JSON.new()
	if result==HTTPRequest.RESULT_SUCCESS and status==200 and json.parse(body.get_string_from_utf8())==OK:
		var tag := newer_tag(installed,json.data)
		if tag!="": update_available.emit(tag)
	queue_free()

static func version_parts(tag:String) -> PackedInt32Array:
	var parts := tag.trim_prefix("v").split(".")
	var numbers := PackedInt32Array()
	if parts.size()!=3: return numbers
	for part in parts:
		# Reject signs, leading zeros, suffixes and anything that could change the URL.
		if part.length()>9 or not part.is_valid_int() or part.to_int()<0 or str(part.to_int())!=part:
			return PackedInt32Array()
		numbers.append(part.to_int())
	return numbers

static func newer_tag(installed:String,release:Variant) -> String:
	if not release is Dictionary or release.get("draft",true) or release.get("prerelease",true):
		return ""
	if not release.get("tag_name") is String: return ""
	var current := version_parts(installed)
	var candidate := version_parts(release.tag_name)
	if current.is_empty() or candidate.is_empty(): return ""
	for i in 3:
		if candidate[i]!=current[i]:
			return release.tag_name if candidate[i]>current[i] else ""
	return ""
