extends Node
## Test hook (`-- --menutest --offline`): plays offline, makes a survivor in
## the creator (Megan, a nurse, a cap), takes shots/menu_creator.png, starts,
## then checks the look, the nurse's bandages and the save file, and takes
## shots/menu_ingame.png from behind.

func _ready() -> void:
	await get_tree().create_timer(1.5).timeout
	var menu = get_parent().get_children().filter(func(n): return n.get_script() == preload("res://scripts/menu.gd"))[0]
	menu.user_id = ""
	menu._creator()
	await get_tree().process_frame
	menu.name_edit.text = "Tester"
	menu.look.body = 3
	menu.look.hat = 1
	menu.look.hatc = 3
	menu.look.persona = "nurse"
	menu._show_preview()
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/menu_creator.png"))
	menu._save_and_go()
	await get_tree().process_frame
	menu._go_region("C")  # the start picker: Market Town
	await get_tree().create_timer(2.5).timeout
	var p = get_tree().get_first_node_in_group("player")
	var net = get_tree().get_first_node_in_group("net")
	print("MENUTEST body=", p.body.model_path, " bandages=", p.inv.count("bandage"), " map=", p.inv.count("map"), " name=", net.my_name, " look=", net.look)
	get_tree().get_first_node_in_group("save").file = "user://survivor_test.json"
	get_tree().get_first_node_in_group("save").write()
	print("MENUTEST saved=", FileAccess.file_exists("user://survivor_test.json"), " profile=", FileAccess.file_exists("user://profile.json"))
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/menu_ingame.png"))
	get_tree().quit()
