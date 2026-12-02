# No key fails authentication.
GET {{base_url}}/v1/apps/mailbox/access
HTTP 401
[Asserts]
header "WWW-Authenticate" == "Bearer"
jsonpath "$.code" == "invalid_token"

# A write-only key cannot read the actual mailbox.
GET {{base_url}}/v1/mailbox/messages
Authorization: Bearer {{mailbox_write_key}}
HTTP 403
[Asserts]
jsonpath "$.code" == "forbidden"

# Verify the key can write without creating data.
GET {{base_url}}/v1/apps/mailbox/capabilities
Authorization: Bearer {{mailbox_write_key}}
HTTP 200
[Asserts]
jsonpath "$.app" == "mailbox"
jsonpath "$.operations" contains "send"
