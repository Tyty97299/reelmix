import base64
import gzip
import hashlib
import subprocess
import sys
import time
import urllib.request

URL = 'https://dpaste.com/7P8JYZD35'
SIZE = 14765
SHA = 'd44f30258fc1038d71676ef8da8b7cfd30a8e754a03be85806fa29d4cb0e8a9b'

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
with open('/tmp/mediapics-delta4.patch', 'wb') as handle:
    handle.write(data)
subprocess.run(['git', 'apply', '--check', '/tmp/mediapics-delta4.patch'], check=True)
subprocess.run(['git', 'apply', '/tmp/mediapics-delta4.patch'], check=True)
print('Media Pics delta 4 applied')
