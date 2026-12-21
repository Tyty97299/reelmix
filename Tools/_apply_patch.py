import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/FN6P7LFZF.txt']
SIZE = 10713
SHA = '9376560b63b332d277497774983a4d5605eb4ab0579eecfac747e25591cc6278'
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
