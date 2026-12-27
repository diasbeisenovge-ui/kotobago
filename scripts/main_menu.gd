extends Control

const KANA_SCENE_PATH: String = "res://scenes/kana_game.tscn"
const WORD_SCENE_PATH: String = "res://scenes/word_game.tscn"

@onready var kana_button: Button = $MarginContainer/VBoxContainer/KanaButton
@onready var word_button: Button = $MarginContainer/VBoxContainer/WordButton


func _ready() -> void:
	kana_button.pressed.connect(_on_kana_button_pressed)
	word_button.pressed.connect(_on_word_button_pressed)


func _on_kana_button_pressed() -> void:
	_change_scene(KANA_SCENE_PATH)


func _on_word_button_pressed() -> void:
	_change_scene(WORD_SCENE_PATH)


func _change_scene(scene_path: String) -> void:
	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("Не удалось загрузить сцену %s (код ошибки: %d)" % [scene_path, err])
