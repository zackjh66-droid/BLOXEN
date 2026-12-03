"""Inspect actual SDK short COFF imports, never infer a target DLL by name."""
import argparse,hashlib,json,struct
from pathlib import Path

def scan(path):
 data=Path(path).read_bytes()
 if data[:8]!=b'!<arch>\n':raise ValueError('SDK library is not COFF archive')
 offset=8;imports={}
 while offset<len(data):
  header=data[offset:offset+60]
  if len(header)!=60 or header[58:]!=b'`\n':raise ValueError('Invalid COFF archive member')
  size=int(header[48:58]);body=data[offset+60:offset+60+size];offset+=60+size+(size%2)
  if len(body)<20:continue
  sig1,sig2,version,machine,timestamp,length,hint,flags=struct.unpack_from('<HHHHIIHH',body)
  if (sig1,sig2,version,machine)!=(0,65535,0,0x8664) or length!=len(body)-20:continue
  fields=body[20:].split(b'\0');kind=(flags>>2)&7
  if len(fields)<3 or kind not in (1,2,3,4):continue
  symbol,dll=fields[0].decode('ascii'),fields[1].decode('ascii')
  if kind==4 and (len(fields)<4 or fields[2].decode('ascii')!=symbol):continue
  if not dll.lower().endswith('.dll'):continue
  if symbol in imports and imports[symbol]!=dll:raise ValueError('Ambiguous SDK import '+symbol)
  imports[symbol]=dll
 return imports,hashlib.sha256(data).hexdigest()
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('library');p.add_argument('inventory');p.add_argument('output');a=p.parse_args()
 bindings=json.loads(Path(a.inventory).read_text());imports,digest=scan(a.library);needed=set(s for v in bindings['images'].values()for s in v)
 routes={s:imports[s]for s in sorted(needed)if s in imports}
 result={'build':bindings['build'],'sdkLibrarySha256':digest,'sdkLibrary':Path(a.library).name,'routes':routes,'notInWindowsAppLibrary':sorted(needed-set(routes)),'scope':'Actual Windows SDK UWP import library targets only. Presence does not measure Xbox provider availability or prove client execution.'}
 Path(a.output).write_text(json.dumps(result,indent=2)+'\n');print('SDK-routed',len(routes),'native/unavailable',len(needed-set(routes)))
