import base64
import gzip
import hashlib
import subprocess
import sys

SIZE = 6538
SHA = '72d78a924f5d8231a7eb3e3339ae3b33fde6d42c5ad6623bd31f9cdc5d251b65'

with open('Tools/_payload.b64', 'r') as handle:
    chunk = handle.read()

data = gzip.decompress(base64.b64decode(chunk))
digest = hashlib.sha256(data).hexdigest()
if len(data) != SIZE or digest != SHA:
    sys.exit('patch size or sha256 mismatch: %d %s' % (len(data), digest))
with open('/tmp/mediapics-delta14.patch', 'wb') as handle:
    handle.write(data)
subprocess.run(['git', 'apply', '--check', '/tmp/mediapics-delta14.patch'], check=True)
subprocess.run(['git', 'apply', '/tmp/mediapics-delta14.patch'], check=True)
print('Media Pics delta 14 applied')
