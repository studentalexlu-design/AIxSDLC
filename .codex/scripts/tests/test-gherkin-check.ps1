# test-gherkin-check.ps1
# gherkin-check 是 reviewer 的 oracle：它說綠，reviewer 就不再逐字人工比對。所以它最危險的失效是「該紅的時候綠」——
# 改了一個字、刪了一條既有 scenario、改了既有 step 的措辭，每一種都要有一條必紅的案例。

$GcScript = (Resolve-Path '.codex/scripts/gherkin-check.ps1').Path
$GcRoot   = Join-Path ([IO.Path]::GetTempPath()) 'codex-gherkin-check-tests'
$GcUtf8   = [Text.UTF8Encoding]::new($false)

$GcSpec = @'
# cancel-order —— 客戶可以取消還沒出貨的訂單

## 需求決議
- 已出貨的不能取消

## 驗收條件

```gherkin
# feature-id: cancel-order
Feature: 取消訂單
  Scenario: 未出貨的訂單可以取消
    Given 訂單 1001 的狀態是「已付款」
    When 客戶取消訂單 1001
    Then 訂單 1001 的狀態變成「已取消」

  Scenario: 已出貨的訂單不能取消
    Given 訂單 1002 的狀態是「已出貨」
    When 客戶取消訂單 1002
    Then 系統拒絕並顯示「已出貨的訂單不能取消」
```

驗收層：application service
'@

$GcFeature = @'
# feature-id: cancel-order
# language: en
@orders
Feature: 取消訂單
  Scenario: 未出貨的訂單可以取消
    Given 訂單 1001 的狀態是「已付款」
    When 客戶取消訂單 1001
    Then 訂單 1001 的狀態變成「已取消」

  @regression
  Scenario: 已出貨的訂單不能取消
    Given 訂單 1002 的狀態是「已出貨」
    When 客戶取消訂單 1002
    Then 系統拒絕並顯示「已出貨的訂單不能取消」
'@

function New-GcProject([string]$feature = $GcFeature, [string]$spec = $GcSpec, [switch]$Git) {
    Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path (Join-Path $GcRoot 'bdd-docs/cancel-order') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $GcRoot 'tests/Features') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $GcRoot 'bdd-docs/cancel-order/spec.md'), $spec, $GcUtf8)
    [IO.File]::WriteAllText((Join-Path $GcRoot 'tests/Features/CancelOrder.feature'), $feature, $GcUtf8)
    if ($Git) {
        Push-Location $GcRoot
        try {
            git init -q 2>$null; git add -A 2>$null
            git -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m base 2>$null
        } finally { Pop-Location }
    }
}

# {test 名稱 = outcome} → 最小的 TRX（有 Results 與 TestDefinitions，跟 dotnet test --logger trx 同構）
function New-GcTrx([hashtable]$tests, [hashtable]$descriptions = @{}) {
    $res = ''; $defs = ''; $i = 0
    $total = $tests.Count; $ne = @($tests.Values | Where-Object { $_ -eq 'NotExecuted' }).Count
    foreach ($k in $tests.Keys) {
        $i++; $id = "00000000-0000-0000-0000-{0:D12}" -f $i
        $e = [Security.SecurityElement]::Escape($k)   # Outline 的名稱帶雙引號
        $res  += "<UnitTestResult testId=""$id"" testName=""$e"" outcome=""$($tests[$k])"" />"
        $desc = if ($descriptions[$k]) { "<Description>$($descriptions[$k])</Description>" } else { '' }
        $defs += "<UnitTest name=""$e"" id=""$id"">$desc<TestMethod className=""Tests.CancelOrderFeature"" name=""$e"" /></UnitTest>"
    }
    return "<TestRun xmlns=""http://microsoft.com/schemas/VisualStudio/TeamTest/2010""><Results>$res</Results><TestDefinitions>$defs</TestDefinitions><ResultSummary outcome=""Completed""><Counters total=""$total"" executed=""$($total - $ne)"" passed=""$($total - $ne)"" failed=""0"" notExecuted=""$ne"" inconclusive=""0"" /></ResultSummary></TestRun>"
}

function Set-GcFeature([string]$text) { [IO.File]::WriteAllText((Join-Path $GcRoot 'tests/Features/CancelOrder.feature'), $text, $GcUtf8) }

function Invoke-Gc([hashtable]$extra = @{}) {
    Push-Location $GcRoot
    try {
        $p = @{ Feature = 'tests/Features/CancelOrder.feature'; Json = $true }
        foreach ($k in $extra.Keys) { $p[$k] = $extra[$k] }
        $r = Invoke-Script $GcScript -Params $p
        $r | Add-Member -NotePropertyName json -NotePropertyValue $(try { $r.stdout | ConvertFrom-Json } catch { $null })
        return $r
    } finally { Pop-Location }
}

function Set-GcFile([string]$rel, [string]$text) {
    $full = Join-Path $GcRoot $rel
    New-Item -ItemType Directory -Path (Split-Path $full) -Force | Out-Null
    [IO.File]::WriteAllText($full, $text, $GcUtf8)
}
function Save-Gc { git -C $GcRoot add -A 2>$null; git -C $GcRoot -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m more 2>$null }
function Assert-GcGreen($r, [string]$why) { Assert-Equal 0 $r.exit "$why；stdout: $($r.stdout) stderr: $($r.stderr)" }
function Use-Gc([scriptblock]$body) { try { & $body } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue } }

# 好幾份 .feature／結果檔一起給（delivery-check 的叫法）：Invoke-Script 只傳得了字串，包一層、在同一個行程裡用陣列叫。
# 包裝檔放在 $GcRoot 外面 —— 放裡面的話它自己就是一個「比結果檔新的檔」。
function Invoke-GcMany([string[]]$features, [string[]]$results = @(), [switch]$All) {
    $q = { param($xs) (@($xs | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" })) -join ',' }
    $line = "& '$($GcScript -replace "'", "''")' -Feature @($(& $q $features))"
    if ($results.Count) { $line += " -TestResults @($(& $q $results))" }
    if ($All) { $line += ' -AllFeatures' }
    $wrapper = "$GcRoot-run.ps1"
    [IO.File]::WriteAllText($wrapper, "$line -Json`nexit `$LASTEXITCODE`n", $GcUtf8)
    Push-Location $GcRoot
    try {
        $r = Invoke-Script $wrapper
        $r | Add-Member -NotePropertyName json -NotePropertyValue $(try { $r.stdout | ConvertFrom-Json } catch { $null })
        return $r
    } finally { Pop-Location; Remove-Item $wrapper -Force -ErrorAction SilentlyContinue }
}

Describe-Suite 'gherkin-check / 逐字照抄 spec.md' {

    It-Should '逐字一致（加了 tag、註解、# language）→ 綠' {
        New-GcProject
        try {
            $r = Invoke-Gc
            Assert-Equal 0 $r.exit "stdout: $($r.stdout) stderr: $($r.stderr)"
            Assert-Equal 'bdd-docs/cancel-order/spec.md' $r.json.results[0].spec '沒有從 # feature-id: 找回 spec.md'
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '步驟改了一個字 → 紅（使用者批准的是那些字）' {
        New-GcProject ($GcFeature -replace '狀態變成「已取消」', '狀態改成「已取消」')
        try {
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit
            Assert-Match '狀態變成「已取消」' (@($r.json.results[0].missing_steps | ForEach-Object { $_.step }) -join '|')
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'spec 的 scenario 標題被改了 → 紅' {
        New-GcProject ($GcFeature -replace 'Scenario: 已出貨的訂單不能取消', 'Scenario: 出貨後不能取消')
        try {
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit
            Assert-Equal '已出貨的訂單不能取消' @($r.json.results[0].missing_scenarios)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '共用的 Given 搬進 Background 也算照抄' {
        $f = @'
# feature-id: cancel-order
Feature: 取消訂單
  Background:
    Given 訂單 1001 的狀態是「已付款」
  Scenario: 未出貨的訂單可以取消
    When 客戶取消訂單 1001
    Then 訂單 1001 的狀態變成「已取消」
  Scenario: 已出貨的訂單不能取消
    Given 訂單 1002 的狀態是「已出貨」
    When 客戶取消訂單 1002
    Then 系統拒絕並顯示「已出貨的訂單不能取消」
'@
        New-GcProject $f
        try {
            $r = Invoke-Gc
            Assert-Equal 0 $r.exit "stdout: $($r.stdout)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '有 ## 迭代 2 時預設只比最後一次的區塊' {
        $spec = $GcSpec + @'


## 迭代 2 —— 已出貨可以退貨

```gherkin
# feature-id: cancel-order
Feature: 取消訂單
  Scenario: 已出貨的訂單改走退貨
    Given 訂單 1003 的狀態是「已出貨」
    When 客戶申請退貨 1003
    Then 系統建立退貨單
```
'@
        New-GcProject -spec $spec
        try {
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit '迭代 2 的 scenario 還沒落地卻通過了'
            Assert-Equal 2 $r.json.results[0].iteration
            Assert-Equal '已出貨的訂單改走退貨' @($r.json.results[0].missing_scenarios)[0]
            $r = Invoke-Gc @{ Iteration = 1 }
            Assert-Equal 0 $r.exit "指定迭代 1 時應該只比第 1 次；stdout: $($r.stdout)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'gherkin-check / 既有的 scenario 與 step 不動（跟 git HEAD 比）' {

    It-Should '刪掉一條既有 scenario → 紅（QA 的工作區，刪了不會有測試變紅）' {
        # HEAD 裡多一條 QA 自己加的 scenario；這次的 .feature 把它弄丟了。
        $withQa = $GcFeature + @'

  Scenario: QA 加的：取消後庫存回補
    Given 訂單 1001 的狀態是「已付款」
    When 客戶取消訂單 1001
    Then 商品 A 的庫存加回 1
'@
        New-GcProject $withQa -Git
        Set-GcFeature $GcFeature
        try {
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit '既有 scenario 被刪卻通過了'
            Assert-Equal 'QA 加的：取消後庫存回補' @($r.json.results[0].removed_scenarios)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '改了既有 step 的措辭 → 紅；這次迭代明講要改的同名 scenario 不算' {
        $withQa = $GcFeature + @'

  Scenario: QA 加的：取消後庫存回補
    Given 訂單 1001 的狀態是「已付款」
    When 客戶取消訂單 1001
    Then 商品 A 的庫存加回 1
'@
        New-GcProject $withQa -Git
        Set-GcFeature ($withQa -replace '商品 A 的庫存加回 1', '商品 A 的庫存回補 1')
        try {
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit '既有 step 被改了措辭卻通過了'
            Assert-Match '庫存加回 1' (@($r.json.results[0].removed_steps | ForEach-Object { $_.step }) -join '|')
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }

        # 同一個改法，但 spec 的這次迭代明講要改那一條 → 不是違規
        $spec = $GcSpec + @'


## 迭代 2 —— 庫存回補的措辭

```gherkin
Feature: 取消訂單
  Scenario: QA 加的：取消後庫存回補
    Given 訂單 1001 的狀態是「已付款」
    When 客戶取消訂單 1001
    Then 商品 A 的庫存回補 1
```
'@
        New-GcProject $withQa -spec $spec -Git
        Set-GcFeature ($withQa -replace '商品 A 的庫存加回 1', '商品 A 的庫存回補 1')
        try {
            $r = Invoke-Gc
            Assert-Equal 0 $r.exit "spec 明講要改的那一條被當成違規；stdout: $($r.stdout)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# 上一個需求 stock-alert 做完、沒 commit，這次做 cancel-order。實測（bench 的 stacked-lost-scenario）：這次刪掉上一個需求的
# 一條 scenario、回報沒列時，reviewer 3 次都沒看出來，⑥ 也沒提 —— 測試照樣全綠，HEAD 裡又沒有那個檔可以比。
$OtherFeature = @"
# feature-id: stock-alert
Feature: 庫存提醒
  Scenario: 低於門檻就提醒
    Given 商品 A 的庫存是 3
    When 檢查庫存
    Then 提醒「商品 A 快賣完了」

  Scenario: 剛好等於門檻不提醒
    Given 商品 A 的庫存是 5
    When 檢查庫存
    Then 沒有提醒
"@
$OtherSpec = "# stock-alert —— 庫存太低時提醒`n`n## 驗收條件`n`n``````gherkin`n$OtherFeature`n```````n`n驗收層：application service`n"
$OtherDone = "$OtherSpec`n## 交付 —— 2026-12-01`n怎麼驗的：dotnet test`n殘留風險：無`n"
$OtherLost = $OtherFeature -replace '(?s)\n\n  Scenario: 剛好等於門檻不提醒.*$', "`n"
$Reworded = $OtherFeature -replace '沒有提醒', '不會提醒'
$OtherPath = 'tests/Features/StockAlert.feature'
# $scope：這次的 spec 的「改動範圍」（不給就沒有那一節）
function New-GcStacked([string]$other = $OtherFeature, [string]$otherSpec = $OtherDone, [string]$scope = '') {
    New-GcProject -spec $(if ($scope) { $GcSpec -replace '## 驗收條件', "## 改動範圍`n$scope`n`n## 驗收條件" } else { $GcSpec }) -Git
    Set-GcFile 'bdd-docs/stock-alert/spec.md' $otherSpec
    if ($other) { Set-GcFile $OtherPath $other }
}
function Get-Lost($r)    { return (@($r.json.other_features | ForEach-Object { $_.lost_scenarios }) -join '|') }
function Get-Changed($r) { return (@($r.json.other_features | ForEach-Object { $_.changed_steps } | ForEach-Object { $_.step }) -join '|') }

Describe-Suite 'gherkin-check / 其他需求還沒 commit 的 .feature（疊著做：上一個需求做完沒 commit，接著做這一個）' {

    It-Should '上一個需求的 scenario 少了一條、改了一個字 → 紅，指出哪個檔哪一條；沒動 → 綠' {
        Use-Gc {
            New-GcStacked
            Assert-GcGreen (Invoke-Gc) '上一個需求沒被動到卻紅了'
            Set-GcFile $OtherPath $OtherLost
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit "上一個需求的 scenario 被刪卻通過了：$($r.stdout)"
            Assert-Equal '剛好等於門檻不提醒' (Get-Lost $r)
            Assert-Equal $OtherPath $r.json.other_features[0].feature
            Assert-True $r.json.results[0].passed '這次的 .feature 自己沒問題，不該算在它頭上'
            Set-GcFile $OtherPath $Reworded
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit '上一個需求的 step 被改了措辭卻通過了'
            Assert-Equal 'Then 沒有提醒' (Get-Changed $r)
        }
    }

    It-Should '訊息講清楚三條路：還原、寫進「既有測試」、不是這次改的不要動' {
        Use-Gc {
            New-GcStacked $OtherLost
            $r = Invoke-Gc @{ Json = $false }
            Assert-Equal 2 $r.exit
            Assert-Match 'StockAlert\.feature.*剛好等於門檻不提醒' ($r.stderr -replace '\s+', ' ')
            Assert-Match '還原' $r.stderr
            Assert-Match '既有測試' $r.stderr
            Assert-Match '不要動它' $r.stderr '沒講的話 implementer 會把使用者自己改的還原掉'
        }
    }

    It-Should '這次的「改動範圍」在「既有測試」寫了那一條 → 綠；寫在「不動」或別的行 → 照樣紅' {
        Use-Gc {
            New-GcStacked $OtherLost -scope "- 既有行為：無`n- 既有測試：`n  - 刪掉「剛好等於門檻不提醒」`n- 不動：無"
            Assert-GcGreen (Invoke-Gc) '使用者核准要刪的那一條被擋'
            New-GcStacked $OtherLost -scope "- 既有行為：無`n- 既有測試：無`n- 不動：剛好等於門檻不提醒"
            Assert-Equal 2 (Invoke-Gc).exit '寫在「不動」的那一條被刪，卻當成核准過'
        }
    }

    It-Should '另一個需求還沒做完（沒有「交付」、沒有 PASS 的審核；或迭代 2 還沒落地）→ 綠' {
        Use-Gc {
            New-GcStacked $OtherLost $OtherSpec
            Assert-GcGreen (Invoke-Gc) '做到一半的需求被當成少了 scenario'
            $iter2 = "$OtherDone`n## 迭代 2 —— 補貨後取消提醒`n`n``````gherkin`n# feature-id: stock-alert`nFeature: 庫存提醒`n  Scenario: 補貨後取消提醒`n    When 補貨`n    Then 沒有提醒`n```````n"
            New-GcStacked $OtherFeature $iter2
            Assert-GcGreen (Invoke-Gc) '迭代 2 才剛定案就要求它落地'
            Set-GcFile $OtherPath $OtherLost
            Assert-Equal '剛好等於門檻不提醒' (Get-Lost (Invoke-Gc)) '迭代 1 交付過的那幾條沒有人看'
        }
    }

    It-Should '沒寫「交付」但審核是 PASS → 當成做完了；FAIL → 還在修，不比' {
        Use-Gc {
            New-GcStacked $OtherLost "$OtherSpec`n## 交付範圍`n只交程式碼`n"
            Set-GcFile 'bdd-docs/stock-alert/review.md' "VERDICT: FAIL`n"
            Assert-GcGreen (Invoke-Gc) '「交付範圍」被當成「交付」，或 FAIL 被當成做完'
            Set-GcFile 'bdd-docs/stock-alert/review.md' "VERDICT: PASS`n"
            Assert-Equal '剛好等於門檻不提醒' (Get-Lost (Invoke-Gc))
        }
    }
}

Describe-Suite 'gherkin-check / 其他需求的 .feature：commit 過的、歷史、核准過的、-OthersOnly' {

    It-Should '已經 commit 的別的 .feature：刪掉一條或整個檔 → 紅；搬位置、分成兩個檔 → 綠' {
        Use-Gc {
            New-GcStacked; Save-Gc
            Set-GcFile $OtherPath $OtherLost
            Assert-Equal '剛好等於門檻不提醒' (Get-Lost (Invoke-Gc))
            Remove-Item (Join-Path $GcRoot $OtherPath)
            Assert-Equal '低於門檻就提醒|剛好等於門檻不提醒' (Get-Lost (Invoke-Gc)) '整個檔刪掉反而沒事'
            Set-GcFile 'tests/Features/Stock/StockAlert.feature' $OtherFeature
            Assert-GcGreen (Invoke-Gc) '搬位置被當成刪掉'
            Set-GcFile 'tests/Features/Stock/StockAlert.feature' $OtherLost
            Set-GcFile 'tests/Features/Stock/Edge.feature' ($OtherFeature -replace '(?s)  Scenario: 低於門檻就提醒.*?\n\n', '')
            Assert-GcGreen (Invoke-Gc) '分成兩個檔被當成刪掉'
            # 一份早就 commit（前端），另一份是新加的、還沒 commit（後端）：要合起來看
            New-GcStacked $OtherLost; Save-Gc
            Set-GcFile 'tests/Features/Edge.feature' ($OtherFeature -replace '(?s)  Scenario: 低於門檻就提醒.*?\n\n', '')
            Assert-GcGreen (Invoke-Gc) '同一個需求的兩個檔只有一個還沒 commit，另一個檔的情境被當成不見了'
        }
    }

    It-Should '兩個需求有同名的 scenario：這次的 spec 有「查不到商品」，不代表可以刪上一個需求的那一條' {
        Use-Gc {
            $dup = $OtherFeature -replace '剛好等於門檻不提醒', '已出貨的訂單不能取消'
            New-GcStacked ($dup -replace '(?s)\n\n  Scenario: 已出貨的訂單不能取消.*$', "`n") ($OtherDone -replace '剛好等於門檻不提醒', '已出貨的訂單不能取消')
            Assert-Equal '已出貨的訂單不能取消' (Get-Lost (Invoke-Gc))
        }
    }

    It-Should '歷史上就跟舊 spec 不一樣的（HEAD 裡已經是這樣）→ 綠；上一個需求加在既有檔、沒 commit 的那條不見 → 紅' {
        Use-Gc {
            # 舊 spec 有兩條，HEAD 的 .feature 只剩一條、措辭也改過（QA commit 的）；這次只在檔尾加註解
            New-GcStacked ($OtherLost -replace '快賣完了', '要補貨了'); Save-Gc
            Set-GcFile $OtherPath (($OtherLost -replace '快賣完了', '要補貨了') + "`n# QA 的註記`n")
            Assert-GcGreen (Invoke-Gc) '早就 commit 的差異算到這次頭上'
            # HEAD 的 spec 只有迭代 1；迭代 2 交付了、沒 commit，加的那一條後來不見了
            New-GcStacked; Save-Gc
            $iter2 = "$OtherDone`n## 迭代 2 —— 補貨後取消提醒`n`n``````gherkin`n# feature-id: stock-alert`nFeature: 庫存提醒`n  Scenario: 補貨後取消提醒`n    When 補貨`n    Then 沒有提醒`n```````n`n## 交付 —— 2026-12-02`n殘留風險：無`n"
            Set-GcFile 'bdd-docs/stock-alert/spec.md' $iter2
            Set-GcFile $OtherPath "$OtherFeature`n# 迭代 2 加的那一條被刪了`n"
            Assert-Equal '補貨後取消提醒' (Get-Lost (Invoke-Gc))
        }
    }

    It-Should '改成某一份 spec 核准過的寫法 → 綠（迭代 2 改了迭代 1 那一條，HEAD 是舊的）' {
        Use-Gc {
            New-GcStacked; Save-Gc
            Set-GcFile 'bdd-docs/stock-alert/spec.md' "$OtherDone`n## 迭代 2 —— 措辭`n`n``````gherkin`n# feature-id: stock-alert`nFeature: 庫存提醒`n  Scenario: 剛好等於門檻不提醒`n    Given 商品 A 的庫存是 5`n    When 檢查庫存`n    Then 不會提醒`n```````n"
            Set-GcFile $OtherPath $Reworded
            Assert-GcGreen (Invoke-Gc) '照核准過的寫法改，卻被當成改了措辭'
        }
    }

    It-Should 'Background 被改 → 紅；核准過刪整個檔（既有測試寫檔名）、git mv 搬位置 → 綠' {
        Use-Gc {
            $withBg = $OtherFeature -replace 'Feature: 庫存提醒', "Feature: 庫存提醒`n  Background:`n    Given 門檻是 5"
            $spec = $OtherDone.Replace($OtherFeature, $withBg)
            New-GcStacked $withBg $spec
            Assert-GcGreen (Invoke-Gc) '有 Background、沒被動到'
            Set-GcFile $OtherPath ($withBg -replace '門檻是 5', '門檻是 6')
            Assert-Equal 'Given 門檻是 5' (Get-Changed (Invoke-Gc))
            New-GcStacked -scope "- 既有測試：刪掉 StockAlert.feature（功能下架）"; Save-Gc
            Remove-Item (Join-Path $GcRoot $OtherPath)
            Assert-GcGreen (Invoke-Gc) '使用者核准刪掉的整個檔被擋'
            New-GcStacked; Save-Gc
            git -C $GcRoot mv $OtherPath 'tests/Features/Moved.feature' 2>$null
            Assert-GcGreen (Invoke-Gc) 'git mv 被當成刪掉'
            Set-GcFile 'tests/Features/Moved.feature' $OtherLost
            Assert-Equal '剛好等於門檻不提醒' (Get-Lost (Invoke-Gc)) '搬位置同時少了一條'
        }
    }

    It-Should '-OthersOnly：這次沒有 .feature（bug 修復、重構）也查得到' {
        Use-Gc {
            New-GcStacked $OtherLost
            Push-Location $GcRoot
            try { $r = Invoke-Script $GcScript -Params @{ OthersOnly = $true; Json = $true } } finally { Pop-Location }
            Assert-Equal 2 $r.exit "stdout: $($r.stdout) stderr: $($r.stderr)"
            Assert-Match '剛好等於門檻不提醒' $r.stdout
        }
    }
}

# 迭代 1 交付了、沒 commit，接著做迭代 2。只跟 git HEAD 比的話，HEAD 裡沒有這個檔，迭代 1 的情境被刪掉還是綠。
$Done1 = "$GcSpec`n`n## 交付 —— 2026-12-01`n殘留風險：無`n"
$Third = "  Scenario: 已出貨的訂單改走退貨`n    Given 訂單 1003 的狀態是「已出貨」`n    When 客戶申請退貨 1003`n    Then 系統建立退貨單`n"
$Both  = "$GcFeature`n`n$Third"
$LostTitle = '已出貨的訂單不能取消'
$Lost  = $Both -replace '(?s)  @regression\n  Scenario: 已出貨的訂單不能取消.*?\n\n', ''
# $scenarios：迭代 N 的 Gherkin 區塊內容；$scope：那一次的「改動範圍」
function New-GcIter([int]$n, [string]$scenarios, [string]$scope = '') {
    "`n## 迭代 $n —— 第 $n 次`n`n$(if ($scope) { "### 改動範圍`n$scope`n`n" })``````gherkin`n# feature-id: cancel-order`nFeature: 取消訂單`n$scenarios```````n`n驗收層：application service`n"
}
# repo 有 HEAD，但 .feature 與 spec.md 都還沒 commit
function New-GcUncommitted([string]$feature, [string]$spec) {
    New-GcProject -feature $feature -spec $spec
    git -C $GcRoot init -q 2>$null
    git -C $GcRoot -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q --allow-empty -m base 2>$null
}
function Get-Removed($r)      { return (@($r.json.results | ForEach-Object { $_.removed_scenarios }) -join '|') }
function Get-RemovedSteps($r) { return (@($r.json.results | ForEach-Object { $_.removed_steps } | ForEach-Object { $_.step }) -join '|') }

Describe-Suite 'gherkin-check / 同一塊功能的下一次迭代：前幾次交付過、還沒 commit 的情境' {

    It-Should '迭代 1 的情境少了一條、改了一個字 → 紅，算在這次的 .feature 頭上；都在 → 綠' {
        Use-Gc {
            $spec = $Done1 + (New-GcIter 2 $Third)
            New-GcUncommitted $Both $spec
            Assert-GcGreen (Invoke-Gc) '迭代 1 的都在卻紅了'
            Set-GcFeature $Lost
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit "迭代 1 的 scenario 被刪卻通過了：$($r.stdout)"
            Assert-Equal $LostTitle (Get-Removed $r)
            Assert-True (-not $r.json.results[0].passed) 'exit 2 但那一筆寫著 passed'
            Assert-Equal 0 @($r.json.other_features).Count '自己的 .feature 被當成別的需求的'
            Set-GcFeature ($Both -replace '系統拒絕並顯示', '系統拒絕且顯示')
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit '迭代 1 的 step 被改了措辭卻通過了'
            Assert-Equal 'Then 系統拒絕並顯示「已出貨的訂單不能取消」' (Get-RemovedSteps $r)
        }
    }

    It-Should '訊息講清楚三條路（還原、寫進「既有測試」、不是這次改的不要動）' {
        Use-Gc {
            New-GcUncommitted $Lost ($Done1 + (New-GcIter 2 $Third))
            $r = Invoke-Gc @{ Json = $false }
            Assert-Equal 2 $r.exit
            Assert-Match $LostTitle $r.stderr
            Assert-Match '還原' $r.stderr
            Assert-Match '既有測試' $r.stderr
            Assert-Match '不要動它' $r.stderr
        }
    }

    It-Should '迭代 2 在「既有測試」寫了要刪或改名的那一條 → 綠，commit 過的也一樣；沒寫 → 紅' {
        Use-Gc {
            $spec = $Done1 + (New-GcIter 2 $Third "- 既有測試：刪掉「$LostTitle」")
            New-GcUncommitted $Lost $spec
            Assert-GcGreen (Invoke-Gc) '使用者核准要刪的那一條被擋（還沒 commit）'
            New-GcProject -Git
            Set-GcFeature $Lost
            Set-GcFile 'bdd-docs/cancel-order/spec.md' ($Done1 + (New-GcIter 2 $Third))
            Assert-Equal $LostTitle (Get-Removed (Invoke-Gc)) 'commit 過的被刪、沒有核准，卻通過了；或同一條列了兩次'
            Set-GcFile 'bdd-docs/cancel-order/spec.md' $spec
            Assert-GcGreen (Invoke-Gc) '使用者核准要刪的那一條被擋（commit 過）'
        }
    }

    It-Should '核准刪「…不能取消並通知」，不代表可以刪標題比較短的「…不能取消」' {
        Use-Gc {
            $long = "$LostTitle`並通知"
            $extra = "`n`n  Scenario: $long`n    When 客戶取消訂單 1002`n    Then 寄出通知`n"
            $spec = $GcSpec.Replace("顯示「已出貨的訂單不能取消」`n``````", "顯示「已出貨的訂單不能取消」$extra``````") + "`n`n## 交付 —— 2026-12-01`n殘留風險：無`n"
            Assert-Match $long $spec '測試自己沒把長標題放進 spec'
            New-GcUncommitted $Lost ($spec + (New-GcIter 2 $Third "- 既有測試：刪掉「$long」"))
            Assert-Equal $LostTitle (Get-Removed (Invoke-Gc))
        }
    }
}

Describe-Suite 'gherkin-check / 同一塊功能的下一次迭代：改過的寫法、歷史、兩份 .feature、Background' {

    It-Should '迭代 2 改了迭代 1 那一條的寫法 → 綠，做到迭代 3 也是；迭代 3 把它改回舊寫法 → 紅' {
        Use-Gc {
            $reworded = "  Scenario: $LostTitle`n    Given 訂單 1002 的狀態是「已出貨」`n    When 客戶取消訂單 1002`n    Then 系統拒絕並請客戶改走退貨`n"
            $now = $GcFeature -replace '系統拒絕並顯示「已出貨的訂單不能取消」', '系統拒絕並請客戶改走退貨'
            $two = $Done1 + (New-GcIter 2 $reworded)
            foreach ($committed in $false, $true) {   # HEAD 是空的；HEAD 是迭代 1
                $where = if ($committed) { '迭代 1 已 commit' } else { '都沒 commit' }
                if ($committed) { New-GcProject -spec $Done1 -Git } else { New-GcUncommitted $GcFeature $Done1 }
                Set-GcFeature $now
                Set-GcFile 'bdd-docs/cancel-order/spec.md' $two
                Assert-GcGreen (Invoke-Gc) "$where：迭代 2 照核准的改卻被擋"
                Set-GcFile 'bdd-docs/cancel-order/spec.md' ("$two`n## 交付 —— 2026-12-02`n殘留風險：無`n" + (New-GcIter 3 $Third))
                Set-GcFeature "$now`n`n$Third"
                Assert-GcGreen (Invoke-Gc) "$where：迭代 2 核准過的寫法，到迭代 3 被當成改了措辭"
                Set-GcFeature $Both
                Assert-Equal 'Then 系統拒絕並請客戶改走退貨' (Get-RemovedSteps (Invoke-Gc)) "$where：迭代 2 改過的被改回去"
            }
        }
    }

    It-Should '迭代 1 沒交付過 → 不比；歷史上就少的（HEAD 的 spec 有、HEAD 的 .feature 沒有）→ 綠' {
        Use-Gc {
            New-GcUncommitted $Lost ($GcSpec + (New-GcIter 2 $Third))
            Assert-GcGreen (Invoke-Gc) '迭代 1 沒做完就改需求，被要求補齊'
            New-GcProject -feature ($Lost.Replace("`n$Third", '')) -spec $Done1 -Git
            Set-GcFeature $Lost
            Set-GcFile 'bdd-docs/cancel-order/spec.md' ($Done1 + (New-GcIter 2 $Third))
            Assert-GcGreen (Invoke-Gc) '早就 commit 的差異算到這次頭上'
        }
    }

    It-Should '前後端各一份：-Feature 只給這次動的那一份，另一份少了迭代 1 的一條 → 紅；-AllFeatures 只列一次' {
        Use-Gc {
            $ui = "  Scenario: 取消按鈕（畫面）`n    When 按下取消`n    Then 畫面顯示「已取消」`n"
            $ui2 = "  Scenario: 取消前再問一次（畫面）`n    When 按下取消`n    Then 畫面跳出確認`n"
            $head = "# feature-id: cancel-order`nFeature: 取消訂單的畫面`n"
            $spec = "$GcSpec`n`n``````gherkin`n$head$ui$ui2```````n`n驗收層：application service`n`n## 交付 —— 2026-12-01`n殘留風險：無`n" + (New-GcIter 2 $Third)
            New-GcUncommitted $Both $spec
            Set-GcFile 'web/Cancel.feature' "$head$ui$ui2"
            Assert-GcGreen (Invoke-Gc) '另一份 .feature 好好的卻紅了'
            Set-GcFile 'web/Cancel.feature' "$head$ui"
            Assert-Equal '取消前再問一次（畫面）' (Get-Removed (Invoke-Gc))
            Assert-Equal '取消前再問一次（畫面）' (Get-Removed (Invoke-GcMany 'tests/Features/CancelOrder.feature', 'web/Cancel.feature' -All))
        }
    }

    It-Should '迭代 2 的區塊換了 Background → 綠，之後做別的需求也是；沒換卻被改掉 → 紅' {
        Use-Gc {
            $bg1 = "  Background:`n    Given 今天是 2026-12-01`n"
            $bg2 = $bg1 -replace '12-01', '12-31'
            $in = { param($text, $bg) $text.Replace("Feature: 取消訂單`n", "Feature: 取消訂單`n$bg") }
            $one = & $in $Done1 $bg1
            New-GcUncommitted (& $in $Both $bg2) ($one + (New-GcIter 2 "$bg2$Third"))
            Assert-GcGreen (Invoke-Gc) '迭代 2 核准過的 Background 被當成改了措辭'
            Set-GcFile 'bdd-docs/cancel-order/spec.md' ($one + (New-GcIter 2 $Third))
            Assert-Equal 'Given 今天是 2026-12-01' (Get-RemovedSteps (Invoke-Gc))
            # 迭代 2 交付之後做別的需求
            Set-GcFile 'bdd-docs/cancel-order/spec.md' ($one + (New-GcIter 2 "$bg2$Third") + "`n## 交付 —— 2026-12-02`n殘留風險：無`n")
            Push-Location $GcRoot
            try { $r = Invoke-Script $GcScript -Params @{ OthersOnly = $true } } finally { Pop-Location }
            Assert-GcGreen $r '迭代 1 換掉的 Background 還在比'
        }
    }
}

$QaStep = "    And 寄出取消通知信`n"
$Bg = "  Background:`n    Given 今天是 2026-12-01`n"
function Add-Bg([string]$text, [string]$bg = $Bg) { $text.Replace("Feature: 取消訂單`n", "Feature: 取消訂單`n$bg").Replace("Feature: 庫存提醒`n", "Feature: 庫存提醒`n$bg") }

Describe-Suite 'gherkin-check / commit 過的情境：QA 多加的步驟、Background' {

    It-Should 'QA 在交付過的情境裡多加一步、commit 了，這次被刪 → 紅（剩下的跟 spec 一樣，不代表核准過）' {
        Use-Gc {
            $spec = $Done1 + (New-GcIter 2 $Third)
            $qa = $Both.Replace("變成「已取消」`n", "變成「已取消」`n$QaStep")
            New-GcProject -feature $qa -spec $spec -Git
            Assert-GcGreen (Invoke-Gc) 'QA 加的那一步還在'
            Set-GcFeature $Both
            Assert-Equal 'And 寄出取消通知信' (Get-RemovedSteps (Invoke-Gc)) '自己的 .feature'
            $otherQa = "$OtherFeature`n    And 記下檢查時間`n"
            New-GcStacked $otherQa; Save-Gc
            Set-GcFile $OtherPath $OtherFeature
            Assert-Equal 'And 記下檢查時間' (Get-Changed (Invoke-Gc)) '別的需求的 .feature'
        }
    }

    It-Should 'commit 過的 Background 被改 → 紅，自己的、別的需求的都是；「既有測試」寫了哪個檔的 Background → 綠' {
        Use-Gc {
            $changed = $Bg -replace '12-01', '12-31'
            New-GcProject -feature (Add-Bg $GcFeature) -Git      # spec 沒有 Background：QA 自己加的
            Assert-GcGreen (Invoke-Gc) 'Background 沒被動到'
            Set-GcFeature (Add-Bg $GcFeature $changed)
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit
            Assert-Equal 'Given 今天是 2026-12-01' (Get-RemovedSteps $r)
            foreach ($c in @{ s = ''; exit = 2 }, @{ s = '- 既有測試：改 Other.feature 的 Background'; exit = 2 }, @{ s = '- 既有測試：改 StockAlert.feature 的 Background'; exit = 0 }) {
                New-GcStacked (Add-Bg $OtherFeature) -scope $c.s; Save-Gc
                Set-GcFile $OtherPath (Add-Bg $OtherFeature $changed)
                $r = Invoke-Gc
                Assert-Equal $c.exit $r.exit "既有測試「$($c.s)」；stdout: $($r.stdout)"
                if ($c.exit) { Assert-Equal 'Given 今天是 2026-12-01' (Get-Changed $r) }
            }
        }
    }
}

Describe-Suite 'gherkin-check / commit 過的 Background：搬進情境、迭代 2 換掉' {

    It-Should 'Background 的步驟搬進每一條情境 → 綠；只搬進其中一條 → 紅' {
        Use-Gc {
            New-GcProject -feature (Add-Bg $GcFeature) -Git
            Set-GcFile 'bdd-docs/cancel-order/spec.md' ($Done1 + (New-GcIter 2 $Third))
            $step = "    Given 今天是 2026-12-01`n"
            Set-GcFeature ($Both.Replace("可以取消`n", "可以取消`n$step").Replace("不能取消`n    Given", "不能取消`n${step}    Given"))
            Assert-GcGreen (Invoke-Gc) '每一條都還有那一步'
            Set-GcFeature ($Both.Replace("可以取消`n", "可以取消`n$step"))
            Assert-Equal 'Given 今天是 2026-12-01' (Get-RemovedSteps (Invoke-Gc)) '有一條少了前提'
        }
    }

    It-Should '迭代 2 的區塊換了 commit 過的 Background → 綠，之後做別的需求也是；QA 加在 Background 的那一步被一起刪 → 紅' {
        Use-Gc {
            $bg2 = $Bg -replace '12-01', '12-31'
            $spec = (Add-Bg $Done1) + (New-GcIter 2 "$bg2$Third")
            New-GcProject -feature (Add-Bg $GcFeature) -spec (Add-Bg $Done1) -Git
            Set-GcFeature (Add-Bg $Both $bg2)
            Set-GcFile 'bdd-docs/cancel-order/spec.md' $spec
            Assert-GcGreen (Invoke-Gc) '核准過的 Background 被當成改了措辭'
            Set-GcFile 'bdd-docs/cancel-order/spec.md' "$spec`n## 交付 —— 2026-12-02`n殘留風險：無`n"
            Push-Location $GcRoot
            try { $r = Invoke-Script $GcScript -Params @{ OthersOnly = $true } } finally { Pop-Location }
            Assert-GcGreen $r '迭代 2 交付之後，做別的需求時還在比 HEAD 的 Background'
            Set-GcFeature (Add-Bg $Both)
            Push-Location $GcRoot
            try { $r = Invoke-Script $GcScript -Params @{ OthersOnly = $true; Json = $true } } finally { Pop-Location }
            Assert-Match '今天是 2026-12-31' $r.stdout '迭代 2 交付過的 Background 被改回舊的'
            New-GcProject -feature (Add-Bg $GcFeature "$Bg    And 我是店長`n") -spec (Add-Bg $Done1) -Git
            Set-GcFeature (Add-Bg $Both $bg2)
            Set-GcFile 'bdd-docs/cancel-order/spec.md' $spec
            Assert-Equal 'And 我是店長' (Get-RemovedSteps (Invoke-Gc))
        }
    }
}

Describe-Suite 'gherkin-check / 不略過' {

    It-Should 'scenario 標了 @ignore → 紅（skipped 不是綠燈）' {
        New-GcProject ($GcFeature -replace '@regression', '@ignore')
        try {
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit
            Assert-Equal '已出貨的訂單不能取消' @($r.json.results[0].skipped_scenarios)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '測試結果（TRX）裡有沒跑的 → 紅；全部跑了 → 綠' {
        New-GcProject
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Passed'; 'Other' = 'NotExecuted' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit
            Assert-Equal 1 $r.json.results[0].skipped_tests
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Passed'; 'Other' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 0 $r.exit "stdout: $($r.stdout) stderr: $($r.stderr)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'JUnit XML（surefire）的 skipped 也算' {
        New-GcProject
        $xml = Join-Path $GcRoot 'TEST-x.xml'
        try {
            [IO.File]::WriteAllText($xml, '<testsuite name="x" tests="2" failures="0" errors="0" skipped="1"><testcase name="未出貨的訂單可以取消"/><testcase name="已出貨的訂單不能取消"><skipped/></testcase></testsuite>', $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $xml }
            Assert-Equal 2 $r.exit
            Assert-Equal '已出貨的訂單不能取消' @($r.json.results[0].scenarios_not_passed)[0].scenario
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'scenario 在結果檔裡沒有測試 → 紅（skipped 是 0 也一樣）' {
        New-GcProject
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit '有 scenario 沒產生測試卻通過了'
            Assert-Equal 0 $r.json.results[0].skipped_tests
            Assert-Equal '已出貨的訂單不能取消' @($r.json.results[0].scenarios_without_test)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'scenario 的測試 Failed → 紅' {
        New-GcProject
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Failed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit
            Assert-Equal 'failed' @(@($r.json.results[0].scenarios_not_passed)[0].outcomes)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '對得上 Reqnroll 的方法名、xUnit 的全名、Outline 的每一列、MSTest 的 Description' {
        $spec = $GcSpec -replace '未出貨的訂單可以取消', 'Unshipped order can be cancelled'
        New-GcProject ($GcFeature -replace '未出貨的訂單可以取消', 'Unshipped order can be cancelled') -spec $spec
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ 'Tests.CancelOrderFeature.UnshippedOrderCanBeCancelled' = 'Passed'; '已出貨的訂單不能取消_Variant0' = 'Passed'; '已出貨的訂單不能取消_Variant1' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 0 $r.exit "stdout: $($r.stdout) stderr: $($r.stderr)"
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ 'UnshippedOrderCanBeCancelled' = 'Passed'; 'ShippedOrderRejected' = 'Passed' } @{ 'ShippedOrderRejected' = '已出貨的訂單不能取消' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 0 $r.exit "Description 沒對上；stderr: $($r.stderr)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '對得上 Reqnroll 2.2.1 實際寫進 TRX 的名稱（MSTest／xUnit／NUnit，全形標點、Outline 參數）' {
        # 2026-10-26 在 dotnet 10 上實跑三種 runner 抄下來的 testName
        $spec = $GcSpec -replace '已出貨的訂單不能取消', '已出貨的訂單不能取消（退款另計）'
        $feat = $GcFeature -replace '已出貨的訂單不能取消', '已出貨的訂單不能取消（退款另計）'
        $feat = $feat -replace '系統拒絕並顯示「已出貨的訂單不能取消（退款另計）」', '系統拒絕並顯示「已出貨的訂單不能取消」'
        $spec = $spec -replace '系統拒絕並顯示「已出貨的訂單不能取消（退款另計）」', '系統拒絕並顯示「已出貨的訂單不能取消」'
        New-GcProject $feat -spec $spec
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            foreach ($names in @(
                    @('未出貨的訂單可以取消 ("金卡","100",null)', '已出貨的訂單不能取消退款另計'),                                  # MSTest
                    @('未出貨的訂單可以取消(level: "金卡", points: "100", exampleTags: [])', '已出貨的訂單不能取消（退款另計）'),       # xUnit
                    @('未出貨的訂單可以取消("金卡","100",null)', '已出貨的訂單不能取消退款另計'))) {                              # NUnit
                $t = @{}; foreach ($n in $names) { $t[$n] = 'Passed' }
                [IO.File]::WriteAllText($trx, (New-GcTrx $t), $GcUtf8)
                $r = Invoke-Gc @{ TestResults = $trx }
                Assert-Equal 0 $r.exit "對不上 $($names -join ' ／ ')；stderr: $($r.stderr)"
            }
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '對得上 JS runner 實際寫進 JUnit 的名稱（feature 接在前面：›、>、空白）' {
        # 2026-10-30 實跑抄下來的 testcase name 形狀（feature「訂單取消」換成這裡的「取消訂單」）
        New-GcProject
        $xml = Join-Path $GcRoot 'junit.xml'
        try {
            foreach ($case in @(
                    @{ runner = 'cucumber-js';       names = @('未出貨的訂單可以取消', '已出貨的訂單不能取消') }
                    @{ runner = 'playwright-bdd';    names = @('取消訂單 › 未出貨的訂單可以取消', '取消訂單 › 已出貨的訂單不能取消 › Example #1') }
                    @{ runner = 'quickpickle';       names = @('Feature: 取消訂單 > Scenario: 未出貨的訂單可以取消', 'Feature: 取消訂單 > Scenario Outline: 已出貨的訂單不能取消') }
                    @{ runner = 'vitest-cucumber';   names = @('Feature: 取消訂單 > Scenario: 未出貨的訂單可以取消 > Given 訂單 1001 的狀態是「已付款」', 'Feature: 取消訂單 > Scenario: 已出貨的訂單不能取消 > Then 系統拒絕') }
                    @{ runner = 'jest-cucumber';     names = @('取消訂單 未出貨的訂單可以取消', '取消訂單 已出貨的訂單不能取消') })) {
                $cases = ($case.names | ForEach-Object { "<testcase name=""$([Security.SecurityElement]::Escape($_))""/>" }) -join ''
                [IO.File]::WriteAllText($xml, "<testsuite name=""x"" tests=""2"" failures=""0"" skipped=""0"">$cases</testsuite>", $GcUtf8)
                $r = Invoke-Gc @{ TestResults = $xml }
                Assert-Equal 0 $r.exit "$($case.runner) 的名稱對不上：$($r.stdout)"
            }
            # vitest-cucumber 每個 step 一筆：其中一個 step 失敗，那條 scenario 就是沒通過
            [IO.File]::WriteAllText($xml, '<testsuite name="x" tests="3"><testcase name="Feature: 取消訂單 &gt; Scenario: 未出貨的訂單可以取消 &gt; Given a"/><testcase name="Feature: 取消訂單 &gt; Scenario: 未出貨的訂單可以取消 &gt; Then b"><failure/></testcase><testcase name="Feature: 取消訂單 &gt; Scenario: 已出貨的訂單不能取消 &gt; Given c"/></testsuite>', $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $xml }
            Assert-Equal 2 $r.exit '有一個 step 失敗，scenario 卻算通過'
            Assert-Equal '未出貨的訂單可以取消' @($r.json.results[0].scenarios_not_passed)[0].scenario
            # 只有 feature 名稱、沒有 scenario 的 test 不能拿來充數
            [IO.File]::WriteAllText($xml, '<testsuite name="x" tests="1"><testcase name="取消訂單"/></testsuite>', $GcUtf8)
            Assert-Equal 2 (Invoke-Gc @{ TestResults = $xml }).exit '只有 feature 名稱的 test 被當成 scenario 的測試'
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '標題是另一條的開頭時，不拿較長那條的測試充數' {
        # spec 有「取消訂單」與「取消訂單並退款」；結果檔只有後者 → 前者沒有測試
        $spec = $GcSpec -replace '未出貨的訂單可以取消', '取消訂單' -replace '已出貨的訂單不能取消', '取消訂單並退款'
        New-GcProject ($GcFeature -replace '未出貨的訂單可以取消', '取消訂單' -replace '已出貨的訂單不能取消', '取消訂單並退款') -spec $spec
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '取消訂單並退款' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit '較短的標題被較長那條的測試充數了'
            Assert-Equal '取消訂單' @($r.json.results[0].scenarios_without_test)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '前幾次迭代的 scenario 沒產生測試或沒通過 → 紅；標 @manual 的不要求測試' {
        # 這次只有一條；.feature 裡還有前一次交付的「已出貨的訂單不能取消」—— 改了共用的 step 讓它失去繫結時，全套照樣綠。
        $spec = $GcSpec -replace '(?s)\n  Scenario: 已出貨的訂單不能取消.*?不能取消」\n', "`n"
        New-GcProject -spec $spec
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit '前幾次迭代的 scenario 沒有測試卻通過了'
            Assert-Equal '已出貨的訂單不能取消' @($r.json.results[0].prior_scenarios_without_test)[0]
            Assert-Equal 0 @($r.json.results[0].scenarios_without_test).Count '前幾次的算進這次的了'

            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Failed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit '前幾次迭代的 scenario 測試失敗卻通過了'
            Assert-Equal '已出貨的訂單不能取消' @($r.json.results[0].prior_scenarios_not_passed)[0].scenario

            Set-GcFeature ($GcFeature -replace '@regression', '@manual')
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 0 $r.exit "@manual 的 scenario 不該要求測試；stderr: $($r.stderr)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '這次迭代標 @manual 的也不要求測試，而且列在 manual_scenarios（delivery-check 拿它核對交付）' {
        # 4.23 以前只豁免前幾次迭代的：implementer 照規則把這次 QA 手動測的標 @manual，gherkin-check 卻判它「找不到測試」
        New-GcProject ($GcFeature -replace '@regression', '@manual')
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 0 $r.exit "這次的 @manual 被要求要有測試；stderr: $($r.stderr)"
            Assert-Equal '已出貨的訂單不能取消' @($r.json.results[0].manual_scenarios)[0]

            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Failed' }), $GcUtf8)
            Assert-Equal 2 (Invoke-Gc @{ TestResults = $trx }).exit '@manual 的有測試卻沒通過 —— 有就要通過'
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '這次的短標題不拿前幾次迭代較長標題的測試充數' {
        $spec = $GcSpec -replace '未出貨的訂單可以取消', '取消訂單' -replace '(?s)\n  Scenario: 已出貨的訂單不能取消.*?不能取消」\n', "`n"
        New-GcProject ($GcFeature -replace '未出貨的訂單可以取消', '取消訂單' -replace '已出貨的訂單不能取消', '取消訂單並退款') -spec $spec
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '取消訂單並退款' = 'Passed' }), $GcUtf8)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit
            Assert-Equal '取消訂單' @($r.json.results[0].scenarios_without_test)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '結果檔比改過的檔舊 → 紅（先跑測試、後改程式）' {
        New-GcProject -Git
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Passed' }), $GcUtf8)
            $src = Join-Path $GcRoot 'src/OrderService.cs'
            New-Item -ItemType Directory -Path (Split-Path $src) -Force | Out-Null
            [IO.File]::WriteAllText($src, 'class OrderService {}', $GcUtf8)
            (Get-Item $src).LastWriteTimeUtc = (Get-Item $trx).LastWriteTimeUtc.AddMinutes(1)
            # bdd-docs/ 與建置輸出比結果檔新不算
            foreach ($p in 'bdd-docs/cancel-order/review.md', 'src/bin/Debug/x.dll') {
                $full = Join-Path $GcRoot $p
                New-Item -ItemType Directory -Path (Split-Path $full) -Force | Out-Null
                [IO.File]::WriteAllText($full, 'x', $GcUtf8)
                (Get-Item $full).LastWriteTimeUtc = (Get-Item $trx).LastWriteTimeUtc.AddMinutes(1)
            }
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 2 $r.exit '舊的結果檔通過了'
            Assert-Equal 'src/OrderService.cs' (@($r.json.results[0].stale_results_newer) -join '|')
            (Get-Item $trx).LastWriteTimeUtc = (Get-Item $src).LastWriteTimeUtc.AddMinutes(1)
            $r = Invoke-Gc @{ TestResults = $trx }
            Assert-Equal 0 $r.exit "重跑之後應該綠；stderr: $($r.stderr)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '.feature 沒有 # feature-id: 也沒給 -Spec → 錯誤（exit 1），不是綠' {
        New-GcProject ($GcFeature -replace '# feature-id: cancel-order', '')
        try {
            $r = Invoke-Gc
            Assert-Equal 1 $r.exit
            Assert-Match 'feature-id' $r.json.results[0].error
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'gherkin-check / 前後端分成兩個 repo、工作流裝在外層（workspace/backend、workspace/frontend）' {

    # 根目錄不是 repo；.feature 在 frontend 那個 repo 裡，後端的改動在 backend 那個 repo 裡。
    # 以前兩項都在工作目錄問 git：「既有的不動」整項跳過、「不過期」看不到後端的改動 —— 兩種都不報錯，照樣綠。
    function New-GcWorkspace([string]$headFeature) {
        Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue
        $files = @{
            'bdd-docs/cancel-order/spec.md'               = $GcSpec
            'frontend/tests/Features/CancelOrder.feature' = $headFeature
            'frontend/package.json'                       = '{ "name": "web" }'
            'backend/src/OrderService.cs'                 = 'class OrderService {}'
        }
        foreach ($k in $files.Keys) {
            $full = Join-Path $GcRoot $k
            New-Item -ItemType Directory -Path (Split-Path $full) -Force | Out-Null
            [IO.File]::WriteAllText($full, $files[$k], $GcUtf8)
        }
        foreach ($repo in 'frontend', 'backend') {
            $d = Join-Path $GcRoot $repo
            git -C $d init -q 2>$null; git -C $d add -A 2>$null
            git -C $d -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m base 2>$null
        }
    }
    function Invoke-GcWs([hashtable]$extra = @{}) {
        $extra.Feature = 'frontend/tests/Features/CancelOrder.feature'
        return (Invoke-Gc $extra)
    }

    It-Should '巢狀 repo 裡的 .feature 刪掉一條既有 scenario → 紅' {
        $withQa = $GcFeature + "`n`n  Scenario: QA 加的：取消後庫存回補`n    Given 訂單 1001 的狀態是「已付款」`n    When 客戶取消訂單 1001`n    Then 商品 A 的庫存加回 1`n"
        New-GcWorkspace $withQa
        [IO.File]::WriteAllText((Join-Path $GcRoot 'frontend/tests/Features/CancelOrder.feature'), $GcFeature, $GcUtf8)
        try {
            $r = Invoke-GcWs
            Assert-Equal 2 $r.exit "既有 scenario 被刪卻通過了（在工作目錄問 git，這一項整個跳過）：$($r.stdout)"
            Assert-Equal 'QA 加的：取消後庫存回補' @($r.json.results[0].removed_scenarios)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '另一個 repo 裡、別的需求的 .feature 刪掉一條 → 紅，列出相對工作區的路徑' {
        New-GcWorkspace $GcFeature
        $p = Join-Path $GcRoot 'backend/tests/Stock.feature'
        New-Item -ItemType Directory -Path (Split-Path $p) -Force | Out-Null
        $two = "Feature: 庫存`n  Scenario: 低於門檻就提醒`n    Then 提醒`n  Scenario: 等於門檻不提醒`n    Then 沒有提醒`n"
        try {
            [IO.File]::WriteAllText($p, $two, $GcUtf8)
            git -C (Join-Path $GcRoot 'backend') add -A 2>$null
            git -C (Join-Path $GcRoot 'backend') -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m stock 2>$null
            Assert-Equal 0 (Invoke-GcWs).exit
            [IO.File]::WriteAllText($p, ($two -replace '(?s)  Scenario: 等於.*$', ''), $GcUtf8)
            $r = Invoke-GcWs
            Assert-Equal 2 $r.exit "後端 repo 的 scenario 被刪卻通過了：$($r.stdout)"
            Assert-Equal 'backend/tests/Stock.feature|等於門檻不提醒' "$($r.json.other_features[0].feature)|$($r.json.other_features[0].lost_scenarios -join '、')"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '另一個 repo（後端）的檔比結果檔新 → 紅，列出相對工作區的路徑' {
        New-GcWorkspace $GcFeature
        $trx = Join-Path $GcRoot 'r.trx'
        try {
            [IO.File]::WriteAllText($trx, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Passed' }), $GcUtf8)
            $src = Join-Path $GcRoot 'backend/src/OrderService.cs'
            [IO.File]::WriteAllText($src, 'class OrderService { void Cancel() {} }', $GcUtf8)
            (Get-Item $src).LastWriteTimeUtc = (Get-Item $trx).LastWriteTimeUtc.AddMinutes(1)
            $r = Invoke-GcWs @{ TestResults = $trx }
            Assert-Equal 2 $r.exit "後端改過之後的舊結果檔通過了：$($r.stdout)"
            Assert-Equal 'backend/src/OrderService.cs' (@($r.json.results[0].stale_results_newer) -join '|')
            (Get-Item $trx).LastWriteTimeUtc = (Get-Item $src).LastWriteTimeUtc.AddMinutes(1)
            $r = Invoke-GcWs @{ TestResults = $trx }
            Assert-Equal 0 $r.exit "重跑之後應該綠；stdout: $($r.stdout)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'gherkin-check / 驗收方式：UI 用什麼驗，③ 定下來、結果檔對得上' {
    # JUnit 照真實輸出的形狀：Playwright 的 testsuite hostname 是 project 名稱、testcase name 是「Feature › Scenario」；
    # Vitest 的根節點 name 是 vitest tests、hostname 是機器名稱（2026-11 以 @playwright/test 1.65、vitest 5.1 實測）。
    $Titles = @('未出貨的訂單可以取消', '已出貨的訂單不能取消')
    function Get-UiSpec([string]$layer, [string]$method) {
        $s = $GcSpec -replace '驗收層：application service', "驗收層：$layer"
        if ($method) { $s += "`n$method`n" }
        return $s
    }
    function New-PwJunit([hashtable]$projects) {   # project = @(失敗的標題)
        $suites = ''
        foreach ($p in $projects.Keys) {
            $cases = ''
            foreach ($t in $Titles) {
                $body = if ($t -in @($projects[$p])) { '<failure message="boom"/>' } else { '' }
                $cases += "<testcase name=""取消訂單 › $t"" classname=""features\cancel.feature.spec.js"">$body</testcase>"
            }
            $suites += "<testsuite name=""features\cancel.feature.spec.js"" hostname=""$p"" tests=""2"" failures=""$(@($projects[$p]).Count)"" skipped=""0"">$cases</testsuite>"
        }
        return "<testsuites id="""" name="""" tests=""4"">$suites</testsuites>"
    }
    function New-VtJunit {
        $cases = ($Titles | ForEach-Object { "<testcase classname=""tests/Features/CancelOrder.feature"" name=""Feature: 取消訂單 &gt; Scenario: $_""></testcase>" }) -join ''
        return "<?xml version=""1.0"" encoding=""UTF-8"" ?><testsuites name=""vitest tests"" tests=""2""><testsuite name=""tests/Features/CancelOrder.feature"" hostname=""DESKTOP-X"" tests=""2"" skipped=""0"">$cases</testsuite></testsuites>"
    }
    function Invoke-Ui([string]$spec, [string]$xml) {
        New-GcProject -spec $spec
        if (-not $xml) { return (Invoke-Gc) }
        $f = Join-Path $GcRoot 'junit.xml'
        [IO.File]::WriteAllText($f, $xml, $GcUtf8)
        (Get-Item $f).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes(1)
        return (Invoke-Gc @{ TestResults = $f })
    }
    $Pw = '驗收方式：playwright｜chromium, mobile-safari｜1280x800、iPhone 13｜後端：替身（依 openapi.yaml）'

    It-Should '驗收層是 UI 卻沒寫驗收方式 → 紅（沒給結果檔也擋：這是 spec 的問題）' {
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' '')
            Assert-Equal 2 $r.exit "沒寫驗收方式卻通過：$($r.stdout)"
            Assert-Match '沒有「驗收方式」' (@($r.json.results[0].ui_method_problems) -join '|')
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '少欄、第四欄沒講真實或替身、Playwright 沒寫 project、瀏覽器層寫元件工具 → 各自紅' {
        try {
            $cases = [ordered]@{
                '四欄'         = '驗收方式：playwright｜chromium｜1280x800'
                '第四欄'       = '驗收方式：playwright｜chromium｜1280x800｜後端：看情況'
                'project'      = '驗收方式：playwright｜—｜1280x800｜後端：真實'
                '元件測試工具' = '驗收方式：vitest｜—｜—｜後端：替身'
            }
            foreach ($k in $cases.Keys) {
                $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' $cases[$k])
                Assert-Equal 2 $r.exit "「$($cases[$k])」應該紅：$($r.stdout)"
                Assert-Match $k (@($r.json.results[0].ui_method_problems) -join '|')
            }
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'Playwright：每條 scenario 在宣告的每個 project 都通過 → 綠' {
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' $Pw) (New-PwJunit @{ 'chromium' = @(); 'mobile-safari' = @() })
            Assert-Equal 0 $r.exit "應該綠：$($r.stdout) $($r.stderr)"
            Assert-Equal 'playwright' $r.json.results[0].ui_method.kind
            Assert-Equal 'chromium|mobile-safari' (@($r.json.results[0].ui_method.projects) -join '|')
            Assert-Equal 0 @($r.json.results[0].ui_projects_missing | Where-Object { $_ }).Count
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'Playwright：只跑了其中一個 project（--project 過濾）→ 紅，指出缺哪一個' {
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' $Pw) (New-PwJunit @{ 'chromium' = @() })
            Assert-Equal 2 $r.exit "少跑一個 project 卻通過：$($r.stdout)"
            $miss = @($r.json.results[0].ui_projects_missing)
            Assert-Equal 2 $miss.Count
            Assert-Equal 'mobile-safari' $miss[0].detail
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'Playwright：某個 project 上失敗 → 紅（其他 project 通過不能抵）' {
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' $Pw) (New-PwJunit @{ 'chromium' = @(); 'mobile-safari' = @('已出貨的訂單不能取消') })
            Assert-Equal 2 $r.exit
            $miss = @($r.json.results[0].ui_projects_missing)
            Assert-Equal '已出貨的訂單不能取消' $miss[0].scenario
            Assert-Equal 'mobile-safari' $miss[0].detail
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'Playwright 的 project 名稱大小寫要逐字一樣' {
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' $Pw) (New-PwJunit @{ 'Chromium' = @(); 'mobile-safari' = @() })
            Assert-Equal 2 $r.exit "Chromium ≠ chromium 卻通過：$($r.stdout)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '宣告 Playwright 卻給 Vitest 的結果（元件測試冒充瀏覽器層）→ 紅' {
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' $Pw) (New-VtJunit)
            Assert-Equal 2 $r.exit "Vitest 結果冒充 Playwright 卻通過：$($r.stdout)"
            Assert-Equal 2 @($r.json.results[0].ui_projects_missing).Count
            Assert-Equal 0 @($r.json.results[0].scenarios_without_test | Where-Object { $_ }).Count   # 名字對得上，擋它的是第 6 項
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '元件層宣告 Vitest：Vitest 的 JUnit → 綠；給 Playwright 的 → 紅' {
        $m = '- **驗收方式**：vitest（quickpickle）｜jsdom｜鍵盤操作｜後端：替身（依 OrderDto）'   # 列表、粗體的寫法也認
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（元件）' $m) (New-VtJunit)
            Assert-Equal 0 $r.exit "應該綠：$($r.stdout) $($r.stderr)"
            Assert-Equal 'vitest' $r.json.results[0].ui_method.kind
            $r = Invoke-Ui (Get-UiSpec 'UI（元件）' $m) (New-PwJunit @{ 'chromium' = @() })
            Assert-Equal 2 $r.exit "Playwright 的結果當成 Vitest 卻通過：$($r.stdout)"
            Assert-Equal 2 @($r.json.results[0].ui_method_mismatch).Count
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '結果檔看不出的工具（cypress）不擋，交給 reviewer' {
        try {
            $r = Invoke-Ui (Get-UiSpec 'UI（瀏覽器）' '驗收方式：cypress｜chrome｜1280x800｜後端：真實') (New-PwJunit @{ 'x' = @() })
            Assert-Equal 0 $r.exit "應該綠：$($r.stdout) $($r.stderr)"
            Assert-Equal 'other' $r.json.results[0].ui_method.kind
            Assert-True ($null -eq $r.json.results[0].ui_projects_missing) '沒有機械核對時應該是 null'
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '驗收層不是 UI → 不要求驗收方式（既有的 spec 照舊）' {
        try {
            $r = Invoke-Ui $GcSpec
            Assert-Equal 0 $r.exit "非 UI 也被擋：$($r.stdout)"
            Assert-True ($null -eq $r.json.results[0].ui_method) '非 UI 不該解析驗收方式'
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '迭代 2 沒重寫驗收層就沿用前面的；重寫了就照這次的' {
        $fence = '```'
        $it2 = "`n## 迭代 2 —— 加註記`n`n${fence}gherkin`n# feature-id: cancel-order`nFeature: 取消訂單`n  Scenario: 未出貨的訂單可以取消`n    Given 訂單 1001 的狀態是「已付款」`n$fence`n"
        try {
            $r = Invoke-Ui ((Get-UiSpec 'UI（瀏覽器）' '') + $it2)
            Assert-Equal 2 $r.exit "迭代 1 是 UI、迭代 2 沒改層，應該照樣要驗收方式：$($r.stdout)"
            $r = Invoke-Ui ((Get-UiSpec 'UI（瀏覽器）' '') + $it2 + "`n驗收層：application service`n")
            Assert-Equal 0 $r.exit "迭代 2 改成 application service，不該再要驗收方式：$($r.stdout) $($r.stderr)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'gherkin-check / 同一次迭代好幾個區塊（後端 HTTP API ＋ 前端瀏覽器 UI，各落成一份 .feature）' {
    # 5.2.1 以前三個問題：區塊全部併起來比（兩份 .feature 都被要求含全部情境）；驗收層取整段最後一行（後端被要 Chromium
    # 的證據，順序反過來時 UI 的檢查整個關掉 —— 假綠燈）；過期拿全部結果檔裡最舊的比（前端最新的 JUnit 被後端的 TRX 拖累）。
    $fence = '```'
    $TbApiBody = "# feature-id: cancel-order`nFeature: 取消訂單 API`n  Scenario: 未出貨的訂單可以取消`n    Given 訂單 1001 的狀態是「已付款」`n    When 客戶取消訂單 1001`n    Then 訂單 1001 的狀態變成「已取消」`n`n  Scenario: 已出貨的訂單不能取消`n    Given 訂單 1002 的狀態是「已出貨」`n    When 客戶取消訂單 1002`n    Then 系統拒絕並顯示「已出貨的訂單不能取消」`n"
    $TbUiBody  = "# feature-id: cancel-order`nFeature: 取消訂單畫面`n  Scenario: 在訂單頁按取消`n    Given 客戶在訂單 1001 的頁面`n    When 客戶按「取消訂單」`n    Then 畫面顯示「訂單已取消」`n`n  Scenario: 已出貨的訂單看不到取消鈕`n    Given 客戶在訂單 1002 的頁面`n    Then 畫面上沒有「取消訂單」`n"
    $TbApiTail = "`n驗收層：HTTP API`n"
    $TbUiTail  = "`n驗收層：UI（瀏覽器）`n驗收方式：playwright｜chromium｜1280x800｜後端：真實`n"
    $TbUiTitles = @('在訂單頁按取消', '已出貨的訂單看不到取消鈕')

    function Get-TwoBlockSpec([switch]$UiFirst, [string]$uiText = $TbUiBody, [string]$uiTail = $TbUiTail) {
        $api = "${fence}gherkin`n$TbApiBody$fence`n$TbApiTail"
        $ui  = "${fence}gherkin`n$uiText$fence`n$uiTail"
        $blocks = if ($UiFirst) { "$ui`n$api" } else { "$api`n$ui" }
        return "# cancel-order —— 客戶可以取消還沒出貨的訂單`n`n## 驗收條件`n`n$blocks"
    }
    function New-TwoBlockProject([string]$spec, [string]$apiFeature = $TbApiBody, [string]$uiFeature = $TbUiBody) {
        Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue
        $files = @{
            'bdd-docs/cancel-order/spec.md'      = $spec
            'tests/Features/CancelOrder.feature' = $apiFeature
            'web/tests/cancel-order.feature'     = $uiFeature
            'src/OrderService.cs'                = 'class OrderService {}'
            'web/src/OrderPage.tsx'              = 'export const OrderPage = () => null'
        }
        foreach ($k in $files.Keys) {
            $full = Join-Path $GcRoot $k
            New-Item -ItemType Directory -Path (Split-Path $full) -Force | Out-Null
            [IO.File]::WriteAllText($full, $files[$k], $GcUtf8)
        }
        Push-Location $GcRoot
        try {
            git init -q 2>$null; git add -A 2>$null
            git -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m base 2>$null
        } finally { Pop-Location }
    }
    function Write-ApiTrx([int]$minutes = 1) {
        $p = Join-Path $GcRoot 'TestResults/api.trx'
        New-Item -ItemType Directory -Path (Split-Path $p) -Force | Out-Null
        [IO.File]::WriteAllText($p, (New-GcTrx @{ '未出貨的訂單可以取消' = 'Passed'; '已出貨的訂單不能取消' = 'Passed' }), $GcUtf8)
        (Get-Item $p).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes($minutes)
        return 'TestResults/api.trx'
    }
    function Write-UiJunit([string]$project = 'chromium', [int]$minutes = 2) {
        $cases = ($TbUiTitles | ForEach-Object { "<testcase name=""取消訂單畫面 › $_"" classname=""cancel-order.feature.spec.js""></testcase>" }) -join ''
        $p = Join-Path $GcRoot 'web/test-results/junit.xml'
        New-Item -ItemType Directory -Path (Split-Path $p) -Force | Out-Null
        [IO.File]::WriteAllText($p, "<testsuites id="""" name=""""><testsuite name=""cancel-order.feature.spec.js"" hostname=""$project"" tests=""2"" skipped=""0"">$cases</testsuite></testsuites>", $GcUtf8)
        (Get-Item $p).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes($minutes)
        return 'web/test-results/junit.xml'
    }

    It-Should '每份 .feature 只比它自己那個區塊；後端不被要 Chromium 的證據（區塊順序兩種都一樣）' {
        try {
            foreach ($uiFirst in $false, $true) {
                New-TwoBlockProject (Get-TwoBlockSpec -UiFirst:$uiFirst)
                $r = Invoke-Gc @{ Feature = 'tests/Features/CancelOrder.feature'; TestResults = (Write-ApiTrx) }
                Assert-Equal 0 $r.exit "後端那份應該只比 API 區塊（UI 在前=$uiFirst）：$($r.stdout) $($r.stderr)"
                Assert-True ($null -eq $r.json.results[0].ui_method) "後端那份拿到了 UI 區塊的驗收方式（UI 在前=$uiFirst）"
                Assert-Equal $(if ($uiFirst) { 2 } else { 1 }) @($r.json.results[0].blocks)[0]
                $r = Invoke-Gc @{ Feature = 'web/tests/cancel-order.feature'; TestResults = (Write-UiJunit) }
                Assert-Equal 0 $r.exit "前端那份應該只比 UI 區塊（UI 在前=$uiFirst）：$($r.stdout) $($r.stderr)"
                Assert-Equal 'playwright' $r.json.results[0].ui_method.kind
            }
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'UI 區塊寫在前面時，UI 的檢查照樣開著（以前取到最後一個區塊的 HTTP API、整個關掉 —— 假綠燈）' {
        try {
            New-TwoBlockProject (Get-TwoBlockSpec -UiFirst)
            $r = Invoke-Gc @{ Feature = 'web/tests/cancel-order.feature'; TestResults = (Write-UiJunit -project 'firefox') }
            Assert-Equal 2 $r.exit "沒在 chromium 跑卻通過：$($r.stdout)"
            Assert-Equal 2 @($r.json.results[0].ui_projects_missing).Count
            New-TwoBlockProject (Get-TwoBlockSpec -UiFirst -uiTail "`n驗收層：UI（瀏覽器）`n")
            $r = Invoke-Gc @{ Feature = 'web/tests/cancel-order.feature' }
            Assert-Equal 2 $r.exit "UI 區塊沒寫驗收方式卻通過：$($r.stdout)"
            Assert-Match '第 1 個區塊：驗收層是 UI，卻沒有「驗收方式」' (@($r.json.results[0].ui_method_problems) -join '|')
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '對到哪個區塊就要含那個區塊的全部情境；另一個區塊的情境不算缺' {
        $partial = $TbUiBody -replace '(?s)\n  Scenario: 已出貨的訂單看不到取消鈕.*$', "`n"
        try {
            New-TwoBlockProject (Get-TwoBlockSpec) -uiFeature $partial
            $r = Invoke-Gc @{ Feature = 'web/tests/cancel-order.feature' }
            Assert-Equal 2 $r.exit "UI 區塊少落一條卻通過：$($r.stdout)"
            Assert-Equal '已出貨的訂單看不到取消鈕' (@($r.json.results[0].missing_scenarios) -join '|')
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '-AllFeatures：有區塊沒有任何 .feature 涵蓋 → 紅，指名區塊與驗收層；兩份都給 → 綠' {
        try {
            New-TwoBlockProject (Get-TwoBlockSpec)
            $trx = Write-ApiTrx; $junit = Write-UiJunit
            $r = Invoke-GcMany @('tests/Features/CancelOrder.feature') @($trx) -All
            Assert-Equal 2 $r.exit "少落一層的 .feature 卻通過：$($r.stdout) $($r.stderr)"
            $u = @($r.json.uncovered_blocks)
            Assert-Equal 1 $u.Count
            Assert-Equal 2 $u[0].block
            Assert-Equal 'UI（瀏覽器）' $u[0].layer
            Assert-Equal ($TbUiTitles -join '|') (@($u[0].scenarios) -join '|')
            $r = Invoke-GcMany @('tests/Features/CancelOrder.feature', 'web/tests/cancel-order.feature') @($trx, $junit) -All
            Assert-Equal 0 $r.exit "兩層都落地、都通過，應該綠：$($r.stdout) $($r.stderr)"
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '同一個情境標題出現在兩個區塊 → 紅（spec 的問題，回 ③）' {
        $dupUi = $TbUiBody -replace '在訂單頁按取消', '未出貨的訂單可以取消'
        try {
            New-TwoBlockProject (Get-TwoBlockSpec -uiText $dupUi) -uiFeature $dupUi
            $r = Invoke-Gc @{ Feature = 'web/tests/cancel-order.feature' }
            Assert-Equal 2 $r.exit "標題跨區塊重複卻通過：$($r.stdout)"
            Assert-Match '同一個情境標題出現在第 1、2 個 Gherkin 區塊：未出貨的訂單可以取消' (@($r.json.results[0].spec_problems) -join '|')
            Assert-Equal 0 @($r.json.results[0].missing_scenarios | Where-Object { $_ }).Count   # 對區塊靠不重複的那條，不會把 API 區塊算成缺
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '過期只拿對到這份 .feature 的結果檔比：前端最新的 JUnit 不被後端的 TRX 拖累；前端改在後端測試之後，後端照樣紅（刻意、不對稱）' {
        try {
            New-TwoBlockProject (Get-TwoBlockSpec)
            $trx = Write-ApiTrx -minutes 1
            $src = Join-Path $GcRoot 'web/src/OrderPage.tsx'
            [IO.File]::WriteAllText($src, 'export const OrderPage = () => <button/>', $GcUtf8)
            (Get-Item $src).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes(2)
            $junit = Write-UiJunit -minutes 3
            $r = Invoke-GcMany @('tests/Features/CancelOrder.feature', 'web/tests/cancel-order.feature') @($trx, $junit) -All
            Assert-Equal 2 $r.exit "後端的結果比前端的改動舊卻通過：$($r.stdout)"
            $apiRes = @($r.json.results | Where-Object { $_.feature -like 'tests/*' })[0]
            $uiRes  = @($r.json.results | Where-Object { $_.feature -like 'web/*' })[0]
            Assert-True $uiRes.passed "前端的 JUnit 最新，卻被後端較早的 TRX 拖成過期：$(@($uiRes.stale_results_newer) -join '|')"
            Assert-Equal 'web/src/OrderPage.tsx' (@($apiRes.stale_results_newer) -join '|')
            Assert-Equal 'TestResults/api.trx' $apiRes.stale_reference
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should '-AllFeatures：不含這次任何情境的 .feature（前幾次迭代的）不要求這次的情境；沒給 -AllFeatures 照舊要求' {
        $spec = $GcSpec + "`n`n## 迭代 2 —— 已出貨可以退貨`n`n${fence}gherkin`n# feature-id: cancel-order`nFeature: 退貨`n  Scenario: 已出貨的訂單改走退貨`n    Given 訂單 1003 的狀態是「已出貨」`n    When 客戶申請退貨 1003`n    Then 系統建立退貨單`n$fence`n"
        $ret = "# feature-id: cancel-order`nFeature: 退貨`n  Scenario: 已出貨的訂單改走退貨`n    Given 訂單 1003 的狀態是「已出貨」`n    When 客戶申請退貨 1003`n    Then 系統建立退貨單`n"
        try {
            New-GcProject -spec $spec
            [IO.File]::WriteAllText((Join-Path $GcRoot 'tests/Features/Return.feature'), $ret, $GcUtf8)
            $r = Invoke-GcMany @('tests/Features/CancelOrder.feature', 'tests/Features/Return.feature') -All
            Assert-Equal 0 $r.exit "迭代 1 的那份被要求含迭代 2 的情境：$($r.stdout) $($r.stderr)"
            Assert-Equal 0 @($r.json.results[0].blocks).Count
            $r = Invoke-Gc
            Assert-Equal 2 $r.exit '只給迭代 1 那份、沒給 -AllFeatures 時，照舊要它含這次的情境'
            Assert-Equal '已出貨的訂單改走退貨' @($r.json.results[0].missing_scenarios)[0]
        } finally { Remove-Item $GcRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
