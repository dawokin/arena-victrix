extends Node
## Round 38 — КООПЕРАТИВ НА ДВОИХ.
##
## Один нативный транспорт — `ENetMultiplayerPeer` по UDP на порту 7000, без
## выделенного сервера и без интернета: хост и второй игрок находят друг друга
## по локальному IP, по ZeroTier/Radmin-адресу (виртуальный LAN) или по
## `127.0.0.1`, если оба инстанса на одной машине.
##
## Роли:
##   * сервер (peer 1) существует всегда, когда есть кооп: он владеет волнами,
##     врагами, жаровнями и дропом;
##   * клиент владеет ТОЛЬКО своим гладиатором: ввод, поворот к мыши и камера —
##     его, а позиция/состояние/hp уезжают остальным через `MultiplayerSynchronizer`.
##
## ВАЖНО про соло: `is_coop_mode` включается ТОЛЬКО явным host/join, поэтому
## одиночная игра не заходит ни в одну сетевую ветку и остаётся прежней.

const DEFAULT_PORT := 7000
const MAX_PLAYERS := 2
## С какого пира начинается нумерация гостей: сервер в ENet — всегда 1.
const SERVER_ID := 1

signal player_list_changed
signal connection_succeeded
signal connection_failed
signal server_disconnected
## Хост поднял сервер (порт слушается) — панель показывает адрес.
signal host_started
## Обе стороны загрузили арену и готовы: сервер спавнит бойцов.
signal session_ready

var is_coop_mode: bool = false
## peer_id -> {"name": String, "weapon_id": String}
var players: Dictionary = {}
## Последняя ошибка для интерфейса: панель показывает её текстом, а не кодом.
var last_error: String = ""
## Локация, которую хост поведёт в бой (её видит лобби в момент host_game).
var pending_loc: String = "colosseum"
## Арена уже построена и ждёт спавна (защита от гонки «спавн раньше сцены»).
var arena_loaded: bool = false

var _ready_peers: Dictionary = {}
var _session_started: bool = false
var _cli_handled: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	# сетевые вызовы приходят в главном цикле — узел не должен спать в паузе
	set_process(false)
	_parse_cli()


# ------------------------------------------------------------------ запросы

## Поднять сервер. Возвращает код ошибки Godot, чтобы панель сказала правду:
## занятый порт — это не «нет сети», а другой текст.
func host_game(port: int = DEFAULT_PORT) -> Error:
	leave_game()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		last_error = _error_text(err, port)
		return err
	multiplayer.multiplayer_peer = peer
	is_coop_mode = true
	last_error = ""
	players.clear()
	players[SERVER_ID] = {"name": "Игрок 1", "weapon_id": _local_weapon()}
	_ready_peers.clear()
	_ready_peers[SERVER_ID] = true
	_session_started = false
	arena_loaded = false
	player_list_changed.emit()
	host_started.emit()
	return OK


## Подключиться к хосту. Пробелы в адресе (их легко набрать копипастом из
## ZeroTier) срезаются, пустой адрес означает локальную машину.
func join_game(address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	leave_game()
	var addr := address.strip_edges()
	if addr == "":
		addr = "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(addr, port)
	if err != OK:
		last_error = _error_text(err, port)
		return err
	multiplayer.multiplayer_peer = peer
	is_coop_mode = true
	last_error = ""
	players.clear()
	_ready_peers.clear()
	_session_started = false
	arena_loaded = false
	return OK


## Выйти из коопа: транспорт возвращается в офлайн, список и флаги очищаются.
## После этого игра ведёт себя ровно как обычная одиночная.
func leave_game() -> void:
	var mp := multiplayer.multiplayer_peer
	if mp != null:
		mp.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	_ready_peers.clear()
	is_coop_mode = false
	arena_loaded = false
	_session_started = false
	last_error = ""
	player_list_changed.emit()


## Локальные IPv4 для панели хоста: 127.* и IPv6 (`:` в строке) отбрасываются —
## напарнику нужен адрес, по которому к нему подключаются, а не петля.
func get_local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for raw in IP.get_local_addresses():
		var addr := str(raw)
		if addr.find(":") >= 0:
			continue
		if addr.begins_with("127."):
			continue
		if addr.begins_with("169.254."):
			continue
		out.append(addr)
	if out.is_empty():
		# один инстанс на машине — честно показываем петлю, иначе панель пустая
		out.append("127.0.0.1")
	return out


# ------------------------------------------------------------------ состояние

func is_online() -> bool:
	var mp := multiplayer.multiplayer_peer
	return mp != null and not (mp is OfflineMultiplayerPeer)


func is_host() -> bool:
	return is_online() and multiplayer.is_server()


func is_client_only() -> bool:
	return is_online() and not multiplayer.is_server()


## Единственная проверка, которую спрашивает геймплей: «мы в коопе и я не сервер».
func is_remote_client() -> bool:
	return is_coop_mode and is_online() and not multiplayer.is_server()


func coop_active() -> bool:
	return is_coop_mode and is_online()


func local_id() -> int:
	if not is_online():
		return SERVER_ID
	return multiplayer.get_unique_id()


func peer_count() -> int:
	return players.size()


## Готов ли бой к старту: хост видит двух игроков.
func can_start() -> bool:
	return is_host() and players.size() >= MAX_PLAYERS


func set_local_weapon(weapon_id: String) -> void:
	var me := local_id()
	if not players.has(me):
		return
	players[me]["weapon_id"] = weapon_id
	if is_host():
		_broadcast_roster()
	else:
		_rpc_hello.rpc_id(SERVER_ID, str(players[me]["name"]), weapon_id)


## Адреса для панели: «192.168.1.5:7000 · 10.42.0.7:7000».
func host_address_lines(port: int = DEFAULT_PORT) -> String:
	var parts := PackedStringArray()
	for ip in get_local_ips():
		parts.append("%s:%d" % [ip, port])
	return "  ·  ".join(parts)


# ------------------------------------------------------------------ арена

## Арена построена (или получила отказ). Гость сообщает серверу, сервер ждёт
## всех — иначе спавн бойцов мог бы прилететь раньше, чем сцена существует.
func arena_ready() -> void:
	arena_loaded = true
	if is_host():
		_ready_peers[SERVER_ID] = true
		_maybe_start_session()
	else:
		_rpc_arena_ready.rpc_id(SERVER_ID)


func request_start_session() -> void:
	if not is_host():
		return
	_ready_peers[SERVER_ID] = true
	_maybe_start_session()


func _maybe_start_session() -> void:
	if _session_started or not is_host():
		return
	# Кооп — это всегда двое: сервер не спавнит бойцов, пока гостя нет в
	# ростере, иначе хост вошёл бы в арену один, а гость получил бы пустую
	if players.size() < MAX_PLAYERS:
		return
	for id in players.keys():
		if not _ready_peers.has(int(id)):
			return
	_session_started = true
	start_session.rpc()


## Обе стороны начинают бой: сервер спавнит всех, клиенты только своего.
@rpc("authority", "call_local", "reliable")
func start_session() -> void:
	_session_started = true
	session_ready.emit()


## Хост ведёт забег: RPC уходит и гостям, и ему самому (`call_local`).
@rpc("authority", "call_local", "reliable")
func start_coop_run(loc_id: String = "colosseum") -> void:
	var loc := loc_id.strip_edges()
	if loc == "":
		loc = str(pending_loc)
	App.start_run(loc, false)


func begin_run(loc_id: String) -> void:
	pending_loc = loc_id
	if not is_host():
		return
	start_coop_run.rpc(loc_id)


# ------------------------------------------------------------------ сигналы

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		# гость узнаёт о втором пире только из ростера: заводит его сервер
		return
	# новому пиру сразу выдаётся место в списке и нейтральное имя — панель
	# хоста показывает «2/2» в тот же кадр, а не после рукопожатия
	if players.size() >= MAX_PLAYERS and not players.has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	players[id] = {"name": "Игрок %d" % (players.size() + 1), "weapon_id": "gladius"}
	player_list_changed.emit()
	_broadcast_roster()


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		players.erase(id)
		_ready_peers.erase(id)
		player_list_changed.emit()
		_broadcast_roster()


func _on_connected_to_server() -> void:
	last_error = ""
	connection_succeeded.emit()
	var me := multiplayer.get_unique_id()
	if players.is_empty():
		players[me] = {"name": "Игрок 2", "weapon_id": _local_weapon()}
	# рукопожатие: сервер получает имя и оружие и разошлёт ростер всем
	_rpc_hello.rpc_id(SERVER_ID, str(players[me]["name"]), str(players[me]["weapon_id"]))
	player_list_changed.emit()


func _on_connection_failed() -> void:
	var msg := "Не удалось подключиться: хост не отвечает или порт закрыт"
	# транспорт возвращается в офлайн, а текст ошибки ставим ПОСЛЕ очистки:
	# панель читает `last_error` уже после сигнала и должна увидеть причину
	leave_game()
	last_error = msg
	connection_failed.emit()


func _on_server_disconnected() -> void:
	leave_game()
	last_error = "Хост отключился"
	server_disconnected.emit()


# ------------------------------------------------------------------ rpc

## Гость представляется серверу. `any_peer`: вызов приходит от гостя, а
## доверяем мы только его собственному id — прислать чужое имя за другого
## игрока нельзя.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(peer_name: String, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var from := multiplayer.get_remote_sender_id()
	if from <= 0 or not players.has(from):
		return
	players[from]["name"] = peer_name.strip_edges().substr(0, 24)
	if players[from]["name"] == "":
		players[from]["name"] = "Игрок %d" % players.size()
	players[from]["weapon_id"] = weapon_id
	player_list_changed.emit()
	_broadcast_roster()


## Ростер — единственный источник правды о том, кто в игре: сервер присылает
## его целиком при каждом изменении, поэтому расхождений быть не может.
@rpc("authority", "call_remote", "reliable")
func _rpc_roster(roster: Dictionary) -> void:
	players = roster.duplicate(true)
	player_list_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_arena_ready() -> void:
	if not multiplayer.is_server():
		return
	var from := multiplayer.get_remote_sender_id()
	if from <= 0:
		return
	_ready_peers[from] = true
	_maybe_start_session()


func _broadcast_roster() -> void:
	if not multiplayer.is_server():
		return
	_rpc_roster.rpc(players)


# ------------------------------------------------------------------ утилиты

func _local_weapon() -> String:
	if App.run != null:
		return str(App.run.weapon_id)
	return "gladius"


func _error_text(err: Error, port: int) -> String:
	match err:
		ERR_CANT_CREATE:
			return "Порт %d занят или недоступен. Закройте второй инстанс игры." % port
		ERR_INVALID_PARAMETER:
			return "Неверный адрес или порт %d." % port
		ERR_UNAVAILABLE:
			return "Сеть недоступна (нет ни одного сетевого интерфейса)."
	return "Не удалось открыть порт %d (код %d)." % [port, int(err)]


## Быстрый локальный тест из редактора (Debug → Customize Run Instances):
##   --host            поднять сервер на 7000
##   --join            подключиться к 127.0.0.1
##   --join=10.0.0.5   подключиться по адресу (ZeroTier/Radmin/LAN)
##   --port=7001       другой порт (второй инстанс на той же машине)
func _parse_cli() -> void:
	if _cli_handled:
		return
	_cli_handled = true
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		args = OS.get_cmdline_args()
	var want_host := false
	var want_join := false
	var join_addr := "127.0.0.1"
	var port := DEFAULT_PORT
	for raw in args:
		var arg := str(raw)
		if arg == "--host":
			want_host = true
		elif arg == "--join":
			want_join = true
		elif arg.begins_with("--join="):
			want_join = true
			join_addr = arg.substr(7).strip_edges()
		elif arg.begins_with("--port="):
			port = int(arg.substr(7))
		elif arg == "--port":
			port = DEFAULT_PORT
	if not want_host and not want_join:
		return
	# ждём один кадр: App к этому моменту уже поднял сцену и ушёл в лобби
	await get_tree().process_frame
	if want_host:
		host_game(port)
	elif want_join:
		join_game(join_addr, port)
