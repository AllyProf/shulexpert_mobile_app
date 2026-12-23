$listen = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Parse('127.0.0.1'), 5000)
$listen.Start()
Write-Output 'proxy_ready 127.0.0.1:5000 -> 192.168.100.114:5000'

while ($true) {
  $client = $listen.AcceptTcpClient()
  [void][System.Threading.ThreadPool]::QueueUserWorkItem({
    param($c)
    $up = $null
    try {
      $up = New-Object Net.Sockets.TcpClient
      $up.Connect('192.168.100.114', 5000)
      $cs = $c.GetStream()
      $us = $up.GetStream()
      $t1 = $cs.CopyToAsync($us)
      $t2 = $us.CopyToAsync($cs)
      [void][System.Threading.Tasks.Task]::WhenAny($t1, $t2).GetAwaiter().GetResult()
    } catch {
    } finally {
      try { $c.Close() } catch {}
      try { if ($up) { $up.Close() } } catch {}
    }
  }, $client)
}
