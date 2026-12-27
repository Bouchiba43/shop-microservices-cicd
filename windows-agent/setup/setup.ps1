# Runs once, at the end of the Windows installation.
$ErrorActionPreference = 'Stop'
Start-Transcript C:\setup.log
$cd = Split-Path $PSCommandPath

function Install-Msi($file) {
    $p = Start-Process msiexec -ArgumentList '/i', "`"$cd\$file`"", '/qn', '/norestart' -Wait -PassThru
    if ($p.ExitCode -notin 0, 3010) { throw "$file failed: $($p.ExitCode)" }
}

# Never sleep, and let `make windows-agent-stop` switch the machine off.
powercfg /hibernate off
powercfg /change standby-timeout-ac 0
powercfg /change monitor-timeout-ac 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION 3
powercfg /setactive SCHEME_CURRENT

# No update in the middle of a build. The machine is rebuilt instead.
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
New-Item $wu -Force | Out-Null
Set-ItemProperty $wu NoAutoUpdate 1

Install-Msi java.msi
Install-Msi node.msi

New-Item C:\jenkins -ItemType Directory -Force | Out-Null
Copy-Item "$cd\agent.ps1" C:\jenkins\

# Start the agent with Windows, before anybody logs in.
Register-ScheduledTask -TaskName 'Jenkins agent' -User SYSTEM -RunLevel Highest `
    -Action (New-ScheduledTaskAction -Execute powershell.exe -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\jenkins\agent.ps1') `
    -Trigger (New-ScheduledTaskTrigger -AtStartup) `
    -Settings (New-ScheduledTaskSettingsSet -ExecutionTimeLimit 0) | Out-Null

Stop-Transcript
Restart-Computer -Force
