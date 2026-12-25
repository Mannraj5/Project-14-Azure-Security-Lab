# Lab guide

Commands are PowerShell. Run them from the repo root.

## Rules for every session

- My login can see more than one subscription. Every command names the lab subscription,
  and Terraform stops if the ID doesn't belong to "Azure for Students".
- `terraform destroy` at the end, then check the cost the next day.

## 1. Before anything is deployed

1. Budget alert on the subscription (A$30 a month, emails at 50% and 100%).
2. Check the allowed regions: Policy > Assignments > "Allowed resource deployment regions".
3. Azure CLI, Terraform 1.17+, then `az login`.
4. Look up your values:

   ```powershell
   az account show --subscription "Azure for Students" --query id -o tsv
   az ad signed-in-user show --query id -o tsv
   gh api repos/<owner>/<repo> --jq .id
   ```

## 2. Bootstrap (once)

```powershell
Copy-Item bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars   # fill in
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan "-out=bootstrap.tfplan"
terraform -chdir=bootstrap apply "bootstrap.tfplan"
```

Expected: the plan imports the existing budget and adds the rest. Encryption at host can
take 15 minutes to register. Then set the GitHub secrets `AZURE_CLIENT_ID`,
`AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `ADMIN_OBJECT_ID`, `ALERT_EMAIL`,
`TF_STATE_ACCOUNT` and the variable `AZURE_READY=true`.

Do the `init` of step 3 once from the PC before the first pipeline run with Azure. It creates
the empty state file. GitHub's identity can't, because it may only read.

## 3. Deploy the "before" picture

```powershell
Copy-Item envs/lab/terraform.tfvars.example envs/lab/terraform.tfvars   # fill in
Copy-Item envs/lab/backend.hcl.example envs/lab/backend.hcl             # fill in
terraform -chdir=envs/lab init "-backend-config=backend.hcl"
terraform -chdir=envs/lab apply -var hardened=false
```

If you set `alert_email`, Azure sends a code to that address. Confirm it within 30 minutes or no alert
email is ever sent. Too late: Monitor > Alerts > Action groups > open the group > Resend.

Put the demo secret in the vault while its firewall is still open. It is made up, and it
never goes through Terraform, so it isn't in the state:

```powershell
az keyvault secret set --vault-name <vault> --name app-config --value (New-Guid) -o none
```

## 4. Test the guardrails

New policy assignments can take up to 30 minutes to work.

```powershell
.\tests\lab\test-guardrails.ps1 -SubscriptionId <id>
```

Expected: `6 passed, 0 failed`.

## 5. Defender for Cloud, before

Open Defender for Cloud in the Azure portal. Stay on the free plan. The first score can take
up to a day. Record the score and the open recommendations.

## 6. Harden

Take the Defender 'before' score first, it can't be measured afterwards. Defender only starts after you open
Microsoft Defender for Cloud in the Azure portal once. My first score came about 35 minutes later.

```powershell
az vm deallocate -g p14-lab-rg -n p14-lab-vm --subscription <id>   # needed for encryption at host
terraform -chdir=envs/lab apply
az vm start -g p14-lab-rg -n p14-lab-vm --subscription <id>        # does nothing if it is already running
```

## 7. Prove the managed identity works

```powershell
$o = terraform -chdir=envs/lab output -json | ConvertFrom-Json
az vm run-command invoke --subscription <id> -g $o.resource_group.value -n $o.vm_name.value `
  --command-id RunShellScript --scripts "@tests/lab/check-identity.sh" `
  --parameters $o.vm_identity_client_id.value $o.key_vault_name.value $o.storage_account_name.value `
  --query "value[0].message" -o tsv
```

Expected: `6 passed, 0 failed`. This also triggers the `vm-run-command` detection.

## 8. Trigger the other detections

```powershell
.\tests\lab\trigger-detections.ps1 -SubscriptionId <id>
```

It makes one harmless change per rule and undoes it. Logs can take 30 minutes to arrive, then look
at Monitor > Alerts.

A new log export can need up to 90 minutes before its first log arrives. Mine did for Key Vault: the
requests I made in the first hour never showed up, so I had to trigger that rule again. Check that the
table has rows first (`AZKVAuditLogs | count`).

## 9. Defender for Cloud, after

Same page, same score as step 5. Azure has two different secure scores (the classic one in
the Azure portal and a risk-based one in the Defender portal); mixing them proves nothing.

Give it time. Mine changed about 14 hours after hardening, and single findings turned healthy before the
total did. Wait for the total before taking the screenshot.

## 10. Teardown

```powershell
terraform -chdir=envs/lab destroy
az group list --subscription <id> --query "[].name" -o tsv
```

Only `p14-bootstrap-rg` (and possibly `NetworkWatcherRG`) should be left.
