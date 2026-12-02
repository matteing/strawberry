# Use a fresh publisher generation for each run against a disposable local server.
POST {{base_url}}/v1/minecraft/servers/{{server_id}}/reports
Authorization: Bearer {{minecraft_writer_key}}
Content-Type: application/json
{"generation": {{generation}}, "sequence": 1, "snapshot": {"version": 1, "online": 2, "capacity": 20, "tps": 20, "world_time": 0, "interval_ticks": 1200}}
HTTP 204

GET {{base_url}}/v1/minecraft/servers/{{server_id}}/state
Authorization: Bearer {{minecraft_reader_key}}
HTTP 200
[Captures]
revision: jsonpath "$.revision"
[Asserts]
jsonpath "$.snapshot.online" == 2

POST {{base_url}}/v1/minecraft/servers/{{server_id}}/reports
Authorization: Bearer {{minecraft_writer_key}}
Content-Type: application/json
{"generation": {{generation}}, "sequence": 1, "snapshot": {"version": 1, "online": 2, "capacity": 20, "tps": 20, "world_time": 0, "interval_ticks": 1200}}
HTTP 204

GET {{base_url}}/v1/minecraft/servers/{{server_id}}/state
Authorization: Bearer {{minecraft_reader_key}}
HTTP 200
[Asserts]
jsonpath "$.revision" == {{revision}}
