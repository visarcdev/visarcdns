# Motorun paket mantigini surucu ve yonetici izni olmadan sinar. run.ps1 cagirir.
# Saglama toplamlarini ve suzgecleri motorun kendisi degil, WinDivert'in kendi islevleri dogrular.
param([string]$EngineDir)

[Reflection.Assembly]::Load([IO.File]::ReadAllBytes((Join-Path $EngineDir 'visarc.exe'))) | Out-Null
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class Lab {
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] public static extern IntPtr LoadLibrary(string path);
    [DllImport("WinDivert.dll", CallingConvention = CallingConvention.Cdecl)]
    static extern bool WinDivertHelperCalcChecksums([In, Out] byte[] p, uint n, byte[] address, ulong flags);
    [DllImport("WinDivert.dll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    static extern bool WinDivertHelperCompileFilter(string f, int layer, IntPtr o, uint n, out IntPtr error, out uint at);
    [DllImport("WinDivert.dll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    static extern bool WinDivertHelperEvalFilter(string f, byte[] p, uint n, byte[] address);

    [DllImport("kernel32")] static extern bool FreeLibrary(IntPtr h);
    public static void Unload(IntPtr h) { for (int i = 0; i < 50 && FreeLibrary(h); i++) { } }   // klasor silinebilsin

    static void P16(byte[] b, int i, int v) { b[i] = (byte)(v >> 8); b[i + 1] = (byte)v; }
    static int U16(byte[] b, int i) { return b[i] << 8 | b[i + 1]; }
    static uint U32(byte[] b, int i) { return (uint)(U16(b, i) << 16 | U16(b, i + 2)); }

    // 12 baytlik TCP secenegi (zaman damgasi) de tasir; korundugu sinanir.
    public static byte[] Packet(byte[] data, bool v6, bool udp, int port, int flags, bool inbound) {
        int ip = v6 ? 40 : 20, head = udp ? 8 : 32;
        byte[] p = new byte[ip + head + data.Length];
        if (v6) { p[0] = 0x60; P16(p, 4, head + data.Length); p[6] = (byte)(udp ? 17 : 6); p[7] = 64; p[8] = 0x20; p[23] = 1; p[24] = 0x20; p[39] = 9; }
        else { p[0] = 0x45; P16(p, 2, p.Length); P16(p, 4, 65535); p[6] = 0x40; p[8] = 64; p[9] = (byte)(udp ? 17 : 6);
               p[12] = 10; p[15] = 2; p[16] = 93; p[17] = 184; p[19] = 34; }
        P16(p, ip, inbound ? port : 50000); P16(p, ip + 2, inbound ? 50000 : port);
        if (udp) P16(p, ip + 4, 8 + data.Length);
        else { P16(p, ip + 4, 0xffff); P16(p, ip + 6, 0xff00); p[ip + 11] = 7; p[ip + 12] = 0x80; p[ip + 13] = (byte)flags; P16(p, ip + 14, 1024);
               p[ip + 20] = 1; p[ip + 21] = 1; p[ip + 22] = 8; p[ip + 23] = 10; p[ip + 27] = 5; }
        data.CopyTo(p, ip + head);
        WinDivertHelperCalcChecksums(p, (uint)p.Length, null, 0);
        return p;
    }

    public static byte[] Hello(string host, int hostAfter, int total) {
        List<byte> e = new List<byte>(), r = new List<byte>();
        Action<int> a16 = null;
        List<byte> t = e; a16 = delegate(int v) { t.Add((byte)(v >> 8)); t.Add((byte)v); };
        if (hostAfter > 0) { a16(0x3333); a16(hostAfter); e.AddRange(new byte[hostAfter]); }
        if (host != null) { a16(0); a16(host.Length + 5); a16(host.Length + 3); e.Add(0); a16(host.Length); e.AddRange(Encoding.ASCII.GetBytes(host)); }
        int pad = Math.Max(0, total - 87 - e.Count); a16(21); a16(pad); e.AddRange(new byte[pad]);
        t = r; int body = 2 + 32 + 33 + 4 + 2 + 2 + e.Count;
        r.Add(0x16); r.Add(3); r.Add(1); a16(body + 4); r.Add(1); r.Add(0); a16(body); r.Add(3); r.Add(3);
        r.AddRange(new byte[32]); r.Add(32); r.AddRange(new byte[32]); a16(2); a16(0x1301); r.Add(1); r.Add(0); a16(e.Count); r.AddRange(e);
        return r.ToArray();
    }

    public static bool SumsOk(byte[] p) {
        byte[] c = (byte[])p.Clone();
        WinDivertHelperCalcChecksums(c, (uint)c.Length, null, 0);
        for (int i = 0; i < p.Length; i++) if (p[i] != c[i]) return false;
        return true;
    }

    // Sunucu gibi davranir: ulasamayan, toplami bozuk ya da penceresi disindaki paketleri atar, kalani siraya dizer.
    public static byte[] Server(byte[] original, IList<byte[]> sent, int hops) {
        int ip = (original[0] >> 4) == 6 ? 40 : 20; bool v6 = ip == 40;
        uint first = U32(original, ip + 4);
        SortedDictionary<uint, byte[]> got = new SortedDictionary<uint, byte[]>();
        foreach (byte[] p in sent) {
            if (p[v6 ? 7 : 8] <= hops || !SumsOk(p)) continue;
            uint at = unchecked(U32(p, ip + 4) - first);
            if (at > 100000) continue;
            for (int i = 0; i < 12; i++) if (p[ip + 20 + i] != original[ip + 20 + i]) throw new Exception("TCP secenekleri degisti");
            byte[] d = new byte[p.Length - ip - 32]; Array.Copy(p, ip + 32, d, 0, d.Length);
            if (got.ContainsKey(at)) throw new Exception("cakisan veri");
            got[at] = d;
        }
        List<byte> all = new List<byte>();
        foreach (KeyValuePair<uint, byte[]> k in got) { if (k.Key != all.Count) throw new Exception("bosluk"); all.AddRange(k.Value); }
        return all.ToArray();
    }

    public static string Compile(string f) {
        IntPtr e; uint at;
        return WinDivertHelperCompileFilter(f, 0, IntPtr.Zero, 0, out e, out at) ? "" : Marshal.PtrToStringAnsi(e) + " @" + at;
    }
    public static bool Match(string f, byte[] p, bool outbound) {
        byte[] a = new byte[80]; if (outbound) a[10] |= 2; if ((p[0] >> 4) == 6) a[10] |= 16;
        return WinDivertHelperEvalFilter(f, p, (uint)p.Length, a);
    }
    public static bool Same(byte[] a, byte[] b) { return Convert.ToBase64String(a) == Convert.ToBase64String(b); }
    public static bool Contains(byte[] p, string s) { return Encoding.ASCII.GetString(p).Contains(s); }
    public static byte[][] Broken(int count) {
        Random r = new Random(7);
        byte[][] all = new byte[count][];
        for (int i = 0; i < count; i++) {
            byte[] p = Packet(Hello("cdn.discord.com", i % 90, 400), i % 2 == 0, false, 443, 0x18, false);
            for (int k = 0; k < 12; k++) p[r.Next(p.Length)] = (byte)r.Next(256);
            all[i] = p;
        }
        return all;
    }
}
'@
$loaded = [Lab]::LoadLibrary((Join-Path $EngineDir 'WinDivert.dll'))
Ok 'motor: WinDivert.dll yukleniyor' ($loaded -ne [IntPtr]::Zero)

function Options([string]$Text, [string[]]$Hosts) {
    $o = [Visarc.Options]::Parse([string[]]($Text -split ' '))
    if ($Hosts) { $o.Hosts = [Visarc.Options]::ReadHosts($Hosts) }
    $o
}
function Shape($Packet, $Options, [int]$Hops = -1) { , [Visarc.Shaper]::Shape($Packet, $Packet.Length, $Options, $Hops) }
function Body($Packet, [int]$Ip) { , [byte[]]$Packet[($Ip + 32)..($Packet.Length - 1)] }

# --- her yontem, IPv4 ve IPv6, kucuk ve buyuk paket: sunucu her zaman asil veriyi gormeli
$badCases = @()
foreach ($method in $Methods) {
    $o = Options $method.Args
    foreach ($v6 in $false, $true) {
        $ip = if ($v6) { 40 } else { 20 }
        $hello = [Lab]::Hello('gateway.discord.gg', 30, 517)
        $large = [Lab]::Hello('gateway.discord.gg', 1500, 1900)
        $http = [Text.Encoding]::ASCII.GetBytes("GET /a HTTP/1.1`r`nAccept: */*`r`nHost: www.ornek.com`r`n`r`n")
        foreach ($case in @($hello, 443), @($large, 443), @($http, 80)) {
            $packet = [Lab]::Packet($case[0], $v6, $false, $case[1], 0x18, $false)
            $sent = Shape $packet $o 14
            $seen = [Lab]::Server($packet, $sent, 14)
            $whole = @($sent | Where-Object { [Lab]::SumsOk($_) -and $_[$(if ($v6) { 7 } else { 8 })] -gt 14 -and [Lab]::Contains($_, $(if ($case[1] -eq 80) { 'www.ornek.com' } else { 'gateway.discord.gg' })) })
            $tooBig = @($sent | Where-Object { $_.Length -gt 1500 })
            if (-not [Lab]::Same($seen, $case[0]) -or $tooBig -or ($method.Args -match 'host' -and $whole)) { $badCases += "$($method.Name) v6=$v6 $($case[0].Length)" }
        }
    }
}
Ok "motor: $($Methods.Count) yontemde veri eksiksiz ulasiyor $badCases" (-not $badCases)

# --- ayrintilar
$hello = [Lab]::Hello('cdn.discordapp.com', 0, 517)
$packet = [Lab]::Packet($hello, $false, $false, 443, 0x18, $false)
$sent = Shape $packet (Options '--split 2 --reverse --fake-ttl 5') 14
Ok 'motor: once sahte, sonra ters sirali iki parca' ($sent.Count -eq 3 -and $sent[0][8] -eq 5 -and $sent[2].Length -eq 54)
Ok 'motor: sahte paket baska site adi tasir' ([Lab]::Contains($sent[0], 'www.w3.org') -and -not [Lab]::Contains($sent[0], 'discord') -and [Lab]::SumsOk($sent[0]))
$span = [Visarc.Payload]::FindTlsHost([Visarc.Payload]::DecoyTls, 0, 517)
Ok 'motor: sahte el sikisma duzgun bicimli' ([Visarc.Payload]::DecoyTls.Length -eq 517 -and $span.Length -eq 10 -and -not [Visarc.Payload]::IsPartialHello([Visarc.Payload]::DecoyTls, 0, 517))
Ok 'motor: PSH yalnizca son parcada' (($sent[1][33] -band 8) -and -not ($sent[2][33] -band 8))
Ok 'motor: parcalarin IPv4 kimlikleri farkli' (($sent[1][4] * 256 + $sent[1][5]) -ne ($sent[2][4] * 256 + $sent[2][5]))
$o = Options '--split 2 --fake-ttl 8'
Ok 'motor: yakin sunucuda sahte paketin menzili kisalir' ((Shape $packet $o 6)[0][8] -eq 5 -and (Shape $packet $o 1).Count -eq 2 -and (Shape $packet $o -1)[0][8] -eq 8)
$sent = Shape $packet (Options '--split host --fake-checksum --fake-seq')
Ok 'motor: ad ikiye bolunur, bozuk paketler ayirt edilir' ($sent.Count -eq 4 -and [Lab]::SumsOk($sent[0]) -and -not [Lab]::SumsOk($sent[1]))

$o = Options '--split 2 --reverse' @('discordapp.com', 'roblox.com')
Ok 'motor: listedeki sitenin alt adi islenir' ((Shape $packet $o).Count -eq 2)
function Other([string]$Name, [int]$After = 0, [int]$Total = 400) { , [Lab]::Packet([Lab]::Hello($Name, $After, $Total), $false, $false, 443, 0x18, $false) }
Ok 'motor: listede olmayana dokunulmaz' ($null -eq (Shape (Other 'example.com') $o) -and $null -eq (Shape (Other 'notroblox.com') $o) -and $null -eq (Shape (Other $null) $o))
Ok 'motor: buyuk harfli ad ve ECH taninir' ((Shape (Other 'WWW.Roblox.COM') $o).Count -eq 2 -and (Shape (Other 'cloudflare-ech.com') $o).Count -eq 2)
$o = Options '--split 2 --reverse --fake-ttl 5 --fake-seq --fake-checksum' @('discordapp.com')
Ok 'motor: listede olmayana ve adi gorunmeyene sahte paket gitmez' ($null -eq (Shape (Other 'www.google.com') $o) -and (Shape $packet $o).Count -eq 5)
$o.All = $true
$google = Other 'www.google.com'
$sent = Shape $google $o
Ok 'motor: butun siteler kapsaminda digerleri yalnizca bolunur' ($sent.Count -eq 2 -and (Shape (Other $null) $o).Count -eq 2 -and (Shape $packet $o).Count -eq 5 -and
    [Lab]::Same([Lab]::Server($google, $sent, 1), (Body $google 20)))
$o = Options '--split 2 --reverse --fake-ttl 5' @('discordapp.com', 'roblox.com')
$all = Other 'www.roblox.com' 1500 1900
$half = New-Object byte[] 1400; [Array]::Copy($all, $half, 1400)
Ok 'motor: ad sonraki paketteyse yine korunur' ((Shape $half $o).Count -eq 2)
$big = Other 'example.com' 1500 1900
$sent = Shape $big $o
Ok 'motor: listede olmayan buyuk paket yalnizca MTU icin bolunur' ($sent.Count -eq 2 -and -not ($sent | Where-Object { $_.Length -gt 1500 }) -and [Lab]::Same([Lab]::Server($big, $sent, 14), (Body $big 20)))

$o = Options '--split 2,host --reverse --fake-ttl 5 --fake-seq --fake-checksum' @('discord.com')
$crash = foreach ($p in [Lab]::Broken(3000)) {
    try { [Visarc.Shaper]::Shape($p, $p.Length, $o, 9) | Out-Null } catch { if ($_.Exception.InnerException -isnot [IndexOutOfRangeException]) { $_.Exception.Message } }
}
Ok "motor: 3000 bozuk pakette beklenmeyen hata yok $($crash | Select-Object -First 1)" (-not $crash)
Ok 'motor: gidis yolu ping cevaplarindan' ([Visarc.Shaper]::HopsFromReplies([int[]](6, 5, 4, 3), [bool[]]($true, $true, $false, $false)) -eq 4 -and
    [Visarc.Shaper]::HopsFromReplies([int[]](6, 5), [bool[]]($false, $false)) -eq [int]::MaxValue)
Ok 'motor: 5 adimdaki sunucuya sahte paket ulasamaz' ((Shape $packet (Options '--split 2 --fake-ttl 5') 4)[0][8] -eq 3)
$o = Options '--split 2 --fake-ttl 5' @('discordapp.com')
Ok 'motor: uzaklik yalnizca listedeki site icin olculur' ([Visarc.Shaper]::NeedsDistance([Visarc.TcpPacket]::Parse($packet, $packet.Length), $o) -and
    -not [Visarc.Shaper]::NeedsDistance([Visarc.TcpPacket]::Parse($google, $google.Length), $o))
$near = [Visarc.Engine]::MeasureHops('127.0.0.1', 5); $far = [Visarc.Engine]::MeasureHops('192.0.2.1', 5)
Ok 'motor: gercek olcum yakini ve ulasilmayani ayirir' ($near.Result -le 4 -and $far.Result -eq [int]::MaxValue)
Ok 'motor: uzaklik TTL degerinden' ([Visarc.Shaper]::HopsFromTtl(54) -eq 10 -and [Visarc.Shaper]::HopsFromTtl(118) -eq 10 -and [Visarc.Shaper]::HopsFromTtl(245) -eq 10)

# --- suzgecler: WinDivert'in kendi derleyicisi ve degerlendiricisi
$f = [Visarc.Engine]::HelloFilter; $d = [Visarc.Engine]::DistanceFilter; $q = [Visarc.Engine]::QuicFilter
$errors = @($f, $d, $q | ForEach-Object { [Lab]::Compile($_) } | Where-Object { $_ })
Ok "motor: suzgecler gecerli $errors" (-not $errors)
$data = New-Object byte[] 1200; $data[0] = 0x17; $data[5] = 1
$get = [Text.Encoding]::ASCII.GetBytes("GET / HTTP/1.1`r`nHost: a.com`r`n`r`n")
Ok 'motor: ilk paketler yakalanir' ([Lab]::Match($f, $packet, $true) -and [Lab]::Match($f, [Lab]::Packet($hello, $true, $false, 443, 0x18, $false), $true) -and
    [Lab]::Match($f, [Lab]::Packet($get, $false, $false, 80, 0x18, $false), $true))
Ok 'motor: veri, oyun ve gelen paketler surucude kalir' (-not ([Lab]::Match($f, [Lab]::Packet($data, $false, $false, 443, 0x18, $false), $true) -or
    [Lab]::Match($f, [Lab]::Packet($data, $false, $true, 50100, 0, $false), $true) -or [Lab]::Match($f, $packet, $false) -or
    [Lab]::Match($f, [Lab]::Packet((New-Object byte[] 0), $false, $false, 443, 0x10, $false), $true)))
Ok 'motor: uzaklik icin yalnizca SYN-ACK izlenir' ([Lab]::Match($d, [Lab]::Packet((New-Object byte[] 0), $false, $false, 443, 0x12, $true), $false) -and
    -not [Lab]::Match($d, [Lab]::Packet($data, $false, $false, 443, 0x18, $true), $false))
$quic = New-Object byte[] 1250; $quic[0] = 0xc3
$voice = New-Object byte[] 1250; $voice[0] = 0x80
Ok 'motor: QUIC baslangici taninir, ses paketi gecer' ([Lab]::Match($q, [Lab]::Packet($quic, $false, $true, 443, 0, $false), $true) -and -not [Lab]::Match($q, [Lab]::Packet($voice, $false, $true, 443, 0, $false), $true))

# --- program: hatali secenekte surucuye dokunmadan cikar
$exe = Join-Path $EngineDir 'visarc.exe'
$p = Start-Process $exe '--split 2 --yok' -WindowStyle Hidden -PassThru -Wait
Ok 'motor: bilinmeyen secenek reddedilir ve yazilir' ($p.ExitCode -eq 1 -and (Get-Content (Join-Path $EngineDir 'engine.log') -Raw -Encoding UTF8) -match '--yok')
Remove-Item (Join-Path $EngineDir 'engine.log')
[Lab]::Unload($loaded)
