class_name Updater
extends Node
## Checks GitHub Releases for a newer build and (on Windows) can download
## and install it. The version-compare and JSON-parsing logic below is
## pure and headlessly tested (tests/run_tests.gd); the actual HTTP calls
## and the Windows install step need a real network connection and a real
## Windows machine respectively -- NEITHER is exercised by the test suite,
## since this dev container has no export templates and isn't Windows.
## Treat download_and_install() as unverified until it's run for real.

const RELEASES_API_URL := "https://api.github.com/repos/728irs/guildbound/releases/latest"
const VERSION_FILE := "res://data/version.json"


static func current_version() -> String:
	var text := FileAccess.get_file_as_string(VERSION_FILE)
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not parsed.has("version"):
		return "0.0.0"
	return String(parsed["version"])


## Parses "v1.2.3", "1.2.3", or anything shorter ("1.2") into [1, 2, 3] --
## missing components default to 0 so "1.2" == "1.2.0".
static func _parse_version(v: String) -> Array:
	var cleaned := v
	if cleaned.begins_with("v") or cleaned.begins_with("V"):
		cleaned = cleaned.substr(1)
	var parts := cleaned.split(".")
	var nums: Array = []
	for p in parts:
		nums.append(int(p))
	while nums.size() < 3:
		nums.append(0)
	return nums


## True if `latest` is a strictly newer semantic version than `current`.
static func is_newer(current: String, latest: String) -> bool:
	var c := _parse_version(current)
	var l := _parse_version(latest)
	for i in range(3):
		if l[i] != c[i]:
			return l[i] > c[i]
	return false


## Parses a GitHub "get latest release" API response. Returns
## {"version", "download_url"} on success, or {"error"} if the response is
## malformed or has no asset whose name contains `asset_hint` (case-
## insensitive -- the release's Windows zip is expected to have "windows"
## in its filename, see .github/workflows/release.yml).
static func parse_release_response(json_text: String, asset_hint: String = "windows") -> Dictionary:
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary) or not parsed.has("tag_name"):
		return {"error": "malformed GitHub release response"}
	var tag := String(parsed["tag_name"])
	var version := tag
	if version.begins_with("v") or version.begins_with("V"):
		version = version.substr(1)
	for asset in parsed.get("assets", []):
		if String(asset["name"]).to_lower().contains(asset_hint.to_lower()):
			return {"version": version, "download_url": String(asset["browser_download_url"])}
	return {"error": "release %s has no asset matching \"%s\"" % [tag, asset_hint]}


## Hits the GitHub API and calls `callback` with either {"error"} or
## {"version", "download_url", "is_newer"}. Needs this node to be in the
## tree (it adds a temporary HTTPRequest child).
func check_for_update(callback: Callable) -> void:
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			callback.call({"error": "couldn't reach GitHub (result %d, HTTP %d)" % [result, code]})
			return
		var parsed := parse_release_response(body.get_string_from_utf8())
		if parsed.has("error"):
			callback.call(parsed)
			return
		parsed["is_newer"] = is_newer(current_version(), parsed["version"])
		callback.call(parsed)
	)
	# GitHub's API rejects requests with no User-Agent.
	var err := req.request(RELEASES_API_URL, ["User-Agent: Guildbound-Updater"])
	if err != OK:
		callback.call({"error": "couldn't start the request (error %d)" % err})


## Downloads the release zip and, on Windows, replaces this install with it
## and relaunches. UNVERIFIED -- see the class comment. On any other OS
## this calls `callback` with an error rather than guessing at a path.
func download_and_install(download_url: String, callback: Callable) -> void:
	if OS.get_name() != "Windows":
		callback.call({"error": "auto-install is only implemented for Windows (running on %s)" % OS.get_name()})
		return
	var req := HTTPRequest.new()
	add_child(req)
	var zip_path := OS.get_user_data_dir().path_join("update.zip")
	req.download_file = zip_path
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray):
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			callback.call({"error": "download failed (result %d, HTTP %d)" % [result, code]})
			return
		_install_windows_update(zip_path, callback)
	)
	var err := req.request(download_url)
	if err != OK:
		callback.call({"error": "couldn't start the download (error %d)" % err})


## Writes a .bat that waits for this process to exit, unzips the update
## over the current install directory with PowerShell's Expand-Archive
## (no extra tools needed on a stock Windows install), relaunches the game,
## and deletes itself -- then launches that .bat detached and quits.
func _install_windows_update(zip_path: String, callback: Callable) -> void:
	var install_dir := OS.get_executable_path().get_base_dir()
	var exe_name := OS.get_executable_path().get_file()
	var bat_path := OS.get_user_data_dir().path_join("guildbound_update.bat")
	var bat := "\n".join([
		"@echo off",
		"timeout /t 2 /nobreak >nul",
		"powershell -NoProfile -Command \"Expand-Archive -Force -Path '%s' -DestinationPath '%s'\"" % [zip_path, install_dir],
		"start \"\" \"%s\"" % install_dir.path_join(exe_name),
		"del \"%s\"" % zip_path,
		"(goto) 2>nul & del \"%%~f0\"",
	])
	var f := FileAccess.open(bat_path, FileAccess.WRITE)
	if f == null:
		callback.call({"error": "couldn't write the updater script (%s)" % error_string(FileAccess.get_open_error())})
		return
	f.store_string(bat)
	f.close()
	OS.create_process("cmd.exe", ["/c", bat_path], false)
	callback.call({"ok": true})
	get_tree().quit()
