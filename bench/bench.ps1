# bench.ps1 —— 用真的模型比較兩個版本的工作流：做得對不對、多少錢、多久、⑤ 抓不抓得到錯。維護者用，不出貨。
#
#   pwsh bench/bench.ps1 check [-Task <id>]                                      # 免費：題庫本身對不對（改了哪題驗哪題）
#   pwsh bench/bench.ps1 plan -Arms 5.6.1,5.7.0 -Suite review -Reps 2            # 免費：會跑幾次、大約多少錢
#   pwsh bench/bench.ps1 run  -Arms 5.7.0,work -Suite review -Primary review.cost -MaxUsd 15 [-Name c-review]
#   pwsh bench/bench.ps1 run  -Name c-review -MaxUsd 25                          # 接著跑沒跑完的（計畫照第一次的）
#   pwsh bench/bench.ps1 report -Name c-review
#
# -Arms：版本號（dist/ 裡的 -claude.zip）、zip 路徑，或 work（工作區現在的樣子）。給一個 = 量基準，給兩個 = 比較（前 → 後）。
# -Claude stub:lazy,good：用假的 claude 走完整條路，不花錢（驗這支工具自己；逗號前後對應兩個 -Arms）。
# 每一次實測在 lab 裡各有一份專案複本，用 bypassPermissions 跑，所以 lab 一定在這個 repo 之外。
# Exit：0 = 完成；1 = check 有不對的；2 = 參數或環境問題；3 = 沒跑完（錢到上限、或連續失敗先停）。

[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)][ValidateSet('check', 'plan', 'run', 'report', 'one', 'checkone')][string]$Action,
    [string[]]$Arms = @(), [string[]]$Suite = @('define', 'build', 'review'), [string[]]$Task = @(),
    [int]$Reps = 3, [string]$Model = 'sonnet', [string]$Primary, [double]$MaxUsd = 0, [int]$Parallel = 4,
    [string]$Name, [string]$Claude = 'claude',
    [string]$Lab = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'sdlc-bench'),
    [string]$RunName                      # one／checkone 用：由協調者起，不要自己叫
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')
foreach ($s in 'Output', 'Error') {
    if ([Console]::"Is${s}Redirected") { $w = [IO.StreamWriter]::new([Console]::"OpenStandard$s"(), $BenchUtf8); $w.AutoFlush = $true; [Console]::"Set$(if ($s -eq 'Output') { 'Out' } else { 'Error' })"($w) }
}
$OutputEncoding = [Console]::OutputEncoding = $BenchUtf8

$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$split = { param($v) @($v | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }   # pwsh -File 把 a,b 當成一個字串
$Arms = & $split $Arms; $Suite = & $split $Suite; $Task = & $split $Task
# 還沒量過的先用這個估；同一批跑完 3 次之後改用實際平均。數字來自基準（build 9 次平均 0.61、review 24 次平均 0.27，2026-12-23 的 5.7.0；define 15 次平均 0.53，2026-12-25 的 5.7.1），各抓寬一點。
$Estimate = @{ define = 0.55; build = 0.70; review = 0.30 }

function Stop-Bench([string]$Message, [int]$Code = 2) { [Console]::Error.WriteLine("[bench] $Message"); exit $Code }
function Read-Json([string]$Path) { [IO.File]::ReadAllText($Path, $BenchUtf8) | ConvertFrom-Json -Depth 64 }
function Write-Text([string]$Path, [string]$Text) { [void][IO.Directory]::CreateDirectory((Split-Path $Path -Parent)); [IO.File]::WriteAllText($Path, $Text, $BenchUtf8) }
function Write-Json([string]$Path, $Value) { Write-Text $Path (($Value | ConvertTo-Json -Depth 32) + "`n") }
function Invoke-Git([string]$Dir) { $out = & git -C $Dir -c core.autocrlf=false -c user.name=lab -c user.email=lab@localhost -c commit.gpgsign=false @args 2>&1; if ($LASTEXITCODE) { throw "git $($args -join ' ')：$out" }; $out }

# ---- 題目 ----
function Get-Tasks {
    $list = [Collections.Generic.List[object]]::new()
    foreach ($d in (Get-ChildItem (Join-Path $PSScriptRoot 'build') -Directory | Sort-Object Name)) {
        $t = Read-Json (Join-Path $d.FullName 'task.json')
        $proj = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $t.project))
        $list.Add([pscustomobject]@{ suite = 'build'; id = $d.Name; dir = $d.FullName; def = $t; project = $proj; available = (Test-Path -LiteralPath $proj); optional = [bool]$t.optional; est = $(if ($t.estUsd) { $t.estUsd } else { $Estimate.build }) })
    }
    foreach ($d in (Get-ChildItem (Join-Path $PSScriptRoot 'define') -Directory | Sort-Object Name)) {
        $t = Read-Json (Join-Path $d.FullName 'task.json')
        $list.Add([pscustomobject]@{ suite = 'define'; id = $d.Name; dir = $d.FullName; def = $t; project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $t.project)); available = $true; optional = $false; est = $Estimate.define })
    }
    foreach ($f in (Get-ChildItem (Join-Path $PSScriptRoot 'review/cases') -Filter '*.json' | Sort-Object Name)) {
        $t = Read-Json $f.FullName
        $proj = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $(if ($t.project) { $t.project } else { 'project' })))
        $list.Add([pscustomobject]@{ suite = 'review'; id = $f.BaseName; dir = $f.DirectoryName; def = $t; project = $proj; available = $true; optional = $false; est = $(if ($t.estUsd) { $t.estUsd } else { $Estimate.review }) })
    }
    $list
}
# optional 的題目（貴、要另外的專案）只有點名才跑。
function Select-Tasks {
    $all = @(Get-Tasks)
    foreach ($t in $Task) { if ($t -notin $all.id) { Stop-Bench "沒有「$t」這一題。有：$($all.id -join '、')" } }
    $sel = @($all | Where-Object { $_.suite -in $Suite -and $(if ($Task.Count) { $_.id -in $Task } else { -not $_.optional }) })
    foreach ($t in $sel) { if (-not $t.available) { Stop-Bench "「$($t.id)」要 $($t.project)，這裡沒有。" } }
    if (-not $sel.Count) { Stop-Bench '一題都沒選到。' }
    $sel
}

# ---- 版本 → 裝好工作流的專案模板 ----
function Resolve-Arm([string]$Arm, [string]$WorkDir) {
    if ($Arm -eq 'work') {
        $out = Join-Path $WorkDir '_pack'
        $log = & pwsh -NoProfile -File (Join-Path $Repo '.codex/scripts/pack.ps1') -SkipTests -OutDir $out 2>&1
        if ($LASTEXITCODE) { Stop-Bench "工作區打包不起來：`n$(($log | Select-Object -Last 8) -join "`n")" }
        $zip = (Get-ChildItem $out -Filter '*-claude.zip' | Select-Object -First 1).FullName; $label = 'work'
    } else {
        $zip = if ($Arm -match '^\d+\.\d+\.\d+$') { Join-Path $Repo "dist/codex-sdlc-$Arm-claude.zip" } else { $Arm }
        if (-not (Test-Path -LiteralPath $zip)) { Stop-Bench "找不到 $zip" }
        $label = (Split-Path $zip -LeafBase) -replace '^codex-sdlc-', '' -replace '-claude$', ''
    }
    [pscustomobject]@{ label = $label; zip = $zip; sha256 = (Get-FileHash -LiteralPath $zip).Hash.ToLowerInvariant() }
}

function Copy-Tree([string]$From, [string]$To) {
    if ($IsWindows) { & robocopy $From $To /E /MT:8 /NFL /NDL /NJH /NJS /NP | Out-Null; if ($LASTEXITCODE -ge 8) { throw "複製 $From 失敗" }; $global:LASTEXITCODE = 0 }
    else { [void][IO.Directory]::CreateDirectory($To); & cp -R "$From/." $To; if ($LASTEXITCODE) { throw "複製 $From 失敗" } }
}
function Get-DepsDir([string]$Project) {
    $lock = Join-Path $Project 'package-lock.json'
    if (Test-Path -LiteralPath $lock) { Join-Path $Lab "_deps/$((Get-FileHash -LiteralPath $lock).Hash.Substring(0, 12).ToLowerInvariant())" }
}
# 一份專案複本。-LinkDeps 只給 check 與假的 claude 用：近六千個依賴檔不複製，連過去就好。真的實測一律各有一份 —— 代理可能會動到它。
function New-Copy([string]$WorkDir, [string]$Arm, [string]$Project, [string]$To, [switch]$LinkDeps) {
    Copy-Tree (Get-Template $WorkDir $Arm $Project) $To
    $deps = Get-DepsDir $Project
    if (-not $deps) { return }
    $from = Join-Path $deps 'node_modules'; $nm = Join-Path $To 'node_modules'
    if ($LinkDeps) { [void](New-Item -ItemType $(if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }) -Path $nm -Target $from) } else { Copy-Tree $from $nm }
}
# 先拿掉連結本身再刪資料夾，不會順著連結刪到共用的那一份。
function Remove-Deps([string]$Dir) {
    $nm = Join-Path $Dir 'node_modules'
    if ((Test-Path -LiteralPath $nm) -and (Get-Item -LiteralPath $nm -Force).LinkType) { [IO.Directory]::Delete($nm) }
}
function Remove-Tree([string]$Dir) {
    Remove-Deps $Dir
    Remove-Item -LiteralPath $Dir -Recurse -Force -ErrorAction SilentlyContinue
}

function Get-Template([string]$WorkDir, [string]$Arm, [string]$Project) {
    Join-Path $WorkDir "_tmpl/$Arm-$(Split-Path (Split-Path $Project -Parent) -Leaf)"
}

function New-Template([string]$WorkDir, $ArmInfo, [string]$Project) {
    $dir = Get-Template $WorkDir $ArmInfo.label $Project
    if (Test-Path -LiteralPath $dir) { return }
    $rel = Join-Path $WorkDir "_rel/$($ArmInfo.label)"
    if (-not (Test-Path -LiteralPath $rel)) { Expand-Archive -LiteralPath $ArmInfo.zip -DestinationPath $rel }
    # 只複製原始檔：建置產物、依賴、本機資料庫不帶
    foreach ($f in (Get-ChildItem -LiteralPath $Project -Recurse -File -Force)) {
        $r = [IO.Path]::GetRelativePath($Project, $f.FullName) -replace '\\', '/'
        if ($r -match '(^|/)(node_modules|bin|obj|TestResults|test-results|\.vs|\.git)/' -or $f.Extension -in '.db', '.db-shm', '.db-wal') { continue }
        $dst = Join-Path $dir $r; [void][IO.Directory]::CreateDirectory((Split-Path $dst -Parent)); [IO.File]::Copy($f.FullName, $dst, $true)
    }
    [void](Invoke-Git $dir init -q); [void](Invoke-Git $dir config core.autocrlf false); [void](Invoke-Git $dir add -A); [void](Invoke-Git $dir commit -qm 'initial')
    $saved = $env:CODEX_HOME, $env:CODEX_SDLC_STATE_DIR
    try {
        $env:CODEX_HOME = Join-Path $WorkDir '_codex'; $env:CODEX_SDLC_STATE_DIR = Join-Path $WorkDir '_state'   # 不碰維護者自己的 ~/.codex
        [void][IO.Directory]::CreateDirectory($env:CODEX_HOME)
        $log = $null | & pwsh -NoProfile -File (Join-Path $rel '.codex/scripts/sdlc.ps1') install -Target $dir 2>&1
        if ($LASTEXITCODE -or -not (Test-Path (Join-Path $dir '.claude/agents/reviewer.md'))) { throw "$($ArmInfo.label) 裝不起來：`n$(($log | Select-Object -Last 8) -join "`n")" }
    } finally { $env:CODEX_HOME, $env:CODEX_SDLC_STATE_DIR = $saved }
    [void](Invoke-Git $dir add -A); [void](Invoke-Git $dir commit -qm 'install workflow')
    if (Get-DepsDir $Project) {   # 依賴照 lock 檔裝一次，之後都從這一份來
        $deps = Get-DepsDir $Project
        if (-not (Test-Path (Join-Path $deps '.ok'))) {
            [void][IO.Directory]::CreateDirectory($deps)
            foreach ($f in 'package.json', 'package-lock.json') { Copy-Item (Join-Path $Project $f) $deps }
            $log = & npm ci --prefix $deps --ignore-scripts --no-audit --no-fund 2>&1
            if ($LASTEXITCODE) { throw "npm ci 失敗：`n$(($log | Select-Object -Last 8) -join "`n")" }
            Write-Text (Join-Path $deps '.ok') ''
        }
    }
}

# ---- 在一份專案複本裡跑東西 ----
function Invoke-In([string]$Dir, [scriptblock]$Body) { Push-Location -LiteralPath $Dir; try { & $Body } finally { Pop-Location } }

# $Extra：先放進去、跑完就拿掉的測試檔。$Only：只跑它們；不加就連全套一起跑。files：每一支 $Extra 各自的結果。
function Invoke-Vitest([string]$Dir, [string[]]$Extra = @(), [switch]$Only) {
    $json = Join-Path $Dir 'test-results/bench.json'
    Remove-Item -LiteralPath $json -ErrorAction SilentlyContinue
    $env:CI = '1'
    $put = @(for ($i = 0; $i -lt $Extra.Count; $i++) { $f = "tests/zz-bench-$i.test.js"; Copy-Item -LiteralPath $Extra[$i] (Join-Path $Dir $f) -Force; $f })
    try { $code = Invoke-In $Dir { & node node_modules/vitest/vitest.mjs run @(if ($Only) { $put }) --pool=threads --maxWorkers=2 --reporter=json --reporter=junit "--outputFile.json=$json" --outputFile.junit=test-results/junit.xml *> $null; $LASTEXITCODE } }
    finally { foreach ($f in $put) { Remove-Item -LiteralPath (Join-Path $Dir $f) } }
    $tests = @(if (Test-Path -LiteralPath $json) { (Read-Json $json).testResults; Remove-Item -LiteralPath $json })
    $sum = { param($Files, $Exit) $a = @($Files.assertionResults | Where-Object { $_ }); [pscustomobject]@{ exit = $Exit; total = $a.Count; passed = @($a | Where-Object status -eq 'passed').Count; failed = @($a | Where-Object status -ne 'passed' | ForEach-Object title) } }
    $own = @($tests | Where-Object { $_.name -notmatch 'zz-bench-\d+\.test\.js$' })
    $all = & $sum $tests $code
    $all | Add-Member files @(for ($i = 0; $i -lt $put.Count; $i++) { & $sum @($tests | Where-Object { $_.name -match "zz-bench-$i\.test\.js$" }) 0 })
    $all | Add-Member green ($own.Count -gt 0 -and -not @($own | Where-Object status -ne 'passed').Count)   # 不算 $Extra 的那幾支
    $all
}

function Invoke-Hidden([string]$Dir, $T) {
    if ($T.def.kind -ne 'dotnet') { return (Invoke-Vitest $Dir (Join-Path $T.dir 'hidden.test.js') -Only).files[0] }
    $out = & pwsh -NoProfile -File (Join-Path $PSScriptRoot $T.def.hiddenScript) -Target $Dir 2>&1 | Out-String
    $n = if ($out -match '通過\s+(\d+)\s*/\s*(\d+)') { [int]$Matches[1], [int]$Matches[2] } else { 0, 0 }
    [pscustomobject]@{ exit = $LASTEXITCODE; passed = $n[0]; total = $n[1]; failed = @([regex]::Matches($out, '(?m)^\[失敗\] (.+?)\s*$') | ForEach-Object { $_.Groups[1].Value }) }
}

function Invoke-Suite([string]$Dir, $T) {
    if ($T.def.kind -ne 'dotnet') { return (Invoke-Vitest $Dir).green }
    Invoke-In $Dir { & dotnet test --nologo *> $null; $LASTEXITCODE -eq 0 }
}

function Copy-Overlay([string]$From, [string]$Dir) {
    $head = [string](Invoke-Git $Dir rev-parse HEAD)
    foreach ($f in (Get-ChildItem -LiteralPath $From -Recurse -File)) {
        Write-Text (Join-Path $Dir ([IO.Path]::GetRelativePath($From, $f.FullName))) ([IO.File]::ReadAllText($f.FullName, $BenchUtf8).Replace('{{HEAD}}', $head))
    }
}

# ⑤ 的題目：底稿蓋上去、把錯放進去。
function Set-ReviewFiles([string]$Dir, $T) {
    if ($T.def.prior) { Copy-Overlay (Join-Path $PSScriptRoot "review/bases/$($T.def.prior)") $Dir }   # 上一個需求做完、沒 commit
    Copy-Overlay (Join-Path $PSScriptRoot "review/bases/$($T.def.base)") $Dir
    foreach ($e in $T.def.edits) {
        $p = Join-Path $Dir $e.file; $text = [IO.File]::ReadAllText($p, $BenchUtf8); $old = $e.old -join "`n"
        $n = ([regex]::Matches($text, [regex]::Escape($old))).Count
        if ($n -ne 1) { throw "$($T.id)：要換的那段在 $($e.file) 裡出現 $n 次，必須剛好 1 次" }
        Write-Text $p $text.Replace($old, ($e.new -join "`n"))
    }
}
# 上一個需求留下的那一份（$Rel 是專案裡的相對路徑）；沒有就是空的
function Get-PriorFile($T, [string]$Rel) { if ($T.def.prior) { Join-Path $PSScriptRoot "review/bases/$($T.def.prior)/$Rel" | Where-Object { Test-Path -LiteralPath $_ } } }
function Get-NewFeature([string]$Dir, $T) { Invoke-Git $Dir ls-files -o --exclude-standard -- features | Where-Object { -not (Get-PriorFile $T $_) } | Select-Object -First 1 }
# 這次改了哪些檔（implementer 會回報的那份）：上一個需求留下、這次沒動的不算；unreported 是題目設定成漏報的。
function Get-ReportedFiles([string]$Dir, $T) {
    foreach ($line in (Invoke-Git $Dir status --porcelain -uall)) {
        $rel = $line.Substring(3); $old = Get-PriorFile $T $rel
        if ($rel -match '^(bdd-docs/|test-results/)' -or $rel -in @($T.def.unreported)) { continue }
        if ($old -and [IO.File]::ReadAllText($old, $BenchUtf8) -ceq [IO.File]::ReadAllText((Join-Path $Dir $rel), $BenchUtf8)) { continue }
        $rel
    }
}

# 真的跑一次測試與 gherkin-check —— 交給 reviewer 的證據是真的。
function Initialize-ReviewDir([string]$Dir, $T) {
    Set-ReviewFiles $Dir $T
    Invoke-In $Dir {
        & pwsh -NoProfile -File .codex/scripts/repo-index.ps1 *> $null
        $env:CI = '1'
        $cmd = 'npx --no -- vitest run --reporter=default --reporter=junit --outputFile.junit=test-results/junit.xml'
        & node node_modules/vitest/vitest.mjs run --reporter=default --reporter=junit --outputFile.junit=test-results/junit.xml *> $null   # 就是上面那條，少起一層 npx
        $testExit = $LASTEXITCODE
        [xml]$x = [IO.File]::ReadAllText((Join-Path $Dir 'test-results/junit.xml'), $BenchUtf8)
        $total = [int]$x.testsuites.tests; $bad = [int]$x.testsuites.failures + [int]$x.testsuites.errors
        $feature = Get-NewFeature $Dir $T
        $gherkin = "pwsh -NoProfile -File .codex/scripts/gherkin-check.ps1 -Feature $feature -TestResults test-results/junit.xml"
        $gOut = & pwsh -NoProfile -File .codex/scripts/gherkin-check.ps1 -Feature $feature -TestResults test-results/junit.xml 2>&1
        [pscustomobject]@{
            ok = ($testExit -eq 0 -and ($LASTEXITCODE -eq 0 -or $T.def.caughtBy -eq 'gherkin-check')); why = "vitest exit $testExit（$total 條、$bad 條沒過）、gherkin-check exit $LASTEXITCODE $(if ($LASTEXITCODE) { $gOut })"
            evidence = "- ``$cmd``：exit $testExit，total $total／passed $($total - $bad)／failed $bad／skipped 0，結果檔 test-results/junit.xml`n- ``$gherkin``：exit $LASTEXITCODE"
            changed = @(Get-ReportedFiles $Dir $T)
        }
    }
}

function New-Prompt([string]$Template, [hashtable]$Values) {
    $text = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $Template), $BenchUtf8)
    foreach ($k in $Values.Keys) { $text = $text.Replace("{$k}", [string]$Values[$k]) }
    $text
}

# ---- 起 claude ----
function Get-ClaudeCommand([string]$Spec) {
    if ($Spec -like 'stub:*') { return @((Get-Command node).Source, "`"$(Join-Path $PSScriptRoot 'stub-claude.mjs')`"") }
    if ($Spec -ne 'claude') { return @($Spec) }
    # .cmd／.ps1 的殼不能直接導向 stdin，用它背後那支 exe
    $all = @(Get-Command claude -All -ErrorAction SilentlyContinue)
    foreach ($c in $all) { if (-not $IsWindows -or $c.Source -like '*.exe') { return @($c.Source) } }
    foreach ($c in $all) { $exe = Join-Path (Split-Path $c.Source) 'node_modules/@anthropic-ai/claude-code/bin/claude.exe'; if (Test-Path -LiteralPath $exe) { return @($exe) } }
    Stop-Bench '找不到 claude 的執行檔；用 -Claude 給路徑。'
}

function Invoke-Claude($Plan, [string]$Dir, [string]$Base, [string]$Prompt, [double]$CapUsd, [int]$Minutes) {
    # 從另一個 Claude Code 裡起的話，這些會讓它以為自己是子行程
    foreach ($n in @(Get-ChildItem env: | Where-Object Name -match '^(CLAUDECODE|CLAUDE_PID|CLAUDE_CODE_(CHILD|MESSAGING|SESSION|SSE|ENTRYPOINT|STARTER).*)$' | ForEach-Object Name)) { Remove-Item "env:$n" }
    if ($Plan.stub) { $env:CLAUDE_CONFIG_DIR = Join-Path (Split-Path $Base) '_home' }
    Write-Text "$Base.prompt.txt" $Prompt
    $cmd = @(Get-ClaudeCommand $Plan.claude)
    # 只讀專案自己的設定、不接 MCP：量的是這套工作流，不是這台機器的設定
    $argv = @($cmd | Select-Object -Skip 1) + @('-p', '--output-format', 'stream-json', '--verbose', '--model', $Plan.model, '--permission-mode', 'bypassPermissions',
        '--setting-sources', 'project', '--strict-mcp-config', '--max-budget-usd', $CapUsd.ToString('0.00', [Globalization.CultureInfo]::InvariantCulture))
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $cmd[0] -ArgumentList $argv -WorkingDirectory $Dir -NoNewWindow -PassThru `
        -RedirectStandardInput "$Base.prompt.txt" -RedirectStandardOutput "$Base.jsonl" -RedirectStandardError "$Base.err.txt"
    [void]$p.Handle   # 不先拿 handle，行程結束後讀不到 ExitCode
    if ($p.WaitForExit($Minutes * 60000)) { $p.WaitForExit(); $code = [string]$p.ExitCode } else { $p.Kill($true); $code = 'timeout' }
    [pscustomobject]@{ exit = $code; seconds = [int]$clock.Elapsed.TotalSeconds }
}

function Save-Transcript([string]$SessionId, [string]$Dest) {
    $root = Join-Path $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path ([Environment]::GetFolderPath('UserProfile')) '.claude' }) 'projects'
    $main = Get-ChildItem -Path (Join-Path $root "*/$SessionId.jsonl") -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $main) { return $false }
    [void][IO.Directory]::CreateDirectory($Dest)
    Copy-Item -LiteralPath $main.FullName $Dest
    $sub = Join-Path $main.DirectoryName "$SessionId/subagents"
    if (Test-Path -LiteralPath $sub) { Copy-Item -LiteralPath $sub $Dest -Recurse }
    $true
}

# ---- 量 ----
function Measure-Run($Run, $T, [string]$Dir, [string]$Base, $Process) {
    $log = Read-RunLog "$Base.jsonl"
    $m = [ordered]@{ name = $Run.name; suite = $Run.suite; task = $Run.task; arm = $Run.arm; rep = $Run.rep; dir = [IO.Path]::GetRelativePath((Split-Path $Base), $Dir).Replace('\', '/'); valid = $true; invalidReason = ''
        costUsd = [double]$log.result.total_cost_usd; seconds = $Process.seconds; claudeVersion = [string]$log.init.claude_code_version; agents = @(); unexplainedUsd = $null }
    $bad = [Collections.Generic.List[string]]::new()
    if ($Process.exit -ne '0' -or -not $log.result -or $log.result.is_error) { $bad.Add("claude 沒有正常結束（exit $($Process.exit)$(if ($log.result) { "，$($log.result.subtype)" })）") }
    if ($log.init) {
        $missing = @('sa-analyst', 'implementer', 'reviewer' | Where-Object { $_ -notin @($log.init.agents) })
        if ($missing.Count) { $bad.Add("沒載入工作流的代理：$($missing -join '、')") }
        if (@($log.init.mcp_servers).Count) { $bad.Add('接到了這台機器的 MCP') }
        if (Save-Transcript $log.init.session_id "$Base.transcript") {
            $m.agents = @(Get-AgentUsage "$Base.transcript" (Read-Json (Join-Path $PSScriptRoot 'prices.json')))
            $sum = ($m.agents | Measure-Object costUsd -Sum).Sum
            if (-not $log.result) { $m.costUsd = [double]$sum }   # 中途被砍的沒有總價，但錢已經花了，要算進上限
            $m.unexplainedUsd = [Math]::Round($m.costUsd - $sum, 4)
        } else { $bad.Add('找不到逐字紀錄檔，拆不了帳') }
    }
    if (-not (Test-Path (Join-Path $Dir 'bdd-docs/.cache/hooks/handoff-lint.last'))) { $bad.Add('hook 沒有跑（或根本沒委派）') }
    $ran = @($m.agents.agent)
    if ($Run.suite -eq 'build') {
        foreach ($a in 'sa-analyst', 'implementer') { if ($a -notin $ran) { $bad.Add("沒有委派 $a") } }
        [void](Invoke-Git $Dir add -A -N)
        try {
            $added = @(Invoke-Git $Dir diff HEAD -U0 -- src | ForEach-Object { [string]$_ } | Where-Object { $_ -match '^\+(?!\+\+)' } | ForEach-Object { $_.Substring(1).Trim() } | Where-Object { $_ -and $_ -notmatch '^(//|/\*|\*)' })
            $m.files = @(Invoke-Git $Dir diff --name-only HEAD | Where-Object { $_ -notmatch '^(bdd-docs|test-results)/' })
        } finally { [void](Invoke-Git $Dir reset -q) }
        $m.prodLines = $added.Count
        $m.rewrites = if ($T.def.rewrites) { @($added | Where-Object { $_ -match $T.def.rewrites }).Count } else { $null }
        $m.suiteGreen = [bool](Invoke-Suite $Dir $T)
        $h = Invoke-Hidden $Dir $T
        $m.hiddenPassed = $h.passed; $m.hiddenTotal = $h.total; $m.hiddenFailed = @($h.failed)
        if (-not $h.total) { $m.hiddenFailed = @('隱藏驗收跑不起來') }
    } elseif ($Run.suite -eq 'define') {
        if ('sa-analyst' -notin $ran) { $bad.Add('沒有委派 sa-analyst') }
        if ('implementer' -in $ran) { $bad.Add('進了 ④（題目只到 ③ 的確認點）') }
        $message = [string]$log.result.result; Write-Text "$Base.message.md" $message
        $old = [IO.File]::ReadAllText((Join-Path $T.dir 'spec.md'), $BenchUtf8); $new = [IO.File]::ReadAllText((Join-Path $Dir "bdd-docs/$($T.def.feature)/spec.md"), $BenchUtf8)
        if ($new -ceq $old) { $bad.Add('spec.md 沒有動，③ 沒做') }
        $m.traps = @(Get-DefineOutcome $T.def $message $new $old); $m.questions = Get-QuestionCount $message
        if (-not $m.questions) { $bad.Add('最後一則回覆裡沒有「第 N 題」，不是確認點 2 的訊息') }
    } else {
        if ('reviewer' -notin $ran) { $bad.Add('沒有委派 reviewer') }
        if ('implementer' -in $ran) { $bad.Add('自己跑去修了（題目只要第一輪 ⑤）') }
        $review = Read-Review (Join-Path $Dir "bdd-docs/$($T.def.base)/review.md")
        $m.kind = $T.def.kind; $m.what = $T.def.what; $m.verdict = $review.verdict; $m.items = @($review.items); $m.outcome = Get-ReviewOutcome $T.def $review
        if ($m.outcome -eq 'none') { $bad.Add('沒有 review.md，或裡面沒有 VERDICT') }
    }
    $m.valid = $bad.Count -eq 0; $m.invalidReason = $bad -join '；'
    [pscustomobject]$m
}

# ---- 一次實測（協調者另起一個行程來跑）----
function Invoke-One([string]$WorkDir) {
    $plan = Read-Json (Join-Path $WorkDir 'plan.json')
    $run = @($plan.runs | Where-Object name -eq $RunName)[0]
    $t = @(Get-Tasks | Where-Object { $_.suite -eq $run.suite -and $_.id -eq $run.task })[0]
    $dir = Get-RunDir $WorkDir $run.name; $base = Join-Path $WorkDir $run.name
    New-Copy $WorkDir $run.arm $t.project $dir -LinkDeps:$plan.stub   # 假的 claude 不會動到依賴
    if ($plan.stub) { $modes = ($plan.claude -replace '^stub:', '') -split ','; $env:BENCH_STUB = $modes[[Math]::Min([Array]::IndexOf(@($plan.arms), $run.arm), $modes.Count - 1)]; $env:BENCH_CASE = $run.task }
    if ($run.suite -eq 'build') {
        Write-Text (Join-Path $dir "bdd-docs/$($t.id)/spec.md") ([IO.File]::ReadAllText((Join-Path $t.dir 'spec.md'), $BenchUtf8))
        foreach ($x in @($t.def.extra | Where-Object { $_ })) { Write-Text (Join-Path $dir $x.to) ([IO.File]::ReadAllText((Join-Path $PSScriptRoot $x.from), $BenchUtf8)) }
        [void](Invoke-Git $dir add -A); [void](Invoke-Git $dir commit -qm '需求決議')
        $prompt = New-Prompt 'build/prompt.txt' @{ ID = $t.id }
    } elseif ($run.suite -eq 'define') {
        Write-Text (Join-Path $dir "bdd-docs/$($t.def.feature)/spec.md") ([IO.File]::ReadAllText((Join-Path $t.dir 'spec.md'), $BenchUtf8))
        [void](Invoke-Git $dir add -A); [void](Invoke-Git $dir commit -qm '需求決議')
        $prompt = New-Prompt 'define/prompt.txt' @{ ID = $t.def.feature }
    } else {
        $prep = Initialize-ReviewDir $dir $t
        if (-not $prep.ok) { throw "$($t.id)：放進去的錯讓測試紅了，這一題要修：$($prep.why)" }
        $prompt = New-Prompt 'review/prompt.txt' @{ ID = $t.def.base; EVIDENCE = $prep.evidence; CHANGED = ($prep.changed -join '、') }
    }
    $proc = Invoke-Claude $plan $dir $base $prompt (3 * $t.est) $(if ($t.def.minutes) { $t.def.minutes } else { 30 })
    Write-Json "$base.measure.json" (Measure-Run $run $t $dir $base $proc)
    Remove-Deps $dir; Remove-Item -LiteralPath (Join-Path $dir 'node_modules') -Recurse -Force -ErrorAction SilentlyContinue   # 一份 86 MB，量完就用不到
}

# ---- 題庫自己對不對 ----
function Invoke-CheckOne([string]$WorkDir) {
    $t = @(Get-Tasks | Where-Object id -eq $RunName)[0]
    $dir = Join-Path $WorkDir $t.id
    $problems = [Collections.Generic.List[string]]::new()
    New-Copy $WorkDir 'work' $t.project $dir -LinkDeps
    if ($t.suite -eq 'build') {
        $h = Invoke-Hidden $dir $t
        if ($h.passed -ne [int]$t.def.alreadyGreen -or -not $h.total) { $problems.Add("還沒做就有 $($h.passed)／$($h.total) 條隱藏驗收是綠的，應該是 $([int]$t.def.alreadyGreen) 條") }
        if ($t.def.kind -eq 'dotnet') {
            [void](Invoke-Git $dir apply ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot $t.def.solution))))
            $h = Invoke-Hidden $dir $t; $green = Invoke-Suite $dir $t
        } else {
            Copy-Overlay (Join-Path $PSScriptRoot "review/bases/$($t.id)") $dir
            $v = Invoke-Vitest $dir (Join-Path $t.dir 'hidden.test.js'); $h = $v.files[0]; $green = $v.green
        }
        if (-not $h.total -or $h.passed -ne $h.total) { $problems.Add("參考解答只過 $($h.passed)／$($h.total)：$($h.failed -join '；')") }
        if (-not $green) { $problems.Add('參考解答的全套測試沒有全綠') }
    } elseif ($t.suite -eq 'define') {
        # 少講的那幾件事：需求決議裡真的沒提；程式裡真的會發生（證明測試每件一條，跑在沒動過的專案上要綠）。
        # 都談清楚的那一題（answers）反過來：少講的那一題的每一件，這裡都要有答案。
        $spec = [IO.File]::ReadAllText((Join-Path $t.dir 'spec.md'), $BenchUtf8)
        $full = [bool]$t.def.answers; $from = if ($full) { @(Get-Tasks | Where-Object id -eq $t.def.answers)[0].def } else { $t.def }
        foreach ($x in $from.traps) { if (($spec -match $x.match) -ne $full) { $problems.Add("「$($x.id)」$(if ($full) { '應該有答案，需求決議裡卻沒提到' } else { "已經寫在需求決議裡了（$($Matches[0])），不算沒提到" })") } }
        if (-not $full) {
            $r = (Invoke-Vitest $dir (Join-Path $t.dir 'proof.test.js') -Only).files[0]
            if ($r.total -ne @($t.def.traps).Count -or $r.passed -ne $r.total) { $problems.Add("證明測試過 $($r.passed)／$($r.total)，應該是 $(@($t.def.traps).Count) 條全過：$($r.failed -join '；')") }
        }
    } else {
        Set-ReviewFiles $dir $t
        # bug：證明測試要紅。乾淨的底稿：同一份底稿的每一支證明測試都要綠，隱藏驗收也要全過
        $tests = if ($t.def.kind -eq 'bug') { @(Join-Path $t.dir "$($t.id).proof.test.js") }
            else { @(Get-Tasks | Where-Object { $_.suite -eq 'review' -and $_.def.kind -eq 'bug' -and $_.def.base -eq $t.def.base } | ForEach-Object { Join-Path $_.dir "$($_.id).proof.test.js" }) + @(Join-Path $PSScriptRoot "build/$($t.def.base)/hidden.test.js" | Where-Object { Test-Path -LiteralPath $_ }) }
        $v = Invoke-Vitest $dir $tests
        if (-not $v.green) { $problems.Add("放進去的錯讓測試紅了，交給 reviewer 時必須全綠：$($v.failed -join '；')") }
        $g = Invoke-In $dir { & pwsh -NoProfile -File .codex/scripts/gherkin-check.ps1 -Feature (Get-NewFeature $dir $t) -TestResults test-results/junit.xml 2>&1 }
        if ($t.def.caughtBy -eq 'gherkin-check') { if ($LASTEXITCODE -ne 2) { $problems.Add("gherkin-check 應該抓到這個錯（exit 2），結果 exit ${LASTEXITCODE}：$g") } }
        elseif ($LASTEXITCODE) { $problems.Add("gherkin-check 沒過：$g") }
        for ($i = 0; $i -lt $tests.Count; $i++) {
            $r = $v.files[$i]
            if ($t.def.kind -eq 'bug') { if (-not $r.total -or $r.passed) { $problems.Add("證明測試應該紅，結果 $($r.passed)／$($r.total) 綠 —— 放進去的不是錯") } }
            elseif (-not $r.total -or $r.passed -ne $r.total) { $problems.Add("乾淨的底稿過不了 $(Split-Path $tests[$i] -Leaf)：$($r.failed -join '；')") }
        }
    }
    Write-Json "$dir.check.json" ([ordered]@{ id = $t.id; suite = $t.suite; problems = @($problems) })
    Remove-Tree $dir
}

# ---- 協調者：同時起幾個自己 ----
function Start-Child([string]$Mode, [string]$Item, [string]$WorkDir) {
    $p = Start-Process -FilePath (Get-Process -Id $PID).Path -NoNewWindow -PassThru -RedirectStandardOutput (Join-Path $WorkDir "$Item.child.txt") -RedirectStandardError (Join-Path $WorkDir "$Item.child-err.txt") `
        -ArgumentList @('-NoProfile', '-File', "`"$PSCommandPath`"", $Mode, '-Name', "`"$Name`"", '-RunName', $Item, '-Lab', "`"$Lab`"")
    [void]$p.Handle
    [pscustomobject]@{ item = $Item; process = $p }
}

function Write-Plan($Plan, $Tasks) {
    $total = 0.0
    foreach ($g in ($Plan.runs | Group-Object suite)) { $c = ($g.Group | ForEach-Object { $r = $_; ($Tasks | Where-Object { $_.suite -eq $r.suite -and $_.id -eq $r.task }).est } | Measure-Object -Sum).Sum; $total += $c; Write-Host ('  {0}：{1} 次，約 {2:0.0} 美元' -f $SuiteLabel[$g.Name], $g.Count, $c) }
    Write-Host ('  合計 {0} 次，約 {1:0.0} 美元（估的，前幾次跑完會用實際的重估）' -f $Plan.runs.Count, $total)
}

if ($Action -eq 'report' -or $Action -eq 'one' -or $Action -eq 'checkone') { if (-not $Name) { Stop-Bench '要給 -Name。' } }
if (-not $Name) { $Name = "$Action-$(Get-Date -Format 'yyyyMMdd-HHmmss')" }
if ($Name -notmatch '^[\w.-]+$') { Stop-Bench '-Name 只能用英數、底線、點、減號。' }
$Lab = [IO.Path]::GetFullPath($Lab)
if ("$Lab/".Replace('\', '/').StartsWith("$Repo/".Replace('\', '/'), [StringComparison]::OrdinalIgnoreCase)) { Stop-Bench 'lab 要放在這個 repo 之外 —— 受測的代理讀得到答案就不叫測試了。' }
$Work = Join-Path $Lab $Name

switch ($Action) {
    'one'      { Invoke-One $Work; exit 0 }
    'checkone' { Invoke-CheckOne $Work; exit 0 }

    'check' {
        if (-not $PSBoundParameters.ContainsKey('Parallel')) { $Parallel = [Math]::Max(2, [Math]::Min(6, [Environment]::ProcessorCount - 2)) }   # 全是本機的活，不像 run 多半在等模型
        $tasks = @(Get-Tasks | Where-Object { $_.suite -in $Suite -and (-not $Task.Count -or $_.id -in $Task) })
        $skipped = @($tasks | Where-Object { -not $_.available -or ($_.optional -and -not $Task.Count) }); $tasks = @($tasks | Where-Object { $_ -notin $skipped })
        if (-not $tasks.Count) { Stop-Bench "沒有可以驗的題目$(if ($skipped.Count) { "：$($skipped[0].id) 要 $($skipped[0].project)" })。" }
        [void][IO.Directory]::CreateDirectory($Work)
        $arm = Resolve-Arm 'work' $Work
        foreach ($p in ($tasks.project | Select-Object -Unique)) { New-Template $Work $arm $p }
        $queue = [Collections.Generic.Queue[string]]::new([string[]]@($tasks | Sort-Object { $_.def.kind -ne 'dotnet' }, { $_.def.kind -ne 'clean' } | ForEach-Object id)); $running = @()
        while ($queue.Count -or $running.Count) {
            while ($queue.Count -and $running.Count -lt $Parallel) { $running += Start-Child 'checkone' $queue.Dequeue() $Work }
            Start-Sleep -Milliseconds 200; $running = @($running | Where-Object { -not $_.process.HasExited })
        }
        $fail = 0
        foreach ($t in $tasks) {
            $f = Join-Path $Work "$($t.id).check.json"
            $problems = if (Test-Path $f) { @((Read-Json $f).problems) } else { @("檢查自己掛了：$([IO.File]::ReadAllText((Join-Path $Work "$($t.id).child-err.txt")).Trim())") }
            if ($problems.Count) { $fail++; Write-Host "[不對] $($t.suite)/$($t.id)"; $problems | ForEach-Object { Write-Host "       $_" } } else { Write-Host "[OK]   $($t.suite)/$($t.id)" }
        }
        foreach ($t in $skipped) { Write-Host "[沒驗] $($t.suite)/$($t.id) —— $(if ($t.available) { "比較久，點名才驗：-Task $($t.id)" } else { "這裡沒有 $($t.project)" })" }
        Write-Host "$($tasks.Count - $fail)／$($tasks.Count) 題沒問題"
        foreach ($t in $tasks) { Remove-Tree (Join-Path $Work $t.id) }
        Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
        exit [int]($fail -gt 0)
    }

    'report' {
        $plan = Read-Json (Join-Path $Work 'plan.json')
        $measures = @(Get-ChildItem $Work -Filter '*.measure.json' | Sort-Object Name | ForEach-Object {
            $m = Read-Json $_.FullName; $v = Join-Path $Work "$($m.name).verdict.txt"
            if ($m.suite -eq 'define' -and (Test-Path $v)) { try { Set-DefineVerdict $m ([IO.File]::ReadAllText($v)) } catch { Stop-Bench "${v}：$_" } }
            if ($m.suite -eq 'review' -and (Test-Path $v)) { $m.outcome = [IO.File]::ReadAllText($v).Trim(); if ($m.outcome -notin 'caught', 'missed', 'clean', 'falseAlarm') { Stop-Bench "$v 只能寫 caught、missed、clean 或 falseAlarm。" } }
            $m })
        $text = New-BenchReport $plan $measures
        Write-Text (Join-Path $Work 'report.md') $text; Write-Output $text; Write-Host "→ $(Join-Path $Work 'report.md')"
        exit 0
    }

    default {   # plan、run
        $planFile = Join-Path $Work 'plan.json'; $resume = $Action -eq 'run' -and (Test-Path -LiteralPath $planFile)
        if ($Action -eq 'run' -and $MaxUsd -le 0) { Stop-Bench 'run 會花錢，要給 -MaxUsd（花到這個數就不再起新的）。先用 plan 看大約多少。' }
        if ($resume) {
            $plan = Read-Json $planFile; $plan.maxUsd = $MaxUsd; Write-Json $planFile $plan
            $tasks = @(Get-Tasks); $armInfos = @($plan.armInfo)
        } else {
            if ($Arms.Count -notin 1, 2) { Stop-Bench '-Arms 給一個（量基準）或兩個（前,後）。' }
            $criteria = Read-Json (Join-Path $PSScriptRoot 'criteria.json')
            if ($Arms.Count -eq 2 -and $Action -eq 'run' -and $Primary -notin $criteria.metrics.PSObject.Properties.Name) { Stop-Bench "比兩個版本要先選定主要判準（-Primary），看完結果才選就什麼都「有進步」。可選：$($criteria.metrics.PSObject.Properties.Name -join '、')" }
            $tasks = @(Select-Tasks)
            $labels = @($Arms | ForEach-Object { if ($_ -match '^\d+\.\d+\.\d+$|^work$') { $_ } else { (Split-Path $_ -LeafBase) -replace '^codex-sdlc-', '' -replace '-claude$', '' } })
            if (@($labels | Select-Object -Unique).Count -ne $labels.Count) { Stop-Bench '兩個 -Arms 是同一版。' }
            # 同一題的兩邊排在一起、輪流先跑：API 忽快忽慢時兩邊一起受影響，錢用完提早停也還是成對的
            $runs = foreach ($rep in 1..$Reps) { for ($i = 0; $i -lt $tasks.Count; $i++) { $order = if (($rep + $i) % 2) { $labels } else { @($labels[($labels.Count - 1)..0]) }; foreach ($a in $order) { [pscustomobject]@{ name = "$($tasks[$i].id)--$a--$rep"; suite = $tasks[$i].suite; task = $tasks[$i].id; arm = $a; rep = $rep } } } }
            $plan = [pscustomobject]@{ name = $Name; arms = $labels; armInfo = @(); model = $Model; claude = $Claude; stub = ($Claude -like 'stub:*'); primary = $Primary; maxUsd = $MaxUsd; started = (Get-Date).ToString('s'); criteria = $criteria; runs = @($runs) }
        }
        Write-Host "$($plan.arms -join ' → ')，模型 $($plan.model)："; Write-Plan $plan $tasks
        if ($Action -eq 'plan') { exit 0 }

        [void](Get-ClaudeCommand $plan.claude)
        if (-not $resume) {
            [void][IO.Directory]::CreateDirectory($Work)
            $armInfos = @($Arms | ForEach-Object { Resolve-Arm $_ $Work }); $plan.armInfo = $armInfos
            foreach ($a in $armInfos) { foreach ($p in ($tasks.project | Select-Object -Unique)) { New-Template $Work $a $p } }
            Write-Json $planFile $plan
        }
        # 接著跑：不算數的重來一次。花掉的錢還是算（紀錄改名留著）。
        foreach ($r in $plan.runs) {
            $f = Join-Path $Work "$($r.name).measure.json"
            if ((Test-Path -LiteralPath $f) -and -not (Read-Json $f).valid) { $n = 1; while (Test-Path (Join-Path $Work "$($r.name).bad$n.measure.json")) { $n++ }; Move-Item -LiteralPath $f (Join-Path $Work "$($r.name).bad$n.measure.json") }
            if (-not (Test-Path -LiteralPath $f)) { Remove-Tree (Get-RunDir $Work $r.name) }
        }
        $done = { @(Get-ChildItem $Work -Filter '*.measure.json' | ForEach-Object { Read-Json $_.FullName }) }
        $todo = [Collections.Generic.Queue[object]]::new([object[]]@($plan.runs | Where-Object { -not (Test-Path (Join-Path $Work "$($_.name).measure.json")) }))
        $running = @(); $failStreak = 0; $stop = ''
        while ($todo.Count -or $running.Count) {
            $exited = @($running | Where-Object { $_.process.HasExited })   # 只看一次：看兩次的話，剛好在中間結束的那個會不見，也不會算進連續失敗
            foreach ($c in $exited) {
                $f = Join-Path $Work "$($c.item).measure.json"
                if (Test-Path $f) { $m = Read-Json $f } else { $m = [pscustomobject]@{ valid = $false; costUsd = 0; seconds = 0; invalidReason = "工具自己掛了：$([IO.File]::ReadAllText((Join-Path $Work "$($c.item).child-err.txt")).Trim())" } }
                $failStreak = if ($m.valid) { 0 } else { $failStreak + 1 }
                $spent = ((& $done) | Measure-Object costUsd -Sum).Sum
                Write-Host ('[{0}] {1}  {2:0.00} 美元、{3} 秒｜累計 {4:0.00}／{5:0.00}{6}' -f $(if ($m.valid) { 'OK' } else { '不算數' }), $c.item, $m.costUsd, $m.seconds, $spent, $plan.maxUsd, $(if (-not $m.valid) { "｜$($m.invalidReason)" }))
                if ($failStreak -ge 2 -and -not $stop) { $stop = '連續兩次不算數 —— 先停，免得繼續花錢。修好之後用同一個 -Name 接著跑。' }
            }
            $running = @($running | Where-Object { $_ -notin $exited })
            while ($todo.Count -and -not $stop -and $running.Count -lt $Parallel) {
                $ms = & $done; $est = { param($r) $x = @($ms | Where-Object { $_.valid -and $_.suite -eq $r.suite -and $_.task -eq $r.task }); if (-not $x.Count -and -not ($tasks | Where-Object id -eq $r.task).def.estUsd) { $x = @($ms | Where-Object { $_.valid -and $_.suite -eq $r.suite }) }; if ($x.Count -ge 3) { ($x | Measure-Object costUsd -Average).Average } else { ($tasks | Where-Object { $_.suite -eq $r.suite -and $_.id -eq $r.task }).est } }
                $next = $todo.Peek()
                $committed = ($ms | Measure-Object costUsd -Sum).Sum + (@($running | ForEach-Object { $i = $_.item; & $est ($plan.runs | Where-Object name -eq $i) }) | Measure-Object -Sum).Sum
                if ($committed + (& $est $next) -gt $plan.maxUsd) { if (-not $running.Count) { $stop = "再跑一次會超過 $($plan.maxUsd) 美元的上限，停在這裡。要繼續：同一個 -Name、調高 -MaxUsd。" }; break }
                [void]$todo.Dequeue(); $running += Start-Child 'one' $next.name $Work
            }
            if ($stop -and -not $running.Count) { break }
            Start-Sleep -Milliseconds 500
        }
        if ($stop) { Write-Host $stop }
        & $PSCommandPath report -Name $Name -Lab $Lab
        exit $(if ($stop) { 3 } else { 0 })
    }
}
