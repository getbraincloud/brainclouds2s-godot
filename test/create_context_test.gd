# Offline: nothing here talks to the server.
extends RefCounted

func run(t: S2STestHelper) -> void:
	test_create(t)

func test_create(t: S2STestHelper) -> void:
	t.begin_test("test_create")
	var ctx := t.create_context()

	t.expect_false(ctx.is_authenticated(), "a context should not be authenticated before authenticate()")
	t.expect_true(ctx.get_session_id().is_empty(), "a fresh context should have no session id")

	# Accessors report what it was built with; empty s2sUrl means the default.
	t.expect_eq(ctx.get_app_id(), String(t.ids.get("appId", "")), "appId should round-trip")
	t.expect_eq(ctx.get_server_name(), String(t.ids.get("serverName", "")), "serverName should round-trip")
	t.expect_eq(ctx.get_server_secret(), String(t.ids.get("serverSecret", "")), "serverSecret should round-trip")
	var expected_url := String(t.ids.get("s2sUrl", ""))
	if expected_url.is_empty():
		expected_url = S2SContext.DEFAULT_S2S_URL
	t.expect_eq(ctx.get_server_url(), expected_url, "server url should round-trip")
	t.expect_eq(ctx.get_s2s_version(), S2SContext.S2S_VERSION, "version should match the S2S_VERSION const")
	t.expect_true(not ctx.get_s2s_version().is_empty(), "s2s version should not be empty")

	# Contexts are independent.
	var other := t.create_context()
	t.expect_true(ctx != other, "each create() call should return a distinct context")
	ctx.set_log_enabled(false)
	other.set_log_enabled(true)
	t.expect_false(ctx.get_log_enabled(), "settings on one context must not leak to the other")
	t.expect_true(other.get_log_enabled(), "settings on one context must not leak to the other")

	var defaulted := S2SContext.create("20001", "test-server", "test-secret", "", false, t)
	t.expect_eq(defaulted.get_server_url(), S2SContext.DEFAULT_S2S_URL, "an empty url should fall back to DEFAULT_S2S_URL")

	ctx.queue_free()
	other.queue_free()
	defaulted.queue_free()
