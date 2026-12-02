# Discover the other account and an active phrase.
GET {{base_url}}/v1/mailbox/recipients
Authorization: Bearer {{mailbox_sender_key}}
HTTP 200
[Captures]
recipient_id: jsonpath "$.data[0].id"

GET {{base_url}}/v1/mailbox/phrases
Authorization: Bearer {{mailbox_sender_key}}
HTTP 200
[Captures]
phrase_id: jsonpath "$.data[0].id"
phrase_text: jsonpath "$.data[0].text"

# A write-only device can send when it already knows both IDs.
POST {{base_url}}/v1/mailbox/messages
Authorization: Bearer {{mailbox_write_key}}
Content-Type: application/json
{
  "recipient_id": "{{recipient_id}}",
  "phrase_id": "{{phrase_id}}",
  "client_message_id": "{{newUuid}}"
}
HTTP 201
[Captures]
message_id: jsonpath "$.id"

GET {{base_url}}/v1/mailbox/messages/{{message_id}}
Authorization: Bearer {{mailbox_recipient_key}}
HTTP 200
[Asserts]
jsonpath "$.id" == "{{message_id}}"
jsonpath "$.read_at" == null

# Fetching the inbox leaves the message unread.
GET {{base_url}}/v1/mailbox/messages?folder=inbox&unread=true
Authorization: Bearer {{mailbox_recipient_key}}
HTTP 200
[Asserts]
jsonpath "$.data[?(@.id == '{{message_id}}')].phrase_text" == "{{phrase_text}}"
jsonpath "$.data[?(@.id == '{{message_id}}')].read_at" == null

# The sender cannot acknowledge display on the recipient's behalf.
PUT {{base_url}}/v1/mailbox/messages/{{message_id}}/read
Authorization: Bearer {{mailbox_sender_key}}
HTTP 404
[Asserts]
jsonpath "$.code" == "not_found"

# The recipient sends this only after the whole phrase has been displayed.
PUT {{base_url}}/v1/mailbox/messages/{{message_id}}/read
Authorization: Bearer {{mailbox_recipient_key}}
HTTP 200
[Captures]
read_at: jsonpath "$.read_at"
[Asserts]
jsonpath "$.id" == "{{message_id}}"
jsonpath "$.read_at" isString

# Retry after a dropped acknowledgment and keep the first receipt.
PUT {{base_url}}/v1/mailbox/messages/{{message_id}}/read
Authorization: Bearer {{mailbox_recipient_key}}
HTTP 200
[Asserts]
jsonpath "$.read_at" == "{{read_at}}"

GET {{base_url}}/v1/mailbox/messages?folder=sent
Authorization: Bearer {{mailbox_sender_key}}
HTTP 200
[Asserts]
jsonpath "$.data[?(@.id == '{{message_id}}')].read_at" == "{{read_at}}"
