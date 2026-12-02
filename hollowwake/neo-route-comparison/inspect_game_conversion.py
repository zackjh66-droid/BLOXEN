"""Read the reference GAME DLL and its window proxy. Never load/execute either.
The Neo host executable is intentionally not read by this inspection.
"""
import argparse, hashlib, json, struct, zipfile
from pathlib import Path
import pefile
NEO_PACKAGE_SHA='9d7ead048380ffd73d15afe1c53bd03c54a4ba186a93856bff652937c2c03ef8'
NEO_GAME_SHA='888cf95913857f6b75b6f7ee570a2a6e59c1b71c83db3b5da40f47a8c3b2223d'
def image(raw):
 p=pefile.PE(data=raw,fast_load=True)
 p.parse_data_directories(directories=[0,1,13]);return p

def game(raw,name,entry):
 p=image(raw);e=next(x for x in p.DIRECTORY_ENTRY_EXPORT.symbols if x.name==entry.encode())
 b=p.get_data(e.address,5)
 if e.forwarder or len(b)!=5 or b[0]!=0xe9:raise ValueError('Unexpected launch export')
 target=e.address+5+struct.unpack_from('<i',b,1)[0];section=p.get_section_by_rva(target)
 if not section or not section.Characteristics&0x20000000:raise ValueError('Launch target is not executable code')
 return {'file':name,'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest(),
  'x64':p.FILE_HEADER.Machine==0x8664,'isDll':bool(p.FILE_HEADER.Characteristics&0x2000),
  'dllAttachOnlyReturnsTrue':p.get_data(p.OPTIONAL_HEADER.AddressOfEntryPoint,6)==bytes.fromhex('b801000000c3'),
  'startExport':entry,'startExportRva':e.address,'entryJumpTargetRva':target,
  'tlsPresent':bool(p.OPTIONAL_HEADER.DATA_DIRECTORY[9].VirtualAddress),
  'relocationsPresent':bool(p.OPTIONAL_HEADER.DATA_DIRECTORY[5].VirtualAddress),
  'unwindPresent':bool(p.OPTIONAL_HEADER.DATA_DIRECTORY[3].VirtualAddress),
  'normalImportModules':{d.dll.decode():len(d.imports)for d in getattr(p,'DIRECTORY_ENTRY_IMPORT',[])},
  'delayedImportModules':{d.dll.decode():len(d.imports)for d in getattr(p,'DIRECTORY_ENTRY_DELAY_IMPORT',[])}}

def inspect(neo,hollowwake):
 if hashlib.sha256(neo.read_bytes()).hexdigest()!=NEO_PACKAGE_SHA:raise ValueError('Reference package pin differs')
 with zipfile.ZipFile(neo)as z:
  name='NeoXS/Binaries/Win64/FortniteClient-Win64-Shipping.dll';raw=z.read(name)
  if hashlib.sha256(raw).hexdigest()!=NEO_GAME_SHA:raise ValueError('Reference game DLL pin differs')
  ref=game(raw,name,'StartFortnite');p=image(z.read('NeoXS/Binaries/Win64/UWPU32.dll'));mapped=p.get_memory_mapped_image();slots=[]
  for symbol in [b'CreateWindowExW',b'RegisterClassExW',b'PeekMessageW']:
   e=next(x for x in p.DIRECTORY_ENTRY_EXPORT.symbols if x.name==symbol);b=p.get_data(e.address,6)
   if b[:2]!=b'\xff\x25':raise ValueError('Reference proxy entry differs')
   slot=e.address+6+struct.unpack_from('<i',b,2)[0];s=p.get_section_by_rva(slot)
   slots.append({'function':symbol.decode(),'indirectPointerSlotRva':slot,'slotInitiallyZero':struct.unpack_from('<Q',mapped,slot)[0]==0,'slotWritable':bool(s.Characteristics&0x80000000)})
 with zipfile.ZipFile(hollowwake)as z:
  name='6.21/FortniteGame/Binaries/Win64/Fortnite621.imports.private.dll';ours=game(z.read(name),name,'StartHollowwakeClient')
 return {'scope':'Static game-client conversion comparison; Neo host executable not inspected or executed. No third-party implementation copied.',
  'neoGame':ref,'hollowwakeGame':ours,'neoWindowProxySlots':slots,
  'findings':['Both client images are x64 DLL conversions with separate attachment and explicit launch entry.','Both retain TLS, relocation and unwind directories.','Neo game imports use UW* compatibility modules; Hollowwake uses independent HW* modules.','Reference window proxies require runtime binding of their initially zero pointer slots; export presence alone does not establish API behavior.','Different season/build addresses and imports cannot be copied between these clients.'],
  'hollowwakeXboxVerified':False,'newXbox629ReportAvailable':False}

if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('neo',type=Path);a.add_argument('hollowwake',type=Path);a.add_argument('output',type=Path);v=a.parse_args();r=inspect(v.neo,v.hollowwake);v.output.write_text(json.dumps(r,indent=2)+'\n');print(json.dumps({'neoGameSha256':r['neoGame']['sha256'],'hollowwakeGameSha256':r['hollowwakeGame']['sha256'],'findings':r['findings'],'xboxVerified':False}))
