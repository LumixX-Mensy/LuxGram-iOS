# publish.py LuxGram.ipa BUILD : gives a finished build to everybody.
#  - the page "Releases" gets the file;
#  - the branch "updates" gets apps.json: SideStore and AltStore look there for new versions.
# From the environment: GH_TOKEN, GITHUB_REPOSITORY, GITHUB_SHA, NEWS (what is new).
import datetime, json, os, pathlib, plistlib, shutil, subprocess, sys, zipfile

file, build = sys.argv[1], int(sys.argv[2])
repo = os.environ['GITHUB_REPOSITORY']
owner = repo.split('/')[0]
news = os.environ.get('NEWS', '').strip()
work = pathlib.Path(os.environ.get('RUNNER_TEMP', '.')) / 'publish'
raw = 'https://raw.githubusercontent.com/%s/' % repo

def run(*command, **more):
    return subprocess.run(command, check=True, stdout=subprocess.PIPE, **more).stdout

def git(*command, **more):
    return run('git', *command, **more).decode().strip()

shutil.rmtree(work, ignore_errors=True)
out = work / 'updates'
out.mkdir(parents=True)
with zipfile.ZipFile(file) as z:
    name = min((n for n in z.namelist() if n.endswith('.app/Info.plist')), key=len)
    info = plistlib.loads(z.read(name))
version, number = info['CFBundleShortVersionString'], info['CFBundleVersion']
asset = work / ('LuxGram-iOS-%d.ipa' % build)
shutil.copy(file, asset)
link = 'https://github.com/%s/releases/download/build-%d/%s' % (repo, build, asset.name)

source = {
    'name': 'LuxGram',
    'identifier': 'app.luxgram.source',
    'subtitle': 'Telegram, в котором всё бесплатно',
    'iconURL': raw + 'updates/icon.png',
    'website': 'https://github.com/' + repo,
    'tintColor': '#8E54FF',
    'apps': [{
        'name': 'LuxGram',
        'bundleIdentifier': info['CFBundleIdentifier'],
        'developerName': owner,
        'subtitle': 'Telegram, в котором всё бесплатно',
        'localizedDescription': 'Режим призрака, удалённые сообщения остаются, 10 стилей, кружки и квадраты с ползунком яркости.',
        'iconURL': raw + 'updates/icon.png',
        'tintColor': '#8E54FF',
        'category': 'social',
        'versions': [{
            'version': version,
            'buildVersion': number,
            'date': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
            'localizedDescription': news or 'LuxGram %s' % version,
            'downloadURL': link,
            'size': asset.stat().st_size,
            'minOSVersion': info['MinimumOSVersion'],
        }],
        'appPermissions': {
            'entitlements': [],
            'privacy': {k: v for k, v in info.items() if k.startswith('NS') and k.endswith('UsageDescription') and isinstance(v, str)},
        },
    }],
    'news': [],
}
(out / 'apps.json').write_text(json.dumps(source, ensure_ascii=False, indent=1), encoding='utf-8', newline='\n')
shutil.copy('Telegram/Telegram-iOS/LuxViolet.alticon/LuxViolet@3x.png', out / 'icon.png')
(out / 'README.md').write_text('# LuxGram для iPhone, сборка %d\n\n**[Скачать %s](%s)** (%.0f МБ)\n\nАдрес для SideStore и AltStore, с ним обновления приходят сами:\n\n```\n%supdates/apps.json\n```\n\nКак поставить, написано в [main](https://github.com/%s).\n' % (
    build, asset.name, link, asset.stat().st_size / 1048576, raw, repo), encoding='utf-8', newline='\n')

# The page comes first: apps.json leads to its file.
if subprocess.run(['gh', 'release', 'view', 'build-%d' % build, '--repo', repo], capture_output=True).returncode:
    run('gh', 'release', 'create', 'build-%d' % build, str(asset), '--repo', repo, '--target', os.environ['GITHUB_SHA'],
        '--title', 'LuxGram для iPhone %s, сборка %d' % (version, build), '--notes', news or 'LuxGram %s' % version, '--latest')
environment = dict(os.environ, GIT_INDEX_FILE=str(work / 'index'))
for f in sorted(out.iterdir()):
    git('update-index', '--add', '--cacheinfo', '100644,%s,%s' % (git('hash-object', '-w', '--no-filters', str(f)), f.name), env=environment)
commit = git('-c', 'user.name=github-actions[bot]', '-c', 'user.email=41898282+github-actions[bot]@users.noreply.github.com',
    'commit-tree', git('write-tree', env=environment), '-m', 'LuxGram for iPhone %s, build %d' % (version, build))
git('push', '--quiet', '--force', 'origin', commit + ':refs/heads/updates')
print('build %d: %s, %.1f MB' % (build, version, asset.stat().st_size / 1e6))
