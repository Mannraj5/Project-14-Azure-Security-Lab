<#
Tries five things the guardrails must refuse, and one that must work, against real Azure.
Everything happens in a temporary resource group that is deleted at the end.
Usage: .\tests\lab\test-guardrails.ps1 -SubscriptionId <id>
#>
param(
    [Parameter(Mandatory)][string]$SubscriptionId,
    [string]$ExpectedName = 'Azure for Students'
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$name = az account show --subscription $SubscriptionId --query name -o tsv
if ($name -ne $ExpectedName) { throw "Refusing to run: subscription is '$name', not '$ExpectedName'." }

$rg   = 'p14-policytest-rg'
$rand = -join ((97..122) | Get-Random -Count 8 | ForEach-Object { [char]$_ })
$sub  = @('--subscription', $SubscriptionId)
$tags = @('--tags', 'Owner=manraj', 'Project=p14-policytest')
$sa   = @('storage', 'account', 'create', '-g', $rg, '--sku', 'Standard_LRS')
$safe = @('--allow-blob-public-access', 'false', '--https-only', 'true')

if ((az group exists -n $rg @sub) -eq 'true') { throw "$rg already exists. Look at it before running this again." }
az group create -n $rg -l australiaeast @tags @sub -o none
if ($LASTEXITCODE) { throw 'Could not create the test resource group.' }

$cases = @(
    @{ Test = 'Storage account in East Asia';      Expect = 'Denied';  Args = $sa + @('-n', "p14a$rand", '-l', 'eastasia') + $safe + $tags }
    @{ Test = 'Storage account without tags';      Expect = 'Denied';  Args = $sa + @('-n', "p14b$rand", '-l', 'australiaeast') + $safe }
    @{ Test = 'Storage account with public blobs'; Expect = 'Denied';  Args = $sa + @('-n', "p14c$rand", '-l', 'australiaeast', '--allow-blob-public-access', 'true', '--https-only', 'true') + $tags }
    @{ Test = 'Storage account allowing HTTP';     Expect = 'Denied';  Args = $sa + @('-n', "p14d$rand", '-l', 'australiaeast', '--allow-blob-public-access', 'false', '--https-only', 'false') + $tags }
    @{ Test = 'Public IP address';                 Expect = 'Denied';  Args = @('network', 'public-ip', 'create', '-g', $rg, '-n', 'p14-test-pip', '-l', 'australiaeast', '--sku', 'Standard') + $tags }
    @{ Test = 'Compliant storage account';         Expect = 'Allowed'; Args = $sa + @('-n', "p14e$rand", '-l', 'australiaeast') + $safe + $tags }
)

try {
    $results = foreach ($c in $cases) {
        $cmd = $c.Args
        $out = (az @cmd @sub -o none 2>&1 | Out-String)
        $got = if ($LASTEXITCODE -eq 0) { 'Allowed' } elseif ($out -match 'RequestDisallowedByPolicy') { 'Denied' } else { 'Error' }
        # Our own policy must be the one that refused, not another one on the subscription.
        # Some az commands print the policy name, others only the assignment's message.
        $ours = ($got -ne 'Denied') -or ($out -match 'p14-guardrails|Blocked by the P14 landing zone guardrails')
        if (-not $ours) { Write-Warning "$($c.Test): refused by another policy: $out" }
        if ($got -eq 'Error') { Write-Warning "$($c.Test): $out" }
        [pscustomobject]@{ Test = $c.Test; Expected = $c.Expect; Got = $got; Pass = ($got -eq $c.Expect -and $ours) }
    }
}
finally {
    az group delete -n $rg @sub --yes --no-wait
}
$results | Format-Table -AutoSize
$failed = @($results | Where-Object { -not $_.Pass }).Count
"$($results.Count - $failed) passed, $failed failed"
if ($failed) { exit 1 }
