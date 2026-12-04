#!/usr/bin/env python3
"""Read-only smoke checks against the SAME services as Kotlin. Never logs keys/URLs."""
import json
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

config = json.loads(Path('config.local.json').read_text())
catalog = 'https://velydocs.ai.studio/gxyenn/api/anime'
cloud = 'https://exroacinloirouierqkj.supabase.co/functions/v1/kyora'

def get(base, path, query=None, headers=None):
    url = base + '/' + path
    if query:
        url += '?' + urllib.parse.urlencode(query)
    request = urllib.request.Request(url, headers=headers or {})
    with urllib.request.urlopen(request, timeout=40) as response:
        return json.load(response)

def anime(path, extra=None):
    return get(catalog, path, {'source': 'kuramanime', **(extra or {})},
               {'X-API-Key': config['KYORA_CATALOG_KEY'], 'User-Agent': 'Kyora/1.0 (Android)'})

failures = 0
for name, task in [
    ('existing backend health', lambda: get(cloud, 'health', headers={'x-kyora-token': config['KYORA_API_TOKEN']})),
    ('catalog recent updates', lambda: anime('recent-updates', {'page': 1})),
    ('catalog search', lambda: anime('search', {'q': 'Naruto', 'page': 1})),
]:
    try:
        result = task()
        if result.get('success') is False or 'error' in result:
            raise ValueError('upstream error')
        print('PASS:', name)
    except Exception as error:
        failures += 1
        print('FAIL:', name, type(error).__name__)
try:
    popular = anime('popular', {'page': 1})['data']
    slug = popular[0]['slug']
    detail = anime('detail/' + urllib.parse.quote(slug, safe=''))['data']
    print('PASS: anime detail; episode count:', len(detail.get('episodes', [])))
    if '--episode' in sys.argv and detail.get('episodes'):
        episode_slug = detail['episodes'][0]['slug']
        episode = anime('episode/' + urllib.parse.quote(episode_slug, safe=''), {'refresh': 'true'})['data']
        streams = episode.get('streams', [])
        if not streams:
            raise ValueError('no stream returned')
        print('PASS: fresh episode stream metadata; stream count:', len(streams))
except Exception as error:
    failures += 1
    print('FAIL: detail/episode metadata', type(error).__name__)
raise SystemExit(1 if failures else 0)
