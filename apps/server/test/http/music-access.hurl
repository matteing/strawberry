# Apple Music settings require a signed-in Strawberry user.
GET {{base_url}}/admin/music/connection
HTTP 302
[Asserts]
header "Location" == "/admin/login"

GET {{base_url}}/admin/music/connection/signing-key
HTTP 302
[Asserts]
header "Location" == "/admin/login"
