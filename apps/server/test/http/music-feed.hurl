GET {{base_url}}/v1/music/current
HTTP 401

GET {{base_url}}/v1/music/current
Authorization: Bearer {{music_website_key}}
HTTP 200
[Asserts]
jsonpath "$.revision" isInteger
jsonpath "$.server_time" isString
jsonpath "$.sync_status" isString

GET {{base_url}}/v1/music/snapshot
Authorization: Bearer {{music_website_key}}
HTTP 200
[Asserts]
jsonpath "$.recent.tracks" isCollection
jsonpath "$.recent.tracks" count <= 30
jsonpath "$.recent.stale" isBoolean
jsonpath "$.recent.unavailable" isBoolean

POST {{base_url}}/v1/music/socket-token
Authorization: Bearer {{music_website_key}}
HTTP 200
[Asserts]
jsonpath "$.topic" == "music:public"
jsonpath "$.expires_in" == 120
jsonpath "$.token" isString

GET {{base_url}}/v1/music/history
Authorization: Bearer {{music_website_key}}
HTTP 403

GET {{base_url}}/v1/mailbox/recipients
Authorization: Bearer {{music_website_key}}
HTTP 403

POST {{base_url}}/v1/apps/music/access
Authorization: Bearer {{music_website_key}}
HTTP 403

GET {{base_url}}/v1/music/history?limit=1
Authorization: Bearer {{music_owner_key}}
HTTP 200
[Asserts]
jsonpath "$.data" isCollection
jsonpath "$.data" count <= 1

GET {{base_url}}/v1/music/history?cursor=invalid
Authorization: Bearer {{music_owner_key}}
HTTP 422
