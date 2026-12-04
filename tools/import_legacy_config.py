#!/usr/bin/env python3
"""Extract existing client settings locally; never prints values or changes servers."""
import json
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
base = 'app/src/main/kotlin/com/kyora/app/data/'
config = {
    'KYORA_API_TOKEN': value(base + 'Social.kt', 'CLOUD_API_TOKEN'),
    'KYORA_CATALOG_KEY': value(base + 'VelyApi.kt', 'CATALOG_KEY'),
}
target = Path('config.local.json')
target.write_text(json.dumps(config, indent=2) + '\n')
target.chmod(0o600)
print('Created ignored config.local.json from existing Kyora client settings.')
