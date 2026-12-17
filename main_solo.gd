extends Node3D

# The keyboard shortcut and XR panel share one raw observation exporter.
func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_K or event.physical_keycode == KEY_K:
			$XRSystem/BaseXRPanel._on_export_xrbody_pressed()
			get_viewport().set_input_as_handled()
