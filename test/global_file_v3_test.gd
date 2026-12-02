# One case per op, in catalogue order; later cases use the folder/file the earlier ones create.
extends RefCounted

const ROOT := "s2s_test_folder"
const FILE := "s2s_test_file.txt"

var _ctx: S2SContext
var _gfv3: BrainCloudS2SGlobalFileV3
var _tree_id := ""
var _file_id := ""
var _file_version := 1
# Unique per run so parallel runs on the same app don't collide.
var _folder := "ut_" + Crypto.new().generate_random_bytes(6).hex_encode()
var _renamed := _folder + "_renamed"

func run(t: S2STestHelper) -> void:
	_ctx = t.create_context()
	await _ctx.authenticate()
	_gfv3 = _ctx.get_global_file_v3()

	await test_get_global_file_list(t)
	await test_lookup_folder(t)
	await test_create_folder(t)
	await test_upload_global_file(t)
	await test_get_file_info(t)
	await test_get_file_info_simple(t)
	await test_check_filename_exists(t)
	await test_check_fullpath_filename_exists(t)
	await test_get_global_cdn_url(t)
	await test_copy_global_file(t)
	await test_move_global_file(t)
	await test_rename_folder(t)
	await test_delete_global_files(t)
	await test_delete_folder(t)
	await _cleanup_leftovers()

	_ctx.queue_free()

func test_get_global_file_list(t: S2STestHelper) -> void:
	t.begin_test("test_get_global_file_list")
	var result := await _gfv3.sys_get_global_file_list("", true)
	t.expect_status_ok(result)
	t.expect_has_key(result.get("data", {}), "fileList")

	# The rest work inside ROOT; create it if this app doesn't have it yet.
	var found := await _gfv3.sys_lookup_folder(ROOT)
	if int(found.get("status", 0)) != 200:
		await _gfv3.sys_create_folder("", -1, ROOT, "S2S integration test root", false)

func test_lookup_folder(t: S2STestHelper) -> void:
	t.begin_test("test_lookup_folder")
	t.expect_status_ok(await _gfv3.sys_lookup_folder(ROOT))

func test_create_folder(t: S2STestHelper) -> void:
	t.begin_test("test_create_folder")
	var result := await _gfv3.sys_create_folder(ROOT, -1, _folder, "S2S integration test folder", false)
	t.expect_status_ok(result)
	_tree_id = String(result.get("data", {}).get("createdTreeId", ""))
	t.expect_true(not _tree_id.is_empty(), "should return createdTreeId")

func test_upload_global_file(t: S2STestHelper) -> void:
	t.begin_test("test_upload_global_file")
	var result := await _gfv3.upload_global_file(_tree_id, FILE, true, "brainCloud GDScript S2S upload test".to_utf8_buffer())
	t.expect_status_ok(result)
	# Upload confirmation nests fileDetails twice.
	var details: Dictionary = result.get("data", {}).get("fileDetails", {}).get("fileDetails", {})
	_file_id = String(details.get("fileId", ""))
	_file_version = int(details.get("version", 1))
	t.expect_true(not _file_id.is_empty(), "upload response should include a fileId")

func test_get_file_info(t: S2STestHelper) -> void:
	t.begin_test("test_get_file_info")
	var result := await _gfv3.sys_get_file_info(_file_id)
	t.expect_status_ok(result)
	t.expect_eq(String(result.get("data", {}).get("fileDetails", {}).get("fileName", "")), FILE, "fileName should match")

func test_get_file_info_simple(t: S2STestHelper) -> void:
	t.begin_test("test_get_file_info_simple")
	t.expect_status_ok(await _gfv3.sys_get_file_info_simple("%s/%s" % [ROOT, _folder], FILE))

func test_check_filename_exists(t: S2STestHelper) -> void:
	t.begin_test("test_check_filename_exists")
	t.expect_status_ok(await _gfv3.sys_check_filename_exists("%s/%s" % [ROOT, _folder], FILE))

func test_check_fullpath_filename_exists(t: S2STestHelper) -> void:
	t.begin_test("test_check_fullpath_filename_exists")
	t.expect_status_ok(await _gfv3.sys_check_fullpath_filename_exists("%s/%s/%s" % [ROOT, _folder, FILE]))

func test_get_global_cdn_url(t: S2STestHelper) -> void:
	t.begin_test("test_get_global_cdn_url")
	t.expect_status_ok(await _gfv3.sys_get_global_cdn_url(_file_id))

func test_copy_global_file(t: S2STestHelper) -> void:
	t.begin_test("test_copy_global_file")
	t.expect_status_ok(await _gfv3.sys_copy_global_file(_file_id, _file_version, _tree_id, -1, "s2s_file_copy.txt", true))

func test_move_global_file(t: S2STestHelper) -> void:
	t.begin_test("test_move_global_file")
	t.expect_status_ok(await _gfv3.sys_move_global_file(_file_id, _file_version, _tree_id, -1, "s2s_file_moved.txt", true))

func test_rename_folder(t: S2STestHelper) -> void:
	t.begin_test("test_rename_folder")
	t.expect_status_ok(await _gfv3.sys_rename_folder(_tree_id, -1, _renamed))

func test_delete_global_files(t: S2STestHelper) -> void:
	t.begin_test("test_delete_global_files")
	t.expect_status_ok(await _gfv3.sys_delete_global_files(_tree_id, "%s/%s" % [ROOT, _renamed], -1, true))

func test_delete_folder(t: S2STestHelper) -> void:
	t.begin_test("test_delete_folder")
	t.expect_status_ok(await _gfv3.sys_delete_folder(_tree_id, "%s/%s" % [ROOT, _renamed], -1, true))

# Not a test: removes this run's folder if a step failed before delete_folder.
func _cleanup_leftovers() -> void:
	for name in [_folder, _renamed]:
		var path := "%s/%s" % [ROOT, name]
		var found := await _gfv3.sys_lookup_folder(path)
		var tree_id := String(found.get("data", {}).get("treeId", ""))
		if int(found.get("status", 0)) == 200 and not tree_id.is_empty():
			await _gfv3.sys_delete_folder(tree_id, path, -1, true)
