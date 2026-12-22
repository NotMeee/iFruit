from pathlib import Path
import sys, plistlib, zipfile, json, wave, io

stage = Path(sys.argv[1])
app = stage/'Payload/iFruit.app'
framework = app/'Frameworks/MapLibre.framework'
plist = framework/'Info.plist'
meta = plistlib.loads(plist.read_bytes())
# The vendor's 6.25.0 arm64 iOS binary ships with mismatched platform metadata.
# Only touch the staged copy after package.sh has checked LC_BUILD_VERSION.
if meta['CFBundleSupportedPlatforms'] == ['iPhoneSimulator']:
    assert meta['CFBundleVersion'] == '6.25.0'
    meta.update(CFBundleSupportedPlatforms=['iPhoneOS'], DTPlatformName='iphoneos',
                DTSDKName=meta['DTSDKName'].replace('iphonesimulator','iphoneos'))
    plist.write_bytes(plistlib.dumps(meta,fmt=plistlib.FMT_BINARY))
assert meta['CFBundleSupportedPlatforms'] == ['iPhoneOS']
ipa = stage/'iFruit.ipa'
with zipfile.ZipFile(ipa,'w',zipfile.ZIP_DEFLATED,compresslevel=8) as output:
    for f in sorted(app.rglob('*')):
        if f.is_file() and not f.name.startswith('.'):
            output.write(f, f.relative_to(stage))
with zipfile.ZipFile(ipa) as z:
    prefix='Payload/iFruit.app/'
    assert z.testzip() is None
    assert all(n.startswith(prefix) and '_CodeSignature' not in n and 'mobileprovision' not in n for n in z.namelist())
    assert len(set(n.casefold() for n in z.namelist()))==len(z.namelist())
    info=plistlib.loads(z.read(prefix+'Info.plist'))
    fields={'CFBundleIdentifier':'app.ifruit.handset','CFBundleExecutable':'iFruit',
            'UIDeviceFamily':[1],'MinimumOSVersion':'16.0','CFBundleSupportedPlatforms':['iPhoneOS'],
            'DTPlatformName':'iphoneos','CFBundleDisplayName':'iFruit','CFBundleShortVersionString':'1.0',
            'MLNIdeographicFontFamilyName':'PingFang SC'}
    assert all(info[key]==value for key,value in fields.items())
    assert info['CFBundleIcons']['CFBundlePrimaryIcon']['CFBundleIconName']=='AppIcon'
    for key in ('NSCameraUsageDescription','NSPhotoLibraryAddUsageDescription','NSLocationWhenInUseUsageDescription'):
        assert info[key]
    assert 'NSContactsUsageDescription' not in info and 'NSLocationAlwaysUsageDescription' not in info
    for binary in ('iFruit','Frameworks/MapLibre.framework/MapLibre'):
        assert z.getinfo(prefix+binary).external_attr >> 16 & 0o111
    assert any(n.startswith(prefix+'Street.mlmodelc/') and z.getinfo(n).file_size>50_000_000 for n in z.namelist())
    for key in ('Assets.car','MapLibre-License.txt','PrivacyInfo.xcprivacy','Frameworks/MapLibre.framework/PrivacyInfo.xcprivacy','HomeCredits.txt','DemoCredits.txt'):
        assert z.getinfo(prefix+key).file_size
    privacy = plistlib.loads(z.read(prefix+'PrivacyInfo.xcprivacy'))
    assert not privacy['NSPrivacyTracking']
    assert set(r for group in privacy['NSPrivacyAccessedAPITypes'] for r in group['NSPrivacyAccessedAPITypeReasons']) == {'CA92.1','C617.1'}
    for folder in (Path('Media'),Path('Artwork')):
        for file in folder.iterdir():
            if not file.is_file() or file.name.startswith('.'): continue
            payload=z.read(prefix+file.name)
            if file.suffix not in ['.png','.xcprivacy']:
                assert payload==file.read_bytes(), file
    for n in range(1,11):
        with wave.open(io.BytesIO(z.read(prefix+f'bell{n}.wav'))) as tone:
            assert tone.getframerate()==24000 and tone.getnframes()>12000
    feed=json.loads(z.read(prefix+'sm_feed.json'))
    assert len(feed['posts'])==21 and len(feed['accounts'])==12
    for account in feed['accounts']:
        assert prefix+account['avatar'] in z.namelist()
    assert sum(len(p['comments']) for p in feed['posts'])==86
    for photo in feed['posts']:
        for asset in [photo['picture'],photo.get('clip')]:
            if asset: assert prefix+asset in z.namelist(),asset
    for n in range(12): assert prefix+f'wall{n:02d}.jpg' in z.namelist()
    print(f'Checked {len(z.namelist())} files, arm64 iOS, 6 embedded modules, {ipa.stat().st_size} bytes')
