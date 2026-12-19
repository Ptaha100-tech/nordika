extends Node
## Сеть: один WebSocket, кадры как в PROTOCOL.md (u16 длина | u8 код | тело).

signal opened()
signal packet(op: int, r: StreamPeerBuffer)
signal closed(reason: String)

var ws: WebSocketPeer = null
var _was_open := false

func is_open() -> bool:
	return ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN

func open_url(url: String) -> int:
	close_now()
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 262144
	ws.outbound_buffer_size = 65536
	ws.max_queued_packets = 2048
	var e := ws.connect_to_url(url)
	_was_open = false
	if e != OK:
		ws = null
	return e

func close_now() -> void:
	if ws != null:
		ws.close()
		ws = null

func _process(_d: float) -> void:
	if ws == null:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			opened.emit()
		while ws != null and ws.get_available_packet_count() > 0:
			_parse(ws.get_packet())
	elif st == WebSocketPeer.STATE_CLOSED:
		var why := ws.get_close_reason()
		var was := _was_open
		ws = null
		closed.emit(why if why != "" else ("Связь прервана" if was else "Не удалось подключиться"))

func _parse(data: PackedByteArray) -> void:
	if data.size() < 3:
		return
	var r := StreamPeerBuffer.new()
	r.data_array = data
	r.get_u16()
	var op := r.get_u8()
	packet.emit(op, r)

# ---- запись ----
static func W() -> StreamPeerBuffer:
	return StreamPeerBuffer.new()

static func put_str(w: StreamPeerBuffer, s: String) -> void:
	for i in s.length():
		var c := s.unicode_at(i)
		if c > 0xFFFF:
			c -= 0x10000
			w.put_u16(0xD800 + (c >> 10))
			w.put_u16(0xDC00 + (c & 0x3FF))
		else:
			w.put_u16(c)
	w.put_u16(0)

func send_frame(op: int, body: PackedByteArray = PackedByteArray()) -> void:
	if not is_open():
		return
	var w := StreamPeerBuffer.new()
	w.put_u16(body.size() + 3)
	w.put_u8(op)
	if body.size() > 0:
		w.put_data(body)
	ws.send(w.data_array, WebSocketPeer.WRITE_MODE_BINARY)

func send_str(op: int, s: String) -> void:
	var w := W()
	put_str(w, s)
	send_frame(op, w.data_array)

func send_i32(op: int, v: int) -> void:
	var w := W()
	w.put_32(v)
	send_frame(op, w.data_array)

# ---- чтение ----
static func read_str(r: StreamPeerBuffer) -> String:
	var s := ""
	var hi := 0
	while r.get_available_bytes() >= 2:
		var c := r.get_u16()
		if c == 0:
			break
		if hi != 0:
			if c >= 0xDC00 and c <= 0xDFFF:
				s += String.chr(0x10000 + ((hi - 0xD800) << 10) + (c - 0xDC00))
			hi = 0
		elif c >= 0xD800 and c <= 0xDBFF:
			hi = c
		else:
			s += String.chr(c)
	return s
