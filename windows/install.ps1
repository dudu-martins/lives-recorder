# install.ps1 - instalador do lives para Windows (PowerShell, sem WSL)
# Uso: powershell -ExecutionPolicy Bypass -File install.ps1 [-NoDeps]

param([switch]$NoDeps)

$RepoRaw      = 'https://raw.githubusercontent.com/dudu-martins/lives-recorder/main'
$StripchatUrl = 'https://raw.githubusercontent.com/nbtu/Streamlink-Stripchat-Plugin/main/stripchat.py'
$ScriptDir    = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }

try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

function Say([string]$Text) { Write-Host $Text }
function Fail([string]$Text) { Write-Host "ERRO: $Text" -ForegroundColor Red }

function Ask([string]$Question, [string]$Default) {
    $answer = Read-Host "$Question`n  [ENTER = padrao: $Default]"
    if ([string]::IsNullOrWhiteSpace($answer)) { $answer = $Default }
    return [Environment]::ExpandEnvironmentVariables($answer.Trim().Trim('"'))
}

function AskYN([string]$Question) {
    $answer = Read-Host "$Question [S/n]"
    return -not ($answer -match '^[nN]')
}

function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Install-Tool([string]$Command, [string]$WingetId) {
    if (Get-Command $Command -ErrorAction SilentlyContinue) {
        Say "$Command ja esta instalado."
        return
    }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Fail "winget nao encontrado. Instale o $Command manualmente (pacote $WingetId) e rode este instalador de novo."
        return
    }
    Say "Instalando $Command com o winget..."
    & winget install -e --id $WingetId --accept-package-agreements --accept-source-agreements
    Update-SessionPath
    if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
        Say "Aviso: o $Command foi instalado, mas ainda nao aparece no PATH. Abra um novo terminal depois do instalador."
    }
}

# Copia o arquivo do clone local (se existir) ou baixa do repositorio
function Get-RepoFile([string]$Rel, [string]$Dest) {
    $local = Join-Path (Split-Path $ScriptDir -Parent) $Rel
    if (Test-Path -LiteralPath $local -PathType Leaf) {
        Copy-Item -LiteralPath $local -Destination $Dest -Force
        return $true
    }
    try {
        Invoke-WebRequest -Uri "$RepoRaw/$Rel" -OutFile $Dest -UseBasicParsing -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Test-StripchatFile([string]$Path) {
    return ((Test-Path -LiteralPath $Path -PathType Leaf) -and (Select-String -LiteralPath $Path -Pattern 'class Stripchat' -Quiet))
}

# Stripchat: 1) repositorio do autor; 2) copia local (clone); 3) copia de reserva do projeto
function Get-Stripchat([string]$Dest) {
    $tmp = [System.IO.Path]::GetTempFileName()
    try {
        try { Invoke-WebRequest -Uri $StripchatUrl -OutFile $tmp -UseBasicParsing -ErrorAction Stop } catch {}
        if (Test-StripchatFile $tmp) {
            Move-Item -LiteralPath $tmp -Destination $Dest -Force
            Say 'Plugin stripchat baixado (versao mais recente do autor).'
            return $true
        }
        Say 'Nao consegui baixar do repositorio do autor; tentando a copia de reserva...'
        if ((Get-RepoFile 'streamlink-plugins/stripchat.py' $tmp) -and (Test-StripchatFile $tmp)) {
            Move-Item -LiteralPath $tmp -Destination $Dest -Force
            Say 'Plugin stripchat instalado da copia de reserva do projeto.'
            return $true
        }
        return $false
    }
    finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
}

function Get-StoredPolicy {
    foreach ($scope in 'MachinePolicy', 'UserPolicy', 'CurrentUser', 'LocalMachine') {
        $p = Get-ExecutionPolicy -Scope $scope
        if ($p -ne 'Undefined') { return [string]$p }
    }
    return 'Restricted'
}

# ---------- principal ----------
Say 'Sistema: Windows (PowerShell)'

$DefInstall = Join-Path $env:LOCALAPPDATA 'Lives\bin'
$DefBase    = Join-Path ([Environment]::GetFolderPath('MyVideos')) 'Lives'
$DefPlugins = Join-Path $env:APPDATA 'streamlink\plugins'
$SlConf     = Join-Path $env:APPDATA 'streamlink\config'

Say ''
$InstallDir = Ask 'Onde instalar os scripts (lives, livesfix, livesdown)?' $DefInstall
$BaseDir    = Ask 'Pasta base dos downloads (serao criadas subpastas por site e modelo):' $DefBase
$PluginDir  = Ask 'Pasta dos plugins do Streamlink (ENTER usa a pasta padrao do Windows):' $DefPlugins

# O config so e necessario quando a pasta nao e a padrao do Streamlink
$NeedConf = ($PluginDir.TrimEnd('\') -ine $DefPlugins.TrimEnd('\'))

Say ''
Say 'Resumo:'
Say "  scripts   -> $InstallDir"
Say "  downloads -> $BaseDir"
Say "  plugins   -> $PluginDir"
if ($NeedConf) { Say "  config    -> $SlConf (plugin-dir=$PluginDir)" }
else { Say '  config    -> nao necessario (pasta padrao do Streamlink)' }
if (-not (AskYN 'Continuar?')) { Say 'Cancelado.'; exit 0 }

# dependencias
if (-not $NoDeps) {
    Say ''
    Say 'Instalando dependencias...'
    Install-Tool 'streamlink' 'Streamlink.Streamlink'
    Install-Tool 'ffmpeg' 'Gyan.FFmpeg'
} else {
    Say '(-NoDeps: pulando instalacao de dependencias)'
}

# plugins
New-Item -ItemType Directory -Force -Path $PluginDir | Out-Null
foreach ($plugin in 'chaturbate', 'cam4') {
    $dest = Join-Path $PluginDir "$plugin.py"
    if (Test-Path -LiteralPath $dest) { Copy-Item -LiteralPath $dest -Destination "$dest.bak" -Force }
    if (Get-RepoFile "streamlink-plugins/$plugin.py" $dest) { Say "Plugin $plugin instalado em $PluginDir" }
    else { Fail "Nao consegui obter o plugin $plugin." }
}
$stripDest = Join-Path $PluginDir 'stripchat.py'
if (Test-Path -LiteralPath $stripDest) { Copy-Item -LiteralPath $stripDest -Destination "$stripDest.bak" -Force }
if (-not (Get-Stripchat $stripDest)) {
    Fail "Nao consegui obter o plugin do Stripchat. Baixe manualmente: $StripchatUrl"
}

# config do streamlink: cria/atualiza apenas quando necessario
if ($NeedConf) {
    New-Item -ItemType Directory -Force -Path (Split-Path $SlConf -Parent) | Out-Null
    $linha = "plugin-dir=$PluginDir"
    $atual = if (Test-Path -LiteralPath $SlConf) { [System.IO.File]::ReadAllText($SlConf) } else { '' }
    if (($atual -split "`r?`n") -contains $linha) {
        Say "O config ja aponta para $PluginDir."
    } else {
        if (Test-Path -LiteralPath $SlConf) { Copy-Item -LiteralPath $SlConf -Destination "$SlConf.bak" -Force }
        $prefixo = if ($atual -and -not $atual.EndsWith("`n")) { "`r`n" } else { '' }
        [System.IO.File]::AppendAllText($SlConf, "$prefixo$linha`r`n", (New-Object System.Text.UTF8Encoding($false)))
        Say "$linha gravado em $SlConf"
    }
}

# scripts
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
New-Item -ItemType Directory -Force -Path $BaseDir | Out-Null
$escaped = $BaseDir.Replace("'", "''")
foreach ($name in 'lives', 'livesfix', 'livesdown') {
    $dest = Join-Path $InstallDir "$name.ps1"
    $tmp = [System.IO.Path]::GetTempFileName()
    if (-not (Get-RepoFile "windows/$name.ps1" $tmp)) {
        Fail "Nao consegui obter $name.ps1"
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        continue
    }
    if (Test-Path -LiteralPath $dest) { Copy-Item -LiteralPath $dest -Destination "$dest.bak" -Force }
    $text = [System.IO.File]::ReadAllText($tmp).Replace('__BASE_DIR__', $escaped)
    [System.IO.File]::WriteAllText($dest, $text, (New-Object System.Text.UTF8Encoding($true)))
    Remove-Item -LiteralPath $tmp -Force
    Unblock-File -LiteralPath $dest -ErrorAction SilentlyContinue
    Say "Instalado: $dest"
}

# PATH do usuario
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$parts = @()
if ($userPath) { $parts = @($userPath -split ';' | Where-Object { $_ }) }
if ($parts -notcontains $InstallDir) {
    [Environment]::SetEnvironmentVariable('Path', (($parts + $InstallDir) -join ';'), 'User')
    Say "Adicionado ao PATH do usuario: $InstallDir"
}
if (($env:Path -split ';') -notcontains $InstallDir) { $env:Path = "$env:Path;$InstallDir" }

# politica de execucao: sem ela o Windows pode bloquear os .ps1
$politica = Get-StoredPolicy
if ($politica -in 'Restricted', 'AllSigned') {
    Say ''
    Say "A politica de execucao atual ($politica) pode bloquear os scripts .ps1."
    if (AskYN 'Permitir scripts locais para o seu usuario (Set-ExecutionPolicy RemoteSigned -Scope CurrentUser)?') {
        try { Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force; Say 'Politica ajustada para RemoteSigned (somente seu usuario).' }
        catch { Fail "Nao consegui ajustar a politica: $($_.Exception.Message)" }
    }
}

# verificacao: o streamlink enxerga os tres plugins?
Say ''
if (Get-Command streamlink -ErrorAction SilentlyContinue) {
    $lista = (& streamlink --plugins 2>$null | Out-String)
    $faltando = @()
    foreach ($p in 'chaturbate', 'cam4', 'stripchat') {
        if ($lista -notmatch $p) { $faltando += $p }
    }
    if ($faltando.Count -eq 0) { Say 'Verificacao: o Streamlink carregou os plugins chaturbate, cam4 e stripchat.' }
    else { Say "Aviso: o Streamlink nao listou: $($faltando -join ' '). Confira $PluginDir e $SlConf." }
} else {
    Say 'Aviso: streamlink nao esta no PATH; nao consegui verificar os plugins.'
}

Say ''
Say 'Pronto. Abra um NOVO PowerShell para usar os comandos.'
Say 'Uso: lives cb:usuario | lives cam4:usuario | lives usuario | livesdown cb:usuario | livesfix'
