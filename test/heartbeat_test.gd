extends RefCounted

func run(t: S2STestHelper) -> void:
	await test_keeps_session_alive(t)

## Runs the timer's heartbeat handler directly rather than waiting out HEARTBEAT_INTERVAL_SECS.
func test_keeps_session_alive(t: S2STestHelper) -> void:
	t.begin_test("test_keeps_session_alive")
	var ctx := t.create_context()
	await ctx.authenticate()
	var session := ctx.get_session_id()

	t.expect_true(ctx._heartbeat_timer != null, "authenticate should start the heartbeat timer")

	for i in range(2):
		var result := await ctx.request({"service": "heartbeat", "operation": "HEARTBEAT"})
		t.expect_status_ok(result)
	await ctx._on_heartbeat()

	t.expect_true(ctx.is_authenticated(), "heartbeat should keep the context authenticated")
	t.expect_eq(ctx.get_session_id(), session, "heartbeat should keep the same session")
	t.expect_status_ok(await ctx.request({"service": "time", "operation": "READ", "data": {}}))

	ctx.queue_free()
