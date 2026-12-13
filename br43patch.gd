extends Node

const MENU := "res://scenes/menu.tscn"
var active := false
var original := Transform2D.IDENTITY
var last_camera: Camera3D
var previous_mode := 0

var panels := {}
var copies := {}
var last_scene := ""

var last_size := Vector2.ZERO
var scene_id := 0

func scan(node: Node):
	track(node)
	for child in node.get_children():
		scan(child)

func track(node: Node):
	if panels.has(node) or copies.has(node):
		return
	if node is BackBufferCopy:
		copies[node] = node.copy_mode
	if node is ColorRect or node is TextureRect or (node is Control and node.name == "viewblocker"):
		panels[node] = []

func forget(node: Node):
	copies.erase(node)
	panels.erase(node)

func _ready():
	process_priority = 100
	get_tree().node_added.connect(track)
	get_tree().node_removed.connect(forget)
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("43_patch loaded")

func _process(_delta):
	var root := get_tree().root
	var scene := get_tree().current_scene
	var size := root.get_visible_rect().size

	if size != last_size or (scene != null and scene_id != scene.get_instance_id()):
		last_size = size
		if scene != null:
			scene_id = scene.get_instance_id()
			scan(scene)
			place_footer(scene, size)

	if scene == null or size.y <= 540.0 or absf(size.x - 960.0) > 1.0:
		if active:
			root.canvas_transform = original
			restore_camera()
			active = false
			for copy in copies:
				copy.copy_mode = copies[copy]
			for panel in panels:
				reset_panel(panel)
		return

	if not active:
		original = root.canvas_transform
		active = true	
	root.canvas_transform = original.translated(Vector2(0, round((size.y - 540.0) / 2.0)))
	if last_scene != scene.scene_file_path:
		last_scene = scene.scene_file_path
	for copy in copies:
		if copy.get_viewport() == root and copy.copy_mode == BackBufferCopy.COPY_MODE_RECT:
			copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	for panel in panels:
		if panel.get_viewport() == root and panel.is_visible_in_tree():
			fit_panel(panel, size)
	var camera: Camera3D = root.get_camera_3d() if last_scene == MENU else null
	if camera != last_camera:
		restore_camera()
		last_camera = camera
		if camera != null:
			previous_mode = camera.keep_aspect
			camera.keep_aspect = Camera3D.KEEP_WIDTH

func restore_camera():
	if is_instance_valid(last_camera):
		last_camera.keep_aspect = previous_mode
	last_camera = null

func reset_panel(panel: Control):
	var saved: Array = panels[panel]
	if not saved.is_empty():
		panel.size = saved[0]
		panel.position = saved[1]
		panels[panel] = []

func fit_panel(panel: Control, viewport_size: Vector2):
	var saved: Array = panels[panel]
	if not saved.is_empty() and saved[2] != viewport_size:
		reset_panel(panel)
		saved = []
	var t := panel.get_global_transform_with_canvas()
	if absf(t.x.y) > 0.001 or absf(t.y.x) > 0.001 or t.y.y <= 0.0:
		return
	var bounds := t * Rect2(Vector2.ZERO, panel.size)
	var mat := panel.material as ShaderMaterial
	var screen_effect := false
	if mat != null and mat.shader != null:
		screen_effect = mat.shader.resource_path.get_file() in ["vignette.gdshader", "posterization test.gdshader"]
	var intro := last_scene == MENU and panel.name == "viewblocker"
	
	if intro:
		if absf(bounds.position.y) < 0.01 and absf(bounds.size.y - viewport_size.y) < 0.01:
			return
		if saved.is_empty():
			panels[panel] = [panel.size, panel.position, viewport_size]
		var parent_t := t * panel.get_transform().affine_inverse()
		panel.size.y = viewport_size.y / t.y.y
		var dy := -panel.get_global_transform_with_canvas().origin.y
		panel.position += parent_t.affine_inverse().basis_xform(Vector2(0, dy))
		return
		
	if not screen_effect:
		if bounds.position.x > 3 or bounds.end.x < 957 or bounds.size.y < 537:
			return
		if absf(bounds.position.y) > 4 and absf(bounds.position.y - (viewport_size.y - 540.0) / 2.0) > 4:
			return
	
	if bounds.position.y <= 0.01 and bounds.end.y >= viewport_size.y - 0.01:
		return
	if saved.is_empty():
		panels[panel] = [panel.size, panel.position, viewport_size]
	var parent_transform := t * panel.get_transform().affine_inverse()
	if bounds.size.y < viewport_size.y:
		panel.size.y = viewport_size.y / t.y.y
	var shift := Vector2(0, -panel.get_global_transform_with_canvas().origin.y)
	panel.position += parent_transform.affine_inverse().basis_xform(shift)

var footer_home := {}

func place_footer(scene: Node, size: Vector2):
	if scene.scene_file_path != MENU:
		footer_home.clear()
		return
	var extra := maxf(0.0, size.y - 540.0)
	var offset: float = extra - roundf(extra / 2.0)
	var targets := {}
	
	for item in scene.find_children("*", "Control", true, false):
		if item.name in ["version", "discord icon", "bracket selection_discord", "true button_discord"]:
			targets[item] = true
	for item in targets:
		var ancestor: Node = item.get_parent()
		while ancestor != null and not targets.has(ancestor):
			ancestor = ancestor.get_parent()
		if ancestor != null:
			continue
		var control := item as Control
		var id := control.get_instance_id()
		if not footer_home.has(id):
			footer_home[id] = control.position.y
		var parent_t := control.get_global_transform() * control.get_transform().affine_inverse()
		control.position.y = float(footer_home[id]) + offset / parent_t.y.y
