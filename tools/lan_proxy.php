<?php
$server = stream_socket_server('tcp://127.0.0.1:5000', $errno, $errstr);
if (!$server) {
    fwrite(STDERR, "bind failed: $errstr\n");
    exit(1);
}
echo "proxy_ready 127.0.0.1:5000 -> 192.168.100.114:5000\n";
flush();

while (true) {
    $client = @stream_socket_accept($server, -1);
    if (!$client) {
        continue;
    }
    $pid = function_exists('pcntl_fork') ? @pcntl_fork() : -1;
    if ($pid === 0 || $pid === -1) {
        $up = @stream_socket_client('tcp://192.168.100.114:5000', $e, $es, 5);
        if (!$up) {
            fclose($client);
            if ($pid === 0) {
                exit(0);
            }
            continue;
        }
        stream_set_blocking($client, false);
        stream_set_blocking($up, false);
        while (true) {
            $r = [$client, $up];
            $w = null;
            $e = null;
            if (@stream_select($r, $w, $e, 30) === false) {
                break;
            }
            foreach ($r as $sock) {
                $dest = $sock === $client ? $up : $client;
                $data = fread($sock, 65536);
                if ($data === '' || $data === false) {
                    break 2;
                }
                fwrite($dest, $data);
            }
        }
        fclose($client);
        fclose($up);
        if ($pid === 0) {
            exit(0);
        }
    } else {
        fclose($client);
    }
}
