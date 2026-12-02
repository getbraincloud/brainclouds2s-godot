# BCLOUD-15779 session-expiry contract (scripts/s2slibs/README.md). Canned cases run through CannedS2SContext.
extends RefCounted

const Canned := preload("res://test/CannedS2SContext.gd")
const WAIT_SECS := 10.0

func run(t: S2STestHelper) -> void:
	await test_packet_level_recovers(t)
	await test_message_level_recovers(t)
	await test_retry_limit(t)
	await test_reauth_failure_fails_queue(t)
	await test_other_errors_not_retried(t)

func test_packet_level_recovers(t: S2STestHelper) -> void:
	t.begin_test("test_packet_level_recovers")
	var ctx := t.create_context()
	t.expect_status_ok(await ctx.authenticate())
	var old_session := ctx.get_session_id()

	ctx._session_id = "not-a-real-session"
	var result := await ctx.request({"service": "time", "operation": "READ", "data": {}})

	t.expect_status_ok(result)
	t.expect_true(ctx.is_authenticated(), "context should be re-authenticated")
	var new_session := ctx.get_session_id()
	t.expect_true(not new_session.is_empty() and new_session != old_session and new_session != "not-a-real-session",
		"request should have run on a new session")

	ctx.queue_free()

func test_message_level_recovers(t: S2STestHelper) -> void:
	t.begin_test("test_message_level_recovers")
	var ctx = Canned.make(t,
		func(n: int) -> String: return Canned.ok_auth("s%d" % n),
		func(_m: Dictionary, n: int) -> String: return Canned.EXPIRED_MESSAGE if n == 1 else Canned.OK_MESSAGE)
	await ctx.authenticate()

	var data := {"service": "time", "operation": "READ", "data": {}}
	var result: Dictionary = await ctx.request(data)

	t.expect_status_ok(result)
	t.expect_eq(ctx.auth_count, 2, "one re-auth")
	t.expect_eq(ctx.sent.size(), 2, "sent once, resent once")
	t.expect_true(ctx.sent.size() == 2 and ctx.sent[0] == ctx.sent[1], "the same request should be resent")
	t.expect_eq(ctx.get_session_id(), "s2", "resend should use the new session")

	ctx.queue_free()

func test_retry_limit(t: S2STestHelper) -> void:
	t.begin_test("test_retry_limit")
	var ctx = Canned.make(t,
		func(n: int) -> String: return Canned.ok_auth("s%d" % n),
		func(m: Dictionary, _n: int) -> String:
			return Canned.EXPIRED_PACKET if String(m.get("operation", "")) == "EXPIRES" else Canned.OK_MESSAGE)
	await ctx.authenticate()

	var expired := {"service": "test", "operation": "EXPIRES", "data": {}}
	var first := [{}]
	ctx.request(expired, func(r: Dictionary) -> void: first[0] = r)
	var next: Dictionary = await ctx.request({"service": "test", "operation": "OK", "data": {}})

	t.expect_eq(int(first[0].get("reason_code", 0)), S2SContext.SERVER_SESSION_EXPIRED, "callback should get 40365 after the retries")
	t.expect_eq(ctx.auth_count, 1 + S2SContext.MAX_REAUTH_RETRIES, "3 re-auths")
	t.expect_eq(ctx.sent.size(), 2 + S2SContext.MAX_REAUTH_RETRIES, "expired request sent 4 times, next one once")
	t.expect_status_ok(next)

	# Retry count reset on completion: the next expiring request gets its own 3 retries.
	var again: Dictionary = await ctx.request(expired)
	t.expect_eq(int(again.get("reason_code", 0)), S2SContext.SERVER_SESSION_EXPIRED)
	t.expect_eq(ctx.auth_count, 1 + 2 * S2SContext.MAX_REAUTH_RETRIES, "retry count should reset per request")

	ctx.queue_free()

func test_reauth_failure_fails_queue(t: S2STestHelper) -> void:
	t.begin_test("test_reauth_failure_fails_queue")
	var ctx = Canned.make(t,
		func(n: int) -> String: return Canned.ok_auth("s1") if n == 1 else Canned.AUTH_FAILED,
		func(_m: Dictionary, _n: int) -> String: return Canned.EXPIRED_PACKET)
	await ctx.authenticate()

	var results: Array = [null, null, null]
	for i in range(3):
		var idx := i
		ctx.request({"service": "time", "operation": "READ", "data": {"i": i}},
			func(r: Dictionary) -> void: results[idx] = r)
	var done := await _wait_for(func() -> bool: return not results.has(null))

	t.expect_true(done, "every request should call back")
	for r in results:
		t.expect_eq(int((r if r != null else {}).get("reason_code", 0)), 40303, "should get the auth failure")
	t.expect_eq(ctx.sent.size(), 1, "queued requests should never be sent")
	t.expect_eq(ctx.auth_count, 2, "one failed re-auth")
	t.expect_false(ctx.is_authenticated(), "context should be unauthenticated")

	# Queue cleared: a fresh request runs normally.
	ctx.auth_reply = func(n: int) -> String: return Canned.ok_auth("s%d" % n)
	ctx.reply = func(_m: Dictionary, _n: int) -> String: return Canned.OK_MESSAGE
	await ctx.authenticate()
	t.expect_status_ok(await ctx.request({"service": "time", "operation": "READ", "data": {}}))

	ctx.queue_free()

func test_other_errors_not_retried(t: S2STestHelper) -> void:
	t.begin_test("test_other_errors_not_retried")
	var ctx = Canned.make(t,
		func(n: int) -> String: return Canned.ok_auth("s%d" % n),
		func(_m: Dictionary, _n: int) -> String:
			return '{"packetId":1,"messageResponses":[{"status":500,"reason_code":40000,"status_message":"boom"}]}')
	await ctx.authenticate()

	var result: Dictionary = await ctx.request({"service": "time", "operation": "READ", "data": {}})

	t.expect_eq(int(result.get("status", 0)), 500)
	t.expect_eq(ctx.auth_count, 1, "no re-auth")
	t.expect_eq(ctx.sent.size(), 1, "no resend")

	ctx.queue_free()

func _wait_for(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(WAIT_SECS * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await Engine.get_main_loop().process_frame
	return false
