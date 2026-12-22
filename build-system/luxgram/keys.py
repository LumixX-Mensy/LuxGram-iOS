# keys.py IN.ipa OUT.ipa [BUILD] : puts your keys of my.telegram.org into a file that was built without keys.
# The keys come from the environment: API_ID and API_HASH. The app has to be signed afterwards: SideStore, AltStore and Sideloadly do that.
import os, plistlib, re, sys, zipfile

source, target = sys.argv[1], sys.argv[2]
api_id, api_hash = int(os.environ['API_ID']), os.environ['API_HASH'].strip()
if not re.fullmatch('[0-9a-f]{32}', api_hash):
    sys.exit('API_HASH has to be 32 letters and digits')
with zipfile.ZipFile(source) as old, zipfile.ZipFile(target, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as new:
    apps = [n for n in old.namelist() if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', n)]
    if len(apps) != 1:
        sys.exit('This is not an app: ' + source)
    for entry in old.infolist():
        data = old.read(entry)
        if entry.filename == apps[0]:
            info = plistlib.loads(data)
            info['LuxApiId'], info['LuxApiHash'] = api_id, api_hash
            if len(sys.argv) > 3:
                info['CFBundleVersion'] = sys.argv[3]
            data = plistlib.dumps(info, fmt=plistlib.FMT_BINARY)
        new.writestr(entry, data) # The entry keeps its rights: the program inside stays executable.
print('ok', info['CFBundleIdentifier'], info['CFBundleShortVersionString'], info['CFBundleVersion'], 'iOS', info.get('MinimumOSVersion'))
