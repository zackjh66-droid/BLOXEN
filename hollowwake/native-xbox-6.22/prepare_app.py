"""Stage verified native code into Hollowwake's existing launcher privately.

The original native entry class is activated as an application in the same signed
package, not manually mapped/called inside the managed launcher's CoreWindow.
Original Epic publisher/title/service identity is never copied into Hollowwake.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import xml.etree.ElementTree as ET
from prepare_client import BUILD,prepare_dependency
from crt_forwarders import PROVIDERS
from verify_prepared_client import verify
from normalize_image import normalize

FOUNDATION='http://schemas.microsoft.com/appx/manifest/foundation/windows10'
UAP='http://schemas.microsoft.com/appx/manifest/uap/windows10'
ET.register_namespace('',FOUNDATION)
ET.register_namespace('uap',UAP)
ET.register_namespace('mp','http://schemas.microsoft.com/appx/2014/phone/manifest')

def stage(repository, private, prepared, proxy, proof, app):
    repository,private,prepared,proxy,proof,app=map(Path,(repository,private,prepared,proxy,proof,app))
    if (app/'native622-package.json').exists():raise ValueError('Fresh candidate staging required')
    plan=json.loads((repository/'hollowwake/native-xbox-6.22/inspection-inputs.json').read_text())
    for item in plan['files']:
        source=private/item['name'][len('Mount/'):]
        if source.stat().st_size!=item['bytes'] or hashlib.sha256(source.read_bytes()).hexdigest()!=item['sha256']:
            raise ValueError('Original private native input changed')
    graph=verify(prepared,proxy,proof,app.parent/'native622-staged-graph.json')
    if graph['mainBindingsBefore']!=586 or graph['mainBindingsAfter']!=586:
        raise ValueError('Native import graph differs')
    image='6.22/FortniteGame/Binaries/XboxOne/FortniteClient-XboxOne-Shipping.exe'
    conversions=[]
    for source,relative in ((prepared,image),(proxy,'HWKX622.dll'),(private/'GameChat2.dll','GameChat2.dll'),(private/'Microsoft.Xbox.Services.dll','Microsoft.Xbox.Services.dll')):
        destination=app/relative
        if destination.exists():raise ValueError('Native code would overwrite an existing staged file')
        destination.parent.mkdir(parents=True,exist_ok=True)
        if relative in ('GameChat2.dll','Microsoft.Xbox.Services.dll'):
            conversion=prepare_dependency(source,destination);conversions.append(dict(path=relative,**conversion))
        else:shutil.copyfile(source,destination)
    for provider in PROVIDERS:
        source=proxy.parent/'crt-forwarders'/provider['alias']
        if not source.is_file():raise ValueError('Required genuine UWP CRT forwarder absent')
        shutil.copyfile(source,app/provider['alias'])
    # Preserve actual native resource data under its target root. Its localized
    # resource keys are also indexed into the managed package's PRI; never
    # replace the launcher's generated resources.pri with the old title's PRI.
    for source in (private/'Resources').rglob('*'):
        if not source.is_file():continue
        relative=source.relative_to(private/'Resources')
        if source.suffix.lower()=='.resw':
            destination=app/'Strings'/relative
        else:destination=app/'6.22/Resources'/relative
        destination.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,destination)
    shutil.copyfile(private/'resources.pri',app/'6.22/resources.pri')
    for name in ('ContentPlan622.json','ContentIndex622.json'):
        shutil.copyfile(repository/'hollowwake/native-xbox-6.22'/name,app/name)
    native=json.loads(Path(proof).read_text())
    files=[]
    for relative in (image,'HWKX622.dll','GameChat2.dll','Microsoft.Xbox.Services.dll',*[p['alias']for p in PROVIDERS]):
        data=(app/relative).read_bytes();files.append(dict(path=relative,bytes=len(data),sha256=hashlib.sha256(data).hexdigest()))
    (app/'native622-package.json').write_text(json.dumps(dict(schema=1,build=BUILD,activationId='Native622',image=image,files=files,originalImageSha256=native['originalSha256'],preparedImageSha256=native['preparedSha256'],runtimeProviderAvailabilityMeasured=False),indent=2)+'\n')
    (app/'native622-format-metadata.json').write_text(json.dumps(dict(build=BUILD,scope='Recorded non-Windows original directory values; not Xbox loader semantics or execution proof',images=[dict(path=image,**native['nativeFormatConversion'])]+conversions),indent=2)+'\n')
    # Pin the exact normal import inventory alongside the signed native code.
    # The first 1,203 records are the preserved original three-image inventory;
    # the proxy's own dependencies are additional and counted separately.
    import pefile
    inventory=[]
    for relative in (image,'GameChat2.dll','Microsoft.Xbox.Services.dll','HWKX622.dll'):
        pe=pefile.PE(str(app/relative),fast_load=True)
        try:
            pe.parse_data_directories(directories=[1])
            for dependency in pe.DIRECTORY_ENTRY_IMPORT:
                provider=dependency.dll.decode('ascii')
                for symbol in dependency.imports:
                    if not symbol.name:raise ValueError('Ordinal import requires explicit supported ordinal probe')
                    inventory.append(dict(image=Path(relative).name,provider=provider,symbol=symbol.name.decode('ascii'),main=relative==image,redirected=provider=='HWKX622.dll' or provider in {p['alias']for p in PROVIDERS},additional=relative=='HWKX622.dll'))
        finally:pe.close()
    if sum(not i['additional']for i in inventory)!=1203 or sum(i['redirected']for i in inventory)!=419:raise ValueError('Pinned native binding inventory changed')
    (app/'NativeImports622.json').write_text(json.dumps(dict(build=BUILD,originalBindings=1203,redirectedBindings=419,imports=inventory),separators=(',',':'))+'\n')
    manifest=ET.parse(app/'Package.appxmanifest');root=manifest.getroot();tag=lambda n:'{'+FOUNDATION+'}'+n
    identity=root.find(tag('Identity'))
    if identity.get('Name')!='Hollowwake.NativeClientExperiment' or identity.get('Publisher')!='CN=HollowwakeDevelopment':raise ValueError('Own Hollowwake package identity required')
    identity.set('Version','0.6.34.0')
    dependencies=root.find(tag('Dependencies'))
    ET.SubElement(dependencies,tag('PackageDependency'),dict(Name='Microsoft.VCLibs.110.00.UWPDesktop',MinVersion='11.0.61135.0',Publisher='CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US'))
    project=ET.parse(app/'Hollowwake.csproj');msbuild='{http://schemas.microsoft.com/developer/msbuild/2003}'
    group=ET.SubElement(project.getroot(),msbuild+'ItemGroup')
    ET.SubElement(group,msbuild+'SDKReference',dict(Include='Microsoft.VCLibs.Desktop.110, Version=14.0'))
    # Legacy MSBuild rejects a prefixed root even when its expanded namespace
    # is correct. Preserve its default namespace, then restore the manifest's.
    ET.register_namespace('',msbuild[1:-1])
    project.write(app/'Hollowwake.csproj',encoding='utf-8',xml_declaration=True)
    ET.register_namespace('',FOUNDATION)

    apps=root.find(tag('Applications'))
    if any(a.get('Id')=='Native622' for a in apps):raise ValueError('Native application already declared')
    native_app=ET.SubElement(apps,tag('Application'),dict(Id='Native622',Executable=image.replace('/','\\'),EntryPoint='Fortnite.app'))
    ET.SubElement(native_app,'{'+UAP+'}VisualElements',dict(DisplayName='Hollowwake — native Season 6.22',Description='Experimental original Xbox client. Xbox startup, login and lobby remain unverified.',BackgroundColor='#08090C',Square150x150Logo='Assets\\Square150x150Logo.png',Square44x44Logo='Assets\\Square44x44Logo.png'))
    extensions=root.find(tag('Extensions'))
    if extensions is None:extensions=ET.SubElement(root,tag('Extensions'))
    extension=ET.SubElement(extensions,tag('Extension'),dict(Category='windows.activatableClass.inProcessServer'))
    server=ET.SubElement(extension,tag('InProcessServer'));ET.SubElement(server,tag('Path')).text='Microsoft.Xbox.Services.dll'
    original=ET.parse(private/'AppxManifest.xml').getroot()
    classes=[e for e in original.iter() if e.tag.rsplit('}',1)[-1]=='ActivatableClass']
    if len(classes)!=9:raise ValueError('Original native service class inventory differs')
    for entry in classes:ET.SubElement(server,tag('ActivatableClass'),dict(entry.attrib))
    # No original Xbox Live title ID/SCID, retail identity, networking privilege
    # or extended-resource entitlement is represented as Hollowwake-owned.
    manifest.write(app/'Package.appxmanifest',encoding='utf-8',xml_declaration=True)

if __name__=='__main__':
    p=argparse.ArgumentParser()
    for n in ('repository','private','prepared','proxy','proof','app'):p.add_argument(n)
    a=p.parse_args();stage(a.repository,a.private,a.prepared,a.proxy,a.proof,a.app)
