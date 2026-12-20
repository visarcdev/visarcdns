// visarc - visarcdns'in motoru.
// SPDX-License-Identifier: MIT
//
// Yalnızca bağlantıların site adını taşıyan ilk paketine dokunur (TLS ClientHello, HTTP isteği):
// paketi böler, istenirse önüne sunucunun kabul etmeyeceği sahte bir paket koyar.
// Diğer bütün trafik sürücüde kalır, bu programa hiç uğramaz.
//
// Windows ile gelen derleyiciyle derlenir, bu yüzden C# 5 ile sınırlıdır.

using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.ComponentModel;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Reflection;
using System.Runtime.InteropServices;
using System.ServiceProcess;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

[assembly: AssemblyTitle("visarc")]
[assembly: AssemblyDescription("visarcdns motoru")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace Visarc
{
    public sealed class Options
    {
        public readonly List<int> SplitAt = new List<int>();  // paketin başından bayt sayısı
        public bool SplitHost;      // site adının ortasından böl
        public bool Reverse;        // parçaları sondan başa gönder
        public int FakeTtl;         // 0: kapalı. Sahte paket bu kadar yönlendirici sonra ölür
        public bool FakeSeq;        // sahte paket, sunucunun yok sayacağı eski bir sıra numarası taşır
        public bool FakeChecksum;   // sahte paketin sağlama toplamı bozuktur
        public bool BlockQuic;
        public bool Service;
        public HashSet<string> Hosts;   // yöntemin tamamının uygulandığı siteler. null: hepsi
        public bool All;                // listede olmayanları da böl, ama onlara sahte paket gönderme

        public static Options Parse(string[] args)
        {
            Options o = new Options();
            for (int i = 0; i < args.Length; i++)
            {
                switch (args[i])
                {
                    case "--split":
                        foreach (string part in Value(args, ref i).Split(','))
                        {
                            if (part == "host") o.SplitHost = true;
                            else o.SplitAt.Add(Number(part, 1, 1000));
                        }
                        break;
                    case "--reverse": o.Reverse = true; break;
                    case "--fake-ttl": o.FakeTtl = Number(Value(args, ref i), 1, 64); break;
                    case "--fake-seq": o.FakeSeq = true; break;
                    case "--fake-checksum": o.FakeChecksum = true; break;
                    case "--block-quic": o.BlockQuic = true; break;
                    case "--all": o.All = true; break;
                    case "--service": o.Service = true; break;
                    case "--list": o.Hosts = ReadHosts(File.ReadAllLines(Value(args, ref i))); break;
                    default: throw new ArgumentException("Bilinmeyen seçenek: " + args[i]);
                }
            }
            if (o.SplitAt.Count == 0 && !o.SplitHost) throw new ArgumentException("--split gerekli.");
            return o;
        }

        static string Value(string[] args, ref int i)
        {
            if (i + 1 >= args.Length) throw new ArgumentException(args[i] + " bir değer ister.");
            return args[++i];
        }

        static int Number(string text, int min, int max)
        {
            int n;
            if (!int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out n) || n < min || n > max)
                throw new ArgumentException("Geçersiz sayı: " + text);
            return n;
        }

        public static HashSet<string> ReadHosts(IEnumerable<string> lines)
        {
            HashSet<string> hosts = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (string line in lines)
                if (line.Trim().Length > 0) hosts.Add(line.Trim());
            return hosts;
        }

        // "cdn.ornek.com" için sırayla cdn.ornek.com, ornek.com ve com'a bakar.
        public bool Covers(string host)
        {
            if (Hosts == null) return true;
            // Şifreli site adı (ECH) kullanan tarayıcılar gerçek adı gizler, yerine bunu yazar.
            if (host == "cloudflare-ech.com") return true;
            while (true)
            {
                if (Hosts.Contains(host)) return true;
                int dot = host.IndexOf('.');
                if (dot < 0) return false;
                host = host.Substring(dot + 1);
            }
        }
    }

    // Paketin içindeki site adının yeri.
    public struct HostSpan
    {
        public int Start, Length;
        public bool Found { get { return Length > 0; } }
    }

    public static class Payload
    {
        // ClientHello'daki server_name alanını bulur. Paket yarımsa bulunduğu kadarına bakar.
        public static HostSpan FindTlsHost(byte[] b, int start, int end)
        {
            HostSpan none = new HostSpan();
            if (end - start < 44 || b[start] != 0x16 || b[start + 5] != 1) return none;
            int p = start + 43;                     // kayıt (5) + el sıkışma (4) + sürüm (2) + rastgele (32)
            p += 1 + b[p];                          // oturum numarası
            if (p + 2 > end) return none;
            p += 2 + Net.U16(b, p);                 // şifre takımları
            if (p + 1 > end) return none;
            p += 1 + b[p];                          // sıkıştırma
            p += 2;                                 // eklentilerin toplam uzunluğu
            while (p + 4 <= end)
            {
                int type = Net.U16(b, p), length = Net.U16(b, p + 2);
                p += 4;
                if (type == 0)
                {
                    if (p + 5 > end || b[p + 2] != 0) return none;
                    HostSpan span = new HostSpan();
                    span.Start = p + 5;
                    span.Length = Net.U16(b, p + 3);
                    return span.Start + span.Length <= end ? span : none;
                }
                p += length;
            }
            return none;
        }

        public static HostSpan FindHttpHost(byte[] b, int start, int end)
        {
            HostSpan span = new HostSpan();
            const string name = "\r\nhost:";
            for (int i = start; i + name.Length < end; i++)
            {
                int k = 0;
                while (k < name.Length && char.ToLowerInvariant((char)b[i + k]) == name[k]) k++;
                if (k < name.Length) continue;
                int from = i + k;
                while (from < end && b[from] == ' ') from++;
                int to = from;
                while (to < end && b[to] != '\r' && b[to] != ':') to++;
                if (to < end) { span.Start = from; span.Length = to - from; }
                return span;
            }
            return span;
        }

        // Kayıt, paketin taşıdığından uzunsa site adı bir sonraki pakette olabilir.
        public static bool IsPartialHello(byte[] b, int start, int end)
        {
            return b[start] == 0x16 && 5 + Net.U16(b, start + 3) > end - start;
        }

        const string DecoyHost = "www.w3.org";
        public static readonly byte[] DecoyTls = BuildDecoyTls();
        public static readonly byte[] DecoyHttp = Encoding.ASCII.GetBytes(
            "GET / HTTP/1.1\r\nHost: " + DecoyHost + "\r\nUser-Agent: Mozilla/5.0\r\nAccept: */*\r\n\r\n");

        // Engelli olmayan bir adı taşıyan, biçimce geçerli 517 baytlık bir ClientHello.
        static byte[] BuildDecoyTls()
        {
            const int total = 517;
            byte[] random = new byte[96];
            new Random().NextBytes(random);
            byte[] host = Encoding.ASCII.GetBytes(DecoyHost);

            List<byte> ext = new List<byte>();
            Ext(ext, 0, Join(new byte[] { 0, (byte)(host.Length + 3), 0, 0, (byte)host.Length }, host));
            Ext(ext, 10, new byte[] { 0, 6, 0, 29, 0, 23, 0, 24 });                         // gruplar
            Ext(ext, 11, new byte[] { 1, 0 });                                              // nokta biçimi
            Ext(ext, 13, new byte[] { 0, 12, 4, 3, 8, 4, 4, 1, 5, 3, 8, 5, 5, 1 });         // imzalar
            Ext(ext, 16, new byte[] { 0, 12, 2, (byte)'h', (byte)'2', 8, 0x68, 0x74, 0x74, 0x70, 0x2f, 0x31, 0x2e, 0x31 });
            Ext(ext, 43, new byte[] { 4, 3, 4, 3, 3 });                                     // TLS 1.3, 1.2
            Ext(ext, 45, new byte[] { 1, 1 });
            byte[] share = new byte[32];
            Array.Copy(random, 64, share, 0, 32);
            Ext(ext, 51, Join(new byte[] { 0, 36, 0, 29, 0, 32 }, share));

            byte[] ciphers = { 0x13, 1, 0x13, 2, 0x13, 3, 0xc0, 0x2b, 0xc0, 0x2f, 0xc0, 0x2c, 0xc0, 0x30, 0xcc, 0xa9, 0xcc, 0xa8 };
            int before = 5 + 4 + 2 + 32 + 1 + 32 + 2 + ciphers.Length + 2 + 2;
            Ext(ext, 21, new byte[total - before - ext.Count - 4]);                         // dolgu

            List<byte> r = new List<byte>();
            r.AddRange(new byte[] { 0x16, 3, 1 }); Net.Add16(r, total - 5);
            r.AddRange(new byte[] { 1, 0 }); Net.Add16(r, total - 9);
            r.AddRange(new byte[] { 3, 3 });
            for (int i = 0; i < 32; i++) r.Add(random[i]);
            r.Add(32);
            for (int i = 32; i < 64; i++) r.Add(random[i]);
            Net.Add16(r, ciphers.Length); r.AddRange(ciphers);
            r.AddRange(new byte[] { 1, 0 });
            Net.Add16(r, ext.Count); r.AddRange(ext);
            return r.ToArray();
        }

        static void Ext(List<byte> list, int type, byte[] data)
        {
            Net.Add16(list, type); Net.Add16(list, data.Length); list.AddRange(data);
        }

        static byte[] Join(byte[] a, byte[] b)
        {
            byte[] r = new byte[a.Length + b.Length];
            a.CopyTo(r, 0); b.CopyTo(r, a.Length);
            return r;
        }
    }

    public static class Net
    {
        public static int U16(byte[] b, int i) { return b[i] << 8 | b[i + 1]; }
        public static void Put16(byte[] b, int i, int v) { b[i] = (byte)(v >> 8); b[i + 1] = (byte)v; }
        public static void Add16(List<byte> l, int v) { l.Add((byte)(v >> 8)); l.Add((byte)v); }

        public static uint Sum(byte[] b, int start, int end, uint sum)
        {
            for (int i = start; i + 1 < end; i += 2) sum += (uint)(b[i] << 8 | b[i + 1]);
            if (((end - start) & 1) != 0) sum += (uint)(b[end - 1] << 8);
            return sum;
        }

        public static int Fold(uint sum)
        {
            while (sum >> 16 != 0) sum = (sum & 0xffff) + (sum >> 16);
            return (int)(~sum & 0xffff);
        }
    }

    // Yakalanan bir TCP paketi.
    public sealed class TcpPacket
    {
        public readonly byte[] Raw;
        public readonly int Length, IpHeader, Data;   // Data: yükün başladığı yer
        public readonly bool V6;

        TcpPacket(byte[] raw, int length, int ipHeader, int data, bool v6)
        {
            Raw = raw; Length = length; IpHeader = ipHeader; Data = data; V6 = v6;
        }

        // Anlamadığı pakette null döner; paket o zaman olduğu gibi geçer.
        public static TcpPacket Parse(byte[] raw, int length)
        {
            if (length < 40) return null;
            bool v6 = raw[0] >> 4 == 6;
            int ip = v6 ? 40 : (raw[0] & 15) * 4;
            if (!v6 && (raw[0] >> 4 != 4 || ip < 20)) return null;
            if (raw[v6 ? 6 : 9] != 6 || length < ip + 20) return null;
            int data = ip + (raw[ip + 12] >> 4) * 4;
            if (data < ip + 20 || data > length) return null;
            return new TcpPacket(raw, length, ip, data, v6);
        }

        public string RemoteAddress(bool outbound)
        {
            byte[] a = new byte[V6 ? 16 : 4];
            Array.Copy(Raw, V6 ? (outbound ? 24 : 8) : (outbound ? 16 : 12), a, 0, a.Length);
            return new IPAddress(a).ToString();
        }

        public int Ttl { get { return Raw[V6 ? 7 : 8]; } }
        public int RemotePort { get { return Net.U16(Raw, IpHeader + 2); } }

        // Aynı başlıklarla başka bir yük taşıyan paket kurar; uzunluk ve sağlama toplamlarını hesaplar.
        // ttl 0 ise değişmez. idOffset, parçaların IPv4 kimlikleri çakışmasın diyedir.
        public byte[] Make(byte[] source, int start, int count, int seqOffset, bool last, int ttl, int idOffset)
        {
            byte[] p = new byte[Data + count];
            Array.Copy(Raw, p, Data);
            Array.Copy(source, start, p, Data, count);

            int t = IpHeader;
            uint seq = (uint)(p[t + 4] << 24 | p[t + 5] << 16 | p[t + 6] << 8 | p[t + 7]);
            seq = unchecked(seq + (uint)seqOffset);
            p[t + 4] = (byte)(seq >> 24); p[t + 5] = (byte)(seq >> 16); p[t + 6] = (byte)(seq >> 8); p[t + 7] = (byte)seq;
            if (!last) p[t + 13] = (byte)(p[t + 13] & ~0x09);   // PSH ve FIN yalnızca son parçada
            if (ttl > 0) p[V6 ? 7 : 8] = (byte)ttl;

            int tcpLength = p.Length - t;
            uint pseudo;
            if (V6)
            {
                Net.Put16(p, 4, p.Length - 40);
                pseudo = Net.Sum(p, 8, 40, 0);
            }
            else
            {
                Net.Put16(p, 2, p.Length);
                Net.Put16(p, 4, Net.U16(p, 4) + idOffset);
                Net.Put16(p, 10, 0);
                Net.Put16(p, 10, Net.Fold(Net.Sum(p, 0, t, 0)));
                pseudo = Net.Sum(p, 12, 20, 0);
            }
            Net.Put16(p, t + 16, 0);
            Net.Put16(p, t + 16, Net.Fold(Net.Sum(p, t, p.Length, pseudo + 6 + (uint)tcpLength)));
            return p;
        }
    }

    public static class Shaper
    {
        // Ağ kartına bölme işi bırakılan paketler (LSO) tek parça ve MTU'dan büyük gelir; onları biz böleriz.
        const int MaxPacket = 1500, SafePiece = 1200;

        static HostSpan FindHost(byte[] raw, int start, int length)
        {
            return raw[start] == 0x16 ? Payload.FindTlsHost(raw, start, length) : Payload.FindHttpHost(raw, start, length);
        }

        static bool IsListed(byte[] raw, HostSpan host, Options o)
        {
            return host.Found && o.Covers(Encoding.ASCII.GetString(raw, host.Start, host.Length).ToLowerInvariant());
        }

        // Sahte paket gönderilecek mi, yani sunucunun uzaklığını bilmek gerekiyor mu?
        public static bool NeedsDistance(TcpPacket packet, Options o)
        {
            return o.FakeTtl > 0 && packet != null && packet.Data < packet.Length &&
                IsListed(packet.Raw, FindHost(packet.Raw, packet.Data, packet.Length), o);
        }

        // Gönderilecek paketleri sırayla döndürür. null: paket olduğu gibi geçsin.
        // hops: sunucuya kadar sayılan yönlendirici, bilinmiyorsa -1.
        public static List<byte[]> Shape(byte[] raw, int length, Options o, int hops)
        {
            TcpPacket packet = TcpPacket.Parse(raw, length);
            if (packet == null || packet.Data >= length) return null;
            int start = packet.Data, size = length - start;

            bool tls = raw[start] == 0x16;
            HostSpan host = FindHost(raw, start, length);
            // Sahte paket yalnızca adı görünen, listedeki siteye gider. Yakın bir sunucuya ulaşırsa bağlantıyı
            // bozar; bölmek ise zararsızdır, çünkü her sunucu parçaları birleştirir.
            bool fake = IsListed(raw, host, o);
            // Ad sonraki pakette kalmış olabilir: o zaman da böl.
            bool apply = fake || o.All || o.Hosts == null || (!host.Found && tls && Payload.IsPartialHello(raw, start, length));

            List<int> cuts = new List<int>();
            if (apply)
            {
                foreach (int at in o.SplitAt) cuts.Add(at);
                if (o.SplitHost) cuts.Add(host.Found ? host.Start - start + host.Length / 2 : 1);
            }
            if (length > MaxPacket) for (int at = SafePiece; at < size; at += SafePiece) cuts.Add(at);
            if (!apply && cuts.Count == 0) return null;

            List<byte[]> result = new List<byte[]>();
            if (fake)
            {
                byte[] decoy = tls ? Payload.DecoyTls : Payload.DecoyHttp;
                // Yakın sunucuda menzili kısalt.
                int ttl = hops < 0 ? o.FakeTtl : Math.Min(o.FakeTtl, hops - 1);
                if (o.FakeTtl > 0 && ttl > 0) result.Add(packet.Make(decoy, 0, decoy.Length, 0, true, ttl, 0));
                if (o.FakeSeq) result.Add(packet.Make(decoy, 0, decoy.Length, -10000, true, 0, 0));
                if (o.FakeChecksum)
                {
                    byte[] bad = packet.Make(decoy, 0, decoy.Length, 0, true, 0, 0);
                    bad[packet.IpHeader + 16] ^= 0x5a;
                    result.Add(bad);
                }
            }

            cuts.Add(size);
            cuts.Sort();
            List<byte[]> pieces = new List<byte[]>();
            int from = 0;
            foreach (int cut in cuts)
            {
                if (cut <= from || cut > size) continue;
                pieces.Add(packet.Make(raw, start + from, cut - from, from, cut == size, 0, pieces.Count));
                from = cut;
            }
            if (apply && o.Reverse) pieces.Reverse();
            result.AddRange(pieces);
            return result;
        }

        // Gidiş yolunu ölçer: hangi TTL değerleri sunucudan cevap getirdi? Hiçbiri getirmediyse int.MaxValue.
        // Sonuç Shape'in beklediği yönlendirici sayısıdır: n adımda ulaşılan sunucunun önünde n-1 yönlendirici vardır.
        public static int HopsFromReplies(IList<int> ttls, IList<bool> reached)
        {
            int hops = int.MaxValue;
            for (int i = 0; i < ttls.Count; i++) if (reached[i]) hops = Math.Min(hops, ttls[i] - 1);
            return hops;
        }

        // Gelen paketin TTL değerinden uzaklık. Sistemler 64, 128 ya da 255 ile başlatır.
        public static int HopsFromTtl(int ttl)
        {
            return (ttl > 128 ? 255 : ttl > 64 ? 128 : 64) - ttl;
        }
    }

    public sealed class Engine
    {
        // Süzgeçler sürücüde çalışır: oyun, ses ve indirme paketleri programa hiç gelmez.
        public const string HelloFilter =
            "outbound and !loopback and tcp and (" +
            "(tcp.DstPort == 443 and tcp.PayloadLength > 43 and tcp.Payload[0] == 0x16 and tcp.Payload[5] == 1) or " +
            "(tcp.DstPort == 80 and tcp.PayloadLength > 16 and (tcp.Payload32[0] == 0x47455420 or " +   // "GET "
            "tcp.Payload32[0] == 0x504f5354 or tcp.Payload32[0] == 0x48454144)))";                      // "POST", "HEAD"
        public const string DistanceFilter =
            "inbound and !loopback and tcp.Syn and tcp.Ack and (tcp.SrcPort == 443 or tcp.SrcPort == 80)";
        public const string QuicFilter =
            "outbound and !loopback and udp.DstPort == 443 and udp.PayloadLength >= 1200 and udp.Payload[0] >= 0xc0";

        const ulong Sniff = 1, Drop = 2, ReceiveOnly = 4;
        static readonly IntPtr Invalid = new IntPtr(-1);

        readonly Options options;
        readonly Dictionary<string, int> distance = new Dictionary<string, int>();          // dönüş yolu
        readonly ConcurrentDictionary<string, Task<int>> probes = new ConcurrentDictionary<string, Task<int>>();   // gidiş yolu
        DateTime probesSince = DateTime.UtcNow;
        IntPtr hello = Invalid, synAck = Invalid, quic = Invalid;
        volatile bool stopping;

        public Engine(Options options) { this.options = options; }

        public void Open()
        {
            try
            {
                hello = Open(HelloFilter, 0);
                if (options.FakeTtl > 0) synAck = Open(DistanceFilter, Sniff | ReceiveOnly);
                if (options.BlockQuic) quic = Open(QuicFilter, Drop);
            }
            catch { Close(); throw; }
        }

        static IntPtr Open(string filter, ulong flags)
        {
            IntPtr handle = WinDivertOpen(filter, 0, 0, flags);
            if (handle == Invalid) throw new Win32Exception(Marshal.GetLastWin32Error());
            return handle;
        }

        // Stop çağrılana kadar çalışır.
        public void Run()
        {
            if (synAck != Invalid)
            {
                Thread watcher = new Thread(WatchDistance);
                watcher.IsBackground = true;
                watcher.Start();
            }
            byte[] buffer = new byte[65575], address = new byte[80];
            uint length;
            while (WinDivertRecv(hello, buffer, (uint)buffer.Length, out length, address))
            {
                string target = null;
                try
                {
                    TcpPacket packet = TcpPacket.Parse(buffer, (int)length);
                    if (Shaper.NeedsDistance(packet, options)) target = packet.RemoteAddress(true);
                }
                catch (Exception) { }   // bozuk paket: olduğu gibi geçsin, motor durmasın
                Task<int> probe = target != null ? Probe(target) : null;
                if (probe == null || probe.IsCompleted) { Forward(buffer, (int)length, address, target, probe); continue; }

                // Bu sunucuyla ilk bağlantı: uzaklık ölçülürken diğer bağlantılar beklemesin.
                byte[] packetCopy = new byte[length], addressCopy = (byte[])address.Clone();
                Array.Copy(buffer, packetCopy, (int)length);
                ThreadPool.QueueUserWorkItem(delegate
                {
                    try { probe.Wait(ProbeWait); } catch (Exception) { }
                    Forward(packetCopy, packetCopy.Length, addressCopy, target, probe);
                });
            }
            int error = Marshal.GetLastWin32Error();
            if (!stopping) throw new Win32Exception(error);
        }

        void Forward(byte[] raw, int length, byte[] address, string target, Task<int> probe)
        {
            List<byte[]> packets = null;
            try { packets = Shaper.Shape(raw, length, options, target != null ? DistanceTo(target, probe) : -1); }
            catch (Exception) { }
            uint sent;
            if (packets == null) { WinDivertSend(hello, raw, (uint)length, out sent, address); return; }
            // Sağlama toplamları elle hesaplandı; sürücü yeniden hesaplamasın (bit 21: IP, 22: TCP).
            address[10] |= 0x60;
            foreach (byte[] packet in packets) WinDivertSend(hello, packet, (uint)packet.Length, out sent, address);
        }

        const int ProbeWait = 100;   // ms; ölçüm gecikirse bağlantı daha fazla beklemez

        Task<int> Probe(string target)
        {
            // Yollar değişebilir: ölçümler bir saat geçerli.
            if (probes.Count > 1024 || DateTime.UtcNow - probesSince > TimeSpan.FromHours(1)) { probes.Clear(); probesSince = DateTime.UtcNow; }
            return probes.GetOrAdd(target, delegate(string ip) { return MeasureHops(ip, options.FakeTtl); });
        }

        // Sunucuya, sahte paketin gideceği mesafede ve yakınında ölen birkaç ping gönderir.
        public static Task<int> MeasureHops(string ip, int fakeTtl)
        {
            List<int> ttls = new List<int>();
            for (int ttl = fakeTtl + 1; ttl > 0 && ttls.Count < 4; ttl--) ttls.Add(ttl);
            Task<bool>[] pings = new Task<bool>[ttls.Count];
            for (int i = 0; i < pings.Length; i++) pings[i] = Reaches(ip, ttls[i]);
            return Task.WhenAll(pings).ContinueWith(delegate(Task<bool[]> t) { return Shaper.HopsFromReplies(ttls, t.Result); });
        }

        static async Task<bool> Reaches(string ip, int ttl)
        {
            try
            {
                using (Ping ping = new Ping())
                {
                    PingReply reply = await ping.SendPingAsync(IPAddress.Parse(ip), 500, new byte[8], new PingOptions(ttl, true)).ConfigureAwait(false);
                    return reply.Status == IPStatus.Success;
                }
            }
            catch (Exception) { return false; }   // ağ ping'e izin vermiyor
        }

        void WatchDistance()
        {
            byte[] buffer = new byte[65575], address = new byte[80];
            uint length;
            while (WinDivertRecv(synAck, buffer, (uint)buffer.Length, out length, address))
            {
                TcpPacket packet = TcpPacket.Parse(buffer, (int)length);
                if (packet == null) continue;
                lock (distance)
                {
                    if (distance.Count > 4096) distance.Clear();
                    distance[packet.RemoteAddress(false)] = Shaper.HopsFromTtl(packet.Ttl);
                }
            }
        }

        // İki ölçümün kısa olanı; ikisi de yoksa -1.
        int DistanceTo(string target, Task<int> probe)
        {
            int hops;
            lock (distance) if (!distance.TryGetValue(target, out hops)) hops = int.MaxValue;
            if (probe != null && probe.Status == TaskStatus.RanToCompletion) hops = Math.Min(hops, probe.Result);
            return hops == int.MaxValue ? -1 : hops;
        }

        public void Stop()
        {
            stopping = true;
            foreach (IntPtr handle in new[] { hello, synAck, quic })
                if (handle != Invalid) WinDivertShutdown(handle, 3);
        }

        public void Close()
        {
            foreach (IntPtr handle in new[] { hello, synAck, quic })
                if (handle != Invalid) WinDivertClose(handle);
            hello = synAck = quic = Invalid;
        }

        public static string Explain(Win32Exception e)
        {
            switch (e.NativeErrorCode)
            {
                case 2: return "WinDivert dosyaları eksik. Antivirüs silmiş olabilir.";
                case 5: return "Yönetici izni gerekiyor.";
                case 577: return "Windows, WinDivert sürücüsünün imzasını kabul etmedi.";
                case 654: return "Başka bir programın farklı WinDivert sürümü yüklü. Bilgisayarı yeniden başlatın.";
                case 1275: return "Windows ya da antivirüs WinDivert sürücüsünü engelledi.";
                case 1753: return "Windows'un Temel Filtreleme Altyapısı (BFE) hizmeti kapalı.";
                default: return e.Message + " (" + e.NativeErrorCode + ")";
            }
        }

        const CallingConvention C = CallingConvention.Cdecl;
        [DllImport("WinDivert.dll", SetLastError = true, CallingConvention = C, CharSet = CharSet.Ansi)]
        static extern IntPtr WinDivertOpen(string filter, int layer, short priority, ulong flags);
        [DllImport("WinDivert.dll", SetLastError = true, CallingConvention = C)]
        static extern bool WinDivertRecv(IntPtr handle, [Out] byte[] packet, uint size, out uint length, [Out] byte[] address);
        [DllImport("WinDivert.dll", SetLastError = true, CallingConvention = C)]
        static extern bool WinDivertSend(IntPtr handle, byte[] packet, uint length, out uint sent, byte[] address);
        [DllImport("WinDivert.dll", SetLastError = true, CallingConvention = C)]
        static extern bool WinDivertShutdown(IntPtr handle, int how);
        [DllImport("WinDivert.dll", SetLastError = true, CallingConvention = C)]
        static extern bool WinDivertClose(IntPtr handle);
    }

    sealed class EngineService : ServiceBase
    {
        readonly Engine engine;
        Thread worker;

        public EngineService(Options options)
        {
            ServiceName = "visarcdns";
            CanShutdown = true;
            engine = new Engine(options);
        }

        protected override void OnStart(string[] args)
        {
            try { engine.Open(); }
            catch (Exception e) { Program.Report(e); throw; }
            worker = new Thread(delegate()
            {
                try { engine.Run(); }
                // Windows hizmeti yeniden başlatsın diye süreci hatayla bitir.
                catch (Exception e) { Program.Report(e); Environment.Exit(1); }
            });
            worker.Start();
        }

        protected override void OnStop() { engine.Stop(); worker.Join(3000); engine.Close(); }
        protected override void OnShutdown() { OnStop(); }
    }

    public static class Program
    {
        // Son hata engine.log'a yazılır; visarcdns oradan okuyup gösterir.
        static readonly string LogFile = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "engine.log");

        public static void Report(Exception e)
        {
            Win32Exception win = e as Win32Exception;
            string text = win != null ? Engine.Explain(win)
                : e is DllNotFoundException ? "WinDivert.dll bulunamadı. Antivirüs silmiş olabilir." : e.Message;
            Console.Error.WriteLine(text);
            try { File.WriteAllText(LogFile, text, new UTF8Encoding(true)); } catch (Exception) { }
        }

        public static int Main(string[] args)
        {
            try
            {
                try { File.Delete(LogFile); } catch (Exception) { }
                Options options = Options.Parse(args);
                if (options.Service) { ServiceBase.Run(new EngineService(options)); return 0; }

                Engine engine = new Engine(options);
                engine.Open();
                Console.CancelKeyPress += delegate(object s, ConsoleCancelEventArgs e) { e.Cancel = true; engine.Stop(); };
                engine.Run();
                engine.Close();
                return 0;
            }
            catch (Exception e) { Report(e); return 1; }
        }
    }
}
