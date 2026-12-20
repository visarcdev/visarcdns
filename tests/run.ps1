# Sistem hizmetlerine dokunmadan akışları sınar. Çalıştırma: powershell -ExecutionPolicy Bypass -File tests\run.ps1
# WinDivert'i gerçekten indirir ve motoru derler, ama geçici klasörde; sürücüyü yüklemez.
$script:failed = 0
. (Join-Path (Split-Path $PSScriptRoot) 'src\visarcdns.ps1')
$projectRoot = Split-Path $PSScriptRoot
$projectRepo = $Repo; $Repo = ''   # testler gercek depoya bakmasin
$InstallDir = Join-Path ([IO.Path]::GetTempPath()) ("visarc " + [guid]::NewGuid().ToString('N').Substring(0,6))
function Ok($n, $c) { if (-not $c) { $script:failed++ }; "$(if ($c) { 'OK  ' } else { 'HATA' }) $n" }
$script:keys = [System.Collections.Queue]::new()
function Read-Key { $script:keys.Dequeue() }
function Press($k, $c = [char]0) { $script:keys.Enqueue([ConsoleKeyInfo]::new([char]$c, [ConsoleKey]$k, $false, $false, $false)) }
function Clear-Host {}
function Start-Sleep {}
$script:svc = [pscustomobject]@{ Name='GoodbyeDPI'; State='Running'; PathName='OLD' }
function Get-DpiService { $script:svc }
function Stop-Dpi {}
function Start-DpiService { $script:starts++ }
function Test-WatchEnabled { $false }
function Request-Watch { }
$realNotice = ${function:Send-Notice}
function Register-Notice { }
function Send-Notice($Title, $Text, [switch]$Once) { $script:notices += "$Title|$Text|$Once" }
$script:notices = @()
function Get-ActiveDoh { '' }   # testler bilgisayarın DNS ayarından bağımsız olsun
$realDns = ${function:Test-Dns}
$realInternet = ${function:Test-Internet}
function Test-Dns { $true }

# gercek dosya kopyalama, sahte klasore
function sc.exe { }
$goodUrl = $EngineUrl; $goodHash = $EngineZipHash
$EngineZipHash = '00'
try { Save-Engine 6>$null; $m = '' } catch { $m = $_.Exception.Message }
Ok 'ozeti tutmayan indirme reddediliyor' ($m -match 'zetle' -and -not (Test-Path "$InstallDir\engine\windivert.zip"))
$EngineZipHash = $goodHash
$EngineUrl = 'https://github.com/basil00/WinDivert/releases/download/yok/yok.zip'
try { Save-Engine 6>$null; $m = '' } catch { $m = $_.Exception.Message }
Ok 'indirme hatasi bildiriliyor' ($m -match 'curl 22')
$EngineUrl = $goodUrl
Save-Engine 6>$null
Copy-DpiFiles
Ok 'surucu indirildi, motor derlendi' (-not (Get-BadEngineFiles) -and (Test-Path "$InstallDir\engine\visarc.exe"))
Ok 'lisans kuruldu, arsiv silindi' ((Test-Path "$InstallDir\engine\LICENSE") -and -not (Test-Path "$InstallDir\engine\windivert.zip"))
$EngineUrl = 'https://invalid.invalid/'
Save-Engine
Ok 'saglam motor yeniden indirilmez ve derlenmez' (-not (Test-Path "$InstallDir\engine\windivert.zip") -and -not (Test-Path "$InstallDir\engine\visarc.new.exe"))
Set-Content "$InstallDir\engine\WinDivert.dll" 'bozuk'
Ok 'degismis dosya fark ediliyor' ((Get-BadEngineFiles) -eq 'WinDivert.dll')
$EngineUrl = $goodUrl
Save-Engine 6>$null; Copy-DpiFiles
Ok 'bozuk dosya onariliyor' (-not (Get-BadEngineFiles))
Add-Content "$InstallDir\engine\visarc.exe" 'x'
Ok 'degismis motor fark ediliyor' ((Get-BadEngineFiles) -eq 'visarc.exe')
Save-Engine 6>$null; Copy-DpiFiles
$SourceDir = Join-Path $InstallDir 'yeni'
New-Item -ItemType Directory $SourceDir | Out-Null
Set-Content "$SourceDir\visarc.cs" 'class {'
Ok 'kaynak degisince yeniden derleme istenir' ((Get-BadEngineFiles) -eq 'visarc.exe')
try { Save-Engine 6>$null; $m = '' } catch { $m = $_.Exception.Message }
Ok 'derleme hatasi bildirilir, eski motor kalir' ($m -match 'derlenemedi' -and (Test-Path "$InstallDir\engine\visarc.exe"))
$SourceDir = Join-Path $projectRoot 'src'
Ok 'yontemler birbirinden farkli ve gecerli' (@($Methods | ForEach-Object { $_.Args } | Select-Object -Unique).Count -eq $Methods.Count)
. (Join-Path $PSScriptRoot 'engine.ps1') -EngineDir "$InstallDir\engine"

# --- site secimi
function Domains { @(Get-Content "$InstallDir\sites.txt") }
Update-TestSites
Ok 'varsayilan secim' ((@($TestSites.Keys) -join ',') -eq 'Discord,Roblox,Wattpad')
$names = @($Catalog.Name)
Ok 'katalog tutarli' (($names | Select-Object -Unique).Count -eq $names.Count -and
    -not ($Catalog | Where-Object { -not $_.Urls -or ($_.Domains -split ' ' | Where-Object { -not (Test-HostName $_) }) }))
$orphan = foreach ($site in $Catalog) { foreach ($url in $site.Urls -split ' ') { if ((Find-CatalogSite ([uri]$url).Host) -ne $site.Name) { $url } } }
Ok 'sinanan her adres kendi alan adlarinda' (-not $orphan)

$script:svc = [pscustomobject]@{ Name = $ServiceName; State = 'Running'; PathName = (Get-CommandLine (Get-MethodArguments $Methods[0] $true)) }
$script:starts = 0
Press Spacebar ' '; Press DownArrow; Press Spacebar ' '; Press Escape; Show-SitePicker 6>$null
Ok 'bosluk secimi degistirir' ((@($TestSites.Keys) -join ',') -eq 'WhatsApp,Roblox,Wattpad')
Ok 'liste secimden uretilir' ((Domains) -contains 'wa.me' -and (Domains) -notcontains 'discord.com')
Ok 'degisince koruma bir kez yenilenir' ($script:starts -eq 1)
Press Escape; Show-SitePicker 6>$null
Ok 'degisiklik yoksa koruma yenilenmez' ($script:starts -eq 1)
function Read-Host { 'https://www.Ornek.com/sayfa?x=1' }
Press E 'e'; Press A 'a'; Press Escape; Show-SitePicker 6>$null
Ok 'yapistirilan baglanti eklenir' ($TestSites['www.ornek.com'] -eq 'https://www.ornek.com/' -and (Domains) -contains 'ornek.com')
function Read-Host { 'open.spotify.com' }
Press E 'e'; Press A 'a'; Press Escape; Show-SitePicker 6>$null
Ok 'katalogdaki adres katalog sitesi olur' ($TestSites.Contains('Spotify') -and (Get-Selection).Custom.Count -eq 1)
Ok 'gecersiz adres reddedilir' (-not (ConvertTo-HostName 'a" -o x') -and -not (ConvertTo-HostName 'site') -and -not (ConvertTo-HostName '-x.com'))
Press UpArrow; Press Delete; Press Escape; Show-SitePicker 6>$null
Ok 'eklenen site silinir' ((Get-Selection).Custom.Count -eq 0 -and -not $TestSites.Contains('www.ornek.com'))
Copy-DpiFiles
Ok 'yeniden kurulum secimi bozmaz' (-not $TestSites.Contains('Discord') -and (Domains) -notcontains 'discord.com')
$picked = [pscustomobject]@{ Selected = @('Discord'); Custom = @() }
$realMap = ${function:Test-SiteMap}
function Test-Internet { $true }
function Test-SiteMap($Map) { $r = [ordered]@{}; $script:round++; foreach ($k in $Map.Keys) { $r[$k] = if ($k -in 'Discord', 'Pastebin' -or ($k -eq 'Steam' -and $script:round -eq 1)) { -1 } else { 9 } }; $r }
$script:round = 0; $script:starts = 0
Press E 'e'; Press E 'e'; Find-BlockedSites $picked 6>$null
Ok 'engelliler bulunup eklenir, anlik hata elenir' (($picked.Selected -join ',') -eq 'Discord,Pastebin' -and $script:starts -eq 1)
Set-Item function:Test-SiteMap $realMap
$live = Test-SiteMap ([ordered]@{ iyi = @('https://github.com/', 'https://api.github.com/'); kotu = @('https://github.com/', 'https://yok.invalid/') })
Ok 'gercek sinama: acik ve kapali ayrilir' ($live['iyi'] -ge 0 -and $live['kotu'] -eq -1)
Save-Selection ([pscustomobject]@{ Selected = @('Steam'); Custom = @() })
Ok 'tek secim geri okunur' ((@($TestSites.Keys) -join ',') -eq 'Steam')
Save-Selection ([pscustomobject]@{ Selected = $DefaultSites; Custom = @() })
# kalabalik secimde ana ekran tasmasin
$script:TestSites = [ordered]@{}; foreach ($k in $names) { $script:TestSites[$k] = 'x'; $script:SiteState[$k] = 5 }
$script:SiteState['Tor Project'] = -1
$out = Show-Header 6>&1 | Out-String
Ok 'kalabalikta once kapali siteler gorunur' ($out -match 'Tor Project' -and $out -notmatch 'Wikipedia')
Update-TestSites; $script:SiteState.Clear()
$script:svc = [pscustomobject]@{ Name='GoodbyeDPI'; State='Running'; PathName='OLD' }
Press D2 '2'
Ok 'kapsam secimi (butun siteler)' ((Read-Scope -Ask 6>$null) -eq $false)
Ok 'her kapsamda liste var, yalnizca biri butun siteleri boler' ((Get-MethodArguments $Methods[0] $false) -match '--list ".+" --all$' -and (Get-MethodArguments $Methods[0] $true) -notmatch '--all')
$both = foreach ($m in $Methods) { foreach ($l in $true, $false) { (Get-ServiceMethod ([pscustomobject]@{ Name = $ServiceName; PathName = (Get-CommandLine (Get-MethodArguments $m $l)) })).Name -eq $m.Name } }
Ok 'kurulu yontem iki kapsamda da taninir' ($both -notcontains $false)
# uzun liste
$long = @(1..40 | ForEach-Object { @{ Key=' '; Text="s$_." } })
Press Enter
$out = (Select-Item $long 30 {} 6>&1 | Out-String)
Ok 'uzun listede secili satir gorunuyor' ($out -match 's31\.' -and $out -notmatch 's1\.')
# program hic calismazsa
function Test-Sites { }
function Save-Engine { }
function Start-DpiTest { [pscustomobject]@{ HasExited=$true; Id=0 } }
$script:starts = 0
$out = (Find-Method $true 6>&1 | Out-String)
Ok 'program calismazsa dogru mesaj, hizmet geri' ($out -match 'hi. .al..mad' -and $script:starts -eq 1)
# ilk kurulum basarisizsa yarim hizmet temizlenir
$script:removed = 0
function Remove-DpiService { $script:removed++ }
function New-DpiService { throw 'boom' }
try { Set-DpiCommand 'x' $null } catch { $m = $_.Exception.Message }
Ok 'yarim hizmet temizlendi' ($script:removed -eq 2 -and $m -eq 'boom')
# eski motordan gecis
$script:calls = @()
function Disable-OldService { $script:calls += 'kapat' }
function Enable-OldService { $script:calls += 'ac' }
try { Set-DpiCommand 'x' $svc 6>$null } catch { $m = $_.Exception.Message }
Ok 'gecis basarisizsa eski motor geri acilir' (($calls -join ',') -eq 'kapat,ac' -and $m -eq 'boom')
function New-DpiService { }
$script:calls = @()
Set-DpiCommand (Get-CommandLine $Methods[0].Args) $svc
Ok 'geciste eski motor silinmez, kapatilir' (($calls -join ',') -eq 'kapat' -and (Get-Content "$InstallDir\previous.txt") -eq 'service:GoodbyeDPI')
function Get-Service { $true }
$script:calls = @(); Press E 'e'
Restore-Previous 6>$null
Ok 'onceki ayara don: eski motor acilir' (($calls -join ',') -eq 'ac' -and -not (Test-Path "$InstallDir\previous.txt"))
Set-Content "$InstallDir\previous.txt" '"C:\Baska\goodbyedpi.exe" -5' -Encoding UTF8
$out = Restore-Previous 6>&1 | Out-String
Ok 'taninmayan onceki ayar calistirilmaz' ($out -match 'nceki ayar yok' -and $calls.Count -eq 1)
Remove-Item function:Get-Service
$out = Show-Header 6>&1 | Out-String
Ok 'ana ekran eski motoru soyler' ($out -match 'eski motor: GoodbyeDPI' -and $out -match 'motorunu dener')
# hizmet baslamazsa asil hata korunur
function Start-DpiService { throw 'ikinci' }
function Copy-DpiFiles { throw 'asil' }
try { Install-Method $Methods[0] $true 6>$null } catch { $m = $_.Exception.Message }
Ok 'asil hata gizlenmiyor' ($m -eq 'asil')
function Get-ActiveAdapters { @() }
Press A 'a'; $out = (Set-SystemDns 6>&1 | Out-String)
Ok 'bagdastirici yoksa DNS degismiyor' ($out -match 'bulunamad' -and $out -notmatch 'de.i.tirildi')
# ana ekran bos durumda yeniden sinar
$script:SiteState.Clear(); $script:tested = 0
function Test-Sites { $script:tested++; $script:SiteState['Discord'] = 5 }
Press Escape; Show-Menu 6>$null
Ok 'ana ekran yeniden siniyor' ($script:tested -eq 1)

# --- otomatik onarim
$own = Get-CommandLine (Get-MethodArguments $Methods[0] $true)
function Reset($state, $path, $results) {
    $script:svc = [pscustomobject]@{ Name = $(if ($path -match 'visarc\.exe') { $ServiceName } else { 'GoodbyeDPI' }); State = $state; PathName = $path }
    $script:results = [System.Collections.Queue]::new()
    foreach ($r in $results) { $script:results.Enqueue($r) }
    $script:starts = 0; $script:stops = 0; $script:newCommand = ''; $script:online = $true
    foreach ($f in 'watch.json', 'watch.log') { Remove-Item (Join-Path $InstallDir $f) -ErrorAction SilentlyContinue }
}
function Log { if (Test-Path "$InstallDir\watch.log") { Get-Content "$InstallDir\watch.log" -Raw -Encoding UTF8 } else { '' } }
function Expect($sites) { Save-WatchState ([pscustomobject]@{ Expected = @($sites); RetryAfter = ''; Paused = $false }) }
function Stop-Dpi { $script:stops++ }
function Start-DpiService { $script:starts++ }
function Copy-DpiFiles { }
function Remove-DpiService { }
function New-DpiService($c) { $script:newCommand = $c }
function Test-Internet { $script:online }
function Start-DpiTest { [pscustomobject]@{ HasExited = $false; Id = 0 } }
function Stop-Process { }
function Test-Sites { if ($script:results.Count) { $script:results.Dequeue() } }
$all = 'Discord', 'Roblox', 'Wattpad'

Reset 'Running' $own @(, @('Discord'))
Invoke-Watch 6>$null
Ok 'ilk tur: acik siteleri ogrenir, dokunmaz' ((Get-WatchState).Expected -join ',' -eq 'Discord' -and -not $script:stops)

Reset 'Running' $own @(@('Discord'), @('Discord', 'Roblox')); Expect 'Discord', 'Roblox'
Invoke-Watch 6>$null
Ok 'anlik kesintide korumaya dokunmaz' (-not $script:stops)

# iki kez kapali, 2. yontem yetmiyor, 3. yontem hepsini aciyor
Reset 'Running' $own @(@('Discord'), @('Discord'), @('Discord'), @('Discord', 'Roblox')); Expect 'Discord', 'Roblox'
Invoke-Watch 6>$null
Ok 'kapanan site icin calisan yonteme gecer' ($script:newCommand -eq (Get-CommandLine (Get-MethodArguments $Methods[2] $true)))
Ok 'izlenen siteler korunur, bekleme yok' (((Get-WatchState).Expected.Count -eq 2) -and -not (Get-WatchState).RetryAfter)
Ok 'onarim gunluge yazilir' ((Log) -match 'Uzun menzil')
Ok 'yontem degisince bir bildirim gider' ($notices.Count -eq 1 -and $notices[0] -match 'Uzun menzil\|.*Roblox.*hepsi')
$script:notices = @()

Reset 'Running' $own @(@('Discord'), @('Discord')); Expect $all
Invoke-Watch 6>$null
Ok 'cozum yoksa bildirim yinelenmez isaretiyle gider' ($notices.Count -eq 1 -and $notices[0] -match 'Roblox, Wattpad.*\|True$')
Ok 'cozum yoksa eski hizmet geri gelir' (-not $script:newCommand -and $script:starts -eq 1 -and (Get-WatchState).RetryAfter)
$script:stops = 0; $script:results.Enqueue(@('Discord'))
Invoke-Watch 6>$null
Ok 'bekleme suresinde yeniden aramaz' (-not $script:stops)
$state = Get-WatchState; $state.RetryAfter = (Get-Date).AddMinutes(-1).ToString('o'); Save-WatchState $state
1..2 | ForEach-Object { $script:results.Enqueue(@('Discord')) }
Invoke-Watch 6>$null
Ok 'sure dolunca yeniden arar' ($script:stops -gt 0)

Reset 'Running' $own @(); Expect $all; $script:online = $false
Invoke-Watch 6>$null
Ok 'internet yokken dokunmaz' (-not $script:stops)

Reset 'Stopped' $own @()
Invoke-Watch 6>$null
Ok 'coken hizmeti baslatir' ($script:starts -eq 1)

Reset 'Stopped' $own @(); Set-Paused $true
Invoke-Watch 6>$null
Ok 'bilerek durdurulani baslatmaz' ($script:starts -eq 0)

Reset 'Running' '"C:\Baska\goodbyedpi.exe" -9' @(); Expect $all
Invoke-Watch 6>$null
Ok 'baska kurulumun hizmetine dokunmaz' (-not $script:stops)

Set-Content "$InstallDir\watch.json" '{bozuk'
Ok 'bozuk durum dosyasi sorun cikarmaz' ((Get-WatchState).Expected.Count -eq 0)

Ok 'kilit aliniyor' (Enter-Lock)
$other = powershell -NoProfile -Command "try { [IO.File]::Open('$InstallDir\lock','OpenOrCreate','ReadWrite','None').Dispose(); 'acik' } catch { 'kilitli' }"
Ok 'ikinci surec kilide giremiyor' ($other -eq 'kilitli')
Exit-Lock
Ok 'kilit birakiliyor' (-not $script:Lock)

# --- sifreli DNS (Windows DNS komutlarinin hepsi sahte)
Reset 'Running' $own @('x'); Expect $all; $script:results.Clear(); $script:results.Enqueue(@('Discord'))
function Test-Dns { $false }
Invoke-Watch 6>$null
Ok 'DNS bozuksa yontem aramaz, gunluge yazar' (-not $script:stops -and (Log) -match 'DNS cevap')
function Test-Dns { $true }

$script:calls = @(); $script:v6 = $true
function Get-ActiveAdapters { [pscustomobject]@{ ifIndex = 7; Name = 'Ethernet' } }
function Test-Ipv6 { $script:v6 }
function Get-StaticDns { '10.0.0.1' }
function Clear-DnsClientCache { }
function Get-DnsClientDohServerAddress { [pscustomobject]@{ ServerAddress = '9.9.9.9'; DohTemplate = 'eski'; AllowFallbackToUdp = $true; AutoUpgrade = $false } }
function Set-DnsClientDohServerAddress($ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade) { $script:calls += "set $ServerAddress $DohTemplate $AllowFallbackToUdp $AutoUpgrade" }
function Add-DnsClientDohServerAddress($ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade) { $script:calls += "add $ServerAddress" }
function Remove-DnsClientDohServerAddress { param($ServerAddress, [switch]$Confirm) $script:calls += "remove $ServerAddress" }
function Set-DnsClientServerAddress { param($InterfaceIndex, $ServerAddresses, [switch]$ResetServerAddresses) if (-not $ResetServerAddresses) { $script:calls += "dns $($ServerAddresses -join ',')" } else { $script:calls += 'reset' } }
$q = $DohProviders[2]
Switch-Dns $q.V4 $q.V6 $q
Ok 'DoH: sifresiz donus kapali, IPv6 da ayarli' ($calls -contains 'set 9.9.9.9 https://dns.quad9.net/dns-query False True' -and $calls[-1] -eq 'dns 9.9.9.9,149.112.112.112,2620:fe::fe,2620:fe::9')
$script:calls = @(); $script:v6 = $false
Switch-Dns $q.V4 $q.V6 $q
Ok 'IPv6 yoksa yalnizca IPv4 yazilir' ($calls[-1] -eq 'dns 9.9.9.9,149.112.112.112')
$script:calls = @()
Switch-Dns $null $null $null
Ok 'otomatik: yalnizca sifirlar' (($calls -join '|') -eq 'reset')
function Test-Dns { $false }
$script:calls = @()
try { Switch-Dns $q.V4 $q.V6 $q 6>$null; $m = '' } catch { $m = $_.Exception.Message }
Ok 'cevap yoksa DNS ve tablo geri alinir' ($m -match 'cevap vermedi' -and $calls[-1] -eq 'dns 10.0.0.1' -and
    $calls -contains 'set 9.9.9.9 eski True False' -and $calls -contains 'remove 149.112.112.112')
'Get-DnsClientDohServerAddress', 'Set-DnsClientDohServerAddress', 'Add-DnsClientDohServerAddress', 'Remove-DnsClientDohServerAddress', 'Set-DnsClientServerAddress', 'Clear-DnsClientCache' |
    ForEach-Object { Remove-Item "function:$_" }
Set-Item function:Test-Dns $realDns
Ok 'gercek DNS sinamasi calisiyor' (Test-Dns)

# --- bildirim
$script:started = 0
function Start-ScheduledTask { $script:started++ }
& $realNotice 'A & <b>' 'metin "x"' -Once; & $realNotice 'A & <b>' 'metin "x"' -Once
Ok 'ayni sorun iki kez bildirilmez' ($started -eq 1)
& $realNotice 'A & <b>' 'metin "x"'
Ok 'yontem degisikligi her zaman bildirilir' ($started -eq 2)
$xml = [xml](Get-NoticeXml)
Ok 'bildirim metni XML icinde guvenli' ($xml.toast.visual.binding.text[0] -eq 'A & <b>')
function Start-ScheduledTask { throw 'gorev yok' }
try { & $realNotice 'a' 'b'; $m = '' } catch { $m = 'hata' }
Ok 'bildirim hatasi onarimi bozmaz' (-not $m)
Remove-Item function:Start-ScheduledTask
$task = New-NoticeTask
Ok 'bildirim gorevi kullanici yetkisiyle' ($task.Principal.UserId -and -not $task.Principal.GroupId -and "$($task.Principal.LogonType)" -eq 'Interactive' -and "$($task.Principal.RunLevel)" -eq 'Limited' -and $task.Actions[0].Arguments -match '-Notify$')

# --- ayar dosyasi
Ok 'kullanici dosyalari ana klasore yazilir' ($UserDir -eq $projectRoot)
$UserDir = Join-Path $InstallDir 'paylas [1]'
New-Item -ItemType Directory $UserDir | Out-Null
$share = Join-Path $UserDir $ShareName
$script:svc = [pscustomobject]@{ Name = $ServiceName; State = 'Running'; PathName = (Get-CommandLine (Get-MethodArguments $Methods[2] $false)) }
Save-Selection ([pscustomobject]@{ Selected = @('VOA Türkçe', 'ornek.com'); Custom = @('ornek.com') })
Export-Settings 6>$null
$read = Read-SettingsFile $share
Ok 'ayar dosyasi gidis donus ayni' ($read.Method.Name -eq 'Uzun menzil' -and -not $read.ListOnly -and ($read.Selection.Selected -join ',') -eq 'VOA Türkçe,ornek.com' -and $read.Skipped -eq 0)
Ok 'dosyada bilgisayara ozel bilgi yok' ((Get-Content -LiteralPath $share -Raw) -notmatch [regex]::Escape($env:USERNAME) -and (Get-Content -LiteralPath $share -Raw) -notmatch ':\\')
Save-Selection ([pscustomobject]@{ Selected = $DefaultSites; Custom = @() })
$script:newCommand = ''; $script:results = [System.Collections.Queue]::new(); Press E 'e'
$out = Import-Settings 6>&1 | Out-String
Ok 'yukleme secimi ve yontemi kurar, kapaliyi soyler' ((@($TestSites.Keys) -join ',') -eq 'VOA Türkçe,ornek.com' -and $newCommand -match '--fake-ttl 8 .*--all$' -and $out -match 'Onar')
Save-Selection ([pscustomobject]@{ Selected = $DefaultSites; Custom = @() }); $script:newCommand = ''
Press H 'h'; Import-Settings 6>$null
Ok 'onaysiz hicbir sey degismez' (-not $newCommand -and $TestSites.Contains('Discord'))
$realSet = ${function:Set-DpiCommand}; function Set-DpiCommand { throw 'olmadi' }
Press E 'e'; try { Import-Settings 6>$null; $m = '' } catch { $m = $_.Exception.Message }
Ok 'kurulum olmazsa eski secim geri gelir' ($m -eq 'olmadi' -and (@($TestSites.Keys) -join ',') -eq 'Discord,Roblox,Wattpad')
Set-Item function:Set-DpiCommand $realSet
function Bad($json) { Set-Content -LiteralPath $share $json -Encoding UTF8; try { Read-SettingsFile $share | Out-Null; $false } catch { $true } }
Ok 'kotu dosyalar reddedilir' ((Bad '{bozuk') -and (Bad '[]') -and (Bad '{"Format":2}') -and (Bad ('x' * 70KB)) -and
    (Bad '{"Format":1,"Method":"--split 2 --list C:\\x","Scope":"all","Selected":["Discord"]}') -and
    (Bad '{"Format":1,"Method":"Sahtesiz","Scope":"all --x","Selected":["Discord"]}') -and
    (Bad '{"Format":1,"Method":"Sahtesiz","Scope":"all","Selected":["a\" -o x"],"Custom":["a\" -o x"]}'))
Set-Content -LiteralPath $share '{"Format":1,"Method":"Sahtesiz","Scope":"list","Selected":["Discord","yok","a b.com",{"x":1}],"Custom":["a b.com","iyi.com"]}' -Encoding UTF8
$read = Read-SettingsFile $share
Ok 'gecersiz siteler atlanir' (($read.Selection.Selected -join ',') -eq 'Discord' -and ($read.Selection.Custom -join ',') -eq 'iyi.com' -and $read.Skipped -eq 3)
$UserDir = $projectRoot
$cmd = Get-Content -LiteralPath (Join-Path $projectRoot 'visarcdns.cmd') -Raw
Ok 'baslatici var olan betigi acar' ($cmd -match '"%~dp0(src\\visarcdns\.ps1)"' -and (Test-Path -LiteralPath (Join-Path $projectRoot $Matches[1])))

# --- surum ve guncelleme
Ok 'surum motorla ayni' ((Get-Content -LiteralPath (Join-Path $SourceDir 'visarc.cs') -Raw) -match "AssemblyVersion\(`"$([regex]::Escape($Version))\.0`"\)")
$realLatest = ${function:Get-LatestVersion}
$installed = $Version
Ok 'depo adresi gecerli' ($projectRepo -match '^[\w-]+/[\w.-]+$')
function Get-LatestVersion { $script:asked++; $script:latest }
$script:asked = 0; $script:latest = '9.0.0'; $Repo = ''
$out = Show-Update 6>&1 | Out-String
Ok 'depo yoksa denetim yapilmaz' (-not (Update-LatestVersion) -and -not $asked -and $out -match $Version)
$Repo = 'a/b'; $Version = '1.9.0'; $script:latest = '1.10.0'
1..2 | ForEach-Object { Update-LatestVersion | Out-Null }
Ok 'gunde bir kez bakar, 1.10 > 1.9' ($asked -eq 1 -and (Get-NewVersion) -eq '1.10.0')
$out = Show-Header 6>&1 | Out-String
Ok 'yeni surum ana ekranda' ($out -match 'visarcdns 1\.9\.0' -and $out -match '1\.10\.0')
$script:latest = ''
$out = Show-Update 6>&1 | Out-String
Ok 'ulasilamazsa guncel demez, bilineni unutmaz' ($out -notmatch 'En yeni' -and (Get-NewVersion) -eq '1.10.0')
$script:latest = '1.9.0'
$out = Show-Update 6>&1 | Out-String
Ok 'guncelse oyle soyler' ($out -match 'En yeni' -and -not (Get-NewVersion))
Set-Content "$InstallDir\update.json" '{"Latest":"kotu","Checked":1}'
Ok 'bozuk kayit yok sayilir' (-not (Get-NewVersion))
Set-Item function:Get-LatestVersion $realLatest
$Repo = 'basil00/WinDivert'
Ok 'gercek yayin sayfasindan surum okunur' ((Get-LatestVersion) -match '^\d+\.\d+\.\d+$')
$Repo = 'basil00/yok-boyle-depo'
Ok 'olmayan depo bos doner' (-not (Get-LatestVersion))
$Repo = ''; $Version = $installed; Remove-Item "$InstallDir\update.json"

# --- yasam dongusu: durdur/baslat, guncelleme, kaldirma (hizmet islemleri sahte)
Ok 'ping kapaliyken de internet algilanir (gercek TCP)' (& $realInternet)
$script:svc = [pscustomobject]@{ Name = $ServiceName; State = 'Running'; PathName = (Get-CommandLine (Get-MethodArguments $Methods[0] $true)) }
Switch-Service 6>$null
Ok 'durdur: bilerek durduruldu diye kaydedilir' (Get-WatchState).Paused
$svc.State = 'Stopped'; Switch-Service 6>$null
Ok 'baslat: izleme yeniden surer' (-not (Get-WatchState).Paused)
$svc.State = 'Running'
Set-Content "$InstallDir\visarcdns.ps1" 'eski'
function Test-WatchEnabled { $true }
Set-DpiCommand (Get-CommandLine (Get-MethodArguments $Methods[1] $true)) $svc
Ok 'kurulum arka plan betigini yeniler' ((Get-FileHash "$InstallDir\visarcdns.ps1").Hash -eq (Get-FileHash -LiteralPath (Join-Path $SourceDir 'visarcdns.ps1')).Hash -and (Test-Path "$InstallDir\visarc.cs"))
function Test-WatchEnabled { $false }
Add-Content "$InstallDir\engine\visarc.exe" 'x'
$out = Show-Header 6>&1 | Out-String
Ok 'eskiyen motor ana ekranda soylenir' ($out -match 'eski ya da eksik')

$realInstall = $InstallDir
function Remove-DpiService([string]$Name = $ServiceName) { $script:calls += "sil $Name" }
function Enable-OldService { $script:calls += 'eski ac' }
function Disable-Watch { $script:calls += 'gorev kapat' }
function Uninstall([string]$OldPath, [string[]]$Answers) {
    $script:InstallDir = Join-Path $realInstall "kaldir"
    New-Item -ItemType Directory -Force "$($script:InstallDir)\engine" | Out-Null
    Set-Content "$($script:InstallDir)\goodbyedpi.exe" 'x'
    $script:oldService = if ($OldPath) { [pscustomobject]@{ Name = 'GoodbyeDPI'; PathName = $OldPath.Replace('{0}', $script:InstallDir) } }
    $script:calls = @()
    foreach ($a in $Answers) { Press E $a }
    $script:uninstallText = Uninstall-Dpi 6>&1 | Out-String
}
function Get-CimInstance { $script:oldService }
Uninstall '' 'h'
Ok 'kaldirma onaysiz baslamaz' (-not $calls -and (Test-Path $InstallDir))
Uninstall '' 'e'
Ok 'kaldirma: hizmet, gorev ve klasor gider' (($calls -join ',') -eq 'gorev kapat,sil visarcdns' -and -not (Test-Path $InstallDir))
Uninstall '"{0}\goodbyedpi.exe" -5' 'e', 'e'
Ok 'kaldirma: eski motor istenirse dosyalariyla kalir' ($calls[-1] -eq 'eski ac' -and (Test-Path "$InstallDir\goodbyedpi.exe") -and -not (Test-Path "$InstallDir\engine"))
Uninstall '"{0}\goodbyedpi.exe" -5' 'e', 'h'
Ok 'kaldirma: klasordeki eski hizmet sahipsiz kalmaz, once soylenir' ($uninstallText -match 'o da silinir' -and $calls -contains 'sil GoodbyeDPI' -and -not (Test-Path $InstallDir))
Uninstall '"C:\Baska\goodbyedpi.exe" -5' 'e', 'h'
Ok 'kaldirma: baska yerdeki eski hizmet silinmez' ($uninstallText -notmatch 'o da silinir' -and $calls -notcontains 'sil GoodbyeDPI' -and $calls -notcontains 'eski ac')
Remove-Item function:Get-CimInstance
$InstallDir = $realInstall

$task = New-WatchTask
Ok 'gorev SYSTEM, korumali betik, 15 dk' ($task.Principal.UserId -match 'S-1-5-18|SYSTEM' -and
    $task.Actions[0].Arguments.Contains("`"$InstallDir\visarcdns.ps1`" -Watch") -and $task.Triggers[0].Repetition.Interval -eq 'PT15M')
Remove-Item $InstallDir -Recurse -Force

if ($script:failed) { "$script:failed sinama basarisiz"; exit 1 }
'Hepsi gecti'
