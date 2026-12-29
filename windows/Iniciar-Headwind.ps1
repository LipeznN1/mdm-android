# Nardini MDM - inicia o Headwind MDM (Ubuntu no WSL) e abre o painel no navegador.
param([switch]$SemNavegador, [switch]$Silencioso)

$ErrorActionPreference = 'Continue'
$distro = 'Ubuntu'
$painel = 'http://localhost:8080/painel/'
# Health check on IPv4: "localhost" resolves to ::1 first in .NET and that path to WSL times out
$teste = 'http://127.0.0.1:8080/painel/'
try { $Host.UI.RawUI.WindowTitle = 'Headwind MDM' } catch {}

function Diga($texto, $cor = 'Gray') { if (-not $Silencioso) { Write-Host $texto -ForegroundColor $cor } }

function Respondendo {
    # Direct request without the Windows proxy: Invoke-WebRequest sends even localhost through the
    # corporate proxy and times out.
    try {
        $req = [System.Net.HttpWebRequest]::Create($teste)
        $req.Proxy = $null; $req.Timeout = 3000
        $resp = $req.GetResponse(); $code = [int]$resp.StatusCode; $resp.Close()
        return $code -eq 200
    } catch { return $false }
}

Diga ''
Diga '  Headwind MDM - Nardini' 'Cyan'
Diga '  ----------------------' 'DarkCyan'

if (Respondendo) {
    Diga '  O Headwind ja esta rodando.' 'Green'
} else {
    Diga '  Ligando o Ubuntu e os servicos (banco de dados e Tomcat)...'
    # Starting the distro also starts systemd, which brings up PostgreSQL and Tomcat;
    # the explicit start covers the case where the distro was already up but the services were stopped.
    & wsl.exe -d $distro -u root -- systemctl start postgresql tomcat9 2>$null | Out-Null
    $ok = $false
    for ($i = 0; $i -lt 90; $i++) {
        if (Respondendo) { $ok = $true; break }
        if (-not $Silencioso) { Write-Host '.' -NoNewline -ForegroundColor DarkGray }
        Start-Sleep -Seconds 2
    }
    Diga ''
    if (-not $ok) {
        Diga '  O Headwind nao respondeu em 3 minutos.' 'Red'
        Diga '  Veja o log com:  wsl -d Ubuntu -u root -- journalctl -u tomcat9 -n 50' 'Yellow'
        if (-not $Silencioso) { Read-Host '  Aperte Enter para fechar' | Out-Null }
        exit 1
    }
    Diga '  Headwind rodando.' 'Green'
}

# Address the phones use (base.url of the server)
$xml = (& wsl.exe -d $distro -u root -- cat /var/lib/tomcat9/conf/Catalina/localhost/ROOT.xml 2>$null | Out-String)
$m = [regex]::Match($xml, 'name="base\.url"\s+value="([^"]+)"')
if ($m.Success) { Diga "  Endereco para os celulares: $($m.Groups[1].Value)" 'White' }
Diga "  Painel: $painel" 'White'

if (-not $SemNavegador) { Start-Process $painel }
if (-not $Silencioso) { Start-Sleep -Seconds 4 }
exit 0
