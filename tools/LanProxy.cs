using System;
using System.Net;
using System.Net.Sockets;
using System.Threading.Tasks;

class LanProxy {
  static async Task Main() {
    var listen = new TcpListener(IPAddress.Loopback, 5000);
    listen.Start();
    Console.WriteLine("proxy_ready 127.0.0.1:5000 -> 192.168.100.114:5000");
    while (true) {
      var client = await listen.AcceptTcpClientAsync();
      _ = Handle(client);
    }
  }

  static async Task Handle(TcpClient client) {
    TcpClient upstream = null;
    try {
      upstream = new TcpClient();
      await upstream.ConnectAsync("192.168.100.114", 5000);
      var a = client.GetStream();
      var b = upstream.GetStream();
      var t1 = a.CopyToAsync(b);
      var t2 = b.CopyToAsync(a);
      await Task.WhenAny(t1, t2);
    } catch {
    } finally {
      try { client.Close(); } catch {}
      try { upstream?.Close(); } catch {}
    }
  }
}
