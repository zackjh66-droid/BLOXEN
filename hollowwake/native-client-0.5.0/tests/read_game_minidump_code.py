"""Read standard minidump code locations only; never export dumps/heap/registers."""
import argparse,datetime,json,re,struct
from pathlib import Path,PureWindowsPath
class Dump:
 def __init__(self,path):
  self.file=path.open('rb');self.size=path.stat().st_size;self.budget=2*1024*1024
 def read(self,at,size):
  if at<0 or size<0 or at>self.size-size or size>self.budget:raise ValueError('minidump metadata bounds')
  self.budget-=size;self.file.seek(at);b=self.file.read(size)
  if len(b)!=size:raise ValueError('minidump metadata truncated')
  return b
 def unpack(self,fmt,at):return struct.unpack(fmt,self.read(at,struct.calcsize(fmt)))
 def close(self):self.file.close()
def parse(path):
 d=Dump(path)
 try:
  if d.read(0,4)!=b'MDMP':raise ValueError('not a standard minidump')
  count,directory=d.unpack('<II',8)
  if count>128:raise ValueError('minidump stream count')
  streams={}
  for i in range(count):
   kind,size,rva=d.unpack('<III',directory+12*i)
   if rva>d.size-size:raise ValueError('minidump stream bounds')
   if kind==0:continue # Standard UnusedStream directory padding may repeat.
   if kind in streams:raise ValueError('duplicate minidump stream')
   streams[kind]=(size,rva)
  modules=[]
  if 4 in streams:
   size,rva=streams[4];n,=d.unpack('<I',rva)
   if n>2048 or size<4+108*n:raise ValueError('minidump module count')
   for i in range(n):
    entry=d.read(rva+4+108*i,24);base,length,_,_,name_at=struct.unpack('<QIIII',entry)
    text_bytes,=d.unpack('<I',name_at)
    if text_bytes>2048 or text_bytes%2:raise ValueError('minidump module-name bounds')
    name=PureWindowsPath(d.read(name_at+4,text_bytes).decode('utf-16-le',errors='replace')).name
    name=re.sub('[^A-Za-z0-9_.-]','_',name)[:96]
    modules.append((base,length,name))
  def locate(address):
   for base,length,name in modules:
    if base<=address<base+length:return {'module':name,'RVA':hex(address-base)}
   return {'module':'unmapped'}
  result={'standardMinidump':True,'exceptionStreamPresent':6 in streams,'moduleCount':len(modules),'rawMemoryExported':False,'debuggerAttachedByParser':False}
  if 6 not in streams:return result
  size,rva=streams[6]
  if size<168:raise ValueError('short minidump exception stream')
  raw=d.read(rva,168);thread,=struct.unpack_from('<I',raw);code,flags=struct.unpack_from('<II',raw,8);address,=struct.unpack_from('<Q',raw,24)
  result.update(exceptionCode='0x%08X'%code,exceptionFlags=flags,exceptionLocation=locate(address))
  if result['exceptionLocation']['module']=='unmapped':result['unmappedInstructionAddress']=hex(address)
  parameter_count,=struct.unpack_from('<I',raw,32)
  if code==0xC0000005 and 2<=parameter_count<=15:
   operation,fault=struct.unpack_from('<QQ',raw,40);result['accessOperation']={0:'read',1:'write',8:'execute'}.get(operation,'unknown');result['faultAddressClass']='null'if fault==0 else'low-address'if fault<65536 else'in-module'if locate(fault)['module']!='unmapped'else'unmapped';
  context_size,context_rva=struct.unpack_from('<II',raw,160);sp=None
  if context_size>=256:
   context=d.read(context_rva,256);context_flags,=struct.unpack_from('<I',context,48)
   if context_flags&0x100000:
    sp,=struct.unpack_from('<Q',context,152);ip,=struct.unpack_from('<Q',context,248);result['contextInstructionLocation']=locate(ip)
  candidates=[]
  if sp is not None and 3 in streams:
   size,rva=streams[3];n,=d.unpack('<I',rva)
   if n>4096 or size<4+48*n:raise ValueError('minidump thread count')
   for i in range(n):
    entry=d.read(rva+4+48*i,48);tid,=struct.unpack_from('<I',entry)
    if tid!=thread:continue
    start,stack_size,stack_rva=struct.unpack_from('<QII',entry,24)
    if start<=sp<start+stack_size:
     offset=sp-start;length=min(2048,stack_size-offset);stack=d.read(stack_rva+offset,length-length%8)
     seen=set()
     for(pointer,)in struct.iter_unpack('<Q',stack):
      location=locate(pointer)
      if location['module']=='unmapped':continue
      key=(location['module'],location['RVA'])
      if key not in seen:seen.add(key);candidates.append(location)
      if len(candidates)>=32:break
    break
  result['stackCodeCandidates']=candidates;result['stackCandidatesAreUnwoundFrames']=False
  return result
 finally:d.close()
def collect(root,since):
 records=[]
 if not root.is_dir():return records
 for folder in sorted((x for x in root.iterdir()if x.is_dir()and not x.is_symlink()),key=lambda x:x.stat().st_mtime,reverse=True)[:2]:
  for file in sorted(folder.glob('*.dmp'),key=lambda x:x.stat().st_mtime,reverse=True)[:2]:
   if file.is_symlink()or file.stat().st_mtime<since-2:continue
   try:records.append(parse(file))
   except(ValueError,UnicodeError,OSError,struct.error)as error:records.append({'metadataReadFailed':True,'errorKind':type(error).__name__,'reason':str(error)if str(error).startswith(('minidump ','not a standard','short minidump','duplicate minidump'))else'metadata parse rejected','rawMemoryExported':False})
 return records
if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('--root',type=Path,required=True);parser.add_argument('--since',type=float,required=True);parser.add_argument('--output',type=Path,required=True);args=parser.parse_args()
 records=collect(args.root,args.since);args.output.write_text(json.dumps({'scope':'Recent original-engine minidump exception/module metadata and bounded in-module stack candidates only; no dumps, paths, heap or raw registers','records':records},indent=2)+'\n');print('Original engine minidump metadata records: '+str(len(records)))
