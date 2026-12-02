# RunWithTimeout is N/A: await resolves on its own, there's no runCallbacks pump.
extends RefCounted

const Canned := preload("res://test/CannedS2SContext.gd")
const TIME_READ := {"service": "time", "operation": "READ", "data": {}}
const MAX_WAIT_MS := 30 * 1000

func run(t: S2STestHelper) -> void:
	await test_null_callback(t)
	await test_error_returns_json(t)

## No callback / an empty Callable is ignored; a real one gets the same result await returns.
func test_null_callback(t: S2STestHelper) -> void:
	t.begin_test("test_null_callback")
	var ctx := t.create_context()

	var captured := [null, null]
	var auth_result := await ctx.authenticate(func(r: Dictionary) -> void: captured[0] = r)
	t.expect_status_ok(auth_result)
	t.expect_eq(captured[0], auth_result, "authenticate() callback should get the awaited result")

	var result := await ctx.request(TIME_READ, func(r: Dictionary) -> void: captured[1] = r)
	t.expect_status_ok(result)
	t.expect_eq(captured[1], result, "request() callback should get the awaited result")

	t.expect_status_ok(await ctx.authenticate(Callable()))
	t.expect_status_ok(await ctx.request(TIME_READ, Callable()))
	t.expect_status_ok(await ctx.request(TIME_READ))

	ctx.queue_free()

## Empty body, unparseable body, and a live HTTP 403 with no messages all call back with a status.
func test_error_returns_json(t: S2STestHelper) -> void:
	t.begin_test("test_error_returns_json")
	var ctx = Canned.make(t,
		func(n: int) -> String: return Canned.ok_auth("s%d" % n),
		func(_m: Dictionary, n: int) -> String: return "" if n == 1 else "not json")
	await ctx.authenticate()

	var results: Array = []
	var cb := func(r: Dictionary) -> void: results.append(r)
	await ctx.request(TIME_READ, cb)
	await ctx.request(TIME_READ, cb)

	t.expect_eq(results.size(), 2, "both requests should call back")
	for r in results:
		t.expect_eq(int(r.get("status", 0)), S2SContext.CLIENT_NETWORK_ERROR, "should be a generated 900 error")
	ctx.queue_free()

	var live := t.create_context()
	var start := Time.get_ticks_msec()
	var packet := await live.request({"service": "script", "operation": "RUN", "data": {"scriptName": "testScript2"}})
	t.expect_true(Time.get_ticks_msec() - start < MAX_WAIT_MS, "request should resolve promptly")
	t.expect_true(packet.has("status") and int(packet["status"]) != 200, "packet-level error should come back as JSON with a status")
	live.queue_free()
