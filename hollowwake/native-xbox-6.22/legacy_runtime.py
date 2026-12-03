"""Stage only byte-identical genuine retail VC110 redistributables, never OS DLLs.
Microsoft redistribution list: https://learn.microsoft.com/en-us/visualstudio/releases/2012/2012-redistribution-vs
Application-local deployment: https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files
"""
import hashlib,zipfile,json
from pathlib import Path
import xml.etree.ElementTree as ET
APPX_SHA256='d0ae835a9de8ed7e40bd05e61f4acc7f9e122a1b4a94b3a8961551fed1970cea'
PROVIDERS={'MSVCP110.dll':'00bd68d5ca56bf7e5529d62127d5111b60a0e3be940ff01a79b7a665a65d105d','MSVCR110.dll':'41f0662b1ed8b4bf73689dbc65d5264bad9d2554414cf1fb587e948dc6662ce5','vccorlib110.DLL':'602b057320f2b03492cb4ed97cec58db86e752cc3f067f263fc98c7b4a52e6b6'}
def stage(package,destination):
    package,destination=Path(package),Path(destination)
    if hashlib.sha256(package.read_bytes()).hexdigest()!=APPX_SHA256:raise ValueError('Genuine retail framework hash differs')
    records=[]
    with zipfile.ZipFile(package)as archive:
        for name,expected in PROVIDERS.items():
            member=next(n for n in archive.namelist()if n.lower()==name.lower());data=archive.read(member)
            if hashlib.sha256(data).hexdigest()!=expected:raise ValueError('Genuine redistributable changed')
            target=destination/name
            if target.exists():raise ValueError('Fresh genuine runtime staging required')
            target.write_bytes(data);records.append(dict(path=name,bytes=len(data),sha256=expected,source='Unmodified official Microsoft retail VC110 redistributable'))
    return records
