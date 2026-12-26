extends RefCounted

static func _connect_local(session: Node, host: bool, port: int) -> String:
	var multiplayer := session.multiplayer
	var gateway = session._gateway
	var pc = session._pc
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return ""
	gateway.initialstatenormal(gateway.NETWORK_PROTOCOL.ENET, gateway.NETWORK_OPTIONS.NETWORK_OFF)
	pc.ensure_multiplayersignals_connected()
	var link := ENetMultiplayerPeer.new()
	var error: Error
	if host:
		link.set_bind_ip("127.0.0.1")
		error = link.create_server(port)
	else:
		error = link.create_client("127.0.0.1", port)
	if error != OK:
		return error_string(error)
	if not host:
		pc.premature_peerconnections = []
		if session.has_node("%Connect"):
			session.get_node("%Connect").disabled = true
		# This loopback link bypasses the gateway's own connection controls.
		gateway.ProtocolOptions.disabled = true
		gateway.NetworkOptions.visible = false
		gateway.NetworkOptions_portnumber.visible = false
		if session.has_node("%NetworkWindow"):
			session.get_node("%NetworkWindow").title = "Network and voice  •  Local ENet 127.0.0.1:%d" % port
	multiplayer.multiplayer_peer = link
	if host:
		pc._connected_to_server()
	return "" if host else "Joining local XR…"
