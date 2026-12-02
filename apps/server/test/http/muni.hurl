GET {{base_url}}/v1/muni/commutes
HTTP 401

GET {{base_url}}/v1/muni/commutes
Authorization: Bearer {{muni_key}}
HTTP 200
[Asserts]
header "Cache-Control" == "no-store"
jsonpath "$.commutes[0].id" exists
[Captures]
commute: jsonpath "$.commutes[0].id"

GET {{base_url}}/v1/muni/commutes/{{commute}}/arrivals
Authorization: Bearer {{muni_key}}
HTTP 200
[Asserts]
jsonpath "$.legs[0].stop" exists
jsonpath "$.legs[0].status" exists
jsonpath "$..latitude" not exists
jsonpath "$..street_address" not exists
