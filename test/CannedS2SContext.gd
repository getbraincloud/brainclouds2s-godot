# S2SContext with the HTTP transport swapped for canned replies, so the real response handling runs against shapes the live server can't produce on demand.
extends S2SContext

const EXPIRED_PACKET := '{"status":403,"reason_code":40365,"severity":"ERROR","status_message":"Session expired"}'
const EXPIRED_MESSAGE := '{"packetId":1,"messageResponses":[{"status":403,"reason_code":40365,"severity":"ERROR","status_message":"Session expired"}]}'
const OK_MESSAGE := '{"packetId":1,"messageResponses":[{"status":200,"data":{}}]}'
const AUTH_FAILED := '{"packetId":0,"messageResponses":[{"status":403,"reason_code":40303,"severity":"ERROR","status_message":"Auth failed"}]}'

# (auth_count: int) -> String
var auth_reply: Callable
# (message: Dictionary, send_count: int) -> String
var reply: Callable

var auth_count: int = 0
var sent: Array = []

static func ok_auth(session_id: String) -> String:
	return '{"packetId":0,"messageResponses":[{"status":200,"data":{"sessionId":"%s"}}]}' % session_id

static func make(owner: Node, auth_reply_fn: Callable, reply_fn: Callable) -> S2SContext:
	var ctx = load("res://test/CannedS2SContext.gd").new()
	ctx._app_id = "canned"
	ctx._server_name = "canned"
	ctx._server_secret = "canned"
	ctx._url = S2SContext.DEFAULT_S2S_URL
	ctx.auth_reply = auth_reply_fn
	ctx.reply = reply_fn
	owner.add_child(ctx)
	return ctx

func _transport(body: String) -> String:
	await Engine.get_main_loop().process_frame
	var packet: Dictionary = JSON.parse_string(body)
	var message: Dictionary = packet["messages"][0]
	if String(message.get("service", "")) == "authenticationV2":
		auth_count += 1
		return auth_reply.call(auth_count)
	sent.append(message)
	return reply.call(message, sent.size())
