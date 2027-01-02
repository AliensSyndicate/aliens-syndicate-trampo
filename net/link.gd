extends RefCounted
# The wire itself: ENet, with a channel for what must arrive and one for what is only
# worth anything if it is recent. It can also pretend to be a bad connection.
signal came(peer: int)
signal gone(peer: int)
signal got(peer: int,bytes: PackedByteArray)
const SERVER := 1
# Milliseconds of silence after which the other side is given up.
const SILENCE := 6000
var peer := ENetMultiplayerPeer.new()
var serving := false
# Who is there now, for the server.
var there := {}
# For tests: one way delay and its variation in milliseconds, and the share of the
# messages without guarantee that get lost.
var delay := 0.0
var shake := 0.0
var loss := 0.0
var late: Array = []
var last := {}
var sent := 0
var received := 0

func serve(port: int,most: int) -> int:
	serving = true
	var error := peer.create_server(port,most,3)
	listen()
	return error

func join(address: String,port: int) -> int:
	var error := peer.create_client(address,port,3)
	listen()
	return error

func listen() -> void:
	peer.peer_connected.connect(func(id: int):
		there[id] = true
		timeout(id)
		came.emit(id))
	peer.peer_disconnected.connect(func(id: int):
		there.erase(id)
		gone.emit(id))

# During scene loading, shader compilation can block polling on a phone.
func timeout(id: int,ms := SILENCE) -> void:
	if there.has(id) and alive():
		var other := peer.get_peer(id)
		if other:
			other.set_timeout(32,ms/2,ms)

func alive() -> bool:
	return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED

func send(to: int,b: StreamPeerBuffer,sure: bool) -> void:
	if not alive():
		return
	if delay<=0 and loss<=0:
		put(to,b.data_array,sure)
		return
	if not sure and randf()<loss:
		return
	var at := Time.get_ticks_msec()+delay+randf()*shake
	if sure:
		# What is guaranteed also keeps its order.
		at = maxf(at,last.get(to,0.0))
		last[to] = at
	late.append([at,to,b.data_array,sure])

func put(to: int,bytes: PackedByteArray,sure: bool) -> void:
	# Whoever left in the meantime.
	if serving and (not there.has(to) or peer.get_peer(to).get_state()!=ENetPacketPeer.STATE_CONNECTED):
		return
	sent += bytes.size()
	peer.set_target_peer(to)
	peer.transfer_channel = 1 if sure else 2
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sure else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	peer.put_packet(bytes)

func poll() -> void:
	if not late.is_empty():
		var now := Time.get_ticks_msec()
		for item: Array in late.duplicate():
			if item[0]<=now:
				late.erase(item)
				if alive():
					put(item[1],item[2],item[3])
	if peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	peer.poll()
	while alive() and peer.get_available_packet_count()>0:
		var from := peer.get_packet_peer()
		var bytes := peer.get_packet()
		received += bytes.size()
		if not bytes.is_empty():
			got.emit(from,bytes)

func drop(id: int) -> void:
	if serving and there.has(id):
		peer.disconnect_peer(id)

func close() -> void:
	if peer.get_connection_status()!=MultiplayerPeer.CONNECTION_DISCONNECTED:
		peer.close()
