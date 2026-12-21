import base64
import gzip
import hashlib
import subprocess
import sys
import time
import urllib.request

# Media Pics 1.0.0 full tree patch, in 8 dpaste parts (base64 of gzip of git diff).
URLS = [
    'https://dpaste.com/9KQ4WZGKU',
    'https://dpaste.com/596GLTK3C',
    'https://dpaste.com/BPHTUG23C',
    'https://dpaste.com/CD94YFXZH',
    'https://dpaste.com/G7D4LRQ2N',
    'https://dpaste.com/EQYVG5XJ6',
    'https://dpaste.com/26PX38Z25',
    'https://dpaste.com/HJ87QHPJ4',
]
SIZE = 1137642
SHA = '0c196c7f58585c98dbaf09c08f560e3ab6f746c47831701e8ab62cb4dec5302e'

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
