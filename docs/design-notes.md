# Design notes

## 1. The lab lives in a directory I don't control

My student subscription belongs to the university's Entra directory. I tried to move it to
my own lab directory; the university blocks subscription transfers, so it stays. What
follows from that:

- Everything is created inside my own subscription. Nothing is changed in the directory or
  at management group level.
- GitHub signs in as a **user-assigned managed identity**, not an app registration, because
  an app registration would be an object in the university's directory.
- My login can also see a subscription that isn't mine, and the command line picked that
  one as the default. So both Terraform configs check the subscription's **name** and stop
  if it is wrong, and the test script does the same.

## 2. Terraform rather than Bicep

Bicep is Azure's own language and has no state file to protect. I chose Terraform so the
pipeline, tests and scanners from my AWS project could be reused.

## 3. A network with no way out

The VM has no public IP, inbound is denied, and Azure's default outbound access is off.
It reaches Key Vault and Storage through service endpoints, which are free. Private
endpoints are stronger (the service gets a private address) but are billed by the hour.
In production I would use them.

## 4. No login on the VM

Azure requires an SSH key for a Linux VM. I created a pair and deleted the private half,
so the key in the repo opens nothing. Admin work goes through Run Command, which needs an
Azure role, is written to the activity log and has its own detection.

## 5. One switch for before and after

`hardened = false` deploys the same workload without the hardening, to get an honest
starting score in Defender for Cloud. The default is `true`, and the scanners check that.
The guardrails apply either way, so even the "before" version can't have public blobs.

## 6. No working secret in the Terraform state

Terraform stores everything it creates in its state. The demo secret is written with the
Azure CLI instead, so it exists only in the vault.

Azure still creates keys for the storage accounts and the log workspace, and Terraform saves them in
its state. I found them there when I searched the state after deploying. Key sign-in is switched off on
all three, so a leaked state file gives nobody access.

## 7. Why the secure score stops at 62%

Hardening took the score from 7.4 to 14.2 out of 23. Nine findings were fixed and 14 are still open:

| Open findings | Why |
|---|---|
| 5 paid Defender plans | They cost money. The lab stays on the free tier |
| 3 private links | Billed by the hour. Service endpoints and firewalls are used instead (section 3) |
| 3 VM checks that need an agent inside the VM | See below |
| 1 network rule on the Terraform state account | GitHub's hosted runners have no fixed address to allow |
| 1 VM backup | The VM holds no data and Terraform can rebuild it |
| 1 second subscription owner | It is a personal student subscription |

Two areas still score 0 even though they improved, because one open check holds back the points for
that resource. Encryption at rest is the clearest case. Encryption at host is on and Defender marks that
check as healthy, but a second check reads the same setting from inside the VM. That needs the Guest
Configuration extension, a second identity on the VM and a connection to one more Azure service. I left it
out to keep the VM closed, not because the disks are unencrypted.

## What I would change in production

- Guardrails at management group level, so nobody with Owner on one subscription can
  remove them. Here I am the Owner, so the best I can do is detect it.
- Private endpoints, and a self-hosted runner so the state account can be private too.
- A separate identity for applying, used only from an approved GitHub environment.
