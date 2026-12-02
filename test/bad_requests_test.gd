# Copyright 2026 bitHeads, Inc. All Rights Reserved.
extends RefCounted

func run(t: S2STestHelper) -> void:
	await test_single_bad_request(t)
	await test_queue_with_one_bad(t)

func test_single_bad_request(t: S2STestHelper) -> void:
	t.begin_test("test_single_bad_request")
	var ctx := t.create_context()
	await ctx.authenticate()

	var result := await ctx.request({"service": "timey", "operation": "READ_MUH_TIME", "data": {}})
	t.expect_true(int(result.get("status", -1)) != 200, "unknown service/operation should fail")

	ctx.queue_free()

## Queued all at once; only the bad one should fail.
func test_queue_with_one_bad(t: S2STestHelper) -> void:
	t.begin_test("test_queue_with_one_bad")
	var ctx := t.create_context()
	await ctx.authenticate()

	var good := {"service": "time", "operation": "READ", "data": {}}
	var bad := {"service": "timey", "operation": "READ_MUH_TIME", "data": {}}
	var queue := [good, good, bad, good]

	var results: Array = [null, null, null, null]
	for i in range(queue.size() - 1):
		var idx := i
		ctx.request(queue[i], func(r: Dictionary) -> void: results[idx] = r)
	results[3] = await ctx.request(queue[3])

	for i in range(queue.size()):
		var r: Dictionary = results[i] if results[i] != null else {}
		if i == 2:
			t.expect_true(int(r.get("status", -1)) != 200, "bad request should fail")
		else:
			t.expect_status_ok(r)

	ctx.queue_free()
