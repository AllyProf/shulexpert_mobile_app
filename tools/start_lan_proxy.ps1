$code = @'
using System;
using System.Net;
using System.Net.Sockets;
using System.Threading.Tasks;

public static class LanProxy {
  public static void Run() {
    var listen = new TcpListener(IPAddress.Loopback, 5000);
    listen.Start();
    Console.WriteLine("proxy_ready 127.0.0.1:5000 -> 192.168.100.114:5000");
    while (true) {
      var client = listen.AcceptTcpClient();
      Task.Run(() => Handle(client));
    }
  }

  static void Handle(TcpClient client) {
    TcpClient upstream = null;
    try {
      upstream = new TcpClient();
      upstream.Connect("192.168.100.114", 5000);
      var a = client.GetStream();
      var b = upstream.GetStream();
      var t1 = a.CopyToAsync(b);
      var t2 = b.CopyToAsync(a);
      Task.WhenAny(t1, t2).GetAwaiter().GetResult();
    } catch {
    } finally {
      try { client.Close(); } catch {}
      try { if (upstream != null) upstream.Close(); } catch {}
    }
  }
}
'@

Add-Type -TypeDefinition $code -Language CSharp
[LanProxy]::Run()
