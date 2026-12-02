extends RefCounted

const TIMEOUT_SECS := 15.0

func run(t: S2STestHelper) -> void:
	await test_enable_and_receive(t)
	await test_disable(t)

## Joins a system chat channel, posts to it, and waits for the INCOMING on the raw callback.
func test_enable_and_receive(t: S2STestHelper) -> void:
	t.begin_test("test_enable_and_receive")
	var ctx := t.create_context()
	await ctx.authenticate()

	var rtt := ctx.get_rtt_service()
	var received: Array = []
	rtt.register_raw_callback(func(msg: Dictionary) -> void: received.append(msg))

	rtt.enable()
	var connected := await _wait_for(func() -> bool: rtt.poll(); return rtt.is_enabled())
	t.expect_true(connected, "RTT should connect within %ds" % int(TIMEOUT_SECS))

	if connected:
		var channel_id := "%s:sy:mysyschannel" % ctx.get_app_id()
		t.expect_status_ok(await ctx.get_chat_service().sys_channel_connect(channel_id, 10))
		t.expect_status_ok(await ctx.request({
			"service": "chat",
			"operation": "SYS_POST_CHAT_MESSAGE",
			"data": {
				"channelId": channel_id,
				"content": {"text": "Hello World", "custom": {"somethingCustom": "wow"}},
				"recordInHistory": false,
				"from": {"name": "Homer", "pic": "http://www.simpsons.test/homer.jpg"},
			},
		}))
		var got := await _wait_for(func() -> bool:
			rtt.poll()
			for m in received:
				if String(m.get("service", "")) == "chat" and String(m.get("operation", "")) == "INCOMING":
					return true
			return false)
		t.expect_true(got, "should receive the chat message over RTT")

	rtt.disable()
	t.expect_false(rtt.is_enabled(), "disable() should leave RTT disabled")

	ctx.queue_free()

func test_disable(t: S2STestHelper) -> void:
	t.begin_test("test_disable")
	var ctx := t.create_context()
	await ctx.authenticate()
	var rtt := ctx.get_rtt_service()

	ctx.enable_rtt()
	t.expect_true(await _wait_for(func() -> bool: rtt.poll(); return rtt.is_enabled()), "RTT should connect")

	ctx.disable_rtt()
	t.expect_false(rtt.is_enabled(), "disable should close the connection")

	ctx.enable_rtt()
	t.expect_true(await _wait_for(func() -> bool: rtt.poll(); return rtt.is_enabled()), "RTT should reconnect after disable")

	ctx.disable_rtt()
	ctx.queue_free()

func _wait_for(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(TIMEOUT_SECS * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await Engine.get_main_loop().process_frame
	return false
