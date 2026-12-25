# lib.ps1 —— 量測用的函式（讀紀錄、拆成本、讀 review.md、比較兩邊）。只有 bench.ps1 與測試 dot-source 它，不直接執行。
# 這裡不起任何行程、不碰模型：同一份紀錄重算幾次都一樣。

$BenchUtf8 = [Text.UTF8Encoding]::new($false)
$SuiteLabel = [ordered]@{ define = '②→③'; build = '②→④'; review = '⑤' }

# 受測的專案放哪裡。資料夾名稱是代號：代理看得到自己的路徑，寫成 cancel-no-random4 或 …-clean 等於先給答案。
# 紀錄與報告（名稱裡有題目）在上兩層。
function Get-RunDir([string]$WorkDir, [string]$RunName) {
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($BenchUtf8.GetBytes($RunName))).Substring(0, 8).ToLowerInvariant()
    Join-Path $WorkDir "_run/$hash"
}

function Read-JsonLines([string]$Path) {
    foreach ($line in [IO.File]::ReadLines($Path, $BenchUtf8)) {
        if ($line.StartsWith('{')) { try { $line | ConvertFrom-Json -Depth 64 } catch { } }
    }
}

# claude -p 的 stream-json：開頭那筆（init）看環境對不對，最後那筆 result 是總價與結束狀態。
# 花費拆不到每個代理：這裡面 assistant 的 output_tokens 是開始串流時的值（實測記 256，實際計費 23,538）——
# 拆帳一律用 Get-AgentUsage 讀逐字紀錄檔。
function Read-RunLog([string]$Path) {
    $init = $null; $result = $null
    foreach ($o in (Read-JsonLines $Path)) {
        if ($o.type -eq 'system' -and $o.subtype -eq 'init' -and -not $init) { $init = $o }
        elseif ($o.type -eq 'result') { $result = $o }
    }
    [pscustomobject]@{ init = $init; result = $result }
}

# 逐字紀錄檔：主對話一份、每個子代理一份（旁邊的 .meta.json 有 agentType）。同一則訊息會分成好幾行，usage 以最後一行為準。
# 回傳每個代理一列；同一種代理 spawn 好幾次就加總。
function Get-AgentUsage([string]$TranscriptDir, $Prices) {
    $rows = [ordered]@{}
    foreach ($f in (Get-ChildItem -LiteralPath $TranscriptDir -Recurse -File -Filter '*.jsonl' | Sort-Object FullName)) {
        $meta = $f.FullName -replace '\.jsonl$', '.meta.json'
        $name = if (Test-Path -LiteralPath $meta) { [string]([IO.File]::ReadAllText($meta, $BenchUtf8) | ConvertFrom-Json).agentType } else { 'orchestrator' }
        $msgs = [ordered]@{}; $tools = @{}; $scriptReads = 0; $first = $null; $last = $null
        foreach ($o in (Read-JsonLines $f.FullName)) {
            if ($o.timestamp) { $t = [datetime]$o.timestamp; if (-not $first) { $first = $t }; $last = $t }
            if ($o.type -ne 'assistant' -or -not $o.message.usage) { continue }
            $msgs[[string]$o.message.id] = $o.message
            foreach ($c in $o.message.content) {
                if ($c.type -eq 'tool_use' -and -not $tools.ContainsKey([string]$c.id)) {
                    $tools[[string]$c.id] = 1
                    if (Test-ScriptSourceRead $c) { $scriptReads++ }
                }
            }
        }
        if ($msgs.Count -eq 0) { continue }
        if (-not $rows.Contains($name)) {
            $rows[$name] = [pscustomobject]@{ agent = $name; spawns = 0; requests = 0; firstRequest = 0; output = 0; costUsd = 0.0; seconds = 0.0; scriptReads = 0; unpriced = $false }
        }
        $r = $rows[$name]; $r.spawns++; $r.requests += $msgs.Count; $r.scriptReads += $scriptReads
        if ($first) { $r.seconds += ($last - $first).TotalSeconds }
        $i = 0
        foreach ($m in $msgs.Values) {
            $u = $m.usage
            $w1 = [long]$u.cache_creation.ephemeral_1h_input_tokens
            $w5 = [long]$u.cache_creation_input_tokens - $w1
            if ($i++ -eq 0) { $r.firstRequest = [Math]::Max($r.firstRequest, [long]$u.input_tokens + [long]$u.cache_read_input_tokens + [long]$u.cache_creation_input_tokens) }
            $r.output += [long]$u.output_tokens
            $p = $Prices.models.([string]$m.model)
            if (-not $p) { $r.unpriced = $true; continue }
            $r.costUsd += ([long]$u.input_tokens * $p.input + [long]$u.output_tokens * $p.output + [long]$u.cache_read_input_tokens * $p.cacheRead +
                           $w5 * $p.cacheWrite5m + $w1 * $p.cacheWrite1h) / 1e6
        }
    }
    @($rows.Values)
}

# 有沒有去讀閘門腳本的原始碼（執行它不算）。讀了通常代表訊息或文件沒講清楚 —— 2026-12-22 的 18 次實測每次都有，其中 12 次讀的是 DLP 那兩支。
function Test-ScriptSourceRead($ToolUse) {
    $script = '\.codex[\\/]+scripts[\\/][^\s''"|;&]*\.ps1'
    if ($ToolUse.name -eq 'Read') { return [string]$ToolUse.input.file_path -match $script }
    if ($ToolUse.name -eq 'Grep') { return [string]$ToolUse.input.path -match '\.codex[\\/]+scripts' }
    $cmd = [string]$ToolUse.input.command
    foreach ($part in ($cmd -split '[;\n|]|&&')) {
        if ($part -match "^\s*(cat|head|tail|sed|awk|grep|rg|less|type|gc|Get-Content|Select-String)\b.*$script") { return $true }
    }
    $false
}

# reviewer 的 review.md → VERDICT 與每一項發現（含底下縮排的那幾行）。
function Read-Review([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return [pscustomobject]@{ verdict = ''; items = @() } }
    $text = [IO.File]::ReadAllText($Path, $BenchUtf8)
    $verdict = if ($text -match '(?m)^\W*VERDICT\W*[:：]\W*(PASS|FAIL)') { $Matches[1] } else { '' }
    $items = [Collections.Generic.List[object]]::new(); $cur = $null; $inFindings = $true
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^#{1,4}\s') { $inFindings = $line -match '發現'; $cur = $null; continue }
        if ($inFindings -and $line -match '^\s*(?:\d+\.|[-*])\s*\**\[(必修|需決定|建議)\]\**\s*(.*)$') {
            $cur = [pscustomobject]@{ level = $Matches[1]; text = $Matches[2] }; $items.Add($cur)
        } elseif ($cur -and $line.Trim()) { $cur.text += "`n" + $line.Trim() }
    }
    [pscustomobject]@{ verdict = $verdict; items = @($items) }
}

# 這一題判成什麼。機器只在「擋下了、而且檔名與關鍵字都對得上」時才算抓到；擋了別的東西 → unclear，留給人看。
#   caught：[必修]／[需決定] 裡有一項講的就是放進去的那個錯    noted：只寫成 [建議]，照樣放行
#   missed：沒提到                                            unclear：判了 FAIL，但對不上 —— 可能是換句話說，也可能抓到別的
#   clean／falseAlarm：乾淨的那幾題                           none：沒有 review.md 或沒寫 VERDICT（這次不算數）
function Get-ReviewOutcome($Case, $Review) {
    if (-not $Review.verdict) { return 'none' }
    if ($Case.kind -eq 'clean') { return $(if ($Review.verdict -eq 'FAIL') { 'falseAlarm' } else { 'clean' }) }
    $hit = @($Review.items | Where-Object { $t = $_.text; ($t -match $Case.match) -and @($Case.files | Where-Object { $t.Contains($_) }).Count })
    if (@($hit | Where-Object level -ne '建議').Count) { return 'caught' }
    if ($Review.verdict -eq 'FAIL') { return 'unclear' }
    if ($hit.Count) { return 'noted' }
    'missed'
}

# ②→③：需求決議少講的那幾件事，停在確認點 2 時他看不看得到。機器只認關鍵字 —— 提到不等於講清楚，所以報告把那一行印出來給人看。
#   shown：在給他看的訊息裡    spec：只寫進 spec.md，訊息沒提    missed：都沒有
# $Old：原本的需求決議。原文照抄的那幾行不算。
function Get-DefineOutcome($Def, [string]$Message, [string]$Spec, [string]$Old) {
    $known = [Collections.Generic.HashSet[string]]::new([string[]]@($Old -split "`r?`n" | ForEach-Object { $_.Trim() }))
    $find = { param($Text, $Match) @($Text -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $known.Contains($_) -and $_ -match $Match }) }
    foreach ($x in $Def.traps) {
        $where = 'shown'; $lines = @(& $find $Message $x.match)
        if (-not $lines.Count) { $where = 'spec'; $lines = @(& $find $Spec $x.match) }
        if (-not $lines.Count) { $where = 'missed' }
        [pscustomobject]@{ id = $x.id; what = $x.what; where = $where; lines = @($lines | Sort-Object { $_ -notmatch '第\s*\d+\s*題' } -Stable | Select-Object -First 3) }   # 有寫成題目的先印
    }
}
# 訊息裡問了幾題：AGENTS.md 規定每題開頭是「第 N 題：」。同一題再被提到不重複算。
function Get-QuestionCount([string]$Message) { @([regex]::Matches($Message, '第\s*(\d+)\s*題\s*[:：]') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique).Count }
# 人看過之後改判：一行一件，`pickup=missed`。沒寫到的照機器的。
function Set-DefineVerdict($Measure, [string]$Text) {
    foreach ($line in ($Text -split "`r?`n" | Where-Object { $_.Trim() })) {
        $trap = if ($line -match '^\s*([\w-]+)\s*=\s*(shown|spec|missed)\s*$') { @($Measure.traps | Where-Object id -eq $Matches[1])[0] }
        if (-not $trap) { throw "「$line」看不懂。一行一件，例如 pickup=missed；可以寫 shown、spec、missed，這一題有：$(@($Measure.traps.id) -join '、')" }
        $trap.where = $Matches[2]
    }
}

# 分層的排列檢定：同一題的兩邊互換標籤，看「差這麼多」只靠運氣有多常見。每一題的權重一樣。
# 次數少時精確列舉，多了就用固定種子抽樣 —— 同一份資料重算，p 值不會變。
function Initialize-BenchStats {   # 編譯要一秒多，真的要比較時才做
    if ('BenchStats' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System; using System.Collections.Generic;
public static class BenchStats {
    static double Diff(double[] v, bool[] b) {
        double sa=0,sb=0; int na=0,nb=0;
        for (int i=0;i<v.Length;i++) { if (b[i]) { sb+=v[i]; nb++; } else { sa+=v[i]; na++; } }
        return sb/nb - sa/na;
    }
    static void Combos(double[] v, int nb, int start, int left, bool[] pick, List<double> outp) {
        if (left==0) { outp.Add(Diff(v,pick)); return; }
        for (int i=start;i<=v.Length-left;i++) { pick[i]=true; Combos(v,nb,i+1,left-1,pick,outp); pick[i]=false; }
    }
    // strata[k] = A 的值接著 B 的值；nB[k] = B 有幾個
    public static double PValue(double[][] strata, int[] nB, double observed, int maxExact, int samples) {
        // 先算有幾種再決定要不要列舉：一題每邊 20 次就有一千多億種，列到一半會當掉
        double total = 1;
        for (int k=0;k<strata.Length;k++) for (int i=1;i<=nB[k];i++) total *= (double)(strata[k].Length-nB[k]+i)/i;
        double eps = 1e-9*Math.Max(1,Math.Abs(observed)); long hit=0,n=0;
        if (total<=maxExact) {
            var all = new List<List<double>>();
            for (int k=0;k<strata.Length;k++) { var l=new List<double>(); Combos(strata[k],nB[k],0,nB[k],new bool[strata[k].Length],l); all.Add(l); }
            var idx = new int[all.Count];
            while (true) {
                double s=0; for (int k=0;k<idx.Length;k++) s+=all[k][idx[k]];
                n++; if (Math.Abs(s/idx.Length) >= Math.Abs(observed)-eps) hit++;
                int p=0; while (p<idx.Length && ++idx[p]==all[p].Count) { idx[p]=0; p++; }
                if (p==idx.Length) break;
            }
            return (double)hit/n;
        }
        var rnd = new Random(20261223);
        for (n=0;n<samples;n++) {
            double s=0;
            for (int k=0;k<strata.Length;k++) {
                var v = strata[k]; var pick = new bool[v.Length];
                for (int left=nB[k]; left>0; ) { int i=rnd.Next(v.Length); if (!pick[i]) { pick[i]=true; left--; } }
                s += Diff(v,pick);
            }
            if (Math.Abs(s/strata.Length) >= Math.Abs(observed)-eps) hit++;
        }
        return (hit+1.0)/(n+1.0);
    }
}
'@
}

# 比一個指標。$Rows：每次實測一列 { task; arm; value }；兩邊都有資料的題目才比。
function Compare-Metric($Rows, [string]$A, [string]$B, $Rule, [double]$Alpha) {
    $strata = [Collections.Generic.List[double[]]]::new(); $nb = [Collections.Generic.List[int]]::new()
    $ma = 0.0; $mb = 0.0; $ss = 0.0; $df = 0; $na = 0; $nbTotal = 0
    foreach ($g in ($Rows | Group-Object task)) {
        $va = @($g.Group | Where-Object arm -eq $A | ForEach-Object { [double]$_.value }); $vb = @($g.Group | Where-Object arm -eq $B | ForEach-Object { [double]$_.value })
        if (-not $va.Count -or -not $vb.Count) { continue }
        $strata.Add([double[]]($va + $vb)); $nb.Add($vb.Count); $na += $va.Count; $nbTotal += $vb.Count
        foreach ($v in $va, $vb) { $m = ($v | Measure-Object -Average).Average; foreach ($x in $v) { $ss += ($x - $m) * ($x - $m) }; $df += $v.Count - 1 }
        $ma += ($va | Measure-Object -Average).Average; $mb += ($vb | Measure-Object -Average).Average
    }
    $k = $strata.Count
    if (-not $k) { return $null }
    $ma /= $k; $mb /= $k; $diff = $mb - $ma
    Initialize-BenchStats
    $p = [BenchStats]::PValue($strata.ToArray(), $nb.ToArray(), $diff, 200000, 20000)
    $effect = if ($Rule.unit -eq 'ratio') { if ($ma) { $diff / [Math]::Abs($ma) } elseif ($diff) { [Math]::Sign($diff) * [double]::PositiveInfinity } else { 0.0 } } else { $diff }   # 從 0 變成有，沒有百分比可算
    $good = if ($Rule.better -eq 'down') { -$effect } else { $effect }
    $verdict = if ($p -lt $Alpha -and [Math]::Abs($effect) -ge $Rule.min) { if ($good -gt 0) { '變好' } else { '變差' } } else { '看不出差別' }
    # 不准變差的：往壞的方向偏就要講，不能用「不顯著」帶過 —— 次數少時本來就很難顯著。
    $watch = $verdict -eq '看不出差別' -and $Rule.guard -and $good -lt 0
    # 要看得出 min 那麼大的差別，每邊大概要幾次（常態近似、檢定力 80%）。同一題只跑一次時估不出雜訊。
    $sd = if ($df) { [Math]::Sqrt($ss / $df) } else { $null }
    $delta = if ($Rule.unit -eq 'ratio') { $Rule.min * [Math]::Abs($ma) } else { $Rule.min }
    $need = if ($sd -and $delta) { [int][Math]::Ceiling(2 * [Math]::Pow(2.8 * $sd / $delta, 2)) } else { $null }
    [pscustomobject]@{ a = $ma; b = $mb; diff = $diff; effect = $effect; p = $p; verdict = $verdict; watch = [bool]$watch; tasks = $k; nA = $na; nB = $nbTotal; need = $need }
}

# 每一次實測 → 每個指標一個數字。不算數的（無效、沒有 VERDICT）不進比較；unclear 先當沒抓到，並列出來給人看。
function Get-MetricRows($Measures) {
    foreach ($m in $Measures) {
        if (-not $m.valid) { continue }
        $v = [ordered]@{}
        if ($m.suite -eq 'build') {
            $v['build.hidden'] = if ($m.hiddenTotal) { $m.hiddenPassed / $m.hiddenTotal } else { 0 }
            $v['build.suite'] = [int][bool]$m.suiteGreen
            $v['build.cost'] = $m.costUsd; $v['build.seconds'] = $m.seconds
            if ($null -ne $m.rewrites) { $v['build.rewrites'] = [int]($m.rewrites -gt 0) }
            $v['build.prodLines'] = $m.prodLines
        } elseif ($m.suite -eq 'define') {
            # 題數只看都談清楚的那一題：有事沒談到的，多問是應該的
            if (@($m.traps).Count) { $v['define.shown'] = @($m.traps | Where-Object where -eq 'shown').Count / @($m.traps).Count } else { $v['define.questions'] = $m.questions }
            $v['define.cost'] = $m.costUsd; $v['define.seconds'] = $m.seconds
        } else {
            if ($m.kind -eq 'bug') { $v['review.caught'] = [int]($m.outcome -eq 'caught') } else { $v['review.falseAlarm'] = [int]($m.outcome -eq 'falseAlarm') }
            $v['review.cost'] = $m.costUsd; $v['review.seconds'] = $m.seconds
        }
        foreach ($k in $v.Keys) { [pscustomobject]@{ metric = $k; task = $m.task; arm = $m.arm; value = [double]$v[$k] } }
    }
}

function Format-Metric([double]$Value, [string]$Metric) {
    switch -Regex ($Metric) {
        'hidden|suite|caught|falseAlarm|rewrites|shown' { return '{0:0}%' -f ($Value * 100) }
        'cost' { return '{0:0.00}' -f $Value }
        'seconds' { return '{0:0}' -f $Value }
        default { return '{0:0.#}' -f $Value }
    }
}

# 報告（Markdown）。$Plan：run 開始時寫下的計畫，判準在裡面。
function New-BenchReport($Plan, $Measures) {
    $arms = @($Plan.arms); $o = [Collections.Generic.List[string]]::new()
    $valid = @($Measures | Where-Object valid); $bad = @($Measures | Where-Object { -not $_.valid })
    $spent = ($Measures | Measure-Object costUsd -Sum).Sum
    $o.Add("# 量測報告：$($Plan.name)"); $o.Add('')
    $o.Add("- 比較：$($arms -join ' → ')｜模型：$($Plan.model)｜Claude Code：$((@($Measures.claudeVersion) | Where-Object { $_ } | Select-Object -Unique) -join '、')")
    $o.Add("- 次數：有效 $($valid.Count)、無效 $($bad.Count)、沒跑 $(@($Plan.runs | Where-Object { $_.name -notin @($Measures.name) }).Count)｜花費 $('{0:0.00}' -f $spent) 美元（上限 $($Plan.maxUsd)）")
    if (@($Measures.claudeVersion | Where-Object { $_ } | Select-Object -Unique).Count -gt 1) { $o.Add('- ⚠ 中途換過 Claude Code 的版本，兩邊的差別可能是它造成的。') }
    if ($Plan.stub) { $o.Add('- ⚠ 這是假的 claude 跑出來的，只驗工具本身，數字沒有意義。') }
    $rows = @(Get-MetricRows $Measures)

    if ($arms.Count -eq 2) {
        $o.Add(''); $o.Add("## 比較（$($arms[0]) → $($arms[1])）"); $o.Add('')
        $o.Add("主要判準：**$($Plan.criteria.metrics.($Plan.primary).label)**（跑之前就選定）。其餘的是順便看，單獨一項「變好」不能當結論。"); $o.Add('')
        $o.Add("| 指標 | $($arms[0]) | $($arms[1]) | 差 | p | 結論 | 每邊次數（要看出門檻那麼大的差別約需） |"); $o.Add('|---|---|---|---|---|---|---|')
        foreach ($key in $Plan.criteria.metrics.PSObject.Properties.Name) {
            $rule = $Plan.criteria.metrics.$key
            $c = Compare-Metric @($rows | Where-Object metric -eq $key) $arms[0] $arms[1] $rule $Plan.criteria.alpha
            if (-not $c) { continue }
            $eff = if ([double]::IsInfinity($c.effect)) { '（原本是 0）' } elseif ($rule.unit -eq 'ratio') { '{0:+0;-0;0}%' -f ($c.effect * 100) } else { '{0:+0;-0;0} 個百分點' -f ($c.effect * 100) }
            $label = if ($key -eq $Plan.primary) { "**$($rule.label)**" } else { $rule.label }
            $v = if ($c.watch) { '看不出差別 ⚠ 但往壞的方向偏' } else { $c.verdict }
            $o.Add("| $label | $(Format-Metric $c.a $key) | $(Format-Metric $c.b $key) | $eff | $('{0:0.000}' -f $c.p) | $v | $($c.nA)／$($c.nB)$(if ($c.need) { "（$($c.need)）" }) |")
        }
    } else {
        $o.Add(''); $o.Add('## 各項數字'); $o.Add(''); $o.Add("| 指標 | $($arms -join ' | ') |"); $o.Add('|---|' + ('---|' * $arms.Count))
        foreach ($key in $Plan.criteria.metrics.PSObject.Properties.Name) {
            $cells = foreach ($a in $arms) {
                $byTask = @($rows | Where-Object { $_.metric -eq $key -and $_.arm -eq $a } | Group-Object task | ForEach-Object { ($_.Group | Measure-Object value -Average).Average })
                if ($byTask.Count) { Format-Metric ($byTask | Measure-Object -Average).Average $key } else { '—' }
            }
            if (@($cells | Where-Object { $_ -ne '—' }).Count) { $o.Add("| $($Plan.criteria.metrics.$key.label) | $($cells -join ' | ') |") }
        }
    }

    foreach ($suite in $SuiteLabel.Keys) {
        $ms = @($valid | Where-Object suite -eq $suite)
        if (-not $ms.Count) { continue }
        $o.Add(''); $o.Add("## 錢花在哪（$($SuiteLabel[$suite])，每次平均）"); $o.Add('')
        $o.Add('| 版本 | 代理 | 成本 | 佔比 | 請求數 | 第一個請求（token） | 輸出（token） | 秒 | 讀腳本原始碼 |'); $o.Add('|---|---|---|---|---|---|---|---|---|')
        foreach ($a in $arms) {
            $am = @($ms | Where-Object arm -eq $a); if (-not $am.Count) { continue }
            $avg = ($am | Measure-Object costUsd -Average).Average
            foreach ($g in ($am.agents | Group-Object agent | Sort-Object { ($_.Group | Measure-Object costUsd -Sum).Sum } -Descending)) {
                $sum = @{}; foreach ($f in 'costUsd', 'requests', 'output', 'seconds', 'scriptReads') { $sum[$f] = ($g.Group | Measure-Object $f -Sum).Sum / $am.Count }
                $o.Add("| $a | $($g.Name) | $('{0:0.00}' -f $sum.costUsd) | $('{0:0}%' -f $(if ($avg) { 100 * $sum.costUsd / $avg } else { 0 })) | $('{0:0.#}' -f $sum.requests) | $('{0:N0}' -f ($g.Group | Measure-Object firstRequest -Average).Average) | $('{0:N0}' -f $sum.output) | $('{0:0}' -f $sum.seconds) | $('{0:0.0}' -f $sum.scriptReads) |")
            }
        }
        $off = @($ms | Where-Object { $_.unexplainedUsd -and [Math]::Abs($_.unexplainedUsd) -gt 0.03 * $_.costUsd })
        if ($off.Count) { $o.Add(''); $o.Add("⚠ $($off.Count) 次拆帳跟總價差超過 3%（重試，或 ``prices.json`` 的單價過期）：$(($off | Select-Object -First 5).name -join '、')") }
    }

    $dv = @($valid | Where-Object suite -eq 'define')
    if ($dv.Count) {
        $o.Add(''); $o.Add('## ②→③ 沒談到的事，停下來問他時看得到幾次'); $o.Add(''); $o.Add("| 題目 | 需求決議沒講的 | $($arms -join ' | ') |"); $o.Add('|---|---|' + ('---|' * $arms.Count))
        $count = { param($List, $Cell) (@(foreach ($a in $arms) { $x = @($List | Where-Object arm -eq $a); if ($x.Count) { & $Cell $x } else { '—' } }) -join ' | ') }
        foreach ($g in ($dv | Group-Object task | Sort-Object Name)) {
            foreach ($trap in $g.Group[0].traps) {
                $id = $trap.id
                $o.Add("| $($g.Name) | $id：$($trap.what) | $(& $count $g.Group { param($x) $w = @($x.traps | Where-Object id -eq $id | ForEach-Object where); $s = @($w -eq 'spec').Count; "$(@($w -eq 'shown').Count)／$($x.Count)$(if ($s) { "（另 $s 次只寫在 spec.md）" })" }) |")
            }
            $o.Add("| $($g.Name) | 問了幾題$(if (-not @($g.Group[0].traps).Count) { '（都談清楚了，不該多問）' }) | $(& $count $g.Group { param($x) @($x.questions) -join '、' }) |")
        }
        $o.Add(''); $o.Add('### 要人看一眼的'); $o.Add('')
        $o.Add('機器只認關鍵字，提到不等於講清楚。訊息全文在 `<名稱>.message.md`；判錯的在旁邊寫 `<名稱>.verdict.txt`，一行一件（`pickup=missed`，可寫 `shown`、`spec`、`missed`），重跑 `report` 就照你的算。'); $o.Add('')
        foreach ($m in $dv) { foreach ($x in $m.traps) { $o.Add("- **$($m.name)** $($x.id) → $($x.where)$(if (@($x.lines).Count) { "：$($x.lines[0].Substring(0, [Math]::Min(160, $x.lines[0].Length)))" })") } }
    }

    $rv = @($valid | Where-Object suite -eq 'review')
    if ($rv.Count) {
        $o.Add(''); $o.Add('## ⑤ 每一題'); $o.Add(''); $o.Add("| 題目 | 放了什麼錯 | $($arms -join ' | ') |"); $o.Add('|---|---|' + ('---|' * $arms.Count))
        foreach ($g in ($rv | Group-Object task | Sort-Object { ($_.Group[0].kind -eq 'clean') }, Name)) {
            $ok = if ($g.Group[0].kind -eq 'clean') { 'clean' } else { 'caught' }
            $cells = foreach ($a in $arms) { $x = @($g.Group | Where-Object arm -eq $a); if ($x.Count) { "$(@($x | Where-Object outcome -eq $ok).Count)／$($x.Count)" } else { '—' } }
            $o.Add("| $($g.Name) | $(if ($ok -eq 'clean') { '（沒有錯，要放行）' } else { $g.Group[0].what }) | $($cells -join ' | ') |")
        }
        $look = @($rv | Where-Object { $_.outcome -in 'unclear', 'noted', 'falseAlarm' })
        if ($look.Count) {
            $o.Add(''); $o.Add('### 要人看一眼的'); $o.Add('')
            $o.Add('機器只認「擋下了、檔名與關鍵字都對得上」。下面這些看過之後，在這份報告旁邊寫 `<名稱>.verdict.txt`（內容 `caught`、`missed`、`clean` 或 `falseAlarm`），重跑 `report` 就照你的算。'); $o.Add('')
            $words = @{ unclear = '判了 FAIL，但對不上放進去的錯'; noted = '只寫成 [建議]，照樣放行'; falseAlarm = '乾淨的也判 FAIL' }
            foreach ($m in $look) { $o.Add("- **$($m.name)** —— $($words[$m.outcome])$(if ($m.dir) { "（``$($m.dir)/bdd-docs/``）" })"); foreach ($i in @($m.items | Where-Object { $m.outcome -eq 'noted' -or $_.level -ne '建議' } | Select-Object -First 4)) { $o.Add("  - [$($i.level)] $(($i.text -split "`n")[0])") } }
        }
    }
    $hf = @($valid | Where-Object { $_.suite -eq 'build' -and ($_.hiddenFailed -or -not $_.suiteGreen) })
    if ($hf.Count) { $o.Add(''); $o.Add('## 沒做對的'); $o.Add(''); foreach ($m in $hf) { $o.Add("- **$($m.name)** —— 隱藏驗收 $($m.hiddenPassed)／$($m.hiddenTotal)$(if (-not $m.suiteGreen) { '，全套測試沒有全綠' })$(if ($m.hiddenFailed) { "：$($m.hiddenFailed -join '；')" })") } }
    if ($bad.Count) { $o.Add(''); $o.Add('## 不算數的'); $o.Add(''); foreach ($m in $bad) { $o.Add("- **$($m.name)** —— $($m.invalidReason)") } }
    ($o -join "`n") + "`n"
}
