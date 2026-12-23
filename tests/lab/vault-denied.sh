#!/bin/bash
# Runs inside the VM through "az vm run-command". Tries to write a secret five times with an
# identity that may only read, to set off the vault-access-denied rule.
# Parameters: identity client ID, vault name
T=$(curl -s -m 10 -H Metadata:true \
  "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https%3A%2F%2Fvault.azure.net&client_id=$1" |
  python3 -c 'import json,sys; print(json.load(sys.stdin).get("access_token",""))')
for i in 1 2 3 4 5; do
  curl -s -m 15 -o /dev/null -w "attempt $i: %{http_code}\n" -X PUT -H "Authorization: Bearer $T" \
    -H 'Content-Type: application/json' -d '{"value":"x"}' "https://$2.vault.azure.net/secrets/should-fail?api-version=7.4"
done
