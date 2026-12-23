extends RefCounted
## Local-only framed transport using Godot's native TCP stream. No disk
## snapshots, public listener, third-party service, or second journal.
const MAX_BYTES:=64000000
const BINARY_MAGIC:=0x3156474e # NGV1
# Local authenticated transport only. Native Variant encoding preserves
# numeric types and packed arrays; object decoding is never enabled.
static func encode_value(value:Dictionary,binary:bool)->PackedByteArray:
	if not binary:return JSON.stringify(value).to_utf8_buffer()
	var raw:=PackedByteArray();raw.resize(4);raw.encode_u32(0,BINARY_MAGIC)
	raw.append_array(var_to_bytes(value));return raw
static func decode_value(raw:PackedByteArray)->Dictionary:
	if raw.is_empty():return {}
	var value:Variant=bytes_to_var(raw.slice(4)) if raw.size()>=4 and raw.decode_u32(0)==BINARY_MAGIC else JSON.parse_string(raw.get_string_from_utf8())
	return value if value is Dictionary else {}
static func read_bytes(peer:StreamPeerTCP,count:int,deadline:int)->PackedByteArray:
	var out:=PackedByteArray()
	while out.size()<count and Time.get_ticks_usec()<deadline:
		if peer.poll()!=OK or peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:return PackedByteArray()
		var n:=mini(peer.get_available_bytes(),mini(65536,count-out.size()))
		if n<=0:OS.delay_msec(2);continue
		var chunk:=peer.get_partial_data(n)
		if chunk[0]!=OK:return PackedByteArray()
		out.append_array(chunk[1])
	return out if out.size()==count else PackedByteArray()
static func receive(peer:StreamPeerTCP,deadline:int)->Dictionary:
	var header:=read_bytes(peer,4,deadline)
	if header.size()!=4:return {}
	var n:=header.decode_u32(0)
	if n<=0 or n>MAX_BYTES:return {}
	var body:=read_bytes(peer,n,deadline)
	if body.size()!=n:return {}
	var raw:=body.decompress_dynamic(MAX_BYTES,FileAccess.COMPRESSION_GZIP)
	return decode_value(raw)
static func send(peer:StreamPeerTCP,value:Dictionary,deadline:int,binary:bool=false)->bool:
	var raw:=encode_value(value,binary)
	# Preserve the former JSON capacity when Variant overhead is larger.
	if binary and raw.size()>MAX_BYTES:raw=encode_value(value,false)
	if raw.is_empty() or raw.size()>MAX_BYTES:return false
	var body:=raw.compress(FileAccess.COMPRESSION_GZIP)
	if body.is_empty() or body.size()>MAX_BYTES:return false
	var frame:=PackedByteArray();frame.resize(4);frame.encode_u32(0,body.size());frame.append_array(body)
	var cursor:=0
	while cursor<frame.size() and Time.get_ticks_usec()<deadline:
		if peer.poll()!=OK or peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED:return false
		var result:=peer.put_partial_data(frame.slice(cursor,mini(cursor+65536,frame.size())))
		if result[0]!=OK:return false
		cursor+=int(result[1])
		if int(result[1])==0:OS.delay_msec(2)
	return cursor==frame.size()
