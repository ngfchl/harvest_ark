from pathlib import Path
import shutil

project = Path(__file__).resolve().parents[1]
app = project / '.arkui-x/ios/build/outputs/app/app.app/Frameworks'
sdk = Path('/Users/ngf/Library/ArkUI-X/Sdk/26.0.1/arkui-x')
for framework in app.glob('*.framework'):
    name = framework.name.removesuffix('.framework')
    candidates = (
        list((sdk / 'engine/framework').rglob(name)) +
        list((sdk / 'plugins/component/framework').rglob(name)) +
        list((sdk / 'plugins/api/framework').rglob(name))
    )
    source = next((p for p in candidates if 'ios-arm64-simulator' in str(p) and p.is_file()), None)
    if source:
        shutil.copy2(source, framework / name)
