# test-impact-scope.ps1
# impact-scope 排出來的前 N 名是讀者唯一會讀的檔（read-budget 寫明「不得讀清單外檔案」）。
# 只在註解、TODO 或註解掉的舊碼裡提到關鍵字的檔若照樣加分，就會佔掉真的實作的名額 ——
# 而讀者不會知道還有別的檔沒讀到。

$IsScript = (Resolve-Path '.codex/scripts/impact-scope.ps1').Path
$IsRoot   = Join-Path ([IO.Path]::GetTempPath()) 'codex-impact-scope-tests'
$IsUtf8   = [Text.UTF8Encoding]::new($false)

Describe-Suite 'impact-scope / 內容命中只算會被編譯的程式碼' {

    It-Should '只在註解、TODO 裡提到關鍵字的檔不加分；程式碼與字串裡提到的照樣加分' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        $files = @{
            'Legacy/Dead.cs' = "// TODO: 取消訂單要退運費`n/* 取消訂單 的舊做法`n   CancelOld(); */`npublic class A { }"
            'Live/Real.cs'   = "public class B { void M() { Log(`"取消訂單`"); } }"
        }
        foreach ($k in $files.Keys) {
            $p = Join-Path $IsRoot $k
            New-Item -ItemType Directory -Path (Split-Path $p -Parent) -Force | Out-Null
            [IO.File]::WriteAllText($p, $files[$k], $IsUtf8)
        }
        try {
            # 刻意指向不存在的索引：只驗內容命中（index-used = false 時只剩檔名與內容兩項）
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Keywords = '取消訂單'; IndexPath = (Join-Path $IsRoot 'no-index.json') }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $c = @(($r.stdout | ConvertFrom-Json).candidates)
            Assert-True (@($c | Where-Object { $_.file -eq 'Live/Real.cs' }).Count -eq 1) '程式碼（字串）裡的關鍵字沒有加分 —— 字串被當成註解剝掉了'
            Assert-True (@($c | Where-Object { $_.file -eq 'Legacy/Dead.cs' }).Count -eq 0) '只在註解裡提到關鍵字的檔被排進候選'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function New-IsFiles([hashtable]$files) {
    foreach ($k in $files.Keys) {
        $p = Join-Path $IsRoot $k
        New-Item -ItemType Directory -Path (Split-Path $p -Parent) -Force | Out-Null
        [IO.File]::WriteAllText($p, $files[$k], $IsUtf8)
    }
}

Describe-Suite 'impact-scope / git repo 先用 git grep 篩（只讀有關鍵字的檔）' {

    It-Should '這套流程不 commit：未追蹤的新檔照樣找得到；git grep 讀不到的 UTF-16 .sql 也照樣找得到' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{ 'src/Old.cs' = 'public class Old { void M() { Log("CancelOrder"); } }'; 'src/Other.cs' = 'public class Other { }' }
        Push-Location $IsRoot
        try { git init -q 2>$null; git add -A 2>$null; git -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m base 2>$null } finally { Pop-Location }
        New-IsFiles @{ 'src/NewOne.cs' = 'public class NewOne { void M() { Run("CancelOrder"); } }' }   # 上一個需求新增、還沒 commit
        # SSMS 舊版存 .sql 的預設是 UTF-16 LE（帶 BOM）—— git grep 當它是二進位檔，比對不到。
        New-Item -ItemType Directory -Path (Join-Path $IsRoot 'db') -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $IsRoot 'db/usp_Refund.sql'), "EXEC dbo.CancelOrder @id`r`n", [Text.UnicodeEncoding]::new($false, $true))
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Keywords = 'cancelorder'; IndexPath = (Join-Path $IsRoot 'no-index.json'); TopN = 20 }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 'git-grep' $j.'content-scan' 'git repo 裡沒有走 git grep'
            $files = @($j.candidates | ForEach-Object { $_.file })
            foreach ($want in 'src/Old.cs', 'src/NewOne.cs', 'db/usp_Refund.sql') { Assert-True ($want -in $files) "$want 沒被找到：$($files -join '、')" }
            Assert-True ('src/Other.cs' -notin $files) '沒有關鍵字的檔被排進來了'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'impact-scope / 候選檔帶著索引裡它的 types、bases、DI（sa-analyst 不必讀 index.json）' {

    It-Should '實作介面的候選帶 bases 與「誰把它掛上去」；組合根帶「它掛了什麼」' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'App/App.csproj' = '<Project Sdk="Microsoft.NET.Sdk"></Project>'
            'App/Orders/OrderService.cs' = "namespace App.Orders;`npublic interface IOrderService { }`npublic class OrderService : IOrderService`n{`n    public void Cancel(int id) { }`n}"
            'App/Startup.cs' = "public class Startup`n{`n    public void Configure(IServiceCollection services) { services.AddScoped<IOrderService, OrderService>(); }`n}"
        }
        $out = Join-Path $IsRoot '.out'
        try {
            $r = Invoke-Script (Resolve-Path '.codex/scripts/repo-index.ps1').Path -Params @{ Root = $IsRoot; OutDir = $out }
            Assert-Equal 0 $r.exit "repo-index：$($r.stderr)"
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Keywords = 'OrderService'; IndexPath = (Join-Path $out 'index.json') }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $c = @(($r.stdout | ConvertFrom-Json).candidates)
            $svc = $c | Where-Object { $_.file -eq 'App/Orders/OrderService.cs' }
            Assert-True ($null -ne $svc) 'OrderService.cs 不在候選裡'
            Assert-True ('OrderService : IOrderService' -in @($svc.bases)) "沒帶 bases：$(ConvertTo-Json $svc -Compress)"
            Assert-Match 'AddScoped<IOrderService, OrderService> @ App/Startup\.cs' (@($svc.registered) -join '|')
            $root = $c | Where-Object { $_.file -eq 'App/Startup.cs' }
            Assert-Match 'AddScoped<IOrderService, OrderService>' (@($root.registers) -join '|')
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'impact-scope / 前端：package.json 底下的 TS／Vue 檔照樣排名' {

    It-Should '.tsx／.vue 的檔名與內容命中照算；wwwroot/lib 的第三方 js、.next 產物、註解裡的不算' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'web/package.json'                  = '{ "name": "web" }'
            'web/src/CancelOrderButton.tsx'     = 'export function CancelOrderButton() { return null; }'
            'web/src/OrderPanel.vue'            = '<script setup lang="ts">const label = "CancelOrder"</script>'
            'web/src/old.ts'                    = '// CancelOrder 的舊做法'
            'web/.next/server/chunk.js'         = 'CancelOrder CancelOrder'
            'Api/wwwroot/lib/vendor/cancel.js'  = 'function CancelOrder() {}'
        }
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Keywords = 'CancelOrder'; IndexPath = (Join-Path $IsRoot 'no-index.json') }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $files = @(($r.stdout | ConvertFrom-Json).candidates | ForEach-Object { $_.file })
            Assert-True ($files -contains 'web/src/CancelOrderButton.tsx') "前端元件沒排進來：$($files -join ', ')"
            Assert-True ($files -contains 'web/src/OrderPanel.vue') ".vue 的內容命中沒算：$($files -join ', ')"
            Assert-True (-not ($files -contains 'web/src/old.ts')) '只在註解裡提到關鍵字的 .ts 被排進來'
            Assert-True (-not ($files -match '\.next|wwwroot')) "產物或第三方檔被排進來：$($files -join ', ')"
            # git repo 走 git grep 先篩：pathspec 漏了 TS／Vue 的話，前端的內容命中在 git repo 裡全部消失（非 git 照樣綠）
            Push-Location $IsRoot
            try { git init -q 2>$null } finally { Pop-Location }
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Keywords = 'CancelOrder'; IndexPath = (Join-Path $IsRoot 'no-index.json') }
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 'git-grep' $j.'content-scan'
            Assert-True (@($j.candidates | ForEach-Object { $_.file }) -contains 'web/src/OrderPanel.vue') 'git repo 裡 .vue 的內容命中不見了（git grep 的 pathspec 沒帶前端副檔名）'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'impact-scope / 前後端分成兩個 repo、工作流裝在外層' {

    It-Should '根目錄是 repo、底下還有巢狀 repo → 巢狀 repo 裡的檔照樣找得到，沒關鍵字的照樣篩掉' {
        # 根目錄的 git grep 不會走進巢狀 repo（對它只是一個未追蹤的目錄）—— 以前後端整個 repo 一個檔都排不進來，而且不報錯。
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'backend/src/CancelService.cs' = 'public class CancelService { void M() { Log("CancelOrder"); } }'
            'backend/src/Other.cs'         = 'public class Other { }'
            'tools/Seed.cs'                = 'public class Seed { void M() { Run("CancelOrder"); } }'
        }
        foreach ($d in @((Join-Path $IsRoot 'backend'), $IsRoot)) {   # 巢狀的先建，根目錄的 repo 才不會把它的檔收進去
            git -C $d init -q 2>$null; git -C $d add -A 2>$null
            git -C $d -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m base 2>$null
        }
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Keywords = 'cancelorder'; IndexPath = (Join-Path $IsRoot 'no-index.json'); TopN = 20 }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 'git-grep' $j.'content-scan'
            $files = @($j.candidates | ForEach-Object { $_.file })
            foreach ($want in 'backend/src/CancelService.cs', 'tools/Seed.cs') { Assert-True ($want -in $files) "$want 沒被找到：$($files -join '、')" }
            Assert-True ('backend/src/Other.cs' -notin $files) '巢狀 repo 裡沒有關鍵字的檔被排進來了'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# ---- -Usages：已經知道要改哪個方法時，用到它的每一行 ----
# 使用者指定了位置的改動，最常見的錯是「位置對了、但同一條規則還有別的路徑」，以及到 ④ 才發現要改舊測試。
# 這幾組各自守一種會讓清單變少（漏掉平行路徑）或變吵（把讀當成寫、把註解當成現役）的錯。
function Get-IsAt($list) { @($list | ForEach-Object { "$($_.file):$($_.line)" }) }
# 那一筆的 in（所在的方法）；沒有那一筆或沒附 in 都回 $null
function Get-InAt($list, [string]$at) {
    $h = @($list | Where-Object { "$($_.file):$($_.line)" -eq $at }) | Select-Object -First 1
    if ($h -and $h.PSObject.Properties['in']) { $h.in } else { $null }
}

Describe-Suite 'impact-scope -Usages / 宣告、呼叫端、測試、寫入各自分開（註解、比較、WHERE 不算）' {

    It-Should '同名的實作進 declarations、呼叫端進 callers、測試檔進 tests、寫同一個欄位的進 writes —— 含還沒 commit 的新檔' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'App/Orders/IOrderService.cs' = (@(
                'namespace App.Orders;'
                'public interface IOrderService'
                '{'
                '    void CancelOrder(int id);'
                '}') -join "`n")
            'App/Orders/OrderService.cs' = (@(
                'public class OrderService : IOrderService'
                '{'
                '    public void CancelOrder(int id)'
                '    {'
                '        var order = Load(id);'
                '        if (order.Status == OrderStatus.Shipped) return;'
                '        order.Status = OrderStatus.Cancelled;'
                '        Save(order);'
                '    }'
                '    public void CancelOrderAsync(int id) { }'
                '}') -join "`n")
            'App/Orders/LegacyOrderService.cs' = (@(
                'public class LegacyOrderService : IOrderService'
                '{'
                '    public void CancelOrder(int id) { Db.Exec("EXEC dbo.CancelOrder @id", id); }'
                '}') -join "`n")
            'App/Api/OrdersController.cs' = (@(
                'public class OrdersController'
                '{'
                '    // _svc.CancelOrder(oldId);'
                '    public IActionResult Cancel(int id) { _svc.CancelOrder(id); return Ok(); }'
                '}') -join "`r`n")
            'App/Jobs/ExpireJob.cs' = (@(
                'public class ExpireJob'
                '{'
                '    private OrderStatus Status = OrderStatus.New;'
                '    public void Run(Order o)'
                '    {'
                '        if (o.Status != OrderStatus.New) return;'
                '        o.Status = OrderStatus.Cancelled;'
                '    }'
                '}') -join "`n")
            'App.Tests/OrderServiceTests.cs' = (@(
                'public class OrderServiceTests'
                '{'
                '    public void Shipped_cannot_cancel() { var o = new Order { Status = OrderStatus.Shipped }; sut.CancelOrder(o.Id); }'
                '}') -join "`n")
            'db/usp_ExpireOrders.sql' = (@(
                'CREATE PROCEDURE dbo.usp_ExpireOrders AS'
                'BEGIN'
                '    -- UPDATE dbo.Orders SET Status = 0'
                '    UPDATE dbo.Orders'
                '       SET Status = 9'
                '     WHERE Status = 1'
                'END') -join "`r`n")
            'db/CancelOrder.sql' = (@(
                'CREATE PROCEDURE dbo.CancelOrder @id INT AS'
                'UPDATE o SET o.[Status] = 9, UpdatedAt = GETDATE() FROM dbo.Orders o WHERE o.Id = @id') -join "`n")
        }
        Push-Location $IsRoot
        try { git init -q 2>$null; git add -A 2>$null; git -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m base 2>$null } finally { Pop-Location }
        New-IsFiles @{ 'App/Jobs/NightlyJob.cs' = 'public class NightlyJob { void Run(Order order) { order.Status = OrderStatus.Cancelled; } }' }   # 上一個需求新增、還沒 commit
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Usages = 'CancelOrder'; Writes = 'Status' }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 'usages' $j.mode
            Assert-Equal 'git-grep' $j.'content-scan' 'git repo 裡沒有走 git grep'
            $decl = Get-IsAt $j.declarations
            foreach ($want in 'App/Orders/IOrderService.cs:4', 'App/Orders/OrderService.cs:3', 'App/Orders/LegacyOrderService.cs:3', 'db/CancelOrder.sql:1') {
                Assert-True ($want -in $decl) "同名的宣告沒列到 $want（平行實作就是從這裡看出來的）：$($decl -join '、')"
            }
            Assert-True (-not ($decl -match 'OrderService\.cs:10')) 'CancelOrderAsync 被當成 CancelOrder —— 沒有比對整個識別字'
            Assert-Equal 'App/Api/OrdersController.cs:4' ((Get-IsAt $j.callers) -join '、') '呼叫端不對：註解掉的那一行不該算、宣告不該算成呼叫端'
            Assert-Equal 'App.Tests/OrderServiceTests.cs:3' ((Get-IsAt $j.tests) -join '、') '測試檔裡的引用要另外列（既有測試）'
            $wantWrites = @('App/Jobs/ExpireJob.cs:7', 'App/Jobs/NightlyJob.cs:1', 'App/Orders/OrderService.cs:7', 'db/CancelOrder.sql:2', 'db/usp_ExpireOrders.sql:5')
            Assert-Equal ($wantWrites -join '、') (@(Get-IsAt $j.writes | Sort-Object) -join '、') '寫入清單不對：== 與 != 是讀、欄位初始值不是寫入、SQL 的 WHERE 是讀、註解掉的 UPDATE 不算、測試檔裡準備資料不算'
            Assert-Equal 5 $j.counts.writes
            Assert-Equal 'CancelOrder' (Get-InAt $j.writes 'App/Orders/OrderService.cs:7') 'in 要是寫入所在的方法'
            Assert-Equal 'usp_ExpireOrders' (Get-InAt $j.writes 'db/usp_ExpireOrders.sql:5') 'SP 裡的寫入，in 要是那支 SP'
            Assert-Equal 'Cancel' (Get-InAt $j.callers 'App/Api/OrdersController.cs:4') '呼叫端的 in 是呼叫它的那個方法（CRLF 的檔也一樣）'
            Assert-Equal 'Shipped_cannot_cancel' (Get-InAt $j.tests 'App.Tests/OrderServiceTests.cs:3') '測試的 in 是測試方法名 —— 「既有測試」要寫 path::名稱'
            Assert-True (-not (@($j.declarations)[0].PSObject.Properties['in'])) '宣告本身不附 in'
            Assert-True (-not $j.truncated) '沒超過上限卻標了 truncated'
            Assert-Match '找不到' $j.'not-searched' '要寫明哪些找不到 —— 清單是下限'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'impact-scope -Usages / Java：setter 算寫入、MyBatis mapper 的 SQL 也查、不是 mapper 的 XML 不看' {

    It-Should 'o.setStatus(…) 與 mapper 裡的 UPDATE … SET／INSERT 欄位算寫入；<update id="cancelOrder"> 是宣告；src/test 底下是測試' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'src/main/java/com/shop/OrderService.java' = (@(
                'public class OrderService {'
                '    @Transactional public void cancelOrder(Long id) {'
                '        Order o = repo.find(id);'
                '        o.setStatus(Status.CANCELLED);'
                '    }'
                '}') -join "`n")
            'src/main/resources/mapper/OrderMapper.xml' = (@(
                '<mapper namespace="com.shop.OrderMapper">'
                '  <!-- <update id="old">UPDATE orders SET status = 0</update> -->'
                '  <update id="cancelOrder">'
                '    UPDATE orders SET status = 9 WHERE status = 1'
                '  </update>'
                '  <insert id="create">INSERT INTO orders (id, status) VALUES (#{id}, #{status})</insert>'
                '</mapper>') -join "`n")
            'src/test/java/com/shop/OrderServiceTest.java' = 'class OrderServiceTest { void t() { svc.cancelOrder(1L); o.setStatus(Status.NEW); } }'
            'pom.xml' = '<project><description>order status cancelOrder</description></project>'
        }
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Usages = 'cancelOrder'; Writes = 'status' }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 'read-all' $j.'content-scan'
            Assert-Equal 'src/main/java/com/shop/OrderService.java:2、src/main/resources/mapper/OrderMapper.xml:3' (@(Get-IsAt $j.declarations | Sort-Object) -join '、') '宣告不對：Java 的方法前面有 @Transactional；mapper 的 statement id 就是那個方法的 SQL'
            Assert-Equal 0 @($j.callers).Count "pom.xml 不是 mapper，不該被當成呼叫端：$((Get-IsAt $j.callers) -join '、')"
            Assert-Equal 'src/test/java/com/shop/OrderServiceTest.java:1' ((Get-IsAt $j.tests) -join '、')
            $wantWrites = @('src/main/java/com/shop/OrderService.java:4', 'src/main/resources/mapper/OrderMapper.xml:4', 'src/main/resources/mapper/OrderMapper.xml:6')
            Assert-Equal ($wantWrites -join '、') (@(Get-IsAt $j.writes | Sort-Object) -join '、') 'setter、mapper 的 UPDATE … SET 與 INSERT 欄位清單要算寫入；註解掉的 <update>、WHERE、測試裡的 setter 不算'
            Assert-Equal 'cancelOrder' (Get-InAt $j.writes 'src/main/resources/mapper/OrderMapper.xml:4') 'mapper 裡的寫入，in 要是 statement 的 id（註解掉的 <update id="old"> 不算）'
            Assert-Equal 'create' (Get-InAt $j.writes 'src/main/resources/mapper/OrderMapper.xml:6')
            Assert-Equal 'cancelOrder' (Get-InAt $j.writes 'src/main/java/com/shop/OrderService.java:4') 'annotation 跟方法寫在同一行'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# 最常見的平行路徑在 repository 裡：一句寫在 C#／Java 字串裡的 UPDATE。只認 .sql 的話它正好被漏掉；
# 把字串也當程式碼看的話，字串裡的 WHERE status = 'Paid' 又會被當成賦值。in 讓讀的人不必開檔就分得出是哪一個方法。
Describe-Suite 'impact-scope -Usages / 寫在程式字串裡的 SQL 也算寫入、字串裡的 WHERE 不算；每一筆附上所在的方法' {

    It-Should 'C#：raw／一般／verbatim 字串裡的 UPDATE、EF Core 的 SetProperty 是寫入；字串裡的 WHERE、SELECT、別句 log 不是；屬性名也找蛇形欄位' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'App/Data/OrderRepository.cs' = (@(
                'public sealed class OrderRepository(Db db)'
                '{'
                '    public async Task<bool> MarkCancelledAsync(long id)'
                '    {'
                '        cmd.CommandText = """'
                '            UPDATE orders'
                '            SET status = ''Cancelled'', cancelled_at = $at'
                '            WHERE id = $id AND status = ''Paid'';'
                '            """;'
                '        var quote = ''"''; log.Debug("UPDATE skipped: status = ''x''"); return await cmd.ExecuteNonQueryAsync() == 1;'
                '    }'
                ''
                '    Task<int> ExpirePendingAsync() =>'
                '        db.ExecAsync("UPDATE orders SET status = ''Cancelled'' WHERE status = ''PendingPayment''");'
                ''
                '    [Obsolete]'
                '    private static Order Read(Reader r)'
                '    {'
                '        var sql = "SELECT status FROM orders WHERE status = ''Paid''";'
                '        return new Order { Status = Parse(r) };'
                '    }'
                ''
                '    public Task<int> CloseAsync() => db.Orders.Where(o => o.Status == OrderStatus.Paid)'
                '        .ExecuteUpdateAsync(s => s.SetProperty(o => o.Status, OrderStatus.Closed));'
                ''
                '    public Task ReopenAsync(long id) => db.ExecAsync(@"UPDATE orders SET cancelled_at = NULL WHERE id = @id", id);'
                '}') -join "`n")
            'App/Data/Audit.cs' = 'public class Audit { public void Log() { logger.Info("update started"); var n = 1; logger.Info("SET status = done"); } }'
        }
        try {
            # 帶了小寫的 status：字串沒分開看的話，字串裡每一個 status = 都會被當成賦值
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Writes = 'Status,status,CancelledAt' }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            $want = @('App/Data/OrderRepository.cs:14', 'App/Data/OrderRepository.cs:20', 'App/Data/OrderRepository.cs:24', 'App/Data/OrderRepository.cs:26', 'App/Data/OrderRepository.cs:7')
            Assert-Equal ($want -join '、') (@(Get-IsAt $j.writes | Sort-Object) -join '、') '寫入不對：字串裡的 UPDATE … SET（7 raw、14 一般、26 verbatim）、物件初始化（20）、SetProperty（24）要算；字串裡的 WHERE（8）、SELECT（19）、== 比較（23）、兩句 log 拼起來（Audit）不算'
            Assert-True ('cancelled_at' -in @($j.'sql-columns')) "SQL 要連蛇形的欄位名一起找：$(@($j.'sql-columns') -join '、')"
            Assert-Equal 'MarkCancelledAsync' (Get-InAt $j.writes 'App/Data/OrderRepository.cs:7') 'raw string 裡的寫入，in 要是它所在的方法'
            Assert-Equal 'ExpirePendingAsync' (Get-InAt $j.writes 'App/Data/OrderRepository.cs:14') '沒有修飾詞的方法（C# 預設 private）沒認出來 —— in 指到了上一個方法'
            Assert-Equal 'Read' (Get-InAt $j.writes 'App/Data/OrderRepository.cs:20') '方法上面有 attribute 那一行'
            Assert-Equal 'CloseAsync' (Get-InAt $j.writes 'App/Data/OrderRepository.cs:24')
            Assert-Equal 'ReopenAsync' (Get-InAt $j.writes 'App/Data/OrderRepository.cs:26')
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'Java 的字串串接與 @Query、JS 的樣板字串與一般字串也算；annotation 那一行算底下那個方法的' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'src/main/java/com/shop/OrderDao.java' = (@(
                'public class OrderDao {'
                '    public int expire() {'
                '        String sql = "UPDATE orders " +'
                '                     "SET status = ''CANCELLED'' " +'
                '                     "WHERE status = ''PENDING''";'
                '        return jdbc.update(sql);'
                '    }'
                ''
                '    @Modifying'
                '    @Query("update Order o set o.status = :s where o.id = :id")'
                '    int cancel(@Param("s") String s, @Param("id") long id);'
                '}') -join "`n")
            'web/package.json' = '{ "name": "web" }'
            'web/src/orders.js' = (@(
                'export async function expireOrders(db) {'
                '  await db.query(`UPDATE orders SET status = ''cancelled'' WHERE status = ''pending''`);'
                '}'
                'export const reopen = async (db, id) => {'
                '  await db.query(''UPDATE orders SET status = $1 WHERE id = $2'', [''open'', id]);'
                '};') -join "`n")
        }
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Writes = 'status' }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            $want = @('src/main/java/com/shop/OrderDao.java:10', 'src/main/java/com/shop/OrderDao.java:4', 'web/src/orders.js:2', 'web/src/orders.js:5')
            Assert-Equal ($want -join '、') (@(Get-IsAt $j.writes | Sort-Object) -join '、') 'Java 跨行串接的 UPDATE（4）與 JPQL（10）、JS 的樣板字串（2）與一般字串（5）要算；Java 的 WHERE 那一行（5）不算'
            Assert-Equal 'expire' (Get-InAt $j.writes 'src/main/java/com/shop/OrderDao.java:4')
            Assert-Equal 'cancel' (Get-InAt $j.writes 'src/main/java/com/shop/OrderDao.java:10') '@Query 是底下那個方法的 SQL —— in 指到了上一個方法'
            Assert-Equal 'expireOrders' (Get-InAt $j.writes 'web/src/orders.js:2')
            Assert-Equal 'reopen' (Get-InAt $j.writes 'web/src/orders.js:5') 'const x = async (…) => 要認得'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It-Should 'in：C# 屬性 setter 裡的寫入算那個屬性的；JS 測試的 in 是 it／test 的名字（function () { 的寫法也一樣）' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-IsFiles @{
            'App/Domain/Order.cs' = (@(
                'public class Order'
                '{'
                '    public void Ship() { ShippedAt = Now(); }'
                '    public OrderStatus Status'
                '    {'
                '        get => _status;'
                '        set { _status = value; StatusChangedAt = Now(); }'
                '    }'
                '}') -join "`r`n")
            'web/package.json' = '{ "name": "web" }'
            'web/src/orders.test.js' = (@(
                'describe(''orders'', () => {'
                '  it(''cancels a paid order'', async () => {'
                '    await cancelOrder(1);'
                '  });'
                '  test(''rejects shipped orders'', function () {'
                '    expect(() => cancelOrder(2)).toThrow();'
                '  });'
                '});') -join "`n")
        }
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Usages = 'cancelOrder'; Writes = 'StatusChangedAt' }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 'App/Domain/Order.cs:7' ((Get-IsAt $j.writes) -join '、')
            Assert-Equal 'Status' (Get-InAt $j.writes 'App/Domain/Order.cs:7') '屬性 setter 裡的寫入指到了上一個方法 —— 屬性也要算一個宣告（CRLF 的檔也一樣）'
            Assert-Equal 'web/src/orders.test.js:3、web/src/orders.test.js:6' (@(Get-IsAt $j.tests | Sort-Object) -join '、')
            Assert-Equal 'cancels a paid order' (Get-InAt $j.tests 'web/src/orders.test.js:3') 'JS 測試的 in 要是 it(…) 的名字 —— 「既有測試」要寫 path::名稱'
            Assert-Equal 'rejects shipped orders' (Get-InAt $j.tests 'web/src/orders.test.js:6') 'test(''…'', function () { 被當成一個叫 test 的方法'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe-Suite 'impact-scope -Usages / 上限、只查寫入、參數寫錯' {

    It-Should '超過 -Limit 標 truncated，counts 照實數；只帶 -Writes 也能跑；帶類別前綴、跟 -Keywords 混用 → exit 1' {
        Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue
        $files = @{ 'App/Svc.cs' = 'public class Svc { public void Run(Order o) { o.Status = 1; } }' }
        foreach ($n in 1..25) { $files["App/C$n.cs"] = "public class C$n { void M() { _svc.CancelOrder($n); } }" }
        New-IsFiles $files
        try {
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Usages = 'CancelOrder' }
            Assert-Equal 0 $r.exit "stderr: $($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 25 $j.counts.callers 'counts 要是實際的數目，不是截斷後的'
            Assert-Equal 20 @($j.callers).Count '預設每份最多 20 筆'
            Assert-True ([bool]$j.truncated) '超過上限沒標 truncated —— 讀者不會知道還有沒列出來的'

            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Usages = 'CancelOrder'; Limit = 30 }
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 25 @($j.callers).Count
            Assert-True (-not $j.truncated) '沒超過上限卻標了 truncated'

            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Writes = 'Status' }
            Assert-Equal 0 $r.exit "只帶 -Writes：$($r.stderr)"
            $j = $r.stdout | ConvertFrom-Json
            Assert-Equal 'App/Svc.cs:1' ((Get-IsAt $j.writes) -join '、')
            Assert-Equal 0 @($j.declarations).Count

            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Usages = 'Order.Status' }
            Assert-Equal 1 $r.exit '帶了類別前綴卻照跑 —— 會默默什麼都找不到'
            Assert-Match '不是一個識別字' $r.stderr
            $r = Invoke-Script $IsScript -Params @{ Root = $IsRoot; Usages = 'CancelOrder'; Keywords = '取消' }
            Assert-Equal 1 $r.exit '-Keywords 與 -Usages 混用卻照跑'
        } finally { Remove-Item $IsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
