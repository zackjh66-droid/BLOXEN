"""Read back the final signed native package; never execute its binaries."""
import argparse
import hashlib
import json
from pathlib import Path
import xml.etree.ElementTree as ET
import zipfile
from prepare_client import BUILD
from crt_forwarders import PROVIDERS
from legacy_runtime import PROVIDERS as LEGACY_PROVIDERS

def verify(package,preparation,report):
    proof=json.loads(Path(preparation).read_text())
    with zipfile.ZipFile(package) as z:
        if len(z.namelist())!=len(set(z.namelist())):raise ValueError('Duplicate package entries')
        root=ET.fromstring(z.read('AppxManifest.xml'));ns={'p':'http://schemas.microsoft.com/appx/manifest/foundation/windows10'}
        identity=root.find('p:Identity',ns)
        if (identity.get('Name'),identity.get('Publisher'),identity.get('Version'),identity.get('ProcessorArchitecture'))!=('Hollowwake.NativeClientExperiment','CN=HollowwakeDevelopment','0.6.36.0','x64'):raise ValueError('Own native candidate identity differs')
        if any('0FF4B5BD' in str(v).upper() or '93ac0100-efec-488c-af85-e5850ff4b5bd' in str(v).lower() for e in root.iter() for v in e.attrib.values()):raise ValueError('Original Xbox Live identity was copied')
        app=root.find("p:Applications/p:Application[@Id='Native622']",ns)
        image='6.22/FortniteGame/Binaries/XboxOne/FortniteClient-XboxOne-Shipping.exe'
        if app is None or app.get('EntryPoint')!='Fortnite.app' or app.get('Executable','').replace('\\','/')!=image:raise ValueError('Actual native application activation is disconnected')
        if root.find("p:Applications/p:Application[@Id='App']",ns) is None:raise ValueError('Existing launcher application missing')
        code=json.loads(z.read('native622-package.json'))
        expected={image,'HWKX622.dll','GameChat2.dll','Microsoft.Xbox.Services.dll',*[p['alias']for p in PROVIDERS],*LEGACY_PROVIDERS}
        if code['build']!=BUILD or code['activationId']!='Native622' or len(code['files'])!=11:raise ValueError('Native signed code inventory differs')
        if any(d.get('Name')=='Microsoft.VCLibs.110.00.UWPDesktop' for d in root.findall('p:Dependencies/p:PackageDependency',ns)):raise ValueError('External VC110 framework dependency must not block launcher activation')
        for item in code['files']:
            if item['path']not in expected:raise ValueError('Unexpected native executable input')
            if item['path']in LEGACY_PROVIDERS and item['sha256']!=LEGACY_PROVIDERS[item['path']]:raise ValueError('Genuine retail runtime bytes changed')
            expected.remove(item['path']);data=z.read(item['path'])
            if len(data)!=item['bytes'] or hashlib.sha256(data).hexdigest()!=item['sha256']:raise ValueError('Final packaged native code hash differs')
        if expected or code['preparedImageSha256']!=proof['preparedSha256'] or hashlib.sha256(z.read(image)).hexdigest()!=proof['preparedSha256']:raise ValueError('Prepared real native executable differs in final package')
        inventory=json.loads(z.read('NativeImports622.json'))
        if inventory['build']!=BUILD or inventory['originalBindings']!=1203 or sum(not i['additional']for i in inventory['imports'])!=1203 or sum(i['redirected']for i in inventory['imports'])!=419:raise ValueError('Signed original native binding inventory differs')
        if sum(i['additional'] and i['image'] in LEGACY_PROVIDERS for i in inventory['imports'])!=497:raise ValueError('All genuine VC110 transitive bindings must be audited')
        plan=json.loads(z.read('ContentPlan622.json'));index=json.loads(z.read('ContentIndex622.json'))
        if plan['build']!=BUILD or len(plan['files'])!=73 or sum(f['bytes']for f in plan['files'])!=13602202730 or index['archiveSha256']!=plan['archive']['sha256']:raise ValueError('Native data plan/index differs')
        if any(n.startswith('6.21/') and n.lower().endswith(('.dll','.exe','.pak')) for n in z.namelist()):raise ValueError('Old client/code/assets mixed into native target')
        if any(n.lower().endswith(('.pfx','.key','.pem')) or 'embeddedxvd' in n.lower() for n in z.namelist()):raise ValueError('Private key or embedded OS dump in package')
    result=dict(result='PASS signed native client, protected bridge and real application activation wired',build=BUILD,version='0.6.36.0',packageSha256=hashlib.sha256(Path(package).read_bytes()).hexdigest(),packageBytes=Path(package).stat().st_size,nativeExecutableSha256=proof['preparedSha256'],packagedNativeCodeFiles=11,downloadDataFiles=73,downloadExpandedBytes=13602202730,gameExecuted=False,nativeEntryReached=False,xboxTested=False,loadingScreenObserved=False,lobbyObserved=False,matchmakingEnabled=False)
    Path(report).write_text(json.dumps(result,indent=2)+'\n')
    return result

if __name__=='__main__':
    p=argparse.ArgumentParser()
    for n in ('package','preparation','report'):p.add_argument(n)
    a=p.parse_args();verify(a.package,a.preparation,a.report)
