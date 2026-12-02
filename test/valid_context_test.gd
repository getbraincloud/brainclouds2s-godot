# Copyright 2026 bitHeads, Inc. All Rights Reserved.
extends RefCounted

const Canned := preload("res://test/CannedS2SContext.gd")

func run(t: S2STestHelper) -> void:
	await test_authenticate(t)
	await test_run_script(t)
	await test_successive_calls(t)
	await test_bad_request_json(t)
	await test_bad_request(t)
	await test_run_script_unicode(t)
	await test_request_before_auth_fails(t)

func test_authenticate(t: S2STestHelper) -> void:
	t.begin_test("test_authenticate")
	var ctx := t.create_context()

	var result := await ctx.authenticate()

	t.expect_status_ok(result)
	t.expect_true(ctx.is_authenticated(), "context should report as authenticated")
	t.expect_true(not ctx.get_session_id().is_empty(), "sessionId should be set")

	ctx.queue_free()

func test_run_script(t: S2STestHelper) -> void:
	t.begin_test("test_run_script")
	var ctx := t.create_context()
	await ctx.authenticate()

	var result := await ctx.request({
		"service": "script",
		"operation": "RUN",
		"data": {"scriptName": "testScript2"},
	})
	t.expect_status_ok(result)

	ctx.queue_free()

## Five sequential requests on the same context should all resolve, in order,
## and all succeed — confirms the single-flight request gate doesn't drop or
## reorder anything.
func test_successive_calls(t: S2STestHelper) -> void:
	t.begin_test("test_successive_calls")
	var ctx := t.create_context()
	await ctx.authenticate()

	var request := {"service": "time", "operation": "READ", "data": {}}
	var success_count := 0
	for i in range(5):
		var result := await ctx.request(request)
		if int(result.get("status", 0)) == 200:
			success_count += 1

	t.expect_eq(success_count, 5, "all 5 successive requests should succeed")

	ctx.queue_free()

func test_bad_request_json(t: S2STestHelper) -> void:
	t.begin_test("test_bad_request_json")
	var ctx := t.create_context()
	await ctx.authenticate()

	var result := await ctx.request({})
	t.expect_true(int(result.get("status", -1)) != 200, "an empty request dict should fail")
	t.expect_status_ok(await ctx.request({"service": "time", "operation": "READ", "data": {}}))

	ctx.queue_free()

func test_bad_request(t: S2STestHelper) -> void:
	t.begin_test("test_bad_request")
	var ctx := t.create_context()
	await ctx.authenticate()

	var result := await ctx.request({"service": "time", "operation": "READ_MUH_TIME", "data": {}})
	t.expect_true(int(result.get("status", -1)) != 200, "an unknown operation should fail")
	t.expect_status_ok(await ctx.request({"service": "time", "operation": "READ", "data": {}}))

	ctx.queue_free()

const UNICODE_TEXT := "Player wysłał(a) ci zaproszenie do znajomych — ☃ 日本語"

func test_run_script_unicode(t: S2STestHelper) -> void:
	t.begin_test("test_run_script_unicode")
	var ctx := t.create_context()
	await ctx.authenticate()

	var result := await ctx.request({
		"service": "script",
		"operation": "RUN",
		"data": {
			"scriptName": "testScript2",
			"scriptData": {"profileIds": ["Some profile ID"], "alertContent": {"body": UNICODE_TEXT}, "customData": {}},
		},
	})
	t.expect_status_ok(result)
	ctx.queue_free()

	# No echo script on the test app, so check the client's encode/decode round-trip with a canned echo.
	var echo = Canned.make(t,
		func(_n: int) -> String: return Canned.ok_auth("s1"),
		func(m: Dictionary, _n: int) -> String:
			return JSON.stringify({"packetId": 1, "messageResponses": [{"status": 200, "data": m["data"]}]}))
	await echo.authenticate()
	var echoed: Dictionary = await echo.request({"service": "script", "operation": "RUN", "data": {"text": UNICODE_TEXT}})
	t.expect_eq(String(echoed.get("data", {}).get("text", "")), UNICODE_TEXT, "non-ASCII text should round-trip unchanged")
	echo.queue_free()

## Manual context: no pre-emptive auth and no 40365 recovery without a session.
func test_request_before_auth_fails(t: S2STestHelper) -> void:
	t.begin_test("test_request_before_auth_fails")
	var ctx := t.create_context(false)

	var called := [false]
	var start := Time.get_ticks_msec()
	var result := await ctx.request({"service": "time", "operation": "READ", "data": {}},
		func(_r: Dictionary) -> void: called[0] = true)

	t.expect_true(int(result.get("status", 200)) != 200, "request before authenticate() should fail")
	t.expect_true(called[0], "request should call back")
	t.expect_false(ctx.is_authenticated(), "context should stay unauthenticated")
	t.expect_true(ctx.get_session_id().is_empty(), "no session should be created")
	t.expect_true(Time.get_ticks_msec() - start < 30000, "request should resolve promptly")

	ctx.queue_free()
