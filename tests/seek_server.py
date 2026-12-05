"""One-shot HTTP/1.0 server mimicking im.solidworks.com's Connect.aspx reply (no-store, 212-byte body)."""
import socket, sys
port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
body = (b'<?xml version="1.0" encoding="utf-8"?><r>' + b'x' * 300)[:212]
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('127.0.0.1', port)); s.listen(1)
c, _ = s.accept(); c.recv(4096)
hdr = ('HTTP/1.0 200 OK\r\nContent-Type: text/xml; charset=utf-8\r\nContent-Length: %d\r\n'
       'Cache-Control: max-age=0, no-cache, no-store\r\nPragma: no-cache\r\nConnection: keep-alive\r\n\r\n' % len(body))
c.sendall(hdr.encode() + body); c.close(); s.close()
