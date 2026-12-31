extends CharacterBody2D

var key_count := 0
var carried_key: Node2D

func pick_up_key(key: Node2D) -> void:
	if key == carried_key or key.is_queued_for_deletion():
		return
	key_count += 1
	if carried_key:
		key.queue_free()
		return
	carried_key = key
	key.reparent(self, false)
	key.position = Vector2(0, -8)
	key.z_index = 1

func use_key() -> bool:
	if key_count == 0:
		return false
	key_count -= 1
	if key_count == 0:
		carried_key.hide()
		carried_key.queue_free()
		carried_key = null
	return true
