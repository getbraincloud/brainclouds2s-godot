# No file-log API (LogToFile N/A), so redaction is tested on redact() itself plus the toggles.
extends RefCounted

func run(t: S2STestHelper) -> void:
	test_secret_redaction(t)

func test_secret_redaction(t: S2STestHelper) -> void:
	t.begin_test("test_secret_redaction")

	# The secret and session id go, everything around them stays.
	var json := '{"serverName":"bitheads","appId":"20001","operation":"AUTHENTICATE"}'
	t.expect_eq(S2SContext.redact(json), json, "redact() should not touch non-sensitive JSON")

	var packet := '{"appId":"20001","serverName":"bitheads","serverSecret":"super-secret"}'
	var redacted := S2SContext.redact(packet)
	t.expect_true(not redacted.contains("super-secret"), "the secret should be gone")
	t.expect_true(redacted.contains("bitheads"), "the server name should survive redaction")
	t.expect_true(redacted.contains("20001"), "the app id should survive redaction")

	var request := '{"packetId":1,"sessionId":"live-session-id","messages":[]}'
	t.expect_true(not S2SContext.redact(request).contains("live-session-id"), "the session id should be gone")

	# Driven off SENSITIVE_KEYS so a new key can't slip past redact().
	for key in S2SContext.SENSITIVE_KEYS:
		var one := S2SContext.redact('{"%s":"leaked-value-here"}' % key)
		t.expect_true(not one.contains("leaked-value-here") and one.contains("[REDACTED]"),
			"redact() should hide the value of '%s' (got: %s)" % [key, one])

	var repeated := S2SContext.redact('{"token":"first-one","nested":{"token":"second-one"}}')
	t.expect_true(not repeated.contains("first-one") and not repeated.contains("second-one"), "every occurrence should be redacted")

	# Secret logging is off unless asked for; the toggles round-trip.
	var ctx := t.create_context(false, false)
	t.expect_false(ctx.get_show_secret_logs(), "secret logging should be off by default")
	ctx.set_show_secret_logs(true)
	t.expect_true(ctx.get_show_secret_logs(), "secret logging should report as enabled")
	ctx.set_show_secret_logs(false)
	t.expect_false(ctx.get_show_secret_logs(), "secret logging should report as disabled")
	t.expect_false(ctx.get_log_enabled(), "logging should be off when created with log_enabled=false")
	ctx.set_log_enabled(true)
	t.expect_true(ctx.get_log_enabled(), "logging should report as enabled")
	ctx.set_log_enabled(false)
	t.expect_false(ctx.get_log_enabled(), "logging should report as disabled")
	ctx.queue_free()
