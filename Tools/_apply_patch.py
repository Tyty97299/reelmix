import hashlib
import subprocess
import sys
import urllib.request

URLS = ['https://dpaste.com/7KQ8NY7RD.txt', 'https://paste.c-net.org/BackersPleaded']
SIZE = 32788
SHA = '06a8f23a4fe6386fa6cb99ce2a36864e8c67dc761b00a93f24efc03d384cf7e7'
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
