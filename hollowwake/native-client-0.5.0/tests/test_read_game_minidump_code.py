import json,struct,tempfile,unittest
from pathlib import Path
from read_game_minidump_code import parse
class MinidumpCode(unittest.TestCase):
 def fixture(self):
  data=bytearray(2048);data[:4]=b'MDMP';struct.pack_into('<II',data,8,3,32)
  for index,entry in enumerate([(4,112,100),(6,168,300),(3,52,500)]):struct.pack_into('<III',data,32+index*12,*entry)
  base=0x140000000;struct.pack_into('<I',data,100,1);struct.pack_into('<QIIII',data,104,base,65536,0,0,900)
  text=r'C:\Users\DO_NOT_EXPORT_FIXTURE_SECRET\Fortnite621.imports.private.dll'.encode('utf-16-le');struct.pack_into('<I',data,900,len(text));data[904:904+len(text)]=text
  struct.pack_into('<I',data,300,42);struct.pack_into('<II',data,308,0xC0000005,0);struct.pack_into('<Q',data,324,base+0x1234);struct.pack_into('<I',data,332,2);struct.pack_into('<QQ',data,340,1,16);struct.pack_into('<II',data,460,256,600)
  struct.pack_into('<I',data,648,0x100001);struct.pack_into('<Q',data,752,0x12345000);struct.pack_into('<Q',data,848,base+0x1234)
  struct.pack_into('<I',data,500,1);struct.pack_into('<I',data,504,42);struct.pack_into('<QII',data,528,0x12345000,32,1200);struct.pack_into('<II',data,544,256,600)
  struct.pack_into('<QQQQ',data,1200,base+0x4567,0,base+0x1234,base+0x4567);data[1500:1530]=b'UNRELATED_ACCOUNT_SECRET_BYTES'
  return data
 def test_code_metadata_preserves_x64_locations_and_omits_private_data(self):
  with tempfile.TemporaryDirectory()as root:
   path=Path(root)/'owned.dmp';path.write_bytes(self.fixture());result=parse(path)
  self.assertEqual(result['exceptionCode'],'0xC0000005');self.assertEqual(result['accessOperation'],'write');self.assertEqual(result['faultAddressClass'],'low-address');self.assertEqual(result['exceptionLocation'],{'module':'Fortnite621.imports.private.dll','RVA':'0x1234'});self.assertEqual(result['contextInstructionLocation'],result['exceptionLocation']);self.assertEqual([x['RVA']for x in result['stackCodeCandidates']],['0x4567','0x1234']);self.assertFalse(result['rawMemoryExported']);self.assertNotIn('SECRET',json.dumps(result));self.assertNotIn('Users',json.dumps(result))
 def test_repeated_unused_directory_entries_are_valid_padding(self):
  data=self.fixture();struct.pack_into('<I',data,8,5)
  struct.pack_into('<III',data,68,0,0,0);struct.pack_into('<III',data,80,0,0,0)
  with tempfile.TemporaryDirectory()as root:
   path=Path(root)/'owned.dmp';path.write_bytes(data);result=parse(path)
  self.assertEqual(result['exceptionCode'],'0xC0000005')
 def test_invalid_bounds_are_rejected(self):
  with tempfile.TemporaryDirectory()as root:
   path=Path(root)/'owned.dmp'
   for raw in [b'MDMP',b'OTHER'*10,self.fixture()[:500]]:
    path.write_bytes(raw)
    with self.assertRaises(ValueError):parse(path)
if __name__=='__main__':unittest.main()
