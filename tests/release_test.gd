extends SceneTree
## Feed release responses to the real handler without depending on GitHub or a network.
const Check = preload("res://release_check.gd")
var failures := 0
var offered := ""

func _initialize():
	run.call_deferred()

func expect(works:bool,label:String):
	if not works:
		printerr("FAIL: ",label)
		failures += 1

func response(body:String,status:=200,result:=HTTPRequest.RESULT_SUCCESS) -> String:
	offered = ""
	var client := Check.new()
	root.add_child(client)
	client.update_available.connect(func(tag:String): offered = tag)
	client._completed(result,status,[],body.to_utf8_buffer(),"0.5.9")
	return offered

func run():
	var release := {"tag_name":"v0.5.10","draft":false,"prerelease":false}
	var body := JSON.stringify(release)
	expect(response(body)=="v0.5.10","numeric patch comparison")
	expect(response(body,404)=="","no published release")
	expect(response(body,403)=="","rate limited")
	expect(response(body,200,HTTPRequest.RESULT_TIMEOUT)=="","timeout")
	expect(response("not JSON")=="" and response("[]")=="" and response("{}")=="","invalid payloads")
	for field in ["draft","prerelease"]:
		release[field] = true
		expect(response(JSON.stringify(release))=="",field)
		release[field] = false
	for tag in ["0.6.0","v1.0.0","v0.10.0"]:
		release.tag_name = tag
		expect(response(JSON.stringify(release))==tag,"newer "+tag)
	for tag in ["v0.5.9","0.5.8","v0.4.99","v0.6","v0.6.0-rc.1","v0.6.0/other","v0.06.0","v0.6.-1","v0.6.0.0",12,null]:
		release.tag_name = tag
		expect(response(JSON.stringify(release))=="","ignored "+str(tag))
	print("Release checks complete. Failures: ",failures)
	quit(1 if failures else 0)
