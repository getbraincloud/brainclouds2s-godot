extends RefCounted

const TIME_READ := {"service": "time", "operation": "READ", "data": {}}

func run(t: S2STestHelper) -> void:
	await test_first_request_authenticates(t)
	await test_run_script(t)
	await test_successive_calls(t)
	await test_bad_request(t)
	await test_bad_secret_fails(t)

func test_first_request_authenticates(t: S2STestHelper) -> void:
	t.begin_test("test_first_request_authenticates")
	var ctx := t.create_context(true)

	t.expect_false(ctx.is_authenticated(), "an auto-auth context still starts unauthenticated")

	var result := await ctx.request(TIME_READ)

	t.expect_status_ok(result)
	t.expect_true(ctx.is_authenticated(), "the first request should have authenticated the context")
	t.expect_true(not ctx.get_session_id().is_empty(), "sessionId should be set after implicit auth")
	ctx.queue_free()

	# An explicit authenticate() on an auto-auth context isn't followed by a second, implicit one.
	var explicit := t.create_context(true)
	t.expect_status_ok(await explicit.authenticate())
	var session := explicit.get_session_id()
	t.expect_status_ok(await explicit.request(TIME_READ))
	t.expect_eq(explicit.get_session_id(), session, "explicit authenticate() should be reused")
	explicit.queue_free()

func test_run_script(t: S2STestHelper) -> void:
	t.begin_test("test_run_script")
	var ctx := t.create_context(true)

	var result := await ctx.request({
		"service": "script",
		"operation": "RUN",
		"data": {"scriptName": "testScript2"},
	})
	t.expect_status_ok(result)

	ctx.queue_free()

func test_successive_calls(t: S2STestHelper) -> void:
	t.begin_test("test_successive_calls")
	var ctx := t.create_context(true)

	var success_count := 0
	for i in range(5):
		var result := await ctx.request(TIME_READ)
		if int(result.get("status", 0)) == 200:
			success_count += 1

	t.expect_eq(success_count, 5, "all 5 successive auto-auth requests should succeed")

	ctx.queue_free()

func test_bad_request(t: S2STestHelper) -> void:
	t.begin_test("test_bad_request")
	var ctx := t.create_context(true)

	var bad := {"service": "timey", "operation": "READ_MUH_TIME", "data": {}}

	var r1 := await ctx.request(TIME_READ)
	var r2 := await ctx.request(bad)
	var r3 := await ctx.request(TIME_READ)

	t.expect_status_ok(r1)
	t.expect_true(int(r2.get("status", -1)) != 200, "bad request should fail")
	t.expect_status_ok(r3)

	ctx.queue_free()

## The implicit authenticate() fails, so the request gets that auth error.
func test_bad_secret_fails(t: S2STestHelper) -> void:
	t.begin_test("test_bad_secret_fails")
	var ctx := S2SContext.create(
		String(t.ids.get("appId", "")),
		String(t.ids.get("serverName", "")),
		"not-the-real-secret",
		String(t.ids.get("s2sUrl", "")),
		true,
		t
	)
	ctx.set_log_enabled(true)

	var called := [false]
	var result := await ctx.request(TIME_READ, func(_r: Dictionary) -> void: called[0] = true)

	t.expect_true(int(result.get("status", -1)) != 200, "request should fail with a bad server secret")
	t.expect_true(int(result.get("reason_code", 0)) != S2SContext.SERVER_SESSION_EXPIRED, "should be the auth error, not 40365")
	t.expect_true(called[0], "request should call back")
	t.expect_false(ctx.is_authenticated(), "context should not report as authenticated")

	ctx.queue_free()
