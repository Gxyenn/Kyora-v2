#!/usr/bin/env python3
"""Extract existing client settings locally; never prints values or changes servers.

Usage: KYORA_BACKEND_URL=https://server-kyora python3 tools/import_legacy_config.py ../Kyora

The Kotlin app no longer hardcodes the server address: it reads KYORA_BACKEND_URL at
build time (GitHub repository variable). Supply the same value here.
"""
import json
import os
import re
import sys
from pathlib import Path

root = Path(sys.argv[1] if len(sys.argv) > 1 else '../Kyora')


def value(file, key):
    text = (root / file).read_text()
    found = re.search(r'const val ' + key + r'(?::\s*String)?\s*=\s*"([^"]*)"', text)
    if not found:
        raise SystemExit('Missing existing setting: ' + key)
    return found[1]


backend = os.environ.get('KYORA_BACKEND_URL', '').strip().rstrip('/')
if not re.fullmatch(r'https?://[A-Za-z0-9._:/-]+', backend):
    raise SystemExit('Set KYORA_BACKEND_URL to the same server address used by the Kotlin build.')
base = 'app/src/main/kotlin/com/kyora/app/data/'
config = {
    'KYORA_API_TOKEN': value(base + 'Social.kt', 'CLOUD_API_TOKEN'),
    'KYORA_BACKEND_URL': backend,
}
target = Path('config.local.json')
target.write_text(json.dumps(config, indent=2) + '\n')
target.chmod(0o600)
print('Created ignored config.local.json from existing Kyora client settings.')
