# Nardini MDM - starts Headwind MDM (Ubuntu on WSL) and opens the panel in the browser.
param([switch]$NoBrowser, [switch]$Silent)

$ErrorActionPreference = 'Continue'
$distro = 'Ubuntu'
$panel = 'http://localhost:8080/painel/'
# Health check on IPv4: "localhost" resolves to ::1 first in .NET and that path to WSL times out
$check = 'http://127.0.0.1:8080/painel/'
try { $Host.UI.RawUI.WindowTitle = 'Headwind MDM' } catch {}

function Say($text, $color = 'Gray') { if (-not $Silent) { Write-Host $text -ForegroundColor $color } }

function Test-Responding {
    # Direct request without the Windows proxy: Invoke-WebRequest sends even localhost through the
    # corporate proxy and times out.
    try {
        $req = [System.Net.HttpWebRequest]::Create($check)
        $req.Proxy = $null; $req.Timeout = 3000
        $resp = $req.GetResponse(); $code = [int]$resp.StatusCode; $resp.Close()
        return $code -eq 200
    } catch { return $false }
}

Say ''
Say '  Headwind MDM - Nardini' 'Cyan'
Say '  ----------------------' 'DarkCyan'

if (Test-Responding) {
    Say '  Headwind is already running.' 'Green'
} else {
    Say '  Starting Ubuntu and the services (database and Tomcat)...'
    # Starting the distro also starts systemd, which brings up PostgreSQL and Tomcat;
    # the explicit start covers the case where the distro was already up but the services were stopped.
    & wsl.exe -d $distro -u root -- systemctl start postgresql tomcat9 2>$null | Out-Null
    $ok = $false
    for ($i = 0; $i -lt 90; $i++) {
        if (Test-Responding) { $ok = $true; break }
        if (-not $Silent) { Write-Host '.' -NoNewline -ForegroundColor DarkGray }
        Start-Sleep -Seconds 2
    }
    Say ''
    if (-not $ok) {
        Say '  Headwind did not respond within 3 minutes.' 'Red'
        Say '  Check the log with:  wsl -d Ubuntu -u root -- journalctl -u tomcat9 -n 50' 'Yellow'
        if (-not $Silent) { Read-Host '  Press Enter to close' | Out-Null }
        exit 1
    }
    Say '  Headwind is running.' 'Green'
}

# Address the phones use (base.url of the server)
$xml = (& wsl.exe -d $distro -u root -- cat /var/lib/tomcat9/conf/Catalina/localhost/ROOT.xml 2>$null | Out-String)
$m = [regex]::Match($xml, 'name="base\.url"\s+value="([^"]+)"')
if ($m.Success) { Say "  Address for the phones: $($m.Groups[1].Value)" 'White' }
Say "  Panel: $panel" 'White'

if (-not $NoBrowser) { Start-Process $panel }
if (-not $Silent) { Start-Sleep -Seconds 4 }
exit 0
