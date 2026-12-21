import base64
import gzip
import hashlib
import subprocess
import sys
import time
import urllib.request

# Media Pics 1.0.0 full tree patch, in 8 dpaste parts (base64 of gzip of git diff).
URLS = [
    'https://dpaste.com/2B3XKZPB9',
    'https://dpaste.com/BFV3WPRSY',
    'https://dpaste.com/2TZNRC2PC',
    'https://dpaste.com/FMYL73TJQ',
    'https://dpaste.com/9BZAUJBJ9',
    'https://dpaste.com/3T568WAEF',
    'https://dpaste.com/GBXWJNDLJ',
    'https://dpaste.com/9EM3MDBRR',
]
SIZE = 1121206
SHA = 'c67b2526409014e4f82252a571e589769a4b2213af1b227f626edf6a2f96471f'

b64 = []
for url in URLS:
    chunk = None
    for attempt in range(12):
        try:
            request = urllib.request.Request(url + '.txt', headers={'User-Agent': 'Mozilla/5.0'})
            with urllib.request.urlopen(request, timeout=30) as response:
                chunk = response.read().decode()
            break
        except Exception as error:
            print('download failed', url, error)
            time.sleep(20)
    if chunk is None:
        sys.exit('no patch downloaded: ' + url)
    print('downloaded', url, len(chunk), 'bytes')
    b64.append(chunk.strip())

data = gzip.decompress(base64.b64decode(''.join(b64)))
digest = hashlib.sha256(data).hexdigest()
if len(data) != SIZE or digest != SHA:
    sys.exit('patch size or sha256 mismatch: %d %s' % (len(data), digest))
with open('/tmp/mediapics.patch', 'wb') as handle:
    handle.write(data)
subprocess.run(['git', 'apply', '--check', '/tmp/mediapics.patch'], check=True)
subprocess.run(['git', 'apply', '/tmp/mediapics.patch'], check=True)
print('Media Pics patch applied')
