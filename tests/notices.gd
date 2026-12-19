extends SceneTree
## Ships the engine's own notices alongside the portable build.
func _initialize():
	var f := FileAccess.open("res://dist/Godot-Licenses.txt",FileAccess.WRITE)
	if not f:
		quit(1)
		return
	f.store_line(Engine.get_license_text())
	f.store_line("\nThird-party notices\n")
	for library in Engine.get_copyright_info():
		f.store_line(library.name)
		for part in library.parts:
			f.store_line("    "+", ".join(part.files))
			for line in part.copyright:
				f.store_line("    "+line)
			f.store_line("    "+part.license)
	for key in Engine.get_license_info():
		f.store_line("\n"+key+"\n"+Engine.get_license_info()[key])
	f.close()
	quit(0)
