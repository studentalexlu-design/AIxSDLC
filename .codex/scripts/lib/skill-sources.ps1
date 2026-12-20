# skill-sources.ps1
# 團隊共用的 skill：skill 來源（5.6.0）。設計、取捨與不做的事見 docs/skill-sources-plan.md。
#
# 專案在 sdlc.config.json 的 skills.sources 列出來源（寫法同 update.source）。每個來源是一個 skill 包的發佈頁：
# release 附一個 zip，裡面是 skill-pack.json、manifest.json（每個檔一個 sha256）與 skills/<名稱>/…（由 skills pack 產生）。
# 裝到 .agents/skills/<名稱>/；裝了 Claude Code 那半的專案，同一份也寫到 .claude/skills/<名稱>/（agent-lint 檢查 16 要兩邊一致）。
#
# **每個來源一份自己的基準線**（bdd-docs/.sdlc/skill-sources/<來源>.json：版本與它擁有的每一個檔）。一個檔歸誰只看這份：
# 工作流的 update 只看 installed-manifest.json，skills update 只看這裡。兩個擁有者共用一份清單，就是 5.5.0 那個
# 「使用者的 skill 被記成工具檔、下一次升級被刪」的形狀。
#
# 由 sdlc.ps1 dot-source：用到它的 Say、Warn、Read-JsonFile、Write-JsonFile、Get-Sha256File、Compare-Semver、Get-ContractVersion、
# Get-ReleaseRepo、Get-LatestRelease、Save-ReleaseAsset、Confirm-Step、Test-UpdateDue、Test-ClaudeInstalled、ConvertTo-Rel，
# 與參數 $Target、$Source、$ConfigFile、$CacheDir、$OutDir、$IfDue、$Preview、$Only、$Assignments。

$SkillStateDir    = 'bdd-docs/.sdlc/skill-sources'
$SkillBackupDir   = 'bdd-docs/.sdlc/backup-skills'
$SkillPackFile    = 'skill-pack.json'
$SkillManifestRel = 'manifest.json'
# 來源名稱與 skill 名稱都會變成路徑的一段：只准小寫英數與 -，擋掉 ..、斜線、磁碟代號這一類。
$SkillNamePattern = '^[a-z0-9][a-z0-9-]{0,63}$'
$AgentsSkillsDir  = '.agents/skills'

# ---- 設定與狀態 ----

# skills.sources → 每一筆一個物件（name、source、error）。error 不是 $null 的那一筆不連網、不動檔，只回報。
function Get-SkillSources($cfg) {
    $list = @()
    if ($cfg -and $cfg.PSObject.Properties['skills'] -and $cfg.skills -and $cfg.skills.PSObject.Properties['sources']) { $list = @($cfg.skills.sources) }
    $seen = @{}
    foreach ($s in $list) {
        $n = if ($s -and $s.PSObject.Properties['name']) { [string]$s.name } else { '' }
        $src = if ($s -and $s.PSObject.Properties['source']) { [string]$s.source } else { '' }
        $err = $null
        if ($n -cnotmatch $SkillNamePattern) { $err = 'bad-name' }
        elseif ($seen.ContainsKey($n)) { $err = 'duplicate-name' }
        elseif (-not (Get-ReleaseRepo $src)) { $err = 'unsupported-source' }
        if ($n) { $seen[$n] = $true }
        [pscustomobject]@{ name = $n; source = $src; error = $err }
    }
}

function Get-SkillStatePath([string]$name) { return Join-Path $Target "$SkillStateDir/$name.json" }
function Get-SkillCheckPath([string]$name) { return Join-Path $Target "$SkillStateDir/$name.check.json" }

# 專案裡已經裝了的每一個來源（不管設定檔裡還有沒有它）：名稱 → 狀態。
function Get-SkillStates {
    $out = [ordered]@{}
    $dir = Join-Path $Target $SkillStateDir
    if (-not (Test-Path -LiteralPath $dir)) { return $out }
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.json' -File | Where-Object { $_.Name -notlike '*.check.json' } | Sort-Object Name)) {
        $s = Read-JsonFile $f.FullName
        if ($s -and $s.PSObject.Properties['files']) { $out[$f.BaseName] = $s }
    }
    return $out
}

function Get-StateFiles($state) {
    $h = [ordered]@{}
    if ($state -and $state.files) { foreach ($p in $state.files.PSObject.Properties) { $h[$p.Name] = [string]$p.Value } }
    return $h
}

# ---- skill 包：驗證 ----

# SKILL.md 的 frontmatter 裡的一個欄位（name、description）。只認最常見的「key: value」一行寫法。
function Get-SkillFrontmatter([string]$text, [string]$key) {
    $t = $text.TrimStart([char]0xFEFF) -replace "`r`n", "`n"
    $m = [regex]::Match($t, '(?s)\A---\n(.*?)\n---')
    if (-not $m.Success) { return $null }
    $k = [regex]::Match($m.Groups[1].Value, "(?m)^$([regex]::Escape($key))\s*:\s*(.+?)\s*$")
    if (-not $k.Success) { return $null }
    return $k.Groups[1].Value.Trim('"', "'", ' ')
}

# 一個 skill 包的目錄（解開的 zip，或維護者的 repo）→ 驗過的內容。-Packed：要有 manifest.json 而且每個檔的 sha256 對得上；
# 沒加：是維護者的 repo（skills pack 才要產生 manifest）。驗不過回 ok = $false 與第一個原因 —— 整包拒收，一個檔都不寫。
function Test-SkillPack([string]$dir, [switch]$Packed) {
    $bad = { param($reason, $detail) [pscustomobject]@{ ok = $false; reason = $reason; detail = $detail; name = $null; version = $null; minWorkflow = $null; skills = [ordered]@{} } }
    $meta = Read-JsonFile (Join-Path $dir $SkillPackFile)
    if (-not $meta) { return & $bad 'no-pack-file' "沒有 $SkillPackFile（或解析不了）" }
    $name = [string]$meta.name; $version = [string]$meta.version
    if ($name -cnotmatch $SkillNamePattern) { return & $bad 'bad-pack-name' "$SkillPackFile 的 name 不合法（$name）—— 只能是小寫英數與 -" }
    if ($version -notmatch '^\d+\.\d+\.\d+$') { return & $bad 'bad-version' "$SkillPackFile 的 version 不是 x.y.z（$version）" }
    $minWf = if ($meta.PSObject.Properties['min-workflow-version']) { [string]$meta.'min-workflow-version' } else { '' }
    if ($minWf -and $minWf -notmatch '^\d+\.\d+\.\d+$') { return & $bad 'bad-version' "$SkillPackFile 的 min-workflow-version 不是 x.y.z（$minWf）" }

    $skillsRoot = Join-Path $dir 'skills'
    if (-not (Test-Path -LiteralPath $skillsRoot -PathType Container)) { return & $bad 'no-skills' '沒有 skills/ 資料夾' }
    if (@(Get-ChildItem -LiteralPath $skillsRoot -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue).Count) {
        return & $bad 'symlink' 'skills/ 底下有符號連結 —— 不收（解開後可能指到專案外面）'
    }
    $onDisk = @(Get-ChildItem -LiteralPath $skillsRoot -Recurse -File -Force | ForEach-Object {
        'skills/' + ([IO.Path]::GetRelativePath($skillsRoot, $_.FullName) -replace '\\', '/')
    } | Sort-Object)

    $listed = $onDisk
    if ($Packed) {
        $m = Read-JsonFile (Join-Path $dir $SkillManifestRel)
        if (-not $m -or -not $m.files) { return & $bad 'no-manifest' "沒有 $SkillManifestRel —— 不是 skills pack 打出來的包，說不出有沒有被動過" }
        $listed = @($m.files.PSObject.Properties.Name | Sort-Object)
        foreach ($rel in $listed) {
            if ($rel -notmatch '^skills/' -or $rel -match '\\|:|(^|/)\.{1,2}(/|$)|//') { return & $bad 'bad-path' "manifest 裡有不合法的路徑：$rel" }
            $f = Join-Path $dir $rel
            if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return & $bad 'sha-mismatch' "manifest 列了、包裡沒有：$rel" }
            if ((Get-Sha256File $f) -ne [string]$m.files.$rel) { return & $bad 'sha-mismatch' "sha256 對不上：$rel" }
        }
        $extra = @($onDisk | Where-Object { $_ -notin $listed })
        if ($extra.Count) { return & $bad 'unlisted-file' "包裡有 manifest 沒列的檔：$($extra[0])" }
    }

    $skills = [ordered]@{}
    foreach ($rel in $listed) {
        $parts = $rel -split '/'
        if ($parts.Count -lt 3) { return & $bad 'bad-path' "skills/ 底下要先有一層 skill 資料夾：$rel" }
        $n = $parts[1]
        if ($n -cnotmatch $SkillNamePattern) { return & $bad 'bad-skill-name' "skill 資料夾名稱不合法（$n）—— 只能是小寫英數與 -" }
        if (-not $skills.Contains($n)) { $skills[$n] = [Collections.Generic.List[string]]::new() }
        $skills[$n].Add($rel)
    }
    if ($skills.Count -eq 0) { return & $bad 'no-skills' 'skills/ 底下沒有任何 skill' }
    foreach ($n in $skills.Keys) {
        $md = "skills/$n/SKILL.md"
        if ($md -cnotin $skills[$n]) { return & $bad 'no-skill-md' "skill $n 沒有 SKILL.md" }
        $text = [IO.File]::ReadAllText((Join-Path $dir $md))
        $fmName = Get-SkillFrontmatter $text 'name'
        if ($fmName -cne $n) { return & $bad 'skill-name-mismatch' "skills/$n/SKILL.md 的 frontmatter name 是「$fmName」，要跟資料夾名稱 $n 一樣" }
        if (-not (Get-SkillFrontmatter $text 'description')) { return & $bad 'no-description' "skills/$n/SKILL.md 的 frontmatter 沒有 description —— Codex 與 Claude Code 靠它決定什麼時候用這個 skill" }
    }
    return [pscustomobject]@{ ok = $true; reason = 'verified'; detail = $null; name = $name; version = $version; minWorkflow = $minWf; skills = $skills }
}

# ---- skill 包：下載 ----

# 下載回來的包放哪：<快取>/skill-packs/<來源網址的雜湊>/<版本>。同一個來源、同一版只下載一次，驗過才搬進最終位置。
function Get-SkillCacheRoot([string]$source) {
    $base = if ($CacheDir) { $CacheDir } else { Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'codex-sdlc' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $key = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($source.Trim().ToLowerInvariant())) | Select-Object -First 6 | ForEach-Object { $_.ToString('x2') }) }
    finally { $sha.Dispose() }
    return Join-Path $base "skill-packs/$key"
}

# 發佈頁上的最新版 → { version, asset, repo, url }。連不到就丟例外（呼叫端決定怎麼講）；沒有 zip 附件回 asset = $null。
function Get-SkillLatest([string]$source) {
    $repo = Get-ReleaseRepo $source
    $rel = Get-LatestRelease $repo
    if (-not $rel) { throw 'no release' }
    $version = ([string]$rel.tag) -replace '^v', ''
    $zips = @($rel.assets | Where-Object { $_.name -like '*.zip' })
    $asset = @($zips | Where-Object { $_.name -like "*-$version.zip" })[0]
    if (-not $asset) { $asset = $zips[0] }
    return [pscustomobject]@{ version = $version; asset = $asset; repo = $repo; url = [string]$rel.url }
}

# 拿到某個來源最新版、驗過的包 → { ok, path, check, latest, reason, detail }。快取裡已經有、而且驗得過，就不下載。
function Get-SkillPackFromSource([string]$source) {
    $r = [pscustomobject]@{ ok = $false; path = $null; check = $null; latest = $null; reason = $null; detail = $null }
    try { $l = Get-SkillLatest $source } catch { $r.reason = 'unreachable'; $r.detail = $_.Exception.Message; return $r }
    $r.latest = $l.version
    if (-not $l.asset) { $r.reason = 'no-asset'; $r.detail = "發佈頁的 $($l.version) 沒有附 zip"; return $r }
    $cacheRoot = Get-SkillCacheRoot $source
    $dest = Join-Path $cacheRoot $l.version
    if (Test-Path -LiteralPath $dest) {
        $hit = Test-SkillPack $dest -Packed
        if ($hit.ok -and $hit.version -eq $l.version) { $r.ok = $true; $r.path = (Resolve-Path -LiteralPath $dest).Path; $r.check = $hit; return $r }
    }
    if (-not (Test-Path -LiteralPath $cacheRoot)) { New-Item -ItemType Directory -Path $cacheRoot -Force | Out-Null }
    $tmpZip = Join-Path ([IO.Path]::GetTempPath()) ('sdlc-skills-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.zip')
    $tmpDir = Join-Path $cacheRoot ('.tmp-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    try {
        try { Save-ReleaseAsset $l.repo $l.asset $tmpZip } catch { $r.reason = 'download-failed'; $r.detail = $_.Exception.Message; return $r }
        try { Expand-Archive -Path $tmpZip -DestinationPath $tmpDir -Force } catch { $r.reason = 'expand-failed'; $r.detail = $_.Exception.Message; return $r }
        $chk = Test-SkillPack $tmpDir -Packed
        if (-not $chk.ok) { $r.reason = $chk.reason; $r.detail = $chk.detail; return $r }
        if ($chk.version -ne $l.version) { $r.reason = 'version-mismatch'; $r.detail = "發佈頁的 tag 是 $($l.version)，包裡的 $SkillPackFile 寫 $($chk.version)"; return $r }
        if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
        Move-Item -LiteralPath $tmpDir -Destination $dest
        $r.ok = $true; $r.path = (Resolve-Path -LiteralPath $dest).Path; $r.check = $chk
        return $r
    } finally {
        Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# ---- skills check ----

function Invoke-SkillsCheck {
    $cfg = Read-JsonFile (Join-Path $Target $ConfigFile)
    $wf = Get-ContractVersion $Target
    $script:Data.sources = @()
    if (-not $cfg -or -not $wf) { Warn '這個專案還沒安裝這套工作流。'; $script:Data.status = 'not-installed'; return 2 }
    $sources = @(Get-SkillSources $cfg)
    if ($sources.Count -eq 0) { $script:Data.status = 'no-sources'; Say '沒有設 skill 來源（sdlc.config.json 的 skills.sources）。'; return 0 }
    $never = [bool]($cfg.update -and $cfg.update.check -eq 'never')
    $script:Data.status = if ($never) { 'disabled' } else { 'checked' }
    if ($never) { Say '設定為不檢查更新（update.check = never）—— skill 來源也不連網。' }
    $states = Get-SkillStates
    foreach ($s in $sources) {
        $installed = if ($states.Contains($s.name)) { [string]$states[$s.name].version } else { '' }
        $e = [ordered]@{ name = $s.name; source = $s.source; installed = $(if ($installed) { $installed } else { $null }); latest = $null; newer = $false; status = $null }
        $script:Data.sources += $e
        if ($s.error) { $e.status = $s.error; Warn "skill 來源 $(if ($s.name) { $s.name } else { '（沒有名稱）' })：$(Get-SkillSourceErrorText $s)"; continue }
        $cachePath = Get-SkillCheckPath $s.name
        $cache = Read-JsonFile $cachePath
        if ($never -or ($IfDue -and -not (Test-UpdateDue $cache $installed))) {
            $e.status = if ($never) { 'disabled' } else { 'not-due' }
            if ($cache -and [string]$cache.installed -eq $installed) { $e.latest = if ($cache.latest) { [string]$cache.latest } else { $null }; $e.newer = [bool]$cache.newer }
            continue
        }
        try {
            $l = Get-SkillLatest $s.source
            $newer = [bool](-not $installed -or (Compare-Semver $l.version $installed) -gt 0)
            Write-JsonFile $cachePath ([ordered]@{ 'checked-at' = (Get-Date).ToString('o'); installed = $installed; latest = $l.version; newer = $newer; url = $l.url })
            $e.latest = $l.version; $e.newer = $newer
            $e.status = if ($newer) { 'newer' } else { 'up-to-date' }
            if ($newer) { Say "skill 來源 $($s.name)：有新版 $($l.version)$(if ($installed) { "（已裝 $installed）" } else { '（還沒裝）' })—— pwsh .codex/scripts/sdlc.ps1 skills update" }
            else { Say "skill 來源 $($s.name)：已是最新（$installed）。" }
        } catch {
            # 跟 check-update 一樣：離線、私有 repo 沒設 token、還沒發過版一律靜默，只記「試過了」讓 -IfDue 一小時內不重試。
            $keep = [ordered]@{ installed = $installed; latest = ''; newer = $false }
            if ($cache -and [string]$cache.installed -eq $installed) { $keep.latest = [string]$cache.latest; $keep.newer = [bool]$cache.newer; if ($cache.'checked-at') { $keep['checked-at'] = ConvertTo-IsoText $cache.'checked-at' } }
            $keep['attempted-at'] = (Get-Date).ToString('o')
            Write-JsonFile $cachePath $keep
            $e.status = 'unreachable'
            Say "skill 來源 $($s.name)：連不到發佈頁（離線、來源不可達，或私有 repo 沒有設 token）。"
        }
    }
    return 0
}

function Get-SkillSourceErrorText($s) {
    switch ($s.error) {
        'bad-name'           { "名稱不合法（$($s.name)）—— 只能是小寫英數與 -，它會變成檔名。" }
        'duplicate-name'     { "名稱重複（$($s.name)）—— 每個來源要有自己的名稱，它的基準線以名稱存。" }
        'unsupported-source' { "來源網址認不得（$($s.source)）—— $ReleaseSourceHint。" }
        default              { [string]$s.error }
    }
}

# ---- skills update ----

function Invoke-SkillsUpdate {
    $cfg = Read-JsonFile (Join-Path $Target $ConfigFile)
    $wf = Get-ContractVersion $Target
    $script:Data.sources = @()
    $script:Data.backup = $null
    if (-not $cfg -or -not $wf) { Warn '這個專案還沒安裝這套工作流。'; $script:Data.result = 'not-installed'; return 2 }

    $sources = @(Get-SkillSources $cfg)
    $states = Get-SkillStates
    # -Only：只動這幾個來源（逗號分隔也可以）。名字打錯要講 —— 不然「沒有要動的檔」聽起來像已是最新。
    $only = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $unknown = @($only | Where-Object { -not @($sources | Where-Object name -eq $_).Count -and -not $states.Contains($_) })
    if ($unknown.Count) {
        Warn "沒有叫 $($unknown -join '、') 的 skill 來源（sdlc.config.json 的 skills.sources）。"; $script:Data.result = 'unknown-source'; return 2
    }
    $claude = Test-ClaudeInstalled $Target

    # 誰擁有哪個檔：工作流（installed-manifest.json）與每一個已裝的來源。
    $wfBase = Read-JsonFile (Join-Path $Target $BaselineRel)
    $wfFiles = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $builtin = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($wfBase -and $wfBase.files) {
        foreach ($p in $wfBase.files.PSObject.Properties) {
            [void]$wfFiles.Add($p.Name)
            if ($p.Name -match '^\.agents/skills/([^/]+)/') { [void]$builtin.Add($Matches[1]) }
        }
    }
    $owner = @{}
    foreach ($sn in $states.Keys) { foreach ($rel in (Get-StateFiles $states[$sn]).Keys) { $owner[$rel.ToLowerInvariant()] = $sn } }

    $plans = [Collections.Generic.List[object]]::new()
    $claimed = @{}
    # 已經裝在專案裡的 skill 先算它原來的來源的：先裝的優先，設定檔裡的順序只決定「兩個來源同時新裝同一個名稱」誰拿到。
    foreach ($sn in $states.Keys) {
        foreach ($rel in (Get-StateFiles $states[$sn]).Keys) { if ($rel -match '^\.agents/skills/([^/]+)/') { if (-not $claimed.ContainsKey($Matches[1])) { $claimed[$Matches[1]] = $sn } } }
    }

    foreach ($s in $sources) {
        $state = if ($states.Contains($s.name)) { $states[$s.name] } else { $null }
        $e = [ordered]@{
            name = $s.name; source = $s.source; from = $(if ($state) { [string]$state.version } else { $null }); to = $null
            status = $null; reason = $null; pack = $null
            added = @(); updated = @(); modified = @(); removed = @(); conflicts = @()
        }
        $plan = [pscustomobject]@{ entry = $e; files = [ordered]@{}; state = $state; selected = (-not $only.Count -or $s.name -in $only) }
        $plans.Add($plan)
        if (-not $plan.selected) { $e.status = 'skipped'; continue }
        if ($s.error) { $e.status = 'invalid'; $e.reason = $s.error; Warn "skill 來源 $(if ($s.name) { $s.name } else { '（沒有名稱）' })：$(Get-SkillSourceErrorText $s)"; continue }

        $got = Get-SkillPackFromSource $s.source
        $e.to = $got.latest
        if (-not $got.ok) {
            $e.status = if ($got.reason -in 'unreachable', 'download-failed', 'no-asset') { 'unreachable' } else { 'invalid-pack' }
            $e.reason = $got.reason
            if ($e.status -eq 'unreachable') { Warn "skill 來源 $($s.name)：拿不到最新版（$($got.detail)）—— 這個來源這次不動。" }
            else { Warn "skill 來源 $($s.name)：$($got.latest) 這一包驗不過（$($got.detail)）—— 整包不收，這個來源這次不動。" }
            continue
        }
        $pack = $got.check
        $e.pack = $got.path
        if ($pack.minWorkflow -and (Compare-Semver $pack.minWorkflow $wf.contract) -gt 0) {
            $e.status = 'needs-newer-workflow'; $e.reason = $pack.minWorkflow
            Warn "skill 來源 $($s.name)：$($pack.version) 要工作流 $($pack.minWorkflow) 以上，這個專案是 $($wf.contract) —— 先升級工作流，這個來源這次不動。"
            continue
        }

        $oldFiles = Get-StateFiles $state
        foreach ($n in $pack.skills.Keys) {
            $dirs = @("$AgentsSkillsDir/$n/") + $(if ($claude) { @("$ClaudeSkillsDir/$n/") } else { @() })
            $conflict = $null
            if ($builtin.Contains($n)) { $conflict = [ordered]@{ skill = $n; reason = 'builtin'; with = $null } }
            elseif ($claimed.ContainsKey($n) -and $claimed[$n] -ne $s.name) { $conflict = [ordered]@{ skill = $n; reason = 'other-source'; with = $claimed[$n] } }
            else {
                foreach ($d in $dirs) {
                    $full = Join-Path $Target $d
                    if (-not (Test-Path -LiteralPath $full)) { continue }
                    foreach ($f in @(Get-ChildItem -LiteralPath $full -Recurse -File -Force)) {
                        $rel = ConvertTo-Rel $Target $f.FullName
                        if ($owner[$rel.ToLowerInvariant()] -ne $s.name) { $conflict = [ordered]@{ skill = $n; reason = 'unmanaged'; with = $rel }; break }
                    }
                    if ($conflict) { break }
                }
            }
            if ($conflict) { $e.conflicts += $conflict; continue }
            $claimed[$n] = $s.name
            foreach ($rel in $pack.skills[$n]) {
                $rest = $rel.Substring('skills/'.Length)
                foreach ($d in @($AgentsSkillsDir) + $(if ($claude) { @($ClaudeSkillsDir) } else { @() })) {
                    $plan.files["$d/$rest"] = Join-Path $got.path $rel
                }
            }
        }
        foreach ($rel in $plan.files.Keys) {
            $t = Join-Path $Target $rel
            if (-not (Test-Path -LiteralPath $t)) { $e.added += $rel; continue }
            $cur = Get-Sha256File $t
            if ($cur -eq (Get-Sha256File $plan.files[$rel])) { continue }
            if ($oldFiles.Contains($rel) -and $oldFiles[$rel] -eq $cur) { $e.updated += $rel } else { $e.modified += $rel }
        }
        foreach ($rel in $oldFiles.Keys) {
            # 工作流的基準線也有它 = 新版工作流加了同名的內建 skill，檔已經歸工作流了：只從這個來源的基準線拿掉，不刪。
            if (-not $plan.files.Contains($rel) -and -not $wfFiles.Contains($rel) -and (Test-Path -LiteralPath (Join-Path $Target $rel))) { $e.removed += $rel }
        }
        # 檔都沒變，基準線也可能要改：內建 skill 接手了某幾個檔（要從這裡拿掉），或第一次裝、檔剛好已經一樣（要記下來）。
        $stateChanged = @($oldFiles.Keys | Where-Object { -not $plan.files.Contains($_) }).Count -or @($plan.files.Keys | Where-Object { -not $oldFiles.Contains($_) }).Count
        $e.status = if (($e.added.Count + $e.updated.Count + $e.modified.Count + $e.removed.Count) -eq 0 -and $e.from -eq $e.to -and -not $stateChanged) { 'up-to-date' } else { 'changes' }
    }

    # 設定檔裡拿掉的來源：它裝的檔備份後刪除、基準線拿掉。設定檔是唯一的真相 —— 不然「拿掉來源」之後檔還在，沒有人管、也不會更新。
    foreach ($sn in $states.Keys) {
        if (@($sources | Where-Object name -eq $sn).Count) { continue }
        if ($only.Count -and $sn -notin $only) { continue }
        $state = $states[$sn]
        $e = [ordered]@{
            name = $sn; source = [string]$state.source; from = [string]$state.version; to = $null
            status = 'removed-from-config'; reason = $null; pack = $null
            added = @(); updated = @(); modified = @(); removed = @(); conflicts = @()
        }
        foreach ($rel in (Get-StateFiles $state).Keys) {
            if (-not $wfFiles.Contains($rel) -and (Test-Path -LiteralPath (Join-Path $Target $rel))) { $e.removed += $rel }
        }
        $plans.Add([pscustomobject]@{ entry = $e; files = [ordered]@{}; state = $state; selected = $true })
    }

    $script:Data.sources = @($plans | ForEach-Object { $_.entry })
    Write-SkillPlan $plans

    $work = @($plans | Where-Object { $_.entry.status -in 'changes', 'removed-from-config' })
    if ($work.Count -eq 0) {
        $script:Data.result = 'up-to-date'
        Say '團隊 skill 沒有要動的檔。'
        return 0
    }
    if ($Preview) { $script:Data.result = 'preview'; Say '（-Preview：只列出計畫，一個檔都沒動。）'; return 0 }
    if (-not (Confirm-Step '要更新團隊 skill 嗎？')) { $script:Data.result = 'cancelled'; Say '已取消，一個檔都沒動。'; return 2 }

    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
    foreach ($p in $work) {
        $e = $p.entry
        $backup = Join-Path $Target "$SkillBackupDir/$($e.name)-$(if ($e.from) { $e.from } else { 'none' })-$stamp"
        foreach ($rel in @($e.modified + $e.removed)) {
            $src = Join-Path $Target $rel
            if (-not (Test-Path -LiteralPath $src)) { continue }
            $dst = Join-Path $backup $rel
            [void][IO.Directory]::CreateDirectory((Split-Path $dst -Parent))
            Copy-Item -LiteralPath $src -Destination $dst -Force
            $script:Data.backup = $SkillBackupDir
        }
        foreach ($rel in @($e.added + $e.updated + $e.modified)) {
            $t = Join-Path $Target $rel
            [void][IO.Directory]::CreateDirectory((Split-Path $t -Parent))
            Copy-Item -LiteralPath $p.files[$rel] -Destination $t -Force
        }
        foreach ($rel in $e.removed) { Remove-Item -LiteralPath (Join-Path $Target $rel) -Force -ErrorAction SilentlyContinue }
        Remove-EmptySkillDirs @($e.removed)

        if ($e.status -eq 'removed-from-config') {
            Remove-Item -LiteralPath (Get-SkillStatePath $e.name) -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath (Get-SkillCheckPath $e.name) -Force -ErrorAction SilentlyContinue
            continue
        }
        # 這份要 commit，而且每個人都可以按更新：同一個版本在誰的機器上寫出來都要一模一樣（不放時間、檔名排序），
        # 兩個人各自更新、各自 commit 才不會在這裡衝突。
        [string[]]$keys = @($p.files.Keys)
        [Array]::Sort($keys, [StringComparer]::Ordinal)
        $files = [ordered]@{}
        foreach ($rel in $keys) { $files[$rel] = Get-Sha256File (Join-Path $Target $rel) }
        Write-JsonFile (Get-SkillStatePath $e.name) ([ordered]@{
            name = $e.name; source = $e.source; version = $e.to; files = $files
        })
        # 檢查的快取跟著換：不然側欄還會說「有新版」，直到下一次連網檢查。
        Write-JsonFile (Get-SkillCheckPath $e.name) ([ordered]@{ 'checked-at' = (Get-Date).ToString('o'); installed = $e.to; latest = $e.to; newer = $false; url = '' })
    }
    $script:Data.result = 'applied'
    Say '團隊 skill 已更新。新的 skill 要在新開的對話才會被讀到。'
    return 0
}

# 刪了檔之後，空掉的 skill 資料夾一起拿掉（留著空資料夾，Codex 會當成一個沒有 SKILL.md 的 skill）。
function Remove-EmptySkillDirs([string[]]$removed) {
    $dirs = @($removed | ForEach-Object { if ($_ -match '^(\.agents/skills|\.claude/skills)/([^/]+)/') { "$($Matches[1])/$($Matches[2])" } } | Sort-Object -Unique)
    foreach ($d in $dirs) {
        $full = Join-Path $Target $d
        if (-not (Test-Path -LiteralPath $full)) { continue }
        foreach ($sub in @(Get-ChildItem -LiteralPath $full -Recurse -Directory -Force | Sort-Object { $_.FullName.Length } -Descending)) {
            if (-not @(Get-ChildItem -LiteralPath $sub.FullName -Force).Count) { Remove-Item -LiteralPath $sub.FullName -Force }
        }
        if (-not @(Get-ChildItem -LiteralPath $full -Force).Count) { Remove-Item -LiteralPath $full -Force }
    }
}

function Write-SkillPlan($plans) {
    foreach ($p in $plans) {
        $e = $p.entry
        if ($e.status -eq 'skipped') { continue }
        Say ''
        switch ($e.status) {
            'removed-from-config' { Say "skill 來源 $($e.name)：設定檔裡已經沒有它 —— 它裝的 $($e.removed.Count) 個檔會備份後刪除。" }
            'up-to-date'          { Say "skill 來源 $($e.name)：已是最新（$($e.to)）。" }
            'changes'             { Say "skill 來源 $($e.name)：$(if ($e.from) { $e.from } else { '（還沒裝）' }) → $($e.to)" }
            default               { Say "skill 來源 $($e.name)：這次不動（$($e.status)$(if ($e.reason) { "：$($e.reason)" })）。" }
        }
        if ($e.added.Count)    { Say "   新增：$($e.added.Count) 個檔" }
        if ($e.updated.Count)  { Say "   更新（你沒動過）：$($e.updated.Count) 個檔" }
        if ($e.modified.Count) { Say "   ** 你改過的（先備份再覆蓋）**："; foreach ($m in $e.modified) { Say "      $m" } }
        if ($e.status -ne 'removed-from-config' -and $e.removed.Count) { Say "   ** 來源拿掉的（備份後刪除）**："; foreach ($m in $e.removed) { Say "      $m" } }
        foreach ($c in $e.conflicts) {
            $why = switch ($c.reason) {
                'builtin'      { '跟工作流內建的 skill 同名（內建優先）' }
                'other-source' { "跟 skill 來源 $($c.with) 的同名（先裝的優先）" }
                default        { "專案裡已經有同名的資料夾，而且不是這個來源裝的（$($c.with)）" }
            }
            Warn "skill 來源 $($e.name)：$($c.skill) 不裝 —— $why。請那邊改名，或把專案裡的搬走。"
        }
    }
}

# ---- skills pack ----

# 給維護 skill 包的人：-Source <skill repo> → <OutDir>/<name>-<version>.zip（含 manifest.json）。只產生、不上傳。
function Invoke-SkillsPack {
    $root = (Resolve-Path -LiteralPath $Source).Path
    $chk = Test-SkillPack $root
    if (-not $chk.ok) { Warn "不打包：$($chk.detail)"; $script:Data.error = $chk.reason; return 2 }
    # 跟這套工作流內建的 skill 同名的，裝的時候一定被擋（內建優先）—— 在這裡就講，不要等到每個專案各自發現。
    $wfSkills = Join-Path $PSScriptRoot '../../.agents/skills'
    $clash = @(if (Test-Path -LiteralPath $wfSkills) { Get-ChildItem -LiteralPath $wfSkills -Directory | Where-Object { $chk.skills.Contains($_.Name) } | ForEach-Object Name })
    if ($clash.Count) { Warn "不打包：$($clash -join '、') 跟工作流內建的 skill 同名，裝的時候一定被擋 —— 改名。"; $script:Data.error = 'builtin-name'; return 2 }

    $out = if ($OutDir) { $OutDir } else { Join-Path $root 'dist' }
    [void][IO.Directory]::CreateDirectory($out)
    $stage = Join-Path ([IO.Path]::GetTempPath()) ('sdlc-skillpack-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    try {
        $files = [ordered]@{}
        [void][IO.Directory]::CreateDirectory($stage)
        Copy-Item -LiteralPath (Join-Path $root $SkillPackFile) -Destination (Join-Path $stage $SkillPackFile) -Force
        foreach ($n in $chk.skills.Keys) {
            foreach ($rel in $chk.skills[$n]) {
                $dst = Join-Path $stage $rel
                [void][IO.Directory]::CreateDirectory((Split-Path $dst -Parent))
                Copy-Item -LiteralPath (Join-Path $root $rel) -Destination $dst -Force
                $files[$rel] = Get-Sha256File $dst
            }
        }
        Write-JsonFile (Join-Path $stage $SkillManifestRel) ([ordered]@{ name = $chk.name; version = $chk.version; 'packed-at' = (Get-Date).ToString('o'); files = $files })
        $zip = Join-Path (Resolve-Path -LiteralPath $out).Path "$($chk.name)-$($chk.version).zip"
        if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
        Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
        $script:Data.zip = $zip
        $script:Data.name = $chk.name
        $script:Data.version = $chk.version
        $script:Data.skills = @($chk.skills.Keys)
        $script:Data.fileCount = $files.Count
        Say "打包完成：$zip（$($chk.skills.Count) 個 skill、$($files.Count) 個檔）。"
        Say "把它附到發佈頁 tag v$($chk.version) 的 release 上；專案那邊的 skills update 會抓「最新的 release 裡的 zip」。"
        return 0
    } finally { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
}

# ---- doctor 用：只讀快取與狀態，不連網 ----

function Get-SkillSourcesStatus($cfg) {
    $sources = @(Get-SkillSources $cfg)
    $states = Get-SkillStates
    $out = @()
    foreach ($s in $sources) {
        $installed = if ($states.Contains($s.name)) { [string]$states[$s.name].version } else { '' }
        $cache = if ($s.name -cmatch $SkillNamePattern) { Read-JsonFile (Get-SkillCheckPath $s.name) } else { $null }
        $fresh = [bool]($cache -and [string]$cache.installed -eq $installed)
        $out += [ordered]@{
            name      = $s.name
            installed = $(if ($installed) { $installed } else { $null })
            latest    = $(if ($fresh -and $cache.latest) { [string]$cache.latest } else { $null })
            newer     = [bool]($fresh -and $cache.newer)
            checkedAt = $(if ($fresh -and $cache.'checked-at') { ConvertTo-IsoText $cache.'checked-at' } else { $null })
            error     = $s.error
        }
    }
    foreach ($sn in $states.Keys) {
        if (@($sources | Where-Object name -eq $sn).Count) { continue }
        $out += [ordered]@{ name = $sn; installed = [string]$states[$sn].version; latest = $null; newer = $false; checkedAt = $null; error = 'removed-from-config' }
    }
    return , @($out)
}

function Invoke-Skills {
    $action = if ($Assignments -and $Assignments.Count) { [string]$Assignments[0] } else { '' }
    $script:Data.action = $action
    switch ($action) {
        'check'  { return Invoke-SkillsCheck }
        'update' { return Invoke-SkillsUpdate }
        'pack'   { return Invoke-SkillsPack }
        default  {
            Warn '用法：sdlc.ps1 skills check [-IfDue] ｜ skills update [-Only <來源>] [-Preview] [-Yes] ｜ skills pack -Source <skill repo> [-OutDir <資料夾>]'
            $script:Data.error = 'usage'
            return 2
        }
    }
}
