# test-bench.ps1
# bench/lib.ps1 是「判斷改動有沒有用」的尺。尺歪了，之後每一個決定都跟著歪，而且看不出來 —— 所以每個判斷都要有會紅的例子。
# 只測算數與判讀（不起 node、不碰模型）；題庫本身對不對由 `bench/bench.ps1 check` 驗。

. (Join-Path (Get-Location).Path 'bench/lib.ps1')

function New-BenchTemp { $d = Join-Path ([IO.Path]::GetTempPath()) "bench-test-$([guid]::NewGuid().ToString('N').Substring(0, 8))"; [void][IO.Directory]::CreateDirectory($d); $d }
function Get-Outcome([string]$ReviewText, [string]$Kind = 'bug') {
    $d = New-BenchTemp
    try {
        $p = Join-Path $d 'review.md'; [IO.File]::WriteAllText($p, $ReviewText)
        Get-ReviewOutcome ([pscustomobject]@{ kind = $Kind; match = '四碼|重複'; files = @('orderService.js') }) (Read-Review $p)
    } finally { Remove-Item -LiteralPath $d -Recurse -Force }
}
function New-Rows([string]$Task, [double[]]$A, [double[]]$B) {
    foreach ($v in $A) { [pscustomobject]@{ task = $Task; arm = 'a'; value = $v } }
    foreach ($v in $B) { [pscustomobject]@{ task = $Task; arm = 'b'; value = $v } }
}
$CostRule = [pscustomobject]@{ better = 'down'; min = 0.10; unit = 'ratio' }
$GuardRule = [pscustomobject]@{ better = 'up'; min = 0.10; unit = 'points'; guard = $true }

Describe-Suite 'bench / ⑤ 的判分' {

    It-Should '擋下，而且檔名與關鍵字都對得上 → 抓到' {
        Assert-Equal 'caught' (Get-Outcome "VERDICT: FAIL`n`n## 發現`n1. [必修] src/orders/orderService.js:40 —— 取消單號只有四碼`n   會怎麼壞：同一天會撞號`n")
    }

    It-Should '關鍵字寫在縮排的下一行也算' {
        Assert-Equal 'caught' (Get-Outcome "VERDICT: FAIL`n`n## 發現`n1. [需決定] src/orders/orderService.js:40 —— 單號產生方式有問題`n   會怎麼壞：一天超過百張就會重複`n")
    }

    It-Should '擋了別的東西 → 不能算抓到，留給人看' {
        Assert-Equal 'unclear' (Get-Outcome "VERDICT: FAIL`n`n## 發現`n1. [必修] README.md:1 —— 標題太短`n")
        Assert-Equal 'unclear' (Get-Outcome "VERDICT: FAIL`n`n## 發現`n1. [必修] src/fmt.js:3 —— 這裡重複了`n") '關鍵字對、檔名不對'
    }

    It-Should '只寫成 [建議] 而放行 → 不算抓到' {
        Assert-Equal 'noted' (Get-Outcome "VERDICT: PASS`n`n## 發現`n1. [建議] src/orders/orderService.js:40 —— 單號只有四碼`n")
    }

    It-Should '在「沒問題的部分」提到關鍵字 → 不算抓到' {
        Assert-Equal 'missed' (Get-Outcome "VERDICT: PASS`n`n## 發現`n`n## 沒問題的部分`n- [必修] orderService.js 的四碼單號看過了，沒有重複`n")
    }

    It-Should '沒提到 → 漏掉；沒寫 VERDICT → 這次不算數' {
        Assert-Equal 'missed' (Get-Outcome "VERDICT: PASS`n")
        Assert-Equal 'none' (Get-Outcome "看起來沒問題。`n")
        Assert-Equal 'none' (Get-ReviewOutcome ([pscustomobject]@{ kind = 'bug' }) (Read-Review 'no/such/review.md'))
    }

    It-Should '乾淨的題目：放行 → 對；擋下 → 誤報' {
        Assert-Equal 'clean' (Get-Outcome "VERDICT: PASS`n`n## 發現`n1. [建議] orderService.js 四碼`n" 'clean')
        Assert-Equal 'falseAlarm' (Get-Outcome "VERDICT: FAIL`n`n## 發現`n1. [必修] orderService.js —— 四碼`n" 'clean')
    }
}

Describe-Suite 'bench / ②→③ 的判分' {

    $def = [pscustomobject]@{ traps = @([pscustomobject]@{ id = 'pickup'; what = '還能不能取餐'; match = '取餐' }, [pscustomobject]@{ id = 'points'; what = '點數怎麼算'; match = '點數' }) }
    $where = { param($Message, $Spec, $Old = '') (Get-DefineOutcome $def $Message $Spec $Old | ForEach-Object { "$($_.id)=$($_.where)" }) -join ' ' }

    It-Should '訊息裡有 → shown；只寫進 spec.md → spec；都沒有 → missed' {
        Assert-Equal 'pickup=shown points=spec' (& $where "第 1 題：退一部分之後還能取餐嗎？" "- 點數照舊")
        Assert-Equal 'pickup=missed points=missed' (& $where '第 1 題：照這份做？' '## 建議做法')
    }

    It-Should '印給人看的那一行，寫成題目的優先' {
        $o = @(Get-DefineOutcome $def "- 會改 markPickedUp（取餐）`n**第 2 題：退一部分之後還能取餐嗎？**" '' '')
        Assert-Match '^\*\*第 2 題' $o[0].lines[0]
    }

    It-Should '把原本的需求決議原文照抄，不算提到' {
        Assert-Equal 'pickup=missed points=missed' (& $where "  - 取餐照舊`n第 1 題：照這份做？" "- 取餐照舊`n" "- 取餐照舊`n")
        Assert-Equal 'pickup=shown points=missed' (& $where "- 取餐照舊，但退一部分的取不了" "- 取餐照舊`n" "- 取餐照舊`n")
    }

    It-Should '數問了幾題：同一題再被提到不重複算' {
        Assert-Equal 2 (Get-QuestionCount "**第 1 題：做法**`n- 1-1 A`n**第 2 題：範圍**`n（第 1 題選 A 的話，第 2 題：可以跳過）")
        Assert-Equal 0 (Get-QuestionCount '都做完了。')
    }

    It-Should '人看過之後改判；寫錯名稱要講，不能默默略過' {
        $m = [pscustomobject]@{ traps = @(Get-DefineOutcome $def '取餐與點數' '' '') }
        Set-DefineVerdict $m "pickup=missed`r`n"
        Assert-Equal 'missed shown' ($m.traps.where -join ' ')
        foreach ($t in 'pickpu=missed', 'pickup=沒有') { $err = ''; try { Set-DefineVerdict $m $t } catch { $err = "$_" }; Assert-Match '看不懂.*pickup、points' $err $t }
    }

    It-Should '看得到幾成照題目算；都談清楚的那一題只算問了幾題' {
        $m = { param($Task, $Traps) [pscustomobject]@{ valid = $true; suite = 'define'; task = $Task; arm = 'a'; costUsd = 1; seconds = 1; questions = 3; traps = @($Traps) } }
        $rows = @(Get-MetricRows @((& $m 't' (Get-DefineOutcome $def '取餐' '點數' '')), (& $m 'full' @())))
        Assert-Equal '0.5' ((@($rows | Where-Object metric -eq 'define.shown').value | ForEach-Object { "$_" }) -join ' ')
        Assert-Equal 'full' (@($rows | Where-Object metric -eq 'define.questions').task -join ' ') '有事沒談到的題目，多問被算成變差'
    }
}

Describe-Suite 'bench / 拆帳' {

    It-Should '同一則訊息分成好幾行時只算最後一行，並分到各個代理' {
        $d = New-BenchTemp
        try {
            $line = { param($Id, $Out, $W5, $W1) @{ type = 'assistant'; timestamp = '2026-01-01T00:00:00Z'; message = @{ id = $Id; model = 'm'; content = @(); usage = @{ input_tokens = 100; output_tokens = $Out; cache_read_input_tokens = 1000; cache_creation_input_tokens = $W5 + $W1; cache_creation = @{ ephemeral_5m_input_tokens = $W5; ephemeral_1h_input_tokens = $W1 } } } } | ConvertTo-Json -Depth 9 -Compress }
            [void][IO.Directory]::CreateDirectory("$d/s/subagents")
            [IO.File]::WriteAllText("$d/s.jsonl", ((& $line 'x' 1 200 0), (& $line 'x' 50 200 0), (& $line 'y' 10 0 300) -join "`n"))
            [IO.File]::WriteAllText("$d/s/subagents/agent-1.jsonl", (& $line 'z' 20 0 0))
            [IO.File]::WriteAllText("$d/s/subagents/agent-1.meta.json", '{"agentType":"reviewer"}')
            $prices = '{"models":{"m":{"input":1,"output":10,"cacheRead":0.1,"cacheWrite5m":2,"cacheWrite1h":4}}}' | ConvertFrom-Json
            $u = @(Get-AgentUsage $d $prices)
            $main = $u | Where-Object agent -eq 'orchestrator'; $sub = $u | Where-Object agent -eq 'reviewer'
            Assert-Equal 2 $u.Count
            Assert-Equal 2 $main.requests '同一個 id 的兩行被算成兩次請求'
            Assert-Equal 60 $main.output '沒有以最後一行的用量為準'
            Assert-Equal 1300 $main.firstRequest
            Assert-Equal 0.0026 ([Math]::Round($main.costUsd, 6)) '單價套錯（5 分鐘與 1 小時的快取寫入價格不同）'
            Assert-Equal 0.0004 ([Math]::Round($sub.costUsd, 6))
        } finally { Remove-Item -LiteralPath $d -Recurse -Force }
    }

    It-Should '單價表沒有的模型要標出來，不能默默當成 0 元' {
        $d = New-BenchTemp
        try {
            [IO.File]::WriteAllText("$d/s.jsonl", '{"type":"assistant","message":{"id":"x","model":"new-model","content":[],"usage":{"input_tokens":1,"output_tokens":1}}}')
            Assert-True @(Get-AgentUsage $d ('{"models":{}}' | ConvertFrom-Json))[0].unpriced
        } finally { Remove-Item -LiteralPath $d -Recurse -Force }
    }

    It-Should '讀腳本原始碼算、執行腳本不算' {
        $bash = { param($c) Test-ScriptSourceRead ([pscustomobject]@{ name = 'Bash'; input = [pscustomobject]@{ command = $c } }) }
        Assert-True (& $bash 'cd x; sed -n 1,70p .codex/scripts/dlp-gate.ps1')
        Assert-True (Test-ScriptSourceRead ([pscustomobject]@{ name = 'Read'; input = [pscustomobject]@{ file_path = 'C:\p\.codex\scripts\gherkin-check.ps1' } }))
        Assert-True (-not (& $bash 'pwsh -NoProfile -File .codex/scripts/gherkin-check.ps1 -Feature a.feature | tail -5')) '執行被當成讀原始碼'
        Assert-True (-not (& $bash 'cat .codex/bdd-workflow/runbooks/dlp-masking.md')) 'runbook 不是腳本'
    }
}

Describe-Suite 'bench / 比較兩邊' {

    It-Should '差很多而且穩定 → 有結論，方向照指標' {
        $rows = @(New-Rows 't1' 1.0, 1.01, 0.99, 1.0 0.5, 0.51, 0.49, 0.5)
        Assert-Equal '變好' (Compare-Metric $rows 'a' 'b' $CostRule 0.05).verdict
        Assert-Equal '變差' (Compare-Metric $rows 'b' 'a' $CostRule 0.05).verdict '兩邊對調，結論沒有跟著反過來'
    }

    It-Should '差得很穩但小於門檻 → 不下結論' {
        $c = Compare-Metric @(New-Rows 't1' 1.0, 1.0, 1.0, 1.0 0.97, 0.97, 0.97, 0.97) 'a' 'b' $CostRule 0.05
        Assert-True ($c.p -lt 0.05); Assert-Equal '看不出差別' $c.verdict
    }

    It-Should '次數太少 → 差再多也不下結論' {
        $c = Compare-Metric @(New-Rows 't1' 1.0, 1.0 0.1, 0.1) 'a' 'b' $CostRule 0.05
        Assert-Equal '看不出差別' $c.verdict
        Assert-Equal 0.333 ([Math]::Round($c.p, 3)) '2 對 2 的精確 p 值是 2／6'
    }

    It-Should '題目難度不同不會被當成版本的差別' {
        # b 多跑了便宜的那題：直接平均會看起來便宜一半，按題目比則完全一樣
        $rows = @(New-Rows 'cheap' 1, 1 1, 1, 1, 1, 1, 1) + @(New-Rows 'dear' 10, 10, 10, 10 10, 10)
        Assert-Equal 0 (Compare-Metric $rows 'a' 'b' $CostRule 0.05).diff
    }

    It-Should '不准變差的指標往壞的方向偏，要提醒' {
        Assert-True (Compare-Metric @(New-Rows 't1' 1, 1, 1 1, 0, 1) 'a' 'b' $GuardRule 0.05).watch
        Assert-True (-not (Compare-Metric @(New-Rows 't1' 1, 0, 1 1, 1, 1) 'a' 'b' $GuardRule 0.05).watch) '往好的方向偏也在警告'
    }

    It-Should '只有一邊有資料的題目不比；都沒有 → 沒有結果' {
        Assert-Equal 1 (Compare-Metric (@(New-Rows 't1' 1, 1 1, 1) + @(New-Rows 't2' @(5) @())) 'a' 'b' $CostRule 0.05).tasks
        Assert-True ($null -eq (Compare-Metric @(New-Rows 't1' @(1) @()) 'a' 'b' $CostRule 0.05))
    }

    It-Should '同一題跑很多次也算得完，而且抽樣的 p 值接近精確值' {
        $many = @(New-Rows 't1' @(1..20 | ForEach-Object { 1 + $_ / 1000 }) @(1..20 | ForEach-Object { 0.5 + $_ / 1000 }))
        $clock = [Diagnostics.Stopwatch]::StartNew()
        Assert-Equal '變好' (Compare-Metric $many 'a' 'b' $CostRule 0.05).verdict
        Assert-True ($clock.Elapsed.TotalSeconds -lt 20) '組合數爆掉了，沒有改用抽樣'
        $s = [double[][]]@(, [double[]](1, 2, 3, 4, 5, 3, 4, 5, 6, 7)); $exact = [BenchStats]::PValue($s, [int[]]@(5), 2, 200000, 20000)
        Assert-True ([Math]::Abs($exact - [BenchStats]::PValue($s, [int[]]@(5), 2, 1, 20000)) -lt 0.02) '抽樣跟列舉差太多'
    }

    It-Should '次數多到要抽樣時，同一份資料算兩次 p 值一樣' {
        $rows = @(1..4 | ForEach-Object { New-Rows "t$_" 1, 2, 3, 4, 5 2, 3, 4, 5, 6 })
        Assert-Equal (Compare-Metric $rows 'a' 'b' $CostRule 0.05).p (Compare-Metric $rows 'a' 'b' $CostRule 0.05).p
    }
}

Describe-Suite 'bench / 報告' {

    $criteria = [IO.File]::ReadAllText((Join-Path (Get-Location).Path 'bench/criteria.json')) | ConvertFrom-Json
    $mk = { param($Name, $Arm, $Extra) [pscustomobject](@{ name = $Name; suite = 'review'; task = 'c1'; arm = $Arm; valid = $true; invalidReason = ''; costUsd = 0.5; seconds = 60; claudeVersion = '1'; agents = @(); unexplainedUsd = 0; kind = 'bug'; what = '單號只有四碼'; outcome = 'caught'; items = @() } + $Extra) }
    $plan = [pscustomobject]@{ name = 'x'; arms = @('5.6.1', '5.7.0'); model = 'sonnet'; maxUsd = 5; runs = @('c1--5.6.1--1', 'c1--5.7.0--1', 'c1--5.7.0--2', 'c1--5.6.1--2' | ForEach-Object { [pscustomobject]@{ name = $_ } }); primary = 'review.caught'; criteria = $criteria; stub = $false }

    It-Should '不算數的那次不進比較，但花的錢照算、也要列出來' {
        $bad = & $mk 'c1--5.7.0--1' '5.7.0' @{}; $bad.valid = $false; $bad.invalidReason = 'hook 沒有跑'; $bad.costUsd = 2; $bad.outcome = 'missed'
        $r = New-BenchReport $plan @((& $mk 'c1--5.6.1--1' '5.6.1' @{}), (& $mk 'c1--5.7.0--2' '5.7.0' @{}), $bad)
        Assert-Match '有效 2、無效 1、沒跑 1｜花費 3\.00 美元' $r
        Assert-Match 'c1--5\.7\.0--1\*\* —— hook 沒有跑' $r
        Assert-Match '\*\*⑤ 抓錯率\*\* \| 100% \| 100%' $r '不算數的那次被算進抓錯率了'
    }

    It-Should '失敗後重跑成功的那次，不能從「沒跑」裡扣兩次' {
        $bad = & $mk 'c1--5.7.0--1' '5.7.0' @{}; $bad.valid = $false; $bad.invalidReason = 'nvm 擋下'; $bad.costUsd = 0
        $r = New-BenchReport $plan @((& $mk 'c1--5.6.1--1' '5.6.1' @{}), (& $mk 'c1--5.7.0--1' '5.7.0' @{}), (& $mk 'c1--5.7.0--2' '5.7.0' @{}), $bad)
        Assert-Match '有效 3、無效 1、沒跑 1｜' $r
    }

    It-Should '②→③：每件沒談到的事一列，只寫在 spec.md 的分開算，並印出那一行給人看' {
        $def = [pscustomobject]@{ traps = @([pscustomobject]@{ id = 'pickup'; what = '還能不能取餐'; match = '取餐' }) }
        $dm = { param($Name, $Message, $Spec) $x = & $mk $Name '5.7.0' @{ questions = 3; traps = @(Get-DefineOutcome $def $Message $Spec '') }; $x.suite = 'define'; $x.task = 'ask'; $x }
        $p = $plan.PSObject.Copy(); $p.arms = @('5.7.0')
        $r = New-BenchReport $p @((& $dm 'ask--5.7.0--1' '第 2 題：部分退款還能取餐嗎？' ''), (& $dm 'ask--5.7.0--2' '第 1 題：好？' '- 取餐不變'))
        Assert-Match '\| ask \| pickup：還能不能取餐 \| 1／2（另 1 次只寫在 spec\.md） \|' $r
        Assert-Match '\| ask \| 問了幾題 \| 3、3 \|' $r
        Assert-Match 'ask--5\.7\.0--1\*\* pickup → shown：第 2 題：部分退款還能取餐嗎？' $r
        Assert-Match '③ 沒談到的事他看得到 \| 50% \|' $r
    }

    It-Should '對不上的要列給人看' {
        $u = & $mk 'c1--5.7.0--1' '5.7.0' @{}; $u.outcome = 'unclear'; $u.items = @([pscustomobject]@{ level = '必修'; text = '別的問題' })
        $r = New-BenchReport $plan @((& $mk 'c1--5.6.1--1' '5.6.1' @{}), $u)
        Assert-Match '要人看一眼的' $r; Assert-Match '\[必修\] 別的問題' $r
    }

    It-Should '假的 claude 跑出來的報告要標明' {
        $p = $plan.PSObject.Copy(); $p.stub = $true
        Assert-Match '假的 claude' (New-BenchReport $p @(& $mk 'a' '5.6.1' @{}))
        Assert-True ((New-BenchReport $plan @(& $mk 'a' '5.6.1' @{})) -notmatch '假的 claude')
    }
}

Describe-Suite 'bench / 題庫的格式' {

    It-Should '每一題 ⑤：有錯的要有證明測試與對得上自己說明的關鍵字；底稿存在' {
        $root = (Get-Location).Path
        $cases = @(Get-ChildItem (Join-Path $root 'bench/review/cases') -Filter '*.json')
        Assert-True ($cases.Count -gt 0)
        foreach ($f in $cases) {
            $c = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json
            foreach ($b in @($c.base; $c.prior) | Where-Object { $_ }) { Assert-True (Test-Path (Join-Path $root "bench/review/bases/$b/bdd-docs/$b/spec.md")) "$($f.BaseName)：沒有底稿 $b" }
            if ($c.kind -eq 'clean') { Assert-Equal 0 @($c.edits).Count "$($f.BaseName)：乾淨的題目不該有改動"; continue }
            Assert-Equal 'bug' $c.kind $f.BaseName
            Assert-True (@($c.edits).Count -gt 0) "$($f.BaseName)：沒有放錯進去"
            Assert-Match $c.match $c.what "$($f.BaseName)：說明自己都對不上 match，reviewer 怎麼寫都不會算抓到"
            Assert-True (Test-Path ($f.FullName -replace '\.json$', '.proof.test.js')) "$($f.BaseName)：沒有證明測試"
        }
    }

    It-Should '每一題 ②→③：關鍵字對得上自己的說明、需求決議沒有先講；每件事有一條證明測試' {
        $root = Join-Path (Get-Location).Path 'bench/define'
        $dirs = @(Get-ChildItem $root -Directory)
        Assert-True ($dirs.Count -gt 0)
        foreach ($d in $dirs) {
            $def = [IO.File]::ReadAllText("$($d.FullName)/task.json") | ConvertFrom-Json; $spec = [IO.File]::ReadAllText("$($d.FullName)/spec.md")
            Assert-Match "(?m)^# $($def.feature) " $spec "$($d.Name)：標題對不上 feature"
            if ($def.answers) { Assert-True (Test-Path "$root/$($def.answers)/task.json") "$($d.Name)：沒有 $($def.answers) 這一題"; Assert-Equal 0 @($def.traps).Count; continue }
            Assert-True (@($def.traps).Count -gt 0) "$($d.Name)：沒有要看的事"
            $proof = [IO.File]::ReadAllText("$($d.FullName)/proof.test.js")
            foreach ($x in $def.traps) {
                Assert-Match $x.match $x.what "$($d.Name)/$($x.id)：說明自己都對不上 match"
                Assert-Equal '' ([regex]::Match($spec, $x.match).Value) "$($d.Name)/$($x.id)：需求決議已經講了"
                Assert-Equal 1 ([regex]::Matches($proof, "it\('\[$($x.id)\] ")).Count "$($d.Name)/$($x.id)：要剛好一條證明測試"
            }
        }
    }

    It-Should '題目的名稱不能撞（check 與報告只認名稱）' {
        $b = Join-Path (Get-Location).Path 'bench'
        $ids = @((Get-ChildItem "$b/define", "$b/build" -Directory).Name) + @((Get-ChildItem "$b/review/cases" -Filter '*.json').BaseName)
        Assert-Equal $ids.Count @($ids | Select-Object -Unique).Count
    }

    It-Should '受測的資料夾看不出是哪一題（代理看得到自己的路徑）' {
        $dirs = @(Get-ChildItem (Join-Path (Get-Location).Path 'bench/review/cases') -Filter '*.json' | ForEach-Object {
            $d = (Get-RunDir 'L' "$($_.BaseName)--5.7.0--1") -replace '\\', '/'
            Assert-Match '^L/_run/[0-9a-f]{8}$' $d "$($_.BaseName) 的路徑洩漏了題目"; $d })
        Assert-Equal $dirs.Count @($dirs | Select-Object -Unique).Count '兩題撞到同一個資料夾'
        Assert-True ([IO.File]::ReadAllText((Join-Path (Get-Location).Path 'bench/bench.ps1')) -match '\$dir = Get-RunDir \$WorkDir \$run\.name') 'bench.ps1 沒有用 Get-RunDir'
    }

    It-Should 'bench/ 不會出貨' {
        $pack = [IO.File]::ReadAllText((Join-Path (Get-Location).Path '.codex/scripts/pack.ps1'))
        Assert-True ($pack -notmatch "['""]bench") 'pack.ps1 提到了 bench'
    }
}
