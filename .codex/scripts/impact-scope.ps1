# impact-scope.ps1
# 兩種用法：
#   -Keywords a,b          從需求關鍵字推導「排序後的候選檔案集」，讓 impact 分析從「LLM 猜哪些檔相關」
#                          變成「讀分數最高的 N 個檔」（② sa-analyst）。
#   -Usages X [-Writes Y]  已經知道要改哪個方法／屬性／SP（使用者指定了位置，或 ② 由 orchestrator 自己查）：
#                          列出用到它的每一行，只給檔:行與那一行，讀的人不必開檔。說明見下面「-Usages」那一段。
#
# -Keywords 的評分：命中 symbol table (3) > 命中檔名 (2) > 命中內容 (1)，再加 ProjectReference 鄰近度。
# 關鍵字命中介面名時，實作它的檔與註冊它的檔也一起排進來 —— 那兩處正是擴充點所在，
# 而它們的檔名通常跟需求關鍵字完全不同，純靠檔名／內容比對排不出來。
# 優先使用 repo-index.ps1 產生的索引；索引不存在時退化為直接搜尋。
#
# 內容命中只算會被編譯的程式碼（lib/active-code.ps1）：只在註解、TODO 或註解掉的舊碼裡提到關鍵字的檔不加分。
# 讀者只讀前 N 名，一個整檔都是註解的舊實作排上去，就佔掉一個真的實作的位置。
#
# 每個候選檔帶著索引裡它的 `types`、`bases` 與 DI 註冊（`registered`：誰把它掛上去；`registers`：它掛了什麼）。
# 「有沒有現成的擴充點」「實作有沒有真的被掛上去」多半在這裡就答得出來 —— sa-analyst 不必去讀 index.json
# （2,000 檔的專案就近 1 MB，模型讀不下）。
#
# 內容比對在 git repo 裡先用 `git grep` 篩出有關鍵字的檔，只對那些檔讀全文、剝註解、計分；以前每次都把每個
# .cs／.java／.sql 讀一遍。非 git 照舊逐檔讀。工作區底下有好幾個 repo（前後端分開）時每個各 grep 一次。
#
# Exit: 0 = 完成；1 = 錯誤。

[CmdletBinding()]
param(
    [string[]]$Keywords = @(),
    [string[]]$Usages = @(),
    [string[]]$Writes = @(),
    [string]$Root = '.',
    [string]$IndexPath = 'bdd-docs/.cache/index.json',
    [int]$TopN = 12,
    [int]$Limit = 20
)

$ErrorActionPreference = 'Stop'

# ---- 標準 I/O：被程式呼叫時一律 UTF-8 ----
# Codex 送進來的 payload 是 UTF-8、也用 UTF-8 解讀 hook 的輸出；Windows 上 [Console] 的編碼卻跟著 console 的
# code page 走（zh-TW 是 cp950；並行的 hook 共用同一個 console，偶爾連輸出端也是）。Codex 0.154.0 實測的後果：
# 一份 743 字、meta 完整的中文 handoff 被解成 1772 字、JSON 解析失敗、抓不到 mode —— **每一次 spawn 都被擋**；
# 阻斷理由的中文到模型手上是亂碼。只在被重導向時才換：人在終端機跑的時候照 console 的 code page 顯示。
# 同一段在每一支會被程式呼叫的腳本裡各有一份（清單由 test-hook-payload.ps1 守住）。
$Utf8NoBom = [Text.UTF8Encoding]::new($false)
if ([Console]::IsOutputRedirected) { $w = [IO.StreamWriter]::new([Console]::OpenStandardOutput(), $Utf8NoBom); $w.AutoFlush = $true; [Console]::SetOut($w) }
if ([Console]::IsErrorRedirected)  { $w = [IO.StreamWriter]::new([Console]::OpenStandardError(),  $Utf8NoBom); $w.AutoFlush = $true; [Console]::SetError($w) }
function Read-StdinUtf8 {
    if ([Console]::IsInputRedirected) { return [IO.StreamReader]::new([Console]::OpenStandardInput(), $Utf8NoBom).ReadToEnd() }
    return [Console]::In.ReadToEnd()
}

. (Join-Path $PSScriptRoot 'lib/active-code.ps1')
. (Join-Path $PSScriptRoot 'lib/source-files.ps1')
. (Join-Path $PSScriptRoot 'lib/node-project.ps1')
. (Join-Path $PSScriptRoot 'lib/workspace-repos.ps1')
$Root = (Resolve-Path $Root).Path
$excludeDirs = @('bin', 'obj', 'node_modules', 'packages', '.git', '.vs', 'TestResults') + $script:NodeGeneratedDirs

function ConvertTo-RelPath([string]$full) {
    if ($full.StartsWith($Root, [StringComparison]::Ordinal)) { return $full.Substring($Root.Length).TrimStart('\', '/').Replace('\', '/') }
    ($full -replace [regex]::Escape($Root), '').TrimStart('\', '/') -replace '\\', '/'
}

# 正規化：透過 `pwsh -File` 呼叫時，陣列參數會被當成單一字串傳入
# （例：-Keywords 'A','B' → 一個元素 "'A','B'"）。統一拆逗號並去引號。
# -Usages／-Writes 去重要分大小寫：同一個欄位在 C# 叫 Status、在前端叫 status，兩個都要找。
function Split-Terms($list, [switch]$CaseSensitive) {
    $items = @($list | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim().Trim("'", '"').Trim() } | Where-Object { $_ })
    if ($CaseSensitive) { $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal); return @($items | Where-Object { $seen.Add($_) }) }
    return @($items | Sort-Object -Unique)
}
$terms      = @(Split-Terms $Keywords)
$useNames   = @(Split-Terms $Usages -CaseSensitive)
$writeNames = @(Split-Terms $Writes -CaseSensitive)
$usageMode  = ($useNames.Count + $writeNames.Count) -gt 0
if ($usageMode -and $terms.Count) { Write-Error '-Keywords（排候選）與 -Usages／-Writes（查用到它的地方）一次只能用一種'; exit 1 }
if (-not $usageMode -and -not $terms) { Write-Error 'Keywords required（已經知道要改哪個方法：改用 -Usages {名字}）'; exit 1 }

# 前端的原始碼只算 package.json 底下的（同 repo-index）：wwwroot/lib 的 jquery.js 不是這個專案寫的，命中了只是佔掉前幾名。
function Get-NodeSourceFiles($workspace) {
    $nodeDirs = @($workspace | Where-Object { $_.Name -eq 'package.json' } | ForEach-Object { $_.DirectoryName })
    if (-not $nodeDirs.Count) { return @() }
    @($workspace | Where-Object {
        $full = $_.FullName
        $_.Name -match $script:NodeSourceRe -and $_.Name -notmatch $script:NodeIgnoredRe -and
            @($nodeDirs | Where-Object { $full.StartsWith($_ + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) }).Count
    })
}
$jsPathspecs = @('*.ts', '*.tsx', '*.mts', '*.cts', '*.js', '*.jsx', '*.mjs', '*.cjs', '*.vue', '*.svelte')

# git repo：先用 git grep 篩出「有任一個詞」的檔，只讀那些。-F 逐詞（避開 PowerShell regex 與 git ERE 的語法差異）、
# -i 不分大小寫（寬的那一側；真正的比對在讀檔之後）；--untracked 一定要 —— 這套流程不 commit，上一個需求新增的檔全是未追蹤的；
# --no-exclude-standard 讓被 .gitignore 掉、但不在排除目錄裡的檔照樣算（跟逐檔讀的集合一樣），最後再跟走訪的結果取交集。
# git grep 讀不到 UTF-16（SSMS 舊版存 .sql 的預設），所以帶 UTF-16 BOM 的 .sql 另外補回來，照舊逐檔讀。
# 工作區底下每個 repo 各 grep 一次（lib/workspace-repos.ps1）：根目錄的 git grep 不會走進巢狀 repo，前後端分成兩個 repo 時
# 等於什麼都沒搜到 —— 而且不報錯。不在任何一個 grep 成功的 repo 裡的檔，照舊逐檔讀。
$script:ContentScan = 'read-all'
function Select-ContentFiles($files, [string[]]$words, [string[]]$pathspecs) {
    $hits = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $grepped = @()
    $repos = @(Get-WorkspaceRepos $Root)
    foreach ($repo in $repos) {
        $gitArgs = @('grep', '-l', '-i', '-F', '--untracked', '--no-exclude-standard')
        foreach ($wd in $words) { $gitArgs += @('-e', $wd) }
        $gitArgs += @('--') + $pathspecs
        $out = Invoke-GitUtf8 $repo.dir $gitArgs
        if ($out.exit -ne 0 -and $out.exit -ne 1) { continue }   # 0 = 有命中、1 = 沒有命中；其他是錯誤 → 這個 repo 退回逐檔讀
        $grepped += $repo
        $prefix = if ($repo.rel) { "$($repo.rel)/" } else { '' }
        foreach ($l in $out.lines) { [void]$hits.Add($prefix + ($l -replace '\\', '/')) }
    }
    if (-not $grepped.Count) { $script:ContentScan = 'read-all'; return @($files) }
    $script:ContentScan = 'git-grep'
    @($files | Where-Object {
        $rel = ConvertTo-RelPath $_.FullName
        if ($hits.Contains($rel)) { return $true }
        $owner = Get-RepoOf $repos $rel
        if (-not $owner -or $owner.repo.dir -notin $grepped.dir) { return $true }   # 不在任何 repo 裡、或那個 repo 的 grep 失敗：逐檔讀
        if ($_.Extension -ne '.sql' -or $_.Length -lt 2) { return $false }
        $b = [byte[]]::new(2)
        try { $s = [IO.File]::OpenRead($_.FullName); try { [void]$s.Read($b, 0, 2) } finally { $s.Dispose() } } catch { return $false }
        return (($b[0] -eq 0xFF -and $b[1] -eq 0xFE) -or ($b[0] -eq 0xFE -and $b[1] -eq 0xFF))
    })
}

# ======================================================================================================
# -Usages：用到它的每一行
# ======================================================================================================
# 為什麼要有：使用者指定了位置的改動，最常見的錯是「位置對了、但同一條規則還有別的路徑」—— 他指定的是 API 的
# CancelOrder，批次與後台也會把訂單改成取消。sa-analyst 的分析會順手看到這些；② 由 orchestrator 自己查時沒有人看，
# 而「既有測試」漏列的話，implementer 到 ④ 才發現要改舊測試、照規則得停下來問人。四份清單：
#   declarations  同名的宣告：介面、各個實作、同名的 SP、MyBatis 的 statement id。不只一個實作 → 平行路徑。
#   callers       直接呼叫端（一層）：寫進「連帶影響」。
#   tests         測試檔裡引用它的（看路徑判斷）：哪幾個會走到這次改的行為，寫進「既有測試」。
#   writes        -Writes 的欄位／屬性被寫入的地方：賦值（含 +=、??=）、setter（setX(…)／SetX(…)）、EF Core 的
#                 SetProperty(o => o.X, …)、SQL 的 UPDATE … SET 與 INSERT 的欄位清單 —— .sql、MyBatis mapper，以及寫在
#                 程式字串裡的（Dapper、ADO.NET、JDBC、JPQL 最常見的寫法；只認 .sql 的話，repository 裡那句 UPDATE 正好是
#                 被漏掉的那條平行路徑）。SQL 那一半連蛇形的欄位名一起找（CancelledAt 也找 cancelled_at，輸出的 sql-columns）。
#                 測試檔裡的不算（那是在準備資料）。一行既是宣告又帶初始值的，算宣告。
# 每一筆（宣告除外）附上它在哪個方法裡（in）：只看 SET status = 'Cancelled' 那一行，分不出是正要改的那個方法、還是另一條
# 路徑，讀的人只能開檔。找的是往上最近的一個宣告（連同它上面的 attribute／annotation），找不到就不附。
# 比對：程式碼分大小寫、整個識別字（CancelOrder 不吃 CancelOrderAsync）；SQL 與 MyBatis mapper 不分大小寫。
# 程式檔裡字串裡外分開看：賦值與 setter 只看字串外（字串裡的 WHERE status = 'Paid' 不是賦值），SQL 只看字串裡。
# 註解與 #if false 先剝掉（lib/active-code.ps1，行數不變），所以行號就是原檔的行號；印出來的是原檔那一行。
# 找不到的：反射、字串組出來的名稱、repo 外的 SP、動態 SQL、ORM 用物件寫入、設定檔 —— 清單是下限，不是全部（輸出的 not-searched 寫明）。
# 每份最多 -Limit 筆（預設 20），超過標 truncated：那已經不是一個人掃得完的範圍，讀者該換通道（委派 sa-analyst）。
if ($usageMode) {
    foreach ($n in @($useNames) + @($writeNames)) {
        if ($n -notmatch '^[\p{L}_][\p{L}\p{Nd}_]*$') {
            Write-Error "「$n」不是一個識別字 —— 只帶方法、屬性、欄位或 SP 的名字本身，不帶類別或 schema（Order.Status 寫 Status，dbo.CancelOrder 寫 CancelOrder）"
            exit 1
        }
    }
    $esc = { param($names) (@($names) | ForEach-Object { [regex]::Escape($_) }) -join '|' }
    $useAlt    = & $esc $useNames
    $writeAlt  = & $esc $writeNames
    $setterAlt = & $esc @($writeNames | ForEach-Object { $_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1) })

    $useRe = if ($useNames.Count) { "(?<!\w)(?:$useAlt)(?!\w)" } else { $null }
    # 宣告：[屬性／註解標記] [修飾詞…] 型別 名字 然後是 ( { => ; 或 =（不是 ==）。型別那一格不能是 return／await 這類關鍵字。
    $declCodeRe = if ($useNames.Count) {
        '^\s*(?:\[[^\]]*\]\s*)*(?:@\w+(?:\([^)]*\))?\s+)*' +
        '(?:(?:public|private|protected|internal|static|virtual|override|abstract|sealed|async|extern|unsafe|partial|final|synchronized|default|export|readonly)\s+)*' +
        '(?!(?:return|await|throw|yield|else|case|new|var|let|const|in|out|ref|is|as|goto|using|typeof|nameof|sizeof|delete|if|while|for|foreach|switch|catch|when|and|or|not)\b)' +
        "[\w<>\[\],.?]+\s+(?:$useAlt)\s*(?:<[^<>()]*>)?\s*(?:\(|\{|=>|;|=(?!=))"
    } else { $null }
    $declSqlRe = if ($useNames.Count) {
        "^\s*(?:CREATE|ALTER)\s+(?:OR\s+(?:ALTER|REPLACE)\s+)?(?:PROC|PROCEDURE|FUNCTION|VIEW|TRIGGER|TABLE|TYPE)\s+(?:[\w\[\]`"]+\.)*[\[`"]?(?:$useAlt)[\]`"]?(?!\w)" +
        "|\bid\s*=\s*`"(?:$useAlt)`""   # MyBatis：<update id="cancelOrder"> 就是 mapper 介面那個方法的 SQL
    } else { $null }
    $writeCodeRe = if ($writeNames.Count) {
        "(?<!\w)(?:$writeAlt)\s*(?:[-+*/%&|^]|<<|>>|\?\?)?=(?![=>])|(?<!\w)[sS]et(?:$setterAlt)\s*\(" +
        "|\bSetProperty\s*\(\s*\(?\s*\w+\s*\)?\s*=>\s*\w+\.(?:$writeAlt)(?!\w)"   # EF Core 的 ExecuteUpdate：批次作業最常見的寫法
    } else { $null }
    # 宣告順便給初始值的（欄位、區域變數：OrderStatus Status = …、var status = …、const status = …）不是寫入那個欄位。
    $initDeclRe = if ($writeNames.Count) {
        '^\s*(?:\[[^\]]*\]\s*)*(?:(?:public|private|protected|internal|static|readonly|final|const|export|let|var)\s+)*' +
        "(?!(?:return|else|case|await|throw|yield|new)\b)[\w<>\[\],.?]+\s+(?:$writeAlt)\s*=(?!=)"
    } else { $null }
    # SQL：UPDATE … SET 那一段（到 WHERE／FROM／下一個陳述式為止）裡的「欄位 =」，以及 INSERT 的欄位清單。
    # 不認 SET @變數 =（T-SQL 的變數賦值）；WHERE Status = 1 是讀，不算。
    # 欄位名在 SQL 裡常是蛇形（屬性 CancelledAt ↔ 欄位 cancelled_at）：SQL 那一半連蛇形一起找。不這樣的話，讀的人得先去查
    # schema 才知道要帶什麼名字 —— 而 ② 自己查的時候正好不看 schema。
    $sqlNames = [Collections.Generic.List[string]]::new()
    foreach ($n in $writeNames) {
        $snake = ([regex]::Replace($n, '(?<=[\p{Ll}\p{Nd}])(?=\p{Lu})|(?<=\p{Lu})(?=\p{Lu}\p{Ll})', '_')).ToLowerInvariant()
        foreach ($v in @($n, $snake)) { if (-not @($sqlNames | Where-Object { $_ -ieq $v }).Count) { $sqlNames.Add($v) } }
    }
    $sqlAlt = & $esc $sqlNames
    $sqlUpdateRe = '(?is)\bUPDATE\b[^;]*?\bSET\b(?<set>(?:(?!\b(?:WHERE|FROM|OUTPUT|GO|END|UPDATE|INSERT|DELETE|SELECT|MERGE|WHEN)\b)[^;])*)'
    $sqlAssignRe = "(?i)(?<![\w@.\]])(?:\[?\w+\]?\.)?\[?(?:$sqlAlt)\]?\s*=(?!=)"
    $sqlInsertRe = '(?is)\bINSERT\s+(?:INTO\s+)?[\w.\[\]"#@]+\s*\((?<cols>[^)]*)\)'
    $sqlColRe    = "(?i)(?<![\w@])\[?(?:$sqlAlt)\]?(?!\w)"

    # 測試檔：目錄叫 test(s)／__tests__／spec(s)、或以 .Tests／.UnitTests／-tests 結尾（含 Java 的 src/test/），
    # 或檔名是 *Test(s)／*Steps 的 .cs／.java／.kt、*IT.java，或 *.test.*／*.spec.* 的前端檔。
    # 不認 *Spec.cs：DDD 的 Specification 類別常這樣命名，那是 production code。
    function Test-IsTestPath([string]$rel) {
        $parts = @($rel -split '/')
        if ($parts.Count -gt 1) {
            foreach ($d in $parts[0..($parts.Count - 2)]) {
                if ($d -match '(?i)^(tests?|__tests__|specs?)$|[._-](unit|integration|acceptance|functional|e2e)?tests?$') { return $true }
            }
        }
        $name = $parts[-1]
        return ($name -cmatch '(Tests?|Steps)\.(cs|java|kt)$|IT\.java$') -or ($name -match '(?i)\.(test|spec)\.[cm]?[jt]sx?$')
    }
    function Format-Line([string]$s) { $s = $s.Trim(); if ($s.Length -gt 160) { $s = $s.Substring(0, 157) + '…' }; return $s }

    # 程式檔的字串（註解已經剝掉，同 lib/active-code.ps1 認的那幾種）。字元常值（'"'）整個吃掉，不然裡面的 " 會被當成字串開頭。
    $strLexers = @{
        c  = [regex]::new('@\$?"(?<s>(?:[^"]|"")*)"|(?<q>"{3,})(?<s>[\s\S]*?)\k<q>|"(?<s>(?:\\.|[^"\\\r\n])*)"|''(?:\\.|[^''\\\r\n])*''')
        js = [regex]::new('`(?<s>(?:\\.|[^`\\])*)`|"(?<s>(?:\\.|[^"\\\r\n])*)"|''(?<s>(?:\\.|[^''\\\r\n])*)''')
    }
    # 回傳兩份跟原文等長、換行在同一個位置的文字（所以行號照舊）：
    #   code：字串的內容換成空白 —— 找賦值、setter 用
    #   sql ：只留字串的內容 —— 找 UPDATE … SET、INSERT 用。程式碼的 ; 留著：一句 log 裡的 update 不會接到下一句的 SET。
    function Split-CodeStrings([string]$text, [regex]$re) {
        $code  = $text.ToCharArray()
        $sql   = [regex]::Replace($text, '[^\r\n;]', ' ').ToCharArray()
        $blank = [regex]::Replace($text, '[^\r\n]', ' ')
        foreach ($m in $re.Matches($text)) {
            $g = $m.Groups['s']
            if (-not $g.Success -or $g.Length -eq 0) { continue }
            $text.CopyTo($g.Index, $sql, $g.Index, $g.Length)
            $blank.CopyTo($g.Index, $code, $g.Index, $g.Length)
        }
        return @([string]::new([char[]]$code), [string]::new([char[]]$sql))
    }

    # in：往上最近的一個宣告。宣告上面的 attribute／annotation 那幾行算它的（@Query("update …") 是底下那個方法的 SQL）。
    # 程式碼認：帶修飾詞的成員；沒有修飾詞的「型別 名字(」（C# 預設 private 的方法、介面成員；開頭是 return／await 這類
    # 關鍵字的不算）；JS 的 function、const x = (…) =>、class 裡的 x(…) {；C# 的屬性（setter 裡的寫入算那個屬性的）；
    # JS 測試的 it('…')／test('…')（in 就是測試名，「既有測試」要寫的那一個）。SQL 認 CREATE／ALTER PROCEDURE 之類；
    # MyBatis 認 statement 的 id。認不出來的寫法（多行的簽章）會指到上一個宣告 —— 讀的人看 text 對不上時以 text 為準。
    $notType = '(?!(?:return|await|throw|yield|else|case|new|var|let|const|using|goto|in|out|ref|is|as|typeof|nameof|sizeof|delete|if|while|for|foreach|switch|catch|when|lock|fixed|do|try|finally|checked|unchecked|import|package|namespace|class|interface|enum|struct|record|where|select|from|orderby|group|join|with|function|throws|super|this)\b)'
    $annot   = '(?:[ \t]*(?:@\w+(?:\((?:[^()\r\n]|\([^()\r\n]*\))*\))?|\[[^\]\r\n]*\])[ \t]*\r?\n)*'
    $ident   = '[\p{L}_$][\p{L}\p{Nd}_$]*'
    $typeTok = '[\w.?\[\],]+(?:[ \t]*<[^\r\n(]*?>)?[\[\]?]*'
    # 順序有意義：同一個位置有好幾條對得上時取前面那條。測試名放第一條 —— test('…', function () { 也長得像「x(…) {」。
    $memberRe = [regex]::new('^' + $annot + '(?:' + (@(
        "[ \t]*(?:it|test)(?:\.(?:only|skip))?[ \t]*\([ \t]*(?<q>['```"])(?<name>(?:(?!\k<q>)[^\r\n])+)\k<q>"
        "[ \t]*(?:\[[^\]\r\n]*\][ \t]*)*(?:@\w+(?:\([^)\r\n]*\))?[ \t]+)*(?:(?:public|private|protected|internal|static|virtual|override|abstract|sealed|async|extern|unsafe|partial|final|synchronized|export|readonly|default)[ \t]+)+(?:<[^<>\r\n]*>[ \t]*)?(?:$typeTok[ \t]+)?(?<name>$ident)[ \t]*(?:<[^<>()\r\n]*>)?[ \t]*\("
        "[ \t]*(?:\[[^\]\r\n]*\][ \t]*)*$notType$typeTok[ \t]+(?<name>$ident)[ \t]*(?:<[^<>()\r\n]*>)?[ \t]*\("
        "[ \t]*(?:export[ \t]+)?(?:default[ \t]+)?(?:async[ \t]+)?function\b[ \t]*\*?[ \t]*(?<name>$ident)[ \t]*\("
        "[ \t]*(?:export[ \t]+)?(?:const|let|var)[ \t]+(?<name>$ident)[ \t]*(?::[^=\r\n]+)?=[ \t]*(?:async[ \t]*)?(?:\([^)\r\n]*\)|$ident)[ \t]*(?::[^=\r\n]+)?=>"
        "[ \t]*(?:(?:public|private|protected|static|async|readonly|override|get|set)[ \t]+)*$notType(?<name>$ident)[ \t]*(?:<[^<>()\r\n]*>)?[ \t]*\([^)\r\n]*\)[ \t]*(?::[^{;\r\n]+)?\{"
        "[ \t]*(?:\[[^\]\r\n]*\][ \t]*)*(?:(?:public|private|protected|internal|static|virtual|override|abstract|sealed|required|readonly|partial)[ \t]+)+$typeTok[ \t]+(?<name>$ident)[ \t]*(?:\{|=>|\r?$)"
    ) -join '|') + ')', 'Multiline')
    $sqlObjRe     = [regex]::new('^[ \t]*(?:CREATE|ALTER)[ \t]+(?:OR[ \t]+(?:ALTER|REPLACE)[ \t]+)?(?:PROC|PROCEDURE|FUNCTION|TRIGGER|VIEW)[ \t]+(?:[\w\[\]`"]+\.)*[\[`"]?(?<name>[\p{L}_][\p{L}\p{Nd}_]*)', 'Multiline, IgnoreCase')
    $mapperStmtRe = [regex]::new('<(?:select|insert|update|delete|sql)\b[^>]*?\bid\s*=\s*"(?<name>[^"]+)"', 'IgnoreCase')

    $workspace = Get-WorkspaceFiles -Root $Root -ExcludeDirs $excludeDirs
    $files = @(Select-WorkspaceFiles -Files $workspace -Patterns '*.cs', '*.java', '*.sql', '*.xml') + @(Get-NodeSourceFiles $workspace)
    $grepWords = @($useNames) + @($sqlNames) + @($writeNames | ForEach-Object { 'set' + $_ })
    $pathspecs = @('*.cs', '*.java', '*.sql', '*.xml') + $jsPathspecs
    $files = @(Select-ContentFiles $files $grepWords $pathspecs)

    $decls = [Collections.Generic.List[object]]::new(); $callers = [Collections.Generic.List[object]]::new()
    $tests = [Collections.Generic.List[object]]::new(); $writeHits = [Collections.Generic.List[object]]::new()
    foreach ($f in $files) {
        $raw = $null
        try { $raw = [IO.File]::ReadAllText($f.FullName) } catch { continue }   # 認得 BOM（UTF-16 的 .sql 也讀得到），沒有 BOM 照 UTF-8
        if (-not $raw) { continue }
        $ext = $f.Extension.ToLowerInvariant()
        if ($ext -eq '.xml' -and $raw -notmatch '<mapper\b|<sqlMap\b') { continue }   # 只看 MyBatis／iBatis 的 mapper；csproj、設定檔不算
        $isSql  = $ext -in '.sql', '.xml'
        $rel    = ConvertTo-RelPath $f.FullName
        $isTest = Test-IsTestPath $rel
        $active = Get-ActiveCode $raw $ext
        $rawLines = $raw -split '\r?\n'
        $actLines = $active -split '\r?\n'
        $opt = if ($isSql) { [Text.RegularExpressions.RegexOptions]::IgnoreCase } else { [Text.RegularExpressions.RegexOptions]::None }
        # 程式檔：賦值與 setter 只看字串外（$codeText），SQL 只看字串裡（$sqlText）。.sql 與 mapper 整份都是 SQL。
        $codeText = $active
        $sqlText  = if ($isSql) { $active } else { $null }
        $lexer = $strLexers[[string]$script:ActiveCodeLexerByExt[$ext]]
        if ($writeNames.Count -and -not $isSql -and -not $isTest -and $lexer) { $codeText, $sqlText = Split-CodeStrings $active $lexer }
        $codeLines = $codeText -split '\r?\n'
        $nlList = [Collections.Generic.List[int]]::new()
        foreach ($nm in [regex]::Matches($active, "`n")) { $nlList.Add($nm.Index) }
        $nl = $nlList.ToArray()
        # 位移 → 第幾行（從 0 起算）：它前面有幾個換行
        $lineOf = { param([int]$offset) $k = [Array]::BinarySearch($nl, $offset); if ($k -lt 0) { $k = -bnot $k }; $k }
        $anchorRe = if ($ext -eq '.sql') { $sqlObjRe } elseif ($ext -eq '.xml') { $mapperStmtRe } else { $memberRe }
        $aLine = [Collections.Generic.List[int]]::new(); $aName = [Collections.Generic.List[string]]::new()
        foreach ($am in $anchorRe.Matches($codeText)) { $aLine.Add((& $lineOf $am.Index)); $aName.Add($am.Groups['name'].Value) }
        $aLines = $aLine.ToArray()
        $inOf = { param([int]$i) $k = [Array]::BinarySearch($aLines, $i); if ($k -lt 0) { $k = (-bnot $k) - 1 }; if ($k -ge 0) { $aName[$k] } }
        $seenWrite = @{}
        $add = {
            param($list, [int]$i, [bool]$withIn = $true)
            $o = [ordered]@{ file = $rel; line = $i + 1 }
            if ($withIn) { $in = & $inOf $i; if ($in) { $o['in'] = $in } }
            $o['text'] = Format-Line $rawLines[$i]
            $list.Add([pscustomobject]$o)
        }

        for ($i = 0; $i -lt $actLines.Count; $i++) {
            $a = $actLines[$i]
            $isDecl = $false
            if ($useRe -and [regex]::IsMatch($a, $useRe, $opt)) {
                $isDecl = [regex]::IsMatch($a, $(if ($isSql) { $declSqlRe } else { $declCodeRe }), $opt)
                if ($isTest) { & $add $tests $i } elseif ($isDecl) { & $add $decls $i $false } else { & $add $callers $i }
            }
            if ($writeCodeRe -and -not $isSql -and -not $isTest) {
                $c = $codeLines[$i]
                if ([regex]::IsMatch($c, $writeCodeRe)) {
                    $declHere = $isDecl -or ($declCodeRe -and [regex]::IsMatch($a, $declCodeRe))
                    if (-not $declHere -and -not [regex]::IsMatch($c, $initDeclRe)) { $seenWrite[$i] = $true; & $add $writeHits $i }
                }
            }
        }
        if ($writeNames.Count -and $sqlText -and -not $isTest) {
            foreach ($m in [regex]::Matches($sqlText, $sqlUpdateRe)) {
                $g = $m.Groups['set']
                foreach ($hit in [regex]::Matches($g.Value, $sqlAssignRe)) {
                    $i = & $lineOf ($g.Index + $hit.Index)
                    if (-not $seenWrite.ContainsKey($i)) { $seenWrite[$i] = $true; & $add $writeHits $i }
                }
            }
            foreach ($m in [regex]::Matches($sqlText, $sqlInsertRe)) {
                $g = $m.Groups['cols']
                foreach ($hit in [regex]::Matches($g.Value, $sqlColRe)) {
                    $i = & $lineOf ($g.Index + $hit.Index)
                    if (-not $seenWrite.ContainsKey($i)) { $seenWrite[$i] = $true; & $add $writeHits $i }
                }
            }
        }
    }

    $sortList = { param($list) @($list | Sort-Object file, line) }
    $all = [ordered]@{ declarations = (& $sortList $decls); callers = (& $sortList $callers); tests = (& $sortList $tests); writes = (& $sortList $writeHits) }
    $counts = [ordered]@{}; foreach ($k in $all.Keys) { $counts[$k] = $all[$k].Count }
    $truncated = @($counts.Values | Where-Object { $_ -gt $Limit }).Count -gt 0
    $out = [ordered]@{
        status         = 'completed'
        mode           = 'usages'
        usages         = $useNames
        'writes-of'    = $writeNames
        'sql-columns'  = @($sqlNames)
        'content-scan' = $script:ContentScan
        limit          = $Limit
        counts         = $counts
        truncated      = $truncated
    }
    foreach ($k in $all.Keys) { $out[$k] = @($all[$k] | Select-Object -First $Limit) }
    $out['not-searched'] = '反射、字串組出來的名稱、repo 外的 SP、動態 SQL、ORM 用物件寫入（update({ status: … })）、設定檔裡的名字都找不到 —— 清單是下限，不是全部'
    [pscustomobject]$out | ConvertTo-Json -Depth 5
    exit 0
}

# ======================================================================================================
# -Keywords：排序後的候選檔案集
# ======================================================================================================
$termRe = ($terms | ForEach-Object { [regex]::Escape($_) }) -join '|'

$scores = @{}   # relPath -> [pscustomobject]@{ score; reasons }
function Add-Score([string]$path, [int]$pts, [string]$reason) {
    if (-not $path) { return }
    if (-not $scores.ContainsKey($path)) {
        $scores[$path] = [pscustomobject]@{ score = 0; reasons = New-Object System.Collections.ArrayList }
    }
    $scores[$path].score += $pts
    if ($scores[$path].reasons -notcontains $reason) { [void]$scores[$path].reasons.Add($reason) }
}

# ---------- 1. 索引：symbol 命中（權重 3） ----------
$index = $null
$indexUsed = $false
if (Test-Path $IndexPath) {
    try { $index = Get-Content $IndexPath -Raw | ConvertFrom-Json; $indexUsed = $true } catch { }
}

if ($indexUsed -and $index.symbols) {
    foreach ($s in $index.symbols) {
        $hits = @()
        foreach ($t in $s.types)   { if ($t   -match $termRe) { $hits += "type:$t" } }
        foreach ($m in $s.methods) { if ($m   -match $termRe) { $hits += "method:$m" } }
        # bases 的形狀是 "Impl : Base1, Base2" —— 只比對冒號右邊，左邊已由 types 計分過
        foreach ($b in $s.bases) {
            $rhs = ($b -split ' : ', 2)[-1]
            if ($rhs -match $termRe) { $hits += "implements:$rhs" }
        }
        if ($hits.Count) { Add-Score $s.file (3 * $hits.Count) ("symbol " + (($hits | Select-Object -First 3) -join ',')) }
    }
    # entrypoints 命中額外加權
    foreach ($e in $index.entrypoints) { if ($e -match $termRe) { Add-Score $e 2 'entrypoint-name' } }
    # DI 註冊命中：實作有沒有真的被掛上去，只有註冊處看得到
    foreach ($d in $index.'di-registrations') {
        if ("$($d.service) $($d.impl)" -match $termRe) { Add-Score $d.file 2 "di:$($d.kind)<$($d.service)>" }
    }
}

# ---------- 2. 檔名命中（權重 2） ----------
# 整棵樹只走一次，排除的目錄不進去（lib/source-files.ps1）。
$workspace = Get-WorkspaceFiles -Root $Root -ExcludeDirs $excludeDirs
$allFiles = @(Select-WorkspaceFiles -Files $workspace -Patterns '*.cs', '*.java', '*.csproj', '*.json', '*.sql', '*.xml')
$jsFiles = @(Get-NodeSourceFiles $workspace)
$allFiles += $jsFiles
foreach ($f in $allFiles) {
    if ($f.BaseName -match $termRe) { Add-Score (ConvertTo-RelPath $f.FullName) 2 "filename:$($f.BaseName)" }
}

# ---------- 3. 內容命中（權重 1） ----------
$contentFiles = @($allFiles | Where-Object { $_.Extension -in '.cs', '.java', '.sql' }) + $jsFiles
$pathspecs = @('*.cs', '*.java', '*.sql') + $(if ($jsFiles.Count) { $jsPathspecs } else { @() })
$contentFiles = @(Select-ContentFiles $contentFiles $terms $pathspecs)

foreach ($f in $contentFiles) {
    $txt = Get-Content $f.FullName -Raw -ErrorAction SilentlyContinue
    # 先用原文篩（便宜），命中了才剝註解再算 —— 多數檔一個關鍵字都沒有，不必替它們付剝註解的成本。
    if ($txt -and $txt -match $termRe) {
        $txt = Get-ActiveCode $txt $f.Extension
        if ($txt -match $termRe) {
            $n = ([regex]::Matches($txt, $termRe)).Count
            Add-Score (ConvertTo-RelPath $f.FullName) ([Math]::Min($n, 5)) "content x$n"
        }
    }
}

# ---------- 4. ProjectReference 鄰近度 ----------
if ($indexUsed -and $index.projects) {
    $hotProjects = @()
    foreach ($p in $index.projects) {
        $dir = Split-Path $p.path -Parent
        if ($scores.Keys | Where-Object { $_ -like "$dir/*" }) { $hotProjects += $p.name }
    }
    foreach ($p in $index.projects) {
        if ($p.name -in $hotProjects) { continue }
        $touches = @($p.'project-refs' | Where-Object { $_ -in $hotProjects })
        if ($touches.Count) {
            $dir = Split-Path $p.path -Parent
            foreach ($k in @($scores.Keys | Where-Object { $_ -like "$dir/*" })) {
                Add-Score $k 1 "depends-on:$($touches -join ',')"
            }
        }
    }
}

# ---------- 輸出 ----------
# 每個候選檔帶著索引裡它自己的那一份：types／bases，以及 DI —— registered = 誰把這個檔的型別掛上去（服務或實作是它），
# registers = 這個檔自己掛了什麼（組合根）。沒有索引就只有 file／score／reasons。
$symByFile = @{}
if ($indexUsed) { foreach ($s in @($index.symbols)) { $symByFile[$s.file] = $s } }
function Get-DiText($d) { if ($d.impl) { "$($d.kind)<$($d.service), $($d.impl)>" } else { "$($d.kind) $($d.service)" } }

$ranked = @($scores.GetEnumerator() |
    Sort-Object { $_.Value.score } -Descending |
    Select-Object -First $TopN |
    ForEach-Object {
        $c = [ordered]@{
            file    = $_.Key
            score   = $_.Value.score
            reasons = @($_.Value.reasons | Select-Object -First 4)
        }
        if ($indexUsed) {
            $s = $symByFile[$_.Key]
            if ($s) {
                $c.types = @($s.types | Select-Object -First 5)
                if ($s.bases) { $c.bases = @($s.bases | Select-Object -First 5) }
                $names = @($s.types | ForEach-Object { ($_ -split '\s+')[-1] })
                $reg = @($index.'di-registrations' | Where-Object { $_.file -ne $c.file -and ($_.service -in $names -or $_.impl -in $names) } |
                         Select-Object -First 3 | ForEach-Object { "$(Get-DiText $_) @ $($_.file)" })
                if ($reg.Count) { $c.registered = $reg }
            }
            $own = @($index.'di-registrations' | Where-Object { $_.file -eq $c.file } | Select-Object -First 5 | ForEach-Object { Get-DiText $_ })
            if ($own.Count) { $c.registers = $own }
        }
        [pscustomobject]$c
    })

[pscustomobject]@{
    status         = 'completed'
    keywords       = $terms
    'index-used'   = $indexUsed
    'index-note'   = if ($indexUsed) { $null } else { 'index 不存在，已退化為直接搜尋（候選檔不帶 types／bases／DI）；建議先跑 repo-index.ps1' }
    'content-scan' = $script:ContentScan
    'total-matched'= $scores.Count
    'returned'     = $ranked.Count
    'read-budget'  = "只讀下列 top-$TopN；不得讀清單外檔案，除非追蹤呼叫鏈必要並在回傳中說明"
    candidates     = $ranked
} | ConvertTo-Json -Depth 5
exit 0
