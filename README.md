# Project 14: Azure Security Lab

[![iac](https://github.com/Mannraj5/Project-14-Azure-Security-Lab/actions/workflows/iac.yml/badge.svg)](https://github.com/Mannraj5/Project-14-Azure-Security-Lab/actions/workflows/iac.yml)

**Video walkthrough (8 min):** [youtu.be/5qnUsNyJYIQ](https://youtu.be/5qnUsNyJYIQ)

[![Video walkthrough: Azure Security Lab](https://img.youtube.com/vi/5qnUsNyJYIQ/hqdefault.jpg)](https://youtu.be/5qnUsNyJYIQ)

A small Azure environment built as code and locked down with Azure's own controls: policies
that refuse unsafe resources, a VM that reads secrets without holding any password, logs
with KQL detections on top, and a GitHub pipeline that signs in to Azure without a secret.

It is the Azure half of the same story as my AWS Terraform lab
([Project 10](https://github.com/Mannraj5/Project-10-Terraform-IaC-Security)): same pipeline,
same checks, different cloud.

> **Status: finished.** Every result below was measured in Azure. The lab was deleted on
> 25 December 2026 and can be rebuilt from this repo. Slides:
> [`azure-security-lab.pptx`](docs/presentation/azure-security-lab.pptx).

## What it builds

```mermaid
flowchart LR
    GH[GitHub Actions] -->|OIDC, read-only| SUB
    PC[My PC] -->|terraform apply| SUB
    subgraph SUB[Azure subscription, Australia East]
        POL[Azure Policy guardrails<br/>region, tags, no public storage,<br/>HTTPS only, no public IPs]
        subgraph VNET[Private network, no internet in or out]
            VM[Linux VM<br/>no public IP, no usable login]
        end
        VM -->|managed identity| KV[Key Vault]
        VM -->|managed identity| ST[Storage]
        KV -->|audit log| LAW[Log Analytics]
        ACT[Activity log] --> LAW
        LAW --> KQL[5 KQL alert rules]
    end
```

## Results

| What | Result |
|---|---|
| Guardrails tested against real Azure | 5 bad requests refused, 1 good one allowed ([test](tests/lab/test-guardrails.ps1), [evidence](evidence/04-guardrail-tests.png)) |
| Defender for Cloud secure score, before → after | 32% ([evidence](evidence/05-defender-before.png)) → 62% ([evidence](evidence/07-defender-after.png)); 9 of 23 findings fixed ([what is left and why](docs/design-notes.md#7-why-the-secure-score-stops-at-62)) |
| KQL detections written / tested on made-up events / fired in the lab | 5 / 5 (14 test cases on a real Kusto engine, in CI) / 5 ([evidence](evidence/03-alerts-fired.png)) |
| Policy compliance of the deployed lab | 19 of 19 resources, 9 of 9 rules ([evidence](evidence/02-policy-compliance.png)) |
| Managed identity on the hardened lab: does its job, nothing more | 6 of 6 checks ([test](tests/lab/check-identity.sh), [evidence](evidence/06-identity-check.png)) |
| GitHub Actions signs in to Azure without a stored secret | Yes, read-only: the pipeline plans the whole lab |
| Working secrets or keys in code, state or CI | None. The private state file holds keys Azure generates, and all of them are switched off ([why](docs/design-notes.md#6-no-working-secret-in-the-terraform-state)) |
| Teardown | 33 of 33 items deleted ([evidence](evidence/08-teardown.txt)) |
| Credit spent | A$0.50 in total, final bill checked on 29 December |

## Detections

| Rule | What it catches | ATT&CK |
|---|---|---|
| [guardrail-changed](detections/guardrail-changed.kql) | A policy guardrail removed, changed or exempted | T1685 |
| [privileged-role-granted](detections/privileged-role-granted.kql) | Owner-level role assigned | T1098.003 |
| [logging-tampered](detections/logging-tampered.kql) | Log collection deleted | T1685.002 |
| [vm-run-command](detections/vm-run-command.kql) | Command run inside a VM from the control plane | T1651 |
| [vault-access-denied](detections/vault-access-denied.kql) | Repeated refusals from Key Vault | T1555.006 |

## Repo map

| Path | What it is |
|---|---|
| [`bootstrap/`](bootstrap) | Run once: Terraform state, the GitHub identity, budget |
| [`envs/lab/`](envs/lab) | The lab itself; destroyed after each session |
| [`modules/`](modules) | Guardrails, network, workload, detections, each with its own tests |
| [`detections/`](detections) | KQL rules and what each one is for |
| [`docs/lab-guide.md`](docs/lab-guide.md) | Step by step, from sign-in to teardown |
| [`docs/design-notes.md`](docs/design-notes.md) | Decisions and what I would change in production |
| [`docs/aws-vs-azure.md`](docs/aws-vs-azure.md) | The same control in both clouds |
| [`docs/threat-model.md`](docs/threat-model.md) | STRIDE table for the project itself |
| [`registers/suppressions.md`](registers/suppressions.md) | Every scanner finding I accepted, with the reason |
