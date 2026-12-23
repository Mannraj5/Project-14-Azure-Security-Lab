# Threat model: the lab and its pipeline

A short STRIDE pass over what I run, not over Azure itself.

| Threat | How it could happen | What stops it | What is left |
|---|---|---|---|
| **Spoofing** | Another repo pretends to be this one to sign in to Azure | Exact OIDC subjects with GitHub's numeric owner and repo IDs, no wildcards | Someone who takes over my GitHub account gets read access |
| **Tampering** | A pull request changes the Terraform to something unsafe | Scans and tests on every PR; CI can't apply; guardrails refuse it in Azure | I can still approve my own mistake |
| **Repudiation** | A change is made and nobody can say by whom | Activity log goes to Log Analytics; storage and vault use Entra sign-in, not shared keys | An Owner can delete the log export (there is a detection for that) |
| **Information disclosure** | IDs or secrets end up in this public repo | No secrets in Terraform; gitleaks before commit and in CI; IDs kept in ignored files | Screenshots are checked by hand |
| **Information disclosure** | The state file is read | Entra-only access, public blobs off, versioning on | The account is reachable from the internet, because GitHub's runners have no fixed address |
| **Denial of service** | Something runs up a bill | Budget alerts, daily cap on logs, destroy after each session | A budget warns, it doesn't stop anything |
| **Elevation of privilege** | The VM is taken over and its identity misused | It can read secrets in one vault and write to one container, and it can't reach the internet | It can still read that one secret |
| **Elevation of privilege** | Terraform runs against the wrong subscription | Subscription ID set explicitly and its name checked before anything is created | None known |
