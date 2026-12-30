# Connects this machine to Jenkins, and connects again if the link is lost.
Start-Transcript C:\jenkins\agent.log
$java = (Get-ChildItem 'C:\Program Files\Zulu\*\bin\java.exe')[0].FullName

while ($true) {
    try {
        # Read from the CD each time, because agent.sh may have made a new one.
        $cd = (Get-PSDrive -PSProvider FileSystem |
            Where-Object { Test-Path "$($_.Root)agent-secret.txt" })[0].Root
        $url = (Get-Content "${cd}agent-url.txt").Trim()

        # Always the same version as the controller
        Invoke-WebRequest "$url/jnlpJars/agent.jar" -OutFile C:\jenkins\agent.jar -UseBasicParsing
        & $java -jar C:\jenkins\agent.jar -url $url -name windows-agent -secret "@${cd}agent-secret.txt" -webSocket -workDir C:\jenkins
    } catch {
        Write-Output "Not connected: $_"
    }
    Start-Sleep 15
}
