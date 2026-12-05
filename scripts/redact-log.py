#!/usr/bin/env python3
"""Redact secrets from Wine trace logs in place.
Removes: serial-number-like tokens (24 alnum, optionally grouped in 4s with spaces/dashes),
Cookie / Set-Cookie / Authorization header values, e-mail addresses, and query-string values
of parameters that look sensitive. Usage: redact-log.py <log> [<log>...]
"""
import re, sys

PATTERNS = [
    (re.compile(r'(?i)((?:set-)?cookie|authorization|proxy-authorization)(\s*[:=]\s*)[^\\\r\n"]+'), r'\1\2<REDACTED>'),
    (re.compile(r'\b[0-9A-Z]{4}(?:[ -]?[0-9A-Z]{4}){5}\b'), '<SERIAL?>'),
    (re.compile(r'\b[0-9A-Za-z]{24}\b'), '<TOKEN24?>'),
    (re.compile(r'[\w.+-]+@[\w-]+\.[\w.-]+'), '<EMAIL>'),
    (re.compile(r'(?i)([?&](?:sn|serial\w*|key|token|pass\w*|email|user\w*|machine\w*|hostid)=)[^&\s"\\]+'), r'\1<REDACTED>'),
]

for path in sys.argv[1:]:
    with open(path, encoding='utf-8', errors='replace') as f:
        text = f.read()
    n = 0
    for rx, rep in PATTERNS:
        text, k = rx.subn(rep, text)
        n += k
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
    print(f'{path}: {n} redactions')
