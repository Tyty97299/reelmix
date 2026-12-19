import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/ECQK56Y4J.txt']
SIZE = 3101
SHA = 'd35fc97bd3d6ab3d0a60bb02923a10457bae2a13bf68ac86b38bd75fd76497d2'
data = None
for url in URLS:
    try:
        with urllib.request.urlopen(url, timeout=30) as response:
            data = response.read()
        print('downloaded', url, len(data), 'bytes')
        if len(data) == SIZE and hashlib.sha256(data).hexdigest() == SHA:
            break
    except Exception as error:
        print('download failed', url, error)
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
