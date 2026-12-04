#!/usr/bin/env python3
"""Verify the existing Kyora certificate without printing passwords or key data."""
import os
import re
import subprocess

expected = '5F:AE:20:C7:0E:72:DD:51:C9:F2:C1:84:36:79:83:59:8C:4C:50:07'
command = [
    'keytool', '-list', '-v', '-keystore', os.environ['KYORA_KEYSTORE_FILE'],
    '-storepass:env', 'KYORA_STORE_PASSWORD', '-alias', os.environ['KYORA_KEY_ALIAS'],
    '-J-Duser.language=en',
]
result = subprocess.run(command, capture_output=True, text=True, check=False)
if result.returncode:
    raise SystemExit('Unable to unlock the original Kyora keystore. Check signing secrets.')
match = re.search(r'SHA1:\s*([A-Fa-f0-9:]+)', result.stdout)
if not match or match.group(1).upper() != expected:
    raise SystemExit('Signing certificate does not match the original Kyora release SHA-1. Build stopped.')
print('Original Kyora release certificate verified.')
