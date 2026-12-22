import base64
import gzip
import hashlib
import subprocess
import sys

SIZE = 4961
SHA = '3c66a07ed5b80d1f682a72eacace4481f36f2e02d0740783b152b9d2f16ded55'

with open('Tools/_payload.b64', 'r') as handle:
    chunk = handle.read()

data = gzip.decompress(base64.b64decode(chunk))
digest = hashlib.sha256(data).hexdigest()
if len(data) != SIZE or digest != SHA:
    sys.exit('patch size or sha256 mismatch: %d %s' % (len(data), digest))
with open('/tmp/mediapics-delta13.patch', 'wb') as handle:
    handle.write(data)
subprocess.run(['git', 'apply', '--check', '/tmp/mediapics-delta13.patch'], check=True)
subprocess.run(['git', 'apply', '/tmp/mediapics-delta13.patch'], check=True)
print('Media Pics delta 13 applied')
