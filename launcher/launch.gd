extends SceneTree
## Installed next to the private engine. Run with --path pointing to that directory.
## The only files eligible for launch are complete, verified packs in packs/.

const INVALID := Vector3i(-1,-1,-1)
const SOURCE_DIRS := ["actors","art","audio","fonts","harbor","modeling","pieces"]
const EXTENSIONS := ["godot","cfg","gd","gdshader","uid","tscn","tres","res","svg","png","glb","ttf","wav","import","txt"]

var home := ProjectSettings.globalize_path("res://")
var engine := OS.get_executable_path()
var source := ""
var error := ""
var log_file: FileAccess

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size()==3 and args[0]=="--progress":
		show_progress.call_deferred(args[1],args[2])
	else:
		run.call_deferred()

# Importing blocks the launcher. Keep the progress window responsive in its own
# process, and close it when the launcher removes this build's staging folder.
func show_progress(requested:String,stage:String):
	root.title = "Breakwater"
	root.unresizable = true
	RenderingServer.set_default_clear_color(Color("102634"))
	var logo := Image.new()
	if logo.load_svg_from_string(read_text(home.path_join("mark.svg")))==OK:
		DisplayServer.set_icon(logo)
		var badge := Sprite2D.new()
		badge.texture = ImageTexture.create_from_image(logo)
		badge.scale = Vector2(.55,.55)
		badge.position = Vector2(53,62)
		root.add_child(badge)
	var heading := Label.new()
	heading.position = Vector2(103,31)
	heading.text = "Building Breakwater v"+requested
	heading.add_theme_font_size_override("font_size",22)
	heading.add_theme_color_override("font_color",Color("fac054"))
	root.add_child(heading)
	var note := Label.new()
	note.position = Vector2(104,70)
	note.text = "The game will open when the build is ready."
	note.add_theme_font_size_override("font_size",15)
	root.add_child(note)
	var bar := ColorRect.new()
	bar.color = Color("7ae4d1")
	bar.size = Vector2(110,4)
	bar.position = Vector2(-110,120)
	root.add_child(bar)
	create_tween().set_loops().tween_property(bar,"position:x",490.0,1.6).from(-110.0)
	var deadline := Time.get_ticks_msec()+300000
	while DirAccess.dir_exists_absolute(stage) and Time.get_ticks_msec()<deadline:
		await create_timer(.2).timeout
	quit()

func version(text:String) -> Vector3i:
	var parts := text.split(".")
	if parts.size()!=3: return INVALID
	var result := Vector3i()
	for i in 3:
		var part := parts[i]
		if part.length()>9 or not part.is_valid_int() or part.to_int()<0 or str(part.to_int())!=part:
			return INVALID
		result[i] = part.to_int()
	return result

func read_text(path:String) -> String:
	if not FileAccess.file_exists(path): return ""
	return FileAccess.get_file_as_string(path).strip_edges()

func make_windows_icon():
	# Windows accepts a PNG image inside an ICO directory. Reuse the game artwork.
	var image := Image.new()
	if image.load_svg_from_string(read_text(source.path_join("mark.svg")))!=OK: return false
	var png := image.save_png_to_buffer()
	var icon := FileAccess.open(home.path_join("Breakwater.ico"),FileAccess.WRITE)
	if not icon: return false
	for field in [0,1,1]: icon.store_16(field)
	for field in [image.get_width(),image.get_height(),0,0]: icon.store_8(field)
	icon.store_16(1)
	icon.store_16(32)
	icon.store_32(png.size())
	icon.store_32(22)
	icon.store_buffer(png)
	icon.close()
	return true

func project_version(folder:String) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(folder.path_join("project.godot"))!=OK: return ""
	if cfg.get_value("application","config/name","")!="Breakwater": return ""
	return str(cfg.get_value("application","config/version",""))

func newest_pack() -> String:
	var folder := home.path_join("packs")
	var names := Array(DirAccess.get_files_at(folder))
	names.sort_custom(func(a,b): return version(a.get_slice("-",0))>version(b.get_slice("-",0)))
	for name in names:
		if not name.ends_with(".pck") or version(name.get_slice("-",0))==INVALID: continue
		var digest: String = name.get_basename().get_slice("-",1)
		var path := folder.path_join(name)
		if digest.length()==64 and FileAccess.get_sha256(path)==digest: return path
	return ""

func fail(reason:String) -> bool:
	error = reason
	printerr(reason)
	if log_file:
		log_file.store_line(reason)
		log_file.flush()
	return false

func copy_source(folder:String,dest:String,top:=true) -> bool:
	var dir := DirAccess.open(folder)
	if not dir or DirAccess.make_dir_recursive_absolute(dest)!=OK: return false
	for file in dir.get_files():
		if file.get_extension() not in EXTENSIONS and file!="LICENSES.md": continue
		if top and file.ends_with(".cfg") and file!="export_presets.cfg": continue
		if dir.is_link(file) or dir.copy(folder.path_join(file),dest.path_join(file))!=OK: return false
	for sub in dir.get_directories():
		if sub.begins_with(".") or (top and sub not in SOURCE_DIRS): continue
		if dir.is_link(sub) or not copy_source(folder.path_join(sub),dest.path_join(sub),false): return false
	return true

func clear_stage(path:String):
	# Only called for a new, private staging directory allocated by this process.
	var dir := DirAccess.open(path)
	if not dir: return
	dir.include_hidden = true
	for sub in dir.get_directories():
		if not dir.is_link(sub): clear_stage(path.path_join(sub))
	for file in dir.get_files(): dir.remove(file)
	DirAccess.remove_absolute(path)

func run_engine(args:Array,expected:="") -> bool:
	var output := []
	var status := OS.execute(engine,["--headless"]+args,output,true)
	var report := "\n".join(output)
	log_file.store_line("%s (exit %d)" % [" ".join(args),status])
	log_file.store_line(report)
	log_file.flush()
	# A failed import or script can still leave Godot with a zero exit code.
	return status==0 and not report.contains("ERROR:") and (expected=="" or report.contains(expected))

func build(stage:String,requested:String) -> bool:
	log_file = FileAccess.open(home.path_join("build.log"),FileAccess.WRITE)
	if not log_file: return fail("Cannot write build.log.")
	var project := stage.path_join("source")
	if not copy_source(source,project) or project_version(project)!=requested:
		return fail("Cannot copy a consistent local project. Check the source folder.")
	var history := read_text(source.path_join("CHANGELOG.md"))
	if not history.get_slice("\n## ",1).begins_with("["+requested+"] - "):
		return fail("The project version and newest changelog entry disagree.")
	if not run_engine(["--path",project,"--import"]):
		return fail("Godot could not import the game assets.")
	var pack := stage.path_join("candidate.pck")
	if not run_engine(["--path",project,"--export-pack",OS.get_name(),pack]) or not FileAccess.file_exists(pack):
		return fail("Godot could not export the game pack.")
	if not run_engine(["--main-pack",pack,"--quit-after","3"],"Breakwater v"+requested+" | "):
		return fail("The new pack failed its startup test.")
	if project_version(source)!=requested: return fail("The source version changed during the build.")
	var digest := FileAccess.get_sha256(pack)
	if digest.is_empty(): return fail("Cannot read the new pack.")
	# The move is on the same filesystem. Concurrent builds never share a partial pack.
	var final := home.path_join("packs").path_join(requested+"-"+digest+".pck")
	if FileAccess.file_exists(final) and FileAccess.get_sha256(final)==digest: return true
	if DirAccess.rename_absolute(pack,final)!=OK: return fail("Cannot install the verified pack.")
	return true

func run():
	var args := OS.get_cmdline_user_args()
	source = read_text(home.path_join("source.txt")).replace("\\","/")
	if "--setup" in args and OS.get_name()=="Windows" and not make_windows_icon():
		printerr("Could not create the Breakwater shortcut icon.")
		quit(1)
		return
	var requested := project_version(source) if source.is_absolute_path() else ""
	DirAccess.make_dir_recursive_absolute(home.path_join("packs"))
	var pack := newest_pack()
	var current := version(pack.get_file().get_slice("-",0))
	if version(requested)==INVALID or not FileAccess.file_exists(source.path_join("launcher/launch.gd")):
		fail("Cannot find the linked Breakwater project. Run setup from the project folder again.")
	elif version(requested)>current:
		print("Building Breakwater v",requested," ...")
		var stage := home.path_join("pending-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
		if DirAccess.make_dir_absolute(stage)==OK:
			if "--check-only" not in args and "--setup" not in args:
				OS.create_process(engine,["--path",home,"--script","launch.gd","--resolution","490x124",
					"--rendering-method","gl_compatibility","--audio-driver","Dummy","--","--progress",requested,stage])
			var built := build(stage,requested)
			clear_stage(stage)
			if built: pack = newest_pack()
		else:
			fail("Cannot create a staging folder.")
	if pack=="":
		printerr("No working build. See ",home.path_join("build.log")," and run setup again.")
		quit(1)
		return
	var launch := ["--main-pack",pack]
	if error!="": launch.append_array(["--","--fallback"])
	print("Launching ",pack.get_file().get_slice("-",0)," fallback=",error!="")
	if "--check-only" in args:
		quit(0 if error=="" else 2)
		return
	if OS.create_process(engine,launch)==-1:
		printerr("Could not start Breakwater.")
		quit(1)
	else:
		quit(0)
