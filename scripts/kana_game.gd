extends Control

const KANA_DATA_PATH: String = "res://data/hiragana.json"
const MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const ANSWER_DELAY: float = 0.8

# Ссылки на узлы интерфейса (подтягиваются после загрузки дерева сцены)
@onready var back_button: Button = $MarginContainer/VBoxContainer/TopBar/BackButton
@onready var streak_label: Label = $MarginContainer/VBoxContainer/TopBar/StreakLabel
@onready var kana_label: Label = $MarginContainer/VBoxContainer/KanaLabel
@onready var answers_grid: GridContainer = $MarginContainer/VBoxContainer/AnswersGrid

# Состояние игры
var kana_data: Array[Dictionary] = []
var answer_buttons: Array[Button] = []
var current_item: Dictionary = {}
var streak: int = 0
var is_locked: bool = false

# Переиспользуемые стили подсветки (не аллоцируем заново при каждом нажатии)
var style_correct: StyleBoxFlat
var style_wrong: StyleBoxFlat


func _ready() -> void:
	_create_feedback_styles()

	back_button.pressed.connect(_on_back_pressed)

	# Собираем кнопки напрямую из GridContainer, чтобы не зависеть от их имен
	for child: Node in answers_grid.get_children():
		if child is Button:
			var button: Button = child
			answer_buttons.append(button)
			button.pressed.connect(_on_answer_pressed.bind(button))

	if answer_buttons.size() != 4:
		push_error("В AnswersGrid ожидается ровно 4 узла Button, найдено: %d" % answer_buttons.size())
		return

	_load_kana_data()
	if kana_data.size() < 4:
		push_error("В базе недостаточно символов для 4 вариантов ответа (нужно минимум 4).")
		return

	_update_streak_label()
	_load_next_question()


func _create_feedback_styles() -> void:
	style_correct = StyleBoxFlat.new()
	style_correct.bg_color = Color(0.18, 0.65, 0.32) # зеленый
	style_correct.set_corner_radius_all(12)

	style_wrong = StyleBoxFlat.new()
	style_wrong.bg_color = Color(0.80, 0.22, 0.22) # красный
	style_wrong.set_corner_radius_all(12)


func _load_kana_data() -> void:
	if not FileAccess.file_exists(KANA_DATA_PATH):
		push_error("Не найден файл базы: %s" % KANA_DATA_PATH)
		return

	var raw_text: String = FileAccess.get_file_as_string(KANA_DATA_PATH)
	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		push_error("Ошибка JSON (%s, строка %d): %s" % [KANA_DATA_PATH, json.get_error_line(), json.get_error_message()])
		return

	var parsed: Variant = json.data
	if not (parsed is Array):
		push_error("Ошибка формата %s: ожидается корневой массив." % KANA_DATA_PATH)
		return

	# JSON возвращает нетипизированный Array, поэтому явно наполняем Array[Dictionary]
	for entry: Variant in parsed:
		if entry is Dictionary and entry.has("kana") and entry.has("romaji"):
			kana_data.append({
				"kana": str(entry["kana"]),
				"romaji": str(entry["romaji"]),
			})


func _load_next_question() -> void:
	is_locked = false

	# Сбрасываем блокировку, фокус и цветовую подсветку предыдущего раунда
	for button: Button in answer_buttons:
		button.disabled = false
		button.release_focus()
		button.remove_theme_stylebox_override("disabled")
		button.remove_theme_color_override("font_disabled_color")

	# Стараемся не показывать один и тот же символ дважды подряд
	var previous_romaji: String = str(current_item.get("romaji", ""))
	var candidate: Dictionary = kana_data.pick_random()
	if kana_data.size() > 1:
		var attempts: int = 0
		while str(candidate["romaji"]) == previous_romaji and attempts < 5:
			candidate = kana_data.pick_random()
			attempts += 1

	current_item = candidate
	var correct_romaji: String = str(current_item["romaji"])
	kana_label.text = str(current_item["kana"])

	# Формируем пул только из отличных по чтению символов, чтобы варианты не дублировались
	var wrong_pool: Array[Dictionary] = []
	for entry: Dictionary in kana_data:
		if str(entry["romaji"]) != correct_romaji:
			wrong_pool.append(entry)
	wrong_pool.shuffle()

	# Собираем 4 варианта: 1 правильный + 3 случайных неправильных и перемешиваем
	var options: Array[Dictionary] = [current_item]
	for i: int in range(3):
		options.append(wrong_pool[i])
	options.shuffle()

	for i: int in range(answer_buttons.size()):
		answer_buttons[i].text = str(options[i]["romaji"])


func _on_answer_pressed(selected_button: Button) -> void:
	# Защита от двойного нажатия во время паузы
	if is_locked:
		return
	is_locked = true

	var correct_romaji: String = str(current_item["romaji"])
	var is_correct: bool = selected_button.text == correct_romaji

	if is_correct:
		streak += 1
	else:
		streak = 0
	_update_streak_label()

	# Блокируем все кнопки на время паузы 0.8 с
	for button: Button in answer_buttons:
		button.disabled = true

	# Переопределяем стиль именно состояния "disabled", иначе кнопка посереет вместо подсветки
	var feedback_style: StyleBoxFlat = style_correct if is_correct else style_wrong
	selected_button.add_theme_stylebox_override("disabled", feedback_style)
	selected_button.add_theme_color_override("font_disabled_color", Color.WHITE)

	await get_tree().create_timer(ANSWER_DELAY).timeout
	if not is_inside_tree():
		return

	_load_next_question()


func _on_back_pressed() -> void:
	var err: Error = get_tree().change_scene_to_file(MENU_SCENE_PATH)
	if err != OK:
		push_error("Не удалось вернуться в меню %s (код ошибки: %d)" % [MENU_SCENE_PATH, err])


func _update_streak_label() -> void:
	streak_label.text = "Streak: %d" % streak
