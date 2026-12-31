# Checks the project on Windows without Xcode. Exit code 0 means: no errors, no warnings.
#
#   powershell -File scripts/typecheck.ps1          both compiler branches, texts, project.yml, migrations, wallpapers,
#                                                    imports, iOS 26 guards, and writes docs/AI_INDEX.md
#   powershell -File scripts/typecheck.ps1 -Quick   the same with -typecheck only (faster, finds less)
#   powershell -File scripts/typecheck.ps1 -Tests   only builds and runs scripts/tests*.swift and scripts/test_database.py
#
# The Apple frameworks are small hand-written stubs in %LOCALAPPDATA%\sone-ios-dev\stubs. An API that is new to
# the project has to be added there first, with the signature from Apple's documentation.
# Add -StudioPreview to check the original Debug flags. The gallery now includes Studio in both builds.
param([switch]$Quick, [switch]$Tests, [switch]$StudioPreview)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
python "$PSScriptRoot/check_edges.py"
if ($LASTEXITCODE -ne 0) { exit 1 }
$stubs = Join-Path $env:LOCALAPPDATA 'sone-ios-dev\stubs'
$sessions = Join-Path $env:TEMP 'claude\s'
# Unpacked Swift 6.4.4. SONE_SWIFT_HOME overrides it: a folder that holds "swift" and "sdk".
$swiftHome = Join-Path $sessions '010962321875\scratchpad'
$usrBin = 'swift\LocalApp\Programs\Swift\Toolchains\6.4.4+NoAsserts\usr\bin'
$script:failures = 0

function Write-Result([string]$name, [string[]]$problems) {
    if ($problems) {
        $script:failures += $problems.Count
        Write-Host "FAIL  $name ($($problems.Count))" -ForegroundColor Red
        $problems | Select-Object -First 40 | ForEach-Object { Write-Host "      $_" }
    } else {
        Write-Host "ok    $name" -ForegroundColor Green
    }
}

function Find-Newest([string]$pattern) {
    Get-Item $pattern -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
}

# --- Toolchain ---------------------------------------------------------------------------------------------------

function Initialize-Toolchain {
    if ($env:SONE_SWIFT_HOME) { $script:swiftHome = $env:SONE_SWIFT_HOME }
    if (-not (Test-Path (Join-Path $swiftHome "$usrBin\swiftc.exe"))) {
        $found = Find-Newest (Join-Path $sessions "*\scratchpad\$usrBin\swiftc.exe")
        if (-not $found) { throw "Swift 6.4.4 not found in $sessions. Set SONE_SWIFT_HOME." }
        $script:swiftHome = $found.FullName.Substring(0, $found.FullName.Length - "\$usrBin\swiftc.exe".Length)
    }
    $msvc = Get-Item "${env:ProgramFiles(x86)}\Microsoft Visual Studio\*\*\VC\Tools\MSVC\*", `
        "$env:ProgramFiles\Microsoft Visual Studio\*\*\VC\Tools\MSVC\*" -ErrorAction SilentlyContinue |
        Sort-Object { [version]$_.Name } | Select-Object -Last 1
    $kits = "${env:ProgramFiles(x86)}\Windows Kits\10"
    $kit = Get-Item "$kits\Include\10.*" -ErrorAction SilentlyContinue |
        Sort-Object { [version]$_.Name } | Select-Object -Last 1
    if (-not $msvc -or -not $kit) { throw 'Visual Studio Build Tools or the Windows SDK are missing.' }

    $env:Path = "$swiftHome\$usrBin;$swiftHome\swift;$env:Path"
    $env:SDKROOT = "$swiftHome\sdk\Windows.platform\Developer\SDKs\Windows.sdk"
    $env:VCToolsInstallDir = "$($msvc.FullName)\"
    $env:VCToolsVersion = $msvc.Name
    $env:UniversalCRTSdkDir = "$kits\"
    $env:WindowsSdkDir = "$kits\"
    $env:UCRTVersion = $kit.Name
    $env:WindowsSDKVersion = "$($kit.Name)\"
    $env:INCLUDE = (@("$($msvc.FullName)\include") +
        ('ucrt', 'um', 'shared', 'winrt' | ForEach-Object { "$($kit.FullName)\$_" })) -join ';'
    $env:LIB = "$($msvc.FullName)\lib\x64;$kits\Lib\$($kit.Name)\ucrt\x64;$kits\Lib\$($kit.Name)\um\x64"
}

function Start-Swift([string[]]$arguments, [string]$directory, [string]$log) {
    if ($StudioPreview -and ($arguments -contains 'Sone' -or $arguments -contains 'SoneTests')) {
        $arguments += @('-D', 'DEBUG', '-D', 'SONE_STUDIO_PREVIEW')
    }
    $quoted = $arguments | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }
    $process = Start-Process swiftc -ArgumentList $quoted -WorkingDirectory $directory -NoNewWindow -PassThru `
        -RedirectStandardError $log -RedirectStandardOutput "$log.out"
    # Without this Windows PowerShell forgets the exit code.
    $null = $process.Handle
    $process
}

function Read-Problems($process, [string]$log) {
    $process.WaitForExit()
    $lines = @(Get-Content $log, "$log.out" -Encoding UTF8)
    $found = @($lines | Where-Object { $_ -match '^\S.*(error|warning): ' } | Sort-Object -Unique)
    if ($process.ExitCode -ne 0 -and -not $found) { $found = @("swiftc exit code $($process.ExitCode)") + $lines }
    $found
}

# --- Stubs -------------------------------------------------------------------------------------------------------

# In the order in which they import each other. gaps.swift is compiled together with the app.
$modules = 'Combine', 'UIKit', 'ImageIO', 'AudioToolbox', 'UniformTypeIdentifiers', 'AVFoundation', 'SwiftUI',
    'AVKit', 'MediaPlayer', 'Network', 'PhotosUI', 'SQLite3', 'Compression'

function Update-Stubs {
    if (-not (Test-Path "$stubs\SwiftUI.swift")) {
        $source = Find-Newest (Join-Path $sessions '*\scratchpad\stubs\SwiftUI.swift')
        if (-not $source) { throw "No stubs in $stubs" }
        $null = New-Item -ItemType Directory -Force $stubs
        Copy-Item (Join-Path $source.DirectoryName '*.swift') $stubs
        Write-Host "Stubs copied from $($source.DirectoryName)"
    }
    $sources = $modules | ForEach-Object { Get-Item "$stubs\$_.swift" }
    $newest = ($sources | Measure-Object LastWriteTime -Maximum).Maximum
    $isCurrent = -not ($modules | Where-Object {
        $built = Get-Item "$stubs\mods\$_.swiftmodule" -ErrorAction SilentlyContinue
        -not $built -or $built.LastWriteTime -lt $newest
    })
    if ($isCurrent) { return }

    $null = New-Item -ItemType Directory -Force "$stubs\mods"
    foreach ($module in $modules) {
        $log = "$work\stub-$module.log"
        $process = Start-Swift @('-emit-module', '-parse-as-library', '-swift-version', '5', '-module-name', $module,
            '-I', 'mods', "$module.swift", '-emit-module-path', "mods\$module.swiftmodule") $stubs $log
        $problems = @(Read-Problems $process $log | Where-Object { $_ -notmatch 'warning: ' })
        if ($problems) {
            # Otherwise the next run would take the old module for a current one.
            Remove-Item "$stubs\mods\$module.swiftmodule" -ErrorAction SilentlyContinue
            Write-Result "stub $module" $problems
            exit 1
        }
    }
}

# A database from the real migrations, and the plan of every query in the code. The stub of SQLite does nothing.
function Start-DatabaseTest {
    $process = Start-Process python -ArgumentList "`"$PSScriptRoot\test_database.py`"" -NoNewWindow -PassThru `
        -RedirectStandardError "$work\database.err" -RedirectStandardOutput "$work\database.out"
    $null = $process.Handle
    $process
}

function Read-DatabaseTest($process) {
    $process.WaitForExit()
    $lines = @(Get-Content "$work\database.out" -Encoding UTF8)
    $failed = @($lines | Where-Object { $_ -match '^FAIL' })
    if ($process.ExitCode -ne 0 -and -not $failed) { $failed = @(Get-Content "$work\database.err" -Encoding UTF8) }
    Write-Result "Database, $(@($lines | Where-Object { $_ -match '^ok' }).Count) passed" $failed
}

# The whole app without its entry point, linked with the stubs into a program for Windows. The stubs do nothing, so only
# logic without pictures, sound, database and interface can be tested.
function Test-Logic {
    # Kept beside the stubs until one of them changes.
    $objects = "$stubs\objects"
    $null = New-Item -ItemType Directory -Force $objects
    $newest = ($modules | ForEach-Object { Get-Item "$stubs\$_.swift" } | Measure-Object LastWriteTime -Maximum).Maximum
    $old = $modules | Where-Object {
        $built = Get-Item "$objects\$_.obj" -ErrorAction SilentlyContinue
        -not $built -or $built.LastWriteTime -lt $newest
    }
    if ($old) { Remove-Item "$objects\*.obj" }
    foreach ($module in @($modules | Where-Object { $old })) {
        $process = Start-Swift @('-parse-as-library', '-wmo', '-c', '-static', '-suppress-warnings', '-swift-version', '5',
            '-module-name', $module, '-I', $objects, "$stubs\$module.swift", '-emit-module',
            '-emit-module-path', "$objects\$module.swiftmodule", '-o', "$objects\$module.obj") $root "$work\object.log"
        $problems = @(Read-Problems $process "$work\object.log")
        if ($problems) {
            Remove-Item "$objects\*.obj"
            Write-Result "stub $module" $problems
            return
        }
    }
    $files = @(Get-ChildItem "$root\Sone" -Recurse -Filter *.swift | Where-Object Name -ne 'SoneApp.swift' |
        ForEach-Object { $_.FullName.Substring($root.Length + 1) }) +
        @(Get-ChildItem "$root\scripts\tests*.swift" | ForEach-Object { "scripts\$($_.Name)" }) + "$stubs\gaps.swift"
    $arguments = @('-parse-as-library', '-wmo', '-Onone', '-suppress-warnings', '-swift-version', '5',
        '-module-name', 'SoneTests', '-Xfrontend', '-import-module', '-Xfrontend', 'FoundationNetworking', '-I', $objects) +
        $files + @($modules | ForEach-Object { "$objects\$_.obj" }) + @('-o', "$work\tests.exe")
    $problems = @(Read-Problems (Start-Swift $arguments $root "$work\tests.log") "$work\tests.log")
    if ($problems) { Write-Result 'Tests do not build' $problems; return }

    # With the real SQLite of Python, but only for the databases of the tests. See the stub SQLite3.swift.
    $env:SONE_SQLITE = & python -c "import _sqlite3, pathlib; print(pathlib.Path(_sqlite3.__file__).with_name('sqlite3.dll'))"
    Copy-Item "$root\Sone\Core\Database\*.sql" $work
    $process = Start-Process "$work\tests.exe" -WorkingDirectory $work -NoNewWindow -PassThru `
        -RedirectStandardError "$work\run.err" -RedirectStandardOutput "$work\run.out"
    $null = $process.Handle
    $process.WaitForExit()
    $lines = @(Get-Content "$work\run.out" -Encoding UTF8)
    if ($env:SONE_IMPORT_SCALE -eq '1') { $lines | Where-Object { $_ -match '^SCALE ' } | ForEach-Object { Write-Host $_ } }
    $failed = @($lines | Where-Object { $_ -match '^FAIL' })
    # A crash leaves nothing but its message.
    if ($process.ExitCode -ne 0 -and "$($lines | Select-Object -Last 1)" -notmatch ' failed$') {
        $failed += @("exit code $($process.ExitCode)") + @($lines | Select-Object -Last 2) + @(Get-Content "$work\run.err" -Encoding UTF8 | Select-Object -First 30)
    }
    Write-Result "Tests, $(@($lines | Where-Object { $_ -match '^ok' }).Count) passed" $failed
}

# --- Checks ------------------------------------------------------------------------------------------------------

function Test-Sources {
    # Swift 6.4 takes the iOS 26 branch. A copy with an impossible version takes the one for older Xcode.
    $copy = "$work\fallback"
    $utf8 = New-Object Text.UTF8Encoding $false
    $files = @(Get-ChildItem "$root\Sone" -Recurse -Filter *.swift | ForEach-Object {
        $path = $_.FullName.Substring($root.Length + 1)
        $target = "$copy\$path"
        $null = New-Item -ItemType Directory -Force (Split-Path $target)
        $text = [IO.File]::ReadAllText($_.FullName).Replace('compiler(>=6.2)', 'compiler(>=99)')
        [IO.File]::WriteAllText($target, $text, $utf8)
        $path
    })
    if ($Quick) { $mode = @('-typecheck') } else { $mode = @('-wmo', '-emit-sil', '-o', 'NUL') }
    $arguments = $mode + @('-swift-version', '5', '-parse-as-library', '-module-name', 'Sone',
        '-Xfrontend', '-import-module', '-Xfrontend', 'FoundationNetworking', '-I', "$stubs\mods") +
        $files + "$stubs\gaps.swift"
    $new = Start-Swift $arguments $root "$work\ios26.log"
    $old = Start-Swift $arguments $copy "$work\ios18.log"
    Write-Result "Swift with iOS 26 API, $($files.Count) files" @(Read-Problems $new "$work\ios26.log")
    Write-Result "Swift without iOS 26 API, $($files.Count) files" @(Read-Problems $old "$work\ios18.log")
}

function Get-Placeholders([string]$text) {
    [regex]::Matches($text, '%(?:\d+\$)?(?:\.\d+)?(?:ld|@|f|d)').Value -join ' '
}

function Test-Texts {
    $folder = "$root\Sone\Core\Localization"
    $source = [IO.File]::ReadAllText("$folder\L10nKey.swift")
    $keys = @([regex]::Matches($source, '(?m)^\s*case (\w+)') | ForEach-Object { $_.Groups[1].Value })
    $problems = @()
    $texts = @{}
    foreach ($language in 'EN', 'RU', 'DE') {
        $table = New-Object 'Collections.Generic.Dictionary[string,string]'
        $source = [IO.File]::ReadAllText("$folder\Strings+$language.swift")
        foreach ($match in [regex]::Matches($source, '(?m)^\s*\.(\w+):\s*"((?:[^"\\]|\\.)*)"')) {
            $key = $match.Groups[1].Value
            if ($table.ContainsKey($key)) { $problems += "$language has $key twice" }
            if (-not $match.Groups[2].Value) { $problems += "$language $key is empty" }
            $table[$key] = $match.Groups[2].Value
        }
        $keys | Where-Object { -not $table.ContainsKey($_) } | ForEach-Object { $problems += "$language lacks $_" }
        $table.Keys | Where-Object { $keys -cnotcontains $_ } | ForEach-Object { $problems += "$language has unknown $_" }
        $texts[$language] = $table
    }
    foreach ($key in $keys) {
        $forms = @('EN', 'RU', 'DE' | Where-Object { $texts[$_].ContainsKey($key) } |
            ForEach-Object { Get-Placeholders $texts[$_][$key] } | Select-Object -Unique)
        if ($forms.Count -gt 1) { $problems += "$key has different placeholders" }
    }
    Write-Result "Texts RU/DE/EN, $($keys.Count) keys" $problems
}

# The app opens the migrations by their number. A file outside of the folder in project.yml would not be a resource.
function Test-Migrations {
    $problems = @()
    $folder = "$root\Sone\Core\Database"
    $files = @(Get-ChildItem "$root\Sone" -Recurse -Filter *.sql | Sort-Object Name)
    if (-not $files) { $problems += "no .sql in $folder" }
    for ($i = 0; $i -lt $files.Count; $i++) {
        if ($files[$i].DirectoryName -ne $folder) { $problems += "$($files[$i].FullName) is not in $folder" }
        $name = '{0:d3}.sql' -f ($i + 1)
        if ($files[$i].Name -ne $name) { $problems += "$($files[$i].Name) instead of $name" }
    }
    # Every file raises the version by one, and the app has to know the last one.
    for ($i = 0; $i -lt $files.Count; $i++) {
        $sql = [IO.File]::ReadAllText($files[$i].FullName)
        $versions = @([regex]::Matches($sql, '(?im)^\s*PRAGMA\s+user_version\s*=\s*(\d+)') |
            ForEach-Object { [int]$_.Groups[1].Value })
        if ($versions.Count -ne 1 -or $versions[0] -ne $i + 1) {
            $problems += "$($files[$i].Name) sets user_version to '$($versions -join ', ')' instead of $($i + 1)"
        }
    }
    $code = [IO.File]::ReadAllText("$folder\SQLite.swift")
    foreach ($part in "version <= $($files.Count) else", "for number in 1...$($files.Count) where") {
        if (-not $code.Contains($part)) { $problems += "SQLite.swift lacks '$part'" }
    }
    # A migration that is in the last commit already ran on devices.
    $changed = @(& git -C $root diff --name-only --diff-filter=MDR HEAD -- 'Sone/Core/Database/*.sql')
    $changed | ForEach-Object { $problems += "$_ is an old migration and must not change" }

    $project = [IO.File]::ReadAllText("$root\project.yml") -replace "`r", ''
    $parts = 'excludes: ["Core/Database/*.sql"]',
        "- path: Sone/Core/Database`n        includes: [`"*.sql`"]`n        buildPhase: resources"
    foreach ($part in $parts) {
        if (-not $project.Contains($part)) { $problems += "project.yml lacks $($part -replace '\s+', ' ')" }
    }
    Write-Result "Migrations, $($files.Count) files" $problems
}

# The app opens its wallpapers by name in the root of the bundle, whatever folder they come from.
function Test-Wallpapers {
    $problems = @()
    $files = @(Get-ChildItem "$root\Sone\Wallpapers" -Recurse -File)
    $files | Group-Object Name | Where-Object { $_.Count -gt 1 } | ForEach-Object {
        $problems += "$($_.Name) is there $($_.Count) times"
    }
    $code = [IO.File]::ReadAllText("$root\Sone\Core\Theme\Wallpaper.swift")
    $names = @([regex]::Matches($code, '"((?:wallpaper|swiss|scrapbook)-[a-z\-]+|block[A-Z][a-z]+)"') | ForEach-Object { $_.Groups[1].Value })
    if ($names.Count -ne 4) { $problems += 'Expected four Blockwelt source images' }
    $studio = @([regex]::Matches($code, '"(studio-[a-z-]+)-\\\(theme\)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $singles = @([regex]::Matches($code, '"(studio-[a-z-]+)"') | ForEach-Object { $_.Groups[1].Value })
    if ($studio.Count -ne 2 -or $singles.Count -ne 4) { $problems += 'Expected two theme pairs and four shared backdrops' }
    $names += $singles
    foreach ($name in $studio) {
        $names += "$name-dark", "$name-light"
    }
    $motion = [IO.File]::ReadAllText("$root\Sone\Core\Theme\WallpaperLoops.swift")
    $loops = @([regex]::Matches($motion, '"(loop-[a-z]+)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    if ($loops.Count -ne 4) { $problems += 'Expected four motion wallpapers' }
    $loops | Where-Object { $files.Name -cnotcontains "$_.mp4" } | ForEach-Object { $problems += "$_.mp4 is missing" }
    $names += $loops
    if ($files.Count -ne 20) { $problems += 'Expected twelve wallpapers and four loops with matching posters' }
    $names = @($names | Sort-Object -Unique)
    $names | Where-Object { $files.Name -cnotcontains "$_.jpg" } | ForEach-Object { $problems += "$_.jpg is missing" }
    $files | Where-Object { $names -cnotcontains $_.BaseName } | ForEach-Object { $problems += "$($_.Name) is not used" }
    $project = [IO.File]::ReadAllText("$root\project.yml") -replace "`r", ''
    if (-not $project.Contains("- path: Sone`n        excludes: [`"Core/Database/*.sql`"]")) {
        $problems += 'project.yml does not take the whole folder Sone'
    }
    Write-Result "Wallpapers, $($files.Count) files" $problems
    $problems = @()
    $covers = @(Get-ChildItem "$root\Sone\MixArt" -File -Filter '*.jpg')
    foreach ($style in 'liquidGlass', 'aero', 'neon', 'scrapbook', 'silk', 'blockworld') {
        foreach ($slot in 0..9) {
            if ($covers.Name -cnotcontains "Mix-$style-$slot.jpg") { $problems += "Missing cover: $style $slot" }
        }
    }
    if (($covers | Get-FileHash | Group-Object Hash | Measure-Object).Count -ne 60) {
        $problems += "Expected 60 distinct mix covers"
    }
    Write-Result "Mix covers, $($covers.Count) files" $problems
}

# Rules of AGENTS.md that the compiler with its stubs cannot see.
function Test-Rules {
    $allowed = 'ActivityKit', 'BackgroundTasks', 'FoundationXML', 'UserNotifications',
        'AVFoundation', 'AVKit', 'AudioToolbox', 'Combine', 'Compression', 'CoreGraphics', 'CoreImage', 'CryptoKit', 'Foundation', 'ImageIO',
        'MediaPlayer', 'Network', 'Observation', 'PhotosUI', 'SQLite3', 'Security', 'SwiftUI', 'UIKit', 'UniformTypeIdentifiers'
    $problems = @()
    $long = @()
    $files = @(Get-ChildItem "$root\Sone" -Recurse -Filter *.swift)
    foreach ($file in $files) {
        $path = $file.FullName.Substring($root.Length + 1)
        $number = 0
        # One entry per open #if: whether the code in it needs Xcode 26.
        $guards = New-Object Collections.Generic.List[bool]
        foreach ($line in [IO.File]::ReadAllLines($file.FullName)) {
            $number++
            $code = $line -replace '//.*$', ''
            if ($code -match '^\s*(?:@\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?(\w+)') {
                if ($allowed -cnotcontains $Matches[1]) { $problems += "${path}:$number import $($Matches[1])" }
            }
            if ($code -match '^\s*#if\b') { $guards.Add($code -match 'compiler\(>=\s*6\.2\)') }
            elseif ($code -match '^\s*#else' -and $guards.Count) { $guards[$guards.Count - 1] = $false }
            elseif ($code -match '^\s*#endif' -and $guards.Count) { $guards.RemoveAt($guards.Count - 1) }
            if ($code -match '[#@]available\(\s*iOS 26' -and -not $guards.Contains($true)) {
                $problems += "${path}:$number iOS 26 outside of #if compiler(>=6.2)"
            }
        }
        if ($number -gt 280 -and $file.Name -notmatch '^(Strings\+\w+|L10nKey)\.swift$') { $long += "$path has $number lines" }
    }
    Get-ChildItem "$root\Sone" -Recurse -File | Group-Object Name | Where-Object {
        $_.Count -gt 1 -and $_.Name -like '*.swift'
    } | ForEach-Object { $problems += "$($_.Name) is there $($_.Count) times" }
    Write-Result "Imports, iOS 26 guards, file names, $($files.Count) files" $problems
    # Only a hint: it does not fail the check.
    $long | ForEach-Object { Write-Host "note  $_, split it above 280" -ForegroundColor Yellow }
}

# Fails above 18 KB, the LIMIT in gen_index.py: every agent reads the index at the start of a session.
function Update-Index {
    # The reason of a failure is on stderr, which Windows PowerShell would turn into an exception.
    $process = Start-Process python -ArgumentList "`"$PSScriptRoot\gen_index.py`"" -NoNewWindow -PassThru `
        -RedirectStandardError "$work\index.log" -RedirectStandardOutput "$work\index.out"
    $null = $process.Handle
    $process.WaitForExit()
    if ($process.ExitCode -eq 0) { Write-Result "$(Get-Content "$work\index.out")" @() }
    else { Write-Result 'gen_index.py' @(Get-Content "$work\index.log") }
}

# Windows has no YAML parser. This reads the simple form that project.yml uses, block maps and lists with values on
# one line, and reports everything else.
function Test-Project {
    $problems = @()
    $values = @{}
    $stack = New-Object Collections.ArrayList
    $number = 0
    $opened = $true
    foreach ($line in [IO.File]::ReadAllLines("$root\project.yml")) {
        $number++
        if ($line -match "`t") { $problems += "line ${number}: tab" }
        if ($line -match '^\s*(#|$)') { continue }
        $null = $line -match '^( *)((?:- )*)(.*)$'
        $dash = $Matches[2]
        $rest = $Matches[3]
        $indent = $Matches[1].Length + $dash.Length
        $outer = $Matches[1].Length
        $last = if ($stack.Count) { $stack[$stack.Count - 1].Indent } else { 0 }
        if ($outer -gt $last -and -not $opened) { $problems += "line ${number}: unexpected indentation" }
        while ($stack.Count -and $stack[$stack.Count - 1].Indent -gt $outer) { $stack.RemoveAt($stack.Count - 1) }
        if ($outer -lt $last -and (-not $stack.Count -or $stack[$stack.Count - 1].Indent -ne $outer)) {
            $problems += "line ${number}: indentation fits no level above"
        }
        if ($dash) {
            # Every list item is a level of its own.
            while ($stack.Count -and $stack[$stack.Count - 1].Indent -ge $outer -and $stack[$stack.Count - 1].IsItem) {
                $stack.RemoveAt($stack.Count - 1)
            }
            $null = $stack.Add(@{ Indent = $outer; Name = "[$number]"; IsItem = $true; Keys = @{} })
        }
        if ($rest -notmatch '^([\w.\-]+):(?: +(.*))?$') {
            if (-not $dash) { $problems += "line ${number}: neither key nor list item" }
            $opened = $false
            continue
        }
        $key = $Matches[1]
        $value = "$($Matches[2])".Trim()
        $top = if ($stack.Count) { $stack[$stack.Count - 1] } else { $null }
        if (-not $top -or $top.Indent -ne $indent -or $top.IsItem) {
            $top = @{ Indent = $indent; Name = $key; IsItem = $false; Keys = @{} }
            $null = $stack.Add($top)
        }
        if ($top.Keys.ContainsKey($key)) { $problems += "line ${number}: $key is there twice" }
        $top.Keys[$key] = $true
        $top.Name = $key
        $values[($stack | ForEach-Object { $_.Name }) -join '/'] = $value.Trim('"')
        $opened = -not $value

        $bare = $value -replace '"[^"]*"', ''
        $isBalanced = $bare -notmatch '"' -and
            ($bare -replace '[^\[{]', '').Length -eq ($bare -replace '[^\]}]', '').Length
        if (-not $isBalanced) { $problems += "line ${number}: quotes or brackets do not match" }
        if ($value -notmatch '^["\[{]' -and $value -match ': ') { $problems += "line ${number}: ': ' needs quotes" }
        if ($key -eq 'path' -and $value -ne 'Sone/Info.plist' -and -not (Test-Path "$root\$value")) {
            $problems += "line ${number}: $value does not exist"
        }
    }
    $expected = @{
        'name' = 'Sone'
        'options/deploymentTarget/iOS' = '18.0'
        'settings/base/SWIFT_VERSION' = '5.0'
        'settings/base/IPHONEOS_DEPLOYMENT_TARGET' = '18.0'
        'targets/Sone/type' = 'application'
        'targets/Sone/platform' = 'iOS'
        'targets/Sone/settings/configs/Debug/SWIFT_ACTIVE_COMPILATION_CONDITIONS' = '$(inherited) DEBUG SONE_STUDIO_PREVIEW'
        'schemes/Sone/run/config' = 'Debug'
        'schemes/Sone/archive/config' = 'Release'
    }
    foreach ($path in $expected.Keys) {
        if ($values[$path] -ne $expected[$path]) { $problems += "$path is '$($values[$path])', not $($expected[$path])" }
    }
    foreach ($path in $values.Keys) {
        if ($path -match '/(base|configs/Release)/(SWIFT_ACTIVE_COMPILATION_CONDITIONS|OTHER_SWIFT_FLAGS)$' -and
            $values[$path] -match '\b(DEBUG|SONE_STUDIO_PREVIEW)\b') {
            $problems += "$path sets debug-only flags outside Debug"
        }
    }
    if ($values.ContainsKey('packages')) { $problems += 'packages: the project has no Swift packages' }
    Write-Result "project.yml, $number lines" $problems
}

$work = Join-Path $env:TEMP "sone-typecheck-$PID"
$null = New-Item -ItemType Directory -Force $work
try {
    Initialize-Toolchain
    Update-Stubs
    if ($Tests) {
        $database = Start-DatabaseTest
        Test-Logic
        Read-DatabaseTest $database
    } else {
        Test-Project
        Test-Migrations
        Test-Texts
        Test-Wallpapers
        Test-Rules
        Update-Index
        Test-Sources
    }
} finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failures) {
    Write-Host "$($script:failures) problems" -ForegroundColor Red
    exit 1
}
if ($Tests) { exit 0 }
Write-Host '0 errors, 0 warnings' -ForegroundColor Green
