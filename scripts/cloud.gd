extends Node
## Your survivor kept with your Dead City account (Supabase table `characters`, the row
## only you can read and write). The Godot survivor lives in data.godot, so whatever
## else the row holds (the old browser game's save) stays as it is.
## Pulled before the game starts (when the account's copy is newer than this
## computer's), pushed every 2 minutes and when you close the game.

const SESSION := "user://session.json"

var sb_url := ""
var sb_key := ""
var token := ""
var user_id := ""
var busy := false


func _http(url: String, method: int, headers: PackedStringArray, body := "") -> Array:
	var r := HTTPRequest.new()
	r.timeout = 30.0
	add_child(r)
	if r.request(url, headers, method, body) != OK:
		r.queue_free()
		return [0, ""]
	var res: Array = await r.request_completed
	r.queue_free()
	return [res[1], (res[3] as PackedByteArray).get_string_from_utf8()]


## A fresh access token from the saved sign-in (the refresh token turns over each time).
func auth(uid: String) -> bool:
	user_id = uid
	if uid == "" or not FileAccess.file_exists(SESSION):
		return false
	var s = JSON.parse_string(FileAccess.get_file_as_string(SESSION))
	if not s is Dictionary:
		return false
	sb_url = str(s.url)
	sb_key = str(s.key)
	var r := await _http(sb_url + "/auth/v1/token?grant_type=refresh_token", HTTPClient.METHOD_POST,
		PackedStringArray(["apikey: " + sb_key, "Content-Type: application/json"]), JSON.stringify({"refresh_token": s.refresh}))
	var d = JSON.parse_string(r[1]) if r[1] != "" else null
	if r[0] != 200 or not d is Dictionary or not d.has("access_token"):
		return false
	token = d.access_token
	var f := FileAccess.open(SESSION, FileAccess.WRITE)
	f.store_string(JSON.stringify({"refresh": d.refresh_token, "url": sb_url, "key": sb_key}))
	f.close()
	return true


func _h(json := false) -> PackedStringArray:
	var h := PackedStringArray(["apikey: " + sb_key, "Authorization: Bearer " + token])
	if json:
		h.append("Content-Type: application/json")
		h.append("Prefer: return=minimal")
	return h


## The whole row's data, {} when there is no row yet, or null when it couldn't be read.
func _row():
	var r := await _http(sb_url + "/rest/v1/characters?user_id=eq." + user_id + "&select=data", HTTPClient.METHOD_GET, _h())
	if r[0] != 200:
		return null
	var a = JSON.parse_string(r[1])
	if not a is Array:
		return null
	return {} if a.is_empty() else {"row": true, "data": a[0].get("data", {})}


## The account's Godot survivor, or null.
func pull():
	if token == "":
		return null
	var row = await _row()
	if row == null or not row.has("data") or not row.data is Dictionary:
		return null
	return row.data.get("godot")


## Keep this survivor with the account (read, put ours in, write back).
func push(save: Dictionary) -> bool:
	if token == "" or busy:
		return false
	busy = true
	var row = await _row()
	if row == null:  # maybe the token ran out: once more with a fresh one
		if await auth(user_id):
			row = await _row()
	var ok := false
	if row != null:
		var data: Dictionary = row.get("data", {}) if row.get("data") is Dictionary else {}
		data["godot"] = save
		var r: Array
		if row.has("row"):
			r = await _http(sb_url + "/rest/v1/characters?user_id=eq." + user_id, HTTPClient.METHOD_PATCH, _h(true),
				JSON.stringify({"data": data, "updated_at": Time.get_datetime_string_from_system(true) + "Z"}))
		else:
			r = await _http(sb_url + "/rest/v1/characters", HTTPClient.METHOD_POST, _h(true), JSON.stringify({"user_id": user_id, "data": data}))
		ok = r[0] >= 200 and r[0] < 300
	busy = false
	return ok
