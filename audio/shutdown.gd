extends Node

var closing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	get_tree().root.close_requested.connect(request_exit)


func request_exit() -> void:
	if closing:
		return
	closing = true
	var tree := get_tree()
	# 先释放场景中的所有播放器，留给混音线程几个缓冲周期清理播放实例。
	if tree.current_scene:
		tree.current_scene.queue_free()
	await tree.process_frame
	await tree.create_timer(0.2, true, false, true).timeout
	print("[exit] audio grace complete")
	tree.quit()
