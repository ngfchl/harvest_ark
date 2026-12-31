#!/usr/bin/env python3
"""编译 ArkTS，并将同一份应用包同步到 Android 与 iOS 原生工程。"""
import os
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
deveco = Path(os.environ.get('DEVECO_STUDIO_HOME', '/Applications/DevEco-Studio.app/Contents'))
sdk = Path(os.environ.get('ARKUIX_SDK_HOME', '/Users/ngf/Library/ArkUI-X/Sdk'))
android_sdk = Path(os.environ.get('ANDROID_HOME', '/Users/ngf/Library/Android/sdk'))
environment = os.environ.copy()
environment.update({
    'DEVECO_SDK_HOME': str(deveco / 'sdk'),
    'OHOS_BASE_SDK_HOME': str(deveco / 'sdk'),
    'ARKUIX_SDK_HOME': str(sdk),
    'ANDROID_HOME': str(android_sdk),
    'ANDROID_SDK_ROOT': str(android_sdk),
    'JAVA_HOME': os.environ.get('JAVA_HOME', str(deveco / 'jbr/Contents/Home')),
    'ACEBUILDFLAG': 'true',
})
environment['PATH'] = ':'.join(str(p) for p in [
    Path(environment['JAVA_HOME']) / 'bin', deveco / 'tools/node/bin',
    deveco / 'tools/ohpm/bin', deveco / 'tools/hvigor/bin',
    deveco / 'sdk/default/openharmony/toolchains'
]) + ':' + environment.get('PATH', '')
hvigor = shutil.which('hvigorw', path=environment['PATH']) or str(root / 'hvigorw')
subprocess.run([hvigor, 'default@CompileArkTS', '--no-daemon'], cwd=root, env=environment, check=True)
output = root / 'entry/build/default/intermediates/loader_out/default/ets'
resources = root / 'entry/build/default/intermediates/res/default'
for platform in ['android', 'ios']:
    destination = root / '.arkui-x' / platform / ('app/src/main/assets/arkui-x' if platform == 'android' else 'arkui-x')
    bundle = destination / 'entry'
    if bundle.exists():
        shutil.rmtree(bundle)
    bundle.mkdir(parents=True)
    shutil.copytree(output, bundle / 'ets')
    shutil.copy2(resources / 'module.json', bundle / 'module.json')
    shutil.copy2(resources / 'resources.index', bundle / 'resources.index')
    if (resources / 'resources').exists():
        shutil.copytree(resources / 'resources', bundle / 'resources')
    shutil.copytree(sdk / '26.0.1/arkui-x/engine/systemres', destination / 'systemres', dirs_exist_ok=True)
    print('已同步', platform)
