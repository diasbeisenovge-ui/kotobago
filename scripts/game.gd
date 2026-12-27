extends Control

const KANA_DATA_PATH: String = "res://data/hiragana.json"
const ANSWER_DELAY: float = 0.8

# Ссылки на узлы интерфейса (подтягиваются после загрузки дерева сцены)
@onready var streak_label: Label = $MarginContainer/VBoxContainer/StreakLabel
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

	# Собираем кнопки напрямую из GridContainer, чтобы не зависеть от их имен
	for child in answers_grid.get_children():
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
	var parsed: Variant = JSON.parse_string(raw_text)

	if not (parsed is Array):
		push_error("Ошибка парсинга JSON: ожидается корневой массив.")
		return

	# JSON.parse_string возвращает нетипизированный Array, поэтому явно наполняем Array[Dictionary]
	for entry in parsed:
		if entry is Dictionary and entry.has("kana") and entry.has("romaji"):
			kana_data.append({
				"kana": str(entry["kana"]),
				"romaji": str(entry["romaji"]),
			})


func _load_next_question() -> void:
	is_locked = false

	# Сбрасываем блокировку, фокус и цветовую подсветку предыдущего раунда
	for button in answer_buttons:
		button.disabled = false
		button.release_focus()
		button.remove_theme_stylebox_override("disabled")
		button.remove_theme_color_override("font_disabled_color")

	# Выбираем случайный правильный символ
	current_item = kana_data.pick_random()
	var correct_romaji: String = str(current_item["romaji"])
	kana_label.text = str(current_item["kana"])

	# Формируем пул только из отличных по чтению символов, чтобы варианты не дублировались
	var wrong_pool: Array[Dictionary] = []
	for entry in kana_data:
		if str(entry["romaji"]) != correct_romaji:
			wrong_pool.append(entry)
	wrong_pool.shuffle()

	# Собираем 4 варианта: 1 правильный + 3 случайных неправильных и перемешиваем
	var options: Array[Dictionary] = [current_item]
	for i in range(3):
		options.append(wrong_pool[i])
	options.shuffle()

	for i in range(answer_buttons.size()):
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
	for button in answer_buttons:
		button.disabled = true

	# Переопределяем стиль именно состояния "disabled", иначе кнопка посереет вместо подсветки
	var feedback_style: StyleBoxFlat = style_correct if is_correct else style_wrong
	selected_button.add_theme_stylebox_override("disabled", feedback_style)
	selected_button.add_theme_color_override("font_disabled_color", Color.WHITE)

	await get_tree().create_timer(ANSWER_DELAY).timeout
	if not is_inside_tree():
		return

	_load_next_question()


func _update_streak_label() -> void:
	streak_label.text = "Streak: %d" % streak
