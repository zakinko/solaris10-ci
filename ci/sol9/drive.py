#!/usr/bin/env python3
"""drive.py SCENARIO LOG -- QEMU ARGS...

Start qemu with its first serial port and QMP on unix sockets, log the
serial output to LOG, and work through SCENARIO, one step per line:
  expect SECS REGEX   wait for REGEX in the serial output since the last match
  send TEXT           write TEXT to the serial port (\\r \\n \\e \\xNN escapes)
  key SECS KEY...     after SECS, press keys on the VGA keyboard (QMP send-key)
  answer REGEX TEXT   from now on, send TEXT whenever REGEX shows up (REGEX has no spaces)
  shot NAME           write the VGA screen to out/NAME.ppm
  sleep SECS
  wait SECS           wait for qemu to exit
  sexpect SECS REGEX  wait for REGEX on the VGA text screen
  type TEXT           type TEXT on the VGA keyboard (\n is Enter)
The VGA text screen is printed whenever it changes.
A failed expect takes a screenshot (out/fail.ppm) and exits 1.
"""
import codecs, json, os, re, socket, subprocess, sys, time

scen, log = sys.argv[1], sys.argv[2]
qargs = sys.argv[sys.argv.index('--') + 1:]
for p in ('serial.sock', 'qmp.sock'):
    try: os.unlink(p)
    except FileNotFoundError: pass
q = subprocess.Popen(qargs + [
    '-chardev', 'socket,id=s0,path=serial.sock,server=on,wait=off',
    '-serial', 'chardev:s0',
    '-qmp', 'unix:qmp.sock,server=on,wait=off'])
def conn(p):
    for _ in range(100):
        try:
            s = socket.socket(socket.AF_UNIX); s.connect(p); return s
        except OSError: time.sleep(0.2)
    raise SystemExit('cannot connect ' + p)
ser = conn('serial.sock'); ser.setblocking(False)
qmp = conn('qmp.sock'); qf = qmp.makefile('rw')
qf.readline()
def qcmd(cmd, **a):
    qf.write(json.dumps({'execute': cmd, 'arguments': a} if a else {'execute': cmd}) + '\n'); qf.flush()
    while True:
        r = json.loads(qf.readline())
        if 'return' in r or 'error' in r: return r
qcmd('qmp_capabilities')
lf = open(log, 'ab')
buf = b''
def pump(t):
    global buf, abuf
    end = time.time() + t
    while time.time() < end:
        try:
            d = ser.recv(65536)
            if d:
                lf.write(d); lf.flush(); buf += d; abuf += d
                check_answers()
                sys.stdout.write(d.decode('latin-1').replace('\r', '')); sys.stdout.flush()
                continue
        except BlockingIOError: pass
        if q.poll() is not None: return
        poll_screen()
        time.sleep(0.1)
last_scr = ''
last_poll = 0
def screen():
    p = os.path.abspath('vga.bin')
    r = qcmd('pmemsave', val=0xb8000, size=4000, filename=p)
    if 'error' in r: return ''
    b = open(p, 'rb').read()[0::2]
    rows = [b[i:i+80].decode('cp437').rstrip() for i in range(0, len(b), 80)]
    return '\n'.join(rows)
def poll_screen(force=False):
    global last_scr, last_poll
    if not force and time.time() - last_poll < 2: return last_scr
    last_poll = time.time()
    t = screen()
    if t != last_scr:
        last_scr = t
        print('\n[screen %s]\n%s\n[/screen]' % (time.strftime('%H:%M:%S'), '\n'.join(l for l in t.split('\n') if l.strip())), flush=True)
    return t
KEYS = {' ': 'spc', '-': 'minus', '=': 'equal', '/': 'slash', '.': 'dot', ',': 'comma',
        ';': 'semicolon', "'": 'apostrophe', '\n': 'ret', '\t': 'tab', '\\': 'backslash',
        '[': 'bracket_left', ']': 'bracket_right', '`': 'grave_accent'}
SHIFT = {'_': 'minus', '+': 'equal', '?': 'slash', '>': 'dot', '<': 'comma', ':': 'semicolon',
         '"': 'apostrophe', '!': '1', '@': '2', '#': '3', '$': '4', '%': '5', '^': '6',
         '&': '7', '*': '8', '(': '9', ')': '0', '|': 'backslash', '{': 'bracket_left',
         '}': 'bracket_right', '~': 'grave_accent'}
def typekeys(text):
    for c in text:
        if c in KEYS: ks = [KEYS[c]]
        elif c in SHIFT: ks = ['shift', SHIFT[c]]
        elif c.isupper(): ks = ['shift', c.lower()]
        else: ks = [c]
        qcmd('send-key', keys=[{'type': 'qcode', 'data': x} for x in ks])
        time.sleep(0.08)
def qquit():
    # quit flushes the disk; killing qemu loses what cache=unsafe held.
    try: qcmd('quit')
    except Exception: pass
    try: q.wait(30)
    except Exception: q.kill()
answers = []
def check_answers():
    global abuf
    for r, text in answers:
        m = r.search(abuf)
        if m:
            abuf = abuf[m.end():]
            print('\n[drive] answering ' + r.pattern.decode(), flush=True)
            ser.setblocking(True); ser.sendall(text); ser.setblocking(False)
abuf = b''
def shot(n):
    qcmd('screendump', filename=os.path.abspath('out/%s.ppm' % n))
for line in open(scen):
    line = line.rstrip('\n')
    if not line.strip() or line.startswith('#'): continue
    op, _, rest = line.partition(' ')
    print('\n[drive] ' + line, flush=True)
    if op == 'expect':
        secs, _, rx = rest.partition(' ')
        r = re.compile(rx.encode())
        end = time.time() + float(secs)
        while True:
            m = r.search(buf)
            if m: buf = buf[m.end():]; break
            if time.time() > end or q.poll() is not None:
                shot('fail'); print('\n[drive] FAILED waiting for ' + rx); qquit(); sys.exit(1)
            pump(1)
    elif op == 'answer':
        # answer REGEX TEXT: whenever REGEX appears later, send TEXT
        rx, _, text = rest.partition(' ')
        answers.append((re.compile(rx.encode()), codecs.escape_decode(text)[0]))
    elif op == 'send':
        ser.setblocking(True)
        ser.sendall(codecs.escape_decode(rest.replace('\\e', '\\x1b'))[0])
        ser.setblocking(False)
    elif op == 'key':
        secs, *keys = rest.split()
        pump(float(secs))
        for k in keys:
            qcmd('send-key', keys=[{'type': 'qcode', 'data': x} for x in k.split('-')])
            pump(0.3)
    elif op == 'sexpect':
        secs, _, rx = rest.partition(' ')
        r = re.compile(rx)
        end = time.time() + float(secs)
        while not r.search(poll_screen(True)):
            if time.time() > end or q.poll() is not None:
                shot('fail'); print('\n[drive] FAILED waiting for screen ' + rx); qquit(); sys.exit(1)
            pump(1.5)
    elif op == 'autof2':
        # Take the default (F2) on any screen offering it that has
        # stayed the same for 8 seconds, until qemu exits.
        end = time.time() + float(rest)
        same, prev = 0, ''
        while q.poll() is None and time.time() < end:
            t = poll_screen(True)
            same = same + 1 if t == prev else 0
            prev = t
            if 'F4_Bypass' in t and same >= 4:
                # kdmconfig: no window system
                print('[drive] F4', flush=True)
                qcmd('send-key', keys=[{'type': 'qcode', 'data': 'f4'}])
                same = 0
            elif 'F2_' in t and same >= 4:
                print('[drive] F2', flush=True)
                qcmd('send-key', keys=[{'type': 'qcode', 'data': 'f2'}])
                same = 0
            pump(2)
    elif op == 'type':
        typekeys(codecs.escape_decode(rest)[0].decode())
    elif op == 'shot': shot(rest)
    elif op == 'sleep': pump(float(rest))
    elif op == 'wait':
        end = time.time() + float(rest)
        while q.poll() is None and time.time() < end: pump(1)
        if q.poll() is None: shot('timeout'); print('[drive] qemu still running'); qquit(); sys.exit(1)
print('\n[drive] scenario done', flush=True)
if q.poll() is None:
    qcmd('quit')
q.wait()
