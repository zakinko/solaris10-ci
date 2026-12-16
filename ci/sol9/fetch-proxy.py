#!/usr/bin/env python3
"""fetch-proxy.py PORT: an HTTP proxy for the Solaris 9 guest.

The guest's wget cannot speak the TLS that distfile mirrors offer
now, and cdn.NetBSD.org sends plain http on to https.  The guest asks
this proxy for http://HOST/PATH; the proxy fetches https://HOST/PATH
(following redirects, with the runner's CA store) and passes the bytes
back.  Only GET is served, and only for the hosts in ALLOW.  pkgsrc
still checks every distfile against distinfo.
"""
import http.server, shutil, sys, urllib.parse, urllib.request

ALLOW = {'cdn.netbsd.org', 'ftp.netbsd.org'}

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        if u.scheme != 'http' or (u.hostname or '').lower() not in ALLOW:
            self.send_error(403)
            return
        url = urllib.parse.urlunsplit(('https',) + tuple(u[1:]))
        try:
            with urllib.request.urlopen(url, timeout=120) as r:
                self.send_response(200)
                if r.headers.get('Content-Length'):
                    self.send_header('Content-Length', r.headers['Content-Length'])
                self.end_headers()
                shutil.copyfileobj(r, self.wfile, 1 << 20)
        except urllib.error.HTTPError as e:
            self.send_error(e.code)
        except Exception as e:
            self.send_error(502, str(e)[:100])
    def log_message(self, fmt, *a):
        sys.stderr.write('proxy: ' + (fmt % a) + '\n')

http.server.ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
