extends RefCounted
const Env = preload("environment.gd")
var host: Node

func fetch(path: String, limit: int) -> PackedByteArray:
	if Env.development():
		return FileAccess.get_file_as_bytes("res://fixtures/" + path)
	if not preload("manifest_service.gd").matches(Env.BUCKET, "[a-z0-9.-]+"):
		return []
	var http := HTTPRequest.new()
	host.add_child(http)
	http.timeout = 20
	http.max_redirects = 0
	http.body_size_limit = limit
	var url := "https://firebasestorage.googleapis.com/v0/b/%s/o/%s?alt=media" % [Env.BUCKET, path.uri_encode()]
	var body := PackedByteArray()
	if http.request(url, ["Cache-Control: no-cache"]) == OK:
		var result: Array = await http.request_completed
		if result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200:
			body = result[3]
	http.queue_free()
	return body
