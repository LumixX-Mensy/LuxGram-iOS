#!/usr/bin/env python3
"""Makes what the build of an iOS app needs to be signed, without a developer account of Apple.

The certificate and the profiles are signed by themselves, a phone does not accept them: the finished .ipa has to be signed
again with somebody's own Apple ID (AltStore, SideStore, Sideloadly).

    python3 build-system/luxgram/make_signing.py CONFIGURATION.json DIRECTORY
"""
import datetime
import json
import os
import plistlib
import subprocess
import sys
import uuid

PASSWORD = 'luxgram'
EXTENSIONS = {
    '': 'Telegram',
    '.Share': 'Share',
    '.SiriIntents': 'Intents',
    '.NotificationContent': 'NotificationContent',
    '.NotificationService': 'NotificationService',
    '.Widget': 'Widget',
    '.BroadcastUpload': 'BroadcastUpload',
}


def openssl(*arguments, data=None):
    return subprocess.run(['openssl', *arguments], input=data, stdout=subprocess.PIPE, check=True).stdout


def make_certificate(directory, team_id):
    config_path = os.path.join(directory, 'certificate.cnf')
    key_path = os.path.join(directory, 'key.pem')
    certificate_path = os.path.join(directory, 'certificate.pem')
    with open(config_path, 'w') as file:
        file.write('\n'.join([
            '[req]',
            'distinguished_name = name',
            'x509_extensions = extensions',
            'prompt = no',
            '[name]',
            'CN = LuxGram (self-signed)',
            'OU = ' + team_id,
            '[extensions]',
            'basicConstraints = critical,CA:FALSE',
            'keyUsage = critical,digitalSignature',
            'extendedKeyUsage = critical,codeSigning',
            '',
        ]))
    openssl('req', '-x509', '-newkey', 'rsa:2048', '-sha256', '-nodes', '-days', '3650', '-config', config_path, '-keyout', key_path, '-out', certificate_path)
    return key_path, certificate_path


def make_profile(team_id, bundle_id, suffix, certificate):
    now = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0, tzinfo=None)
    entitlements = {
        'application-identifier': team_id + '.' + bundle_id + suffix,
        'com.apple.developer.team-identifier': team_id,
        'com.apple.security.application-groups': ['group.' + bundle_id],
        'keychain-access-groups': [team_id + '.*'],
        'get-task-allow': False,
    }
    if suffix == '':
        entitlements['aps-environment'] = 'production'
    return plistlib.dumps({
        'AppIDName': 'LuxGram',
        'ApplicationIdentifierPrefix': [team_id],
        'CreationDate': now,
        'DeveloperCertificates': [certificate],
        'Entitlements': entitlements,
        'ExpirationDate': now + datetime.timedelta(days=3650),
        'IsXcodeManaged': False,
        'Name': 'LuxGram ' + bundle_id + suffix,
        'Platform': ['iOS'],
        'TeamIdentifier': [team_id],
        'TeamName': 'LuxGram',
        'TimeToLive': 3650,
        'UUID': str(uuid.uuid4()),
        'Version': 1,
    })


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(1)
    with open(sys.argv[1]) as file:
        configuration = json.load(file)
    team_id = configuration['team_id']
    bundle_id = configuration['bundle_id']
    directory = sys.argv[2]
    for name in ('work', 'certs', 'profiles'):
        os.makedirs(os.path.join(directory, name), exist_ok=True)

    key_path, certificate_path = make_certificate(os.path.join(directory, 'work'), team_id)
    certificate = openssl('x509', '-in', certificate_path, '-outform', 'der')
    # The old ciphers are the ones the keychain of macOS can read.
    openssl('pkcs12', '-export', '-inkey', key_path, '-in', certificate_path, '-name', 'LuxGram (self-signed)',
        '-keypbe', 'PBE-SHA1-3DES', '-certpbe', 'PBE-SHA1-3DES', '-macalg', 'sha1',
        '-passout', 'pass:' + PASSWORD, '-out', os.path.join(directory, 'certs', 'SelfSigned.p12'))
    for suffix, name in EXTENSIONS.items():
        openssl('smime', '-sign', '-binary', '-nodetach', '-signer', certificate_path, '-inkey', key_path, '-outform', 'der',
            '-out', os.path.join(directory, 'profiles', name + '.mobileprovision'),
            data=make_profile(team_id, bundle_id, suffix, certificate))
    print('{} profiles for {} in {}'.format(len(EXTENSIONS), bundle_id, directory))


if __name__ == '__main__':
    main()
