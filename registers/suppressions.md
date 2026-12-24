# Accepted scanner findings

Every skip is written next to the resource it applies to and explained here.
**Cost** means I would do it in production.

| ID | Finding | Checks | Why it is accepted | Type |
|---|---|---|---|---|
| S-01 | Storage is not geo-replicated | CKV_AZURE_206, AZU-0058 | The lab can be rebuilt from this repo. State files are versioned | Cost |
| S-02 | No customer-managed encryption key | CKV2_AZURE_1, AZU-0060 | Data is already encrypted twice with Microsoft-managed keys | Cost |
| S-03 | No private endpoints | CKV2_AZURE_32, CKV2_AZURE_33 | Billed by the hour. The lab uses service endpoints and firewalls instead | Cost |
| S-04 | No queue logging | CKV_AZURE_33 | The queue service isn't used | Not relevant |
| S-05 | State account reachable from any network | CKV_AZURE_59, AZU-0012 | GitHub's hosted runners have no fixed address. Account keys are off, so an Entra sign-in with a role is always needed | Trade-off |
| S-06 | State access isn't logged | CKV2_AZURE_21, AZU-0057 | The log workspace belongs to the lab and is deleted after each session | Trade-off |
| S-07 | Data account keeps its public endpoint | CKV_AZURE_59 | Service endpoints use that endpoint. When hardened, its firewall allows one subnet only | Trade-off |
| S-08 | Trusted Microsoft services can't bypass the firewall | CKV_AZURE_36, AZU-0010 | The check is about availability. Nothing here needs the bypass, so leaving it out is stricter | Stricter |
| S-09 | Account keys look enabled, SAS expiry looks missing | CKV2_AZURE_40, CKV2_AZURE_41 | The setting depends on `hardened`. A Terraform test proves keys are off by default, and SAS tokens are limited to one hour | False positive |
| S-10 | Blob logging looks missing | CKV2_AZURE_21, AZU-0057 | It is on, through a diagnostic setting the checks don't look at. A Terraform test covers it | False positive |
| S-11 | Network card has no security group | AZU-0068 | The group is attached to the subnet, which covers every card in it | False positive |
| S-12 | VM extensions are allowed | CKV_AZURE_50 | Run Command and platform patching need them, and there is no other way into the VM | Trade-off |
| S-13 | Security contact email looks missing | CKV_AZURE_131 | It comes from `alert_email`, a private variable the scanner sees as empty | False positive |
| S-14 | Security contact has no phone number | CKV_AZURE_20 | Email is enough for a lab, and a personal number doesn't belong in the state file | Trade-off |
