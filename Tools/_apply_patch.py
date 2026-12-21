import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/92FSDBKBB.txt']
SIZE = 173854
SHA = '27b671cea467d13b7436ec7f49979b6b760e269bed9322134449a13d136da958'
data = None
for url in URLS:
    for attempt in range(4):
        try:
            with urllib.request.urlopen(url, timeout=30) as response:
                data = response.read()
            print('downloaded', url, len(data), 'bytes')
            break
        except Exception as error:
            print('download failed', url, error)
    if data is not None:
        break
if data is None:
    sys.exit('no patch downloaded')
digest = hashlib.sha256(data).hexdigest()
if len(data) != SIZE or digest != SHA:
    sys.exit('patch size or sha256 mismatch: %d %s' % (len(data), digest))
with open('/tmp/ui.patch', 'wb') as handle:
    handle.write(data)
subprocess.run(['git', 'apply', '--check', '/tmp/ui.patch'], check=True)
subprocess.run(['git', 'apply', '/tmp/ui.patch'], check=True)
print('patch applied')
