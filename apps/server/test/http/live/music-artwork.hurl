# Live Apple check. Requires a Strawberry Music website or read key.
GET {{base_url}}/v1/music/artwork?albumId=1499378108
Authorization: Bearer {{music_website_key}}
HTTP 200
[Asserts]
jsonpath "$.standard" startsWith "https://mvod.itunes.apple.com/"
jsonpath "$.hq" startsWith "https://mvod.itunes.apple.com/"
jsonpath "$.dominantColor" matches "^#[a-f0-9]{6}$"

GET {{base_url}}/v1/music/artwork?songId=1692805053
Authorization: Bearer {{music_website_key}}
HTTP 200
[Asserts]
jsonpath "$.standard" startsWith "https://mvod.itunes.apple.com/"
