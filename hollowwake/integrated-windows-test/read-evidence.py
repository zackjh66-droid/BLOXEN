"""Read only the selected public numeric/log/screenshot artifact; no game code."""
import argparse, base64, hashlib, io, json, os, re, urllib.parse, urllib.request, zipfile

parser = argparse.ArgumentParser()
parser.add_argument('--run-id', required=True, type=int)
parser.add_argument('--source-sha', required=True)
args = parser.parse_args()
repository = 'zackjh66-droid/BLOXEN'
api = 'https://api.github.com/repos/' + repository
token = os.environ['GH_TOKEN']

def api_json(path):
    request = urllib.request.Request(api + path, headers={
        'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json',
        'User-Agent': 'Hollowwake-private-startup-evidence'})
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)

class SafeRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, target):
        if urllib.parse.urlparse(target).scheme != 'https':
            raise ValueError('Artifact redirect must retain TLS')
        redirected = super().redirect_request(request, fp, code, message, headers, target)
        if urllib.parse.urlparse(target).hostname != 'api.github.com':
            for name in list(redirected.headers):
                if name.lower() == 'authorization':
                    redirected.remove_header(name)
        return redirected

run = api_json('/actions/runs/' + str(args.run_id))
if run['head_sha'] != args.source_sha or run['head_branch'] != 'hollowwake/native-system-route' or run['status'] != 'completed':
    raise ValueError('Expected completed Hollowwake client run required')
artifacts = api_json('/actions/runs/' + str(args.run_id) + '/artifacts?per_page=100')['artifacts']
selected = [item for item in artifacts if item['name'] == 'hollowwake-native-client-050-x64' and not item['expired']]
if len(selected) != 1:
    raise ValueError('One retained numeric/log/screenshot artifact required')
artifact = selected[0]
if artifact['size_in_bytes'] > 20*1024*1024 or artifact.get('workflow_run', {}).get('head_sha') != args.source_sha:
    raise ValueError('Unexpected evidence artifact scope or size')
request = urllib.request.Request(api + '/actions/artifacts/' + str(artifact['id']) + '/zip', headers={
    'Authorization': 'Bearer ' + token, 'User-Agent': 'Hollowwake-private-startup-evidence'})
with urllib.request.build_opener(SafeRedirect()).open(request, timeout=60) as response:
    payload = response.read(20*1024*1024+1)
digest = hashlib.sha256(payload).hexdigest()
if len(payload) > 20*1024*1024 or artifact.get('digest') != 'sha256:' + digest:
    raise ValueError('Evidence ZIP SHA-256 differs')
print('HW_ARTIFACT_VERIFIED ' + json.dumps({'runId': args.run_id, 'sourceSha': args.source_sha, 'artifactId': artifact['id'], 'zipSha256': digest}))

def redact(text):
    text = re.sub(r'(?i)(-AUTH_PASSWORD=)\S+', r'\1[REDACTED]', text)
    text = re.sub(r'(?i)\bBearer\s+[A-Za-z0-9_.~-]+', 'Bearer [REDACTED]', text)
    text = re.sub(r'(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{43}(?![A-Za-z0-9_-])', '[REDACTED]', text)
    return text

with zipfile.ZipFile(io.BytesIO(payload)) as archive:
    members = archive.infolist()
    if len(members) > 1000 or sum(item.file_size for item in members) > 64*1024*1024:
        raise ValueError('Unexpected expanded evidence size')
    names = {item.filename for item in members}
    wanted = [
        'workflow-outcomes.json', 'private-package-audit.json',
        'private-integrity-metadata.json', 'private-original-code-audit.json',
        'private-windowed-viewport-audit.json', 'private-initialized-client-pins.log',
        'IntegratedWindows/integrated-windows-result.json',
        'IntegratedWindows/integrated-windows-data.json',
        'IntegratedWindows/engine-crash-code-locations.json',
        'IntegratedWindows/integrated-native-launch.log',
        'IntegratedWindows/integrated-managed-launch.log',
        'IntegratedWindows/original-source-with-data.json',
    ]
    wanted += sorted(name for name in names if name.startswith('IntegratedWindows/game-log-mapped-') and name.endswith('.log'))
    for name in wanted:
        if name not in names:
            continue
        data = archive.read(name)
        if len(data) > 4*1024*1024:
            raise ValueError('Unexpected selected log size')
        text = data.decode('utf-16' if data.startswith(b'\xff\xfe') else 'utf-8-sig', errors='replace')
        if name.endswith('.json'):
            item = json.loads(text)
            item.pop('testAccount', None)
            if 'observations' in item:
                item['observations'] = [{'seconds': row.get('seconds'), 'alive': row.get('alive'), 'exited': row.get('exited'),
                    'windowTitles': [window.get('title') for window in row.get('windowTitles', row.get('windows', []))]} for row in item['observations']]
            text = json.dumps(item, ensure_ascii=True)
        elif name.startswith('IntegratedWindows/game-log-mapped-'):
            lines = text.splitlines()
            milestones = [line for line in lines if re.search(r'(?i)command line|AUTH_TYPE|oauth|LogOnline.*(?:login|auth|account)|Game Engine Initialized|LoadMap\(/Game/Maps/Frontend', line)]
            text = '\n'.join(milestones[:25] + lines[-180:])
        if len(text) > 50000:
            text = text[-50000:]
        print('HW_READ_TEXT_BEGIN ' + name)
        print(redact(text))
        print('HW_READ_TEXT_END')
    screenshots = sorted((name for name in names if re.fullmatch(r'IntegratedWindows/Windows-actual-client-after-launch-\d+\.png', name)),
                         key=lambda name: int(re.search(r'-(\d+)\.png$', name)[1]))
    for name in screenshots[-3:]:
        data = archive.read(name)
        if len(data) > 1024*1024 or not data.startswith(b'\x89PNG\r\n\x1a\n'):
            raise ValueError('Unexpected screenshot format/size')
        print('HW_IMAGE_BEGIN ' + name + ' ' + hashlib.sha256(data).hexdigest())
        encoded = base64.b64encode(data).decode('ascii')
        for position in range(0, len(encoded), 4096):
            print('HW_IMAGE_DATA ' + encoded[position:position+4096])
        print('HW_IMAGE_END')
