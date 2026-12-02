GET {{base_url}}/status
HTTP 200
[Asserts]
header "Cache-Control" == "no-store"
jsonpath "$.services[0].id" == "music"
jsonpath "$.services[0].state" isString
jsonpath "$.services[0].notices" isCollection

GET {{base_url}}/v1/music/current
HTTP 401
