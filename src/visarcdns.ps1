# visarcdns - erişim engellerini aşan motorun Türkçe kurulum ve yönetim ekranı
# Başlatmak için visarcdns.cmd dosyasına çift tıklayın.
# SPDX-License-Identifier: MIT

# -Watch: zamanlanmış görev olarak, ekransız otomatik onarım.
# -Notify: kullanıcının oturumunda, yetkisiz çalışır; son bildirimi gösterir.
param([switch]$Watch, [switch]$Notify)

$ErrorActionPreference = 'Stop'

# Sürüm. visarc.cs içindeki AssemblyVersion ile aynı olmalıdır; yayında etiket "v" + bu numaradır.
$Version = '1.0.0'
# Güncelleme denetiminin baktığı GitHub deposu ("sahip/depo"). Boşsa denetim yapılmaz.
$Repo = 'visarcdev/visarcdns'

$ServiceName = 'visarcdns'
# İki motor aynı anda çalışmasın: bu hizmet kuruluysa durdurulup devre dışı bırakılır, silinmez.
$OldServiceName = 'GoodbyeDPI'
$InstallDir = Join-Path $env:ProgramFiles 'visarcdns'
$SourceDir = $PSScriptRoot
# Kullanıcının dosyaları (ayar, tanılama) src klasörüne değil, visarcdns.cmd'nin yanına yazılır.
$UserDir = if ((Split-Path $PSScriptRoot -Leaf) -eq 'src') { Split-Path $PSScriptRoot } else { $PSScriptRoot }

# Motorun kaynağı visarc.cs'tir ve Windows'la gelen derleyiciyle bu bilgisayarda derlenir.
# Paketleri yakalayan imzalı sürücü WinDivert'in resmi sürümünden iner. Sürüm değişirse özetler yenilenmelidir.
$EngineUrl = 'https://github.com/basil00/WinDivert/releases/download/v2.2.2/WinDivert-2.2.2-A.zip'
$EngineZipHash = '63CB41763BB4B20F600B6DE04E991A9C2BE73279E317D4D82F237B150C5F3F15'
$EngineFiles = if ([Environment]::Is64BitOperatingSystem) {
    [ordered]@{
        'x64/WinDivert.dll'   = 'C1E060EE19444A259B2162F8AF0F3FE8C4428A1C6F694DCE20DE194AC8D7D9A2'
        'x64/WinDivert64.sys' = '8DA085332782708D8767BCACE5327A6EC7283C17CFB85E40B03CD2323A90DDC2'
        'LICENSE'             = '14A0CB5214D536E4FDAE6AA3F5696F981EEDA106CD026E9794BBA489EE79D628'
    }
} else {
    [ordered]@{
        'x86/WinDivert.dll'   = 'A321649090C21AAA7529CE5D019D242B1D5F2A2AFF04BC3224DB409641604A83'
        'x86/WinDivert32.sys' = '2F43F4251BE4D72DD56C91BF6CCE475D379EB9BA6C4DDA2BE3022EA633D5E807'
        'LICENSE'             = '14A0CB5214D536E4FDAE6AA3F5696F981EEDA106CD026E9794BBA489EE79D628'
    }
}

# Sıra, otomatik aramada denenme sırasıdır. Seçeneklerin anlamı visarc.cs içindeki Options sınıfında.
$Methods = @(
    @{ Name = 'Varsayılan';    Args = '--split 2 --reverse --fake-ttl 5';      Note = 'ilk paketi böler, önüne 5 adımlık sahte paket koyar' }
    @{ Name = 'Kısa menzil';   Args = '--split 2 --reverse --fake-ttl 3';      Note = 'sahte paket 3 adım gider' }
    @{ Name = 'Uzun menzil';   Args = '--split 2 --reverse --fake-ttl 8';      Note = 'sahte paket 8 adım gider' }
    @{ Name = 'Sahtesiz';      Args = '--split 2,host --reverse';              Note = 'yalnızca böler, en hafifi' }
    @{ Name = 'Eski sıra';     Args = '--split 2 --reverse --fake-seq';        Note = 'sahte paketin sıra numarası eski' }
    @{ Name = 'Bozuk toplam';  Args = '--split 2 --reverse --fake-checksum';   Note = 'sahte paketin sağlaması bozuk' }
    @{ Name = 'Hepsi birden';  Args = '--split 2,host --reverse --fake-ttl 5 --fake-seq --fake-checksum'; Note = 'bütün teknikler' }
    @{ Name = 'QUIC kapalı';   Args = '--split 2,host --reverse --fake-ttl 5 --fake-seq --fake-checksum --block-quic'; Note = 'bütün teknikler, HTTP3 engellenir' }
)

# Şifreli DNS (DoH) sunucuları. Windows 11 adresi tanır ve sorguları Template'e HTTPS ile gönderir.
$DohProviders = @(
    @{ Name = 'Cloudflare'; V4 = '1.1.1.1', '1.0.0.1'; V6 = '2606:4700:4700::1111', '2606:4700:4700::1001'
       Template = 'https://cloudflare-dns.com/dns-query' }
    @{ Name = 'Google'; V4 = '8.8.8.8', '8.8.4.4'; V6 = '2001:4860:4860::8888', '2001:4860:4860::8844'
       Template = 'https://dns.google/dns-query' }
    @{ Name = 'Quad9'; V4 = '9.9.9.9', '149.112.112.112'; V6 = '2620:fe::fe', '2620:fe::9'
       Template = 'https://dns.quad9.net/dns-query' }
)

# Site kataloğu. Domains: "yalnızca seçili siteler" kapsamında işlenen adlar (alt alan adları dahil).
# Urls: sınanan adresler; bir sitenin açık sayılması için hepsi cevap vermelidir.
$Catalog = @(
    @{ Group = 'Sohbet'; Name = 'Discord'
       Domains = 'discord.com discord.gg discord.media discordapp.com discordapp.net discordcdn.com discord.dev discord.new discord.gift discordstatus.com dis.gd'
       Urls = 'https://discord.com/api/v9/gateway https://gateway.discord.gg/ https://cdn.discordapp.com/' }
    @{ Group = 'Sohbet'; Name = 'WhatsApp'
       Domains = 'whatsapp.com whatsapp.net wa.me'
       Urls = 'https://web.whatsapp.com/ https://static.whatsapp.net/' }
    @{ Group = 'Sohbet'; Name = 'Telegram'
       Domains = 'telegram.org telegram.me t.me'
       Urls = 'https://web.telegram.org/ https://t.me/' }
    @{ Group = 'Sohbet'; Name = 'Signal'
       Domains = 'signal.org'
       Urls = 'https://signal.org/' }
    @{ Group = 'Sosyal'; Name = 'Instagram'
       Domains = 'instagram.com cdninstagram.com'
       Urls = 'https://www.instagram.com/ https://static.cdninstagram.com/' }
    @{ Group = 'Sosyal'; Name = 'X'
       Domains = 'x.com twitter.com twimg.com t.co'
       Urls = 'https://x.com/ https://abs.twimg.com/' }
    @{ Group = 'Sosyal'; Name = 'TikTok'
       Domains = 'tiktok.com tiktokcdn.com tiktokv.com ttwstatic.com'
       Urls = 'https://www.tiktok.com/' }
    @{ Group = 'Sosyal'; Name = 'Reddit'
       Domains = 'reddit.com redd.it redditstatic.com redditmedia.com'
       Urls = 'https://www.reddit.com/ https://www.redditstatic.com/' }
    @{ Group = 'Sosyal'; Name = 'Tumblr'
       Domains = 'tumblr.com'
       Urls = 'https://www.tumblr.com/' }
    @{ Group = 'Sosyal'; Name = 'Bluesky'
       Domains = 'bsky.app bsky.social bsky.network'
       Urls = 'https://bsky.app/' }
    @{ Group = 'Sosyal'; Name = 'Mastodon'
       Domains = 'mastodon.social'
       Urls = 'https://mastodon.social/' }
    @{ Group = 'Oyun'; Name = 'Roblox'
       Domains = 'roblox.com rbxcdn.com rbx.com robloxlabs.com'
       Urls = 'https://www.roblox.com/ https://apis.roblox.com/ https://clientsettings.roblox.com/ https://clientsettingscdn.roblox.com/' }
    @{ Group = 'Oyun'; Name = 'Steam'
       Domains = 'steampowered.com steamcommunity.com steamstatic.com steamcontent.com steamusercontent.com'
       Urls = 'https://store.steampowered.com/ https://steamcommunity.com/ https://api.steampowered.com/' }
    @{ Group = 'Oyun'; Name = 'Epic Games'
       Domains = 'epicgames.com epicgames.dev unrealengine.com fortnite.com'
       Urls = 'https://store.epicgames.com/ https://www.epicgames.com/' }
    @{ Group = 'Oyun'; Name = 'EA'
       Domains = 'ea.com'
       Urls = 'https://www.ea.com/' }
    @{ Group = 'Video ve müzik'; Name = 'YouTube'
       Domains = 'youtube.com youtu.be ytimg.com googlevideo.com youtube-nocookie.com'
       Urls = 'https://www.youtube.com/ https://i.ytimg.com/' }
    @{ Group = 'Video ve müzik'; Name = 'Twitch'
       Domains = 'twitch.tv ttvnw.net jtvnw.net twitchcdn.net'
       Urls = 'https://www.twitch.tv/ https://static.twitchcdn.net/' }
    @{ Group = 'Video ve müzik'; Name = 'Kick'
       Domains = 'kick.com'
       Urls = 'https://kick.com/' }
    @{ Group = 'Video ve müzik'; Name = 'Spotify'
       Domains = 'spotify.com scdn.co spotifycdn.com'
       Urls = 'https://open.spotify.com/' }
    @{ Group = 'Video ve müzik'; Name = 'SoundCloud'
       Domains = 'soundcloud.com sndcdn.com'
       Urls = 'https://soundcloud.com/ https://api-v2.soundcloud.com/' }
    @{ Group = 'Video ve müzik'; Name = 'Vimeo'
       Domains = 'vimeo.com vimeocdn.com'
       Urls = 'https://vimeo.com/' }
    @{ Group = 'Video ve müzik'; Name = 'Dailymotion'
       Domains = 'dailymotion.com dmcdn.net'
       Urls = 'https://www.dailymotion.com/' }
    @{ Group = 'Okuma'; Name = 'Wattpad'
       Domains = 'wattpad.com wattpad.net'
       Urls = 'https://www.wattpad.com/' }
    @{ Group = 'Okuma'; Name = 'AO3'
       Domains = 'archiveofourown.org'
       Urls = 'https://archiveofourown.org/' }
    @{ Group = 'Okuma'; Name = 'Medium'
       Domains = 'medium.com'
       Urls = 'https://medium.com/' }
    @{ Group = 'Okuma'; Name = 'Wikipedia'
       Domains = 'wikipedia.org wikimedia.org'
       Urls = 'https://www.wikipedia.org/' }
    @{ Group = 'Okuma'; Name = 'Archive.org'
       Domains = 'archive.org'
       Urls = 'https://archive.org/' }
    @{ Group = 'Okuma'; Name = 'DW'
       Domains = 'dw.com'
       Urls = 'https://www.dw.com/' }
    @{ Group = 'Okuma'; Name = 'VOA Türkçe'
       Domains = 'voaturkce.com'
       Urls = 'https://www.voaturkce.com/' }
    @{ Group = 'Okuma'; Name = 'DeviantArt'
       Domains = 'deviantart.com deviantart.net'
       Urls = 'https://www.deviantart.com/' }
    @{ Group = 'Araçlar'; Name = 'GitHub'
       Domains = 'github.com githubusercontent.com githubassets.com github.io'
       Urls = 'https://github.com/' }
    @{ Group = 'Araçlar'; Name = 'Imgur'
       Domains = 'imgur.com'
       Urls = 'https://imgur.com/ https://i.imgur.com/' }
    @{ Group = 'Araçlar'; Name = 'Pastebin'
       Domains = 'pastebin.com'
       Urls = 'https://pastebin.com/' }
    @{ Group = 'Araçlar'; Name = 'Proton'
       Domains = 'proton.me protonmail.com protonvpn.com'
       Urls = 'https://proton.me/' }
    @{ Group = 'Araçlar'; Name = 'ChatGPT'
       Domains = 'chatgpt.com openai.com oaistatic.com oaiusercontent.com'
       Urls = 'https://chatgpt.com/' }
    @{ Group = 'Araçlar'; Name = 'Claude'
       Domains = 'claude.ai anthropic.com'
       Urls = 'https://claude.ai/' }
    @{ Group = 'Araçlar'; Name = 'Tor Project'
       Domains = 'torproject.org'
       Urls = 'https://www.torproject.org/' }
)
$DefaultSites = @('Discord', 'Roblox', 'Wattpad')

$script:TestSites = [ordered]@{}   # seçili siteler: ad -> adresler (Update-TestSites doldurur)
$script:SiteState = @{}   # ad -> yanıt süresi (ms), kapalıysa -1

# ---------------------------------------------------------------- Sistem işlemleri

function Get-EnginePath([string]$Name) { Join-Path $InstallDir "engine\$Name" }

# Kurulu koruma: önce bizim hizmet, yoksa devre dışı olmayan eski GoodbyeDPI hizmeti.
function Get-DpiService {
    $all = @(Get-CimInstance Win32_Service -Filter "Name='$ServiceName' OR Name='$OldServiceName'")
    @($all | Where-Object Name -eq $ServiceName) + @($all | Where-Object { $_.Name -eq $OldServiceName -and $_.StartMode -ne 'Disabled' }) |
        Select-Object -First 1
}

function Test-OwnService($Service) { [bool]($Service -and $Service.Name -eq $ServiceName) }

# Eski ve yeni motor farklı WinDivert sürümü taşır. Motor değişirken yüklü sürücü boşaltılır,
# gelen motor kendininkini yükler. Sürücüyü kullanan başka bir program varsa dokunulmaz.
function Clear-Driver {
    if (Get-Process winws, zapret -ErrorAction SilentlyContinue) { return }
    & sc.exe stop WinDivert | Out-Null
}

function Stop-Dpi {
    foreach ($name in $ServiceName, $OldServiceName) {
        if (Get-Service $name -ErrorAction SilentlyContinue) { Stop-Service $name -Force }
    }
    Get-Process visarc, goodbyedpi -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Clear-Driver
    Start-Sleep -Seconds 1
}

function Start-DpiService([string]$Name = $ServiceName) {
    if ($Name -eq $OldServiceName) { Clear-Driver }
    Start-Service $Name
}

# Önceden çalışan hizmeti yeniden başlatır; asıl hatayı gizlememek için kendisi hata fırlatmaz.
function Resume-DpiService($Previous) {
    if (-not $Previous -or $Previous.State -ne 'Running') { return }
    try { Start-DpiService $Previous.Name }
    catch { Write-Line "Hizmet yeniden başlatılamadı: $($_.Exception.Message)" 'Red' }
}

function Remove-DpiService([string]$Name = $ServiceName) {
    if (-not (Get-Service $Name -ErrorAction SilentlyContinue)) { return }
    Stop-Dpi
    & sc.exe delete $Name | Out-Null
    foreach ($i in 1..20) {
        if (-not (Get-Service $Name -ErrorAction SilentlyContinue)) { return }
        Start-Sleep -Milliseconds 500
    }
    throw 'Eski hizmet silinemedi. Hizmetler penceresini kapatıp bilgisayarı yeniden başlatın.'
}

function New-DpiService([string]$CommandLine) {
    New-Service -Name $ServiceName -BinaryPathName $CommandLine -StartupType Automatic -DependsOn BFE `
        -Description 'Erişim engellerini aşar. Yalnızca bağlantıların ilk paketine dokunur.' | Out-Null
    # Motor çökerse Windows yeniden başlatsın.
    & sc.exe failure $ServiceName reset= 3600 actions= restart/5000/restart/5000/restart/60000 | Out-Null
    $reason = 'Hizmet başladı ama hemen kapandı.'
    try { Start-Service $ServiceName } catch { $reason = $_.Exception.Message }
    Start-Sleep -Seconds 2
    if ((Get-Service $ServiceName).Status -ne 'Running') {
        $detail = Get-EngineError
        throw $(if ($detail) { $detail } else { $reason })
    }
}

function Disable-OldService {
    Stop-Dpi
    Set-Service $OldServiceName -StartupType Disabled
}

function Enable-OldService {
    Set-Service $OldServiceName -StartupType Automatic
    Start-DpiService $OldServiceName
}

# Motorun son hatası; sorun yoksa boş.
function Get-EngineError {
    $file = Get-EnginePath 'engine.log'
    if (Test-Path $file) { "$(Get-Content $file -Raw -Encoding UTF8)".Trim() }
}

# Motorun hangi kaynaktan derlendiğini ve derlendikten sonra değişmediğini gösteren iz.
function Get-EngineStamp {
    $exe = Get-EnginePath 'visarc.exe'
    if (Test-Path $exe) { "$((Get-FileHash -LiteralPath (Join-Path $SourceDir 'visarc.cs')).Hash) $((Get-FileHash $exe).Hash)" }
}

# Eksik, değişmiş ya da eskimiş motor dosyalarının adlarını döndürür.
function Get-BadEngineFiles {
    foreach ($entry in $EngineFiles.Keys) {
        $name = Split-Path $entry -Leaf
        $path = Get-EnginePath $name
        if (-not (Test-Path $path) -or (Get-FileHash $path).Hash -ne $EngineFiles[$entry]) { $name }
    }
    $saved = Get-EnginePath 'visarc.stamp'
    $stamp = Get-EngineStamp
    if (-not $stamp -or -not (Test-Path $saved) -or (Get-Content $saved -Raw).Trim() -ne $stamp) { 'visarc.exe' }
}

# Gerekirse sürücüyü indirip doğrular ve motoru derler. Koruma bu sırada çalışmaya devam eder.
# Dosyalar, başka programlar değiştiremesin diye yalnızca yöneticilerin yazabildiği Program Files altındadır.
function Save-Engine {
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { throw 'WinDivert sürücüsü ARM işlemcili Windows''u desteklemiyor.' }
    New-Item -ItemType Directory -Force (Get-EnginePath '') | Out-Null
    $bad = @(Get-BadEngineFiles)
    if ($bad | Where-Object { $_ -ne 'visarc.exe' }) {
        $zip = Get-EnginePath 'windivert.zip'
        Write-Line 'WinDivert sürücüsü resmi GitHub sayfasından indiriliyor (0,4 MB)...' 'DarkGray'
        & curl.exe -sSL --fail --proto '=https' --proto-redir '=https' --max-time 120 -o $zip $EngineUrl
        if ($LASTEXITCODE -ne 0) { throw "WinDivert indirilemedi (curl $LASTEXITCODE). İnternet bağlantısını kontrol edin." }
        if ((Get-FileHash $zip).Hash -ne $EngineZipHash) {
            Remove-Item $zip -Force
            throw 'İndirilen dosya beklenen özetle eşleşmiyor, silindi. Kurulum yapılmadı.'
        }
    }
    if ($bad -contains 'visarc.exe') {
        Write-Line 'Motor derleniyor...' 'DarkGray'
        $csc = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
        if (-not (Test-Path $csc)) { throw 'Windows''un C# derleyicisi (.NET Framework 4) bulunamadı.' }
        $platform = if ([Environment]::Is64BitOperatingSystem) { 'x64' } else { 'x86' }
        $output = & $csc /nologo /optimize+ /target:exe "/platform:$platform" /codepage:65001 /r:System.ServiceProcess.dll `
            "/out:$(Get-EnginePath 'visarc.new.exe')" (Join-Path $SourceDir 'visarc.cs')
        if ($LASTEXITCODE -ne 0) { throw "Motor derlenemedi: $($output | Select-Object -First 1)" }
    }
}

# Hazırlanan dosyaları yerine koyar ve alan adı listesini yazar. Koruma durdurulmuş olmalıdır.
function Copy-DpiFiles {
    $zip = Get-EnginePath 'windivert.zip'
    if (Test-Path $zip) {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [IO.Compression.ZipFile]::OpenRead($zip)
        try {
            foreach ($entry in $archive.Entries) {
                $inner = $entry.FullName.Replace('\', '/') -replace '^[^/]+/', ''
                if ($EngineFiles.Contains($inner)) {
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Get-EnginePath $entry.Name), $true)
                }
            }
        } finally { $archive.Dispose() }
        Remove-Item $zip -Force
    }
    $new = Get-EnginePath 'visarc.new.exe'
    if (Test-Path $new) {
        Move-Item $new (Get-EnginePath 'visarc.exe') -Force
        Set-Content (Get-EnginePath 'visarc.stamp') (Get-EngineStamp) -Encoding Ascii
    }
    $bad = @(Get-BadEngineFiles)
    if ($bad) { throw "Dosyalar kurulamadı: $($bad -join ', '). Antivirüs silmiş olabilir." }
    Save-DomainList
}

# Kullanıcının seçimi. Selected: seçili adlar, Custom: kendi eklediği adresler (adı da odur).
function Get-Selection {
    $selection = [pscustomobject]@{ Selected = $DefaultSites; Custom = @() }
    $file = Join-Path $InstallDir 'selection.json'
    if (Test-Path $file) {
        try {
            $saved = Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json
            $custom = @($saved.Custom | Where-Object { Test-HostName "$_" })
            $known = @($Catalog.Name) + $custom
            $selected = @($saved.Selected | Where-Object { $known -contains $_ })
            if ($selected) { $selection.Selected = $selected; $selection.Custom = $custom }
        } catch { }   # bozuk dosya: varsayılana dön
    }
    $selection
}

function Save-Selection($Selection) {
    New-Item -ItemType Directory -Force $InstallDir | Out-Null
    ConvertTo-Json $Selection | Set-Content (Join-Path $InstallDir 'selection.json') -Encoding UTF8
    Update-TestSites
    Save-DomainList
}

function Test-HostName([string]$Name) {
    $Name -match '^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]$'
}

function Update-TestSites {
    $selection = Get-Selection
    $script:TestSites = [ordered]@{}
    foreach ($site in $Catalog) {
        if ($selection.Selected -contains $site.Name) { $script:TestSites[$site.Name] = $site.Urls -split ' ' }
    }
    foreach ($name in $selection.Custom) {
        if ($selection.Selected -contains $name) { $script:TestSites[$name] = @("https://$name/") }
    }
}

# Motorun okuduğu liste; her zaman seçimden üretilir.
function Save-DomainList {
    $selection = Get-Selection
    $domains = @($Catalog | Where-Object { $selection.Selected -contains $_.Name } | ForEach-Object { $_.Domains -split ' ' }) +
        @($selection.Custom | Where-Object { $selection.Selected -contains $_ } | ForEach-Object { $_ -replace '^www\.', '' })
    Set-Content (Join-Path $InstallDir 'sites.txt') ($domains | Select-Object -Unique) -Encoding Ascii
}

function Start-DpiTest([string]$Arguments) {
    Start-Process -FilePath (Get-EnginePath 'visarc.exe') -ArgumentList $Arguments `
        -WorkingDirectory (Get-EnginePath '') -WindowStyle Hidden -PassThru
}

# curl, sertifikanın iptal listesine ulaşamayınca siteyi kapalı sanıyordu; tarayıcılar bunu engel saymaz.
# Seçenek curl 7.70 ile geldi, eski Windows 10 sürümlerinde yoktur.
$script:CurlOptions = $null
function Get-CurlOptions {
    if ($null -eq $script:CurlOptions) {
        $version = "$(& (Join-Path $env:SystemRoot 'System32\curl.exe') --version | Select-Object -First 1)"
        $script:CurlOptions = if ($version -match '^curl (\d+\.\d+)' -and [version]$Matches[1] -ge [version]'7.70') { '--ssl-revoke-best-effort ' } else { '' }
    }
    $script:CurlOptions
}

# Verilen siteleri aynı anda sınar. ad -> ortalama yanıt süresi (ms), kapalıysa -1.
function Test-SiteMap($Map) {
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    $runs = @(foreach ($name in @($Map.Keys)) {
        $info = New-Object Diagnostics.ProcessStartInfo (Join-Path $env:SystemRoot 'System32\curl.exe')
        $info.Arguments = (Get-CurlOptions) + '-s --max-time 6 -w "%{http_code} %{time_total}\n" ' +
            (@($Map[$name] | ForEach-Object { "-o NUL `"$_`"" }) -join ' ')
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        @{ Name = $name; Count = @($Map[$name]).Count; Process = [Diagnostics.Process]::Start($info) }
    })
    $result = [ordered]@{}
    foreach ($run in $runs) {
        $answers = @($run.Process.StandardOutput.ReadToEnd() -split "`r?`n" | Where-Object { $_ -match '^(?!000)\d{3} ' })
        $run.Process.WaitForExit()
        $run.Process.Dispose()
        if ($answers.Count -lt $run.Count) { $result[$run.Name] = -1; continue }
        $total = 0.0
        foreach ($answer in $answers) { $total += [double]::Parse(($answer -split ' ')[1], [Globalization.CultureInfo]::InvariantCulture) }
        $result[$run.Name] = [int](1000 * $total / $run.Count)
    }
    $result
}

# Seçili siteleri sınar, açılanların adlarını döndürür, yanıt sürelerini saklar.
function Test-Sites {
    $result = Test-SiteMap $script:TestSites
    foreach ($name in $result.Keys) {
        $script:SiteState[$name] = $result[$name]
        if ($result[$name] -ge 0) { $name }
    }
}

function Measure-Ping([string]$Target, [int]$Count = 30) {
    $ping = New-Object System.Net.NetworkInformation.Ping
    $times = @()
    foreach ($i in 1..$Count) {
        try {
            $reply = $ping.Send($Target, 1000)
            if ($reply.Status -eq 'Success') { $times += $reply.RoundtripTime }
        } catch { }
        Start-Sleep -Milliseconds 100
    }
    # Sapma: art arda gelen yanıtlar arasındaki ortalama fark.
    $jitter = 0.0
    for ($i = 1; $i -lt $times.Count; $i++) { $jitter += [math]::Abs($times[$i] - $times[$i - 1]) }
    [pscustomobject]@{
        Average = if ($times.Count) { '{0:0.0}' -f ($times | Measure-Object -Average).Average } else { '-' }
        Jitter  = if ($times.Count -gt 1) { '{0:0.0}' -f ($jitter / ($times.Count - 1)) } else { '-' }
        Loss    = '{0:0}' -f (100 * ($Count - $times.Count) / $Count)
    }
}

function Get-ActiveAdapters {
    @(Get-NetAdapter -Physical | Where-Object Status -eq 'Up')
}

# ---------------------------------------------------------------- Ekran

$Width = 74

function Write-Line([string]$Text = '', [string]$Color = 'Gray') {
    Write-Host "  $Text" -ForegroundColor $Color
}

# Renkli parçalardan tek satır: Write-Parts 'metin','Gray', 'metin2','Green'
function Write-Parts {
    Write-Host '  ' -NoNewline
    for ($i = 0; $i -lt $args.Count; $i += 2) { Write-Host $args[$i] -ForegroundColor $args[$i + 1] -NoNewline }
    Write-Host ''
}

function Write-Rule { Write-Line ([string][char]0x2500 * $Width) 'DarkGray' }

function Write-Title([string]$Title) {
    Clear-Host
    Write-Host ''
    Write-Parts '▌ ' 'Cyan' $Title 'White'
    Write-Rule
    Write-Host ''
}

# Ana ekran: küçük bir durum kutusu, altında kısa bir menü.
$BoxWidth = 48

function Limit-Text([string]$Text, [int]$Length) {
    if ($Text.Length -le $Length) { $Text } else { $Text.Substring(0, $Length - 1) + '…' }
}

function Write-StatusRow {
    Write-Host '  │   ' -ForegroundColor DarkGray -NoNewline
    $length = 0
    for ($i = 0; $i -lt $args.Count; $i += 2) {
        Write-Host $args[$i] -ForegroundColor $args[$i + 1] -NoNewline
        $length += "$($args[$i])".Length
    }
    Write-Host ((' ' * [math]::Max(0, $BoxWidth - 5 - $length)) + '│') -ForegroundColor DarkGray
}

function Show-Header {
    $service = Get-DpiService
    $running = $service -and $service.State -eq 'Running'
    $state = if ($running) { '● açık' } elseif ($service) { '○ durdu' } else { '○ kurulu değil' }
    $color = if ($running) { 'Green' } else { 'Red' }

    Clear-Host
    Write-Host ''
    $title = " visarcdns $Version "
    $fill = $BoxWidth - 6 - $title.Length - $state.Length
    Write-Parts '╭─' 'DarkGray' $title 'White' ('─' * $fill) 'DarkGray' " $state " $color '─╮' 'DarkGray'
    Write-StatusRow
    $names = @($TestSites.Keys)
    $closed = @($names | Where-Object { $null -ne $script:SiteState[$_] -and $script:SiteState[$_] -lt 0 })
    $limit = 8
    if ($names.Count -gt $limit) {
        # Sığmıyorsa önce kapalı olanlar görünsün.
        $names = @($closed) + @($names | Where-Object { $closed -notcontains $_ }) | Select-Object -First $limit
    }
    foreach ($name in $names) {
        $time = $script:SiteState[$name]
        $label = (Limit-Text $name 18).PadRight(20)
        if ($null -eq $time) { Write-StatusRow $label 'Gray' '○ sınanmadı' 'DarkGray' }
        elseif ($time -lt 0) { Write-StatusRow $label 'White' '× kapalı' 'Red' }
        else { Write-StatusRow $label 'White' '● açık'.PadRight(11) 'Green' "$time ms".PadLeft(7) 'DarkGray' }
    }
    if ($TestSites.Count -gt $limit) {
        Write-StatusRow "ve $($TestSites.Count - $limit) site daha, toplam $($closed.Count) kapalı" 'DarkGray'
    }
    Write-StatusRow
    $summary = 'henüz kurulum yok'
    $own = Test-OwnService $service
    if ($own) {
        $method = Get-ServiceMethod $service
        $name = if ($method) { $method.Name } else { 'özel ayar' }
        $scope = if ($service.PathName -match ' --all$') { 'bütün siteler' } else { 'seçili siteler' }
        $summary = "$name · $scope"
    } elseif ($service) { $summary = 'eski motor: GoodbyeDPI' }
    Write-StatusRow $summary 'DarkGray'
    $doh = Get-ActiveDoh
    if ($doh) { Write-StatusRow "şifreli DNS: $doh" 'DarkGray' }
    if (Test-WatchEnabled) { Write-StatusRow 'otomatik onarım açık' 'DarkGray' }
    Write-Line ('╰' + ('─' * ($BoxWidth - 2)) + '╯') 'DarkGray'
    if ($service -and -not $own) {
        Write-Line ' Koruma eski motorla çalışıyor. İlk seçenek visarcdns motorunu dener.' 'Yellow'
    } elseif ($own -and (Get-BadEngineFiles)) {
        Write-Line ' Motor dosyaları eski ya da eksik. İlk seçenek yeniler.' 'Yellow'
    } elseif ($running -and $closed) {
        Write-Line ' Kapalı site var. İlk seçenek daha iyi bir yöntem arar.' 'Yellow'
    }
    $new = Get-NewVersion
    if ($new) { Write-Line " Yeni sürüm var: $new. Ayarlar > Sürüm ve güncelleme." 'Cyan' }
    Write-Host ''
}

# Seçilen öğenin MainMenu sırasını, çıkış için -1 döndürür.
function Show-Home([int]$Start = 0) {
    $index = $Start
    $top = $null
    while ($true) {
        $redraw = $null -ne $top
        if ($redraw) { try { [Console]::SetCursorPosition(0, $top) } catch { $redraw = $false } }
        if (-not $redraw) {
            Show-Header
            try { $top = [Console]::CursorTop } catch { $top = $null }
        }
        for ($i = 0; $i -lt $MainMenu.Count; $i++) {
            if ($i -eq $index) { Write-Parts '  › ' 'Cyan' $MainMenu[$i].Text.PadRight(30) 'Cyan' }
            else { Write-Parts '    ' 'Gray' $MainMenu[$i].Text.PadRight(30) 'Gray' }
        }
        Write-Host ''
        Write-Line '  ↑↓ gez    enter seç    esc çıkış' 'DarkGray'

        $key = Read-Key
        switch ($key.Key) {
            'UpArrow'   { $index = ($index + $MainMenu.Count - 1) % $MainMenu.Count }
            'DownArrow' { $index = ($index + 1) % $MainMenu.Count }
            'Enter'     { return $index }
            'Escape'    { return -1 }
        }
    }
}

function Read-Key { [Console]::ReadKey($true) }

# Uzun işlem sırasında basılan tuşlar sonraki soruyu yanıtlamasın.
function Clear-KeyBuffer {
    try { while ([Console]::KeyAvailable) { [Console]::ReadKey($true) | Out-Null } } catch { }
}

# Alt ekranlardaki liste. Items: @{ Key; Text }
# Seçilen öğenin sırasını, Esc ile -1 döndürür.
function Select-Item($Items, [int]$Start = 0, [scriptblock]$Header) {
    $index = $Start
    $visible = 18   # uzun listede seçili satır pencerede kalsın
    while ($true) {
        & $Header
        $first = [math]::Max(0, [math]::Min($index - 9, $Items.Count - $visible))
        $last = [math]::Min($Items.Count, $first + $visible) - 1
        for ($i = $first; $i -le $last; $i++) {
            $item = $Items[$i]
            if ($i -eq $index) { Write-Parts '▌ ' 'Cyan' "$($item.Key)  " 'Cyan' $item.Text 'White' }
            else { Write-Parts '  ' 'Gray' "$($item.Key)  " 'DarkGray' $item.Text 'Gray' }
        }
        if ($Items.Count -gt $visible) { Write-Line "  $($index + 1) / $($Items.Count)" 'DarkGray' }
        Write-Host ''
        Write-Parts '↑ ↓ ' 'White' 'gez    ' 'DarkGray' 'Enter ' 'White' 'seç    ' 'DarkGray' 'Esc ' 'White' 'geri' 'DarkGray'

        $key = Read-Key
        switch ($key.Key) {
            'UpArrow'   { $index = ($index + $Items.Count - 1) % $Items.Count }
            'DownArrow' { $index = ($index + 1) % $Items.Count }
            'Enter'     { return $index }
            'Escape'    { return -1 }
            default {
                for ($i = 0; $i -lt $Items.Count; $i++) {
                    $shortcut = "$($Items[$i].Key)".Trim()
                    if ($shortcut -and $shortcut -eq "$($key.KeyChar)") { return $i }
                }
            }
        }
    }
}

# Başlığı olan basit liste; seçilen sırayı ya da -1 döndürür.
function Select-Option([string]$Title, [string[]]$Options, [string]$Note) {
    $items = for ($i = 0; $i -lt $Options.Count; $i++) { @{ Key = $i + 1; Text = $Options[$i] } }
    Select-Item @($items) 0 {
        Write-Title $Title
        if ($Note) { Write-Line $Note 'DarkGray'; Write-Host '' }
    }
}

function Confirm-Action([string]$Question) {
    Write-Host ''
    Write-Line "$Question  (e = evet, başka tuş = hayır)" 'Yellow'
    Clear-KeyBuffer
    return "$((Read-Key).KeyChar)" -eq 'e'
}

function Wait-Key {
    Write-Host ''
    Write-Line 'Devam etmek için bir tuşa basın.' 'DarkGray'
    Clear-KeyBuffer
    Read-Key | Out-Null
}

# ---------------------------------------------------------------- Kurulum

# Sahte paketler her kapsamda yalnızca seçili sitelere gider; --all diğer siteleri de böler.
function Get-MethodArguments($Method, [bool]$ListOnly) {
    "$($Method.Args) --list `"$(Join-Path $InstallDir 'sites.txt')`"$(if (-not $ListOnly) { ' --all' })"
}

# Komutun hangi yönteme ait olduğunu bulur; tanınmıyorsa $null.
function Get-ServiceMethod($Service) {
    if (-not (Test-OwnService $Service) -or $Service.PathName -notmatch 'visarc\.exe"?\s+--service\s+(.*)$') { return }
    $arguments = $Matches[1] -replace '\s+--list.*$', ''
    $Methods | Where-Object { $_.Args -eq $arguments } | Select-Object -First 1
}

function Get-CommandLine([string]$Arguments) {
    "`"$(Get-EnginePath 'visarc.exe')`" --service $Arguments"
}

# Geri dönülecek ayar: bizim hizmetin komutu ya da eski hizmetin kendisi.
function Save-Previous($Service) {
    $text = if (Test-OwnService $Service) { $Service.PathName } else { "service:$OldServiceName" }
    Set-Content (Join-Path $InstallDir 'previous.txt') $text -Encoding UTF8
}

# Kapsam seçimi: $true = yalnızca listedekiler, $false = bütün siteler, $null = henüz seçilmedi.
function Get-SavedScope {
    $file = Join-Path $InstallDir 'scope.txt'
    if (Test-Path $file) { return ((Get-Content $file -Raw).Trim() -eq 'list') }
}

function Save-Scope([string]$CommandLine) {
    $value = if ($CommandLine -match ' --all$') { 'all' } else { 'list' }
    Set-Content (Join-Path $InstallDir 'scope.txt') $value -Encoding Ascii
}

# Hizmeti verilen komutla kurar. Olmazsa önceki hizmeti geri getirir.
function Set-DpiCommand([string]$CommandLine, $Previous) {
    $own = Test-OwnService $Previous
    try {
        if ($Previous -and -not $own) { Disable-OldService }
        Remove-DpiService
        New-DpiService $CommandLine
    } catch {
        if ($own) {
            Write-Line 'Kurulum başarısız, önceki hizmet geri yükleniyor...' 'Yellow'
            Remove-DpiService
            New-DpiService $Previous.PathName
        } else {
            # Yarım kalan hizmet her açılışta hata vermesin.
            try { Remove-DpiService } catch { }
            if ($Previous) {
                Write-Line 'Kurulum başarısız, eski motora dönülüyor...' 'Yellow'
                Enable-OldService
            }
        }
        throw
    }
    Save-Scope $CommandLine
    # Arka plan görevi eski sürümün betiğiyle kalmasın.
    if (Test-WatchEnabled) { Copy-WatchScript }
    # Yeni ayarın hangi siteleri açtığı baştan öğrenilir.
    Save-WatchState ([pscustomobject]@{ Expected = @(); RetryAfter = ''; Paused = $false })
    if ($Previous -and $Previous.PathName -ne $CommandLine) { Save-Previous $Previous }
}

# DNS engeli motorla aşılmaz; şifresiz DNS kullananı uyarır.
function Show-DnsHint {
    if (Get-ActiveDoh) { return }
    Write-Line 'DNS şifresiz. Açılmayan site kalırsa Ayarlar > DNS ayarı''ndan şifreli DNS seçin.' 'Yellow'
}

function Install-Method($Method, [bool]$ListOnly) {
    $previous = Get-DpiService
    $installed = $false
    try {
        Save-Engine
        Stop-Dpi
        Copy-DpiFiles
        Set-DpiCommand (Get-CommandLine (Get-MethodArguments $Method $ListOnly)) $previous
        $installed = $true
    } finally {
        if (-not $installed) { Resume-DpiService $previous }
    }
    Write-Line "Kuruldu: $($Method.Name)" 'Green'
    Show-DnsHint
    Request-Watch
}

# Yöntemleri sırayla dener. Open'dakinden daha çok istenen siteyi açan en iyi yöntemi döndürür.
# Koruma durdurulmuş olmalıdır.
function Search-Methods([bool]$ListOnly, [string[]]$Wanted, [string[]]$Open, [string]$Skip) {
    $result = [pscustomobject]@{ Best = $null; Open = @($Open); Started = 0 }
    foreach ($method in $Methods) {
        if ($method.Name -eq $Skip) { continue }
        Write-Host "  $($method.Name.PadRight(16))" -NoNewline -ForegroundColor White
        $now = @()
        $process = Start-DpiTest (Get-MethodArguments $method $ListOnly)
        try {
            Start-Sleep -Seconds 2
            if (-not $process.HasExited) { $result.Started++; $now = @(Test-Sites | Where-Object { $Wanted -contains $_ }) }
        } finally {
            if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 1 }
        }
        $missing = @($Wanted | Where-Object { $now -notcontains $_ })
        Write-Host "$($now.Count)/$($Wanted.Count) açık".PadRight(12) -NoNewline -ForegroundColor $(if ($missing) { 'Gray' } else { 'Green' })
        Write-Host $(if ($missing) { Limit-Text "kapalı: $($missing -join ', ')" 44 }) -ForegroundColor DarkGray
        if ($now.Count -gt $result.Open.Count) { $result.Best = $method; $result.Open = $now }
        if ($now.Count -eq $Wanted.Count) { break }
    }
    $result
}

function Find-Method([bool]$ListOnly) {
    $previous = Get-DpiService
    $installed = $false
    try {
        Save-Engine
        Stop-Dpi
        Copy-DpiFiles
        Write-Line 'Arama bitene kadar pencereyi kapatmayın, hizmet geçici olarak durduruldu.' 'Yellow'
        Write-Line 'Koruma olmadan sınanıyor...' 'DarkGray'
        $baseline = @(Test-Sites)
        if ($baseline.Count -eq $TestSites.Count) {
            Write-Line 'Tüm siteler koruma olmadan da açılıyor, yöntemler karşılaştırılamaz.' 'Yellow'
            Write-Line 'VPN açıksa kapatıp tekrar deneyin ya da yöntemi elle seçin.'
            return
        }
        $result = Search-Methods $ListOnly @($TestSites.Keys) $baseline
        $best = $result.Best
        $bestOpen = $result.Open
        Write-Host ''
        if (-not $result.Started) {
            Write-Line 'Motor hiç çalışmadı. Antivirüs engelliyor olabilir.' 'Red'
            $detail = Get-EngineError
            if ($detail) { Write-Line "Neden: $detail" 'White' }
            Write-Line 'Ayarlar > Sorun tanılama bölümüne bakın. Kurulu ayarınız değiştirilmedi.'
            return
        }
        if (-not $best) {
            Write-Line 'Hiçbir yöntem ek bir site açamadı. Kurulu ayarınız değiştirilmedi.' 'Red'
            Show-DnsHint
            return
        }
        $closed = @($TestSites.Keys | Where-Object { $bestOpen -notcontains $_ })
        if ($closed) {
            Write-Line "En iyi yöntem $($best.Name), ama şunlar açılmıyor: $($closed -join ', ')" 'Yellow'
            if (-not (Confirm-Action 'Yine de kurulsun mu?')) { return }
        }
        Set-DpiCommand (Get-CommandLine (Get-MethodArguments $best $ListOnly)) $previous
        $installed = $true
        Write-Line "Kuruldu: $($best.Name)" 'Green'
        Show-DnsHint
        Request-Watch
    } finally {
        # Deneme sonuçları ana ekranda kalmasın, kurulu durum yeniden sınansın.
        $script:SiteState.Clear()
        if (-not $installed) { Resume-DpiService $previous }
    }
}

function Restore-Previous {
    $file = Join-Path $InstallDir 'previous.txt'
    $command = if (Test-Path $file) { (Get-Content $file -Encoding UTF8 -Raw).Trim() } else { '' }
    if ($command -eq "service:$OldServiceName" -and (Get-Service $OldServiceName -ErrorAction SilentlyContinue)) {
        Write-Line 'Önceki ayar eski motordu: GoodbyeDPI.' 'White'
        if (-not (Confirm-Action 'Eski motora dönülsün mü?')) { return }
        Remove-DpiService
        Enable-OldService
        Remove-Item $file -Force
    } elseif ($command.StartsWith("`"$(Get-EnginePath 'visarc.exe')`" --service ")) {
        Write-Line $command 'White'
        if (-not (Confirm-Action 'Bu ayara dönülsün mü?')) { return }
        Set-DpiCommand $command (Get-DpiService)
    } else { Write-Line 'Kayıtlı bir önceki ayar yok.' 'Yellow'; return }
    Write-Line 'Önceki ayara dönüldü.' 'Green'
}

function Uninstall-Dpi {
    $old = Get-CimInstance Win32_Service -Filter "Name='$OldServiceName'"
    if (-not (Confirm-Action 'visarcdns hizmeti ve kurulu dosyaları kaldırılsın mı?')) { return }
    # Eski motor da bu klasördeyse onunla birlikte silinmesin ya da sahipsiz hizmet kalmasın.
    $oldInside = $old -and $old.PathName.TrimStart('"').StartsWith("$InstallDir\")
    $keepOld = $old -and (Confirm-Action "Koruma eski motorla (GoodbyeDPI) sürsün mü?$(if ($oldInside) { ' Hayır derseniz o da silinir.' })")
    Disable-Watch
    Remove-DpiService
    Stop-Dpi
    Exit-Lock
    foreach ($name in 'WinDivert', 'WinDivert14') {
        & sc.exe stop $name | Out-Null
        & sc.exe delete $name | Out-Null
    }
    Start-Sleep -Seconds 1
    if ($oldInside -and -not $keepOld) { Remove-DpiService $OldServiceName }
    $folder = if ($oldInside -and $keepOld) { Get-EnginePath '' } else { $InstallDir }
    if (Test-Path $folder) {
        try { Remove-Item $folder -Recurse -Force }
        catch {
            Write-Line 'Hizmet kaldırıldı, ama bazı dosyalar hâlâ kullanımda.' 'Yellow'
            Write-Line "Bilgisayarı yeniden başlatıp şu klasörü silin: $folder"
        }
    }
    if ($keepOld) { Enable-OldService; Write-Line 'Kaldırıldı. Koruma GoodbyeDPI ile sürüyor.' 'Green' }
    else {
        Write-Line 'Kaldırıldı.' 'Green'
        if ($old -and -not $oldInside) { Write-Line "$OldServiceName hizmeti devre dışı duruyor, bu araç onu silmez." 'DarkGray' }
    }
}

# ---------------------------------------------------------------- Otomatik onarım

$WatchTask = 'visarcdns otomatik onarim'
$WatchMinutes = 15
$WatchRetryHours = 6   # çözüm bulunamazsa yeniden aramadan önce beklenen süre

# Expected: kurulu ayarla en az bir kez açıldığı görülen siteler. Yalnızca bunların kapanması arıza sayılır.
# RetryAfter: bu zamana kadar yeni arama yapılmaz. Paused: kullanıcı korumayı bilerek durdurdu.
function Get-WatchState {
    $state = [pscustomobject]@{ Expected = @(); RetryAfter = ''; Paused = $false }
    $file = Join-Path $InstallDir 'watch.json'
    if (Test-Path $file) {
        try {
            $saved = Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json
            $state.Expected = @($saved.Expected | Where-Object { $TestSites.Contains("$_") })
            $state.RetryAfter = "$($saved.RetryAfter)"
            $state.Paused = [bool]$saved.Paused
        } catch { }   # bozuk dosya: baştan öğrenilir
    }
    $state
}

function Save-WatchState($State) {
    ConvertTo-Json $State | Set-Content (Join-Path $InstallDir 'watch.json') -Encoding UTF8
}

function Add-ExpectedSites([string[]]$Open) {
    $state = Get-WatchState
    $all = @(@($state.Expected) + @($Open) | Where-Object { $_ } | Select-Object -Unique)
    if ($all.Count -gt $state.Expected.Count) { $state.Expected = $all; Save-WatchState $state }
}

function Set-Paused([bool]$Paused) {
    if (-not (Test-Path $InstallDir)) { return }
    $state = Get-WatchState
    if ($state.Paused -ne $Paused) { $state.Paused = $Paused; Save-WatchState $state }
}

function Write-WatchLog([string]$Text) {
    $file = Join-Path $InstallDir 'watch.log'
    $lines = @(if (Test-Path $file) { Get-Content $file -Encoding UTF8 -Tail 199 })
    Set-Content $file ($lines + "$(Get-Date -Format 'dd.MM.yyyy HH:mm')  $Text") -Encoding UTF8
}

# DNS bozuksa da doğru sonuç versin diye adla değil IP ile sınar.
function Test-Internet {
    $ping = New-Object System.Net.NetworkInformation.Ping
    foreach ($target in '1.1.1.1', '8.8.8.8', '9.9.9.9') {
        try { if ($ping.Send($target, 2000).Status -eq 'Success') { return $true } } catch { }
    }
    # Bazı ağlar ping'i engeller.
    foreach ($target in '1.1.1.1', '8.8.8.8') {
        $client = New-Object Net.Sockets.TcpClient
        try { if ($client.ConnectAsync($target, 443).Wait(3000)) { return $true } } catch { } finally { $client.Dispose() }
    }
    $false
}

# Menü ile arka plan görevi aynı anda değişiklik yapmasın. Kilit alınırsa $true döndürür.
function Enter-Lock {
    if ($script:Lock) { return $true }
    if (-not (Test-Path $InstallDir)) { return $true }
    try { $script:Lock = [IO.File]::Open((Join-Path $InstallDir 'lock'), 'OpenOrCreate', 'ReadWrite', 'None'); $true }
    catch [IO.IOException] { $false }
}

function Exit-Lock {
    if ($script:Lock) { $script:Lock.Dispose(); $script:Lock = $null }
}

# Onarım görevi SYSTEM olarak, kullanıcının ekranı dışında çalışır. Bildirimi bu yüzden oturum açmış
# kullanıcının yetkisiyle çalışan ikinci bir görev gösterir; metni yalnızca yöneticilerin yazabildiği dosyadan okur.
$NoticeTask = 'visarcdns bildirim'
$NoticeKey = 'HKLM:\SOFTWARE\Classes\AppUserModelId\visarcdns'

function New-NoticeTask {
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$(Join-Path $InstallDir 'visarcdns.ps1')`" -Notify"
    # Destekleniyorsa pencere hiç görünmesin.
    $action = if ([Environment]::OSVersion.Version.Build -ge 17763) {
        New-ScheduledTaskAction -Execute (Join-Path $env:SystemRoot 'System32\conhost.exe') -Argument "--headless `"$powershell`" $arguments"
    } else { New-ScheduledTaskAction -Execute $powershell -Argument $arguments }
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 1)
    # Belirli bir kullanıcı gerekir: görev "Users" grubuna kaydedilince betik başlamıyor, Windows yine de başarılı diyor.
    $user = (Get-CimInstance Win32_ComputerSystem).UserName
    if (-not $user) { $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name }
    New-ScheduledTask -Action $action -Settings $settings -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited) `
        -Description 'Otomatik onarımın sonucunu Windows bildirimi olarak gösterir.'
}

function Register-Notice {
    New-Item $NoticeKey -Force | Out-Null
    Set-ItemProperty $NoticeKey DisplayName 'visarcdns'
    Register-ScheduledTask -TaskName $NoticeTask -InputObject (New-NoticeTask) -Force | Out-Null
}

function Unregister-Notice {
    Unregister-ScheduledTask -TaskName $NoticeTask -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item $NoticeKey -Recurse -Force -ErrorAction SilentlyContinue
}

# Bildirim gösterilemezse onarım bundan etkilenmez. -Once: aynı metin art arda ikinci kez gösterilmez.
function Send-Notice([string]$Title, [string]$Text, [switch]$Once) {
    try {
        $file = Join-Path $InstallDir 'notice.json'
        $json = ConvertTo-Json ([pscustomobject]@{ Title = $Title; Text = $Text })
        if ($Once -and (Test-Path $file) -and (Get-Content $file -Raw -Encoding UTF8).Trim() -eq $json) { return }
        Set-Content $file $json -Encoding UTF8
        Start-ScheduledTask -TaskName $NoticeTask
    } catch { }
}

function Get-NoticeXml {
    $notice = Get-Content (Join-Path $InstallDir 'notice.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $title, $text = $notice.Title, $notice.Text | ForEach-Object { [Security.SecurityElement]::Escape("$_") }
    "<toast><visual><binding template=`"ToastGeneric`"><text>$title</text><text>$text</text></binding></visual></toast>"
}

function Show-Notice {
    [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
    [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime] | Out-Null
    $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
    $xml.LoadXml((Get-NoticeXml))
    $toast = New-Object Windows.UI.Notifications.ToastNotification $xml
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('visarcdns').Show($toast)
    Start-Sleep -Seconds 2   # hemen kapanırsa bildirim kaybolabilir
}

# Arka plan görevinin bir turu.
function Invoke-Watch {
    $service = Get-DpiService
    if (-not (Test-OwnService $service)) { return }
    $state = Get-WatchState

    if ($service.State -ne 'Running') {
        if ($state.Paused) { return }
        # Antivirüsün sildiği dosyalar ya da yarıda kalmış bir arama.
        Save-Engine
        Stop-Dpi
        Copy-DpiFiles
        Start-DpiService
        Write-WatchLog 'Koruma durmuştu, yeniden başlatıldı.'
        return
    }
    Set-Paused $false

    if (-not (Test-Internet)) { return }
    $open = @(Test-Sites)
    Add-ExpectedSites $open
    $expected = @((Get-WatchState).Expected)
    $closed = @($expected | Where-Object { $open -notcontains $_ })
    if (-not $closed) { return }
    if ($state.RetryAfter) {
        $until = [datetime]::MinValue
        $valid = [datetime]::TryParse($state.RetryAfter, [Globalization.CultureInfo]::InvariantCulture, 'RoundtripKind', [ref]$until)
        if ($valid -and (Get-Date) -lt $until) { return }
    }

    # DNS cevap vermiyorsa yöntem aramak işe yaramaz. Şifresiz DNS'e de sormadan geçilmez.
    if (-not (Test-Dns)) {
        Write-WatchLog 'DNS cevap vermiyor. Ayarlar > DNS ayarı bölümünden değiştirin.'
        Send-Notice 'DNS cevap vermiyor' 'visarcdns içinde Ayarlar > DNS ayarı bölümünden başka bir DNS seçin.' -Once
        $state = Get-WatchState
        $state.RetryAfter = (Get-Date).AddHours($WatchRetryHours).ToString('o')
        Save-WatchState $state
        return
    }

    # Anlık kesinti olabilir: korumayı durdurmadan önce bir kez daha bak.
    Start-Sleep -Seconds 45
    if (-not (Test-Internet)) { return }
    $open = @(Test-Sites | Where-Object { $expected -contains $_ })
    $closed = @($expected | Where-Object { $open -notcontains $_ })
    if (-not $closed) { return }

    $current = Get-InstalledMethod
    $listOnly = $service.PathName -notmatch ' --all$'
    Write-WatchLog "Açılmıyor: $($closed -join ', '). Yöntemler deneniyor."
    $installed = $false
    try {
        Save-Engine
        Stop-Dpi
        Copy-DpiFiles
        $result = Search-Methods $listOnly $expected $open $current.Name
        if ($result.Best) {
            Set-DpiCommand (Get-CommandLine (Get-MethodArguments $result.Best $listOnly)) $service
            $installed = $true
            Write-WatchLog "Yeni yöntem: $($result.Best.Name). Açılan: $($result.Open -join ', ')."
            $still = @($expected | Where-Object { $result.Open -notcontains $_ })
            Send-Notice "Yöntem değişti: $($result.Best.Name)" "Açılmayan site vardı: $($closed -join ', '). $(if ($still) { "Hâlâ kapalı: $($still -join ', ')." } else { 'Şimdi hepsi açılıyor.' })"
        } else {
            Write-WatchLog "Daha iyi yöntem yok, ayar değişmedi. $WatchRetryHours saat sonra yeniden denenecek."
            Send-Notice 'Bazı siteler açılmıyor' "$($closed -join ', '). Başka bir yöntem de açamadı, ayarınız değişmedi." -Once
        }
    } finally {
        if (-not $installed) { Resume-DpiService $service }
        # Kalan arıza için aramayı sürekli yinelememek üzere bekle.
        $state = Get-WatchState
        $state.Expected = $expected
        $solved = $installed -and $result.Open.Count -eq $expected.Count
        $state.RetryAfter = if ($solved) { '' } else { (Get-Date).AddHours($WatchRetryHours).ToString('o') }
        Save-WatchState $state
    }
}

function Test-WatchEnabled {
    [bool](Get-ScheduledTask -TaskName $WatchTask -ErrorAction SilentlyContinue)
}

# Görev SYSTEM olarak çalışır; bu yüzden betik yalnızca yöneticilerin yazabildiği klasörden okunur.
function Copy-WatchScript {
    if ($SourceDir -eq $InstallDir) { return }
    foreach ($name in 'visarcdns.ps1', 'visarc.cs') { Copy-Item -LiteralPath (Join-Path $SourceDir $name) (Join-Path $InstallDir $name) -Force }
    try { Register-Notice } catch { Write-Line "Onarım bildirimi kurulamadı: $($_.Exception.Message)" 'Yellow' }
}

function New-WatchTask {
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $script = Join-Path $InstallDir 'visarcdns.ps1'
    $action = New-ScheduledTaskAction -Execute $powershell `
        -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$script`" -Watch"
    $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes($WatchMinutes) `
        -RepetitionInterval (New-TimeSpan -Minutes $WatchMinutes)
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
    $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    New-ScheduledTask -Action $action -Trigger $trigger -Settings $settings -Principal $principal `
        -Description 'Kapanan siteleri fark edip çalışan yönteme geçer.'
}

function Enable-Watch {
    Copy-WatchScript
    Register-ScheduledTask -TaskName $WatchTask -InputObject (New-WatchTask) -Force | Out-Null
    Enter-Lock | Out-Null
    Write-Line "Otomatik onarım açıldı. Siteler $WatchMinutes dakikada bir kontrol edilir." 'Green'
    Send-Notice 'Otomatik onarım açık' 'Yöntem değişirse burada haber verilir.'
}

function Disable-Watch {
    if (-not (Test-WatchEnabled)) { return }
    Stop-ScheduledTask -TaskName $WatchTask -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $WatchTask -Confirm:$false
    Unregister-Notice
}

# Kurulumdan sonra, kapalıysa bir kez önerir.
function Request-Watch {
    if (Test-WatchEnabled) { return }
    if (Confirm-Action 'Otomatik onarım açılsın mı? Bir site kapanırsa yöntemi kendisi değiştirir.') { Enable-Watch }
}

function Show-Watch {
    if (-not (Test-OwnService (Get-DpiService))) {
        Write-Line 'Önce bu araçla kurulum yapın.' 'Yellow'
        return
    }
    $enabled = Test-WatchEnabled
    if ($enabled) { Write-Parts '● açık' 'Green' "   $WatchMinutes dakikada bir kontrol eder" 'DarkGray' }
    else { Write-Parts '○ kapalı' 'Red' }
    $expected = @((Get-WatchState).Expected)
    if ($expected) { Write-Line "İzlenen: $($expected -join ', ')" 'DarkGray' }
    Write-Host ''
    Write-Line 'Son olaylar' 'White'
    $file = Join-Path $InstallDir 'watch.log'
    if (Test-Path $file) { Get-Content $file -Encoding UTF8 -Tail 8 | ForEach-Object { Write-Line $_ } }
    else { Write-Line 'Henüz bir onarım gerekmedi.' 'DarkGray' }
    if ($enabled) {
        if (Confirm-Action 'Otomatik onarım kapatılsın mı?') { Disable-Watch; Write-Line 'Otomatik onarım kapatıldı.' 'Yellow' }
    } elseif (Confirm-Action 'Otomatik onarım açılsın mı?') { Enable-Watch }
}

# ---------------------------------------------------------------- Denetim

function Show-SiteTest {
    Write-Line 'Siteler sınanıyor...' 'DarkGray'
    $open = @(Test-Sites)
    foreach ($name in $TestSites.Keys) {
        if ($open -contains $name) { Write-Parts $name.PadRight(22) 'White' 'açık' 'Green' "    $($script:SiteState[$name]) ms" 'DarkGray' }
        else { Write-Parts $name.PadRight(22) 'White' 'kapalı' 'Red' }
    }
}

function Write-PingTable([string]$Label) {
    foreach ($target in '1.1.1.1', '8.8.8.8') {
        $r = Measure-Ping $target
        $tone = if ($r.Loss -eq '0') { 'Gray' } else { 'Red' }
        Write-Line ('{0,-20}{1,-12}{2,10} ms{3,10} ms{4,8} %' -f $Label, $target, $r.Average, $r.Jitter, $r.Loss) $tone
    }
}

function Compare-Ping {
    $service = Get-DpiService
    $running = $service -and $service.State -eq 'Running'
    Write-Line 'İndirmeleri ve oyunları kapatın. Ölçüm yaklaşık 20 saniye sürer.' 'DarkGray'
    Write-Host ''
    Write-Line ('{0,-20}{1,-12}{2,13}{3,13}{4,10}' -f 'Durum', 'Hedef', 'Ping', 'Sapma', 'Kayıp') 'White'
    if (-not $running) { Write-PingTable 'Koruma kapalı'; return }
    Write-PingTable 'Koruma açık'
    try {
        Stop-Dpi
        Write-PingTable 'Koruma kapalı'
    } finally {
        Resume-DpiService $service
    }
}

function Get-Diagnosis {
    $missing = @(Get-BadEngineFiles)
    if (-not (Test-Path (Get-EnginePath 'visarc.exe'))) { @{ Ok = $false; Text = 'Motor henüz kurulmadı. "Onar / otomatik kur"u seçin.' } }
    elseif ($missing) { @{ Ok = $false; Text = "Eksik ya da değişmiş dosya: $($missing -join ', '). Onarın." } }
    else { @{ Ok = $true; Text = 'Motor dosyaları tam ve özgün.' } }

    $antivirus = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue).displayName
    if ($antivirus -match 'Kaspersky') { @{ Ok = $false; Text = 'Kaspersky kurulu. WinDivert sürücüsünü büyük olasılıkla engeller.' } }
    else { @{ Ok = $true; Text = 'Kaspersky yok.' } }

    $vpn = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and $_.InterfaceDescription -match 'TAP|Wintun|WireGuard|VPN' })
    if ($vpn) { @{ Ok = $false; Text = "Açık VPN bağdaştırıcısı: $($vpn.Name -join ', '). Sonuçları yanıltabilir." } }
    else { @{ Ok = $true; Text = 'Açık VPN bağdaştırıcısı görünmüyor.' } }

    $service = Get-DpiService
    $rivals = @(Get-Process winws, zapret, goodbyedpi -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'goodbyedpi' -or (Test-OwnService $service) } | Select-Object -ExpandProperty Name -Unique)
    if ($rivals) { @{ Ok = $false; Text = "Benzer bir program da çalışıyor: $($rivals -join ', '). Birbirlerini bozabilirler." } }
    else { @{ Ok = $true; Text = 'Çakışan benzer program yok.' } }

    $doh = Get-ActiveDoh
    if (-not (Test-Dns)) { @{ Ok = $false; Text = 'DNS cevap vermiyor. Ayarlar > DNS ayarı bölümünden değiştirin.' } }
    elseif ($doh) { @{ Ok = $true; Text = "DNS çalışıyor ve şifreli ($doh)." } }
    else { @{ Ok = $true; Text = 'DNS çalışıyor, şifresiz.' } }

    if (-not $service) { @{ Ok = $false; Text = 'Hizmet kurulu değil.' } }
    elseif (-not (Test-OwnService $service)) { @{ Ok = $false; Text = 'Koruma eski motorla (GoodbyeDPI) çalışıyor.' } }
    elseif ($service.State -ne 'Running') { @{ Ok = $false; Text = 'Hizmet kurulu ama çalışmıyor.' } }
    else { @{ Ok = $true; Text = 'Hizmet çalışıyor.' } }
    $detail = Get-EngineError
    if ($detail) { @{ Ok = $false; Text = "Motorun son hatası: $detail" } }
}

function Show-Diagnosis {
    $results = @(Get-Diagnosis)
    foreach ($result in $results) {
        if ($result.Ok) { Write-Parts '■ ' 'Green' $result.Text 'Gray' }
        else { Write-Parts '■ ' 'Red' $result.Text 'White' }
    }
    if (Confirm-Action 'Rapor dosyaya kaydedilsin mi?') {
        $service = Get-DpiService
        $report = @("visarcdns $Version tanılama, $(Get-Date -Format 'yyyy-MM-dd HH:mm')") +
            @($results | ForEach-Object { "$(if ($_.Ok) { 'tamam ' } else { 'SORUN ' }) $($_.Text)" }) +
            @("Komut: $($service.PathName)")
        $path = Join-Path $UserDir 'tanilama.txt'
        Set-Content -LiteralPath $path $report -Encoding UTF8
        Write-Line "Kaydedildi: $path" 'Green'
    }
}

# ---------------------------------------------------------------- Güncelleme

# Deponun son yayınının sürümü; yayın yoksa ya da ulaşılamazsa boş.
function Get-LatestVersion {
    if (-not $Repo) { return }
    $target = & curl.exe -s --proto '=https' --max-time 4 -o NUL -w '%{redirect_url}' "https://github.com/$Repo/releases/latest"
    if ("$target" -match '/releases/tag/v?(\d{1,5}\.\d{1,5}\.\d{1,5})$') { $Matches[1] }
}

function Get-UpdateState {
    $state = [pscustomobject]@{ Checked = ''; Latest = '' }
    $file = Join-Path $InstallDir 'update.json'
    if (Test-Path $file) {
        try {
            $saved = Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json
            if ("$($saved.Latest)" -match '^\d{1,5}\.\d{1,5}\.\d{1,5}$') { $state.Latest = $saved.Latest }
            $state.Checked = "$($saved.Checked)"
        } catch { }   # bozuk dosya: yeniden bakılır
    }
    $state
}

# Yeni sürümün numarası, yoksa boş. İnternete bakmaz, son denetimin sonucunu kullanır.
function Get-NewVersion {
    if (-not $Repo) { return }
    $latest = (Get-UpdateState).Latest
    if ($latest -and [version]$latest -gt [version]$Version) { $latest }
}

# Günde en çok bir kez bakar; -Force ile hemen. Ulaşılabildiyse $true döndürür.
function Update-LatestVersion([switch]$Force) {
    if (-not $Repo -or -not (Test-Path $InstallDir)) { return $false }
    $state = Get-UpdateState
    $today = Get-Date -Format 'yyyy-MM-dd'
    if (-not $Force -and $state.Checked -eq $today) { return $true }
    $latest = Get-LatestVersion
    $state.Checked = $today
    if ($latest) { $state.Latest = $latest }
    ConvertTo-Json $state | Set-Content (Join-Path $InstallDir 'update.json') -Encoding UTF8
    [bool]$latest
}

function Show-Update {
    Write-Parts 'Kurulu sürüm: ' 'Gray' $Version 'White'
    if (-not $Repo) { Write-Line 'Proje henüz yayımlanmadı, denetlenecek bir adres yok.' 'DarkGray'; return }
    if (-not (Test-Path $InstallDir)) { Write-Line 'Önce kurulum yapın.' 'Yellow'; return }
    Write-Line 'Denetleniyor...' 'DarkGray'
    if (-not (Update-LatestVersion -Force)) { Write-Line 'Yayın bulunamadı ya da GitHub''a ulaşılamadı.' 'Yellow'; return }
    $new = Get-NewVersion
    if (-not $new) { Write-Line 'En yeni sürümü kullanıyorsunuz.' 'Green'; return }
    Write-Line "Yeni sürüm: $new" 'Green'
    Write-Host ''
    Write-Line "1. ZIP dosyasını indirin: https://github.com/$Repo/releases/latest"
    Write-Line '2. Yeni bir klasöre çıkarıp visarcdns.cmd dosyasını açın.'
    Write-Line '3. Onar / otomatik kur''u seçin. Ayarlarınız korunur.'
}

# ---------------------------------------------------------------- Ayarlar

# Seçimi kaydeder; motor listeyi açılışta okuduğu için korumayı yeniden başlatır.
function Set-Selection($Selection) {
    Save-Selection $Selection
    $script:SiteState.Clear()
    $service = Get-DpiService
    if ((Test-OwnService $service) -and $service.State -eq 'Running') {
        Stop-Dpi
        Start-DpiService
    }
}

# Yazılanı ya da yapıştırılan bağlantıyı sunucu adına çevirir; geçersizse boş döner.
function ConvertTo-HostName([string]$Text) {
    $name = $Text.Trim().ToLowerInvariant() -replace '^[a-z]+://', '' -replace '[/?#:].*$', ''
    if (Test-HostName $name) { $name } else { '' }
}

# Adres katalogdaki bir siteye aitse o sitenin adını döndürür.
function Find-CatalogSite([string]$HostName) {
    foreach ($site in $Catalog) {
        foreach ($domain in $site.Domains -split ' ') {
            if ($HostName -eq $domain -or $HostName.EndsWith(".$domain")) { return $site.Name }
        }
    }
}

function Add-CustomSite($Selection) {
    Write-Title 'Site ekle'
    Write-Line 'Adresi yazın ya da bağlantıyı yapıştırın. Vazgeçmek için boş bırakın.' 'DarkGray'
    Write-Host ''
    try { [Console]::CursorVisible = $true } catch { }
    $text = "$(Read-Host '  Adres')"
    try { [Console]::CursorVisible = $false } catch { }
    if (-not $text.Trim()) { return }
    $name = ConvertTo-HostName $text
    if (-not $name) { Write-Line 'Geçerli bir adres değil. Örnek: site.com' 'Red'; Wait-Key; return }
    $known = Find-CatalogSite $name
    if ($known) { $name = $known }
    elseif ($Selection.Custom -notcontains $name) { $Selection.Custom = @($Selection.Custom) + $name }
    if ($Selection.Selected -notcontains $name) { $Selection.Selected = @($Selection.Selected) + $name }
    Write-Line "Eklendi: $name" 'Green'
    Wait-Key
}

# Tüm kataloğu koruma kapalıyken sınar, açılmayanları seçime ekler.
function Find-BlockedSites($Selection) {
    Write-Title 'Engellileri bul'
    if (-not (Test-Internet)) { Write-Line 'İnternet bağlantısı yok.' 'Red'; Wait-Key; return }
    Write-Line "$($Catalog.Count) site koruma kapalıyken sınanacak. Yaklaşık yarım dakika sürer."
    if (-not (Confirm-Action 'Başlansın mı?')) { return }
    $map = [ordered]@{}
    foreach ($site in $Catalog) { $map[$site.Name] = $site.Urls -split ' ' }
    $service = Get-DpiService
    try {
        Stop-Dpi
        $result = Test-SiteMap $map
        # Anlık hataları ele: kapalı görünenlere bir kez daha bak.
        $again = [ordered]@{}
        foreach ($name in $map.Keys) { if ($result[$name] -lt 0) { $again[$name] = $map[$name] } }
        $blocked = @()
        if ($again.Count) { $second = Test-SiteMap $again; $blocked = @($again.Keys | Where-Object { $second[$_] -lt 0 }) }
    } finally { Resume-DpiService $service }

    Write-Host ''
    if (-not $blocked) { Write-Line 'Katalogdaki bütün siteler bu bağlantıda zaten açılıyor.' 'Green'; Wait-Key; return }
    Write-Line 'Açılmayanlar:' 'White'
    foreach ($name in $blocked) { Write-Parts '  × ' 'Red' $name 'Gray' }
    Write-Line 'Engelli olabilirler ya da site şu an çalışmıyordur.' 'DarkGray'
    $new = @($blocked | Where-Object { $Selection.Selected -notcontains $_ })
    if (-not $new) { Write-Line 'Hepsi zaten seçili.' 'Green'; Wait-Key; return }
    if (Confirm-Action "Seçili olmayan $($new.Count) site eklensin mi?") { $Selection.Selected = @($Selection.Selected) + $new }
}

# Çoklu seçim listesi. Değişiklikler Esc ile çıkarken bir kerede uygulanır.
function Show-SitePicker {
    $selection = Get-Selection
    $before = ConvertTo-Json $selection
    $index = 0
    $visible = 18
    $top = $null
    while ($true) {
        $items = @($Catalog | ForEach-Object { @{ Name = $_.Name; Group = $_.Group } }) +
            @($selection.Custom | ForEach-Object { @{ Name = $_; Group = 'Senin eklediğin'; Custom = $true } })
        $index = [math]::Min($index, $items.Count - 1)
        $redraw = $null -ne $top
        if ($redraw) { try { [Console]::SetCursorPosition(0, $top) } catch { $redraw = $false } }
        if (-not $redraw) {
            Write-Title 'Siteler'
            try { $top = [Console]::CursorTop } catch { $top = $null }
        }
        $first = [math]::Max(0, [math]::Min($index - 9, $items.Count - $visible))
        $last = [math]::Min($items.Count, $first + $visible) - 1
        for ($i = $first; $i -le $last; $i++) {
            $item = $items[$i]
            $on = $selection.Selected -contains $item.Name
            $mark = if ($on) { '[x] ' } else { '[ ] ' }
            $tone = if ($i -eq $index) { 'Cyan' } elseif ($on) { 'White' } else { 'Gray' }
            Write-Parts $(if ($i -eq $index) { '› ' } else { '  ' }) 'Cyan' $mark $(if ($on) { 'Green' } else { 'DarkGray' }) `
                (Limit-Text $item.Name 34).PadRight(36) $tone $item.Group.PadRight(18) 'DarkGray'
        }
        Write-Host ''
        Write-Line "$($selection.Selected.Count) site seçili. Sıra $($index + 1) / $($items.Count)".PadRight($Width) 'DarkGray'
        Write-Line '↑↓ gez   boşluk seç   e site ekle   b engellileri bul   esc kaydet'.PadRight($Width) 'DarkGray'
        $hint = if ($items[$index].Custom) { 'del eklediğin siteyi siler' } else { '' }
        Write-Line $hint.PadRight($Width) 'DarkGray'

        $key = Read-Key
        $name = $items[$index].Name
        $toggle = $false
        switch ($key.Key) {
            'UpArrow'   { $index = ($index + $items.Count - 1) % $items.Count }
            'DownArrow' { $index = ($index + 1) % $items.Count }
            'PageUp'    { $index = [math]::Max(0, $index - $visible) }
            'PageDown'  { $index = [math]::Min($items.Count - 1, $index + $visible) }
            'Spacebar'  { $toggle = $true }
            'Enter'     { $toggle = $true }
            'E'         { Add-CustomSite $selection; $top = $null }
            'B'         { Find-BlockedSites $selection; $top = $null }
            'Delete'    {
                if ($items[$index].Custom) {
                    $selection.Custom = @($selection.Custom | Where-Object { $_ -ne $name })
                    $selection.Selected = @($selection.Selected | Where-Object { $_ -ne $name })
                    $top = $null
                }
            }
            'Escape'    {
                if (-not $selection.Selected) { Write-Line 'En az bir site seçin.' 'Yellow'; Wait-Key; $top = $null }
                else {
                    if ((ConvertTo-Json $selection) -ne $before) { Write-Line 'Kaydediliyor...' 'DarkGray'; Set-Selection $selection }
                    return
                }
            }
        }
        if ($toggle) {
            if ($selection.Selected -contains $name) { $selection.Selected = @($selection.Selected | Where-Object { $_ -ne $name }) }
            else { $selection.Selected = @($selection.Selected) + $name }
        }
    }
}

# ---------------------------------------------------------------- Ayar dosyası

$ShareName = 'visarcdns-ayar.json'

function Export-Settings {
    $service = Get-DpiService
    $method = Get-ServiceMethod $service
    if (-not $method) { Write-Line 'Önce bu araçla kurulum yapın.' 'Yellow'; return }
    $selection = Get-Selection
    $path = Join-Path $UserDir $ShareName
    if ((Test-Path -LiteralPath $path) -and -not (Confirm-Action "$ShareName zaten var. Üzerine yazılsın mı?")) { return }
    [ordered]@{
        Format = 1; Method = $method.Name; Scope = $(if ($service.PathName -match ' --all$') { 'all' } else { 'list' })
        Selected = @($selection.Selected); Custom = @($selection.Custom)
    } | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding UTF8
    Write-Line "Kaydedildi: $path" 'Green'
    Write-Line 'İçinde yalnızca yöntem, kapsam ve site seçimin var. DNS ayarı yok.' 'DarkGray'
    Write-Line 'Arkadaşın dosyayı kendi visarcdns klasörüne koyup "Dosyadan yükle"yi seçsin.' 'DarkGray'
}

# Dosya başkasından gelebilir: komut okunmaz, yalnızca bilinen yöntem adı ve geçerli site adları alınır.
function Read-SettingsFile([string]$Path) {
    $file = Get-Item -LiteralPath $Path
    if ($file.PSIsContainer -or $file.Length -gt 64KB) { throw 'Bu bir visarcdns ayar dosyası değil.' }
    try { $data = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json } catch { throw 'Ayar dosyası bozuk.' }
    if ("$($data.Format)" -ne '1') { throw 'Bu bir visarcdns ayar dosyası değil ya da daha yeni bir sürümle kaydedilmiş.' }
    $method = $Methods | Where-Object { $_.Name -eq "$($data.Method)" } | Select-Object -First 1
    if (-not $method) { throw 'Dosyadaki yöntem bu sürümde yok.' }
    if ("$($data.Scope)" -notin 'all', 'list') { throw 'Dosyadaki kapsam geçersiz.' }
    $custom = @($data.Custom | Where-Object { $_ -is [string] -and $_.Length -le 253 -and (Test-HostName $_) } |
        ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique -First 100)
    $known = @($Catalog.Name) + $custom
    $selected = @($data.Selected | Where-Object { $_ -is [string] -and $known -contains $_ } | Select-Object -Unique)
    if (-not $selected) { throw 'Dosyada geçerli bir site yok.' }
    [pscustomobject]@{
        Method = $method; ListOnly = "$($data.Scope)" -eq 'list'
        Selection = [pscustomobject]@{ Selected = $selected; Custom = $custom }
        Skipped = @($data.Selected).Count - $selected.Count
    }
}

function Import-Settings {
    $path = Join-Path $UserDir $ShareName
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Line "visarcdns klasöründe $ShareName yok." 'DarkGray'
        Write-Line 'Dosyayı pencereye sürükleyin ya da yolunu yazın. Vazgeçmek için boş bırakın.' 'DarkGray'
        try { [Console]::CursorVisible = $true } catch { }
        $path = "$(Read-Host '  Dosya')".Trim().Trim('"')
        try { [Console]::CursorVisible = $false } catch { }
        if (-not $path) { return }
        if (-not (Test-Path -LiteralPath $path)) { Write-Line 'Dosya bulunamadı.' 'Red'; return }
    }
    $new = Read-SettingsFile $path
    $sites = $new.Selection.Selected
    Write-Line "Yöntem: $($new.Method.Name)" 'White'
    Write-Line "Kapsam: $(if ($new.ListOnly) { 'yalnızca seçili siteler' } else { 'bütün siteler' })" 'White'
    Write-Line (Limit-Text "$($sites.Count) site: $($sites -join ', ')" $Width) 'White'
    if ($new.Selection.Custom) { Write-Line (Limit-Text "Katalog dışı: $($new.Selection.Custom -join ', ')" $Width) 'Yellow' }
    if ($new.Skipped -gt 0) { Write-Line "$($new.Skipped) site tanınmadı, atlanacak." 'Yellow' }
    if (-not (Confirm-Action 'Şu anki yöntem ve site seçiminin yerine geçsin mi?')) { return }

    $before = Get-Selection
    Save-Selection $new.Selection
    $script:SiteState.Clear()
    try { Install-Method $new.Method $new.ListOnly }
    catch { Save-Selection $before; throw }
    $open = @(Test-Sites)
    $closed = @($TestSites.Keys | Where-Object { $open -notcontains $_ })
    if ($closed) {
        Write-Line "Senin bağlantında açılmayan: $($closed -join ', ')" 'Yellow'
        Write-Line 'Her bağlantı farklıdır. "Onar / otomatik kur" sana uygun yöntemi arar.'
    } else { Write-Line 'Seçili sitelerin hepsi açılıyor.' 'Green' }
}

function Show-Share {
    $pick = Select-Option 'Ayarı yedekle / paylaş' @('Dosyaya kaydet', 'Dosyadan yükle')
    if ($pick -eq 0) { Invoke-Screen 'Dosyaya kaydet' { Export-Settings } }
    elseif ($pick -eq 1) { Invoke-Screen 'Dosyadan yükle' { Import-Settings } }
}

function Test-DohSupport { [bool](Get-Command Set-DnsClientDohServerAddress -ErrorAction SilentlyContinue) }

# Windows DNS'i gerçekten cevap veriyor mu? Şifresiz geri dönüş kapalıyken bu, DoH'nin çalıştığını da gösterir.
function Test-Dns {
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    foreach ($name in 'www.example.com', 'www.microsoft.com', 'www.wikipedia.org') {
        if (Resolve-DnsName $name -Type A -DnsOnly -QuickTimeout -ErrorAction SilentlyContinue) { return $true }
    }
    $false
}

# Tüm bağlı bağdaştırıcılar şifreli DNS kullanıyorsa sağlayıcının adı, yoksa boş. Sonuç menü boyunca saklanır.
$script:Doh = $null
function Get-ActiveDoh {
    if ($null -eq $script:Doh) { $script:Doh = "$(Find-ActiveDoh)" }
    $script:Doh
}

function Find-ActiveDoh {
    if (-not (Test-DohSupport)) { return }
    $adapters = @(Get-ActiveAdapters)
    if (-not $adapters) { return }
    $encrypted = @(Get-DnsClientDohServerAddress | Where-Object { $_.AutoUpgrade -and -not $_.AllowFallbackToUdp } | ForEach-Object ServerAddress)
    $used = @($adapters | ForEach-Object { (Get-DnsClientServerAddress -InterfaceIndex $_.ifIndex).ServerAddresses } |
        Where-Object { $_ -and $_ -notmatch '^fec0:' })
    if (-not $used -or ($used | Where-Object { $encrypted -notcontains $_ })) { return }
    $provider = $DohProviders | Where-Object { $_.V4 -contains $used[0] -or $_.V6 -contains $used[0] }
    if ($provider) { $provider.Name } else { 'özel sunucu' }
}

# Bağdaştırıcının elle girilmiş DNS adresleri; modemden alıyorsa boş.
function Get-StaticDns($Adapter) {
    foreach ($family in 'Tcpip', 'Tcpip6') {
        $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$family\Parameters\Interfaces\$($Adapter.InterfaceGuid)"
        "$((Get-ItemProperty $key -ErrorAction SilentlyContinue).NameServer)" -split '[,\s]+' | Where-Object { $_ }
    }
}

function Set-AdapterDns($Adapter, [string[]]$Addresses) {
    # Önce sıfırla: yalnızca IPv4 yazılırsa eski IPv6 adresleri kalmasın.
    Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ResetServerAddresses
    if ($Addresses) { Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ServerAddresses $Addresses }
}

function Test-Ipv6($Adapter) {
    [bool](Get-NetRoute -InterfaceIndex $Adapter.ifIndex -DestinationPrefix '::/0' -ErrorAction SilentlyContinue)
}

# Windows'un adres -> DoH tablosu. Geri alabilmek için eski değerleri döndürür.
function Set-DohTable($Provider) {
    $known = @(Get-DnsClientDohServerAddress)
    foreach ($address in $Provider.V4 + $Provider.V6) {
        $entry = $known | Where-Object ServerAddress -eq $address
        $settings = @{ ServerAddress = $address; DohTemplate = $Provider.Template; AllowFallbackToUdp = $false; AutoUpgrade = $true }
        if ($entry) {
            Set-DnsClientDohServerAddress @settings | Out-Null
            @{ ServerAddress = $address; DohTemplate = $entry.DohTemplate; AllowFallbackToUdp = $entry.AllowFallbackToUdp; AutoUpgrade = $entry.AutoUpgrade }
        } else {
            Add-DnsClientDohServerAddress @settings | Out-Null
            @{ ServerAddress = $address; Added = $true }
        }
    }
}

function Undo-DohTable($Entries) {
    foreach ($entry in $Entries) {
        if ($entry.Added) { Remove-DnsClientDohServerAddress -ServerAddress $entry.ServerAddress -Confirm:$false | Out-Null }
        else { Set-DnsClientDohServerAddress @entry | Out-Null }
    }
}

# DNS'i değiştirir, sınar; cevap gelmezse her şeyi eski hâline getirir. Addresses boşsa modemden alınır.
function Switch-Dns([string[]]$V4, [string[]]$V6, $Provider) {
    $adapters = @(Get-ActiveAdapters)
    $old = @($adapters | ForEach-Object { @{ Adapter = $_; Addresses = @(Get-StaticDns $_) } })
    $table = @()
    $done = $false
    try {
        if ($Provider) { $table = @(Set-DohTable $Provider) }
        foreach ($adapter in $adapters) {
            Set-AdapterDns $adapter $(if ($V4 -and (Test-Ipv6 $adapter)) { $V4 + $V6 } else { $V4 })
        }
        Start-Sleep -Seconds 1
        $done = (Test-Dns) -or (Test-Dns)
        if (-not $done) { throw 'Seçilen DNS cevap vermedi.' }
    } finally {
        $script:Doh = $null
        $script:SiteState.Clear()
        if (-not $done) {
            Write-Line 'Eski DNS ayarı geri yükleniyor...' 'Yellow'
            # Tablo önce: eski adres şifreli kullanılmıyorsa öyle kalsın.
            Undo-DohTable $table
            foreach ($item in $old) { Set-AdapterDns $item.Adapter $item.Addresses }
            Clear-DnsClientCache
        }
    }
}

function Set-SystemDns {
    $adapters = @(Get-ActiveAdapters)
    if (-not $adapters) { Write-Title 'DNS ayarı'; Write-Line 'Bağlı bir ağ bağdaştırıcısı bulunamadı.' 'Yellow'; Wait-Key; return }
    $current = @($adapters | ForEach-Object { (Get-DnsClientServerAddress -InterfaceIndex $_.ifIndex -AddressFamily IPv4).ServerAddresses }) -join ', '
    $doh = Get-ActiveDoh
    $choices = @(
        if (Test-DohSupport) { foreach ($p in $DohProviders) { @{ Text = "$($p.Name), şifreli"; V4 = $p.V4; V6 = $p.V6; Provider = $p } } }
        else { @{ Text = 'Cloudflare, şifresiz'; V4 = $DohProviders[0].V4; V6 = $DohProviders[0].V6 } }
        @{ Text = 'Yandex, şifresiz'; V4 = '77.88.8.8', '77.88.8.1'; V6 = '2a02:6b8::feed:0ff', '2a02:6b8:0:1::feed:0ff' }
        @{ Text = 'Otomatik (modemden al), şifresiz' }
    )
    $note = "Şu an: $current$(if ($doh) { " (şifreli, $doh)" } else { ' (şifresiz)' })"
    if (-not (Test-DohSupport)) { $note += '. Şifreli DNS için Windows 11 gerekir.' }
    $pick = Select-Option 'DNS ayarı' @($choices | ForEach-Object { $_.Text }) $note
    if ($pick -lt 0) { return }
    $choice = $choices[$pick]
    Invoke-Screen 'DNS ayarı' {
        Write-Line "$($choice.Text)  ($($adapters.Name -join ', '))" 'White'
        if ($choice.Provider) {
            Write-Line 'Sunucuya ulaşılamazsa şifresiz DNS''e geçilmez, siteler açılmaz.' 'DarkGray'
            Write-Line 'Otel ve kafe gibi giriş sayfalı ağlarda "Otomatik"e dönmeniz gerekebilir.' 'DarkGray'
        }
        if (-not (Confirm-Action 'Windows DNS ayarı değiştirilsin mi?')) { return }
        Write-Line 'Değiştiriliyor ve sınanıyor...' 'DarkGray'
        Switch-Dns $choice.V4 $choice.V6 $choice.Provider
        Write-Line "DNS değiştirildi ve cevap veriyor: $($choice.Text)" 'Green'
    }
}

function Switch-Service {
    $service = Get-DpiService
    if (-not $service) { Write-Line 'Hizmet kurulu değil.' 'Yellow'; return }
    if ($service.State -eq 'Running') { Set-Paused $true; Stop-Dpi; Write-Line 'Durduruldu. Bilgisayar açılınca yeniden başlar.' 'Yellow' }
    else { Start-DpiService $service.Name; Set-Paused $false; Write-Line 'Başlatıldı.' 'Green' }
    $script:SiteState.Clear()
}

# ---------------------------------------------------------------- Ana menü

$MainMenu = @(
    @{ Id = 'auto';     Text = 'Onar / otomatik kur' }
    @{ Id = 'test';     Text = 'Siteleri sına' }
    @{ Id = 'sites';    Text = 'Siteleri seç' }
    @{ Id = 'ping';     Text = 'Ping ölç' }
    @{ Id = 'settings'; Text = 'Ayarlar…' }
)

$SettingsMenu = @(
    @{ Key = 1; Id = 'method';    Text = 'Yöntemi kendim seçeyim' }
    @{ Key = 2; Id = 'watch';     Text = 'Otomatik onarım' }
    @{ Key = 3; Id = 'scope';     Text = 'Kapsam (seçili siteler / bütün siteler)' }
    @{ Key = 4; Id = 'dns';       Text = 'DNS ayarı' }
    @{ Key = 5; Id = 'previous';  Text = 'Önceki ayara dön' }
    @{ Key = 6; Id = 'diag';      Text = 'Sorun tanılama' }
    @{ Key = 7; Id = 'toggle';    Text = 'Hizmeti durdur / başlat' }
    @{ Key = 8; Id = 'share';     Text = 'Ayarı yedekle / paylaş' }
    @{ Key = 9; Id = 'update';    Text = 'Sürüm ve güncelleme' }
    @{ Key = 0; Id = 'uninstall'; Text = 'Kaldır' }
)

# Kayıtlı seçim varsa sormaz. -Ask ile her zaman sorar.
function Read-Scope([switch]$Ask) {
    $saved = Get-SavedScope
    if (-not $Ask -and $null -ne $saved) { return $saved }
    $choice = Select-Option 'Kapsam' @('Yalnızca seçili siteler (önerilen)', 'Bütün siteler (seçili olmayanlara hafif uygulanır)') 'Seçiminiz hatırlanır. Sonradan Ayarlar''dan değiştirebilirsiniz.'
    if ($choice -ge 0) { return ($choice -eq 0) }
}

function Get-InstalledMethod { Get-ServiceMethod (Get-DpiService) }

# Kurulu yöntemi koruyup yalnızca kapsamı değiştirir.
function Edit-Scope {
    $method = Get-InstalledMethod
    if (-not $method) {
        Write-Title 'Kapsam'
        Write-Line 'Önce kurulum yapın.' 'Yellow'
        Wait-Key
        return
    }
    $scope = Read-Scope -Ask
    if ($null -ne $scope) { $script:SiteState.Clear(); Invoke-Screen 'Kapsam' { Install-Method $method $scope } }
}

# Bir işi kendi ekranında çalıştırır, hatayı gösterir, tuş bekler.
function Invoke-Screen([string]$Title, [scriptblock]$Action) {
    Write-Title $Title
    try { & $Action }
    catch { Write-Line "Hata: $($_.Exception.Message)" 'Red' }
    Wait-Key
}

function Invoke-Action([string]$Id) {
    switch ($Id) {
        'auto' {
            $scope = Read-Scope
            if ($null -ne $scope) { Invoke-Screen 'Yöntem aranıyor' { Find-Method $scope } }
        }
        'test' { Invoke-Screen 'Site testi' { Show-SiteTest } }
        'ping' { Invoke-Screen 'Ping ve paket kaybı' { Compare-Ping } }
        'method' {
            $names = @($Methods | ForEach-Object { "$($_.Name.PadRight(15))$($_.Note)" })
            $pick = Select-Option 'Yöntem seç' $names
            if ($pick -lt 0) { return }
            $scope = Read-Scope
            if ($null -ne $scope) { $script:SiteState.Clear(); Invoke-Screen 'Kurulum' { Install-Method $Methods[$pick] $scope } }
        }
        'previous'  { $script:SiteState.Clear(); Invoke-Screen 'Önceki ayar' { Restore-Previous } }
        'diag'      { Invoke-Screen 'Sorun tanılama' { Show-Diagnosis } }
        'watch'     { Invoke-Screen 'Otomatik onarım' { Show-Watch } }
        'scope'     { Edit-Scope }
        'sites'     { Show-SitePicker }
        'dns'       { Set-SystemDns }
        'toggle'    { Invoke-Screen 'Hizmet' { Switch-Service } }
        'share'     { Show-Share }
        'update'    { Invoke-Screen 'Sürüm ve güncelleme' { Show-Update } }
        'uninstall' { $script:SiteState.Clear(); Invoke-Screen 'Kaldır' { Uninstall-Dpi } }
    }
}

function Show-Settings {
    $selected = 0
    while ($true) {
        $choice = Select-Item $SettingsMenu $selected { Write-Title 'Ayarlar' }
        if ($choice -lt 0) { return }
        $selected = $choice
        Invoke-Action $SettingsMenu[$choice].Id
    }
}

function Show-Menu {
    $selected = 0
    while ($true) {
        if (-not $script:SiteState.Count) {
            Write-Title 'visarcdns'
            Write-Line 'Siteler sınanıyor...' 'DarkGray'
            Update-LatestVersion | Out-Null
            $open = @(Test-Sites)
            $service = Get-DpiService
            if ((Test-OwnService $service) -and $service.State -eq 'Running') { Add-ExpectedSites $open }
        }
        $choice = Show-Home $selected
        if ($choice -lt 0) { return }
        $selected = $choice
        try {
            if ($MainMenu[$choice].Id -eq 'settings') { Show-Settings }
            else { Invoke-Action $MainMenu[$choice].Id }
        } catch {
            Write-Line "Hata: $($_.Exception.Message)" 'Red'
            Wait-Key
        }
    }
}

Update-TestSites

# Dosya noktayla yüklenirse (sınama için) menü açılmaz.
if ($MyInvocation.InvocationName -eq '.') { return }

if ($Notify) {
    try { Show-Notice } catch { }
    return
}

if ($Watch) {
    if (-not (Enter-Lock)) { return }   # menü açık
    try { Invoke-Watch }
    catch { Write-WatchLog "Hata: $($_.Exception.Message)" }
    finally { Exit-Lock }
    return
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Write-Line 'Yönetici izni gerekiyor. visarcdns.cmd dosyasını kullanın.' 'Red'
    Wait-Key
    return
}

$raw = $Host.UI.RawUI
try {
    $raw.WindowTitle = 'visarcdns'
    $raw.BackgroundColor = 'Black'
    $size = $raw.BufferSize; $size.Height = 1000; $raw.BufferSize = $size
    [Console]::CursorVisible = $false
} catch { }

if (-not (Enter-Lock)) {
    Write-Line 'Aracın başka bir penceresi açık ya da otomatik onarım çalışıyor. Bekleniyor...' 'Yellow'
    while (-not (Enter-Lock)) { Start-Sleep -Seconds 2 }
}
try {
    if (Test-WatchEnabled) { Copy-WatchScript }
    Show-Menu
    Clear-Host
} finally { Exit-Lock }
