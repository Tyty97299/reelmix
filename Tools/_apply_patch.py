import base64
import gzip
import hashlib
import subprocess
import sys
import time
import urllib.request

URL = 'https://dpaste.com/3PJMNUBMX'
SIZE = 26572
SHA = '4c4b5adeacf8ac2ecb6941d5517187bbb80ecc8592e43c1f10e540f0fe84bec9'

chunk = None
for attempt in range(8):
    try:
        request = urllib.request.Request(URL + '.txt', headers={'User-Agent': 'Mozilla/5.0'})
        with urllib.request.urlopen(request, timeout=30) as response:
            chunk = response.read().decode()
        break
    except Exception as error:
        print('download failed', URL, error)
        time.sleep(20)
if chunk is None:
    sys.exit('no patch downloaded')

data = gzip.decompress(base64.b64decode(chunk))
digest = hashlib.sha256(data).hexdigest()
if len(data) != SIZE or digest != SHA:
    sys.exit('patch size or sha256 mismatch: %d %s' % (len(data), digest))
with open('/tmp/mediapics-delta11.patch', 'wb') as handle:
    handle.write(data)
subprocess.run(['git', 'apply', '--check', '/tmp/mediapics-delta11.patch'], check=True)
subprocess.run(['git', 'apply', '/tmp/mediapics-delta11.patch'], check=True)
print('Media Pics delta 11 applied')
