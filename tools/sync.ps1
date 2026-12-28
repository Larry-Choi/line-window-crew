# 이 폴더를 GitHub 저장소와 맞춘다. 폴더 맨 위의 두 .bat이 부른다.
#   tools\sync.ps1 pull   받기: 다른 컴퓨터에서 올린 것을 가져온다
#   tools\sync.ps1 push   올리기: 고친 것을 커밋하고 올린다
# 폴더에 .git이 없으면(파일만 복사해 온 폴더) 처음 한 번 저장소와 연결한다. 파일은 지우거나 되돌리지 않는다.
param([string]$Mode = 'pull', [string]$Message = '', [string]$Url = 'https://github.com/Larry-Choi/line-window-crew.git')
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

function Say($t, $c = 'Gray') { Write-Host $t -ForegroundColor $c }
function Stop-Here($t) { Say ''; Say $t 'Yellow'; exit 1 }

# git 찾기: PATH → Git for Windows → GitHub Desktop에 들어 있는 것
$git = $null
$c = Get-Command git -ErrorAction SilentlyContinue
if ($c) { $git = $c.Source }
if (-not $git) {
    $spots = @("$env:ProgramFiles\Git\cmd\git.exe", "${env:ProgramFiles(x86)}\Git\cmd\git.exe", "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")
    $git = $spots | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
if (-not $git -and $env:LOCALAPPDATA) {
    $d = Get-ChildItem "$env:LOCALAPPDATA\GitHubDesktop\app-*\resources\app\git\cmd\git.exe" -ErrorAction SilentlyContinue | Sort-Object FullName | Select-Object -Last 1
    if ($d) { $git = $d.FullName }
}
if (-not $git) { Stop-Here 'git이 없습니다. https://git-scm.com/download/win 에서 설치한 뒤 다시 실행하세요.' }

function Run { & $git @args | Out-Host; return ($LASTEXITCODE -eq 0) }
function Read-Git { $r = & $git @args; if ($LASTEXITCODE -ne 0) { return '' }; return ($r | Out-String).Trim() }

# ── 처음 한 번: 저장소와 연결 ──
if (-not (Test-Path -LiteralPath (Join-Path $root '.git')) -or -not (Read-Git rev-parse --verify -q refs/remotes/origin/main)) {
    Say '처음 실행: 이 폴더를 GitHub 저장소와 연결합니다. 로그인 창이 뜨면 GitHub 계정으로 로그인하세요.' 'Cyan'
    [void](Run init -q -b main)
    if (Read-Git remote) { [void](Run remote set-url origin $Url) } else { [void](Run remote add origin $Url) }
    if (-not (Run fetch -q origin main)) {
        Stop-Here '저장소에 연결하지 못했습니다. 인터넷과 GitHub 로그인을 확인하고 다시 실행하세요.'
    }
    # 이 폴더가 어느 커밋에서 나온 파일인지 알면 거기에 맞춘다. 그래야 옛 파일을 새 파일로 착각해 되돌리지 않는다
    $base = 'origin/main'
    $vf = Join-Path $PSScriptRoot 'version.txt'
    if (Test-Path -LiteralPath $vf) {
        $h = (Get-Content -LiteralPath $vf -TotalCount 1).Trim()
        if ($h -match '^[0-9a-f]{40}$' -and (Read-Git cat-file -t $h) -eq 'commit') { $base = $h }
    }
    [void](Run reset -q --mixed $base)
    [void](Run checkout -q -- tools/version.txt)
    [void](Run branch -q --set-upstream-to=origin/main main)
    Say '연결했습니다.' 'Green'
}
[void](Run config core.quotepath false)   # 한글 파일 이름을 그대로 보여 준다
if (-not (Read-Git config user.name)) { [void](Run config user.name 'Larry-Choi') }
if (-not (Read-Git config user.email)) { [void](Run config user.email 'Larry-Choi@users.noreply.github.com') }

function Get-Latest {
    if (Run pull --rebase --autostash origin main) { return }
    if ((Test-Path .git/rebase-merge) -or (Test-Path .git/rebase-apply)) {
        [void](Run rebase --abort)
        Stop-Here '두 컴퓨터에서 같은 곳을 다르게 고쳐서 저절로 합치지 못했습니다. 고친 것은 그대로 있습니다. Claude에게 "충돌 합쳐 줘"라고 하거나 GitHub Desktop에서 합치세요.'
    }
    Stop-Here '받지 못했습니다. 위 메시지와 인터넷, GitHub 로그인을 확인하세요.'
}

if ($Mode -eq 'pull') {
    Get-Latest
    if (Read-Git diff --name-only --diff-filter=U) {
        Stop-Here '받기는 됐지만 고치던 것과 겹치는 곳이 있습니다. 겹친 파일에 <<<<<<< 표시가 있습니다. 고치던 원본은 git stash에 남아 있습니다.'
    }
    Say ''; Say ('최신입니다: ' + (Read-Git log -1 '--format=%s (%cr)')) 'Green'
    exit 0
}

# ── 올리기 ──
[void](Run add -A)
if (Read-Git status --porcelain) {
    Say '바뀐 파일:' 'Cyan'
    [void](Run status --short)
    if (-not $Message) { $Message = Read-Host '무엇을 고쳤나요? (그냥 Enter를 치면 날짜로 적습니다)' }
    if (-not $Message.Trim()) { $Message = '작업 저장 ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') }
    $Message = $Message.Replace('"', "'")   # 윈도우 기본 PowerShell은 큰따옴표를 제대로 넘기지 못한다
    if (-not (Run commit -q -m $Message)) { Stop-Here '커밋하지 못했습니다. 위 메시지를 확인하세요.' }
} else { Say '새로 고친 파일은 없습니다.' }
Get-Latest
if (-not (Run push origin HEAD:main)) { Stop-Here '올리지 못했습니다. 이 저장소에 쓸 수 있는 GitHub 계정으로 로그인했는지 확인하세요.' }
Say ''; Say ('올렸습니다: ' + (Read-Git log -1 '--format=%s')) 'Green'
exit 0
