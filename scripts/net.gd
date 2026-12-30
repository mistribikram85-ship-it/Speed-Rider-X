extends Node
# Autoload name: Net

const PORT := 7777            # LAN port; a cloud host overrides it with the PORT env var
const MAX_PLAYERS := 4
const SERVER_URL := ""        # online server, e.g. "wss://your-server.example.com"

signal server_started
signal player_joined(id: int)
signal player_left(id: int)
signal status(text: String)
signal disconnected

var dedicated := false

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func():
		status.emit("Connected")
	)
	multiplayer.connection_failed.connect(func():
		_drop("Connection failed")
	)
	multiplayer.server_disconnected.connect(func():
		_drop("Host left")
	)

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	# A LAN host is a player too, so it takes one of the slots
	var limit := MAX_PLAYERS if dedicated else MAX_PLAYERS - 1
	if multiplayer.get_peers().size() > limit:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	player_joined.emit(id)

func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	player_left.emit(id)

func _is_busy() -> bool:
	# The default peer is OfflineMultiplayerPeer, not null
	return multiplayer.multiplayer_peer is WebSocketMultiplayerPeer

func host(as_dedicated := false) -> Error:
	if _is_busy():
		return ERR_ALREADY_IN_USE
	var port := PORT
	if OS.has_environment("PORT"):
		port = OS.get_environment("PORT").to_int()
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		status.emit("Host failed: %d" % err)
		return err
	dedicated = as_dedicated
	multiplayer.multiplayer_peer = peer
	status.emit("Hosting")
	server_started.emit()
	if not dedicated:
		player_joined.emit(1)
	return OK

# address: LAN IP (192.168.1.5), ws://IP:7777, wss://host, https://host or http://host
func join(address: String) -> Error:
	if _is_busy():
		return ERR_ALREADY_IN_USE
	var url := normalize_url(address)
	if url == "":
		status.emit("Enter a server address")
		return ERR_INVALID_PARAMETER
	var peer := WebSocketMultiplayerPeer.new()
	peer.handshake_timeout = 90.0   # a sleeping free server takes a while to wake
	var err := peer.create_client(url)
	if err != OK:
		status.emit("Join failed: %d" % err)
		return err
	multiplayer.multiplayer_peer = peer
	status.emit("Connecting...")
	return OK

func normalize_url(address: String) -> String:
	var url := address.strip_edges()
	if url == "":
		return ""
	if url.ends_with("/"):
		url = url.substr(0, url.length() - 1)
	if url.begins_with("https://"):
		return "wss://" + url.substr(8)
	if url.begins_with("http://"):
		return "ws://" + url.substr(7)
	if url.begins_with("ws://") or url.begins_with("wss://"):
		return url
	return "ws://%s:%d" % [url, PORT]

func _drop(text: String) -> void:
	if _is_busy():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	disconnected.emit()
	status.emit(text)
