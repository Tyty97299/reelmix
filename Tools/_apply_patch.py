import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/753KTDA48.txt', 'https://paste.c-net.org/OptimumEducator']
SIZE = 37356
SHA = '501da2d02bf6a20f822aaa2972be0e854d75d7c4dcdbf6b1865bbf130b3dc734'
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
