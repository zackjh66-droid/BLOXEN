import argparse,hashlib,json,zipfile
from pathlib import Path
import xml.etree.ElementTree as ET
import pefile
p=argparse.ArgumentParser();p.add_argument('package');p.add_argument('inventory');p.add_argument('report');a=p.parse_args()
required=json.loads(Path(a.inventory).read_text());providers=[]
with zipfile.ZipFile(a.package)as z:
 root=ET.fromstring(z.read('AppxManifest.xml'));identity=next(e.attrib for e in root if e.tag.rsplit('}',1)[-1]=='Identity')
 families=[e.attrib for e in root.iter()if e.tag.rsplit('}',1)[-1]=='TargetDeviceFamily'];prerequisites=[dict(element=e.tag.rsplit('}',1)[-1],text=e.text)for e in root.iter()if e.tag.rsplit('}',1)[-1]in['OSMinVersion','OSMaxVersionTested']]
 for dll,symbols in required['providers'].items():
  member=next((n for n in z.namelist()if Path(n).name.lower()==dll.lower()),None)
  if member is None:providers.append(dict(provider=dll,required=len(symbols),matched=0,missing=symbols));continue
  data=z.read(member);pe=pefile.PE(data=data,fast_load=True);pe.parse_data_directories(directories=[0,1]);exports={e.name.decode()for e in pe.DIRECTORY_ENTRY_EXPORT.symbols if e.name}
  providers.append(dict(provider=dll,sha256=hashlib.sha256(data).hexdigest(),required=len(symbols),matched=sum(s in exports for s in symbols),missing=[s for s in symbols if s not in exports],imports=[d.dll.decode()for d in getattr(pe,'DIRECTORY_ENTRY_IMPORT',[])]));pe.close()
result=dict(package=Path(a.package).name,sha256=hashlib.sha256(Path(a.package).read_bytes()).hexdigest(),identity=identity,targetFamilies=families,prerequisites=prerequisites,providers=providers,scope='Genuine official Microsoft legacy runtime metadata/exports; not an Xbox installation or compatibility result.',xboxTested=False,gameExecuted=False)
Path(a.report).write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(dict(package=result['package'],identity=identity,targetFamilies=families,matched=sum(p['matched']for p in providers),required=sum(p['required']for p in providers))))
