extends Control

const MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const ANSWER_DELAY: float = 0.8

const LEVEL_PATHS: Dictionary = {
	"N5": "res://data/words_n5.json",
	"N4": "res://data/words_n4.json",
	"N3": "res://data/words_n3.json",
	"N2": "res://data/words_n2.json",
	"N1": "res://data/words_n1.json",
}

# Верхняя панель
@onready var back_button: Button = $MarginContainer/VBoxContainer/TopBar/BackButton
@onready var streak_label: Label = $MarginContainer/VBoxContainer/TopBar/StreakLabel

# Область показа слова
@onready var main_word_label: Label = $MarginContainer/VBoxContainer/WordDisplay/MainWordLabel
@onready var sub_word_label: Label = $MarginContainer/VBoxContainer/WordDisplay/SubWordLabel

# Сетка вариантов перевода
@onready var answers_grid: GridContainer = $MarginContainer/VBoxContainer/AnswersGrid

# Нижняя панель настроек: уровни JLPT
@onready var btn_n5: Button = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/LevelRow/BtnN5
@onready var btn_n4: Button = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/LevelRow/BtnN4
@onready var btn_n3: Button = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/LevelRow/BtnN3
@onready var btn_n2: Button = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/LevelRow/BtnN2
@onready var btn_n1: Button = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/LevelRow/BtnN1

# Нижняя панель настроек: формат слова
@onready var check_kanji: CheckBox = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/FormatRow/CheckKanji
@onready var check_kana: CheckBox = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/FormatRow/CheckKana
@onready var check_romaji: CheckBox = $MarginContainer/VBoxContainer/SettingsPanel/PanelMargin/SettingsVBox/FormatRow/CheckRomaji

# Состояние игры
var level_buttons: Dictionary = {} # String -> Button
var current_level: String = "N5"
var words_data: Array[Dictionary] = []
var answer_buttons: Array[Button] = []
var current_item: Dictionary = {}
var streak: int = 0
var is_locked: bool = false
var round_id: int = 0

# Переиспользуемые стили подсветки кнопок
var style_correct: StyleBoxFlat
var style_wrong: StyleBoxFlat


func _ready() -> void:
	_create_feedback_styles()

	back_button.pressed.connect(_on_back_pressed)

	# Собираем 4 кнопки ответов напрямую из контейнера
	for child: Node in answers_grid.get_children():
		if child is Button:
			var button: Button = child
			answer_buttons.append(button)
			button.pressed.connect(_on_answer_pressed.bind(button))

	if answer_buttons.size() != 4:
		push_error("В AnswersGrid ожидается ровно 4 узла Button, найдено: %d" % answer_buttons.size())
		return

	_setup_level_buttons()
	_setup_format_checkboxes()

	_update_streak_label()
	_load_level(current_level)


func _create_feedback_styles() -> void:
	style_correct = StyleBoxFlat.new()
	style_correct.bg_color = Color(0.18, 0.65, 0.32) # зеленый
	style_correct.set_corner_radius_all(12)

	style_wrong = StyleBoxFlat.new()
	style_wrong.bg_color = Color(0.80, 0.22, 0.22) # красный
	style_wrong.set_corner_radius_all(12)


func _setup_level_buttons() -> void:
	level_buttons = {
		"N5": btn_n5,
		"N4": btn_n4,
		"N3": btn_n3,
		"N2": btn_n2,
		"N1": btn_n1,
	}

	# Берем ButtonGroup из инспектора; если ресурс не назначен — создадим здесь
	var group: ButtonGroup = btn_n5.button_group
	if group == null:
		group = ButtonGroup.new()
	group.allow_unpress = false # в радио-группе всегда остается выбранный уровень

	for level_code: String in level_buttons:
		var btn: Button = level_buttons[level_code]
		btn.toggle_mode = true
		btn.button_group = group
		btn.set_pressed_no_signal(level_code == current_level)

	group.pressed.connect(_on_level_button_pressed)


func _setup_format_checkboxes() -> void:
	# Состояние по умолчанию: включен только «Кандзи»
	check_kanji.set_pressed_no_signal(true)
	check_kana.set_pressed_no_signal(false)
	check_romaji.set_pressed_no_signal(false)

	# Передаем сам CheckBox через .bind(), чтобы легко вернуть его обратно при попытке снять последний
	check_kanji.toggled.connect(_on_format_toggled.bind(check_kanji))
	check_kana.toggled.connect(_on_format_toggled.bind(check_kana))
	check_romaji.toggled.connect(_on_format_toggled.bind(check_romaji))


func _load_level(level_code: String) -> void:
	var path: String = str(LEVEL_PATHS.get(level_code, ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("Не найден файл словаря для уровня %s: %s" % [level_code, path])
		return

	var raw_text: String = FileAccess.get_file_as_string(path)
	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		push_error("Ошибка JSON (%s, строка %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return

	var parsed: Variant = json.data
	if not (parsed is Array):
		push_error("Ошибка формата %s: ожидается корневой массив." % path)
		return

	var loaded: Array[Dictionary] = []
	for entry: Variant in parsed:
		if entry is Dictionary and entry.has("kana") and entry.has("romaji") and entry.has("meaning"):
			loaded.append({
				"kanji": str(entry.get("kanji", "")),
				"kana": str(entry["kana"]),
				"romaji": str(entry["romaji"]),
				"meaning": str(entry["meaning"]),
			})

	if loaded.size() < 4:
		push_error("В словаре %s должно быть минимум 4 слова (найдено: %d)." % [path, loaded.size()])
		return

	current_level = level_code
	words_data = loaded
	_load_next_question()


func _load_next_question() -> void:
	# Увеличиваем идентификатор раунда, чтобы устаревший await после паузы ничего не перезаписал
	round_id += 1
	is_locked = false

	for button: Button in answer_buttons:
		button.disabled = false
		button.release_focus()
		button.remove_theme_stylebox_override("disabled")
		button.remove_theme_color_override("font_disabled_color")

	# Стараемся не показывать то же самое слово дважды подряд (если в словаре > 1 записи)
	var previous_meaning: String = str(current_item.get("meaning", ""))
	var candidate: Dictionary = words_data.pick_random()
	if words_data.size() > 1:
		var attempts: int = 0
		while str(candidate["meaning"]) == previous_meaning and attempts < 5:
			candidate = words_data.pick_random()
			attempts += 1

	current_item = candidate
	var correct_meaning: String = str(current_item["meaning"])

	# Форматируем и отображаем слово по текущим галочкам
	_update_word_display()

	# Собираем 3 случайных неправильных перевода без повторений
	var wrong_pool: Array[Dictionary] = []
	for entry: Dictionary in words_data:
		if str(entry["meaning"]) != correct_meaning:
			wrong_pool.append(entry)
	wrong_pool.shuffle()

	var options: Array[Dictionary] = [current_item]
	for i: int in range(3):
		options.append(wrong_pool[i])
	options.shuffle()

	for i: int in range(answer_buttons.size()):
		answer_buttons[i].text = str(options[i]["meaning"])


func _update_word_display() -> void:
	if current_item.is_empty():
		return

	var kanji_text: String = str(current_item["kanji"])
	var kana_text: String = str(current_item["kana"])
	var romaji_text: String = str(current_item["romaji"])

	var show_kanji: bool = check_kanji.button_pressed
	var show_kana: bool = check_kana.button_pressed
	var show_romaji: bool = check_romaji.button_pressed

	# Слово считается «имеющим кандзи», только если поле непустое и отличается от каны
	var has_distinct_kanji: bool = (not kanji_text.is_empty()) and (kanji_text != kana_text)

	var primary_text: String = ""
	var extras: Array[String] = []

	if show_kanji:
		if has_distinct_kanji:
			# Пример: main = "猫", extras = ["ねこ", "neko"] -> "猫" и "(ねこ / neko)"
			primary_text = kanji_text
			if show_kana:
				extras.append(kana_text)
			if show_romaji:
				extras.append(romaji_text)
		else:
			# У слова нет кандзи (например, "パン"): используем кану и не дублируем ее в скобках
			primary_text = kana_text
			if show_romaji:
				extras.append(romaji_text)
	elif show_kana:
		# Кандзи выключен, кана включена -> кана основная, ромадзи в скобках
		primary_text = kana_text
		if show_romaji:
			extras.append(romaji_text)
	else:
		# Включен только ромадзи
		primary_text = romaji_text

	main_word_label.text = primary_text

	if extras.is_empty():
		sub_word_label.text = ""
		sub_word_label.visible = false
	else:
		sub_word_label.text = "(%s)" % " / ".join(extras)
		sub_word_label.visible = true


func _on_level_button_pressed(pressed_button: BaseButton) -> void:
	for level_code: String in level_buttons:
		if level_buttons[level_code] == pressed_button:
			if level_code == current_level:
				return
			# При смене уровня сбрасываем серию (если нужно сохранять общую — просто убери 2 строки ниже)
			streak = 0
			_update_streak_label()
			_load_level(level_code)
			return


func _on_format_toggled(toggled_on: bool, changed_box: CheckBox) -> void:
	# Защита: нельзя снять последнюю активную галочку
	if not toggled_on:
		var any_active: bool = (
			check_kanji.button_pressed
			or check_kana.button_pressed
			or check_romaji.button_pressed
		)
		if not any_active:
			# set_pressed_no_signal возвращает чекбокс без повторного вызова этого сигнала
			changed_box.set_pressed_no_signal(true)
			return

	# Обновляем текущее слово мгновенно, не перезапуская раунд и не трогая кнопки ответов
	_update_word_display()


func _on_answer_pressed(selected_button: Button) -> void:
	if is_locked:
		return
	is_locked = true

	var correct_meaning: String = str(current_item["meaning"])
	var is_correct: bool = selected_button.text == correct_meaning

	if is_correct:
		streak += 1
	else:
		streak = 0
	_update_streak_label()

	for button: Button in answer_buttons:
		button.disabled = true

	var feedback_style: StyleBoxFlat = style_correct if is_correct else style_wrong
	selected_button.add_theme_stylebox_override("disabled", feedback_style)
	selected_button.add_theme_color_override("font_disabled_color", Color.WHITE)

	var expected_round: int = round_id
	await get_tree().create_timer(ANSWER_DELAY).timeout
	if not is_inside_tree() or round_id != expected_round:
		return

	_load_next_question()


func _on_back_pressed() -> void:
	var err: Error = get_tree().change_scene_to_file(MENU_SCENE_PATH)
	if err != OK:
		push_error("Не удалось вернуться в меню %s (код ошибки: %d)" % [MENU_SCENE_PATH, err])


func _update_streak_label() -> void:
	streak_label.text = "Streak: %d" % streak
