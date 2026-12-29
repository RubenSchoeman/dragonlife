class_name BridgeConnection
extends RefCounted
## One tool connected to the live-game bridge (TestBridge): its socket, the
## bytes read but not yet a whole line, and whether a request is running
## (requests on one connection are answered in order).

var peer: StreamPeerTCP
var buffer := PackedByteArray()
var busy := false
