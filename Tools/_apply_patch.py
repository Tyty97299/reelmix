import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/86V7Q3Y8T.txt', 'https://paste.c-net.org/SaddestGraded']
SIZE = 19699
SHA = '42f9763cb3077a1315d86e95e8fdecfe9cd7a2185879b7f42c5b93c7c616f518'
data = None
for url in URLS:
    try:
        with urllib.request.urlopen(url, timeout=30) as response:
            data = response.read()
        print('downloaded', url, len(data), 'bytes')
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
