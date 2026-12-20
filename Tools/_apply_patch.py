import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/33MG2X6JB.txt']
SIZE = 16547
SHA = 'c71085201618630e11f86b1169367d02742e316255d465e8d607d9f90ca111b9'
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
