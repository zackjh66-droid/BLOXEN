"""Build metadata-only forwarding libraries for genuine Microsoft UWP CRT exports."""
import argparse,hashlib,json
from pathlib import Path
import pefile,zipfile
PLAN=Path(__file__).with_name('crt-forwarders.json')
PROVIDERS=json.loads(PLAN.read_text())['providers']

def definitions(output):
 output=Path(output);output.mkdir(parents=True,exist_ok=True)
 for p in PROVIDERS:
  path=output/(Path(p['alias']).stem+'.def')
  if path.exists():raise ValueError('Fresh CRT alias output required')
  path.write_text('LIBRARY '+p['alias']+'\nEXPORTS\n'+'\n'.join(' '+s+'='+p['target'][:-4]+'.'+s for s in p['symbols'])+'\n')

def verify(folder,appx,report):
 results=[]
 with zipfile.ZipFile(appx)as z:
  for p in PROVIDERS:
   target=next(n for n in z.namelist()if Path(n).name.lower()==p['target'].lower());data=z.read(target)
   sdk=pefile.PE(data=data,fast_load=True);sdk.parse_data_directories(directories=[0]);available={e.name.decode()for e in sdk.DIRECTORY_ENTRY_EXPORT.symbols if e.name}
   if not set(p['symbols'])<=available:raise ValueError('Actual Microsoft runtime lacks required ABI exports: '+p['target'])
   path=Path(folder)/p['alias'];image=pefile.PE(str(path),fast_load=True);image.parse_data_directories(directories=[0,1]);actual={e.name.decode():e.forwarder.decode()if e.forwarder else None for e in image.DIRECTORY_ENTRY_EXPORT.symbols if e.name}
   expected={s:p['target'][:-4]+'.'+s for s in p['symbols']}
   if actual!=expected or image.OPTIONAL_HEADER.AddressOfEntryPoint or getattr(image,'DIRECTORY_ENTRY_IMPORT',[]):raise ValueError('CRT alias is not an exact no-entry, no-code genuine forwarder')
   results.append(dict(alias=p['alias'],target=p['target'],exports=len(actual),sha256=hashlib.sha256(path.read_bytes()).hexdigest(),genuineTargetSha256=hashlib.sha256(data).hexdigest()));sdk.close();image.close()
 result=dict(result='PASS genuine UWP CRT export inventory and exact no-code forwarders',bindings=sum(r['exports']for r in results),providers=results,appxSha256=hashlib.sha256(Path(appx).read_bytes()).hexdigest(),gameExecuted=False,xboxTested=False)
 Path(report).write_text(json.dumps(result,indent=2)+'\n');return result
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('mode',choices=['definitions','verify']);p.add_argument('folder');p.add_argument('--appx');p.add_argument('--report');a=p.parse_args()
 if a.mode=='definitions':definitions(a.folder)
 else:verify(a.folder,a.appx,a.report)
