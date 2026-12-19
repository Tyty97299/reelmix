import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/7NQHBSQ24.txt']
SIZE = 9836
SHA = '538149a5975ee778965bd89a2720d0babafb90e423d64fe522857b731734391c'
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
