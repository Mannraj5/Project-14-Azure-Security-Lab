#!/bin/bash
# Runs inside the VM through "az vm run-command". Proves the managed identity works, and
# that it can do no more than it should. Never prints the token or the secret.
# Parameters: identity client ID, vault name, storage account name
CLIENT_ID="$1"; VAULT="$2"; STORAGE="$3"
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then echo "PASS  $1 ($3)"; pass=$((pass+1)); else echo "FAIL  $1 (expected $2, got $3)"; fail=$((fail+1)); fi; }

token() {
  curl -s -m 10 -H Metadata:true \
    "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=$1&client_id=$CLIENT_ID" |
    python3 -c 'import json,sys; print(json.load(sys.stdin).get("access_token",""))'
}
code() { curl -s -m 15 -o /dev/null -w '%{http_code}' "$@"; }

KV=$(token https%3A%2F%2Fvault.azure.net)
ST=$(token https%3A%2F%2Fstorage.azure.com%2F)
B="https://$STORAGE.blob.core.windows.net"
V="x-ms-version: 2023-11-03"

check "read the secret"             200 "$(code -H "Authorization: Bearer $KV" "https://$VAULT.vault.azure.net/secrets/app-config?api-version=7.4")"
check "write a secret is refused"   403 "$(code -X PUT -H "Authorization: Bearer $KV" -H 'Content-Type: application/json' -d '{"value":"x"}' "https://$VAULT.vault.azure.net/secrets/should-fail?api-version=7.4")"
check "write a report blob"         201 "$(code -X PUT -H "Authorization: Bearer $ST" -H "$V" -H 'x-ms-blob-type: BlockBlob' -d "checked $(date -u +%FT%TZ)" "$B/reports/identity-check.txt")"
check "list containers is refused"  403 "$(code -H "Authorization: Bearer $ST" -H "$V" "$B/?comp=list")"
# No version header on purpose: newer versions always answer 401, only the old answer (409)
# proves that public access is switched off for the whole account.
check "public access is off"        409 "$(code "$B/reports/identity-check.txt")"
check "internet is unreachable"     000 "$(code https://example.com)"
echo "$pass passed, $fail failed"
