<#
Sets off all five detections in my own lab. Every change is harmless and undone straight away:
  guardrail-changed        exempts one resource group from one tag rule, then removes the exemption
  privileged-role-granted  gives Contributor on one network group to me (already Owner), then removes it
  logging-tampered         adds a spare log export and deletes it; the real exports are not touched
  vm-run-command           runs a script inside the VM
  vault-access-denied      that script asks the vault for something the VM may not do, five times
Usage: .\tests\lab\trigger-detections.ps1 -SubscriptionId <id> [-Only logging-tampered]
#>
param(
    [Parameter(Mandatory)][string]$SubscriptionId,
    [string]$ExpectedName = 'Azure for Students',
    [string]$TerraformPath = 'terraform',
    [ValidateSet('guardrail-changed', 'privileged-role-granted', 'logging-tampered', 'vm-run-command')]
    [string]$Only
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$sub  = @('--subscription', $SubscriptionId)
$repo = (Resolve-Path "$PSScriptRoot/../..").Path

$name = az account show @sub --query name -o tsv
if ($name -ne $ExpectedName) { throw "Refusing to run: subscription is '$name', not '$ExpectedName'." }
$o = & $TerraformPath "-chdir=$repo/envs/lab" output -json | ConvertFrom-Json
if (-not $o.resource_group) { throw 'No lab outputs found. Is the lab deployed?' }

$rg      = $o.resource_group.value
$rgId    = "/subscriptions/$SubscriptionId/resourceGroups/$rg"
$nsg     = "$rgId/providers/Microsoft.Network/networkSecurityGroups/p14-lab-workload-nsg"
$storage = "$rgId/providers/Microsoft.Storage/storageAccounts/$($o.storage_account_name.value)/queueServices/default" # unused service, no export of its own
$results = @()

function Invoke-Step([string]$Rule, [string[]]$Do, [string[]]$Undo) {
    if ($Only -and $Only -ne $Rule) { return }
    $out = (az @Do @sub -o none 2>&1 | Out-String)
    $done = $LASTEXITCODE -eq 0
    if (-not $done) { Write-Warning "$Rule`: $out" }
    $undone = $true
    if ($done) {
        Start-Sleep 5
        $out = (az @Undo 2>&1 | Out-String)
        $undone = $LASTEXITCODE -eq 0
        if (-not $undone) { Write-Warning "$Rule was NOT undone, do it by hand: $out" }
    }
    $script:results += [pscustomobject]@{ Rule = $Rule; TimeUtc = [DateTime]::UtcNow.ToString('HH:mm:ss'); Triggered = $done; Undone = $undone }
}

$expires = [DateTime]::UtcNow.AddHours(1).ToString('yyyy-MM-ddTHH:mm:ssZ')
Invoke-Step 'guardrail-changed' `
    @('policy', 'exemption', 'create', '-n', 'p14-detection-test', '--scope', $rgId, '--exemption-category', 'Waiver', '--expires-on', $expires,
      '--policy-assignment', "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/policyAssignments/p14-guardrails",
      '--policy-definition-reference-ids', 'tag-owner-groups') `
    (@('policy', 'exemption', 'delete', '-n', 'p14-detection-test', '--scope', $rgId) + $sub)

$me = az ad signed-in-user show --query id -o tsv
Invoke-Step 'privileged-role-granted' `
    @('role', 'assignment', 'create', '--role', 'Contributor', '--assignee-object-id', $me, '--assignee-principal-type', 'User', '--scope', $nsg) `
    (@('role', 'assignment', 'delete', '--role', 'Contributor', '--assignee', $me, '--scope', $nsg) + $sub)

$settings = "https://management.azure.com$storage/providers/Microsoft.Insights/diagnosticSettings/p14-detection-test?api-version=2021-05-01-preview"
$body = New-TemporaryFile
@{ properties = @{
        workspaceId = "$rgId/providers/Microsoft.OperationalInsights/workspaces/$($o.log_analytics_workspace.value)"
        logs        = @(@{ category = 'StorageDelete'; enabled = $true })
    } } | ConvertTo-Json -Depth 5 | Set-Content $body
Invoke-Step 'logging-tampered' `
    @('rest', '--method', 'put', '--url', $settings, '--body', "@$body") `
    (@('rest', '--method', 'delete', '--url', $settings) + $sub)
Remove-Item $body

if (-not $Only -or $Only -eq 'vm-run-command') {
    $out = (az vm run-command invoke -g $rg -n $o.vm_name.value @sub --command-id RunShellScript --scripts "@$PSScriptRoot/vault-denied.sh" `
            --parameters $o.vm_identity_client_id.value $o.key_vault_name.value --query 'value[0].message' -o tsv 2>&1 | Out-String)
    $ran = $LASTEXITCODE -eq 0
    $denied = ([regex]::Matches($out, 'attempt \d: 403')).Count
    if ($denied -lt 5) { Write-Warning $out }
    $now = [DateTime]::UtcNow.ToString('HH:mm:ss')
    $results += [pscustomobject]@{ Rule = 'vm-run-command'; TimeUtc = $now; Triggered = $ran; Undone = 'nothing to undo' }
    $results += [pscustomobject]@{ Rule = 'vault-access-denied'; TimeUtc = $now; Triggered = ($denied -ge 3); Undone = 'nothing to undo' }
}

$results | Format-Table -AutoSize
'Logs can take 30 minutes to arrive. Then look at Monitor > Alerts.'
if ($results | Where-Object { $_.Triggered -ne $true -or $_.Undone -eq $false }) { exit 1 }
