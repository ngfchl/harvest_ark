#!/usr/bin/env python3
"""将已编译的 iOS 真机应用封装为供签名工具使用的未签名 IPA。"""
from pathlib import Path
import plistlib
import shutil
import tempfile
import subprocess

root = Path(__file__).resolve().parents[1]
app = root / '.arkui-x/ios/build/outputs/device/app.app'
if not app.exists():
    raise SystemExit('请先运行 scripts/build-ios.sh device')
info = plistlib.loads((app / 'Info.plist').read_bytes())
version = str(info['CFBundleShortVersionString'])
build = str(info['CFBundleVersion'])
output = root / 'build' / f'收割机-{version}-{build}-unsigned.ipa'
output.parent.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(prefix='harvest-ios-package-') as temporary:
    payload = Path(temporary) / 'Payload'
    payload.mkdir()
    copied = payload / app.name
    shutil.copytree(app, copied, symlinks=True)
    for signature in copied.rglob('_CodeSignature'):
        shutil.rmtree(signature)
    for provision in copied.rglob('embedded.mobileprovision'):
        provision.unlink()
    binaries = [copied / 'app']
    for framework in (copied / 'Frameworks').glob('*.framework'):
        binary = framework / framework.name.removesuffix('.framework')
        if binary.exists():
            binaries.append(binary)
    for binary in binaries:
        subprocess.run(['/usr/bin/codesign', '--remove-signature', str(binary)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run(['/usr/bin/ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', str(payload), str(output)], check=True)
print(output)
