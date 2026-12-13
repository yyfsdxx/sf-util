# 件数測定用の Apex スクリプトを「REMAINING=0」が出るまで繰り返し実行する
#   .\scripts\juj-csv\tools\vol_loop.ps1 -Org <alias> -File scripts\juj-csv\apex\vol\juj_csv_vol_setup.apex
param([Parameter(Mandatory)][string]$Org, [Parameter(Mandatory)][string]$File, [int]$Max = 100)
for ($i = 1; $i -le $Max; $i++) {
    $out = (sf apex run --file $File --target-org $Org 2>&1 | Out-String)
    $line = ($out -split "`n" | Where-Object { $_ -match 'REMAINING=' } | Select-Object -Last 1)
    if ($line) { Write-Host "[$i] $line" } else { Write-Host "[$i] $out" }
    if ($out -notmatch 'REMAINING=') { Write-Host 'エラーのため中断'; exit 1 }
    if ($out -match 'REMAINING=0') { Write-Host '完了'; exit 0 }
}
Write-Host "上限 $Max 回に達しました"; exit 1
